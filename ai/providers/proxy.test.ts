// CLIProxyAPI provider tests. No network: fetch is injected.

import assert from "node:assert/strict";
import { test } from "node:test";
import { createProxyProvider } from "./proxy.ts";
import type { Provider } from "../generate.ts";

function sseStream(lines: string[]): ReadableStream<Uint8Array> {
  const encoder = new TextEncoder();
  return new ReadableStream<Uint8Array>({
    start(controller) {
      for (const line of lines) controller.enqueue(encoder.encode(line));
      controller.close();
    },
  });
}

async function collect(provider: Provider): Promise<string> {
  let text = "";
  for await (const chunk of provider.stream({
    system: "SYS",
    messages: [{ role: "user", content: "hi" }],
  })) {
    text += chunk;
  }
  return text;
}

test("proxy provider yields streamed deltas and final usage", async () => {
  const seen: { url: string; body: { [key: string]: unknown } }[] = [];
  const fetchImpl = (async (url: string, init?: RequestInit) => {
    seen.push({ url: String(url), body: JSON.parse(String(init?.body ?? "{}")) });
    return new Response(
      sseStream([
        'data: {"choices":[{"delta":{"content":"Hel"}}]}\n\n',
        'data: {"choices":[{"delta":{"content":"lo"}}]}\n\n',
        'data: {"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":2}}\n\n',
        "data: [DONE]\n\n",
      ]),
      { status: 200, headers: { "content-type": "text/event-stream" } },
    );
  }) as typeof fetch;

  const provider = createProxyProvider({
    baseURL: "http://127.0.0.1:8318/v1",
    model: "muse-ember-1.1",
    fetchImpl,
  });

  assert.equal(await collect(provider), "Hello");
  assert.equal(seen[0].url, "http://127.0.0.1:8318/v1/chat/completions");
  assert.equal(seen[0].body["model"], "muse-ember-1.1");
  assert.equal(seen[0].body["stream"], true);
  const messages = seen[0].body["messages"] as { role: string; content: string }[];
  assert.equal(messages[0].role, "system");
  assert.equal(messages[0].content, "SYS");
  assert.equal(messages[1].content, "hi");
  assert.deepEqual((provider as { lastUsage(): unknown }).lastUsage(), {
    input: 10,
    output: 2,
    cacheRead: 0,
  });
});

test("proxy provider maps image parts to data URLs", async () => {
  let body: { [key: string]: unknown } = {};
  const fetchImpl = (async (_url: string, init?: RequestInit) => {
    body = JSON.parse(String(init?.body ?? "{}"));
    return new Response(
      sseStream(['data: {"choices":[{"delta":{"content":"seen"}}]}\n\n', "data: [DONE]\n\n"]),
      { status: 200 },
    );
  }) as typeof fetch;

  const provider = createProxyProvider({ model: "muse-ember-1.1", fetchImpl });
  let text = "";
  for await (const chunk of provider.stream({
    system: "S",
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: "look" },
          { type: "image", mediaType: "image/png", data: "QUJD", alt: "small light render" },
        ],
      },
    ],
  })) {
    text += chunk;
  }
  assert.equal(text, "seen");
  const messages = body["messages"] as { content: { type: string; image_url?: { url: string } }[] }[];
  assert.equal(messages[1].content[1].type, "image_url");
  assert.equal(messages[1].content[1].image_url?.url, "data:image/png;base64,QUJD");
});

test("proxy provider forwards reasoning_effort from the selector", async () => {
  let body: { [key: string]: unknown } = {};
  const fetchImpl = (async (_url: string, init?: RequestInit) => {
    body = JSON.parse(String(init?.body ?? "{}"));
    return new Response(
      sseStream(['data: {"choices":[{"delta":{"content":"ok"}}]}\n\n', "data: [DONE]\n\n"]),
      { status: 200 },
    );
  }) as typeof fetch;

  const provider = createProxyProvider({ model: "claude-opus-4-7#low", fetchImpl });
  assert.equal(await collect(provider), "ok");
  assert.equal(body["model"], "claude-opus-4-7");
  assert.equal(body["reasoning_effort"], "low");
});

test("proxy provider omits reasoning_effort without a suffix", async () => {
  let body: { [key: string]: unknown } = {};
  const fetchImpl = (async (_url: string, init?: RequestInit) => {
    body = JSON.parse(String(init?.body ?? "{}"));
    return new Response(
      sseStream(['data: {"choices":[{"delta":{"content":"ok"}}]}\n\n', "data: [DONE]\n\n"]),
      { status: 200 },
    );
  }) as typeof fetch;

  const provider = createProxyProvider({ model: "muse-ember-1.1", fetchImpl });
  assert.equal(await collect(provider), "ok");
  assert.equal(body["reasoning_effort"], undefined);
});

test("proxy provider throws with status on HTTP errors", async () => {
  const provider = createProxyProvider({
    model: "muse-ember-1.1",
    fetchImpl: (async () => new Response("nope", { status: 503 })) as typeof fetch,
  });
  await assert.rejects(collect(provider), /503/);
});
