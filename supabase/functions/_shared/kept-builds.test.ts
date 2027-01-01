// A build goes on when the phone leaves, ends on Stop, and never runs past the
// server's time limit without handing over what it has.

import assert from "node:assert/strict";
import type { Provider } from "../../../ai/generate.ts";
import { keepEvent, type KeptEvent } from "../../../ai/kept-events.ts";
import { createGenerationHandler, type GenerationStore } from "./generation.ts";
import type { KeptBuildStore } from "./kept-builds.ts";
import { fakeDesign } from "./providers.ts";

const BUILD = "11111111-2222-4333-8444-555555555555";
const wait = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

class Builds implements KeptBuildStore {
  saves: { events: KeptEvent[]; seconds: number }[] = [];
  isStopped = false;
  isBroken = false;
  async save(_user: string, _build: string, events: KeptEvent[], seconds: number): Promise<boolean> {
    await Promise.resolve();
    if (this.isBroken) throw new Error("no table");
    if (this.isStopped) return false;
    this.saves.push({ events: [...events], seconds });
    return true;
  }
  async stopped(): Promise<boolean> { return this.isStopped; }
  get last() { return this.saves.at(-1); }
}

function setup(options: { buildMs?: number; text?: string[] } = {}) {
  const builds = new Builds();
  const marks: boolean[] = [];
  let refunds = 0;
  const store: GenerationStore = {
    authenticate: async () => ({ id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" }),
    hasActivePlan: async () => true,
    consumeCredit: async () => ({ ok: true, reason: null, retryAfterSeconds: null, usageId: 1 }),
    refundCredit: async () => { refunds++; },
    markUsage: async (_id, ok) => { marks.push(ok); },
    builds,
  };
  let go!: () => void;
  const ready = new Promise<void>((resolve) => { go = resolve; });
  let signal: AbortSignal | undefined;
  const provider: Provider = {
    name: "held",
    async *stream(request) {
      signal = request.signal;
      await Promise.race([ready, new Promise((_, reject) => request.signal?.addEventListener("abort", () => reject(new Error("stopped"))))]);
      yield JSON.stringify(fakeDesign(["small"]));
    },
  };
  const handler = createGenerationHandler("generate", { store, provider, connectors: null, env: () => undefined, stopPollMs: 5, buildMs: options.buildMs });
  const ask = (buildID?: string) => handler(new Request("http://localhost/generate-widget", {
    method: "POST", headers: { Authorization: "Bearer valid" }, body: JSON.stringify({ prompt: "a widget", sizes: ["small"], buildID }),
  }));
  return { builds, marks, go, ask, refunds: () => refunds, aborted: () => signal?.aborted === true };
}

/** Starts a build and hangs up once the model is at work. */
async function leave(test: ReturnType<typeof setup>, buildID?: string): Promise<void> {
  const response = await test.ask(buildID);
  await wait(20);
  await response.body!.cancel();
}

Deno.test("a build goes on after the phone leaves, and its widget is kept", async () => {
  const test = setup();
  await leave(test, BUILD);
  await wait(20);
  assert.equal(test.aborted(), false);
  assert.deepEqual(test.builds.saves[0], { events: [], seconds: 148 });
  test.go();
  await wait(50);
  assert.equal(test.builds.last?.seconds, 0);
  assert.equal(test.builds.last?.events.at(-1)?.type, "done");
  assert.deepEqual(test.marks, [true]);
});

Deno.test("an app that cannot come back still ends its build by leaving", async () => {
  const test = setup();
  await leave(test);
  await wait(20);
  assert.equal(test.aborted(), true);
  assert.equal(test.builds.saves.length, 0);
  assert.equal(test.refunds(), 1);
});

Deno.test("Stop ends a build whose phone is gone", async () => {
  const test = setup();
  await leave(test, BUILD);
  test.builds.isStopped = true;
  await wait(40);
  assert.equal(test.aborted(), true);
  assert.equal(test.refunds(), 1);
  assert.equal(test.builds.saves.length, 1);
});

Deno.test("without the table a build still works, and leaving ends it", async () => {
  const live = setup();
  live.builds.isBroken = true;
  live.go();
  assert.match(await (await live.ask(BUILD)).text(), /event: done/);

  const left = setup();
  left.builds.isBroken = true;
  await leave(left, BUILD);
  await wait(20);
  assert.equal(left.aborted(), true);
});

Deno.test("the widget is stored before the phone hears it is done", async () => {
  const test = setup();
  test.go();
  const text = await (await test.ask(BUILD)).text();
  assert.match(text, /event: done/);
  assert.equal(test.builds.last?.events.at(-1)?.type, "done");
});

Deno.test("out of time with nothing usable is an error the phone can read", async () => {
  const test = setup({ buildMs: 40 });
  const text = await (await test.ask(BUILD)).text();
  assert.match(text, /generation_failed/);
  assert.equal(test.builds.last?.events.at(-1)?.type, "error");
  assert.equal(test.refunds(), 1);
});

Deno.test("out of time during the polish hands over the design that already passed", async () => {
  const test = setup({ buildMs: 300 });
  // The same handler, but the phone never answers the request for pictures.
  const builds = test.builds;
  const store: GenerationStore = {
    authenticate: async () => ({ id: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa" }),
    hasActivePlan: async () => true,
    consumeCredit: async () => ({ ok: true, reason: null, retryAfterSeconds: null, usageId: 1 }),
    refundCredit: async () => {}, markUsage: async () => {}, builds,
    renders: { open: async () => crypto.randomUUID(), read: async () => null, save: async () => true, close: async () => {} },
  };
  const provider: Provider = { name: "quick", supportsImages: true, async *stream() { yield JSON.stringify(fakeDesign(["small"])); } };
  const handler = createGenerationHandler("generate", { store, provider, connectors: null, env: () => undefined, buildMs: 300, renderWait: { timeoutMs: 2_000, pollMs: 5 } });
  const text = await (await handler(new Request("http://localhost/generate-widget", {
    method: "POST", headers: { Authorization: "Bearer valid" },
    body: JSON.stringify({ prompt: "a widget", sizes: ["small"], buildID: BUILD, supports: ["renders"] }),
  }))).text();
  assert.match(text, /event: done/);
  assert.ok(builds.saves.some((save) => save.seconds > 0 && save.events.at(-1)?.type === "done"), "a draft is kept early");
  assert.equal(builds.last?.seconds, 0);
  await wait(50);
});

Deno.test("only what a returning phone needs is kept", () => {
  const kept: KeptEvent[] = [];
  for (const event of [
    { type: "delta", text: "x" }, { type: "step", id: "a", state: "running" }, { type: "step", id: "a", state: "done" },
    { type: "values", web: { n: 1 } }, { type: "picture", url: "https://example.com/a.jpg" }, { type: "values", web: { n: 2 } },
  ]) keepEvent(kept, event);
  assert.deepEqual(kept.map((event) => event.type), ["step", "picture", "values"]);
  assert.deepEqual(kept.at(-1)?.["web"], { n: 2 });
});
