// Copies the shared fixtures into the WidgetCore test bundle:
//   lang/examples/*.json         -> Fixtures/examples/
//   lang/fixtures/expressions.json -> Fixtures/expressions.json
// Run from the repo root: node scripts/sync-swift-fixtures.mjs
import { cpSync, existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";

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
  const langPath = join(root, "lang", "fixtures", "expressions.json");
  const targetPath = join(fixturesDir, "expressions.json");
  const langCases = JSON.parse(readFileSync(langPath, "utf8"));
  if (!Array.isArray(langCases)) {
    throw new Error(`sync-swift-fixtures: ${langPath} is not a JSON array`);
  }

  if (!existsSync(targetPath)) {
    writeFileSync(targetPath, `${JSON.stringify(langCases, null, 2)}\n`);
    console.log(`copied expressions.json (${langCases.length} cases)`);
    return;
  }

  const swiftCases = JSON.parse(readFileSync(targetPath, "utf8"));
  if (!Array.isArray(swiftCases)) {
    throw new Error(`sync-swift-fixtures: ${targetPath} is not a JSON array`);
  }

  // The Swift fixture is a superset of the lang fixture: the first
  // langCases.length entries must deep-equal the lang cases, and any
  // Swift-side cases appended after that prefix are preserved. A
  // diverged prefix means the two sides have drifted in a way a blind
  // copy would silently hide, so fail instead of overwriting.
  if (swiftCases.length < langCases.length || !isDeepStrictEqual(swiftCases.slice(0, langCases.length), langCases)) {
    let divergence = -1;
    for (let i = 0; i < langCases.length; i += 1) {
      if (!isDeepStrictEqual(swiftCases[i], langCases[i])) {
        divergence = i;
        break;
      }
    }
    throw new Error(
      `sync-swift-fixtures: Swift fixture prefix diverges from lang/fixtures/expressions.json` +
        (divergence >= 0 ? ` at case ${divergence}` : ` (Swift fixture has ${swiftCases.length} cases, lang has ${langCases.length})`) +
        `; refusing to overwrite ${targetPath}`
    );
  }

  const appendedCases = swiftCases.slice(langCases.length);
  const mergedCases = [...langCases, ...appendedCases];
  writeFileSync(targetPath, `${JSON.stringify(mergedCases, null, 2)}\n`);
  console.log(
    `synced expressions.json (${langCases.length} lang cases` +
      (appendedCases.length ? ` + ${appendedCases.length} Swift-appended cases preserved` : "") +
      `; ${mergedCases.length} total)`
  );
}

copyExamples();
copyExpressionCases();
