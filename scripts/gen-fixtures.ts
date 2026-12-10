// Regenerates the Swift parity fixtures:
//   lang/fixtures/expressions.json
//   lang/fixtures/check-results.json
// Run with: node scripts/gen-fixtures.ts
// lang/fixtures.test.ts fails if the committed files are out of date.

import assert from "node:assert/strict";
import { readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { check } from "../lang/checker.ts";
import { BASE_NOW, EXPR_CASES, baseCtx } from "../lang/expr-cases.ts";
import { evaluate } from "../lang/expr.ts";
import type { Ctx } from "../lang/expr.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

export function buildExpressions(): unknown[] {
  const base = baseCtx();
  return EXPR_CASES.map((c) => {
    const ctx = { ...base, ...(c.ctx ?? {}) } as Ctx;
    const actual = evaluate(c.expr, ctx);
    assert.deepEqual(actual, c.expected, `case ${c.expr} expected ${JSON.stringify(c.expected)} got ${JSON.stringify(actual)}`);
    return {
      expr: c.expr,
      ctx: JSON.parse(JSON.stringify(ctx)) as unknown,
      expected: c.expected,
    };
  });
}

export function buildCheckResults(): unknown[] {
  const entries: { file: string; designPath: string }[] = [];
  const exampleDir = join(root, "lang", "examples");
  for (const name of readdirSync(exampleDir).filter((n) => n.endsWith(".json")).sort()) {
    entries.push({ file: `examples/${name}`, designPath: join(exampleDir, name) });
  }
  const invalidDir = join(root, "lang", "fixtures", "invalid");
  for (const name of readdirSync(invalidDir).filter((n) => n.endsWith(".json")).sort()) {
    entries.push({ file: `fixtures/invalid/${name}`, designPath: join(invalidDir, name) });
  }
  return entries.map(({ file, designPath }) => {
    const design = JSON.parse(readFileSync(designPath, "utf8")) as unknown;
    const result = check(design, { now: new Date(BASE_NOW.getTime()) });
    return {
      file,
      errors: result.errors.map((e) => ({ code: e.code, path: e.path })),
      warnings: result.warnings.map((w) => ({ code: w.code, path: w.path })),
    };
  });
}

function main(): void {
  const expressionsPath = join(root, "lang", "fixtures", "expressions.json");
  const checkResultsPath = join(root, "lang", "fixtures", "check-results.json");
  writeFileSync(expressionsPath, JSON.stringify(buildExpressions(), null, 2) + "\n", "utf8");
  writeFileSync(checkResultsPath, JSON.stringify(buildCheckResults(), null, 2) + "\n", "utf8");
  console.log("wrote lang/fixtures/expressions.json and lang/fixtures/check-results.json");
}

const invoked = process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invoked) main();
