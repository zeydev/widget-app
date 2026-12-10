// Copies the shared fixtures into the WidgetCore test bundle:
//   lang/examples/*.json         -> Fixtures/examples/
//   lang/fixtures/expressions.json -> Fixtures/expressions.json
// Run from the repo root: node scripts/sync-swift-fixtures.mjs
import { cpSync, mkdirSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const fixturesDir = join(
  root,
  "Packages",
  "WidgetCore",
  "Tests",
  "WidgetCoreTests",
  "Fixtures"
);

function copyExamples() {
  const sourceDir = join(root, "lang", "examples");
  const targetDir = join(fixturesDir, "examples");
  mkdirSync(targetDir, { recursive: true });
  const files = readdirSync(sourceDir).filter((name) => name.endsWith(".json")).sort();
  for (const file of files) {
    cpSync(join(sourceDir, file), join(targetDir, file));
    console.log(`copied examples/${file}`);
  }
}

function copyExpressionCases() {
  mkdirSync(fixturesDir, { recursive: true });
  cpSync(join(root, "lang", "fixtures", "expressions.json"), join(fixturesDir, "expressions.json"));
  console.log("copied expressions.json");
}

copyExamples();
copyExpressionCases();
