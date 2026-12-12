// Runs edit-chain prompt files in order through the eval runner.
//
//   node scripts/edit-chain.ts <step1.json> [step2.json ...]
//
// Each step edits designs produced by earlier steps (base ids reference
// saved design files), so steps must not run concurrently. This script
// runs them one at a time and stops at the first failed step. Render and
// blind-score the outputs afterwards like any other eval batch.

import { execFileSync } from "node:child_process";

const files = process.argv.slice(2);
if (files.length === 0) {
  console.error("Usage: node scripts/edit-chain.ts <step1.json> [step2.json ...]");
  process.exit(2);
}

for (const file of files) {
  console.log(`\n=== edit chain step: ${file} ===`);
  execFileSync(
    process.execPath,
    ["scripts/eval.ts", "--prompts", file, "--concurrency", "2", "--timeout", "300000", "--pause", "500"],
    { stdio: "inherit" },
  );
}
console.log("\nedit chain complete");
