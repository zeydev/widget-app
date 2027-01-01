// Handler tests. No network and no database: the provider and the credit
// store are injected.

import assert from "node:assert/strict";
import type { GenerateEvent, Provider, StreamRequest } from "../../../ai/generate.ts";
import { check } from "../../../lang/checker.ts";
import { createGenerationHandler, createSupabaseStore } from "./generation.ts";
import type { Caller, CreditResult, GenerationKind, GenerationStore } from "./generation.ts";
import { fakeDesign } from "./providers.ts";
import streamContract from "./fixtures/stream-contract.json" with { type: "json" };

// Committed stream-event contract (see fixtures/stream-contract.json).
// Pinned clock keeps the checked result deterministic.
type SequenceName = "success" | "failureBeforeOutput" | "error";

type StreamContract = {
  description: string;
  eventShapes: Record<string, string[]>;
  checkedResultShape: string[];
  issueShape: string[];
  sequences: Record<SequenceName, GenerateEvent[]>;
};

const contract = streamContract as unknown as StreamContract;
const CONTRACT_NOW = () => new Date("2026-01-15T12:00:00.000Z");

const USER_ID = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa";
const DEFAULT_CALLER: Caller = { id: USER_ID };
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
  readonly previews: boolean[] = [];
  readonly released: number[] = [];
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

  async hasActivePlan(userId: string): Promise<boolean> {
    return userId === USER_ID;
  }

  async consumeCredit(userId: string, kind: GenerationKind, preview: boolean): Promise<CreditResult> {
    this.previews.push(preview);
    this.consumeCalls.push({ userId, kind });
    return this.credit;
  }

  async refundCredit(userId: string): Promise<void> {
    this.refunds.push(userId);
  }

  async markUsage(usageId: number, ok: boolean, releasePreview: boolean): Promise<void> {
    if (releasePreview) this.released.push(usageId);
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

function chunkProvider(chunks: string[]): Provider {
  return {
    name: "chunks",
    async *stream(request) {
      for (const chunk of chunks) {
        if (request.signal?.aborted) return;
        yield chunk;
      }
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

/**
 * Asserts the emitted SSE blocks match one contract sequence exactly:
 * payloads and ordering (deepEqual, so no extra fields or events), the
 * SSE event name mirroring each payload type, and the field names of
 * every event and nested checked/repair shape in the fixture.
 */
function assertStreamContract(all: SseEvent[], expected: GenerateEvent[]): void {
  // Steps describe the work in words. The app shows them and never depends on them.
  const events = all.filter((item) => (item.event as string) !== "step");
  // The reason in brackets after "no prose or fences." is the JSON parser's own wording.
  const fixed = JSON.parse(JSON.stringify(events.map((item) => item.data)).replace(/(no prose or fences\.) \((?:[^"\\]|\\.)*\)"/g, '$1"'));
  assert.deepEqual(fixed, expected);
  assert.deepEqual(events.map((item) => item.event), expected.map((item) => item.type));

  for (const { event, data } of events) {
    assert.equal(event, data.type);
    assert.deepEqual(
      Object.keys(data).sort(),
      [...(contract.eventShapes[data.type] ?? [])].sort(),
      `fields of ${data.type}`,
    );
    if (data.type === "checked") {
      assert.deepEqual(Object.keys(data.result).sort(), [...contract.checkedResultShape].sort());
      for (const issue of [...data.result.errors, ...data.result.warnings]) {
        assert.deepEqual(Object.keys(issue).sort(), [...contract.issueShape].sort());
      }
    }
    if (data.type === "repair") {
      for (const issue of data.errors) {
        assert.deepEqual(Object.keys(issue).sort(), [...contract.issueShape].sort());
      }
    }
  }
}

type Handler = ReturnType<typeof createGenerationHandler>;

Deno.test("rejects a request without a bearer token", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", { store, provider: recordingProvider("{}") });
  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }, null));
  assert.equal(response.status, 401);
});

Deno.test("rejects a token with no user", async () => {
  const store = new FakeStore({ caller: null });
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

Deno.test("the store accepts an anonymous device session", async () => {
  const admin = {
    auth: { getUser: async () => ({ data: { user: { id: USER_ID, is_anonymous: true } }, error: null }) },
  };
  const store = createSupabaseStore(admin as unknown as Parameters<typeof createSupabaseStore>[0]);
  assert.deepEqual(await store.authenticate("token"), { id: USER_ID.toLowerCase() });
});

Deno.test("the entitlement query scopes the active view to this user and the internal premium tier", async () => {
  for (const row of [null, { is_active: false }, { is_active: true }]) {
    const filters: Record<string, string> = {};
    const query = {
      from(name: string) { assert.equal(name, "user_entitlements_active"); return this; },
      select(fields: string) { assert.equal(fields, "is_active"); return this; },
      eq(key: string, value: string) { filters[key] = value; return this; },
      maybeSingle: async () => ({ data: row, error: null }),
    };
    const store = createSupabaseStore(query as unknown as Parameters<typeof createSupabaseStore>[0]);
    assert.equal(await store.hasActivePlan(USER_ID), row?.is_active === true);
    assert.deepEqual(filters, { user_id: USER_ID, entitlement_id: "premium" });
  }
});

for (const kind of ["generate", "edit"] as const) {
  Deno.test(`${kind} requires the authenticated customer's plan before spending a credit or calling a model`, async () => {
    const body = {
      prompt: "a widget", sizes: ["small"], current: fakeDesign(["small"]),
      user_id: USER_ID, isPremium: true, entitlement: "sill_pro", sandbox: true,
    };
    const store = new FakeStore({ caller: { id: "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb" } });
    const provider = recordingProvider("{}");
    const handler = createGenerationHandler(kind, { store, provider });
    const denied = await handler(makeRequest(body));
    assert.equal(denied.status, 403);
    assert.deepEqual(await denied.json(), { error: "subscription_required" });

    store.hasActivePlan = async () => { throw new Error("database unavailable"); };
    const unavailable = await handler(makeRequest(body));
    assert.equal(unavailable.status, 503);
    assert.deepEqual(await unavailable.json(), { error: "entitlement_unavailable" });
    assert.equal(store.consumeCalls.length, 0);
    assert.equal(provider.requests.length, 0);
  });
}

Deno.test("only onboarding can reserve a first widget and edits without a plan", async () => {
  const store = new FakeStore();
  store.hasActivePlan = async () => false;
  const body = { prompt: "a widget", sizes: ["small"], onboardingPreview: true };
  for (const kind of ["generate", "edit"] as const) {
    const handler = createGenerationHandler(kind, {
      store, env: name => name === "SILL_PROVIDER" ? "fake" : undefined,
    });
    const response = await handler(makeRequest({ ...body, current: fakeDesign(["small"]) }));
    assert.equal(response.status, 200);
    const last = parseSse(await response.text()).at(-1)?.data;
    assert.ok(last?.type === "done" && last.ok);
  }
  assert.deepEqual(store.previews, [true, true]);
  assert.deepEqual(store.released, []);
  const failure = createGenerationHandler("generate", { store, provider: failingProvider() });
  await (await failure(makeRequest(body))).text();
  assert.deepEqual(store.released, [1]);
  assert.deepEqual(store.refunds, []);
});

Deno.test("claiming onboarding never bypasses server limits or replaces paid credits", async () => {
  const provider = recordingProvider("{}");
  const store = new FakeStore({ credit: { ok: false, reason: "subscription_required", usageId: null, retryAfterSeconds: null } });
  const handler = createGenerationHandler("generate", { store, provider });
  const body = { prompt: "clock", sizes: ["small"], onboardingPreview: true };
  assert.equal((await handler(makeRequest(body))).status, 402);
  store.hasActivePlan = async () => false;
  assert.equal((await handler(makeRequest(body))).status, 403);
  assert.equal((await handler(makeRequest({ ...body, onboardingPreview: "true" }))).status, 403);
  assert.deepEqual(store.previews, [false, true]);
  assert.equal(provider.requests.length, 0);
});

Deno.test("large drawings remain editable without expanding the ordinary request allowance", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("edit", { store, provider: recordingProvider(JSON.stringify(fakeDesign(["small"]))) });
  const drawing = "function widget(d){} //" + "\u65e5".repeat(48000);
  const current = { ...fakeDesign(["small", "medium"]), pen: { inputs: {}, samples: [{}], code: { small: drawing, medium: drawing } } };
  const body = { prompt: "Make it blue", sizes: ["small"], current };
  assert.ok(new TextEncoder().encode(JSON.stringify(body)).length > 256 * 1024);
  const response = await handler(makeRequest(body));
  assert.equal(response.status, 200);
  await response.text();
  for (const padding of [300_000, 2_100_000]) {
    assert.equal((await handler(makeRequest({ ...body, padding: "x".repeat(padding) }))).status, 413);
  }
  assert.equal(store.consumeCalls.length, 1);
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

Deno.test("sample choice skips live preparation and produces a visibly labeled static widget", async () => {
  const store = new FakeStore();
  const model = recordingProvider(JSON.stringify(fakeDesign(["small"])).replaceAll("Fake widget", "Sample data"));
  let lookups = 0;
  const provider = { ...model, respond: async () => { lookups++; return { text: "none", calls: [] }; } };
  const handler = createGenerationHandler("generate", { store, provider, connectors: null });
  const body = { prompt: "My Todoist tasks", sizes: ["small"], canAsk: true, supports: ["connectorCards", "pen"],
    answers: [{ question: "Connect Todoist?", answer: "Use sample data", sampleConnectorId: "todoist" }] };
  const result = parseSse(await (await handler(makeRequest(body))).text()).at(-1)?.data;
  assert.equal(lookups, 0);
  assert.ok(result?.type === "done" && result.ok);
  assert.match(JSON.stringify(result.design), /Sample data/);
  assert.equal(store.consumeCalls.length - store.refunds.length, 1);
});

Deno.test("free previews and paid onboarding never consult private apps, even with conflicting capabilities", async () => {
  for (const mode of ["free", "paid", "replay"]) {
    const store = new FakeStore();
    store.hasActivePlan = async () => mode !== "free";
    const accesses: string[] = [];
    const connectors = {
      urls: {}, service: {
        tools: async () => { accesses.push("tools"); return []; },
        library: async () => { accesses.push("library"); return []; },
      },
    } as unknown as import("./connector-env.ts").ConnectorEnv;
    const provider = {
      ...recordingProvider(JSON.stringify(fakeDesign(["small"]))),
      respond: async () => ({ text: "", calls: [{ callId: "1", name: "finish_data", arguments: JSON.stringify({
        facts: [{ need: "tasks", from: "missing", ref: "connect:todoist" }],
      }) }] }),
    };
    const handler = createGenerationHandler("generate", { store, provider, connectors });
    const body = { prompt: "My Todoist tasks", sizes: ["small"], canAsk: true,
      onboardingPreview: mode !== "replay", supports: mode === "replay" ? ["connectorCards", "noConnectors"] : ["connectorCards"] };
    const result = parseSse(await (await handler(makeRequest(body))).text()).at(-1)?.data;
    assert.deepEqual(accesses, [], mode);
    assert.ok(result?.type === "ask" && !result.connectorId && result.question.includes("instead"), mode);
    assert.deepEqual(store.refunds, mode === "free" ? [] : [USER_ID]);
    assert.deepEqual(store.released, mode === "free" ? [1] : []);
  }
});

Deno.test("connector pause refunds before design and a verified connection resumes one build", async () => {
  const store = new FakeStore();
  const model = recordingProvider(JSON.stringify(fakeDesign(["small"])));
  let connected = false;
  const provider = {
    ...model,
    respond: async () => connected ? { text: "none", calls: [] } : {
      text: "", calls: [{ callId: "1", name: "finish_data", arguments: JSON.stringify({
        facts: [{ need: "tasks", from: "missing", ref: "connect:todoist" }],
      }) }],
    },
  };
  const owners: string[] = [];
  const connectors = {
    urls: {}, service: {
      tools: async () => [],
      library: async (id: string) => {
        owners.push(id);
        return [{ id: "todoist", name: "Todoist", kind: "ready" }];
      },
    },
  } as unknown as import("./connector-env.ts").ConnectorEnv;
  const handler = createGenerationHandler("generate", { store, provider, connectors });
  const body = { prompt: "My Todoist tasks", sizes: ["small"], canAsk: true, supports: ["connectorCards"] };
  const ask = parseSse(await (await handler(makeRequest(body))).text()).at(-1)?.data;
  assert.deepEqual(ask, { type: "ask", question: "Connect Todoist?", connectorId: "todoist", options: ["Use sample data"] });
  assert.deepEqual(owners, [USER_ID]);
  assert.equal(model.requests.length, 0);
  assert.deepEqual(store.refunds, [USER_ID]);
  connected = true;
  const response = await handler(makeRequest({ ...body, answers: [{ question: "Connect Todoist?", answer: "Todoist connected" }] }));
  assert.equal(parseSse(await response.text()).at(-1)?.event, "done");
  assert.equal(model.requests.length, 1);
  assert.equal(store.consumeCalls.length - store.refunds.length, 1);
});

Deno.test("a question ends the stream, costs nothing, and its answer builds the widget", async () => {
  const store = new FakeStore();
  const inputs: string[] = [];
  const provider = {
    ...recordingProvider(JSON.stringify(fakeDesign(["small"]))),
    respond: async (request: { input: unknown; tools: { name: string }[] }) => {
      inputs.push(JSON.stringify(request.input));
      const canAsk = request.tools.some((tool) => tool.name === "ask_user");
      return canAsk && !inputs.at(-1)!.includes("Lakers")
        ? { text: "", calls: [{ callId: "c", name: "ask_user", arguments: JSON.stringify({ question: "Which team?", options: ["Lakers", "Ginebra"] }) }] }
        : { text: "none", calls: [] };
    },
  } as unknown as Provider;
  const handler = createGenerationHandler("generate", { store, provider, connectors: null });
  const body = { prompt: "my team", sizes: ["small"], canAsk: true };

  const asked = parseSse(await (await handler(makeRequest(body))).text());
  assert.deepEqual(asked.at(-1)?.data, { type: "ask", question: "Which team?", options: ["Lakers", "Ginebra"] });
  assert.deepEqual(store.refunds, [USER_ID]);

  const built = parseSse(await (await handler(makeRequest({ ...body, answers: [{ question: "Which team?", answer: "Lakers" }] }))).text());
  assert.equal(built.at(-1)?.event, "done");
  assert.equal(store.refunds.length, 1);

  // A clarification releases the free slot instead of minting a paid credit.
  store.hasActivePlan = async () => false;
  const preview = { ...body, onboardingPreview: true };
  const question = parseSse(await (await handler(makeRequest(preview))).text());
  assert.equal(question.at(-1)?.event, "ask");
  assert.deepEqual(store.released, [1]);
  const answer = { ...preview, answers: [{ question: "Which team?", answer: "Lakers" }] };
  const result = parseSse(await (await handler(makeRequest(answer))).text()).at(-1)?.data;
  assert.ok(result?.type === "done" && result.ok);
  assert.deepEqual(store.released, [1]);
  assert.deepEqual(store.refunds, [USER_ID]);
});

Deno.test("edit adds a rectangle to a square and refunds a duplicate request", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("edit", {
    store, env: name => name === "SILL_PROVIDER" ? "fake" : undefined,
  });
  const current = { ...fakeDesign(["small"]), name: "My square" };
  const prompt = "can you generate another one that's rectangle";
  const response = await handler(makeRequest({ prompt, sizes: ["small"], current }));
  const done = parseSse(await response.text()).at(-1)?.data;
  assert.equal(done?.type, "done");
  if (done?.type !== "done") throw new Error("No design");
  assert.deepEqual(done.design, { ...fakeDesign(["small", "medium"]), name: current.name });
  assert.equal(store.refunds.length, 0);
  const duplicate = await handler(makeRequest({ prompt, sizes: ["small", "medium"], current: done.design }));
  assert.equal(parseSse(await duplicate.text()).at(-1)?.event, "done");
  assert.equal(store.refunds.length, 1);

  store.hasActivePlan = async () => false;
  const preview = await handler(makeRequest({
    prompt, sizes: ["small", "medium"], current: done.design, onboardingPreview: true,
  }));
  assert.equal(parseSse(await preview.text()).at(-1)?.event, "done");
  assert.deepEqual(store.released, [1]);
  assert.deepEqual(store.refunds, [USER_ID]);
});

Deno.test("an edit adds Extra Large only when the app says it can read it", async () => {
  const current = fakeDesign(["small"]);
  const sizesAfter = async (supports: string[]) => {
    const handler = createGenerationHandler("edit", {
      store: new FakeStore(), env: name => name === "SILL_PROVIDER" ? "fake" : undefined,
    });
    const response = await handler(makeRequest({ prompt: "add an extra large version", sizes: ["small"], current, supports }));
    const done = parseSse(await response.text()).at(-1)?.data;
    if (done?.type !== "done") throw new Error("No design");
    return Object.keys((done.design as { layouts: object }).layouts).sort();
  };
  assert.deepEqual(await sizesAfter(["extraLarge"]), ["extraLarge", "small"]);
  assert.deepEqual(await sizesAfter([]), ["small"]);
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
  const rawContent = provider.requests[0].messages[0]?.content ?? "";
  const message =
    typeof rawContent === "string"
      ? rawContent
      : rawContent
          .filter((part) => part.type === "text")
          .map((part) => part.text)
          .join("");
  assert.match(message, /Current design:/);
  assert.match(message, /Fake widget/);
  assert.match(message, /make it darker/);
  assert.deepEqual(store.consumeCalls, [{ userId: USER_ID, kind: "edit" }]);
});

Deno.test("stream contract: success sequence ends in done", async () => {
  const designText = JSON.stringify(fakeDesign(["small"]));
  const third = Math.ceil(designText.length / 3);
  const provider = chunkProvider([
    designText.slice(0, third),
    designText.slice(third, third * 2),
    designText.slice(third * 2),
  ]);
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", { store, provider, now: CONTRACT_NOW });

  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 200);
  assert.match(response.headers.get("Content-Type") ?? "", /text\/event-stream/);

  const events = parseSse(await response.text());
  assertStreamContract(events, contract.sequences.success);
  assert.deepEqual(
    events.map((item) => item.event),
    ["delta", "partial", "delta", "partial", "delta", "partial", "checked", "done"],
  );
  assert.equal(events.at(-1)?.data.type, "done");

  assert.deepEqual(store.consumeCalls, [{ userId: USER_ID, kind: "generate" }]);
  assert.deepEqual(store.usageMarks, [{ usageId: 1, ok: true }]);
  assert.equal(store.refunds.length, 0);
});

Deno.test("stream contract: failure before output is a single error event", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", {
    store,
    provider: failingProvider(),
    now: CONTRACT_NOW,
  });

  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 200);

  const events = parseSse(await response.text());
  assertStreamContract(events, contract.sequences.failureBeforeOutput);
  assert.equal(events.length, 1);
  assert.equal(events.at(-1)?.event, "error");
  assert.equal(events.at(-1)?.data.type, "error");

  assert.deepEqual(store.refunds, [USER_ID]);
  assert.deepEqual(store.usageMarks, [{ usageId: 1, ok: false }]);
});

Deno.test("stream contract: non-JSON output ends in error after repair attempts", async () => {
  const store = new FakeStore();
  const handler = createGenerationHandler("generate", {
    store,
    provider: recordingProvider("nope"),
    now: CONTRACT_NOW,
  });

  const response = await handler(makeRequest({ prompt: "a widget", sizes: ["small"] }));
  assert.equal(response.status, 200);

  const events = parseSse(await response.text());
  assertStreamContract(events, contract.sequences.error);
  // Steps only describe the work in words, so they are not part of the order.
  assert.deepEqual(events.map((item) => item.event).filter((name) => name !== "step"), [
    "delta",
    "repair",
    "delta",
    "repair",
    "delta",
    "repair",
    "delta",
    "repair",
    "delta",
    "error",
  ]);
  assert.equal(events.at(-1)?.data.type, "error");

  // Output was produced, so the credit is not refunded.
  assert.equal(store.refunds.length, 0);
  assert.deepEqual(store.usageMarks, [{ usageId: 1, ok: false }]);
});
