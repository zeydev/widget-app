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

import { buildContext } from "./context.ts";
import { evaluate, extractInterpolations, interpolate, staticCheckDetailed } from "./expr.ts";
import type { Ctx, Scope, Value } from "./expr.ts";
import { KNOWN_SYMBOL_NAMES } from "./symbols.ts";
import {
  MAX_BLUR, MAX_CHILDREN, MAX_CORNER_RADIUS, MAX_DATA_ITEMS, MAX_DATA_KEYS,
  MAX_DEPTH, MAX_GRADIENT_STOPS, MAX_LIST_ITEMS, MAX_NODES,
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
  gradient: ["gradient"],
  spacer: ["minLength"],
  ring: ["progress", "lineWidth", "color", "track"],
  bars: ["values", "color", "highlightIndex", "gap", "radius"],
  divider: ["color"],
  button: ["label", "symbol", "action", "stateKey", "amount", "value"],
};
const NODE_REQUIRED: { [k: string]: string[] } = {
  vstack: ["children"], hstack: ["children"], zstack: ["children"],
  foreach: ["items", "child"], text: ["value", "font"], image: [],
  symbol: ["name"], shape: ["shape"], path: ["commands"],
  gradient: ["gradient"], spacer: [], ring: ["progress"],
  bars: ["values"], divider: [], button: ["action", "stateKey"],
};

const FRAME_ALIGNMENTS = ["leading", "center", "trailing", "top", "bottom", "topLeading", "topTrailing", "bottomLeading", "bottomTrailing"];
const FONT_WEIGHTS = ["ultraLight", "thin", "light", "regular", "medium", "semibold", "bold", "heavy", "black"];
const FONT_DESIGNS = ["default", "rounded", "serif", "monospaced"];
const HEX_RE = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/;
const NAME_RE = /^[A-Za-z][A-Za-z0-9_-]*$/;
const ASSET_RE = /^[A-Za-z0-9][A-Za-z0-9._-]*$/;
const REF_RE = /^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$/;
const SYMBOL_RE = /^[a-z0-9][a-z0-9.]*$/;
const WEB_ALIAS_RE = /^[A-Za-z][A-Za-z0-9_]{0,31}$/;
// One dot-segment of a web JSON path: an identifier plus zero or more
// bracket indexes like [0]. Anchored, so a leading bracket, dot, or digit,
// an empty segment, or a malformed bracket all fail the segment.
const WEB_PATH_SEGMENT_RE = /^[A-Za-z_][A-Za-z0-9_]*(?:\[\d+\])*$/;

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
function isPrivateLiteralHostname(hostname: string): boolean {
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
    this.warnings.push({ path, code, message });
  }

  resolveColor(value: string, depth = 0): Rgb | null {
    if (depth > 6) return null;
    const hex = parseHex(value);
    if (hex) return hex;
    const next = this.paletteLight[value] ?? this.paletteDark[value];
    if (typeof next !== "string") return null;
    return this.resolveColor(next, depth + 1);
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
      if (key !== "countdown" && key !== "weather" && key !== "health" && key !== "web" && key !== "calendar" && key !== "reminders") this.error(`bindings.${key}`, "schema-unknown-field", `Unknown bindings field "${key}". Only countdown, weather, health, web, calendar and reminders exist.`);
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
          if (key !== "place" && key !== "latitude" && key !== "longitude" && key !== "units") {
            this.error(`bindings.weather.${key}`, "schema-unknown-field", `Unknown weather binding field "${key}".`);
          }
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
            if (item !== "steps" && item !== "distance" && item !== "sleep") {
              this.error("bindings.health.metrics", "schema-bad-value", `health metrics value "${item}" is not valid. Known: steps, distance, sleep.`);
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
                  if (n["type"] === "shape" || n["type"] === "path" || n["type"] === "ring" || n["type"] === "bars") hasShape = true;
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
          else if (key === "ref" && !REF_RE.test(v)) {
            this.error(`${path}.ref`, "schema-bad-value", `image ref "${v}" is not a valid per-user photo asset id.`);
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
        if (node["stroke"] !== undefined) this.checkColorValue(node["stroke"], `${path}.stroke`);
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
        if (node["stroke"] !== undefined) this.checkColorValue(node["stroke"], `${path}.stroke`);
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
            this.warn(`${path}.symbol`, "symbol-unknown", `Symbol "${symbol}" is not in the known fallback map. The Swift renderer may still find it.`);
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
    }

    if (node["overlay"] !== undefined) {
      this.validateNode(node["overlay"], `${path}.overlay`, depth + 1);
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
      compact === "calendar.events" ? ["end", "isAllDay", "location", "start", "title"]
      : compact === "reminders.dueToday" || compact === "reminders.overdue" ? ["dueDate", "title"]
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

  bgColor(fill: unknown): Rgb | null {
    if (typeof fill === "string") return this.resolveColor(fill);
    if (isObj(fill) && Array.isArray(fill["stops"]) && fill["stops"].length > 0) {
      const first = fill["stops"][0];
      if (isObj(first) && typeof first["color"] === "string") return this.resolveColor(first["color"]);
    }
    return null;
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

  walkContrast(node: unknown, path: string, inheritedBg: unknown): void {
    if (!isObj(node)) return;
    const effBg: unknown = node["background"] !== undefined ? node["background"] : inheritedBg;
    if (node["background"] !== undefined) this.checkGradientStopsDiffer(node["background"], `${path}.background`);
    if (node["type"] === "text") {
      const font = node["font"];
      const size = isObj(font) && isNum(font["size"]) ? (font["size"] as number) : null;
      if (size !== null) {
        const fgRaw = typeof node["color"] === "string" ? (node["color"] as string) : "#000000";
        const fg = this.resolveColor(fgRaw);
        let bg = this.bgColor(effBg);
        if (bg === null) bg = { r: 255, g: 255, b: 255, a: 1 };
        else if (bg.a < 1) bg = blendOver(bg, { r: 255, g: 255, b: 255, a: 1 });
        if (fg) {
          const blended = fg.a < 1 ? blendOver(fg, bg) : fg;
          const ratio = contrastRatio(blended, bg);
          const threshold = size >= 18 ? 3 : 4.5;
          if (ratio < threshold) {
            this.warn(path, "contrast-low", `Text contrast ${ratio.toFixed(2)}:1 is below ${threshold}:1 for ${size}pt text.`);
          }
        }
      }
    }
    if (Array.isArray(node["children"])) {
      node["children"].forEach((c, i) => this.walkContrast(c, `${path}.children[${i}]`, effBg));
    }
    if (node["child"] !== undefined) this.walkContrast(node["child"], `${path}.child`, effBg);
    if (node["overlay"] !== undefined) this.walkContrast(node["overlay"], `${path}.overlay`, effBg);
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
      itemFields: null,
    };
    for (const size of SIZES) {
      const node = layouts[size];
      if (node === undefined) continue;
      this.walkExpressions(node, `layouts.${size}`, baseScope);
      this.walkContrast(node, `layouts.${size}`, undefined);
      this.walkOverflow(node, `layouts.${size}`, CANVAS[size].w, CANVAS[size].h);
    }
    // Image byte and dimension caps cannot be proved from a design
    // alone (rule 10). They are enforced when the app stores a per-user
    // photo ref (JPEG, at most 1600px longest side and MAX_IMAGE_BYTES).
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
