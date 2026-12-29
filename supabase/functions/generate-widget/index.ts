// Streams a new Sill widget design.
//
// POST, Authorization: Bearer <user JWT>
// Body: {"prompt": string, "sizes": ["small" | "medium" | "large" | "rectangular" | "circular"]}
// Response: text/event-stream with delta, partial, checked, repair, done and
// error events. See supabase/functions/README.md.
import 'jsr:@supabase/functions-js/edge-runtime.d.ts';
import { createGenerationHandler } from '../_shared/generation.ts';

Deno.serve(createGenerationHandler('generate'));
