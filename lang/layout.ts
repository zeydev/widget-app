// Deterministic layout checks for rendered widget HTML.
//
// This is a small, pure TypeScript CSS layout solver tuned to the HTML the
// renderer emits. It measures text with the same glyph table the renderer
// uses and walks the real wrapper structure (padding, frame, background,
// grid zstack, flex stacks) so geometry faults are caught without a browser.
//
// The checks are deliberately narrow: text that is clipped or ellipsized,
// text lines that collide, container content that overflows its box, and
// content that falls outside the widget canvas.

import { GLYPH_WIDTHS } from "./glyphs.ts";
import { CANVAS, type WidgetSize } from "./types.ts";

export type GeometryCode =
  | "text-clipped"
  | "text-ellipsis"
  | "content-overflow"
  | "content-off-canvas"
  | "text-collision";

export type GeometryFinding = {
  code: GeometryCode;
  path: string;
  message: string;
};

export type LayoutResult = {
  width: number;
  height: number;
  root: LayoutBox;
  boxes: LayoutBox[];
  findings: GeometryFinding[];
};

const CLIP_TOLERANCE = 4;
const COLLISION_TOLERANCE = 4;
const OFF_CANVAS_TOLERANCE = 4;
const ELLIPSIS_TOLERANCE = 2;
// Text at or below this effective opacity reads as decoration behind content.
const DECORATIVE_TEXT_OPACITY = 0.35;

// ---------- HTML parsing ----------

type RawNode = {
  tag: string;
  attrs: Record<string, string>;
  style: [string, string][];
  path?: string;
  text: string;
  children: RawNode[];
  cs?: ComputedStyle;
  svgRatio?: number | null;
  order: number;
};

function decodeEntities(text: string): string {
  return text
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&amp;/g, "&");
}

function parseAttrs(raw: string): Record<string, string> {
  const out: Record<string, string> = {};
  const re = /([a-zA-Z_:][-a-zA-Z0-9_:.]*)(?:\s*=\s*"([^"]*)")?/g;
  for (const m of raw.matchAll(re)) {
    out[m[1].toLowerCase()] = decodeEntities(m[2] ?? "");
  }
  return out;
}

function parseStyle(raw: string | undefined): [string, string][] {
  const out: [string, string][] = [];
  if (!raw) return out;
  for (const part of raw.split(";")) {
    const at = part.indexOf(":");
    if (at < 0) continue;
    const key = part.slice(0, at).trim().toLowerCase();
    const value = part.slice(at + 1).trim();
    if (key && value) out.push([key, value]);
  }
  return out;
}

function findTagEnd(html: string, start: number): number {
  let quote = "";
  for (let i = start; i < html.length; i++) {
    const ch = html[i];
    if (quote) {
      if (ch === quote) quote = "";
    } else if (ch === '"' || ch === "'") {
      quote = ch;
    } else if (ch === ">") {
      return i;
    }
  }
  return html.length - 1;
}

function makeNode(tag: string, attrs: Record<string, string>, order = -1): RawNode {
  const node: RawNode = {
    tag,
    attrs,
    style: parseStyle(attrs["style"]),
    path: attrs["data-sill-path"],
    text: "",
    children: [],
    order,
  };
  if (tag === "svg") {
    const vb = attrs["viewbox"];
    if (typeof vb === "string") {
      const nums = vb.trim().split(/[\s,]+/).map(Number);
      if (nums.length === 4 && nums[2] > 0 && nums[3] > 0) node.svgRatio = nums[2] / nums[3];
    }
  }
  return node;
}

const VOID_TAGS = new Set(["img", "br", "hr", "input", "meta", "link"]);

function parseHtml(html: string): RawNode {
  const root: RawNode = makeNode("#root", {});
  const stack: RawNode[] = [root];
  let i = 0;
  let order = 0;
  const addText = (chunk: string): void => {
    if (!chunk) return;
    stack[stack.length - 1].text += decodeEntities(chunk);
  };
  while (i < html.length) {
    const lt = html.indexOf("<", i);
    if (lt < 0) {
      addText(html.slice(i));
      break;
    }
    addText(html.slice(i, lt));
    if (html.startsWith("<!--", lt)) {
      const end = html.indexOf("-->", lt + 4);
      i = end < 0 ? html.length : end + 3;
      continue;
    }
    const gt = findTagEnd(html, lt + 1);
    const inside = html.slice(lt + 1, gt);
    if (inside.startsWith("/")) {
      const name = inside.slice(1).trim().toLowerCase();
      for (let k = stack.length - 1; k > 1; k--) {
        if (stack[k].tag === name) {
          stack.length = k;
          break;
        }
      }
      i = gt + 1;
      continue;
    }
    const selfClose = inside.trimEnd().endsWith("/");
    const body = selfClose ? inside.trimEnd().slice(0, -1) : inside;
    const m = /^([a-zA-Z][\w-]*)([\s\S]*)$/.exec(body);
    if (!m) {
      i = gt + 1;
      continue;
    }
    const tag = m[1].toLowerCase();
    const attrs = parseAttrs(m[2]);
    const node = makeNode(tag, attrs, order++);
    stack[stack.length - 1].children.push(node);
    if (tag === "svg") {
      // SVG internals do not take part in layout; skip to its closing tag.
      const close = html.indexOf("</svg>", gt + 1);
      i = close < 0 ? html.length : close + 6;
      continue;
    }
    if (!selfClose && !VOID_TAGS.has(tag)) stack.push(node);
    i = gt + 1;
  }
  return root;
}

function findFirst(node: RawNode, pred: (n: RawNode) => boolean): RawNode | null {
  if (pred(node)) return node;
  for (const child of node.children) {
    const hit = findFirst(child, pred);
    if (hit) return hit;
  }
  return null;
}

// ---------- computed styles ----------

type Edges = { t: number; r: number; b: number; l: number };
type Len = { px?: number; pct?: number };

type ComputedStyle = {
  display: string;
  position: string;
  flexDirection: "row" | "column";
  justifyContent: string;
  alignItems: string;
  justifyItems: string;
  alignSelf: string | null;
  gap: number;
  flexGrow: number;
  flexShrink: number;
  flexBasis: Len | null;
  width: Len | null;
  height: Len | null;
  minWidth: Len | null;
  maxWidth: Len | null;
  minHeight: Len | null;
  maxHeight: Len | null;
  margin: Edges;
  padding: Edges;
  border: Edges;
  left: Len | null;
  right: Len | null;
  top: Len | null;
  bottom: Len | null;
  fontSize: number;
  fontWeight: number;
  lineHeightPx: number;
  letterSpacing: number;
  effectiveOpacity: number;
  fontFamily: string;
  fontDesign: string;
  whiteSpace: string;
  overflow: string;
  textOverflow: string;
  lineClamp: number | null;
  overflowWrap: string;
  textAlign: string;
  gridTemplateRows: string;
  gridTemplateColumns: string;
};

function zeroEdges(): Edges {
  return { t: 0, r: 0, b: 0, l: 0 };
}

function parseLen(value: string | undefined, fontSize: number): Len | null {
  if (value === undefined) return null;
  const v = value.trim();
  if (!v || v === "auto" || v === "normal" || v === "none") return null;
  const m = /^(-?[\d.]+)(px|%|em|rem)?$/.exec(v);
  if (!m) return null;
  const n = Number(m[1]);
  if (!Number.isFinite(n)) return null;
  const unit = m[2] ?? "px";
  if (unit === "%") return { pct: n };
  if (unit === "em" || unit === "rem") return { px: n * fontSize };
  return { px: n };
}

function parseEdgeShorthand(value: string, fontSize: number, edges: Edges): void {
  const parts = value.trim().split(/\s+/);
  const vals = parts.map((p) => {
    const l = parseLen(p, fontSize);
    return l?.px ?? 0;
  });
  if (vals.length === 1) edges.t = edges.r = edges.b = edges.l = vals[0];
  else if (vals.length === 2) {
    edges.t = edges.b = vals[0];
    edges.r = edges.l = vals[1];
  } else if (vals.length === 3) {
    edges.t = vals[0];
    edges.r = edges.l = vals[1];
    edges.b = vals[2];
  } else if (vals.length >= 4) {
    edges.t = vals[0];
    edges.r = vals[1];
    edges.b = vals[2];
    edges.l = vals[3];
  }
}

function parseBorderWidth(value: string): number {
  const m = /(-?[\d.]+)px/.exec(value);
  return m ? Math.max(0, Number(m[1])) : value === "0" ? 0 : 0;
}

function fontDesignOf(family: string): string {
  if (family.includes("Avenir Next Condensed")) return "condensed";
  if (family.includes("Avenir Next")) return "avenir";
  if (family.includes("Futura")) return "futura";
  if (family.includes("Didot")) return "didot";
  if (family.includes("Rockwell")) return "slab";
  if (family.includes("American Typewriter")) return "typewriter";
  if (family.includes("Copperplate")) return "engraved";
  if (family.includes("Snell Roundhand")) return "script";
  if (family.includes("Marker Felt")) return "marker";
  if (family.includes("Chalkboard SE")) return "chalk";
  if (family.trimStart().startsWith("ui-serif")) return "serif";
  if (family.trimStart().startsWith("ui-monospace")) return "monospaced";
  return "default";
}

const DEFAULT_FAMILY = '-apple-system, "SF Pro Text", "SF Pro Display", system-ui, "Segoe UI", sans-serif';

function computeStyle(node: RawNode, parent: ComputedStyle | null): ComputedStyle {
  const decls = node.style;
  const get = (key: string): string | undefined => {
    let found: string | undefined;
    for (const [k, v] of decls) if (k === key) found = v;
    return found;
  };

  // Inherited text properties first, so em/percent lengths resolve properly.
  const parentFontSize = parent?.fontSize ?? 16;
  const parentWeight = parent?.fontWeight ?? 400;
  const parentFamily = parent?.fontFamily ?? (node.attrs["class"]?.includes("sill-widget") ? DEFAULT_FAMILY : DEFAULT_FAMILY);
  const parentLineHeightPx = parent?.lineHeightPx ?? parentFontSize * 1.2;
  const parentLetterSpacing = parent?.letterSpacing ?? 0;
  const parentWhiteSpace = parent?.whiteSpace ?? "normal";
  const parentOverflowWrap = parent?.overflowWrap ?? "normal";
  const parentTextAlign = parent?.textAlign ?? "left";
  const parentDesign = parent?.fontDesign ?? fontDesignOf(parentFamily);
  const parentOpacity = parent?.effectiveOpacity ?? 1;
  let effectiveOpacity = parentOpacity;
  const opacityRaw = get("opacity");
  if (opacityRaw !== undefined) {
    const localOpacity = Number(opacityRaw);
    if (Number.isFinite(localOpacity)) {
      effectiveOpacity = parentOpacity * Math.min(1, Math.max(0, localOpacity));
    }
  }

  const fontSizeRaw = get("font-size");
  const fontSizeParsed = fontSizeRaw === undefined ? null : parseLen(fontSizeRaw, parentFontSize);
  const fontSize = fontSizeParsed?.px ?? parentFontSize;

  const fontWeightRaw = get("font-weight");
  let fontWeight = parentWeight;
  if (fontWeightRaw !== undefined) {
    if (fontWeightRaw === "bold") fontWeight = 700;
    else if (fontWeightRaw === "normal") fontWeight = 400;
    else {
      const n = Number(fontWeightRaw);
      if (Number.isFinite(n)) fontWeight = n;
    }
  }

  const fontFamily = get("font-family") ?? parentFamily;
  const fontDesign = get("font-family") !== undefined ? fontDesignOf(fontFamily) : parentDesign;

  let lineHeightPx = parentLineHeightPx;
  const lineHeightRaw = get("line-height");
  if (lineHeightRaw !== undefined) {
    const trimmed = lineHeightRaw.trim();
    const unitless = Number(trimmed);
    if (Number.isFinite(unitless)) lineHeightPx = unitless * fontSize;
    else {
      const parsed = parseLen(trimmed, fontSize);
      if (parsed?.px !== undefined) lineHeightPx = parsed.px;
    }
  }

  let letterSpacing = parentLetterSpacing;
  const letterSpacingRaw = get("letter-spacing");
  if (letterSpacingRaw !== undefined) {
    const parsed = parseLen(letterSpacingRaw, fontSize);
    if (parsed?.px !== undefined) letterSpacing = parsed.px;
    else {
      const unitless = Number(letterSpacingRaw);
      if (Number.isFinite(unitless)) letterSpacing = unitless * fontSize;
    }
  }

  const whiteSpace = get("white-space") ?? parentWhiteSpace;
  const overflowWrap = get("overflow-wrap") ?? parentOverflowWrap;
  const textAlign = get("text-align") ?? parentTextAlign;

  const cs: ComputedStyle = {
    display: "block",
    position: "static",
    flexDirection: "row",
    justifyContent: "flex-start",
    alignItems: "stretch",
    justifyItems: "stretch",
    alignSelf: null,
    gap: 0,
    flexGrow: 0,
    flexShrink: 1,
    flexBasis: null,
    width: null,
    height: null,
    minWidth: null,
    maxWidth: null,
    minHeight: null,
    maxHeight: null,
    margin: zeroEdges(),
    padding: zeroEdges(),
    border: zeroEdges(),
    left: null,
    right: null,
    top: null,
    bottom: null,
    fontSize,
    fontWeight,
    lineHeightPx,
    letterSpacing,
    effectiveOpacity,
    fontFamily,
    fontDesign,
    whiteSpace,
    overflow: "visible",
    textOverflow: "clip",
    lineClamp: null,
    overflowWrap,
    textAlign,
    gridTemplateRows: "",
    gridTemplateColumns: "",
  };

  // SVG attributes act like presentational hints for width and height.
  if (node.tag === "svg") {
    const w = node.attrs["width"];
    const h = node.attrs["height"];
    if (w !== undefined) {
      const l = parseLen(w, fontSize);
      if (l) cs.width = l;
    }
    if (h !== undefined) {
      const l = parseLen(h, fontSize);
      if (l) cs.height = l;
    }
  }

  for (const [key, value] of decls) {
    switch (key) {
      case "display": cs.display = value; break;
      case "position": cs.position = value; break;
      case "flex-direction": cs.flexDirection = value === "column" ? "column" : "row"; break;
      case "justify-content": cs.justifyContent = value; break;
      case "align-items": cs.alignItems = value; break;
      case "justify-items": cs.justifyItems = value; break;
      case "align-self": cs.alignSelf = value; break;
      case "place-items": {
        const parts = value.trim().split(/\s+/);
        cs.alignItems = parts[0] ?? "stretch";
        cs.justifyItems = parts[1] ?? parts[0] ?? "stretch";
        break;
      }
      case "gap": cs.gap = parseLen(value, fontSize)?.px ?? 0; break;
      case "flex": {
        const parts = value.trim().split(/\s+/);
        if (parts.length === 1) {
          const n = Number(parts[0]);
          if (Number.isFinite(n)) {
            cs.flexGrow = n;
            cs.flexShrink = 1;
            cs.flexBasis = { px: 0 };
          }
        } else {
          const grow = Number(parts[0]);
          const shrink = Number(parts[1]);
          cs.flexGrow = Number.isFinite(grow) ? grow : 0;
          cs.flexShrink = Number.isFinite(shrink) ? shrink : 1;
          const basis = parts[2];
          cs.flexBasis = basis === "auto" ? null : parseLen(basis, fontSize);
        }
        break;
      }
      case "flex-grow": {
        const n = Number(value);
        if (Number.isFinite(n)) cs.flexGrow = n;
        break;
      }
      case "flex-shrink": {
        const n = Number(value);
        if (Number.isFinite(n)) cs.flexShrink = n;
        break;
      }
      case "flex-basis": cs.flexBasis = value === "auto" ? null : parseLen(value, fontSize); break;
      case "width": cs.width = parseLen(value, fontSize); break;
      case "height": cs.height = parseLen(value, fontSize); break;
      case "min-width": cs.minWidth = parseLen(value, fontSize); break;
      case "max-width": cs.maxWidth = parseLen(value, fontSize); break;
      case "min-height": cs.minHeight = parseLen(value, fontSize); break;
      case "max-height": cs.maxHeight = parseLen(value, fontSize); break;
      case "padding": parseEdgeShorthand(value, fontSize, cs.padding); break;
      case "padding-top": cs.padding.t = parseLen(value, fontSize)?.px ?? 0; break;
      case "padding-right": cs.padding.r = parseLen(value, fontSize)?.px ?? 0; break;
      case "padding-bottom": cs.padding.b = parseLen(value, fontSize)?.px ?? 0; break;
      case "padding-left": cs.padding.l = parseLen(value, fontSize)?.px ?? 0; break;
      case "margin": parseEdgeShorthand(value, fontSize, cs.margin); break;
      case "margin-top": cs.margin.t = parseLen(value, fontSize)?.px ?? 0; break;
      case "margin-right": cs.margin.r = parseLen(value, fontSize)?.px ?? 0; break;
      case "margin-bottom": cs.margin.b = parseLen(value, fontSize)?.px ?? 0; break;
      case "margin-left": cs.margin.l = parseLen(value, fontSize)?.px ?? 0; break;
      case "border": {
        const w = parseBorderWidth(value);
        cs.border = { t: w, r: w, b: w, l: w };
        break;
      }
      case "inset": {
        const parts = value.trim().split(/\s+/);
        const vals = parts.map((p) => parseLen(p, fontSize));
        const pick = (idx: number): Len | null => vals[Math.min(idx, vals.length - 1)] ?? null;
        cs.top = pick(0);
        cs.right = pick(1);
        cs.bottom = pick(2);
        cs.left = pick(3);
        break;
      }
      case "left": cs.left = parseLen(value, fontSize); break;
      case "right": cs.right = parseLen(value, fontSize); break;
      case "top": cs.top = parseLen(value, fontSize); break;
      case "bottom": cs.bottom = parseLen(value, fontSize); break;
      case "overflow": cs.overflow = value; break;
      case "text-overflow": cs.textOverflow = value; break;
      case "-webkit-line-clamp": {
        const n = Number(value);
        if (Number.isFinite(n) && n > 0) cs.lineClamp = Math.round(n);
        break;
      }
      case "grid-template-rows": cs.gridTemplateRows = value; break;
      case "grid-template-columns": cs.gridTemplateColumns = value; break;
      default: break;
    }
  }
  if (cs.lineClamp !== null && cs.overflow === "visible") cs.overflow = "hidden";
  return cs;
}

function assignStyles(node: RawNode, parent: ComputedStyle | null): void {
  node.cs = computeStyle(node, parent);
  for (const child of node.children) assignStyles(child, node.cs);
}

// ---------- text measurement ----------

function glyphMap(design: string, weight: number): Record<string, number> {
  const bucket = weight >= 600 ? "600" : "400";
  return GLYPH_WIDTHS[`${design}|${bucket}`] ?? GLYPH_WIDTHS[`default|${bucket}`];
}

function measureString(text: string, cs: ComputedStyle): number {
  if (text.length === 0) return 0;
  const map = glyphMap(cs.fontDesign, cs.fontWeight);
  let sum = 0;
  let count = 0;
  for (const ch of text) {
    const advance = map[ch];
    sum += (advance === undefined ? (ch.codePointAt(0)! > 0x2e80 ? 1 : 0.55) : advance) * cs.fontSize;
    count++;
  }
  if (count > 1) sum += cs.letterSpacing * (count - 1);
  return sum;
}

type TextLine = { text: string; width: number };

function collapseWhitespace(text: string): string {
  return text.replace(/[ \t\r\n\f]+/g, " ");
}

function maxContentWidthOf(text: string, cs: ComputedStyle): number {
  const raw = text.replace(/\r\n?/g, "\n");
  const collapse = cs.whiteSpace === "normal" || cs.whiteSpace === "nowrap";
  let max = 0;
  for (const paragraph of raw.split("\n")) {
    const p = collapse ? collapseWhitespace(paragraph).trim() : paragraph;
    const w = measureString(p, cs);
    if (w > max) max = w;
  }
  return max;
}

function wrapText(text: string, cs: ComputedStyle, maxWidth: number): TextLine[] {
  const raw = text.replace(/\r\n?/g, "\n");
  const nowrap = cs.whiteSpace === "nowrap";
  const collapse = cs.whiteSpace === "normal" || cs.whiteSpace === "nowrap";
  const anywhere = cs.overflowWrap === "anywhere" || cs.overflowWrap === "break-word";

  if (nowrap) {
    const t = collapse ? collapseWhitespace(raw).trim() : raw.replace(/\n/g, " ");
    return [{ text: t, width: measureString(t, cs) }];
  }

  const lines: TextLine[] = [];
  // Measured glyphs are close but not exact; do not wrap a line that lands
  // within a fraction of a pixel of the available width.
  const fitLimit = maxWidth + 0.8;
  const paragraphs = raw.split("\n");
  for (const paragraphRaw of paragraphs) {
    const paragraph = collapse ? collapseWhitespace(paragraphRaw).replace(/^ +| +$/g, "") : paragraphRaw;
    if (paragraph.length === 0) {
      lines.push({ text: "", width: 0 });
      continue;
    }
    // Tokenize into words and whitespace runs.
    const tokens: { space: boolean; text: string }[] = [];
    let i = 0;
    while (i < paragraph.length) {
      const space = paragraph[i] === " " || paragraph[i] === "\t";
      let j = i + 1;
      while (j < paragraph.length && (paragraph[j] === " " || paragraph[j] === "\t") === space) j++;
      tokens.push({ space, text: paragraph.slice(i, j) });
      i = j;
    }

    let current = "";
    const flush = (): void => {
      const trimmedEnd = current.replace(/ +$/, "");
      lines.push({ text: trimmedEnd, width: measureString(trimmedEnd, cs) });
      current = "";
    };

    for (const token of tokens) {
      if (token.space) {
        if (collapse && current === "") continue;
        // Spaces stay on the current line; a following word decides the break.
        current += token.text;
        continue;
      }
      const wordW = measureString(token.text, cs);
      const candidate = current + token.text;
      if (measureString(candidate, cs) <= fitLimit) {
        current = candidate;
        continue;
      }
      if (wordW <= fitLimit) {
        if (current.trim() !== "") flush();
        else current = "";
        current = token.text;
        continue;
      }
      // Word is wider than the line.
      if (anywhere) {
        // Fill the remaining space character by character.
        for (const ch of token.text) {
          if (current.trim() !== "" && measureString(current + ch, cs) > fitLimit) flush();
          current += ch;
        }
      } else {
        if (current.trim() !== "") flush();
        current = token.text;
      }
    }
    if (current !== "" || lines.length === 0) flush();
  }
  return lines;
}

// ---------- layout boxes ----------

type TextMetrics = {
  rawText: string;
  totalLines: number;
  visibleLines: number;
  lineHeightPx: number;
  maxLineWidth: number;
  singleLineWidth: number;
  nowrap: boolean;
  ellipsis: boolean;
  innerW: number;
};

export type LayoutBox = {
  node: RawNode;
  cs: ComputedStyle;
  x: number;
  y: number;
  w: number;
  h: number;
  relX: number;
  relY: number;
  children: LayoutBox[];
  lines: { x: number; y: number; w: number; h: number; text: string }[];
  text?: TextMetrics;
  isText: boolean;
  svgRatio?: number | null;
};

type LayoutEnv = {
  cbW?: number;
  cbH?: number;
  availW?: number;
  fillW?: boolean;
  forceW?: number;
  forceH?: number;
};

function clampNum(v: number, lo: number, hi: number): number {
  return v < lo ? lo : v > hi ? hi : v;
}

function resolveLen(len: Len | null | undefined, base: number | undefined): number | undefined {
  if (!len) return undefined;
  if (len.px !== undefined) return len.px;
  if (len.pct !== undefined) return base === undefined ? undefined : (base * len.pct) / 100;
  return undefined;
}

function resolveMin(len: Len | null, base: number | undefined): number | undefined {
  const v = resolveLen(len, base);
  return v === undefined ? undefined : Math.max(0, v);
}

function padH(cs: ComputedStyle): number {
  return cs.padding.l + cs.padding.r + cs.border.l + cs.border.r;
}

function padV(cs: ComputedStyle): number {
  return cs.padding.t + cs.padding.b + cs.border.t + cs.border.b;
}

function isTextLeaf(node: RawNode): boolean {
  return node.text.length > 0 && node.children.length === 0 && node.tag !== "svg";
}

function svgAspect(node: RawNode): number | null {
  return node.svgRatio ?? null;
}

// Forward declarations via function declarations (hoisted).
function intrinsicWidth(node: RawNode): number {
  const cs = node.cs!;
  const extra = padH(cs);
  const margins = cs.margin.l + cs.margin.r;
  if (node.tag === "svg") {
    const w = resolveLen(cs.width, undefined);
    if (w !== undefined) return Math.max(0, w);
    const h = resolveLen(cs.height, undefined);
    const ratio = svgAspect(node);
    if (h !== undefined && ratio) return h * ratio;
    return 0;
  }
  if (isTextLeaf(node)) {
    return maxContentWidthOf(node.text, cs) + extra;
  }
  const kids = node.children.filter((c) => c.cs!.position !== "absolute" && c.cs!.display !== "none");
  if (cs.display === "flex" || cs.display === "inline-flex") {
    if (cs.flexDirection === "row") {
      let sum = 0;
      let count = 0;
      for (const child of kids) {
        const ccs = child.cs!;
        let cw: number;
        if (ccs.flexBasis && ccs.flexBasis.px !== undefined) {
          cw = Math.max(0, ccs.flexBasis.px);
          const min = resolveLen(ccs.minWidth, undefined);
          if (min !== undefined) cw = Math.max(cw, min);
        } else if (ccs.width && ccs.width.px !== undefined) {
          cw = Math.max(0, ccs.width.px);
        } else {
          cw = intrinsicWidth(child);
        }
        sum += cw + ccs.margin.l + ccs.margin.r;
        count++;
      }
      return sum + Math.max(0, count - 1) * cs.gap + extra;
    }
    let max = 0;
    for (const child of kids) {
      const ccs = child.cs!;
      let cw: number;
      if (ccs.width && ccs.width.px !== undefined) cw = Math.max(0, ccs.width.px);
      else cw = intrinsicWidth(child);
      cw += ccs.margin.l + ccs.margin.r;
      if (cw > max) max = cw;
    }
    return max + extra;
  }
  if (cs.display === "grid") {
    let max = 0;
    for (const child of kids) {
      const ccs = child.cs!;
      let cw: number;
      if (ccs.width && ccs.width.px !== undefined) cw = Math.max(0, ccs.width.px);
      else cw = intrinsicWidth(child);
      cw += ccs.margin.l + ccs.margin.r;
      if (cw > max) max = cw;
    }
    return max + extra;
  }
  if (node.tag === "span" || node.text.length > 0 && kids.length === 0) {
    return maxContentWidthOf(node.text, cs) + extra;
  }
  // Block container.
  let max = 0;
  for (const child of kids) {
    const ccs = child.cs!;
    let cw: number;
    if (ccs.width && ccs.width.px !== undefined) cw = Math.max(0, ccs.width.px);
    else cw = intrinsicWidth(child);
    cw += ccs.margin.l + ccs.margin.r;
    if (cw > max) max = cw;
  }
  // Inline replaced children (svg) also contribute.
  if (max === 0 && margins >= 0) {
    for (const child of kids) if (child.tag === "svg") max = Math.max(max, intrinsicWidth(child));
  }
  return max + extra;
}

// Text is rendered with bottom padding for descenders and an equal negative
// margin so that padding takes no layout room. Its margin box is the visible
// extent used for clipping, canvas bounds, and container overflow.
function flowBottom(box: LayoutBox): number {
  return box.y + box.h + Math.min(0, box.cs.margin.b);
}

function makeBox(node: RawNode, cs: ComputedStyle): LayoutBox {
  return {
    node,
    cs,
    x: 0,
    y: 0,
    w: 0,
    h: 0,
    relX: 0,
    relY: 0,
    children: [],
    lines: [],
    isText: false,
    svgRatio: node.tag === "svg" ? svgAspect(node) : undefined,
  };
}

function shiftBox(box: LayoutBox, dx: number, dy: number): void {
  if (dx === 0 && dy === 0) return;
  box.x += dx;
  box.y += dy;
  for (const line of box.lines) {
    line.x += dx;
    line.y += dy;
  }
  for (const child of box.children) shiftBox(child, dx, dy);
}

/** Positions an already laid out box (at local origin) inside a parent. */
function placeBox(box: LayoutBox, flowX: number, flowY: number): void {
  shiftBox(box, flowX + box.relX, flowY + box.relY);
}

function translateSubtree(box: LayoutBox, dx: number, dy: number): void {
  shiftBox(box, dx, dy);
}

// Determine the used border-box width of a node under an env.
function usedWidth(node: RawNode, cs: ComputedStyle, env: LayoutEnv): number {
  const cbW = env.cbW;
  const minW = resolveMin(cs.minWidth, cbW) ?? 0;
  const maxW = resolveLen(cs.maxWidth, cbW);
  let w: number;
  if (env.forceW !== undefined) {
    w = env.forceW;
  } else {
    const spec = resolveLen(cs.width, cbW);
    if (spec !== undefined) {
      w = spec;
    } else if (env.fillW && env.availW !== undefined) {
      w = env.availW - cs.margin.l - cs.margin.r;
    } else {
      const maxContent = intrinsicWidth(node);
      const avail = env.availW ?? Number.POSITIVE_INFINITY;
      w = Math.min(maxContent, avail);
    }
  }
  if (maxW !== undefined) w = Math.min(w, maxW);
  w = Math.max(w, minW);
  return Math.max(0, w);
}

type FlexPrep = {
  node: RawNode;
  cs: ComputedStyle;
  isText: boolean;
};

function layoutElement(node: RawNode, env: LayoutEnv): LayoutBox {
  const cs = node.cs!;
  const box = makeBox(node, cs);
  let relX = 0;
  let relY = 0;
  if (cs.position === "relative") {
    relX = resolveLen(cs.left, env.cbW) ?? 0;
    relY = resolveLen(cs.top, env.cbH) ?? 0;
  }
  box.relX = relX;
  box.relY = relY;

  const borderW = cs.border.l + cs.border.r;
  const borderH = cs.border.t + cs.border.b;
  const borderL = cs.border.l;
  const borderT = cs.border.t;

  // ---- SVG leaf ----
  if (node.tag === "svg") {
    const minW = resolveMin(cs.minWidth, env.cbW) ?? 0;
    const maxW = resolveLen(cs.maxWidth, env.cbW);
    const minH = resolveMin(cs.minHeight, env.cbH) ?? 0;
    const maxH = resolveLen(cs.maxHeight, env.cbH);
    let w: number;
    const wSpec = env.forceW ?? resolveLen(cs.width, env.cbW);
    let hSpec = env.forceH ?? resolveLen(cs.height, env.cbH);
    // A percentage height with no definite containing block height is auto.
    const heightRaw = resolveLen(cs.height, env.cbH);
    if (env.forceH === undefined && cs.height && cs.height.pct !== undefined && env.cbH === undefined) hSpec = undefined;
    else if (env.forceH === undefined) hSpec = heightRaw;
    const widthRaw = envelopeWidth(node, cs, env);
    if (wSpec !== undefined) w = wSpec;
    else if (widthRaw !== undefined) w = widthRaw;
    else w = intrinsicWidth(node);
    if (maxW !== undefined) w = Math.min(w, maxW);
    w = Math.max(w, minW);
    const ratio = svgAspect(node);
    if (hSpec !== undefined) {
      box.h = hSpec;
    } else if (ratio && w > 0) {
      box.h = w / ratio;
    } else {
      const attrH = resolveLen(cs.height, undefined);
      box.h = attrH ?? 0;
    }
    if (maxH !== undefined) box.h = Math.min(box.h, maxH);
    box.h = Math.max(box.h, minH);
    box.w = Math.max(0, w);
    box.h = Math.max(0, box.h);
    box.x = 0;
    box.y = 0;
    return box;
  }

  // ---- Text leaf ----
  if (isTextLeaf(node)) {
    const w = usedWidth(node, cs, env);
    const innerW = Math.max(0, w - padH(cs));
    const rawText = node.text;
    const lines = wrapText(rawText, cs, innerW);
    const clamp = cs.lineClamp;
    const visibleCount = clamp !== null ? Math.min(lines.length, clamp) : lines.length;
    const lineHeightPx = cs.lineHeightPx;
    const contentH = visibleCount * lineHeightPx;
    const thickness = padV(cs);

    let h: number;
    const minH = resolveMin(cs.minHeight, env.cbH) ?? 0;
    const maxH = resolveLen(cs.maxHeight, env.cbH);
    const hSpec = env.forceH ?? resolveLen(cs.height, env.cbH);
    if (hSpec !== undefined) h = hSpec;
    else {
      h = contentH + thickness;
      // line-clamp boxes in Chromium come out a hair shorter; cap so the
      // auto height stays faithful without introducing fake clipping.
      if (clamp !== null && visibleCount > 0) h = Math.min(h, contentH + thickness);
    }
    if (maxH !== undefined) h = Math.min(h, maxH);
    h = Math.max(h, minH);
    h = Math.max(0, h);

    box.w = w;
    box.h = h;
    box.isText = true;
    const singleW = maxContentWidthOf(rawText, cs);
    box.text = {
      rawText,
      totalLines: lines.length,
      visibleLines: visibleCount,
      lineHeightPx,
      maxLineWidth: singleW,
      singleLineWidth: singleW,
      nowrap: cs.whiteSpace === "nowrap",
      ellipsis: cs.whiteSpace === "nowrap" && cs.textOverflow === "ellipsis",
      innerW,
    };
    for (let i = 0; i < visibleCount; i++) {
      box.lines.push({
        x: borderL + cs.padding.l,
        y: borderT + cs.padding.t + i * lineHeightPx,
        w: lines[i]?.width ?? 0,
        h: lineHeightPx,
        text: lines[i]?.text ?? "",
      });
    }
    return box;
  }

  const isFlex = cs.display === "flex" || cs.display === "inline-flex";
  const isGrid = cs.display === "grid";
  const w = usedWidth(node, cs, env);
  const innerW = Math.max(0, w - padH(cs));

  const minH = resolveMin(cs.minHeight, env.cbH) ?? 0;
  const maxH = resolveLen(cs.maxHeight, env.cbH);
  const explicitH = env.forceH ?? resolveLen(cs.height, env.cbH);
  const hasHeightConstraint = minH > 0 || maxH !== undefined || cs.minHeight !== null || cs.maxHeight !== null;

  box.w = w;

  if (isFlex) {
    // First pass with auto height to learn the natural content height.
    const autoPhase = layoutFlexChildren(node, cs, innerW, undefined, borderL, borderT);
    const naturalH = autoPhase.contentH + padV(cs);
    let h: number;
    let definite = false;
    if (explicitH !== undefined) {
      h = explicitH;
      definite = true;
    } else {
      h = naturalH;
      if (maxH !== undefined) h = Math.min(h, maxH);
      h = Math.max(h, minH);
      if (Math.abs(h - naturalH) > 0.01) definite = true;
    }
    if (maxH !== undefined) h = Math.min(h, maxH);
    h = Math.max(h, minH);
    h = Math.max(0, h);
    const innerH = Math.max(0, h - padV(cs));
    if (definite) {
      const finalPhase = layoutFlexChildren(node, cs, innerW, innerH, borderL, borderT);
      box.children = finalPhase.children;
      box.h = h;
    } else {
      box.children = autoPhase.children;
      box.h = h;
    }
    return box;
  }

  if (isGrid) {
    const autoPhase = layoutGridChildren(node, cs, innerW, undefined, borderL, borderT);
    const naturalH = autoPhase.contentH + padV(cs);
    let h: number;
    let definite = false;
    if (explicitH !== undefined) {
      h = explicitH;
      definite = true;
    } else {
      h = naturalH;
      if (maxH !== undefined) h = Math.min(h, maxH);
      h = Math.max(h, minH);
      if (Math.abs(h - naturalH) > 0.01) definite = true;
    }
    if (maxH !== undefined) h = Math.min(h, maxH);
    h = Math.max(h, minH);
    h = Math.max(0, h);
    const innerH = Math.max(0, h - padV(cs));
    if (definite) {
      const finalPhase = layoutGridChildren(node, cs, innerW, innerH, borderL, borderT);
      box.children = finalPhase.children;
      box.h = h;
    } else {
      box.children = autoPhase.children;
      box.h = h;
    }
    return box;
  }

  // ---- Block container ----
  const autoPhase = layoutBlockChildren(node, cs, innerW, undefined, borderL, borderT, false);
  const naturalH = autoPhase.contentH + padV(cs);
  let h: number;
  let definite = false;
  if (explicitH !== undefined) {
    h = explicitH;
    definite = true;
  } else {
    h = naturalH;
    if (maxH !== undefined) h = Math.min(h, maxH);
    h = Math.max(h, minH);
    if (Math.abs(h - naturalH) > 0.01) definite = true;
  }
  if (maxH !== undefined) h = Math.min(h, maxH);
  h = Math.max(h, minH);
  h = Math.max(0, h);
  const innerH = Math.max(0, h - padV(cs));
  if (definite || explicitH !== undefined) {
    const finalPhase = layoutBlockChildren(node, cs, innerW, innerH, borderL, borderT, true);
    box.children = finalPhase.children;
  } else {
    box.children = autoPhase.children;
  }
  box.h = h;
  return box;
}

// For svg leaves, usedWidth() would use intrinsicWidth that relies on ratio;
// resolve the width without recursing through aspect height.
function envelopeWidth(node: RawNode, cs: ComputedStyle, env: LayoutEnv): number | undefined {
  const cbW = env.cbW;
  const minW = resolveMin(cs.minWidth, cbW) ?? 0;
  const maxW = resolveLen(cs.maxWidth, cbW);
  let w: number | undefined;
  const spec = resolveLen(cs.width, cbW);
  if (spec !== undefined) w = spec;
  else if (env.fillW && env.availW !== undefined) w = env.availW - cs.margin.l - cs.margin.r;
  if (w === undefined) return undefined;
  if (maxW !== undefined) w = Math.min(w, maxW);
  w = Math.max(w, minW);
  return Math.max(0, w);
}

function flowChildren(node: RawNode): RawNode[] {
  return node.children.filter((c) => c.cs!.position !== "absolute" && c.cs!.display !== "none");
}

// Layout absolute children of a positioned container after its box size is known.
function layoutAbsoluteChildren(
  container: LayoutBox,
  parentNode: RawNode,
): void {
  const cs = container.cs;
  if (cs.position === "static") return;
  const cbX = cs.border.l;
  const cbY = cs.border.t;
  const cbW = Math.max(0, container.w - cs.border.l - cs.border.r);
  const cbH = Math.max(0, container.h - cs.border.t - cs.border.b);
  for (const child of parentNode.children) {
    const ccs = child.cs!;
    if (ccs.position !== "absolute" || ccs.display === "none") continue;
    const left = resolveLen(ccs.left, cbW);
    const right = resolveLen(ccs.right, cbW);
    const top = resolveLen(ccs.top, cbH);
    const bottom = resolveLen(ccs.bottom, cbH);
    let forceW: number | undefined;
    let forceH: number | undefined;
    const widthSpec = resolveLen(ccs.width, cbW);
    const heightSpec = resolveLen(ccs.height, cbH);
    if (widthSpec !== undefined) forceW = widthSpec;
    else if (left !== undefined && right !== undefined) forceW = Math.max(0, cbW - left - right - ccs.margin.l - ccs.margin.r);
    if (heightSpec !== undefined) forceH = heightSpec;
    else if (top !== undefined && bottom !== undefined) forceH = Math.max(0, cbH - top - bottom - ccs.margin.t - ccs.margin.b);
    const childBox = layoutElement(child, {
      cbW: cbW,
      cbH: cbH,
      availW: cbW,
      forceW,
      forceH,
    });
    let px: number;
    if (left !== undefined) px = cbX + left + ccs.margin.l;
    else if (right !== undefined) px = cbX + cbW - right - ccs.margin.r - childBox.w;
    else px = cbX + ccs.margin.l;
    let py: number;
    if (top !== undefined) py = cbY + top + ccs.margin.t;
    else if (bottom !== undefined) py = cbY + cbH - bottom - ccs.margin.b - childBox.h;
    else py = cbY + ccs.margin.t;
    placeBox(childBox, px, py);
    layoutAbsoluteChildren(childBox, child);
    container.children.push(childBox);
  }
}

// ---------- block layout ----------

type Phase = { children: LayoutBox[]; contentH: number };

function layoutBlockChildren(
  node: RawNode,
  cs: ComputedStyle,
  innerW: number,
  innerH: number | undefined,
  borderL: number,
  borderT: number,
  definite: boolean,
): Phase {
  const children: LayoutBox[] = [];
  let cursorY = 0;
  for (const child of flowChildren(node)) {
    const ccs = child.cs!;
    const fill = child.tag === "svg" ? false : true;
    const childBox = layoutElement(child, {
      cbW: innerW,
      cbH: definite ? innerH : undefined,
      availW: innerW,
      fillW: fill,
    });
    layoutAbsoluteChildren(childBox, child);
    const flowX = borderL + cs.padding.l + ccs.margin.l;
    const flowY = borderT + cs.padding.t + cursorY + ccs.margin.t;
    placeBox(childBox, flowX, flowY);
    cursorY += ccs.margin.t + childBox.h + ccs.margin.b;
    children.push(childBox);
  }
  const contentH = definite && innerH !== undefined ? innerH : cursorY;
  // Absolute children of this node were collected by the caller once box size is known.
  return { children, contentH };
}

// ---------- flex layout ----------

type FlexItem = {
  node: RawNode;
  cs: ComputedStyle;
  mL: number;
  mR: number;
  mT: number;
  mB: number;
  crossW: number; // column cross width, or row final width after distribution
  baseMain: number;
  finalMain: number;
  minMain: number;
  maxMain: number;
  grow: number;
  shrink: number;
  provisional?: LayoutBox;
  final?: LayoutBox;
  finalH?: number;
};

function distributeFlex(
  items: FlexItem[],
  free: number,
): number[] {
  const sizes = items.map((it) => it.baseMain);
  if (items.length === 0) return sizes;
  if (free > 0) {
    const active = new Set<number>();
    for (let i = 0; i < items.length; i++) if (items[i].grow > 0) active.add(i);
    let remaining = free;
    let guard = 0;
    while (remaining > 0.001 && active.size > 0 && guard++ < 20) {
      let totalGrow = 0;
      for (const i of active) totalGrow += items[i].grow;
      if (totalGrow <= 0) break;
      let consumed = 0;
      for (const i of [...active]) {
        const it = items[i];
        const share = (remaining * it.grow) / totalGrow;
        const room = Math.max(0, it.maxMain - sizes[i]);
        const add = Math.min(share, room);
        sizes[i] += add;
        consumed += add;
        if (sizes[i] >= it.maxMain - 0.0001) active.delete(i);
      }
      if (consumed <= 0.0001) break;
      remaining -= consumed;
    }
  } else if (free < 0) {
    const active = new Set<number>();
    for (let i = 0; i < items.length; i++) if (items[i].shrink > 0 && sizes[i] > 0) active.add(i);
    let remaining = -free;
    let guard = 0;
    while (remaining > 0.001 && active.size > 0 && guard++ < 20) {
      let totalScaled = 0;
      for (const i of active) totalScaled += items[i].shrink * items[i].baseMain;
      if (totalScaled <= 0) break;
      let consumed = 0;
      for (const i of [...active]) {
        const it = items[i];
        const share = (remaining * it.shrink * it.baseMain) / totalScaled;
        const room = Math.max(0, sizes[i] - it.minMain);
        const cut = Math.min(share, room);
        sizes[i] -= cut;
        consumed += cut;
        if (sizes[i] <= it.minMain + 0.0001) active.delete(i);
      }
      if (consumed <= 0.0001) break;
      remaining -= consumed;
    }
  }
  return sizes;
}

function crossAlignOffset(align: string, available: number, outer: number): number {
  if (align === "center") return (available - outer) / 2;
  if (align === "flex-end" || align === "end" || align === "trailing" || align === "bottom") return available - outer;
  return 0;
}

function justifyOffset(justify: string, remaining: number): number {
  if (justify === "center") return remaining / 2;
  if (justify === "flex-end" || justify === "end" || justify === "trailing" || justify === "bottom") return remaining;
  return 0;
}

function layoutFlexChildren(
  node: RawNode,
  cs: ComputedStyle,
  innerW: number,
  innerH: number | undefined,
  borderL: number,
  borderT: number,
): Phase {
  const definiteH = innerH !== undefined;
  const items: RawNode[] = flowChildren(node);
  const isColumn = cs.flexDirection === "column";
  const gap = Math.max(0, cs.gap);
  const contentOriginX = borderL + cs.padding.l;
  const contentOriginY = borderT + cs.padding.t;

  if (!isColumn) {
    // ----- row -----
    const flex: FlexItem[] = items.map((child) => {
      const ccs = child.cs!;
      const mL = ccs.margin.l;
      const mR = ccs.margin.r;
      const mT = ccs.margin.t;
      const mB = ccs.margin.b;
      const minMain = resolveMin(ccs.minWidth, innerW) ?? 0;
      const maxMainRaw = resolveLen(ccs.maxWidth, innerW);
      const maxMain = maxMainRaw === undefined ? Number.POSITIVE_INFINITY : maxMainRaw;
      let base: number;
      const basis = ccs.flexBasis;
      const basisPx = resolveLen(basis, innerW);
      if (basis !== null && basis !== undefined && basisPx !== undefined && !(basis.pct !== undefined && innerW === undefined)) {
        base = basisPx;
      } else {
        const widthSpec = resolveLen(ccs.width, innerW);
        if (widthSpec !== undefined) base = widthSpec;
        else base = intrinsicWidth(child);
      }
      base = Math.max(0, base);
      if (maxMain !== Number.POSITIVE_INFINITY) base = Math.min(base, maxMain);
      base = Math.max(base, minMain);
      return {
        node: child,
        cs: ccs,
        mL, mR, mT, mB,
        crossW: 0,
        baseMain: base,
        finalMain: base,
        minMain,
        maxMain,
        grow: Math.max(0, ccs.flexGrow),
        shrink: Math.max(0, ccs.flexShrink),
      };
    });
    const margins = flex.reduce((s, it) => s + it.mL + it.mR, 0);
    const gaps = Math.max(0, flex.length - 1) * gap;
    const used = flex.reduce((s, it) => s + it.baseMain, 0) + margins + gaps;
    const free = innerW - used;
    const sizes = distributeFlex(flex, free);
    for (let i = 0; i < flex.length; i++) {
      flex[i].finalMain = sizes[i];
      flex[i].crossW = sizes[i];
    }

    // Provisional layouts at final widths to learn heights.
    for (const it of flex) {
      const box = layoutElement(it.node, {
        cbW: innerW,
        cbH: definiteH ? innerH : undefined,
        availW: innerW,
        forceW: it.finalMain,
      });
      layoutAbsoluteChildren(box, it.node);
      it.provisional = box;
    }
    let lineCross = 0;
    for (const it of flex) {
      const outerH = it.provisional!.h + it.mT + it.mB;
      if (outerH > lineCross) lineCross = outerH;
    }
    if (definiteH && innerH !== undefined) lineCross = innerH;

    // Finalize cross sizes (stretch) and positions.
    const finalBoxes: LayoutBox[] = [];
    let cursorX = 0;
    const actualUsed = flex.reduce((s, it) => s + it.finalMain + it.mL + it.mR, 0) + gaps;
    const remaining = innerW - actualUsed;
    let startX = justifyOffset(cs.justifyContent, remaining);
    cursorX = startX;
    for (const it of flex) {
      const align = it.cs.alignSelf ?? cs.alignItems;
      const autoHeight = it.cs.height === null;
      let box = it.provisional!;
      if (align === "stretch" && autoHeight) {
        const targetH = Math.max(0, lineCross - it.mT - it.mB);
        if (Math.abs(targetH - box.h) > 0.001) {
          box = layoutElement(it.node, {
            cbW: innerW,
            cbH: definiteH ? innerH : undefined,
            availW: innerW,
            forceW: it.finalMain,
            forceH: targetH,
          });
          layoutAbsoluteChildren(box, it.node);
        }
      }
      const outerH = box.h + it.mT + it.mB;
      const alignOffset = crossAlignOffset(align === "stretch" ? "flex-start" : align, lineCross, outerH);
      const flowX = contentOriginX + cursorX + it.mL;
      const flowY = contentOriginY + alignOffset + it.mT;
      placeBox(box, flowX, flowY);
      finalBoxes.push(box);
      cursorX += it.finalMain + it.mL + it.mR + gap;
    }
    return {
      children: finalBoxes,
      contentH: definiteH && innerH !== undefined ? innerH : lineCross,
    };
  }

  // ----- column -----
  const flex: FlexItem[] = items.map((child) => {
    const ccs = child.cs!;
    const mL = ccs.margin.l;
    const mR = ccs.margin.r;
    const mT = ccs.margin.t;
    const mB = ccs.margin.b;
    const minMain = resolveMin(ccs.minHeight, definiteH ? innerH : undefined) ?? 0;
    const maxMainRaw = resolveLen(ccs.maxHeight, definiteH ? innerH : undefined);
    const maxMain = maxMainRaw === undefined ? Number.POSITIVE_INFINITY : maxMainRaw;

    // Cross width (border-box).
    const minW = resolveMin(ccs.minWidth, innerW) ?? 0;
    const maxWRaw = resolveLen(ccs.maxWidth, innerW);
    const maxW = maxWRaw === undefined ? Number.POSITIVE_INFINITY : maxWRaw;
    const align = ccs.alignSelf ?? cs.alignItems;
    const widthSpec = resolveLen(ccs.width, innerW);
    let crossW: number;
    if (widthSpec !== undefined) {
      crossW = widthSpec;
    } else if (align === "stretch") {
      crossW = Math.max(0, innerW - mL - mR);
    } else {
      crossW = Math.min(intrinsicWidth(child), Math.max(0, innerW - mL - mR));
    }
    if (maxW !== Number.POSITIVE_INFINITY) crossW = Math.min(crossW, maxW);
    crossW = Math.max(crossW, minW);
    crossW = Math.max(0, crossW);

    // Provisional layout at the cross width to learn auto height.
    const provisional = layoutElement(child, {
      cbW: innerW,
      cbH: definiteH ? innerH : undefined,
      availW: innerW,
      forceW: crossW,
    });
    layoutAbsoluteChildren(provisional, child);
    let base: number;
    const basis = ccs.flexBasis;
    const basisPx = resolveLen(basis, definiteH ? innerH : undefined);
    if (basis !== null && basis !== undefined && basisPx !== undefined) base = basisPx;
    else {
      const heightSpec = resolveLen(ccs.height, definiteH ? innerH : undefined);
      if (heightSpec !== undefined) base = heightSpec;
      else base = provisional.h;
    }
    base = Math.max(0, base);
    if (maxMain !== Number.POSITIVE_INFINITY) base = Math.min(base, maxMain);
    base = Math.max(base, minMain);
    return {
      node: child,
      cs: ccs,
      mL, mR, mT, mB,
      crossW,
      baseMain: base,
      finalMain: base,
      minMain,
      maxMain,
      grow: Math.max(0, ccs.flexGrow),
      shrink: Math.max(0, ccs.flexShrink),
      provisional,
    };
  });

  const marginsV = flex.reduce((s, it) => s + it.mT + it.mB, 0);
  const gaps = Math.max(0, flex.length - 1) * gap;
  const used = flex.reduce((s, it) => s + it.baseMain, 0) + marginsV + gaps;
  const free = definiteH && innerH !== undefined ? innerH - used : 0;
  const sizes = distributeFlex(flex, free);
  for (let i = 0; i < flex.length; i++) flex[i].finalMain = sizes[i];

  // Lay out each item at its final cross and main size.
  for (const it of flex) {
    const box = layoutElement(it.node, {
      cbW: innerW,
      cbH: definiteH ? innerH : undefined,
      availW: innerW,
      forceW: it.crossW,
      forceH: it.finalMain,
    });
    layoutAbsoluteChildren(box, it.node);
    it.final = box;
  }

  const actualUsed = flex.reduce((s, it) => s + it.finalMain + it.mT + it.mB, 0) + gaps;
  const containerMain = definiteH && innerH !== undefined ? innerH : used;
  const remaining = containerMain - actualUsed;
  let cursorY = justifyOffset(cs.justifyContent, remaining);
  const finalBoxes: LayoutBox[] = [];
  for (const it of flex) {
    const box = it.final!;
    const outerW = it.crossW + it.mL + it.mR;
    const align = it.cs.alignSelf ?? cs.alignItems;
    let offsetX: number;
    if (align === "stretch") offsetX = 0;
    else offsetX = crossAlignOffset(align, innerW, outerW);
    const flowX = contentOriginX + offsetX + it.mL;
    const flowY = contentOriginY + cursorY + it.mT;
    placeBox(box, flowX, flowY);
    finalBoxes.push(box);
    cursorY += it.finalMain + it.mT + it.mB + gap;
  }
  return { children: finalBoxes, contentH: containerMain };
}

// ---------- grid layout ----------

function layoutGridChildren(
  node: RawNode,
  cs: ComputedStyle,
  innerW: number,
  innerH: number | undefined,
  borderL: number,
  borderT: number,
): Phase {
  const definiteH = innerH !== undefined;
  const items = flowChildren(node);
  const contentOriginX = borderL + cs.padding.l;
  const contentOriginY = borderT + cs.padding.t;
  const isZstack = cs.gridTemplateRows.trim() !== "";
  const justifyItems = cs.justifyItems;
  const alignItems = cs.alignItems;

  // Compute each item's used width and its minimum height contribution.
  type GridItem = {
    node: RawNode;
    cs: ComputedStyle;
    w: number;
    minH: number;
    box?: LayoutBox;
    h?: number;
  };
  const gridItems: GridItem[] = items.map((child) => {
    const ccs = child.cs!;
    const mL = ccs.margin.l;
    const mR = ccs.margin.r;
    const minW = resolveMin(ccs.minWidth, innerW) ?? 0;
    const maxW = resolveLen(ccs.maxWidth, innerW);
    const widthSpec = resolveLen(ccs.width, innerW);
    let w: number;
    if (widthSpec !== undefined) w = widthSpec;
    else if (justifyItems === "stretch") w = Math.max(0, innerW - mL - mR);
    else w = Math.min(intrinsicWidth(child), Math.max(0, innerW - mL - mR));
    if (maxW !== undefined) w = Math.min(w, maxW);
    w = Math.max(w, minW);
    w = Math.max(0, w);
    // Min-content height contribution: percentages of the row track treat as auto.
    const natural = layoutElement(child, {
      cbW: innerW,
      cbH: undefined,
      availW: innerW,
      forceW: w,
    });
    layoutAbsoluteChildren(natural, child);
    const minH = natural.h + ccs.margin.t + ccs.margin.b;
    return { node: child, cs: ccs, w, minH };
  });

  let trackH: number;
  let trackW = innerW;
  if (isZstack) {
    let maxContrib = 0;
    for (const it of gridItems) if (it.minH > maxContrib) maxContrib = it.minH;
    if (definiteH && innerH !== undefined) trackH = Math.max(innerH, maxContrib);
    else trackH = maxContrib;
  } else {
    // Auto rows: one row per child, each sized to content; stretch to fill
    // a definite container height when there is a single child.
    if (gridItems.length <= 1) {
      const one = gridItems[0];
      const naturalH = one ? one.minH : 0;
      trackH = definiteH && innerH !== undefined ? Math.max(innerH, naturalH) : naturalH;
    } else {
      let sum = 0;
      for (const it of gridItems) sum += it.minH;
      trackH = definiteH && innerH !== undefined ? Math.max(innerH, sum) : sum;
    }
  }

  const rowCount = isZstack ? 1 : Math.max(1, gridItems.length);
  const totalTrackH = isZstack ? trackH : trackH;
  const finalBoxes: LayoutBox[] = [];
  const rowH = isZstack || rowCount === 1 ? trackH : totalTrackH / rowCount;

  for (let index = 0; index < gridItems.length; index++) {
    const it = gridItems[index];
    const ccs = it.cs;
    const mL = ccs.margin.l;
    const mR = ccs.margin.r;
    const mT = ccs.margin.t;
    const mB = ccs.margin.b;
    const cellW = trackW;
    const cellH = isZstack ? trackH : rowH;

    // Height: definite CSS height (percentage of cell height) or auto/stretch.
    const heightSpec = resolveLen(ccs.height, cellH);
    const minH = resolveMin(ccs.minHeight, cellH) ?? 0;
    const maxH = resolveLen(ccs.maxHeight, cellH);
    let forceH: number | undefined;
    let stretch = false;
    if (heightSpec !== undefined) {
      forceH = undefined; // resolved by layoutElement via env.cbH = cellH
    } else if (alignItems === "stretch") {
      stretch = true;
      forceH = Math.max(0, cellH - mT - mB);
    }
    const box = layoutElement(it.node, {
      cbW: cellW,
      cbH: cellH,
      availW: cellW,
      forceW: it.w,
      forceH,
    });
    layoutAbsoluteChildren(box, it.node);
    let h = box.h;
    if (stretch) h = box.h;

    // Alignment inside cell.
    const outerW = it.w + mL + mR;
    const outerH = box.h + mT + mB;
    const xOff = justifyItems === "stretch" ? 0 : crossAlignOffset(justifyItems, cellW, outerW);
    const align = alignItems === "stretch" ? "flex-start" : alignItems;
    const yOff = crossAlignOffset(align, cellH, outerH);
    const rowTop = isZstack ? 0 : index * rowH;
    placeBox(box, contentOriginX + xOff + mL, contentOriginY + rowTop + yOff + mT);
    finalBoxes.push(box);
  }

  const contentH = definiteH && innerH !== undefined ? innerH : trackH;
  return { children: finalBoxes, contentH };
}

// ---------- public analysis ----------

function parseCanvas(size: WidgetSize): { w: number; h: number } {
  return CANVAS[size] ?? CANVAS.small;
}

function nearestPath(node: RawNode | null, fallback: string): string {
  let cur: RawNode | null = node;
  while (cur) {
    if (cur.path !== undefined) return cur.path;
    cur = (cur as RawNode & { parent?: RawNode | null }).parent ?? null;
  }
  return fallback;
}

function linkParents(node: RawNode, parent: RawNode | null): void {
  (node as RawNode & { parent?: RawNode | null }).parent = parent;
  for (const child of node.children) linkParents(child, node);
}

type FlatBox = {
  box: LayoutBox;
  path: string;
  clipAncestors: { x: number; y: number; w: number; h: number }[];
};

function flattenBoxes(
  box: LayoutBox,
  ancestors: LayoutBox[],
  out: FlatBox[],
  fallbackPath: string,
): void {
  const path = nearestPath(box.node, fallbackPath);
  const clipAncestors: { x: number; y: number; w: number; h: number }[] = [];
  for (const anc of ancestors) {
    if (anc.cs.overflow.includes("hidden")) {
      clipAncestors.push({
        x: anc.x + anc.cs.border.l,
        y: anc.y + anc.cs.border.t,
        w: Math.max(0, anc.w - anc.cs.border.l - anc.cs.border.r),
        h: Math.max(0, anc.h - anc.cs.border.t - anc.cs.border.b),
      });
    }
  }
  out.push({ box, path, clipAncestors });
  for (const child of box.children) flattenBoxes(child, [...ancestors, box], out, path);
}

function intersectRect(
  a: { x: number; y: number; w: number; h: number },
  b: { x: number; y: number; w: number; h: number },
): { x: number; y: number; w: number; h: number } {
  const x1 = Math.max(a.x, b.x);
  const y1 = Math.max(a.y, b.y);
  const x2 = Math.min(a.x + a.w, b.x + b.w);
  const y2 = Math.min(a.y + a.h, b.y + b.h);
  return { x: x1, y: y1, w: Math.max(0, x2 - x1), h: Math.max(0, y2 - y1) };
}

function visibleLineRects(flat: FlatBox): { x: number; y: number; w: number; h: number }[] {
  const box = flat.box;
  const rects = [];
  for (const line of box.lines) {
    let r = { x: line.x, y: line.y, w: line.w, h: line.h };
    if (box.cs.overflow.includes("hidden")) {
      const padBox = {
        x: box.x + box.cs.border.l,
        y: box.y + box.cs.border.t,
        w: Math.max(0, box.w - box.cs.border.l - box.cs.border.r),
        h: Math.max(0, box.h - box.cs.border.t - box.cs.border.b),
      };
      r = intersectRect(r, padBox);
    }
    for (const clip of flat.clipAncestors) r = intersectRect(r, clip);
    if (r.w > 0.5 && r.h > 0.5) rects.push(r);
  }
  return rects;
}

export function layoutWidgetHtml(html: string, size: WidgetSize): LayoutResult {
  const canvas = parseCanvas(size);
  const parsed = parseHtml(html);
  const widget = findFirst(parsed, (n) => (n.attrs["class"] ?? "").includes("sill-widget")) ?? parsed;
  const inner = widget.children[0] ?? widget;
  assignStyles(parsed, null);
  linkParents(parsed, null);

  // The inner wrapper is the fixed canvas frame.
  const rootBox = layoutElement(inner, {
    cbW: canvas.w,
    cbH: canvas.h,
    availW: canvas.w,
    forceW: canvas.w,
    forceH: canvas.h,
  });
  // Root element's own children that are absolute need the root box size.
  layoutAbsoluteChildren(rootBox, inner);
  // layoutElement above already added absolute children of inner's descendants;
  // avoid double-adding inner's own absolute children by checking.
  // (inner itself is treated as the canvas; its absolute children were skipped in flow.)

  const flat: FlatBox[] = [];
  flattenBoxes(rootBox, [], flat, `layouts.${size}`);

  const findings: GeometryFinding[] = [];
  const seen = new Set<string>();
  const add = (code: GeometryCode, path: string, message: string): void => {
    const key = `${code}|${path}`;
    if (seen.has(key)) return;
    seen.add(key);
    findings.push({ code, path, message });
  };

  // Text checks.
  for (const flatBox of flat) {
    const box = flatBox.box;
    if (!box.isText || !box.text) continue;
    const tm = box.text;
    const path = flatBox.path;

    // Vertical clipping against the text's own box. Bottom padding is inside
    // the border box and is not required for the line boxes to fit.
    const neededH = tm.visibleLines * tm.lineHeightPx + box.cs.padding.t + box.cs.border.t + box.cs.border.b;
    if (box.h + CLIP_TOLERANCE < neededH) {
      const diff = neededH - box.h;
      add(
        "text-clipped",
        path,
        `Text "${shortText(tm.rawText)}" is clipped vertically by ${Math.round(diff)}px (needs ${Math.round(neededH)}px height, has ${Math.round(box.h)}px). Give its frame room or reduce lines/font size.`,
      );
    }

    // Single-line ellipsis.
    if (tm.ellipsis && tm.innerW >= 0 && tm.singleLineWidth > tm.innerW + ELLIPSIS_TOLERANCE) {
      const diff = tm.singleLineWidth - tm.innerW;
      add(
        "text-ellipsis",
        path,
        `Text "${shortText(tm.rawText)}" is cut off with an ellipsis by ${Math.round(diff)}px (needs ${Math.round(tm.singleLineWidth)}px, has ${Math.round(tm.innerW)}px). Shorten it, lower the font size, or give the row more width.`,
      );
    }

    // Multiline line-clamp truncation.
    if (tm.totalLines > tm.visibleLines) {
      const hidden = tm.totalLines - tm.visibleLines;
      add(
        "text-ellipsis",
        path,
        `Text "${shortText(tm.rawText)}" is cut off after ${tm.visibleLines} of ${tm.totalLines} lines by its line limit (${hidden} more line${hidden === 1 ? "" : "s"} hidden). Shorten it, lower the font size, or give it more width.`,
      );
    }

    // Text clipped by a clipping ancestor (other than canvas bounds, which is off-canvas).
    for (const clip of flatBox.clipAncestors) {
      const bx = box.x;
      const by = box.y;
      const right = bx + box.w;
      const bottom = flowBottom(box);
      const cutLeft = clip.x - bx;
      const cutRight = right - (clip.x + clip.w);
      const cutTop = clip.y - by;
      const cutBottom = bottom - (clip.y + clip.h);
      const maxCut = Math.max(cutLeft, cutRight, cutTop, cutBottom);
      if (maxCut > CLIP_TOLERANCE) {
        // Ignore the canvas clipping wrapper when the element is fully inside the canvas.
        const outsideCanvas = bx < -OFF_CANVAS_TOLERANCE || by < -OFF_CANVAS_TOLERANCE ||
          right > canvas.w + OFF_CANVAS_TOLERANCE || bottom > canvas.h + OFF_CANVAS_TOLERANCE;
        if (outsideCanvas) {
          add(
            "content-off-canvas",
            path,
            `Text "${shortText(tm.rawText)}" extends outside the ${size} widget canvas (${canvas.w}x${canvas.h}). Move it into the canvas or shrink the layout.`,
          );
        } else if (clip.w < canvas.w - 0.5 || clip.h < canvas.h - 0.5) {
          add(
            "text-clipped",
            path,
            `Text "${shortText(tm.rawText)}" is clipped by a parent with overflow hidden (${Math.round(maxCut)}px cut off). Give the text more room or remove the clip.`,
          );
        }
      }
    }

    // A Lock Screen circle has no corners.
    if (size === "circular") {
      const mid = canvas.w / 2;
      let over = 0;
      for (const r of visibleLineRects(flatBox)) {
        // The letters sit inside the line box, which is a little taller than they are.
        const slack = r.h * 0.15;
        for (const x of [r.x, r.x + r.w]) for (const y of [r.y + slack, r.y + r.h - slack]) over = Math.max(over, Math.hypot(x - mid, y - mid) - mid);
      }
      if (over > 1) {
        add(
          "content-off-canvas",
          path,
          `Text "${shortText(tm.rawText)}" reaches ${Math.ceil(over)}pt outside the circle, where the corners are cut off. Move it toward the middle, where the circle is widest, or make it shorter.`,
        );
      }
    }

    // Off-canvas text.
    if (
      box.x < -OFF_CANVAS_TOLERANCE || box.y < -OFF_CANVAS_TOLERANCE ||
      box.x + box.w > canvas.w + OFF_CANVAS_TOLERANCE || flowBottom(box) > canvas.h + OFF_CANVAS_TOLERANCE
    ) {
      add(
        "content-off-canvas",
        path,
        `Text "${shortText(tm.rawText)}" extends outside the ${size} widget canvas (${canvas.w}x${canvas.h}). Move it into the canvas or shrink the layout.`,
      );
    }
  }

  // Off-canvas and container-overflow checks for all boxes.
  for (let i = 0; i < flat.length; i++) {
    const flatBox = flat[i];
    const box = flatBox.box;
    if (box.isText) continue;
    const path = flatBox.path;
    if (
      box.x < -OFF_CANVAS_TOLERANCE || box.y < -OFF_CANVAS_TOLERANCE ||
      box.x + box.w > canvas.w + OFF_CANVAS_TOLERANCE || box.y + box.h > canvas.h + OFF_CANVAS_TOLERANCE
    ) {
      // Skip pure layout wrappers with no path of their own unless they are design nodes.
      if (box.node.path !== undefined) {
        add(
          "content-off-canvas",
          path,
          `This element extends outside the ${size} widget canvas (${canvas.w}x${canvas.h}). Move it into the canvas or shrink the layout.`,
        );
      }
    }

    // Container content overflow beyond its content box. Only containers that
    // actually clip their content, or grid containers whose tracks grow past
    // their box, are reported. Ordinary flex children routinely overrun their
    // parent's content box (line-box overhang, fixed-width rows, relative
    // offsets) without any visible fault.
    const clipsContent = /hidden|clip|auto|scroll/.test(box.cs.overflow);
    const isGrid = box.cs.display === "grid" || box.cs.display === "inline-grid";
    if (box.children.length > 0 && (clipsContent || isGrid)) {
      const contentLeft = box.x + box.cs.border.l + box.cs.padding.l;
      const contentTop = box.y + box.cs.border.t + box.cs.padding.t;
      const contentRight = contentLeft + Math.max(0, box.w - padH(box.cs));
      const contentBottom = contentTop + Math.max(0, box.h - padV(box.cs));
      let maxRight = contentRight;
      let maxBottom = contentBottom;
      let minLeft = contentLeft;
      let minTop = contentTop;
      let hasFlow = false;
      for (const child of box.children) {
        if (child.cs.position === "absolute") continue;
        // For unclipped grids, relative offsets are deliberate placement; an
        // item that still outgrows the grid track is a real overflow.
        const shifted = isGrid && !clipsContent && child.cs.position === "relative";
        const cx = shifted ? child.x - child.relX : child.x;
        const cy = shifted ? child.y - child.relY : child.y;
        hasFlow = true;
        maxRight = Math.max(maxRight, cx + child.w);
        maxBottom = Math.max(maxBottom, cy + child.h + Math.min(0, child.cs.margin.b));
        minLeft = Math.min(minLeft, cx);
        minTop = Math.min(minTop, cy);
      }
      if (hasFlow) {
        const overflowR = maxRight - contentRight;
        const overflowB = maxBottom - contentBottom;
        const overflowL = contentLeft - minLeft;
        const overflowT = contentTop - minTop;
        const worst = Math.max(overflowR, overflowB, overflowL, overflowT);
        if (worst > CLIP_TOLERANCE) {
          add(
            "content-overflow",
            path,
            `Content overflows its container by about ${Math.round(worst)}px. Make the frame taller/wider, reduce content, or tighten spacing.`,
          );
        }
      }
    }
  }

  // Text-to-text collisions using line-height content boxes. Faint text is
  // treated as a watermark or glow layer behind the readable content.
  const textFlats = flat.filter((f) => f.box.isText && f.box.cs.effectiveOpacity > DECORATIVE_TEXT_OPACITY);
  for (let i = 0; i < textFlats.length; i++) {
    for (let j = i + 1; j < textFlats.length; j++) {
      const a = textFlats[i];
      const b = textFlats[j];
      const ra = visibleLineRects(a);
      const rb = visibleLineRects(b);
      if (ra.length === 0 || rb.length === 0) continue;
      let overlapX = 0;
      let overlapY = 0;
      for (const la of ra) for (const lb of rb) {
        const ix = Math.min(la.x + la.w, lb.x + lb.w) - Math.max(la.x, lb.x);
        const iy = Math.min(la.y + la.h, lb.y + lb.h) - Math.max(la.y, lb.y);
        if (ix > 0 && iy > 0) {
          overlapX = Math.max(overlapX, ix);
          overlapY = Math.max(overlapY, iy);
        }
      }
      if (overlapX > COLLISION_TOLERANCE && overlapY > COLLISION_TOLERANCE) {
        const path = a.path;
        add(
          "text-collision",
          path,
          `Text "${shortText(a.box.text!.rawText)}" overlaps "${shortText(b.box.text!.rawText)}" by ${Math.round(overlapX)}x${Math.round(overlapY)}px. Give them separate vertical space or shrink the content.`,
        );
      }
    }
  }

  return {
    width: canvas.w,
    height: canvas.h,
    root: rootBox,
    boxes: flat.map((f) => f.box),
    findings,
  };
}

function shortText(text: string): string {
  const clean = text.replace(/\s+/g, " ").trim();
  return clean.length > 28 ? clean.slice(0, 25) + "..." : clean;
}

export function layoutFindings(html: string, size: WidgetSize): GeometryFinding[] {
  return layoutWidgetHtml(html, size).findings;
}
