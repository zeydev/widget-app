// Provider agnostic widget generation.
//
// This module must run in Deno and Node. It imports only the language
// checker and the generated prompt bundle, never Node built-ins.

import { onlyAdds } from "./invented.ts";
import { basicFonts } from "../lang/fonts.ts";
import { extractInterpolations, parseExpr } from "../lang/expr.ts";
import { blankLogos, drawLogos, foldLogos } from "./logo.ts";
import type { Issue } from "../lang/checker.ts";
import { moments } from "../lang/states.ts";
import type { Moment } from "../lang/states.ts";
import { validate } from "../lang/validator.ts";
import { reviewAppearances } from "./render-images.ts";
import { flexibleLines, prepareCopy } from "./typeset.ts";
import type { ValidationResult } from "../lang/validator.ts";
import { findingFor, GEOMETRY_CODES, groupFindings, isFitCode, resolveFinding } from "../lang/policy.ts";
import type { Finding } from "../lang/policy.ts";
import { EDIT_MD, EXAMPLES, JUDGE_MD, LANGUAGE_MD, REPAIR_MD, REVISE_MD, SYSTEM_MD } from "./prompts.gen.ts";
import type { PromptExample } from "./prompts.gen.ts";
import { parsePartialJson } from "./partial-json.ts";
import { WIDGET_SIZES, type WidgetSize } from "../lang/types.ts";

export type Size = WidgetSize;
export type Mode = "create" | "edit";

export type TextPart = { type: "text"; text: string };
export type ImagePart = {
  type: "image";
  mediaType: "image/png" | "image/jpeg";
  /** Base64-encoded image bytes. */
  data: string;
  /** What the image shows, e.g. "small light render". */
  alt: string;
};
export type ContentPart = TextPart | ImagePart;

export type Message = { role: "user" | "assistant"; content: string | ContentPart[] };

/** One rendered appearance of a design, handed to a vision revision turn. */
export type ReviewImage = {
  size: Size;
  dark: boolean;
  mediaType: "image/png" | "image/jpeg";
  data: string;
  preview?: "tinted" | "accessories";
  /** Set when the picture shows another moment than now, such as "everything done". */
  moment?: string;
};

export type StreamRequest = {
  system: string;
  messages: Message[];
  signal?: AbortSignal;
};

export type Provider = {
  /** False when the adapter cannot forward image parts. */
  supportsImages?: boolean;
  name: string;
  /** An empty chunk means the model is thinking, so the wait for its first words starts over. */
  stream(req: StreamRequest): AsyncIterable<string>;
};

export type BuiltRequest = {
  system: string;
  messages: Message[];
  sizes: Size[];
};

export type GenerateEvent =
  | { type: "ask"; question: string; options: string[]; connectorId?: string }
  | { type: "delta"; text: string }
  | { type: "partial"; design: unknown }
  | { type: "checked"; result: ValidationResult }
  | { type: "repair"; errors: Issue[] }
  /** What the step really does, in plain words. */
  | { type: "step"; id: string; label: string; state: "running" | "done" | "failed" }
  | { type: "revise"; images: number }
  | { type: "judge"; pick: number; count: number }
  | { type: "done"; design: unknown; attempts: number; ok: boolean }
  | { type: "error"; message: string };

export type GenerateOptions = {
  provider: Provider;
  mode: Mode;
  prompt: string;
  sizes: Size[];
  current?: unknown;
  /** Extra request text, such as connector data from gatherData. */
  context?: string;
  /** Extra errors beyond the language checker, such as an unverified data URL. */
  extraCheck?: (design: unknown) => Issue[] | Promise<Issue[]>;
  /** The live values a design maps, so its real rows are measured. */
  liveValues?: (design: unknown) => Record<string, unknown> | undefined;
  /** The app that asked knows the named typefaces. Without it they become the closest basic one. */
  fonts?: boolean;
  /** Client supports fine lines, dials and meters. Older clients reject unknown fields. */
  fineCharts?: boolean;
  /** The app that asked can read the iOS 27 Extra Large layout. */
  extraLarge?: boolean;
  signal?: AbortSignal;
  now?: Date;
  /** Where the person is, so the times in later moments read as they will on the phone. Default UTC. */
  timeZone?: string;
  onEvent?: (event: GenerateEvent) => void;
  /** Each design that passed every check, before any polish. Kept in case the build is cut short. */
  onUsable?: (design: unknown) => void;
  /**
   * When true and renderForReview is supplied, a checker-passing design gets
   * one vision revision turn: the caller renders it, the model sees the
   * pictures, and fixes visible defects. A revision that fails the checker
   * falls back to the pre-revision design.
   */
  visionRevise?: boolean;
  renderForReview?: (
    design: unknown,
    sizes: Size[],
    /** Set for a copy of a passing design frozen at another moment. */
    moment?: Moment,
  ) => Promise<ReviewImage[]> | ReviewImage[];
  /** Vision revision rounds when visionRevise is on. Default 1. */
  visionRounds?: number;
  /**
   * When true, collect every checker-passing version (original plus each
   * accepted revision) and let one judge turn pick the best from renders.
   * Needs renderForReview. Judge references are optional extra images the
   * judge sees before the versions (for example the request's mood board);
   * production normally judges against the request text alone.
   */
  judgeSelect?: boolean;
  judgeReferences?: ReviewImage[];
  /**
   * Judge turns to run when judgeSelect is on. Scores sum across turns and
   * the highest total wins (ties go to the version with the highest single
   * turn). Default 1. Two turns measurably stabilise picks in eval.
   */
  judgeRounds?: number;
  /** How long a call may stay silent before it is sent again. Tests shorten it. */
  silentMs?: number;
};

const REPAIR_WORDS: [RegExp, string][] = [
  [/^output-not-json/, "Starting the design again, the last one was cut off"],
  [/^widget-button-/, "Making widget buttons easier to use"],
  [/^leftover/, "Taking out what you removed"],
  [/^(invented-fact|dropped-fact|live-data-unverified)/, "Replacing facts that have no real source"],
  [/^(live-|fact-unused|data-|stuck-value|expr-|.*missing-binding|count-without-access|empty-not-handled|music-cover)/, "Fixing how live values are read"],
  [/^(fixed-place|follow-)/, "Fixing which place it uses"],
  [/^(fixed-|countdown-days|all-day-time|zone-label|state-)/, "Fixing something that would be wrong tomorrow"],
  [/^(color-raw-hex|palette-)/, "Moving colors into the palette"],
  [/^(text-overflow|text-too-small|text-clipped|text-ellipsis|text-collision)/, "Fixing text that does not fit"],
  [/^(content-too|content-overflow|content-off-canvas)/, "Making everything fit the widget"],
  [/^(contrast|symbol-contrast|appearance)/, "Making faint text easier to read"],
  [/^(arc-|moon-|scene-|path-|shape-|foreach-)/, "Fixing the drawing"],
];

/** Names the problems being fixed, the most serious first. */
export function repairLabel(errors: readonly (Issue | Finding)[]): string {
  return REPAIR_WORDS.find(([code]) => errors.some((error) => code.test(error.code)))?.[1] ?? "Fixing a mistake in the design";
}

/** SSE repair events keep the plain issue shape; fix and action stay internal. */
function issuePayload(errors: readonly (Issue | Finding)[]): Issue[] {
  return errors.map((issue) => ({ path: issue.path, code: issue.code, message: issue.message }));
}

/** Labels use a middle dot, not a dash between two parts. Quotes and list data keep theirs. */
export function plainDashes(design: unknown): unknown {
  if (!isObject(design)) return design;
  const fix = (text: string): string => text.replace(/(\S) [\u2013\u2014] (?=\S)/g, "$1 \u00B7 ");
  const walk = (node: unknown): unknown => {
    if (Array.isArray(node)) return node.map(walk);
    if (!isObject(node)) return node;
    return Object.fromEntries(Object.entries(node).map(([key, value]) => [key, key === "value" && node["type"] === "text" && typeof value === "string" ? fix(value) : walk(value)]));
  };
  return { ...design, ...(typeof design["name"] === "string" ? { name: fix(design["name"]) } : {}), ...(design["layouts"] === undefined ? {} : { layouts: walk(design["layouts"]) }) };
}

/**
 * A frame centers what it holds unless told otherwise, so a text with a width
 * drifts to the middle of a stack that lines up on the left. Give the frame
 * the stack's own side.
 */
export function alignFrames(design: unknown): unknown {
  if (!isObject(design) || design["layouts"] === undefined) return design;
  const walk = (node: unknown, side?: string): unknown => {
    if (Array.isArray(node)) return node.map((item) => walk(item, side));
    if (!isObject(node)) return node;
    const inner = node["type"] === "vstack" && (node["alignment"] === "leading" || node["alignment"] === "trailing") ? node["alignment"] : undefined;
    const out = Object.fromEntries(Object.entries(node).map(([key, value]) => [key, key === "children" || key === "child" ? walk(value, node["type"] === "foreach" ? side : inner) : value]));
    const frame = node["frame"];
    // A text says its own side with align, a zstack with its alignment. Both are lost when the frame centers.
    const own = node["type"] === "text" ? node["align"] : node["type"] === "zstack" || node["type"] === "vstack" ? node["alignment"] : undefined;
    const sized = isObject(frame) && ["width", "height", "maxWidth", "maxHeight"].some((key) => frame[key] !== undefined);
    if (isObject(frame) && sized && frame["alignment"] === undefined && typeof own === "string" && own !== "center") return { ...out, frame: { ...frame, alignment: own } };
    if (side === undefined || !isObject(frame) || frame["alignment"] !== undefined || (frame["width"] === undefined && frame["maxWidth"] === undefined)) return out;
    if (!["text", "hstack", "vstack"].includes(String(node["type"])) || node["align"] === "center") return out;
    return { ...out, frame: { ...frame, alignment: side } };
  };
  return { ...design, layouts: Object.fromEntries(Object.entries(design["layouts"] as object).map(([size, root]) => [size, walk(root)])) };
}

/** A saved picture is found by its ref. A changed one shows an empty box, so an unknown ref becomes the one the widget had. */
export function keepRefs<T>(design: T, current: unknown): T {
  const refs = [...(JSON.stringify(current) ?? "").matchAll(/"type":"image"[^{}]*?"ref":"([^"]+)"/g)].map((match) => match[1]);
  const kept = refs.find((ref) => !ref.startsWith("music-"));
  if (kept === undefined) return design;
  const walk = (node: unknown): unknown => Array.isArray(node) ? node.map(walk) : !isObject(node) ? node
    : Object.fromEntries(Object.entries(node).map(([key, value]) => [key, key === "ref" && node["type"] === "image" && typeof value === "string" && value !== "attached" && !value.startsWith("music-") && !refs.includes(value) ? kept : walk(value)]));
  return walk(design) as T;
}

/** countdown.days counts spans of 24 hours, so alone it is one less than people count. It stays at 0 after the date, so for a date in the past the days since then are meant. */
export function wholeDays(design: unknown, now = new Date()): unknown {
  if (!isObject(design) || !isObject(design["layouts"])) return design;
  const bindings = design["bindings"];
  const countdown = isObject(bindings) ? bindings["countdown"] : undefined;
  const day = isObject(countdown) ? /^\d{4}-\d{2}-\d{2}/.exec(String(countdown["target"]))?.[0] : undefined;
  if (day === undefined) return design;
  const count = Date.parse(day) < now.getTime() - 86_400_000 ? `(0 - daysUntil("${day}"))` : `max(0, daysUntil("${day}"))`;
  const fix = (node: unknown): unknown => typeof node === "string" ? node.replace(/\bcountdown\.days\b/g, count)
    : Array.isArray(node) ? node.map(fix) : isObject(node) ? Object.fromEntries(Object.entries(node).map(([key, value]) => [key, fix(value)])) : node;
  return { ...design, layouts: Object.fromEntries(Object.entries(design["layouts"]).map(([size, root]) => [size, /countdown\.(hours|totalHours|minutes)\b/.test(JSON.stringify(root)) ? root : fix(root)])) };
}

const STRIP = /^#[0-9A-F]{8}$/i;

/** The dark strip under text on a picture starts with a soft fade instead of a hard edge. */
export function softStrips(design: unknown): unknown {
  if (!isObject(design) || !isObject(design["layouts"])) return design;
  const palette = isObject(design["palette"]) ? design["palette"] : {}, dark = isObject(design["paletteDark"]) ? design["paletteDark"] : {};
  /** The strip's own colour, when it is see-through and the same in light and dark. */
  const tint = (color: unknown): string | undefined => {
    if (typeof color !== "string") return undefined;
    const found = palette[color] ?? color;
    return typeof found === "string" && STRIP.test(found) && !/ff$/i.test(found) && (dark[color] ?? found) === found ? found : undefined;
  };
  const walk = (node: unknown): unknown => {
    if (Array.isArray(node)) return node.map(walk);
    if (!isObject(node)) return node;
    const out = Object.fromEntries(Object.entries(node).map(([key, value]) => [key, key === "children" ? walk(value) : value]));
    const kids = out["children"];
    if (out["type"] !== "zstack" || !String(out["alignment"]).startsWith("bottom") || !Array.isArray(kids) || kids.length < 2) return out;
    const strip = kids.at(-1), under = kids.slice(0, -1);
    if (!isObject(strip) || !under.some((kid) => isObject(kid) && kid["type"] === "image" && typeof kid["ref"] === "string")) return out;
    const token = strip["background"];
    const color = tint(token);
    if (color === undefined || !isObject(strip["frame"]) || (strip["frame"]["maxWidth"] !== "infinity" && Number(strip["frame"]["width"]) < 170) || strip["frame"]["maxHeight"] !== undefined || strip["frame"]["height"] !== undefined) return out;
    if (strip["frame"]["maxWidth"] !== "infinity" && strip["frame"]["width"] === undefined) return out;
    // Keep the palette name on the opaque stop; only the generated fade stop
    // is raw hex, and a fully transparent color is exempt from color-raw-hex.
    const opaque = typeof token === "string" ? token : color;
    const fade = { type: "gradient", gradient: { kind: "linear", angle: 90, stops: [{ color: `${color.slice(0, 7)}00`, at: 0 }, { color: opaque, at: 1 }] }, frame: { maxWidth: "infinity", height: 28 } };
    return { ...out, children: [...under, { type: "vstack", spacing: 0, children: [fade, strip] }] };
  };
  return { ...design, layouts: Object.fromEntries(Object.entries(design["layouts"]).map(([size, root]) => [size, walk(root)])) };
}

/** A button without its own fill is labelled black in light mode, which cannot be seen on a dark strip. It gets a fill of its own there. */
export function buttonFills(design: unknown): unknown {
  if (!isObject(design) || !isObject(design["layouts"])) return design;
  const palette = isObject(design["palette"]) ? design["palette"] : {};
  const isDark = (fill: unknown): boolean | undefined => {
    const hex = typeof fill === "string" ? palette[fill] ?? fill : undefined;
    if (typeof hex !== "string" || !/^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(hex) || parseInt(hex.slice(7) || "ff", 16) < 128) return undefined;
    return [1, 3, 5].reduce((sum, at, i) => sum + parseInt(hex.slice(at, at + 2), 16) * [0.3, 0.59, 0.11][i], 0) < 90;
  };
  const walk = (node: unknown, onDark: boolean): unknown => {
    if (Array.isArray(node)) return node.map((item) => walk(item, onDark));
    if (!isObject(node)) return node;
    if (node["type"] === "button") return onDark && node["background"] === undefined ? { cornerRadius: 12, ...node, background: "#000000A6" } : node;
    const here = isDark(node["background"]) ?? onDark;
    return Object.fromEntries(Object.entries(node).map(([key, value]) => [key, key === "children" || key === "child" ? walk(value, here) : value]));
  };
  return { ...design, layouts: Object.fromEntries(Object.entries(design["layouts"]).map(([size, root]) => [size, walk(root, false)])) };
}

/** Degrade only layout nodes. A feed record with a "type" field is user data. */
function basicCharts<T>(design: T): T {
  if (!isObject(design) || !isObject(design["layouts"])) return design;
  const visit = (node: unknown): unknown => {
    if (!isObject(node)) return node;
    const out = { ...node };
    if (Array.isArray(out["children"])) out["children"] = out["children"].map(visit);
    for (const key of ["child", "overlay"]) if (out[key]) out[key] = visit(out[key]);
    if (!["ring", "bars", "meter"].includes(String(out["type"]))) return out;
    if (out["color"] === undefined && Array.isArray(out["colors"])) out["color"] = out["colors"][0];
    if (out["type"] === "meter") {
      out["type"] = "ring";
      delete out["cells"];
    }
    for (const key of ["detail", "colors", "scale", "minSpan"]) delete out[key];
    return out;
  };
  return { ...design, layouts: Object.fromEntries(Object.entries(design["layouts"]).map(([k, n]) => [k, visit(n)])) };
}

/** What the person reads when the AI service fails. Its own words go to the log. */
export function plainFailure(message: string): string {
  if (/\b(429|402)\b|usage.?limit|rate.?limit|quota|cooldown|cooling down|insufficient/i.test(message)) return "Sill can't make widgets right now. Try again later.";
  if (/did not finish|timed? ?out|aborted/i.test(message)) return "This took too long. Try again.";
  return "Something went wrong while making this widget. Try again.";
}

export type GenerateResult = {
  design: unknown;
  attempts: number;
  ok: boolean;
  check?: ValidationResult;
  error?: string;
};

const SIZE_ORDER: readonly Size[] = WIDGET_SIZES;
/** "All sizes" means these. Extra Large fills a page and needs iOS 27, so it is only made when named. */
const STANDARD_SIZES: readonly Size[] = ["small", "medium", "large"];
/** "Extra large", "XL" and "full page" as one word, so "large" inside it never matches on its own. */
const EXTRA_LARGE = /\b(?:(?:extra|x) ?large|xl|full (?:page|screen))(?: (?:portrait|rectangle|rectangular|square|wide))?\b/g;

/** Only layout requests expand the canvas set. "Add a small icon" and
 * "make the text large" remain ordinary edits. */
export function sizeEdit(input: { mode: Mode; prompt: string; current?: unknown; extraLarge?: boolean }) {
  const current = input.current;
  if (input.mode !== "edit" || !isObject(current) || !isObject(current.layouts)) return;
  const original = current.layouts;
  // Match a request for layouts, not every size adjective in a sentence.
  const text = input.prompt.toLowerCase().replace(/[’']/g, "").replace(/[-\s]+/g, " ").replace(EXTRA_LARGE, "extralarge").trim();
  if (/\b(lock ?screen|inline|control widgets?|dont|never|remove|delete)\b/.test(text)) return;
  const positive = text.split(/\b(?:not|without|but keep|while keeping|and keep|keeping)\b/)[0];
  if (/\b(?:large|small) (?:rectangle|rectangular|wide)\b/.test(positive)) return;
  const layout = /\b(?:widget|layout|version|variant|another one)\b/.test(positive);
  const request = (layout ? positive.replace(/\b(rectangle|rectangular|square) shape\b/g, "$1") : positive)
    .replace(/[,.!? ]+$/, "").replace(/(?: (?:please|too|as well|also))+$/, "")
    .replace(/ of (?:it|(?:this|that|the same)(?: widget)?)$/, "")
    .replace(/\b(large|small) square\b/g, "$1")
    .replace(/\b(?:wide|rectangular|rectangle)\b/g, "medium").replace(/\bsquare\b/g, "small");
  const target = request
    .replace(/^(?:(?:ok(?:ay)?,?|also|please|can (?:i|you|we)|could (?:i|you|we)|would you|i(?:d)? (?:like|want|need)) +)+/, "")
    .replace(/^(?:add|make|create|generate|give|build|support|include|do|get|have|show|also)\b */, "")
    .replace(/^(?:(?:me|also|it|this|that is|that|widget|available|another|one|thats|in|for|as|a|an|the|same|both|version|layout|size) +)+/, "");
  const all = /^(?:all|every|remaining|missing|other)(?: (?:the|three|3|missing|remaining|home screen))* sizes?$|^all (?:three|3)$/.test(
    target.replace(/ (?:and|plus|including|with) (?:(?:an|the) )?extralarge$/, ""));
  const wanted: string[] = target.match(/\b(?:small|medium|large|extralarge)\b/g) ?? [];
  if (!all && (!wanted.length || !/^(?:small|medium|large|extralarge)\b/.test(target) ||
      target.replace(/\b(?:small|medium|large|extralarge|and|or|a|one|versions?|variants?|layouts?|sizes?|widgets?|too|also|as well|please|format|option|home screen)\b|[ ,&/]/g, ""))) return;
  // An app that cannot read Extra Large would reject the whole design.
  const added = SIZE_ORDER.filter(size => !(size in original) && (size !== "extraLarge" || input.extraLarge) &&
    ((all && STANDARD_SIZES.includes(size)) || wanted.includes(size.toLowerCase())));
  const sizes = SIZE_ORDER.filter(size => size in original || added.includes(size));
  return { current, original, added, sizes };
}

/** What a new canvas is for: more room answers more, less room keeps the answer. */
export function sizeInstruction(edit: NonNullable<ReturnType<typeof sizeEdit>>): string {
  const had = SIZE_ORDER.filter((size) => size in edit.original).map((size) => SIZE_ORDER.indexOf(size));
  const bigger = edit.added.filter((size) => SIZE_ORDER.indexOf(size) > Math.max(...had));
  const smaller = edit.added.filter((size) => SIZE_ORDER.indexOf(size) < Math.min(...had));
  return [
    `Add only these new Home Screen layouts: ${edit.added.join(", ")}. Same widget, same visual style: reuse the exact palette, live expressions, image references, button actions and state keys. Existing layouts and shared fields are read-only.`,
    "Compose each new layout for its own canvas, never an enlarged or shrunk copy of another one.",
    bigger.length ? `${bigger.join(" and ")} has more room than the widget had, so it says more, not only bigger. Add one or two things this person would want next, from what the design already reads: the rows, days or hours the smaller layout left out, a chart of a list it has, or a figure worked out from its values (how many are left, the percent done, the date it ends). Write it as an expression in the layout. Label every chart mark with the day, hour or name that comes with its value. A plain list of numbers that nothing in the design names stays out: never guess what it measures. For more weather, use the live forecast hours or days, which carry their own times; item.hour is ready-made text, so print it as it is, without dateFormat. Never invent a number, name or time, and never add a line about the data itself, such as how many readings there are. Keep every line the smaller layout shows. Then check the height: lines of text alone leave an empty band. Let the picture of the data (its progress marks, ring, chart or rows) become a large shape that fills the middle, such as tall marks in two rows instead of one thin bar.` : "",
    smaller.length ? `${smaller.join(" and ")} has less room, so keep the hero and every button, and drop the supporting lines first.` : "",
  ].filter(Boolean).join(" ");
}

/** Only real expression identifiers count. Neither a label like "Trip
 * countdown." nor a quoted literal inside an expression reads a binding. */
function layoutFeatures(root: unknown) {
  const actions = new Set<string>();
  const sources = new Set<string>();
  function identifiers(tree: unknown) {
    if (Array.isArray(tree)) tree.forEach(identifiers);
    if (!isObject(tree)) return;
    if (tree.kind === "ident" && typeof tree.name === "string") sources.add(tree.name);
    else Object.values(tree).forEach(identifiers);
  }
  function read(value: unknown) {
    if (typeof value !== "string") return;
    try { identifiers(parseExpr(value.trim())); } catch { /* Syntax errors belong to the checker. */ }
  }
  function walk(node: unknown) {
    if (!isObject(node)) return;
    if (node.type === "button") actions.add(JSON.stringify([node.action, node.stateKey, node.amount ?? 1, node.value]));
    const template = node.type === "text" ? node.value : node.type === "symbol" ? node.name : node.label;
    if (typeof template === "string") extractInterpolations(template).forEach(part => read(part.expr));
    for (const field of ["if", "rotation", "items", "values", "highlightIndex", "progress"]) read(node[field]);
    if (isObject(node.marker)) read(node.marker.at);
    if (Array.isArray(node.children)) node.children.forEach(walk);
    walk(node.child);
  }
  walk(root);
  return { actions, sources };
}

/** The checker permits a static layout alongside an interactive one.
 * Keep the controls and live sources shared by every original layout. */
function missingFeatures(edit: NonNullable<ReturnType<typeof sizeEdit>>, design: unknown): Issue[] {
  if (!isObject(design) || !isObject(design.layouts)) return [];
  const layouts = design.layouts;
  const originals = Object.values(edit.original).map(layoutFeatures);
  const shared = [...(originals[0]?.actions ?? [])].filter(action => originals.every(layout => layout.actions.has(action)));
  const bindings = isObject(edit.current.bindings) ? Object.keys(edit.current.bindings) : [];
  const sources = bindings.filter(key => originals.every(layout => layout.sources.has(key)));
  return edit.added.flatMap(size => {
    const layout = layoutFeatures(layouts[size]);
    const issues = shared.filter(action => !layout.actions.has(action)).map(action => ({
      path: "layouts." + size, code: "missing-action",
      message: "Keep the original button [action, stateKey, amount, value]: " + action,
    }));
    for (const key of sources) {
      if (!layout.sources.has(key)) issues.push({
        path: "layouts." + size, code: "missing-source",
        message: "Keep reading the original live values from " + key + ".",
      });
    }
    return issues;
  });
}

function isObject(value: unknown): value is { [key: string]: unknown } {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function normalizeSizes(sizes: Size[]): Size[] {
  const seen = new Set<Size>();
  for (const size of sizes) {
    if (!SIZE_ORDER.includes(size)) throw new Error(`Unknown size "${String(size)}".`);
    seen.add(size);
  }
  if (seen.size === 0) throw new Error("At least one size is required.");
  return SIZE_ORDER.filter((size) => seen.has(size));
}

function isoDay(now: Date): string {
  return now.toISOString().slice(0, 10);
}

function sizeList(sizes: Size[]): string {
  return sizes.join(", ");
}

function pruneLayouts(design: unknown, sizes: Size[]): { [key: string]: unknown } | undefined {
  if (!isObject(design)) return undefined;
  const layouts = design["layouts"];
  if (!isObject(layouts)) return undefined;
  const kept: { [key: string]: unknown } = {};
  let count = 0;
  for (const size of sizes) {
    if (layouts[size] !== undefined) {
      kept[size] = layouts[size];
      count++;
    }
  }
  if (count === 0) return undefined;
  return { ...design, layouts: kept };
}

function exampleMessages(sizes: Size[], now: Date): Message[] {
  const messages: Message[] = [];
  // No example is a full page yet, so the large ones show the level of finish.
  const shown: Size[] = sizes.includes("extraLarge") && !sizes.includes("large") ? [...sizes, "large"] : sizes;
  for (const example of EXAMPLES as PromptExample[]) {
    const pruned = pruneLayouts(example.design, shown);
    if (pruned === undefined) continue;
    const kept = Object.keys(pruned["layouts"] as { [key: string]: unknown }) as Size[];
    messages.push({
      role: "user",
      content: `Create a ${sizeList(kept)} Sill widget. Today is ${isoDay(now)}.\n\n${example.prompt}`,
    });
    messages.push({ role: "assistant", content: JSON.stringify(pruned) });
  }
  return messages;
}

export function buildRequest(input: {
  mode: Mode;
  prompt: string;
  sizes: Size[];
  current?: unknown;
  now?: Date;
  /** Extra user-message text, such as real data fetched from connectors. */
  context?: string;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const trimmed = input.prompt.trim();
  if (trimmed.length === 0) throw new Error("The prompt is empty.");
  const context = input.context?.trim() ? ["", input.context.trim()] : [];

  if (input.mode === "edit") {
    if (input.current === undefined) throw new Error("An edit request needs the current design.");
    const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${EDIT_MD}`;
    const messages: Message[] = [
      {
        role: "user",
        content: [
          "Current design:",
          "```json",
          JSON.stringify(foldLogos(input.current)),
          "```",
          "",
          `Change request: ${trimmed}`,
          "",
          `Requested sizes: ${sizeList(sizes)}.`,
          `Today is ${isoDay(now)}.`,
          ...context,
        ].join("\n"),
      },
    ];
    return { system, messages, sizes };
  }

  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}`;
  const messages: Message[] = exampleMessages(sizes, now);
  messages.push({
    role: "user",
    content: [
      `Design a Sill widget for these sizes: ${sizeList(sizes)}.`,
      `Today is ${isoDay(now)}.`,
      "",
      `Request: ${trimmed}`,
      ...context,
    ].join("\n"),
  });
  return { system, messages, sizes };
}

export function buildRepairRequest(input: {
  sizes: Size[];
  current: unknown;
  errors: (Issue | Finding)[];
  now?: Date;
  context?: string;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${REPAIR_MD}`;
  let issueNumber = 0;
  const errorText = groupFindings(input.errors)
    .map((group) => {
      const lines = [`Fix: ${group.fix}`];
      for (const issue of group.findings) {
        issueNumber += 1;
        lines.push(`  ${issueNumber}. [${issue.code}] at ${issue.path}: ${issue.message}`);
      }
      return lines.join("\n");
    })
    .join("\n\n");
  const messages: Message[] = [
    {
      role: "user",
      content: [
        "The previous design:",
        "```json",
        JSON.stringify(foldLogos(input.current)),
        "```",
        "",
        "Checker errors:",
        errorText,
        "",
        `Requested sizes: ${sizeList(sizes)}.`,
        `Today is ${isoDay(now)}.`,
        ...(input.context?.trim() ? ["", input.context.trim(), ""] : []),
        "Return the full corrected design as one JSON object.",
      ].join("\n"),
    },
  ];
  return { system, messages, sizes };
}

function previewLabel(image: ReviewImage): string {
  if (image.preview === "tinted") return image.size + " simulated tinted Home Screen. Check legibility without the backdrop or hue.";
  if (image.preview === "accessories") return "Experimental rectangular and circular Lock Screen summaries. Check that the main reading survives. Do not add new layouts or change the requested content to fill an empty summary.";
  return image.size + (image.dark ? " dark" : " light") + " render";
}

export function buildVisionRevisionRequest(input: {
  /** What the user asked for, so the review never undoes it. */
  prompt?: string;
  /** The request changed a widget they already had. */
  edit?: boolean;
  sizes: Size[];
  current: unknown;
  images: ReviewImage[];
  now?: Date;
  context?: string;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${REVISE_MD}`;
  const parts: ContentPart[] = [
    {
      type: "text",
      text: [
        ...(input.prompt?.trim() ? [`What the user asked for: ${input.prompt.trim()}`, ""] : []),
        ...(input.edit ? ["That was a change to a widget they already had. Everything else in it is theirs: fix what is broken, and never drop anything as an extra.", ""] : []),
        "The current design passed the checker. It is rendered below in light and dark for every requested size.",
        "",
        "Current design:",
        "```json",
        JSON.stringify(foldLogos(input.current)),
        "```",
        "",
        `Requested sizes: ${sizeList(sizes)}.`,
        `Today is ${isoDay(now)}.`,
        ...(input.context?.trim() ? ["", input.context.trim(), ""] : []),
        "Revise the design for visible defects in the renders and return the full corrected design as one JSON object. If there is nothing to fix, return {\"keep\": true}.",
      ].join("\n"),
    },
  ];
  // A picture reaches the model without its alt text, so the moments are named in words.
  const later = input.images.filter((image) => image.moment !== undefined);
  for (const image of input.images.filter((image) => image.moment === undefined)) {
    if (image.preview) parts.push({ type: "text", text: previewLabel(image) });
    parts.push({ type: "image", mediaType: image.mediaType, data: image.data, alt: previewLabel(image) });
  }
  if (later.length > 0) parts.push({ type: "text", text: "The same design at other moments of its life, drawn with stand-in values. The design must work at each of them:" });
  for (const image of later) {
    parts.push({ type: "text", text: `${image.size}, ${image.moment}:` });
    parts.push({ type: "image", mediaType: image.mediaType, data: image.data, alt: `${image.size} render, ${image.moment}` });
  }
  return { system, messages: [{ role: "user", content: parts }], sizes };
}

export function buildJudgeRequest(input: {
  prompt: string;
  sizes: Size[];
  versions: { design: unknown; images: ReviewImage[] }[];
  references?: ReviewImage[];
  now?: Date;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${JUDGE_MD}`;
  const parts: ContentPart[] = [
    {
      type: "text",
      text: [
        `Original request: ${input.prompt}`,
        `Requested sizes: ${sizeList(sizes)}.`,
        `Today is ${isoDay(now)}.`,
        `${input.versions.length} versions follow, in order. Score each by rendered craft and return {"scores": [<one number per version>]}.`,
      ].join("\n"),
    },
  ];
  for (const ref of input.references ?? []) {
    parts.push({ type: "image", mediaType: ref.mediaType, data: ref.data, alt: `reference ${ref.size} ${ref.dark ? "dark" : "light"}` });
  }
  input.versions.forEach((version, index) => {
    parts.push({ type: "text", text: `Version ${index}:` });
    for (const image of version.images) {
      if (image.preview) parts.push({ type: "text", text: previewLabel(image) });
      if (image.moment !== undefined) parts.push({ type: "text", text: `Version ${index}, ${image.size}, ${image.moment}, with stand-in values:` });
      parts.push({
        type: "image",
        mediaType: image.mediaType,
        data: image.data,
        alt: `version ${index} ${previewLabel(image)}`,
      });
    }
  });
  return { system, messages: [{ role: "user", content: parts }], sizes };
}

/** Where a reply stopped being JSON, for the log. */
function jsonProblem(text: string): string {
  try {
    JSON.parse(text.trim());
    return "";
  } catch (error) {
    return `(${text.length} characters, ${error instanceof Error ? error.message.slice(0, 160) : "not JSON"})`;
  }
}

export function extractJsonObject(text: string): unknown | undefined {
  const trimmed = text.trim();
  if (trimmed.startsWith("{")) {
    try {
      return JSON.parse(trimmed);
    } catch {
      // Fall through to brace matching.
    }
  }
  const start = text.indexOf("{");
  if (start < 0) return undefined;
  let depth = 0;
  let inString = false;
  let escaped = false;
  for (let i = start; i < text.length; i++) {
    const ch = text[i];
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === "\\") escaped = true;
      else if (ch === '"') inString = false;
      continue;
    }
    if (ch === '"') inString = true;
    else if (ch === "{") depth++;
    else if (ch === "}") {
      depth--;
      if (depth === 0) {
        try {
          return JSON.parse(text.slice(start, i + 1));
        } catch {
          return parseBalanced(text.slice(start));
        }
      }
    }
  }
  return parseBalanced(text.slice(start));
}

/** Every node sits in a list of children, or is a child or a layout. A wrong guess about a bracket breaks this. */
function wellNested(design: unknown): boolean {
  const node = (value: unknown): boolean => isObject(value) && typeof value["type"] === "string" &&
    Object.entries(value).every(([key, inner]) => key === "children" ? Array.isArray(inner) && inner.every(node) : key === "child" ? node(inner) : key !== "layouts" && key !== "palette");
  return isObject(design) && isObject(design["layouts"]) && Object.values(design["layouts"]).every(node);
}

/**
 * Reads a finished reply with miscounted closing brackets. The model does
 * this in deep designs, in the middle as often as at the end, and starting
 * over costs up to a minute. At each bracket that cannot be right it tries
 * each reading, one missing or one too many, and keeps the first result
 * that nests like a widget. A reply that was cut off stays undefined.
 */
function parseBalanced(source: string): unknown | undefined {
  const text = source.replace(/\s*(```[\s\S]*)?$/, "");
  if (!/[}\]]$/.test(text)) return undefined;
  const tokens = text.match(/"(?:[^"\\]|\\.)*"|[{}[\],:]|[^\s{}[\],:"]+/g) ?? [];
  const closer = (open: string): string => open === "{" ? "}" : "]";
  const lastContent = tokens.findLastIndex((token) => token !== "}" && token !== "]");
  let tries = 0;
  const walk = (from: number, open: string[], out: string[]): unknown | undefined => {
    for (let i = from; i < tokens.length; i++) {
      const token = tokens[i];
      if (token === "{" || token === "[") open.push(token);
      else if (token === "," ) {
        const next = tokens[i + 1];
        if (next === "}" || next === "]" || next === undefined) continue;
        // A key belongs in an object and a bare value in a list, so close up to one.
        const wanted = tokens[i + 2] === ":" ? "{" : "[";
        if (open.at(-1) !== wanted) {
          // Either the last few brackets closed too much, or too few are there.
          const undone = out.slice(), reopened = open.slice();
          while (reopened.at(-1) !== wanted && /^[}\]]$/.test(undone.at(-1) ?? "")) reopened.push(undone.pop() === "}" ? "{" : "[");
          if (reopened.at(-1) === wanted && ++tries < 200) {
            const found = walk(i, reopened, undone);
            if (found !== undefined) return found;
          }
          if (!open.includes(wanted)) return undefined;
          while (open.at(-1) !== wanted) out.push(closer(open.pop()!));
        }
      } else if (token === "}" || token === "]") {
        const fits = open.length > 0 && closer(open.at(-1)!) === token && !(open.length === 1 && lastContent > i);
        if (!fits) {
          const missing = open.lastIndexOf(token === "}" ? "{" : "[");
          if (missing > 0 && ++tries < 200) {
            const added = open.slice(missing + 1).reverse().map(closer);
            const found = walk(i + 1, open.slice(0, missing), [...out, ...added, token]);
            if (found !== undefined) return found;
          }
          continue;
        }
        open.pop();
      }
      out.push(token);
    }
    try {
      const value: unknown = JSON.parse([...out, ...open.slice().reverse().map(closer)].join(" "));
      return wellNested(value) ? value : undefined;
    } catch {
      return undefined;
    }
  };
  return walk(0, [], []);
}

export function sizeIssues(design: unknown, sizes: Size[]): Issue[] {
  const wanted = normalizeSizes(sizes);
  if (!isObject(design)) {
    return [{ path: "$", code: "sizes-missing", message: "Design is not a JSON object." }];
  }
  const layouts = design["layouts"];
  if (!isObject(layouts)) {
    return [{ path: "layouts", code: "sizes-missing", message: "A design needs a layouts object." }];
  }
  const issues: Issue[] = [];
  for (const size of wanted) {
    if (layouts[size] === undefined) {
      issues.push({
        path: `layouts.${size}`,
        code: "sizes-missing",
        message: `The request asked for ${size}, but the design has no ${size} layout.`,
      });
    }
  }
  for (const key of Object.keys(layouts)) {
    if (!wanted.includes(key as Size)) {
      issues.push({
        path: `layouts.${key}`,
        code: "sizes-extra",
        message: `The design has a ${key} layout, but only ${wanted.join(", ")} was requested.`,
      });
    }
  }
  return issues;
}

function withSizeIssues(result: ValidationResult, sizes: Size[], design: unknown, edit?: ReturnType<typeof sizeEdit>): ValidationResult {
  const extra = sizeIssues(design, sizes);
  if (edit && result.ok && !extra.length) extra.push(...missingFeatures(edit, design));
  if (extra.length === 0) return result;
  const errors = [...result.errors, ...extra];
  const known = new Set(result.findings.map((finding) => `${finding.code}|${finding.path}|${finding.message}`));
  const extraFindings = extra
    .map((issue) => findingFor(issue, "error"))
    .filter((finding) => !known.has(`${finding.code}|${finding.path}|${finding.message}`));
  return { ...result, ok: false, errors, findings: [...result.findings, ...extraFindings] };
}

const CUT_CODES = new Set([...GEOMETRY_CODES, "text-overflow", "content-too-tall", "content-too-wide"]);

/** Text that fits today and is cut off later, such as "Taken today" once it is tapped. */
function laterFitIssues(design: unknown, result: ValidationResult, now: Date, web?: Record<string, unknown>, timeZone?: string): Finding[] {
  const key = (finding: Finding): string => `${finding.code}|${finding.path}`;
  const seen = new Set(result.findings.map(key));
  const out: Finding[] = [];
  for (const moment of moments(design, now, timeZone)) {
    for (const finding of validate(moment.design, { now, web }).findings) {
      if (!CUT_CODES.has(finding.code) || finding.action !== "repair" || seen.has(key(finding))) continue;
      if (moment.longNames && ["text-ellipsis", "text-overflow", "text-clipped"].includes(finding.code)) continue;
      seen.add(key(finding));
      out.push({ ...finding, message: `Fits now, but not at another moment (${moment.label}): ${finding.message}` });
    }
  }
  return out;
}

/** Longer than any normal wait for the first words: the slowest in 269 test builds took 47 seconds. */
const SILENT_MS = 120_000;

async function streamOnce(
  provider: Provider,
  request: BuiltRequest,
  onDelta: (text: string) => void,
  signal?: AbortSignal,
  silentMs = SILENT_MS,
): Promise<string> {
  for (let attempt = 1;; attempt++) {
    const silent = new AbortController();
    let timer = setTimeout(() => silent.abort(), silentMs);
    let text = "";
    try {
      for await (const chunk of provider.stream({
        system: request.system,
        messages: request.messages,
        signal: signal ? AbortSignal.any([signal, silent.signal]) : silent.signal,
      })) {
        if (typeof chunk !== "string") continue;
        clearTimeout(timer);
        if (chunk.length === 0) {
          if (text.length === 0) timer = setTimeout(() => silent.abort(), silentMs);
          continue;
        }
        text += chunk;
        onDelta(chunk);
      }
      return text;
    } catch (error) {
      // A call that never answered is asked once more. Nothing was shown yet.
      if (!silent.signal.aborted || signal?.aborted || attempt === 2) throw error;
    } finally {
      clearTimeout(timer);
    }
  }
}

type Ahead = {
  images: number;
  /** Passes on the text so far, then the rest as it comes. */
  open(onDelta: (text: string) => void): Promise<string>;
  cancel(): void;
};

/** Starts a request whose text is held back until it is known to be needed. */
function startAhead(provider: Provider, request: BuiltRequest, images: number, signal?: AbortSignal): Ahead {
  const controller = new AbortController();
  let held = "";
  let sink: ((text: string) => void) | undefined;
  const text = streamOnce(provider, request, (chunk) => {
    if (sink) sink(chunk);
    else held += chunk;
  }, signal ? AbortSignal.any([signal, controller.signal]) : controller.signal);
  // A cancelled request rejects with nobody waiting for it.
  text.catch(() => {});
  return {
    images,
    open(onDelta) {
      sink = onDelta;
      if (held.length > 0) onDelta(held);
      return text;
    },
    cancel: () => controller.abort(),
  };
}

async function judgeAmongVersions(
  options: GenerateOptions,
  versions: unknown[],
  sizes: Size[],
  now: Date,
): Promise<{ index: number } | undefined> {
  const renderForReview = options.renderForReview;
  if (!renderForReview) return undefined;
  try {
    const rendered: { design: unknown; images: ReviewImage[] }[] = [];
    for (const design of versions) {
      const images = await renderForReview(design, sizes);
      if (images.length === 0) return undefined;
      rendered.push({ design, images });
    }
    const request = buildJudgeRequest({
      prompt: options.prompt,
      sizes,
      versions: rendered,
      references: options.judgeReferences,
      now,
    });
    const rounds = Math.max(1, Math.floor(options.judgeRounds ?? 1));
    const sums = new Array<number>(versions.length).fill(0);
    const bests = new Array<number>(versions.length).fill(-Infinity);
    const replies = await Promise.all(Array.from({ length: rounds }, () => streamOnce(options.provider, request, () => {}, options.signal)));
    for (const text of replies) {
      const parsed = extractJsonObject(text);
      if (!isObject(parsed)) return undefined;
      const scores = parsed["scores"];
      if (!Array.isArray(scores) || scores.length !== versions.length) return undefined;
      let valid = true;
      for (let i = 0; i < scores.length; i++) {
        const score = scores[i];
        if (typeof score !== "number" || !Number.isFinite(score)) {
          valid = false;
          break;
        }
        sums[i] += score;
        if (score > bests[i]) bests[i] = score;
      }
      if (!valid) return undefined;
    }
    let index = 0;
    for (let i = 1; i < versions.length; i++) {
      if (sums[i] > sums[index] || (sums[i] === sums[index] && bests[i] > bests[index])) {
        index = i;
      }
    }
    return { index };
  } catch {
    return undefined;
  }
}

const MAX_ATTEMPTS = 5;
/** Wishes the widget misses. An invented fact is not one of them: that never ships. */
const SOFT_CODES = ["dropped-fact", "leftover", "stuck-value", "unfinished-text"];

export async function generateWidget(options: GenerateOptions): Promise<GenerateResult> {
  const emit = (event: GenerateEvent): void => {
    options.onEvent?.(event);
  };
  const edit = sizeEdit(options);
  if (edit && !edit.added.length) {
    emit({ type: "done", design: edit.current, attempts: 0, ok: true });
    return { design: edit.current, attempts: 0, ok: true };
  }
  const sizes = edit?.sizes ?? normalizeSizes(options.sizes);
  if (edit) {
    const instruction = sizeInstruction(edit);
    options = { ...options, context: [options.context, instruction].filter(Boolean).join("\n\n") };
  }
  const now = options.now ?? new Date();

  let request: BuiltRequest;
  try {
    request = buildRequest({
      mode: options.mode,
      prompt: options.prompt,
      sizes,
      current: options.current,
      now,
      context: options.context,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    emit({ type: "error", message });
    return { design: undefined, attempts: 0, ok: false, error: message };
  }

  let attempts = 0;
  let design: unknown;
  let checked: ValidationResult | undefined;
  // A photo or bigger text does not make it another widget, so it keeps its name.
  const oldName = options.mode === "edit" && onlyAdds(options.prompt) && /\b(photo|picture|bigger|larger)/i.test(options.prompt) ? (options.current as { name?: unknown } | undefined)?.name : undefined;
  const compatible = (request: BuiltRequest): BuiltRequest => options.fineCharts ? request : {
    ...request,
    system: request.system + "\nThis client supports ordinary bars, lines and rings only. Omit meter, detail, colors, scale and minSpan on charts. Use a ring with a square frame for a fraction.",
  };
  const known = (design: unknown): unknown => {
    const named = keepRefs(typeof oldName === "string" && isObject(design) ? { ...design, name: oldName } : design, options.current);
    const supported = options.fineCharts ? named : basicCharts(named);
    const candidate = options.fonts ? supported : basicFonts(supported);
    if (!edit || candidate === undefined) return candidate;
    // Apply the same boundary to streaming previews, repairs and vision revisions.
    const layouts = { ...edit.original };
    if (isObject(candidate) && isObject(candidate.layouts)) {
      for (const size of edit.added) {
        if (size in candidate.layouts) layouts[size] = candidate.layouts[size];
      }
    }
    return { ...edit.current, layouts };
  };
  let lastText = "";
  let checkerRepairs = 0;
  let fitRepairs = 0;
  let visionRoundsDone = 0;
  const startedMs = Date.now();
  let fallback: { design: unknown; check: ValidationResult } | undefined;
  /** The best design so far that works but misses a wish. Better than an error once the attempts are spent. */
  let spare: { design: unknown; check: ValidationResult } | undefined;
  let spareIssues = Infinity;
  const versions: unknown[] = [];
  const checks = new Map<unknown, ValidationResult>();
  let ahead: Ahead | undefined;
  /** A few light pictures of what the widget becomes. Without them the review still runs. */
  const renderLater = async (version: unknown): Promise<ReviewImage[]> => {
    const images: ReviewImage[] = [];
    for (const moment of moments(version, now, options.timeZone).slice(0, sizes.length > 2 ? 1 : 2)) {
      if (options.signal?.aborted) break;
      const drawn = await Promise.resolve(options.renderForReview!(moment.design, sizes, moment)).catch(() => []);
      images.push(...drawn.filter((image) => !image.dark && !image.preview).map((image) => ({ ...image, moment: moment.label })));
    }
    return images;
  };
  const pictures = new Map<unknown, ReviewImage[]>();
  /** Each version is drawn once, for its review and for the judge. */
  const render = async (version: unknown): Promise<ReviewImage[]> => {
    const known = pictures.get(version);
    if (known) return known;
    const current = reviewAppearances(await options.renderForReview!(version, sizes));
    const images = current.length === 0 ? [] : [...current, ...await renderLater(version).catch(() => [])];
    pictures.set(version, images);
    return images;
  };
  const startReview = async (version: unknown): Promise<Ahead | undefined> => {
    const images = await render(version).catch(() => []);
    if (images.length === 0 || options.signal?.aborted) return undefined;
    return startAhead(options.provider, compatible(buildVisionRevisionRequest({ prompt: options.prompt, edit: options.mode === "edit", sizes, current: version, images, now, context: options.context })), images.length, options.signal);
  };
  const finish = (version: unknown, check: ValidationResult): GenerateResult => {
    // The studio pairs the last check in the stream with the chosen design.
    if (check !== checked) emit({ type: "checked", result: check });
    emit({ type: "done", design: version, attempts, ok: true });
    return { design: version, attempts, ok: true, check };
  };
  /** Only when there is a choice, and only while the build is still quick: the last version already answers the review. */
  const pickBest = async (candidates: unknown[]): Promise<{ index: number } | undefined> =>
    options.provider.supportsImages !== false && options.judgeSelect && options.renderForReview && candidates.length > 1 && Date.now() - startedMs < 40_000
      ? await judgeAmongVersions({ ...options, renderForReview: render }, candidates, sizes, now)
      : undefined;

  try {
    for (let attempt = 1; attempt <= MAX_ATTEMPTS; attempt++) {
      attempts = attempt;
      let emittedLength = 0;
      let streaming = "";
      const started = ahead;
      ahead = undefined;
      const onDelta = (chunk: string): void => {
        streaming += chunk;
        emit({ type: "delta", text: chunk });
        const partial = parsePartialJson(streaming);
        if (partial === undefined || (isObject(partial) && "keep" in partial)) return;
        const length = JSON.stringify(partial).length;
        if (length > emittedLength) {
          emittedLength = length;
          emit({ type: "partial", design: known(blankLogos(partial)) });
        }
      };
      lastText = await (started ? started.open(onDelta) : streamOnce(options.provider, compatible(request), onDelta, options.signal, options.silentMs));

      const reply = extractJsonObject(lastText);
      // The reviewer saw the pictures and found nothing to fix.
      if (fallback !== undefined && isObject(reply) && reply["keep"] === true) {
        const picked = await pickBest(versions);
        if (picked !== undefined) emit({ type: "judge", pick: picked.index, count: versions.length });
        const chosen = picked === undefined ? fallback.design : versions[picked.index];
        return finish(chosen, checks.get(chosen) ?? fallback.check);
      }
      let parsed = prepareCopy(known(await drawLogos(alignFrames(buttonFills(softStrips(wholeDays(plainDashes(reply))))))));
      // A broken revision never costs the user the design that already passed.
      if (parsed === undefined && fallback !== undefined) {
        return finish(fallback.design, fallback.check);
      }
      if (parsed === undefined) {
        const message = "The model did not return a complete JSON object.";
        // Extra attempts are spent only while the latest reply produced no
        // complete JSON object. A truncated repair reply restarts fresh
        // below instead of ending the generation, even when an earlier
        // attempt parsed. The four-attempt loop bound still applies.
        if (attempt < MAX_ATTEMPTS && lastText.trim().length > 0) {
          const repairErrors: Issue[] = [
            { path: "$", code: "output-not-json", message: `Return exactly one complete JSON object with no prose or fences. ${jsonProblem(lastText)}` },
          ];
          emit({ type: "repair", errors: issuePayload(repairErrors) });
          emit({ type: "step", id: "repair", label: repairLabel(repairErrors), state: "running" });
          // A truncated reply carries no design to repair, and quoting it back
          // invites the model to repeat the same over-long output. Restart
          // from the original request with a compactness instruction instead.
          const fresh = buildRequest({
            mode: options.mode,
            prompt: options.prompt,
            sizes,
            current: options.current,
            now,
            context: options.context,
          });
          fresh.messages.push({
            role: "user",
            content:
              "Your previous reply was not one complete JSON object, most likely because it was truncated. Regenerate the complete design from scratch in a compact form: put repeated values in data arrays, render them with foreach, define each repeated node once, and drop optional decoration before dropping required content. Return exactly one complete JSON object.",
          });
          request = fresh;
          continue;
        }
        if (spare !== undefined) return finish(spare.design, spare.check);
        emit({ type: "error", message });
        return { design: undefined, attempts, ok: false, error: message };
      }

      const web = options.liveValues?.(parsed);
      checked = withSizeIssues(validate(parsed, { now, web }), sizes, parsed);
      let later = checked.ok ? laterFitIssues(parsed, checked, now, web, options.timeZone) : [];
      if (checked.ok && options.mode === "create") {
        const flexible = flexibleLines(parsed, [...checked.findings, ...later]);
        if (flexible !== parsed) {
          const check = withSizeIssues(validate(flexible, { now, web }), sizes, flexible);
          // An automatic adjustment must fix every cut and introduce no
          // new repair or error now or in the later sampled states.
          if (check.ok && check.findings.every(f => f.action !== "repair") &&
              laterFitIssues(flexible, check, now, web, options.timeZone).length === 0) {
            parsed = flexible;
            checked = check;
            later = [];
          }
        }
      }
      design = parsed;
      checked = withSizeIssues(validate(parsed, { now, web: options.liveValues?.(parsed) }), sizes, parsed, edit);
      const warningFindings = checked.findings.filter((finding) => finding.severity === "warning");
      const fitIssues = [
        ...warningFindings.filter((finding) => finding.action === "repair" && isFitCode(finding.code)),
        ...later,
      ];
      const faults = warningFindings.filter((finding) => finding.action === "repair" && !isFitCode(finding.code));
      // One fit repair per generation, or up to three while the content is
      // still cut off. It may land on a later attempt when checker errors came first.
      const cutOff = fitIssues.some((issue) => issue.code === "content-too-tall");
      const cutWord = checked.warnings.some((issue) => ["text-overflow", "text-ellipsis", "text-clipped", "text-collision"].includes(issue.code));
      const losesContent = fitIssues.some((issue) => CUT_CODES.has(issue.code));
      // Reject a regression before buying a repair, a visual review or a vote.
      // A previous version only enters this pool after passing every sampled state.
      if (losesContent && versions.length > 0) {
        const previous = versions[versions.length - 1];
        emit({ type: "checked", result: checked });
        return finish(previous, checks.get(previous)!);
      }
      const needsFit = (fitRepairs === 0 || (fitRepairs === 1 && cutWord) || (fitRepairs < 3 && cutOff)) && attempt < (cutOff ? MAX_ATTEMPTS : 4) && fitIssues.length > 0;
      // Harmless in a saved design, but a new one would show a dead value or a repairable fault.
      const mustFix = !checked.ok || (faults.length > 0 && (fallback !== undefined || (checkerRepairs < 2 && attempt < 4)));
      const maxVisionRounds = Math.max(0, Math.floor(options.visionRounds ?? 1));
      const canReview = options.provider.supportsImages !== false && !mustFix && !needsFit && !losesContent && attempt < 4 && options.visionRevise === true && options.renderForReview !== undefined &&
        visionRoundsDone < maxVisionRounds &&
        // A second look is worth the wait only while the build is still quick.
        (visionRoundsDone === 0 || Date.now() - startedMs < 40_000);
      // Most designs pass the fact check, so the review does not wait for it.
      const review = canReview ? startReview(parsed) : undefined;
      const same = JSON.stringify(parsed);
      // The judge goes by looks and would take back a draft that was refused for being cut off.
      const candidates = losesContent || versions.some((v) => JSON.stringify(v) === same) ? versions : [...versions, parsed];
      let extra: (Issue | Finding)[] = [];
      try {
        extra = checked.ok ? [...(await options.extraCheck?.(parsed) ?? [])] : [];
      } catch (error) {
        void review?.then((early) => early?.cancel());
        throw error;
      }
      if (extra.length > 0 && extra.every((issue) => SOFT_CODES.includes(issue.code)) && extra.length <= spareIssues) {
        spare = { design: parsed, check: checked };
        spareIssues = extra.length;
      }
      // Worth a repair, but once the repairs are spent a valid widget beats an error.
      if (fallback !== undefined || (checkerRepairs < 2 && attempt < 4)) extra.push(...faults);
      if (extra.length > 0) {
        const knownFindings = new Set(checked.findings.map((finding) => `${finding.code}|${finding.path}|${finding.message}`));
        const extraFindings = extra
          .map((issue) => resolveFinding(issue, "error"))
          .filter((finding) => !knownFindings.has(`${finding.code}|${finding.path}|${finding.message}`));
        checked = {
          ...checked,
          ok: false,
          errors: [...checked.errors, ...issuePayload(extra)],
          findings: [...checked.findings, ...extraFindings],
        };
        void review?.then((early) => early?.cancel());
      }
      emit({ type: "checked", result: checked });

      // A vision revision that breaks the checker falls back to the
      // checker-passing design it was asked to improve.
      if (fallback !== undefined && !checked.ok) {
        return finish(fallback.design, fallback.check);
      }

      if (checked.ok) {
        options.onUsable?.(parsed);
        if (candidates !== versions) {
          versions.push(parsed);
          checks.set(parsed, checked);
        }
        if (needsFit) {
          fitRepairs++;
          // It works, if tightly. A repair that comes back broken must not lose it.
          spare = { design: parsed, check: checked };
          spareIssues = 0;
          emit({ type: "repair", errors: issuePayload(fitIssues) });
          emit({ type: "step", id: "repair", label: repairLabel(fitIssues), state: "running" });
          request = buildRepairRequest({ sizes, current: parsed, errors: fitIssues, now, context: options.context });
          continue;
        }
        if (review !== undefined) {
          visionRoundsDone++;
          ahead = await review;
          if (ahead !== undefined) {
            fallback = { design: parsed, check: checked };
            emit({ type: "revise", images: ahead.images });
            continue;
          }
        }
        const picked = await pickBest(versions);
        if (picked !== undefined) {
          emit({ type: "judge", pick: picked.index, count: versions.length });
          return finish(versions[picked.index], checks.get(versions[picked.index])!);
        }
        return finish(parsed, checked);
      }

      if (checkerRepairs < 4 && attempt < MAX_ATTEMPTS) {
        checkerRepairs++;
        // Fit problems go along, or they would cost a repair of their own.
        const errors = [...checked.errors, ...fitIssues];
        emit({ type: "repair", errors: issuePayload(errors) });
        emit({ type: "step", id: "repair", label: repairLabel(errors), state: "running" });
        request = buildRepairRequest({ sizes, current: parsed, errors, now, context: options.context });
        continue;
      }
      break;
    }
  } catch (error) {
    if (fallback !== undefined && !options.signal?.aborted) {
      return finish(fallback.design, fallback.check);
    }
    const message = error instanceof Error ? error.message : String(error);
    emit({ type: "error", message: plainFailure(message) });
    return { design, attempts, ok: false, check: checked, error: message };
  }

  if (spare !== undefined) return finish(spare.design, spare.check);
  // The person reads this. The checker's own words are in the repair events and in check.
  const message = "The design kept failing Sill's checks. Try again, or describe it a different way.";
  emit({ type: "error", message });
  return { design, attempts, ok: false, check: checked, error: message };
}
