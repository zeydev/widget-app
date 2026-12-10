// Copies lang/examples/*.json into the WidgetCore test bundle.
// Run from the repo root: node scripts/sync-swift-fixtures.mjs
import { cpSync, mkdirSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const sourceDir = join(root, "lang", "examples");
const targetDir = join(
  root,
  "Packages",
  "WidgetCore",
  "Tests",
  "WidgetCoreTests",
  "Fixtures",
  "examples"
);

mkdirSync(targetDir, { recursive: true });
const files = readdirSync(sourceDir).filter((name) => name.endsWith(".json")).sort();
for (const file of files) {
  cpSync(join(sourceDir, file), join(targetDir, file));
  console.log(`copied ${file}`);
}
