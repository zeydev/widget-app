import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { MAX_DEPTH, MAX_NODES, MAX_TEXT_SIZE, MIN_TEXT_SIZE } from "./limits.ts";
import { validate } from "./validator.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

function loadJson(path: string): any {
  return JSON.parse(readFileSync(path, "utf8"));
}

const schema = loadJson(join(root, "lang", "schema.json"));
const index = loadJson(join(here, "examples", "index.json"));
const HEX_RE = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/;
const NAME_RE = /^[A-Za-z][A-Za-z0-9_-]*$/;

const entries: { file: string; doc: any; raw: string }[] = index.map((e: any) => {
  const raw = readFileSync(join(here, "examples", e.file), "utf8");
  return { file: e.file, doc: JSON.parse(raw), raw };
});

function defKeys(name: string): Set<string> {
  const props = schema["$defs"][name]?.properties ?? {};
  return new Set(Object.keys(props));
}

function assertKeysAllowed(obj: any, allowed: Set<string>, where: string) {
  for (const key of Object.keys(obj)) {
    assert.ok(allowed.has(key), `${where}: property ${key} is not defined in schema`);
  }
}

function validateGradient(fill: any, where: string) {
  if (typeof fill === "string" || fill == null) return;
  assert.equal(typeof fill, "object", `${where}: gradient fill must be an object`);
  const allowed = new Set(["kind", "stops", "angle", "center", "radius"]);
  assertKeysAllowed(fill, allowed, where);
  assert.ok(["linear", "radial"].includes(fill.kind), `${where}: bad gradient kind ${fill.kind}`);
  assert.ok(Array.isArray(fill.stops) && fill.stops.length >= 1, `${where}: gradient needs stops`);
  const stopAllowed = defKeys("gradientStop");
  fill.stops.forEach((stop: any, i: number) => {
    assertKeysAllowed(stop, stopAllowed, `${where}.stops[${i}]`);
    assert.ok("color" in stop, `${where}.stops[${i}]: color required`);
  });
  if (fill.center) assertKeysAllowed(fill.center, new Set(["x", "y"]), `${where}.center`);
}

function validateSubObjects(node: any, where: string) {
  if (node.font) {
    const fontDef = schema["$defs"].text.properties.font;
    assertKeysAllowed(node.font, new Set(Object.keys(fontDef.properties ?? {})), `${where}.font`);
    if (node.font.weight) {
      assert.ok(fontDef.properties.weight.enum.includes(node.font.weight), `${where}.font.weight ${node.font.weight} not in schema`);
    }
    if (node.font.design) {
      assert.ok(fontDef.properties.design.enum.includes(node.font.design), `${where}.font.design ${node.font.design} not in schema`);
    }
    assert.ok(node.font.size >= MIN_TEXT_SIZE, `${where}.font.size ${node.font.size} below MIN_TEXT_SIZE`);
    assert.ok(node.font.size <= MAX_TEXT_SIZE, `${where}.font.size ${node.font.size} above MAX_TEXT_SIZE`);
  }
  if (node.fontSize !== undefined) {
    assert.ok(node.fontSize >= MIN_TEXT_SIZE, `${where}.fontSize ${node.fontSize} below MIN_TEXT_SIZE`);
    assert.ok(node.fontSize <= MAX_TEXT_SIZE, `${where}.fontSize ${node.fontSize} above MAX_TEXT_SIZE`);
  }
  for (const key of ["frame", "offset"] as const) {
    if (node[key]) assertKeysAllowed(node[key], defKeys(key), `${where}.${key}`);
  }
  if (node.padding && typeof node.padding === "object") {
    assertKeysAllowed(node.padding, new Set(["top", "leading", "bottom", "trailing", "horizontal", "vertical"]), `${where}.padding`);
  }
  if (node.background) validateGradient(node.background, `${where}.background`);
  if (node.fill) validateGradient(node.fill, `${where}.fill`);
  if (node.stroke) validateGradient(node.stroke, `${where}.stroke`);
  if (node.gradient) validateGradient(node.gradient, `${where}.gradient`);
  if (node.commands) {
    const lengths: Record<string, number> = { move: 2, line: 2, quad: 4, curve: 6 };
    node.commands.forEach((cmd: any, i: number) => {
      const keys = Object.keys(cmd);
      assert.equal(keys.length, 1, `${where}.commands[${i}]: exactly one command key`);
      const k = keys[0];
      assert.ok(["move", "line", "quad", "curve", "close"].includes(k), `${where}.commands[${i}]: ${k} not allowed`);
      if (k === "close") assert.equal(cmd.close, true);
      else assert.equal(cmd[k].length, lengths[k], `${where}.commands[${i}].${k}: wrong coordinate count`);
    });
  }
}

type WalkOut = { count: number; types: Set<string>; hasIf: boolean };

function walk(node: any, where: string, depth: number, out: WalkOut): void {
  assert.ok(node && typeof node === "object", `${where}: node must be an object`);
  assert.ok(typeof node.type === "string", `${where}: node needs a type`);
  const def = schema["$defs"][node.type];
  assert.ok(def, `${where}: unknown node type ${node.type}`);
  assertKeysAllowed(node, new Set(Object.keys(def.properties ?? {})), where);
  for (const req of def.required ?? []) {
    assert.ok(req in node, `${where}: ${node.type} is missing required ${req}`);
  }
  // enum valued fields straight from the schema definition
  for (const [key, propSchema] of Object.entries<any>(def.properties ?? {})) {
    if (propSchema?.enum && key in node) {
      assert.ok(propSchema.enum.includes(node[key]), `${where}.${key} ${node[key]} not in ${node.type} enum`);
    }
  }
  validateSubObjects(node, where);
  out.count += 1;
  out.types.add(node.type);
  if ("if" in node) out.hasIf = true;
  assert.ok(depth <= MAX_DEPTH, `${where}: depth ${depth} over MAX_DEPTH`);
  if (Array.isArray(node.children)) {
    node.children.forEach((c: any, i: number) => walk(c, `${where}.children[${i}]`, depth + 1, out));
  }
  if (node.child) walk(node.child, `${where}.child`, depth + 1, out);
  if (node.overlay) walk(node.overlay, `${where}.overlay`, depth + 1, out);
}

function collectColors(node: any, out: string[]): void {
  if (!node || typeof node !== "object") return;
  const colorFields = ["color", "track"];
  for (const f of colorFields) if (typeof node[f] === "string") out.push(node[f]);
  for (const f of ["fill", "background", "stroke"]) {
    const v = node[f];
    if (typeof v === "string") out.push(v);
    else if (v && typeof v === "object") for (const s of v.stops ?? []) out.push(s.color);
  }
  if (node.gradient && typeof node.gradient === "object") {
    for (const s of node.gradient.stops ?? []) out.push(s.color);
  }
  for (const c of node.children ?? []) collectColors(c, out);
  if (node.child) collectColors(node.child, out);
  if (node.overlay) collectColors(node.overlay, out);
}

function assertNoBadDashes(value: any, where: string) {
  if (typeof value === "string") {
    assert.ok(!/[—–]/.test(value), `${where}: contains an em or en dash`);
  } else if (Array.isArray(value)) {
    value.forEach((v, i) => assertNoBadDashes(v, `${where}[${i}]`));
  } else if (value && typeof value === "object") {
    for (const [k, v] of Object.entries(value)) assertNoBadDashes(v, `${where}.${k}`);
  }
}

test("index lists all 21 examples with prompt, title, sizes, tags", () => {
  assert.ok(Array.isArray(index), "index.json must be an array");
  assert.equal(index.length, 21, "index.json must list 21 examples");
  const files = index.map((e: any) => e.file);
  assert.equal(new Set(files).size, 21, "index files must be unique");
  for (const e of index) {
    assert.ok(e.file && e.title && e.prompt, `${e.file}: file, title, prompt required`);
    assert.deepEqual([...e.sizes].sort(), ["large", "medium", "small"], `${e.file}: sizes must be all three`);
    assert.ok(Array.isArray(e.tags) && e.tags.length >= 1, `${e.file}: tags required`);
  }
});

test("every indexed example parses with version 1, both palettes and all three layouts", () => {
  const topAllowed = new Set(Object.keys(schema.properties ?? {}));
  for (const { file, doc } of entries) {
    assertKeysAllowed(doc, topAllowed, file);
    assert.equal(doc.version, 1, `${file}: version must be 1`);
    assert.ok(doc.name, `${file}: name required`);
    assert.ok(doc.palette && typeof doc.palette === "object", `${file}: palette required`);
    assert.ok(doc.paletteDark && typeof doc.paletteDark === "object", `${file}: paletteDark required`);
    assert.deepEqual(Object.keys(doc.layouts).sort(), ["large", "medium", "small"], `${file}: must have all three layouts`);
    assert.notEqual(JSON.stringify(doc.layouts.medium), JSON.stringify(doc.layouts.small), `${file}: medium must not repeat small`);
  }
});

test("every node in every example uses only schema-defined types and properties, within limits", () => {
  for (const { file, doc } of entries) {
    const out: WalkOut = { count: 0, types: new Set(), hasIf: false };
    for (const [size, layout] of Object.entries(doc.layouts)) {
      walk(layout, `${file}.layouts.${size}`, 1, out);
    }
    assert.ok(out.count <= MAX_NODES, `${file}: ${out.count} nodes over MAX_NODES ${MAX_NODES}`);
  }
});

test("every color name in layouts resolves in both palettes, with no raw hex in layouts", () => {
  for (const { file, doc } of entries) {
    const colors: string[] = [];
    for (const layout of Object.values(doc.layouts)) collectColors(layout, colors);
    for (const c of colors) {
      if (c.startsWith("#")) {
        assert.ok(HEX_RE.test(c), `${file}: ${c} is not a valid hex color`);
        assert.fail(`${file}: raw hex ${c} in layout, use a palette name`);
      } else {
        assert.ok(NAME_RE.test(c), `${file}: ${c} is not a valid color name`);
        assert.ok(c in doc.palette, `${file}: color ${c} not in palette`);
        assert.ok(c in doc.paletteDark, `${file}: color ${c} not in paletteDark`);
      }
    }
    // palette values themselves must be hex colors
    for (const [palName, pal] of [["palette", doc.palette], ["paletteDark", doc.paletteDark]] as const) {
      for (const [k, v] of Object.entries(pal)) {
        assert.ok(HEX_RE.test(String(v)), `${file}.${palName}.${k}: ${v} is not hex`);
      }
    }
  }
});

test("countdown bindings are present wherever countdown expressions are used", () => {
  for (const { file, doc } of entries) {
    const serialized = JSON.stringify(doc.layouts);
    if (serialized.includes("countdown.")) {
      assert.ok(doc.bindings?.countdown?.target, `${file}: uses countdown.* without bindings.countdown.target`);
    }
  }
});

test("set uses the required variety of node types and conditionals", () => {
  const types = new Set<string>();
  let hasIf = false;
  for (const { doc } of entries) {
    const out: WalkOut = { count: 0, types: new Set(), hasIf: false };
    for (const layout of Object.values(doc.layouts)) walk(layout, "x", 1, out);
    out.types.forEach((t) => types.add(t));
    hasIf = hasIf || out.hasIf;
  }
  for (const required of ["foreach", "ring", "bars", "gradient", "path", "shape", "symbol", "zstack", "spacer", "divider", "button"]) {
    assert.ok(types.has(required), `example set must use ${required}`);
  }
  assert.ok(hasIf, "example set must use if conditionals");
});

test("every indexed example has no actionable findings under validate()", () => {
  const now = new Date("2026-12-10T09:30:00Z");
  for (const { file, doc } of entries) {
    const actionable = validate(doc, { now }).findings.filter((finding) => finding.action !== "advisory");
    assert.deepEqual(
      actionable,
      [],
      `${file} has actionable findings:\n${actionable.map((finding) => `${finding.code} at ${finding.path}`).join("\n")}`,
    );
  }
});

test("App/Examples matches the indexed language examples", () => {
  for (const { file, doc } of entries) {
    const appDoc = loadJson(join(root, "App", "Examples", file));
    assert.deepEqual(appDoc, doc, `${file}: App/Examples is stale. Run node scripts/sync-app-examples.mjs.`);
  }
});

test("no example string contains an em or en dash", () => {
  for (const { file, doc, raw } of entries) {
    assert.ok(!raw.includes("—") && !raw.includes("–"), `${file}: raw file contains a dash character`);
    assertNoBadDashes(doc, file);
  }
  assertNoBadDashes(index, "index.json");
});
