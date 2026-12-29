// Builds out/gallery.html: every example at small, medium, and large, in both
// light and dark, laid out on a neutral wallpaper for visual review.
//
// Run with: npm run gallery
// scripts/screenshot.ts imports buildGallery() so the PNGs always match it.

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { check } from "../lang/checker.ts";
import { buildContext } from "../lang/context.ts";
import { renderWidget, widgetCss } from "../lang/render.ts";
import type { WidgetSize } from "../lang/types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const NOW = new Date("2026-12-10T09:30:00Z");
const SIZES: WidgetSize[] = ["small", "medium", "large"];
const LABELS: Partial<Record<WidgetSize, string>> = {
  small: "Small",
  medium: "Medium",
  large: "Large",
};

type IndexEntry = { file: string; title: string; prompt: string; sizes: WidgetSize[] };

function escapeHtml(text: string): string {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;");
}

function loadJson(path: string): unknown {
  return JSON.parse(readFileSync(path, "utf8")) as unknown;
}

function galleryCss(): string {
  return `${widgetCss()}
html, body { margin: 0; padding: 0; }
body {
  min-height: 100vh;
  background:
    radial-gradient(1100px 700px at 12% -8%, #f7f4ee 0%, rgba(247,244,238,0) 62%),
    radial-gradient(1000px 820px at 92% 16%, #e3e8f1 0%, rgba(227,232,241,0) 58%),
    linear-gradient(155deg, #e8e5df 0%, #dfe3ea 46%, #cfd6e2 100%);
  color: #0a0a0b;
  font: 400 15px/1.45 -apple-system, "SF Pro Text", "SF Pro Display", Inter, system-ui, sans-serif;
  -webkit-font-smoothing: antialiased;
}
.gallery-head {
  max-width: 1180px;
  margin: 0 auto;
  padding: 54px 24px 8px;
}
.gallery-head h1 {
  margin: 0;
  font-size: 34px;
  font-weight: 600;
  letter-spacing: -0.03em;
}
.gallery-head p {
  margin: 8px 0 0;
  color: #5c6068;
  font-size: 13px;
}
.gallery {
  display: grid;
  grid-template-columns: repeat(3, 1180px);
  gap: 30px 34px;
  padding: 30px 24px 64px;
  align-items: start;
}
.example { width: 1180px; }
.example-head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 18px;
  padding: 0 2px 12px;
  border-bottom: 1px solid rgba(10,10,11,0.12);
}
.example-head h2 {
  margin: 0;
  font-size: 20px;
  font-weight: 600;
  letter-spacing: -0.02em;
}
.example-meta {
  margin: 0;
  color: #5c6068;
  font-size: 12px;
  text-align: right;
  white-space: nowrap;
}
.example-prompt {
  grid-column: 1 / -1;
  margin: -6px 0 13px;
  color: #6c7079;
  font-size: 12px;
  font-style: italic;
}
.grid {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  gap: 22px 20px;
}
figure {
  margin: 0;
  display: flex;
  flex-direction: column;
  gap: 7px;
}
figure .sill-widget {
  box-shadow: 0 1px 1px rgba(10,10,11,0.06), 0 10px 24px rgba(10,10,11,0.14);
}
figcaption {
  color: #5c6068;
  font-size: 11px;
  letter-spacing: 0.01em;
}
`;
}

export function buildGallery(): string {
  const outDir = join(root, "out");
  mkdirSync(outDir, { recursive: true });
  const indexPath = join(root, "lang", "examples", "index.json");
  const index = loadJson(indexPath) as IndexEntry[];

  const sections: string[] = [];
  for (const entry of index) {
    const design = loadJson(join(root, "lang", "examples", entry.file));
    const ctx = buildContext(design, { now: NOW });
    const result = check(design, { now: NOW });
    const warningCount = result.warnings.length;
    const slug = entry.file.replace(/\.json$/, "");
    const warningText = warningCount === 0 ? "0 warnings" : `${warningCount} warning${warningCount === 1 ? "" : "s"}`;
    const figures: string[] = [];
    for (const size of SIZES) {
      for (const dark of [false, true]) {
        const html = renderWidget(design, size, { ctx, dark, scale: 1 });
        figures.push(
          `<figure><div aria-hidden="true">${html}</div><figcaption>${LABELS[size]} / ${dark ? "dark" : "light"}</figcaption></figure>`,
        );
      }
    }
    sections.push(`<section class="example" id="example-${escapeHtml(slug)}">
  <header class="example-head"><h2>${escapeHtml(entry.title)}</h2><p class="example-meta">${escapeHtml(entry.file)} / ${warningText}</p></header>
  <p class="example-prompt">${escapeHtml(entry.prompt)}</p>
  <div class="grid">${figures.join("")}</div>
</section>`);
  }

  const html = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sill widget gallery</title>
<style>${galleryCss()}</style>
</head>
<body>
<header class="gallery-head">
  <h1>Sill widget gallery</h1>
  <p>Every example at small, medium, and large, in light and dark. Rendered by lang/render.ts at the reference canvas size.</p>
</header>
<main class="gallery">
${sections.join("\n")}
</main>
</body>
</html>
`;
  const outPath = join(outDir, "gallery.html");
  writeFileSync(outPath, html, "utf8");
  return outPath;
}

const invoked = process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invoked) {
  const outPath = buildGallery();
  console.log(`wrote ${outPath}`);
}
