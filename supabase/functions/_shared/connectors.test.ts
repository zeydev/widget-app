// Connector storage and data-step tests. No network and no database.

import assert from "node:assert/strict";
import type { Provider } from "../../../ai/generate.ts";
import type { ToolModel, ToolTurn } from "../../../ai/providers/muse.ts";
import type { SourceRecord } from "../../../ai/connectors/sources.ts";
import { importSealKey, seal, unseal } from "./connectors.ts";
import type { ConnectorEnv } from "./connector-env.ts";
import { createGenerationHandler, type GenerationStore } from "./generation.ts";
import { fakeDesign } from "./providers.ts";

const KEY = btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32))));

Deno.test("sealed tokens round-trip, and tampering or a wrong key is rejected", async () => {
  const key = await importSealKey(KEY);
  const sealed = await seal(key, { tokens: { accessToken: "secret-a" } });
  assert.ok(!sealed.includes("secret-a"));
  assert.deepEqual(await unseal(key, sealed), { tokens: { accessToken: "secret-a" } });

  const [v, iv, cipher] = sealed.split(".");
  const flipped = cipher.slice(0, -2) + (cipher.at(-2) === "A" ? "B" : "A") + cipher.at(-1);
  await assert.rejects(unseal(key, [v, iv, flipped].join(".")));
  const other = await importSealKey(btoa(String.fromCharCode(...crypto.getRandomValues(new Uint8Array(32)))));
  await assert.rejects(unseal(other, sealed));
  await assert.rejects(importSealKey(btoa("short")));
});

const USER = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa";

const store: GenerationStore = {
  authenticate: async () => ({ id: USER, isAnonymous: false }),
  consumeCredit: async () => ({ ok: true, reason: null, retryAfterSeconds: null, usageId: 1 }),
  refundCredit: async () => {},
  markUsage: async () => {},
};

Deno.test("the handler runs the data step for a tool-capable provider and saves the bound source", async () => {
  const saved: SourceRecord[] = [];
  const calls: string[] = [];
  let context = "";
  const turns: ToolTurn[] = [{ text: "", calls: [{ callId: "c1", name: "todoist_find", arguments: '{"filter":"today"}' }] }];
  const provider: Provider & ToolModel = {
    name: "fake-muse",
    respond: async () => turns.shift() ?? { text: "done", calls: [] },
    async *stream(request) {
      const user = request.messages.at(-1)!.content as string;
      context = user;
      const url = user.match(/url "([^"]+)"/)?.[1];
      const design = { ...fakeDesign(["small"]), bindings: { web: { url, mappings: { first: "s1.tasks[0]" }, refreshMinutes: 30 } } };
      yield JSON.stringify(design);
    },
  };
  const connectors = {
    urls: { sourceBase: "https://x.supabase.co/functions/v1/widget-source", httpsRedirect: "", clientMetadataUrl: "" },
    service: {
      tools: async () => [{ name: "todoist_find", description: "Todoist: find", parameters: {}, connectionId: "conn1", connectorId: "todoist", tool: "find-tasks" }],
      call: async (_u: string, _c: string, tool: string) => {
        calls.push(tool);
        return { tasks: ["Buy milk"] };
      },
    },
    store: { putSource: async (s: SourceRecord) => void saved.push(s) },
  } as unknown as ConnectorEnv;

  const handler = createGenerationHandler("generate", { store, provider, connectors, env: () => undefined });
  const response = await handler(new Request("https://f/generate-widget", {
    method: "POST",
    headers: { Authorization: "Bearer jwt" },
    body: JSON.stringify({ prompt: "my todoist tasks", sizes: ["small"] }),
  }));
  const text = await response.text();

  assert.match(text, /event: step/);
  assert.match(text, /event: done/);
  assert.deepEqual(calls, ["find-tasks"]);
  assert.match(context, /Real data from the user's connected apps/);
  assert.equal(saved.length, 1);
  assert.equal(saved[0].userId, USER);
  assert.equal(saved[0].refreshMinutes, 30);
  assert.deepEqual(saved[0].calls, [{ alias: "s1", connectionId: "conn1", tool: "find-tasks", args: { filter: "today" } }]);
  assert.ok(saved[0].token.length >= 32);
});

Deno.test("a provider without tool calls skips the data step", async () => {
  let touched = false;
  const connectors = { service: { tools: async () => { touched = true; return []; } } } as unknown as ConnectorEnv;
  const provider: Provider = { name: "plain", async *stream() { yield JSON.stringify(fakeDesign(["small"])); } };
  const handler = createGenerationHandler("generate", { store, provider, connectors, env: () => undefined });
  const response = await handler(new Request("https://f/generate-widget", {
    method: "POST",
    headers: { Authorization: "Bearer jwt" },
    body: JSON.stringify({ prompt: "a quote", sizes: ["small"] }),
  }));
  assert.match(await response.text(), /event: done/);
  assert.equal(touched, false);
});
