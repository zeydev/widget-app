// The pictures an app posts back for a review. The PC bridge and the hosted
// function both read them here, so neither trusts anything the other would not.

import type { ReviewImage } from "./generate.ts";
import type { PenBox, PenDraw, PenDrawn } from "./pen.ts";

import { isWidgetSize } from "../lang/types.ts";

/** Room for every picture of one request: every size, light, dark and optional tint previews. */
export const MAX_RENDER_BODY_BYTES = 8 * 1024 * 1024;
const MAX_IMAGES = 16;
const MAX_IMAGE_DATA = 2 * 1024 * 1024;

/** The pictures, or null when anything about them is wrong. None at all is an answer: that app could not draw the design. */
export function parseRenderImages(value: unknown): ReviewImage[] | null {
  if (!Array.isArray(value) || value.length > MAX_IMAGES) return null;
  const out: ReviewImage[] = [];
  for (const entry of value as unknown[]) {
    if (entry === null || typeof entry !== "object") return null;
    const { size, dark, mediaType, data, preview } = entry as Record<string, unknown>;
    if (!isWidgetSize(size)) return null;
    if (typeof dark !== "boolean") return null;
    if (mediaType !== "image/png" && mediaType !== "image/jpeg") return null;
    if (typeof data !== "string" || data.length === 0 || data.length > MAX_IMAGE_DATA) return null;
    if (preview !== undefined && preview !== "tinted" && preview !== "accessories") return null;
    out.push({ size, dark, mediaType, data, ...(preview === undefined ? {} : { preview }) });
  }
  return out;
}

const MAX_DRAWS = 6, MAX_FACTS = 40, MAX_FACT = 400, MAX_BOXES = 400, MAX_WORDS = 200, MAX_TAPS = 40, MAX_FIT = 40_000;
const isObj = (value: unknown): value is Record<string, unknown> => value !== null && typeof value === "object" && !Array.isArray(value);
const words = (value: unknown, most: number, longest: number): string[] | null =>
  Array.isArray(value) && value.every((v) => typeof v === "string") ? (value as string[]).slice(0, most).map((v) => v.slice(0, longest)) : null;

function parseDraw(value: unknown): PenDraw | null {
  if (!isObj(value)) return null;
  const facts = words(value["facts"], MAX_FACTS, MAX_FACT), taps = words(value["taps"], MAX_TAPS, 64), raw = value["boxes"], error = value["error"];
  if (!facts || !taps || !Array.isArray(raw) || (error !== undefined && typeof error !== "string")) return null;
  const boxes: PenBox[] = [];
  for (const box of raw.slice(0, MAX_BOXES) as unknown[]) {
    if (!isObj(box) || typeof box["s"] !== "string") return null;
    const { s, z, k, l, r, t, b } = box as Record<string, unknown>;
    if (![z, l, r, t, b].every((n) => typeof n === "number" && Number.isFinite(n)) || (k !== undefined && !(typeof k === "number" && Number.isFinite(k)))) return null;
    boxes.push({ s: (s as string).slice(0, MAX_WORDS), z, l, r, t, b, ...(k === undefined ? {} : { k }) } as PenBox);
  }
  return { ...(error === undefined ? {} : { error: (error as string).slice(0, 600) }), facts, boxes, taps };
}

/** What a phone says after it ran and measured a drawing. Null when anything about it is wrong. */
export function parsePenDrawn(value: unknown): PenDrawn | null {
  if (!isObj(value) || !isObj(value["report"])) return null;
  const images = parseRenderImages(value["images"]), { error, fit, draws: raw } = value["report"];
  if (!images || (error !== undefined && typeof error !== "string") || !Array.isArray(raw) || raw.length > MAX_DRAWS) return null;
  if (fit !== undefined && (!isObj(fit) || JSON.stringify(fit).length > MAX_FIT)) return null;
  const draws = raw.map(parseDraw);
  if (draws.some((draw) => draw === null)) return null;
  return { ...(error === undefined ? {} : { error: error.slice(0, 600) }), ...(fit === undefined ? {} : { fit }), draws: draws as PenDraw[], pictures: images.slice(0, 2).map(({ mediaType, data }) => ({ mediaType, data })) };
}

/** What `render-back` carries: pictures, or pictures with what a drawing measured. Null when it is neither. */
export function parseRenderAnswer(body: unknown): ReviewImage[] | { images: ReviewImage[]; report: Record<string, unknown> } | null {
  if (!isObj(body)) return null;
  if (body["report"] === undefined) return parseRenderImages(body["images"]);
  return parsePenDrawn(body) ? { images: parseRenderImages(body["images"])!, report: body["report"] as Record<string, unknown> } : null;
}

/**
 * Keep the ordinary light/dark budget. Use a simulation only in the slot
 * of a byte-identical second appearance. A different dark palette, text,
 * a different family or a later data sample always gets its own review.
 */
export function reviewAppearances(images: ReviewImage[]): ReviewImage[] {
  if (!images.some(image => image.preview)) return images;
  const regular = images.filter(image => !image.preview);
  const same = (dark: ReviewImage) => regular.some(light =>
    !light.dark && !light.moment && light.size === dark.size &&
    light.mediaType === dark.mediaType && light.data === dark.data);
  const duplicates = regular.filter(image => image.dark && !image.moment && same(image));
  const result = regular.filter(image => !duplicates.includes(image));
  const summary = images.find(image => image.preview === "accessories" && !image.moment);
  const tints = images.filter(image => image.preview === "tinted" && !image.moment);
  for (const [i, dark] of duplicates.entries()) {
    const tint = tints.find(image => image.size === dark.size && !result.includes(image));
    const alternative = i === 1 && summary && !result.includes(summary) ? summary : tint ?? summary;
    if (alternative && !result.includes(alternative)) result.push(alternative);
  }
  return result;
}
