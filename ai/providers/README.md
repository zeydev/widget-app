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

- `opencode-cli.ts` is Node only. It starts a local `opencode serve` process, creates a session with an isolated agent that has every tool denied, streams `session.text.delta` events, and yields the text. It uses the developer's opencode subscription, so it is for the local studio and evals, never for the shipped app.
- `README.md` is this file.
