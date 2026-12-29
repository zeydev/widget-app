// Local generation CLI.
//
//   node scripts/generate.ts --size small "a countdown to Kyoto"
//   node scripts/generate.ts --size medium "a quiet weather tile for Lisbon"
//   node scripts/generate.ts --edit out/generated/design.json "make it warmer"
//   node scripts/generate.ts --model opencode/muse-ember-1.1-free --size large "..."
//
// Deltas go to stderr so stdout stays clean for the final path and checker
// result. Out lives in out/generated/ and is git-ignored.

import { mkdir, readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { formatIssues } from "../lang/checker.ts";
import type { CheckResult } from "../lang/checker.ts";
import { generateWidget } from "../ai/generate.ts";
import type { GenerateEvent, Mode, Size } from "../ai/generate.ts";
import { createOpencodeCliProvider, DEFAULT_MODEL } from "../ai/providers/opencode-cli.ts";

type Args = {
  sizes: Size[];
  model: string;
  edit?: string;
  out?: string;
  timeoutMs?: number;
  help: boolean;
  prompt: string;
};

const HOME: Size[] = ["small", "medium", "large"];
const SIZES: Size[] = [...HOME, "rectangular", "circular"];

function parseSizes(value: string): Size[] {
  if (value === "all") return [...HOME];
  const parts = value.split(",").map((part) => part.trim()).filter((part) => part.length > 0);
  const out: Size[] = [];
  for (const part of parts) {
    if (!SIZES.includes(part as Size)) throw new Error(`Unknown size "${part}". Use small, medium, large, rectangular, circular, or all (the three Home Screen sizes).`);
    if (!out.includes(part as Size)) out.push(part as Size);
  }
  if (out.length === 0) throw new Error("--size needs a value.");
  return out;
}

function usage(): string {
  return [
    "Usage:",
    '  node scripts/generate.ts --size small "a countdown to my sister\'s wedding"',
    '  node scripts/generate.ts --size medium "a quiet weather tile for Lisbon"',
    '  node scripts/generate.ts --edit out/generated/design.json "make it warmer"',
    "",
    "Flags:",
    "  --size <small|medium|large|rectangular|circular|all>  Repeatable. Default small for create.",
    "  --model <provider/model>          Default SILL_MODEL or " + DEFAULT_MODEL + ".",
    "  --edit <path>                     Edit an existing design instead of creating one.",
    "  --out <path>                      Write the design to this path instead of out/generated/.",
    "  --timeout <ms>                    Model timeout. Default 180000.",
    "  --help                            Show this text.",
  ].join("\n");
}

function parseArgs(argv: string[]): Args {
  const args: Args = { sizes: [], model: process.env["SILL_MODEL"] ?? DEFAULT_MODEL, help: false, prompt: "" };
  const words: string[] = [];
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      args.help = true;
    } else if (arg === "--size") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--size needs a value.");
      args.sizes.push(...parseSizes(value));
    } else if (arg === "--model") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--model needs a value.");
      args.model = value;
    } else if (arg === "--edit") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--edit needs a path.");
      args.edit = value;
    } else if (arg === "--out") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--out needs a path.");
      args.out = value;
    } else if (arg === "--timeout") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--timeout needs milliseconds.");
      args.timeoutMs = Number(value);
      if (!Number.isFinite(args.timeoutMs) || args.timeoutMs <= 0) throw new Error("--timeout must be a positive number.");
    } else if (arg.startsWith("--")) {
      throw new Error(`Unknown flag "${arg}".`);
    } else {
      words.push(arg);
    }
  }
  args.prompt = words.join(" ").trim();
  const unique: Size[] = [];
  for (const size of args.sizes) if (!unique.includes(size)) unique.push(size);
  args.sizes = unique;
  return args;
}

function timestamp(): string {
  return new Date().toISOString().replace(/[:.]/g, "-");
}

function printCheck(result: CheckResult): void {
  if (result.errors.length === 0) {
    console.log("Checker: no errors.");
  } else {
    console.log("Checker errors:");
    console.log(formatIssues(result));
  }
  if (result.warnings.length > 0) {
    console.log(`Warnings (${result.warnings.length}):`);
    for (const warning of result.warnings.slice(0, 20)) {
      console.log(`- [${warning.code}] at ${warning.path}: ${warning.message}`);
    }
  } else {
    console.log("Warnings: none.");
  }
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
  if (args.prompt.length === 0) {
    console.error("A prompt is required.");
    console.error(usage());
    return 2;
  }

  let current: unknown;
  const mode: Mode = args.edit === undefined ? "create" : "edit";
  if (args.edit !== undefined) {
    const raw = await readFile(args.edit, "utf8");
    current = JSON.parse(raw);
    if (args.sizes.length === 0) {
      const layouts = (current as { layouts?: { [key: string]: unknown } }).layouts ?? {};
      args.sizes = SIZES.filter((size) => layouts[size] !== undefined);
      if (args.sizes.length === 0) throw new Error(`The design at ${args.edit} has no layouts.`);
    }
  } else if (args.sizes.length === 0) {
    args.sizes = ["small"];
  }

  const provider = createOpencodeCliProvider({ model: args.model, timeoutMs: args.timeoutMs });
  const controller = new AbortController();
  const onInterrupt = (): void => controller.abort();
  process.once("SIGINT", onInterrupt);

  const started = Date.now();
  let firstDelta: number | undefined;
  let partials = 0;
  let result: Awaited<ReturnType<typeof generateWidget>> | undefined;

  try {
    result = await generateWidget({
      provider,
      mode,
      prompt: args.prompt,
      sizes: args.sizes,
      current,
      signal: controller.signal,
      onEvent: (event: GenerateEvent) => {
        if (event.type === "delta") {
          if (firstDelta === undefined) firstDelta = Date.now() - started;
          process.stderr.write(event.text);
        } else if (event.type === "partial") {
          partials++;
        } else if (event.type === "checked") {
          process.stderr.write(`\n[checked] ${event.result.ok ? "ok" : `${event.result.errors.length} error(s)`}\n`);
        } else if (event.type === "repair") {
          process.stderr.write(`\n[repair] ${event.errors.length} error(s) sent back to the model\n`);
        } else if (event.type === "error") {
          process.stderr.write(`\n[error] ${event.message}\n`);
        }
      },
    });
  } finally {
    process.removeListener("SIGINT", onInterrupt);
    const usage = provider.lastUsage();
    await provider.dispose();
    const total = Date.now() - started;
    process.stderr.write(
      [
        "",
        "",
        `Model: ${args.model}`,
        `Variant requested: ${provider.lastRunInfo().variantRequested ?? "none"}`,
        `Variant observed: ${provider.lastRunInfo().variantObserved ?? "unreported by server"}`,
        `Attempts: ${result?.attempts ?? 0}`,
        `Time to first delta: ${firstDelta === undefined ? "none" : `${firstDelta} ms`}`,
        `Total time: ${total} ms`,
        `Partial designs: ${partials}`,
        usage === undefined
          ? "Tokens: unavailable"
          : `Tokens: input ${usage.input}, output ${usage.output}, cache read ${usage.cacheRead}`,
        "",
      ].join("\n"),
    );
  }

  if (result === undefined || result.design === undefined) {
    console.log(result?.error ?? "Generation failed.");
    return 1;
  }

  await mkdir("out/generated", { recursive: true });
  const path = args.out ?? join("out/generated", `${timestamp()}.json`);
  await writeFile(path, JSON.stringify(result.design, null, 2) + "\n", "utf8");
  console.log(`Wrote ${path}`);

  if (result.check !== undefined) printCheck(result.check);
  console.log(`Attempts: ${result.attempts}. Result: ${result.ok ? "valid" : "invalid"}.`);
  return result.ok ? 0 : 1;
}

main()
  .then((code) => {
    process.exitCode = code;
  })
  .catch((error) => {
    console.error(error instanceof Error ? error.stack ?? error.message : String(error));
    process.exitCode = 1;
  });
