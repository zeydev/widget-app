// Seeded generator for the Swift parity expression fixtures.
//
// Run with: node tools/gen_expression_fixtures.ts
// Appends new cases to
// Packages/WidgetCore/Tests/WidgetCoreTests/Fixtures/expressions.json,
// preserving every existing case in place. Re-running with the same
// seeds appends nothing: candidates are deduplicated on expr + ctx
// against the cases already in the file, and the script verifies after
// writing that the old entries are unchanged and the count grew by
// exactly the number of appended cases.
//
// Expected values are never hand-written. Every candidate is run
// through evaluate() from lang/expr.ts with a ctx built by
// buildContext() from lang/context.ts (or the shared base context from
// lang/expr-cases.ts), serialized the same way scripts/gen-fixtures.ts
// serializes ctx, and only then written out.
//
// Seeds (mulberry32, one per section; change a seed to append a fresh
// set of picks for that section):
//   arithmetic  2026121101  integer/float identities, min/max/abs/round
//   strings     2026121102  upper/lower/len/plural/concat/compare picks
//   format      2026121103  format/pad number and pattern picks
//   timezones   2026121104  random instant/zone picks (the DST-boundary
//                           instants themselves are listed explicitly
//                           in tzCases() so the boundaries stay exact)
//   countdown   2026121105  countdown target picks
//   errors      2026121106  type-error/null operand picks
//   misc        2026121107  custom data/weather/item context picks
//
// The fixture format is { expr, ctx, expected } (see ParityTests.swift
// in Packages/WidgetCore). There is no template field, so interpolation
// coverage comes from evaluate() results that interpolate() would
// render through valueToString: numbers (including -0 and repeating
// floats), booleans, strings, null, arrays, and objects. Cases whose
// expected value is a Date, or contains one, are skipped because JSON
// has no date type and the Swift harness compares structured values.

import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { buildContext } from "../lang/context.ts";
import type { WeatherSample } from "../lang/context.ts";
import { baseCtx } from "../lang/expr-cases.ts";
import { evaluate } from "../lang/expr.ts";
import type { Ctx, Value } from "../lang/expr.ts";

const SEED_ARITHMETIC = 2026121101;
const SEED_STRINGS = 2026121102;
const SEED_FORMAT = 2026121103;
const SEED_TIMEZONES = 2026121104;
const SEED_COUNTDOWN = 2026121105;
const SEED_ERRORS = 2026121106;
const SEED_MISC = 2026121107;

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const targetPath = join(
  root,
  "Packages", "WidgetCore", "Tests", "WidgetCoreTests", "Fixtures", "expressions.json",
);

type FixtureEntry = { expr: string; ctx: unknown; expected: unknown };
type Candidate = { expr: string; ctx: Ctx };

function mulberry32(seed: number): () => number {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

type Rng = {
  int: (min: number, max: number) => number;
  intNonZero: (min: number, max: number) => number;
  pick: <T>(items: readonly T[]) => T;
};

function makeRng(seed: number): Rng {
  const next = mulberry32(seed);
  const int = (min: number, max: number): number =>
    min + Math.floor(next() * (max - min + 1));
  return {
    int,
    intNonZero: (min, max) => {
      let v = int(min, max);
      while (v === 0) v = int(min, max);
      return v;
    },
    pick: (items) => items[Math.floor(next() * items.length)],
  };
}

function numLit(n: number): string {
  return Object.is(n, -0) ? "-0" : String(n);
}

function strLit(s: string): string {
  return JSON.stringify(s);
}

function pad2(n: number): string {
  return String(n).padStart(2, "0");
}

type CtxOptions = {
  now: string;
  timeZone?: string;
  target?: string | null;
  data?: { [k: string]: Value };
  weather?: WeatherSample;
};

function makeCtx(opts: CtxOptions): Ctx {
  const design: { [k: string]: unknown } = {};
  if (opts.data !== undefined) design["data"] = opts.data;
  if (opts.target) design["bindings"] = { countdown: { target: opts.target } };
  return buildContext(design, {
    now: new Date(opts.now),
    timeZone: opts.timeZone ?? "UTC",
    weather: opts.weather,
  });
}

function jsonValue(v: unknown): unknown {
  return JSON.parse(JSON.stringify(v)) as unknown;
}

function containsDate(v: Value): boolean {
  if (v instanceof Date) return true;
  if (Array.isArray(v)) return v.some(containsDate);
  if (v !== null && typeof v === "object") {
    return Object.values(v as { [k: string]: Value }).some(containsDate);
  }
  return false;
}

function arithmeticCases(): Candidate[] {
  const rng = makeRng(SEED_ARITHMETIC);
  const ctx = baseCtx();
  const out: Candidate[] = [];
  for (let i = 0; i < 16; i++) {
    const a = rng.int(-500, 500);
    const b = rng.int(-99, 99);
    const c = rng.int(-12, 12);
    const d = rng.intNonZero(-99, 99);
    const halves = rng.int(-400, 400) / 2;
    let expr = "";
    switch (i % 8) {
      case 0: expr = `${numLit(a)} + ${numLit(b)} - ${numLit(b)}`; break;
      case 1: expr = `(${numLit(a)} + ${numLit(b)}) * ${numLit(c)} - ${numLit(a)} * ${numLit(c)} - ${numLit(b)} * ${numLit(c)}`; break;
      case 2: expr = `${numLit(a)} * ${numLit(d)} / ${numLit(d)}`; break;
      case 3: expr = `${numLit(a)} + ${numLit(b)} + ${numLit(c)} == ${numLit(a)} + (${numLit(b)} + ${numLit(c)})`; break;
      case 4: expr = `${numLit(a)} % ${numLit(d)}`; break;
      case 5: expr = `max(${numLit(a)}, ${numLit(b)}) - min(${numLit(a)}, ${numLit(b)})`; break;
      case 6: expr = `abs(${numLit(a)} - ${numLit(b)}) == max(${numLit(a)}, ${numLit(b)}) - min(${numLit(a)}, ${numLit(b)})`; break;
      default: expr = `round(${numLit(halves)})`; break;
    }
    out.push({ expr, ctx });
  }
  return out;
}

const WORDS = [
  "Kyoto", "Lisbon", "RAIN", "cloudy", "Sunny Day", "a", "AbC dEf",
  "mountain", "light-jacket", "x1", "Hello World", "MADRID",
  "Café", "Zürich", "naïve", "trail-mix",
];

function stringCases(): Candidate[] {
  const rng = makeRng(SEED_STRINGS);
  const ctx = baseCtx();
  const out: Candidate[] = [];
  for (let i = 0; i < 16; i++) {
    const s1 = rng.pick(WORDS);
    const s2 = rng.pick(WORDS);
    const n = rng.pick([-1, 0, 1, 2, 3, 15]);
    let expr = "";
    switch (i % 8) {
      case 0: expr = `upper(${strLit(s1)})`; break;
      case 1: expr = `lower(${strLit(s1)})`; break;
      case 2: expr = `len(${strLit(s1)} + ${strLit(s2)})`; break;
      case 3: expr = `${strLit(s1)} + ${strLit(s2)}`; break;
      case 4: expr = `${strLit(s1)} < ${strLit(s2)}`; break;
      case 5: expr = `plural(${numLit(n)}, "day", "days")`; break;
      case 6: expr = `upper(${strLit(s1)}) == ${strLit(s1.toUpperCase())}`; break;
      default: expr = `len(upper(${strLit(s1)}))`; break;
    }
    out.push({ expr, ctx });
  }
  return out;
}

const FORMAT_PATTERNS = ["0", "0.0", "0.00", "#,##0", "#,##0.0"];

function formatCases(): Candidate[] {
  const rng = makeRng(SEED_FORMAT);
  const ctx = baseCtx();
  const out: Candidate[] = [];
  for (let i = 0; i < 6; i++) {
    const cents = rng.int(-2000000, 2000000) / 100;
    out.push({ expr: `format(${numLit(cents)}, ${strLit(FORMAT_PATTERNS[i % FORMAT_PATTERNS.length])})`, ctx });
  }
  for (let i = 0; i < 3; i++) {
    const n = rng.int(-999, 999);
    const w = rng.pick([0, 1, 2, 3, 5]);
    out.push({ expr: `pad(${numLit(n)}, ${numLit(w)})`, ctx });
  }
  out.push({ expr: `pad(-${numLit(rng.int(1, 99))}, 3)`, ctx });
  out.push({ expr: `pad(date.minute, 2)`, ctx });
  out.push({ expr: `format(countdown.totalHours, "#,##0")`, ctx });
  return out;
}

type TzEntry = { now: string; timeZone: string; exprs: string[] };

function tzCases(): Candidate[] {
  const out: Candidate[] = [];
  // Fixed DST-boundary pairs: the instant just before and just after
  // each transition, so both sides of the jump are pinned.
  const entries: TzEntry[] = [
    // US spring forward 2026-03-08: 2:00 EST becomes 3:00 EDT.
    { now: "2026-03-08T06:30:00Z", timeZone: "America/New_York", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "h:mm a")'] },
    { now: "2026-03-08T07:30:00Z", timeZone: "America/New_York", exprs: ['dateFormat(date.now, "HH:mm")', "date.day"] },
    // US fall back 2026-11-01: 1:30 occurs twice, EDT then EST.
    { now: "2026-11-01T05:30:00Z", timeZone: "America/New_York", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "EEE, MMM d")'] },
    { now: "2026-11-01T06:30:00Z", timeZone: "America/New_York", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "h:mm a")'] },
    // London spring forward 2026-03-29: 1:00 GMT becomes 2:00 BST.
    { now: "2026-03-29T00:30:00Z", timeZone: "Europe/London", exprs: ['dateFormat(date.now, "HH:mm")', "date.hour"] },
    { now: "2026-03-29T01:30:00Z", timeZone: "Europe/London", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "EEE, MMM d")'] },
    // Auckland fall back 2026-04-05: 3:00 NZDT becomes 2:00 NZST.
    { now: "2026-04-04T13:30:00Z", timeZone: "Pacific/Auckland", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "EEE, MMM d")'] },
    { now: "2026-04-04T14:30:00Z", timeZone: "Pacific/Auckland", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "h:mm a")'] },
    // Quarter-hour offsets.
    { now: "2026-12-10T09:30:00Z", timeZone: "Asia/Kathmandu", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "h:mm a")'] },
    { now: "2026-12-10T09:30:00Z", timeZone: "Pacific/Chatham", exprs: ['dateFormat(date.now, "HH:mm")', 'dateFormat(date.now, "EEE, MMM d")'] },
    // Same instant on different calendar dates across the dateline.
    { now: "2026-01-01T00:30:00Z", timeZone: "America/Los_Angeles", exprs: ['dateFormat(date.now, "EEE, MMM d")', "date.year"] },
    { now: "2026-01-01T00:30:00Z", timeZone: "Pacific/Auckland", exprs: ['dateFormat(date.now, "EEE, MMM d")', "date.day"] },
    // Leap day, and a year boundary where daysUntil depends on the zone.
    { now: "2024-02-29T12:00:00Z", timeZone: "UTC", exprs: ['dateFormat(date.now, "MMMM d")', 'daysUntil("2024-03-01")'] },
    { now: "2026-12-31T23:30:00Z", timeZone: "Pacific/Auckland", exprs: ['daysUntil("2027-01-01")'] },
    { now: "2026-12-31T23:30:00Z", timeZone: "UTC", exprs: ['daysUntil("2027-01-01")'] },
    // Negative offset (Americas): a zone-less date is midnight in the
    // context zone, not UTC midnight, so 2026-12-11 is 1 whole day from
    // 2026-12-10 04:30 EST; reading the target as UTC midnight would
    // roll it back to Dec 10 local and give 0.
    { now: "2026-12-10T09:30:00Z", timeZone: "America/New_York", exprs: ['daysUntil("2026-12-11")'] },
  ];
  for (const entry of entries) {
    const ctx = makeCtx({ now: entry.now, timeZone: entry.timeZone });
    for (const expr of entry.exprs) out.push({ expr, ctx });
  }

  // Seeded random instants/zones for breadth beyond the fixed pairs.
  const rng = makeRng(SEED_TIMEZONES);
  const zones = [
    "UTC", "America/New_York", "America/Los_Angeles", "Europe/London",
    "Europe/Berlin", "Asia/Kathmandu", "Asia/Tokyo", "Australia/Sydney",
    "Pacific/Auckland", "Pacific/Chatham",
  ];
  const patterns = [
    'dateFormat(date.now, "HH:mm")',
    'dateFormat(date.now, "h:mm a")',
    'dateFormat(date.now, "EEE HH:mm")',
  ];
  for (let i = 0; i < 6; i++) {
    const now = `2026-${pad2(rng.int(1, 12))}-${pad2(rng.int(1, 28))}T${pad2(rng.int(0, 23))}:${pad2(rng.pick([0, 15, 30, 45]))}:00Z`;
    const ctx = makeCtx({ now, timeZone: rng.pick(zones) });
    out.push({ expr: patterns[i % patterns.length], ctx });
  }
  return out;
}

function countdownCases(): Candidate[] {
  const rng = makeRng(SEED_COUNTDOWN);
  const baseNow = "2026-12-10T09:30:00Z";
  const targets: { target: string; exprs: string[] }[] = [
    { target: "2026-12-01T00:00:00Z", exprs: ["countdown.days", 'countdown.isPast ? "past" : "soon"'] },
    { target: "2026-12-10T09:30:00Z", exprs: ["countdown.totalHours", "countdown.isPast"] },
    { target: "2026-12-10T11:00:00Z", exprs: ["countdown.hours", "countdown.minutes"] },
    { target: "2026-12-11T11:35:00Z", exprs: ["countdown.days * 24 + countdown.hours", 'plural(countdown.days, "day", "days")'] },
    { target: "2027-12-25T14:30:00Z", exprs: ["countdown.days", "countdown.targetLabel"] },
    { target: "2026-12-10T09:29:00Z", exprs: ["countdown.minutes", "countdown.isPast"] },
  ];
  // One seeded far-future target on top of the fixed boundary list.
  const seededTarget = new Date(
    new Date(baseNow).getTime() + rng.int(200, 800) * 86400000,
  ).toISOString();
  targets.push({ target: seededTarget, exprs: ["countdown.days", "countdown.targetLabel"] });
  const out: Candidate[] = [];
  for (const t of targets) {
    const ctx = makeCtx({ now: baseNow, target: t.target });
    for (const expr of t.exprs) out.push({ expr, ctx });
  }
  const tzCtx = makeCtx({
    now: "2026-01-01T00:00:00Z",
    timeZone: "America/Los_Angeles",
    target: "2026-01-02T02:00:00Z",
  });
  out.push({ expr: "countdown.targetLabel", ctx: tzCtx });
  out.push({ expr: "countdown.days", ctx: tzCtx });
  // No countdown binding at all: the root is absent from the ctx.
  const bare = makeCtx({ now: baseNow });
  out.push({ expr: "countdown.days", ctx: bare });
  out.push({ expr: "countdown ? 1 : 2", ctx: bare });
  return out;
}

function errorCases(): Candidate[] {
  const rng = makeRng(SEED_ERRORS);
  const ctx = baseCtx();
  const a = rng.int(2, 900);
  const b = rng.int(2, 99);
  const s = rng.pick(WORDS);
  const stepLimit = Array.from({ length: 60 }, () => String(b % 10)).join("+");
  const tooLong = Array.from({ length: 101 }, () => "1").join("+");
  const exprs = [
    `${numLit(a)} / 0`,
    `${numLit(a)} % 0`,
    `${numLit(a)} % (${numLit(b)} - ${numLit(b)})`,
    `${strLit(s)} * ${numLit(a)}`,
    `data.temps + ${numLit(a)}`,
    `- ${strLit(s)}`,
    `upper(${numLit(a)})`,
    `len(${numLit(a)})`,
    `round(${strLit("2.5")})`,
    `pad(${numLit(a)}, -1)`,
    `pad(${numLit(a)}, 101)`,
    `pad(${numLit(a)}, 2.5)`,
    `plural(${strLit("1")}, "a", "b")`,
    `dateFormat(${numLit(a)}, "EEE")`,
    `daysUntil(null)`,
    `daysUntil(date.now)`,
    `round(${numLit(a)}, ${numLit(b)})`,
    `${numLit(a)} +`,
    `"unterminated`,
    `data.temps[${strLit("1")}]`,
    `data.trip[0]`,
    ``,
    stepLimit,
    tooLong,
    `1e308 * 10`,
  ];
  return exprs.map((expr) => ({ expr, ctx }));
}

function miscCases(): Candidate[] {
  const rng = makeRng(SEED_MISC);
  const out: Candidate[] = [];
  const data: { [k: string]: Value } = {
    scores: [10, 20, 30],
    label: "Final",
    passed: true,
    attempts: 0,
    emptyText: "",
    owner: { name: "Alex" },
    nested: { deep: { value: 42 } },
  };
  const dataCtx = makeCtx({
    now: "2026-12-10T09:30:00Z",
    target: "2026-12-25T14:30:00Z",
    data,
  });
  for (const expr of [
    "data.scores[0] + data.scores[2]",
    `data.scores[${rng.int(0, 2)}] * 2`,
    "len(data.scores)",
    "data.nested.deep.value * 2",
    "data.attempts ? 1 : 2",
    "data.scores",
    "data.owner",
  ]) {
    out.push({ expr, ctx: dataCtx });
  }

  const weatherCtx = makeCtx({
    now: "2026-12-10T09:30:00Z",
    weather: {
      place: "Rovaniemi",
      temp: -3.5,
      high: 0,
      low: -8,
      condition: "Snow",
      symbol: "snow",
      hourly: [
        { hour: "10:00", temp: -3, symbol: "snow" },
        { hour: "11:00", temp: -2, symbol: "snow" },
      ],
    },
  });
  for (const expr of [
    "weather.temp - weather.low",
    "upper(weather.condition)",
    "weather.hourly[1].temp",
  ]) {
    out.push({ expr, ctx: weatherCtx });
  }

  const itemCtx = {
    ...baseCtx(),
    item: { name: "Swim", done: false, reps: 12 } as Value,
    index: 0 as Value,
  } as Ctx;
  out.push({ expr: 'item.done ? "done" : "todo"', ctx: itemCtx });
  const indexCtx = { ...itemCtx, index: 5 as Value } as Ctx;
  out.push({ expr: "index + item.reps", ctx: indexCtx });

  // Interpolation-adjacent scalars: -0 renders as "0", and a Date
  // compared to itself is a plain boolean (the Date itself is never
  // the expected value, so the fixture stays representable).
  const base = baseCtx();
  out.push({ expr: "0 * -1", ctx: base });
  out.push({ expr: "date.now == date.now", ctx: base });
  return out;
}

const SECTIONS: { name: string; build: () => Candidate[] }[] = [
  { name: "arithmetic", build: arithmeticCases },
  { name: "strings", build: stringCases },
  { name: "format", build: formatCases },
  { name: "timezones", build: tzCases },
  { name: "countdown", build: countdownCases },
  { name: "errors", build: errorCases },
  { name: "misc", build: miscCases },
];

function entryKey(expr: string, ctx: unknown): string {
  return JSON.stringify({ expr, ctx });
}

function main(): void {
  const existingText = readFileSync(targetPath, "utf8");
  const existing = JSON.parse(existingText) as FixtureEntry[];
  assert.ok(Array.isArray(existing), "fixture file must hold an array");
  const before = existing.length;
  const roundTrips = existingText === JSON.stringify(existing, null, 2) + "\n";

  const seen = new Set(existing.map((e) => entryKey(e.expr, e.ctx)));
  const appended: FixtureEntry[] = [];
  let generated = 0;
  let skippedDuplicate = 0;
  let skippedDate = 0;
  const perSection: string[] = [];

  for (const section of SECTIONS) {
    const candidates = section.build();
    generated += candidates.length;
    let added = 0;
    for (const candidate of candidates) {
      const actual = evaluate(candidate.expr, candidate.ctx);
      if (containsDate(actual)) {
        skippedDate++;
        continue;
      }
      const entry: FixtureEntry = {
        expr: candidate.expr,
        ctx: jsonValue(candidate.ctx),
        expected: jsonValue(actual),
      };
      const key = entryKey(entry.expr, entry.ctx);
      if (seen.has(key)) {
        skippedDuplicate++;
        continue;
      }
      seen.add(key);
      appended.push(entry);
      added++;
    }
    perSection.push(`${section.name}: ${added}/${candidates.length}`);
  }

  assert.ok(roundTrips, "existing fixture is not in canonical JSON.stringify(…, null, 2) form; refusing to rewrite it");
  const combined = [...existing, ...appended];
  writeFileSync(targetPath, JSON.stringify(combined, null, 2) + "\n", "utf8");

  const reread = JSON.parse(readFileSync(targetPath, "utf8")) as FixtureEntry[];
  assert.equal(reread.length, before + appended.length, "count after append");
  assert.deepEqual(reread.slice(0, before), existing, "existing cases changed");

  console.log(`target: ${targetPath}`);
  console.log(`before: ${before} cases`);
  console.log(`generated: ${generated} (${perSection.join(", ")})`);
  console.log(`skipped: ${skippedDuplicate} duplicate, ${skippedDate} date-valued`);
  console.log(`appended: ${appended.length}`);
  console.log(`after: ${reread.length} cases`);
  console.log("existing prefix verified unchanged: yes");
}

const invoked = process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invoked) main();
