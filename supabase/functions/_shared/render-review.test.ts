// The stream asks for pictures and `render-back` answers it. Both run against
// one in-memory table here, the way two servers share the real one.

import assert from "node:assert/strict";
import type { Provider, StreamRequest } from "../../../ai/generate.ts";
import { createGenerationHandler, type GenerationStore } from "./generation.ts";
import { fakeDesign } from "./providers.ts";
import { createRenderBackHandler, phonePen, type RenderAnswer, type RenderStore } from "./render-review.ts";

const OWNER = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa";
const OTHER = "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb";
const IMAGE = { size: "small", dark: false, mediaType: "image/png", data: "iVBORw0KGgo=" };

function renderTable(): RenderStore & { rows: Map<string, { userId: string; images: RenderAnswer | null }>; opened: number } {
  const rows = new Map<string, { userId: string; images: RenderAnswer | null }>();
  return {
    rows,
    opened: 0,
    async open(userId) {
      this.opened += 1;
      const id = crypto.randomUUID();
      rows.set(id, { userId, images: null });
      return id;
    },
    async read(id) {
      return rows.get(id)?.images ?? null;
    },
    async save(userId, id, images) {
      const row = rows.get(id);
      if (!row || row.userId !== userId || row.images) return false;
      row.images = images;
      return true;
    },
    async close(id) {
      rows.delete(id);
    },
  };
}

Deno.test("an expired drawing closes its wait even during registration", async () => {
  const store = renderTable(), deadline = new AbortController();
  const draw = phonePen({
    userId: OWNER, store, signal: new AbortController().signal,
    send: () => assert.fail("expired drawing was sent"),
  });
  const job = { size: "small" as const, samples: [{}], code: "", hard: [], lists: false };
  const pending = draw(job, deadline.signal);
  deadline.abort();
  assert.equal(await pending, null);
  assert.equal(store.rows.size, 0);
  assert.equal(await draw(job, deadline.signal), null);
  assert.equal(store.opened, 1);
});

const authenticate = async (token: string) => token === "owner" ? { id: OWNER } : token === "other" ? { id: OTHER } : null;

function generationStore(renders?: RenderStore): GenerationStore {
  return {
    authenticate,
    hasActivePlan: async () => true,
    consumeCredit: async () => ({ ok: true, reason: null, retryAfterSeconds: null, usageId: 1 }),
    refundCredit: async () => {},
    markUsage: async () => {},
    renders,
  };
}

/** Drafts a design, then says the pictures look right. */
function reviewingProvider(): Provider & { requests: StreamRequest[] } {
  const requests: StreamRequest[] = [];
  return {
    name: "reviewing",
    requests,
    async *stream(request) {
      requests.push(request);
      yield requests.length === 1 ? JSON.stringify(fakeDesign(["small"])) : '{"keep":true}';
    },
  };
}

const post = (path: string, body: unknown, token = "owner"): Request =>
  new Request(`http://localhost/${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
    body: JSON.stringify(body),
  });

type Event = { type: string; id?: string; design?: unknown; ok?: boolean; pen?: { size: string; code: string; samples: unknown[]; hard: unknown[] } };

/** Reads the stream as the app does, answering each request for pictures. */
async function follow(response: Response, answer: (event: Event) => Promise<void>): Promise<Event[]> {
  const events: Event[] = [];
  let rest = "";
  const decoder = new TextDecoder();
  for await (const chunk of response.body!) {
    rest += decoder.decode(chunk, { stream: true });
    const blocks = rest.split("\n\n");
    rest = blocks.pop()!;
    for (const block of blocks) {
      const event = JSON.parse(block.split("\n").find((line) => line.startsWith("data: "))!.slice(6)) as Event;
      events.push(event);
      if (event.type === "render-request" || event.type === "pen-request") await answer(event);
    }
  }
  return events;
}

const hasPictures = (request: StreamRequest | undefined): boolean => JSON.stringify(request?.messages ?? []).includes(IMAGE.data);
const BODY = { prompt: "a countdown", sizes: ["small"], supports: ["renders"] };

Deno.test("the phone's pictures reach the review and nothing stays behind", async () => {
  const renders = renderTable();
  const provider = reviewingProvider();
  const generate = createGenerationHandler("generate", { store: generationStore(renders), provider, connectors: null, renderWait: { timeoutMs: 5000, pollMs: 1 } });
  const renderBack = createRenderBackHandler({ authenticate, store: renders });

  const events = await follow(await generate(post("generate-widget", BODY)), async (event) => {
    assert.equal((await renderBack(post("render-back", { id: event.id, images: [IMAGE] }))).status, 200);
  });

  assert.equal(events.at(-1)?.type, "done");
  assert.ok(renders.opened > 0);
  assert.ok(provider.requests.some(hasPictures), "the reviewer saw the picture");
  assert.equal(renders.rows.size, 0);
});

Deno.test("a phone that never answers is asked once and still gets its widget", async () => {
  const renders = renderTable();
  const provider = reviewingProvider();
  const generate = createGenerationHandler("generate", { store: generationStore(renders), provider, connectors: null, renderWait: { timeoutMs: 20, pollMs: 1 } });
  const events = await follow(await generate(post("generate-widget", BODY)), async () => {});
  assert.equal(events.at(-1)?.type, "done");
  assert.equal(events.at(-1)?.ok, true);
  assert.equal(renders.opened, 1);
  assert.equal(renders.rows.size, 0);
  assert.ok(!provider.requests.some(hasPictures));
});

Deno.test("a phone that cannot draw the design says so and is not waited for", async () => {
  const renders = renderTable();
  const generate = createGenerationHandler("generate", { store: generationStore(renders), provider: reviewingProvider(), connectors: null, renderWait: { timeoutMs: 60_000, pollMs: 1 } });
  const renderBack = createRenderBackHandler({ authenticate, store: renders });
  const events = await follow(await generate(post("generate-widget", BODY)), async (event) => {
    assert.equal((await renderBack(post("render-back", { id: event.id, images: [] }))).status, 200);
  });
  assert.equal(events.at(-1)?.type, "done");
});

Deno.test("a broken picture table never costs the widget", async () => {
  const renders = { ...renderTable(), open: async () => { throw new Error("down"); } } as unknown as RenderStore;
  const generate = createGenerationHandler("generate", { store: generationStore(renders), provider: reviewingProvider(), connectors: null });
  const events = await follow(await generate(post("generate-widget", BODY)), async () => {});
  assert.equal(events.at(-1)?.type, "done");
});

Deno.test("an app that cannot draw is never asked", async () => {
  const renders = renderTable();
  const generate = createGenerationHandler("generate", { store: generationStore(renders), provider: reviewingProvider(), connectors: null });
  const events = await follow(await generate(post("generate-widget", { ...BODY, supports: ["fonts"] })), async () => {});
  assert.equal(events.at(-1)?.type, "done");
  assert.equal(renders.opened, 0);
});

Deno.test("a drawing is run by the phone and its report shapes the widget", async () => {
  const renders = renderTable(), asked: string[] = [], code = "function widget(d){return card(170,{})}";
  const provider: Provider = {
    name: "pen",
    async *stream({ system }) {
      if (system.startsWith("You prepare the numbers")) yield JSON.stringify({ inputs: { year: "date.year" }, others: [{ year: 2030 }], note: "" });
      else if (system.startsWith("You read a request")) yield "{}";
      else if (system.startsWith("You are a demanding")) yield "NONE";
      else if (system.startsWith("You design iPhone Home Screen widgets. Each")) yield "```js\n" + code + "\n```";
      else yield JSON.stringify(fakeDesign(["small"]));
    },
  };
  const generate = createGenerationHandler("generate", { store: generationStore(renders), provider, connectors: null, renderWait: { timeoutMs: 5000, pollMs: 1 } });
  const renderBack = createRenderBackHandler({ authenticate, store: renders });
  const answer = async (event: Event) => {
    asked.push(event.type);
    const draws = [...event.pen!.samples, ...event.pen!.hard].map(() => ({ facts: [], boxes: [], taps: [] }));
    assert.equal((await renderBack(post("render-back", { id: event.id, images: [IMAGE], report: { draws: "no" } }))).status, 400);
    assert.equal((await renderBack(post("render-back", { id: event.id, images: [IMAGE], report: { fit: { a: 1 }, draws } }))).status, 200);
  };
  const events = await follow(await generate(post("generate-widget", { ...BODY, supports: ["renders", "pen"] })), answer);
  const design = events.at(-1)?.design as { pen?: { code: { small?: string }; fit?: unknown } };
  assert.equal(design.pen?.code.small, code);
  assert.deepEqual(design.pen?.fit, { small: { a: 1 } });
  assert.ok(asked.length > 0 && asked.every((type) => type === "pen-request"));
  assert.equal(renders.rows.size, 0);
});

Deno.test("leaving while the phone draws still keeps the ordinary widget", async () => {
  const renders = renderTable(), saved: { type: string; design?: unknown; ok?: boolean }[][] = [];
  const builds = {
    save: async (_user: string, _build: string, events: unknown[], seconds: number) => {
      if (seconds === 0) saved.push(events as typeof saved[number]);
      return true;
    },
    stopped: async () => false,
  };
  const provider: Provider = {
    name: "pen",
    async *stream({ system }) {
      if (system.startsWith("You prepare the numbers")) yield JSON.stringify({ inputs: { year: "date.year" }, others: [{ year: 2030 }], note: "" });
      else if (system.startsWith("You read a request")) yield "{}";
      else if (system.startsWith("You design iPhone Home Screen widgets. Each")) yield "```js\nfunction widget(d){return card(170,{})}\n```";
      else yield JSON.stringify(fakeDesign(["small"]));
    },
  };
  const generate = createGenerationHandler("generate", {
    store: { ...generationStore(renders), builds }, provider, connectors: null, env: () => undefined, renderWait: { timeoutMs: 60_000, pollMs: 1 },
  });
  const response = await generate(post("generate-widget", { ...BODY, supports: ["renders", "pen"], buildID: crypto.randomUUID() }));
  const reader = response.body!.getReader(), decoder = new TextDecoder();
  let text = "";
  while (!text.includes("event: pen-request")) {
    const { done, value } = await reader.read();
    assert.equal(done, false, text);
    text += decoder.decode(value, { stream: true });
  }
  await reader.cancel();
  for (let i = 0; i < 200 && saved.length === 0; i++) await new Promise((resolve) => setTimeout(resolve, 5));
  const last = saved[0]?.at(-1);
  assert.equal(last?.type, "done");
  assert.equal(last?.ok, true);
  assert.equal((last?.design as { pen?: unknown }).pen, undefined);
  assert.equal(renders.rows.size, 0);
});

Deno.test("render-back takes only the owner's pictures, once, for an open wait", async () => {
  const renders = renderTable();
  const handler = createRenderBackHandler({ authenticate, store: renders });
  const id = await renders.open(OWNER);
  const status = async (body: unknown, token?: string) => (await handler(post("render-back", body, token))).status;

  assert.equal(await status({ id, images: [IMAGE] }, "other"), 404);
  assert.equal(await status({ id, images: [IMAGE] }, "nobody"), 401);
  assert.equal((await handler(new Request("http://localhost/render-back"))).status, 405);
  assert.equal(await status({ id: "r1", images: [IMAGE] }), 400);
  assert.equal(await status({ id, images: [{ ...IMAGE, mediaType: "text/html" }] }), 400);
  assert.equal(await status(null), 400);
  assert.equal(renders.rows.get(id)?.images, null);
  assert.equal(await status({ id, images: [IMAGE] }), 200);
  assert.equal(await status({ id, images: [IMAGE] }), 404);
  assert.equal(await status({ id: crypto.randomUUID(), images: [IMAGE] }), 404);
});

Deno.test("render-back refuses a body that is too large", async () => {
  const handler = createRenderBackHandler({ authenticate, store: renderTable() });
  const request = new Request("http://localhost/render-back", {
    method: "POST",
    headers: { Authorization: "Bearer owner" },
    body: new Uint8Array(9 * 1024 * 1024),
  });
  assert.equal((await handler(request)).status, 413);
});
