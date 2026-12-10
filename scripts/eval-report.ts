// Eval report builder.
//
//   npm run eval:report -- evals/runs/<model-slug>-<date>
//
// Writes report.html, summary.md, and report-1.png to report-5.png in the run
// folder. The report shows every prompt, its rendered widget at each requested
// size in light and dark, the checker issues, and two 1 to 5 score inputs for
// the two judgment criteria. The score inputs save to localStorage and export
// as scores.json.

import { execSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdir, readFile, readdir, writeFile } from "node:fs/promises";
import { createRequire } from "node:module";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { buildContext } from "../lang/context.ts";
import { renderWidget, widgetCss } from "../lang/render.ts";
import { EVAL_NOW } from "../evals/rubric.ts";
import { percent, seconds, summarize, summaryMarkdown } from "../evals/summary.ts";
import type { EvalRun, ItemResult } from "../evals/types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(join(here, ".."));
const PAGE_SIZE = 10;

type Browser = {
  newContext: (options: Record<string, unknown>) => Promise<Context>;
  close: () => Promise<void>;
};
type Page = {
  goto: (url: string, options?: Record<string, unknown>) => Promise<unknown>;
  evaluate: (fn: string) => Promise<unknown>;
  locator: (selector: string) => { screenshot: (options: Record<string, unknown>) => Promise<unknown> };
};
type Context = { newPage: () => Promise<Page> };

function loadPlaywright(): { chromium: { launch: (options?: Record<string, unknown>) => Promise<Browser> } } {
  const require = createRequire(import.meta.url);
  const globalRoot = execSync("npm root -g", { encoding: "utf8" }).trim();
  return require(join(globalRoot, "playwright")) as {
    chromium: { launch: (options?: Record<string, unknown>) => Promise<Browser> };
  };
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function issueList(item: ItemResult): string {
  const rows: string[] = [];
  for (const issue of item.errors) {
    rows.push(`<li class="issue error"><span class="code">${escapeHtml(issue.code)}</span> ${escapeHtml(issue.path)}: ${escapeHtml(issue.message)}</li>`);
  }
  for (const issue of item.warnings) {
    rows.push(`<li class="issue warning"><span class="code">${escapeHtml(issue.code)}</span> ${escapeHtml(issue.path)}: ${escapeHtml(issue.message)}</li>`);
  }
  if (rows.length === 0) return `<p class="clean">No checker issues.</p>`;
  return `<ul class="issues">${rows.join("")}</ul>`;
}

function widgetFigures(item: ItemResult): string {
  if (item.design === undefined) return `<p class="missing">No design produced.</p>`;
  let ctx: ReturnType<typeof buildContext>;
  try {
    ctx = buildContext(item.design, { now: EVAL_NOW });
  } catch {
    ctx = buildContext({}, { now: EVAL_NOW });
  }
  const figures: string[] = [];
  for (const size of item.sizes) {
    for (const dark of [false, true]) {
      let html = "";
      try {
        html = renderWidget(item.design, size, { ctx, dark, scale: 1 });
      } catch {
        html = `<p class="missing">Render failed.</p>`;
      }
      figures.push(
        `<figure class="shot"><div class="stage ${dark ? "dark" : "light"}">${html}</div><figcaption>${escapeHtml(size)} / ${dark ? "dark" : "light"}</figcaption></figure>`,
      );
    }
  }
  return `<div class="widgets">${figures.join("")}</div>`;
}

function scoreInput(item: ItemResult, field: "follows" | "designed"): string {
  const value = item[field];
  return `<label class="score-label">${field === "follows" ? "Follows" : "Designed"} <input class="score" type="number" min="1" max="5" step="1" inputmode="numeric" data-id="${escapeHtml(item.id)}" data-field="${field}" value="${value === null ? "" : String(value)}" placeholder="-"></label>`;
}

function itemHtml(item: ItemResult, index: number): string {
  const state = item.finalOk ? (item.okFirstTry ? "first try" : "after repair") : "failed";
  const badge = item.finalOk ? (item.okFirstTry ? "ok first" : "ok repaired") : "failed";
  return `<article class="item ${item.finalOk ? "pass" : "fail"}" id="item-${escapeHtml(item.id)}">
  <header class="item-head">
    <span class="num">${String(index + 1).padStart(2, "0")}</span>
    <h3>${escapeHtml(item.id)}</h3>
    <span class="badge ${item.finalOk ? "good" : "bad"}">${badge}</span>
    <span class="meta">${escapeHtml(item.mode)} / ${item.sizes.map(escapeHtml).join(", ")} / ${item.attempts} attempt${item.attempts === 1 ? "" : "s"} / ${seconds(item.totalMs)}</span>
  </header>
  <p class="prompt">${escapeHtml(item.prompt)}</p>
  <p class="intent"><span class="label">Intent</span> ${escapeHtml(item.intent)}</p>
  <p class="state">${escapeHtml(state)}${item.error !== undefined ? `: ${escapeHtml(item.error.split("\n")[0])}` : ""}</p>
  ${widgetFigures(item)}
  <div class="issues-wrap">
    <h4>Checker issues</h4>
    ${issueList(item)}
  </div>
  <div class="scores">
    ${scoreInput(item, "follows")}
    ${scoreInput(item, "designed")}
    <span class="save-state" data-id="${escapeHtml(item.id)}"></span>
  </div>
</article>`;
}

function reportCss(): string {
  return `${widgetCss()}
:root { color-scheme: light; }
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; }
body {
  background: #ececef;
  color: #101012;
  font: 400 14px/1.45 -apple-system, "SF Pro Text", "SF Pro Display", Inter, system-ui, sans-serif;
  -webkit-font-smoothing: antialiased;
}
.page { width: 1320px; margin: 0 auto 28px; padding: 26px 30px 34px; background: #ffffff; border-radius: 14px; }
.summary { padding-bottom: 18px; border-bottom: 1px solid #e3e3e7; margin-bottom: 8px; }
.summary h1 { margin: 0 0 4px; font-size: 28px; letter-spacing: -0.03em; }
.summary .sub { margin: 0 0 18px; color: #64646c; font-size: 13px; }
.cards { display: flex; gap: 12px; flex-wrap: wrap; margin-bottom: 16px; }
.card { min-width: 150px; padding: 12px 14px; border: 1px solid #e3e3e7; border-radius: 10px; background: #fafafa; }
.card .big { display: block; font-size: 26px; font-weight: 600; letter-spacing: -0.02em; }
.card .small { color: #64646c; font-size: 12px; }
.grids { display: flex; gap: 28px; flex-wrap: wrap; align-items: flex-start; }
.grids table { border-collapse: collapse; font-size: 12px; min-width: 260px; }
.grids th, .grids td { text-align: left; padding: 4px 10px 4px 0; border-bottom: 1px solid #eeeeF1; }
.grids th { color: #64646c; font-weight: 500; }
.grids h2 { margin: 0 0 6px; font-size: 13px; text-transform: uppercase; letter-spacing: 0.08em; color: #64646c; }
.export { margin-top: 12px; }
.export button { font: inherit; font-size: 13px; padding: 7px 12px; border-radius: 8px; border: 1px solid #c9c9cf; background: #fff; cursor: pointer; }
.export button:hover { background: #f4f4f7; }
.page-head { display: flex; justify-content: space-between; align-items: baseline; padding: 14px 0 4px; color: #64646c; font-size: 12px; text-transform: uppercase; letter-spacing: 0.08em; }
.item { border-top: 1px solid #e3e3e7; padding: 16px 0 18px; }
.item.fail { background: linear-gradient(90deg, rgba(255,59,48,0.045), transparent 40%); }
.item-head { display: flex; align-items: baseline; gap: 10px; }
.item-head h3 { margin: 0; font-size: 18px; letter-spacing: -0.015em; }
.num { color: #9a9aa2; font-variant-numeric: tabular-nums; font-size: 12px; }
.badge { font-size: 11px; padding: 2px 7px; border-radius: 999px; }
.badge.good { background: #e4f4e8; color: #1f6b35; }
.badge.bad { background: #fde8e6; color: #a02821; }
.meta { margin-left: auto; color: #7a7a82; font-size: 12px; }
.prompt { margin: 7px 0 4px; font-size: 15px; }
.intent { margin: 0 0 4px; color: #4b4b52; font-size: 13px; }
.intent .label { font-size: 11px; text-transform: uppercase; letter-spacing: 0.08em; color: #8a8a92; margin-right: 6px; }
.state { margin: 0 0 10px; color: #7a7a82; font-size: 12px; }
.widgets { display: flex; gap: 18px; flex-wrap: wrap; align-items: flex-end; padding: 10px 0 12px; }
.shot { margin: 0; display: flex; flex-direction: column; gap: 6px; }
.stage { padding: 14px; border-radius: 12px; display: flex; align-items: center; justify-content: center; }
.stage.light { background: #f1f1f4; }
.stage.dark { background: #17171a; }
.stage .sill-widget { box-shadow: 0 1px 2px rgba(0,0,0,0.08), 0 8px 20px rgba(0,0,0,0.12); }
.shot figcaption { color: #7a7a82; font-size: 11px; text-align: center; }
.issues-wrap { border-top: 1px dashed #e3e3e7; padding-top: 8px; display: flex; gap: 14px; align-items: flex-start; }
.issues-wrap h4 { margin: 0; font-size: 11px; text-transform: uppercase; letter-spacing: 0.08em; color: #8a8a92; min-width: 110px; padding-top: 3px; }
.issues { margin: 0; padding: 0; list-style: none; font-size: 12px; }
.issue { margin: 0 0 3px; }
.issue .code { font-family: ui-monospace, Menlo, Consolas, monospace; font-size: 11px; padding: 1px 5px; border-radius: 4px; margin-right: 4px; background: #f1f1f4; }
.issue.error .code { background: #fde8e6; color: #a02821; }
.issue.warning .code { background: #fff4dc; color: #8a5c0b; }
.clean, .missing { margin: 0; color: #7a7a82; font-size: 12px; }
.scores { display: flex; gap: 18px; align-items: center; padding-top: 10px; }
.score-label { display: flex; align-items: center; gap: 6px; font-size: 12px; color: #4b4b52; }
.score { width: 52px; font: inherit; font-size: 13px; padding: 4px 6px; border: 1px solid #c9c9cf; border-radius: 6px; }
.save-state { color: #1f6b35; font-size: 11px; }
`;
}

function summaryHtml(run: EvalRun): string {
  const summary = summarize(run.items);
  const fits = run.items.filter((item) => item.rubric.fits).length;
  const renders = run.items.filter((item) => item.rubric.renders).length;
  const failureRows = summary.failureCodes.length === 0
    ? `<tr><td>none</td><td>0</td></tr>`
    : summary.failureCodes.map((row) => `<tr><td>${escapeHtml(row.code)}</td><td>${row.count}</td></tr>`).join("");
  const sizeRows = summary.bySize
    .map((row) => `<tr><td>${escapeHtml(row.size)}</td><td>${row.final}/${row.total} (${percent(row.finalRate)})</td></tr>`)
    .join("");
  return `<header class="summary">
  <h1>Generation eval: ${escapeHtml(run.model)}</h1>
  <p class="sub">${escapeHtml(run.date)}. ${summary.total} prompts. Automatic rubric from the checker and renderer. Follows and designed are human scores.</p>
  <div class="cards">
    <div class="card"><span class="big">${summary.firstTry}/${summary.total}</span><span class="small">valid first try (${percent(summary.firstTryRate)})</span></div>
    <div class="card"><span class="big">${summary.afterRepair}/${summary.total}</span><span class="small">valid after repair (${percent(summary.afterRepairRate)})</span></div>
    <div class="card"><span class="big">${summary.final}/${summary.total}</span><span class="small">valid final (${percent(summary.finalRate)})</span></div>
    <div class="card"><span class="big">${renders}/${summary.total}</span><span class="small">renders cleanly</span></div>
    <div class="card"><span class="big">${fits}/${summary.total}</span><span class="small">fits without overflow or contrast</span></div>
    <div class="card"><span class="big">${seconds(summary.medianTotalMs)}</span><span class="small">median total, p90 ${seconds(summary.p90TotalMs)}</span></div>
    <div class="card"><span class="big">${seconds(summary.medianFirstDeltaMs)}</span><span class="small">median first delta, p90 ${seconds(summary.p90FirstDeltaMs)}</span></div>
  </div>
  <div class="grids">
    <section><h2>Failures by code</h2><table><tr><th>Code</th><th>Count</th></tr>${failureRows}</table></section>
    <section><h2>By size</h2><table><tr><th>Size</th><th>Final</th></tr>${sizeRows}</table></section>
    <section><h2>Warnings</h2><table><tr><th>Code</th><th>Count</th></tr>${summary.warningCodes.length === 0 ? "<tr><td>none</td><td>0</td></tr>" : summary.warningCodes.map((row) => `<tr><td>${escapeHtml(row.code)}</td><td>${row.count}</td></tr>`).join("")}</table></section>
  </div>
  <div class="export"><button id="export-scores" type="button">Export scores.json</button> <span class="save-state" id="export-state"></span></div>
</header>`;
}

function reportScript(run: EvalRun): string {
  const key = `sill-eval-scores:${run.model}:${run.date}`;
  return `<script>
(() => {
  const KEY = ${JSON.stringify(key)};
  const inputs = Array.from(document.querySelectorAll("input.score"));
  function read() {
    try { return JSON.parse(localStorage.getItem(KEY) || "{}") || {}; } catch { return {}; }
  }
  function write(scores) {
    try { localStorage.setItem(KEY, JSON.stringify(scores)); } catch {}
  }
  function setState(id, text) {
    for (const node of document.querySelectorAll(".save-state[data-id='" + id + "']")) node.textContent = text;
  }
  const saved = read();
  for (const input of inputs) {
    const id = input.getAttribute("data-id");
    const field = input.getAttribute("data-field");
    const value = saved[id] && saved[id][field];
    if (typeof value === "number") input.value = String(value);
    input.addEventListener("input", () => {
      const scores = read();
      const raw = Number(input.value);
      if (!input.value) {
        if (scores[id]) { delete scores[id][field]; if (Object.keys(scores[id]).length === 0) delete scores[id]; }
        write(scores);
        setState(id, "");
        return;
      }
      const clamped = Math.min(5, Math.max(1, Math.round(raw)));
      if (clamped !== raw) input.value = String(clamped);
      scores[id] = scores[id] || {};
      scores[id][field] = clamped;
      write(scores);
      setState(id, "saved in this browser");
    });
  }
  const button = document.getElementById("export-scores");
  if (button) button.addEventListener("click", () => {
    const payload = { model: ${JSON.stringify(run.model)}, date: ${JSON.stringify(run.date)}, scores: read() };
    const blob = new Blob([JSON.stringify(payload, null, 2) + "\\n"], { type: "application/json" });
    const link = document.createElement("a");
    link.href = URL.createObjectURL(blob);
    link.download = "scores.json";
    document.body.appendChild(link);
    link.click();
    link.remove();
    const state = document.getElementById("export-state");
    if (state) state.textContent = "downloaded scores.json";
  });
})();
</script>`;
}

export function buildReportHtml(run: EvalRun): string {
  const pages: ItemResult[][] = [];
  for (let i = 0; i < run.items.length; i += PAGE_SIZE) pages.push(run.items.slice(i, i + PAGE_SIZE));
  if (pages.length === 0) pages.push([]);
  const pageHtml = pages.map((group, pageIndex) => {
    const start = pageIndex * PAGE_SIZE + 1;
    const end = start + group.length - 1;
    return `<section class="page" id="page-${pageIndex + 1}">
${pageIndex === 0 ? summaryHtml(run) : ""}
<div class="page-head"><span>Page ${pageIndex + 1} of ${pages.length}</span><span>Items ${start} to ${Math.max(start, end)}</span></div>
${group.map((item, index) => itemHtml(item, pageIndex * PAGE_SIZE + index)).join("\n")}
</section>`;
  });
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sill eval report: ${escapeHtml(run.model)} ${escapeHtml(run.date)}</title>
<style>${reportCss()}</style>
</head>
<body>
${pageHtml.join("\n")}
${reportScript(run)}
</body>
</html>
`;
}

export function pageCount(run: EvalRun): number {
  return Math.max(1, Math.ceil(run.items.length / PAGE_SIZE));
}

async function loadRun(runDir: string): Promise<EvalRun> {
  const resultsPath = join(runDir, "results.json");
  if (!existsSync(resultsPath)) throw new Error(`${resultsPath} does not exist.`);
  const run = JSON.parse(await readFile(resultsPath, "utf8")) as EvalRun;
  if (!Array.isArray(run.items)) throw new Error(`${resultsPath} has no items array.`);
  // Fill any design that was omitted from results.json from the designs folder.
  for (const item of run.items) {
    if (item.design !== undefined) continue;
    const designPath = join(runDir, "designs", `${item.id}.json`);
    if (!existsSync(designPath)) continue;
    try {
      item.design = JSON.parse(await readFile(designPath, "utf8"));
    } catch {
      // Leave the item without a design.
    }
  }
  return run;
}

async function latestRunDir(): Promise<string | undefined> {
  const runsRoot = join(root, "evals", "runs");
  if (!existsSync(runsRoot)) return undefined;
  const entries = await readdir(runsRoot, { withFileTypes: true });
  const dirs = entries
    .filter((entry) => entry.isDirectory())
    .map((entry) => join(runsRoot, entry.name))
    .filter((path) => existsSync(join(path, "results.json")))
    .sort();
  return dirs.at(-1);
}

async function screenshotReport(htmlPath: string, pages: number, runDir: string): Promise<void> {
  const { chromium } = loadPlaywright();
  const browser = await chromium.launch({ headless: true });
  try {
    const context = await browser.newContext({ viewport: { width: 1400, height: 1000 }, deviceScaleFactor: 1 });
    const page = await context.newPage();
    await page.goto(pathToFileURL(htmlPath).href, { waitUntil: "load" });
    await page.evaluate("document.fonts.ready.then(() => true)");
    for (let index = 1; index <= pages; index++) {
      const target = join(runDir, `report-${index}.png`);
      await page.locator(`#page-${index}`).screenshot({ path: target, animations: "disabled" });
      console.log(`wrote ${target}`);
    }
  } finally {
    await browser.close();
  }
}

async function main(): Promise<number> {
  const argv = process.argv.slice(2);
  if (argv.includes("--help") || argv.includes("-h")) {
    console.log("Usage: node scripts/eval-report.ts <run folder> [--no-png]\n\nWith no folder, the latest run folder under evals/runs is used.");
    return 0;
  }
  const noPng = argv.includes("--no-png");
  const positional = argv.filter((arg) => !arg.startsWith("--"));
  const runDir = positional[0] === undefined ? await latestRunDir() : resolve(positional[0]);
  if (runDir === undefined) {
    console.error("No run folder given and none exists under evals/runs.");
    return 2;
  }
  const run = await loadRun(runDir);
  const html = buildReportHtml(run);
  const htmlPath = join(runDir, "report.html");
  await mkdir(runDir, { recursive: true });
  await writeFile(htmlPath, html, "utf8");
  const generated = summaryMarkdown(run);
  const summaryPath = join(runDir, "summary.md");
  let summaryText = generated;
  if (existsSync(summaryPath)) {
    const previous = await readFile(summaryPath, "utf8");
    const marker = "## First look";
    const index = previous.indexOf(marker);
    if (index >= 0 && !previous.slice(index).includes("Pending review of the report screenshots.")) {
      summaryText = generated.slice(0, generated.indexOf(marker)) + previous.slice(index);
    }
  }
  await writeFile(summaryPath, summaryText, "utf8");
  console.log(`wrote ${htmlPath}`);
  console.log(`wrote ${summaryPath}`);
  if (!noPng) await screenshotReport(htmlPath, pageCount(run), runDir);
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
