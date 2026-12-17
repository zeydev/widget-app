// Checks a batch of subagent-generated designs and writes a compact
// results summary in the eval ItemResult shape.
//
//   node scripts/check-batch.ts --designs <dir> --prompts <file> --out <dir>
//     [--attempts <attempts.json>]   { "<prompt-id>": 1|2 } repair counts
//
// Writes <out>/results.json (gitignored raw) and <out>/summary.md with the
// hard-gate metrics: checker-valid finals, fit warnings, per-item detail.
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { sizeIssues } from "../ai/generate.ts";
import { loadPrompts } from "../evals/prompts.ts";
import { fitWarnings, scoreDesign } from "../evals/rubric.ts";
import type { ItemResult } from "../evals/types.ts";

function arg(name: string): string {
  const index = process.argv.indexOf(name);
  const value = index >= 0 ? process.argv[index + 1] : undefined;
  if (value === undefined) throw new Error(`${name} needs a path.`);
  return resolve(value);
}

const designsDir = arg("--designs");
const prompts = loadPrompts(arg("--prompts"));
const outDir = arg("--out");
mkdirSync(outDir, { recursive: true });

let attemptsMap: { [id: string]: number } = {};
const attemptsIndex = process.argv.indexOf("--attempts");
if (attemptsIndex >= 0) {
  attemptsMap = JSON.parse(readFileSync(resolve(process.argv[attemptsIndex + 1] ?? ""), "utf8")) as {
    [id: string]: number;
  };
}

const items: ItemResult[] = prompts.map((prompt) => {
  const path = join(designsDir, `${prompt.id}.json`);
  const startedAt = "2026-12-13T00:00:00.000Z";
  if (!existsSync(path)) {
    const scored = scoreDesign(undefined, prompt.sizes);
    return {
      id: prompt.id,
      prompt: prompt.prompt,
      intent: prompt.intent,
      sizes: prompt.sizes,
      mode: prompt.mode,
      startedAt,
      finishedAt: startedAt,
      okFirstTry: false,
      okAfterRepair: false,
      finalOk: false,
      attempts: 0,
      errors: [{ path: "$", code: "missing-design", message: "No design file was produced." }],
      warnings: [],
      rubric: scored.rubric,
      follows: null,
      designed: null,
      timeToFirstDeltaMs: null,
      totalMs: 0,
      tokens: null,
      error: "missing design file",
    };
  }
  let design: unknown;
  try {
    design = JSON.parse(readFileSync(path, "utf8")) as unknown;
  } catch (error) {
    const scored = scoreDesign(undefined, prompt.sizes);
    return {
      id: prompt.id,
      prompt: prompt.prompt,
      intent: prompt.intent,
      sizes: prompt.sizes,
      mode: prompt.mode,
      startedAt,
      finishedAt: startedAt,
      okFirstTry: false,
      okAfterRepair: false,
      finalOk: false,
      attempts: 0,
      errors: [{ path: "$", code: "not-json", message: error instanceof Error ? error.message : String(error) }],
      warnings: [],
      rubric: scored.rubric,
      follows: null,
      designed: null,
      timeToFirstDeltaMs: null,
      totalMs: 0,
      tokens: null,
      error: "design file is not valid JSON",
    };
  }
  const scored = scoreDesign(design, prompt.sizes);
  const extra = sizeIssues(design, prompt.sizes);
  const errors = [...scored.check.errors, ...extra];
  const ok = errors.length === 0;
  const attempts = attemptsMap[prompt.id] ?? 1;
  return {
    id: prompt.id,
    prompt: prompt.prompt,
    intent: prompt.intent,
    sizes: prompt.sizes,
    mode: prompt.mode,
    startedAt,
    finishedAt: startedAt,
    okFirstTry: ok && attempts === 1,
    okAfterRepair: ok && attempts === 2,
    finalOk: ok,
    attempts,
    errors,
    warnings: scored.check.warnings,
    rubric: scored.rubric,
    follows: null,
    designed: null,
    timeToFirstDeltaMs: null,
    totalMs: 0,
    tokens: null,
    model: "ember-go/muse-ember-1.1-free#max via subagent route",
    variantRequested: "max",
    ...(ok ? {} : { error: errors.map((issue) => `${issue.path}: ${issue.message}`).join("\n") }),
    design,
  };
});

const finalOk = items.filter((item) => item.finalOk).length;
const firstTry = items.filter((item) => item.okFirstTry).length;
const fitWarningTotal = items.reduce((sum, item) => sum + fitWarnings(item.warnings).length, 0);
const warningTotal = items.reduce((sum, item) => sum + item.warnings.length, 0);
const cleanItems = items.filter((item) => item.warnings.length === 0).length;

writeFileSync(
  join(outDir, "results.json"),
  JSON.stringify(
    {
      model: "ember-go/muse-ember-1.1-free#max via subagent route",
      date: "2026-12-13",
      createdAt: "2026-12-13T00:00:00.000Z",
      updatedAt: "2026-12-13T00:00:00.000Z",
      prompts: prompts.length,
      items,
    },
    null,
    2,
  ),
  "utf8",
);

const lines = [
  `# Batch check: ${finalOk}/${items.length} checker-valid finals, ${firstTry} first-try`,
  ``,
  `- Fit warnings (text-overflow + contrast): ${fitWarningTotal}`,
  `- Total warnings: ${warningTotal}; items with zero warnings: ${cleanItems}/${items.length}`,
  ``,
  `| id | finalOk | attempts | warnings | fit warnings | errors |`,
  `|---|---|---|---|---|---|`,
  ...items.map(
    (item) =>
      `| ${item.id} | ${item.finalOk ? "yes" : "NO"} | ${item.attempts} | ${item.warnings.length} | ${fitWarnings(item.warnings).length} | ${item.errors.length} |`,
  ),
  ``,
  ...items
    .filter((item) => item.errors.length > 0 || item.warnings.length > 0)
    .map(
      (item) =>
        `- ${item.id}: ${[
          ...item.errors.map((issue) => `ERROR ${issue.path} [${issue.code}] ${issue.message}`),
          ...item.warnings.map((issue) => `WARN ${issue.path} [${issue.code}] ${issue.message}`),
        ].join("; ")}`,
    ),
  ``,
];
writeFileSync(join(outDir, "summary.md"), lines.join("\n"), "utf8");
console.log(`wrote ${join(outDir, "summary.md")}`);
console.log(`valid finals ${finalOk}/${items.length}, first-try ${firstTry}, fit warnings ${fitWarningTotal}, total warnings ${warningTotal}`);
