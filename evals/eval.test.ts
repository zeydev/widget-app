// Eval tests. No network: a fake provider stands in for the model, and two
// fixed designs stand in for generated widgets.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { generateWidget } from "../ai/generate.ts";
import type { Provider, StreamRequest } from "../ai/generate.ts";
import { check } from "../lang/checker.ts";
import { buildReportHtml, pageCount } from "../scripts/eval-report.ts";
import { loadPrompts, modelSlug, pruneDesign, resolveBaseDesign, selectPrompts } from "./prompts.ts";
import { EVAL_NOW, fitWarnings, scoreDesign } from "./rubric.ts";
import { percent, summarize, summaryMarkdown } from "./summary.ts";
import type { EvalPrompt, EvalRun, ItemResult } from "./types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const examples = join(root, "lang", "examples");

function readJson(path: string): { [key: string]: unknown } {
  return JSON.parse(readFileSync(path, "utf8")) as { [key: string]: unknown };
}

function design(name: string): { [key: string]: unknown } {
  return readJson(join(examples, name));
}

type FakeProvider = Provider & { calls: number; requests: StreamRequest[] };

function fakeProvider(outputs: string[], chunkSize = 41): FakeProvider {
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
      for (let offset = 0; offset < text.length; offset += chunkSize) {
        yield text.slice(offset, offset + chunkSize);
      }
    },
  };
  return provider;
}

async function generate(outputs: string[], sizes: ["small"] | ["small", "medium", "large"] = ["small"]) {
  const provider = fakeProvider(outputs);
  const result = await generateWidget({
    provider,
    mode: "create",
    prompt: "a fixed design",
    sizes,
    now: EVAL_NOW,
  });
  return { provider, result };
}

function item(overrides: Partial<ItemResult> = {}): ItemResult {
  return {
    id: "item",
    prompt: "a prompt",
    intent: "an intent",
    sizes: ["small"],
    mode: "create",
    startedAt: "2026-12-10T09:30:00.000Z",
    finishedAt: "2026-12-10T09:31:00.000Z",
    okFirstTry: false,
    okAfterRepair: false,
    finalOk: false,
    attempts: 2,
    errors: [],
    warnings: [],
    rubric: { renders: false, fits: false, sizes: { small: { rendered: false, errorBoxes: false, missingLayout: false } } },
    follows: null,
    designed: null,
    timeToFirstDeltaMs: 1_000,
    totalMs: 30_000,
    tokens: null,
    ...overrides,
  };
}

test("the first automatic rubric pass renders both fixed designs at every size", () => {
  const countdown = design("countdown.json");
  const week = design("week.json");
  for (const candidate of [countdown, week]) {
    const result = check(candidate, { now: EVAL_NOW });
    assert.equal(result.ok, true);
    const scored = scoreDesign(candidate, ["small", "medium", "large"]);
    assert.equal(scored.rubric.renders, true);
    assert.equal(scored.rubric.fits, true);
    for (const size of ["small", "medium", "large"] as const) {
      assert.equal(scored.rubric.sizes[size].rendered, true, `${size} should render`);
      assert.equal(scored.rubric.sizes[size].errorBoxes, false);
      assert.equal(scored.rubric.sizes[size].missingLayout, false);
    }
  }
});

test("a generated first-try design is valid, rendered, and fits", async () => {
  const fixed = pruneDesign(design("countdown.json"), ["small"]);
  const { provider, result } = await generate([JSON.stringify(fixed)]);
  assert.equal(result.ok, true);
  assert.equal(result.attempts, 1);
  assert.equal(provider.calls, 1);
  const scored = scoreDesign(result.design, ["small"]);
  assert.equal(scored.rubric.renders, true);
  assert.equal(scored.rubric.fits, true);
});

test("a repaired design is counted as valid after repair, not first try", async () => {
  const valid = pruneDesign(design("week.json"), ["medium"]);
  const invalid = { ...valid, version: 2 };
  const repaired = await generateWidget({
    provider: fakeProvider([JSON.stringify(invalid), JSON.stringify(valid)]),
    mode: "create",
    prompt: "a week tile",
    sizes: ["medium"],
    now: EVAL_NOW,
  });
  assert.equal(repaired.ok, true);
  assert.equal(repaired.attempts, 2);
  const record = item({
    okFirstTry: false,
    okAfterRepair: true,
    finalOk: true,
    attempts: 2,
  });
  assert.equal(record.okAfterRepair, true);
  assert.equal(record.okFirstTry, false);
  assert.equal(scoreDesign(repaired.design, ["medium"]).rubric.renders, true);
});

test("advisory text overflow leaves fits true, a contrast warning drops it", () => {
  const habits = pruneDesign(design("habits.json"), ["medium"]);
  const scored = scoreDesign(habits, ["medium"]);
  assert.equal(scored.check.ok, true);
  assert.equal(scored.rubric.renders, true);
  assert.equal(scored.rubric.fits, true);
  assert.equal(fitWarnings(scored.check.warnings).length, 0);

  const dimBase = design("habits.json");
  const palette = dimBase["palette"] as { [key: string]: string };
  const dim = scoreDesign(
    pruneDesign({ ...dimBase, palette: { ...palette, muted: palette["ground"] } }, ["medium"]),
    ["medium"],
  );
  assert.equal(dim.rubric.renders, true);
  assert.equal(dim.rubric.fits, false);
  assert.ok(fitWarnings(dim.check.warnings).some((issue) => issue.code === "contrast-low"));
});

test("a multiline line limit that truncates drops fits", () => {
  const truncated = {
    version: 1,
    name: "Truncated lines",
    palette: { ground: "#0A0A0B", ink: "#FFFFFF" },
    paletteDark: { ground: "#F5F0E8", ink: "#1A1712" },
    layouts: {
      small: {
        type: "vstack",
        background: "ground",
        padding: 16,
        frame: { maxWidth: "infinity", maxHeight: "infinity" },
        children: [
          {
            type: "text",
            value: "A long sentence that will wrap across more than two lines in a narrow widget",
            font: { size: 16 },
            color: "ink",
            lineLimit: 2,
            frame: { width: 120 },
          },
        ],
      },
    },
  };
  const scored = scoreDesign(truncated, ["small"]);
  assert.equal(scored.check.ok, true);
  assert.equal(scored.rubric.renders, true);
  assert.ok(fitWarnings(scored.check.warnings).some((issue) => issue.code === "text-ellipsis"));
  assert.equal(scored.rubric.fits, false);
});

test("design colors and text do not look like render failures to the rubric", () => {
  const base = pruneDesign(design("countdown.json"), ["small"]);
  const palette = base["palette"] as { [key: string]: unknown };
  const paletteDark = base["paletteDark"] as { [key: string]: unknown };
  const red = pruneDesign(
    {
      ...base,
      palette: { ...palette, accent: "#FF3B30" },
      paletteDark: { ...paletteDark, accent: "#FF3B30" },
    },
    ["small"],
  );
  const scored = scoreDesign(red, ["small"]);
  assert.equal(scored.rubric.sizes.small.errorBoxes, false);
  assert.equal(scored.rubric.sizes.small.rendered, true);
  assert.equal(scored.rubric.renders, true);

  const spoof = pruneDesign(design("countdown.json"), ["small"]);
  const layouts = spoof["layouts"] as { small: { children: unknown[] } };
  layouts.small.children.unshift({ type: "text", value: "No small layout", font: { size: 12 }, color: "ink" });
  const textScored = scoreDesign(spoof, ["small"]);
  assert.equal(textScored.rubric.sizes.small.missingLayout, false);
  assert.equal(textScored.rubric.sizes.small.rendered, true);
});

test("a design without a requested layout does not render", () => {
  const smallOnly = pruneDesign(design("countdown.json"), ["small"]);
  const scored = scoreDesign(smallOnly, ["small", "medium"]);
  assert.equal(scored.rubric.renders, false);
  assert.equal(scored.rubric.sizes.small.rendered, true);
  assert.equal(scored.rubric.sizes.medium.missingLayout, true);
  assert.equal(scored.rubric.fits, true);
});

test("an invalid design fails renders even with no fit warnings", () => {
  const invalid = { ...design("countdown.json"), version: 2 };
  const scored = scoreDesign(invalid, ["small"]);
  assert.equal(scored.check.ok, false);
  assert.equal(scored.rubric.renders, false);
  assert.equal(scored.rubric.fits, true);
});

test("summarize counts first try, repair, final, times, and failure codes", () => {
  const items: ItemResult[] = [
    item({ id: "a", okFirstTry: true, finalOk: true, attempts: 1, totalMs: 10_000, timeToFirstDeltaMs: 500 }),
    item({ id: "b", okAfterRepair: true, finalOk: true, attempts: 2, totalMs: 20_000, timeToFirstDeltaMs: 1_500 }),
    item({
      id: "c",
      totalMs: 30_000,
      timeToFirstDeltaMs: 2_500,
      errors: [
        { path: "layouts.small", code: "unknown-field", message: "Nope." },
        { path: "layouts.small", code: "unknown-field", message: "Again." },
        { path: "layouts.small", code: "bad-color", message: "Nope." },
      ],
    }),
  ];
  const summary = summarize(items);
  assert.equal(summary.total, 3);
  assert.equal(summary.firstTry, 1);
  assert.equal(summary.afterRepair, 1);
  assert.equal(summary.final, 2);
  assert.equal(summary.firstTryRate, 1 / 3);
  assert.equal(summary.finalRate, 2 / 3);
  assert.equal(summary.medianTotalMs, 20_000);
  assert.equal(summary.p90TotalMs, 30_000);
  assert.deepEqual(summary.failureCodes.map((row) => row.code), ["unknown-field", "bad-color"]);
  assert.equal(summary.failureCodes[0].count, 2);
  assert.deepEqual(summary.failures, [{ id: "c", codes: ["unknown-field", "bad-color"] }]);
  assert.equal(percent(2 / 3), "66.7%");
});

test("the report contains prompts, intents, widgets, issues, and score inputs", () => {
  const countdown = design("countdown.json");
  const week = design("week.json");
  const run: EvalRun = {
    model: "test/model",
    date: "2026-12-10",
    createdAt: "2026-12-10T09:30:00.000Z",
    updatedAt: "2026-12-10T09:30:00.000Z",
    prompts: 2,
    items: [
      item({
        id: "countdown-one",
        prompt: "a fixed countdown",
        intent: "show the days",
        sizes: ["small"],
        okFirstTry: true,
        finalOk: true,
        attempts: 1,
        design: pruneDesign(countdown, ["small"]),
        rubric: scoreDesign(pruneDesign(countdown, ["small"]), ["small"]).rubric,
      }),
      item({
        id: "week-two",
        prompt: "a fixed week",
        intent: "show the week",
        sizes: ["medium"],
        okAfterRepair: true,
        finalOk: true,
        attempts: 2,
        design: pruneDesign(week, ["medium"]),
        errors: [],
        rubric: scoreDesign(pruneDesign(week, ["medium"]), ["medium"]).rubric,
      }),
    ],
  };
  const html = buildReportHtml(run);
  assert.match(html, /countdown-one/);
  assert.match(html, /a fixed countdown/);
  assert.match(html, /show the days/);
  assert.match(html, /week-two/);
  assert.match(html, /class="score"/);
  assert.match(html, /data-field="follows"/);
  assert.match(html, /data-field="designed"/);
  assert.match(html, /Export scores\.json/);
  assert.match(html, /Valid final|valid final/);
  assert.match(html, /sill-widget/);
  assert.equal(pageCount(run), 1);
  const markdown = summaryMarkdown(run);
  assert.match(markdown, /Valid on the first try: 1\/2/);
  assert.match(markdown, /## Per prompt/);
  assert.match(markdown, /\| countdown-one \| pass \| 1 \| - \|/);
  assert.match(markdown, /\| week-two \| pass \| 2 \| - \|/);
  assert.match(markdown, /## First look/);
});

test("prompts.json holds 50 unique prompts with the required mix and five edits", () => {
  const prompts = loadPrompts(join(root, "evals", "prompts.json"));
  assert.equal(prompts.length, 50);
  assert.equal(new Set(prompts.map((prompt) => prompt.id)).size, 50);
  const bySize = new Map<string, number>();
  for (const prompt of prompts) {
    const key = prompt.sizes.join("+");
    bySize.set(key, (bySize.get(key) ?? 0) + 1);
  }
  assert.equal(bySize.get("small"), 20);
  assert.equal(bySize.get("medium"), 15);
  assert.equal(bySize.get("large"), 10);
  assert.equal(bySize.get("small+medium+large"), 5);
  const edits = prompts.filter((prompt) => prompt.mode === "edit");
  assert.equal(edits.length, 5);
  for (const edit of edits) assert.ok(typeof edit.base === "string" && edit.base.length > 0);
  const examplePrompts = (readJson(join(examples, "index.json")) as unknown as { prompt: string }[]).map((entry) => entry.prompt);
  for (const prompt of prompts) assert.ok(!examplePrompts.includes(prompt.prompt), `${prompt.id} copies an example prompt`);
  for (const prompt of prompts) assert.doesNotMatch(JSON.stringify(prompt), /[\u2014\u2013]/);
});

test("selectPrompts filters by id and limit", () => {
  const prompts: EvalPrompt[] = loadPrompts(join(root, "evals", "prompts.json"));
  assert.equal(selectPrompts(prompts, ["small-water"]).length, 1);
  assert.equal(selectPrompts(prompts, undefined, 3).length, 3);
  assert.equal(selectPrompts(prompts, ["small-water", "medium-sleep"], 1).length, 1);
  assert.throws(() => selectPrompts(prompts, ["not-real"]), /Unknown prompt ids/);
  assert.equal(modelSlug("opencode-go/deepseek-v4.1-flash"), "opencode-go-deepseek-v4-1-flash");
});

test("an edit base resolves from an example path and is pruned to the requested size", () => {
  const base = resolveBaseDesign({
    base: "lang/examples/week.json",
    sizes: ["large"],
    root,
    items: [],
  }) as { layouts: { [key: string]: unknown } };
  assert.deepEqual(Object.keys(base.layouts), ["large"]);
});

test("the fake provider gives the generation loop something to repair", async () => {
  const valid = pruneDesign(design("week.json"), ["medium"]);
  const provider = fakeProvider([JSON.stringify({ ...valid, version: 2 }), JSON.stringify(valid)]);
  const requests: StreamRequest[] = [];
  const wrapped: Provider = {
    name: "wrapped",
    async *stream(request: StreamRequest): AsyncGenerator<string> {
      requests.push(request);
      yield* provider.stream(request);
    },
  };
  const result = await generateWidget({
    provider: wrapped,
    mode: "create",
    prompt: "a week tile",
    sizes: ["medium"],
    now: EVAL_NOW,
  });
  assert.equal(result.ok, true);
  assert.equal(result.attempts, 2);
  assert.equal(requests.length, 2);
  assert.match(requests[1].system, /Repairing a Sill widget/);
});
