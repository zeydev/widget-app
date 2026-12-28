// Takes the pictures a phone drew of a widget that is being made.
//
// POST, Authorization: Bearer <user JWT>
// Body: {"id": string, "images": [{size, dark, mediaType, data}]}
// See supabase/functions/README.md, "Picture review".
import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { createClient } from 'npm:@supabase/supabase-js@2';
import { createSupabaseStore } from '../_shared/generation.ts';
import { createRenderBackHandler, createRenderStore } from '../_shared/render-review.ts';

const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { autoRefreshToken: false, persistSession: false },
});

Deno.serve(createRenderBackHandler({
  authenticate: createSupabaseStore(admin).authenticate,
  store: createRenderStore(admin),
}));
