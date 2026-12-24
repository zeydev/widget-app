// Real brand logos. The designer writes {"type": "logo", "name": "nasa"} and
// this swaps in the exact shapes from Simple Icons (CC0), so a logo is never
// drawn from memory. The phone only ever sees ordinary path nodes.

import { MAX_PATH_COMMANDS } from "../lang/limits.ts";

type Node = Record<string, unknown>;
type Command = Record<string, number[] | true>;
export type Logo = { aspect: number; paths: Command[][] };

const isNode = (value: unknown): value is Node => typeof value === "object" && value !== null && !Array.isArray(value);
const round = (n: number): number => Math.round(n * 10_000) / 10_000;

/** An SVG arc as cubic curves, after the SVG implementation notes (F.6). */
function arc(x1: number, y1: number, rx: number, ry: number, turn: number, large: number, sweep: number, x2: number, y2: number): number[][] {
  if (rx === 0 || ry === 0) return [[x1, y1, x2, y2, x2, y2]];
  const phi = turn * Math.PI / 180, cos = Math.cos(phi), sin = Math.sin(phi);
  const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
  const px = cos * dx + sin * dy, py = cos * dy - sin * dx;
  rx = Math.abs(rx); ry = Math.abs(ry);
  const over = (px / rx) ** 2 + (py / ry) ** 2;
  if (over > 1) { rx *= Math.sqrt(over); ry *= Math.sqrt(over); }
  const spread = (rx * py) ** 2 + (ry * px) ** 2;
  const k = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, ((rx * ry) ** 2 - spread) / spread));
  const cx = k * rx * py / ry, cy = -k * ry * px / rx;
  const from = Math.atan2((py - cy) / ry, (px - cx) / rx);
  let by = Math.atan2((-py - cy) / ry, (-px - cx) / rx) - from;
  if (sweep && by < 0) by += 2 * Math.PI;
  if (!sweep && by > 0) by -= 2 * Math.PI;
  const parts = Math.max(1, Math.ceil(Math.abs(by) / (Math.PI / 2) - 1e-6)), step = by / parts;
  const handle = 4 / 3 * Math.tan(step / 4);
  const at = (x: number, y: number) => [cos * rx * x - sin * ry * y + cos * cx - sin * cy + (x1 + x2) / 2, sin * rx * x + cos * ry * y + sin * cx + cos * cy + (y1 + y2) / 2];
  return Array.from({ length: parts }, (_, i) => {
    const a = from + i * step, b = a + step;
    return [
      ...at(Math.cos(a) - handle * Math.sin(a), Math.sin(a) + handle * Math.cos(a)),
      ...at(Math.cos(b) + handle * Math.sin(b), Math.sin(b) - handle * Math.cos(b)),
      ...at(Math.cos(b), Math.sin(b)),
    ];
  });
}

const TAKES: Record<string, number> = { m: 2, l: 2, h: 1, v: 1, c: 6, s: 4, q: 4, t: 2, a: 7, z: 0 };

/** Every closed outline of an SVG path, in absolute numbers. */
export function outlines(d: string): Command[][] {
  const out: Command[][] = [];
  let x = 0, y = 0, sx = 0, sy = 0, bend: [number, number] | undefined, last = "";
  for (const [, letter, rest] of d.matchAll(/([a-zA-Z])([^a-zA-Z]*)/g)) {
    let kind = letter.toLowerCase();
    if (!(kind in TAKES)) throw new Error(`Unknown path command ${letter}`);
    const relative = kind === letter;
    // The two flags of an arc are single digits that may touch the next number.
    const numbers: number[] = [];
    const source = rest.trim();
    const pattern = /[\s,]*([-+]?(?:\d+\.?\d*|\.\d+)(?:e[-+]?\d+)?)/iy, flag = /[\s,]*([01])/y;
    for (let at = 0; at < source.length;) {
      const reader = kind === "a" && [3, 4].includes(numbers.length % 7) ? flag : pattern;
      reader.lastIndex = at;
      const found = reader.exec(source);
      if (!found) break;
      numbers.push(Number(found[1]));
      at = reader.lastIndex;
    }
    for (let i = 0; i === 0 || i < numbers.length; i += TAKES[kind] || 1) {
      const n = numbers.slice(i, i + TAKES[kind]);
      if (n.length < TAKES[kind]) break;
      const ox = relative ? x : 0, oy = relative ? y : 0;
      const now = out[out.length - 1];
      let next: [number, number] | undefined;
      if (kind === "m") {
        [x, y] = [n[0] + ox, n[1] + oy]; [sx, sy] = [x, y];
        out.push([{ move: [x, y] }]);
      } else if (kind === "z") {
        now.push({ close: true }); [x, y] = [sx, sy];
      } else {
        // After a close the next shape starts where the last one did.
        const path = now[now.length - 1]["close"] ? (out.push([{ move: [x, y] }]), out[out.length - 1]) : now;
        if (kind === "l") { x = n[0] + ox; y = n[1] + oy; path.push({ line: [x, y] }); }
        else if (kind === "h") { x = n[0] + ox; path.push({ line: [x, y] }); }
        else if (kind === "v") { y = n[0] + oy; path.push({ line: [x, y] }); }
        else if (kind === "a") {
          const ex = n[5] + ox, ey = n[6] + oy;
          for (const curve of arc(x, y, n[0], n[1], n[2], n[3], n[4], ex, ey)) path.push({ curve });
          [x, y] = [ex, ey];
        } else {
          const p = n.map((value, index) => value + (index % 2 === 0 ? ox : oy));
          const mirror = (family: string): [number, number] => bend && family.includes(last) ? [2 * x - bend[0], 2 * y - bend[1]] : [x, y];
          const all = kind === "s" ? [...mirror("cs"), ...p] : kind === "t" ? [...mirror("qt"), ...p] : p;
          path.push(all.length === 6 ? { curve: all } : { quad: all });
          next = [all[all.length - 4], all[all.length - 3]];
          [x, y] = [all[all.length - 2], all[all.length - 1]];
        }
      }
      bend = next; last = kind;
      if (kind === "m") kind = "l";
      if (kind === "z") break;
    }
  }
  return out;
}

const points = (path: Command[]): [number, number][] => path.flatMap((command) => Object.values(command).flatMap((v) => v === true ? [] : v.flatMap((n, i): [number, number][] => i % 2 === 0 ? [[n, v[i + 1]]] : [])));
function box(paths: Command[][]): [number, number, number, number] {
  const all = paths.flatMap(points), xs = all.map((p) => p[0]), ys = all.map((p) => p[1]);
  return [Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)];
}

/** The logo in unit coordinates, cut to its edges. Undefined when it has more detail than a widget can hold. */
export function logoFrom(svg: string): Logo | undefined {
  const d = [...svg.matchAll(/<path\b[^>]*\sd="([^"]+)"/g)].map((match) => match[1]);
  if (d.length === 0) return undefined;
  const shapes = d.flatMap(outlines);
  // A hole only shows when it is in one path with the shape around it.
  const groups: Command[][][] = [];
  for (const shape of shapes.map((s) => ({ s, b: box([s]) })).sort((a, b) => (b.b[2] - b.b[0]) * (b.b[3] - b.b[1]) - (a.b[2] - a.b[0]) * (a.b[3] - a.b[1]))) {
    const around = groups.find((g) => { const b = box([g[0]]); return b[0] <= shape.b[0] && b[1] <= shape.b[1] && b[2] >= shape.b[2] && b[3] >= shape.b[3]; });
    if (around) around.push(shape.s); else groups.push([shape.s]);
  }
  const paths = groups.map((g) => g.flat());
  if (paths.length > 12 || paths.some((p) => p.length > MAX_PATH_COMMANDS)) return undefined;
  const [left, top, right, bottom] = box(paths), w = right - left, h = bottom - top;
  if (!(w > 0 && h > 0)) return undefined;
  const unit = (v: number[]) => v.map((n, i) => round(i % 2 === 0 ? (n - left) / w : (n - top) / h));
  return { aspect: w / h, paths: paths.map((p) => p.map((c) => Object.fromEntries(Object.entries(c).map(([key, v]) => [key, v === true ? true : unit(v)])))) };
}

/** Simple Icons names: lower case, no spaces, with a few signs spelled out. */
export const logoSlug = (name: string): string => name.toLowerCase().replace(/\+/g, "plus").replace(/\./g, "dot").replace(/&/g, "and").normalize("NFD").replace(/[^a-z0-9]/g, "").slice(0, 40);

const known = new Map<string, Promise<Logo | undefined>>();
/** Which logo a drawn node came from, so an edit sends its name and not its shapes. Only a saving: a restart forgets it. */
const drawn = new Map<string, string>();

export function realLogo(name: string, fetchImpl: typeof fetch = fetch): Promise<Logo | undefined> {
  const slug = logoSlug(name);
  if (slug === "") return Promise.resolve(undefined);
  const load = async (): Promise<Logo | undefined> => {
    const answer = await fetchImpl(`https://cdn.jsdelivr.net/npm/simple-icons@16/icons/${slug}.svg`, { signal: AbortSignal.timeout(8_000) });
    return answer.ok ? logoFrom((await answer.text()).slice(0, 60_000)) : undefined;
  };
  let logo = known.get(slug);
  if (logo === undefined) {
    logo = load().catch(() => { known.delete(slug); return undefined; });
    known.set(slug, logo);
  }
  return logo;
}

const inside = (value: unknown, change: (node: Node) => unknown): unknown =>
  Array.isArray(value) ? value.map((item) => inside(item, change)) : isNode(value) ? change(value) : value;

/** Swaps every logo node for its real shapes. One without a real logo stays, and the checker says so. */
export async function drawLogos(design: unknown, find: (name: string) => Promise<Logo | undefined> = realLogo): Promise<unknown> {
  if (!isNode(design) || !JSON.stringify(design).includes('"logo"')) return design;
  const names = new Set<string>();
  const collect = (node: Node): unknown => { if (node["type"] === "logo" && typeof node["name"] === "string") names.add(node["name"]); return Object.values(node).map((v) => inside(v, collect)); };
  inside(design["layouts"], collect);
  const logos = new Map(await Promise.all([...names].map(async (name) => [name, await find(name)] as const)));
  const draw = (node: Node): unknown => {
    const logo = node["type"] === "logo" ? logos.get(String(node["name"])) : undefined;
    if (logo === undefined) return Object.fromEntries(Object.entries(node).map(([key, v]) => [key, inside(v, draw)]));
    const { type: _type, name, color, frame, ...rest } = node;
    const asked = isNode(frame) ? frame : {};
    const size = (key: string) => typeof asked[key] === "number" ? asked[key] as number : undefined;
    const wide = size("width") ?? (size("height") === undefined ? 60 : Infinity), high = size("height") ?? Infinity;
    const width = round(Math.min(wide, high * logo.aspect)), height = round(width / logo.aspect);
    const children = logo.paths.map((commands) => ({ type: "path", commands, fill: typeof color === "string" ? color : "ink", frame: { width, height } }));
    drawn.set(JSON.stringify(children[0].commands), String(name));
    return { ...rest, type: "zstack", children, frame: { width, height } };
  };
  return { ...design, layouts: inside(design["layouts"], draw) };
}

/** While a design streams in, a logo keeps its place and shows nothing: the phone does not know the node. */
export function blankLogos(design: unknown): unknown {
  const blank = (node: Node): unknown => node["type"] === "logo"
    ? { type: "shape", shape: "rect", fill: "#00000000", ...(isNode(node["frame"]) ? { frame: node["frame"] } : {}) }
    : Object.fromEntries(Object.entries(node).map(([key, v]) => [key, inside(v, blank)]));
  return inside(design, blank);
}

/** The design as the model reads it: a drawn logo is its name again. */
export function foldLogos(design: unknown): unknown {
  if (!isNode(design) || drawn.size === 0) return design;
  const fold = (node: Node): unknown => {
    const first = node["type"] === "zstack" && Array.isArray(node["children"]) ? node["children"][0] : undefined;
    const name = isNode(first) && first["type"] === "path" ? drawn.get(JSON.stringify(first["commands"])) : undefined;
    if (name === undefined) return Object.fromEntries(Object.entries(node).map(([key, v]) => [key, inside(v, fold)]));
    const { type: _type, children: _children, ...rest } = node;
    return { type: "logo", name, color: (first as Node)["fill"], ...rest };
  };
  return { ...design, layouts: inside(design["layouts"], fold) };
}
