// Renders one design file at every layout size, light and dark, to PNGs.
//
//   node scripts/render-one.ts <design.json> <out-dir> [web-values.json]
//
// Out dir gets <size>-light.png and <size>-dark.png per layout present.
// Uses the globally installed Playwright, like scripts/screenshot.ts.

import { execSync } from "node:child_process";
import { mkdirSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { buildContext } from "../lang/context.ts";
import { renderReview, widgetCss } from "../lang/render.ts";
import type { WidgetSize } from "../lang/types.ts";

type Browser = {
  newContext: (options: Record<string, unknown>) => Promise<Context>;
  close: () => Promise<void>;
};
type Page = {
  setContent: (html: string, options?: Record<string, unknown>) => Promise<unknown>;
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

const designPath = process.argv[2];
const outDir = process.argv[3];
if (designPath === undefined || outDir === undefined) {
  console.error("Usage: node scripts/render-one.ts <design.json> <out-dir>");
  process.exit(2);
}

const design: unknown = JSON.parse(readFileSync(designPath, "utf8"));
const layouts = (design as { layouts?: Record<string, unknown> }).layouts ?? {};
const sizes = ["small", "medium", "large", "rectangular", "circular"].filter((size) => layouts[size] !== undefined);
if (sizes.length === 0) {
  console.error("Design has no layout to draw.");
  process.exit(1);
}

// Web values, keyed by alias, render as live data at the current time.
const web = process.argv[4] === undefined ? undefined : JSON.parse(readFileSync(process.argv[4], "utf8"));
const ctx = buildContext(design, { now: web === undefined ? new Date("2026-12-10T09:30:00Z") : new Date(), web });
const figures: string[] = [];
for (const size of sizes) {
  for (const dark of [false, true]) {
    const html = renderReview(design, size as WidgetSize, { ctx, dark, scale: 1.6 });
    figures.push(`<figure><div class="stage ${dark ? "dark" : "light"}" id="shot-${size}-${dark ? "dark" : "light"}">${html}</div><figcaption>${size} / ${dark ? "dark" : "light"}</figcaption></figure>`);
  }
}

const pageHtml = `<!doctype html><html><head><meta charset="utf-8"><style>
${widgetCss()}
body { margin: 0; font: 400 13px system-ui, sans-serif; background: #fff; }
.widgets { display: flex; gap: 16px; flex-wrap: wrap; align-items: flex-end; padding: 16px; }
figure { margin: 0; }
.stage { padding: 12px; border-radius: 10px; display: inline-block; }
.stage.light { background: #f1f1f4; }
.stage.dark { background: #17171a; }
figcaption { text-align: center; color: #666; margin-top: 4px; }
</style></head><body><div class="widgets">${figures.join("")}</div></body></html>`;

mkdirSync(outDir, { recursive: true });
const { chromium } = loadPlaywright();
const browser = await chromium.launch({ headless: true });
try {
  const context = await browser.newContext({ viewport: { width: 1600, height: 1200 }, deviceScaleFactor: 2 });
  const page = await context.newPage();
  await page.setContent(pageHtml, { waitUntil: "load" });
  await page.evaluate("document.fonts.ready.then(() => true)");
  for (const size of sizes) {
    for (const dark of [false, true]) {
      const name = `${size}-${dark ? "dark" : "light"}.png`;
      await page.locator(`#shot-${size}-${dark ? "dark" : "light"}`).screenshot({ path: join(outDir, name), animations: "disabled" });
      console.log(`wrote ${join(outDir, name)}`);
    }
  }
} finally {
  await browser.close();
}
