// Draft: draw, look, revise. PC only.
//
//   node scripts/art-spike.ts <spec.json> <out-dir> [rounds]
//
// The spec is a list of { id, size, ask, facts, from? }. `from` is the id of an earlier result to edit.
// A widget that already has a result in <out-dir> goes on from it.
// All widgets are drawn at once. Each one costs 1 + rounds model calls.

import { execSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { createProxyProvider } from "../ai/providers/proxy.ts";
import { checkArt } from "../lang/art.ts";
import { CANVAS, renderWidget, widgetCss } from "../lang/render.ts";
import type { WidgetSize } from "../lang/types.ts";

type Job = { id: string; size: WidgetSize; ask: string; facts: string; from?: string };
type Piece = { svg: string; layout: unknown };
const [specPath, out, rounds = "2"] = process.argv.slice(2);
const jobs = JSON.parse(readFileSync(specPath, "utf8")) as Job[];
mkdirSync(out, { recursive: true });
const dir = new URL("../ai/art/", import.meta.url);
const exemplars = readdirSync(new URL("exemplars/", dir)).map((f) => `### ${f}\n${readFileSync(new URL(`exemplars/${f}`, dir), "utf8")}`).join("\n");
const system = `${readFileSync(new URL("style.md", dir), "utf8")}
## The words

A JSON tree laid over the picture. Nodes: {"type":"vstack"|"hstack"|"zstack","alignment":"leading"|"center"|"trailing","spacing":4,"padding":14,"children":[...]}, {"type":"spacer"}, and {"type":"text","value":"...","font":{"size":13,"weight":"semibold","family":"serif"},"color":"#RRGGBB","lineLimit":1}. The root has "frame":{"maxWidth":"infinity","maxHeight":"infinity","alignment":"topLeading"} (or bottomLeading and so on) and no background. One large value or title, then at most three small lines of at least 11 points. Use only the facts given. Padding is at least 14.

## The bar

These drawings show the level of finish. Match the craft, never copy their composition or subject.
${exemplars}

## Answer

Exactly two fenced blocks: \`\`\`svg with the picture, then \`\`\`json with the words.`;

const { chromium } = createRequire(import.meta.url)(join(execSync("npm root -g", { encoding: "utf8" }).trim(), "playwright"));
const browser = await chromium.launch();

function read(answer: string, size: WidgetSize): Piece {
  const svg = /```svg\s*([\s\S]*?)```/.exec(answer)?.[1].trim(), json = /```json\s*([\s\S]*?)```/.exec(answer)?.[1];
  if (!svg || !json) throw new Error("Answer with both fenced blocks.");
  const errors = checkArt(svg, CANVAS[size].w, CANVAS[size].h);
  if (errors.length > 0) throw new Error(errors.join(" "));
  return { svg, layout: JSON.parse(json) };
}

async function shoot(piece: Piece, size: WidgetSize, file: string): Promise<string> {
  const page = await browser.newPage({ viewport: { width: 1200, height: 1250 } });
  await page.setContent(`<!doctype html><meta charset="utf-8"><style>${widgetCss()}body{margin:0}</style>${renderWidget({ version: 1, name: "art", palette: {}, art: { [size]: piece.svg }, layouts: { [size]: piece.layout } }, size, { ctx: {} as never, scale: 3 })}`);
  const png: Buffer = await page.locator(".sill-widget").screenshot({ path: file, omitBackground: true });
  await page.close();
  return png.toString("base64");
}

async function draw(job: Job): Promise<string> {
  const provider = createProxyProvider({ model: "muse-ember-1.1#max", timeoutMs: 420_000 });
  const { w, h } = CANVAS[job.size], started = Date.now();
  const old = job.from ? join(out, `${job.from}.json`) : "";
  const before = old && existsSync(old) ? JSON.parse(readFileSync(old, "utf8")) as Piece : undefined;
  let ask = `Widget: ${job.ask}\nFacts: ${job.facts}\nviewBox: 0 0 ${w} ${h}`;
  if (before) ask += `\n\nThis changes an existing widget. Keep everything the request does not touch.\n\`\`\`svg\n${before.svg}\n\`\`\`\n\`\`\`json\n${JSON.stringify(before.layout)}\n\`\`\``;
  let piece: Piece | undefined, image = "", calls = 0, tokens = 0, first = 0;
  if (existsSync(join(out, `${job.id}.json`))) {
    piece = JSON.parse(readFileSync(join(out, `${job.id}.json`), "utf8")) as Piece;
    while (existsSync(join(out, `${job.id}-r${first}.txt`))) first++;
    image = await shoot(piece, job.size, join(out, `${job.id}-r${first - 1}.png`));
  }
  for (let round = first; round <= Number(rounds); round++) {
    const look = piece === undefined ? ask : [
      { type: "text", text: `${ask}\n\nYour picture so far:\n\`\`\`svg\n${piece.svg}\n\`\`\`\n\`\`\`json\n${JSON.stringify(piece.layout)}\n\`\`\`\nThe image shows how it looks. Look at it as a strict art director. Find what reads as a sticker, a flat cut-out, a wrong proportion, a blunt end, a gap, something floating, light that does not agree, or words that are hard to read. Name the three worst in one line each, then redraw to fix them. Keep what works. Reshape paths, do not add more things.` },
      { type: "image", mediaType: "image/png", data: image },
    ];
    let answer = "", problem = "";
    for (let attempt = 0; attempt < 2; attempt++) {
      answer = ""; calls++;
      const content = problem === "" ? look : typeof look === "string" ? `${look}\n\nYour last answer was refused: ${problem}` : [...look, { type: "text", text: `Your last answer was refused: ${problem}` }];
      for await (const part of provider.stream({ system, messages: [{ role: "user", content }] } as never)) answer += part;
      tokens += provider.lastUsage()?.output ?? 0;
      try { piece = read(answer, job.size); problem = ""; break; } catch (error) { problem = (error as Error).message; }
    }
    if (piece === undefined) return `${job.id}: FAILED ${problem}`;
    image = await shoot(piece, job.size, join(out, `${job.id}-r${round}.png`));
    writeFileSync(join(out, `${job.id}-r${round}.txt`), answer);
    writeFileSync(join(out, `${job.id}.json`), JSON.stringify(piece));
  }
  return `${job.id}: ${calls} calls, ${tokens} output tokens, ${Math.round((Date.now() - started) / 1000)}s`;
}

const results = await Promise.allSettled(jobs.map(draw));
for (const [i, r] of results.entries()) console.log(r.status === "fulfilled" ? r.value : `${jobs[i].id}: FAILED ${r.reason}`);
await browser.close();
