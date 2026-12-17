// Dumps the exact generation request (system + messages) for one eval
// prompt, for the subagent generation route used by the reference QA loop.
//
//   node scripts/dump-request.ts --prompts <file> --id <prompt-id> --out <file>
//     [--base <design.json>]   (edit mode: current design to change)
//
// The request is built by ai/generate.ts buildRequest, so a subagent
// generator sees byte-identical input to scripts/eval.ts.
import { readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { buildRequest } from "../ai/generate.ts";
import { loadPrompts } from "../evals/prompts.ts";
import { EVAL_NOW } from "../evals/rubric.ts";

function arg(name: string): string {
  const index = process.argv.indexOf(name);
  const value = index >= 0 ? process.argv[index + 1] : undefined;
  if (value === undefined) throw new Error(`${name} needs a value.`);
  return value;
}

const prompts = loadPrompts(resolve(arg("--prompts")));
const id = arg("--id");
const prompt = prompts.find((candidate) => candidate.id === id);
if (prompt === undefined) throw new Error(`Unknown prompt id "${id}".`);

let current: unknown;
const baseIndex = process.argv.indexOf("--base");
if (baseIndex >= 0) {
  current = JSON.parse(readFileSync(resolve(process.argv[baseIndex + 1] ?? ""), "utf8")) as unknown;
}

const request = buildRequest({
  mode: prompt.mode,
  prompt: prompt.prompt,
  sizes: prompt.sizes,
  ...(current !== undefined ? { current } : {}),
  now: EVAL_NOW,
});

const out = resolve(arg("--out"));
writeFileSync(
  out,
  JSON.stringify(
    {
      id: prompt.id,
      prompt: prompt.prompt,
      intent: prompt.intent,
      sizes: request.sizes,
      mode: prompt.mode,
      system: request.system,
      messages: request.messages,
    },
    null,
    2,
  ),
  "utf8",
);
console.log(`wrote ${out} (${request.system.length} system chars, ${request.messages.length} messages)`);
