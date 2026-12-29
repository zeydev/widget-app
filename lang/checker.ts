// Design checker for the Sill widget language (rules 1 to 9).
//
// Rule 10 (image refs): a `ref` is a per-user photo asset id stored by
// the app (not bundled), so the checker validates its form only; the
// size caps are enforced when the app stores the photo, not here. An
// `asset` must be in KNOWN_ASSETS, which is empty until the bundled
// asset catalog lands, so every `asset` name is currently reported as
// unknown. A missing `ref` asset is a renderer concern (ground fill).
//
// Contrast and overflow are lints reported as warnings. The overflow
// estimate is deliberately simple: average advance 0.55 em for regular
// text, 0.6 em for semibold and heavier, 0.62 em for monospaced and serif
// designs, plus tracking per character, wrapped greedily by words at the width
// left by frames, padding, and stack siblings on the reference canvas.

import { CANVAS, LAYOUT_SIZES, LOCK_SCREEN_BACKDROP, LOCK_SCREEN_COLORS, LOCK_SCREEN_FOCUS, WIDGET_SIZES, isLockScreenSize, isWidgetSize, type WidgetSize } from "./types.ts";
import { checkArt } from "./art.ts";
import { buildContext } from "./context.ts";
import { evaluate, extractInterpolations, interpolate, isTruthy, staticCheckDetailed } from "./expr.ts";
import type { Ctx, Scope, Value } from "./expr.ts";
import { FONTS, fontWidth } from "./fonts.ts";

/** Points. The widest estimate runs a little high, so this sits under MIN_TEXT_SIZE. */
const MIN_READABLE = 7.5;
import { KNOWN_SYMBOL_NAMES } from "./symbols.ts";
import {
  LOCK_MAX_NODES, LOCK_MIN_MARK, LOCK_MIN_RING, LOCK_MIN_SCALED_TEXT, LOCK_MIN_STROKE, LOCK_MIN_TEXT_SIZE,
  MAX_BLUR, MAX_CHILDREN, MAX_CORNER_RADIUS, MAX_DATA_ITEMS, MAX_DATA_KEYS,
  MAX_DEPTH, MAX_FEED_MAPPINGS, MAX_FEED_PATH_LENGTH, MAX_FEED_PATH_SEGMENTS,
  MAX_GRADIENT_STOPS, MAX_LIST_ITEMS, MAX_NODES,
  MAX_PADDING, MAX_PALETTE_COLORS, MAX_PATH_COMMANDS, MAX_STRING, MAX_TEXT_SIZE,
  MAX_WEB_MAPPINGS, MAX_WEB_PATH_LENGTH, MAX_WEB_PATH_SEGMENTS, MAX_WEB_URL_LENGTH,
  MIN_TEXT_SIZE, WEB_MIN_REFRESH_MINUTES,
} from "./limits.ts";

export type Issue = { path: string; code: string; message: string };
export type CheckResult = { ok: boolean; errors: Issue[]; warnings: Issue[] };

// Rule 10 placeholder. Fill this with the bundled asset catalog names
// when asset packaging lands. See the comment at the top of this file.
export const KNOWN_ASSETS: string[] = [];

// Symbols the web fallback map knows. Unknown names still warn only,
// because the Swift renderer may find the real SF Symbol.
export const KNOWN_SYMBOLS = KNOWN_SYMBOL_NAMES;

// The health metric names the binding accepts. Mirrors HealthMetric in
// types.ts, WidgetCore, and SharedStore; keep the three in sync.
const HEALTH_METRIC_NAMES = [
  "steps", "distance", "sleep", "heartRate", "restingHeartRate", "hrv",
  "spo2", "respiratoryRate", "vo2Max", "activeEnergy", "basalEnergy",
  "exerciseMinutes", "standHours", "weight", "height", "flightsClimbed",
  "walkingSpeed", "stepLength", "bodyMassIndex", "workouts", "water",
  "mindful", "rings",
];

// The photo modes the binding accepts. Mirrors PhotosBinding in types.ts
// and WidgetCore; keep the three in sync.
const PHOTOS_MODES = ["random", "recent", "onThisDay", "favourite"];

// The music modes the binding accepts. Mirrors MusicBinding in types.ts
// and WidgetCore; keep the three in sync.
const MUSIC_MODES = ["recent", "heavyRotation"];

// Feed path grammar. Mirrors the web binding's path rules (alias and
// path shapes) with feed-specific limits from limits.ts.
function isValidFeedPath(path: string): boolean {
  if (path.length === 0 || path.length > MAX_FEED_PATH_LENGTH) return false;
  if (/\s/.test(path) || path.includes("\\")) return false;
  const segments = path.split(".");
  if (segments.length < 1 || segments.length > MAX_FEED_PATH_SEGMENTS) return false;
  return segments.every((segment) => /^[A-Za-z_][A-Za-z0-9_]*(?:\[\d*\])*$/.test(segment));
}

/** Nodes a Lock Screen layout cannot use, and what to do instead. */
const LOCK_REFUSED: { [k: string]: string } = {
  button: "The Lock Screen layout has no buttons: a tap there opens the app. Show what the buttons record instead.",
  image: "A photo turns into a grey patch on a Lock Screen. Use a symbol, a shape or words.",
  scene: "A scene turns into a grey patch on a Lock Screen. Draw one simple shape instead.",
  gradient: "A gradient turns into a grey patch on a Lock Screen. Use a flat primary, secondary or faint.",
  divider: "A hairline cannot be seen on a Lock Screen. Separate with space, or use a capsule 2pt or thicker.",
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
  bars: ["values", "style", "color", "highlightIndex", "gap", "radius"],
  divider: ["color"],
  button: ["label", "symbol", "action", "stateKey", "amount", "value"],
  scene: ["sky", "sun", "ridges", "water", "subjects"],
};
const NODE_REQUIRED: { [k: string]: string[] } = {
  vstack: ["children"], hstack: ["children"], zstack: ["children"],
  foreach: ["items", "child"], text: ["value", "font"], image: [],
  symbol: ["name"], shape: ["shape"], path: ["commands"], arc: ["center", "radius"],
  gradient: ["gradient"], spacer: [], ring: ["progress"],
  bars: ["values"], divider: [], button: ["action", "stateKey"], scene: [],
};

const FRAME_ALIGNMENTS = ["leading", "center", "trailing", "top", "bottom", "topLeading", "topTrailing", "bottomLeading", "bottomTrailing"];
const FONT_WEIGHTS = ["ultraLight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black"];
const FONT_DESIGNS = Object.keys(FONTS);
const HEX_RE = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/;
const NAME_RE = /^[A-Za-z][A-Za-z0-9_-]*$/;
const ASSET_RE = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;
const REF_RE = /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/;
const SYMBOL_RE = /^[a-z0-9][a-z0-9.]*$/;
const WEB_ALIAS_RE = /^[A-Za-z][A-Za-z0-9_]{0,31}$/;
// One dot-segment of a web JSON path: an identifier plus zero or more
// bracket indexes like [0]. Anchored, so a leading bracket, dot, or digit,
// an empty segment, or a malformed bracket all fail the segment.
const WEB_PATH_SEGMENT_RE = /^[A-Za-z_][A-Za-z0-9_]*(?:\[\d*\])*$/;

function isValidWebPath(path: string): boolean {
  if (path.length === 0 || path.length > MAX_WEB_PATH_LENGTH) return false;
  if (/\s/.test(path)) return false;
  const segments = path.split(".");
  if (segments.length > MAX_WEB_PATH_SEGMENTS) return false;
  return segments.every((seg) => WEB_PATH_SEGMENT_RE.test(seg));
}

function isPrivateIPv4Parts(parts: number[]): boolean {
  const [a, b, c] = parts;
  if (a === 0 || a === 10 || a === 127) return true;
  if (a === 100 && b >= 64 && b <= 127) return true;
  if (a === 169 && b === 254) return true;
  if (a === 172 && b >= 16 && b <= 31) return true;
  if (a === 192 && b === 0 && c === 0) return true;
  if (a === 192 && b === 0 && c === 2) return true;
  if (a === 192 && b === 88 && c === 99) return true;
  if (a === 192 && b === 168) return true;
  if (a === 198 && (b === 18 || b === 19)) return true;
  if (a === 198 && b === 51 && c === 100) return true;
  if (a === 203 && b === 0 && c === 113) return true;
  if (a >= 224) return true;
  return false;
}

function expandIPv6(host: string): number[] | null {
  let text = host;
  if (text.includes(".")) {
    const colon = text.lastIndexOf(":");
    if (colon < 0) return null;
    const tail = text.slice(colon + 1).split(".");
    if (tail.length !== 4 || tail.some((p) => !/^\d+$/.test(p))) return null;
    const octets = tail.map((p) => Number(p));
    if (octets.some((o) => o > 255)) return null;
    const high = ((octets[0] << 8) | octets[1]).toString(16);
    const low = ((octets[2] << 8) | octets[3]).toString(16);
    text = `${text.slice(0, colon)}:${high}:${low}`;
  }
  const parseGroups = (s: string): number[] | null => {
    if (s === "") return [];
    const out: number[] = [];
    for (const part of s.split(":")) {
      if (!/^[0-9A-Fa-f]{1,4}$/.test(part)) return null;
      out.push(parseInt(part, 16));
    }
    return out;
  };
  if (text.includes("::")) {
    const halves = text.split("::");
    if (halves.length !== 2) return null;
    const left = parseGroups(halves[0]);
    const right = parseGroups(halves[1]);
    if (left === null || right === null || left.length + right.length > 7) return null;
    return [...left, ...Array.from({ length: 8 - left.length - right.length }, () => 0), ...right];
  }
  const groups = parseGroups(text);
  return groups !== null && groups.length === 8 ? groups : null;
}

function isPrivateIPv6Groups(g: number[]): boolean {
  const embedded = [g[6] >> 8, g[6] & 0xff, g[7] >> 8, g[7] & 0xff];
  if (g.slice(0, 6).every((v) => v === 0)) return isPrivateIPv4Parts(embedded);
  if (g.slice(0, 5).every((v) => v === 0) && g[5] === 0xffff) return isPrivateIPv4Parts(embedded);
  // IPv4-translated ::ffff:0:0/96 (g[4] is 0xffff, g[5] is 0): classified
  // by the embedded address, like the mapped form above.
  if (g.slice(0, 4).every((v) => v === 0) && g[4] === 0xffff && g[5] === 0) return isPrivateIPv4Parts(embedded);
  if (g[0] === 0x0064 && g[1] === 0xff9b && g[2] === 0x0001) return true;
  if (g[0] === 0x0064 && g[1] === 0xff9b && g[2] === 0 && g[3] === 0 && g[4] === 0 && g[5] === 0) {
    return isPrivateIPv4Parts(embedded);
  }
  if (g[0] === 0x0100 && g[1] === 0 && g[2] === 0 && g[3] === 0) return true;
  if (g[0] === 0x2001 && g[1] === 0) return true;
  if (g[0] === 0x2001 && g[1] === 0x0db8) return true;
  if (g[0] === 0x2001 && (g[1] >> 4) === 0x0001) return true;
  if (g[0] === 0x2001 && (g[1] & 0xfff0) === 0x0020) return true;
  if (g[0] === 0x2001 && g[1] === 0x0002 && g[2] === 0) return true;
  if (g[0] === 0x3fff && (g[1] & 0xf000) === 0) return true;
  if ((g[0] & 0xfe00) === 0xfc00) return true;
  if ((g[0] & 0xffc0) === 0xfe80) return true;
  if ((g[0] & 0xff00) === 0xff00) return true;
  return false;
}

// Private or reserved IP literal check for an already parsed hostname.
// WHATWG parsing canonicalizes exotic IPv4 forms to a dotted quad and
// IPv6 hosts to compressed form, so only those shapes reach here. DNS
// names are not classified here: the fetcher stays authoritative for
// those. Unparseable colon hosts fail closed.
export function isPrivateLiteralHostname(hostname: string): boolean {
  let host = hostname;
  if (host.startsWith("[") && host.endsWith("]")) host = host.slice(1, -1);
  if (host.includes(":")) {
    const groups = expandIPv6(host);
    return groups === null ? true : isPrivateIPv6Groups(groups);
  }
  const quad = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(host);
  if (quad !== null) {
    const parts = quad.slice(1).map((p) => Number(p));
    if (parts.every((p) => p <= 255)) return isPrivateIPv4Parts(parts);
  }
  return false;
}
const BUTTON_ACTIONS = ["increment", "decrement", "toggle", "set"];
const STATE_KEY_RE = /^[A-Za-z][A-Za-z0-9_]*$/;

function isObj(v: unknown): v is { [k: string]: unknown } {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}
function isNum(v: unknown): v is number {
  return typeof v === "number" && Number.isFinite(v);
}
function joinPath(base: string, key: string): string {
  return base === "" ? key : `${base}.${key}`;
}

export type Rgb = { r: number; g: number; b: number; a: number };

export function parseHex(s: string): Rgb | null {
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

/** A number, a numeric string, or the value of a [time, value] pair. */
export function chartValue(item: unknown): number | null {
  let v = Array.isArray(item) ? item[item.length - 1] : item;
  // A row such as { date, USD } has one number, so there is only one thing to draw.
  if (isObj(v)) {
    const numbers = Object.values(v).filter(isNum);
    v = numbers.length === 1 ? numbers[0] : null;
  }
  if (isNum(v)) return v;
  return typeof v === "string" && v.trim() !== "" && Number.isFinite(Number(v)) ? Number(v) : null;
}

export function contrastRatio(fg: Rgb, bg: Rgb): number {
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
  /** True while a Lock Screen layout is being checked. */
  lock = false;
  depthReported = false;
  nodesReported = false;
  paletteLight: { [k: string]: string } = {};
  paletteDark: { [k: string]: string } = {};
  paletteLightKeys: Set<string> = new Set();
  paletteDarkKeys: Set<string> = new Set();
  paletteNames: Set<string> = new Set();
  /** A name must resolve in both palettes only when both palettes are shipped. */
  hasBothPalettes = false;
  now: Date;
  sampleCtx: ReturnType<typeof buildContext>;
  /** The same, with live web values when the caller has them. */
  liveCtx: ReturnType<typeof buildContext>;
  /** The same, with a few ordinary calendar entries, so their room is counted. */
  phoneCtx: ReturnType<typeof buildContext>;
  /** The list row being measured. */
  row: Ctx | undefined;
  contrastSeen: Set<string> = new Set();

  constructor(design: { [k: string]: unknown }, now: Date, web?: { [alias: string]: Value }) {
    this.design = design;
    this.now = now;
    this.sampleCtx = buildContext(design, { now });
    this.liveCtx = web === undefined ? this.sampleCtx : buildContext(design, { now, web });
    const soon = (hours: number): Date => new Date(now.getTime() + hours * 3_600_000);
    const events = ["Team standup", "Lunch with Mia", "Farmers market", "Family dinner", "Project review"].map((title, i) => ({ title, start: soon(20 + i * 20), end: soon(21 + i * 20), location: "Cafe Luna", isAllDay: false }));
    this.phoneCtx = isObj(design["bindings"]) && isObj(design["bindings"]["calendar"]) ? buildContext(design, { now, web, calendar: { events, calendarStatus: "ok" } }) : this.liveCtx;
    if (isObj(design["palette"])) {
      for (const [k, v] of Object.entries(design["palette"])) {
        if (typeof v === "string") this.paletteLight[k] = v;
        this.paletteLightKeys.add(k);
        this.paletteNames.add(k);
      }
    }
    if (isObj(design["paletteDark"])) {
      for (const [k, v] of Object.entries(design["paletteDark"])) {
        if (typeof v === "string") this.paletteDark[k] = v;
        this.paletteDarkKeys.add(k);
        this.paletteNames.add(k);
      }
    }
    this.hasBothPalettes = isObj(design["palette"]) && isObj(design["paletteDark"]);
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
    const allowed = ["version", "name", "data", "bindings", "palette", "paletteDark", "layouts", "art", "lockScreen"];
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
    if ("lockScreen" in d) {
      const choices = d["lockScreen"];
      if (!isObj(choices) || Object.keys(choices).length === 0) {
        this.error("lockScreen", "schema-bad-value", "Choose a focus for at least one Lock Screen family.");
      } else {
        for (const [family, focus] of Object.entries(choices)) {
          if (family !== "rectangular" && family !== "circular") {
            this.error(`lockScreen.${family}`, "schema-unknown-field", "Use rectangular or circular.");
          } else if (!LOCK_SCREEN_FOCUS.some((choice) => choice === focus)) {
            this.error(`lockScreen.${family}`, "schema-bad-value", "Unknown Lock Screen focus.");
          }
        }
      }
    }
    if ("art" in d && d["art"] !== undefined) this.checkArt(d["art"]);
  }

  checkArt(v: unknown): void {
    if (!isObj(v)) { this.error("art", "schema-wrong-type", "art must be an object with a picture per size."); return; }
    for (const [size, svg] of Object.entries(v)) {
      if (!isWidgetSize(size)) this.error(`art.${size}`, "schema-unknown-field", `Unknown art size "${size}".`);
      else {
        const faults = checkArt(svg, CANVAS[size].w, CANVAS[size].h);
        if (faults.length > 0) this.error(`art.${size}`, "art-invalid", faults.slice(0, 5).join(" "));
      }
    }
  }

  checkBindings(v: unknown): void {
    if (!isObj(v)) {
      this.error("bindings", "schema-wrong-type", "bindings must be an object.");
      return;
    }
    for (const key of Object.keys(v)) {
      if (key !== "countdown" && key !== "weather" && key !== "health" && key !== "web" && key !== "calendar" && key !== "reminders" && key !== "sun" && key !== "location" && key !== "contacts" && key !== "photos" && key !== "motion" && key !== "focus" && key !== "music" && key !== "home" && key !== "feed") this.error(`bindings.${key}`, "schema-unknown-field", `Unknown bindings field "${key}". Only countdown, weather, health, web, calendar, reminders, sun, location, contacts, photos, motion, focus, music, home and feed exist.`);
    }
    if ("countdown" in v && v["countdown"] !== undefined) {
      const c = v["countdown"];
      if (!isObj(c)) {
        this.error("bindings.countdown", "schema-wrong-type", "bindings.countdown must be an object.");
      } else {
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
    }
    if ("weather" in v && v["weather"] !== undefined) {
      const w = v["weather"];
      if (!isObj(w)) {
        this.error("bindings.weather", "schema-wrong-type", "bindings.weather must be an object.");
      } else {
        for (const key of Object.keys(w)) {
          if (key !== "place" && key !== "latitude" && key !== "longitude" && key !== "units" && key !== "followsLocation") {
            this.error(`bindings.weather.${key}`, "schema-unknown-field", `Unknown weather binding field "${key}".`);
          }
        }
        if (w["followsLocation"] !== undefined && typeof w["followsLocation"] !== "boolean") {
          this.error("bindings.weather.followsLocation", "schema-wrong-type", "weather followsLocation must be true or false.");
        } else if (w["followsLocation"] === true && v["location"] === undefined) {
          this.error("bindings.weather.followsLocation", "location-missing-binding", "Weather that follows the user needs bindings.location {}.");
        }
        if (!("place" in w)) {
          this.error("bindings.weather.place", "schema-missing-field", "bindings.weather.place is required.");
        } else if (typeof w["place"] !== "string") {
          this.error("bindings.weather.place", "schema-wrong-type", "weather place must be a string.");
        } else if ((w["place"] as string).trim().length === 0) {
          this.error("bindings.weather.place", "schema-bad-value", "weather place must not be empty.");
        } else if ((w["place"] as string).length > 400) {
          this.error("bindings.weather.place", "schema-bad-value", "weather place must be at most 400 characters.");
        }
        if (!("latitude" in w)) {
          this.error("bindings.weather.latitude", "schema-missing-field", "bindings.weather.latitude is required.");
        } else if (typeof w["latitude"] !== "number" || !Number.isFinite(w["latitude"])) {
          this.error("bindings.weather.latitude", "schema-wrong-type", "weather latitude must be a number.");
        } else if ((w["latitude"] as number) < -90 || (w["latitude"] as number) > 90) {
          this.error("bindings.weather.latitude", "schema-bad-value", "weather latitude must be between -90 and 90.");
        }
        if (!("longitude" in w)) {
          this.error("bindings.weather.longitude", "schema-missing-field", "bindings.weather.longitude is required.");
        } else if (typeof w["longitude"] !== "number" || !Number.isFinite(w["longitude"])) {
          this.error("bindings.weather.longitude", "schema-wrong-type", "weather longitude must be a number.");
        } else if ((w["longitude"] as number) < -180 || (w["longitude"] as number) > 180) {
          this.error("bindings.weather.longitude", "schema-bad-value", "weather longitude must be between -180 and 180.");
        }
        if (!("units" in w)) {
          this.error("bindings.weather.units", "schema-missing-field", "bindings.weather.units is required.");
        } else if (typeof w["units"] !== "string") {
          this.error("bindings.weather.units", "schema-wrong-type", "weather units must be a string.");
        } else if (w["units"] !== "metric" && w["units"] !== "imperial") {
          this.error("bindings.weather.units", "schema-bad-value", `weather units must be "metric" or "imperial".`);
        }
      }
    }
    if ("calendar" in v && v["calendar"] !== undefined) {
      const cal = v["calendar"];
      if (!isObj(cal)) {
        this.error("bindings.calendar", "schema-wrong-type", "bindings.calendar must be an object.");
      } else {
        for (const key of Object.keys(cal)) {
          if (key !== "calendarID" && key !== "lookaheadDays") {
            this.error(`bindings.calendar.${key}`, "schema-unknown-field", `Unknown calendar binding field "${key}".`);
          }
        }
        if (!("calendarID" in cal)) {
          this.error("bindings.calendar.calendarID", "schema-missing-field", "bindings.calendar.calendarID is required.");
        } else if (typeof cal["calendarID"] !== "string") {
          this.error("bindings.calendar.calendarID", "schema-wrong-type", "calendar calendarID must be a string.");
        } else if ((cal["calendarID"] as string).trim().length === 0) {
          this.error("bindings.calendar.calendarID", "schema-bad-value", "calendar calendarID must not be empty.");
        } else if ((cal["calendarID"] as string).length > 400) {
          this.error("bindings.calendar.calendarID", "schema-bad-value", "calendar calendarID must be at most 400 characters.");
        }
        if (!("lookaheadDays" in cal)) {
          this.error("bindings.calendar.lookaheadDays", "schema-missing-field", "bindings.calendar.lookaheadDays is required.");
        } else if (typeof cal["lookaheadDays"] !== "number" || !Number.isFinite(cal["lookaheadDays"])) {
          this.error("bindings.calendar.lookaheadDays", "schema-wrong-type", "calendar lookaheadDays must be a number.");
        } else if (!Number.isInteger(cal["lookaheadDays"]) || (cal["lookaheadDays"] as number) < 1 || (cal["lookaheadDays"] as number) > 30) {
          this.error("bindings.calendar.lookaheadDays", "schema-bad-value", "calendar lookaheadDays must be an integer between 1 and 30.");
        }
      }
    }
    if ("reminders" in v && v["reminders"] !== undefined) {
      const r = v["reminders"];
      if (!isObj(r)) {
        this.error("bindings.reminders", "schema-wrong-type", "bindings.reminders must be an object.");
      } else {
        for (const key of Object.keys(r)) {
          this.error(`bindings.reminders.${key}`, "schema-unknown-field", `Unknown reminders binding field "${key}".`);
        }
      }
    }
    if ("location" in v && v["location"] !== undefined) {
      const l = v["location"];
      if (!isObj(l)) {
        this.error("bindings.location", "schema-wrong-type", "bindings.location must be an object.");
      } else {
        for (const key of Object.keys(l)) {
          this.error(`bindings.location.${key}`, "schema-unknown-field", `Unknown location binding field "${key}".`);
        }
      }
    }
    if ("contacts" in v && v["contacts"] !== undefined) {
      const ct = v["contacts"];
      if (!isObj(ct)) {
        this.error("bindings.contacts", "schema-wrong-type", "bindings.contacts must be an object.");
      } else {
        for (const key of Object.keys(ct)) {
          if (key !== "contactIDs" && key !== "limit") {
            this.error(`bindings.contacts.${key}`, "schema-unknown-field", `Unknown contacts binding field "${key}".`);
          }
        }
        if (!("contactIDs" in ct)) {
          this.error("bindings.contacts.contactIDs", "schema-missing-field", "bindings.contacts.contactIDs is required.");
        } else if (!Array.isArray(ct["contactIDs"])) {
          this.error("bindings.contacts.contactIDs", "schema-wrong-type", "contacts contactIDs must be an array.");
        } else {
          const ids = ct["contactIDs"] as unknown[];
          if (ids.length > 50) {
            this.error("bindings.contacts.contactIDs", "schema-bad-value", "contacts contactIDs must contain at most 50 identifiers.");
          }
          const seen = new Set<string>();
          for (const item of ids) {
            if (typeof item !== "string") {
              this.error("bindings.contacts.contactIDs", "schema-wrong-type", "contacts contactIDs must be strings.");
              continue;
            }
            if ((item as string).trim().length === 0) {
              this.error("bindings.contacts.contactIDs", "schema-bad-value", "contacts contact identifier must not be empty.");
              continue;
            }
            if ((item as string).length > 400) {
              this.error("bindings.contacts.contactIDs", "schema-bad-value", "contacts contact identifier must be at most 400 characters.");
              continue;
            }
            if (seen.has(item)) {
              this.error("bindings.contacts.contactIDs", "schema-bad-value", `contacts contact identifier "${item}" is duplicated.`);
              continue;
            }
            seen.add(item);
          }
        }
        if (!("limit" in ct)) {
          this.error("bindings.contacts.limit", "schema-missing-field", "bindings.contacts.limit is required.");
        } else if (typeof ct["limit"] !== "number" || !Number.isFinite(ct["limit"])) {
          this.error("bindings.contacts.limit", "schema-wrong-type", "contacts limit must be a number.");
        } else if (!Number.isInteger(ct["limit"]) || (ct["limit"] as number) < 1 || (ct["limit"] as number) > 50) {
          this.error("bindings.contacts.limit", "schema-bad-value", "contacts limit must be an integer between 1 and 50.");
        }
      }
    }
    if ("health" in v && v["health"] !== undefined) {
      const h = v["health"];
      if (!isObj(h)) {
        this.error("bindings.health", "schema-wrong-type", "bindings.health must be an object.");
      } else {
        for (const key of Object.keys(h)) {
          if (key !== "metrics") {
            this.error(`bindings.health.${key}`, "schema-unknown-field", `Unknown health binding field "${key}".`);
          }
        }
        if (!("metrics" in h)) {
          this.error("bindings.health.metrics", "schema-missing-field", "bindings.health.metrics is required.");
        } else if (!Array.isArray(h["metrics"])) {
          this.error("bindings.health.metrics", "schema-wrong-type", "health metrics must be an array.");
        } else {
          const metrics = h["metrics"] as unknown[];
          if (metrics.length === 0) {
            this.error("bindings.health.metrics", "schema-bad-value", "health metrics must not be empty.");
          }
          const seen = new Set<string>();
          for (const item of metrics) {
            if (typeof item !== "string") {
              this.error("bindings.health.metrics", "schema-wrong-type", "health metrics must be strings.");
              continue;
            }
            if (!HEALTH_METRIC_NAMES.includes(item)) {
              this.error("bindings.health.metrics", "schema-bad-value", `health metrics value "${item}" is not valid. Known: ${HEALTH_METRIC_NAMES.join(", ")}.`);
              continue;
            }
            if (seen.has(item)) {
              this.error("bindings.health.metrics", "schema-bad-value", `health metrics value "${item}" is duplicated.`);
              continue;
            }
            seen.add(item);
          }
        }
      }
    }
    // No DNS check here: private address literals are rejected below, and
    // rejecting names that resolve to private addresses is the fetcher's job.
    if ("photos" in v && v["photos"] !== undefined) {
      const ph = v["photos"];
      if (!isObj(ph)) {
        this.error("bindings.photos", "schema-wrong-type", "bindings.photos must be an object.");
      } else {
        for (const key of Object.keys(ph)) {
          if (key !== "mode") {
            this.error(`bindings.photos.${key}`, "schema-unknown-field", `Unknown photos binding field "${key}".`);
          }
        }
        if (!("mode" in ph)) {
          this.error("bindings.photos.mode", "schema-missing-field", "bindings.photos.mode is required.");
        } else if (typeof ph["mode"] !== "string") {
          this.error("bindings.photos.mode", "schema-wrong-type", "photos mode must be a string.");
        } else if (!PHOTOS_MODES.includes(ph["mode"] as string)) {
          this.error("bindings.photos.mode", "schema-bad-value", `photos mode value "${ph["mode"]}" is not valid. Known: ${PHOTOS_MODES.join(", ")}.`);
        }
      }
    }
    if ("motion" in v && v["motion"] !== undefined) {
      const m = v["motion"];
      if (!isObj(m)) {
        this.error("bindings.motion", "schema-wrong-type", "bindings.motion must be an object.");
      } else {
        for (const key of Object.keys(m)) {
          this.error(`bindings.motion.${key}`, "schema-unknown-field", `Unknown motion binding field "${key}".`);
        }
      }
    }
    if ("focus" in v && v["focus"] !== undefined) {
      const fo = v["focus"];
      if (!isObj(fo)) {
        this.error("bindings.focus", "schema-wrong-type", "bindings.focus must be an object.");
      } else {
        for (const key of Object.keys(fo)) {
          this.error(`bindings.focus.${key}`, "schema-unknown-field", `Unknown focus binding field "${key}".`);
        }
      }
    }
    if ("music" in v && v["music"] !== undefined) {
      const mu = v["music"];
      if (!isObj(mu)) {
        this.error("bindings.music", "schema-wrong-type", "bindings.music must be an object.");
      } else {
        for (const key of Object.keys(mu)) {
          if (key !== "mode") {
            this.error(`bindings.music.${key}`, "schema-unknown-field", `Unknown music binding field "${key}".`);
          }
        }
        if (!("mode" in mu)) {
          this.error("bindings.music.mode", "schema-missing-field", "bindings.music.mode is required.");
        } else if (typeof mu["mode"] !== "string") {
          this.error("bindings.music.mode", "schema-wrong-type", "music mode must be a string.");
        } else if (!MUSIC_MODES.includes(mu["mode"] as string)) {
          this.error("bindings.music.mode", "schema-bad-value", `music mode value "${mu["mode"]}" is not valid. Known: ${MUSIC_MODES.join(", ")}.`);
        }
      }
    }
    if ("home" in v && v["home"] !== undefined) {
      const ho = v["home"];
      if (!isObj(ho)) {
        this.error("bindings.home", "schema-wrong-type", "bindings.home must be an object.");
      } else {
        for (const key of Object.keys(ho)) {
          this.error(`bindings.home.${key}`, "schema-unknown-field", `Unknown home binding field "${key}".`);
        }
      }
    }
    if ("feed" in v && v["feed"] !== undefined) {
      const fb = v["feed"];
      if (!isObj(fb)) {
        this.error("bindings.feed", "schema-wrong-type", "bindings.feed must be an object.");
        return;
      }
      for (const key of Object.keys(fb)) {
        if (key !== "mappings") {
          this.error(`bindings.feed.${key}`, "schema-unknown-field", `Unknown feed binding field "${key}".`);
        }
      }
      if (!("mappings" in fb)) {
        this.error("bindings.feed.mappings", "schema-missing-field", "bindings.feed.mappings is required.");
      } else if (!isObj(fb["mappings"])) {
        this.error("bindings.feed.mappings", "schema-wrong-type", "feed mappings must be an object.");
      } else {
        const mappings = fb["mappings"] as { [k: string]: unknown };
        const entries = Object.entries(mappings);
        if (entries.length === 0) {
          this.error("bindings.feed.mappings", "schema-bad-value", "feed mappings must not be empty.");
        }
        if (entries.length > MAX_FEED_MAPPINGS) {
          this.error("bindings.feed.mappings", "schema-bad-value", `feed mappings must contain at most ${MAX_FEED_MAPPINGS} entries.`);
        }
        for (const [alias, path] of entries) {
          if (!WEB_ALIAS_RE.test(alias)) {
            this.error(`bindings.feed.mappings.${alias}`, "schema-bad-value", `feed alias "${alias}" is not valid.`);
          }
          if (typeof path !== "string") {
            this.error(`bindings.feed.mappings.${alias}`, "schema-wrong-type", `feed path for "${alias}" must be a string.`);
          } else if (!isValidFeedPath(path as string)) {
            this.error(`bindings.feed.mappings.${alias}`, "schema-bad-value", `feed path "${path}" is not valid.`);
          }
        }
      }
    }
    if ("web" in v && v["web"] !== undefined) {
      const wb = v["web"];
      if (!isObj(wb)) {
        this.error("bindings.web", "schema-wrong-type", "bindings.web must be an object.");
        return;
      }
      for (const key of Object.keys(wb)) {
        if (key !== "url" && key !== "mappings" && key !== "refreshMinutes") {
          this.error(`bindings.web.${key}`, "schema-unknown-field", `Unknown web binding field "${key}".`);
        }
      }
      if (!("url" in wb)) {
        this.error("bindings.web.url", "schema-missing-field", "bindings.web.url is required.");
      } else if (typeof wb["url"] !== "string") {
        this.error("bindings.web.url", "schema-wrong-type", "web url must be a string.");
      } else if ((wb["url"] as string).length === 0) {
        this.error("bindings.web.url", "schema-bad-value", "web url must not be empty.");
      } else if ((wb["url"] as string).length > MAX_WEB_URL_LENGTH) {
        this.error("bindings.web.url", "schema-bad-value", `web url must be at most ${MAX_WEB_URL_LENGTH} characters.`);
      } else {
        const raw = wb["url"] as string;
        if (raw !== raw.trim() || /\s/.test(raw) || raw.includes("\\")) {
          this.error("bindings.web.url", "schema-bad-value", "web url must be a valid https URL.");
        } else if (!/^https:\/\//i.test(raw)) {
          let probe: URL | null = null;
          try {
            probe = new URL(raw);
          } catch {
            probe = null;
          }
          if (probe !== null && probe.protocol !== "https:") {
            this.error("bindings.web.url", "schema-bad-value", "web url must use https.");
          } else {
            this.error("bindings.web.url", "schema-bad-value", "web url must be a valid https URL.");
          }
        } else {
          const afterScheme = raw.slice(raw.indexOf("://") + 3);
          const authorityEnd = afterScheme.search(/[/?#]/);
          const authority = authorityEnd >= 0 ? afterScheme.slice(0, authorityEnd) : afterScheme;
          let parsed: URL | null = null;
          try {
            parsed = new URL(raw);
          } catch {
            parsed = null;
          }
          if (authority.includes("@")) {
            this.error("bindings.web.url", "schema-bad-value", "web URL must not contain credentials.");
          } else if (parsed === null) {
            this.error("bindings.web.url", "schema-bad-value", "web url must be a valid https URL.");
          } else if (parsed.protocol !== "https:") {
            this.error("bindings.web.url", "schema-bad-value", "web url must use https.");
          } else if (parsed.hostname.length === 0) {
            this.error("bindings.web.url", "schema-bad-value", "web url must have a hostname.");
          } else if (parsed.username.length > 0 || parsed.password.length > 0) {
            this.error("bindings.web.url", "schema-bad-value", "web URL must not contain credentials.");
          } else if (parsed.port !== "" && parsed.port !== "443") {
            this.error("bindings.web.url", "schema-bad-value", "web url must use the default HTTPS port (443).");
          } else if (isPrivateLiteralHostname(parsed.hostname)) {
            this.error("bindings.web.url", "schema-bad-value", "web url must not point to a private or reserved address.");
          }
        }
      }
      if (!("mappings" in wb)) {
        this.error("bindings.web.mappings", "schema-missing-field", "bindings.web.mappings is required.");
      } else if (!isObj(wb["mappings"])) {
        this.error("bindings.web.mappings", "schema-wrong-type", "web mappings must be an object.");
      } else {
        const mappings = wb["mappings"] as { [k: string]: unknown };
        const aliases = Object.keys(mappings);
        if (aliases.length === 0) {
          this.error("bindings.web.mappings", "schema-bad-value", "web mappings must not be empty.");
        }
        if (aliases.length > MAX_WEB_MAPPINGS) {
          this.error("bindings.web.mappings", "schema-bad-value", `web mappings has ${aliases.length} entries. The limit is ${MAX_WEB_MAPPINGS}.`);
        }
        for (const alias of aliases) {
          const mp = `bindings.web.mappings.${alias}`;
          if (!WEB_ALIAS_RE.test(alias)) {
            this.error(mp, "schema-bad-value", `web mapping alias "${alias}" is not valid.`);
          }
          const mv = mappings[alias];
          if (typeof mv !== "string") {
            this.error(mp, "schema-wrong-type", `web mapping "${alias}" must be a string.`);
          } else if (!isValidWebPath(mv)) {
            this.error(mp, "schema-bad-value", `web mapping "${alias}" value "${mv}" is not a valid JSON path.`);
          }
        }
      }
      if (!("refreshMinutes" in wb)) {
        this.error("bindings.web.refreshMinutes", "schema-missing-field", "bindings.web.refreshMinutes is required.");
      } else if (typeof wb["refreshMinutes"] !== "number" || !Number.isFinite(wb["refreshMinutes"]) || !Number.isInteger(wb["refreshMinutes"])) {
        this.error("bindings.web.refreshMinutes", "schema-wrong-type", "web refreshMinutes must be an integer.");
      } else if ((wb["refreshMinutes"] as number) < WEB_MIN_REFRESH_MINUTES) {
        this.error("bindings.web.refreshMinutes", "schema-bad-value", `web refreshMinutes must be at least ${WEB_MIN_REFRESH_MINUTES}.`);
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
    if (keys.length === 0) this.error("layouts", "schema-bad-value", `layouts needs at least one of ${LAYOUT_SIZES.join(", ")}.`);
    for (const key of keys) {
      if (!(LAYOUT_SIZES as readonly string[]).includes(key)) {
        this.error(`layouts.${key}`, "schema-unknown-field", `Unknown layout size "${key}". Known: ${LAYOUT_SIZES.join(", ")}.`);
      }
    }
    for (const size of LAYOUT_SIZES) {
      const node = v[size];
      if (node === undefined) continue;
      this.lock = isLockScreenSize(size);
      const before = this.nodeCount;
      this.validateNode(node, `layouts.${size}`, 1);
      if (this.lock) {
        const used = this.nodeCount - before;
        if (used > LOCK_MAX_NODES) this.error(`layouts.${size}`, "limit-nodes", `The ${size} Lock Screen layout has ${used} nodes. The limit is ${LOCK_MAX_NODES}. Show one idea.`);
        this.nodeCount = before;
        this.checkLockFills(node, `layouts.${size}`);
        this.checkLockBars(node, `layouts.${size}`, CANVAS[size].w);
      }
      this.lock = false;
    }
  }

  // ---------- Lock Screen layouts ----------

  /** What cannot be seen on a Lock Screen is refused here, so it never depends on the prompt alone. */
  checkLockNode(node: { [k: string]: unknown }, path: string, root: boolean): void {
    const type = String(node["type"]);
    if (LOCK_REFUSED[type] !== undefined) {
      this.error(path, "lock-node", LOCK_REFUSED[type]);
      return;
    }
    for (const field of ["opacity", "blur"]) {
      if (node[field] !== undefined) this.error(`${path}.${field}`, "lock-color", `A Lock Screen layout does not use ${field}. Pick primary, secondary or faint instead.`);
    }
    if (node["background"] === LOCK_SCREEN_BACKDROP && !root) {
      this.error(`${path}.background`, "lock-color", `"${LOCK_SCREEN_BACKDROP}" only works as the background of the layout's outermost node.`);
    } else if (root && node["background"] !== undefined && node["background"] !== LOCK_SCREEN_BACKDROP) {
      this.error(`${path}.background`, "lock-color", `The wallpaper shows behind a Lock Screen widget. Leave the outermost background out, or use "${LOCK_SCREEN_BACKDROP}".`);
    }
    const thin = (value: unknown, least: number, field: string): void => {
      if (isNum(value) && value < least) this.error(`${path}.${field}`, "lock-too-small", `${field} ${value} is too thin to see on a Lock Screen. Use ${least} or more.`);
    };
    const frame = isObj(node["frame"]) ? node["frame"] : {};
    if (type === "text") {
      const font = isObj(node["font"]) ? node["font"] : {};
      if (["ultraLight", "thin", "light"].includes(String(font["weight"]))) this.error(`${path}.font.weight`, "lock-too-small", "Thin letters disappear over a wallpaper. Use regular or heavier.");
      const factor = node["minimumScaleFactor"];
      if (isNum(font["size"]) && isNum(factor) && font["size"] >= LOCK_MIN_TEXT_SIZE && font["size"] * factor < LOCK_MIN_SCALED_TEXT) {
        this.error(`${path}.minimumScaleFactor`, "lock-too-small", `This text may shrink to ${(font["size"] * factor).toFixed(1)}pt. Set minimumScaleFactor to ${(Math.ceil((LOCK_MIN_SCALED_TEXT / font["size"]) * 100) / 100).toFixed(2)} or more, and show fewer words.`);
      }
      if (typeof node["value"] === "string" && /\p{Emoji_Presentation}/u.test(node["value"])) this.error(`${path}.value`, "lock-node", "An emoji turns into a grey blob on a Lock Screen. Use a symbol or words.");
    }
    if (node["stroke"] !== undefined) thin(node["strokeWidth"] ?? (type === "arc" ? 3 : 1), LOCK_MIN_STROKE, "strokeWidth");
    if (type === "ring") thin(node["lineWidth"] ?? 4, LOCK_MIN_RING, "lineWidth");
    if (type === "shape") {
      for (const side of ["width", "height"]) {
        const least = node["shape"] === "circle" ? LOCK_MIN_MARK : LOCK_MIN_STROKE;
        const value = frame[side];
        if (isNum(value) && value < least) this.error(`${path}.frame.${side}`, "lock-too-small", `A mark ${value}pt across is too small to see on a Lock Screen. Use ${least} or more.`);
      }
    }
  }

  /** Bars that share the width among so many values that each is a hairline. */
  checkLockBars(node: unknown, path: string, width: number): void {
    if (!isObj(node)) return;
    const inner = this.innerWidth(node, width);
    if (node["type"] === "bars" && node["style"] !== "line" && typeof node["values"] === "string") {
      const rows = evaluate(node["values"], this.liveCtx);
      const gap = isNum(node["gap"]) ? node["gap"] : 4;
      if (Array.isArray(rows) && rows.length > 0) {
        const each = (inner - gap * (rows.length - 1)) / rows.length;
        if (each < LOCK_MIN_MARK) this.error(path, "lock-too-small", `${rows.length} bars leave ${Math.max(0, each).toFixed(1)}pt for each one. Show fewer, use a smaller gap, or use style "line".`);
      }
    }
    if (Array.isArray(node["children"])) node["children"].forEach((c, i) => this.checkLockBars(c, `${path}.children[${i}]`, inner));
    if (node["child"] !== undefined) this.checkLockBars(node["child"], `${path}.child`, inner);
    if (node["overlay"] !== undefined) this.checkLockBars(node["overlay"], `${path}.overlay`, inner);
  }

  /** Text has one tint, so on a bright fill of the same tint it cannot be read. */
  checkLockFills(node: unknown, path: string, onFill = false): void {
    if (!isObj(node)) return;
    const bright = (fill: unknown): boolean => fill === "primary" || fill === "secondary";
    const here = onFill || bright(node["background"]);
    if (here && (node["type"] === "text" || node["type"] === "symbol")) {
      this.error(path, "lock-on-fill", "This sits on a primary or secondary fill, and both turn into the same tint. Make the fill faint, or put the text beside it.");
    }
    if (Array.isArray(node["children"])) {
      let covered = here;
      node["children"].forEach((c, i) => {
        this.checkLockFills(c, `${path}.children[${i}]`, covered);
        if (node["type"] === "zstack" && isObj(c) && c["type"] === "shape" && bright(c["fill"])) covered = true;
      });
    }
    if (node["child"] !== undefined) this.checkLockFills(node["child"], `${path}.child`, here);
    if (node["overlay"] !== undefined) this.checkLockFills(node["overlay"], `${path}.overlay`, here || (node["type"] === "shape" && bright(node["fill"])));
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
      for (const k of Object.keys(v)) {
        // A drawing is long. checkArt has its own limits for it.
        if (path === "" && k === "art") continue;
        this.checkStringLengths(v[k], joinPath(path, k));
      }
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
    if (this.lock) {
      if (LOCK_SCREEN_COLORS[v] === undefined) this.error(path, "lock-color", `A Lock Screen layout has one tint, so "${v}" cannot show. Use ${Object.keys(LOCK_SCREEN_COLORS).join(", ")}.`);
      return;
    }
    if (HEX_RE.test(v)) {
      // Fully transparent colors are generated fades, and the dark scrim under
      // a button label is generated too. Any other raw hex belongs in a palette.
      const transparent = /^#[0-9A-Fa-f]{6}00$/.test(v);
      const buttonScrim = v.toUpperCase() === "#000000A6";
      if (!transparent && !buttonScrim) {
        this.warn(
          path,
          "color-raw-hex",
          `Raw color "${v}" is written directly in the layout. Define it in palette and paletteDark under a name and use that name so both modes can theme it.`,
        );
      }
      return;
    }
    if (!NAME_RE.test(v)) {
      this.error(path, "schema-bad-color", `Color "${v}" is not #RRGGBB, #RRGGBBAA, or a palette name.`);
      return;
    }
    if (!this.paletteNames.has(v)) {
      const known = this.knownPaletteList();
      this.error(path, "palette-unknown-color", `Unknown palette color "${v}". ${known ? `Known: ${known}.` : "Add it to palette."}`);
      return;
    }
    if (this.hasBothPalettes) {
      const missing: string[] = [];
      if (!this.paletteLightKeys.has(v)) missing.push("palette");
      if (!this.paletteDarkKeys.has(v)) missing.push("paletteDark");
      if (missing.length > 0) {
        this.error(
          path,
          "palette-missing-in-mode",
          `Palette color "${v}" is missing from ${missing.join(" and ")}. Add it to both palettes so light and dark mode both resolve it.`,
        );
      }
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

  /** `web.x == null ? "--" : "8.14"` looks live and never changes. */
  checkTypedLive(value: string, path: string): void {
    const typed = /\b((?:web|weather|health)\.[\w.[\]]+)\s*[!=]=\s*null\b[^?]*\?\s*"([^"]*)"\s*:\s*"([^"]*)"\s*\}\}/.exec(value);
    const number = typed && [typed[2], typed[3]].find((part) => /^[-+$€£]?\d[\d.,]*%?$/.test(part));
    if (number) this.warn(path, "typed-live", `"${number}" is typed in, so it stays the same when ${typed[1]} changes. Show the live value itself, worked out from ${typed[1]}.`);
  }

  /** A needle turns about the centre of its own frame, so on a gauge that has to be the centre of the arc. */
  checkNeedle(children: unknown[], path: string): void {
    const at = children.findIndex((c) => isObj(c) && typeof c["rotation"] === "string");
    const needle = children[at];
    const arc = children.find((c) => isObj(c) && c["type"] === "arc");
    if (!isObj(needle) || !isObj(arc) || !isObj(arc["frame"]) || !isObj(arc["center"])) return;
    const shift = (n: Record<string, unknown>, axis: string) => (isObj(n["offset"]) && isNum(n["offset"][axis]) ? n["offset"][axis] as number : 0);
    const { width, height } = arc["frame"];
    const { x, y } = arc["center"];
    if (!isNum(width) || !isNum(height) || !isNum(x) || !isNum(y)) return;
    const off = Math.hypot((x - 0.5) * width + shift(arc, "x"), (y - 0.5) * height + shift(arc, "y"));
    // A bare capsule may be pushed out along its own length; a frame that holds one may not.
    const pushed = Array.isArray(needle["children"]) && (shift(needle, "x") !== 0 || shift(needle, "y") !== 0);
    // In a frame that is not square the arc is squashed, and a needle of one length leaves it.
    // It has to reach the hub: from the top of its frame down to the middle.
    const only = needle["type"] === "vstack" && isObj(needle["frame"]) && needle["frame"]["alignment"] === "top" && Array.isArray(needle["children"]) && needle["children"].length === 1 ? needle["children"][0] : undefined;
    const reach = isObj(only) && isObj(only["frame"]) && isNum(only["frame"]["height"]) ? this.paddingInsets(needle).t + (only["frame"]["height"] as number) + shift(only, "y") : Infinity;
    const short = isObj(needle["frame"]) && isNum(needle["frame"]["height"]) && reach < (needle["frame"]["height"] as number) / 2 - 5;
    if (off > 3 || pushed || short || Math.abs(width - height) > 3) {
      this.warn(`${path}.children[${at}]`, "needle-off-centre", "The needle does not turn about the centre of the arc, or the arc is squashed, so the needle floats beside the gauge. Give the zstack, the arc and the needle's own stack the same square frame, set the arc's center to 0.5, 0.5, use no offset on either, make the needle long enough to reach the middle (top padding plus its length is half the frame), and move the whole zstack if it has to move.");
    }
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
    const least = this.lock ? LOCK_MIN_TEXT_SIZE : MIN_TEXT_SIZE;
    if (size < least) {
      this.error(path, "text-too-small", `Text size ${size} is below the ${least}pt minimum${this.lock ? " for a Lock Screen layout" : ""}.`);
    } else if (size > MAX_TEXT_SIZE) {
      this.error(path, "limit-text-size", `Text size ${size} is above the ${MAX_TEXT_SIZE}pt maximum.`);
    }
  }

  validateNode(node: unknown, path: string, depth: number): void {
    this.nodeCount++;
    if (!this.lock && this.nodeCount > MAX_NODES && !this.nodesReported) {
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
      // ai/logo.ts has already put in every logo it could find.
      if (type === "logo") this.error(path, "schema-bad-value", `No real logo of "${String(node["name"])}" is available. Write the name as text instead, and do not draw a lookalike.`);
      else this.error(`${path}.type`, "schema-bad-value", `Unknown node type "${String(type)}". Known: ${Object.keys(NODE_FIELDS).join(", ")}.`);
      return;
    }
    const allowedFields = new Set(["type", ...COMMON_FIELDS, ...NODE_FIELDS[type]]);
    for (const key of Object.keys(node)) {
      if (!allowedFields.has(key)) this.error(`${path}.${key}`, "schema-unknown-field", `Unknown field "${key}" on a ${type} node.`);
    }
    for (const req of NODE_REQUIRED[type]) {
      if (!(req in node)) this.error(`${path}.${req}`, "schema-missing-field", `A ${type} node requires "${req}".`);
    }

    if (this.lock) this.checkLockNode(node, path, depth === 1);

    // Common modifiers.
    if (node["padding"] !== undefined) this.checkPadding(node["padding"], `${path}.padding`);
    if (node["frame"] !== undefined) this.checkFrame(node["frame"], `${path}.frame`);
    if (node["offset"] !== undefined) this.checkOffset(node["offset"], `${path}.offset`);
    if (typeof node["rotation"] !== "string") this.numField(node, "rotation", path);
    this.numField(node, "opacity", path, 0, 1);
    this.numField(node, "blur", path, 0, MAX_BLUR);
    this.numField(node, "cornerRadius", path, 0, MAX_CORNER_RADIUS);
    this.boolField(node, "clip", path);
    if (node["background"] !== undefined && !(this.lock && (depth === 1 || node["background"] === LOCK_SCREEN_BACKDROP))) this.checkFill(node["background"], `${path}.background`);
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
            if (type === "zstack") this.checkNeedle(children, path);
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
        if (typeof value === "string") this.checkTypedLive(value, `${path}.value`);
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
          else if (key === "ref" && !REF_RE.test(v)) {
            this.error(`${path}.ref`, "schema-bad-value", `image ref "${v}" is not a valid per-user photo asset id.${v.includes("{{") || v.includes("/") ? " A widget cannot load pictures from the web. Remove this image with its frame and let the text use the space. A country's flag is an emoji in a text." : ""}`);
          } else if (key === "ref" && v.startsWith("music-") && v !== `music-${this.musicMode()}`) {
            this.error(`${path}.ref`, "music-cover", this.hasMusic()
              ? `The album cover for this music mode is the ref "music-${this.musicMode()}", not "${v}".`
              : `"${v}" is the album cover of music.latest and needs bindings.music.`);
          } else if (!ASSET_RE.test(v)) this.error(`${path}.${key}`, "schema-bad-value", `image ${key} "${v}" has invalid characters.`);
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
          // A live name such as {{ weather.symbol }} is checked with the expressions.
          else if (name.includes("{{")) break;
          else if (!SYMBOL_RE.test(name)) this.error(`${path}.name`, "schema-bad-value", `Symbol name "${name}" must match lowercase letters, digits, and dots.`);
          else if (!KNOWN_SYMBOLS.includes(name)) {
            this.warn(`${path}.name`, "symbol-unknown", `Symbol "${name}" is not a known SF Symbol, so the iPhone may draw nothing. Use one from the known list.`);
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
        this.enumField(node, "style", path, ["bars", "line"]);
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
      case "button": {
        const label = node["label"];
        const symbol = node["symbol"];
        const hasLabel = typeof label === "string" && label.trim().length > 0;
        const hasSymbol = typeof symbol === "string" && symbol.trim().length > 0;
        if (label !== undefined && typeof label !== "string") {
          this.error(`${path}.label`, "schema-wrong-type", "button label must be a string.");
        }
        if (symbol !== undefined) {
          if (typeof symbol !== "string") {
            this.error(`${path}.symbol`, "schema-wrong-type", "button symbol must be a string.");
          } else if (!SYMBOL_RE.test(symbol)) {
            this.error(`${path}.symbol`, "schema-bad-value", `Symbol name "${symbol}" must match lowercase letters, digits, and dots.`);
          } else if (!KNOWN_SYMBOLS.includes(symbol)) {
            this.warn(`${path}.symbol`, "symbol-unknown", `Symbol "${symbol}" is not a known SF Symbol, so the iPhone may draw nothing. Use one from the known list.`);
          }
        }
        if (!hasLabel && !hasSymbol) {
          this.error(path, "schema-bad-value", "A button needs at least one of label and symbol.");
        }
        this.enumField(node, "action", path, BUTTON_ACTIONS);
        const stateKey = node["stateKey"];
        if (stateKey !== undefined) {
          if (typeof stateKey !== "string") {
            this.error(`${path}.stateKey`, "schema-wrong-type", "stateKey must be a string.");
          } else if (!STATE_KEY_RE.test(stateKey)) {
            this.error(`${path}.stateKey`, "schema-bad-value", `stateKey "${stateKey}" must match [A-Za-z][A-Za-z0-9_]*.`);
          }
        }
        const action = node["action"];
        const isAmountAction = action === "increment" || action === "decrement";
        const isValueAction = action === "set";
        const isKnownAction = isAmountAction || isValueAction || action === "toggle";
        if (node["amount"] !== undefined) {
          if (!isNum(node["amount"])) {
            this.error(`${path}.amount`, "schema-wrong-type", "amount must be a finite number.");
          } else if (isKnownAction && !isAmountAction) {
            this.error(`${path}.amount`, "schema-bad-value", "amount is only allowed with increment and decrement.");
          }
        }
        const hasValue = node["value"] !== undefined;
        if (isValueAction && !hasValue) {
          this.error(`${path}.value`, "schema-missing-field", "A set button requires value.");
        } else if (hasValue && isKnownAction && !isValueAction) {
          this.error(`${path}.value`, "schema-bad-value", "value is only allowed with set.");
        } else if (hasValue) {
          const v = node["value"];
          const ok = typeof v === "boolean" || typeof v === "string" ||
            (typeof v === "number" && Number.isFinite(v));
          if (!ok) this.error(`${path}.value`, "schema-wrong-type", "value must be a number, boolean, or string.");
        }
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
    // Sunrise and sunset are both the horizon, so the two ends sit level: symmetric around the top (270).
    const at = isObj(node["marker"]) ? node["marker"]["at"] : undefined;
    if (typeof at === "string" && at.includes("sun.progress") && Math.abs(start + end - 540) > 6) {
      const half = Math.round(Math.min(90, sweep / 2));
      this.warn(path, "arc-lopsided", `The sun path starts and ends at different heights, so sunrise and sunset are not both on the horizon. Make it even around the top, such as start ${270 - half} and end ${270 + half}, and put the sunrise and sunset labels under its ends.`);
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

  hasHealth(): boolean {
    const b = this.design["bindings"];
    if (!isObj(b) || !isObj(b["health"])) return false;
    const m = b["health"]["metrics"];
    return Array.isArray(m) && m.length > 0;
  }

  webAliases(): string[] | null {
    const b = this.design["bindings"];
    if (!isObj(b) || !isObj(b["web"])) return null;
    const m = b["web"]["mappings"];
    if (!isObj(m)) return null;
    const aliases = Object.keys(m);
    return aliases.length === 0 ? null : aliases;
  }
  hasCalendar(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["calendar"]);
  }

  hasReminders(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["reminders"]);
  }

  hasSun(): boolean {
    const b = this.design["bindings"];
    if (!isObj(b) || !isObj(b["sun"])) return false;
    return isNum(b["sun"]["lat"]) && isNum(b["sun"]["lon"]);
  }

  hasLocation(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["location"]);
  }

  hasContacts(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["contacts"]);
  }

  hasPhotos(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["photos"]);
  }

  hasMotion(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["motion"]);
  }

  hasFocus(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["focus"]);
  }

  musicMode(): unknown {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["music"]) ? b["music"]["mode"] : undefined;
  }

  hasMusic(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["music"]);
  }

  hasHome(): boolean {
    const b = this.design["bindings"];
    return isObj(b) && isObj(b["home"]);
  }

  feedAliases(): string[] | null {
    const b = this.design["bindings"];
    if (!isObj(b) || !isObj(b["feed"])) return null;
    const m = b["feed"]["mappings"];
    if (!isObj(m)) return null;
    const aliases = Object.keys(m);
    return aliases.length === 0 ? null : aliases;
  }

  checkExpr(src: string, path: string, scope: Scope): void {
    for (const issue of staticCheckDetailed(src, scope)) {
      this.error(path, issue.code, issue.message);
    }
  }

  itemFieldsFor(itemsSrc: string, scope: Scope): { fields: string[] | null; nonArray: boolean; count: number; sampleItem: unknown } {
    // Binding arrays are empty in the sample context (no sample events or
    // reminders), so their item fields come from this static table.
    const compact = itemsSrc.replace(/\s+/g, "");
    const staticFields: string[] | null =
      compact === "calendar.events" || compact === "calendar.upcoming" ? ["end", "isAllDay", "location", "start", "title"]
      : compact === "reminders.dueToday" || compact === "reminders.overdue" ? ["dueDate", "title"]
      : compact === "music.items" ? ["album", "artist", "title"]
      : compact === "home.items" ? ["kind", "name", "room", "value"]
      : null;
    let value: unknown = null;
    try {
      const before = this.sampleCtx;
      const ctx: Ctx = scope.inForeach
        ? { ...before, item: scope.itemValue as Value, index: 0 }
        : before;
      value = evaluate(itemsSrc.trim(), ctx);
    } catch {
      return { fields: staticFields, nonArray: false, count: 0, sampleItem: undefined };
    }
    if (value === null || value === undefined) return { fields: staticFields, nonArray: false, count: 0, sampleItem: undefined };
    if (!Array.isArray(value)) return { fields: null, nonArray: true, count: 0, sampleItem: undefined };
    if (value.length === 0) return { fields: staticFields, nonArray: false, count: 0, sampleItem: undefined };
    const keys = new Set<string>();
    let allObjects = true;
    for (const item of value as unknown[]) {
      if (isObj(item)) for (const k of Object.keys(item)) keys.add(k);
      else allObjects = false;
    }
    return { fields: allObjects ? (staticFields ?? [...keys].sort()) : [], nonArray: false, count: (value as unknown[]).length, sampleItem: (value as unknown[])[0] };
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
    if (type === "symbol" && typeof node["name"] === "string" && node["name"].includes("{{")) {
      const parts = extractInterpolations(node["name"]);
      if (parts.length !== 1 || parts[0].unclosed || !/^\{\{[^]*\}\}$/.test(node["name"].trim())) {
        this.error(`${path}.name`, "expr-syntax", "A live symbol name is one {{ expression }} and nothing else, such as {{ weather.symbol }}.");
      } else this.checkExpr(parts[0].expr.trim(), `${path}.name`, scope);
    }
    if (type === "button" && typeof node["label"] === "string") {
      for (const part of extractInterpolations(node["label"] as string)) {
        if (part.unclosed) {
          this.error(`${path}.label`, "expr-syntax", "Unclosed {{ interpolation in button label.");
          break;
        }
        const inner = part.expr.trim();
        if (inner.length === 0) {
          this.error(`${path}.label`, "expr-syntax", "Empty {{ }} interpolation in button label.");
          continue;
        }
        this.checkExpr(inner, `${path}.label`, scope);
      }
    }
    if (type === "ring" && typeof node["progress"] === "string") {
      this.checkExpr(node["progress"], `${path}.progress`, scope);
    }
    if (type === "arc" && isObj(node["marker"]) && typeof node["marker"]["at"] === "string") {
      this.checkExpr(node["marker"]["at"], `${path}.marker.at`, scope);
    }
    if (typeof node["rotation"] === "string") this.checkExpr(node["rotation"], `${path}.rotation`, scope);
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
    // A button's own fill picks its label color (buttonLabelColor in render.ts).
    // Without one the label is plain black or white on whatever is behind it.
    if (node["type"] === "button" && !this.bgColors(node["background"], appearance).some((c) => c.a >= 0.5)) {
      const label = parseHex(appearance === "dark" ? "#FFFFFF" : "#000000")!;
      if (this.bgColors(effBg, appearance).length > 0 && contrastRatio(label, this.worstBg(effBg, appearance, label)) < 3) {
        this.warn(path, "contrast-low", `The button label is ${appearance === "dark" ? "white" : "black"} in ${appearance} mode and hard to read here. Give the button its own solid background.`);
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

  textMetrics(node: { [k: string]: unknown }, ctx: Ctx = this.sampleCtx): { text: string; size: number; factor: number; tracking: number } | undefined {
    const font = node["font"];
    if (!isObj(font) || !isNum(font["size"])) return;
    const size = font["size"] as number;
    if (typeof node["value"] !== "string") return;
    let text = "";
    try {
      text = interpolate(node["value"], ctx);
    } catch {
      return;
    }
    if (node["uppercase"] === true) text = text.toUpperCase();
    let factor = fontWidth(font);
    // Capitals are wider.
    if (/\p{Lu}/u.test(text) && !/\p{Ll}/u.test(text.replace(/\{\{.*?\}\}/g, ""))) factor += 0.08;
    // Chinese, Japanese and Korean characters are about as wide as they are high.
    const wide = text.match(/[\u1100-\u11ff\u3040-\u30ff\u3130-\u318f\u3400-\u9fff\uac00-\ud7af\uff00-\uffef]/g)?.length ?? 0;
    if (wide > 0) factor += (0.95 - factor) * wide / [...text].length;
    const tracking = isNum(node["tracking"]) ? (node["tracking"] as number) : 0;
    return { text, size, factor, tracking };
  }

  checkTextOverflow(node: { [k: string]: unknown }, path: string, availW: number, canvasH: number): void {
    // The live value can be longer than the stand-in, so the longer one counts.
    const metrics = [this.textMetrics(node), this.textMetrics(node, this.liveCtx), this.textMetrics(node, this.phoneCtx)].filter((m) => m !== undefined)
      .sort((a, b) => b.text.length * b.factor - a.text.length * a.factor)[0];
    if (metrics === undefined) return;
    const { text, size, tracking } = metrics;
    // The estimate is on the wide side, and a list is only sent back for text that is surely cut.
    const factor = metrics.factor * (this.row === undefined ? 1 : 0.9);
    const lines = this.wrapLines(text, size, factor, tracking, availW);
    if (this.row !== undefined) {
      if ([...text].length > 24) return;
      if (lines > 1 && !/\s/.test(text.trim())) {
        this.warn(path, "text-overflow", `"${text}" is one word and breaks over ${lines} lines at ${availW.toFixed(0)}pt wide. Give it a fixed width that holds it, lineLimit 1, and make the row wider.`);
        return;
      }
    }
    const lineLimit = isNum(node["lineLimit"]) ? (node["lineLimit"] as number) : null;
    const scaleFactor = isNum(node["minimumScaleFactor"]) ? (node["minimumScaleFactor"] as number) : null;
    if (lineLimit !== null) {
      if (lines > lineLimit) {
        if (scaleFactor !== null && availW > 0) {
          const charW = size * factor + tracking * size;
          const totalW = [...text.replace(/\n/g, " ")].length * charW;
          const neededScale = (lineLimit * availW) / totalW;
          if (neededScale >= scaleFactor) {
            // Shrinking to fit must not end in text nobody can read.
            if (size < 14 && size * neededScale < MIN_READABLE) this.warn(path, "text-overflow", `This text only fits when it shrinks to about ${(size * neededScale).toFixed(0)}pt, too small to read. Show fewer words or fewer rows at a readable size.`);
            return;
          }
        }
        this.warn(path, "text-overflow", `Estimated text needs ${lines} lines but lineLimit is ${lineLimit} at ${availW.toFixed(0)}pt wide.`);
      }
      return;
    }
    // A fixed height shows only the lines that fit in it, and the rest is cut off.
    const frame = node["frame"];
    if (isObj(frame) && isNum(frame["height"])) {
      const fit = Math.max(1, Math.floor(frame["height"] / (size * 1.15)));
      if (lines > fit) this.warn(path, "text-overflow", `Estimated text needs ${lines} lines at ${availW.toFixed(0)}pt wide, but its ${frame["height"]}pt frame height shows ${fit}. Widen the frame or shorten the text.`);
      return;
    }
    const estHeight = lines * size * 1.25;
    if (estHeight > canvasH) {
      this.warn(path, "text-overflow", `Estimated text height ${estHeight.toFixed(0)}pt exceeds the ${canvasH}pt canvas height.`);
    }
  }

  /** All-day events have no clock time, and a count read without access is not a real zero. */
  checkPhoneClaims(node: unknown, path: string, guards = "", events = false): void {
    if (!isObj(node)) return;
    const own = guards + (typeof node["if"] === "string" ? ` ${node["if"]}` : "");
    const value = node["value"];
    if (node["type"] === "text" && typeof value === "string") {
      const seen = `${own} ${value}`;
      const timed = /dateFormat\(\s*(item|calendar\.next)\.(?:start|end)\s*,\s*"[^"]*(?:h|HH)[^"]*"/.exec(value);
      if (timed && (events || timed[1] !== "item") && !seen.includes("isAllDay")) {
        this.warn(path, "all-day-time", `An all-day event would read 12:00 AM. Write ${timed[1]}.isAllDay ? "All day" : the time, and keep the weekday or date beside it.`);
      }
      const counts = /\breminders\.(?:openCount|dueTodayCount|overdueCount)\b|\bcalendar\.todayCount\b|\{\{\s*len\(\s*(?:reminders|calendar)\.\w+\s*\)\s*\}\}/.test(value);
      // "Nothing due today" under len(reminders.dueToday) == 0 is the same claim in words.
      const empty = /(?:len\(\s*(?:reminders|calendar)\.\w+\s*\)|\b(?:reminders|calendar)\.\w+Count)\s*(?:==\s*0|<\s*1)|!\s*len\(\s*(?:reminders|calendar)\./.test(seen);
      // Allowed but empty is common: no birthdays saved, a free week, no music yet.
      const single = /\b(calendar\.next|contacts\.next|music\.latest)\.\w+/.exec(value)?.[1];
      if (single && !/\bnext\.\w+\s*[!=]=\s*null|\blatest(?:\.\w+)?\s*[!=]=\s*null|len\(|Count\s*[<>=!]/.test(seen)) {
        const field = single.startsWith("contacts") ? "name" : "title";
        this.warn(path, "empty-not-handled", `The fields of ${single} are null when access is allowed but there is nothing to show, so this leaves a blank or half a sentence. Show it only when ${single}.${field} != null, and in the other case say it plainly, such as "No birthdays saved".${single.endsWith("next") ? ` Test the field: ${single} itself is never null.` : ""}`);
      }
      if (/music\.status\s*==\s*"ok"\s*\?[^:]*:\s*"[^"]*\b(?:nothing|no)\b/i.test(value) || (/music\.status\s*!=\s*"ok"/.test(own) && /\b(?:nothing|no)\b/i.test(value))) {
        this.warn(path, "count-without-access", 'music.status is not "ok" when access is missing, so nobody knows what was played. Say "Allow Music in Sill" there. Say that nothing was played only when the status is "ok" and len(music.items) is 0.');
      }
      if ((counts || empty) && !/\.(?:hasAccess|status)\b|(?:Count|\))\s*>\s*\d/.test(seen)) {
        this.warn(path, "count-without-access", "Without access the lists are empty and the counts are 0, so this reads as a real answer. Show it only when hasAccess is true, with an if or a ?: in the text, and say what to allow when it is false.");
      }
    }
    if (Array.isArray(node["children"])) node["children"].forEach((c, i) => this.checkPhoneClaims(c, `${path}.children[${i}]`, own, events));
    if (isObj(node["child"])) this.checkPhoneClaims(node["child"], `${path}.child`, own, events || String(node["items"]).includes("calendar."));
  }

  /** A daily forecast starts at today, so position 3 is Saturday only on a Wednesday. */
  checkFixedDays(layouts: unknown): void {
    const bindings = this.design["bindings"];
    const mappings = isObj(bindings) && isObj(bindings["web"]) ? bindings["web"]["mappings"] : undefined;
    if (!isObj(mappings)) return;
    const day = "sat(?:urday)?|sun(?:day)?|mon(?:day)?|tue(?:s|sday)?|wed(?:nesday)?|thu(?:rs|rsday)?|fri(?:day)?";
    const typed: string[] = [];
    const walk = (node: unknown): void => {
      if (Array.isArray(node)) node.forEach(walk);
      else if (isObj(node)) {
        if (node["type"] === "text" && typeof node["value"] === "string") typed.push(node["value"].replace(/\{\{.*?\}\}/g, ""));
        Object.values(node).forEach(walk);
      }
    };
    walk(layouts);
    const named = new RegExp(`\\b(?:weekend|${day})\\b`, "i").test(typed.join("\n"));
    const source = JSON.stringify(layouts);
    for (const [alias, path] of Object.entries(mappings)) {
      if (typeof path !== "string" || !/\bdaily\b/.test(path)) continue;
      const fixed = /\[[1-9]\d*\]/.test(path) || new RegExp(`\\bweb\\.${alias}\\[\\s*[1-9]\\d*\\s*\\]`).test(source);
      if (!fixed || (!named && !new RegExp(`^(?:${day})(?=[A-Z_\\d]|$)`).test(alias))) continue;
      this.warn(`bindings.web.mappings.${alias}`, "fixed-day", `A fixed position in the daily list counts from today, so tomorrow it is a different weekday. Map the whole lists and work the position out. With "daily.time" mapped as times, Saturday is [(14 - date.weekday) % 7 - daysUntil(web.times[0])] and Sunday is [(15 - date.weekday) % 7 - daysUntil(web.times[0])]. Use that in place of every fixed number, for example web.highs[(14 - date.weekday) % 7 - daysUntil(web.times[0])].`);
      return;
    }
  }

  /** A state key no button sets stays empty forever, like a timer that never runs. */
  checkStateWriters(layouts: { [k: string]: unknown }): void {
    const written = new Set<string>();
    const read = new Map<string, string>();
    const walk = (value: unknown, path: string): void => {
      if (typeof value === "string") {
        const keys = [...value.matchAll(/\bstate\.([A-Za-z]\w*)/g)].map((m) => m[1]);
        for (const key of keys) if (!read.has(key)) read.set(key, path);
        const daily = keys.find((key) => !/(Today|ChangedAt)$/.test(key));
        if (daily !== undefined && /\btoday\b/i.test(value.replace(/\{\{.*?\}\}/g, ""))) {
          this.warn(path, "state-not-daily", `The text says today, but state.${daily} never starts over. Rename the key to ${daily}Today here and in its buttons: a key ending in Today starts empty each day.`);
        }
      } else if (Array.isArray(value)) value.forEach((v, i) => walk(v, `${path}[${i}]`));
      else if (isObj(value)) {
        if (value["type"] === "button" && typeof value["stateKey"] === "string") written.add(value["stateKey"]);
        for (const [k, v] of Object.entries(value)) walk(v, `${path}.${k}`);
      }
    };
    walk(layouts, "layouts");
    for (const [key, path] of read) {
      if (written.has(key) || written.has(key.replace(/ChangedAt$/, ""))) continue;
      this.warn(path, "state-never-set", `No button sets state.${key}, so it is always empty. A widget runs no code: nothing ticks, counts down or changes by itself. Remove it, or show only what a tap records, such as a count, a chosen value, or state.<key>ChangedAt as the start time.`);
    }
  }

  /**
   * The least height a node needs, from text, fixed frames and spacing. Text
   * in a row counts as if it had the whole row, and pictures without a frame
   * count as nothing, so this errs on the low side.
   */
  leastHeight(node: unknown, availW: number, ctx: Ctx): number | null {
    if (!isObj(node)) return null;
    try {
      if (typeof node["if"] === "string" && !isTruthy(evaluate(node["if"], ctx))) return null;
    } catch { /* A broken condition is reported elsewhere. */ }
    const frame = isObj(node["frame"]) ? node["frame"] : {};
    if (isNum(frame["height"])) return frame["height"];
    const inner = this.innerWidth(node, availW);
    const heights = (children: unknown[], c: Ctx): number[] => children.flatMap((child) => {
      if (isObj(child) && child["type"] === "foreach") {
        let items: unknown;
        try {
          if (typeof child["if"] === "string" && !isTruthy(evaluate(child["if"], c))) return [];
          items = evaluate(String(child["items"]), c);
        } catch { return []; }
        return !Array.isArray(items) ? [] : items.slice(0, MAX_LIST_ITEMS).flatMap((item, index) =>
          heights([child["child"]], { ...c, item: item as Value, index }));
      }
      return this.leastHeight(child, inner, c) ?? [];
    });
    const children = Array.isArray(node["children"]) ? node["children"] : [];
    const spacing = isNum(node["spacing"]) ? node["spacing"] : 0;
    let height = 0;
    switch (node["type"]) {
      case "vstack": {
        const all = heights(children, ctx);
        height = all.reduce((sum, h) => sum + h, 0) + spacing * Math.max(0, all.length - 1);
        break;
      }
      case "zstack":
        // A picture layer may be larger than the widget on purpose.
        height = Math.max(0, ...heights(children.filter((c) => isObj(c) && ["vstack", "hstack", "text", "ring", "button", "bars", "symbol"].includes(String(c["type"]))), ctx));
        break;
      case "hstack":
        height = Math.max(0, ...heights(children, ctx));
        break;
      case "spacer":
        height = isNum(node["minLength"]) ? node["minLength"] : 0;
        break;
      case "button":
        // The label is 13 pt, see buttonView in WidgetView.swift.
        height = 13 * 1.19;
        break;
      case "divider":
        height = 1;
        break;
      case "text": {
        const metrics = this.textMetrics(node, ctx);
        if (metrics === undefined) break;
        const limit = isNum(node["lineLimit"]) ? node["lineLimit"] : Number.POSITIVE_INFINITY;
        height = Math.min(limit, this.wrapLines(metrics.text, metrics.size, metrics.factor * 0.9, metrics.tracking, Math.max(inner, 1))) * metrics.size * 1.19;
        break;
      }
    }
    const insets = this.paddingInsets(node);
    height += insets.t + insets.b;
    return isNum(frame["minHeight"]) ? Math.max(height, frame["minHeight"]) : height;
  }

  /** The width a node cannot go under: exact and minimum frames plus the gaps between them. Text counts as nothing, because it can wrap. */
  leastWidth(node: unknown): number {
    if (!isObj(node)) return 0;
    const frame = isObj(node["frame"]) ? node["frame"] : {};
    if (isNum(frame["width"])) return frame["width"];
    const insets = this.paddingInsets(node);
    const children = Array.isArray(node["children"]) ? node["children"].filter((c) => isObj(c) && c["if"] === undefined) : [];
    const spacing = isNum(node["spacing"]) ? node["spacing"] : 0;
    let width = 0;
    if (node["type"] === "hstack") {
      // Two or more parts with an if are alternatives, such as a full and an empty dot: one of them shows.
      const either = (Array.isArray(node["children"]) ? node["children"] : []).filter((c) => isObj(c) && c["if"] !== undefined).map((c) => this.leastWidth(c));
      if (either.length > 1) width = Math.min(...either) + (children.length > 0 ? spacing : 0);
      width += children.reduce<number>((sum, c) => sum + this.leastWidth(c), 0) + spacing * Math.max(0, children.length - 1);
    } else if (node["type"] === "vstack") {
      // One above the other, so a part with an if is cut off whenever it does show.
      width = Math.max(0, ...(Array.isArray(node["children"]) ? node["children"] : []).map((c) => this.leastWidth(c)));
    } else if (node["type"] === "foreach") {
      width = this.leastWidth(node["child"]);
    } else if (node["type"] === "button") {
      const word = typeof node["label"] === "string" && !node["label"].includes("{{") ? Math.max(0, ...node["label"].split(/\s+/).map((part) => part.length)) : 0;
      width = word * 13 * 0.55 + (node["symbol"] === undefined ? 0 : word > 0 ? 19 : 15);
    } else if (node["type"] === "spacer" && isNum(node["minLength"])) {
      width = node["minLength"];
    }
    return Math.max(width + insets.l + insets.r, isNum(frame["minWidth"]) ? frame["minWidth"] : 0);
  }

  checkWidth(node: unknown, path: string, size: WidgetSize): void {
    const { w } = CANVAS[size];
    const needed = this.leastWidth(node);
    if (needed > w + 1) {
      this.warn(path, "content-too-wide", `The fixed widths, gaps and padding add up to ${needed.toFixed(0)}pt and the ${size} size is ${w}pt wide, so both sides are cut off. Make the fixed frames about ${Math.ceil(needed - w)}pt narrower in total.`);
      return;
    }
    // A column with its own width spills over its neighbours in the same way.
    const walk = (part: unknown, at: string): void => {
      if (!isObj(part)) return;
      const frame = part["frame"];
      if ((part["type"] === "vstack" || part["type"] === "hstack") && isObj(frame) && isNum(frame["width"])) {
        const inside = this.leastWidth({ ...part, frame: undefined });
        if (inside > frame["width"] + 4) {
          this.warn(at, "content-too-wide", `The fixed widths, gaps and padding in here add up to ${inside.toFixed(0)}pt and this ${part["type"]} is ${frame["width"]}pt wide, so its content is cut off or covers what is beside it. Make the frames inside narrower, or this one wider.`);
          return;
        }
      }
      if (Array.isArray(part["children"])) part["children"].forEach((c, i) => walk(c, `${at}.children[${i}]`));
      if (part["child"] !== undefined) walk(part["child"], `${at}.child`);
    };
    walk(node, path);
  }

  checkHeight(node: unknown, path: string, size: WidgetSize): void {
    const { w, h } = CANVAS[size];
    const needed = Math.max(this.leastHeight(node, w, this.liveCtx) ?? 0, this.leastHeight(node, w, this.phoneCtx) ?? 0);
    if (needed > h + 1) {
      this.warn(path, "content-too-tall", `The content needs about ${needed.toFixed(0)}pt of height and the ${size} size has ${h}pt, so the top and bottom are cut off. Remove about ${Math.ceil(needed - h)}pt and no more: tighten spacing and padding first, then show one row less and count it in the "N more" line. Keep the header and the hero.`);
    }
  }

  /** With the real values at hand, a text that still reads nothing is broken, such as "$" with no price. */
  checkBlankLive(node: unknown, path: string, ctx: Ctx): void {
    if (!isObj(node)) return;
    if (typeof node["if"] === "string" && !isTruthy(evaluate(node["if"], ctx))) return;
    if (node["type"] === "foreach") {
      const items = evaluate(String(node["items"]), ctx);
      if (Array.isArray(items) && items.length > 0) this.checkBlankLive(node["child"], `${path}.child`, { ...ctx, item: items[0], index: 0 });
      return;
    }
    if (node["type"] === "text" && typeof node["value"] === "string") {
      const blank = extractInterpolations(node["value"]).find((part) => !part.unclosed && /\b(?:web\.|item\b)/.test(part.expr) && evaluate(part.expr.trim(), ctx) === null);
      if (blank) this.warn(`${path}.value`, "live-value-blank", `With the real data this shows nothing: {{ ${blank.expr.trim().slice(0, 120)} }}. The path is wrong, or the value is text and not a number, so format and maths do not work on it. Show such a value as it is.`);
    }
    if (node["type"] === "bars" && typeof node["values"] === "string" && /\b(?:web\.|item\b)/.test(node["values"])) {
      const rows = evaluate(node["values"], ctx);
      const drawn = Array.isArray(rows) ? rows.map(chartValue).filter((v) => v !== null).length : 0;
      if (drawn < 2) this.warn(`${path}.values`, "live-value-blank", `With the real data this chart draws nothing: ${node["values"].slice(0, 120)} is ${Array.isArray(rows) ? `a list of ${JSON.stringify(rows[0] ?? null).slice(0, 80)}` : "not a list"}. A chart needs a list of numbers, of [time, value] pairs, or of rows that hold one number. From rows with more, map one column: the path of the list plus [].FIELD, such as s1.rates[].USD.`);
    }
    if (Array.isArray(node["children"])) node["children"].forEach((child, i) => this.checkBlankLive(child, `${path}.children[${i}]`, ctx));
    for (const key of ["child", "overlay"]) this.checkBlankLive(node[key], `${path}.${key}`, ctx);
  }

  /** moon.fill is always a crescent, so beside "Full Moon" it is wrong most nights. */
  checkMoonPhase(layout: unknown, path: string): void {
    const text = JSON.stringify(layout);
    if (!/"name":"moon\.(?:stars\.)?fill"/.test(text) || text.includes("moonphase.")) return;
    if (!/moon ?phase|illuminat|fracillum|curphase|(?:wax|wan)ing/i.test(`${JSON.stringify(this.design["bindings"] ?? "")} ${String(this.design["name"])} ${text}`)) return;
    this.warn(path, "moon-fixed", `moon.fill is a crescent on every night. Pick the drawing from the phase, as one live symbol name: {{ web.phase == "Full Moon" ? "moonphase.full.moon" : web.phase == "New Moon" ? "moonphase.new.moon" : web.phase == "Waxing Crescent" ? "moonphase.waxing.crescent" : web.phase == "First Quarter" ? "moonphase.first.quarter" : web.phase == "Waxing Gibbous" ? "moonphase.waxing.gibbous" : web.phase == "Waning Gibbous" ? "moonphase.waning.gibbous" : web.phase == "Last Quarter" ? "moonphase.last.quarter" : "moonphase.waning.crescent" }}, with the path and phase names this widget has.`);
  }

  /** dateFormat gives the user's local time, so a zone written after it is wrong. */
  checkZoneLabel(node: unknown, path: string): void {
    if (typeof node === "string") {
      if (/dateFormat\((?:(?!"UTC"|"[A-Z]\w+\/|\}\}).)*\}\}\s*\(?(UTC|GMT)\b/.test(node)) {
        this.warn(path, "zone-label", "dateFormat already shows the user's local time. Remove the UTC or GMT label.");
      }
    } else if (Array.isArray(node)) node.forEach((n, i) => this.checkZoneLabel(n, `${path}[${i}]`));
    else if (isObj(node)) for (const [k, v] of Object.entries(node)) this.checkZoneLabel(v, `${path}.${k}`);
  }

  /** "The next race" read from a fixed place in a list, or a typed date, never moves on to the one after. */
  checkFixedNext(layout: unknown, path: string): void {
    const text = JSON.stringify(layout);
    const row = /\bweb\.([\w.]+)\[\d+\]\.\w+/.exec(text);
    // A trip countdown beside today's price is fine. Only "next ..." has to move on.
    if (!/\b(?:next|upcoming)\b/i.test(`${String(this.design["name"])} ${text.replace(/\{\{.*?\}\}/g, "")}`)) return;
    if (!row || !/(?:daysUntil\((?:\\"\d{4}-|web\.[\w.]+\[\d+\])|\bcountdown\.\w)/.test(text)) return;
    this.warn(path, "fixed-next", `This reads one fixed row, so once that day is over it is stuck. Use upcoming(web.${row[1]}, "<date field>") for every value: upcoming(web.${row[1]}, "<date field>").<name field> and daysUntil(upcoming(web.${row[1]}, "<date field>").<date field>). If the list mixes in other items, name them as a third argument: upcoming(list, "date", "practice, qualifying, sprint"). Say something in words when upcoming(...) is null, and drop bindings.countdown.`);
  }

  /** countdown.days counts 24 hour spans, so with no hours beside it the number is one less than people count. */
  checkCountdownDays(layout: unknown, path: string): void {
    const text = JSON.stringify(layout);
    if (!/countdown\.days\b/.test(text) || /countdown\.(hours|totalHours)\b/.test(text)) return;
    const bindings = this.design["bindings"];
    const target = isObj(bindings) && isObj(bindings["countdown"]) ? bindings["countdown"]["target"] : undefined;
    const day = typeof target === "string" ? /^\d{4}-\d{2}-\d{2}/.exec(target)?.[0] : undefined;
    if (day === undefined) return;
    this.warn(path, "countdown-days", `countdown.days drops the part of a day that is left, so on its own it shows one day too few. Use daysUntil("${day}") everywhere in this size instead of countdown.days, and show words instead of a number once it is 0 or less.`);
  }

  /** The first rows of a list with their own values. Only short text counts: a long headline may end in dots. */
  walkRows(list: { [k: string]: unknown }, path: string, availW: number, canvasH: number): void {
    const before = [this.sampleCtx, this.liveCtx, this.phoneCtx], had = this.warnings.length;
    if (this.row !== undefined) return;
    let items: unknown;
    try { items = evaluate(String(list["items"]), this.phoneCtx); } catch { return; }
    if (!Array.isArray(items)) return;
    for (const [index, item] of items.slice(0, 5).entries()) {
      const ctx: Ctx = { ...before[2], item: item as Value, index };
      this.sampleCtx = this.liveCtx = this.phoneCtx = this.row = ctx;
      try {
        const child = list["child"];
        if (isObj(child) && typeof child["if"] === "string" && !isTruthy(evaluate(child["if"], ctx))) continue;
        this.walkOverflow(child, `${path}.child`, availW, canvasH);
      } catch { /* A broken condition is reported elsewhere. */ } finally {
        [this.sampleCtx, this.liveCtx, this.phoneCtx] = before;
        this.row = undefined;
      }
      if (this.warnings.length > had) return;
    }
  }

  walkOverflow(node: unknown, path: string, availW: number, canvasH: number): void {
    if (!isObj(node)) return;
    try {
      if (this.row !== undefined && typeof node["if"] === "string" && !isTruthy(evaluate(node["if"], this.row))) return;
    } catch { /* A broken condition is reported elsewhere. */ }
    const type = node["type"];
    const inner = this.innerWidth(node, availW);
    if (type === "text") this.checkTextOverflow(node, path, inner, canvasH);
    if ((type === "vstack" || type === "zstack") && Array.isArray(node["children"])) {
      node["children"].forEach((c, i) => this.walkOverflow(c, `${path}.children[${i}]`, inner, canvasH));
    } else if (type === "hstack" && Array.isArray(node["children"])) {
      const children = node["children"] as unknown[];
      const spacing = isNum(node["spacing"]) ? (node["spacing"] as number) : 0;
      const fixedWidths = children.map((child) => this.fixedWidth(child));
      // Children with an if are usually alternatives, such as one icon per
      // weather, so only the widest of them takes room.
      const optional = children.map((child) => isObj(child) && typeof child["if"] === "string");
      const fixed = fixedWidths.reduce<number>((sum, width, i) => sum + (optional[i] ? 0 : width ?? 0), 0)
        + Math.max(0, ...fixedWidths.map((width, i) => optional[i] ? width ?? 0 : 0));
      const flexible = fixedWidths.filter((width) => width === null).length;
      const shown = children.length - Math.max(0, optional.filter(Boolean).length - 1);
      const spacingTotal = spacing * Math.max(0, shown - 1);
      const available = Math.max(0, inner - fixed - spacingTotal);
      const flexW = flexible > 0 ? available / flexible : inner;
      // Unframed one-line labels can take their intrinsic widths when the
      // row has space for all of them. Preserve the general estimate otherwise.
      const labelWidths = children.map((child, i) => {
        if (fixedWidths[i] !== null) return 0;
        if (!isObj(child) || child["type"] !== "text" || (this.row === undefined && (child["lineLimit"] !== 1 || child["frame"] !== undefined))) return null;
        if (this.row !== undefined && typeof child["if"] === "string" && !isTruthy(evaluate(child["if"], this.row))) return 0;
        const metrics = this.textMetrics(child);
        if (!metrics || metrics.text.includes("\n")) return null;
        const { text, size, factor, tracking } = metrics;
        const insets = this.paddingInsets(child);
        return [...text].length * size * (factor * (this.row === undefined ? 1 : 0.9) + tracking) + insets.l + insets.r;
      });
      const totalLabels = labelWidths.reduce<number>((sum, width) => sum + (width ?? 0), 0);
      const labelsFit = !labelWidths.includes(null) && totalLabels <= available;
      children.forEach((child, i) => {
        const width = labelsFit ? available - totalLabels + (labelWidths[i] ?? 0) : flexW;
        this.walkOverflow(child, `${path}.children[${i}]`, fixedWidths[i] ?? width, canvasH);
      });
    } else if (type === "foreach") {
      if (node["child"] !== undefined) {
        this.walkOverflow(node["child"], `${path}.child`, inner, canvasH);
        this.walkRows(node, path, inner, canvasH);
      }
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
    for (const size of WIDGET_SIZES) {
      if (layouts[size] !== undefined) this.collectUsedColors(layouts[size], used);
    }
    if (used.size === 0) return;
    const first = WIDGET_SIZES.find((s) => layouts[s] !== undefined) ?? "small";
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
      hasHealth: this.hasHealth(),
      webAliases: this.webAliases(),
      hasCalendar: this.hasCalendar(),
      hasReminders: this.hasReminders(),
      hasSun: this.hasSun(),
      hasLocation: this.hasLocation(),
      hasContacts: this.hasContacts(),
      hasPhotos: this.hasPhotos(),
      hasMotion: this.hasMotion(),
      hasFocus: this.hasFocus(),
      hasMusic: this.hasMusic(),
      hasHome: this.hasHome(),
      feedAliases: this.feedAliases(),
      itemFields: null,
    };
    for (const size of LAYOUT_SIZES) {
      const node = layouts[size];
      if (node === undefined) continue;
      this.walkExpressions(node, `layouts.${size}`, baseScope);
      if (!isLockScreenSize(size)) {
        this.walkContrast(node, `layouts.${size}`, undefined, "light");
        this.walkContrast(node, `layouts.${size}`, undefined, "dark");
      }
      this.walkOverflow(node, `layouts.${size}`, CANVAS[size].w, CANVAS[size].h);
      this.checkHeight(node, `layouts.${size}`, size);
      this.checkWidth(node, `layouts.${size}`, size);
      this.checkCountdownDays(node, `layouts.${size}`);
      if (this.liveCtx !== this.sampleCtx) this.checkBlankLive(node, `layouts.${size}`, this.liveCtx);
      this.checkFixedNext(node, `layouts.${size}`);
      this.checkMoonPhase(node, `layouts.${size}`);
      this.checkPhoneClaims(node, `layouts.${size}`);
      this.checkSceneStripes(node, `layouts.${size}`);
    }
    this.checkAppearanceSame(layouts);
    this.checkStateWriters(layouts);
    this.checkZoneLabel(layouts, "layouts");
    this.checkFixedDays(layouts);
    // Image byte and dimension caps cannot be proved from a design
    // alone (rule 10). They are enforced when the app stores a per-user
    // photo ref (JPEG, at most 1600px longest side and MAX_IMAGE_BYTES).
    return { ok: this.errors.length === 0, errors: this.errors, warnings: this.warnings };
  }
}

/** `web` holds live values by alias, so lists are measured at their real length. */
export function check(design: unknown, opts?: { now?: Date; web?: { [alias: string]: unknown } }): CheckResult {
  const now = opts?.now ?? new Date("2026-12-10T09:30:00Z");
  if (!isObj(design)) {
    return {
      ok: false,
      errors: [{ path: "$", code: "schema-wrong-type", message: "Design must be a JSON object." }],
      warnings: [],
    };
  }
  return new Checker(design, now, opts?.web as { [alias: string]: Value } | undefined).run();
}

export function formatIssues(result: CheckResult): string {
  if (result.errors.length === 0) return "No errors.";
  return result.errors
    .map((e, i) => `${i + 1}. [${e.code}] at ${e.path}: ${e.message}`)
    .join("\n");
}
