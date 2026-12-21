// The connector library for the signed-in user.
//
// Authorization: Bearer <user JWT> (verified by the gateway and again here).
//   GET    /connectors              library with this user's status
//   POST   /connectors/start        {"connectorId"} | {"customUrl"} -> {"authorizeUrl","connectionId"}
//   POST   /connectors/complete     {"code","state"} from sill://connectors/callback -> {"connectionId"}
//   DELETE /connectors/<id>         disconnect
// Same shapes as the bridge's /api/connectors routes (studio/connectors.ts).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { json } from "../_shared/http.ts";
import { connectorEnv } from "../_shared/connector-env.ts";

const MAX_BODY = 16 * 1024;

Deno.serve(async (request) => {
  const ctx = await connectorEnv((name) => Deno.env.get(name));
  if (!ctx) return json(503, { error: "connectors_not_configured" });

  const token = request.headers.get("Authorization")?.replace(/^Bearer /, "") ?? "";
  const { data, error } = await ctx.db.auth.getUser(token);
  // Sill has no visible accounts: each device signs in anonymously, so an
  // anonymous user is the normal case here. Connections stay per device.
  const user = data?.user as { id: string } | undefined;
  if (error || !user) return json(401, { error: "unauthorized" });
  const userId = user.id.toLowerCase();

  const path = new URL(request.url).pathname.replace(/^.*\/connectors/, "");
  try {
    if (request.method === "GET" && (path === "" || path === "/")) {
      return json(200, { connectors: await ctx.service.library(userId) });
    }
    if (request.method === "POST" && (path === "/start" || path === "/complete")) {
      const text = await request.text();
      if (new TextEncoder().encode(text).length > MAX_BODY) return json(413, { error: "payload_too_large" });
      const body = JSON.parse(text || "{}") as Record<string, unknown>;
      if (path === "/start") {
        return json(200, await ctx.service.start(userId, {
          connectorId: typeof body.connectorId === "string" ? body.connectorId : undefined,
          customUrl: typeof body.customUrl === "string" ? body.customUrl : undefined,
        }));
      }
      if (typeof body.code !== "string" || typeof body.state !== "string") return json(400, { error: "invalid_body" });
      const done = await ctx.service.complete({ code: body.code, state: body.state });
      // The state names its owner; a code relayed by another account is refused.
      if (done.userId !== userId) {
        await ctx.service.disconnect(done.userId, done.connectionId);
        return json(403, { error: "forbidden" });
      }
      return json(200, { connectionId: done.connectionId });
    }
    if (request.method === "DELETE" && path.startsWith("/")) {
      await ctx.service.disconnect(userId, decodeURIComponent(path.slice(1)));
      return json(200, { ok: true });
    }
    return json(404, { error: "not_found" });
  } catch (err) {
    const code = (err as { code?: string }).code ?? "failed";
    // Messages from the connector layer are written for users; nothing secret is in them.
    return json(400, { error: code, message: err instanceof Error ? err.message : "Request failed." });
  }
});
