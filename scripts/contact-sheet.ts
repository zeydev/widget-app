// Renders an eval batch (designs/*.json keyed by prompt id) to contact
// sheets for visual review.
//
//   node scripts/contact-sheet.ts --designs <dir> --prompts <file> --out <dir>
//
// Writes per-design PNGs (<id>-<size>-<mode>.png) and grouped contact
// sheets (sheet-1.png, sheet-2.png, ...; six prompts per sheet, light and
// dark at every requested size). Uses the globally installed Playwright,
// like scripts/render-one.ts.

import { execSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { check } from "../lang/checker.ts";
import { buildContext } from "../lang/context.ts";
import { renderWidget, widgetCss } from "../lang/render.ts";
import type { WidgetSize } from "../lang/types.ts";

type PromptRow = { id: string; prompt: string; intent?: string; sizes?: string[]; family?: string };
type Browser = {
  newContext: (options: Record<string, unknown>) => Promise<Context>;
  close: () => Promise<void>;
};
type Page = {
  setContent: (html: string, options?: Record<string, unknown>) => Promise<unknown>;
  evaluate: (fn: string) => Promise<unknown>;
  locator: (selector: string) => { screenshot: (options: Record<string, unknown>) => Promise<unknown> };
  screenshot: (options: Record<string, unknown>) => Promise<unknown>;
};
type Context = { newPage: () => Promise<Page> };

function loadPlaywright(): { chromium: { launch: (options?: Record<string, unknown>) => Promise<Browser> } } {
  const require = createRequire(import.meta.url);
  const globalRoot = execSync("npm root -g", { encoding: "utf8" }).trim();
  return require(join(globalRoot, "playwright")) as {
    chromium: { launch: (options?: Record<string, unknown>) => Promise<Browser> };
  };
}

function arg(name: string): string {
  const index = process.argv.indexOf(name);
  const value = index >= 0 ? process.argv[index + 1] : undefined;
  if (value === undefined) throw new Error(`${name} needs a path.`);
  return resolve(value);
}

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;");
}

const designsDir = arg("--designs");
const promptsPath = arg("--prompts");
const outDir = arg("--out");
mkdirSync(outDir, { recursive: true });

const prompts = JSON.parse(readFileSync(promptsPath, "utf8")) as PromptRow[];
const NOW = new Date("2026-12-13T09:30:00Z");

type Rendered = { prompt: PromptRow; figures: { id: string; size: string; mode: string; html: string }[]; note: string };
const rendered: Rendered[] = [];
for (const prompt of prompts) {
  const path = join(designsDir, `${prompt.id}.json`);
  if (!existsSync(path)) {
    rendered.push({ prompt, figures: [], note: "no design file" });
    continue;
  }
  const design: unknown = JSON.parse(readFileSync(path, "utf8"));
  const layouts = (design as { layouts?: Record<string, unknown> }).layouts ?? {};
  const sizes = (prompt.sizes ?? []).filter((size) => layouts[size] !== undefined) as WidgetSize[];
  const result = check(design, { now: NOW });
  const note = result.ok
    ? `checker ok, ${result.warnings.length} warning${result.warnings.length === 1 ? "" : "s"}`
    : `checker FAILED: ${result.errors.map((issue) => `${issue.path}: ${issue.message}`).join("; ")}`;
  const ctx = buildContext(design, { now: NOW });
  const figures: Rendered["figures"] = [];
  for (const size of sizes.length > 0 ? sizes : (Object.keys(layouts) as WidgetSize[])) {
    for (const dark of [false, true]) {
      const mode = dark ? "dark" : "light";
      figures.push({
        id: `shot-${prompt.id}-${size}-${mode}`,
        size,
        mode,
        html: renderWidget(design, size, { ctx, dark, scale: 1.5 }),
      });
    }
  }
  rendered.push({ prompt, figures, note });
}

function pageHtml(items: Rendered[]): string {
  const sections = items
    .map((item) => {
      const figs = item.figures
        .map(
          (fig) =>
            `<figure><div class="stage ${fig.mode}" id="${fig.id}">${fig.html}</div><figcaption>${fig.size} / ${fig.mode}</figcaption></figure>`,
        )
        .join("");
      const head = `${escapeHtml(item.prompt.id)}${item.prompt.family ? ` (${escapeHtml(item.prompt.family)})` : ""}`;
      return `<section><h2>${head}</h2><p class="prompt">${escapeHtml(item.prompt.prompt)}</p><p class="note">${escapeHtml(item.note)}</p><div class="row">${figs || "<p>missing design</p>"}</div></section>`;
    })
    .join("\n");
  return `<!doctype html><html><head><meta charset="utf-8"><style>
${widgetCss()}
body { margin: 0; font: 400 13px system-ui, sans-serif; background: #e9eaee; color: #111; padding: 16px; }
section { background: #f7f7f9; border-radius: 12px; padding: 14px 16px; margin: 0 0 16px; }
h2 { margin: 0 0 4px; font-size: 17px; }
.prompt { margin: 0; color: #333; font-style: italic; }
.note { margin: 2px 0 10px; color: #666; }
.row { display: flex; gap: 14px; flex-wrap: wrap; align-items: flex-end; }
figure { margin: 0; }
.stage { padding: 10px; border-radius: 10px; display: inline-block; }
.stage.light { background: #fff; }
.stage.dark { background: #17171a; }
figcaption { text-align: center; color: #666; margin-top: 4px; }
</style></head><body>${sections}</body></html>`;
}

const { chromium } = loadPlaywright();
const browser = await chromium.launch({ headless: true });
try {
  const context = await browser.newContext({ viewport: { width: 1800, height: 1200 }, deviceScaleFactor: 1.5 });
  const page = await context.newPage();
  const GROUP = 4;
  for (let start = 0; start < rendered.length; start += GROUP) {
    const group = rendered.slice(start, start + GROUP);
    await page.setContent(pageHtml(group), { waitUntil: "load" });
    await page.evaluate("document.fonts.ready.then(() => true)");
    const sheet = join(outDir, `sheet-${start / GROUP + 1}.png`);
    await page.screenshot({ path: sheet, fullPage: true, animations: "disabled" });
    console.log(`wrote ${sheet} (${group.map((item) => item.prompt.id).join(", ")})`);
    for (const item of group) {
      for (const fig of item.figures) {
        const target = join(outDir, `${item.prompt.id}-${fig.size}-${fig.mode}.png`);
        await page.locator(`#${fig.id}`).screenshot({ path: target, animations: "disabled" });
      }
    }
  }
} finally {
  await browser.close();
}
writeFileSync(join(outDir, "notes.txt"), rendered.map((item) => `${item.prompt.id}: ${item.note}`).join("\n") + "\n", "utf8");
console.log(`wrote ${join(outDir, "notes.txt")}`);
