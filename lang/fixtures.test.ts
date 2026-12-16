import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { buildCheckResults, buildExpressions } from "../scripts/gen-fixtures.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

test("committed expression fixtures are up to date", () => {
  const committed = JSON.parse(readFileSync(join(here, "fixtures", "expressions.json"), "utf8")) as unknown;
  assert.deepEqual(committed, buildExpressions());
});

test("committed check results fixtures are up to date", () => {
  const committed = JSON.parse(readFileSync(join(here, "fixtures", "check-results.json"), "utf8")) as unknown;
  assert.deepEqual(committed, buildCheckResults());
});

test("Swift expression fixture starts with the lang fixture", () => {
  // The Swift fixture is the lang fixture plus Swift-side cases appended
  // after that prefix (see scripts/sync-swift-fixtures.mjs, which refuses
  // to overwrite a diverged prefix). The shared prefix must match exactly.
  const lang = JSON.parse(readFileSync(join(here, "fixtures", "expressions.json"), "utf8")) as unknown[];
  const swift = JSON.parse(
    readFileSync(join(root, "Packages", "WidgetCore", "Tests", "WidgetCoreTests", "Fixtures", "expressions.json"), "utf8"),
  ) as unknown[];
  assert.ok(swift.length >= lang.length, `only ${swift.length} cases`);
  assert.deepEqual(swift.slice(0, lang.length), lang);
});

test("expression fixtures hold at least 80 cases", () => {
  const committed = JSON.parse(readFileSync(join(here, "fixtures", "expressions.json"), "utf8")) as unknown[];
  assert.ok(committed.length >= 80, `only ${committed.length} cases`);
});
