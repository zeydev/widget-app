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
- Phone app (Debug and TestFlight builds): streams `delta`, `partial`, `checked`,
  `repair`, `revise`, `judge`, and `done` events from `POST /api/generate`,
  renders the design in light and dark for every size with the real SwiftUI
  renderer, and posts the PNGs to `POST /api/render-back`.

The studio page on the bridge asks for the same token as the phone. It keeps
the token in the open page only. Standalone `npm run studio` runs on loopback
without a token. Both servers handle one generation at a time.

## Start the bridge

On your PC, from the repo root:

```powershell
npm run bridge
```

In Debug or TestFlight, open Settings > Developer > Local bridge. Enter the
bridge URL and token, then start a new chat. The bridge prints a new token on
startup unless you set `SILL_BRIDGE_TOKEN` in its environment. Generation and
render responses both require the token.

For a local build you can also set the defaults in the app config.

1. Copy `App/Config.example.xcconfig` to `App/Config.xcconfig` if you have
   not already, and fill in your keys.
2. Set `SILL_GENERATION_URL` to the bridge URL you can reach from the phone
   (the Tailscale address, for example `http://100.x.x.x:5178`).
3. Set `SILL_GENERATION_TOKEN` to the bridge token.

Optional environment:

| Variable | Default | Meaning |
|----------|---------|---------|
| `SILL_MODEL` | `ember-go/muse-ember-1.1-free#max` in the provider | Which opencode model runs. For paid Ember use `opencode-go/muse-ember-1.1#max`. |
| `SILL_BRIDGE_HOST` | `0.0.0.0` | Bind address. Loopback-only is safer without Tailscale. |
| `SILL_BRIDGE_VISION` | on | Set to `0` to skip revision and judging. |
| `SILL_STUDIO_PORT` | `5178` | Port. |

App Store builds and UI tests ignore the bridge. Without a configured URL,
Debug uses samples and TestFlight uses the hosted service.

## Use it

1. Start `npm run bridge` on the PC.
2. Build and run the app in Xcode (DEBUG) on a device on your Tailscale
   network, or use the simulator, which can reach the PC directly.
3. Open the create chat and write a prompt. The reply streams in, partial
   designs preview live, and the final design lands when `done` arrives.
   Saving, versions, and the home-screen widget work exactly as with the
   samples.

If the bridge is unreachable, check the PC and Tailscale. Stop a generation
from the chat to cancel mid-stream; the render-back wait resolves empty and
the pipeline finishes with the latest valid design.

## Why this is safe to leave off

- Available in Debug and TestFlight when configured.
- The bridge binds all interfaces by default so Tailscale can reach it, but
  generation and render-back both require the token header.
- No keys live in the app. The model subscription stays on your PC through
  opencode.
