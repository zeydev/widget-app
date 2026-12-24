// Sums up a bench-build run and compares the pictures blind.
//
//   node scripts/bench-compare.ts <out-dir> <baseline-label> <label> [<label> ...]
//
// A model that did not design the widgets sees each pair twice, with the
// order swapped, and does not know which is which. A pair counts as a win only
// when both looks agree. SILL_BENCH_JUDGE picks the judge.

import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { extractJsonObject, type ContentPart } from "../ai/generate.ts";
import { createProxyProvider } from "../ai/providers/proxy.ts";

const [outArg, base, ...others] = process.argv.slice(2);
if (outArg === undefined || base === undefined) throw new Error("Usage: bench-compare.ts <out-dir> <baseline> <label> ...");
const outDir = resolve(outArg);
const builds = readdirSync(outDir).filter((name) => existsSync(join(outDir, name, base, "calls.json")));
const judge = createProxyProvider({ model: process.env["SILL_BENCH_JUDGE"] ?? "gpt-6.2-sol#medium" });

type Run = { prompt: string; ok: boolean; total: number; firstDraft?: number; warnings: string[]; calls: { kind: string; seconds: number }[] };
const read = (build: string, label: string): Run | undefined => {
  const file = join(outDir, build, label, "calls.json");
  return existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) as Run : undefined;
};
const at = (values: number[], share: number): string => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted.length === 0 ? "-" : sorted[Math.min(sorted.length - 1, Math.floor(share * sorted.length))].toFixed(1);
};

for (const label of [base, ...others]) {
  const done = builds.map((b) => read(b, label)).filter((r): r is Run => r !== undefined);
  const good = done.filter((r) => r.ok);
  const kinds = [...new Set(done.flatMap((r) => r.calls.map((c) => c.kind)))];
  console.log(`${label}: ${good.length}/${done.length} ok, total median ${at(good.map((r) => r.total), 0.5)} s, p90 ${at(good.map((r) => r.total), 0.9)} s, first good design ${at(good.flatMap((r) => r.firstDraft ?? []), 0.5)} s, builds with warnings ${good.filter((r) => r.warnings.length > 0).length}`);
  console.log(`   ${kinds.map((k) => { const c = done.flatMap((r) => r.calls.filter((x) => x.kind === k)); return `${k} ${(c.length / done.length).toFixed(1)}x ${at(c.map((x) => x.seconds), 0.5)} s`; }).join(", ")}`);
}

const pictures = (build: string, label: string): ContentPart[] =>
  readdirSync(join(outDir, build, label)).filter((f) => f.endsWith(".png")).sort().map((f) => ({ type: "image", mediaType: "image/png", data: readFileSync(join(outDir, build, label, f)).toString("base64"), alt: f }));

const SYSTEM = `You compare two finished iPhone Home Screen widgets made for the same request. You see each in light and dark. Judge only what a person would see: does it answer the request, is it readable at a glance, is anything cut off, overlapping, empty or wrong, and does it look well designed. "--" for a value that needs phone access or a first refresh is fine.
Small differences in taste are a tie. Return one JSON object: {"winner": "A" | "B" | "tie", "a": <0-10>, "b": <0-10>, "why": "<one sentence>"}.`;

async function look(build: string, first: string, second: string, prompt: string): Promise<{ first: number; second: number; winner: string; why: string } | undefined> {
  let text = "";
  for await (const chunk of judge.stream({ system: SYSTEM, messages: [{ role: "user", content: [{ type: "text", text: `Request: ${prompt}\n\nWidget A:` }, ...pictures(build, first), { type: "text", text: "Widget B:" }, ...pictures(build, second)] }] })) text += chunk;
  const v = extractJsonObject(text) as { winner?: string; a?: number; b?: number; why?: string } | undefined;
  if (typeof v?.a !== "number" || typeof v.b !== "number") return undefined;
  return { first: v.a, second: v.b, winner: v.winner === "A" ? first : v.winner === "B" ? second : "tie", why: v.why ?? "" };
}

for (const label of others) {
  const rows: { build: string; base: number; other: number; winner: string; why: string[] }[] = [];
  await Promise.all(builds.map(async (build) => {
    const [a, b] = [read(build, base), read(build, label)];
    if (!a?.ok || !b?.ok) return;
    const [one, two] = await Promise.all([look(build, base, label, a.prompt), look(build, label, base, a.prompt)]).catch(() => []);
    if (!one || !two) return void console.log(`   ${build}: no verdict`);
    rows.push({ build, base: (one.first + two.second) / 2, other: (one.second + two.first) / 2, winner: one.winner === two.winner ? one.winner : "tie", why: [one.why, two.why] });
  }));
  rows.sort((x, y) => x.build.localeCompare(y.build));
  const mean = (values: number[]): string => (values.reduce((s, v) => s + v, 0) / values.length).toFixed(2);
  console.log(`\n${base} vs ${label}: ${base} wins ${rows.filter((r) => r.winner === base).length}, ${label} wins ${rows.filter((r) => r.winner === label).length}, ties ${rows.filter((r) => r.winner === "tie").length}. Mean score ${mean(rows.map((r) => r.base))} vs ${mean(rows.map((r) => r.other))}`);
  for (const r of rows) console.log(`   ${r.build.padEnd(12)} ${r.winner.padEnd(6)} ${r.base} vs ${r.other}  ${r.why[0]}`);
  writeFileSync(join(outDir, `compare-${base}-${label}.json`), JSON.stringify(rows, null, 2));
}
