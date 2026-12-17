# Providers

`ai/generate.ts` depends on one small interface:

```ts
type Provider = {
  name: string;
  stream(req: {
    system: string;
    messages: { role: "user" | "assistant"; content: string }[];
    signal?: AbortSignal;
  }): AsyncIterable<string>;
};
```

A provider yields text chunks. It does not parse JSON, run the checker, or retry. `generateWidget` owns those steps, so every provider gets the same repair loop and size verification.

## Adding an API provider

The production edge function will call a hosted model API. Add a file under `ai/providers/`, for example `anthropic.ts`, and implement `stream`:

1. Turn `system` into the API's system prompt field.
2. Map `messages` to the API's message array.
3. Send the request with streaming enabled.
4. Parse the provider's stream and yield only text deltas.
5. Throw on transport errors, rate limits, and timeouts. Include the provider's status and message so the CLI can show a clear error.
6. Pass `req.signal` through to the HTTP request so cancel works.

Keep the file free of Node-only APIs if the edge function will import it. Deno supports `fetch` and `AbortSignal`, which is all a streaming HTTP provider needs.

Do not add a provider that returns a tool call or a multi-step agent trace. Sill wants one JSON object from one text completion.

## Current providers

- `proxy.ts` talks to the developer's local CLIProxyAPI (`SILL_PROXY_URL`, default `http://127.0.0.1:8318/v1`), which pools Claude, Codex, OpenCode Go, and API-key upstreams behind one OpenAI-compatible endpoint with account failover. Default model `muse-ember-1.1`. Images map to `image_url` data URLs, so vision revision works through the proxy. Node and Deno.
- `index.ts` routes one selector string (`proxy:`, `opencode:`, `claude:`, `codex:`) to the right provider and supplies the bridge model groups. Plain ids stay OpenCode selectors for eval compatibility.
- `opencode-cli.ts` is Node only. It starts a local `opencode serve` process, creates a session with an isolated agent that has every tool denied, streams `session.text.delta` events, and yields the text. It uses the developer's opencode subscription, so it is for the local studio and evals, never for the shipped app.
- `claude-cli.ts` runs `claude -p --verbose --output-format=stream-json` with `--tools=` (no tools), no session persistence, and the system prompt in a file (Windows command lines are too short for inline prompts). Node only.
- `codex-cli.ts` runs `codex exec --json --ephemeral --sandbox read-only` in an isolated workspace. Node only.
- `cli-exec.ts` holds the shared workspace/spawn helpers for the one-shot CLIs.
- `README.md` is this file.
