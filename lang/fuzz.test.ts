// Seeded fuzz properties for the checker and renderer.
//
// The checker is the gatekeeper every generated design passes through, so
// it must be total: any JSON value in, a verdict out, never a throw. The
// renderer must never throw on a design the checker approved. Mutations
// are deterministic (fixed seed), so a failure reproduces from the seed
// and iteration number printed in the assertion message.

import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { check } from "./checker.ts";
import { buildContext } from "./context.ts";
import { renderHasErrorBox, renderWidget } from "./render.ts";
import { validate } from "./validator.ts";

const here = dirname(fileURLToPath(import.meta.url));
const NOW = new Date("2026-12-10T09:30:00Z");
const SEED = 20261212;

function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

type Path = (string | number)[];

function collectPaths(value: unknown, path: Path, out: Path[]): void {
  out.push(path);
  if (Array.isArray(value)) {
    value.forEach((v, i) => collectPaths(v, [...path, i], out));
  } else if (value !== null && typeof value === "object") {
    for (const k of Object.keys(value)) collectPaths((value as Record<string, unknown>)[k], [...path, k], out);
  }
}

function atPath(root: unknown, path: Path): unknown {
  let cur: unknown = root;
  for (const seg of path) {
    if (Array.isArray(cur)) cur = cur[seg as number];
    else if (cur !== null && typeof cur === "object") cur = (cur as Record<string, unknown>)[seg as string];
    else return undefined;
  }
  return cur;
}

function parentAt(root: unknown, path: Path): { parent: unknown; key: string | number } | null {
  if (path.length === 0) return null;
  const parent = atPath(root, path.slice(0, -1));
  return { parent, key: path[path.length - 1] };
}

const REPLACEMENTS: unknown[] = [
  null, true, false, 0, -1, 3.7, 9999, "", "x", "#GGGGGG", "#123456", "accent",
  "{{ 1 + }}", "{{ item.nope }}", [], {}, [1, 2], { value: "mutated" },
];

function replacement(rnd: () => number): unknown {
  const picked = REPLACEMENTS[Math.floor(rnd() * REPLACEMENTS.length)];
  return picked !== null && typeof picked === "object" ? structuredClone(picked) : picked;
}

function mutate(design: unknown, rnd: () => number): unknown {
  const copy: unknown = JSON.parse(JSON.stringify(design));
  const paths: Path[] = [];
  collectPaths(copy, [], paths);
  const ops = 1 + Math.floor(rnd() * 3);
  for (let i = 0; i < ops; i++) {
    const path = paths[Math.floor(rnd() * paths.length)];
    const slot = parentAt(copy, path);
    if (!slot) continue;
    const { parent, key } = slot;
    const roll = rnd();
    if (Array.isArray(parent)) {
      if (roll < 0.15 && parent.length > 1) parent.splice(key as number, 1);
      else parent[key as number] = replacement(rnd);
    } else if (parent !== null && typeof parent === "object") {
      const rec = parent as Record<string, unknown>;
      if (roll < 0.15) delete rec[key as string];
      else if (roll < 0.25 && typeof rec[key as string] === "string") {
        rec[key as string] = (rec[key as string] as string).slice(0, Math.floor(rnd() * 4));
      } else rec[key as string] = replacement(rnd);
    }
  }
  return copy;
}

function exampleDesigns(): { file: string; design: unknown }[] {
  const dir = join(here, "examples");
  return readdirSync(dir)
    .filter((f) => f.endsWith(".json"))
    .sort()
    .map((file) => ({ file, design: JSON.parse(readFileSync(join(dir, file), "utf8")) as unknown }));
}

test("checker is total and deterministic under seeded mutation", () => {
  const rnd = mulberry32(SEED);
  const bases = exampleDesigns();
  assert.ok(bases.length > 0, "no example designs found");
  for (let iter = 0; iter < 400; iter++) {
    const base = bases[Math.floor(rnd() * bases.length)];
    const mutated = mutate(base.design, rnd);
    let result: ReturnType<typeof check>;
    try {
      result = check(mutated);
    } catch (err) {
      assert.fail(`iter ${iter} seed ${SEED} base ${base.file}: checker threw: ${String(err)}`);
    }
    const again = check(mutated);
    assert.deepEqual(again, result, `iter ${iter} base ${base.file}: checker not deterministic`);
    assert.equal(result.ok, result.errors.length === 0, `iter ${iter} base ${base.file}: ok flag disagrees with errors`);
    for (const issue of [...result.errors, ...result.warnings]) {
      assert.ok(issue.code.length > 0 && issue.path.length > 0 && issue.message.length > 0,
        `iter ${iter} base ${base.file}: malformed issue ${JSON.stringify(issue)}`);
    }
  }
});

test("validator is total and deterministic under seeded mutation", () => {
  const rnd = mulberry32(SEED + 2);
  const bases = exampleDesigns();
  for (let iter = 0; iter < 200; iter++) {
    const base = bases[Math.floor(rnd() * bases.length)];
    const mutated = mutate(base.design, rnd);
    let result: ReturnType<typeof validate>;
    try {
      result = validate(mutated, { now: NOW });
    } catch (err) {
      assert.fail(`iter ${iter} seed ${SEED + 2} base ${base.file}: validator threw: ${String(err)}`);
    }
    const again = validate(mutated, { now: NOW });
    assert.deepEqual(again, result, `iter ${iter} base ${base.file}: validator not deterministic`);
    assert.equal(result.ok, result.errors.length === 0, `iter ${iter} base ${base.file}: ok flag disagrees with errors`);
    assert.equal(result.findings.length, result.errors.length + result.warnings.length, `iter ${iter} base ${base.file}: findings mismatch`);
    for (const finding of result.findings) {
      assert.ok(finding.code.length > 0 && finding.path.length > 0 && finding.message.length > 0 && finding.fix.length > 0,
        `iter ${iter} base ${base.file}: malformed finding ${JSON.stringify(finding)}`);
      assert.ok(finding.action === "block" || finding.action === "repair" || finding.action === "advisory",
        `iter ${iter} base ${base.file}: bad action ${finding.action}`);
    }
  }
});

test("renderer never throws on a checker-valid mutated design", () => {
  const rnd = mulberry32(SEED + 1);
  const bases = exampleDesigns();
  let rendered = 0;
  for (let iter = 0; iter < 400 && rendered < 60; iter++) {
    const base = bases[Math.floor(rnd() * bases.length)];
    const mutated = mutate(base.design, rnd) as { layouts?: Record<string, unknown> };
    const result = check(mutated);
    if (!result.ok) continue;
    const layouts = mutated.layouts ?? {};
    for (const size of ["small", "medium", "large"] as const) {
      if (layouts[size] === undefined) continue;
      for (const dark of [false, true]) {
        try {
          const ctx = buildContext(mutated, { now: NOW });
          const html = renderWidget(mutated, size, { ctx, dark });
          assert.ok(typeof html === "string" && html.length > 0);
          assert.equal(renderHasErrorBox(html), false, `iter ${iter} seed ${SEED + 1} base ${base.file} size ${size} dark ${dark}: valid design drew an error box`);
        } catch (err) {
          assert.fail(`iter ${iter} seed ${SEED + 1} base ${base.file} size ${size} dark ${dark}: renderer threw: ${String(err)}`);
        }
      }
    }
    rendered++;
  }
  assert.ok(rendered >= 10, `only ${rendered} checker-valid mutants rendered; fuzz corpus too weak`);
});
