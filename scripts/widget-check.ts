// Checks Sill widget design files with the same validator the app and
// generation pipeline use. Exit codes:
//   0  valid (no blocking or repair findings; advisories are allowed)
//   1  rule failures (at least one block or repair finding)
//   2  usage or parse error
//
// Usage:
//   node scripts/widget-check.ts <design.json> [more.json ...] [--json] [--now <ISO date>]
//   npm run check -- <design.json> [--json]

import { readFileSync } from "node:fs";
import { pathToFileURL } from "node:url";
import { hasActionableFindings } from "../lang/policy.ts";
import type { Finding } from "../lang/policy.ts";
import { validate } from "../lang/validator.ts";

export type CheckReport = {
  file: string;
  ok: boolean;
  findings: Finding[];
};

type ParsedArgs = {
  files: string[];
  json: boolean;
  now?: Date;
  help: boolean;
};

const USAGE = [
  "Usage: node scripts/widget-check.ts <design.json> [more.json ...] [--json] [--now <ISO date>]",
  "",
  "Exit codes: 0 valid (no block/repair findings), 1 rule failures, 2 usage or parse error.",
].join("\n");

function parseArgs(argv: string[]): ParsedArgs {
  const parsed: ParsedArgs = { files: [], json: false, help: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      parsed.help = true;
    } else if (arg === "--json" || arg === "-j") {
      parsed.json = true;
    } else if (arg === "--now") {
      const value = argv[++i];
      if (value === undefined) throw new Error("--now needs an ISO date or date-time.");
      parsed.now = parseNow(value);
    } else if (arg.startsWith("--now=")) {
      parsed.now = parseNow(arg.slice("--now=".length));
    } else if (arg.startsWith("-")) {
      throw new Error(`Unknown option "${arg}".`);
    } else {
      parsed.files.push(arg);
    }
  }
  if (!parsed.help && parsed.files.length === 0) throw new Error("No design file given.");
  return parsed;
}

function parseNow(value: string): Date {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) throw new Error(`--now value "${value}" is not a valid date.`);
  return date;
}

export function checkFile(file: string, now?: Date): CheckReport {
  let raw: string;
  try {
    raw = readFileSync(file, "utf8");
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    throw new Error(`Could not read ${file}: ${detail}`);
  }
  let design: unknown;
  try {
    design = JSON.parse(raw) as unknown;
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error);
    throw new Error(`Could not parse ${file} as JSON: ${detail}`);
  }
  const result = validate(design, now === undefined ? undefined : { now });
  return {
    file,
    ok: !hasActionableFindings(result.findings),
    findings: result.findings,
  };
}

function formatReport(report: CheckReport): string {
  const actionable = report.findings.filter((finding) => finding.action === "block" || finding.action === "repair");
  const advisory = report.findings.filter((finding) => finding.action === "advisory");
  const lines: string[] = [];
  if (report.findings.length === 0) {
    lines.push(`${report.file}: valid`);
    return lines.join("\n");
  }
  const parts: string[] = [];
  if (actionable.length > 0) parts.push(`${actionable.length} to fix`);
  if (advisory.length > 0) parts.push(`${advisory.length} advisory`);
  lines.push(`${report.file}: ${report.ok ? "valid with advisories" : "needs repair"} (${parts.join(", ")})`);
  for (const finding of report.findings) {
    lines.push(`  [${finding.action}] ${finding.code} at ${finding.path}: ${finding.message}`);
    lines.push(`    Fix: ${finding.fix}`);
  }
  return lines.join("\n");
}

export function run(
  argv: string[],
  writeOut: (text: string) => void = (text) => process.stdout.write(text),
  writeErr: (text: string) => void = (text) => process.stderr.write(text),
): number {
  let args: ParsedArgs;
  try {
    args = parseArgs(argv);
  } catch (error) {
    writeErr(`${error instanceof Error ? error.message : String(error)}\n${USAGE}\n`);
    return 2;
  }
  if (args.help) {
    writeOut(`${USAGE}\n`);
    return 0;
  }

  const reports: CheckReport[] = [];
  try {
    for (const file of args.files) reports.push(checkFile(file, args.now));
  } catch (error) {
    writeErr(`${error instanceof Error ? error.message : String(error)}\n`);
    return 2;
  }

  if (args.json) {
    const payload = reports.length === 1 ? reports[0] : reports;
    writeOut(`${JSON.stringify(payload, null, 2)}\n`);
  } else {
    writeOut(`${reports.map(formatReport).join("\n\n")}\n`);
  }
  return reports.some((report) => !report.ok) ? 1 : 0;
}

const invoked = process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invoked) {
  process.exitCode = run(process.argv.slice(2));
}
