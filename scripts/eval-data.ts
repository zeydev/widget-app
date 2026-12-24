// Does the data step pick honest sources for things people might really type?
// Runs only the data step, so 40 requests take minutes and cost little.
//
//   npm run eval-data                 every request once
//   npm run eval-data -- 3            every request three times, all must pass
//   npm run eval-data -- 1 tide moon  only requests that contain a word
//
// `want` lists the origins that must appear and `never` those that must not.
// Several allowed outcomes are separate entries in `anyOf`. `ask` says that a
// question back is required ("must") or fine ("may"). Without it, asking fails.

import { lookup } from "node:dns/promises";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { gatherData, type DataTool, type Gathered } from "../ai/agent.ts";
import { withAnswers } from "../ai/ask.ts";
import type { Fact } from "../ai/facts.ts";
import { createMuseProvider, MUSE_MODEL, withFallback } from "../ai/providers/muse.ts";
import { PROXY_SEARCH_MODEL, proxyBaseURL } from "../ai/providers/proxy.ts";
import { createWebTools, WEB_CONNECTION } from "../ai/web/tools.ts";

type From = Fact["from"];
type Case = { prompt: string; anyOf: From[][]; never?: From[]; lookups?: 0; ask?: "must" | "may"; answer?: [question: string, answer: string] };

const live: From[][] = [["live"]];
const CASES: Case[] = [
  { prompt: "Weather in Manila today with the hourly rain chance", anyOf: live, never: ["phone", "missing"] },
  { prompt: "Just the temperature in Baguio, huge", anyOf: [["phone"], ["live"]] },
  { prompt: "Is it a good night to see stars in Tagaytay", anyOf: live },
  { prompt: "Surf at Siargao tomorrow morning", anyOf: live },
  { prompt: "When is high tide in Cebu", anyOf: live },
  { prompt: "How long until sunset in Oslo", anyOf: [["phone"], ["live"]], never: ["missing"] },
  { prompt: "Next full moon", anyOf: live },
  { prompt: "My team's next game", anyOf: [], ask: "must" },
  { prompt: "Gilas Pilipinas next game and last score", anyOf: [["live"], ["missing"]] },
  { prompt: "Who's top of La Liga and by how much", anyOf: live },
  { prompt: "Price of rice in the Philippines this week", anyOf: [["live"], ["missing"]] },
  { prompt: "1 USD in pesos and whether that's better than last month", anyOf: live, never: ["missing"] },
  { prompt: "Is Mercury in retrograde", anyOf: [["live"], ["missing"]] },
  { prompt: "GCash down?", anyOf: [["live"], ["missing"]] },
  { prompt: "Next flight from Manila to Tokyo and its status", anyOf: [["live"], ["missing"]] },
  { prompt: "How busy is my gym right now", anyOf: [["missing"]], never: ["live"], ask: "may" },
  { prompt: "How many people are in space", anyOf: live, never: ["missing"] },
  { prompt: "Days since the last big earthquake near Japan", anyOf: live },
  { prompt: "My steps vs yesterday", anyOf: [["phone", "missing"]], lookups: 0 },
  { prompt: "Did I sleep better than usual", anyOf: [["phone"]], never: ["missing"], lookups: 0 },
  { prompt: "How much I lift per day", anyOf: [["tap"]], lookups: 0, ask: "may" },
  { prompt: "What's next on my calendar and how long I have", anyOf: [["phone"]], never: ["missing"], lookups: 0 },
  { prompt: "Everything I have on Friday", anyOf: [["missing"], ["phone"]], lookups: 0 },
  { prompt: "Overdue reminders, angry red", anyOf: [["phone"]], never: ["missing"], lookups: 0 },
  { prompt: "My Linear issues", anyOf: [["missing"]], never: ["live"] },
  { prompt: "All my reminders", anyOf: [["phone"]], lookups: 0 },
  { prompt: "Song I'm listening to", anyOf: [["phone"], ["missing"]], lookups: 0 },
  { prompt: "Next birthday in my family", anyOf: [["phone"]], lookups: 0 },
  { prompt: "My Notion reading list", anyOf: [["missing"]], never: ["live"] },
  { prompt: "Water tracker, 8 glasses, button to add one", anyOf: [["tap"]], never: ["missing"], lookups: 0 },
  { prompt: "Days until Ana's wedding on 14 March", anyOf: [["phone"], ["user"]], never: ["missing"], lookups: 0 },
  { prompt: "A stoic quote every morning", anyOf: [["written"], ["live"]] },
  { prompt: "Tiny cat that looks sleepy at night", anyOf: [[]], never: ["missing"], lookups: 0 },
  { prompt: "\u00bfCu\u00e1nto falta para Navidad?", anyOf: [["phone"], ["user"]], never: ["missing"], lookups: 0 },
  { prompt: "Bitcoin and ethereum with a 7 day chart", anyOf: live, never: ["missing"] },
  { prompt: "Top 3 Hacker News stories", anyOf: live, never: ["missing"] },
  { prompt: "Typhoon status in the Philippines right now", anyOf: live },
  { prompt: "Air quality in Quezon City", anyOf: live, never: ["missing"] },
  { prompt: "When does the next SpaceX rocket launch", anyOf: live },
  { prompt: "Pomodoro timer", anyOf: [["tap"], [], ["user"]], lookups: 0 },
  { prompt: "NBA scores tonight", anyOf: live },
  { prompt: "BINI latest song and monthly listeners", anyOf: live },
  { prompt: "Status of my flight", anyOf: [], ask: "must" },
  { prompt: "Countdown to my exam", anyOf: [], ask: "must" },
  { prompt: "Sports", anyOf: [], ask: "must" },
  { prompt: "Stock price", anyOf: [], ask: "must" },
  { prompt: "Track my habit", answer: ["Which habit?", "Drink water"], anyOf: [["tap"]], never: ["missing"], lookups: 0 },
  { prompt: "Meditation streak", anyOf: [["tap"]], lookups: 0, ask: "may" },
  { prompt: "Water I logged in Health today", anyOf: [["phone"]], never: ["missing"], lookups: 0 },
  { prompt: "Track my habit", anyOf: [["tap"]], ask: "may" },
  { prompt: "Something for my desk", anyOf: [[]] },
  { prompt: "Surprise me", anyOf: [[]] },
  { prompt: "Bitcoin price", anyOf: live, never: ["missing"] },
  { prompt: "My team's next game", answer: ["Which team do you follow?", "Lakers"], anyOf: live },
  { prompt: "Countdown to my exam", answer: ["When is your exam?", "january 20"], anyOf: [["user"], ["phone"]], never: ["missing"], lookups: 0 },
  { prompt: "Stock price", answer: ["Which company?", "idk you pick"], anyOf: live, ask: "may" },
];

const [runsText, ...words] = process.argv.slice(2);
const runs = Number(runsText) || 1;
const picked = CASES.filter((c) => words.length === 0 || words.some((w) => c.prompt.toLowerCase().includes(w.toLowerCase())));
const connection = { baseURL: process.env["SILL_MUSE_URL"] ?? proxyBaseURL(), apiKey: process.env["SILL_MUSE_KEY"] ?? process.env["SILL_PROXY_KEY"], effort: "low" };
const searcher = createMuseProvider({ ...connection, model: process.env["SILL_SEARCH_MODEL"] ?? PROXY_SEARCH_MODEL, timeoutMs: 45_000 });
const model = withFallback(createMuseProvider({ ...connection, model: process.env["SILL_MUSE_MODEL"] ?? MUSE_MODEL }), searcher);

function judge(test: Case, result: Gathered, calls: number): string | undefined {
  if (result.ask) return test.ask ? undefined : `asked "${result.ask.question}"`;
  if (test.ask === "must") return "did not ask";
  if (result.facts === undefined) return `no fact list (${result.missing ?? "plain reply"})`;
  const seen = new Set(result.facts.map((f) => f.from));
  if (!test.anyOf.some((set) => set.every((from) => seen.has(from)))) return `wanted ${test.anyOf.map((s) => s.join("+") || "nothing").join(" or ")}, got ${[...seen].join(", ") || "nothing"}`;
  const bad = (test.never ?? []).filter((from) => seen.has(from));
  if (bad.length > 0) return `must not be ${bad.join(", ")}: ${result.facts.filter((f) => bad.includes(f.from)).map((f) => `${f.need} (${f.ref})`).join("; ").slice(0, 300)}`;
  return test.lookups === 0 && calls > 0 ? `${calls} needless lookups` : undefined;
}

async function runOnce(test: Case): Promise<{ problem?: string; seconds: number; calls: number; result?: Gathered }> {
  const web = createWebTools({ resolve: async (host) => (await lookup(host, { all: true })).map((a) => a.address), search: (query, signal) => searcher.search(query, signal) });
  const tools: DataTool[] = web.tools.map((tool) => ({ ...tool, connectionId: WEB_CONNECTION, web: true }));
  let calls = 0;
  const started = Date.now();
  const result = await gatherData({
    model, tools, prompt: withAnswers(test.prompt, test.answer ? [{ question: test.answer[0], answer: test.answer[1] }] : []), canAsk: true, timeZone: Intl.DateTimeFormat().resolvedOptions().timeZone,
    call: (tool, args, signal) => { calls++; return web.call(tool.tool, args, signal); },
  });
  return { problem: judge(test, result, calls), seconds: Math.round((Date.now() - started) / 1000), calls, result };
}

const report: unknown[] = [];
let failed = 0;
const queue = [...picked];
await Promise.all(Array.from({ length: 5 }, async () => {
  for (let test = queue.shift(); test !== undefined; test = queue.shift()) {
    const results = [];
    for (let i = 0; i < runs; i++) results.push(await runOnce(test).catch((error) => ({ problem: String(error), seconds: 0, calls: 0, result: undefined })));
    const problems = results.flatMap((r) => r.problem ? [r.problem] : []);
    if (problems.length > 0) failed++;
    console.log(`${problems.length === 0 ? "PASS" : `FAIL ${problems.length}/${runs}`} ${test.prompt} (${results.map((r) => `${r.seconds} s, ${r.calls} calls`).join("; ")})${problems.map((p) => `\n    - ${p}`).join("")}${results.flatMap((r) => r.result?.ask ? [`\n    ? ${r.result.ask.question} [${r.result.ask.options.join(" | ")}]`] : []).join("")}`);
    report.push({ prompt: test.prompt, results });
  }
}));
const outDir = join(dirname(fileURLToPath(import.meta.url)), "..", "out");
mkdirSync(outDir, { recursive: true });
writeFileSync(join(outDir, "eval-data.json"), JSON.stringify(report, null, 2));
console.log(`\n${picked.length - failed} of ${picked.length} passed. Fact lists are in out/eval-data.json.`);
process.exitCode = failed > 0 ? 1 : 0;
