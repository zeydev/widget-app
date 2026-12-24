// node scripts/art-sheet.mjs OUT.png FILE.svg... : drawings side by side at 3x, to look at them.
import { execSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
const [out, ...files] = process.argv.slice(2);
const { chromium } = createRequire(import.meta.url)(join(execSync("npm root -g", { encoding: "utf8" }).trim(), "playwright"));
const browser = await chromium.launch(), page = await browser.newPage({ viewport: { width: 1180, height: 400 }, deviceScaleFactor: 1 });
await page.setContent(`<style>body{margin:8px;display:flex;flex-wrap:wrap;gap:8px;background:#fff}div{height:510px;border-radius:66px;overflow:hidden}svg{height:510px;display:block}</style>${files.map((f, i) => `<div>${readFileSync(f, "utf8").replace(/ id="([^"]+)"/g, ` id="f${i}$1"`).replace(/url\(#/g, `url(#f${i}`).replace("<svg", `<svg width="${f.includes("medium") ? 1092 : f.includes("large") ? 486 : 510}"`)}</div>`).join("")}`);
await page.screenshot({ path: out, fullPage: true });
await browser.close();
