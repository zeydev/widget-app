// The loop with a scripted model and a phone that answers what the test says.
import assert from "node:assert/strict";
import { test } from "node:test";
import { check } from "../lang/checker.ts";
import type { GenerateEvent, Provider, StreamRequest } from "./generate.ts";
import { buttonKeys, codeIn, cost, driftFaults, generateWithPen, holdsPhoto, measure, missingFacts, plainFaults, plainValue, settle, type PenBox, type PenBrief, type PenDraw, type PenDrawn, type PenJob } from "./pen.ts";
import { parsePenDrawn } from "./render-images.ts";
import { PEN_EXAMPLES, PEN_GUIDE_MD, PEN_PLANNER_MD } from "./prompts.gen.ts";

const NOW = new Date("2026-12-10T09:30:00Z");
const design = {
  version: 1, name: "Water", data: { goal: 8 }, palette: { ground: "#0B2A3A", ink: "#FFFFFF" },
  layouts: { small: { type: "vstack", spacing: 6, alignment: "leading", background: "ground", padding: 16, frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "leading" }, children: [
    { type: "text", value: "Water", font: { size: 15, weight: "semibold" }, color: "ink" },
    { type: "text", value: "{{ state.water > 0 ? state.water : 0 }} of {{ data.goal }}", font: { size: 28, weight: "bold" }, color: "ink" },
    { type: "button", symbol: "plus", action: "increment", stateKey: "water", amount: 1, frame: { width: 48, height: 48 }, background: "#FFFFFF", cornerRadius: 24 },
  ] } },
};
const box = (s: string, z = 40, more: Partial<PenBox> = {}): PenBox => ({ s, z, l: 16, r: 90, t: 60, b: 100, ...more });
const drawing = (boxes: PenBox[], more: Partial<PenDraw> = {}): PenDraw => ({ facts: [], boxes, taps: ["water"], ...more });
const CODE = "function widget(d){return card(170,{})}";

/** Answers by what it is asked: the design, the fields, the plan, the critic, the code. */
function model(over: { critic?: string[]; inputs?: string[]; code?: string[]; design?: object; colours?: string; revision?: object } = {}) {
  const asked: { kind: string; request: StreamRequest }[] = [];
  const next = (list: string[] | undefined, usual: string): string => list?.length ? (list.length > 1 ? list.shift()! : list[0]!) : usual;
  const provider: Provider = {
    name: "test",
    async *stream(request) {
      const kind = request.system.startsWith("You prepare the numbers") ? "inputs" : request.system.startsWith("You read a request") ? "plan" : request.system.startsWith("You are a demanding design critic") ? "critic" : request.system === PEN_GUIDE_MD ? "code" : "design";
      if (request.system.startsWith("Choose how to edit")) {
        asked.push({ kind: "route", request });
        yield JSON.stringify(over.revision ?? { kind: "full" });
        return;
      }
      if (request.system.startsWith("Edit only the colours")) {
        asked.push({ kind: "palette", request });
        yield over.colours ?? "{}";
        return;
      }
      asked.push({ kind, request });
      if (kind === "design") yield JSON.stringify(over.design ?? design);
      if (kind === "inputs") yield next(over.inputs, JSON.stringify({ inputs: { water: "state.water > 0 ? state.water : 0", goal: "data.goal" }, others: [{ water: 3, goal: 8 }, { water: 8, goal: 8 }], note: "glasses" }));
      if (kind === "plan") yield JSON.stringify({ question: "How much?", subject: "Water", kind: "graph", must: [{ key: "water" }, { key: "goal" }, { key: "made-up" }], names: ["water"], graphs: "cells", forms: ["headline", "panel"], hard: [{ water: 40, goal: 8 }], examples: ["knitting (small)"] });
      if (kind === "critic") yield next(over.critic, "NONE");
      if (kind === "code") yield next(over.code, "```js\n" + CODE + "\n```");
    },
  };
  return { provider, asked };
}
const good = (job: PenJob): PenDrawn => ({ fit: { a: 1 }, pictures: [{ mediaType: "image/png", data: "AA==" }], draws: [...job.samples, ...job.hard].map((d) => drawing([box(`${d["water"]} of ${d["goal"]}`), box("Water", 13, { t: 20, b: 31 })])) });
const run = async (m: ReturnType<typeof model>, drawPen: (job: PenJob) => Promise<PenDrawn | null>, more = {}) => {
  const events: GenerateEvent[] = [];
  const result = await generateWithPen({ provider: m.provider, mode: "create", prompt: "Count my glasses of water", sizes: ["small"], now: NOW, drawPen, onEvent: (e) => events.push(e), ...more });
  return { result, events, pen: (result.design as { pen?: any } | undefined)?.pen };
};

test("a clean first drawing is saved with its fields, samples and sizes", async () => {
  const m = model(), jobs: PenJob[] = [];
  const { result, events, pen } = await run(m, async (job) => { jobs.push(job); return good(job); });
  assert.equal(result.ok, true);
  assert.equal(pen.code.small, CODE);
  assert.deepEqual(pen.inputs, { water: "state.water > 0 ? state.water : 0", goal: "data.goal" });
  assert.deepEqual(pen.fit, { small: { a: 1 } });
  assert.deepEqual(pen.samples[0], { water: 0, goal: 8 });
  assert.equal(pen.samples.length, 3);
  assert.deepEqual(jobs[0]!.hard, [{ water: 40, goal: 8 }]);
  assert.equal(jobs.length, 1);
  assert.equal(events.filter((e) => e.type === "done").length, 1);
  assert.deepEqual(check(result.design, { now: NOW }).errors, []);
});

const restyle = {
  mode: "edit", combined: true, prompt: "Make the background dark green and the text white.",
  current: { ...design, pen: {
    inputs: { water: "state.water > 0 ? state.water : 0", goal: "data.goal" },
    samples: [{ water: 0, goal: 8 }, { water: 4, goal: 8 }],
    code: { small: "function widget(d){return OLD}" }, fit: { small: { old: 1 } },
  } },
};

test("restyling preserves data, button actions and samples without rebuilding the inputs", async () => {
  const m = model(), original = structuredClone(restyle.current);
  const { result, events } = await run(m, async job => good(job), restyle);
  assert.deepEqual(m.asked.map(a => a.kind), ["plan", "code", "critic"]);
  assert.deepEqual(result.design, { ...original, pen: { ...original.pen, code: { small: CODE }, fit: { small: { a: 1 } } } });
  assert.deepEqual(restyle.current, original);
  assert.equal(events.filter(e => e.type === "done").length, 1);
});

const coloured = {
  ...restyle.current,
  pen: { ...restyle.current.pen, code: { small: 'function widget(d){return card(170,{ground:"#123456",ink:"#FFFFFF"})}' } },
};

test("palette edits change only quoted colours and check the rendered result", async () => {
  const m = model({ colours: '{"#123456":"#004400"}' });
  const { result } = await run(m, async job => good(job), { ...restyle, current: coloured });
  assert.equal(result.attempts, 1, "a completed palette edit is not a zero-attempt refund");
  assert.deepEqual(m.asked.map(a => a.kind), ["palette", "critic"]);
  assert.deepEqual(result.design, { ...coloured, pen: { ...coloured.pen, fit: { small: { a: 1 } },
    code: { small: coloured.pen.code.small.replace("#123456", "#004400") } } });
});

test("a colour change on one size preserves other drawings and their fit", async () => {
  const current = {
    ...coloured, layouts: { ...design.layouts, medium: design.layouts.small },
    pen: { ...coloured.pen, code: { ...coloured.pen.code, medium: CODE }, fit: { small: { old: 1 }, medium: { z: 3 } } },
  };
  const m = model({ colours: '{"#123456":"#004400"}' });
  const { pen } = await run(m, async job => good(job), { ...restyle, current });
  assert.equal(pen.code.medium, CODE);
  assert.deepEqual(pen.fit, { small: { a: 1 }, medium: { z: 3 } });
  assert.equal(pen.code.small, coloured.pen.code.small.replace("#123456", "#004400"));
});

test("untrusted substitutions, unreadable colours and missing previews are never accepted directly", async () => {
  for (const [colours, issue] of [
    ['{"#123456":"#004400","unknown":"#000000"}', "unknown"],
    ['{"#123456":"#004400; bad()"}', "invalid"],
    ['{"#123456":"#004400"}', "contrast"],
    ['{"#123456":"#004400"}', "preview"],
  ] as const) {
    const m = model({ colours, critic: issue === "contrast" ? ["MAJOR: unreadable", "NONE"] : ["NONE"] });
    const { pen } = await run(m, async job => issue === "preview" && job.code !== CODE ? null : good(job), { ...restyle, current: coloured });
    assert.equal(pen.code.small, CODE, issue);
    assert.ok(m.asked.some(a => a.kind === "plan"));
  }
});

test("a new composition can reuse the previous inputs and controls", async () => {
  const m = model({ revision: { kind: "redraw" } });
  const { result, pen } = await run(m, async job => good(job), { ...restyle, prompt: "Try a cleaner version" });
  assert.equal(result.attempts, 1);
  assert.deepEqual(m.asked.map(a => a.kind), ["route", "plan", "code", "critic"]);
  assert.equal(pen.code.small, CODE);
  assert.deepEqual(pen.inputs, restyle.current.pen.inputs);
  assert.deepEqual((result.design as typeof design).layouts, design.layouts);
});

test("a value edit updates every sample, keeps the drawing and supports another follow-up", async () => {
  let current = restyle.current;
  for (const goal of [12, 16]) {
    const m = model({ revision: { kind: "values", changes: { goal } } });
    const { result, pen } = await run(m, async job => {
      assert.deepEqual(job.samples, [{ water: 0, goal }, { water: 4, goal }]);
      return good(job);
    }, { ...restyle, current, prompt: "Change my goal to " + goal });
    assert.deepEqual(m.asked.map(a => a.kind), ["route", "critic"]);
    assert.equal(result.attempts, 1);
    assert.deepEqual(pen.code, current.pen.code);
    current = result.design as typeof current;
    assert.equal(current.data.goal, goal);
  }
  assert.equal(restyle.current.data.goal, 8);
});

test("invalid, inferred and partially matched data replacements go through full generation", async () => {
  for (const changes of [{ goal: 2 }, { goal: 11 }, { goal: "12" }, { other: 12 }, { goal: 12, extra: 12 }, {}]) {
    const m = model({ revision: { kind: "values", changes } });
    await run(m, async job => good(job), { ...restyle, prompt: "Change my goal to 12" });
    assert.equal(m.asked[1]?.kind, "design", JSON.stringify(changes));
  }
});

test("a value edit cannot leave computed samples stale or ignore a live check", async () => {
  const original = restyle.current.pen;
  const derived = { ...original, inputs: { ...original.inputs, twice: "data.goal * 2" },
    samples: original.samples.map(sample => ({ ...sample, twice: 16 })) };
  for (const more of [
    { current: { ...design, pen: derived } },
    { extraCheck: (candidate: typeof design) => candidate.data.goal === 12 ? [{ code: "conflict" }] : [] },
  ]) {
    const m = model({ revision: { kind: "values", changes: { goal: 12 } } });
    await run(m, async job => good(job), { ...restyle, prompt: "Change my goal to 12", ...more });
    assert.equal(m.asked[1]?.kind, "design");
  }
});

test("conditional, mixed, photo and unsupported edits take the ordinary path", async () => {
  for (const more of [
    { prompt: "Make it green when the goal is reached" }, { prompt: "Make it blue and change the goal to 10" },
    { prompt: "Make the text bigger and add a button" }, { prompt: "Use a photo as the background" },
    { prompt: "Make the title bigger" }, { prompt: "Use a serif font" },
    { combined: false }, { current: design }, { current: { ...design, pen: { ...restyle.current.pen, samples: [] } } },
    { current: { ...design, pen: { ...restyle.current.pen, code: {} } } },
  ]) {
    const m = model();
    await run(m, async job => good(job), { ...restyle, ...more });
    assert.equal(m.asked.find(a => a.kind !== "route")?.kind, "design", JSON.stringify(more));
  }
});

test("failed, unchanged or untappable restyles fall back once and finish once", async () => {
  for (const failure of ["null", "same", "tap"]) {
    const m = model({ design: { ...design, palette: { ...design.palette, ground: "#004400" } }, code: failure === "same" ? ["```js\n" + restyle.current.pen.code.small + "\n```", "```js\n" + CODE + "\n```"] : undefined });
    const { events, pen } = await run(m, async job => {
      if (m.asked.some(a => a.kind === "design")) return good(job);
      if (failure === "null") return null;
      const drawn = good(job);
      if (failure === "tap") drawn.draws.forEach(d => { d.taps = []; });
      return drawn;
    }, restyle);
    assert.equal(m.asked.filter(a => a.kind === "inputs").length, 1, failure);
    assert.equal(events.filter(e => e.type === "done").length, 1);
    assert.equal(pen.code.small, CODE);
  }
});

test("another size leaves the drawings that exist alone", async () => {
  const pen = { inputs: { water: "state.water > 0 ? state.water : 0", goal: "data.goal" }, samples: [{ water: 3, goal: 8 }], code: { small: "function widget(d){return OLD}" }, fit: { small: { z: 9 } } };
  const both = { design: { ...design, layouts: { ...design.layouts, medium: design.layouts.small } } };
  const m = model(both), current = { ...design, pen }, more = { mode: "edit", prompt: "Add a medium size", current, sizes: ["small"] };
  const { pen: after } = await run(m, async (job) => { assert.equal(job.size, "medium"); return good(job); }, more);
  assert.equal(after.code.small, pen.code.small);
  assert.deepEqual(after.fit, { small: { z: 9 }, medium: { a: 1 } });
  assert.equal(after.code.medium, CODE);
  assert.equal(m.asked.some((a) => a.kind === "inputs"), false);
  assert.match(JSON.stringify(m.asked.find((a) => a.kind === "code")!.request.messages), /return OLD/);
  // A failed drawing still keeps the old ones.
  assert.equal((await run(model(both), async () => null, more)).pen.code.small, pen.code.small);
  // The new fit plus old samples may exceed the aggregate storage limit.
  const oversized = await run(model(both), async job => ({ ...good(job), fit: { words: "x".repeat(39_995) } }), more);
  assert.deepEqual(oversized.pen, pen);
  assert.ok(check(oversized.result.design).ok);
  // A plain widget gets a plain size.
  assert.equal((await run(model(both), async (job) => good(job), { ...more, current: design })).pen, undefined);
});

test("faults and errors go back to the model, and the best version wins", async () => {
  const second = CODE.replace("{}", "{ground:1}"), m = model({ code: ["```js\n" + CODE + "\n```", "```js\n" + second + "\n```"], critic: ["MAJOR: A, too small, make it larger", "NONE"] });
  let turn = 0;
  const { pen } = await run(m, async (job) => turn++ === 0 ? { error: "x is not defined", draws: [], pictures: [] } : good(job));
  assert.equal(pen.code.small, second);
  const said = m.asked.filter((a) => a.kind === "code").map((a) => JSON.stringify(a.request.messages.at(-1)));
  assert.match(said[1]!, /x is not defined/);
  assert.match(said[2]!, /too small/);
});

test("a widget nobody could look at keeps the ordinary design", async () => {
  const { result, events, pen } = await run(model(), async () => null);
  assert.equal(result.ok, true);
  assert.equal(pen, undefined);
  assert.ok(events.some((e) => e.type === "step" && e.id === "pen" && e.state === "failed"));
  assert.ok(events.some((e) => e.type === "done" && e.ok));
});

test("a field that reads nothing real is refused and asked again", async () => {
  const bad = JSON.stringify({ inputs: { water: "web.nothing" }, others: [] }), fine = JSON.stringify({ inputs: { water: "state.water > 0 ? state.water : 0", goal: "data.goal" }, others: [{ water: 3, goal: 8 }] });
  const m = model({ inputs: [bad, fine] }), { pen } = await run(m, async (job) => good(job));
  assert.equal(m.asked.filter((a) => a.kind === "inputs").length, 2);
  assert.ok(pen);
});

test("a photo keeps the ordinary widget, and an app without a pen never gets one", async () => {
  assert.equal(holdsPhoto({ layouts: { small: { type: "image", ref: "attached" } } }), true);
  const m = model(), { pen } = await run(m, undefined as never);
  assert.equal(pen, undefined);
  assert.ok(m.asked.every((a) => a.kind === "design"));
});

test("an expired budget starts no work, including setup and fallbacks", async () => {
  const m = model();
  const { result, events } = await run(m, async () => assert.fail("unexpected draw"), { budgetMs: 0 });
  assert.equal(m.asked.length, 0);
  assert.equal(result.ok, false);
  assert.deepEqual(events.map(e => e.type), ["error"]);
});

test("a deadline interrupts an outstanding review and keeps the checked backup", async t => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  const m = model();
  let interrupted = false;
  const { result, events, pen } = await run(m, async () => null, {
    budgetMs: 250, combined: true,
    drawPen: async (_job: PenJob, signal: AbortSignal) => {
      const aborted = new Promise<void>(resolve => signal.addEventListener("abort", () => resolve(), { once: true }));
      t.mock.timers.tick(250);
      await aborted;
      interrupted = true;
      return null;
    },
  });
  assert.ok(interrupted);
  assert.equal(result.ok, true);
  assert.equal(pen, undefined);
  assert.deepEqual(events.filter(e => e.type === "done" || e.type === "error").map(e => e.type), ["done"]);
});

test("a failed fallback never emits an error before the valid backup", async () => {
  const m = model();
  const { events, result } = await run(m, async () => {
    m.provider.stream = async function* () { throw Error("unavailable"); };
    return null;
  }, { combined: true });
  assert.equal(result.ok, true);
  assert.deepEqual(events.filter(e => e.type === "done" || e.type === "error").map(e => e.type), ["done"]);
});

test("setup must model the button state even if the first answer omits it", async () => {
  const m = model({ inputs: [
    JSON.stringify({ inputs: { goal: "data.goal" } }),
    JSON.stringify({ inputs: { water: "state.water", goal: "data.goal" } }),
  ] });
  const { pen } = await run(m, async job => good(job));
  assert.equal(m.asked.filter(q => q.kind === "inputs").length, 2);
  assert.equal(pen.inputs.water, "state.water");
});

test("broken controls never displace a working backup even after every retry", async () => {
  for (const taps of [[], ["wrong"], ["water", "wrong"]]) {
    const m = model();
    const { result, pen } = await run(m, async job => {
      const drawn = good(job);
      drawn.draws.slice(0, job.samples.length).forEach(d => { d.taps = taps; });
      return drawn;
    });
    assert.equal(result.ok, true);
    assert.equal(pen, undefined);
    assert.deepEqual(buttonKeys(result.design), ["water"]);
  }
});

test("an existing size leaves a drawing without fit unchanged", async () => {
  const current = { ...design, pen: { inputs: { water: "state.water" }, samples: [{ water: 1 }], code: { small: CODE } } };
  const { result } = await run(model(), async () => assert.fail("unexpected draw"), { mode: "edit", prompt: "Add a small size", current });
  assert.deepEqual(result.design, current);
  assert.equal(result.attempts, 0);
});

const brief = (more: Partial<PenBrief>): PenBrief => ({ ask: "", note: "", w: 170, h: 170, sets: [{}], hard: [], buttons: [], must: [], names: [], style: [], series: [], text: "", examples: [], ...more });

test("the words are compared with the data", () => {
  const b = brief({ sets: [{ total: 1450.5, who: "Alexandra", items: [{ name: "Fern" }, { name: "Monstera" }], at: 1.8e12 }], must: [{ key: "total" }, { key: "who" }, { key: "items" }, { key: "at" }], names: ["plant"] });
  const n = (s: string) => ({ ...box(s), n: "A" });
  assert.deepEqual(missingFacts([n("Plants, 1 450.5"), n("Alexandra"), n("Fern"), n("Monstera")], b), []);
  const gone = missingFacts([n("1,450.5"), n("Fern")], b).join("\n");
  assert.match(gone, /who Alexandra/); assert.match(gone, /Monstera/); assert.match(gone, /names the subject/); assert.doesNotMatch(gone, /1800/);
  assert.match(plainFaults([n("Monst...")], b)[0]!, /cut off/);
  assert.match(plainFaults([n("+3 more")], b)[0]!, /hides names/);
  assert.deepEqual(plainFaults([n("3 more days")], b), []);
  assert.match(driftFaults([{ ...box("4"), n: "A" }, { ...box("5", 40, { t: 110 }), n: "B" }])[0]!, /different place/);
});

test("buttons must be tappable, and only real ones", () => {
  const b = brief({ sets: [{ water: 3 }], buttons: ["water"], hard: [{ water: 0 }] });
  const none = measure(b, CODE, { pictures: [], draws: [drawing([box("3")], { taps: [] }), drawing([], { taps: ["tea"], error: "boom" })] }).join("\n");
  assert.match(none, /no tapArea for the button "water"/); assert.match(none, /"tea" is not one of the buttons/); assert.match(none, /D: it crashes: boom/);
  assert.ok(cost(none.split("\n"), "MAJOR: a\nMINOR: b") > 10);
  assert.deepEqual(buttonKeys(design), ["water"]);
});

test("only a well formed answer from the phone is read", () => {
  const report = { fit: { a: 1 }, draws: [{ facts: ["x"], boxes: [box("8")], taps: ["water"] }] }, images = [{ size: "small", dark: false, mediaType: "image/png", data: "AA==" }];
  assert.deepEqual(parsePenDrawn({ images, report }), { ...report, pictures: [{ mediaType: "image/png", data: "AA==" }] });
  for (const wrong of [{ draws: "no" }, { draws: [{}] }, { draws: Array(7).fill(report.draws[0]) }, { draws: [{ facts: [], taps: [], boxes: [{ ...box("8"), l: "1" }] }] }, { draws: [], fit: [] }, { draws: [], error: 4 }]) assert.equal(parsePenDrawn({ images, report: wrong }), null);
  assert.equal(parsePenDrawn(images), null);
});

test("small helpers", () => {
  assert.equal(codeIn("Tools: none\n```js\nlet a\n```\n```js\n" + CODE + "\n```"), CODE);
  assert.equal(codeIn("no code"), undefined);
  assert.deepEqual(plainValue({ a: [NOW], b: NaN, c: null }), { a: [NOW.getTime()], b: null, c: null });
  assert.equal(settle(brief({ w: 364 }), undefined).examples.length, 2);
  assert.ok(PEN_EXAMPLES.length > 20);
  assert.ok(PEN_PLANNER_MD.includes("EXAMPLES"));
  for (const word of ["tapArea(", "timer(", "clockText(", "layout("]) assert.ok(PEN_GUIDE_MD.includes(word), word);
});

test("two areas of one button may overlap, two buttons may not", () => {
  const brief: PenBrief = { ask: "water", note: "", w: 170, h: 170, sets: [{ n: 1 }], hard: [], buttons: ["add", "undo"], must: [], names: [], style: [], series: [], text: "", examples: [] };
  const fact = 'the buttons "Add a glass" and "Add a glass" overlap';
  const found = (taps: string[]): boolean => measure(brief, "", { pictures: [], draws: [{ facts: [fact], boxes: [], taps }] }).some((line) => /overlap/.test(line));
  assert.equal(found(["add", "add"]), false);
  assert.equal(found(["add", "undo"]), true);
});

test("a drawn thing needs no label", () => {
  const found = { question: "What is left?", subject: "Fox", must: [{ key: "animal", drawn: true }, { key: "line" }], names: ["fox", "snow"], graphs: "none" };
  const drawn = settle(brief({ sets: [{ animal: "Fox", line: "rest" }] }), found);
  assert.deepEqual(drawn.names, []);
  assert.doesNotMatch(drawn.text, /at least one of these words/);
  // Without a drawing of it, the subject still has to be named.
  const plain = settle(brief({ sets: [{ animal: "Fox", line: "rest" }] }), { ...found, must: [{ key: "animal" }] });
  assert.deepEqual(plain.names, ["fox", "snow"]);
});

test("a time zone nobody asked for is a fault", () => {
  const drawn: PenDrawn = { pictures: [], draws: [drawing([box("Times in UTC", 13)], { taps: [] })] };
  assert.ok(measure(brief({ ask: "My reminders" }), CODE, drawn).some((fact) => /time zone nobody asked for/.test(fact)));
  assert.ok(!measure(brief({ ask: "UTC and local time" }), CODE, drawn).some((fact) => /time zone/.test(fact)));
});
