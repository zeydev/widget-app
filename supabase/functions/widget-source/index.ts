// A widget's data snapshot. GET /widget-source/<token>. No JWT: WidgetKit's
// web binding fetches with no auth header, so the 32+ character random token
// in the path is the secret. Returns only the snapshot, never call details.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { json } from "../_shared/http.ts";

Deno.serve(async (request) => {
  if (request.method !== "GET") return json(405, { error: "method_not_allowed" });
  const token = new URL(request.url).pathname.split("/").pop() ?? "";
  if (!/^[A-Za-z0-9_-]{32,}$/.test(token)) return json(404, { error: "not_found" });
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return json(503, { error: "not_configured" });
  const db = createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });
  // Marks the source as in use. Refreshes stop for widgets nobody loads.
  const { data } = await db.from("widget_sources").update({ read_at: new Date().toISOString() }).eq("token", token).select("snapshot").maybeSingle();
  if (!data) return json(404, { error: "not_found" });
  return json(200, (data as { snapshot: Record<string, unknown> }).snapshot);
});
