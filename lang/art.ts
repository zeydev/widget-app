// The picture drawn behind a widget: a strict subset of SVG, kept in `art` of a design.
// The rules mirror ArtScene.swift, which draws it in the app and shows no picture for anything outside them.

const SHAPES = ["path", "circle", "ellipse", "rect", "line", "polygon", "polyline"];
const TAGS = new Set(["svg", "defs", "g", "clipPath", "linearGradient", "radialGradient", "stop", ...SHAPES]);
const ATTRS = new Set([
  "xmlns", "viewBox", "id", "d", "points", "x", "y", "x1", "y1", "x2", "y2", "cx", "cy", "r", "rx", "ry", "width", "height",
  "fill", "fill-opacity", "fill-rule", "stroke", "stroke-width", "stroke-opacity", "stroke-linecap", "stroke-linejoin", "opacity",
  "transform", "gradientTransform", "gradientUnits", "clip-path", "clip-rule", "offset", "stop-color", "stop-opacity",
]);
const NUMBER = "[-+]?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?";
const NUMBERS = new RegExp(`^\\s*(?:${NUMBER}[\\s,]*)*$`);
const PATH = new RegExp(`^\\s*[Mm](?:[MmLlHhVvCcSsQqTtAaZz\\s,]|${NUMBER})*$`);
const TRANSFORM = new RegExp(`^\\s*(?:(?:translate|scale|rotate|skewX|skewY|matrix)\\(\\s*(?:${NUMBER}[\\s,]*)+\\)[\\s,]*)*$`);
const NUMERIC = new Set(["x", "y", "x1", "y1", "x2", "y2", "cx", "cy", "r", "rx", "ry", "width", "height", "opacity", "fill-opacity", "stroke-opacity", "stroke-width", "offset", "stop-opacity"]);
const PATH_COUNTS: Record<string, number> = { M: 2, L: 2, T: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, A: 7, Z: 0 };

/** Whether every command of a path has all its numbers. */
function wholePath(d: string): boolean {
  if (!PATH.test(d)) return false;
  for (const [, command, rest] of d.matchAll(/([A-Za-z])([^A-DF-Za-df-z]*)/g)) {
    const need = PATH_COUNTS[command.toUpperCase()];
    // The two flags of an arc may be written against the next number.
    const text = need === 7 ? rest.replace(new RegExp(`((?:${NUMBER}[\\s,]*){3})([01])[\\s,]*([01])[\\s,]*(${NUMBER}[\\s,]*${NUMBER})`, "g"), "$1 $2 $3 $4 ") : rest;
    const count = text.match(new RegExp(NUMBER, "g"))?.length ?? 0;
    if (need === undefined || (need === 0 ? count > 0 : count === 0 || count % need !== 0)) return false;
  }
  return true;
}
const PAINT = new Set(["fill", "stroke", "stop-color", "clip-path"]);
export const MAX_ART_SHAPES = 140;
const MAX_DEPTH = 12;
export const MAX_ART_CHARS = 16_000;

/** What is wrong with the drawing. Nothing in the list means it is safe to put in a page. */
export function checkArt(svg: unknown, w: number, h: number): string[] {
  if (typeof svg !== "string") return ["The art must be SVG text."];
  if (svg.length > MAX_ART_CHARS) return [`The art has ${svg.length} characters. The limit is ${MAX_ART_CHARS}.`];
  const errors = new Set<string>(), ids = new Set<string>(), used = new Set<string>(), open: string[] = [];
  let at = 0, shapes = 0, roots = 0;
  for (const m of svg.matchAll(/<(\/?)([A-Za-z]+)((?:\s+[A-Za-z][\w-]*="[^"<>&]*")*)\s*(\/?)>/g)) {
    if (svg.slice(at, m.index).trim() !== "") errors.add("Only tags are allowed: no text, comments, entities or single quotes.");
    at = m.index + m[0].length;
    const [, closing, tag, attrs, selfClosed] = m;
    if (!TAGS.has(tag)) errors.add(`<${tag}> is not allowed.`);
    if (closing) { if (open.pop() !== tag) errors.add(`</${tag}> closes nothing.`); continue; }
    if (open.length === 0 && (tag !== "svg" || roots++ > 0)) errors.add("There must be one <svg> around everything.");
    if (open.length > 0 && tag === "svg") errors.add("An <svg> cannot sit inside another.");
    if (SHAPES.includes(tag)) shapes++;
    for (const [, name, value] of attrs.matchAll(/([A-Za-z][\w-]*)="([^"]*)"/g)) {
      if (!ATTRS.has(name)) errors.add(`The attribute ${name} is not allowed.`);
      if (name === "id") ids.add(value);
      if (name === "viewBox" && value !== `0 0 ${w} ${h}`) errors.add(`The viewBox must be "0 0 ${w} ${h}".`);
      const ref = /^url\(#([\w-]+)\)$/.exec(value);
      if (ref) used.add(ref[1]);
      if (PAINT.has(name) && !ref && !/^(none|#[0-9A-Fa-f]{6})$/.test(value)) errors.add(`${name}="${value}" must be #RRGGBB, none or url(#id).`);
      if (!PAINT.has(name) && name !== "xmlns" && /url|:/i.test(value)) errors.add(`${name} cannot hold an address.`);
      if (NUMERIC.has(name) && !new RegExp(`^${NUMBER}${/Gradient$|^stop$/.test(tag) || name.endsWith("opacity") ? "%?" : ""}$`).test(value)) errors.add(`${name}="${value.slice(0, 20)}" is not a number.`);
      if (name === "points" && !NUMBERS.test(value)) errors.add("points holds something else than numbers.");
      if (name === "d" && !wholePath(value)) errors.add(`The path "${value.slice(0, 30)}..." is not complete.`);
      if (/ransform$/.test(name) && !TRANSFORM.test(value)) errors.add(`${name}="${value.slice(0, 30)}" is not allowed.`);
    }
    if (tag === "svg" && !/\sviewBox="/.test(attrs)) errors.add("The <svg> needs a viewBox.");
    if (/Gradient$/.test(tag) && (selfClosed || !/^\s*<stop\b/.test(svg.slice(at)))) errors.add("A gradient needs stops.");
    if (/Gradient$|^clipPath$/.test(tag) && !/\sid="/.test(attrs)) errors.add(`<${tag}> needs an id.`);
    if (!selfClosed) open.push(tag);
    if (open.length > MAX_DEPTH) errors.add("The groups are nested too deep.");
  }
  if (svg.slice(at).trim() !== "" || roots === 0) errors.add("The art is not well-formed.");
  if (open.length > 0) errors.add(`<${open.at(-1)}> is not closed.`);
  if (shapes > MAX_ART_SHAPES) errors.add(`The art has ${shapes} shapes. The limit is ${MAX_ART_SHAPES}.`);
  for (const id of used) if (!ids.has(id)) errors.add(`url(#${id}) points at nothing.`);
  return [...errors];
}

/** The drawing, filling the widget, with ids that cannot clash with another widget's. Empty when it breaks a rule. */
export function artHtml(svg: unknown, w: number, h: number, uid: string): string {
  if (checkArt(svg, w, h).length > 0) return "";
  const own = (svg as string).replace(/ id="([^"]+)"/g, ` id="${uid}-$1"`).replace(/url\(#([\w-]+)\)/g, `url(#${uid}-$1)`);
  return `<div style="position:absolute;inset:0;z-index:-1">${own.replace("<svg", `<svg width="${w}" height="${h}"`)}</div>`;
}
