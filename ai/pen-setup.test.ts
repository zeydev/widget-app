import assert from "node:assert/strict";
import { test } from "node:test";
import { check } from "../lang/checker.ts";
import { buildRequest, type GenerateEvent, type Provider, type StreamRequest } from "./generate.ts";
import { combinedSetup, setupPrompt } from "./pen-setup.ts";
import { generateWithPen, missingFacts, type PenBox, type PenDrawn, type PenJob } from "./pen.ts";

const NOW = new Date("2026-12-31T09:00:00Z");
const answer = {
  setup: { name: "Books", data: { goal: 24 }, lines: ["{{ state.read > 0 ? state.read : 0 }} of {{ data.goal }} books"], buttons: [{ label: "Read one", action: "increment", stateKey: "read" }] },
  fields: { inputs: { read: "state.read > 0 ? state.read : 0", goal: "data.goal" }, others: [{ read: 9, goal: 24 }, { read: 24, goal: 24 }], note: "books this year" },
  plan: { question: "How many books?", subject: "Books", must: [{ key: "read" }, { key: "goal" }], names: ["books"], examples: [] },
};
const kindOf = (r: StreamRequest): string => r.system.startsWith("Prepare one Sill widget.") ? "setup" : r.system.startsWith("You prepare the numbers") ? "fields" : r.system.startsWith("You read a request") ? "plan" : r.system.startsWith("You are a demanding design critic") ? "critic" : r.system.startsWith("You design iPhone") ? "draw" : "layout";
const whole = { version: 1, name: "Whole", data: { goal: 24 }, palette: { ground: "#0B2A3A", ink: "#FFFFFF" }, layouts: { small: { type: "vstack", spacing: 6, alignment: "leading", background: "ground", padding: 16, frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "leading" }, children: [
  { type: "text", value: "Books", font: { size: 15, weight: "semibold" }, color: "ink" },
  { type: "text", value: "{{ state.read > 0 ? state.read : 0 }} of {{ data.goal }}", font: { size: 28, weight: "bold" }, color: "ink" },
  { type: "button", label: "Read one", symbol: "plus", action: "increment", stateKey: "read", amount: 1, frame: { height: 48 }, background: "ink", cornerRadius: 24 }] } } };

function model(setup: string = JSON.stringify(answer)) {
  const kinds: string[] = [];
  const provider: Provider = { name: "test", async *stream(request) {
    const kind = kindOf(request); kinds.push(kind);
    yield kind === "setup" ? setup : kind === "layout" ? JSON.stringify(whole) : kind === "fields" ? JSON.stringify(answer.fields) : kind === "plan" ? JSON.stringify(answer.plan) : kind === "critic" ? "NONE" : "```js\nfunction widget(d){return 1}\n```";
  } };
  return { provider, kinds };
}
const draw = async (job: PenJob): Promise<PenDrawn> => ({ pictures: [{ mediaType: "image/png", data: "AA==" }], draws: [...job.samples, ...job.hard].map((d) => ({ facts: [], taps: ["read"], boxes: [{ s: `${d["read"]} of ${d["goal"]} books`, z: 40, l: 16, r: 90, t: 60, b: 100 }] })) });
const run = async (m: ReturnType<typeof model>, drawPen: (job: PenJob) => Promise<PenDrawn | null> = draw, more = {}) => {
  const events: GenerateEvent[] = [];
  const result = await generateWithPen({ provider: m.provider, mode: "create", prompt: "Books read, tap to add", sizes: ["small"], now: NOW, combined: true, drawPen, onEvent: (e) => events.push(e), ...more });
  return { result, events, design: result.design as { name: string; pen?: { inputs: object } } };
};

test("one call prepares the data, the fields and the plan", async () => {
  const m = model(), { result, design } = await run(m);
  assert.deepEqual(m.kinds, ["setup", "draw", "critic"]);
  assert.deepEqual(design.pen!.inputs, answer.fields.inputs);
  assert.deepEqual(check(result.design, { now: NOW }).errors, []);
});

test("without the option nothing changes", async () => {
  const m = model();
  await run(m, draw, { combined: false });
  assert.deepEqual(m.kinds, ["layout", "fields", "plan", "draw", "critic"]);
});

test("each size still gets its own plan", async () => {
  const m = model();
  await run(m, draw, { sizes: ["small", "medium"] });
  assert.equal(m.kinds.filter((k) => k === "plan").length, 2);
  assert.equal(m.kinds.filter((k) => k === "setup").length, 1);
});

test("a setup that cannot be used falls back to the ordinary calls", async () => {
  const m = model("{}"), { result, events, design } = await run(m);
  assert.equal(result.ok, true);
  assert.deepEqual(m.kinds, ["setup", "layout", "fields", "plan", "draw", "critic"]);
  assert.equal(design.name, "Whole");
  assert.equal(events.some((e) => e.type === "error"), false);
});

test("reminders keep the ordinary calls", async () => {
  const m = model(JSON.stringify({ ...answer, setup: { ...answer.setup, bindings: { reminders: {} } } }));
  await run(m);
  assert.deepEqual(m.kinds, ["setup", "layout", "fields", "plan", "draw", "critic"]);
});

test("a repair drops the prepared fields and plan", async () => {
  const wrap = combinedSetup(["small"]), m = model(), p = wrap(m.provider);
  const ask = async (r: StreamRequest) => { let s = ""; for await (const c of p.stream(r)) s += c; return s; };
  await ask(buildRequest({ mode: "create", prompt: "Books", sizes: ["small"], now: NOW }));
  await ask({ system: "repair", messages: [{ role: "user", content: "Checker errors" }] });
  await ask({ system: "You prepare the numbers", messages: [{ role: "user", content: "Books" }] });
  assert.deepEqual(m.kinds, ["setup", "layout", "fields"]);
});

test("when nothing can be drawn the person gets a full layout, not the plain backup", async () => {
  const m = model(), { result, design, events } = await run(m, async () => null);
  assert.equal(result.ok, true);
  assert.equal(design.name, "Whole");
  assert.equal(design.pen, undefined);
  assert.equal(events.filter((e) => e.type === "done").length, 1);
});

test("the setup rules hold the tapping rules, the facts rule and every binding", () => {
  for (const words of ["What a tap means", "Never invent one", "### web", "### health", "kind: what sort of widget"]) assert.ok(setupPrompt().includes(words), words);
});

test("a wait may be read as a clock, and money by its sign", () => {
  const box = (s: string): PenBox & { n: string } => ({ s, z: 40, l: 0, r: 90, t: 0, b: 40, n: "A" });
  const missing = (key: string, value: unknown, words: string): number => missingFacts([box(words)], { sets: [{ [key]: value }], must: [{ key }], names: [], style: [], note: "" }).length;
  assert.equal(missing("remainingMinutes", 950, "15:50:00 left"), 0);
  assert.equal(missing("remainingMinutes", 950, "15 h 50 min left"), 0);
  assert.equal(missing("remainingMinutes", 950, "950 min left"), 0);
  assert.equal(missing("remainingMinutes", 950, "15:40 left"), 1);
  assert.equal(missing("remainingMinutes", 950, "15 h left"), 1);
  assert.equal(missing("minutesAgo", 1635, "1 day 3 hr ago"), 0);
  assert.equal(missing("spent", 950, "15:50"), 1);
  assert.equal(missing("currency", "EUR", "€420 of €600"), 0);
  assert.equal(missing("currency", "EUR", "$420"), 1);
});

test("the moment of a tap reaches the drawing as milliseconds, as on the phone", async () => {
  const timer = { ...answer, setup: { ...answer.setup, lines: ["{{ state.read == null ? \"Ready\" : 0 - minutesUntil(state.readChangedAt) }}"] }, fields: { inputs: { started: "state.read == null ? null : state.readChangedAt", ago: "state.read == null ? 0 : 0 - minutesUntil(state.readChangedAt)" }, others: [{ started: "2026-12-30T10:00:00Z", ago: 1380 }], note: "" }, plan: { ...answer.plan, must: [] } };
  const jobs: PenJob[] = [];
  await run(model(JSON.stringify(timer)), async (job) => { jobs.push(job); return draw(job); });
  const seen = jobs[0]!.samples.map((s) => s["started"]).filter((v) => v !== null);
  assert.ok(seen.length > 0 && seen.every((v) => typeof v === "number"), JSON.stringify(seen));
});
