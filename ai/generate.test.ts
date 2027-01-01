// Generation core tests. No network.

import { sizeEdit, sizeInstruction } from "./generate.ts";
import { tableRows } from "./web/tools.ts";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { check } from "../lang/checker.ts";
import type { CheckResult } from "../lang/checker.ts";
import { isFitCode } from "../lang/policy.ts";
import { alignFrames, buildRepairRequest, buildRequest, buildVisionRevisionRequest, extractJsonObject, generateWidget, normalizeSizes, plainDashes, sizeIssues, softStrips, wholeDays } from "./generate.ts";
import type { GenerateEvent, Provider, StreamRequest } from "./generate.ts";

const EXAMPLES = new URL("../lang/examples/", import.meta.url);

function readExample(name: string): { [key: string]: unknown } {
  return JSON.parse(readFileSync(new URL(name, EXAMPLES), "utf8")) as { [key: string]: unknown };
}

function smallDesign(): { [key: string]: unknown } {
  const design = readExample("countdown.json");
  const layouts = design["layouts"] as { [key: string]: unknown };
  return { ...design, layouts: { small: layouts["small"] } };
}

type FakeProvider = Provider & { calls: number; requests: StreamRequest[] };

function fakeProvider(outputs: string[], chunkSize = 17): FakeProvider {
  let index = 0;
  const requests: StreamRequest[] = [];
  const provider: FakeProvider = {
    name: "fake",
    calls: 0,
    requests,
    async *stream(request: StreamRequest): AsyncGenerator<string> {
      requests.push(request);
      const text = outputs[Math.min(index, outputs.length - 1)];
      index++;
      provider.calls = index;
      for (let i = 0; i < text.length; i += chunkSize) {
        yield text.slice(i, i + chunkSize);
      }
    },
  };
  return provider;
}

function collect() {
  const events: GenerateEvent[] = [];
  return { events, onEvent: (event: GenerateEvent) => events.push(event) };
}

test("live and offline size requests use the same Home Screen vocabulary", () => {
  const file = new URL("../Packages/WidgetCore/Tests/WidgetCoreTests/Fixtures/size-requests.json", import.meta.url);
  const cases: [string, string][] = JSON.parse(readFileSync(file, "utf8"));
  for (const [prompt, expected] of cases) {
    const edit = sizeEdit({ mode: "edit", prompt, current: { layouts: {} }, extraLarge: true });
    assert.equal(edit?.added.join(" ") ?? "", expected, prompt);
  }
});

test("ordinary edits mentioning an existing size still reach the model", async () => {
  const current = smallDesign();
  const provider = fakeProvider([JSON.stringify({ ...current, name: "Updated" })]);
  const result = await generateWidget({ provider, mode: "edit", current, prompt: "make it blue in the small version", sizes: ["small"] });
  assert.ok(provider.calls > 0);
  assert.equal(result.ok, true);
  assert.equal((result.design as typeof current).name, "Updated");
});

test("size phrases target only missing Home Screen layouts", () => {
  const current = { layouts: { large: {} } };
  const targets = (prompt: string) => sizeEdit({ mode: "edit", prompt, current })?.added;
  for (const prompt of ["can you generate another one thats rectangle", "make a rectangular version", "add medium", "wide too"]) {
    assert.deepEqual(targets(prompt), ["medium"]);
  }
  for (const prompt of ["add a small one", "make a square version"]) assert.deepEqual(targets(prompt), ["small"]);
  for (const prompt of ["all missing Home Screen sizes", "add all three", "add small and medium sizes"]) {
    assert.deepEqual(targets(prompt), ["small", "medium"]);
  }
  assert.deepEqual(targets("add large"), []);
  for (const prompt of ["add a small icon", "make the font medium", "make the title large", "make the large version warmer", "rename it Large", "darken the background across all sizes", "add a rectangle behind the date", "change all three colors", "add a lock screen rectangle", "inline small", "add a medium control widget"]) {
    assert.equal(targets(prompt), undefined, prompt);
  }
});

test("a bigger layout is asked for more content, a smaller one for less", () => {
  const ask = (prompt: string, ...had: string[]) =>
    sizeInstruction(sizeEdit({ mode: "edit", prompt, current: { layouts: Object.fromEntries(had.map(size => [size, {}])) } })!);
  assert.match(ask("Add a large version", "medium"), /large has more room/);
  assert.doesNotMatch(ask("Add a large version", "medium"), /less room/);
  assert.match(ask("Add a small version", "medium"), /small has less room/);
  assert.doesNotMatch(ask("Add a small version", "medium"), /more room/);
  assert.doesNotMatch(ask("Add a medium version", "small", "large"), /more room|less room/);
});

test("Extra Large is added only by name, and only for an app that can read it", () => {
  const current = { layouts: { large: {} } };
  const added = (prompt: string, extraLarge: boolean) => sizeEdit({ mode: "edit", prompt, current, extraLarge })?.added;
  assert.deepEqual(added("add extra large", true), ["extraLarge"]);
  assert.deepEqual(added("add extra large", false), []);
  assert.deepEqual(added("add small and extra large", false), ["small"]);
  assert.deepEqual(added("add all three", true), ["small", "medium"]);
  assert.deepEqual(added("all missing Home Screen sizes", true), ["small", "medium"]);
});

test("an Extra Large edit keeps the first layout and adds the new one", async () => {
  const current = smallDesign();
  const layouts = readExample("countdown.json").layouts as Record<string, unknown>;
  const provider = fakeProvider([JSON.stringify({ ...current, layouts: { extraLarge: layouts.large } })]);
  const result = await generateWidget({ provider, mode: "edit", current, prompt: "add an extra large version", sizes: ["small"], extraLarge: true });
  const made = (result.design as { layouts: Record<string, unknown> }).layouts;
  assert.deepEqual(Object.keys(made).sort(), ["extraLarge", "small"]);
  assert.deepEqual(made.small, (current.layouts as Record<string, unknown>).small);
});

test("rectangle merges only medium, including streaming and review, with the saved fields untouched", async () => {
  const current = { ...smallDesign(), name: "Day — trip" };
  const layouts = readExample("countdown.json").layouts as Record<string, unknown>;
  const provider = fakeProvider([JSON.stringify({ name: "New", data: {}, bindings: {}, palette: {}, layouts: { ...layouts, small: null } }), '{"keep":true}'], 180);
  const { events, onEvent } = collect();
  const reviews: unknown[] = [];
  const result = await generateWidget({
    provider, mode: "edit", current, prompt: "can you generate another one that's rectangle", sizes: ["small"],
    onEvent, now: new Date("2026-12-10T09:30:00Z"), visionRevise: true,
    renderForReview: async (design, sizes) => {
      reviews.push({ sizes, design });
      return [];
    },
  });
  assert.equal(result.ok, true, result.error);
  assert.deepEqual(result.design, { ...current, layouts: { small: layouts.small, medium: layouts.medium } });
  assert.deepEqual(reviews, [{ sizes: ["small", "medium"], design: result.design }]);
  assert.match(JSON.stringify(provider.requests[0].messages), /Requested sizes: small, medium/);
  const partials = events.filter(event => event.type === "partial");
  assert.ok(partials.length);
  for (const event of partials) {
    const partial = event.design as typeof current & { layouts: Record<string, unknown> };
    assert.deepEqual({ ...partial, layouts: { small: partial.layouts.small } }, current);
  }
});

test("adding all sizes fails atomically if a layout stays missing or invalid", async () => {
  for (const candidate of [{}, { layouts: { medium: { type: "unknown" }, large: null } }]) {
    const { events, onEvent } = collect();
    const current = smallDesign();
    const result = await generateWidget({ provider: fakeProvider([JSON.stringify(candidate)]), mode: "edit", current, prompt: "add all sizes", sizes: ["small"], onEvent });
    assert.equal(result.ok, false);
    assert.ok(events.some(e => e.type === "repair"));
    assert.ok(!events.some(e => e.type === "done"));
    assert.deepEqual(current, smallDesign());
  }
});

test("all missing sizes reuse the countdown after repairing a static substitute", async () => {
  const current = smallDesign();
  const full = readExample("countdown.json");
  const layouts = full.layouts as Record<string, unknown>;
  const broken = { layouts: { large: layouts.large, medium: { type: "text", value: "Trip countdown.", font: { size: 18 }, color: "ink" } } };
  const provider = fakeProvider([JSON.stringify(broken), JSON.stringify(full)], 10000);
  const { events, onEvent } = collect();
  const result = await generateWidget({ provider, mode: "edit", current, prompt: "add all sizes", sizes: ["small"], onEvent });
  assert.ok(events.some(e => e.type === "repair" && e.errors.some(issue => issue.code === "missing-source")));
  assert.equal(result.ok, true);
  const saved = result.design as { layouts: Record<string, unknown> };
  assert.deepEqual(Object.keys(saved.layouts).sort(), ["large", "medium", "small"]);
  assert.deepEqual(saved.layouts.small, layouts.small);
  assert.match(JSON.stringify(saved.layouts.medium), /countdown\.days/);
});

test("new layouts must retain the tracker's working button and state key", async () => {
  const full = readExample("button-tracker.json");
  const layouts = full.layouts as Record<string, unknown>;
  const current = { ...full, layouts: { small: layouts.small } };
  const broken = { layouts: { medium: { type: "text", value: "Water", font: { size: 18 }, color: "ink" } } };
  const provider = fakeProvider([JSON.stringify(broken), JSON.stringify(full)], 10000);
  const { events, onEvent } = collect();
  const result = await generateWidget({ provider, mode: "edit", current, prompt: "add medium", sizes: ["small"], onEvent });
  assert.ok(events.some(e => e.type === "repair" && e.errors.some(issue => issue.code === "missing-action")));
  assert.equal(result.ok, true);
  const saved = result.design as { layouts: Record<string, unknown> };
  assert.deepEqual(saved.layouts.small, layouts.small);
  assert.match(JSON.stringify(saved.layouts.medium), /"action":"increment","stateKey":"glasses"/);
});

test("normalizeSizes dedupes and orders sizes", () => {
  assert.deepEqual(normalizeSizes(["large", "small", "large"]), ["small", "large"]);
  assert.throws(() => normalizeSizes([]));
  assert.throws(() => normalizeSizes(["huge" as never]));
});

test("buildRequest for create includes rules, examples, prompt, and sizes", () => {
  const request = buildRequest({
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
  });
  assert.match(request.system, /Sill widget generator/);
  assert.match(request.system, /widget language reference/i);
  assert.doesNotMatch(request.system, /Editing a Sill widget/);
  assert.equal(request.messages.at(-1)?.role, "user");
  const content = request.messages.at(-1)?.content;
  assert.ok(typeof content === "string");
  assert.match(content, /a countdown to Kyoto/);
  assert.match(content, /small/);
  assert.match(content, /2026-12-10/);

  const assistant = request.messages.filter((message) => message.role === "assistant");
  assert.ok(assistant.length >= 4);
  for (const message of assistant) {
    assert.ok(typeof message.content === "string");
    const design = JSON.parse(message.content) as { layouts: { [key: string]: unknown } };
    assert.deepEqual(Object.keys(design.layouts), ["small"]);
    assert.equal(message.content, JSON.stringify(design));
  }
});

test("an edit, repair and review preserve the same compact design including whitespace inside strings", () => {
  const current = { ...smallDesign(), name: "Café  &  風\nnext" };
  const edit = buildRequest({ mode: "edit", prompt: "adjust", sizes: ["small"], current });
  const repair = buildRepairRequest({ sizes: ["small"], current, errors: [] });
  const revise = buildVisionRevisionRequest({ sizes: ["small"], current, images: [] });
  for (const message of [edit, repair, revise].map((r) => r.messages[0])) {
    const content = message.content;
    const text = typeof content === "string" ? content : content.find((p) => p.type === "text")?.text;
    assert.equal(text?.split("```json\n")[1].split("\n```")[0], JSON.stringify(current));
  }
});

test("buildRequest for edit carries the current design and change request", () => {
  const current = smallDesign();
  const request = buildRequest({
    mode: "edit",
    prompt: "make it warmer",
    sizes: ["small"],
    current,
    now: new Date("2026-12-10T09:30:00Z"),
  });
  assert.match(request.system, /Editing a Sill widget/);
  assert.equal(request.messages.length, 1);
  const content = request.messages[0].content;
  assert.ok(typeof content === "string");
  assert.match(content, /Current design:/);
  assert.match(content, /Kyoto countdown/);
  assert.match(content, /make it warmer/);
  assert.throws(() => buildRequest({ mode: "edit", prompt: "warmer", sizes: ["small"] }));
});

test("extractJsonObject tolerates fences and prose", () => {
  assert.deepEqual(extractJsonObject('```json\n{"a": 1}\n```'), { a: 1 });
  assert.deepEqual(extractJsonObject('Here is the widget:\n{"a": {"b": 2}}\nThanks.'), { a: { b: 2 } });
  assert.equal(extractJsonObject("no json"), undefined);
  assert.equal(extractJsonObject('{"a": 1'), undefined);
});

test("sizeIssues reports missing and extra layouts", () => {
  const design = smallDesign();
  assert.deepEqual(sizeIssues(design, ["small"]), []);
  const missing = sizeIssues(design, ["small", "large"]);
  assert.equal(missing[0].code, "sizes-missing");
  const extra = sizeIssues(readExample("countdown.json"), ["small"]);
  assert.ok(extra.some((issue) => issue.code === "sizes-extra"));
});

test("generateWidget repairs one invalid design", async () => {
  const valid = smallDesign();
  const invalid = { ...valid, version: 2 };
  const provider = fakeProvider([JSON.stringify(invalid), JSON.stringify(valid)]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  assert.equal(provider.calls, 2);
  assert.match(provider.requests[1].system, /Repairing a Sill widget/);
  assert.ok(events.some((event) => event.type === "repair"));
  assert.ok(events.some((event) => event.type === "partial"));
  const checked = events.filter((event) => event.type === "checked") as { type: "checked"; result: CheckResult }[];
  assert.equal(checked.length, 2);
  assert.equal(checked[0].result.ok, false);
  assert.equal(checked[1].result.ok, true);
  const done = events.at(-1);
  assert.equal(done?.type, "done");
  if (done?.type === "done") assert.equal(done.ok, true);
});

test("only a capable client receives fine charts, including partial layouts, without rewriting matching feed records", async () => {
  const data = { type: "meter", cells: 40, colors: ["accent", "ink"], items: [2, 3] };
  const meter = { type: "meter", progress: "0.5", cells: 40, colors: ["accent", "ink"], frame: { width: 54, height: 54 } };
  const line = { type: "bars", style: "line", values: "data.items", color: "accent", detail: "fine", minSpan: 2, scale: "fit", frame: { width: 100, height: 36 } };
  const design = { ...smallDesign(), data, layouts: { small: { type: "vstack", children: [meter, line] } } };
  for (const fineCharts of [false, true]) {
    const { events, onEvent } = collect();
    const provider = fakeProvider([JSON.stringify(design)]);
    const result = await generateWidget({ provider, mode: "create", prompt: "my collection", sizes: ["small"], fineCharts, onEvent });
    assert.equal(result.ok, true);
    assert.equal(provider.calls, 1);
    const doc = result.design as typeof design;
    assert.deepEqual(doc.data, data);
    assert.equal(provider.requests[0].system.includes("ordinary bars, lines and rings only"), !fineCharts);
    if (fineCharts) assert.deepEqual(doc.layouts, design.layouts);
    else {
      assert.deepEqual(doc.layouts.small.children, [
        { type: "ring", progress: "0.5", color: "accent", frame: meter.frame },
        { type: "bars", style: "line", values: "data.items", color: "accent", frame: line.frame },
      ]);
      for (const event of events) if (event.type === "partial") {
        assert.doesNotMatch(JSON.stringify((event.design as typeof design).layouts) ?? "", /"meter"|"fine"/);
      }
    }
  }
});

test("generateWidget spends the repair turn on fit warnings in a valid design", async () => {
  const clean = smallDesign();
  const warned = structuredClone(clean) as { layouts: { small: { children: { [key: string]: unknown }[] } } };
  const header = warned.layouts.small.children[0];
  header["value"] = "A very long event name for graduation day";
  header["lineLimit"] = 1;
  const provider = fakeProvider([JSON.stringify(warned), JSON.stringify(clean)]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  const repair = events.find((event) => event.type === "repair");
  assert.ok(repair !== undefined && repair.type === "repair");
  if (repair?.type === "repair") {
    assert.ok(repair.errors.some((issue) => isFitCode(issue.code)), repair.errors.map((issue) => issue.code).join());
  }
  assert.equal(result.check?.warnings.filter((w) => w.code !== "appearance-same-both-modes").length ?? 0, 0);
});

test("generateWidget spends the fit repair on attempt two after an error repair", async () => {
  const clean = smallDesign();
  const invalid = { ...smallDesign(), version: 2 };
  const warned = structuredClone(clean) as { layouts: { small: { children: { [key: string]: unknown }[] } } };
  const header = warned.layouts.small.children[0];
  header["value"] = "A very long event name for graduation day";
  header["lineLimit"] = 1;
  const provider = fakeProvider([JSON.stringify(invalid), JSON.stringify(warned), JSON.stringify(clean)]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 3);
  assert.equal(events.filter((event) => event.type === "repair").length, 2);
  assert.equal(result.check?.warnings.filter((w) => w.code !== "appearance-same-both-modes").length ?? 0, 0);
});

test("generateWidget verifies the requested sizes and repairs an extra layout", async () => {
  const valid = smallDesign();
  const full = readExample("countdown.json");
  const provider = fakeProvider([JSON.stringify(full), JSON.stringify(valid)]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a small countdown",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  const checked = events.filter((event) => event.type === "checked") as { type: "checked"; result: CheckResult }[];
  assert.ok(checked[0].result.errors.some((issue) => issue.code === "sizes-extra"));
  const repair = events.find((event) => event.type === "repair");
  assert.ok(repair !== undefined && repair.type === "repair");
  if (repair?.type === "repair") {
    assert.ok(repair.errors.some((issue) => issue.code === "sizes-extra"));
  }
});

test("generateWidget reports a model that never returns JSON", async () => {
  const provider = fakeProvider(["I cannot do that.", "Still no.", "No JSON at all."]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "anything",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, false);
  assert.equal(result.attempts, 5);
  assert.ok(events.some((event) => event.type === "repair"));
  const last = events.at(-1);
  assert.equal(last?.type, "error");
});

test("generateWidget spends extra attempts when no complete JSON was parsed", async () => {
  const valid = smallDesign();
  const provider = fakeProvider([
    '{"layouts":{"small":',
    "still not json",
    JSON.stringify(valid),
  ]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a small date",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 3);
  assert.equal(events.filter((event) => event.type === "repair").length, 2);
});

test("generateWidget retries a truncated reply from scratch without quoting it back", async () => {
  const valid = smallDesign();
  const truncated = '{"layouts":{"small":{"type":"vstack","children":[{"type":"text","value":"TRUNCATEDMARKER"';
  const provider = fakeProvider([truncated, JSON.stringify(valid)]);
  const { onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a small date",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  const retryText = JSON.stringify(provider.requests[1]);
  assert.doesNotMatch(retryText, /TRUNCATEDMARKER/);
  assert.match(retryText, /truncated/);
  assert.match(retryText, /compact/);
});

test("a broken or failed vision revision keeps the design that passed", async () => {
  const good = JSON.parse(readFileSync(new URL("../lang/examples/note.json", import.meta.url), "utf8"));
  good.layouts = { small: good.layouts.small };
  const run = (provider: Provider) => generateWidget({ provider, mode: "create", prompt: "a note", sizes: ["small"], visionRevise: true, renderForReview: async () => [{ size: "small", dataUrl: "data:image/png;base64,AA==" }] as never });
  const broken = await run(fakeProvider([JSON.stringify(good), '{"layouts":']));
  assert.deepEqual([broken.ok, broken.design], [true, good]);
});

test("generateWidget recovers when the repair reply is truncated", async () => {
  const valid = smallDesign();
  const invalid = { ...smallDesign(), version: 2 };
  const truncated = '{"layouts":{"small":{"type":"vstack","children":[{"type":"text","value":"TRUNCATEDMARKER"';
  const provider = fakeProvider([JSON.stringify(invalid), truncated, JSON.stringify(valid)]);
  const { onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a small date",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 3);
  assert.match(provider.requests[1].system, /Repairing a Sill widget/);
  const restartText = JSON.stringify(provider.requests[2]);
  assert.doesNotMatch(restartText, /TRUNCATEDMARKER/);
  assert.match(restartText, /compact/);
});

test("generateWidget gives a fresh restart after truncation its one checker repair", async () => {
  const valid = smallDesign();
  const invalid = { ...smallDesign(), version: 2 };
  const truncated = '{"layouts":{"small":';
  const provider = fakeProvider([truncated, JSON.stringify(invalid), JSON.stringify(valid)]);
  const { onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a small date",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 3);
});

test("generateWidget stops after four repairs when the design still fails", async () => {
  const invalid = { ...smallDesign(), version: 2 };
  const provider = fakeProvider([JSON.stringify(invalid), JSON.stringify(invalid), JSON.stringify(invalid), JSON.stringify(invalid), JSON.stringify(invalid)]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, false);
  assert.equal(result.attempts, 5);
  assert.equal(provider.calls, 5);
  const checked = events.filter((event) => event.type === "checked");
  assert.equal(checked.length, 5);
});

test("a detail that stays missing does not cost the user the whole widget, an invented one does", async () => {
  const run = (code: string) => generateWidget({
    provider: fakeProvider(Array(5).fill(JSON.stringify(smallDesign()))), mode: "create", prompt: "a countdown", sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"), extraCheck: () => [{ path: "$", code, message: "x" }],
  });
  assert.equal((await run("dropped-fact")).ok, true);
  assert.equal((await run("invented-fact")).ok, false);
});

test("vision revision sends renders and accepts a clean revision", async () => {
  const first = smallDesign();
  const revised = structuredClone(first) as { palette: { [key: string]: unknown } };
  revised.palette["accent"] = "#E07A2E";
  const provider = fakeProvider([JSON.stringify(first), JSON.stringify(revised)]);
  const events: GenerateEvent[] = [];
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent: (event) => events.push(event),
    visionRevise: true,
    renderForReview: async () => [
      { size: "small", dark: false, mediaType: "image/png", data: "AAAA" },
      { size: "small", dark: true, mediaType: "image/png", data: "BBBB" },
    ],
  });
  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  assert.equal(provider.calls, 2);
  assert.ok(events.some((event) => event.type === "revise"));
  assert.deepEqual(result.design, revised);
  const second = provider.requests[1];
  assert.match(second.system, /Revising a Sill widget/);
  const parts = second.messages[0].content;
  assert.ok(Array.isArray(parts));
  const images = parts.filter((p) => p.type === "image");
  // Light and dark now, then light only at two other moments.
  assert.equal(images.length, 4);
});

test("vision revision falls back when the revision fails the checker", async () => {
  const first = smallDesign();
  const broken = structuredClone(first) as { version: number };
  broken.version = 2;
  const provider = fakeProvider([JSON.stringify(first), JSON.stringify(broken)]);
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    visionRevise: true,
    renderForReview: () => [{ size: "small", dark: false, mediaType: "image/png", data: "AAAA" }],
  });
  assert.equal(result.ok, true);
  assert.deepEqual(result.design, first);
});

test("vision revision is off by default", async () => {
  const provider = fakeProvider([JSON.stringify(smallDesign())]);
  let renders = 0;
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    renderForReview: () => {
      renders++;
      return [{ size: "small", dark: false, mediaType: "image/png", data: "AAAA" }];
    },
  });
  assert.equal(result.ok, true);
  assert.equal(provider.calls, 1);
  assert.equal(renders, 0);
});

test("judge select picks among versions by renders", async () => {
  const first = smallDesign();
  const revised = structuredClone(first) as { palette: { [key: string]: unknown } };
  revised.palette["accent"] = "#E07A2E";
  const provider = fakeProvider([
    JSON.stringify(first),
    JSON.stringify(revised),
    JSON.stringify({ scores: [5, 3] }),
  ]);
  const events: GenerateEvent[] = [];
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent: (event) => events.push(event),
    visionRevise: true,
    judgeSelect: true,
    renderForReview: () => [{ size: "small", dark: false, mediaType: "image/png", data: "AAAA" }],
  });
  assert.equal(result.ok, true);
  assert.equal(provider.calls, 3);
  assert.deepEqual(result.design, first);
  const checks = events.filter(e => e.type === "checked");
  assert.equal(checks.at(-1)?.result, checks[0].result);
  assert.equal(result.check, checks[0].result);
  const judge = events.find((event) => event.type === "judge");
  assert.deepEqual(judge, { type: "judge", pick: 0, count: 2 });
  const judgeRequest = provider.requests[2];
  assert.match(judgeRequest.system, /Judging Sill widget versions/);
  const parts = judgeRequest.messages[0].content;
  assert.ok(Array.isArray(parts));
  // Each version now, the day after the date and one day before it.
  assert.equal(parts.filter((p) => p.type === "image").length, 6);
});

test("a draft refused for being cut off is never picked again for its looks", async () => {
  const tall = smallDesign() as { layouts: { small: { children: unknown[] } } };
  tall.layouts.small.children.push({ type: "text", value: "Kyoto", font: { size: 150 }, color: "ink", lineLimit: 1, minimumScaleFactor: 0.3 });
  const fixed = smallDesign();
  const provider = fakeProvider([JSON.stringify(tall), JSON.stringify(fixed), JSON.stringify({ keep: true }), JSON.stringify({ scores: [9, 1] })]);
  const events: GenerateEvent[] = [];
  const result = await generateWidget({
    provider, mode: "create", prompt: "a countdown to Kyoto", sizes: ["small"], now: new Date("2026-12-10T09:30:00Z"), onEvent: (event) => events.push(event),
    visionRevise: true, judgeSelect: true, renderForReview: () => [{ size: "small", dark: false, mediaType: "image/png", data: "AAAA" }],
  });
  assert.ok(events.some((event) => event.type === "repair"));
  assert.deepEqual(result.design, fixed);
});

test("a row is found in whichever table of the page has it", () => {
  const head = ["Teams", "W"], tables = [[head, ["NLEX", "17"]], [head, ["GINEBRA", "8"]]];
  assert.deepEqual(tableRows(tables, head, "ginebra", 5), [{ Teams: "GINEBRA", W: 8 }]);
  assert.deepEqual(tableRows(tables, head, "", 5), [{ Teams: "NLEX", W: 17 }]);
  assert.throws(() => tableRows(tables, head, "nobody", 5), /mention "nobody"/);
  assert.deepEqual(tableRows(tables, head, "", 5, 2), [{ Teams: "GINEBRA", W: 8 }]);
  assert.throws(() => tableRows(tables, head, "", 5, 3), /Only 2 tables/);
  assert.throws(() => tableRows(tables, ["Goals"], "x", 5), /No table/);
});

test("a photo does not rename the widget", async () => {
  const current = { ...smallDesign(), name: "Steps today" };
  const run = async (prompt: string) => (await generateWidget({ provider: fakeProvider([JSON.stringify({ ...current, name: "Mountain trail photo" })]), mode: "edit", current, prompt, sizes: ["small"], now: new Date("2026-12-10T09:30:00Z") })).design as { name: string };
  assert.equal((await run("photo of a mountain trail")).name, "Steps today");
  assert.equal((await run("sleep instead")).name, "Mountain trail photo");
});

test("judge ensemble sums scores across rounds", async () => {
  const first = smallDesign();
  const revised = structuredClone(first) as { palette: { [key: string]: unknown } };
  revised.palette["accent"] = "#E07A2E";
  const provider = fakeProvider([
    JSON.stringify(first),
    JSON.stringify(revised),
    JSON.stringify({ scores: [9, 3] }),
    JSON.stringify({ scores: [1, 8] }),
  ]);
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    visionRevise: true,
    judgeSelect: true,
    judgeRounds: 2,
    renderForReview: () => [{ size: "small", dark: false, mediaType: "image/png", data: "AAAA" }],
  });
  assert.equal(result.ok, true);
  assert.equal(provider.calls, 4);
  // Sums 10-11: the revision wins the ensemble despite losing round one.
  assert.deepEqual(result.design, revised);
});

test("judge select falls back to latest version on a bad pick", async () => {
  const first = smallDesign();
  const revised = structuredClone(first) as { palette: { [key: string]: unknown } };
  revised.palette["accent"] = "#E07A2E";
  const provider = fakeProvider([
    JSON.stringify(first),
    JSON.stringify(revised),
    JSON.stringify({ scores: [5] }),
  ]);
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown to Kyoto",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    visionRevise: true,
    judgeSelect: true,
    renderForReview: () => [{ size: "small", dark: false, mediaType: "image/png", data: "AAAA" }],
  });
  assert.equal(result.ok, true);
  assert.deepEqual(result.design, revised);
});

test("the reference countdown example passes the checker", () => {
  const result = check(readExample("countdown.json"));
  assert.equal(result.ok, true);
});

test("labels lose their dashes, data and quotes keep theirs", () => {
  const text = (value: string) => ({ type: "text", value });
  const out = plainDashes({ name: "Desk \u2014 today", data: { q: "a \u2014 b" }, layouts: { small: { type: "vstack", children: [text("NEWS \u2014 TOP"), text("\u2014 Seneca")] } } });
  assert.deepEqual(out, { name: "Desk \u00B7 today", data: { q: "a \u2014 b" }, layouts: { small: { type: "vstack", children: [text("NEWS \u00B7 TOP"), text("\u2014 Seneca")] } } });
});

const PICTURE = () => [{ size: "small" as const, dark: false, mediaType: "image/png" as const, data: "AAAA" }];

test("a review that finds nothing to fix ends the build", async () => {
  const design = smallDesign();
  const provider = fakeProvider([JSON.stringify(design), '{"keep": true}']);
  const { events, onEvent } = collect();
  const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], visionRevise: true, visionRounds: 2, judgeSelect: true, renderForReview: PICTURE, onEvent });
  assert.deepEqual([result.ok, result.design, provider.calls], [true, design, 2]);
  assert.ok(!events.some((event) => event.type === "partial" && "keep" in (event.design as object)));
  assert.equal(events.at(-1)?.type, "done");
});

test("a first draft cannot answer keep", async () => {
  const design = smallDesign();
  const provider = fakeProvider(['{"keep": true}', JSON.stringify(design)]);
  const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"] });
  assert.deepEqual([result.ok, result.design], [true, design]);
});

test("the review starts before the fact check is back, and is dropped when a fact is wrong", async () => {
  const bad = smallDesign();
  const fixed = { ...smallDesign(), name: "Fixed" };
  const requests: StreamRequest[] = [];
  let reviewAborted = false;
  let checks = 0;
  const provider: Provider = {
    name: "fake",
    async *stream(request) {
      requests.push(request);
      if (request.system.includes("# Revising a Sill widget")) {
        if (requests.length === 2) {
          await new Promise((resolve) => request.signal!.addEventListener("abort", resolve, { once: true }));
          reviewAborted = true;
          throw new Error("aborted");
        }
        yield '{"keep": true}';
        return;
      }
      yield JSON.stringify(requests.length === 1 ? bad : fixed);
    },
  };
  const { events, onEvent } = collect();
  const result = await generateWidget({
    provider, mode: "create", prompt: "a countdown", sizes: ["small"], visionRevise: true, renderForReview: PICTURE, onEvent,
    extraCheck: async () => {
      if (checks++ > 0) return [];
      while (requests.length < 2) await new Promise((resolve) => setTimeout(resolve, 1));
      return [{ path: "$", code: "invented-fact", message: "Nobody supplied this." }];
    },
  });
  assert.deepEqual([result.ok, result.design, reviewAborted], [true, fixed, true]);
  assert.match(requests[2].system, /Repairing a Sill widget/);
  assert.equal(events.filter((event) => event.type === "revise").length, 1);
});

test("the review sees the widget at other moments, named in words", async () => {
  const provider = fakeProvider([JSON.stringify(smallDesign()), '{"keep": true}']);
  const drawn: (string | undefined)[] = [];
  await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], visionRevise: true, renderForReview: (_design, _sizes, moment) => { drawn.push(moment?.label); return PICTURE(); } });
  assert.deepEqual(drawn, [undefined, "the day after the date", "one day before the date"]);
  const parts = provider.requests[1].messages[0].content as { type: string; text?: string }[];
  assert.equal(parts.filter((part) => part.type === "image").length, 3);
  assert.ok(parts.some((part) => part.text === "small, the day after the date:"));
  assert.ok(!parts[0].text!.includes("already had"));
});

test("the review of an edit is told to keep the rest of the widget", async () => {
  const provider = fakeProvider([JSON.stringify(smallDesign()), '{"keep": true}']);
  await generateWidget({ provider, mode: "edit", current: smallDesign(), prompt: "make it blue", sizes: ["small"], visionRevise: true, renderForReview: PICTURE });
  assert.match((provider.requests[1].messages[0].content as { text: string }[])[0].text, /never drop anything as an extra/);
});

test("a moment that cannot be drawn does not cost the review", async () => {
  const provider = fakeProvider([JSON.stringify(smallDesign()), '{"keep": true}']);
  const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], visionRevise: true, renderForReview: (_design, _sizes, moment) => { if (moment) throw new Error("no"); return PICTURE(); } });
  assert.deepEqual([result.ok, provider.calls], [true, 2]);
});

const tapped = (done: string): Record<string, unknown> => ({ ...smallDesign(), layouts: { small: { type: "vstack", background: "ground", children: [
    { type: "text", value: `{{ state.takenToday ? "${done}" : "Not yet" }}`, font: { size: 30, weight: "bold" }, color: "ink", lineLimit: 1 },
    { type: "button", label: "Taken", action: "toggle", stateKey: "takenToday", background: "#000000A6" },
  ] } } });

test("text that is cut off only after a tap is repaired", async () => {
  const provider = fakeProvider([JSON.stringify(tapped("Taken today with breakfast")), JSON.stringify(tapped("Taken"))]);
  const { events, onEvent } = collect();
  const result = await generateWidget({ provider, mode: "create", prompt: "medication", sizes: ["small"], onEvent });
  assert.deepEqual([result.ok, provider.calls], [true, 2]);
  const repair = events.find((event) => event.type === "repair");
  assert.match(JSON.stringify(repair), /not at another moment \(after some taps, 90 minutes after the last one\)/);
});

test("a draft clipped only after a tap cannot win a later visual vote", async () => {
  const correct = tapped("Taken");
  const provider = fakeProvider([JSON.stringify(tapped("Taken today with breakfast")), JSON.stringify(correct), '{"keep":true}', '{"scores":[10,1]}']);
  const result = await generateWidget({ provider, mode: "create", prompt: "medication", sizes: ["small"],
    visionRevise: true, judgeSelect: true, renderForReview: PICTURE });
  assert.deepEqual(result.design, correct);
  assert.equal(provider.calls, 3);
});

test("a revision losing content returns the last fitting design before another model call", async () => {
  const correct = tapped("Taken");
  const offscreen = { ...smallDesign(), layouts: { small: { type: "vstack", background: "ground", padding: 16, children: [
    { type: "text", value: "Dose", font: { size: 16 }, color: "ink", offset: { x: 200, y: 0 } },
  ] } } };
  for (const broken of [tapped("Taken today with breakfast"), offscreen]) {
    const provider = fakeProvider([JSON.stringify(correct), JSON.stringify(broken)]);
    const { events, onEvent } = collect();
    const result = await generateWidget({ provider, mode: "create", prompt: "medication", sizes: ["small"], onEvent,
      visionRevise: true, visionRounds: 2, judgeSelect: true, renderForReview: PICTURE });
    assert.deepEqual(result.design, correct);
    assert.equal(provider.calls, 2);
    assert.equal(events.findLast(e => e.type === "checked")?.result, result.check);
    assert.deepEqual(events.filter((e) => e.type === "judge" || e.type === "repair"), []);
    assert.ok(events.some((e) => e.type === "revise"));
    assert.equal(result.check?.warnings.some((i) => i.code === "content-off-canvas"), false);
    if (broken === offscreen) assert.match(JSON.stringify(events), /content-off-canvas/);
  }
});

test("judge turns run at the same time", async () => {
  const first = smallDesign();
  const outputs = [JSON.stringify(first), JSON.stringify({ ...first, name: "Second" })];
  let judging = 0;
  let together = 0;
  const provider: Provider = {
    name: "fake",
    async *stream(request) {
      if (!request.system.includes("# Judging Sill widget")) return yield outputs.shift()!;
      together = Math.max(together, ++judging);
      await new Promise((resolve) => setTimeout(resolve, 5));
      judging--;
      yield '{"scores": [9, 2]}';
    },
  };
  let renders = 0;
  const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], visionRevise: true, judgeSelect: true, judgeRounds: 2, renderForReview: () => { renders++; return PICTURE(); } });
  // Two versions, each drawn once now and at two other moments.
  assert.deepEqual([together, renders, result.design], [2, 6, first]);
});

test("one repair gets the checker errors and the fit problems together", async () => {
  const broken = smallDesign();
  const text = { type: "text", value: "A very long line that cannot fit in a small widget at this size", font: { size: 40, weight: "bold" }, color: "ink", lineLimit: 1 };
  broken["layouts"] = { small: { type: "vstack", children: [text, { ...text, alignment: 7 }] } };
  const provider = fakeProvider([JSON.stringify(broken), JSON.stringify(smallDesign())]);
  const { events, onEvent } = collect();
  await generateWidget({ provider, mode: "create", prompt: "a note", sizes: ["small"], onEvent, extraCheck: () => provider.calls === 1 ? [{ path: "$", code: "x", message: "x" }] : [] });
  const repair = events.find((event) => event.type === "repair");
  const codes = repair?.type === "repair" ? repair.errors.map((e) => e.code) : [];
  assert.ok(codes.some(isFitCode), codes.join());
  assert.ok(codes.some((code) => !isFitCode(code)), codes.join());
});

test("a slipped bracket is mended, not redrawn", async () => {
  const design = smallDesign();
  const text = JSON.stringify(design);
  const at = text.lastIndexOf("]");
  for (const slipped of [text.slice(0, at) + "}" + text.slice(at), text.slice(0, at) + text.slice(at + 1), text.slice(0, -1)]) {
    const provider = fakeProvider([slipped]);
    const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"] });
    assert.deepEqual([result.ok, provider.calls, result.design], [true, 1, design]);
  }
});

test("a call that never answers is sent once more", async () => {
  const design = smallDesign();
  const run = async (hangs: number) => {
    let calls = 0;
    const provider: Provider = {
      name: "fake",
      async *stream(request) {
        if (++calls <= hangs) {
          await new Promise((resolve) => request.signal!.addEventListener("abort", resolve, { once: true }));
          throw new Error("no answer");
        }
        yield JSON.stringify(design);
      },
    };
    const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], silentMs: 10 });
    return [result.ok, calls, result.error];
  };
  assert.deepEqual(await run(1), [true, 2, undefined]);
  assert.deepEqual(await run(9), [false, 2, "no answer"]);
});

test("a model that thinks for longer than the silent limit is not cut off", async () => {
  let calls = 0;
  const provider: Provider = {
    name: "fake",
    async *stream(request) {
      calls++;
      for (let i = 0; i < 8; i++) {
        await new Promise((resolve) => setTimeout(resolve, 50));
        if (request.signal!.aborted) throw new Error("cut off");
        yield "";
      }
      yield JSON.stringify(smallDesign());
    },
  };
  const result = await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], silentMs: 200 });
  assert.deepEqual([result.ok, calls, result.error], [true, 1, undefined]);
});

test("a valid widget with a maybe missing fact beats an error, an invented fact does not", async () => {
  const design = smallDesign();
  const broken = { ...smallDesign(), version: 2 };
  const run = async (code: string) => {
    const provider = fakeProvider([JSON.stringify(design), JSON.stringify(broken)]);
    return await generateWidget({ provider, mode: "create", prompt: "a countdown", sizes: ["small"], extraCheck: () => [{ path: "$", code, message: "x" }] });
  };
  const dropped = await run("dropped-fact");
  assert.deepEqual([dropped.ok, dropped.design], [true, design]);
  assert.equal((await run("invented-fact")).ok, false);
});

test("a finished reply with miscounted brackets is read wherever they are, a cut off one is not", () => {
  const text = (value: string) => ({ type: "text", value });
  const good = { version: 1, layouts: { medium: { type: "vstack", children: [
    { type: "hstack", children: [{ type: "foreach", items: "a", child: { type: "zstack", children: [text("x ] } , { y")] } }, text("b")] }, text("c"), text("d"),
  ] } } };
  const json = JSON.stringify(good);
  // Take out or double each closing bracket in turn. Every one must still give a widget with every text on it.
  let exact = 0, total = 0;
  for (let i = 0, quoted = false; i < json.length; i++) {
    if (json[i] === '"') quoted = !quoted;
    if (quoted || !/[}\]]/.test(json[i])) continue;
    for (const broken of [json.slice(0, i) + json.slice(i + 1), json.slice(0, i) + json[i] + json.slice(i)]) {
      total++;
      const got = extractJsonObject(broken) as typeof good | undefined;
      assert.ok(got, broken);
      for (const value of ["x ] } , { y", "b", "c", "d"]) assert.ok(JSON.stringify(got).includes(JSON.stringify(value)), broken);
      if (JSON.stringify(got) === json) exact++;
    }
  }
  assert.ok(exact / total > 0.5, `${exact} of ${total}`);
  assert.equal(extractJsonObject(json.slice(0, 60)), undefined);
});

test("a text with a width keeps to the side of its stack", () => {
  const text = (extra: object) => ({ type: "text", value: "x", frame: { width: 100 }, ...extra });
  const out = alignFrames({ layouts: { small: { type: "vstack", alignment: "leading", children: [text({}), text({ align: "center" }), text({ frame: { width: 9, alignment: "center" } }), { type: "foreach", items: "data.l", child: text({}) }, { type: "vstack", children: [text({})] }] } } }) as any;
  const [plain, centered, chosen, loop, middle] = out.layouts.small.children;
  assert.deepEqual([plain, centered, chosen, loop.child, middle.children[0]].map((node) => node.frame.alignment), ["leading", undefined, "center", "leading", undefined]);
  const own = alignFrames({ layouts: { small: { type: "hstack", children: [text({ align: "leading" }), { type: "zstack", alignment: "topLeading", frame: { width: 9, height: 9 }, children: [text({})] }] } } }) as any;
  assert.deepEqual(own.layouts.small.children.map((node: any) => node.frame.alignment), ["leading", "topLeading"], "a part says its own side");
});

test("the picture review knows what the user asked for", () => {
  const request = buildVisionRevisionRequest({ prompt: "black background with gold text", sizes: ["small"], current: smallDesign(), images: [] });
  assert.match(JSON.stringify(request.messages), /What the user asked for: black background with gold text/);
});

test("the dark strip on a picture gets a soft edge once, and other stacks stay", () => {
  const strip = { type: "hstack", background: "#000000B8", frame: { maxWidth: "infinity" }, children: [{ type: "text", value: "Mars", font: { size: 20 }, color: "#FFFFFF" }] };
  const design = (first: object) => ({ version: 1, name: "x", layouts: { small: { type: "zstack", alignment: "bottom", children: [first, strip] } } });
  const once = softStrips(design({ type: "image", ref: "attached", contentMode: "fill" })) as any;
  const [fade, kept] = once.layouts.small.children[1].children;
  assert.equal(fade.type, "gradient");
  assert.deepEqual(kept, strip);
  assert.deepEqual(softStrips(once), once);
  assert.deepEqual(check(once).errors, []);
  const plain = design({ type: "shape", shape: "rect", fill: "#112233" });
  assert.deepEqual(softStrips(plain), plain);
});

test("the edge is soft too with a stand-in under the picture and a strip of fixed width", () => {
  const out = softStrips({ layouts: { small: { type: "zstack", alignment: "bottom", children: [{ type: "symbol", name: "pawprint.fill" }, { type: "image", ref: "a-1" }, { type: "hstack", background: "#000000B8", frame: { width: 170 }, children: [] }] } } }) as any;
  assert.equal(out.layouts.small.children.length, 3);
  assert.equal(out.layouts.small.children[2].children[0].type, "gradient");
});

test("a strip colour from the palette fades too, unless dark mode changes it", () => {
  const design = (paletteDark: object) => ({ palette: { strip: "#101820C0" }, paletteDark, layouts: { small: { type: "zstack", alignment: "bottom", children: [{ type: "image", ref: "attached" }, { type: "hstack", background: "strip", frame: { maxWidth: "infinity" }, children: [] }] } } });
  const softened = softStrips(design({})) as any;
  const stops = softened.layouts.small.children[1].children[0].gradient.stops;
  assert.equal(stops[0].color, "#10182000");
  assert.equal(stops[1].color, "strip");
  assert.deepEqual(softStrips(design({ strip: "#FFFFFFC0" })), design({ strip: "#FFFFFFC0" }));
});

test("buildRepairRequest groups issues under one fix and numbers them", () => {
  const request = buildRepairRequest({
    sizes: ["small"],
    current: smallDesign(),
    now: new Date("2026-12-10T09:30:00Z"),
    errors: [
      { path: "layouts.small.children[0]", code: "contrast-low", message: "first" },
      { path: "layouts.small.children[1]", code: "contrast-low", message: "second" },
      { path: "layouts.small", code: "schema-unknown-field", message: "third" },
    ],
  });
  const content = request.messages[0].content as string;
  assert.equal(content.split("Fix: Darken or lighten the flagged text color").length - 1, 1);
  assert.equal(content.split("Fix: Remove the unknown field at the reported path.").length - 1, 1);
  const block = content.indexOf("Fix: Remove the unknown field at the reported path.");
  const repair = content.indexOf("Fix: Darken or lighten the flagged text color");
  assert.ok(block >= 0 && repair > block, content);
  assert.match(content, /1\. \[schema-unknown-field\] at layouts\.small: third/);
  assert.match(content, /2\. \[contrast-low\] at layouts\.small\.children\[0\]: first/);
  assert.match(content, /3\. \[contrast-low\] at layouts\.small\.children\[1\]: second/);
});

test("generateWidget repairs palette warnings and keeps findings in checked events", async () => {
  const clean = smallDesign();
  const warned = structuredClone(clean) as { layouts: { small: { children: { color?: string }[] } } };
  warned.layouts.small.children[0].color = "#FFFFFF";
  const provider = fakeProvider([JSON.stringify(warned), JSON.stringify(clean)]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  const repair = events.find((event) => event.type === "repair");
  assert.ok(repair !== undefined && repair.type === "repair");
  if (repair?.type === "repair") {
    assert.deepEqual(repair.errors.map((issue) => issue.code), ["color-raw-hex"]);
    assert.deepEqual(Object.keys(repair.errors[0]).sort(), ["code", "message", "path"]);
  }
  assert.match(String(provider.requests[1].messages[0].content), /Fix: Move the raw hex color into palette and paletteDark/);
  assert.equal(result.check?.warnings.some((warning) => warning.code === "color-raw-hex"), false);
  const checked = events.filter((event) => event.type === "checked") as { type: "checked"; result: CheckResult & { findings?: { code: string; action: string }[] } }[];
  assert.equal(checked.length, 2);
  const firstFindings = checked[0].result.findings ?? [];
  assert.ok(firstFindings.some((finding) => finding.code === "color-raw-hex" && finding.action === "repair"));
  assert.equal(firstFindings.filter((finding) => finding.code === "color-raw-hex").length, 1);
  for (const issue of checked[0].result.errors) {
    assert.deepEqual(Object.keys(issue).sort(), ["code", "message", "path"]);
  }
});

test("a geometry warning triggers a fit repair with the grouped fix text", async () => {
  const broken = smallDesign() as any;
  broken.layouts.small = {
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: { maxWidth: "infinity", maxHeight: "infinity" },
    children: [{
      type: "text",
      value: "A very long text that cannot fit",
      font: { size: 20, weight: "semibold" },
      color: "ink",
      lineLimit: 1,
    }],
  };
  const provider = fakeProvider([JSON.stringify(broken), JSON.stringify(smallDesign())]);
  const { events, onEvent } = collect();

  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a countdown",
    sizes: ["small"],
    now: new Date("2026-12-10T09:30:00Z"),
    onEvent,
  });

  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  const repair = events.find((event) => event.type === "repair");
  assert.ok(repair !== undefined && repair.type === "repair");
  if (repair?.type === "repair") {
    assert.deepEqual(repair.errors.map((issue) => issue.code), ["text-ellipsis"]);
    assert.deepEqual(Object.keys(repair.errors[0]).sort(), ["code", "message", "path"]);
  }
  const repairPrompt = String(provider.requests[1].messages[0].content);
  assert.match(repairPrompt, /Fix: Shorten the flagged text/);
  assert.match(repairPrompt, /1\. \[text-ellipsis\] at layouts\.small\.children\[0\]/);
  const checked = events.filter((event) => event.type === "checked");
  assert.equal(checked.length, 2);
});

test("days alone count calendar days, and stay as they are beside hours", () => {
  const design = (value: string) => ({ bindings: { countdown: { target: "2027-06-01T00:00:00" } }, layouts: { small: { type: "text", value } } });
  assert.equal((wholeDays(design("{{ countdown.days }} days"), new Date("2026-12-24")) as any).layouts.small.value, '{{ max(0, daysUntil("2027-06-01")) }} days');
  assert.equal((wholeDays(design("{{ countdown.days }} days"), new Date("2028-01-01")) as any).layouts.small.value, '{{ (0 - daysUntil("2027-06-01")) }} days');
  const both = design("{{ countdown.days }}d {{ countdown.hours }}h");
  assert.deepEqual(wholeDays(both), both);
});

test("a small single-line overflow is solved locally without buying another design", async()=>{
  const design=smallDesign() as any;
  design.layouts.small={
    type:"vstack",background:"ground",children:[
      {type:"text",value:"Northwind Ferry",font:{size:18,weight:"semibold"},color:"ink",lineLimit:1,frame:{width:126}},
    ]
  };
  const provider=fakeProvider([JSON.stringify(design)]);
  const {events,onEvent}=collect();
  const result=await generateWidget({provider,mode:"create",prompt:"Northwind Ferry",sizes:["small"],onEvent});
  assert(result.ok,JSON.stringify(result.check?.findings));
  assert.equal(provider.calls,1);
  assert(!events.some(e=>e.type==="repair"));
  const line=(result.design as any).layouts.small.children[0];
  assert.deepEqual(line,{...design.layouts.small.children[0],minimumScaleFactor:.88});
  assert(!result.check?.findings.some(f=>f.code==="text-ellipsis"));
});

test("the shared generator keeps the count and unit when a model tries to add text and a number", async()=>{
  const design=smallDesign() as any;
  design.data={count:4,description:'{{data.count + " never interpreted"}}'};
  design.layouts.small={type:"vstack",background:"ground",children:[
    {type:"text",value:'{{ data.count == 0 ? "Done" : data.count + " stops" }}',font:{size:20},color:"ink"}]};
  const provider=fakeProvider([JSON.stringify(design)]);
  const result=await generateWidget({provider,mode:"create",prompt:"How many stops left?",sizes:["small"]});
  const {interpolate}=await import("../lang/expr.ts");
  assert(result.ok);
  const value=(result.design as any).layouts.small.children[0].value;
  assert.equal(interpolate(value,{data:{count:4}}),"4 stops");
  assert.equal(interpolate(value,{data:{count:0}}),"Done");
  assert.equal(interpolate(value,{data:{count:12}}),"12 stops");
  assert.deepEqual((result.design as any).data,design.data);
  assert.equal(provider.calls,1);
});

test("text-only providers never request screenshots or revisions", async () => {
  let renders = 0;
  const provider: Provider = { name: "cli", supportsImages: false, async *stream() { yield JSON.stringify(smallDesign()); } };
  const result = await generateWidget({ provider, prompt: "note", mode: "create", sizes: ["small"], visionRevise: true,
    judgeSelect: true, renderForReview: () => { renders++; return PICTURE(); } });
  assert.deepEqual([result.ok, result.attempts, renders], [true, 1, 0]);
});

test("a fast Ember draft starts review while the fact checker is still working", async () => {
  let reviewing!: () => void;
  const started = new Promise<void>(resolve => { reviewing = resolve; });
  const provider: Provider = {
    name: "cliproxy",
    async *stream(request) {
      if (request.system.includes("# Revising")) { reviewing(); yield '{"keep":true}'; }
      else yield JSON.stringify(smallDesign());
    },
  };
  const result = await generateWidget({ provider, prompt: "note", mode: "create", sizes: ["small"],
    visionRevise: true, renderForReview: PICTURE, extraCheck: async () => { await started; return []; } });
  assert.deepEqual([result.ok, result.attempts], [true, 2]);
});
