// Design checker for the Sill widget language (rules 1 to 9).
//
// Rule 10 (image refs) is intentionally minimal here: it checks that a
// `ref` is a non-empty string and that an `asset` is in KNOWN_ASSETS.
// KNOWN_ASSETS is empty until the bundled asset catalog lands with asset
// packaging, so every `asset` name is currently reported as unknown.
// Store existence for `ref` ids is checked at save time, not here.
//
// Contrast and overflow are lints reported as warnings. The overflow
// estimate is deliberately simple: average advance 0.55 em for regular
// text, 0.6 em for semibold and heavier, 0.62 em for monospaced and serif
// designs, plus tracking per character, wrapped greedily by words at the width
// left by frames, padding, and stack siblings on the reference canvas.

import { buildContext } from "./context.ts";
import { evaluate, extractInterpolations, interpolate, staticCheckDetailed } from "./expr.ts";
import type { Scope } from "./expr.ts";
import { KNOWN_SYMBOL_NAMES } from "./symbols.ts";
import {
  MAX_BLUR, MAX_CHILDREN, MAX_CORNER_RADIUS, MAX_DATA_ITEMS, MAX_DATA_KEYS,
  MAX_DEPTH, MAX_GRADIENT_STOPS, MAX_LIST_ITEMS, MAX_NODES,
  MAX_PADDING, MAX_PALETTE_COLORS, MAX_PATH_COMMANDS, MAX_STRING, MAX_TEXT_SIZE,
  MIN_TEXT_SIZE,
} from "./limits.ts";

export type Issue = { path: string; code: string; message: string };
export type CheckResult = { ok: boolean; errors: Issue[]; warnings: Issue[] };

// Rule 10 placeholder. Fill this with the bundled asset catalog names
// when asset packaging lands. See the comment at the top of this file.
export const KNOWN_ASSETS: string[] = [];

// Symbols the web fallback map knows. Unknown names still warn only,
// because the Swift renderer may find the real SF Symbol.
export const KNOWN_SYMBOLS = KNOWN_SYMBOL_NAMES;

const SIZES = ["small", "medium", "large"] as const;
const CANVAS: { [k: string]: { w: number; h: number } } = {
  small: { w: 170, h: 170 },
  medium: { w: 364, h: 170 },
  large: { w: 364, h: 382 },
};

const COMMON_FIELDS = ["padding", "frame", "offset", "rotation", "opacity", "blur", "cornerRadius", "clip", "background", "overlay", "if"];
const NODE_FIELDS: { [k: string]: string[] } = {
  vstack: ["spacing", "alignment", "children"],
  hstack: ["spacing", "alignment", "children"],
  zstack: ["alignment", "children"],
  foreach: ["items", "child"],
  text: ["value", "font", "color", "tracking", "lineLimit", "align", "uppercase", "minimumScaleFactor", "monospacedDigits"],
  image: ["asset", "ref", "contentMode"],
  symbol: ["name", "color", "fontSize"],
  shape: ["shape", "fill", "stroke", "strokeWidth", "radius"],
  path: ["commands", "fill", "stroke", "strokeWidth"],
  arc: ["center", "radius", "start", "end", "stroke", "strokeWidth", "marker"],
  gradient: ["gradient"],
  spacer: ["minLength"],
  ring: ["progress", "lineWidth", "color", "track"],
  bars: ["values", "color", "highlightIndex", "gap", "radius"],
  divider: ["color"],
  scene: ["sky", "sun", "ridges", "water", "subjects"],
};
const NODE_REQUIRED: { [k: string]: string[] } = {
  vstack: ["children"], hstack: ["children"], zstack: ["children"],
  foreach: ["items", "child"], text: ["value", "font"], image: [],
  symbol: ["name"], shape: ["shape"], path: ["commands"], arc: ["center", "radius"],
  gradient: ["gradient"], spacer: [], ring: ["progress"],
  bars: ["values"], divider: [], scene: [],
};

const FRAME_ALIGNMENTS = ["leading", "center", "trailing", "top", "bottom", "topLeading", "topTrailing", "bottomLeading", "bottomTrailing"];
const FONT_WEIGHTS = ["ultraLight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black"];
const FONT_DESIGNS = ["default", "rounded", "serif", "monospaced"];
const HEX_RE = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/;
const NAME_RE = /^[A-Za-z][A-Za-z0-9_-]*$/;
const ASSET_RE = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;
const SYMBOL_RE = /^[a-z0-9][a-z0-9.]*$/;

function isObj(v: unknown): v is { [k: string]: unknown } {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}
function isNum(v: unknown): v is number {
  return typeof v === "number" && Number.isFinite(v);
}
function joinPath(base: string, key: string): string {
  return base === "" ? key : `${base}.${key}`;
}

type Rgb = { r: number; g: number; b: number; a: number };

function parseHex(s: string): Rgb | null {
  if (!HEX_RE.test(s)) return null;
  return {
    r: parseInt(s.slice(1, 3), 16),
    g: parseInt(s.slice(3, 5), 16),
    b: parseInt(s.slice(5, 7), 16),
    a: s.length === 9 ? parseInt(s.slice(7, 9), 16) / 255 : 1,
  };
}

function luminance(c: { r: number; g: number; b: number }): number {
  const channel = (v: number): number => {
    const s = v / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

function contrastRatio(fg: Rgb, bg: Rgb): number {
  const l1 = luminance(fg);
  const l2 = luminance(bg);
  const [hi, lo] = l1 >= l2 ? [l1, l2] : [l2, l1];
  return (hi + 0.05) / (lo + 0.05);
}

function hueDegrees(c: Rgb): number {
  const r = c.r / 255, g = c.g / 255, b = c.b / 255;
  const max = Math.max(r, g, b), min = Math.min(r, g, b);
  const d = max - min;
  if (d === 0) return 0;
  let h = 0;
  if (max === r) h = ((g - b) / d) % 6;
  else if (max === g) h = (b - r) / d + 2;
  else h = (r - g) / d + 4;
  h *= 60;
  return h < 0 ? h + 360 : h;
}

function hueDiff(a: Rgb, b: Rgb): number {
  const d = Math.abs(hueDegrees(a) - hueDegrees(b));
  return Math.min(d, 360 - d);
}

function blendOver(fg: Rgb, bg: Rgb): Rgb {
  const a = fg.a;
  return {
    r: Math.round(a * fg.r + (1 - a) * bg.r),
    g: Math.round(a * fg.g + (1 - a) * bg.g),
    b: Math.round(a * fg.b + (1 - a) * bg.b),
    a: 1,
  };
}

class Checker {
  design: { [k: string]: unknown };
  errors: Issue[] = [];
  warnings: Issue[] = [];
  nodeCount = 0;
  depthReported = false;
  nodesReported = false;
  paletteLight: { [k: string]: string } = {};
  paletteDark: { [k: string]: string } = {};
  paletteNames: Set<string> = new Set();
  now: Date;
  sampleCtx: ReturnType<typeof buildContext>;
  contrastSeen: Set<string> = new Set();

  constructor(design: { [k: string]: unknown }, now: Date) {
    this.design = design;
    this.now = now;
    this.sampleCtx = buildContext(design, { now });
    if (isObj(design["palette"])) {
      for (const [k, v] of Object.entries(design["palette"])) {
        if (typeof v === "string") this.paletteLight[k] = v;
        this.paletteNames.add(k);
      }
    }
    if (isObj(design["paletteDark"])) {
      for (const [k, v] of Object.entries(design["paletteDark"])) {
        if (typeof v === "string") this.paletteDark[k] = v;
        this.paletteNames.add(k);
      }
    }
  }

  error(path: string, code: string, message: string): void {
    this.errors.push({ path, code, message });
  }
  warn(path: string, code: string, message: string): void {
    if (code === "contrast-low" || code === "symbol-contrast-low" || code === "contrast-gradient") {
      const key = `${code}|${path}|${message}`;
      if (this.contrastSeen.has(key)) return;
      this.contrastSeen.add(key);
    }
    this.warnings.push({ path, code, message });
  }

  resolveColor(value: string, appearance: "light" | "dark" = "light", depth = 0): Rgb | null {
    if (depth > 6) return null;
    const hex = parseHex(value);
    if (hex) return hex;
    const next = appearance === "dark"
      ? (this.paletteDark[value] ?? this.paletteLight[value])
      : (this.paletteLight[value] ?? this.paletteDark[value]);
    if (typeof next !== "string") return null;
    return this.resolveColor(next, appearance, depth + 1);
  }

  knownPaletteList(): string {
    const names = Object.keys(this.paletteLight);
    const list = names.length > 0 ? names : Object.keys(this.paletteDark);
    return list.join(", ");
  }

  // ---------- top level (rule 1) ----------

  checkTop(): void {
    const d = this.design;
    const allowed = ["version", "name", "data", "bindings", "palette", "paletteDark", "layouts"];
    for (const key of Object.keys(d)) {
      if (!allowed.includes(key)) this.error(key, "schema-unknown-field", `Unknown top level field "${key}".`);
    }
    for (const req of ["version", "name", "layouts"]) {
      if (!(req in d)) this.error(req, "schema-missing-field", `Missing required field "${req}".`);
    }
    if ("version" in d && d["version"] !== 1) {
      this.error("version", "schema-bad-value", "version must be 1.");
    }
    if ("name" in d) {
      const name = d["name"];
      if (typeof name !== "string") this.error("name", "schema-wrong-type", "name must be a string.");
      else if (name.length === 0) this.error("name", "schema-bad-value", "name must not be empty.");
    }
    if ("data" in d && d["data"] !== undefined) {
      if (!isObj(d["data"])) this.error("data", "schema-wrong-type", "data must be an object.");
    }
    if ("bindings" in d && d["bindings"] !== undefined) this.checkBindings(d["bindings"]);
    if ("palette" in d && d["palette"] !== undefined) this.checkPalette(d["palette"], "palette");
    if ("paletteDark" in d && d["paletteDark"] !== undefined) this.checkPalette(d["paletteDark"], "paletteDark");
    if ("layouts" in d && d["layouts"] !== undefined) this.checkLayouts(d["layouts"]);
  }

  checkBindings(v: unknown): void {
    if (!isObj(v)) {
      this.error("bindings", "schema-wrong-type", "bindings must be an object.");
      return;
    }
    for (const key of Object.keys(v)) {
      if (key !== "countdown" && key !== "sun") this.error(`bindings.${key}`, "schema-unknown-field", `Unknown bindings field "${key}". Only countdown and sun exist.`);
    }
    if ("countdown" in v && v["countdown"] !== undefined) {
      const c = v["countdown"];
      if (!isObj(c)) {
        this.error("bindings.countdown", "schema-wrong-type", "bindings.countdown must be an object.");
        return;
      }
      for (const key of Object.keys(c)) {
        if (key !== "target") this.error(`bindings.countdown.${key}`, "schema-unknown-field", `Unknown countdown binding field "${key}".`);
      }
      if (!("target" in c)) {
        this.error("bindings.countdown.target", "schema-missing-field", "bindings.countdown.target is required.");
      } else if (typeof c["target"] !== "string") {
        this.error("bindings.countdown.target", "schema-wrong-type", "countdown target must be a string.");
      } else if ((c["target"] as string).length === 0) {
        this.error("bindings.countdown.target", "schema-bad-value", "countdown target must not be empty.");
      }
    }
    if ("sun" in v && v["sun"] !== undefined) {
      const s = v["sun"];
      if (!isObj(s)) {
        this.error("bindings.sun", "schema-wrong-type", "bindings.sun must be an object.");
        return;
      }
      for (const key of Object.keys(s)) {
        if (key !== "lat" && key !== "lon") this.error(`bindings.sun.${key}`, "schema-unknown-field", `Unknown sun binding field "${key}".`);
      }
      const lat = s["lat"];
      const lon = s["lon"];
      if (lat === undefined) this.error("bindings.sun.lat", "schema-missing-field", "bindings.sun.lat is required.");
      else if (!isNum(lat)) this.error("bindings.sun.lat", "schema-wrong-type", "sun lat must be a number.");
      else if (lat < -66 || lat > 66) this.error("bindings.sun.lat", "schema-bad-value", "sun lat must be between -66 and 66.");
      if (lon === undefined) this.error("bindings.sun.lon", "schema-missing-field", "bindings.sun.lon is required.");
      else if (!isNum(lon)) this.error("bindings.sun.lon", "schema-wrong-type", "sun lon must be a number.");
      else if (lon < -180 || lon > 180) this.error("bindings.sun.lon", "schema-bad-value", "sun lon must be between -180 and 180.");
    }
  }

  checkPalette(v: unknown, path: string): void {
    if (!isObj(v)) {
      this.error(path, "schema-wrong-type", `${path} must be an object of colors.`);
      return;
    }
    const keys = Object.keys(v);
    if (keys.length > MAX_PALETTE_COLORS) {
      this.error(path, "limit-palette", `${path} has ${keys.length} colors. The limit is ${MAX_PALETTE_COLORS}.`);
    }
    for (const [k, val] of Object.entries(v)) {
      const p = `${path}.${k}`;
      if (typeof val !== "string") this.error(p, "schema-wrong-type", `Color "${k}" must be a string.`);
      else if (!HEX_RE.test(val) && !NAME_RE.test(val)) this.error(p, "schema-bad-color", `Color "${k}" value "${val}" is not #RRGGBB, #RRGGBBAA, or a palette name.`);
    }
  }

  checkLayouts(v: unknown): void {
    if (!isObj(v)) {
      this.error("layouts", "schema-wrong-type", "layouts must be an object.");
      return;
    }
    const keys = Object.keys(v);
    if (keys.length === 0) this.error("layouts", "schema-bad-value", "layouts needs at least one of small, medium, large.");
    for (const key of keys) {
      if (!(SIZES as readonly string[]).includes(key)) {
        this.error(`layouts.${key}`, "schema-unknown-field", `Unknown layout size "${key}". Known: small, medium, large.`);
      }
    }
    for (const size of SIZES) {
      const node = v[size];
      if (node !== undefined) this.validateNode(node, `layouts.${size}`, 1);
    }
  }

  // ---------- global limits (rule 2) ----------

  checkDataLimits(): void {
    const walk = (v: unknown, path: string): void => {
      if (Array.isArray(v)) {
        if (v.length > MAX_DATA_ITEMS) {
          this.error(path, "limit-data-items", `Data array at ${path} has ${v.length} items. The limit is ${MAX_DATA_ITEMS}.`);
        }
        v.forEach((item, i) => walk(item, `${path}[${i}]`));
        return;
      }
      if (isObj(v)) {
        const keys = Object.keys(v);
        if (keys.length > MAX_DATA_KEYS) {
          this.error(path, "limit-data-keys", `Data object at ${path} has ${keys.length} keys. The limit is ${MAX_DATA_KEYS}.`);
        }
        for (const k of keys) walk(v[k], joinPath(path, k));
      }
    };
    if (isObj(this.design["data"])) walk(this.design["data"], "data");
  }

  checkStringLengths(v: unknown, path: string): void {
    if (typeof v === "string") {
      if (v.length > MAX_STRING) {
        this.error(path === "" ? "$" : path, "limit-string", `String at ${path || "$"} is ${v.length} characters. The limit is ${MAX_STRING}.`);
      }
      return;
    }
    if (Array.isArray(v)) {
      v.forEach((item, i) => this.checkStringLengths(item, `${path}[${i}]`));
      return;
    }
    if (isObj(v)) {
      for (const k of Object.keys(v)) this.checkStringLengths(v[k], joinPath(path, k));
    }
  }

  // ---------- node schema validation (rules 1, 2, 3, 5, 10) ----------

  numField(obj: { [k: string]: unknown }, key: string, path: string, min?: number, max?: number): void {
    const v = obj[key];
    if (v === undefined) return;
    if (!isNum(v)) {
      this.error(`${path}.${key}`, "schema-wrong-type", `"${key}" must be a number.`);
      return;
    }
    if ((min !== undefined && v < min) || (max !== undefined && v > max)) {
      const range = min !== undefined && max !== undefined ? ` between ${min} and ${max}` : min !== undefined ? ` at least ${min}` : ` at most ${max}`;
      this.error(`${path}.${key}`, "schema-bad-value", `"${key}" must be${range}. Got ${v}.`);
    }
  }

  boolField(obj: { [k: string]: unknown }, key: string, path: string): void {
    const v = obj[key];
    if (v !== undefined && typeof v !== "boolean") this.error(`${path}.${key}`, "schema-wrong-type", `"${key}" must be a boolean.`);
  }

  enumField(obj: { [k: string]: unknown }, key: string, path: string, allowed: string[]): void {
    const v = obj[key];
    if (v === undefined) return;
    if (typeof v !== "string") {
      this.error(`${path}.${key}`, "schema-wrong-type", `"${key}" must be a string.`);
      return;
    }
    if (!allowed.includes(v)) {
      this.error(`${path}.${key}`, "schema-bad-value", `"${key}" value "${v}" is not valid. Known: ${allowed.join(", ")}.`);
    }
  }

  checkColorValue(v: unknown, path: string): void {
    if (typeof v !== "string") {
      this.error(path, "schema-wrong-type", "Color must be a string.");
      return;
    }
    if (HEX_RE.test(v)) return;
    if (!NAME_RE.test(v)) {
      this.error(path, "schema-bad-color", `Color "${v}" is not #RRGGBB, #RRGGBBAA, or a palette name.`);
      return;
    }
    if (!this.paletteNames.has(v)) {
      const known = this.knownPaletteList();
      this.error(path, "palette-unknown-color", `Unknown palette color "${v}". ${known ? `Known: ${known}.` : "Add it to palette."}`);
    }
  }

  checkGradient(v: unknown, path: string): void {
    if (!isObj(v)) {
      this.error(path, "schema-wrong-type", "Gradient must be an object.");
      return;
    }
    const kind = v["kind"];
    if (kind === undefined) this.error(`${path}.kind`, "schema-missing-field", "Gradient kind is required.");
    else if (kind !== "linear" && kind !== "radial") {
      this.error(`${path}.kind`, "schema-bad-value", `Gradient kind "${String(kind)}" is not valid. Known: linear, radial.`);
      return;
    }
    const allowed = kind === "radial"
      ? ["kind", "stops", "center", "radius"]
      : ["kind", "stops", "angle"];
    for (const key of Object.keys(v)) {
      if (!allowed.includes(key)) {
        this.error(`${path}.${key}`, "schema-unknown-field", `Unknown gradient field "${key}" for a ${String(kind)} gradient.`);
      }
    }
    const stops = v["stops"];
    if (stops === undefined) {
      this.error(`${path}.stops`, "schema-missing-field", "Gradient stops are required.");
    } else if (!Array.isArray(stops)) {
      this.error(`${path}.stops`, "schema-wrong-type", "Gradient stops must be an array.");
    } else {
      if (stops.length === 0) this.error(`${path}.stops`, "schema-bad-value", "Gradient needs at least one stop.");
      if (stops.length > MAX_GRADIENT_STOPS) {
        this.error(`${path}.stops`, "limit-gradient-stops", `Gradient has ${stops.length} stops. The limit is ${MAX_GRADIENT_STOPS}.`);
      }
      stops.forEach((stop, i) => {
        const sp = `${path}.stops[${i}]`;
        if (!isObj(stop)) {
          this.error(sp, "schema-wrong-type", "Gradient stop must be an object.");
          return;
        }
        for (const key of Object.keys(stop)) {
          if (key !== "color" && key !== "at") this.error(`${sp}.${key}`, "schema-unknown-field", `Unknown gradient stop field "${key}".`);
        }
        if (!("color" in stop)) this.error(`${sp}.color`, "schema-missing-field", "Gradient stop color is required.");
        else this.checkColorValue(stop["color"], `${sp}.color`);
        this.numField(stop, "at", sp, 0, 1);
      });
    }
    if (kind === "linear") this.numField(v, "angle", path);
    if (kind === "radial") {
      const center = v["center"];
      if (center !== undefined) {
        if (!isObj(center)) {
          this.error(`${path}.center`, "schema-wrong-type", "Gradient center must be an object.");
        } else {
          for (const key of Object.keys(center)) {
            if (key !== "x" && key !== "y") this.error(`${path}.center.${key}`, "schema-unknown-field", `Unknown center field "${key}".`);
          }
          if (!("x" in center)) this.error(`${path}.center.x`, "schema-missing-field", "Gradient center x is required.");
          if (!("y" in center)) this.error(`${path}.center.y`, "schema-missing-field", "Gradient center y is required.");
          this.numField(center, "x", `${path}.center`, 0, 1);
          this.numField(center, "y", `${path}.center`, 0, 1);
        }
      }
      this.numField(v, "radius", path, 0, 1);
    }
  }

  checkFill(v: unknown, path: string): void {
    if (typeof v === "string") this.checkColorValue(v, path);
    else if (isObj(v)) this.checkGradient(v, path);
    else this.error(path, "schema-wrong-type", "Fill must be a color string or a gradient object.");
  }

  checkPadding(v: unknown, path: string): void {
    if (isNum(v)) {
      if (v < 0 || v > MAX_PADDING) this.error(path, "schema-bad-value", `padding must be between 0 and ${MAX_PADDING}. Got ${v}.`);
      return;
    }
    if (isObj(v)) {
      for (const key of Object.keys(v)) {
        if (!["top", "leading", "bottom", "trailing", "horizontal", "vertical"].includes(key)) {
          this.error(`${path}.${key}`, "schema-unknown-field", `Unknown padding field "${key}".`);
        } else {
          this.numField(v, key, path, 0, MAX_PADDING);
        }
      }
      return;
    }
    this.error(path, "schema-wrong-type", "padding must be a number or an object.");
  }

  checkFrame(v: unknown, path: string): void {
    if (!isObj(v)) {
      this.error(path, "schema-wrong-type", "frame must be an object.");
      return;
    }
    const allowed = ["width", "height", "minWidth", "maxWidth", "minHeight", "maxHeight", "alignment"];
    for (const key of Object.keys(v)) {
      if (!allowed.includes(key)) this.error(`${path}.${key}`, "schema-unknown-field", `Unknown frame field "${key}".`);
    }
    for (const key of ["width", "height", "minWidth", "minHeight"]) this.numField(v, key, path, 0);
    for (const key of ["maxWidth", "maxHeight"]) {
      const val = v[key];
      if (val === undefined || val === "infinity") continue;
      if (!isNum(val)) this.error(`${path}.${key}`, "schema-wrong-type", `"${key}" must be a number or "infinity".`);
      else if (val < 0) this.error(`${path}.${key}`, "schema-bad-value", `"${key}" must be at least 0.`);
    }
    this.enumField(v, "alignment", path, FRAME_ALIGNMENTS);
  }

  checkOffset(v: unknown, path: string): void {
    if (!isObj(v)) {
      this.error(path, "schema-wrong-type", "offset must be an object.");
      return;
    }
    for (const key of Object.keys(v)) {
      if (key !== "x" && key !== "y") this.error(`${path}.${key}`, "schema-unknown-field", `Unknown offset field "${key}".`);
    }
    this.numField(v, "x", path);
    this.numField(v, "y", path);
  }

  checkExprString(obj: { [k: string]: unknown }, key: string, path: string): void {
    const v = obj[key];
    if (v === undefined) return;
    if (typeof v !== "string") {
      this.error(`${path}.${key}`, "schema-wrong-type", `"${key}" must be an expression string.`);
      return;
    }
    if (v.length === 0) this.error(`${path}.${key}`, "schema-bad-value", `"${key}" must not be empty.`);
  }

  checkTextSize(size: unknown, path: string): void {
    if (!isNum(size)) return;
    if (size < MIN_TEXT_SIZE) {
      this.error(path, "text-too-small", `Text size ${size} is below the ${MIN_TEXT_SIZE}pt minimum.`);
    } else if (size > MAX_TEXT_SIZE) {
      this.error(path, "limit-text-size", `Text size ${size} is above the ${MAX_TEXT_SIZE}pt maximum.`);
    }
  }

  validateNode(node: unknown, path: string, depth: number): void {
    this.nodeCount++;
    if (this.nodeCount > MAX_NODES && !this.nodesReported) {
      this.nodesReported = true;
      this.error("layouts", "limit-nodes", `Design has more than ${MAX_NODES} nodes. The limit is ${MAX_NODES}.`);
    }
    if (depth > MAX_DEPTH && !this.depthReported) {
      this.depthReported = true;
      this.error(path, "limit-depth", `Node depth exceeds ${MAX_DEPTH} at ${path}.`);
    }
    if (!isObj(node)) {
      this.error(path, "schema-wrong-type", "Node must be an object.");
      return;
    }
    const type = node["type"];
    if (type === undefined) {
      this.error(`${path}.type`, "schema-missing-field", "Node type is required.");
      return;
    }
    if (typeof type !== "string" || !(type in NODE_FIELDS)) {
      this.error(`${path}.type`, "schema-bad-value", `Unknown node type "${String(type)}". Known: ${Object.keys(NODE_FIELDS).join(", ")}.`);
      return;
    }
    const allowedFields = new Set(["type", ...COMMON_FIELDS, ...NODE_FIELDS[type]]);
    for (const key of Object.keys(node)) {
      if (!allowedFields.has(key)) this.error(`${path}.${key}`, "schema-unknown-field", `Unknown field "${key}" on a ${type} node.`);
    }
    for (const req of NODE_REQUIRED[type]) {
      if (!(req in node)) this.error(`${path}.${req}`, "schema-missing-field", `A ${type} node requires "${req}".`);
    }

    // Common modifiers.
    if (node["padding"] !== undefined) this.checkPadding(node["padding"], `${path}.padding`);
    if (node["frame"] !== undefined) this.checkFrame(node["frame"], `${path}.frame`);
    if (node["offset"] !== undefined) this.checkOffset(node["offset"], `${path}.offset`);
    this.numField(node, "rotation", path);
    this.numField(node, "opacity", path, 0, 1);
    this.numField(node, "blur", path, 0, MAX_BLUR);
    this.numField(node, "cornerRadius", path, 0, MAX_CORNER_RADIUS);
    this.boolField(node, "clip", path);
    if (node["background"] !== undefined) this.checkFill(node["background"], `${path}.background`);
    this.checkExprString(node, "if", path);

    switch (type) {
      case "vstack": case "hstack": case "zstack": {
        this.numField(node, "spacing", path, 0);
        if (type === "vstack") this.enumField(node, "alignment", path, ["leading", "center", "trailing"]);
        else if (type === "hstack") this.enumField(node, "alignment", path, ["top", "center", "bottom"]);
        else this.enumField(node, "alignment", path, FRAME_ALIGNMENTS);
        const children = node["children"];
        if (children !== undefined) {
          if (!Array.isArray(children)) {
            this.error(`${path}.children`, "schema-wrong-type", "children must be an array.");
          } else {
            if (children.length === 0) this.error(`${path}.children`, "schema-bad-value", "A stack needs at least one child.");
            if (children.length > MAX_CHILDREN) {
              this.error(`${path}.children`, "limit-children", `Stack has ${children.length} children. The limit is ${MAX_CHILDREN}.`);
            }
            children.forEach((c, i) => this.validateNode(c, `${path}.children[${i}]`, depth + 1));
            if (type === "vstack") {
              children.forEach((c, i) => {
                if (!isObj(c) || c["type"] !== "foreach" || !isObj(c["child"])) return;
                let hasText = false;
                let hasShape = false;
                let hasNestedForeach = false;
                const walk = (n: unknown): void => {
                  if (Array.isArray(n)) {
                    n.forEach(walk);
                    return;
                  }
                  if (!isObj(n)) return;
                  if (n["type"] === "text") hasText = true;
                  if (n["type"] === "foreach") hasNestedForeach = true;
                  if (n["type"] === "shape" || n["type"] === "path" || n["type"] === "arc" || n["type"] === "ring" || n["type"] === "bars") hasShape = true;
                  Object.values(n).forEach(walk);
                };
                walk(c["child"]);
                if (hasShape && !hasText && !hasNestedForeach) {
                  this.warn(
                    `${path}.children[${i}]`,
                    "foreach-axis",
                    "Decorative foreach sits directly in a vstack, so each item renders on its own row and the column overflows the tile. Put a horizontal row of ticks or dots inside an hstack instead.",
                  );
                }
              });
            }
          }
        }
        break;
      }
      case "foreach": {
        this.checkExprString(node, "items", path);
        if (node["child"] !== undefined) this.validateNode(node["child"], `${path}.child`, depth + 1);
        break;
      }
      case "text": {
        const value = node["value"];
        if (value !== undefined && typeof value !== "string") this.error(`${path}.value`, "schema-wrong-type", "text value must be a string.");
        const font = node["font"];
        if (font !== undefined) {
          if (!isObj(font)) {
            this.error(`${path}.font`, "schema-wrong-type", "font must be an object.");
          } else {
            for (const key of Object.keys(font)) {
              if (key !== "size" && key !== "weight" && key !== "design") {
                this.error(`${path}.font.${key}`, "schema-unknown-field", `Unknown font field "${key}".`);
              }
            }
            if (!("size" in font)) this.error(`${path}.font.size`, "schema-missing-field", "font.size is required.");
            else if (!isNum(font["size"])) this.error(`${path}.font.size`, "schema-wrong-type", "font.size must be a number.");
            else this.checkTextSize(font["size"], `${path}.font.size`);
            this.enumField(font, "weight", path + ".font", FONT_WEIGHTS);
            this.enumField(font, "design", path + ".font", FONT_DESIGNS);
          }
        }
        if (node["color"] !== undefined) this.checkColorValue(node["color"], `${path}.color`);
        this.numField(node, "tracking", path, -0.1, 0.5);
        const ll = node["lineLimit"];
        if (ll !== undefined) {
          if (!isNum(ll) || !Number.isInteger(ll)) this.error(`${path}.lineLimit`, "schema-wrong-type", "lineLimit must be an integer.");
          else if (ll < 1) this.error(`${path}.lineLimit`, "schema-bad-value", "lineLimit must be at least 1.");
        }
        this.enumField(node, "align", path, ["leading", "center", "trailing"]);
        this.boolField(node, "uppercase", path);
        this.numField(node, "minimumScaleFactor", path, 0, 1);
        this.boolField(node, "monospacedDigits", path);
        break;
      }
      case "image": {
        const hasAsset = node["asset"] !== undefined;
        const hasRef = node["ref"] !== undefined;
        if (hasAsset === hasRef) {
          this.error(path, "image-source", "An image needs exactly one of asset and ref.");
        }
        for (const key of ["asset", "ref"] as const) {
          const v = node[key];
          if (v === undefined) continue;
          if (typeof v !== "string") this.error(`${path}.${key}`, "schema-wrong-type", `image ${key} must be a string.`);
          else if (!ASSET_RE.test(v)) this.error(`${path}.${key}`, "schema-bad-value", `image ${key} "${v}" has invalid characters.`);
          else if (key === "asset" && !KNOWN_ASSETS.includes(v)) {
            this.error(`${path}.asset`, "unknown-asset", `Unknown asset "${v}". The bundled asset list is not loaded yet (KNOWN_ASSETS is empty).`);
          }
        }
        this.enumField(node, "contentMode", path, ["fit", "fill"]);
        break;
      }
      case "symbol": {
        const name = node["name"];
        if (name !== undefined) {
          if (typeof name !== "string") this.error(`${path}.name`, "schema-wrong-type", "symbol name must be a string.");
          else if (!SYMBOL_RE.test(name)) this.error(`${path}.name`, "schema-bad-value", `Symbol name "${name}" must match lowercase letters, digits, and dots.`);
          else if (!KNOWN_SYMBOLS.includes(name)) {
            this.warn(`${path}.name`, "symbol-unknown", `Symbol "${name}" is not in the known fallback map. The Swift renderer may still find it.`);
          }
        }
        if (node["color"] !== undefined) this.checkColorValue(node["color"], `${path}.color`);
        const fs = node["fontSize"];
        if (fs !== undefined) {
          if (!isNum(fs)) this.error(`${path}.fontSize`, "schema-wrong-type", "fontSize must be a number.");
          else this.checkTextSize(fs, `${path}.fontSize`);
        }
        break;
      }
      case "shape": {
        this.enumField(node, "shape", path, ["rect", "roundedRect", "capsule", "circle"]);
        if (node["fill"] !== undefined) this.checkFill(node["fill"], `${path}.fill`);
        if (node["stroke"] !== undefined) this.checkFill(node["stroke"], `${path}.stroke`);
        this.numField(node, "strokeWidth", path, 0);
        this.numField(node, "radius", path, 0, MAX_CORNER_RADIUS);
        if (node["fill"] === undefined && node["stroke"] === undefined) {
          this.warn(path, "shape-empty", "Shape has neither fill nor stroke, so it draws nothing.");
        }
        break;
      }
      case "path": {
        const commands = node["commands"];
        if (commands !== undefined) {
          if (!Array.isArray(commands)) {
            this.error(`${path}.commands`, "schema-wrong-type", "commands must be an array.");
          } else {
            if (commands.length === 0) this.error(`${path}.commands`, "schema-bad-value", "A path needs at least one command.");
            if (commands.length > MAX_PATH_COMMANDS) {
              this.error(`${path}.commands`, "limit-path-commands", `Path has ${commands.length} commands. The limit is ${MAX_PATH_COMMANDS}.`);
            }
            commands.forEach((cmd, i) => this.checkPathCommand(cmd, `${path}.commands[${i}]`));
          }
        }
        if (node["fill"] !== undefined) this.checkFill(node["fill"], `${path}.fill`);
        if (node["stroke"] !== undefined) this.checkFill(node["stroke"], `${path}.stroke`);
        this.numField(node, "strokeWidth", path, 0);
        if (node["stroke"] !== undefined) {
          const sw = node["strokeWidth"];
          if (sw === undefined || (isNum(sw) && sw < 2.5)) {
            this.warn(path, "path-hairline", "Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.");
          }
        }
        if (node["fill"] !== undefined && Array.isArray(commands)) {
          const lines = commands.filter((c) => isObj(c) && "line" in c).length;
          const curves = commands.filter((c) => isObj(c) && ("quad" in c || "curve" in c)).length;
          // Wide short frames are bands, where straight peaks alias into sawteeth. A tall or
          // narrow frame is a silhouette (tree, skyline), where straight segments are deliberate.
          let bandLike = true;
          const frame = node["frame"];
          if (isObj(frame)) {
            const w = frame["maxWidth"] ?? frame["width"];
            const h = frame["height"];
            if (isNum(w) && isNum(h) && w < 4 * h) bandLike = false;
          }
          if (bandLike && lines >= 6 && curves === 0) {
            this.warn(path, "path-jagged", "Filled path built from straight line peaks reads as jagged sawteeth. Use quad or curve segments for ridges and waves.");
          }
        }
        break;
      }
      case "arc": {
        this.checkArc(node, path);
        break;
      }
      case "gradient": {
        if (node["gradient"] !== undefined) this.checkGradient(node["gradient"], `${path}.gradient`);
        break;
      }
      case "spacer": {
        this.numField(node, "minLength", path, 0);
        break;
      }
      case "ring": {
        this.checkExprString(node, "progress", path);
        this.numField(node, "lineWidth", path, 0);
        if (node["color"] !== undefined) this.checkColorValue(node["color"], `${path}.color`);
        if (node["track"] !== undefined) this.checkColorValue(node["track"], `${path}.track`);
        break;
      }
      case "bars": {
        this.checkExprString(node, "values", path);
        if (node["color"] !== undefined) this.checkColorValue(node["color"], `${path}.color`);
        const hi = node["highlightIndex"];
        if (hi !== undefined) {
          if (isNum(hi)) {
            if (hi < 0) this.error(`${path}.highlightIndex`, "schema-bad-value", "highlightIndex must be at least 0.");
          } else if (typeof hi === "string") {
            if (hi.length === 0) this.error(`${path}.highlightIndex`, "schema-bad-value", "highlightIndex must not be empty.");
          } else {
            this.error(`${path}.highlightIndex`, "schema-wrong-type", "highlightIndex must be a number or an expression string.");
          }
        }
        this.numField(node, "gap", path, 0);
        this.numField(node, "radius", path, 0, MAX_CORNER_RADIUS);
        break;
      }
      case "divider": {
        if (node["color"] !== undefined) this.checkColorValue(node["color"], `${path}.color`);
        break;
      }
      case "scene": {
        this.checkScene(node, path);
        break;
      }
    }

    if (node["overlay"] !== undefined) {
      this.validateNode(node["overlay"], `${path}.overlay`, depth + 1);
    }
  }

  checkArc(node: { [k: string]: unknown }, path: string): void {
    const center = node["center"];
    if (center !== undefined) {
      if (!isObj(center)) {
        this.error(`${path}.center`, "schema-wrong-type", "center must be an object with x and y.");
      } else {
        for (const key of Object.keys(center)) {
          if (key !== "x" && key !== "y") this.error(`${path}.center.${key}`, "schema-unknown-field", `Unknown center field "${key}".`);
        }
        for (const axis of ["x", "y"] as const) {
          const v = center[axis];
          if (!isNum(v)) this.error(`${path}.center.${axis}`, "schema-missing-field", `center.${axis} is required and must be a number.`);
          else if (v < -2 || v > 3) this.error(`${path}.center.${axis}`, "schema-bad-value", `center.${axis} must be between -2 and 3 (frame fractions; values outside 0 to 1 crop the arc at the frame edge).`);
        }
      }
    }
    this.numField(node, "radius", path, 0.05, 4);
    for (const key of ["start", "end"] as const) {
      const v = node[key];
      if (v !== undefined && (!isNum(v) || v < -360 || v > 720)) {
        this.error(`${path}.${key}`, "schema-bad-value", `${key} must be a number of degrees between -360 and 720 (0 is east, angles increase clockwise).`);
      }
    }
    const start = isNum(node["start"]) ? (node["start"] as number) : 180;
    const end = isNum(node["end"]) ? (node["end"] as number) : 360;
    const sweep = end - start;
    if (sweep <= 0 || sweep > 360) {
      this.error(path, "arc-sweep", `Arc sweep from start ${start} to end ${end} must be positive and at most 360 degrees.`);
    }
    if (node["stroke"] !== undefined) this.checkFill(node["stroke"], `${path}.stroke`);
    this.numField(node, "strokeWidth", path, 0);
    if (node["stroke"] !== undefined) {
      const sw = node["strokeWidth"];
      if (sw === undefined || (isNum(sw) && sw < 2.5)) {
        this.warn(path, "arc-hairline", "Arc stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.");
      }
    }
    const marker = node["marker"];
    if (marker !== undefined) {
      if (!isObj(marker)) {
        this.error(`${path}.marker`, "schema-wrong-type", "marker must be an object with at least at.");
      } else {
        for (const key of Object.keys(marker)) {
          if (!["at", "size", "fill", "halo", "haloColor", "rays", "lift"].includes(key)) {
            this.error(`${path}.marker.${key}`, "schema-unknown-field", `Unknown marker field "${key}".`);
          }
        }
        if (marker["rays"] !== undefined && typeof marker["rays"] !== "boolean") {
          this.error(`${path}.marker.rays`, "schema-wrong-type", "marker.rays must be a boolean.");
        }
        this.numField(marker, "lift", `${path}.marker`, 0, 0.5);
        const at = marker["at"];
        if (isNum(at)) {
          if (at < 0 || at > 1) this.error(`${path}.marker.at`, "schema-bad-value", "marker.at as a number must be the fraction along the arc, from 0 to 1.");
        } else if (typeof at === "string") {
          if (at.length === 0) this.error(`${path}.marker.at`, "schema-bad-value", "marker.at must not be empty.");
        } else {
          this.error(`${path}.marker.at`, "schema-missing-field", "marker.at is required: a fraction 0 to 1 or an expression such as sun.progress.");
        }
        this.numField(marker, "size", `${path}.marker`, 0.01, 0.6);
        this.numField(marker, "halo", `${path}.marker`, 0.01, 1.5);
        if (marker["fill"] !== undefined) this.checkColorValue(marker["fill"], `${path}.marker.fill`);
        if (marker["haloColor"] !== undefined) this.checkColorValue(marker["haloColor"], `${path}.marker.haloColor`);
      }
    }
    if (node["stroke"] === undefined && marker === undefined) {
      this.warn(path, "arc-empty", "Arc has neither stroke nor marker, so it draws nothing.");
    }
  }

  checkPathCommand(cmd: unknown, path: string): void {
    if (!isObj(cmd)) {
      this.error(path, "schema-wrong-type", "Path command must be an object.");
      return;
    }
    const keys = Object.keys(cmd);
    if (keys.length !== 1) {
      this.error(path, "schema-bad-value", "Path command must have exactly one key.");
      return;
    }
    const key = keys[0];
    const lengths: { [k: string]: number } = { move: 2, line: 2, quad: 4, curve: 6 };
    if (key === "close") {
      if (cmd["close"] !== true) this.error(`${path}.close`, "schema-bad-value", "close must be true.");
      return;
    }
    if (!(key in lengths)) {
      this.error(`${path}.${key}`, "schema-unknown-field", `Unknown path command "${key}". Known: move, line, quad, curve, close.`);
      return;
    }
    const arr = cmd[key];
    if (!Array.isArray(arr) || arr.length !== lengths[key] || !arr.every((v) => isNum(v))) {
      this.error(`${path}.${key}`, "schema-wrong-type", `"${key}" needs ${lengths[key]} numbers.`);
      return;
    }
    arr.forEach((v, i) => {
      if (isNum(v) && (v < 0 || v > 1)) this.error(`${path}.${key}[${i}]`, "schema-bad-value", "Path coordinates must be between 0 and 1.");
    });
  }

  // ---------- expressions (rules 2, 4, 8, 9) ----------

  hasCountdown(): boolean {
    const b = this.design["bindings"];
    if (!isObj(b) || !isObj(b["countdown"])) return false;
    const t = b["countdown"]["target"];
    return typeof t === "string" && t.length > 0;
  }

  hasSun(): boolean {
    const b = this.design["bindings"];
    if (!isObj(b) || !isObj(b["sun"])) return false;
    return isNum(b["sun"]["lat"]) && isNum(b["sun"]["lon"]);
  }

  checkExpr(src: string, path: string, scope: Scope): void {
    for (const issue of staticCheckDetailed(src, scope)) {
      this.error(path, issue.code, issue.message);
    }
  }

  itemFieldsFor(itemsSrc: string, scope: Scope): { fields: string[] | null; nonArray: boolean; count: number; sampleItem: unknown } {
    let value: unknown = null;
    try {
      const before = this.sampleCtx;
      const ctx = scope.inForeach
        ? { ...before, item: scope.itemValue, index: 0 }
        : before;
      value = evaluate(itemsSrc.trim(), ctx);
    } catch {
      return { fields: null, nonArray: false, count: 0, sampleItem: undefined };
    }
    if (value === null || value === undefined) return { fields: null, nonArray: false, count: 0, sampleItem: undefined };
    if (!Array.isArray(value)) return { fields: null, nonArray: true, count: 0, sampleItem: undefined };
    if (value.length === 0) return { fields: null, nonArray: false, count: 0, sampleItem: undefined };
    const keys = new Set<string>();
    let allObjects = true;
    for (const item of value as unknown[]) {
      if (isObj(item)) for (const k of Object.keys(item)) keys.add(k);
      else allObjects = false;
    }
    return { fields: allObjects ? [...keys].sort() : [], nonArray: false, count: (value as unknown[]).length, sampleItem: (value as unknown[])[0] };
  }

  walkExpressions(node: unknown, path: string, scope: Scope): void {
    if (!isObj(node)) return;
    if (typeof node["if"] === "string") this.checkExpr(node["if"], `${path}.if`, scope);
    const type = node["type"];
    let childScope = scope;
    if (type === "text" && typeof node["value"] === "string") {
      for (const part of extractInterpolations(node["value"])) {
        if (part.unclosed) {
          this.error(`${path}.value`, "expr-syntax", "Unclosed {{ interpolation in text value.");
          break;
        }
        const inner = part.expr.trim();
        if (inner.length === 0) {
          this.error(`${path}.value`, "expr-syntax", "Empty {{ }} interpolation in text value.");
          continue;
        }
        this.checkExpr(inner, `${path}.value`, scope);
      }
    }
    if (type === "ring" && typeof node["progress"] === "string") {
      this.checkExpr(node["progress"], `${path}.progress`, scope);
    }
    if (type === "arc" && isObj(node["marker"]) && typeof node["marker"]["at"] === "string") {
      this.checkExpr(node["marker"]["at"], `${path}.marker.at`, scope);
    }
    if (type === "bars") {
      if (typeof node["values"] === "string") this.checkExpr(node["values"], `${path}.values`, scope);
      if (typeof node["highlightIndex"] === "string") this.checkExpr(node["highlightIndex"], `${path}.highlightIndex`, scope);
    }
    if (type === "foreach" && typeof node["items"] === "string") {
      this.checkExpr(node["items"], `${path}.items`, scope);
      const info = this.itemFieldsFor(node["items"], scope);
      if (info.nonArray) {
        this.error(`${path}.items`, "foreach-non-array", `foreach items "${node["items"]}" is not an array.`);
      }
      if (info.count > MAX_LIST_ITEMS) {
        this.error(`${path}.items`, "limit-list-items", `foreach would render ${info.count} items. The limit is ${MAX_LIST_ITEMS}.`);
      }
      childScope = { ...scope, inForeach: true, itemFields: info.fields, itemValue: info.sampleItem };
      if (node["child"] !== undefined) this.walkExpressions(node["child"], `${path}.child`, childScope);
    }
    if (Array.isArray(node["children"])) {
      node["children"].forEach((c, i) => this.walkExpressions(c, `${path}.children[${i}]`, scope));
    }
    if (node["overlay"] !== undefined) this.walkExpressions(node["overlay"], `${path}.overlay`, scope);
  }

  // ---------- contrast (rule 6) ----------

  bgColors(fill: unknown, appearance: "light" | "dark"): Rgb[] {
    if (typeof fill === "string") {
      const c = this.resolveColor(fill, appearance);
      return c ? [c] : [];
    }
    if (isObj(fill) && Array.isArray(fill["stops"])) {
      const out: Rgb[] = [];
      for (const s of fill["stops"]) {
        if (isObj(s) && typeof s["color"] === "string") {
          const c = this.resolveColor(s["color"], appearance);
          if (c) out.push(c);
        }
      }
      return out;
    }
    return [];
  }

  bgColor(fill: unknown, appearance: "light" | "dark" = "light"): Rgb | null {
    const all = this.bgColors(fill, appearance);
    return all.length > 0 ? all[0] : null;
  }

  worstBg(fill: unknown, appearance: "light" | "dark", fg: Rgb): Rgb {
    const stops = this.bgColors(fill, appearance);
    const norm = stops.map((c) => (c.a < 1 ? blendOver(c, { r: 255, g: 255, b: 255, a: 1 }) : c));
    if (norm.length === 0) return { r: 255, g: 255, b: 255, a: 1 };
    let worst = norm[0];
    let worstRatio = contrastRatio(fg.a < 1 ? blendOver(fg, worst) : fg, worst);
    for (const c of norm.slice(1)) {
      const ratio = contrastRatio(fg.a < 1 ? blendOver(fg, c) : fg, c);
      if (ratio < worstRatio) { worst = c; worstRatio = ratio; }
    }
    return worst;
  }

  checkGradientStopsDiffer(fill: unknown, path: string): void {
    if (!isObj(fill) || !Array.isArray(fill["stops"]) || fill["stops"].length < 2) return;
    const stops = fill["stops"] as unknown[];
    const first = stops[0];
    const last = stops[stops.length - 1];
    if (!isObj(first) || !isObj(last)) return;
    if (typeof first["color"] !== "string" || typeof last["color"] !== "string") return;
    const a = this.resolveColor(first["color"]);
    const b = this.resolveColor(last["color"]);
    if (!a || !b) return;
    const ratio = contrastRatio(blendOver(a, { r: 255, g: 255, b: 255, a: 1 }), blendOver(b, { r: 255, g: 255, b: 255, a: 1 }));
    if (ratio > 3) {
      this.warn(path, "contrast-gradient", "Gradient background stops differ widely. Contrast was checked against the first stop only.");
    }
  }

  walkContrast(node: unknown, path: string, inheritedBg: unknown, appearance: "light" | "dark" = "light"): void {
    if (!isObj(node)) return;
    const effBg: unknown = node["background"] !== undefined ? node["background"] : inheritedBg;
    if (node["background"] !== undefined) this.checkGradientStopsDiffer(node["background"], `${path}.background`);
    if (node["type"] === "text") {
      const font = node["font"];
      const size = isObj(font) && isNum(font["size"]) ? (font["size"] as number) : null;
      if (size !== null) {
        const fgRaw = typeof node["color"] === "string" ? (node["color"] as string) : "#000000";
        const fg = this.resolveColor(fgRaw, appearance);
        if (fg) {
          const bg = this.worstBg(effBg, appearance, fg);
          const blended = fg.a < 1 ? blendOver(fg, bg) : fg;
          const ratio = contrastRatio(blended, bg);
          const threshold = size >= 18 ? 3 : 4.5;
          if (ratio < threshold) {
            this.warn(path, "contrast-low", `Text contrast ${ratio.toFixed(2)}:1 is below ${threshold}:1 for ${size}pt text.`);
          }
        }
      }
    }
    if (node["type"] === "symbol") {
      const fgRaw = typeof node["color"] === "string" ? (node["color"] as string) : "#000000";
      const fg = this.resolveColor(fgRaw, appearance);
      if (fg) {
        const bg = this.worstBg(effBg, appearance, fg);
        const blended = fg.a < 1 ? blendOver(fg, bg) : fg;
        const ratio = contrastRatio(blended, bg);
        // Complementary intentional pairs (sun on sky) are exempt: hue gate.
        if (ratio < 3 && hueDiff(blended, bg) <= 120) {
          this.warn(path, "symbol-contrast-low", `Symbol contrast ${ratio.toFixed(2)}:1 is below 3:1 against its background.`);
        }
      }
    }
    if (Array.isArray(node["children"])) {
      if (node["type"] === "zstack") {
        // In a zstack, a sibling renders over earlier ones, so a shape fill
        // (the today-circle idiom: accent circle, onAccent numeral) is the
        // effective background for the next sibling whose `if` matches the
        // shape's (or either side has none). Siblings in between whose `if`
        // differs are mutually exclusive variants: they keep the inherited
        // background and do not consume the pending fill, so a matching
        // variant listed after them still inherits it.
        let pendingBg: unknown = effBg;
        let pendingIf: unknown = undefined;
        let hasPending = false;
        node["children"].forEach((c, i) => {
          let useBg: unknown = effBg;
          if (hasPending) {
            const childIf = isObj(c) ? c["if"] : undefined;
            if (pendingIf === undefined || childIf === undefined || childIf === pendingIf) {
              useBg = pendingBg;
              hasPending = false;
            }
          }
          this.walkContrast(c, `${path}.children[${i}]`, useBg, appearance);
          if (isObj(c)) {
            const cand = c["fill"] !== undefined ? c["fill"] : c["background"];
            if (cand !== undefined && this.bgColor(cand, appearance) !== null) {
              pendingBg = cand;
              pendingIf = c["if"];
              hasPending = true;
            }
          }
        });
      } else {
        node["children"].forEach((c, i) => this.walkContrast(c, `${path}.children[${i}]`, effBg, appearance));
      }
    }
    if (node["child"] !== undefined) this.walkContrast(node["child"], `${path}.child`, effBg, appearance);
    if (node["overlay"] !== undefined) this.walkContrast(node["overlay"], `${path}.overlay`, effBg, appearance);
  }

  // ---------- overflow (rule 7, estimate only) ----------

  paddingInsets(node: { [k: string]: unknown }): { l: number; r: number; t: number; b: number } {
    const p = node["padding"];
    if (isNum(p)) return { l: p, r: p, t: p, b: p };
    if (isObj(p)) {
      const num = (v: unknown): number => (isNum(v) ? v : 0);
      const horiz = num(p["horizontal"]);
      const vert = num(p["vertical"]);
      return {
        l: isNum(p["leading"]) ? p["leading"] : horiz,
        r: isNum(p["trailing"]) ? p["trailing"] : horiz,
        t: isNum(p["top"]) ? p["top"] : vert,
        b: isNum(p["bottom"]) ? p["bottom"] : vert,
      };
    }
    return { l: 0, r: 0, t: 0, b: 0 };
  }

  innerWidth(node: { [k: string]: unknown }, availW: number): number {
    let w = availW;
    const frame = node["frame"];
    if (isObj(frame)) {
      if (isNum(frame["width"])) w = frame["width"];
      if (isNum(frame["maxWidth"])) w = Math.min(w, frame["maxWidth"]);
      if (isNum(frame["minWidth"])) w = Math.max(w, frame["minWidth"]);
    }
    const ins = this.paddingInsets(node);
    return Math.max(0, w - ins.l - ins.r);
  }

  fixedWidth(node: unknown): number | null {
    if (!isObj(node)) return null;
    const frame = node["frame"];
    if (isObj(frame) && isNum(frame["width"])) {
      const ins = this.paddingInsets(node);
      return frame["width"] + ins.l + ins.r;
    }
    if (node["type"] === "symbol" && isNum(node["fontSize"])) return node["fontSize"] as number;
    if (node["type"] === "spacer") return isNum(node["minLength"]) ? (node["minLength"] as number) : 0;
    return null;
  }

  wrapLines(text: string, size: number, factor: number, tracking: number, availW: number): number {
    if (text.length === 0) return 1;
    const charW = size * factor + tracking * size;
    if (availW <= 0) return Number.POSITIVE_INFINITY;
    let lines = 0;
    for (const segment of text.split("\n")) {
      const words = segment.split(/\s+/).filter((w) => w.length > 0);
      if (words.length === 0) { lines += 1; continue; }
      let current = 0;
      let segLines = 1;
      for (const word of words) {
        const wordW = [...word].length * charW;
        const spaceW = charW;
        if (wordW > availW) {
          if (current > 0) { segLines++; current = 0; }
          const extra = Math.ceil(wordW / availW) - 1;
          segLines += extra;
          current = wordW - extra * availW;
        } else if (current === 0) {
          current = wordW;
        } else if (current + spaceW + wordW <= availW) {
          current += spaceW + wordW;
        } else {
          segLines++;
          current = wordW;
        }
      }
      lines += segLines;
    }
    return lines;
  }

  textMetrics(node: { [k: string]: unknown }): { text: string; size: number; factor: number; tracking: number } | undefined {
    const font = node["font"];
    if (!isObj(font) || !isNum(font["size"])) return;
    const size = font["size"] as number;
    if (typeof node["value"] !== "string") return;
    let text = "";
    try {
      text = interpolate(node["value"], this.sampleCtx);
    } catch {
      return;
    }
    if (node["uppercase"] === true) text = text.toUpperCase();
    const weight = typeof font["weight"] === "string" ? (font["weight"] as string) : "regular";
    let factor = 0.55;
    if (font["design"] === "monospaced" || font["design"] === "serif") factor = 0.62;
    else if (["semibold", "bold", "heavy", "black"].includes(weight)) factor = 0.6;
    const tracking = isNum(node["tracking"]) ? (node["tracking"] as number) : 0;
    return { text, size, factor, tracking };
  }

  checkTextOverflow(node: { [k: string]: unknown }, path: string, availW: number, canvasH: number): void {
    const metrics = this.textMetrics(node);
    if (metrics === undefined) return;
    const { text, size, factor, tracking } = metrics;
    const lines = this.wrapLines(text, size, factor, tracking, availW);
    const lineLimit = isNum(node["lineLimit"]) ? (node["lineLimit"] as number) : null;
    const scaleFactor = isNum(node["minimumScaleFactor"]) ? (node["minimumScaleFactor"] as number) : null;
    if (lineLimit !== null) {
      if (lines > lineLimit) {
        if (scaleFactor !== null && availW > 0) {
          const charW = size * factor + tracking * size;
          const totalW = [...text.replace(/\n/g, " ")].length * charW;
          const neededScale = (lineLimit * availW) / totalW;
          if (neededScale >= scaleFactor) return;
        }
        this.warn(path, "text-overflow", `Estimated text needs ${lines} lines but lineLimit is ${lineLimit} at ${availW.toFixed(0)}pt wide.`);
      }
      return;
    }
    const estHeight = lines * size * 1.25;
    if (estHeight > canvasH) {
      this.warn(path, "text-overflow", `Estimated text height ${estHeight.toFixed(0)}pt exceeds the ${canvasH}pt canvas height.`);
    }
  }

  walkOverflow(node: unknown, path: string, availW: number, canvasH: number): void {
    if (!isObj(node)) return;
    const type = node["type"];
    const inner = this.innerWidth(node, availW);
    if (type === "text") this.checkTextOverflow(node, path, inner, canvasH);
    if ((type === "vstack" || type === "zstack") && Array.isArray(node["children"])) {
      node["children"].forEach((c, i) => this.walkOverflow(c, `${path}.children[${i}]`, inner, canvasH));
    } else if (type === "hstack" && Array.isArray(node["children"])) {
      const children = node["children"] as unknown[];
      const spacing = isNum(node["spacing"]) ? (node["spacing"] as number) : 0;
      const fixedWidths = children.map((child) => this.fixedWidth(child));
      const fixed = fixedWidths.reduce<number>((sum, width) => sum + (width ?? 0), 0);
      const flexible = fixedWidths.filter((width) => width === null).length;
      const spacingTotal = spacing * Math.max(0, children.length - 1);
      const available = Math.max(0, inner - fixed - spacingTotal);
      const flexW = flexible > 0 ? available / flexible : inner;
      // Unframed one-line labels can take their intrinsic widths when the
      // row has space for all of them. Preserve the general estimate otherwise.
      const labelWidths = children.map((child, i) => {
        if (fixedWidths[i] !== null) return 0;
        if (!isObj(child) || child["type"] !== "text" || child["lineLimit"] !== 1 || child["frame"] !== undefined) return null;
        const metrics = this.textMetrics(child);
        if (!metrics || metrics.text.includes("\n")) return null;
        const { text, size, factor, tracking } = metrics;
        const insets = this.paddingInsets(child);
        return [...text].length * size * (factor + tracking) + insets.l + insets.r;
      });
      const totalLabels = labelWidths.reduce<number>((sum, width) => sum + (width ?? 0), 0);
      const labelsFit = !labelWidths.includes(null) && totalLabels <= available;
      children.forEach((child, i) => {
        const width = labelsFit ? available - totalLabels + (labelWidths[i] ?? 0) : flexW;
        this.walkOverflow(child, `${path}.children[${i}]`, fixedWidths[i] ?? width, canvasH);
      });
    } else if (type === "foreach") {
      if (node["child"] !== undefined) this.walkOverflow(node["child"], `${path}.child`, inner, canvasH);
    }
    if (node["overlay"] !== undefined) this.walkOverflow(node["overlay"], `${path}.overlay`, inner, canvasH);
  }

  // A scene built only from three or more full-width filled bands with no
  // gradient sky reads as stacked stripes: no plane overlaps another and
  // nothing anchors the eye. Gradient skies and fewer bands exempt it;
  // grammar v2 scenes need a gradient, a focal occluder, or both.
  checkSceneStripes(root: unknown, path: string): void {
    let bands = 0;
    let firstBand = "";
    let hasGradient = false;
    const walk = (node: unknown, p: string): void => {
      if (!isObj(node)) return;
      if (node["type"] === "gradient") hasGradient = true;
      // Gradient skies also arrive as fills/backgrounds on shapes and paths
      // (for example a rect with a linear stops fill), not only as
      // standalone gradient nodes.
      for (const cand of [node["fill"], node["background"]]) {
        if (isObj(cand) && Array.isArray(cand["stops"]) && cand["stops"].length > 0) hasGradient = true;
        if (isObj(cand) && (cand["kind"] === "linear" || cand["kind"] === "radial")) hasGradient = true;
      }
      if (node["type"] === "path" && node["fill"] !== undefined && isObj(node["frame"])) {
        const frame = node["frame"];
        const h = frame["height"];
        const w = frame["maxWidth"] ?? frame["width"];
        const wide = w === "infinity" || (isNum(w) && w >= 240);
        if (wide && isNum(h) && h <= 120) {
          bands++;
          if (firstBand === "") firstBand = p;
        }
      }
      for (const [k, v] of Object.entries(node)) {
        if (Array.isArray(v)) v.forEach((c, i) => walk(c, `${p}.${k}[${i}]`));
        else if (isObj(v)) walk(v, `${p}.${k}`);
      }
    };
    walk(root, path);
    if (bands >= 3 && !hasGradient) {
      this.warn(firstBand || path, "scene-stripes", `${bands} full-width filled bands and no gradient sky read as stacked stripes. Build the scene in depth planes: gradient sky, staggered ridges, a focal element, and a foreground occluder.`);
    }
  }

  collectUsedColors(node: unknown, out: Set<string>): void {
    if (!isObj(node)) return;
    for (const f of ["color", "fill", "background", "stroke", "track"]) {
      const v = node[f];
      if (typeof v === "string") out.add(v);
      else if (isObj(v) && Array.isArray(v["stops"])) {
        for (const s of v["stops"]) if (isObj(s) && typeof s["color"] === "string") out.add(s["color"]);
      }
    }
    if (isObj(node["gradient"]) && Array.isArray(node["gradient"]["stops"])) {
      for (const s of node["gradient"]["stops"]) if (isObj(s) && typeof s["color"] === "string") out.add(s["color"]);
    }
    for (const key of ["children", "child", "overlay"]) {
      const v = node[key];
      if (Array.isArray(v)) v.forEach((c) => this.collectUsedColors(c, out));
      else if (v !== undefined) this.collectUsedColors(v, out);
    }
  }

  checkAppearanceSame(layouts: { [k: string]: unknown }): void {
    const used = new Set<string>();
    for (const size of SIZES) {
      if (layouts[size] !== undefined) this.collectUsedColors(layouts[size], used);
    }
    if (used.size === 0) return;
    const first = SIZES.find((s) => layouts[s] !== undefined) ?? "small";
    let allIdentical = true;
    for (const value of used) {
      const light = this.resolveColor(value, "light");
      const dark = this.resolveColor(value, "dark");
      if (!light || !dark) { allIdentical = false; break; }
      if (light.r !== dark.r || light.g !== dark.g || light.b !== dark.b || light.a !== dark.a) { allIdentical = false; break; }
    }
    if (allIdentical) {
      this.warn(`layouts.${first}`, "appearance-same-both-modes", "Every color resolves identically in light and dark mode, so the two sheets will look the same. Ship a paletteDark with a visibly different ground, or differing accents on an intentional dark tile.");
      return;
    }
    // Ground near-tier: a dark ground in the light palette whose dark-mode
    // counterpart is barely darker ships two near-identical dark sheets.
    const lightGround = this.resolveColor("ground", "light");
    const darkGround = this.resolveColor("ground", "dark");
    if (lightGround && darkGround) {
      const lg = luminance(lightGround);
      if (lg < 0.12 && contrastRatio(lightGround, darkGround) < 1.5) {
        this.warn(`layouts.${first}`, "appearance-same-both-modes", "The light-mode ground is dark and barely differs from the dark-mode ground, so the light sheet will read as a dark tile. Give the light palette a visibly light ground, unless a dark tile in both modes is intentional.");
      }
    }
  }

  sceneCoord(v: unknown, path: string): void {
    if (!isNum(v)) {
      this.error(path, "schema-wrong-type", "Scene coordinates must be numbers between 0 and 1.");
      return;
    }
    if (v < -0.2 || v > 1.2) this.error(path, "schema-bad-value", "Scene coordinates must stay within the scene frame (0 to 1).");
  }

  checkScene(node: { [k: string]: unknown }, path: string): void {
    if (node["sky"] !== undefined) this.checkFill(node["sky"], `${path}.sky`);
    const sun = node["sun"];
    if (sun !== undefined) {
      if (!isObj(sun)) {
        this.error(`${path}.sun`, "schema-wrong-type", "sun must be an object with x, y, r, color.");
      } else {
        this.sceneCoord(sun["x"], `${path}.sun.x`);
        this.sceneCoord(sun["y"], `${path}.sun.y`);
        this.numField(sun, "r", `${path}.sun`, 0.01, 0.6);
        if (sun["color"] !== undefined) this.checkColorValue(sun["color"], `${path}.sun.color`);
        else this.error(`${path}.sun.color`, "schema-missing-field", "sun.color is required.");
      }
    }
    const ridges = node["ridges"];
    if (ridges !== undefined) {
      if (!Array.isArray(ridges)) {
        this.error(`${path}.ridges`, "schema-wrong-type", "ridges must be an array.");
      } else {
        if (ridges.length > 6) this.error(`${path}.ridges`, "limit-ridges", "A scene holds at most 6 ridges.");
        ridges.forEach((ridge, i) => {
          const rp = `${path}.ridges[${i}]`;
          if (!isObj(ridge)) {
            this.error(rp, "schema-wrong-type", "Each ridge must be an object with color and points.");
            return;
          }
          if (ridge["color"] === undefined) this.error(`${rp}.color`, "schema-missing-field", "ridge.color is required.");
          else this.checkFill(ridge["color"], `${rp}.color`);
          const pts = ridge["points"];
          if (!Array.isArray(pts) || pts.length < 2) {
            this.error(`${rp}.points`, "schema-bad-value", "Each ridge needs at least 2 points.");
          } else {
            if (pts.length > 12) this.error(`${rp}.points`, "limit-ridge-points", "A ridge holds at most 12 points.");
            pts.forEach((p, j) => {
              if (!Array.isArray(p) || p.length < 2) {
                this.error(`${rp}.points[${j}]`, "schema-bad-value", "Ridge points are [x, y] pairs.");
              } else {
                this.sceneCoord(p[0], `${rp}.points[${j}][0]`);
                this.sceneCoord(p[1], `${rp}.points[${j}][1]`);
              }
            });
          }
        });
      }
    }
    const water = node["water"];
    if (water !== undefined) {
      if (!isObj(water)) {
        this.error(`${path}.water`, "schema-wrong-type", "water must be an object with y and color.");
      } else {
        this.sceneCoord(water["y"], `${path}.water.y`);
        if (water["color"] === undefined) this.error(`${path}.water.color`, "schema-missing-field", "water.color is required.");
        else this.checkFill(water["color"], `${path}.water.color`);
        if (water["reflectSun"] !== undefined && typeof water["reflectSun"] !== "boolean") {
          this.error(`${path}.water.reflectSun`, "schema-wrong-type", "reflectSun must be a boolean.");
        }
      }
    }
    const subjects = node["subjects"];
    if (subjects !== undefined) {
      if (!Array.isArray(subjects)) {
        this.error(`${path}.subjects`, "schema-wrong-type", "subjects must be an array.");
      } else {
        if (subjects.length > 8) this.error(`${path}.subjects`, "limit-subjects", "A scene holds at most 8 subjects.");
        subjects.forEach((subject, i) => {
          const sp = `${path}.subjects[${i}]`;
          if (!isObj(subject)) {
            this.error(sp, "schema-wrong-type", "Each subject must be an object with a kind.");
            return;
          }
          const kind = subject["kind"];
          if (kind !== "boat" && kind !== "plant" && kind !== "tree" && kind !== "mound" && kind !== "lantern" && kind !== "bush" && kind !== "vine") {
            this.error(`${sp}.kind`, "schema-bad-value", `Unknown scene subject kind "${String(kind)}". Known: boat, plant, tree, mound, lantern, bush, vine.`);
            return;
          }
          this.sceneCoord(subject["x"], `${sp}.x`);
          this.sceneCoord(subject["baseY"], `${sp}.baseY`);
          const h = subject["height"];
          if (!isNum(h) || h <= 0 || h > 1) this.error(`${sp}.height`, "schema-bad-value", "Subject height must be a number between 0 and 1.");
          if (kind === "boat") {
            if (subject["hull"] === undefined) this.error(`${sp}.hull`, "schema-missing-field", "boat.hull is required.");
            else this.checkColorValue(subject["hull"], `${sp}.hull`);
            if (subject["sail"] !== undefined) this.checkColorValue(subject["sail"], `${sp}.sail`);
          } else if (kind === "plant") {
            for (const key of ["fruitColor", "leafColor", "stemColor"]) {
              if (subject[key] !== undefined) this.checkColorValue(subject[key], `${sp}.${key}`);
            }
            if (subject["fruit"] !== undefined) this.numField(subject, "fruit", sp, 0, 8);
          } else if (kind === "mound") {
            if (subject["color"] === undefined) this.error(`${sp}.color`, "schema-missing-field", "mound.color is required.");
            else this.checkColorValue(subject["color"], `${sp}.color`);
            if (subject["shade"] !== undefined) this.checkColorValue(subject["shade"], `${sp}.shade`);
          } else if (kind === "lantern") {
            if (subject["color"] !== undefined) this.checkColorValue(subject["color"], `${sp}.color`);
            if (subject["post"] !== undefined) this.checkColorValue(subject["post"], `${sp}.post`);
          } else if (kind === "vine") {
            for (const key of ["fruitColor", "leafColor", "stemColor", "trellis"]) {
              if (subject[key] !== undefined) this.checkColorValue(subject[key], `${sp}.${key}`);
            }
            if (subject["fruit"] !== undefined) this.numField(subject, "fruit", sp, 0, 10);
          } else if (kind === "bush") {
            if (subject["canopy"] === undefined) this.error(`${sp}.canopy`, "schema-missing-field", "bush.canopy is required.");
            else this.checkColorValue(subject["canopy"], `${sp}.canopy`);
            if (subject["shade"] !== undefined) this.checkColorValue(subject["shade"], `${sp}.shade`);
            if (subject["fruitColor"] !== undefined) this.checkColorValue(subject["fruitColor"], `${sp}.fruitColor`);
            if (subject["fruit"] !== undefined) this.numField(subject, "fruit", sp, 0, 10);
          } else {
            if (subject["canopy"] === undefined) this.error(`${sp}.canopy`, "schema-missing-field", "tree.canopy is required.");
            else this.checkColorValue(subject["canopy"], `${sp}.canopy`);
            if (subject["trunk"] !== undefined) this.checkColorValue(subject["trunk"], `${sp}.trunk`);
            if (subject["fruitColor"] !== undefined) this.checkColorValue(subject["fruitColor"], `${sp}.fruitColor`);
            if (subject["fruit"] !== undefined) this.numField(subject, "fruit", sp, 0, 10);
            if (isNum(subject["fruit"]) && (subject["fruit"] as number) > 0) {
              this.warn(sp, "scene-tree-fruit", "Fruit dots in a tree canopy read as apples in an orchard, whatever the label says. For tomatoes and berries use vine subjects (fruit hanging on the trellis stem) or bushes with fruit seated on the canopy.");
            }
          }
        });
        const treeCount = subjects.filter((s) => isObj(s) && s["kind"] === "tree").length;
        if (treeCount >= 3) {
          this.warn(`${path}.subjects`, "scene-tree-row", "A scene with 3 or more trees reads as an orchard row of cloned specimens. Keep at most one background tree and mass bushes, vines, and mound beds instead.");
        }
      }
    }
  }

  run(): CheckResult {
    this.checkStringLengths(this.design, "");
    this.checkTop();
    this.checkDataLimits();
    const layouts = isObj(this.design["layouts"]) ? this.design["layouts"] : {};
    const baseScope: Scope = {
      data: isObj(this.design["data"]) ? this.design["data"] : {},
      inForeach: false,
      hasCountdown: this.hasCountdown(),
      hasSun: this.hasSun(),
      itemFields: null,
    };
    for (const size of SIZES) {
      const node = layouts[size];
      if (node === undefined) continue;
      this.walkExpressions(node, `layouts.${size}`, baseScope);
      this.walkContrast(node, `layouts.${size}`, undefined, "light");
      this.walkContrast(node, `layouts.${size}`, undefined, "dark");
      this.walkOverflow(node, `layouts.${size}`, CANVAS[size].w, CANVAS[size].h);
      this.checkSceneStripes(node, `layouts.${size}`);
    }
    this.checkAppearanceSame(layouts);
    // Image byte and dimension caps cannot be proved from a design
    // alone (rule 10). They are enforced when a ref asset is stored.
    return { ok: this.errors.length === 0, errors: this.errors, warnings: this.warnings };
  }
}

export function check(design: unknown, opts?: { now?: Date }): CheckResult {
  const now = opts?.now ?? new Date("2026-12-10T09:30:00Z");
  if (!isObj(design)) {
    return {
      ok: false,
      errors: [{ path: "$", code: "schema-wrong-type", message: "Design must be a JSON object." }],
      warnings: [],
    };
  }
  return new Checker(design, now).run();
}

export function formatIssues(result: CheckResult): string {
  if (result.errors.length === 0) return "No errors.";
  return result.errors
    .map((e, i) => `${i + 1}. [${e.code}] at ${e.path}: ${e.message}`)
    .join("\n");
}
