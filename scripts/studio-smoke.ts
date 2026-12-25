// Studio smoke test. Starts the studio with a fake provider, drives the page
// in Playwright, and saves screenshots to docs/studio/.
//
//   npm run studio:smoke
//
// Uses the globally installed Playwright, so the repo needs no npm dependency.

import { execSync } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import type { Provider } from "../ai/generate.ts";
import { createStudioServer } from "../studio/server.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const outDir = join(root, "docs", "studio");
const design = JSON.parse(readFileSync(join(root, "lang", "examples", "countdown.json"), "utf8")) as unknown;
const DESIGN_TEXT = JSON.stringify(design);

type Browser = {
  newContext: (options: Record<string, unknown>) => Promise<Context>;
  close: () => Promise<void>;
};
type ConsoleMessage = { type: () => string; text: () => string };
type Page = {
  on: (event: string, handler: (value: never) => void) => void;
  goto: (url: string, options?: Record<string, unknown>) => Promise<unknown>;
  fill: (selector: string, value: string) => Promise<void>;
  click: (selector: string) => Promise<void>;
  selectOption: (selector: string, value: string) => Promise<unknown>;
  waitForSelector: (selector: string, options?: Record<string, unknown>) => Promise<unknown>;
  waitForFunction: (script: string, options?: Record<string, unknown>) => Promise<unknown>;
  evaluate: (script: string) => Promise<unknown>;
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

function fakeProvider(): Provider {
  return {
    name: "smoke",
    async *stream() {
      for (let index = 0; index < DESIGN_TEXT.length; index += 140) {
        await new Promise((resolve) => setTimeout(resolve, 18));
        yield DESIGN_TEXT.slice(index, index + 140);
      }
    },
  };
}

function wait(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function main(): Promise<void> {
  mkdirSync(outDir, { recursive: true });
  const sessionDir = mkdtempSync(join(tmpdir(), "sill-studio-smoke-"));
  const studio = createStudioServer({ provider: fakeProvider(), outDir: sessionDir });
  const consoleErrors: string[] = [];
  let browser: Browser | undefined;

  try {
    const handle = await studio.listen(0);
    const playwright = loadPlaywright();
    browser = await playwright.chromium.launch({ headless: true });
    const context = await browser.newContext({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 2 });
    const page = await context.newPage();

    page.on("console", (raw) => {
      const message = raw as unknown as ConsoleMessage;
      if (message.type() === "error") consoleErrors.push(message.text());
    });
    page.on("pageerror", (raw) => {
      consoleErrors.push(String(raw));
    });

    await page.goto(handle.url, { waitUntil: "load" });
    await page.waitForFunction("document.querySelectorAll('#example option').length > 1", null, { timeout: 15000 });
    await page.waitForSelector("#stage");
    await wait(250);

    await page.screenshot({ path: join(outDir, "empty.png"), animations: "disabled" });
    console.log("wrote docs/studio/empty.png");

    await page.selectOption("#example", "countdown.json");
    await page.waitForSelector('.card[data-kind="example"]', { timeout: 15000 });
    const checker = await page.evaluate(`(() => {
      const issues = Array.from(document.querySelectorAll('#checkerBody .issue')).map((node) => ({
        label: node.querySelector('.issue-severity')?.textContent ?? '',
        fix: node.querySelector('.issue-fix')?.textContent ?? '',
      }));
      return {
        summary: document.querySelector('#checkerBody .checker-summary-ok')?.textContent ?? '',
        issues,
      };
    })()`) as { summary: string; issues: { label: string; fix: string }[] };
    if (!checker.summary.includes("passes the checker")) throw new Error(`Unexpected checker summary: ${checker.summary}`);
    if (checker.issues.length === 0) throw new Error("Expected advisory findings in the checker panel.");
    for (const issue of checker.issues) {
      if (issue.label !== "Advisory") throw new Error(`Expected an Advisory finding, saw ${issue.label || "none"}.`);
      if (issue.fix.length === 0) throw new Error("Advisory finding is missing its fix text.");
    }

    await page.fill("#prompt", "make the accent cobalt and the number smaller");
    await page.click("#send");
    await page.waitForSelector('.card[data-state="done"]', { timeout: 60000 });
    await page.waitForFunction("document.querySelectorAll('.card[data-state=\"done\"]').length === 1", null, {
      timeout: 60000,
    });
    await page.waitForFunction("document.querySelector('#send') && !document.querySelector('#send').disabled", null, {
      timeout: 15000,
    });
    await page.click('#stageSizes button[data-size="medium"]').catch(() => undefined);
    await page.click("#stageDark");
    await wait(300);
    await page.screenshot({ path: join(outDir, "generation.png"), animations: "disabled" });
    console.log("wrote docs/studio/generation.png");

    await page.fill("#prompt", "add a quiet line about the weather below the number");
    await page.click("#send");
    await page.waitForFunction("document.querySelectorAll('.card[data-state=\"done\"]').length === 2", null, {
      timeout: 60000,
    });
    await page.waitForFunction("document.querySelector('#send') && !document.querySelector('#send').disabled", null, {
      timeout: 15000,
    });
    await wait(300);
    await page.screenshot({ path: join(outDir, "edit.png"), animations: "disabled" });
    console.log("wrote docs/studio/edit.png");

    const cards = await page.evaluate("document.querySelectorAll('.card').length");
    if (Number(cards) !== 3) throw new Error(`Expected 3 cards after two edits, saw ${String(cards)}.`);

    if (consoleErrors.length > 0) {
      throw new Error(`Console errors:\n${consoleErrors.join("\n")}`);
    }
    console.log("smoke ok: no console errors");
  } finally {
    await browser?.close();
    await studio.close();
    rmSync(sessionDir, { recursive: true, force: true });
  }
}

await main();
