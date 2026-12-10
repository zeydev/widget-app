# Track A report

Date: 2026-12-10. Status: Track A (A1 to A5) is merged on `main` of `zeydev/widget-app`. CI is green on every phase. Track B has not started.

## What was built

| Phase | What it is | Where |
|---|---|---|
| A1 | The widget language: a JSON format the AI writes and both renderers draw. Nodes, modifiers, a small safe expression language, date, countdown, and weather bindings, per size layouts, and limits. | `docs/widget-language.md`, `lang/schema.json`, `lang/types.ts`, `lang/limits.ts` |
| A2 | The TypeScript checker with contrast and overflow lints, the expression engine, the web renderer, an SF Symbol map, and 18 example widgets with all three sizes. | `lang/`, `lang/examples/`, `docs/gallery/contact-sheet.png` |
| A3 | Prompts, a provider agnostic generation core with one repair turn, the opencode provider, the local studio, the `generate-widget` and `edit-widget` edge functions with a credits and rate limit migration, and the 50 prompt eval. | `ai/`, `studio/`, `supabase/functions/`, `supabase/migrations/20270102000000_generation_credits.sql`, `evals/` |
| A4 | `WidgetCore` (Swift models, expression engine, SwiftUI renderer, parity tests against the TypeScript engine), app storage with version history and permanent delete, App Group sharing, three widgets (one per size) with an Edit Widget design picker, and a bare debug screen. | `Packages/WidgetCore`, `Packages/SharedStore`, `App/`, `Widget/` |
| A5 | A GitHub Actions job that archives, signs, and uploads to TestFlight with an App Store Connect API key. | `.github/workflows/testflight.yml`, `tools/testflight_preflight.py`, `docs/setup/testflight.md` |

## How to run things

- Studio: `npm run studio`, then open http://localhost:5178. Pick a size, type a prompt, and watch the widget build. Send edits in the same thread. The model field defaults to `opencode-go/deepseek-v4.1-flash`. Sessions save to `out/studio/`. Details in `studio/README.md`.
- One generation from the terminal: `npm run generate -- --size small "a countdown to Kyoto"`.
- Gallery of the examples: `npm run gallery` (opens `out/gallery.html`), `npm run screenshots` (writes `docs/gallery/`).
- Eval: `npm run eval -- --model <id>`, then `npm run eval:report -- <run folder>`.
- Tests: `npm test` (255 TypeScript tests). Swift tests and the app build run in CI only.
- TestFlight: `gh workflow run testflight.yml`, once the secrets below are set.

## Eval results

First full run: `evals/runs/opencode-go-deepseek-v4-1-flash-2026-12-10/`. Open `report.html` to see every widget in light and dark and to score them.

- Valid on the first try: 48 of 50. Valid after one repair: 2. Valid final: 50 of 50. The plan's bar was 90 percent.
- Fits with no overflow or contrast warning: 38 of 50.
- Time: median 40 seconds, p90 123 seconds. Most of it is the model thinking before its first token (median 34 seconds).
- Strong outputs: month calendar, recipe, budget, training week, Kyoto itinerary, pushups ring, water cups.
- Weak outputs: the wedding countdown truncated its hero, the winter reading list drew a symbol on its title, the weather week drew blank bars, the habit grid never drew a grid, and one habits edit duplicated an entry. A prompt fix for hero sizing is merged (`a625c82`) and fixed the wedding case in two reruns. The full eval was not rerun after it.

## Decisions made along the way

- The repo is public. Actions would not start on the private repo because of a GitHub billing block, and you said to make it public.
- Free opencode models hit a shared free usage limit early (about an 18 hour reset). You chose `opencode-go/deepseek-v4.1-flash` for the executors and as the default studio and eval model. Ember was retried before each later executor and stayed limited.
- The studio streams through `opencode serve` with an isolated, tool free agent, which cut input from about 52k tokens to about 6k per call.
- CI is split. `web.yml` (TypeScript tests and Supabase) always runs. `ci.yml` (Swift) skips changes that only touch TypeScript, docs, prompts, or Supabase.
- The template's `rename.py` missed the uppercase `MYAPP://` scheme in two Swift tests. Fixed here; the template itself still has the bug.
- The edge functions only have a `fake` provider. `SILL_PROVIDER` picks the provider; `supabase/functions/_shared/providers.ts` marks where a real one goes.
- New users start at 0 generation credits. Rate limits are 10 calls a minute and 200 a day. Free tier amounts are a gate decision.
- The widget renders live SwiftUI. The app saves a PNG preview per size for the widget gallery only. Rasterizing heavy art inside designs waits for device memory testing in B4.

## Known limits

- Nothing has run on a real iPhone. The app and widget compile in CI, and the package tests pass on the simulator, but the debug screen, the Edit Widget picker, and widget refresh are unverified on a device until TestFlight runs.
- TestFlight has not run. It needs the secrets below.
- The edge functions are not deployed. There is no Supabase project yet (see below). They are tested with Deno against injected fakes, and the migration is tested with pgTAP in CI. Whether the Supabase bundler follows the import of `ai/` from outside `supabase/functions` is unverified; `scripts/vendor-edge.ts` is the fallback.
- Generation is slow for an interactive product with this model. A production provider needs a first token in a few seconds.
- Weather uses fixed sample data (Lisbon, 21, clear). Bundled image assets are empty, so designs draw with shapes, symbols, and gradients.
- The checker's overflow lint is an estimate from average glyph widths, not real font metrics.
- The Ember comparison eval has not run.

## What Zey needs to provide

1. Supabase: the free plan allows 2 active projects, and Tempo and ZEY OS use both. Pause one of them, or approve a paid project in the `Sill` org (already created). Then the CLI can create the project, push the migrations, and deploy the functions.
2. App Store Connect, for TestFlight: the four repo secrets are set from the existing API key in `~/.vibe-aso` (team `3879GPB4L5`; the key can read certificates, profiles, and users). The bundle ids `com.zeydev.sill` and `com.zeydev.sill.widget` are registered with the App Groups capability. One manual step is left, because the API cannot do it: create the app record in App Store Connect (New App, iOS, name Sill, bundle id `com.zeydev.sill`, SKU `com.zeydev.sill`). Then run `gh workflow run testflight.yml`. The older Tempo key in `~/.hermes/secrets/tempo-apple` is rejected by Apple (HTTP 401) and is not used.
3. A database password for the future Supabase project was generated and saved outside the repo at `%USERPROFILE%\.sill-supabase-db-password`.

## Decisions for the Doop gate

From `docs/build-plan.md`, with what Track A learned:

1. One size per widget, or all three at once. The language and the AI support both. All three sizes cost about 1.5 times the tokens and time of one.
2. Whether users see a code tab. The JSON is readable but long (300 to 450 lines for three sizes).
3. Chat first or preview first while editing. The studio uses chat left, preview right.
4. The free tier, prices, and what the paywall covers. The credits table and rate limits are ready; the amounts are not set.
5. Account required, or library on the device. Storage is local only today.
6. Which data sources ship in v1. Date and countdown work. Weather is reserved in the language with sample data only.
7. Lock Screen and tappable widgets: v1 or later. Neither is built.
8. AI generated images inside widgets. The language supports image refs; nothing generates them.
9. The final name. Sill is still the placeholder.
10. New from Track A: the production model provider. It needs fast first tokens and reliable JSON. Run the eval on any candidate with `npm run eval -- --model <id>` before choosing.
