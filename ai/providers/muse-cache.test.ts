import assert from "node:assert/strict";
import { test } from "node:test";
import { createMuseProvider, type MuseUsage } from "./muse.ts";

const reply = 'data: {"type":"response.output_text.delta","delta":"hi"}\n\ndata: {"type":"response.completed","response":{"usage":{"input_tokens":1000,"output_tokens":50,"input_tokens_details":{"cached_tokens":900},"output_tokens_details":{"reasoning_tokens":40}}}}\n\n';
async function send(baseURL?: string, system = "fixed rules") {
  let body: Record<string, unknown> = {};
  const used: MuseUsage[] = [];
  const muse = createMuseProvider({ ...(baseURL ? { baseURL } : {}), onUsage: (u) => used.push(u), fetchImpl: (async (_: unknown, init: RequestInit) => { body = JSON.parse(String(init.body)); return new Response(reply); }) as typeof fetch });
  let text = "";
  for await (const chunk of muse.stream({ system, messages: [{ role: "user", content: "one request" }] })) text += chunk;
  return { body, used, text };
}

test("calls with the same rules share one cache key, and the rules are untouched", async () => {
  const a = await send(), b = await send(), other = await send(undefined, "other rules");
  assert.equal(a.text, "hi");
  assert.equal(a.body["instructions"], "fixed rules");
  assert.equal(a.body["prompt_cache_retention"], "24h");
  assert.equal(a.body["prompt_cache_key"], b.body["prompt_cache_key"]);
  assert.notEqual(a.body["prompt_cache_key"], other.body["prompt_cache_key"]);
  assert.deepEqual({ ...a.used[0], step: "" }, { step: "", input: 1000, cached: 900, output: 50, thinking: 40 });
});

test("another endpoint never gets Meta's cache settings", async () => {
  const { body } = await send("http://127.0.0.1:9/v1");
  assert.equal("prompt_cache_key" in body || "prompt_cache_retention" in body, false);
});
