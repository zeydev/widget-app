# Local bridge

A personal testing setup: your PC runs the generation pipeline on your local
model subscription, and the debug app on your phone renders candidates and
sends the pictures back for vision revision and judging. Nothing is public. No
Supabase, no credits, no production service.

It is the T3 Code shape: one small server on your machine, the app connects
to it over your private network.

## What runs where

- PC: `studio/server.ts --bridge` runs the full measured loop (generate,
  checker repair with grouped findings, 1 vision revision, 1 judge round).
  Visual review is gated: the bridge asks for a render only when the design
  has no block or repair findings. Models route by prefix: `proxy:`
  (CLIProxyAPI pool, default Ember 1.1), `opencode:`
  (`ai/providers/opencode-cli.ts`), `claude:` (Claude Code CLI, no tools),
  `codex:` (Codex CLI, ephemeral read-only). Pick one on the phone in
  Settings, Developer menu (debug builds), or restart the bridge with
  `SILL_BRIDGE_MODEL`. The proxy source is `SILL_PROXY_URL` (default
  `http://127.0.0.1:8318/v1`) with optional `SILL_PROXY_KEY`.
- Phone app (DEBUG builds only): streams `delta`, `partial`, `checked`,
  `repair`, `revise`, `judge`, and `done` events from `POST /api/generate`,
  renders the design in light and dark for every size with the real SwiftUI
  renderer, and posts the PNGs to `POST /api/render-back`.

The studio page keeps working on the same server (`npm run studio`). Both
are one generation at a time.

## Start the bridge

On your PC, from the repo root:

```powershell
npm run bridge
```

It prints the URL and a render-back token. Set the token once in the app
config:

1. Copy `App/Config.example.xcconfig` to `App/Config.xcconfig` if you have
   not already, and fill in your keys.
2. Set `SILL_GENERATION_URL` to the bridge URL you can reach from the phone
   (the Tailscale address, for example `http://100.x.x.x:5178`).
3. Set `SILL_GENERATION_TOKEN` to the printed token. Leave it blank only on
   a network you fully trust. The token is generated per run unless you set
   `SILL_BRIDGE_TOKEN` in the environment.

Optional environment:

| Variable | Default | Meaning |
|----------|---------|---------|
| `SILL_MODEL` | `ember-go/muse-ember-1.1-free#max` in the provider | Which opencode model runs. For paid Ember use `opencode-go/muse-ember-1.1#max`. |
| `SILL_BRIDGE_HOST` | `0.0.0.0` | Bind address. Loopback-only is safer without Tailscale. |
| `SILL_BRIDGE_VISION` | on | Set to `0` to skip revision and judging. |
| `SILL_STUDIO_PORT` | `5178` | Port. |

The app only reads the bridge URL in DEBUG builds and never under UI tests.
A blank or malformed value means the bundled samples, exactly as before.

## Use it

1. Start `npm run bridge` on the PC.
2. Build and run the app in Xcode (DEBUG) on a device on your Tailscale
   network, or use the simulator, which can reach the PC directly.
3. Open the create chat and write a prompt. The reply streams in, partial
   designs preview live, and the final design lands when `done` arrives.
   Saving, versions, and the home-screen widget work exactly as with the
   samples.

If the bridge is not running, chat falls back to samples. Stop a generation
from the chat to cancel mid-stream; the render-back wait resolves empty and
the pipeline finishes with the latest valid design.

## Why this is safe to leave off

- DEBUG-only and off when unconfigured.
- The bridge binds all interfaces by default so Tailscale can reach it, but
  render-back needs the token header.
- No keys live in the app. The model subscription stays on your PC through
  opencode.
