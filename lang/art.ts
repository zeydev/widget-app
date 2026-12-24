// Draft: drawn art behind a widget, as a strict subset of SVG.
// ponytail: PC previewer only. The app cannot draw this yet, so the checker and the generator do not know it.

const SHAPES = ["path", "circle", "ellipse", "rect", "line", "polygon", "polyline"];
const TAGS = new Set(["svg", "defs", "g", "clipPath", "linearGradient", "radialGradient", "stop", ...SHAPES]);
const ATTRS = new Set([
  "xmlns", "viewBox", "id", "d", "points", "x", "y", "x1", "y1", "x2", "y2", "cx", "cy", "r", "rx", "ry", "fx", "fy", "width", "height",
  "fill", "fill-opacity", "fill-rule", "stroke", "stroke-width", "stroke-opacity", "stroke-linecap", "stroke-linejoin", "opacity",
  "transform", "gradientTransform", "gradientUnits", "clip-path", "clip-rule", "offset", "stop-color", "stop-opacity",
]);
const PAINT = new Set(["fill", "stroke", "stop-color", "clip-path"]);
export const MAX_ART_SHAPES = 140;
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
    }
    if (tag === "svg" && !/\sviewBox="/.test(attrs)) errors.add("The <svg> needs a viewBox.");
    if (!selfClosed) open.push(tag);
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
