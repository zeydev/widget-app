// The typefaces a design can name. All of them come with iOS, so a widget
// needs no download. The Swift names are in Design.swift (FontDesign).

export type FontFace = {
  /** CSS stack for previews on a computer: the iOS name first, then a close match. */
  css: string;
  /** Average glyph width in em: regular, and semibold or heavier. */
  width: [number, number];
  /** What an app build from before these typefaces shows instead. */
  basic: "default" | "rounded" | "serif" | "monospaced";
};

const SYSTEM = '-apple-system, "SF Pro Text", "SF Pro Display", system-ui, "Segoe UI", sans-serif';

// Checked against words drawn on an iPhone 12 Pro Max (2026-12-24): all are a little on the wide side.
export const FONTS: Record<string, FontFace> = {
  default: { css: SYSTEM, width: [0.55, 0.6], basic: "default" },
  rounded: { css: `ui-rounded, "SF Pro Rounded", "Nunito", ${SYSTEM}`, width: [0.55, 0.6], basic: "rounded" },
  serif: { css: 'ui-serif, "New York", Georgia, serif', width: [0.62, 0.62], basic: "serif" },
  monospaced: { css: 'ui-monospace, "SF Mono", Consolas, monospace', width: [0.62, 0.62], basic: "monospaced" },
  avenir: { css: `"Avenir Next", "Nunito Sans", "Trebuchet MS", ${SYSTEM}`, width: [0.57, 0.61], basic: "default" },
  futura: { css: `Futura, "Century Gothic", "Jost", ${SYSTEM}`, width: [0.58, 0.63], basic: "default" },
  condensed: { css: '"Avenir Next Condensed", "Arial Narrow", "Roboto Condensed", Impact, sans-serif', width: [0.46, 0.5], basic: "default" },
  didot: { css: 'Didot, "Bodoni 72", "Bodoni MT", "Playfair Display", Georgia, serif', width: [0.56, 0.62], basic: "serif" },
  slab: { css: 'Rockwell, "Roboto Slab", Cambria, serif', width: [0.57, 0.63], basic: "serif" },
  typewriter: { css: '"American Typewriter", "Courier New", serif', width: [0.6, 0.66], basic: "serif" },
  engraved: { css: 'Copperplate, "Copperplate Gothic Light", "Palatino Linotype", serif', width: [0.66, 0.7], basic: "serif" },
  script: { css: '"Snell Roundhand", "Segoe Script", "Brush Script MT", cursive', width: [0.46, 0.5], basic: "serif" },
  marker: { css: '"Marker Felt", "Ink Free", "Comic Sans MS", cursive', width: [0.52, 0.56], basic: "rounded" },
  chalk: { css: '"Chalkboard SE", "Segoe Print", "Comic Sans MS", cursive', width: [0.58, 0.62], basic: "rounded" },
};

export function fontFace(design: unknown): FontFace {
  return typeof design === "string" && Object.hasOwn(FONTS, design) ? FONTS[design] : FONTS["default"];
}

export function fontWidth(font: Record<string, unknown>): number {
  return fontFace(font["design"]).width[["semibold", "bold", "heavy", "black"].includes(String(font["weight"])) ? 1 : 0];
}

/** An app build that does not know the named faces refuses the whole design, so it gets the closest basic one. */
export function basicFonts<T>(value: T): T {
  if (Array.isArray(value)) return value.map(basicFonts) as T;
  if (value === null || typeof value !== "object") return value;
  return Object.fromEntries(Object.entries(value).map(([key, inner]) => {
    if (key !== "font" || inner === null || typeof inner !== "object" || Array.isArray(inner) || typeof inner.design !== "string") return [key, basicFonts(inner)];
    return [key, { ...inner, design: Object.hasOwn(FONTS, inner.design) ? FONTS[inner.design].basic : inner.design }];
  })) as T;
}
