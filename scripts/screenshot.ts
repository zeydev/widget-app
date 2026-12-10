// Renders out/gallery.html with Playwright and saves:
//   docs/gallery/<example>.png      one per example, all sizes and both modes
//   docs/gallery/contact-sheet.png  the whole gallery
//
// Run with: npm run screenshots
// Uses the globally installed Playwright, so the repo needs no npm dependency.

import { execSync } from "node:child_process";
import { mkdirSync, readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { buildGallery } from "./gallery.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const outDir = join(root, "docs", "gallery");

type IndexEntry = { file: string; title: string };

type Browser = {
  newContext: (options: Record<string, unknown>) => Promise<Context>;
  close: () => Promise<void>;
};
type Page = {
  goto: (url: string, options?: Record<string, unknown>) => Promise<unknown>;
  evaluate: (fn: string) => Promise<unknown>;
  screenshot: (options: Record<string, unknown>) => Promise<unknown>;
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

async function main(): Promise<void> {
  const galleryPath = buildGallery();
  const index = JSON.parse(readFileSync(join(root, "lang", "examples", "index.json"), "utf8")) as IndexEntry[];
  mkdirSync(outDir, { recursive: true });

  const { chromium } = loadPlaywright();
  const browser = await chromium.launch({ headless: true });
  try {
    const context = await browser.newContext({
      viewport: { width: 3700, height: 1200 },
      deviceScaleFactor: 2,
    });
    const page = await context.newPage();
    await page.goto(pathToFileURL(galleryPath).href, { waitUntil: "load" });
    await page.evaluate("document.fonts.ready.then(() => true)");

    for (const entry of index) {
      const slug = entry.file.replace(/\.json$/, "");
      const target = join(outDir, `${slug}.png`);
      await page.locator(`#example-${slug}`).screenshot({ path: target, animations: "disabled" });
      console.log(`wrote ${target}`);
    }

    const contactSheet = join(outDir, "contact-sheet.png");
    const sheetContext = await browser.newContext({
      viewport: { width: 3700, height: 1200 },
      deviceScaleFactor: 1,
    });
    const sheetPage = await sheetContext.newPage();
    await sheetPage.goto(pathToFileURL(galleryPath).href, { waitUntil: "load" });
    await sheetPage.evaluate("document.fonts.ready.then(() => true)");
    await sheetPage.screenshot({ path: contactSheet, fullPage: true, animations: "disabled" });
    console.log(`wrote ${contactSheet}`);
  } finally {
    await browser.close();
  }
}

await main();
