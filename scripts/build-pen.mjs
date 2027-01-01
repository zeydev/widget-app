// Joins pen/*.js and the icons into the one file the app, the widget and the
// tests load. `--check` fails when the built file is out of date.
import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs";
import { join, dirname } from "node:path";
import { runInNewContext } from "node:vm";
import { SYMBOLS } from "../lang/symbols.ts";

const root = join(import.meta.dirname, "..");
export const target = join(root, "Packages/WidgetCore/Sources/WidgetCore/Resources/pen.js");
const part = (name) => readFileSync(join(root, "pen", name), "utf8").replaceAll("\r\n", "\n");

export function build() {
  const guard = runInNewContext(part("guard.js") + ";SILL_GUARD");
  // The kit's own loops count too: sizes in them come from the widget's data.
  const counted = (name) => guard.count(part(name), "SILL_TICK", true);
  return [
    "// Built by scripts/build-pen.mjs from pen/. Do not edit.",
    part("host.js"), part("shapes.js"), part("steps.js"), part("icons.js"), part("guard.js"),
    `const SYM=${JSON.stringify(SYMBOLS)};`,
    counted("helpers.js"), counted("kit.js"), counted("native.js"), part("check.js"), part("run.js"),
  ].join("\n") + "\n";
}

if (process.argv[1] && import.meta.filename === process.argv[1]) {
  const text = build();
  if (process.argv.includes("--check")) {
    if (!existsSync(target) || readFileSync(target, "utf8").replaceAll("\r\n", "\n") !== text) { console.error("pen.js is out of date. Run: npm run build-pen"); process.exit(1); }
  } else { mkdirSync(dirname(target), { recursive: true }); writeFileSync(target, text); console.log(`pen.js ${text.length} characters`); }
}
