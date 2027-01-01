// Generation eval runner for A3.
//
//   npm run eval
//   npm run eval -- --model opencode/muse-ember-1.1-free
//   npm run eval -- --only small-water,medium-sleep --limit 2
//   npm run eval -- --concurrency 2
//
// Runs each prompt through generateWidget with the opencode CLI provider,
// writes one result per prompt, and resumes by skipping ids already present
// in the run folder. The run folder is evals/runs/<model-slug>-<date>/.

import { existsSync, rmSync } from "node:fs";
import { mkdir, readFile, rename, rm, writeFile } from "node:fs/promises";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { generateWidget } from "../ai/generate.ts";
import type { GenerateEvent, GenerateResult } from "../ai/generate.ts";
import { createOpencodeCliProvider, DEFAULT_MODEL } from "../ai/providers/opencode-cli.ts";
import { loadPrompts, modelSlug, resolveBaseDesign, selectPrompts } from "../evals/prompts.ts";
import { scoreDesign } from "../evals/rubric.ts";
import { percent, seconds, summarize, summaryMarkdown } from "../evals/summary.ts";
import type { EvalPrompt, EvalRun, ItemResult } from "../evals/types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(join(here, ".."));

type Args = {
  model: string;
  only: string[];
  limit?: number;
  concurrency: number;
  timeoutMs: number;
  pauseMs: number;
  promptsPath: string;
  outDir?: string;
  help: boolean;
};

function usage(): string {
  return [
    "Usage: node scripts/eval.ts [options]",
    "",
    "Options:",
    `  --model <provider/model>  Model to call. Default SILL_MODEL or ${DEFAULT_MODEL}.`,
    "  --only <ids>              Comma separated prompt ids. Repeatable.",
    "  --limit <n>               Run at most n selected prompts.",
    "  --concurrency <n>         Parallel calls. Default 1.",
    "  --timeout <ms>            Per call model timeout. Default 240000.",
    "  --pause <ms>              Pause between calls. Default 1200.",
    "  --prompts <path>          Prompt file. Default evals/prompts.json.",
    "  --out <dir>               Run folder. Default evals/runs/<model-slug>-<date>/.",
    "  --help                    Show this text.",
  ].join("\n");
}

function parseArgs(argv: string[]): Args {
  const args: Args = {
    model: process.env["SILL_MODEL"] ?? DEFAULT_MODEL,
    only: [],
    concurrency: 1,
    timeoutMs: 240_000,
    pauseMs: 1_200,
    promptsPath: join(root, "evals", "prompts.json"),
    help: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      args.help = true;
    } else if (arg === "--model") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--model needs a value.");
      args.model = value;
    } else if (arg === "--only") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--only needs comma separated ids.");
      args.only.push(...value.split(",").map((part) => part.trim()).filter((part) => part.length > 0));
    } else if (arg === "--limit") {
      const value = Number(argv[++i]);
      if (!Number.isFinite(value) || value < 0) throw new Error("--limit needs zero or a positive number.");
      args.limit = Math.floor(value);
    } else if (arg === "--concurrency") {
      const value = Number(argv[++i]);
      if (!Number.isFinite(value) || value < 1) throw new Error("--concurrency needs a positive number.");
      args.concurrency = Math.floor(value);
    } else if (arg === "--timeout") {
      const value = Number(argv[++i]);
      if (!Number.isFinite(value) || value <= 0) throw new Error("--timeout needs a positive number.");
      args.timeoutMs = Math.floor(value);
    } else if (arg === "--pause") {
      const value = Number(argv[++i]);
      if (!Number.isFinite(value) || value < 0) throw new Error("--pause needs zero or a positive number.");
      args.pauseMs = Math.floor(value);
    } else if (arg === "--prompts") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--prompts needs a path.");
      args.promptsPath = resolve(value);
    } else if (arg === "--out") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--out needs a path.");
      args.outDir = resolve(value);
    } else if (arg.startsWith("--")) {
      throw new Error(`Unknown flag "${arg}".`);
    } else {
      throw new Error(`Unexpected argument "${arg}".`);
    }
  }
  return args;
}

function sleep(ms: number): Promise<void> {
  if (ms <= 0) return Promise.resolve();
  return new Promise((done) => setTimeout(done, ms));
}

function isoDate(date: Date): string {
  return date.toISOString().slice(0, 10);
}

export function isTransientError(message: string): boolean {
  return /(fetch failed|ECONN|ETIMEDOUT|socket hang up|timeout|timed out|did not finish|rate limit|429|500|502|503|504|temporarily)/i.test(
    message,
  );
}

function emptyResult(prompt: EvalPrompt, startedAt: string, message: string): ItemResult {
  const scored = scoreDesign(undefined, prompt.sizes);
  return {
    id: prompt.id,
    prompt: prompt.prompt,
    intent: prompt.intent,
    sizes: prompt.sizes,
    mode: prompt.mode,
    ...(prompt.base !== undefined ? { base: prompt.base } : {}),
    startedAt,
    finishedAt: new Date().toISOString(),
    okFirstTry: false,
    okAfterRepair: false,
    finalOk: false,
    attempts: 0,
    errors: [],
    warnings: [],
    rubric: scored.rubric,
    follows: null,
    designed: null,
    timeToFirstDeltaMs: null,
    totalMs: Date.now() - Date.parse(startedAt),
    tokens: null,
    error: message,
  };
}

type Outcome = { result?: GenerateResult; error?: string };

async function runItem(input: {
  prompt: EvalPrompt;
  provider: ReturnType<typeof createOpencodeCliProvider>;
  signal: AbortSignal;
  items: ItemResult[];
  runDir: string;
  pauseMs: number;
  stopping: () => boolean;
}): Promise<ItemResult> {
  const startedAt = new Date().toISOString();
  const started = Date.now();

  let current: unknown;
  if (input.prompt.mode === "edit") {
    try {
      current = resolveBaseDesign({
        base: input.prompt.base ?? "",
        sizes: input.prompt.sizes,
        root,
        items: input.items,
      });
    } catch (error) {
      return emptyResult(input.prompt, startedAt, error instanceof Error ? error.message : String(error));
    }
  }

  let firstDelta: number | null = null;
  const onEvent = (event: GenerateEvent): void => {
    if (event.type === "delta" && firstDelta === null) firstDelta = Date.now() - started;
  };

  const call = async (): Promise<Outcome> => {
    try {
      const result = await generateWidget({
        provider: input.provider,
        fineCharts: true,
        mode: input.prompt.mode,
        prompt: input.prompt.prompt,
        sizes: input.prompt.sizes,
        current,
        signal: input.signal,
        onEvent,
      });
      return { result };
    } catch (error) {
      return { error: error instanceof Error ? error.message : String(error) };
    }
  };

  let outcome = await call();
  const transient =
    input.stopping() === false &&
    (outcome.error !== undefined
      ? isTransientError(outcome.error)
      : outcome.result?.design === undefined &&
        outcome.result?.error !== undefined &&
        isTransientError(outcome.result.error));
  if (transient) {
    console.error(`  retrying ${input.prompt.id} once after a transient error`);
    await sleep(Math.max(2_000, input.pauseMs));
    outcome = await call();
  }

  const result = outcome.result;
  const design = result?.design;
  const scored = scoreDesign(design, input.prompt.sizes);
  const check = result?.check ?? scored.check;
  const finalOk = result?.ok === true && design !== undefined;
  const attempts = result?.attempts ?? 0;

  if (design !== undefined) {
    await writeFile(join(input.runDir, "designs", `${input.prompt.id}.json`), `${JSON.stringify(design, null, 2)}\n`, "utf8");
  }

  const usage = input.provider.lastUsage();
  const runInfo = input.provider.lastRunInfo();
  return {
    id: input.prompt.id,
    prompt: input.prompt.prompt,
    intent: input.prompt.intent,
    sizes: input.prompt.sizes,
    mode: input.prompt.mode,
    ...(input.prompt.base !== undefined ? { base: input.prompt.base } : {}),
    startedAt,
    finishedAt: new Date().toISOString(),
    okFirstTry: finalOk && attempts === 1,
    okAfterRepair: finalOk && attempts === 2,
    finalOk,
    attempts,
    errors: check.errors,
    warnings: check.warnings,
    rubric: scored.rubric,
    follows: null,
    designed: null,
    timeToFirstDeltaMs: firstDelta,
    totalMs: Date.now() - started,
    tokens: usage === undefined ? null : { ...usage },
    model: runInfo.model,
    variantRequested: runInfo.variantRequested,
    variantObserved: runInfo.variantObserved,
    providerIDObserved: runInfo.providerIDObserved,
    modelIDObserved: runInfo.modelIDObserved,
    ...(result?.error !== undefined
      ? { error: result.error }
      : outcome.error !== undefined
        ? { error: outcome.error }
        : {}),
    ...(design !== undefined ? { design } : {}),
  };
}

async function readExistingRun(path: string, model: string, date: string): Promise<EvalRun | undefined> {
  if (!existsSync(path)) return undefined;
  const parsed: unknown = JSON.parse(await readFile(path, "utf8"));
  if (parsed === null || typeof parsed !== "object") throw new Error(`${path} is not a run object.`);
  const run = parsed as EvalRun;
  if (!Array.isArray(run.items)) throw new Error(`${path} has no items array.`);
  return {
    model: typeof run.model === "string" ? run.model : model,
    date: typeof run.date === "string" ? run.date : date,
    createdAt: typeof run.createdAt === "string" ? run.createdAt : new Date().toISOString(),
    updatedAt: typeof run.updatedAt === "string" ? run.updatedAt : new Date().toISOString(),
    prompts: typeof run.prompts === "number" ? run.prompts : 0,
    items: run.items,
  };
}

async function saveRun(path: string, run: EvalRun, order: Map<string, number>): Promise<void> {
  const sorted = [...run.items].sort((a, b) => (order.get(a.id) ?? 999) - (order.get(b.id) ?? 999));
  const body: EvalRun = { ...run, updatedAt: new Date().toISOString(), items: sorted };
  const tmp = `${path}.tmp`;
  await writeFile(tmp, `${JSON.stringify(body, null, 2)}\n`, "utf8");
  await rename(tmp, path);
  // Only this compact summary is committed; results.json and designs/ stay
  // local (gitignored) so run outputs do not bloat the repo.
  const summaryPath = join(dirname(path), "summary.md");
  await writeFile(summaryPath, summaryMarkdown(body), "utf8");
}

async function main(): Promise<number> {
  let args: Args;
  try {
    args = parseArgs(process.argv.slice(2));
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    console.error(usage());
    return 2;
  }
  if (args.help) {
    console.log(usage());
    return 0;
  }

  const allPrompts = loadPrompts(args.promptsPath);
  const selected = selectPrompts(allPrompts, args.only, args.limit);
  const order = new Map(allPrompts.map((prompt, index) => [prompt.id, index]));

  const now = new Date();
  const date = isoDate(now);
  const slug = modelSlug(args.model);
  const runDir = args.outDir ?? join(root, "evals", "runs", `${slug}-${date}`);
  const resultsPath = join(runDir, "results.json");
  await mkdir(join(runDir, "designs"), { recursive: true });
  const lockPath = join(runDir, ".lock");
  try {
    await writeFile(lockPath, `${process.pid}\n`, { flag: "wx" });
  } catch {
    console.error(`Another eval process owns ${runDir}. Delete ${lockPath} only if no eval is running there.`);
    return 2;
  }
  const releaseLock = async (): Promise<void> => {
    await rm(lockPath, { force: true }).catch(() => undefined);
  };
  process.once("exit", () => {
    try {
      rmSync(lockPath, { force: true });
    } catch {
      // Best effort. A stale lock is removable by hand once no eval is running.
    }
  });

  const existing = await readExistingRun(resultsPath, args.model, date);
  const items: ItemResult[] = existing === undefined ? [] : [...existing.items];
  const done = new Set(items.map((item) => item.id));
  const queue = selected.filter((prompt) => !done.has(prompt.id));
  const skipped = selected.length - queue.length;

  const run: EvalRun = {
    model: args.model,
    date,
    createdAt: existing?.createdAt ?? now.toISOString(),
    updatedAt: now.toISOString(),
    prompts: allPrompts.length,
    items,
  };

  console.log(`Model: ${args.model}`);
  console.log(`Run folder: ${runDir}`);
  console.log(`Prompts: ${selected.length} selected, ${queue.length} to run, ${skipped} already done.`);

  if (queue.length === 0) {
    const summary = summarize(run.items);
    console.log(`Nothing to do. Valid final: ${summary.final}/${summary.total} (${percent(summary.finalRate)}).`);
    await releaseLock();
    return 0;
  }

  const provider = createOpencodeCliProvider({ model: args.model, timeoutMs: args.timeoutMs });
  let stopping = false;
  const controller = new AbortController();
  const onInterrupt = (): void => {
    stopping = true;
    controller.abort();
  };
  process.once("SIGINT", onInterrupt);

  let writeChain: Promise<void> = Promise.resolve();
  const persist = (): Promise<void> => {
    writeChain = writeChain.then(() => saveRun(resultsPath, run, order));
    return writeChain;
  };

  let next = 0;
  let completed = 0;
  const total = queue.length;
  const started = Date.now();

  const worker = async (): Promise<void> => {
    while (!stopping) {
      const index = next++;
      if (index >= queue.length) return;
      const prompt = queue[index];
      const itemStarted = Date.now();
      const item = await runItem({
        prompt,
        provider,
        signal: controller.signal,
        items,
        runDir,
        pauseMs: args.pauseMs,
        stopping: () => stopping,
      });
      if (stopping) return;
      items.push(item);
      run.items = items;
      await persist();
      completed++;
      const secondsTaken = ((Date.now() - itemStarted) / 1000).toFixed(1);
      const state = item.finalOk
        ? item.okFirstTry
          ? "valid first try"
          : `valid after repair (${item.attempts})`
        : `failed${item.error !== undefined ? `: ${item.error.split("\n")[0]}` : ""}`;
      console.error(`[${completed}/${total}] ${item.id} ${state} ${secondsTaken}s`);
      if (args.pauseMs > 0 && !stopping) await sleep(args.pauseMs);
    }
  };

  try {
    const workers = Array.from({ length: Math.min(args.concurrency, queue.length) }, () => worker());
    await Promise.all(workers);
  } finally {
    process.removeListener("SIGINT", onInterrupt);
    await writeChain.catch(() => undefined);
    await provider.dispose();
    await releaseLock();
  }

  const summary = summarize(run.items);
  const elapsed = ((Date.now() - started) / 1000).toFixed(1);
  console.log("");
  console.log(`Ran ${completed} prompt${completed === 1 ? "" : "s"} in ${elapsed}s.`);
  console.log(`Valid first try: ${summary.firstTry}/${summary.total} (${percent(summary.firstTryRate)})`);
  console.log(`Valid after repair: ${summary.afterRepair}/${summary.total} (${percent(summary.afterRepairRate)})`);
  console.log(`Valid final: ${summary.final}/${summary.total} (${percent(summary.finalRate)})`);
  console.log(`Median total: ${seconds(summary.medianTotalMs)}. P90 total: ${seconds(summary.p90TotalMs)}.`);
  if (stopping) console.log("Interrupted. Run the same command again to resume.");
  console.log(`Results: ${resultsPath}`);
  return 0;
}

const invoked = process.argv[1] !== undefined && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (invoked) {
  main()
    .then((code) => {
      process.exitCode = code;
    })
    .catch((error) => {
      console.error(error instanceof Error ? error.stack ?? error.message : String(error));
      process.exitCode = 1;
    });
}
