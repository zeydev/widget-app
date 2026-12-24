// Draft: draw, look, revise. PC only.
//
//   node scripts/art-spike.ts <spec.json> <out-dir> [rounds]
//
// The spec is a list of { id, size, ask, facts, from?, ref? }. `from` is the id of an earlier result to edit, `ref` a painting (PNG) to redraw.
// A widget that already has a result in <out-dir> goes on from it.
// Each widget costs one short planning call and 1 + rounds drawing calls.

import { execSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { join } from "node:path";
import { createProxyProvider } from "../ai/providers/proxy.ts";
import { checkArt } from "../lang/art.ts";
import { CANVAS, renderWidget, widgetCss } from "../lang/render.ts";
import type { WidgetSize } from "../lang/types.ts";

type Job = { id: string; size: WidgetSize; ask: string; facts: string; from?: string; ref?: string };
type Piece = { svg: string; layout: unknown };
const [specPath, out, rounds = "1"] = process.argv.slice(2);
const jobs = JSON.parse(readFileSync(specPath, "utf8")) as Job[];
mkdirSync(out, { recursive: true });
const dir = new URL("../ai/art/", import.meta.url);
const STUDIES: Record<string, string> = {
  "coast-medium": "soft landscape: depth, haze, light on water", "moon-small": "glowing night: halo, thin cloud, dark ridges", "rain-city-medium": "night street: lamp glow, wet ground, windows",
  "leaves-small": "botanical: lit and shaded leaf halves, veins, cropped by the edge", "pantry-large": "warm still life: round forms, contact shadows, a band under a list",
  "laurel-small": "frame: gold branches round a dark centre", "peak-poster-medium": "angular travel poster: flat facets of light and shade, one red accent",
};
const study = (name: string) => `### ${name}\n${readFileSync(new URL(`exemplars/${name}.svg`, dir), "utf8")}`;
const planner = `${readFileSync(new URL("plan.md", dir), "utf8")}\n## Drawings to study\n${Object.entries(STUDIES).map(([name, what]) => `- ${name}: ${what}`).join("\n")}`;
const system = `${readFileSync(new URL("style.md", dir), "utf8")}
## The words

A JSON tree laid over the picture. Nodes: {"type":"vstack"|"hstack"|"zstack","alignment":"leading"|"center"|"trailing","spacing":4,"padding":14,"children":[...]}, {"type":"spacer"}, and {"type":"text","value":"...","font":{"size":13,"weight":"semibold","design":"serif"},"color":"#RRGGBB","lineLimit":1}. The root has "frame":{"maxWidth":"infinity","maxHeight":"infinity","alignment":"topLeading"} (or center, bottomTrailing and so on) and no background. One large value or title, then small lines of at least 11 points: three at most in small and medium, a list of up to six in large. {"type":"spacer"} between texts in an hstack sets them apart. Use only the facts given. Padding is at least 14.

## The bar

The drawings you are given to study show the level of finish. Learn how they shape, shade and layer. Do not take their scene or their place for the words.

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

/** Words that are hard to read on the picture: contrast against the pixels under them, worst tenth, below 4.5 (3 for large words). */
async function unreadable(piece: Piece, size: WidgetSize): Promise<string[]> {
  const page = await browser.newPage({ viewport: { width: 1200, height: 1250 } });
  const html = (layout: unknown) => `<!doctype html><meta charset="utf-8"><style>${widgetCss()}body{margin:0}</style>${renderWidget({ version: 1, name: "art", palette: {}, art: { [size]: piece.svg }, layouts: { [size]: layout } }, size, { ctx: {} as never, scale: 3 })}`;
  await page.setContent(html({ type: "spacer" }));
  const bare: Buffer = await page.locator(".sill-widget").screenshot();
  await page.setContent(html(piece.layout));
  const found = await page.evaluate(async (src: string) => {
    const image = new Image(); image.src = src; await image.decode();
    const canvas = document.createElement("canvas"); canvas.width = image.width; canvas.height = image.height;
    const g = canvas.getContext("2d")!; g.drawImage(image, 0, 0);
    const light = (c: ArrayLike<number>) => [0.2126, 0.7152, 0.0722].reduce((sum, k, i) => { const v = c[i] / 255; return sum + k * (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4); }, 0);
    const bad: string[] = [], walk = document.createTreeWalker(document.querySelector(".sill-widget")!, NodeFilter.SHOW_TEXT);
    while (walk.nextNode()) {
      const node = walk.currentNode; if (!node.textContent?.trim()) continue;
      const range = document.createRange(); range.selectNodeContents(node);
      const box = range.getBoundingClientRect(), style = getComputedStyle(node.parentElement!), ink = light(style.color.match(/[\d.]+/g)!.map(Number));
      if (box.left < 0 || box.top < 0 || box.right > canvas.width || box.bottom > canvas.height) { bad.push(`"${node.textContent}" runs past the edge`); continue; }
      // Each letter-sized slice on its own, so one letter on the edge of a mug still counts.
      const w = Math.max(1, Math.floor(box.width)), slice = Math.max(8, Math.round(box.height / 2)), parts = new Map<number, number[]>();
      const px = g.getImageData(Math.floor(box.left), Math.floor(box.top), w, Math.max(1, Math.floor(box.height))).data;
      for (let i = 0; i < px.length; i += 16) { const l = light(px.subarray(i, i + 3)), k = Math.floor(((i / 4) % w) / slice); (parts.get(k) ?? parts.set(k, []).get(k)!).push((Math.max(l, ink) + 0.05) / (Math.min(l, ink) + 0.05)); }
      const worst = Math.min(...[...parts.values()].map((part) => part.sort((a, b) => a - b)[Math.floor(part.length / 4)]));
      if (worst < (parseFloat(style.fontSize) >= 18 ? 3 : 4.5)) bad.push(`"${node.textContent}" is hard to read on what lies under it (contrast ${worst.toFixed(1)})`);
    }
    return bad;
  }, `data:image/png;base64,${bare.toString("base64")}`) as string[];
  await page.close();
  return found;
}

type Plan = { study?: string[] } & Record<string, unknown>;

/** Plans come one after another, so each can differ from the ones beside it. No example drawings here: they pull every widget towards themselves. */
async function planFor(job: Job, others: Plan[]): Promise<Plan> {
  const { w, h } = CANVAS[job.size], file = join(out, `${job.id}-plan.json`);
  if (existsSync(file)) return JSON.parse(readFileSync(file, "utf8")) as Plan;
  const provider = createProxyProvider({ model: "muse-ember-1.1#low", timeoutMs: 120_000 });
  let answer = "";
  const beside = others.map((o) => JSON.stringify({ words: (o["words"] as { place?: string })?.place, picture: o["picture"], style: o["style"], colours: o["colours"] })).join("\n");
  for await (const part of provider.stream({ system: planner, messages: [{ role: "user", content: `Widget: ${job.ask}\nFacts: ${job.facts}\nSize: ${job.size}, viewBox 0 0 ${w} ${h}${beside ? `\n\nBeside it on the screen:\n${beside}` : ""}` }] } as never)) answer += part;
  const plan = JSON.parse(answer.slice(answer.indexOf("{"), answer.lastIndexOf("}") + 1)) as Plan;
  writeFileSync(file, JSON.stringify(plan, null, 1));
  return plan;
}

async function draw(job: Job, plan?: Plan): Promise<string> {
  const provider = createProxyProvider({ model: "muse-ember-1.1#max", timeoutMs: 420_000 });
  const { w, h } = CANVAS[job.size], started = Date.now();
  const old = job.from ? join(out, `${job.from}.json`) : "";
  const before = old && existsSync(old) ? JSON.parse(readFileSync(old, "utf8")) as Piece : undefined;
  let ask = `Widget: ${job.ask}\nFacts: ${job.facts}\nviewBox: 0 0 ${w} ${h}`;
  if (plan) ask += `\n\nPlan:\n${JSON.stringify(plan)}`;
  const known = (plan?.study ?? []).filter((name) => name in STUDIES).slice(0, 2);
  const studied = `${system}\n\n## Drawings to study\n${(known.length > 0 ? known : ["leaves-small", "peak-poster-medium"]).map(study).join("\n")}`;
  if (before) ask += `\n\nThis changes an existing widget. Keep everything the request does not touch.\n\`\`\`svg\n${before.svg}\n\`\`\`\n\`\`\`json\n${JSON.stringify(before.layout)}\n\`\`\``;
  let best: { piece: Piece; round: number; faults: number } | undefined, faults: string[] = [], piece: Piece | undefined, image = "", calls = 0, tokens = 0, first = 0;
  if (existsSync(join(out, `${job.id}.json`))) {
    piece = JSON.parse(readFileSync(join(out, `${job.id}.json`), "utf8")) as Piece;
    while (existsSync(join(out, `${job.id}-r${first}.txt`))) first++;
    image = await shoot(piece, job.size, join(out, `${job.id}-r${first - 1}.png`));
  }
  for (let round = first; round <= Number(rounds); round++) {
    const look = piece === undefined ? (job.ref ? [{ type: "text", text: `${ask}\n\nThe image is a painted study for this widget. Redraw it as your own clean SVG: keep its composition, light, colours and main silhouettes, simplify the rest.` }, { type: "image", mediaType: "image/png", data: readFileSync(job.ref).toString("base64") }] : ask) : [
      { type: "text", text: `${ask}\n\nYour picture so far:\n\`\`\`svg\n${piece.svg}\n\`\`\`\n\`\`\`json\n${JSON.stringify(piece.layout)}\n\`\`\`\nThe image shows how it looks. Look at it as a strict art director. Find what reads as a sticker, a flat cut-out, a wrong proportion, a blunt end, a gap, something floating, light that does not agree, or words that are hard to read. Name the three worst in one line each, then redraw to fix them. Keep what works. Reshape paths, do not add more things.${faults.length > 0 ? `\nMeasured faults to fix first: ${faults.join("; ")}.` : ""}` },
      { type: "image", mediaType: "image/png", data: image },
    ];
    let answer = "", problem = "";
    for (let attempt = 0; attempt < 2; attempt++) {
      answer = ""; calls++;
      const content = problem === "" ? look : typeof look === "string" ? `${look}\n\nYour last answer was refused: ${problem}` : [...look, { type: "text", text: `Your last answer was refused: ${problem}` }];
      for await (const part of provider.stream({ system: studied, messages: [{ role: "user", content }] } as never)) answer += part;
      tokens += provider.lastUsage()?.output ?? 0;
      try { piece = read(answer, job.size); problem = ""; break; } catch (error) { problem = (error as Error).message; }
    }
    if (piece === undefined) return `${job.id}: FAILED ${problem}`;
    image = await shoot(piece, job.size, join(out, `${job.id}-r${round}.png`));
    writeFileSync(join(out, `${job.id}-r${round}.txt`), answer);
    faults = await unreadable(piece, job.size);
    if (best === undefined || faults.length <= best.faults) best = { piece, round, faults: faults.length };
    writeFileSync(join(out, `${job.id}.json`), JSON.stringify(best.piece));
  }
  return `${job.id}: kept version ${best?.round ?? "before"}, ${best?.faults ?? 0} unreadable, ${calls} calls, ${tokens} output tokens, ${Math.round((Date.now() - started) / 1000)}s`;
}

if (process.env["CHECK"]) {
  // CHECK=1 only measures what is already in <out-dir>, without the model.
  for (const job of jobs) for (const file of readdirSync(out).filter((f) => f.startsWith(`${job.id}-r`) && f.endsWith(".txt"))) {
    try { console.log(file, await unreadable(read(readFileSync(join(out, file), "utf8"), job.size), job.size)); } catch (error) { console.log(file, (error as Error).message); }
  }
  await browser.close();
  process.exit();
}
// An edit keeps the look it has, so it gets no new plan.
const plans: (Plan | undefined)[] = [];
for (const job of jobs) plans.push(job.from ? undefined : await planFor(job, plans.filter((p) => p !== undefined)));
const results = await Promise.allSettled(jobs.map((job, i) => draw(job, plans[i])));
for (const [i, r] of results.entries()) console.log(r.status === "fulfilled" ? r.value : `${jobs[i].id}: FAILED ${r.reason}`);
await browser.close();
