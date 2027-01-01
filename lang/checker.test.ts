import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { check, formatIssues } from "./checker.ts";
import { HEALTH_FIELDS } from "./expr.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

function loadJson(path: string): any {
  return JSON.parse(readFileSync(path, "utf8"));
}

function validDesign(): any {
  return {
    version: 1,
    name: "Test widget",
    data: {
      trip: "Kyoto",
      habits: [
        { name: "Read", done: true },
        { name: "Walk", done: false },
      ],
    },
    bindings: { countdown: { target: "2027-03-14T09:00:00Z" } },
    palette: { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#C9653E", muted: "#A2A6AF" },
    layouts: {
      small: {
        type: "vstack",
        background: "ground",
        padding: 16,
        children: [
          {
            type: "text",
            value: "{{ countdown.days }}",
            font: { size: 32, weight: "regular" },
            color: "ink",
            lineLimit: 1,
          },
        ],
      },
    },
  };
}

function firstText(d: any): any {
  return d.layouts.small.children[0];
}

function codes(result: ReturnType<typeof check>): string[] {
  return result.errors.map((e) => e.code);
}

test("both examples pass with zero errors", () => {
  for (const file of ["countdown.json", "weather.json"]) {
    const design = loadJson(join(root, "lang", "examples", file));
    const result = check(design);
    assert.deepEqual(result.errors, [], `${file}: ${formatIssues(result)}`);
    assert.equal(result.ok, true);
  }
});

test("the minimal valid design passes", () => {
  const result = check(validDesign());
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a valid weather binding passes", () => {
  const d = validDesign();
  d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: -9.1393, units: "metric" };
  firstText(d).value = "{{ weather.temp }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a valid imperial weather binding passes", () => {
  const d = validDesign();
  d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: -9.1393, units: "imperial" };
  firstText(d).value = "{{ weather.temp }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a weather binding at the coordinate boundaries passes", () => {
  const d = validDesign();
  d.bindings.weather = { place: "Lisbon", latitude: 90, longitude: 180, units: "metric" };
  firstText(d).value = "{{ weather.temp }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a weather binding at the negative coordinate boundaries passes", () => {
  const d = validDesign();
  d.bindings.weather = { place: "Lisbon", latitude: -90, longitude: -180, units: "metric" };
  firstText(d).value = "{{ weather.temp }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a weather binding with an exactly 400 character place passes", () => {
  const d = validDesign();
  d.bindings.weather = { place: "x".repeat(400), latitude: 38.7223, longitude: -9.1393, units: "metric" };
  firstText(d).value = "{{ weather.temp }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("valid buttons pass for every action kind", () => {
  const d = validDesign();
  d.layouts.small.children = [
    { type: "button", label: "+1", symbol: "plus", action: "increment", stateKey: "glasses", amount: 1, background: "accent", cornerRadius: 10, padding: { horizontal: 12, vertical: 8 } },
    { type: "button", label: "-1", action: "decrement", stateKey: "glasses", amount: 1 },
    { type: "button", symbol: "checkmark.circle", action: "toggle", stateKey: "goalMet" },
    { type: "button", label: "Reset", action: "set", stateKey: "glasses", value: 0 },
    { type: "button", label: "{{ state.glasses == null ? \"0\" : state.glasses }}", action: "set", stateKey: "note", value: "hi" },
  ];
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("image ref with a per-user photo asset id passes", () => {
  const d = validDesign();
  d.layouts.small.children[0] = { type: "image", ref: "photo-abc-123" };
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("image ref boundary values pass", () => {
  for (const ref of ["a", "a_b", "a".repeat(64)]) {
    const d = validDesign();
    d.layouts.small.children[0] = { type: "image", ref };
    const result = check(d);
    assert.deepEqual(result.errors, [], `ref ${JSON.stringify(ref)}: ${formatIssues(result)}`);
  }
});

test("a valid calendar binding passes", () => {
  const d = validDesign();
  d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 7 };
  firstText(d).value = "{{ calendar.todayCount }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a valid reminders binding passes", () => {
  const d = validDesign();
  d.bindings.reminders = {};
  firstText(d).value = "{{ reminders.openCount }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("valid calendar and reminders bindings together pass", () => {
  const d = validDesign();
  d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 7 };
  d.bindings.reminders = {};
  firstText(d).value = "{{ calendar.todayCount }} {{ reminders.openCount }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a calendar binding at the lookahead boundaries passes", () => {
  for (const lookaheadDays of [1, 30]) {
    const d = validDesign();
    d.bindings.calendar = { calendarID: "x".repeat(400), lookaheadDays };
    firstText(d).value = "{{ calendar.next.title }}";
    const result = check(d);
    assert.deepEqual(result.errors, [], formatIssues(result));
  }
});

test("a malformed countdown binding does not mask calendar binding errors", () => {
  const d = validDesign();
  d.bindings.countdown = "oops";
  d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 31 };
  firstText(d).value = "{{ calendar.todayCount }}";
  const result = check(d);
  assert.ok(
    result.errors.some((e) => e.code === "schema-wrong-type" && e.path === "bindings.countdown"),
    formatIssues(result),
  );
  assert.ok(
    result.errors.some((e) => e.code === "schema-bad-value" && e.path === "bindings.calendar.lookaheadDays"),
    formatIssues(result),
  );
});

test("a valid health binding passes", () => {
  const d = validDesign();
  d.bindings.health = { metrics: ["steps", "distance", "sleep"] };
  firstText(d).value = "{{ health.steps }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a button with an exactly 400 character label passes", () => {
  const d = validDesign();
  d.layouts.small.children = [
    { type: "button", label: "x".repeat(400), action: "increment", stateKey: "glasses", amount: 1 },
  ];
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("the water, mindful, and rings metrics pass and expose their fields", () => {
  const d = validDesign();
  d.bindings.health = { metrics: ["water", "mindful", "rings", "activeEnergy"] };
  firstText(d).value = "{{ health.waterLiters }} {{ health.mindfulMinutes }} {{ health.moveGoal }} {{ health.exerciseGoal }} {{ health.standGoal }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("music binding accepts known modes and rejects a bad mode", () => {
  for (const mode of ["recent", "heavyRotation"]) {
    const d = validDesign();
    d.bindings.music = { mode };
    const result = check(d);
    assert.deepEqual(result.errors, [], formatIssues(result));
  }

  const bad = validDesign();
  bad.bindings.music = { mode: "library" };
  const badHit = check(bad).errors.find((e) => e.path === "bindings.music.mode");
  assert.equal(badHit?.code, "schema-bad-value");
  assert.match(badHit?.message ?? "", /Known: recent, heavyRotation/);

  const missing = validDesign();
  missing.bindings.music = {};
  const missingHit = check(missing).errors.find((e) => e.path === "bindings.music.mode");
  assert.equal(missingHit?.code, "schema-missing-field");

  const extra = validDesign();
  extra.bindings.music = { mode: "recent", limit: 5 };
  const extraHit = check(extra).errors.find((e) => e.path === "bindings.music.limit");
  assert.equal(extraHit?.code, "schema-unknown-field");
});

test("music fields require the music binding", () => {
  const without = validDesign();
  firstText(without).value = "{{ music.latest.title }}";
  const missing = check(without).errors.find((e) => e.code === "music-missing-binding");
  assert.ok(missing, "music.* without bindings.music must be an error");

  const withBinding = validDesign();
  withBinding.bindings.music = { mode: "recent" };
  firstText(withBinding).value = "{{ music.status == \"ok\" ? music.latest.title : \"No music\" }}";
  const ok = check(withBinding);
  assert.deepEqual(ok.errors, [], formatIssues(ok));

  const unknownField = validDesign();
  unknownField.bindings.music = { mode: "recent" };
  firstText(unknownField).value = "{{ music.artwork }}";
  const hit = check(unknownField).errors.find((e) => e.code === "expr-unknown-field");
  assert.match(hit?.message ?? "", /Unknown music field "artwork"/);
});

test("focus fields require the focus binding", () => {
  const without = validDesign();
  firstText(without).value = "{{ focus.isOn }}";
  const missing = check(without).errors.find((e) => e.code === "focus-missing-binding");
  assert.ok(missing, "focus.* without bindings.focus must be an error");

  const withBinding = validDesign();
  withBinding.bindings.focus = {};
  firstText(withBinding).value = "{{ focus.isOn ? \"Focus on\" : focus.status }}";
  const ok = check(withBinding);
  assert.deepEqual(ok.errors, [], formatIssues(ok));

  const unknownField = validDesign();
  unknownField.bindings.focus = {};
  firstText(unknownField).value = "{{ focus.mode }}";
  const hit = check(unknownField).errors.find((e) => e.code === "expr-unknown-field");
  assert.match(hit?.message ?? "", /Unknown focus field "mode"/);

  const extraKey = validDesign();
  extraKey.bindings.focus = { mode: "work" };
  const extra = check(extraKey).errors.find((e) => e.code === "schema-unknown-field" && e.path === "bindings.focus.mode");
  assert.ok(extra, "keys inside bindings.focus must be schema errors");
});

test("home fields require the home binding", () => {
  const without = validDesign();
  firstText(without).value = "{{ home.lightsOn }}";
  const missing = check(without).errors.find((e) => e.code === "home-missing-binding");
  assert.ok(missing, "home.* without bindings.home must be an error");

  const withBinding = validDesign();
  withBinding.bindings.home = {};
  firstText(withBinding).value = "{{ home.status == \"ok\" ? home.name : \"No home\" }}";
  const ok = check(withBinding);
  assert.deepEqual(ok.errors, [], formatIssues(ok));

  const unknownField = validDesign();
  unknownField.bindings.home = {};
  firstText(unknownField).value = "{{ home.scenes }}";
  const hit = check(unknownField).errors.find((e) => e.code === "expr-unknown-field");
  assert.match(hit?.message ?? "", /Unknown home field "scenes"/);

  const extraKey = validDesign();
  extraKey.bindings.home = { room: "Kitchen" };
  const extra = check(extraKey).errors.find((e) => e.code === "schema-unknown-field" && e.path === "bindings.home.room");
  assert.ok(extra, "keys inside bindings.home must be schema errors");
});

test("a valid single-metric health binding passes", () => {
  const d = validDesign();
  d.bindings.health = { metrics: ["sleep"] };
  firstText(d).value = "{{ health.sleepMinutes }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("health binding errors name the bad metric and the duplicate", () => {
  const unknown = validDesign();
  unknown.bindings.health = { metrics: ["calories"] };
  unknown.layouts.small.children[0].value = "{{ health.steps }}";
  const unknownResult = check(unknown);
  const unknownHit = unknownResult.errors.find((e) => e.code === "schema-bad-value" && e.path === "bindings.health.metrics");
  assert.equal(unknownHit?.message, 'health metrics value "calories" is not valid. Known: steps, distance, sleep, heartRate, restingHeartRate, hrv, spo2, respiratoryRate, vo2Max, activeEnergy, basalEnergy, exerciseMinutes, standHours, weight, height, flightsClimbed, walkingSpeed, stepLength, bodyMassIndex, workouts, water, mindful, rings.');

  const dup = validDesign();
  dup.bindings.health = { metrics: ["steps", "steps"] };
  dup.layouts.small.children[0].value = "{{ health.steps }}";
  const dupResult = check(dup);
  const dupHit = dupResult.errors.find((e) => e.code === "schema-bad-value" && e.path === "bindings.health.metrics");
  assert.equal(dupHit?.message, 'health metrics value "steps" is duplicated.');
});

test("a valid web binding passes", () => {
  const d = validDesign();
  d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 };
  firstText(d).value = "{{ web.price }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("a web refresh interval of exactly the 15 minute minimum passes", () => {
  const d = validDesign();
  d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 15 };
  firstText(d).value = "{{ web.price }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("web boundary values at the limits pass", () => {
  const sixteen = validDesign();
  sixteen.bindings.web = {
    url: "https://example.com/feed.json",
    mappings: Object.fromEntries(Array.from({ length: 16 }, (_, i) => [`f${i}`, "a"])),
    refreshMinutes: 30,
  };
  firstText(sixteen).value = "{{ web.f0 }}";
  assert.deepEqual(check(sixteen).errors, [], formatIssues(check(sixteen)));

  const alias32 = validDesign();
  const alias = "a".repeat(32);
  alias32.bindings.web = { url: "https://example.com/feed.json", mappings: { [alias]: "data.price" }, refreshMinutes: 30 };
  firstText(alias32).value = `{{ web.${alias} }}`;
  assert.deepEqual(check(alias32).errors, [], formatIssues(check(alias32)));

  const url400 = validDesign();
  const prefix = "https://example.com/";
  const url = prefix + "x".repeat(400 - prefix.length);
  assert.equal(url.length, 400);
  url400.bindings.web = { url, mappings: { price: "data.price" }, refreshMinutes: 30 };
  firstText(url400).value = "{{ web.price }}";
  assert.deepEqual(check(url400).errors, [], formatIssues(check(url400)));

  const path8 = validDesign();
  path8.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "a.b.c.d.e.f.g.h" }, refreshMinutes: 30 };
  firstText(path8).value = "{{ web.price }}";
  assert.deepEqual(check(path8).errors, [], formatIssues(check(path8)));

  const path200 = validDesign();
  path200.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "a".repeat(200) }, refreshMinutes: 30 };
  firstText(path200).value = "{{ web.price }}";
  assert.deepEqual(check(path200).errors, [], formatIssues(check(path200)));
});

test("web url with a public literal and the default port passes", () => {
  for (const url of ["https://8.8.8.8/feed.json", "https://example.com:443/feed.json", "https://[::ffff:0:808:808]/feed.json"]) {
    const d = validDesign();
    d.bindings.web = { url, mappings: { price: "data.price" }, refreshMinutes: 30 };
    firstText(d).value = "{{ web.price }}";
    const result = check(d);
    assert.deepEqual(result.errors, [], url);
  }
});

test("web binding errors name the credentials and the minimum refresh", () => {
  const creds = validDesign();
  creds.bindings.web = { url: "https://user:pass@example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 };
  const credsHit = check(creds).errors.find((e) => e.code === "schema-bad-value" && e.path === "bindings.web.url");
  assert.equal(credsHit?.message, "web URL must not contain credentials.");

  const sub15 = validDesign();
  sub15.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 14 };
  const sub15Hit = check(sub15).errors.find((e) => e.code === "schema-bad-value" && e.path === "bindings.web.refreshMinutes");
  assert.match(sub15Hit?.message ?? "", /at least 15/);
});

test("every health field is documented in docs/widget-language.md", () => {
  const docs = readFileSync(join(root, "docs", "widget-language.md"), "utf8");
  for (const field of HEALTH_FIELDS) {
    assert.ok(docs.includes(`health.${field}`), `docs/widget-language.md must document health.${field}`);
  }
  // Same-line unit pins: field and unit on one table line.
  for (const pattern of [/health\.distance.*meters/, /health\.sleepMinutes.*minutes/, /health\.sleepAverageMinutes.*minutes/]) {
    assert.ok(pattern.test(docs), `docs/widget-language.md must state the unit on the ${pattern} line`);
  }
});

test("the documented web binding example passes the checker", () => {
  const docs = readFileSync(join(root, "docs", "widget-language.md"), "utf8");
  const blocks = [...docs.matchAll(/```json\n([\s\S]*?)```/g)].map((m) => m[1]);
  const block = blocks.find((b) => b.includes('"price": "data.price"'));
  assert.ok(block, "docs must contain the worked web binding example");
  const parsed = JSON.parse(`{${block}}`);
  const web = parsed.bindings.web;
  assert.ok(web.url && web.mappings && web.refreshMinutes, "the example must carry the full web binding");
  const d = validDesign();
  d.bindings.web = web;
  firstText(d).value = "{{ web.price }}";
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

type Variant = { name: string; code: string; path: string; mutate: (d: any) => void };

const VARIANTS: Variant[] = [
  {
    name: "unknown top level field", code: "schema-unknown-field", path: "bogus",
    mutate: (d) => { d.bogus = 1; },
  },
  {
    name: "bad version", code: "schema-bad-value", path: "version",
    mutate: (d) => { d.version = 2; },
  },
  {
    name: "missing name", code: "schema-missing-field", path: "name",
    mutate: (d) => { delete d.name; },
  },
  {
    name: "empty layouts", code: "schema-bad-value", path: "layouts",
    mutate: (d) => { d.layouts = {}; },
  },
  {
    name: "unknown layout size", code: "schema-unknown-field", path: "layouts.tiny",
    mutate: (d) => { d.layouts.tiny = d.layouts.small; },
  },
  {
    name: "unknown node field", code: "schema-unknown-field", path: "layouts.small.children[0].bogus",
    mutate: (d) => { firstText(d).bogus = 1; },
  },
  {
    name: "wrong type font size", code: "schema-wrong-type", path: "layouts.small.children[0].font.size",
    mutate: (d) => { firstText(d).font.size = "big"; },
  },
  {
    name: "bad enum alignment", code: "schema-bad-value", path: "layouts.small.alignment",
    mutate: (d) => { d.layouts.small.alignment = "middle"; },
  },
  {
    name: "bad color format", code: "schema-bad-color", path: "layouts.small.children[0].color",
    mutate: (d) => { firstText(d).color = "#12"; },
  },
  {
    name: "unknown palette color", code: "palette-unknown-color", path: "layouts.small.children[0].color",
    mutate: (d) => { firstText(d).color = "accnt"; },
  },
  {
    name: "text too small", code: "text-too-small", path: "layouts.small.children[0].font.size",
    mutate: (d) => { firstText(d).font.size = 8; },
  },
  {
    name: "text too large", code: "limit-text-size", path: "layouts.small.children[0].font.size",
    mutate: (d) => { firstText(d).font.size = 97; },
  },
  {
    name: "expression syntax error", code: "expr-syntax", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ 1 + }}"; },
  },
  {
    name: "unknown function", code: "expr-unknown-function", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ nope(1) }}"; },
  },
  {
    name: "wrong argument count", code: "expr-arity", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ pad(1) }}"; },
  },
  {
    name: "unknown identifier", code: "expr-unknown-identifier", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ foo.bar }}"; },
  },
  {
    name: "unknown date field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ date.foo }}"; },
  },
  {
    name: "unknown weather field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ weather.foo }}"; },
  },
  {
    name: "unknown data key", code: "expr-unknown-data-key", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ data.nope }}"; },
  },
  {
    name: "bad format pattern", code: "expr-bad-pattern", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = '{{ format(1, "0.000") }}'; },
  },
  {
    name: "bad date pattern", code: "expr-bad-pattern", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = '{{ dateFormat(date.now, "YYYY") }}'; },
  },
  {
    name: "item outside foreach", code: "item-outside-foreach", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ item.name }}"; },
  },
  {
    name: "countdown without binding", code: "countdown-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { delete d.bindings; },
  },
  {
    name: "sun without binding", code: "sun-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { d.bindings = { countdown: { target: "2027-03-14T09:00:00Z" } }; firstText(d).value = "{{ sun.progress }}"; },
  },
  {
    name: "foreach over a string", code: "foreach-non-array", path: "layouts.small.children[0].items",
    mutate: (d) => {
      d.layouts.small.children[0] = {
        type: "foreach", items: "data.trip",
        child: { type: "text", value: "x", font: { size: 12 } },
      };
    },
  },
  {
    name: "too many children", code: "limit-children", path: "layouts.small.children",
    mutate: (d) => {
      d.layouts.small.children = Array.from({ length: 25 }, () => ({
        type: "text", value: "x", font: { size: 12 }, color: "ink",
      }));
    },
  },
  {
    name: "missing font", code: "schema-missing-field", path: "layouts.small.children[0].font",
    mutate: (d) => { delete firstText(d).font; },
  },
  {
    name: "bad symbol name", code: "schema-bad-value", path: "layouts.small.children[0].name",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "symbol", name: "Sun Max", fontSize: 14 };
    },
  },
  {
    name: "padding too large", code: "schema-bad-value", path: "layouts.small.padding",
    mutate: (d) => { d.layouts.small.padding = 65; },
  },
  {
    name: "opacity out of range", code: "schema-bad-value", path: "layouts.small.children[0].opacity",
    mutate: (d) => { firstText(d).opacity = 2; },
  },
  {
    name: "image with no source", code: "image-source", path: "layouts.small.children[0]",
    mutate: (d) => { d.layouts.small.children[0] = { type: "image" }; },
  },
  {
    name: "unknown asset", code: "unknown-asset", path: "layouts.small.children[0].asset",
    mutate: (d) => { d.layouts.small.children[0] = { type: "image", asset: "hero.png" }; },
  },
  {
    name: "too many palette colors", code: "limit-palette", path: "palette",
    mutate: (d) => {
      for (let i = 0; i < 13; i++) d.palette[`extra${i}`] = "#123456";
    },
  },
  {
    name: "too many data keys", code: "limit-data-keys", path: "data",
    mutate: (d) => {
      for (let i = 0; i < 31; i++) d.data[`k${i}`] = i;
    },
  },
  {
    name: "gradient with too many stops", code: "limit-gradient-stops", path: "layouts.small.background.stops",
    mutate: (d) => {
      d.layouts.small.background = {
        kind: "linear",
        stops: Array.from({ length: 7 }, () => ({ color: "ground" })),
      };
    },
  },
  {
    name: "path with too many commands", code: "limit-path-commands", path: "layouts.small.children[0].commands",
    mutate: (d) => {
      d.layouts.small.children[0] = {
        type: "path",
        commands: Array.from({ length: 401 }, () => ({ line: [0.5, 0.5] })),
        fill: "accent",
      };
    },
  },
  {
    name: "string too long", code: "limit-string", path: "name",
    mutate: (d) => { d.name = "x".repeat(401); },
  },
  {
    name: "expression too long", code: "expr-too-long", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = `{{ ${"1+".repeat(120)}1 }}`; },
  },
  {
    name: "unknown weather binding field", code: "schema-unknown-field", path: "bindings.weather.bogus",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: -9.1393, units: "metric", bogus: 1 }; },
  },
  {
    name: "missing weather place", code: "schema-missing-field", path: "bindings.weather.place",
    mutate: (d) => { d.bindings.weather = { latitude: 38.7223, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "empty weather place", code: "schema-bad-value", path: "bindings.weather.place",
    mutate: (d) => { d.bindings.weather = { place: "   ", latitude: 38.7223, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "bad weather latitude", code: "schema-bad-value", path: "bindings.weather.latitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 91, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "bad weather latitude below range", code: "schema-bad-value", path: "bindings.weather.latitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: -91, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "wrong type weather longitude", code: "schema-wrong-type", path: "bindings.weather.longitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: "10", units: "metric" }; },
  },
  {
    name: "bad weather longitude", code: "schema-bad-value", path: "bindings.weather.longitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: 181, units: "metric" }; },
  },
  {
    name: "bad weather units", code: "schema-bad-value", path: "bindings.weather.units",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: -9.1393, units: "kelvin" }; },
  },
  {
    name: "missing weather units", code: "schema-missing-field", path: "bindings.weather.units",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: -9.1393 }; },
  },
  {
    name: "weather binding wrong type", code: "schema-wrong-type", path: "bindings.weather",
    mutate: (d) => { d.bindings.weather = "Lisbon"; },
  },
  {
    name: "missing weather latitude", code: "schema-missing-field", path: "bindings.weather.latitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "missing weather longitude", code: "schema-missing-field", path: "bindings.weather.longitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, units: "metric" }; },
  },
  {
    name: "wrong type weather place", code: "schema-wrong-type", path: "bindings.weather.place",
    mutate: (d) => { d.bindings.weather = { place: 42, latitude: 38.7223, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "wrong type weather latitude", code: "schema-wrong-type", path: "bindings.weather.latitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: "38.7223", longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "wrong type weather units", code: "schema-wrong-type", path: "bindings.weather.units",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: 38.7223, longitude: -9.1393, units: 1 }; },
  },
  {
    name: "non-finite weather latitude", code: "schema-wrong-type", path: "bindings.weather.latitude",
    mutate: (d) => { d.bindings.weather = { place: "Lisbon", latitude: NaN, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "too long weather place", code: "schema-bad-value", path: "bindings.weather.place",
    mutate: (d) => { d.bindings.weather = { place: "x".repeat(401), latitude: 38.7223, longitude: -9.1393, units: "metric" }; },
  },
  {
    name: "unknown bindings field", code: "schema-unknown-field", path: "bindings.bogus",
    mutate: (d) => { d.bindings.bogus = 1; },
  },
  {
    name: "unknown calendar binding field", code: "schema-unknown-field", path: "bindings.calendar.bogus",
    mutate: (d) => { d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 7, bogus: 1 }; },
  },
  {
    name: "missing calendarID", code: "schema-missing-field", path: "bindings.calendar.calendarID",
    mutate: (d) => { d.bindings.calendar = { lookaheadDays: 7 }; },
  },
  {
    name: "empty calendarID", code: "schema-bad-value", path: "bindings.calendar.calendarID",
    mutate: (d) => { d.bindings.calendar = { calendarID: "", lookaheadDays: 7 }; },
  },
  {
    name: "too long calendarID", code: "schema-bad-value", path: "bindings.calendar.calendarID",
    mutate: (d) => { d.bindings.calendar = { calendarID: "x".repeat(401), lookaheadDays: 7 }; },
  },
  {
    name: "wrong type calendarID", code: "schema-wrong-type", path: "bindings.calendar.calendarID",
    mutate: (d) => { d.bindings.calendar = { calendarID: 42, lookaheadDays: 7 }; },
  },
  {
    name: "missing lookaheadDays", code: "schema-missing-field", path: "bindings.calendar.lookaheadDays",
    mutate: (d) => { d.bindings.calendar = { calendarID: "ABC-123" }; },
  },
  {
    name: "lookaheadDays below range", code: "schema-bad-value", path: "bindings.calendar.lookaheadDays",
    mutate: (d) => { d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 0 }; },
  },
  {
    name: "lookaheadDays above range", code: "schema-bad-value", path: "bindings.calendar.lookaheadDays",
    mutate: (d) => { d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 31 }; },
  },
  {
    name: "non-integer lookaheadDays", code: "schema-bad-value", path: "bindings.calendar.lookaheadDays",
    mutate: (d) => { d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 1.5 }; },
  },
  {
    name: "wrong type lookaheadDays", code: "schema-wrong-type", path: "bindings.calendar.lookaheadDays",
    mutate: (d) => { d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: "7" }; },
  },
  {
    name: "calendar binding wrong type", code: "schema-wrong-type", path: "bindings.calendar",
    mutate: (d) => { d.bindings.calendar = "ABC-123"; },
  },
  {
    name: "reminders binding with a field", code: "schema-unknown-field", path: "bindings.reminders.bogus",
    mutate: (d) => { d.bindings.reminders = { bogus: 1 }; },
  },
  {
    name: "reminders binding wrong type", code: "schema-wrong-type", path: "bindings.reminders",
    mutate: (d) => { d.bindings.reminders = "yes"; },
  },
  {
    name: "calendar without binding", code: "calendar-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ calendar.todayCount }}"; },
  },
  {
    name: "reminders without binding", code: "reminders-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ reminders.openCount }}"; },
  },
  {
    name: "bare calendar without binding", code: "calendar-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ calendar }}"; },
  },
  {
    name: "unknown calendar field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 7 };
      firstText(d).value = "{{ calendar.bogus }}";
    },
  },
  {
    name: "unknown reminders field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.bindings.reminders = {};
      firstText(d).value = "{{ reminders.bogus }}";
    },
  },
  {
    name: "button missing stateKey", code: "schema-missing-field", path: "layouts.small.children[0].stateKey",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", amount: 1 };
    },
  },
  {
    name: "button invalid action", code: "schema-bad-value", path: "layouts.small.children[0].action",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "bogus", stateKey: "glasses" };
    },
  },
  {
    name: "button with no label or symbol", code: "schema-bad-value", path: "layouts.small.children[0]",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", action: "toggle", stateKey: "goalMet" };
    },
  },
  {
    name: "button amount on toggle", code: "schema-bad-value", path: "layouts.small.children[0].amount",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Mark", action: "toggle", stateKey: "goalMet", amount: 1 };
    },
  },
  {
    name: "button value on increment", code: "schema-bad-value", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", stateKey: "glasses", amount: 1, value: 1 };
    },
  },
  {
    name: "button set without value", code: "schema-missing-field", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Reset", action: "set", stateKey: "glasses" };
    },
  },
  {
    name: "button bad stateKey pattern", code: "schema-bad-value", path: "layouts.small.children[0].stateKey",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", stateKey: "9lives" };
    },
  },
  {
    name: "button unknown field", code: "schema-unknown-field", path: "layouts.small.children[0].bogus",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", stateKey: "glasses", bogus: 1 };
    },
  },
  {
    name: "button stateKey wrong type", code: "schema-wrong-type", path: "layouts.small.children[0].stateKey",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", stateKey: 42 };
    },
  },
  {
    name: "button amount on set", code: "schema-bad-value", path: "layouts.small.children[0].amount",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Reset", action: "set", stateKey: "glasses", amount: 1, value: 0 };
    },
  },
  {
    name: "button value on decrement", code: "schema-bad-value", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "-1", action: "decrement", stateKey: "glasses", amount: 1, value: 1 };
    },
  },
  {
    name: "button value on toggle", code: "schema-bad-value", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Mark", action: "toggle", stateKey: "goalMet", value: true };
    },
  },
  {
    name: "button amount wrong type", code: "schema-wrong-type", path: "layouts.small.children[0].amount",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", stateKey: "glasses", amount: "1" };
    },
  },
  {
    name: "button value object wrong type", code: "schema-wrong-type", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Reset", action: "set", stateKey: "glasses", value: {} };
    },
  },
  {
    name: "button value array wrong type", code: "schema-wrong-type", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Reset", action: "set", stateKey: "glasses", value: [] };
    },
  },
  {
    name: "button whitespace label with no symbol", code: "schema-bad-value", path: "layouts.small.children[0]",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "   ", action: "toggle", stateKey: "goalMet" };
    },
  },
  {
    name: "button bad symbol pattern", code: "schema-bad-value", path: "layouts.small.children[0].symbol",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", symbol: "PLUS", action: "increment", stateKey: "glasses" };
    },
  },
  {
    name: "button unclosed interpolation in label", code: "expr-syntax", path: "layouts.small.children[0].label",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "{{ state.x", action: "increment", stateKey: "glasses", amount: 1 };
    },
  },
  {
    name: "button set with long string value", code: "limit-string", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "Reset", action: "set", stateKey: "glasses", value: "x".repeat(401) };
    },
  },
  {
    name: "button blank symbol with valid label", code: "schema-bad-value", path: "layouts.small.children[0].symbol",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", symbol: "", action: "increment", stateKey: "glasses" };
    },
  },
  {
    name: "button null amount", code: "schema-wrong-type", path: "layouts.small.children[0].amount",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "button", label: "+1", action: "increment", stateKey: "glasses", amount: null };
    },
  },
  {
    name: "unknown health binding field", code: "schema-unknown-field", path: "bindings.health.bogus",
    mutate: (d) => { d.bindings.health = { metrics: ["steps"], bogus: 1 }; },
  },
  {
    name: "missing health metrics", code: "schema-missing-field", path: "bindings.health.metrics",
    mutate: (d) => { d.bindings.health = {}; },
  },
  {
    name: "wrong type health metrics", code: "schema-wrong-type", path: "bindings.health.metrics",
    mutate: (d) => { d.bindings.health = { metrics: "steps" }; },
  },
  {
    name: "empty health metrics", code: "schema-bad-value", path: "bindings.health.metrics",
    mutate: (d) => { d.bindings.health = { metrics: [] }; },
  },
  {
    name: "non-string health metric", code: "schema-wrong-type", path: "bindings.health.metrics",
    mutate: (d) => { d.bindings.health = { metrics: [1] }; },
  },
  {
    name: "unknown health metric", code: "schema-bad-value", path: "bindings.health.metrics",
    mutate: (d) => { d.bindings.health = { metrics: ["calories"] }; },
  },
  {
    name: "duplicate health metric", code: "schema-bad-value", path: "bindings.health.metrics",
    mutate: (d) => { d.bindings.health = { metrics: ["steps", "steps"] }; },
  },
  {
    name: "health binding wrong type", code: "schema-wrong-type", path: "bindings.health",
    mutate: (d) => { d.bindings.health = "steps"; },
  },
  {
    name: "health without binding", code: "health-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ health.steps }}"; },
  },
  {
    name: "bare health without binding", code: "health-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ health }}"; },
  },
  {
    name: "unknown health field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.bindings.health = { metrics: ["steps", "distance", "sleep"] };
      firstText(d).value = "{{ health.foo }}";
    },
  },
  {
    name: "non-https web url", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "http://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with credentials", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://user:pass@example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "missing web url", code: "schema-missing-field", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "sub-15 web refreshMinutes", code: "schema-bad-value", path: "bindings.web.refreshMinutes",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 14 }; },
  },
  {
    name: "non-integer web refreshMinutes", code: "schema-wrong-type", path: "bindings.web.refreshMinutes",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 15.5 }; },
  },
  {
    name: "missing web refreshMinutes", code: "schema-missing-field", path: "bindings.web.refreshMinutes",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" } }; },
  },
  {
    name: "missing web mappings", code: "schema-missing-field", path: "bindings.web.mappings",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", refreshMinutes: 30 }; },
  },
  {
    name: "empty web mappings", code: "schema-bad-value", path: "bindings.web.mappings",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: {}, refreshMinutes: 30 }; },
  },
  {
    name: "too many web mappings", code: "schema-bad-value", path: "bindings.web.mappings",
    mutate: (d) => {
      d.bindings.web = {
        url: "https://example.com/feed.json",
        mappings: Object.fromEntries(Array.from({ length: 17 }, (_, i) => [`f${i}`, "a"])),
        refreshMinutes: 30,
      };
    },
  },
  {
    name: "bad web mapping alias", code: "schema-bad-value", path: "bindings.web.mappings.1price",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { "1price": "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "bad web mapping path", code: "schema-bad-value", path: "bindings.web.mappings.price",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data..price" }, refreshMinutes: 30 }; },
  },
  {
    name: "unknown web binding field", code: "schema-unknown-field", path: "bindings.web.bogus",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30, bogus: 1 }; },
  },
  {
    name: "web binding wrong type", code: "schema-wrong-type", path: "bindings.web",
    mutate: (d) => { d.bindings.web = "https://example.com/feed.json"; },
  },
  {
    name: "web without binding", code: "web-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ web.price }}"; },
  },
  {
    name: "bare web without binding", code: "web-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ web }}"; },
  },
  {
    name: "unknown web field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 };
      firstText(d).value = "{{ web.nope }}";
    },
  },
  {
    name: "web url with a loopback literal", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://127.0.0.1/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with a loopback IPv6 literal", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://[::1]/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with a private IPv4 literal", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://192.168.1.1/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with an IPv4-translated loopback literal", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://[::ffff:0:7f00:1]/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with an integer-encoded loopback literal", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://2130706433/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with a non-default port", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://example.com:8443/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with empty-userinfo credentials", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://@example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with a backslash", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https://example.com\\feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with surrounding spaces", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: " https://example.com/x ", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url without slashes after the scheme", code: "schema-bad-value", path: "bindings.web.url",
    mutate: (d) => { d.bindings.web = { url: "https:example.com/feed.json", mappings: { price: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web url with a 33 character alias", code: "schema-bad-value", path: `bindings.web.mappings.${"a".repeat(33)}`,
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { ["a".repeat(33)]: "data.price" }, refreshMinutes: 30 }; },
  },
  {
    name: "web mapping path with 9 segments", code: "schema-bad-value", path: "bindings.web.mappings.price",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "a.b.c.d.e.f.g.h.i" }, refreshMinutes: 30 }; },
  },
  {
    name: "web mapping path over 200 characters", code: "schema-bad-value", path: "bindings.web.mappings.price",
    mutate: (d) => { d.bindings.web = { url: "https://example.com/feed.json", mappings: { price: "a".repeat(201) }, refreshMinutes: 30 }; },
  },
  {
    name: "web expression with empty mappings", code: "web-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => {
      d.bindings.web = { url: "https://example.com/feed.json", mappings: {}, refreshMinutes: 30 };
      firstText(d).value = "{{ web.price }}";
    },
  },
];

for (const v of VARIANTS) {
  test(`checker rejects: ${v.name}`, () => {
    const d = validDesign();
    v.mutate(d);
    const result = check(d);
    assert.equal(result.ok, false);
    const hit = result.errors.find((e) => e.code === v.code && e.path === v.path);
    assert.ok(hit, `expected ${v.code} at ${v.path}, got ${formatIssues(result)}`);
  });
}

test("checker rejects nesting deeper than the limit", () => {
  const d = validDesign();
  let node: any = d.layouts.small;
  for (let i = 0; i < 13; i++) {
    const child: any = { type: "vstack", children: [] };
    node.children = [child];
    node = child;
  }
  node.children = [{ type: "text", value: "deep", font: { size: 12 } }];
  const result = check(d);
  assert.ok(codes(result).includes("limit-depth"), formatIssues(result));
});

test("checker rejects more than the node limit", () => {
  const d = validDesign();
  // 13 stacks with 10 text children each, plus the root, is over 120.
  const kids: any[] = [];
  for (let i = 0; i < 13; i++) {
    kids.push({
      type: "vstack",
      children: Array.from({ length: 10 }, () => ({
        type: "text", value: "x", font: { size: 12 }, color: "ink",
      })),
    });
  }
  d.layouts.small.children = kids;
  const result = check(d);
  assert.ok(codes(result).includes("limit-nodes"), formatIssues(result));
});

test("contrast lint warns on low contrast small text", () => {
  const d = validDesign();
  firstText(d).color = "#777777";
  firstText(d).font.size = 12;
  const result = check(d);
  assert.deepEqual(result.errors, []);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint blends alpha text over its background", () => {
  const d = validDesign();
  firstText(d).color = "#FFFFFF14";
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint compares zstack text against the preceding sibling fill", () => {
  const d = validDesign();
  d.palette = { ground: "#FAF5EE", ink: "#2E231C", accent: "#A0522D", onAccent: "#FFF7ED", muted: "#75665B" };
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "shape", shape: "circle", fill: "accent", frame: { width: 28, height: 28 }, if: 'data.trip == "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "onAccent", if: 'data.trip == "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "regular" }, color: "ink", if: 'data.trip != "Kyoto"' },
    ],
  };
  const result = check(d);
  assert.deepEqual(result.errors, []);
  assert.ok(!result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast follows an overlapping shape, not a divider or an adjacent column", () => {
  function warns(x: number, y: number, height: number, alignment: string, color = "ink") {
    const d = validDesign();
    d.layouts.small = {
      type: "zstack", alignment, background: "ground",
      children: [
        { type: "shape", shape: "rect", fill: "ink", frame: { width: 50, height }, offset: { x: 1, y: 1 } },
        { type: "text", value: "32", font: { size: 14 }, color, frame: { width: 50, height: 20 }, offset: { x, y } },
      ],
    };
    const result = check(d);
    assert.deepEqual(result.errors, []);
    return result.warnings.some(w => w.code === "contrast-low");
  }
  assert.equal(warns(1, 12, 1, "topLeading"), false);
  assert.equal(warns(55, 1, 24, "topLeading"), false);
  assert.equal(warns(1, 24, 30, "bottomTrailing"), false);
  assert.equal(warns(1, 1, 30, "center"), true);
  assert.equal(warns(1, 12, 30, "topLeading"), true);
  assert.equal(warns(1, 12, 1, "topLeading", "ground"), true);
});

test("contrast lint keeps a sibling fill pending past non-matching variants", () => {
  const d = validDesign();
  d.palette = { ground: "#FAF5EE", ink: "#2E231C", accent: "#5B2A63", onAccent: "#FFF7ED", muted: "#75665B", weekend: "#7A1F3D" };
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "shape", shape: "circle", fill: "accent", frame: { width: 28, height: 28 }, if: 'data.trip == "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "regular" }, color: "ink", if: 'data.trip != "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "weekend", if: 'data.trip == "Oslo"' },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "onAccent", if: 'data.trip == "Kyoto"' },
    ],
  };
  const result = check(d);
  assert.deepEqual(result.errors, []);
  assert.ok(!result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint still warns when zstack text clashes with the sibling fill", () => {
  const d = validDesign();
  d.palette = { ground: "#FAF5EE", ink: "#2E231C", accent: "#A0522D", onAccent: "#FFF7ED", muted: "#75665B" };
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "shape", shape: "circle", fill: "accent", frame: { width: 28, height: 28 } },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "ink" },
    ],
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint warns when gradient stops differ widely", () => {
  const d = validDesign();
  d.layouts.small.background = {
    kind: "linear",
    stops: [{ color: "#FFFFFF" }, { color: "#000000" }],
  };
  firstText(d).color = "#000000";
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-gradient"), JSON.stringify(result.warnings));
});

test("a state value no button sets is caught", () => {
  const design = (stateKey: string) => ({
    version: 1, name: "Timer", layouts: { small: { type: "vstack", background: "#FFFFFF", children: [
      { type: "text", value: "{{ state.seconds == null ? 0 : state.seconds }} {{ dateFormat(state.runningChangedAt, \"h:mm a\") }}", font: { size: 17 }, color: "#111111" },
      { type: "button", label: "Start", action: "toggle", stateKey: "running" },
      { type: "button", label: "Add", action: "increment", stateKey },
    ] } },
  });
  const unset = (key: string) => check(design(key)).warnings.filter((w) => w.code === "state-never-set").map((w) => w.message.slice(0, 31));
  assert.deepEqual(unset("seconds"), []);
  assert.deepEqual(unset("other"), ["No button sets state.seconds, s"]);
});

test("fixed widths that add up to more than the widget are caught", () => {
  const design = (width: number) => ({ version: 1, name: "Wide", layouts: { medium: { type: "hstack", spacing: 20, padding: { horizontal: 20 }, background: "#FFFFFF", children: [
    { type: "shape", shape: "rect", fill: "#111111", frame: { width: 140, height: 20 } }, { type: "shape", shape: "rect", fill: "#111111", frame: { width, height: 20 } },
  ] } } });
  const wide = (width: number) => check(design(width)).warnings.some((w) => w.code === "content-too-wide");
  assert.deepEqual([wide(164), wide(190)], [false, true]);
});

test("a daily count that never resets and a wrong zone label are caught", () => {
  const codes = (value: string, stateKey: string) => check({ version: 1, name: "Water", layouts: { small: { type: "vstack", background: "#FFFFFF", children: [
    { type: "text", value, font: { size: 13 }, color: "#111111" },
    { type: "button", label: "Add", action: "increment", stateKey },
  ] } } }).warnings.map((w) => w.code).filter((c) => /state|zone/.test(c));
  assert.deepEqual(codes("{{ state.water }} today", "water"), ["state-not-daily"]);
  assert.deepEqual(codes("{{ state.waterToday }} today", "waterToday"), []);
  assert.deepEqual(codes("{{ state.water }} in total", "water"), []);
  assert.deepEqual(codes("{{ dateFormat(date.now, \"HH:mm\") }} UTC", "water"), ["zone-label"]);
});

test("days without hours use calendar days, and symbols can be live", () => {
  const codes = (child: unknown, more: unknown[] = []) => { const r = check({ version: 1, name: "New Year", bindings: { countdown: { target: "2027-01-01T00:00:00" } }, layouts: { small: { type: "vstack", background: "#FFFFFF", children: [child, ...more] } } }); return [...r.errors, ...r.warnings].map((i) => i.code).filter((c) => /countdown|expr|symbol|schema/.test(c)); };
  const text = (value: string) => ({ type: "text", value, font: { size: 13 }, color: "#111111" });
  const symbol = (name: string) => ({ type: "symbol", name, color: "#111111", fontSize: 20 });
  assert.deepEqual(codes(text("{{ countdown.days }} days")), ["countdown-days"]);
  assert.deepEqual(codes(text("{{ countdown.days }}d {{ countdown.hours }}h")), []);
  assert.deepEqual(codes(text('{{ daysUntil("2027-01-01") }} days')), []);
  assert.deepEqual(codes(symbol("{{ weather.symbol }}")), []);
  assert.deepEqual(codes(symbol("{{ weather.icon }}")), ["expr-unknown-field"]);
  assert.deepEqual(codes(symbol("sun.{{ weather.symbol }}")), ["expr-syntax"]);
  assert.deepEqual(codes(text('{{ dateFormat(date.now, "HH:mm", "UTC") }} UTC')), []);
  assert.deepEqual(codes(text('{{ dateFormat(date.now, "HH:mm", "EST") }}')), ["expr-bad-pattern"]);
});

test("a next-in-line countdown has to move on by itself", () => {
  const codes = (title: string, ...values: string[]) => check({ version: 1, name: title, bindings: { web: { url: "https://example.com/races", refreshMinutes: 30, mappings: { s1: "s1" } } }, layouts: { small: { type: "vstack", background: "#FFFFFF", children: values.map((value) => ({ type: "text", value, font: { size: 13 }, color: "#111111" })) } } }, { web: { s1: [{ name: "Bahrain", date: "2099-03-14" }] } } as never);
  const hit = (...a: [string, ...string[]]) => codes(...a).warnings.some((w) => w.code === "fixed-next");
  assert.equal(hit("Next race", '{{ daysUntil("2099-03-14") }} days', "{{ web.s1[0].name }}"), true);
  assert.equal(hit("Next race", "{{ daysUntil(web.s1.events[4].dateEvent) }} days", "{{ web.s1.events[4].strEvent }}"), true);
  assert.equal(hit("Top story", "{{ web.s1.events[0].strEvent }}"), false);
  assert.equal(hit("My trip", '{{ daysUntil("2099-03-14") }} days', "{{ web.s1[0].name }}"), false);
  const live = codes("Next race", '{{ daysUntil(upcoming(web.s1, "date").date) }} days', '{{ upcoming(web.s1, "date").name }}');
  assert.deepEqual(live.errors, []);
  assert.equal(live.warnings.some((w) => w.code === "fixed-next"), false);
});

test("all-day events and counts without access do not make false claims", () => {
  const codes = (value: string, guard?: string) => check({ version: 1, name: "Week", bindings: { calendar: { calendarID: "all", lookaheadDays: 7 }, reminders: { listID: "all" } }, layouts: { small: { type: "vstack", background: "#FFFFFF", children: [
    { type: "foreach", items: "calendar.upcoming", child: { type: "text", value, ...(guard ? { if: guard } : {}), font: { size: 13 }, color: "#111111" } },
  ] } } }).warnings.map((w) => w.code).filter((c) => /all-day|access/.test(c));
  assert.deepEqual(codes('{{ dateFormat(item.start, "EEE h:mm a") }}'), ["all-day-time"]);
  assert.deepEqual(codes('{{ dateFormat(item.start, "EEE") }}'), []);
  assert.deepEqual(codes('{{ dateFormat(item.start, "h:mm a") }}', "!item.isAllDay"), []);
  assert.deepEqual(codes("{{ reminders.openCount }} open"), ["count-without-access"]);
  assert.deepEqual(codes("{{ reminders.openCount }} open", "reminders.hasAccess"), []);
  assert.deepEqual(codes("Nothing due today", "len(reminders.dueToday) == 0"), ["count-without-access"]);
  assert.deepEqual(codes("{{ len(reminders.dueToday) }} due"), ["count-without-access"]);
  assert.deepEqual(codes("{{ len(reminders.dueToday) }} due", "len(reminders.dueToday) > 0"), []);
  assert.deepEqual(codes("Nothing due today", "reminders.hasAccess && len(reminders.dueToday) == 0"), []);
});

test("allowed but empty is planned for", () => {
  const codes = (value: string, guard?: string) => check({ version: 1, name: "Next", bindings: { contacts: { contactIDs: [], limit: 5 }, music: { mode: "recent" } }, layouts: { small: { type: "vstack", background: "#FFFFFF", children: [
    { type: "text", value, ...(guard ? { if: guard } : {}), font: { size: 13 }, color: "#111111" },
  ] } } }).warnings.map((w) => w.code).filter((c) => /empty|access/.test(c));
  assert.deepEqual(codes("in {{ contacts.next.daysUntil }} days", "contacts.hasAccess"), ["empty-not-handled"]);
  assert.deepEqual(codes("in {{ contacts.next.daysUntil }} days", "contacts.next != null"), ["empty-not-handled"], "next is never null, only its fields are");
  assert.deepEqual(codes("in {{ contacts.next.daysUntil }} days", "contacts.next.name != null"), []);
  assert.deepEqual(codes("in {{ contacts.next.daysUntil }} days", "len(contacts.birthdays) > 0"), []);
  assert.deepEqual(codes('{{ contacts.next.name == null ? "No birthdays saved" : contacts.next.name }}'), []);
  assert.deepEqual(codes('{{ music.status == "ok" ? music.latest.title : "Nothing played yet" }}', "len(music.items) > 0"), ["count-without-access"]);
});

test("a named weekday read from a fixed forecast position is caught", () => {
  const codes = (mappings: Record<string, string>, value: string) => check({ version: 1, name: "Forecast", bindings: { web: { url: "https://api.open-meteo.com/v1/forecast", refreshMinutes: 60, mappings } }, layouts: { small: { type: "vstack", background: "#FFFFFF", children: [
    { type: "text", value, font: { size: 13 }, color: "#111111" },
  ] } } }).warnings.map((w) => w.code).filter((c) => c === "fixed-day");
  assert.deepEqual(codes({ high: "daily.temperature_2m_max[3]" }, "This weekend {{ web.high }}"), ["fixed-day"]);
  assert.deepEqual(codes({ satMax: "daily.temperature_2m_max[3]" }, "{{ web.satMax }}"), ["fixed-day"]);
  assert.deepEqual(codes({ highs: "daily.temperature_2m_max" }, "Saturday {{ web.highs[3] }}"), ["fixed-day"]);
  assert.deepEqual(codes({ highs: "daily.temperature_2m_max", times: "daily.time" }, "Saturday {{ web.highs[(14 - date.weekday) % 7 - daysUntil(web.times[0])] }}"), []);
  assert.deepEqual(codes({ sunrise: "daily.sunrise[1]" }, "Tomorrow {{ web.sunrise }}"), []);
  assert.deepEqual(codes({ high: "daily.temperature_2m_max" }, "Weekend {{ len(web.high) }}"), []);
});

test("one icon per condition leaves room for the text beside it", () => {
  const icon = (n: number) => ({ type: "symbol", name: "sun.max.fill", if: `date.hour == ${n}`, color: "#111111", fontSize: 20, frame: { width: 40, height: 40 } });
  const result = check({ version: 1, name: "Weather", layouts: { small: { type: "hstack", spacing: 8, background: "#FFFFFF", children: [
    { type: "text", value: "26", font: { size: 30 }, lineLimit: 1, color: "#111111" }, ...[1, 2, 3, 4, 5].map(icon),
  ] } } });
  assert.deepEqual(result.warnings.filter((w) => w.code === "text-overflow"), []);
});

test("a list that only fits while empty is caught with its live rows", () => {
  const row = { type: "vstack", spacing: 6, if: "index < 3", children: [1, 2, 3].map(() => ({ type: "text", value: "{{ item.name }}", font: { size: 17 }, color: "#111111", lineLimit: 1, frame: { height: 28 } })) };
  const design = (max: string) => ({
    version: 1, name: "Games", bindings: { web: { url: "https://example.com/a", refreshMinutes: 30, mappings: { games: "g" } } },
    layouts: { large: { type: "vstack", spacing: 10, padding: 20, background: "#FFFFFF", children: [
      { type: "text", value: "Games", font: { size: 30 }, color: "#111111", frame: { height: 40 } },
      { type: "foreach", items: "web.games", child: { ...row, if: max } },
      { type: "spacer" },
    ] } },
  });
  const tall = (max: string, games: { name: string }[]): boolean => check(design(max), { web: { games } }).warnings.some((w) => w.code === "content-too-tall");
  const games = Array.from({ length: 30 }, (_, i) => ({ name: `Game ${i}` }));
  assert.equal(tall("index < 4", games), true);
  assert.equal(tall("index < 2", games), false);
  assert.equal(tall("index < 4", []), false);
  assert.deepEqual(check(design("index < 4"), { web: { games } }).errors, []);
});

test("overflow lint warns when text exceeds its line limit", () => {
  const d = validDesign();
  firstText(d).value = "A very long line of text that cannot fit in one line";
  firstText(d).font.size = 20;
  firstText(d).lineLimit = 1;
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("overflow lint allows a calendar header to use more space than its weekday tag", () => {
  const d = validDesign();
  const title = { type: "text", value: "{{ date.monthName }} {{ date.year }}", font: { size: 28, weight: "semibold" }, color: "ink", lineLimit: 1 };
  const tag = { type: "text", value: "{{ dateFormat(date.now, \"EEE\") }}", font: { size: 11 }, color: "ink", lineLimit: 1 };
  d.layouts.large = { type: "hstack", spacing: 8, children: [title, { type: "spacer", minLength: 8 }, tag] };
  const fit = check(d);
  assert.ok(!fit.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(fit.warnings));
  title.value = "A long calendar heading that cannot fit on this row";
  const overflow = check(d);
  assert.ok(overflow.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(overflow.warnings));
});

test("overflow lint estimates serif text wider than default text", () => {
  const d = validDesign();
  firstText(d).value = "Twelve chars";
  firstText(d).font.size = 20;
  firstText(d).font.design = "serif";
  firstText(d).lineLimit = 1;
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("overflow lint warns when minimumScaleFactor cannot shrink text enough", () => {
  const d = validDesign();
  firstText(d).value = "A very long line of text that cannot fit in one line";
  firstText(d).font.size = 20;
  firstText(d).lineLimit = 1;
  firstText(d).minimumScaleFactor = 0.9;
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("overflow lint stays quiet when minimumScaleFactor can shrink text enough", () => {
  const d = validDesign();
  firstText(d).value = "A very long line of text that cannot fit in one line";
  firstText(d).font.size = 20;
  firstText(d).lineLimit = 1;
  firstText(d).minimumScaleFactor = 0.1;
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("nested foreach over array-of-arrays resolves the inner item as an array", () => {
  const d = validDesign();
  d.data.weeks = [[0, 1, 2], [3, 4, 5]];
  d.layouts.small.children = [
    {
      type: "foreach",
      items: "data.weeks",
      child: {
        type: "hstack",
        spacing: 4,
        children: [
          {
            type: "foreach",
            items: "item",
            child: {
              type: "text",
              value: "{{ item }}",
              font: { size: 14, weight: "regular" },
              color: "ink",
              lineLimit: 1,
            },
          },
        ],
      },
    },
  ];
  const result = check(d);
  assert.ok(!result.errors.some((e) => e.code === "foreach-non-array"), formatIssues(result));
  assert.equal(result.ok, true, formatIssues(result));
});

test("nested foreach over week objects still resolves item.days", () => {
  const d = validDesign();
  d.data.weeks = [{ days: [0, 1, 2] }, { days: [3, 4, 5] }];
  d.layouts.small.children = [
    {
      type: "foreach",
      items: "data.weeks",
      child: {
        type: "hstack",
        spacing: 4,
        children: [
          {
            type: "foreach",
            items: "item.days",
            child: {
              type: "text",
              value: "{{ item }}",
              font: { size: 14, weight: "regular" },
              color: "ink",
              lineLimit: 1,
            },
          },
        ],
      },
    },
  ];
  const result = check(d);
  assert.ok(!result.errors.some((e) => e.code === "foreach-non-array"), formatIssues(result));
  assert.equal(result.ok, true, formatIssues(result));
});

test("overflow lint stays quiet for short text", () => {
  const result = check(validDesign());
  assert.ok(!result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("shape with no fill or stroke warns", () => {
  const d = validDesign();
  d.layouts.small.children[0] = { type: "shape", shape: "rect" };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "shape-empty"), JSON.stringify(result.warnings));
});

function gradientStrokeDesign(overrides: any = {}): any {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [{ move: [0.05, 0.7] }, { quad: [0.4, 0.1, 0.95, 0.5] }],
    stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
    strokeWidth: 4,
    ...overrides,
  };
  return d;
}

test("path with a linear gradient stroke passes", () => {
  const result = check(gradientStrokeDesign());
  assert.ok(result.ok, JSON.stringify(result.errors));
});

test("path with a radial gradient stroke passes", () => {
  const d = gradientStrokeDesign({
    stroke: { kind: "radial", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
  });
  assert.ok(check(d).ok, JSON.stringify(check(d).errors));
});

test("shape with a gradient stroke passes and is not shape-empty", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "shape", shape: "circle",
    stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
    strokeWidth: 3,
  };
  const result = check(d);
  assert.ok(result.ok, JSON.stringify(result.errors));
  assert.ok(!result.warnings.some((w) => w.code === "shape-empty"), JSON.stringify(result.warnings));
});

test("gradient stroke over the stop limit errors", () => {
  const stops = Array.from({ length: 7 }, () => ({ color: "accent" }));
  const result = check(gradientStrokeDesign({ stroke: { kind: "linear", stops } }));
  assert.ok(result.errors.some((e) => e.code === "limit-gradient-stops" && e.path === "layouts.small.children[0].stroke.stops"), JSON.stringify(result.errors));
});

test("gradient stroke with an unknown stop color errors", () => {
  const d = gradientStrokeDesign({
    stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "nope-not-palette" }] },
  });
  const result = check(d);
  assert.ok(result.errors.some((e) => e.path === "layouts.small.children[0].stroke.stops[1].color"), JSON.stringify(result.errors));
});

test("thin gradient path stroke still warns hairline", () => {
  const result = check(gradientStrokeDesign({ strokeWidth: 1 }));
  assert.ok(result.warnings.some((w) => w.code === "path-hairline"), JSON.stringify(result.warnings));
});

test("contrast is checked in dark appearance too", () => {
  const d = validDesign();
  d.paletteDark = { ground: "#101010", ink: "#1A1A1A", accent: "#C9653E", muted: "#A2A6AF" };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("symbol on a matching dark band warns symbol-contrast-low", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack", alignment: "center",
    children: [
      { type: "shape", shape: "rect", fill: "#14301F", frame: { width: 80, height: 40 } },
      { type: "symbol", name: "leaf.fill", color: "#1C4630", fontSize: 24 },
    ],
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "symbol-contrast-low"), JSON.stringify(result.warnings));
});

test("complementary symbol on sky is exempt from symbol contrast", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack", alignment: "center",
    children: [
      { type: "shape", shape: "rect", fill: "#2E5F8A", frame: { width: 80, height: 40 } },
      { type: "symbol", name: "sun.max.fill", color: "#5A3A1E", fontSize: 24 },
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "symbol-contrast-low"), JSON.stringify(result.warnings));
});

test("single-palette dark design warns appearance-same-both-modes", () => {
  const d = validDesign();
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "appearance-same-both-modes"), JSON.stringify(result.warnings));
});

test("dark ground in both modes warns even with a differing accent", () => {
  const d = validDesign();
  d.paletteDark = { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#E07A52", muted: "#A2A6AF" };
  d.layouts.small.children[0] = { ...d.layouts.small.children[0], color: "accent" };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "appearance-same-both-modes"), JSON.stringify(result.warnings));
});

test("visibly different grounds clear appearance-same-both-modes", () => {
  const d = validDesign();
  d.palette = { ground: "#FFF7ED", ink: "#2A1810", accent: "#A83E16", muted: "#7C5A4A" };
  d.paletteDark = { ground: "#211410", ink: "#FFF3E8", accent: "#F28C4C", muted: "#D3B09C" };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "appearance-same-both-modes"), JSON.stringify(result.warnings));
});

test("filled path of straight peaks warns as jagged", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [
      { move: [0, 0.8] }, { line: [0.2, 0.4] }, { line: [0.4, 0.7] }, { line: [0.6, 0.3] },
      { line: [0.8, 0.6] }, { line: [1, 0.5] }, { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "path-jagged"), JSON.stringify(result.warnings));
});

test("tall narrow filled silhouette path stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    frame: { width: 36, height: 66 },
    commands: [
      { move: [0, 0.8] }, { line: [0.2, 0.4] }, { line: [0.4, 0.7] }, { line: [0.6, 0.3] },
      { line: [0.8, 0.6] }, { line: [1, 0.5] }, { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "path-jagged"), JSON.stringify(result.warnings));
});

test("filled path with curves stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [
      { move: [0, 0.8] }, { quad: [0.3, 0.3, 0.6, 0.6] }, { quad: [0.8, 0.8, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "path-jagged"), JSON.stringify(result.warnings));
});

test("three full-width filled bands without a gradient warn as stripes", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = { type: "zstack", children: [band, band, band] };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("two full-width filled bands stay quiet", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = { type: "zstack", children: [band, band] };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("a gradient sky exempts the stripe warning", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "gradient", gradient: { stops: [{ color: "accent", at: 0 }, { color: "ground", at: 1 }] } },
      band, band, band,
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("a gradient-filled sky shape exempts the stripe warning", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      {
        type: "shape", shape: "rect",
        fill: { kind: "linear", stops: [{ color: "#BFD4E6" }, { color: "#F2E3C1" }] },
        frame: { maxWidth: "infinity", height: 80 },
      },
      band, band, band,
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("hairline path stroke warns", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [{ move: [0, 0.5] }, { quad: [0.5, 0.2, 1, 0.5] }],
    stroke: "accent",
    strokeWidth: 1,
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "path-hairline"), JSON.stringify(result.warnings));
});

test("decorative foreach directly in a vstack warns about the axis", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "data.habits",
    child: { type: "shape", shape: "rect", fill: "accent", frame: { width: 5, height: 12 } },
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("decorative foreach inside an hstack stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "hstack",
    children: [
      {
        type: "foreach",
        items: "data.habits",
        child: { type: "shape", shape: "rect", fill: "accent", frame: { width: 5, height: 12 } },
      },
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("foreach of text rows in a vstack stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "data.habits",
    child: { type: "text", value: "{{ item.name }}", font: { size: 12 } },
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("nested foreach grid in a vstack stays quiet", () => {
  const d = validDesign();
  d.data.rows = [[1, 1, 1], [1, 1, 1]];
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "data.rows",
    child: {
      type: "hstack",
      spacing: 10,
      children: [
        {
          type: "foreach",
          items: "item",
          child: { type: "shape", shape: "rect", fill: "accent", frame: { width: 12, height: 18 } },
        },
      ],
    },
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("foreach over calendar.events knows the calendar item fields", () => {
  const d = validDesign();
  d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 7 };
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "calendar.events",
    child: {
      type: "text",
      value: "{{ item.title }} {{ item.isAllDay }}",
      font: { size: 12 },
      color: "ink",
    },
  };
  const result = check(d);
  assert.deepEqual(result.errors, [], formatIssues(result));
});

test("foreach over calendar.events rejects an unknown item field", () => {
  const d = validDesign();
  d.bindings.calendar = { calendarID: "ABC-123", lookaheadDays: 7 };
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "calendar.events",
    child: {
      type: "text",
      value: "{{ item.bogus }}",
      font: { size: 12 },
      color: "ink",
    },
  };
  const result = check(d);
  assert.ok(
    result.errors.some((e) => e.code === "expr-unknown-field" && e.path === "layouts.small.children[0].child.value"),
    formatIssues(result),
  );
});

test("foreach over reminders.dueToday knows the reminder item fields", () => {
  const ok = validDesign();
  ok.bindings.reminders = {};
  ok.layouts.small.children[0] = {
    type: "foreach",
    items: "reminders.dueToday",
    child: {
      type: "text",
      value: "{{ item.title }}",
      font: { size: 12 },
      color: "ink",
    },
  };
  assert.deepEqual(check(ok).errors, [], formatIssues(check(ok)));

  const bad = validDesign();
  bad.bindings.reminders = {};
  bad.layouts.small.children[0] = {
    type: "foreach",
    items: "reminders.dueToday",
    child: {
      type: "text",
      value: "{{ item.bogus }}",
      font: { size: 12 },
      color: "ink",
    },
  };
  const result = check(bad);
  assert.ok(
    result.errors.some((e) => e.code === "expr-unknown-field" && e.path === "layouts.small.children[0].child.value"),
    formatIssues(result),
  );
});

function sceneDesign(scene: { [key: string]: unknown }): ReturnType<typeof validDesign> {
  const d = validDesign();
  d.layouts.small.children[0] = { type: "scene", frame: { width: 140, height: 120 }, ...scene };
  return d;
}

test("valid scene node passes", () => {
  const d = sceneDesign({
    sky: { kind: "linear", angle: 180, stops: [{ color: "#F7B267", at: 0 }, { color: "#5B4B8A", at: 1 }] },
    sun: { x: 0.7, y: 0.35, r: 0.12, color: "#FFD9A0" },
    ridges: [{ color: "#3E3A63", points: [[0, 0.7], [0.5, 0.62], [1, 0.72]] }],
    water: { y: 0.78, color: "#2E2A4F", reflectSun: true },
    subjects: [{ kind: "boat", x: 0.4, baseY: 0.82, height: 0.3, hull: "#17122B", sail: "#EDE7DA" }],
  });
  const result = check(d);
  assert.ok(result.ok, JSON.stringify(result.errors));
});

test("scene rejects unknown subject kind and wild coordinates", () => {
  const d = sceneDesign({
    subjects: [{ kind: "castle", x: 1.7, baseY: 0.8, height: 0.4 }],
  });
  const result = check(d);
  assert.ok(!result.ok);
  assert.ok(result.errors.some((e) => e.code === "schema-bad-value"), JSON.stringify(result.errors));
});

test("scene mound and lantern subjects pass; mound requires color", () => {
  const ok = sceneDesign({
    subjects: [
      { kind: "mound", x: 0.3, baseY: 0.92, height: 0.18, color: "#4A7A52", shade: "#356040" },
      { kind: "lantern", x: 0.8, baseY: 0.95, height: 0.3, color: "#FFC46B", post: "#2A2018" },
    ],
  });
  assert.ok(check(ok).ok, JSON.stringify(check(ok).errors));
  const bad = sceneDesign({
    subjects: [{ kind: "mound", x: 0.3, baseY: 0.92, height: 0.18 }],
  });
  assert.ok(!check(bad).ok);
});

test("scene bush subject passes; bush requires canopy", () => {
  const ok = sceneDesign({
    subjects: [
      { kind: "bush", x: 0.5, baseY: 0.95, height: 0.35, canopy: "#2F6136", shade: "#21402A", fruit: 5, fruitColor: "#C93A22" },
    ],
  });
  assert.ok(check(ok).ok, JSON.stringify(check(ok).errors));
  const bad = sceneDesign({
    subjects: [{ kind: "bush", x: 0.5, baseY: 0.95, height: 0.35 }],
  });
  assert.ok(!check(bad).ok);
});

test("scene vine subject passes", () => {
  const d = sceneDesign({
    subjects: [
      { kind: "vine", x: 0.5, baseY: 0.92, height: 0.45, fruit: 6, fruitColor: "#C93A22", leafColor: "#2F6136", stemColor: "#21402A", trellis: "#7A5230" },
    ],
  });
  assert.ok(check(d).ok, JSON.stringify(check(d).errors));
});

test("scene tree row and fruiting tree warn", () => {
  const tree = (x: number, fruit?: number) => ({ kind: "tree", x, baseY: 0.92, height: 0.5, canopy: "#2F6136", ...(fruit === undefined ? {} : { fruit, fruitColor: "#C93A22" }) });
  const row = sceneDesign({ subjects: [tree(0.2), tree(0.5, 4), tree(0.8)] });
  const result = check(row);
  assert.ok(result.ok, JSON.stringify(result.errors));
  assert.ok(result.warnings.some((w) => w.code === "scene-tree-row"), JSON.stringify(result.warnings));
  assert.ok(result.warnings.some((w) => w.code === "scene-tree-fruit"), JSON.stringify(result.warnings));
  const garden = sceneDesign({ subjects: [tree(0.8)] });
  assert.ok(!check(garden).warnings.some((w) => w.code === "scene-tree-row"));
});

function arcDesign(overrides: any = {}, withSun = true): any {
  const d: any = validDesign();
  if (withSun) d.bindings = { sun: { lat: 59.91, lon: 10.75 } };
  d.layouts.small.children[0] = {
    type: "arc",
    center: { x: 0.5, y: 1.35 },
    radius: 1.2,
    start: 238,
    end: 302,
    stroke: { kind: "linear", stops: [{ color: "#6FA8D8", at: 0 }, { color: "#F59A3C", at: 1 }] },
    strokeWidth: 5,
    marker: { at: "sun.progress", size: 0.22, fill: "accent", halo: 0.5, haloColor: "#F59A3C" },
    frame: { width: 142, height: 56 },
    ...overrides,
  };
  return d;
}

test("arc node with a sun.progress marker passes", () => {
  const result = check(arcDesign());
  assert.ok(result.ok, JSON.stringify(result.errors));
});

test("weather that follows the user needs the location binding", () => {
  const codes = (bindings: object) => check({ ...validDesign(), bindings: { ...(validDesign() as any).bindings, ...bindings } }).errors.map((e) => e.code);
  const weather = { place: "Manila", latitude: 14.6, longitude: 121, units: "metric", followsLocation: true };
  assert.deepEqual(codes({ weather, location: {} }), []);
  assert.deepEqual(codes({ weather }), ["location-missing-binding"]);
  assert.deepEqual(codes({ weather: { ...weather, followsLocation: "yes" } }), ["schema-wrong-type"]);
});

test("a sun path has both ends on the horizon", () => {
  const lopsided = (start: number, end: number) => check(arcDesign({ start, end })).warnings.some((w) => w.code === "arc-lopsided");
  assert.ok(lopsided(248, 338));
  assert.equal(lopsided(180, 360), false);
  assert.equal(lopsided(228, 312), false);
});

test("arc marker expression without a sun binding errors", () => {
  const result = check(arcDesign({}, false));
  assert.ok(!result.ok);
  assert.ok(result.errors.some((e) => e.code === "sun-missing-binding" && e.path === "layouts.small.children[0].marker.at"), JSON.stringify(result.errors));
});

test("arc rejects a backwards or full-circle-exceeding sweep and a zero radius", () => {
  const backwards = check(arcDesign({ start: 300, end: 240 }));
  assert.ok(backwards.errors.some((e) => e.code === "arc-sweep"), JSON.stringify(backwards.errors));
  const tooFar = check(arcDesign({ start: 0, end: 400 }));
  assert.ok(tooFar.errors.some((e) => e.code === "arc-sweep"), JSON.stringify(tooFar.errors));
  const flat = check(arcDesign({ radius: 0 }));
  assert.ok(!flat.ok, JSON.stringify(flat.errors));
});

test("arc with neither stroke nor marker warns, and a hairline stroke warns", () => {
  const bare = arcDesign({ stroke: undefined, marker: undefined });
  const bareResult = check(bare);
  assert.ok(bareResult.warnings.some((w) => w.code === "arc-empty"), JSON.stringify(bareResult.warnings));
  const thin = check(arcDesign({ strokeWidth: 1 }));
  assert.ok(thin.warnings.some((w) => w.code === "arc-hairline"), JSON.stringify(thin.warnings));
});

test("arc marker rays and lift pass; bad types and ranges error", () => {
  assert.ok(check(arcDesign({ marker: { at: 0.5, rays: true, lift: 0.05 } })).ok, JSON.stringify(check(arcDesign({ marker: { at: 0.5, rays: true, lift: 0.05 } })).errors));
  const badRays = check(arcDesign({ marker: { at: 0.5, rays: "yes" } }));
  assert.ok(badRays.errors.some((e) => e.code === "schema-wrong-type" && e.path === "layouts.small.children[0].marker.rays"), JSON.stringify(badRays.errors));
  const badLift = check(arcDesign({ marker: { at: 0.5, lift: 0.9 } }));
  assert.ok(!badLift.ok, JSON.stringify(badLift.errors));
});

test("sun binding requires in-range lat and lon", () => {
  const ok = validDesign() as { bindings?: unknown };
  ok.bindings = { countdown: { target: "2027-03-14T09:00:00Z" }, sun: { lat: 60.39, lon: 5.32 } };
  assert.ok(check(ok).ok, JSON.stringify(check(ok).errors));
  const bad = validDesign() as { bindings?: unknown };
  bad.bindings = { countdown: { target: "2027-03-14T09:00:00Z" }, sun: { lat: 91, lon: 5.32 } };
  assert.ok(!check(bad).ok);
});

test("scene requires boat hull and tree canopy colors", () => {
  const d = sceneDesign({
    subjects: [
      { kind: "boat", x: 0.3, baseY: 0.8, height: 0.3 },
      { kind: "tree", x: 0.7, baseY: 0.9, height: 0.5 },
    ],
  });
  const result = check(d);
  assert.ok(!result.ok, JSON.stringify(result.errors));
});

test("formatIssues numbers the errors", () => {
  const result = check({ version: 2 });
  const text = formatIssues(result);
  assert.match(text, /^1\. /);
  assert.equal(formatIssues(check(validDesign())), "No errors.");
});

test("a button with no fill of its own warns when its label is hard to read", () => {
  const warned = (background?: string) => {
    const d = validDesign();
    d.state = { glasses: { type: "number", default: 0 } };
    d.layouts.small.background = "#10243A";
    d.layouts.small.children[0] = { type: "button", label: "Add", action: "increment", stateKey: "glasses", ...(background ? { background } : {}) };
    return check(d).warnings.some((w) => w.code === "contrast-low" && w.message.includes("button label"));
  };
  assert.equal(warned(), true);
  assert.equal(warned("#EAF2F8"), false);
});

test("a live text that reads nothing with the real data is reported", () => {
  const design = (value: string) => ({
    version: 1, name: "Price", palette: { ground: "#FFFFFF", ink: "#111111" },
    bindings: { web: { url: "https://example.com/a.json", refreshMinutes: 30, mappings: { price: "price", rows: "rows" } } },
    layouts: { small: { type: "vstack", children: [
      { type: "text", value, font: { size: 20, weight: "bold" }, color: "ink" },
      { type: "foreach", items: "web.rows", child: { type: "text", value: "{{ item.n }}", font: { size: 12, weight: "regular" }, color: "ink" } },
    ] } },
  });
  const blank = (value: string, web?: { [alias: string]: unknown }) => check(design(value), { web }).warnings.filter((w) => w.code === "live-value-blank").map((w) => w.path);
  const web = { price: "87432.10", rows: [{ n: 1 }] };
  assert.deepEqual(blank('$' + '{{ format(web.price + 0, "#,##0") }}', web), ["layouts.small.children[0].value"]);
  assert.deepEqual(blank("$" + "{{ web.price }}", web), []);
  assert.deepEqual(blank("$" + "{{ web.price }}", { price: 5, rows: [{ m: 1 }] }), ["layouts.small.children[1].child.value"]);
  // Before any data is fetched every live value is empty, which is fine.
  assert.deepEqual(blank('{{ format(web.price + 0, "#,##0") }}'), []);
});

test("an album cover needs the music binding and its own mode", () => {
  const cover = (ref: string, bindings?: unknown) => {
    const d = validDesign();
    if (bindings) d.bindings = bindings;
    d.layouts.small.children[0] = { type: "image", ref };
    return check(d).errors.map((e) => e.code);
  };
  assert.deepEqual(cover("music-recent", { music: { mode: "recent" } }), []);
  assert.deepEqual(cover("music-heavyRotation", { music: { mode: "heavyRotation" } }), []);
  assert.deepEqual(cover("music-recent", { music: { mode: "heavyRotation" } }), ["music-cover"]);
  assert.deepEqual(cover("music-recent"), ["music-cover"]);
});

test("a chart that draws nothing with the real data is reported", () => {
  const warned = (rows: unknown) => check({
    version: 1, name: "Rate", palette: { ground: "#FFFFFF", ink: "#111111" },
    bindings: { web: { url: "https://example.com/a.json", refreshMinutes: 30, mappings: { rows: "rows" } } },
    layouts: { small: { type: "vstack", children: [{ type: "bars", values: "web.rows", style: "line", color: "ink", frame: { height: 40 } }] } },
  }, { web: { rows } }).warnings.some((w) => w.code === "live-value-blank");
  assert.equal(warned([{ USD: 1, EUR: 2 }, { USD: 2, EUR: 3 }]), true);
  assert.equal(warned({ a: 1 }), true);
  assert.equal(warned([{ date: "2026-12-21", USD: 1 }, { date: "2026-12-22", USD: 2 }]), false);
  assert.equal(warned([1, 2, 3]), false);
});

test("a crescent beside the moon phase is reported, a phase drawing or plain night icon is not", () => {
  const warned = (name: string, text: string) => check({
    version: 1, name: "Night", palette: { ground: "#0B1020", ink: "#FFFFFF" },
    layouts: { small: { type: "vstack", background: "ground", children: [
      { type: "symbol", name, color: "ink", fontSize: 40 },
      { type: "text", value: text, font: { size: 16, weight: "bold" }, color: "ink" },
    ] } },
  }).warnings.some((w) => w.code === "moon-fixed");
  assert.equal(warned("moon.fill", "Moon phase"), true);
  assert.equal(warned("moonphase.full.moon", "Moon phase"), false);
  assert.equal(warned("moon.fill", "Sleep"), false);
});

test("a mapping may take one column of a list", () => {
  const errors = (path: string) => check({
    version: 1, name: "Rate", palette: { ground: "#FFFFFF", ink: "#111111" },
    bindings: { web: { url: "https://example.com/a.json", refreshMinutes: 30, mappings: { usd: path } } },
    layouts: { small: { type: "vstack", children: [{ type: "bars", values: "web.usd", style: "line", color: "ink", frame: { height: 40 } }] } },
  }).errors.filter((e) => e.path.includes("mappings"));
  assert.deepEqual(errors("s1.rates[].USD"), []);
  assert.equal(errors("s1.rates[.USD").length, 1);
});

test("buttons and capitals count when a widget is measured", () => {
  const small = (children: unknown[]) => check({ version: 1, name: "T", palette: { ground: "#FFFFFF", ink: "#000000" }, layouts: { small: { type: "vstack", background: "ground", padding: 12, children } } }).warnings.map((w) => w.code);
  const button = { type: "button", label: "Tap", action: "increment", stateKey: "n", amount: 1, padding: 12, background: "#DDDDDD" };
  assert.ok(small([button, button, button, button, button]).includes("content-too-tall"));
  assert.ok(!small([button, button]).includes("content-too-tall"));
  const name = (value: string) => small([{ type: "text", value, uppercase: true, font: { size: 13, weight: "semibold" }, tracking: 0.1, lineLimit: 1, color: "ink", frame: { width: 48 } }]);
  assert.ok(name("Mochi").includes("text-overflow"));
  assert.ok(!name("Mo").includes("text-overflow"));
  // It fits only by shrinking to a size nobody can read.
  const tiny = (value: string) => small([{ type: "text", value, font: { size: 9 }, lineLimit: 1, minimumScaleFactor: 0.6, color: "ink", frame: { width: 138 } }]);
  assert.ok(tiny("Dec 27 \u00b7 Falcon 9 Block 5 | Starlink 15-21").includes("text-overflow"));
  assert.ok(!tiny("Dec 27 \u00b7 Falcon 9").includes("text-overflow"));
  // No line limit, but a frame one line high.
  const boxed = (value: string, height: number) => small([{ type: "text", value, uppercase: true, font: { size: 10, weight: "bold", design: "serif" }, tracking: 0.12, color: "ink", frame: { width: 84, height } }]);
  assert.ok(boxed("USD · Late prices", 14).includes("text-overflow"));
  assert.ok(!boxed("USD · Late prices", 40).includes("text-overflow"));
  assert.ok(!boxed("Prices", 14).includes("text-overflow"));
});

test("Korean, Chinese and Japanese text is measured at its real width", () => {
  const codes = (value: string, web?: Record<string, unknown>) => check({ version: 1, name: "T", palette: { ground: "#FFFFFF", ink: "#000000" }, bindings: { web: { url: "https://a.com/x", mappings: { t: "t" } } }, layouts: { small: { type: "vstack", background: "ground", children: [{ type: "text", value, font: { size: 11 }, lineLimit: 1, color: "ink", frame: { width: 138 } }] } } }, web ? { web: web as never } : {}).warnings.map((w) => w.code);
  assert.ok(codes("2028학년도 대학수학능력시험").includes("text-overflow"));
  assert.ok(!codes("다음 수능").includes("text-overflow"));
  assert.ok(codes('{{ web.t == null ? "--" : web.t }}', { t: "A live title that is far too long for one line" }).includes("text-overflow"));
});

test("a needle turns about the centre of its arc", () => {
  const off = (arc: object, needle: object) => {
    const d: any = validDesign();
    d.layouts.small.children[0] = {
      type: "zstack", frame: { width: 120, height: 120 }, children: [
        { type: "arc", center: { x: 0.5, y: 0.5 }, radius: 0.4, start: 180, end: 360, stroke: "#111111", strokeWidth: 6, frame: { width: 120, height: 120 }, ...arc },
        { type: "vstack", rotation: "date.minute * 3 - 90", frame: { width: 120, height: 120, alignment: "top" }, children: [{ type: "shape", shape: "capsule", fill: "#111111", frame: { width: 4, height: 58 } }], ...needle },
      ],
    };
    return check(d).warnings.some((w) => w.code === "needle-off-centre");
  };
  assert.equal(off({}, {}), false);
  assert.ok(off({ center: { x: 0.5, y: 1 }, frame: { width: 120, height: 60 } }, {}));
  assert.ok(off({ frame: { width: 120, height: 60 } }, {}));
  assert.ok(off({}, { offset: { x: 0, y: 15 } }));
  assert.ok(off({}, { children: [{ type: "shape", shape: "capsule", fill: "#111111", frame: { width: 4, height: 40 } }] }), "it stops short of the hub");
});

test("a ring in a zstack takes its height", () => {
  const tall = (size: number) => {
    const d: any = validDesign();
    d.layouts.small = { type: "vstack", spacing: 6, padding: 10, background: "ground", frame: { maxWidth: "infinity", maxHeight: "infinity" }, children: [
      { type: "text", value: "12,500", font: { size: 40 }, color: "#111111", lineLimit: 1, frame: { height: 48 } },
      { type: "zstack", children: [{ type: "ring", progress: "0.25", lineWidth: 7, color: "#111111", frame: { width: size, height: size } }, { type: "text", value: "25%", font: { size: 13 }, color: "#111111", lineLimit: 1 }] },
      { type: "text", value: "to go", font: { size: 12 }, color: "#111111", lineLimit: 1, frame: { height: 24 } },
    ] };
    return check(d).warnings.some((w) => w.code === "content-too-tall");
  };
  assert.equal(tall(50), false);
  assert.ok(tall(80));
});

test("a number typed behind a live condition is caught", () => {
  const typed = (value: string) => {
    const d: any = validDesign();
    d.layouts.small.children[0] = { type: "text", value, font: { size: 17 }, color: "#111111" };
    return check(d).warnings.some((w) => w.code === "typed-live");
  };
  assert.ok(typed('{{ web.s1 == null ? "--" : "8.14" }}'));
  assert.equal(typed('{{ web.s1 == null ? "--" : web.s1 }}'), false);
  assert.equal(typed('{{ web.s1 == null ? "No" : "Yes" }}'), false);
});

test("short text in a list row is measured with its own value", () => {
  const cut = (width: number, content: string) => {
    const d: any = validDesign();
    d.bindings = { web: { url: "https://a.com/x.json", mappings: { tasks: "tasks" }, refreshMinutes: 30 } };
    d.layouts.medium = { type: "vstack", background: "ground", children: [{ type: "vstack", frame: { width }, children: [{ type: "foreach", items: "web.tasks", child: { type: "hstack", spacing: 6, children: [
      { type: "text", value: "P1", font: { size: 11 }, color: "#111111", frame: { width: 26 } },
      { type: "text", value: "{{ item.content }}", font: { size: 14 }, color: "#111111", lineLimit: 1, minimumScaleFactor: 0.6 },
      { type: "spacer", minLength: 6 },
      { type: "text", value: "{{ item.due }}", font: { size: 12 }, color: "#111111" },
    ] } }] }] };
    return check(d, { web: { tasks: [{ content, due: "Today" }] } }).warnings.some((w) => w.code === "text-overflow");
  };
  assert.ok(cut(160, "Call the dentist"));
  assert.equal(cut(300, "Call the dentist"), false);
  assert.equal(cut(300, "A very long task that nobody would expect to fit on one line of a widget"), false);
});

test("a calendar entry's room is counted", () => {
  const tall = (size: number) => {
    const d: any = validDesign();
    d.bindings = { calendar: { calendarID: "all", lookaheadDays: 7 } };
    const line = { type: "text", value: "{{ calendar.next.title }}", font: { size: 13 }, color: "#111111", lineLimit: 1, frame: { height: 18 }, if: "calendar.next.title != null" };
    d.layouts.small = { type: "vstack", spacing: 6, padding: 16, background: "ground", children: [{ ...line, font: { size }, lineLimit: 3, frame: undefined }, line, line, line] };
    delete d.layouts.small.children[0].frame;
    return check(d).warnings.some((w) => w.code === "content-too-tall");
  };
  assert.ok(tall(40));
  assert.equal(tall(16), false);
});

test("the fixed widths of a list row are counted", () => {
  const wide = (width: number) => {
    const d: any = validDesign();
    d.data = { rows: [{ on: true }] };
    const dot = (when: string) => ({ type: "shape", shape: "circle", fill: "#111111", frame: { width: 9, height: 9 }, if: when });
    d.layouts.small = { type: "vstack", padding: 16, background: "ground", children: [{ type: "foreach", items: "data.rows", child: { type: "hstack", spacing: 6, children: [
      dot("item.on"), dot("!item.on"), { type: "text", value: "A", font: { size: 12 }, color: "#111111", frame: { width } },
    ] } }] };
    return check(d).warnings.some((w) => w.code === "content-too-wide");
  };
  assert.ok(wide(130));
  assert.equal(wide(110), false);
});

test("a row wider than its own column is caught", () => {
  const spills = (width: number) => {
    const d: any = validDesign();
    const text = (w: number) => ({ type: "text", value: "A", font: { size: 12 }, color: "#111111", frame: { width: w } });
    d.layouts.medium = { type: "hstack", background: "ground", children: [text(60), { type: "vstack", frame: { width }, children: [{ type: "hstack", spacing: 6, children: [text(118), text(58)] }] }] };
    return check(d).warnings.some((w) => w.code === "content-too-wide");
  };
  assert.ok(spills(160));
  assert.equal(spills(182), false);
});

function paletteDesign(
  children: unknown[],
  palette: Record<string, string> = {},
  paletteDark?: Record<string, string> | null,
): any {
  const light = { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#C9653E", ...palette };
  const dark = paletteDark === null ? undefined : { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#E07A52", ...(paletteDark ?? palette) };
  return {
    version: 1,
    name: "Palette rules",
    palette: light,
    ...(dark === undefined ? {} : { paletteDark: dark }),
    layouts: {
      small: {
        type: "vstack",
        background: "ground",
        padding: 16,
        children,
      },
    },
  };
}

test("raw hex in a layout warns, except transparent fades and the button scrim", () => {
  const text = { type: "text", value: "Hi", font: { size: 16 }, color: "#FFFFFF" };
  const warned = check(paletteDesign([text]));
  assert.deepEqual(warned.errors, []);
  assert.equal(warned.ok, true);
  const raw = warned.warnings.find((warning) => warning.code === "color-raw-hex");
  assert.ok(raw !== undefined, JSON.stringify(warned.warnings));
  assert.equal(raw.path, "layouts.small.children[0].color");

  const transparent = check(paletteDesign([{ type: "shape", shape: "rect", fill: "#12345600" }]));
  assert.ok(!transparent.warnings.some((warning) => warning.code === "color-raw-hex"), JSON.stringify(transparent.warnings));

  const scrim = check(paletteDesign([{ type: "shape", shape: "rect", fill: "#000000A6" }]));
  assert.ok(!scrim.warnings.some((warning) => warning.code === "color-raw-hex"), JSON.stringify(scrim.warnings));

  const almostScrim = check(paletteDesign([{ type: "shape", shape: "rect", fill: "#000000A5" }]));
  assert.ok(almostScrim.warnings.some((warning) => warning.code === "color-raw-hex"), JSON.stringify(almostScrim.warnings));
});

test("a palette name missing from one of two palettes errors", () => {
  const text = (color: string) => ({ type: "text", value: "Hi", font: { size: 16 }, color });
  const palette = { ground: "#0A0A0B", ink: "#FFFFFF", onlyLight: "#C9653E" };
  const paletteDark = { ground: "#0A0A0B", ink: "#FFFFFF", onlyDark: "#E07A52" };

  const lightOnly = check(paletteDesign([text("onlyLight")], palette, paletteDark));
  assert.equal(lightOnly.ok, false);
  const missingDark = lightOnly.errors.find((error) => error.code === "palette-missing-in-mode");
  assert.ok(missingDark !== undefined, JSON.stringify(lightOnly.errors));
  assert.equal(missingDark.path, "layouts.small.children[0].color");
  assert.match(missingDark.message, /missing from paletteDark/);
  assert.ok(!lightOnly.errors.some((error) => error.code === "palette-unknown-color"));

  const darkOnly = check(paletteDesign([text("onlyDark")], palette, paletteDark));
  const missingLight = darkOnly.errors.find((error) => error.code === "palette-missing-in-mode");
  assert.ok(missingLight !== undefined, JSON.stringify(darkOnly.errors));
  assert.match(missingLight.message, /missing from palette\b/);

  const unknown = check(paletteDesign([text("nope")], palette, paletteDark));
  assert.ok(unknown.errors.some((error) => error.code === "palette-unknown-color"), JSON.stringify(unknown.errors));
  assert.ok(!unknown.errors.some((error) => error.code === "palette-missing-in-mode"), JSON.stringify(unknown.errors));

  const singlePalette = check(paletteDesign([text("onlyLight")], palette, null));
  assert.deepEqual(singlePalette.errors, []);
});

test("a drawing needs known inputs, bounded code and a layout behind it", () => {
  const withPen = (pen: object) => codes(check({ ...validDesign(), pen: { inputs: { days: "countdown.days" }, samples: [{ days: 3 }], code: { small: "function widget(d){}" }, ...pen } }));
  assert.deepEqual(withPen({}), []);
  assert.deepEqual(withPen({ fit: { small: { a: 1 } } }), []);
  assert.ok(withPen({ inputs: { days: "countdown.dais" } }).includes("expr-unknown-field"));
  assert.ok(withPen({ inputs: { "a b": "1" } }).includes("schema-bad-value"));
  assert.ok(withPen({ code: { medium: "x" } }).includes("pen-no-backup"));
  assert.ok(withPen({ code: { small: "x".repeat(60_001) } }).includes("pen-limit"));
  assert.ok(withPen({ samples: "none" }).includes("schema-wrong-type"));
  assert.ok(withPen({ url: "https://example.com" }).includes("schema-unknown-field"));
});
