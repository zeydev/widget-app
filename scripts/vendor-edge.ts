// Vendors the generation core and widget language into the edge function
// bundle when the Supabase bundler cannot follow relative imports outside
// supabase/functions/.
//
//   node scripts/vendor-edge.ts
//
// The script copies files and rewrites nothing. The relative layout is kept,
// so the copied modules continue to import each other. After running it,
// change the import in supabase/functions/_shared/generation.ts from
//   ../../../ai/generate.ts
// to
//   ./vendor/ai/generate.ts
// and deploy. Revert that import when the bundler follows the direct path.

import { copyFileSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = fileURLToPath(new URL("../", import.meta.url));
const OUT = join(ROOT, "supabase", "functions", "_shared", "vendor");

// The transitive imports of ai/generate.ts plus the checker. Keep this list
// in sync when the generation core gains a module.
const FILES = [
  "ai/generate.ts",
  "ai/art.ts",
  "ai/prompts.gen.ts",
  "ai/partial-json.ts",
  "lang/checker.ts",
  "lang/art.ts",
  "lang/context.ts",
  "lang/expr.ts",
  "lang/limits.ts",
  "lang/states.ts",
  "lang/symbols.ts",
];

for (const file of FILES) {
  const source = join(ROOT, file);
  const target = join(OUT, file);
  mkdirSync(dirname(target), { recursive: true });
  copyFileSync(source, target);
  console.log(`copied ${file}`);
}

console.log(`done: ${FILES.length} files in ${OUT}`);
