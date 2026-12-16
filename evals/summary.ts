// Numbers for the eval report. Kept separate from the HTML so the tests can
// check the math without a browser.

import type { EvalRun, ItemResult } from "./types.ts";

export type CodeCount = { code: string; count: number };

export type SizeSummary = {
  size: string;
  total: number;
  final: number;
  finalRate: number;
};

export type EvalSummary = {
  total: number;
  firstTry: number;
  firstTryRate: number;
  afterRepair: number;
  afterRepairRate: number;
  final: number;
  finalRate: number;
  medianTotalMs: number | null;
  p90TotalMs: number | null;
  medianFirstDeltaMs: number | null;
  p90FirstDeltaMs: number | null;
  failureCodes: CodeCount[];
  warningCodes: CodeCount[];
  failures: { id: string; codes: string[] }[];
  bySize: SizeSummary[];
  tokens: { input: number; output: number; cacheRead: number };
};

export function percentile(values: number[], p: number): number | null {
  if (values.length === 0) return null;
  const sorted = [...values].sort((a, b) => a - b);
  const index = Math.min(sorted.length - 1, Math.max(0, Math.ceil(p * sorted.length) - 1));
  return sorted[index];
}

function countCodes(codes: string[]): CodeCount[] {
  const counts = new Map<string, number>();
  for (const code of codes) counts.set(code, (counts.get(code) ?? 0) + 1);
  return [...counts.entries()]
    .map(([code, count]) => ({ code, count }))
    .sort((a, b) => b.count - a.count || a.code.localeCompare(b.code));
}

export function summarize(items: ItemResult[]): EvalSummary {
  const total = items.length;
  const firstTry = items.filter((item) => item.okFirstTry).length;
  const afterRepair = items.filter((item) => item.okAfterRepair).length;
  const final = items.filter((item) => item.finalOk).length;

  const failureCodes: string[] = [];
  const failures: { id: string; codes: string[] }[] = [];
  for (const item of items) {
    if (item.finalOk) continue;
    const codes = item.errors.map((issue) => issue.code);
    if (codes.length === 0) codes.push(item.error !== undefined ? "provider-error" : "no-design");
    failureCodes.push(...codes);
    failures.push({ id: item.id, codes: [...new Set(codes)] });
  }

  const warningCodes = countCodes(items.flatMap((item) => item.warnings.map((issue) => issue.code)));
  const totalTimes = items.map((item) => item.totalMs).filter((ms) => ms > 0);
  const deltaTimes = items
    .map((item) => item.timeToFirstDeltaMs)
    .filter((ms): ms is number => ms !== null && ms >= 0);

  const sizes = [...new Set(items.flatMap((item) => item.sizes))];
  const bySize: SizeSummary[] = sizes.map((size) => {
    const group = items.filter((item) => item.sizes.includes(size as ItemResult["sizes"][number]));
    const passed = group.filter((item) => item.finalOk).length;
    return {
      size,
      total: group.length,
      final: passed,
      finalRate: group.length === 0 ? 0 : passed / group.length,
    };
  });

  const tokens = items.reduce(
    (sum, item) => {
      if (item.tokens === null) return sum;
      sum.input += item.tokens.input;
      sum.output += item.tokens.output;
      sum.cacheRead += item.tokens.cacheRead;
      return sum;
    },
    { input: 0, output: 0, cacheRead: 0 },
  );

  return {
    total,
    firstTry,
    firstTryRate: total === 0 ? 0 : firstTry / total,
    afterRepair,
    afterRepairRate: total === 0 ? 0 : afterRepair / total,
    final,
    finalRate: total === 0 ? 0 : final / total,
    medianTotalMs: percentile(totalTimes, 0.5),
    p90TotalMs: percentile(totalTimes, 0.9),
    medianFirstDeltaMs: percentile(deltaTimes, 0.5),
    p90FirstDeltaMs: percentile(deltaTimes, 0.9),
    failureCodes: countCodes(failureCodes),
    warningCodes,
    failures,
    bySize,
    tokens,
  };
}

export function percent(rate: number): string {
  return `${(rate * 100).toFixed(1)}%`;
}

export function seconds(ms: number | null): string {
  if (ms === null) return "n/a";
  return `${(ms / 1000).toFixed(1)}s`;
}

export function summaryMarkdown(run: EvalRun): string {
  const summary = summarize(run.items);
  const lines: string[] = [
    `# Generation eval: ${run.model}`,
    "",
    `Run date: ${run.date}. Prompts: ${summary.total}.`,
    "",
    "## Pass rates",
    "",
    `- Valid on the first try: ${summary.firstTry}/${summary.total} (${percent(summary.firstTryRate)})`,
    `- Valid after one repair: ${summary.afterRepair}/${summary.total} (${percent(summary.afterRepairRate)})`,
    `- Valid final: ${summary.final}/${summary.total} (${percent(summary.finalRate)})`,
    "",
    "## Automatic rubric",
    "",
    `- Renders: ${run.items.filter((item) => item.rubric.renders).length}/${summary.total} (${percent(summary.total === 0 ? 0 : run.items.filter((item) => item.rubric.renders).length / summary.total)})`,
    `- Fits: ${run.items.filter((item) => item.rubric.fits).length}/${summary.total} (${percent(summary.total === 0 ? 0 : run.items.filter((item) => item.rubric.fits).length / summary.total)})`,
    "",
    "## Time",
    "",
    `- Median total: ${seconds(summary.medianTotalMs)}`,
    `- P90 total: ${seconds(summary.p90TotalMs)}`,
    `- Median time to first delta: ${seconds(summary.medianFirstDeltaMs)}`,
    `- P90 time to first delta: ${seconds(summary.p90FirstDeltaMs)}`,
    "",
    "## Tokens",
    "",
    `- Input: ${summary.tokens.input}`,
    `- Output: ${summary.tokens.output}`,
    `- Cache read: ${summary.tokens.cacheRead}`,
    "",
    "## Pass rate by size",
    "",
    "| Size | Final | Total | Rate |",
    "|---|---|---|---|",
  ];
  for (const row of summary.bySize) {
    lines.push(`| ${row.size} | ${row.final} | ${row.total} | ${percent(row.finalRate)} |`);
  }
  lines.push("", "## Failures by checker error code", "");
  if (summary.failureCodes.length === 0) {
    lines.push("None.");
  } else {
    lines.push("| Code | Count |", "|---|---|");
    for (const row of summary.failureCodes) lines.push(`| ${row.code} | ${row.count} |`);
  }
  if (summary.failures.length > 0) {
    lines.push("", "### Failed prompts", "");
    for (const failure of summary.failures) {
      lines.push(`- ${failure.id}: ${failure.codes.join(", ")}`);
    }
  }
  lines.push("", "## Warning codes", "");
  if (summary.warningCodes.length === 0) {
    lines.push("None.");
  } else {
    lines.push("| Code | Count |", "|---|---|");
    for (const row of summary.warningCodes) lines.push(`| ${row.code} | ${row.count} |`);
  }
  lines.push("", "## Per prompt", "", "| Prompt | Final | Attempts | Warnings |", "|---|---|---|---|");
  for (const item of run.items) {
    const warningCodes = [...new Set(item.warnings.map((issue) => issue.code))];
    lines.push(`| ${item.id} | ${item.finalOk ? "pass" : "fail"} | ${item.attempts} | ${warningCodes.length > 0 ? warningCodes.join(", ") : "-"} |`);
  }
  lines.push("", "## First look", "", "Pending review of the report screenshots.", "");
  return lines.join("\n");
}
