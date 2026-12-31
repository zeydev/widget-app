// HTML renderer for the Sill widget language.
//
// This is the development twin of the SwiftUI renderer. It draws one widget
// frame as a self contained HTML fragment. It uses no DOM APIs, so Node, Deno,
// and the browser can all run it.
//
// Layout follows SwiftUI rather than generic web layout:
// - A stack shrinks to its content unless a frame or a flexible child makes it
//   fill the space it was proposed.
// - A spacer expands along the parent's main axis and keeps a minimum length.
// - maxWidth or maxHeight "infinity" makes a frame fill its proposal.
// - The modifier order in docs/widget-language.md is applied literally, each
//   modifier as a wrapper element around the previous result.
//
// The renderer never throws. A node that fails or has an unknown type becomes a
// small red outline so the studio and the gallery keep rendering.

import { artHtml } from "./art.ts";
import { chartBreaks, chartRange, chartResample, chartSlotOf, chartSlots, dialTicks, meterPlan, meterPosition } from "./chart.ts";
import { chartValue, contrastRatio, parseHex } from "./checker.ts";
import type { Rgb } from "./checker.ts";
import { evaluate, interpolate, isTruthy } from "./expr.ts";
import type { Ctx } from "./expr.ts";
import { MAX_LIST_ITEMS } from "./limits.ts";
import { FONTS, fontFace, fontWidth } from "./fonts.ts";
import { previewLineWidth } from "./glyphs.ts";
import { symbolSvg } from "./symbols.ts";
import type { WidgetSize } from "./types.ts";

const DEFAULT_FONT = FONTS["default"].css;

export const CANVAS: Record<WidgetSize, { w: number; h: number }> = {
  small: { w: 170, h: 170 },
  medium: { w: 364, h: 170 },
  large: { w: 364, h: 382 },
};

export type RenderOptions = {
  ctx?: Ctx;
  dark?: boolean;
  scale?: number;
  imageResolver?: (ref: string) => string | null;
  /** When true, each design node's outer element carries data-sill-path for layout checks. */
  paths?: boolean;
};

type Palette = Record<string, string>;
type Node = { type?: unknown; [key: string]: unknown };
type Axis = "row" | "column" | "none";
type Align = "leading" | "center" | "trailing" | "top" | "bottom" |
  "topLeading" | "topTrailing" | "bottomLeading" | "bottomTrailing";
type Style = Record<string, string | number | undefined>;
type Box = { style: Style; html: string; path?: string; errorBox?: boolean };

type RenderState = {
  ctx: Ctx;
  dark: boolean;
  palette: Palette;
  paletteDark: Palette;
  imageResolver?: (ref: string) => string | null;
  paths: boolean;
  uid: number;
};

// Seeds SVG paint ids so many widgets can share one page without id clashes.
let renderSequence = 0;

// ---------- small helpers ----------

function isObj(v: unknown): v is Record<string, unknown> {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function isNum(v: unknown): v is number {
  return typeof v === "number" && Number.isFinite(v);
}

function numOr(v: unknown, fallback: number): number {
  return isNum(v) ? v : fallback;
}

function clamp(v: number, lo: number, hi: number): number {
  return v < lo ? lo : v > hi ? hi : v;
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function cssName(key: string): string {
  if (key.startsWith("Webkit")) {
    return "-webkit" + key.slice(6).replace(/[A-Z]/g, (m) => "-" + m.toLowerCase());
  }
  return key.replace(/[A-Z]/g, (m) => "-" + m.toLowerCase());
}

function styleAttr(style: Style): string {
  let out = "";
  for (const key of Object.keys(style)) {
    const value = style[key];
    if (value === undefined || value === null || value === "") continue;
    out += `${cssName(key)}:${value};`;
  }
  return escapeHtml(out);
}

const ERROR_BOX_ATTR = 'data-sill-error-box="true"';
const MISSING_LAYOUT_ATTR = 'data-sill-missing-layout="true"';

function div(box: Box): string {
  const path = box.path === undefined ? "" : ` data-sill-path="${escapeHtml(box.path)}"`;
  const error = box.errorBox === true ? ` ${ERROR_BOX_ATTR}` : "";
  return `<div style="${styleAttr(box.style)}"${path}${error}>${box.html}</div>`;
}

function tagBox(box: Box, state: RenderState, path: string | undefined): Box {
  return state.paths && path !== undefined ? { ...box, path } : box;
}

function wrap(box: Box, style: Style): Box {
  return { style, html: div(box) };
}

function childList(node: Node): Node[] {
  const children = node["children"];
  return Array.isArray(children) ? (children as Node[]) : [];
}

// ---------- colour ----------

const HEX_RE = /^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$/;

function resolveColor(state: RenderState, value: unknown, depth = 0): string {
  if (typeof value !== "string") return "#000000";
  if (HEX_RE.test(value)) return value;
  if (depth > 8) return "#000000";
  const light = state.palette[value];
  const dark = state.paletteDark[value];
  const next = state.dark ? (dark ?? light) : (light ?? dark);
  if (typeof next !== "string") return "#000000";
  return resolveColor(state, next, depth + 1);
}

function stopCss(state: RenderState, stop: unknown): string {
  if (!isObj(stop)) return "transparent";
  const color = resolveColor(state, stop["color"]);
  const at = stop["at"];
  return isNum(at) ? `${color} ${clamp(at, 0, 1) * 100}%` : color;
}

function gradientCss(state: RenderState, gradient: Record<string, unknown>): string {
  const stopsRaw = Array.isArray(gradient["stops"]) ? (gradient["stops"] as unknown[]) : [];
  const stops = stopsRaw.map((s) => stopCss(state, s)).join(", ");
  if (gradient["kind"] === "radial") {
    const center = isObj(gradient["center"]) ? gradient["center"] : {};
    const cx = clamp(numOr(center["x"], 0.5), 0, 1) * 100;
    const cy = clamp(numOr(center["y"], 0.5), 0, 1) * 100;
    const radius = clamp(numOr(gradient["radius"], 0.5), 0, 4) * 100;
    return `radial-gradient(ellipse ${radius}% ${radius}% at ${cx}% ${cy}%, ${stops})`;
  }
  // Angle convention: 0 points right (leading to trailing), 90 points down,
  // growing clockwise, matching the common SwiftUI angle helper. CSS measures
  // from the top, so the CSS angle is Swift angle + 90.
  const cssAngle = 90 + numOr(gradient["angle"], 0);
  return `linear-gradient(${cssAngle}deg, ${stops})`;
}

function fillStyle(state: RenderState, fill: unknown): Style {
  if (typeof fill === "string") return { backgroundColor: resolveColor(state, fill) };
  if (isObj(fill)) {
    return {
      backgroundImage: gradientCss(state, fill),
      backgroundRepeat: "no-repeat",
      backgroundSize: "100% 100%",
    };
  }
  return {};
}

// ---------- geometry ----------

function paddingOf(node: Node): { t: number; r: number; b: number; l: number } {
  const p = node["padding"];
  if (isNum(p)) {
    const v = clamp(p, 0, 64);
    return { t: v, r: v, b: v, l: v };
  }
  if (!isObj(p)) return { t: 0, r: 0, b: 0, l: 0 };
  const horizontal = numOr(p["horizontal"], 0);
  const vertical = numOr(p["vertical"], 0);
  return {
    t: numOr(p["top"], vertical),
    r: numOr(p["trailing"], horizontal),
    b: numOr(p["bottom"], vertical),
    l: numOr(p["leading"], horizontal),
  };
}

function frameOf(node: Node): Record<string, unknown> | null {
  const f = node["frame"];
  return isObj(f) ? f : null;
}

function hasFixedWidth(node: Node): boolean {
  const f = frameOf(node);
  return isNum(f?.["width"]);
}

function hasFixedHeight(node: Node): boolean {
  const f = frameOf(node);
  return isNum(f?.["height"]);
}

/** A frame that fills makes the stack around it fill too, as it does on the phone. */
function asksFor(node: Node, side: "maxWidth" | "maxHeight"): boolean {
  return !(side === "maxWidth" ? hasFixedWidth(node) : hasFixedHeight(node)) && frameOf(node)?.[side] === "infinity";
}

function fillsWidth(node: Node, depth = 0): boolean {
  if (depth > 14 || !isObj(node)) return false;
  if (hasFixedWidth(node)) return false;
  const type = node["type"];
  if (type === "vstack" || type === "zstack") {
    return childList(node).some((c) => asksFor(c, "maxWidth") || fillsWidth(c, depth + 1));
  }
  if (type === "hstack") {
    return childList(node).some((c) => c["type"] === "spacer" || asksFor(c, "maxWidth") || fillsWidth(c, depth + 1));
  }
  if (type === "foreach") {
    const child = node["child"];
    return isObj(child) ? fillsWidth(child as Node, depth + 1) : false;
  }
  return type === "shape" || type === "gradient" || type === "path" || type === "arc" ||
    type === "bars" || type === "image" || type === "ring" || type === "meter";
}

function fillsHeight(node: Node, depth = 0): boolean {
  if (depth > 14 || !isObj(node)) return false;
  if (hasFixedHeight(node)) return false;
  const type = node["type"];
  if (type === "vstack" || type === "zstack") {
    return childList(node).some((c) => c["type"] === "spacer" || asksFor(c, "maxHeight") || fillsHeight(c, depth + 1));
  }
  if (type === "hstack") {
    return childList(node).some((c) => asksFor(c, "maxHeight") || fillsHeight(c, depth + 1));
  }
  if (type === "foreach") {
    const child = node["child"];
    return isObj(child) ? fillsHeight(child as Node, depth + 1) : false;
  }
  return type === "shape" || type === "gradient" || type === "path" || type === "arc" ||
    type === "bars" || type === "image" || type === "ring" || type === "meter";
}

// A node is flexible for its parent when its frame fills, or when its own
// content makes it take the proposed size.
function flexW(node: Node): boolean {
  if (hasFixedWidth(node)) return false;
  const f = frameOf(node);
  if (f?.["maxWidth"] === "infinity") return true;
  return fillsWidth(node);
}

function flexH(node: Node): boolean {
  if (hasFixedHeight(node)) return false;
  const f = frameOf(node);
  if (f?.["maxHeight"] === "infinity") return true;
  return fillsHeight(node);
}

/** Whether a stack takes all the width it is offered, or hugs its parts so that its frame can place it. */
function stackStretches(node: Node, depth = 0): boolean {
  const type = node["type"];
  if (depth > 14 || (type !== "vstack" && type !== "hstack" && type !== "zstack" && type !== "foreach")) return true;
  const parts = type === "foreach" ? [node["child"]].filter(isObj) as Node[] : childList(node);
  return parts.some((part) => {
    if (hasFixedWidth(part)) return false;
    if (flexW(part)) return true;
    if (part["type"] === "spacer") return type === "hstack";
    if (part["type"] === "divider") return type !== "hstack";
    return ["vstack", "hstack", "zstack", "foreach"].includes(String(part["type"])) && stackStretches(part, depth + 1);
  });
}

function contentWidth(node: Node, availW: number | null): number | null {
  let w = availW;
  const f = frameOf(node);
  if (isNum(f?.["width"])) w = f["width"] as number;
  else if (isNum(f?.["maxWidth"])) w = w === null ? (f["maxWidth"] as number) : Math.min(w, f["maxWidth"] as number);
  if (isNum(f?.["minWidth"])) w = Math.max(w ?? 0, f["minWidth"] as number);
  const pad = paddingOf(node);
  return w === null ? null : Math.max(0, w - pad.l - pad.r);
}

function alignmentParts(alignment: unknown): { h: string; v: string } {
  switch (alignment as Align | undefined) {
    case "leading":
    case "topLeading":
    case "bottomLeading":
      return { h: "flex-start", v: alignment === "topLeading" ? "flex-start" : alignment === "bottomLeading" ? "flex-end" : "center" };
    case "trailing":
    case "topTrailing":
    case "bottomTrailing":
      return { h: "flex-end", v: alignment === "topTrailing" ? "flex-start" : alignment === "bottomTrailing" ? "flex-end" : "center" };
    case "top":
      return { h: "center", v: "flex-start" };
    case "bottom":
      return { h: "center", v: "flex-end" };
    default:
      return { h: "center", v: "center" };
  }
}

function justifyFrom(value: unknown): string {
  return value === "leading" ? "flex-start" : value === "trailing" ? "flex-end" : "center";
}

function alignFrom(value: unknown): string {
  return value === "top" ? "flex-start" : value === "bottom" ? "flex-end" : "center";
}

// ---------- text estimate ----------

function estimatedLineCount(
  text: string,
  size: number,
  factor: number,
  tracking: number,
  availW: number,
): number {
  if (text.length === 0) return 1;
  const charW = size * factor + tracking * size;
  if (availW <= 0) return Number.POSITIVE_INFINITY;
  let lines = 0;
  for (const segment of text.split("\n")) {
    const words = segment.split(/\s+/).filter((w) => w.length > 0);
    if (words.length === 0) {
      lines += 1;
      continue;
    }
    let current = 0;
    let segLines = 1;
    for (const word of words) {
      const wordW = [...word].length * charW;
      if (wordW > availW) {
        if (current > 0) {
          segLines++;
          current = 0;
        }
        const extra = Math.ceil(wordW / availW) - 1;
        segLines += extra;
        current = wordW - extra * availW;
      } else if (current === 0) {
        current = wordW;
      } else if (current + charW + wordW <= availW) {
        current += charW + wordW;
      } else {
        segLines++;
        current = wordW;
      }
    }
    lines += segLines;
  }
  return lines;
}

// ---------- base nodes ----------

function baseStack(node: Node, axis: "row" | "column", ctx: Ctx, state: RenderState, availW: number | null, path?: string): Box {
  const spacing = numOr(node["spacing"], 8);
  const align = axis === "column"
    ? justifyFrom(node["alignment"])
    : alignFrom(node["alignment"]);
  const innerW = contentWidth(node, availW);
  const style: Style = {
    display: "flex",
    flexDirection: axis,
    gap: `${Math.max(0, spacing)}px`,
    justifyContent: "flex-start",
    alignItems: align,
    minWidth: 0,
    minHeight: 0,
    maxWidth: "100%",
  };
  if (fillsWidth(node)) style["width"] = "100%";
  if (fillsHeight(node)) style["height"] = "100%";
  const html = renderChildren(node, axis, innerW, ctx, state, path);
  return { style, html };
}

function baseZStack(node: Node, ctx: Ctx, state: RenderState, availW: number | null, path?: string): Box {
  const align = alignmentParts(node["alignment"]);
  const innerW = contentWidth(node, availW);
  const boxes = expandChildren(node, "none", innerW, state, ctx, path);
  const html = boxes.map((b) => {
    b.style["gridArea"] = "1 / 1";
    // A see-through layer would otherwise cover the ones after it.
    b.style["position"] ??= "relative";
    b.style["zIndex"] ??= 0;
    return div(b);
  }).join("");
  return {
    style: {
      display: "grid",
      gridTemplateColumns: "1fr",
      gridTemplateRows: "1fr",
      justifyItems: align.h,
      alignItems: align.v,
      minWidth: 0,
      minHeight: 0,
      maxWidth: "100%",
      ...(fillsWidth(node) ? { width: "100%" } : {}),
      ...(fillsHeight(node) ? { height: "100%" } : {}),
    },
    html,
  };
}

/** Use the layout solver's glyph measurements. Leave a little room for
 * different system fonts in the preview and on the phone. */
function singleLineWidth(text: string, font: Record<string, unknown>, node: Node, size: number): number {
  const tracking = numOr(node["tracking"], 0) * size;
  // Use the wider measured face for medium-weight single lines. Wrapped
  // paragraphs keep the layout solver's own line-break estimates.
  const weight = weightNumber(String(font["weight"]));
  const face = String(font["design"] ?? "default");
  return previewLineWidth(text, face, weight, size, tracking, node["monospacedDigits"] === true);
}

function baseText(node: Node, ctx: Ctx, state: RenderState, availW: number | null): Box {
  const raw = typeof node["value"] === "string" ? node["value"] : "";
  let text = interpolate(raw, ctx);
  if (node["uppercase"] === true) text = text.toUpperCase();

  const font = isObj(node["font"]) ? node["font"] as Record<string, unknown> : {};
  let size = clamp(numOr(font["size"], 13), 1, 200);
  const design = typeof font["design"] === "string" ? font["design"] : "default";
  const weightName = typeof font["weight"] === "string" ? font["weight"] : "regular";
  const weight = weightNumber(weightName);
  const tracking = isNum(node["tracking"]) ? node["tracking"] as number : 0;
  const lineLimit = isNum(node["lineLimit"]) ? Math.max(1, Math.round(node["lineLimit"] as number)) : null;
  const minScale = isNum(node["minimumScaleFactor"])
    ? clamp(node["minimumScaleFactor"] as number, 0.1, 1)
    : null;

  // Only shrink when there is a line limit, a scale floor and a known width.
  const textAvail = contentWidth(node, availW);
  if (lineLimit !== null && minScale !== null && textAvail !== null && textAvail > 0) {
    const factor = fontWidth(font);
    if (lineLimit === 1) {
      const measured = singleLineWidth(text, font, node, size);
      if (measured > textAvail) size *= Math.max(minScale, textAvail / measured);
    } else if (estimatedLineCount(text, size, factor, tracking, textAvail) > lineLimit) {
      const charW = size * factor + tracking * size;
      const totalW = [...text.replace(/\n/g, " ")].length * charW;
      const scale = clamp(textAvail / totalW, minScale, 1);
      size = size * scale;
    }
  }

  const style: Style = {
    fontFamily: fontFace(design).css,
    fontSize: `${Number(size.toFixed(2))}px`,
    fontWeight: weight,
    // The line height of San Francisco. The padding keeps descenders from being clipped and takes no room.
    lineHeight: 1.2,
    paddingBottom: "0.15em",
    marginBottom: "-0.15em",
    letterSpacing: `${tracking}em`,
    color: resolveColor(state, node["color"]),
    textAlign: node["align"] === "center" ? "center" : node["align"] === "trailing" ? "right" : "left",
    minWidth: 0,
    maxWidth: "100%",
    overflowWrap: "anywhere",
  };
  if (node["monospacedDigits"] === true) style["fontVariantNumeric"] = "tabular-nums";
  if (lineLimit === 1) {
    style["whiteSpace"] = "nowrap";
    style["overflow"] = "hidden";
    style["textOverflow"] = "ellipsis";
  } else if (lineLimit !== null) {
    style["display"] = "-webkit-box";
    style["WebkitBoxOrient"] = "vertical";
    style["WebkitLineClamp"] = String(lineLimit);
    style["overflow"] = "hidden";
    style["whiteSpace"] = "pre-wrap";
  } else {
    style["whiteSpace"] = "pre-wrap";
  }
  return { style, html: escapeHtml(text) };
}

function weightNumber(name: string): number {
  switch (name) {
    case "ultraLight": return 100;
    case "thin": return 200;
    case "light": return 300;
    case "medium": return 500;
    case "semibold": return 600;
    case "bold": return 700;
    case "heavy": return 800;
    case "black": return 900;
    default: return 400;
  }
}

function baseSymbol(node: Node, ctx: Ctx, state: RenderState): Box {
  const size = clamp(numOr(node["fontSize"], 16), 1, 200);
  const color = resolveColor(state, node["color"]);
  const inner = symbolSvg(typeof node["name"] === "string" ? interpolate(node["name"], ctx).trim() : null);
  const html = inner === null
    ? `<div style="width:${(size * 0.78).toFixed(2)}px;height:${(size * 0.78).toFixed(2)}px;border-radius:24%;background:currentColor;opacity:.4"></div>`
    : `<svg viewBox="0 0 24 24" width="${size}" height="${size}" fill="currentColor" aria-hidden="true">${inner}</svg>`;
  return {
    style: {
      width: `${size}px`,
      height: `${size}px`,
      color,
      display: "flex",
      alignItems: "center",
      justifyContent: "center",
      flexShrink: 0,
    },
    html,
  };
}

function baseShape(node: Node, state: RenderState): Box {
  const shape = node["shape"];
  const radius = clamp(numOr(node["radius"], 0), 0, 60);
  const style: Style = { width: "100%", height: "100%" };
  const fill = node["fill"];
  if (typeof fill === "string") style["backgroundColor"] = resolveColor(state, fill);
  else if (isObj(fill)) Object.assign(style, fillStyle(state, fill));
  if (isObj(node["stroke"])) {
    const w = Math.max(0, numOr(node["strokeWidth"], 1));
    Object.assign(style, fillStyle(state, node["stroke"]));
    style["padding"] = `${w}px`;
    if (shape === "circle") style["borderRadius"] = "50%";
    else if (shape === "capsule") style["borderRadius"] = "9999px";
    else if (shape === "roundedRect") style["borderRadius"] = `${radius}px`;
    const inner: Style = { width: "100%", height: "100%" };
    if (typeof fill === "string") inner["backgroundColor"] = resolveColor(state, fill);
    else if (isObj(fill)) Object.assign(inner, fillStyle(state, fill));
    if (shape === "circle") inner["borderRadius"] = "50%";
    else if (shape === "capsule") inner["borderRadius"] = "9999px";
    else if (shape === "roundedRect") inner["borderRadius"] = `${Math.max(0, radius - w)}px`;
    return { style, html: div({ style: inner, html: "" }) };
  }
  if (node["stroke"] !== undefined) {
    style["border"] = `${Math.max(0, numOr(node["strokeWidth"], 1))}px solid ${resolveColor(state, node["stroke"])}`;
  }
  if (shape === "circle") style["borderRadius"] = "50%";
  else if (shape === "capsule") style["borderRadius"] = "9999px";
  else if (shape === "roundedRect") style["borderRadius"] = `${radius}px`;
  return { style, html: "" };
}

function pathData(commands: unknown): string {
  if (!Array.isArray(commands)) return "";
  let d = "";
  for (const cmd of commands) {
    if (!isObj(cmd)) continue;
    if (cmd["close"] === true) {
      d += "Z";
      continue;
    }
    const move = cmd["move"];
    const line = cmd["line"];
    const quad = cmd["quad"];
    const curve = cmd["curve"];
    const nums = (v: unknown): number[] =>
      Array.isArray(v) ? v.filter(isNum).map((n) => clamp(n as number, -4, 4)) : [];
    if (Array.isArray(move) && move.length >= 2) {
      const p = nums(move);
      if (p.length === 2) d += `M${p[0]} ${p[1]}`;
    } else if (Array.isArray(line) && line.length >= 2) {
      const p = nums(line);
      if (p.length === 2) d += `L${p[0]} ${p[1]}`;
    } else if (Array.isArray(quad) && quad.length >= 4) {
      const p = nums(quad);
      if (p.length === 4) d += `Q${p[0]} ${p[1]} ${p[2]} ${p[3]}`;
    } else if (Array.isArray(curve) && curve.length >= 6) {
      const p = nums(curve);
      if (p.length === 6) d += `C${p[0]} ${p[1]} ${p[2]} ${p[3]} ${p[4]} ${p[5]}`;
    }
  }
  return d;
}

function svgFill(state: RenderState, fill: unknown, id: string): string {
  if (typeof fill === "string") return resolveColor(state, fill);
  if (!isObj(fill)) return "none";
  const stops = Array.isArray(fill["stops"]) ? (fill["stops"] as unknown[]) : [];
  const stopHtml = stops.map((s) => {
    const color = resolveColor(state, isObj(s) ? s["color"] : null);
    const at = isObj(s) && isNum(s["at"]) ? clamp(s["at"] as number, 0, 1) : null;
    return `<stop offset="${at === null ? "0" : at}" stop-color="${color}"/>`;
  }).join("");
  if (fill["kind"] === "radial") {
    const center = isObj(fill["center"]) ? fill["center"] : {};
    const cx = clamp(numOr(center["x"], 0.5), 0, 1);
    const cy = clamp(numOr(center["y"], 0.5), 0, 1);
    const r = clamp(numOr(fill["radius"], 0.5), 0.001, 4);
    return `<defs><radialGradient id="${id}" cx="${cx}" cy="${cy}" r="${r}">${stopHtml}</radialGradient></defs>url(#${id})`;
  }
  const cssAngle = (90 + numOr(fill["angle"], 0)) * Math.PI / 180;
  const dx = Math.sin(cssAngle);
  const dy = -Math.cos(cssAngle);
  const span = Math.abs(dx) + Math.abs(dy);
  const x1 = clamp(0.5 - dx * span / 2, -1, 2);
  const y1 = clamp(0.5 - dy * span / 2, -1, 2);
  const x2 = clamp(0.5 + dx * span / 2, -1, 2);
  const y2 = clamp(0.5 + dy * span / 2, -1, 2);
  return `<defs><linearGradient id="${id}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">${stopHtml}</linearGradient></defs>url(#${id})`;
}

function basePath(node: Node, state: RenderState): Box {
  const d = pathData(node["commands"]);
  let defs = "";
  let fill = "none";
  let strokePaint: string | null = null;
  const paint = (value: unknown): string => {
    const id = `sill-paint-${state.uid++}`;
    const rendered = svgFill(state, value, id);
    if (rendered.startsWith("<defs>")) {
      const end = rendered.indexOf("</defs>") + 7;
      defs += rendered.slice(0, end);
      return rendered.slice(end);
    }
    return rendered;
  };
  if (node["fill"] !== undefined) fill = paint(node["fill"]);
  if (node["stroke"] !== undefined) strokePaint = paint(node["stroke"]);
  const strokeWidth = Math.max(0, numOr(node["strokeWidth"], 1));
  const strokeAttr = strokePaint === null
    ? ""
    : ` stroke="${strokePaint}" stroke-width="${strokeWidth}" vector-effect="non-scaling-stroke" stroke-linecap="round" stroke-linejoin="round"`;
  const svg = `<svg viewBox="0 0 1 1" preserveAspectRatio="none" width="100%" height="100%" aria-hidden="true">${defs}<path d="${d}" fill="${fill}"${strokeAttr}/></svg>`;
  return { style: { width: "100%", height: "100%" }, html: svg };
}

function baseArc(node: Node, ctx: Ctx, state: RenderState): Box {
  const f = frameOf(node);
  const W = Math.max(1, numOr(f?.["width"], 100));
  const H = Math.max(1, numOr(f?.["height"], 100));
  let defs = "";
  const paint = (value: unknown): string => {
    const id = `sill-paint-${state.uid++}`;
    const rendered = svgFill(state, value, id);
    if (rendered.startsWith("<defs>")) {
      const end = rendered.indexOf("</defs>") + 7;
      defs += rendered.slice(0, end);
      return rendered.slice(end);
    }
    return rendered;
  };
  const center = isObj(node["center"]) ? node["center"] : {};
  const cx = numOr(center["x"], 0.5) * W;
  const cy = numOr(center["y"], 0.5) * H;
  const radius = clamp(numOr(node["radius"], 0.5), 0.001, 4);
  const rx = radius * W;
  const ry = radius * H;
  const start = numOr(node["start"], 180);
  const end = numOr(node["end"], 360);
  const pointAt = (fraction: number): [number, number] => {
    const a = ((start + (end - start) * fraction) * Math.PI) / 180;
    return [cx + rx * Math.cos(a), cy + ry * Math.sin(a)];
  };
  const parts: string[] = [];
  if (node["stroke"] !== undefined) {
    const steps = 48;
    let d = "";
    for (let i = 0; i <= steps; i++) {
      const [px, py] = pointAt(i / steps);
      d += `${i === 0 ? "M" : "L"}${px.toFixed(2)} ${py.toFixed(2)}`;
    }
    const strokeWidth = Math.max(0, numOr(node["strokeWidth"], 3));
    parts.push(
      `<path d="${d}" fill="none" stroke="${paint(node["stroke"])}" stroke-width="${strokeWidth}" stroke-linecap="round"/>`,
    );
  }
  const marker = isObj(node["marker"]) ? node["marker"] : null;
  if (marker) {
    const atRaw = marker["at"];
    const atValue = typeof atRaw === "string" ? evaluate(atRaw, ctx) : atRaw;
    const fraction = isNum(atValue) ? clamp(atValue as number, 0, 1) : 0;
    const [px, py] = pointAt(fraction);
    // Lift moves the glyph outward from the arc centre, just above the
    // stroke, which is where a sun glyph sits on a sun path.
    const liftPx = clamp(numOr(marker["lift"], 0), 0, 0.5) * H;
    const dx = px - cx;
    const dy = py - cy;
    const len = Math.hypot(dx, dy) || 1;
    const mx = px + (dx / len) * liftPx;
    const my = py + (dy / len) * liftPx;
    const fill = typeof marker["fill"] === "string" ? resolveColor(state, marker["fill"]) : "#F5A83C";
    const haloColor = typeof marker["haloColor"] === "string" ? resolveColor(state, marker["haloColor"]) : fill;
    if (isNum(marker["halo"])) {
      const hr = (clamp(marker["halo"] as number, 0.01, 1.5) * H) / 2;
      parts.push(`<circle cx="${mx.toFixed(2)}" cy="${my.toFixed(2)}" r="${hr.toFixed(2)}" fill="${haloColor}" opacity="0.35"/>`);
    }
    const mr = (clamp(numOr(marker["size"], 0.09), 0.01, 0.6) * H) / 2;
    if (marker["rays"] === true) {
      const rayW = Math.max(0.8, mr * 0.32);
      for (let k = 0; k < 8; k++) {
        const ra = ((k * 45 + 22.5) * Math.PI) / 180;
        const x1 = mx + Math.cos(ra) * mr * 1.3;
        const y1 = my + Math.sin(ra) * mr * 1.3;
        const x2 = mx + Math.cos(ra) * mr * 2.1;
        const y2 = my + Math.sin(ra) * mr * 2.1;
        parts.push(`<line x1="${x1.toFixed(2)}" y1="${y1.toFixed(2)}" x2="${x2.toFixed(2)}" y2="${y2.toFixed(2)}" stroke="${fill}" stroke-width="${rayW.toFixed(2)}" stroke-linecap="round"/>`);
      }
    }
    parts.push(`<circle cx="${mx.toFixed(2)}" cy="${my.toFixed(2)}" r="${mr.toFixed(2)}" fill="${fill}"/>`);
  }
  const svg = `<svg viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" width="100%" height="100%" aria-hidden="true">${defs}${parts.join("")}</svg>`;
  return { style: { width: "100%", height: "100%" }, html: svg };
}

function baseGradient(node: Node, state: RenderState): Box {
  const gradient = node["gradient"];
  const style: Style = { width: "100%", height: "100%" };
  if (isObj(gradient)) Object.assign(style, fillStyle(state, gradient));
  return { style, html: "" };
}

function quadPoint(p0: number, p1: number, p2: number, t: number): number {
  const u = 1 - t;
  return u * u * p0 + 2 * u * t * p1 + t * t * p2;
}

function baseScene(node: Node, state: RenderState): Box {
  const f = frameOf(node);
  const W = Math.max(1, numOr(f?.["width"], 100));
  const H = Math.max(1, numOr(f?.["height"], 100));
  let defs = "";
  const paint = (value: unknown): string => {
    const id = `sill-paint-${state.uid++}`;
    const rendered = svgFill(state, value, id);
    if (rendered.startsWith("<defs>")) {
      const end = rendered.indexOf("</defs>") + 7;
      defs += rendered.slice(0, end);
      return rendered.slice(end);
    }
    return rendered;
  };
  const col = (v: unknown, fallback = "#000000"): string =>
    typeof v === "string" ? resolveColor(state, v) : fallback;
  const X = (v: unknown): number => clamp(numOr(v, 0), -0.2, 1.2) * W;
  const Y = (v: unknown): number => clamp(numOr(v, 0), -0.2, 1.2) * H;
  const parts: string[] = [];

  if (node["sky"] !== undefined) {
    parts.push(`<rect x="0" y="0" width="${W}" height="${H}" fill="${paint(node["sky"])}"/>`);
  }

  const sun = isObj(node["sun"]) ? node["sun"] : null;
  const sunX = sun ? X(sun["x"]) : 0;
  const sunY = sun ? Y(sun["y"]) : 0;
  const sunR = sun ? Math.max(0.5, clamp(numOr(sun["r"], 0.1), 0.01, 0.6) * H) : 0;
  const sunColor = sun ? col(sun["color"], "#F5A83C") : "#F5A83C";
  if (sun) {
    parts.push(`<circle cx="${sunX}" cy="${sunY}" r="${sunR}" fill="${sunColor}"/>`);
  }

  const ridges = Array.isArray(node["ridges"]) ? node["ridges"] : [];
  for (const ridge of ridges) {
    if (!isObj(ridge)) continue;
    const pts = (Array.isArray(ridge["points"]) ? ridge["points"] : [])
      .filter((p): p is unknown[] => Array.isArray(p) && p.length >= 2)
      .map((p) => [X(p[0]), Y(p[1])] as [number, number]);
    if (pts.length === 0) continue;
    let d = `M${pts[0][0]} ${pts[0][1]}`;
    for (let i = 1; i < pts.length; i++) {
      const [px, py] = pts[i - 1];
      const [cx, cy] = pts[i];
      const mx = (px + cx) / 2;
      const my = (py + cy) / 2;
      d += ` Q${px} ${py} ${mx} ${my}`;
    }
    const last = pts[pts.length - 1];
    d += ` L${last[0]} ${last[1]} L${W} ${H} L0 ${H} Z`;
    parts.push(`<path d="${d}" fill="${paint(ridge["color"])}"/>`);
  }

  const water = isObj(node["water"]) ? node["water"] : null;
  if (water) {
    const wy = Y(water["y"]);
    parts.push(`<rect x="0" y="${wy}" width="${W}" height="${H - wy}" fill="${paint(water["color"])}"/>`);
    if (water["reflectSun"] === true && sun) {
      // Water glints under the sun: short rounded dashes, never a solid
      // trapezoid slab (reviewers read the slab as an orphan shape).
      const len = (H - wy) * 0.45;
      const rw = sunR * 0.5;
      const gh = Math.max(1.2, sunR * 0.14);
      for (let i = 0; i < 3; i++) {
        const gy = wy + gh + (i * len) / 2.6;
        const gw = rw * (1.7 - i * 0.45);
        const off = (i % 2 === 0 ? -1 : 1) * rw * 0.18 * i;
        parts.push(
          `<rect x="${sunX - gw / 2 + off}" y="${gy}" width="${gw}" height="${gh}" rx="${gh / 2}" fill="${sunColor}" opacity="${0.5 - i * 0.13}"/>`,
        );
      }
    }
  }

  const subjects = Array.isArray(node["subjects"]) ? node["subjects"] : [];
  for (const subject of subjects) {
    if (!isObj(subject)) continue;
    const bx = X(subject["x"]);
    const baseY = Y(subject["baseY"]);
    const hh = Math.max(2, clamp(numOr(subject["height"], 0.3), 0.02, 1) * H);
    if (subject["kind"] === "boat") {
      const hullW = hh * 1.6;
      const hullColor = col(subject["hull"], "#2A1E17");
      const sailColor = col(subject["sail"], hullColor);
      const deck = baseY - hh * 0.18;
      const top = baseY - hh;
      parts.push(
        `<path d="M${bx - hullW / 2} ${deck} L${bx + hullW / 2} ${deck} L${bx + hullW * 0.32} ${baseY} L${bx - hullW * 0.32} ${baseY} Z" fill="${hullColor}"/>`,
      );
      parts.push(`<line x1="${bx}" y1="${deck}" x2="${bx}" y2="${top}" stroke="${hullColor}" stroke-width="${Math.max(1, hh * 0.045)}"/>`);
      const sailBase = baseY - hh * 0.3;
      parts.push(`<path d="M${bx} ${top + hh * 0.06} L${bx} ${sailBase} L${bx + hh * 0.55} ${sailBase} Z" fill="${sailColor}"/>`);
      parts.push(`<path d="M${bx} ${top + hh * 0.22} L${bx} ${sailBase} L${bx - hh * 0.42} ${sailBase} Z" fill="${sailColor}" opacity="0.85"/>`);
    } else if (subject["kind"] === "plant") {
      const fruitCount = Math.max(0, Math.min(8, Math.round(numOr(subject["fruit"], 3))));
      const fruitColor = col(subject["fruitColor"], "#D64541");
      const leafColor = col(subject["leafColor"], "#3E7C4F");
      const stemColor = col(subject["stemColor"], "#2F5D3A");
      const lean = hh * 0.12;
      const topX = bx + lean * 1.7;
      const topY = baseY - hh;
      const cxp = bx + lean;
      const cyp = baseY - hh * 0.55;
      parts.push(`<path d="M${bx} ${baseY} Q${cxp} ${cyp} ${topX} ${topY}" fill="none" stroke="${stemColor}" stroke-width="${Math.max(1, hh * 0.035)}"/>`);
      const leafRx = hh * 0.17;
      const leafRy = leafRx * 0.45;
      for (const t of [0.3, 0.5, 0.7, 0.88]) {
        const px = quadPoint(bx, cxp, topX, t);
        const py = quadPoint(baseY, cyp, topY, t);
        const side = t < 0.6 ? -1 : 1;
        const lx = px + side * leafRx * 0.9;
        const ly = py - leafRy * 0.4;
        parts.push(`<ellipse cx="${lx}" cy="${ly}" rx="${leafRx}" ry="${leafRy}" fill="${leafColor}" transform="rotate(${side * -32} ${lx} ${ly})"/>`);
      }
      const fr = hh * 0.075;
      for (let i = 0; i < fruitCount; i++) {
        const t = 0.32 + (0.6 * i) / Math.max(1, fruitCount);
        const px = quadPoint(bx, cxp, topX, t);
        const py = quadPoint(baseY, cyp, topY, t);
        const side = i % 2 === 0 ? -1 : 1;
        const fx = px + side * fr * 1.5;
        const fy = py + fr * 1.4;
        parts.push(`<line x1="${px}" y1="${py}" x2="${fx}" y2="${fy - fr * 0.4}" stroke="${stemColor}" stroke-width="${Math.max(1, hh * 0.02)}"/>`);
        parts.push(`<circle cx="${fx}" cy="${fy}" r="${fr}" fill="${fruitColor}"/>`);
      }
    } else if (subject["kind"] === "mound") {
      const color = col(subject["color"], "#4A7A52");
      const shade = col(subject["shade"], color);
      const mw = hh * 2.4;
      // Shaded dome sitting on baseY, with a lighter crown offset up-left.
      parts.push(
        `<path d="M${bx - mw / 2} ${baseY} Q${bx} ${baseY - hh * 2} ${bx + mw / 2} ${baseY} Z" fill="${shade}"/>`,
      );
      parts.push(
        `<path d="M${bx - mw / 2} ${baseY} Q${bx - mw * 0.08} ${baseY - hh * 1.82} ${bx + mw * 0.18} ${baseY - hh * 0.72} Q${bx + mw * 0.3} ${baseY - hh * 0.3} ${bx + mw / 2} ${baseY} Z" fill="${color}"/>`,
      );
    } else if (subject["kind"] === "lantern") {
      const glowColor = col(subject["color"], "#FFC46B");
      const postColor = col(subject["post"], "#2A2018");
      const pw = Math.max(1.5, hh * 0.055);
      const headY = baseY - hh;
      const headR = hh * 0.16;
      parts.push(`<rect x="${bx - pw / 2}" y="${headY + headR * 0.6}" width="${pw}" height="${baseY - headY - headR * 0.6}" fill="${postColor}"/>`);
      parts.push(`<path d="M${bx - pw * 2.2} ${baseY} L${bx + pw * 2.2} ${baseY} L${bx + pw * 1.2} ${baseY - hh * 0.05} L${bx - pw * 1.2} ${baseY - hh * 0.05} Z" fill="${postColor}"/>`);
      parts.push(`<circle cx="${bx}" cy="${headY}" r="${headR * 2.1}" fill="${glowColor}" opacity="0.3"/>`);
      parts.push(`<circle cx="${bx}" cy="${headY}" r="${headR}" fill="${glowColor}"/>`);
      parts.push(`<path d="M${bx - headR * 1.25} ${headY - headR * 0.55} L${bx + headR * 1.25} ${headY - headR * 0.55} L${bx} ${headY - headR * 1.45} Z" fill="${postColor}"/>`);
    } else if (subject["kind"] === "vine") {
      const stemColor = col(subject["stemColor"], "#2F5D3A");
      const leafColor = col(subject["leafColor"], "#3E7C4F");
      const fruitColor = col(subject["fruitColor"], "#D64541");
      const trellisColor = col(subject["trellis"], "#6B4A2F");
      const fruitCount = Math.max(0, Math.min(10, Math.round(numOr(subject["fruit"], 4))));
      // A trellised vine: two posts and rails, a near-straight stem wired to
      // them, leaves at the nodes, fruit hanging in clusters below the
      // nodes. Reads as a tomato vine on a support, never as fruit in a
      // tree canopy.
      const vw = hh * 0.85;
      const topY = baseY - hh;
      const pw = Math.max(1.2, hh * 0.045);
      parts.push(`<rect x="${(bx - vw / 2 - pw / 2).toFixed(2)}" y="${topY.toFixed(2)}" width="${pw.toFixed(2)}" height="${hh.toFixed(2)}" fill="${trellisColor}"/>`);
      parts.push(`<rect x="${(bx + vw / 2 - pw / 2).toFixed(2)}" y="${topY.toFixed(2)}" width="${pw.toFixed(2)}" height="${hh.toFixed(2)}" fill="${trellisColor}"/>`);
      for (const rf of [0.18, 0.48, 0.78]) {
        const ry2 = baseY - hh * rf;
        parts.push(`<line x1="${(bx - vw / 2).toFixed(2)}" y1="${ry2.toFixed(2)}" x2="${(bx + vw / 2).toFixed(2)}" y2="${ry2.toFixed(2)}" stroke="${trellisColor}" stroke-width="${Math.max(0.8, hh * 0.022)}"/>`);
      }
      const nodeFracs = [0.16, 0.38, 0.6, 0.82, 1];
      let stemD = `M${bx} ${baseY}`;
      nodeFracs.forEach((nf, i) => {
        const nx = bx + (i % 2 === 0 ? -1 : 1) * hh * 0.05;
        stemD += ` L${nx.toFixed(2)} ${(baseY - hh * nf).toFixed(2)}`;
      });
      parts.push(`<path d="${stemD}" fill="none" stroke="${stemColor}" stroke-width="${Math.max(1, hh * 0.035)}" stroke-linejoin="round"/>`);
      const leafRx = hh * 0.14;
      const leafRy = leafRx * 0.45;
      nodeFracs.forEach((nf, i) => {
        const side = i % 2 === 0 ? -1 : 1;
        const nx = bx + (i % 2 === 0 ? -1 : 1) * hh * 0.05;
        const ny = baseY - hh * nf;
        parts.push(`<ellipse cx="${(nx + side * leafRx * 0.95).toFixed(2)}" cy="${(ny - leafRy * 0.3).toFixed(2)}" rx="${leafRx.toFixed(2)}" ry="${leafRy.toFixed(2)}" fill="${leafColor}" transform="rotate(${side * -35} ${(nx + side * leafRx * 0.95).toFixed(2)} ${(ny - leafRy * 0.3).toFixed(2)})"/>`);
      });
      const fr = hh * 0.06;
      for (let i = 0; i < fruitCount; i++) {
        const nf = 0.14 + (0.72 * i) / Math.max(1, fruitCount);
        const side = i % 2 === 0 ? -1 : 1;
        const sx2 = bx + side * hh * 0.03;
        const sy2 = baseY - hh * nf;
        const fx = bx + side * hh * 0.17;
        const fy = sy2 + hh * 0.09;
        parts.push(`<line x1="${sx2.toFixed(2)}" y1="${sy2.toFixed(2)}" x2="${fx.toFixed(2)}" y2="${(fy - fr * 0.5).toFixed(2)}" stroke="${stemColor}" stroke-width="${Math.max(0.8, hh * 0.02)}"/>`);
        parts.push(`<circle cx="${fx.toFixed(2)}" cy="${fy.toFixed(2)}" r="${fr.toFixed(2)}" fill="${fruitColor}"/>`);
        if (i % 3 === 1) {
          parts.push(`<circle cx="${(fx + side * fr * 1.5).toFixed(2)}" cy="${(fy + fr * 0.7).toFixed(2)}" r="${(fr * 0.8).toFixed(2)}" fill="${fruitColor}"/>`);
        }
      }
    } else if (subject["kind"] === "bush") {
      const canopyColor = col(subject["canopy"], "#2F6136");
      const shadeColor = col(subject["shade"], canopyColor);
      const fruitColor = col(subject["fruitColor"], "#D64541");
      const fruitCount = Math.max(0, Math.min(10, Math.round(numOr(subject["fruit"], 0))));
      // Golden-angle lobe spiral rotated by an x seed, so bushes vary
      // instead of repeating one pictogram. Fruit sits on the canopy.
      const seed = Math.round(numOr(subject["x"], 0.5) * 997);
      const a0 = ((seed * 47) % 360) * (Math.PI / 180);
      const cyB = baseY - hh * 0.52;
      const trunkTop = baseY - hh * 0.3;
      const tw = hh * 0.045;
      parts.push(`<rect x="${bx - tw}" y="${trunkTop}" width="${tw * 2}" height="${baseY - trunkTop}" fill="${col(subject["stemColor"], "#4A3628")}"/>`);
      for (let i = 1; i < 6; i += 2) {
        const ang = a0 + i * 2.399963;
        const dist = hh * (0.06 + 0.05 * i);
        const lx = bx + Math.cos(ang) * dist;
        const ly = cyB + Math.sin(ang) * dist * 0.72;
        parts.push(`<circle cx="${lx}" cy="${ly}" r="${hh * (0.3 - 0.032 * i)}" fill="${shadeColor}"/>`);
      }
      parts.push(`<circle cx="${bx}" cy="${cyB}" r="${hh * 0.32}" fill="${canopyColor}"/>`);
      for (let i = 0; i < 6; i += 2) {
        const ang = a0 + i * 2.399963;
        const dist = hh * (0.06 + 0.05 * i);
        const lx = bx + Math.cos(ang) * dist;
        const ly = cyB + Math.sin(ang) * dist * 0.72;
        parts.push(`<circle cx="${lx}" cy="${ly}" r="${hh * (0.3 - 0.032 * i)}" fill="${canopyColor}"/>`);
      }
      const fr = Math.max(1.2, hh * 0.05);
      for (let i = 0; i < fruitCount; i++) {
        const ang = a0 + i * 2.2;
        const dist = hh * (0.14 + 0.06 * (i % 3));
        const fx = bx + Math.cos(ang) * dist * 1.2;
        const fy = cyB + Math.sin(ang) * dist * 0.9;
        parts.push(`<circle cx="${fx}" cy="${fy}" r="${fr}" fill="${fruitColor}"/>`);
      }
    } else if (subject["kind"] === "tree") {
      const canopyColor = col(subject["canopy"], "#3E7C4F");
      const trunkColor = col(subject["trunk"], "#4A3628");
      const fruitColor = col(subject["fruitColor"], "#D64541");
      const fruitCount = Math.max(0, Math.min(10, Math.round(numOr(subject["fruit"], 0))));
      const trunkTop = baseY - hh * 0.42;
      const tw = hh * 0.07;
      parts.push(`<path d="M${bx - tw} ${baseY} L${bx - tw * 0.5} ${trunkTop} L${bx + tw * 0.5} ${trunkTop} L${bx + tw} ${baseY} Z" fill="${trunkColor}"/>`);
      const cyC = baseY - hh * 0.72;
      const cr = hh * 0.3;
      parts.push(`<circle cx="${bx - cr * 0.55}" cy="${cyC + cr * 0.25}" r="${cr * 0.72}" fill="${canopyColor}"/>`);
      parts.push(`<circle cx="${bx + cr * 0.55}" cy="${cyC + cr * 0.25}" r="${cr * 0.72}" fill="${canopyColor}"/>`);
      parts.push(`<circle cx="${bx}" cy="${cyC}" r="${cr}" fill="${canopyColor}"/>`);
      for (let i = 0; i < fruitCount; i++) {
        const a = Math.PI * (0.35 + (1.3 * i) / Math.max(1, fruitCount)) ;
        const fx = bx + Math.cos(a) * cr * 0.95;
        const fy = cyC + Math.sin(a) * cr * 0.95;
        parts.push(`<circle cx="${fx}" cy="${fy}" r="${Math.max(1.2, hh * 0.045)}" fill="${fruitColor}"/>`);
      }
    }
  }

  return {
    style: { width: "100%", height: "100%" },
    html: `<svg viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" width="100%" height="100%" aria-hidden="true">${defs}${parts.join("")}</svg>`,
  };
}

function baseRing(node: Node, ctx: Ctx, state: RenderState): Box {
  const f = frameOf(node);
  const w = Math.max(1, numOr(f?.["width"], 100));
  const h = Math.max(1, numOr(f?.["height"], w));
  const lineWidth = clamp(numOr(node["lineWidth"], 4), 0.5, Math.min(w, h) / 2);
  const color = resolveColor(state, node["color"]);
  const track = node["track"] !== undefined ? resolveColor(state, node["track"]) : null;
  const progressValue = evaluate(typeof node["progress"] === "string" ? node["progress"] : "", ctx);
  const progress = isNum(progressValue) ? clamp(progressValue, 0, 1) : 0;
  const cx = w / 2;
  const cy = h / 2;
  if (node["detail"] === "fine") return fineDial(node, state, w, h, progress, color, track);
  const radius = Math.max(0, (Math.min(w, h) - lineWidth) / 2);
  const circumference = 2 * Math.PI * radius;
  const trackEl = track === null
    ? ""
    : `<circle cx="${cx}" cy="${cy}" r="${radius}" fill="none" stroke="${track}" stroke-width="${lineWidth}"/>`;
  const arc = `<circle cx="${cx}" cy="${cy}" r="${radius}" fill="none" stroke="${color}" stroke-width="${lineWidth}" stroke-linecap="round" stroke-dasharray="${circumference} ${circumference}" stroke-dashoffset="${circumference * (1 - progress)}" transform="rotate(-90 ${cx} ${cy})"/>`;
  return {
    style: { width: "100%", height: "100%" },
    html: `<svg viewBox="0 0 ${w} ${h}" width="100%" height="100%" aria-hidden="true">${trackEl}${arc}</svg>`,
  };
}

/** One bounded drawing for a ratio or an exact count. A partial mark
 * changes length so fractions still read with a monochrome Home Screen. */
function baseMeter(node: Node, ctx: Ctx, state: RenderState, availW: number | null): Box | null {
  const value = evaluate(typeof node["progress"] === "string" ? node["progress"] : "", ctx);
  if (!isNum(value)) return null;
  const frame = frameOf(node), pad = paddingOf(node);
  const w = Math.max(1, numOr(frame?.["width"], Math.min(availW ?? 138, numOr(frame?.["maxWidth"], Infinity))) - pad.l - pad.r);
  const h = Math.max(1, numOr(frame?.["height"], 24) - pad.t - pad.b);
  const { count, columns, rows, lean, gap } = meterPlan(w, h, isNum(node["cells"]) ? node["cells"] : undefined);
  const dx = (w - lean + gap) / columns, dy = (h + gap) / rows;
  const sw = dx - gap, sh = dy - gap, radius = Math.min(2.6, sw * 0.2, sh * 0.2);
  const lit = meterPosition(value, count), colors = chartColors(node, state);
  const track = node["track"] === undefined ? (state.dark ? "rgba(255,255,255,0.14)" : "rgba(0,0,0,0.12)") : resolveColor(state, node["track"]);
  const at = (n: number) => Number(n.toFixed(4));
  let svg = "";
  for (let i = 0; i < count; i++) {
    const x = i % columns * dx, y = Math.floor(i / columns) * dy;
    const mark = (fraction: number, fill: string, kind: string) => {
      const width = sw * fraction;
      const attrs = `data-meter="${kind}" fill="${fill}"`;
      return lean ? `<path ${attrs} d="M${at(x)} ${at(h)}l${at(lean)} ${at(-h)}h${at(width)}l${at(-lean)} ${at(h)}Z"/>`
        : `<rect ${attrs} x="${at(x)}" y="${at(y)}" width="${at(width)}" height="${at(sh)}" rx="${at(Math.min(radius, width / 2))}"/>`;
    };
    const part = clamp(lit - i, 0, 1);
    if (part < 1) svg += mark(1, track, "track");
    if (part > 0) svg += mark(part, colorAlong(colors, i / Math.max(1, count - 1)), "lit");
  }
  return { style: { width: "100%", height: "100%" }, html: `<svg viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" width="100%" height="100%" aria-hidden="true">${svg}</svg>` };
}

/** The node's colours, or its one colour. */
function chartColors(node: Node, state: RenderState): string[] {
  const colors = Array.isArray(node["colors"]) ? node["colors"].map((c) => resolveColor(state, c)) : [];
  return colors.length > 0 ? colors : [resolveColor(state, node["color"])];
}

/** The colour at 0 to 1 along evenly spaced colours. */
function colorAlong(colors: string[], at: number): string {
  const place = clamp(at, 0, 1) * (colors.length - 1);
  const i = Math.min(colors.length - 2, Math.floor(place));
  if (i < 0) return colors[0];
  const a = parseHex(colors[i]), b = parseHex(colors[i + 1]);
  if (a === null || b === null) return colors[i];
  const mix = (x: number, y: number) => x + (y - x) * (place - i);
  return `rgba(${Math.round(mix(a.r, b.r))},${Math.round(mix(a.g, b.g))},${Math.round(mix(a.b, b.b))},${Number(mix(a.a, b.a).toFixed(3))})`;
}

/** A deeper, richer shade for the wash under a line and its glow. A plain faded colour goes grey on black. */
function deeper(color: string): string {
  const c = parseHex(color);
  return c === null ? color : `rgba(${[c.r, c.g, c.b].map((v) => Math.round((v * v) / 255)).join(",")},${c.a})`;
}

/** Ticks round a dial. The tick the value ends in is part lit, so 53% and 54% differ. */
function fineDial(node: Node, state: RenderState, w: number, h: number, progress: number, color: string, track: string | null): Box {
  const cx = w / 2, cy = h / 2, r = Math.min(w, h) / 2, colors = Array.isArray(node["colors"]) ? chartColors(node, state) : [color];
  const ticks = dialTicks(r), lit = progress * ticks, spread = Math.max(lit, ticks / 2);
  const length = clamp(numOr(node["lineWidth"], r * 0.215), 1, r), width = (2 * Math.PI * (r - length / 2) / ticks) * 0.56;
  const dim = track ?? (state.dark ? "rgba(255,255,255,0.2)" : "rgba(0,0,0,0.2)");
  const tick = (i: number, fill: string, opacity: number) => `<rect x="${(cx - width / 2).toFixed(2)}" y="${(cy - r).toFixed(2)}" width="${width.toFixed(2)}" height="${length.toFixed(2)}" rx="${(width * 0.42).toFixed(2)}" fill="${fill}"${opacity < 1 ? ` fill-opacity="${Number(opacity.toFixed(2))}"` : ""} transform="rotate(${Number(((i / ticks) * 360).toFixed(3))} ${cx} ${cy})"/>`;
  const id = `sill-paint-${state.uid++}`;
  let out = `<defs><radialGradient id="${id}"><stop offset="0" stop-color="${colors[0]}" stop-opacity="0.05"/><stop offset="0.88" stop-color="${colors[0]}" stop-opacity="0.1"/><stop offset="1" stop-color="${colors[0]}" stop-opacity="0"/></radialGradient></defs><circle cx="${cx}" cy="${cy}" r="${(r * 1.11).toFixed(2)}" fill="url(#${id})"/>`;
  for (let i = 0; i < ticks; i++) {
    const on = clamp(lit - i, 0, 1);
    if (on < 1) out += tick(i, dim, 1);
    if (on > 0.005) out += tick(i, colorAlong(colors, i / spread), on);
  }
  return { style: { width: "100%", height: "100%" }, html: `<svg viewBox="0 0 ${w} ${h}" width="100%" height="100%" style="display:block;overflow:visible" aria-hidden="true">${out}</svg>` };
}

/** Bars or a line with its spacing, gridlines, fades and end marker set here. The numbers come from chart.ts. */
function fineChart(node: Node, ctx: Ctx, state: RenderState, all: (number | null)[], availW: number | null): Box | null {
  const line = node["style"] === "line", f = frameOf(node), pad = paddingOf(node);
  if (all.every((v) => v === null)) return null;
  const width = Math.max(1, numOr(f?.["width"], Math.min(availW ?? 138, numOr(f?.["maxWidth"], Infinity))) - pad.l - pad.r);
  const slots = chartSlots(width, line ? "line" : "bars");
  const values = chartResample(line ? all : all.map((v) => v === null ? null : Math.max(0, v)), slots, line ? "line" : "bars");
  const scale = node["scale"] === "zero" || node["scale"] === "fit" ? node["scale"] : line ? "fit" : "zero";
  const { low, high } = chartRange(values, scale, numOr(node["minSpan"], 0));
  const up = (v: number) => clamp((v - low) / (high - low), 0, 1) * 100;
  const old = highlightOf(node, ctx), marked = old === null || all[old] == null ? -1 : chartSlotOf(old, all.length, slots);
  const ink = state.dark ? "255,255,255" : "0,0,0", color = resolveColor(state, node["color"]), deep = deeper(color);
  const style: Style = { position: "relative", width: "100%", height: "100%", minWidth: 0, minHeight: 0 };
  const at = (x: number) => Number(x.toFixed(2));
  if (line) {
    const spots = values.map((v, i) => v === null ? null : { x: at(values.length > 1 ? (i / (values.length - 1)) * 100 : 50), y: at(100 - up(v) * 0.95) });
    const runs: { x: number; y: number }[][] = [[]];
    const breaks = chartBreaks(all, slots);
    spots.forEach((spot, i) => {
      if (spot === null || breaks.has(i)) runs.push([]);
      if (spot !== null) runs[runs.length - 1].push(spot);
    });
    const id = `sill-paint-${state.uid++}`;
    let svg = `<defs><linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="0" x2="0" y1="0" y2="100"><stop offset="0" stop-color="${deep}" stop-opacity="0.66"/><stop offset="0.6" stop-color="${deep}" stop-opacity="0.42"/><stop offset="1" stop-color="${deep}" stop-opacity="0"/></linearGradient></defs>`;
    const shown = runs.filter((run) => run.length > 0), points = (run: { x: number; y: number }[]) => run.map((p) => `${p.x},${p.y}`).join(" ");
    for (const run of shown) svg += `<polygon points="${run[0].x},100 ${points(run)} ${run[run.length - 1].x},100" fill="url(#${id})"/>`;
    for (let i = 0; i < 5; i++) svg += `<path d="M${i * 25} -6V100" stroke="rgba(${ink},0.2)" stroke-width="1.3" stroke-dasharray="3.2 4.8" vector-effect="non-scaling-stroke"/>`;
    // A reading with a gap on both sides is a dot: a line to itself with round ends.
    for (const run of shown) svg += `<polyline data-line points="${points(run.length > 1 ? run : [run[0], run[0]])}" fill="none" stroke="${color}" stroke-width="${width < 200 ? 1.9 : 2.2}" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke"/>`;
    const end = spots[marked], size = width < 200 ? 0.8 : 1;
    const dot = (d: number, paint: string) => end ? `<div style="position:absolute;left:${end.x}%;top:${end.y}%;width:${at(d)}px;height:${at(d)}px;margin:${at(-d / 2)}px 0 0 ${at(-d / 2)}px;border-radius:50%;${paint}"></div>` : "";
    return { style, html: `<svg viewBox="0 0 100 100" preserveAspectRatio="none" width="100%" height="100%" style="display:block;overflow:visible" aria-hidden="true">${svg}</svg>` +
      dot(26 * size, `opacity:0.7;background:radial-gradient(closest-side,${deep},transparent)`) + dot(11.6 * size, `background-color:${color}`) + dot(6.6 * size, "background-color:rgba(255,255,255,0.9)") };
  }
  const fill = 0.63, step = 100 / (values.length - 1 + fill), barW = width * step * fill / 100, colors = chartColors(node, state);
  let html = "";
  for (let i = 0; i < 4; i++) html += `<div style="position:absolute;left:${at(step * fill / 2 + (100 - step * fill) * i / 4)}%;top:8%;bottom:0;width:1.4px;margin-left:-0.7px;background-color:rgba(${ink},0.11)"></div>`;
  values.forEach((v, i) => {
    const place = `position:absolute;left:${at(step * i)}%;bottom:0;width:${at(step * fill)}%;`;
    if (v === null) { html += `<div data-gap style="${place}height:2px;background-color:rgba(${ink},0.16)"></div>`; return; }
    // Zero occupies its time slot but has no ink. Only real, positive
    // heights get the one-point minimum. A missing sample stays a grey stub.
    if (up(v) === 0) { html += `<div data-zero style="${place}height:0"></div>`; return; }
    const tall = Math.max(0.01, up(v)), radius = at(Math.min(barW / 2, Math.max(1.4, barW * 0.18)));
    const paint = i === marked ? `background-color:rgba(${ink},0.94)` : colors.length === 1 ? `background-color:${colors[0]}` : "";
    // The colours belong to the chart, not the bar, so a short bar shows only the low ones.
    const inner = paint === "" ? `<div style="position:absolute;left:0;right:0;bottom:0;height:${at(10000 / tall)}%;background:linear-gradient(to top,${colors.join(",")})"></div>` : "";
    html += `<div data-bar style="${place}height:${at(tall)}%;min-height:1px;border-radius:${radius}px;overflow:hidden;${paint}">${inner}</div>`;
  });
  return { style, html };
}

function highlightOf(node: Node, ctx: Ctx): number | null {
  const raw = node["highlightIndex"];
  const value = typeof raw === "string" ? evaluate(raw, ctx) : raw;
  return isNum(value) ? Math.round(value) : null;
}

/** Lowest to highest value, so small moves in a large number still show. */
function chartLine(node: Node, ctx: Ctx, state: RenderState, values: (number | null)[]): Box | null {
  const known = values.filter((v): v is number => v !== null);
  if (known.length === 0) return null;
  const low = Math.min(...known);
  const span = Math.max(...known) - low;
  const color = resolveColor(state, node["color"]);
  const spots = values.flatMap((v, i) => v === null ? [] : [{
    i, x: values.length > 1 ? (i / (values.length - 1)) * 100 : 50, y: span > 0 ? 94 - ((v - low) / span) * 88 : 50,
  }]);
  const line = spots.map((p) => `${p.x.toFixed(2)},${p.y.toFixed(2)}`).join(" ");
  const marked = spots.find((p) => p.i === highlightOf(node, ctx));
  const dot = marked === undefined ? "" :
    `<div style="position:absolute;left:${marked.x.toFixed(2)}%;top:${marked.y.toFixed(2)}%;width:7px;height:7px;margin:-3.5px 0 0 -3.5px;border-radius:50%;background-color:${color}"></div>`;
  return {
    style: { position: "relative", width: "100%", height: "100%", minWidth: 0, minHeight: 0 },
    html: `<svg viewBox="0 0 100 100" preserveAspectRatio="none" width="100%" height="100%" style="display:block;overflow:visible" aria-hidden="true">` +
      `<polygon points="${spots[0].x.toFixed(2)},100 ${line} ${spots[spots.length - 1].x.toFixed(2)},100" fill="${color}" opacity="0.15"/>` +
      `<polyline points="${line}" fill="none" stroke="${color}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" vector-effect="non-scaling-stroke"/></svg>${dot}`,
  };
}

function baseBars(node: Node, ctx: Ctx, state: RenderState, availW: number | null): Box | null {
  const raw = evaluate(typeof node["values"] === "string" ? node["values"] : "", ctx);
  if (!Array.isArray(raw) || raw.length === 0) return null;
  const points = raw.map(chartValue);
  if (node["detail"] === "fine") return fineChart(node, ctx, state, points, availW);
  if (node["style"] === "line") return chartLine(node, ctx, state, points);
  const values = points.map((v) => Math.max(0, v ?? 0));
  const max = Math.max(0, ...values);
  const gap = Math.max(0, numOr(node["gap"], 4));
  const radius = clamp(numOr(node["radius"], 2), 0, 60);
  const color = resolveColor(state, node["color"]);
  const highlight = highlightOf(node, ctx);
  const bars = values.map((value, index) => {
    const height = max > 0 ? (value / max) * 100 : 0;
    const opacity = highlight !== null && index !== highlight ? 0.35 : 1;
    return `<div style="flex:1 1 0;min-width:0;height:${Number(height.toFixed(2))}%;background-color:${color};border-radius:${radius}px;opacity:${opacity}"></div>`;
  }).join("");
  return {
    style: { display: "flex", flexDirection: "row", alignItems: "flex-end", gap: `${gap}px`, width: "100%", height: "100%", minWidth: 0, minHeight: 0 },
    html: bars,
  };
}

function baseDivider(node: Node, state: RenderState, axis: Axis): Box {
  const color = node["color"] !== undefined ? resolveColor(state, node["color"]) : "rgba(127,127,127,0.3)";
  if (axis === "row") {
    return { style: { width: "1px", alignSelf: "stretch", backgroundColor: color, flexShrink: 0 }, html: "" };
  }
  return { style: { height: "1px", alignSelf: "stretch", backgroundColor: color, flexShrink: 0 }, html: "" };
}

// White in dark mode and black in light mode, unless the button's own fill
// makes that hard to read. Matches buttonLabelIsWhite in WidgetView.swift.
function buttonLabelColor(state: RenderState, fill: unknown): string {
  const preferred = state.dark ? "#FFFFFF" : "#000000";
  const other = state.dark ? "#000000" : "#FFFFFF";
  const specs = typeof fill === "string" ? [fill]
    : isObj(fill) && Array.isArray(fill["stops"]) ? fill["stops"].map((s) => (isObj(s) ? s["color"] : null)) : [];
  const fills = specs.map((s) => parseHex(resolveColor(state, s))).filter((c): c is Rgb => c !== null && c.a >= 0.5);
  if (fills.length === 0) return preferred;
  const worst = (label: string): number => Math.min(...fills.map((c) => contrastRatio(parseHex(label)!, c)));
  return worst(preferred) >= 4.5 || worst(preferred) >= worst(other) ? preferred : other;
}

function baseButton(node: Node, ctx: Ctx, state: RenderState): Box {
  const parts: string[] = [];
  if (typeof node["symbol"] === "string") {
    const size = 13;
    const inner = symbolSvg(node["symbol"]);
    parts.push(inner === null
      ? `<div style="width:${(size * 0.78).toFixed(2)}px;height:${(size * 0.78).toFixed(2)}px;border-radius:24%;background:currentColor;opacity:.4"></div>`
      : `<svg viewBox="0 0 24 24" width="${size}" height="${size}" fill="currentColor" aria-hidden="true">${inner}</svg>`);
  }
  if (typeof node["label"] === "string") {
    parts.push(`<span>${escapeHtml(interpolate(node["label"] as string, ctx))}</span>`);
  }
  return {
    style: {
      display: "inline-flex",
      alignItems: "center",
      justifyContent: "center",
      gap: "4px",
      fontFamily: DEFAULT_FONT,
      fontSize: "13px",
      fontWeight: 600,
      lineHeight: 1.2,
      color: buttonLabelColor(state, node["background"]),
    },
    html: parts.join(""),
  };
}

function baseImage(node: Node, state: RenderState): Box {
  const fit = node["contentMode"] !== "fill" ? "contain" : "cover";
  let url: string | null = null;
  if (typeof node["ref"] === "string" && state.imageResolver) {
    try {
      url = state.imageResolver(node["ref"] as string);
    } catch {
      url = null;
    }
  }
  if (typeof url === "string" && url.length > 0) {
    return {
      style: { width: "100%", height: "100%", overflow: "hidden", position: "relative" },
      // A filling picture never makes its place larger, as in the app.
      html: `<img src="${escapeHtml(url)}" alt="" style="${fit === "cover" ? "position:absolute;inset:0;" : ""}width:100%;height:100%;object-fit:${fit};display:block"/>`,
    };
  }
  // No album cover: leave the design's own stand-in under it visible.
  if (typeof node["ref"] === "string" && node["ref"].startsWith("music-")) return { style: { width: "100%", height: "100%" }, html: "" };
  const icon = `<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="1.6" aria-hidden="true"><rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><path d="m6 17 4.5-5 3.2 3.4 2.7-2.7 3.6 4.3" stroke-linecap="round" stroke-linejoin="round"/><circle cx="8.6" cy="9" r="1.5"/></svg>`;
  return {
    style: {
      width: "100%",
      height: "100%",
      minHeight: "12px",
      backgroundColor: "#E7E7EA",
      color: "#A2A6AF",
      borderRadius: "8px",
      display: "flex",
      alignItems: "center",
      justifyContent: "center",
    },
    html: icon,
  };
}

function baseSpacer(node: Node, axis: Axis): Box {
  const min = Math.max(0, numOr(node["minLength"], 0));
  const style: Style = { flex: "1 1 0", alignSelf: "stretch" };
  if (axis === "row") style["minWidth"] = `${min}px`;
  else style["minHeight"] = `${min}px`;
  return { style, html: "" };
}

function renderBase(node: Node, ctx: Ctx, state: RenderState, availW: number | null, axis: Axis, path?: string): Box | null {
  switch (node["type"]) {
    case "vstack": return baseStack(node, "column", ctx, state, availW, path);
    case "hstack": return baseStack(node, "row", ctx, state, availW, path);
    case "zstack": return baseZStack(node, ctx, state, availW, path);
    case "text": return baseText(node, ctx, state, availW);
    case "symbol": return baseSymbol(node, ctx, state);
    case "shape": return baseShape(node, state);
    case "path": return basePath(node, state);
    case "arc": return baseArc(node, ctx, state);
    case "gradient": return baseGradient(node, state);
    case "ring": return baseRing(node, ctx, state);
    case "meter": return baseMeter(node, ctx, state, availW);
    case "bars": return baseBars(node, ctx, state, availW);
    case "divider": return baseDivider(node, state, axis);
    case "button": return baseButton(node, ctx, state);
    case "scene": return baseScene(node, state);
    case "image": return baseImage(node, state);
    case "spacer": return baseSpacer(node, axis);
    default: return null;
  }
}

// ---------- modifiers ----------

function applyModifiers(state: RenderState, node: Node, box: Box, ctx: Ctx, availW: number | null, skipBackground: boolean, path?: string): Box {
  let out = box;

  const padding = paddingOf(node);
  if (padding.t > 0 || padding.r > 0 || padding.b > 0 || padding.l > 0) {
    const { width, height } = out.style;
    out = wrap(out, {
      // A chart or shape fills its frame; the padding must not undo that.
      ...(width === "100%" ? { width } : {}), ...(height === "100%" ? { height } : {}),
      padding: `${padding.t}px ${padding.r}px ${padding.b}px ${padding.l}px`,
    });
  }

  const frame = frameOf(node);
  if (frame !== null) {
    const child = { style: { ...out.style }, html: out.html };
    // Symbols keep their intrinsic width inside a flexible alignment frame.
    // The size is on the frame around it, so what matters is whether the content itself would stretch.
    const { frame: _, ...bare } = node;
    if (fillsWidth(bare) || (node["type"] !== "symbol" && frame["maxWidth"] === "infinity" && !isNum(frame["width"]))) {
      if (stackStretches(bare)) child.style["width"] = "100%";
      else child.style["maxWidth"] = "100%";
    }
    if (fillsHeight(bare)) child.style["height"] = "100%";
    const style: Style = {
      display: "flex",
      justifyContent: alignmentParts(frame["alignment"]).h,
      alignItems: alignmentParts(frame["alignment"]).v,
    };
    if (isNum(frame["width"])) style["width"] = `${frame["width"]}px`;
    else if (frame["maxWidth"] === "infinity") style["width"] = "100%";
    if (isNum(frame["maxWidth"])) style["maxWidth"] = `${frame["maxWidth"]}px`;
    if (isNum(frame["minWidth"])) style["minWidth"] = `${frame["minWidth"]}px`;
    if (isNum(frame["height"])) style["height"] = `${frame["height"]}px`;
    else if (frame["maxHeight"] === "infinity") style["height"] = "100%";
    if (isNum(frame["maxHeight"])) style["maxHeight"] = `${frame["maxHeight"]}px`;
    if (isNum(frame["minHeight"])) style["minHeight"] = `${frame["minHeight"]}px`;
    out = { style, html: div(child) };
  }

  const offset = node["offset"];
  if (isObj(offset) && (numOr(offset["x"], 0) !== 0 || numOr(offset["y"], 0) !== 0)) {
    out = wrap(out, {
      position: "relative",
      left: `${numOr(offset["x"], 0)}px`,
      top: `${numOr(offset["y"], 0)}px`,
    });
  }

  const turn = typeof node["rotation"] === "string" ? evaluate(node["rotation"], ctx) : node["rotation"];
  if (isNum(turn) && turn !== 0) {
    out = wrap(out, { transform: `rotate(${turn}deg)` });
  }

  if (isNum(node["opacity"]) && node["opacity"] !== 1) {
    out = wrap(out, { opacity: clamp(node["opacity"] as number, 0, 1) });
  }

  if (isNum(node["blur"]) && node["blur"] > 0) {
    out = wrap(out, { filter: `blur(${Math.min(24, node["blur"] as number)}px)` });
  }

  if (!skipBackground && node["background"] !== undefined) {
    out = wrap(out, fillStyle(state, node["background"]));
  }

  if (node["overlay"] !== undefined && isObj(node["overlay"])) {
    const innerW = contentWidth(node, availW);
    const overlayBoxes = renderNode(state, node["overlay"] as Node, ctx, "none", innerW, false, path === undefined ? undefined : `${path}.overlay`);
    if (overlayBoxes.length > 0) {
      const content = div(out);
      const overlay = overlayBoxes.map(div).join("");
      out = {
        style: { position: "relative", display: "flex", alignItems: "center", justifyContent: "center" },
        html: `${content}<div style="position:absolute;inset:0;display:grid;place-items:center;pointer-events:none">${overlay}</div>`,
      };
    }
  }

  const radius = clamp(numOr(node["cornerRadius"], 0), 0, 60);
  const clip = node["clip"] === true;
  if (radius > 0 || clip) {
    const style: Style = {};
    if (radius > 0) style["borderRadius"] = `${radius}px`;
    if (radius > 0 || clip) style["overflow"] = "hidden";
    out = wrap(out, style);
  }

  return out;
}

function applyParentProps(box: Box, node: Node, parentAxis: Axis): Box {
  const style = box.style;
  const f = frameOf(node);
  const type = node["type"];

  if (type === "spacer") {
    style["flex"] = "1 1 0";
    const min = Math.max(0, numOr(node["minLength"], 0));
    if (parentAxis === "row") style["minWidth"] = `${min}px`;
    else style["minHeight"] = `${min}px`;
  }

  if (type === "divider" && parentAxis !== "none") {
    style["alignSelf"] = "stretch";
  }

  if (parentAxis === "row") {
    if (f?.["maxWidth"] === "infinity" || flexW(node)) {
      style["flexGrow"] = 1;
      style["flexShrink"] = 1;
      // A maxWidth-infinity frame wrapper carries width:100%; as a flex base that
      // overflows the row instead of taking the remaining space (SwiftUI behavior).
      style["flexBasis"] = f?.["maxWidth"] === "infinity" ? "0%" : "auto";
      style["minWidth"] = 0;
    }
    if (hasFixedWidth(node) || type === "symbol") style["flexShrink"] = 0;
    if (f?.["maxHeight"] === "infinity" || flexH(node)) style["alignSelf"] = "stretch";
    if (hasFixedHeight(node) || type === "symbol") style["flexShrink"] = 0;
  } else if (parentAxis === "column") {
    if (f?.["maxHeight"] === "infinity" || flexH(node)) {
      style["flexGrow"] = 1;
      style["flexShrink"] = 1;
      style["flexBasis"] = "auto";
      style["minHeight"] = 0;
    }
    if (hasFixedHeight(node) || type === "symbol") style["flexShrink"] = 0;
    if (f?.["maxWidth"] === "infinity" || flexW(node)) style["alignSelf"] = "stretch";
  } else {
    if (f?.["maxWidth"] === "infinity" || flexW(node)) style["width"] = "100%";
    if (f?.["maxHeight"] === "infinity" || flexH(node)) style["height"] = "100%";
  }

  return box;
}

// ---------- tree ----------

function renderChildren(node: Node, axis: "row" | "column", availW: number | null, ctx: Ctx, state: RenderState, path?: string): string {
  return expandChildren(node, axis, availW, state, ctx, path).map(div).join("");
}

/** The width each part of a row gets beside the others, so text shrinks as it does on the phone. Parts it cannot tell keep the whole row. */
function rowWidths(node: Node, availW: number, ctx: Ctx): Map<Node, number> {
  const shown = childList(node).filter((child) => { try { return typeof child["if"] !== "string" || isTruthy(evaluate(child["if"], ctx)); } catch { return true; } });
  const shrinks = (child: Node): boolean => child["type"] === "text" && isNum(child["minimumScaleFactor"]) && isNum(child["lineLimit"]) && !hasFixedWidth(child);
  const natural = (child: Node): number | null => {
    const f = frameOf(child);
    if (isNum(f?.["width"])) return f["width"] as number;
    if (child["type"] === "symbol") return numOr(child["fontSize"], 16);
    if (child["type"] === "spacer") return Math.max(0, numOr(child["minLength"], 0));
    if (child["type"] === "divider") return 1;
    if (child["type"] !== "text") return null;
    const font = isObj(child["font"]) ? child["font"] as Record<string, unknown> : {};
    const value = interpolate(String(child["value"] ?? ""), ctx);
    const size = numOr(font["size"], 13);
    if (child["lineLimit"] === 1) return singleLineWidth(child["uppercase"] ? value.toUpperCase() : value, font, child, size);
    return [...value].length * size * (fontWidth(font) + numOr(child["tracking"], 0));
  };
  const widths = shown.map(natural), out = new Map<Node, number>();
  const unknown = shown.filter((_, i) => widths[i] === null);
  const room = availW - Math.max(0, numOr(node["spacing"], 8)) * Math.max(0, shown.length - 1);
  const total = widths.reduce<number>((sum, w) => sum + (w ?? 0), 0);
  if (unknown.length === 1 && unknown[0]["type"] !== "foreach" && total < room) out.set(unknown[0], room - total);
  if (unknown.length > 0 || total <= room) return out;
  const soft = shown.reduce((sum, child, i) => sum + (shrinks(child) ? widths[i]! : 0), 0);
  shown.forEach((child, i) => { if (shrinks(child)) out.set(child, Math.max(1, (room - (total - soft)) * widths[i]! / soft)); });
  return out;
}

function expandChildren(node: Node, toAxis: "row" | "column" | "none", rowW: number | null, state: RenderState, ctx?: Ctx, path?: string): Box[] {
  const context = ctx ?? state.ctx;
  const boxes: Box[] = [];
  const shares = toAxis === "row" && rowW !== null ? rowWidths(node, rowW, context) : undefined;
  childList(node).forEach((child, i) => {
    const availW = shares?.get(child) ?? rowW;
    const childPath = path === undefined ? undefined : `${path}.children[${i}]`;
    if (child["type"] === "foreach") {
      boxes.push(...renderForeach(state, child, context, toAxis, availW, childPath));
    } else {
      boxes.push(...renderNode(state, child, context, toAxis, availW, false, childPath));
    }
  });
  return boxes;
}

function renderForeach(state: RenderState, node: Node, ctx: Ctx, parentAxis: Axis, availW: number | null, path?: string): Box[] {
  const raw = evaluate(typeof node["items"] === "string" ? node["items"] : "", ctx);
  if (!Array.isArray(raw)) return [];
  const items = raw.slice(0, MAX_LIST_ITEMS);
  const out: Box[] = [];
  const childPath = path === undefined ? undefined : `${path}.child`;
  items.forEach((item, index) => {
    const childCtx: Ctx = { ...ctx, item, index };
    const child = node["child"];
    if (!isObj(child)) return;
    for (const rendered of renderNode(state, child as Node, childCtx, parentAxis, availW, false, childPath)) {
      let box = rendered;
      // Common modifiers on the foreach apply to each repeated child.
      box = applyModifiers(state, node, box, ctx, availW, false, path);
      box = applyParentProps(box, node, parentAxis);
      out.push(tagBox(box, state, path));
    }
  });
  return out;
}

function renderNode(state: RenderState, node: Node, ctx: Ctx, parentAxis: Axis, availW: number | null, skipBackground: boolean, path?: string): Box[] {
  try {
    if (!isObj(node) || typeof node["type"] !== "string") return [errorBox()];
    if (typeof node["if"] === "string") {
      const condition = evaluate(node["if"] as string, ctx);
      if (!isTruthy(condition)) return [];
    }
    if (node["type"] === "foreach") {
      return renderForeach(state, node, ctx, parentAxis, availW, path);
    }
    const base = renderBase(node, ctx, state, availW, parentAxis, path);
    if (base === null) return [];
    let box = applyModifiers(state, node, base, ctx, availW, skipBackground, path);
    box = applyParentProps(box, node, parentAxis);
    return [tagBox(box, state, path)];
  } catch {
    return [errorBox()];
  }
}

function errorBox(): Box {
  return {
    style: {
      width: "100%",
      height: "100%",
      minWidth: "8px",
      minHeight: "8px",
      border: "1px solid #FF3B30",
      borderRadius: "3px",
      boxSizing: "border-box",
    },
    html: "",
    errorBox: true,
  };
}

/** True when the renderer drew an error box for a node or the whole layout. */
export function renderHasErrorBox(html: string): boolean {
  return html.includes(ERROR_BOX_ATTR);
}

/** True when the renderer drew the neutral placeholder for a missing size. */
export function renderHasMissingLayout(html: string): boolean {
  return html.includes(MISSING_LAYOUT_ATTR);
}

// ---------- public API ----------

export function renderWidget(design: unknown, size: WidgetSize, opts: RenderOptions = {}): string {
  const canvas = CANVAS[size] ?? CANVAS.small;
  const scale = isNum(opts.scale) && (opts.scale as number) > 0 ? (opts.scale as number) : 1;
  const dark = opts.dark === true;

  const d = isObj(design) ? design : {};
  const palette = isObj(d["palette"]) ? d["palette"] as Palette : {};
  const paletteDark = isObj(d["paletteDark"]) ? d["paletteDark"] as Palette : {};
  const state: RenderState = {
    ctx: opts.ctx ?? {},
    dark,
    palette,
    paletteDark,
    imageResolver: opts.imageResolver,
    paths: opts.paths === true,
    uid: (renderSequence++ % 100000) * 64,
  };

  const layouts = isObj(d["layouts"]) ? d["layouts"] : {};
  const root = isObj(layouts[size]) ? layouts[size] as Node : null;

  let content = "";
  let rootFill: Style = {};
  try {
    if (root !== null) {
      if (root["background"] !== undefined) rootFill = fillStyle(state, root["background"]);
      const boxes = renderNode(state, root, state.ctx, "none", canvas.w, true, `layouts.${size}`);
      content = boxes.map(div).join("");
    } else {
      content = `<div ${MISSING_LAYOUT_ATTR} style="width:100%;height:100%;display:flex;align-items:center;justify-content:center;color:#8A8A8E;font-family:${escapeHtml(DEFAULT_FONT)};font-size:12px;font-weight:500;background-color:#ECECEF">No ${escapeHtml(size)} layout</div>`;
    }
  } catch {
    content = div(errorBox());
  }

  if (isObj(d["art"])) content = `<div style="position:relative;width:100%;height:100%;isolation:isolate">${artHtml(d["art"][size], canvas.w, canvas.h, `art${state.uid}`)}${content}</div>`;

  const outerStyle: Style = {
    position: "relative",
    width: `${canvas.w * scale}px`,
    height: `${canvas.h * scale}px`,
    borderRadius: `${22 * scale}px`,
    overflow: "hidden",
    boxSizing: "border-box",
    fontFamily: DEFAULT_FONT,
    lineHeight: 1.2,
    color: "#000000",
    ...rootFill,
  };
  const innerStyle: Style = {
    position: "absolute",
    top: 0,
    left: 0,
    width: `${canvas.w}px`,
    height: `${canvas.h}px`,
    overflow: "hidden",
  };
  if (scale !== 1) {
    innerStyle["transform"] = `scale(${scale})`;
    innerStyle["transformOrigin"] = "0 0";
  }
  return `<div class="sill-widget" style="${styleAttr(outerStyle)}"><div style="${styleAttr(innerStyle)}">${content}</div></div>`;
}

export function widgetCss(): string {
  return [
    ".sill-widget,.sill-widget *{box-sizing:border-box}",
    ".sill-widget{-webkit-font-smoothing:antialiased;-moz-osx-font-smoothing:grayscale;text-rendering:optimizeLegibility}",
    ".sill-widget svg{display:block;overflow:visible}",
  ].join("\n");
}
