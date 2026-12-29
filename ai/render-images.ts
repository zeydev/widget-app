// The pictures an app posts back for a review. The PC bridge and the hosted
// function both read them here, so neither trusts anything the other would not.

import type { ReviewImage } from "./generate.ts";
import { LAYOUT_SIZES, type WidgetSize } from "../lang/types.ts";

/** Room for every picture of one request: five sizes, light and dark. */
export const MAX_RENDER_BODY_BYTES = 8 * 1024 * 1024;
const MAX_IMAGES = 12;
const MAX_IMAGE_DATA = 2 * 1024 * 1024;

/** The pictures, or null when anything about them is wrong. None at all is an answer: that app could not draw the design. */
export function parseRenderImages(value: unknown): ReviewImage[] | null {
  if (!Array.isArray(value) || value.length > MAX_IMAGES) return null;
  const out: ReviewImage[] = [];
  for (const entry of value as unknown[]) {
    if (entry === null || typeof entry !== "object") return null;
    const { size, dark, mediaType, data } = entry as Record<string, unknown>;
    if (!(LAYOUT_SIZES as readonly unknown[]).includes(size)) return null;
    if (typeof dark !== "boolean") return null;
    if (mediaType !== "image/png" && mediaType !== "image/jpeg") return null;
    if (typeof data !== "string" || data.length === 0 || data.length > MAX_IMAGE_DATA) return null;
    out.push({ size: size as WidgetSize, dark, mediaType, data });
  }
  return out;
}
