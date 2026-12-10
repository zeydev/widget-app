// Handler tests. No network and no database: the provider and the credit
// store are injected.

import assert from "node:assert/strict";
import type { GenerateEvent, Provider, StreamRequest } from "../../../ai/generate.ts";
import { check } from "../../../lang/checker.ts";
import { createGenerationHandler } from "./generation.ts";
import type { Caller, CreditResult, GenerationKind, GenerationStore } from "./generation.ts";
import { fakeDesign } from "./providers.ts";

const USER_ID = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa";
const DEFAULT_CALLER: Caller = { id: USER_ID, isAnonymous: false };
const OK_CREDIT: CreditResult = {
  ok: true,
  reason: null,
  retryAfterSeconds: null,
  usageId: 1,
};

type ConsumeCall = { userId: string; kind: GenerationKind };

class FakeStore implements GenerationStore {
  readonly authCalls: string[] = [];
  readonly consumeCalls: ConsumeCall[] = [];
  readonly refunds: string[] = [];
  readonly usageMarks: { usageId: number; ok: boolean }[] = [];

  private readonly caller: Caller | null;
  private readonly credit: CreditResult;

  constructor(options: { caller?: Caller | null; credit?: CreditResult } = {}) {
    this.caller = options.caller === undefined ? DEFAULT_CALLER : options.caller;
    this.credit = options.credit ?? OK_CREDIT;
  }

  async authenticate(token: string): Promise<Caller | null> {
    this.authCalls.push(token);
    return this.caller;
  }

  async consumeCredit(userId: string, kind: GenerationKind): Promise<CreditResult> {
    this.consumeCalls.push({ userId, kind });
    return this.credit;
  }

  async refundCredit(userId: string): Promise<void> {
    this.refunds.push(userId);
  }

  async markUsage(usageId: number, ok: boolean): Promise<void> {
    this.usageMarks.push({ usageId, ok });
  }
}

type RecordingProvider = Provider & { requests: StreamRequest[] };

function recordingProvider(output: string): RecordingProvider {
  const requests: StreamRequest[] = [];
  return {
    name: "recording",
    requests,
    async *stream(request) {
      requests.push(request);
      for (let offset = 0; offset < output.length; offset += 9) {
        if (request.signal?.aborted) return;
        yield output.slice(offset, offset + 9);
      }
    },
  };
}

function failingProvider(): Provider {
  return {
    name: "failing",
    // Throws on the first next(), before any text is produced.
    async *stream() {
      throw new Error("provider failed");
    },
  };
}

function makeRequest(body: unknown, token: string | null = "valid"): Request {
  const headers = new Headers({ "Content-Type": "application/json" });
  if (token) headers.set("Authorization", `Bearer ${token}`);
  return new Request("http://localhost/generate-widget", {
    method: "POST",
    headers,
    body: JSON.stringify(body),
  });
}

type SseEvent = { event: string; data: GenerateEvent };

function parseSse(text: string): SseEvent[] {
  return text
    .split("\n\n")
    .filter((block) => block.trim().length > 0)
    .map((block) => {
      const lines = block.split("\n");
      const event = lines.find((line) => line.startsWith("event: "))?.slice(7) ?? "";
      const data = lines.find((line) => line.startsWith("data: "))?.slice(6) ?? "{}";
      return { event, data: JSON.parse(data) as GenerateEvent };
    });
}

type Handler = ReturnType<typeof createGenerationHandler>;

Deno.test("rejects a request without a bearer token", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", { store, provider: recordingProvider("{}") });
  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }, null));
  assert.equal(response.status, 401);
});

Deno.test("rejects anonymous users", async () => {
  const store = new FakeStore({ caller: { id: USER_ID, isAnonymous: true } });
  const handler = createGenerationHandler("generate", { store, provider: recordingProvider("{}") });
  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 401);
  assert.equal(store.consumeCalls.length, 0);
});

Deno.test("rejects invalid bodies with 400", async () => {
  const store = new FakeStore();
  const generate = createGenerationHandler("generate", {
    store,
    provider: recordingProvider(JSON.stringify(fakeDesign(["small"]))),
  });
  const edit = createGenerationHandler("edit", {
    store,
    provider: recordingProvider(JSON.stringify(fakeDesign(["small"]))),
  });

  const cases: { name: string; handler: Handler; body: unknown }[] = [
    { name: "empty prompt", handler: generate, body: { prompt: "", sizes: ["small"] } },
    { name: "blank prompt", handler: generate, body: { prompt: "   ", sizes: ["small"] } },
    { name: "long prompt", handler: generate, body: { prompt: "x".repeat(501), sizes: ["small"] } },
    { name: "bad size", handler: generate, body: { prompt: "a widget", sizes: ["huge"] } },
    { name: "duplicate sizes", handler: generate, body: { prompt: "a widget", sizes: ["small", "small"] } },
  ];

  for (const item of cases) {
    const response = await item.handler(makeRequest(item.body));
    assert.equal(response.status, 400, item.name);
  }

  const response = await edit(makeRequest({
    prompt: "make it darker",
    sizes: ["small"],
    current: { version: 1, name: "", layouts: {} },
  }));
  assert.equal(response.status, 400);
  const payload = await response.json() as { error?: string; issues?: unknown[] };
  assert.equal(payload.error, "invalid_design");
  assert.ok(Array.isArray(payload.issues) && payload.issues.length > 0);
});

Deno.test("returns 402 when the account has no credits", async () => {
  const store = new FakeStore({
    credit: { ok: false, reason: "out_of_credits", retryAfterSeconds: null, usageId: null },
  });
  const handler = createGenerationHandler("generate", { store, provider: recordingProvider("{}") });
  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 402);
  assert.deepEqual(await response.json(), { error: "out_of_credits" });
  assert.equal(store.consumeCalls.length, 1);
});

Deno.test("returns 429 with retry_after when rate limited", async () => {
  const store = new FakeStore({
    credit: { ok: false, reason: "rate_limited", retryAfterSeconds: 17, usageId: null },
  });
  const handler = createGenerationHandler("generate", { store, provider: recordingProvider("{}") });
  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 429);
  assert.deepEqual(await response.json(), { error: "rate_limited", retry_after: 17 });
});

Deno.test("returns 503 when no provider is configured", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", { store, env: () => undefined });
  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { error: "provider_not_configured" });
  assert.equal(store.consumeCalls.length, 0);
});

Deno.test("streams events and ends with a valid design", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", {
    store,
    env: (name) => (name === "SILL_PROVIDER" ? "fake" : undefined),
  });

  const response = await handler(makeRequest({ prompt: "a tiny widget", sizes: ["small"] }));
  assert.equal(response.status, 200);
  assert.match(response.headers.get("Content-Type") ?? "", /text\/event-stream/);

  const events = parseSse(await response.text());
  const last = events.at(-1);
  assert.equal(last?.event, "done");
  assert.equal(last?.data.type, "done");
  if (last?.data.type === "done") {
    assert.equal(last.data.ok, true);
    assert.equal(check(last.data.design).ok, true);
  }

  assert.deepEqual(store.consumeCalls, [{ userId: USER_ID, kind: "generate" }]);
  assert.deepEqual(store.usageMarks, [{ usageId: 1, ok: true }]);
  assert.equal(store.refunds.length, 0);
});

Deno.test("refunds the credit when generation fails before any output", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", { store, provider: failingProvider() });

  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 200);

  const events = parseSse(await response.text());
  assert.equal(events.at(-1)?.event, "error");
  assert.deepEqual(store.refunds, [USER_ID]);
  assert.deepEqual(store.usageMarks, [{ usageId: 1, ok: false }]);
});

Deno.test("edit mode sends the current design to the provider", async () => {
  const current = fakeDesign(["small"]);
  const provider = recordingProvider(JSON.stringify(current));
  const store = new FakeStore();
  const handler = createGenerationHandler("edit", { store, provider });

  const response = await handler(makeRequest({
    prompt: "make it darker",
    sizes: ["small"],
    current,
  }));
  assert.equal(response.status, 200);

  const events = parseSse(await response.text());
  assert.equal(events.at(-1)?.event, "done");

  assert.equal(provider.requests.length, 1);
  const message = provider.requests[0].messages[0]?.content ?? "";
  assert.match(message, /Current design:/);
  assert.match(message, /Fake widget/);
  assert.match(message, /make it darker/);
  assert.deepEqual(store.consumeCalls, [{ userId: USER_ID, kind: "edit" }]);
});
