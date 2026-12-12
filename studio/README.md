# Sill studio

A local page for testing widget generation on Windows, before the iOS screens
exist. It runs the real prompts, the real checker, and the real renderer, so a
generation here behaves like a generation in the app.

## Run

```powershell
npm run studio
```

Open `http://localhost:5178`. The server binds to `127.0.0.1` only. It runs one
generation at a time, and a second request gets a 409 with a readable message.

The provider is `ai/providers/opencode-cli.ts`, so the `opencode` CLI must be on
`PATH`. The first token can take 30 to 60 seconds. The thinking state covers
that wait.

## Panels

Chat, left. Each turn adds your message and a result card. Cards stay as
history and never change after they finish.

- **Size chips**: pick small, medium, large, or press All. A create request uses
  the selected sizes.
- **Prompt box**: Enter sends, Shift and Enter adds a line. When a design is
  loaded, the message becomes an edit of the newest design. Use New widget to
  start over.
- **Result card**: a preview with its own S, M, L switch and light and dark
  toggle. JSON opens the design, Copy copies it, Download saves it. The card
  header shows the elapsed time and the attempt count. A repair turn leaves a
  blue note on the card.
- **Thinking and writing**: the header shows a live clock. The first delta
  switches the label from Thinking to Writing.
- **Error messages**: opencode missing, a rate limit, a timeout, or a checker
  failure appears in the card and in the status line.

Preview stage, right. The newest design draws on a neutral wallpaper at the
size you pick in the stage header. Partial designs render as the model writes.
The stage keeps its size when a new turn starts.

Checker panel, under the stage. Errors and warnings for the newest design,
with the node path and the issue code. A passing design shows a green line.

Top bar. **Model** is the model name sent to the provider. **Example** loads a
design from `lang/examples/index.json` and makes it the starting design for
edits, so you can refine a known good widget.

## Where sessions go

Every finished generation writes one file to `out/studio/<timestamp>.json`.
The record has the prompt, mode, model, sizes, design, checker result, timings
(first delta and total), attempts, and any error. `out/` is git ignored.

## Changing the model

Type a model in the Model field. It is passed to the provider for each request.
The field is prefilled from `SILL_MODEL`, or the default
`ember-go/muse-ember-1.1-free#max`.

To change the default for a session:

```powershell
$env:SILL_MODEL = "opencode/muse-ember-1.1-free"
npm run studio
```

## Files

| Path | Role |
|---|---|
| `studio/server.ts` | HTTP server, module transpile, SSE generation, session save |
| `studio/index.html` | Page shell |
| `studio/app.js` | Chat, cards, stage, checker, streaming client |
| `studio/styles.css` | Sill tokens and layout |
| `studio/server.test.ts` | Server tests with a fake provider |

Browser code cannot run TypeScript, so the server serves `lang/render.ts`,
`lang/expr.ts`, `lang/context.ts`, `lang/symbols.ts`, `lang/checker.ts`,
`lang/limits.ts`, `lang/types.ts`, and `ai/partial-json.ts` through
`stripTypeScriptTypes` from `node:module`. Import paths already end in `.ts`.
The server only serves files under `lang/`, `ai/`, and `studio/`, and it
rejects traversal.

## Checks

```powershell
npm test
npm run studio:smoke
```

The smoke test starts the server with a fake provider, drives the page in
Playwright, and writes `docs/studio/empty.png`, `docs/studio/generation.png`,
and `docs/studio/edit.png`. It fails on any console error.
