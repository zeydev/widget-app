import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

function loadJson(path: string): any {
  return JSON.parse(readFileSync(path, "utf8"));
}

const schema = loadJson(join(root, "lang", "schema.json"));
const countdown = loadJson(join(root, "lang", "examples", "countdown.json"));
const weather = loadJson(join(root, "lang", "examples", "weather.json"));
const examples = [countdown, weather];

function collectNodeTypes(node: any, out: Set<string>): void {
  if (!node || typeof node !== "object") return;
  if (typeof node.type === "string") out.add(node.type);
  if (Array.isArray(node.children)) {
    for (const child of node.children) collectNodeTypes(child, out);
  }
  if (node.child) collectNodeTypes(node.child, out);
  if (node.overlay) collectNodeTypes(node.overlay, out);
}

function nodeEnumFromSchema(): Set<string> {
  const defs = schema["$defs"];
  const kinds = [
    "vstack",
    "hstack",
    "zstack",
    "foreach",
    "text",
    "image",
    "symbol",
    "shape",
    "path",
    "arc",
    "gradient",
    "spacer",
    "ring",
    "bars",
    "divider",
    "button",
  ];
  const out = new Set<string>();
  for (const kind of kinds) {
    const def = defs[kind];
    assert.ok(def, `schema missing def for ${kind}`);
    const t = def.properties?.type?.const;
    assert.equal(t, kind, `schema def ${kind} should pin type to ${kind}`);
    out.add(t);
  }
  return out;
}

function assertNodePropsAllowed(node: any, where: string): void {
  if (!node || typeof node !== "object") return;
  const kind = node.type;
  const def = schema["$defs"][kind];
  assert.ok(def, `${where}: unknown node type ${kind}`);
  const allowed = new Set(Object.keys(def.properties ?? {}));
  for (const key of Object.keys(node)) {
    assert.ok(allowed.has(key), `${where}: property ${key} is not defined for ${kind} in schema`);
  }
  if (Array.isArray(node.children)) {
    node.children.forEach((c: any, i: number) => assertNodePropsAllowed(c, `${where}.children[${i}]`));
  }
  if (node.child) assertNodePropsAllowed(node.child, `${where}.child`);
  if (node.overlay) assertNodePropsAllowed(node.overlay, `${where}.overlay`);
}

test("schema is valid JSON with $schema set", () => {
  assert.equal(typeof schema, "object");
  assert.ok(schema["$schema"], "schema must set $schema");
  assert.match(String(schema["$schema"]), /2020-12/, "schema should target draft 2020-12");
});

test("every example has version 1 and at least one layout", () => {
  for (const ex of examples) {
    assert.equal(ex.version, 1);
    assert.ok(ex.layouts && typeof ex.layouts === "object", "layouts required");
    const sizes = Object.keys(ex.layouts);
    assert.ok(sizes.length >= 1, "at least one layout required");
    for (const size of sizes) {
      assert.ok(["small", "medium", "large"].includes(size), `bad size ${size}`);
    }
  }
});

test("both examples hold all three sizes", () => {
  for (const ex of examples) {
    assert.deepEqual(Object.keys(ex.layouts).sort(), ["large", "medium", "small"]);
  }
});

test("every node type used in examples is in the schema enum", () => {
  const allowed = nodeEnumFromSchema();
  for (const ex of examples) {
    const used = new Set<string>();
    for (const layout of Object.values(ex.layouts)) collectNodeTypes(layout, used);
    for (const t of used) {
      assert.ok(allowed.has(t), `node type ${t} is not in schema`);
    }
  }
});

test("every property used in examples is defined in the schema", () => {
  for (const ex of examples) {
    const topAllowed = new Set(Object.keys(schema.properties ?? {}));
    for (const key of Object.keys(ex)) {
      assert.ok(topAllowed.has(key), `top level property ${key} not in schema`);
    }
    for (const [size, layout] of Object.entries(ex.layouts)) {
      assertNodePropsAllowed(layout, size);
    }
  }
});

test("node objects in schema set additionalProperties false", () => {
  const kinds = [
    "vstack", "hstack", "zstack", "foreach", "text", "image", "symbol",
    "shape", "path", "arc", "gradient", "spacer", "ring", "bars", "divider", "button", "scene",
  ];
  for (const kind of kinds) {
    assert.equal(schema["$defs"][kind].additionalProperties, false, `${kind} must forbid extra properties`);
  }
});

test("schema bindings.weather has the documented shape", () => {
  const weather = schema.properties.bindings.properties.weather;
  assert.ok(weather, "schema must define bindings.weather");
  assert.deepEqual(
    [...weather.required].sort(),
    ["latitude", "longitude", "place", "units"],
  );
  assert.equal(weather.additionalProperties, false);
  assert.deepEqual(weather.properties.units.enum, ["metric", "imperial"]);
  assert.equal(weather.properties.latitude.minimum, -90);
  assert.equal(weather.properties.latitude.maximum, 90);
  assert.equal(weather.properties.longitude.minimum, -180);
  assert.equal(weather.properties.longitude.maximum, 180);
  assert.equal(weather.properties.place.type, "string");
  assert.equal(weather.properties.place.minLength, 1);
  assert.equal(weather.properties.place.maxLength, 400);
  assert.equal(weather.properties.latitude.type, "number");
  assert.equal(weather.properties.longitude.type, "number");
});

test("schema bindings.calendar and bindings.reminders have the documented shapes", () => {
  const calendar = schema.properties.bindings.properties.calendar;
  assert.ok(calendar, "schema must define bindings.calendar");
  assert.deepEqual(
    [...calendar.required].sort(),
    ["calendarID", "lookaheadDays"],
  );
  assert.equal(calendar.additionalProperties, false);
  assert.equal(calendar.properties.calendarID.type, "string");
  assert.equal(calendar.properties.calendarID.minLength, 1);
  assert.equal(calendar.properties.calendarID.maxLength, 400);
  assert.equal(calendar.properties.calendarID.pattern, "\\S");
  assert.equal(calendar.properties.lookaheadDays.type, "integer");
  assert.equal(calendar.properties.lookaheadDays.minimum, 1);
  assert.equal(calendar.properties.lookaheadDays.maximum, 30);

  const reminders = schema.properties.bindings.properties.reminders;
  assert.ok(reminders, "schema must define bindings.reminders");
  assert.equal(reminders.type, "object");
  assert.equal(reminders.additionalProperties, false);
  assert.deepEqual(reminders.properties, {});
});

test("schema bindings.health has the documented shape", () => {
  const health = schema.properties.bindings.properties.health;
  assert.ok(health, "schema must define bindings.health");
  assert.deepEqual([...health.required].sort(), ["metrics"]);
  assert.equal(health.additionalProperties, false);
  const metrics = health.properties.metrics;
  assert.equal(metrics.type, "array");
  assert.equal(metrics.minItems, 1);
  assert.equal(metrics.uniqueItems, true);
  assert.deepEqual(metrics.items.enum, [
    "steps", "distance", "sleep", "heartRate", "restingHeartRate", "hrv",
    "spo2", "respiratoryRate", "vo2Max", "activeEnergy", "basalEnergy",
    "exerciseMinutes", "standHours", "weight", "height", "flightsClimbed",
    "walkingSpeed", "stepLength", "bodyMassIndex", "workouts", "water",
    "mindful", "rings",
  ]);
});

test("schema bindings.focus is presence only", () => {
  const focus = schema.properties.bindings.properties.focus;
  assert.ok(focus, "schema must define bindings.focus");
  assert.equal(focus.type, "object");
  assert.equal(focus.additionalProperties, false);
  assert.deepEqual(focus.properties, {});
});

test("schema bindings.music requires a known mode", () => {
  const music = schema.properties.bindings.properties.music;
  assert.ok(music, "schema must define bindings.music");
  assert.equal(music.type, "object");
  assert.deepEqual(music.required, ["mode"]);
  assert.equal(music.additionalProperties, false);
  assert.deepEqual(music.properties.mode.enum, ["recent", "heavyRotation"]);
});

test("schema bindings.screenTime is presence only", () => {
  const screenTime = schema.properties.bindings.properties.screenTime;
  assert.ok(screenTime, "schema must define bindings.screenTime");
  assert.equal(screenTime.type, "object");
  assert.equal(screenTime.additionalProperties, false);
  assert.deepEqual(screenTime.properties, {});
});

test("schema bindings.home is presence only", () => {
  const home = schema.properties.bindings.properties.home;
  assert.ok(home, "schema must define bindings.home");
  assert.equal(home.type, "object");
  assert.equal(home.additionalProperties, false);
  assert.deepEqual(home.properties, {});
});

test("schema bindings.web has the documented shape", () => {
  const web = schema.properties.bindings.properties.web;
  assert.ok(web, "schema must define bindings.web");
  assert.deepEqual([...web.required].sort(), ["mappings", "refreshMinutes", "url"]);
  assert.equal(web.additionalProperties, false);
  assert.equal(web.properties.url.type, "string");
  assert.equal(web.properties.url.minLength, 1);
  assert.equal(web.properties.url.maxLength, 400);
  assert.equal(web.properties.url.pattern, "^[Hh][Tt][Tt][Pp][Ss]://[^\\s@\\\\]+$");
  const urlPattern = new RegExp(web.properties.url.pattern);
  assert.ok(urlPattern.test("https://example.com/feed.json"));
  assert.ok(urlPattern.test("HTTPS://example.com/feed.json"));
  assert.ok(!urlPattern.test("http://example.com/feed.json"));
  assert.ok(!urlPattern.test("https://@example.com/feed.json"));
  assert.ok(!urlPattern.test("https:example.com/feed.json"));
  assert.ok(!urlPattern.test("https://user@host.example/x"));
  assert.ok(!urlPattern.test("https://host.example/a b"));
  assert.ok(!urlPattern.test("https://host.example\\back"));
  const mappings = web.properties.mappings;
  assert.equal(mappings.type, "object");
  assert.equal(mappings.minProperties, 1);
  assert.equal(mappings.maxProperties, 16);
  assert.equal(mappings.propertyNames.pattern, "^[A-Za-z][A-Za-z0-9_]{0,31}$");
  assert.equal(mappings.additionalProperties.type, "string");
  assert.equal(mappings.additionalProperties.minLength, 1);
  assert.equal(mappings.additionalProperties.maxLength, 200);
  assert.equal(
    mappings.additionalProperties.pattern,
    "^[A-Za-z_][A-Za-z0-9_]*(\\[\\d+\\])*(\\.[A-Za-z_][A-Za-z0-9_]*(\\[\\d+\\])*){0,7}$",
  );
  const pathPattern = new RegExp(mappings.additionalProperties.pattern);
  assert.ok(pathPattern.test("data.price"));
  assert.ok(pathPattern.test("items[0].bid"));
  assert.ok(pathPattern.test("a.b.c.d.e.f.g.h"), "exactly 8 segments");
  assert.ok(!pathPattern.test("a.b.c.d.e.f.g.h.i"), "9 segments");
  assert.ok(!pathPattern.test("data..price"));
  assert.ok(!pathPattern.test("[0].price"));
  assert.equal(web.properties.refreshMinutes.type, "integer");
  assert.equal(web.properties.refreshMinutes.minimum, 15);
});

test("limits file exports the documented constants", async () => {
  const limits = await import("./limits.ts");
  assert.equal(limits.MAX_NODES, 120);
  assert.equal(limits.MAX_DEPTH, 12);
  assert.equal(limits.MIN_TEXT_SIZE, 9);
  assert.equal(limits.MAX_LIST_ITEMS, 20);
  assert.equal(limits.MAX_STRING, 400);
  assert.ok(typeof limits.MAX_IMAGE_BYTES === "number" && limits.MAX_IMAGE_BYTES > 0);
  assert.equal(limits.MAX_IMAGE_DIMENSION, 1600);
  assert.ok(typeof limits.MAX_EXPR_LENGTH === "number" && limits.MAX_EXPR_LENGTH > 0);
  assert.equal(limits.WEB_MIN_REFRESH_MINUTES, 15);
  assert.equal(limits.MAX_WEB_MAPPINGS, 16);
  assert.equal(limits.MAX_WEB_URL_LENGTH, 400);
  assert.equal(limits.MAX_WEB_PATH_LENGTH, 200);
  assert.equal(limits.MAX_WEB_PATH_SEGMENTS, 8);
});

test("schema pins the checker ref pattern and length", () => {
  const ref = schema["$defs"].image.properties.ref;
  assert.equal(ref.pattern, "^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$");
  assert.equal(ref.maxLength, 64);
  const pattern = new RegExp(ref.pattern);
  assert.ok(pattern.test("a"));
  assert.ok(pattern.test("a_b"));
  assert.ok(pattern.test("a".repeat(64)));
  assert.ok(!pattern.test("photo.abc"), "a dot must not match the ref pattern");
  assert.ok(!pattern.test("a".repeat(65)), "65 chars must not match the ref pattern");
  assert.ok(!pattern.test("-lead"));
  assert.ok(!pattern.test("_lead"));
  assert.ok(!pattern.test(""));
});

test("types file mentions every node kind", () => {
  const src = readFileSync(join(root, "lang", "types.ts"), "utf8");
  for (const t of ["vstack", "hstack", "zstack", "foreach", "text", "image", "symbol", "shape", "path", "arc", "gradient", "spacer", "ring", "bars", "divider", "button", "scene"]) {
    assert.ok(src.includes(`"${t}"`), `types.ts should mention ${t}`);
  }
});
