// Refreshes due widget sources: replays each source's read-only tool calls
// and stores the new snapshot. No model runs here.
//
// Called by a scheduler (pg_cron + pg_net, or any cron) every few minutes:
//   POST /refresh-sources with header x-cron-secret: <CRON_SECRET>
// At most 50 sources per call; the rest wait for the next tick.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { json, secretMatches } from "../_shared/http.ts";
import { WEB_CONNECTION } from "../../../ai/web/tools.ts";
import { connectorEnv, createServerWebTools } from "../_shared/connector-env.ts";
import { refreshSource } from "../../../ai/connectors/sources.ts";

Deno.serve(async (request) => {
  if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
  if (!secretMatches(request.headers.get("x-cron-secret"), Deno.env.get("CRON_SECRET"))) {
    return json(401, { error: "unauthorized" });
  }
  const ctx = await connectorEnv((name) => Deno.env.get(name));
  if (!ctx) return json(503, { error: "connectors_not_configured" });
  const now = Date.now();
  const due = await ctx.store.dueSources(now);
  // One set per run: widgets that share a public source share one request.
  const web = createServerWebTools();
  let failed = 0;
  for (let at = 0; at < due.length; at += 10) {
    await Promise.all(due.slice(at, at + 10).map(async (source) => {
      try {
        const next = await refreshSource(source, (connectionId, tool, args) =>
          connectionId === WEB_CONNECTION ? web.call(tool, args) : ctx.service.call(source.userId, connectionId, tool, args), now);
        if (next.lastError) failed++;
        await ctx.store.putSource(next);
      } catch {
        // One bad row must not stop the rest.
        failed++;
      }
    }));
  }
  return json(200, { refreshed: due.length, withErrors: failed });
});
