// Times whole widget builds, stage by stage, the way the phone bridge runs
// them: data step, draft, checks, picture reviews, judge. Two checkouts can run
// side by side on the same prompts, so a change is compared fairly.
//
//   node scripts/bench-build.ts <out-dir> <label>=<checkout>[#effort] ... [--only a,b] [--runs 1] [--jobs 3] [--prompts file.json]
//
// Writes <out-dir>/<prompt>-<run>/<label>/ with design.json, the pictures and
// calls.json (every model call: kind, seconds to first text, total seconds).
// Needs the local CLI proxy. SILL_BENCH_MODEL picks another design model.
// SILL_BENCH_CLI=<provider/model> designs through the opencode CLI instead and
// skips the live data step, for when the proxy has no quota left.

import { execSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { lookup } from "node:dns/promises";
import { createRequire } from "node:module";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

type Size = "small" | "medium" | "large" | "rectangular" | "circular";
// `current` is a design file to change instead of starting a new widget.
type Prompt = { id: string; prompt: string; sizes: Size[]; current?: string };

let PROMPTS: Prompt[] = [
  { id: "kyoto", sizes: ["medium"], prompt: "A countdown to my Kyoto trip on January 4, with a red sun" },
  { id: "water", sizes: ["small"], prompt: "Water tracker, 8 glasses, button to add one" },
  { id: "manila", sizes: ["medium"], prompt: "Weather in Manila today with the hourly rain chance" },
  { id: "moon", sizes: ["small"], prompt: "Moon phase tonight" },
  { id: "calendar", sizes: ["medium"], prompt: "What's next on my calendar and how long I have" },
  { id: "steps", sizes: ["small"], prompt: "Steps and sleep" },
  { id: "bitcoin", sizes: ["small"], prompt: "Bitcoin price with a 7 day chart" },
  { id: "quote", sizes: ["medium"], prompt: "A stoic quote every morning" },
  { id: "month", sizes: ["large"], prompt: "This month as a calendar, cozy winter colors" },
  { id: "cat", sizes: ["small"], prompt: "Tiny cat that looks sleepy at night" },
  { id: "league", sizes: ["medium"], prompt: "Premier league table top 5" },
  { id: "day", sizes: ["large"], prompt: "My day at a glance" },
];

const args = process.argv.slice(2);
const flag = (name: string): string | undefined => { const i = args.indexOf(name); return i < 0 ? undefined : args.splice(i, 2)[1]; };
const only = flag("--only")?.split(",");
const runs = Number(flag("--runs") ?? 1);
const jobs = Number(flag("--jobs") ?? 3);
const promptFile = flag("--prompts");
if (promptFile !== undefined) PROMPTS = JSON.parse(readFileSync(promptFile, "utf8")) as Prompt[];
const [outArg, ...sides] = args;
if (outArg === undefined || sides.length === 0) throw new Error("Usage: bench-build.ts <out-dir> <label>=<checkout> ...");
const outDir = resolve(outArg);
const timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone;

const load = async (root: string, file: string): Promise<any> => await import(pathToFileURL(join(resolve(root), file)).href);
const playwright = createRequire(import.meta.url)(join(execSync("npm root -g", { encoding: "utf8" }).trim(), "playwright"));
const browser = await playwright.chromium.launch({ headless: true });

type Call = { kind: string; at: number; first: number | null; seconds: number; text?: string };

async function build(label: string, side: string, test: Prompt, run: number): Promise<void> {
  const [root, effort = "max"] = side.split("#");
  const [{ generateWidget, sizeEdit }, { prepareLiveData }, { createProxyProvider, proxyBaseURL, PROXY_SEARCH_MODEL }, muse, { createWebTools }, { buildContext }, { renderWidget, renderReview = renderWidget, widgetCss }] = await Promise.all(
    ["ai/generate.ts", "ai/live-data.ts", "ai/providers/proxy.ts", "ai/providers/muse.ts", "ai/web/tools.ts", "lang/context.ts", "lang/render.ts"].map((file) => load(root, file)));
  const folder = join(outDir, `${test.id}-${run}`, label);
  mkdirSync(folder, { recursive: true });
  const started = Date.now();
  const at = (): number => (Date.now() - started) / 1000;
  const calls: Call[] = [];

  const kindOf = (system: string): string =>
    system.includes("# Judging Sill widget") ? "judge" : system.includes("# Revising a Sill widget") ? "revise" : system.includes("# Repairing a Sill widget") ? "repair" : "draft";
  const cli = process.env["SILL_BENCH_CLI"];
  const inner = cli !== undefined ? (await load(root, "ai/providers/opencode-cli.ts")).createOpencodeCliProvider({ model: `${cli}#${effort}`, timeoutMs: 600_000 }) : createProxyProvider({ model: `${process.env["SILL_BENCH_MODEL"] ?? "muse-ember-1.1"}#${effort}` });
  const provider = {
    name: inner.name,
    async *stream(request: any): AsyncGenerator<string> {
      const call: Call = { kind: kindOf(request.system), at: at(), first: null, seconds: 0 };
      calls.push(call);
      try {
        for await (const chunk of inner.stream(request)) {
          call.first ??= at() - call.at;
          call.text = (call.text ?? "") + chunk;
          yield chunk;
        }
      } finally {
        call.seconds = at() - call.at;
      }
    },
  };

  const connection = { baseURL: proxyBaseURL(), apiKey: process.env["SILL_PROXY_KEY"], effort: "low" };
  const searcher = muse.createMuseProvider({ ...connection, model: PROXY_SEARCH_MODEL, timeoutMs: 90_000 });
  const data = muse.withFallback(muse.createMuseProvider({ ...connection, model: muse.MUSE_MODEL }), searcher);
  const model = {
    async respond(request: any): Promise<unknown> {
      const call: Call = { kind: request.instructions.startsWith("You check a finished") ? "facts-check" : "data", at: at(), first: null, seconds: 0 };
      calls.push(call);
      try { return await data.respond(request); } finally { call.seconds = at() - call.at; }
    },
  };

  const page = await browser.newPage({ viewport: { width: 900, height: 900 }, deviceScaleFactor: 2 });
  const shoot = async (design: unknown, sizes: Size[], web: unknown): Promise<any[]> => {
    const ctx = buildContext(design, { now: new Date(), timeZone, web });
    const shots = sizes.flatMap((size) => [false, true].map((dark) => ({ size, dark })));
    await page.setContent(`<!doctype html><meta charset="utf-8"><style>${widgetCss()} body{margin:0;padding:16px;background:#fff}.s{display:inline-block;padding:12px}</style>${shots.map((s, i) => `<div class="s" id="s${i}" style="background:${s.dark ? "#17171a" : "#f1f1f4"}">${renderReview(design, s.size, { ctx, dark: s.dark, scale: 1.6 })}</div>`).join("")}`, { waitUntil: "load" });
    return await Promise.all(shots.map(async (s, i) => ({ ...s, mediaType: "image/png", data: (await page.locator(`#s${i}`).screenshot({ animations: "disabled" })).toString("base64") })));
  };

  const log: string[] = [];
  let firstDraft: number | undefined;
  let result: any;
  let live: any;
  try {
    const web = createWebTools({ resolve: async (host: string) => (await lookup(host, { all: true })).map((a) => a.address), search: (query: string, signal?: AbortSignal) => searcher.search(query, signal) });
    const current = test.current === undefined ? undefined : JSON.parse(readFileSync(test.current, "utf8"));
    // Another size of a saved widget reuses its live data, as the bridge does.
    const resize = sizeEdit?.({ mode: current === undefined ? "create" : "edit", prompt: test.prompt, current, lockScreen: true });
    live = resize !== undefined || cli !== undefined ? { context: undefined, check: undefined, values: () => undefined } : await prepareLiveData({
      model, prompt: test.prompt, connectorTools: [], callConnector: () => Promise.reject(new Error("No apps are connected.")),
      web, sourceBase: "https://bench.invalid/source", userId: "bench", saveSource: async () => {}, timeZone, canAsk: false,
    });
    result = await generateWidget({
      provider, mode: current === undefined ? "create" : "edit", current, lockScreen: true, prompt: test.prompt, sizes: test.sizes, context: live.context, extraCheck: live.check, liveValues: live.values,
      fonts: true, silentMs: cli === undefined ? undefined : 600_000, visionRevise: true, visionRounds: 1, judgeSelect: true, judgeRounds: 1,
      renderForReview: (design: unknown, sizes: Size[]) => shoot(design, sizes, live.values(design)),
      onEvent: (event: any) => {
        if (event.type === "delta" || event.type === "partial") return;
        if (event.type === "checked" && event.result.ok) firstDraft ??= at();
        log.push(`${at().toFixed(1)}s ${event.type}${event.type === "repair" ? `: ${event.errors.map((e: any) => e.code).join(" ")}` : ""}`);
      },
    });
  } catch (error) {
    result = { ok: false, error: String(error) };
  }
  const total = at();
  const warnings = (result.check?.warnings ?? []).map((w: any) => w.code);
  if (result.design !== undefined && result.ok) {
    writeFileSync(join(folder, "design.json"), JSON.stringify(result.design, null, 2));
    writeFileSync(join(folder, "web.json"), JSON.stringify(live.values(result.design) ?? {}));
    for (const shot of await shoot(result.design, Object.keys((result.design as { layouts: object }).layouts) as Size[], live.values(result.design))) writeFileSync(join(folder, `${shot.size}-${shot.dark ? "dark" : "light"}.png`), Buffer.from(shot.data, "base64"));
  }
  await page.close();
  if (cli !== undefined) await inner.dispose();
  writeFileSync(join(folder, "calls.json"), JSON.stringify({ id: test.id, prompt: test.prompt, run, label, ok: result.ok, error: result.error, total, firstDraft, warnings, log, calls }, null, 2));
  console.log(`${label.padEnd(6)} ${test.id.padEnd(9)} ${result.ok ? "ok  " : "FAIL"} ${total.toFixed(0).padStart(4)} s  first good ${firstDraft?.toFixed(0) ?? "-"} s  ${calls.map((c) => `${c.kind} ${c.first === null ? "" : `${c.first.toFixed(0)}/`}${c.seconds.toFixed(0)}`).join(", ")}${warnings.length ? `  [${warnings.join(" ")}]` : ""}${result.error ? `  ${result.error}` : ""}`);
}

const queue = PROMPTS.filter((p) => only === undefined || only.includes(p.id)).flatMap((test) =>
  Array.from({ length: runs }, (_, run) => sides.map((side) => ({ test, run, label: side.split("=")[0], root: side.slice(side.indexOf("=") + 1) })))).flat();
await Promise.all(Array.from({ length: jobs }, async () => {
  for (let job = queue.shift(); job !== undefined; job = queue.shift()) await build(job.label, job.root, job.test, job.run);
}));
await browser.close();
