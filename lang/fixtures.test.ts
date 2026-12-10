import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { buildCheckResults, buildExpressions } from "../scripts/gen-fixtures.ts";

const here = dirname(fileURLToPath(import.meta.url));

test("committed expression fixtures are up to date", () => {
  const committed = JSON.parse(readFileSync(join(here, "fixtures", "expressions.json"), "utf8")) as unknown;
  assert.deepEqual(committed, buildExpressions());
});

test("committed check results fixtures are up to date", () => {
  const committed = JSON.parse(readFileSync(join(here, "fixtures", "check-results.json"), "utf8")) as unknown;
  assert.deepEqual(committed, buildCheckResults());
});

test("expression fixtures hold at least 80 cases", () => {
  const committed = JSON.parse(readFileSync(join(here, "fixtures", "expressions.json"), "utf8")) as unknown[];
  assert.ok(committed.length >= 80, `only ${committed.length} cases`);
});
