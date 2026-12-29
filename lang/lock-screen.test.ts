import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { check } from "./checker.ts";
import { buildContext } from "./context.ts";
import { layoutFindings } from "./layout.ts";
import { renderLockScreen, renderWidget } from "./render.ts";
import { LAYOUT_SIZES, LOCK_SCREEN_COLORS, LOCK_SCREEN_FOCUS } from "./types.ts";
import { validate } from "./validator.ts";

const load = (path: string) => JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));
const weather = load("./examples/weather.json");

test("Lock Screen focus is additive and does not add a Home Screen size", () => {
  const schema = load("./schema.json");
  assert.deepEqual(schema.$defs.lockScreenFocus.enum, LOCK_SCREEN_FOCUS);
  assert.deepEqual(Object.keys(schema.properties.lockScreen.properties), ["rectangular", "circular"]);
  assert.equal(schema.properties.lockScreen.additionalProperties, false);
  assert.equal(schema.properties.lockScreen.minProperties, 1);
  assert.equal(check(weather).ok, true);
  for (const focus of LOCK_SCREEN_FOCUS) {
    for (const family of ["rectangular", "circular"]) {
      const result = check({ ...weather, lockScreen: { [family]: focus } });
      assert.deepEqual(result.errors, []);
    }
  }
  assert.ok(check({ ...weather, lockScreen: { rectangular: "temperatureAndIcon", circular: "value" } }).ok);
});

test("reject malformed or unsupported accessories", () => {
  for (const lockScreen of [null, [], {}, "temperature", { inline: "value" },
    { circular: null }, { rectangular: "full" }, { circular: { type: "text" } }]) {
    const result = check({ ...weather, lockScreen });
    assert.ok(result.errors.some(({ path }) => path.startsWith("lockScreen")), JSON.stringify(lockScreen));
  }
});

const text = (value: string, size = 16, more = {}) => ({ type: "text", value, font: { size, weight: "semibold" }, lineLimit: 1, ...more });
const lock = (node: unknown, size = "rectangular") => ({ version: 1, name: "Lock", data: { week: [1, 0, 1, 1, 0, 1, 0], many: Array.from({ length: 40 }, (_, i) => i) }, layouts: { [size]: node } });
const codes = (node: unknown, size?: string) => check(lock(node, size)).errors.map((e) => e.code);

const glance = {
  type: "vstack", spacing: 6, alignment: "leading", frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "leading" },
  children: [
    text("4 of 7", 22, { color: "primary" }),
    { type: "hstack", spacing: 6, children: [{ type: "foreach", items: "data.week", child: { type: "zstack", children: [
      { type: "shape", shape: "circle", fill: "primary", if: "item == 1", frame: { width: 12, height: 12 } },
      { type: "shape", shape: "circle", fill: "faint", if: "item != 1", frame: { width: 12, height: 12 } },
    ] } }] },
  ],
};

test("a Lock Screen layout can stand alone or sit beside untouched Home Screen ones", () => {
  assert.deepEqual(Object.keys(load("./schema.json").properties.layouts.properties), LAYOUT_SIZES);
  assert.deepEqual(validate(lock(glance)).findings, []);
  const before = validate(weather);
  const both = validate({ ...weather, data: { ...weather.data, week: [1, 0] }, layouts: { ...weather.layouts, rectangular: glance } });
  assert.deepEqual(both.findings, before.findings);
});

test("nothing too small, too thin or invisible in one tint passes", () => {
  assert.deepEqual(codes(text("Small", 11)), ["text-too-small"]);
  assert.deepEqual(codes(text("Fine", 12)), []);
  assert.deepEqual(codes(text("Shrinks", 14, { minimumScaleFactor: 0.5 })), ["lock-too-small"]);
  assert.deepEqual(codes(text("Shrinks", 14, { minimumScaleFactor: 0.8 })), []);
  assert.deepEqual(codes({ ...text("Thin"), font: { size: 20, weight: "light" } }), ["lock-too-small"]);
  assert.deepEqual(codes(text("Hot \u{1F525}")), ["lock-node"]);
  assert.deepEqual(codes(text("Red", 16, { color: "#FF0000" })), ["lock-color"]);
  assert.deepEqual(codes(text("Pale", 16, { opacity: 0.4 })), ["lock-color"]);
  assert.deepEqual(codes({ type: "ring", progress: "0.5", lineWidth: 2, frame: { width: 60, height: 60 } }, "circular"), ["lock-too-small"]);
  assert.deepEqual(codes({ type: "shape", shape: "circle", fill: "primary", frame: { width: 2, height: 2 } }), ["lock-too-small", "lock-too-small"]);
  assert.deepEqual(codes({ type: "path", commands: [{ move: [0, 0] }, { line: [1, 1] }], stroke: "primary" }), ["lock-too-small"]);
  assert.deepEqual(codes({ type: "bars", values: "data.many", color: "primary" }), ["lock-too-small"]);
  assert.deepEqual(codes({ type: "bars", values: "data.many", color: "primary", style: "line" }), []);
  for (const node of [{ type: "divider" }, { type: "button", label: "Add", action: "increment", stateKey: "n" }, { type: "image", ref: "photo" }]) {
    assert.deepEqual(codes(node), ["lock-node"], node.type);
  }
});

test("the backdrop belongs to the outermost node, and text never sits on its own tint", () => {
  assert.deepEqual(codes({ type: "zstack", background: "backdrop", children: [text("72")] }, "circular"), []);
  assert.deepEqual(codes({ type: "zstack", children: [text("72", 16, { background: "backdrop" })] }, "circular"), ["lock-color"]);
  assert.deepEqual(codes({ type: "zstack", background: "faint", children: [text("72")] }, "circular"), ["lock-color"]);
  const on = (fill: string) => ({ type: "zstack", children: [{ type: "shape", shape: "capsule", fill }, text("72")] });
  assert.deepEqual(codes(on("primary")), ["lock-on-fill"]);
  assert.deepEqual(codes(on("faint")), []);
});

test("text in the corners of a circle is reported", () => {
  const corner = lock({ type: "vstack", alignment: "leading", frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "topLeading" }, children: [text("Mon", 14)] }, "circular");
  assert.ok(layoutFindings(renderWidget(corner, "circular", { paths: true }), "circular").some((f) => f.code === "content-off-canvas" && /circle/.test(f.message)));
  const middle = lock({ type: "vstack", frame: { maxWidth: "infinity", maxHeight: "infinity" }, children: [text("Mon", 14)] }, "circular");
  assert.deepEqual(layoutFindings(renderWidget(middle, "circular", { paths: true }), "circular"), []);
});

test("the preview draws one tint and never the palette", () => {
  const html = renderLockScreen({ ...lock(glance), palette: { primary: "#FF0000", faint: "#00FF00" } }, "rectangular", "dark", { ctx: buildContext(lock(glance), { now: new Date() }) });
  assert.ok(html.includes(`rgba(255,255,255,${LOCK_SCREEN_COLORS["faint"].alpha})`));
  assert.ok(!/#FF0000|#00FF00/.test(html));
});

test("Lock Screen nodes have their own limit and leave the Home Screen one alone", () => {
  const row = (n: number) => ({ type: "hstack", children: Array.from({ length: n }, () => text("1", 12)) });
  const nested = (groups: number, n: number) => ({ type: "vstack", children: Array.from({ length: groups }, () => row(n)) });
  assert.ok(codes(nested(2, 12)).includes("limit-nodes"));
  const full = { version: 1, name: "Full", layouts: { large: nested(5, 22), rectangular: glance }, data: { week: [1] } };
  assert.ok(!check(full).errors.some((e) => e.code === "limit-nodes"));
});
