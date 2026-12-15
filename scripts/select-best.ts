// Best-of-N selector for parity cycle 7.
// Scores each candidate design with the checker plus a hero-fill proxy,
// then picks one winner per item. Production-feasible: uses only the
// checker and static estimates, no reviewer judgement.
//
// Score (higher wins):
//   -1000 per checker error
//    -25 per appearance-same-both-modes warning (reviewer cap risk)
//    -10 per fit warning (text-overflow, contrast-low, symbol-contrast-low)
//     -3 per other warning
//    +5 * heroFill, heroFill = best estimated hero width / canvas width, capped at 1.2
//
// Usage: node scripts/select-best.ts --out out/parity7-selection.json
// Pool is fixed for the cycle 7 experiment: parity6 samples a-d plus
// parity7 samples e-h (identical prompt builds).

import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { check } from "../lang/checker.ts";
import { CANVAS } from "../lang/render.ts";

const ITEMS = [
  "ref-f1-sunset-countdown",
  "ref-f2-weather-coat",
  "ref-f1-word-poster",
  "ref-f1-battery",
  "ref-f6-harbour",
  "ref-f6-garden",
  "ref-f5-budget-pace",
  "ref-f8-front-door",
];

const POOL: { sample: string; dir: string }[] = [
  { sample: "a", dir: "evals/runs/parity6-raw/designs-a" },
  { sample: "b", dir: "evals/runs/parity6-raw/designs-b" },
  { sample: "c", dir: "evals/runs/parity6-raw/designs-c" },
  { sample: "d", dir: "evals/runs/parity6-raw/designs-d" },
  { sample: "e", dir: "evals/runs/parity7-raw/designs-e" },
  { sample: "f", dir: "evals/runs/parity7-raw/designs-f" },
  { sample: "g", dir: "evals/runs/parity7-raw/designs-g" },
  { sample: "h", dir: "evals/runs/parity7-raw/designs-h" },
];

function isObj(v: unknown): v is { [k: string]: unknown } {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function textOf(node: { [k: string]: unknown }, data: { [k: string]: unknown }): string {
  const raw = node["value"];
  if (typeof raw !== "string") return "";
  let out = raw.replace(/\{\{\s*data\.([A-Za-z0-9_]+)\s*\}\}/g, (_m, key: string) => {
    const v = data[key];
    return v === undefined ? "" : String(v);
  });
  // Ternary bindings like {{ data.charging ? "Charging" : "Not charging" }}:
  // take the first quoted branch as the length estimate.
  const ternary = out.match(/\{\{[^}]*\?\s*"([^"]*)"/);
  if (ternary) {
    const before = out.slice(0, out.indexOf("{{"));
    const after = out.slice(out.indexOf("}}") + 2);
    out = before + ternary[1] + after;
  }
  return out.replace(/\{\{[^}]*\}\}/g, "").trim();
}

function heroFill(design: { [k: string]: unknown }): number {
  const data = isObj(design["data"]) ? design["data"] : {};
  const layouts = isObj(design["layouts"]) ? design["layouts"] : {};
  let best = 0;
  for (const [size, root] of Object.entries(layouts)) {
    const canvas = (CANVAS as unknown as { [k: string]: { w: number } })[size];
    if (!canvas || !isObj(root)) continue;
    const walk = (node: unknown): void => {
      if (!isObj(node)) return;
      if (node["type"] === "text") {
        const font = isObj(node["font"]) ? node["font"] : {};
        const sizePx = typeof font["size"] === "number" ? font["size"] : 0;
        const text = textOf(node as { [k: string]: unknown }, data);
        if (sizePx > 0 && text.length > 0) {
          const est = text.length * sizePx * 0.58;
          best = Math.max(best, est / canvas.w);
        }
      }
      for (const key of ["children", "child", "overlay"]) {
        const v = node[key];
        if (Array.isArray(v)) v.forEach(walk);
        else if (v !== undefined) walk(v);
      }
    };
    walk(root);
  }
  return Math.min(best, 1.2);
}

const FIT_CODES = new Set(["text-overflow", "contrast-low", "symbol-contrast-low"]);

interface Candidate {
  sample: string;
  score: number;
  errors: number;
  fitWarnings: number;
  appearanceWarnings: number;
  otherWarnings: number;
  heroFill: number;
}

function scoreCandidate(design: unknown): Omit<Candidate, "sample"> {
  const result = check(design);
  let fit = 0;
  let appearance = 0;
  let other = 0;
  for (const w of result.warnings) {
    if (w.code === "appearance-same-both-modes") appearance++;
    else if (FIT_CODES.has(w.code)) fit++;
    else other++;
  }
  const fill = isObj(design) ? heroFill(design) : 0;
  const score =
    -1000 * result.errors.length - 25 * appearance - 10 * fit - 3 * other + 5 * fill;
  return {
    score: Math.round(score * 100) / 100,
    errors: result.errors.length,
    fitWarnings: fit,
    appearanceWarnings: appearance,
    otherWarnings: other,
    heroFill: Math.round(fill * 100) / 100,
  };
}

const outPath = (() => {
  const i = process.argv.indexOf("--out");
  return i >= 0 && process.argv[i + 1] ? process.argv[i + 1] : "out/parity7-selection.json";
})();

const selection: { [item: string]: { pick: string; candidates: Candidate[] } } = {};
for (const item of ITEMS) {
  const candidates: Candidate[] = [];
  for (const { sample, dir } of POOL) {
    const path = `${dir}/${item}.json`;
    if (!existsSync(path)) continue;
    const design = JSON.parse(readFileSync(path, "utf8")) as unknown;
    candidates.push({ sample, ...scoreCandidate(design) });
  }
  candidates.sort((x, y) => y.score - x.score);
  selection[item] = { pick: candidates[0]?.sample ?? "", candidates };
}

writeFileSync(outPath, JSON.stringify(selection, null, 2) + "\n", "utf8");
for (const item of ITEMS) {
  const s = selection[item];
  console.log(`${item}: pick=${s.pick} (${s.candidates.length} candidates)`);
  for (const c of s.candidates) {
    console.log(
      `  ${c.sample} score=${c.score} errors=${c.errors} fit=${c.fitWarnings} appearance=${c.appearanceWarnings} other=${c.otherWarnings} heroFill=${c.heroFill}`,
    );
  }
}
console.log(`wrote ${outPath}`);
