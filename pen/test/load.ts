// The pen in Node, the way the phone loads it: a bare context with a size and a
// ruler. The ruler adds up letter widths from the stand-in fonts.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { createContext, runInContext, Script } from "node:vm";
import { build } from "../../scripts/build-pen.mjs";

const table = JSON.parse(readFileSync(join(import.meta.dirname!, "widths.json"), "utf8")) as { chars: string; faces: Record<string, Record<string, number[]>> };
const at = new Map([...table.chars].map((c, i) => [c, i]));
export function measure(face: string, size: number, weight: number, text: string): number {
  const row = table.faces[face]![String(Math.min(800, Math.max(400, Math.round(weight / 100) * 100)))]!;
  return [...text].reduce((sum, c) => sum + (row[at.get(c) ?? -1] ?? 60), 0) * size / 100;
}

const bundle = new Script(build(), { filename: "pen.js" });
export type Pen = { fit: unknown; draw(data: unknown, options?: object): any; check(drawn: object, lists?: boolean): any; raw: any; error?: string };
export function open(code: string, w: number, h: number, samples: unknown[] = [], cancelled?: () => boolean): Pen {
  const context = createContext({ HH: h, CW: w, SILL_MEASURE: measure, SILL_CANCELLED: cancelled });
  bundle.runInContext(context);
  const raw = runInContext("SILL", context);
  const ready = JSON.parse(raw.prepare(code));
  if (ready.error) return { fit: null, draw: () => ready, check: () => ready, raw, error: ready.error };
  runInContext(ready.code, context);
  const fitted = JSON.parse(raw.fit(JSON.stringify(samples)));
  return {
    fit: fitted.fit, raw, error: fitted.error,
    draw: (data, options = {}) => JSON.parse(raw.draw(JSON.stringify(data), JSON.stringify({ fit: fitted.fit, ...options }))),
    check: (drawn, lists = false) => JSON.parse(raw.check(JSON.stringify(drawn), lists)),
  };
}
