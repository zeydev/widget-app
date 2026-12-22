// Website waitlist sign-up. The site calls it through a same-origin rewrite
// (/api/waitlist), so there is no CORS here. See _shared/waitlist.ts.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";
import { json } from "../_shared/http.ts";
import { handleWaitlist } from "../_shared/waitlist.ts";

Deno.serve((request) => {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) return json(503, { error: "not_configured" });
  const db = createClient(url, key, { auth: { autoRefreshToken: false, persistSession: false } });
  return handleWaitlist(request, {
    async countSince(since) {
      const { count, error } = await db.from("waitlist")
        .select("email", { count: "exact", head: true }).gte("created_at", since.toISOString());
      if (error || count === null) throw new Error("count failed");
      return count;
    },
    async add(email) {
      const { error } = await db.from("waitlist").insert({ email });
      if (error && error.code !== "23505") throw new Error("insert failed");
    },
  });
});
