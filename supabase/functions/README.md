# Generation edge functions

`generate-widget` and `edit-widget` turn a plain prompt into a Sill widget
design. They share one handler in `_shared/generation.ts`, which imports the
generation core from `ai/` and the checker from `lang/`. Prompts, examples and
checker rules live in one place, not in the functions.

## Request and response

Both functions require `POST` and `Authorization: Bearer <user JWT>`. The
gateway verifies the JWT (`verify_jwt = true` in `supabase/config.toml`), and
the handler calls `auth.getUser` again so a deleted account is rejected.
Anonymous device sessions are accepted. Ordinary requests require the caller's
active production `premium` row in `user_entitlements_active`. The RevenueCat
webhook derives it from `sill_pro`. App Store sandbox and Test Store purchases
do not grant paid server access. Ordinary generation also requires credits.

During onboarding, the app sends `onboardingPreview: true` to request a real
first generation and up to three edits before checkout. The service-only
`reserve_onboarding_preview` function locks the authenticated user's balance
row, tracks the allowance on generation usage and refuses overlapping builds.
A new session starts with zero credits and can still use this allowance. A
question, failed generation or duplicate size request releases its slot.
No preview can mint a credit or publish a widget. A former subscriber must
renew. Deploy the onboarding migration before updating the two handlers.

`generate-widget` body:

```json
{ "prompt": "a countdown to Kyoto", "sizes": ["small"] }
```

`edit-widget` body:

```json
{
  "prompt": "make it warmer",
  "sizes": ["small"],
  "current": { "version": 1, "name": "Kyoto countdown", "layouts": {} }
}
```

Rules at the boundary:

- `prompt` is a non-empty string of at most 500 characters.
- `sizes` has 1 to 4 unique values from `small`, `medium`, `large`, `extraLarge`. An edit adds `extraLarge` only when `supports` lists it.
- `current` must be an object that passes `check()` before any model call.

Errors are short JSON with no stack traces:

| Status | Body | When |
|---|---|---|
| 400 | `{"error": "invalid_prompt"}` or `{"error": "invalid_sizes"}` | Bad body |
| 400 | `{"error": "invalid_design", "issues": [...]}` | `current` fails the checker |
| 401 | `{"error": "unauthorized"}` | Missing or invalid JWT |
| 402 | `{"error": "out_of_credits"}` | Balance is 0 |
| 403 | `{"error": "subscription_required"}` | No active production plan |
| 429 | `{"error": "rate_limited", "retry_after": 42}` | Over the rate limit |
| 503 | `{"error": "provider_not_configured"}` | `SILL_PROVIDER` has no implementation |
| 503 | `{"error": "entitlement_unavailable"}` | The service could not check access |
| 503 | `{"error": "server_not_configured"}` | Missing `SUPABASE_URL` or service role key |

A successful call returns `text/event-stream`. Each event has an event name and
a JSON `data` line. The names come from `ai/generate.ts`:

- `delta`: a text chunk from the model.
- `partial`: a partial design parsed from the text so far.
- `checked`: the checker result for a complete design.
- `repair`: checker errors sent back to the model once.
- `done`: the final design, attempt count and `ok`.
- `error`: a short message.

### Leaving the app

A request with a `buildID` (a UUID) goes on after the phone disconnects. Its
outcome is stored in `kept_builds` before the last event is sent. The phone
reads it with the database function `read_build` and clears it with
`end_build`, so coming back uses no function calls. `end_build` with
`p_stop: true` is Stop: a function whose phone is gone looks for it every 5
seconds. Rows nobody fetched go after 7 days.

A build ends after `SILL_BUILD_SECONDS` (default 140, because the free plan
stops a function at 150) with the last design that passed every check. That
design is also stored early, in case the function is stopped sooner. On a paid
plan the limit is 400 seconds, so 390 is safe.

Without a `buildID`, or when `kept_builds` is missing, the handler aborts the
model call when the client disconnects.

## Picture review

An app that lists `renders` in `supports` draws the design for the reviewer.
The stream sends `render-request` with `id`, `design`, `sizes` and `web`. The
app posts `{ "id": "...", "images": [...] }` to `render-back` with the same
user JWT. That request can reach another server, so the pictures wait in
`generation_renders`, which only the service role can use. The stream deletes
the row once it has read it.

The review is optional. When the phone does not answer within 20 seconds, or
the table is unavailable, the design ships without it and that build does not
ask again. An empty `images` list means the phone could not draw the design.

## Credits and rate limits

Before the model call, the handler calls
`consume_generation_credit(p_user, p_kind)` as the service role. The database
function locks the user's credit row, decrements a positive balance, and
enforces at most 10 calls per rolling minute and 200 per rolling day. It
returns `(ok, reason, retry_after_seconds, usage_id)`.

- No balance: 402, no model call.
- Rate limited: 429 with `retry_after`, no model call.
- The attempt is recorded in `generation_usage`. The handler updates `ok` when
  the stream finishes.

If generation fails before any model text is produced, the handler calls
`refund_generation_credit`. A failure after model output is not refunded,
because the provider work was already spent.

New users start at 0 credits. Amounts and prices are decided later. The
service function `grant_generation_credits(p_user, p_amount)` is a placeholder
for tests and the future paywall. Nothing is seeded by the migration.

## Environment

| Name | Purpose |
|---|---|
| `SILL_PROVIDER` | Selects the provider. The only value now is `fake`. |
| `SILL_PROVIDER_API_KEY` | Future hosted API secret. Read only on the server. The final name follows the chosen provider. |
| `SUPABASE_URL` | Injected by the platform. |
| `SUPABASE_SERVICE_ROLE_KEY` | Injected by the platform. Used for auth lookup, credits and usage. |

`fake` returns a fixed valid design in a few chunks. It is for tests and local
smoke runs, never for a shipped build.

## Adding a provider

1. Add `ai/providers/<name>.ts` and implement the `Provider` interface from
   `ai/generate.ts`. Yield text chunks only. Pass `req.signal` to the HTTP
   request.
2. Add a case in `selectProvider` in `supabase/functions/_shared/providers.ts`.
   Read the secret from `env(...)`, never from the request body.
3. Keep the file free of Node-only APIs. The edge runtime supports `fetch` and
   `AbortSignal`.
4. Add a handler test with the fake provider. Do not call the real API in CI.

Do not log prompts or designs. Log only ids, counts, durations and error
codes.

## Deploy

Once a project exists:

```sh
supabase link --project-ref <ref>
supabase db push
supabase functions deploy generate-widget
supabase functions deploy edit-widget
supabase functions deploy render-back
supabase secrets set SILL_PROVIDER=fake
```

Replace `fake` with the real provider name when one exists, and set its secret
in the same `supabase secrets set` command.

## Bundler open question

The functions import `../../../ai/generate.ts` directly. Verify at deploy time
that the Supabase bundler follows a relative import outside
`supabase/functions/`. If it does not, run:

```sh
node scripts/vendor-edge.ts
```

This copies the generation core and checker into
`supabase/functions/_shared/vendor/` with the same relative layout and rewrites
nothing. Then change the import in `_shared/generation.ts` from
`../../../ai/generate.ts` to `./vendor/ai/generate.ts` and deploy. Revert the
import once the bundler follows the direct path.
