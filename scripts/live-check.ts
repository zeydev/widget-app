// Tests live data on a PC, with no phone. It starts the real bridge, sends
// prompts the way the app does, then plays the phone: fetches the widget's
// URL, maps the values, and renders the design.
//
//   npm run live                      every group below
//   npm run live -- sources           each known public source still answers
//   npm run live -- prompts           the public data prompts
//   npm run live -- apps              the connected apps on this PC
//   npm run live -- ask "<prompt>"    one prompt of your own
//
// A widget passes when its values come from the tested source, the render
// shows them, the render changes when the data changes, no old value stays
// behind (that would be a number typed into the design), and the refresh the
// server runs later still works. Designs and pictures go to out/live/.
//
// Needs the local CLI proxy. Options: SILL_BRIDGE_MODEL, SILL_MUSE_MODEL and
// SILL_SEARCH_MODEL, as for the bridge. Connected app content is never printed.

import { execFileSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { lookup } from "node:dns/promises";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { bridgeDefaultModel } from "../ai/providers/index.ts";
import { createMuseProvider, MUSE_MODEL, withFallback } from "../ai/providers/muse.ts";
import { PROXY_SEARCH_MODEL, proxyBaseURL } from "../ai/providers/proxy.ts";
import { PUBLIC_SOURCES } from "../ai/web/catalog.ts";
import { createWebTools, readPath } from "../ai/web/tools.ts";
import { refreshSource, type SourceRecord } from "../ai/connectors/sources.ts";
import { buildContext } from "../lang/context.ts";
import { renderWidget } from "../lang/render.ts";
import { BRIDGE_USER, createConnectorBridge } from "../studio/connectors.ts";
import { FileConnectorStore } from "../studio/connector-store.ts";
import { createStudioServer } from "../studio/server.ts";

type Expect = "live" | "none" | "missing";
type Scenario = { name: string; prompt: string; expect: Expect; private?: boolean; /** Returns a problem when the values are real but wrong. */ sane?: (values: unknown) => string | undefined };

/** A finished table in midseason is last season's. */
function currentSeason(values: unknown): string | undefined {
  const played = [...JSON.stringify(values).matchAll(/"(?:intPlayed|played|playedGames|gamesPlayed|Pld|Played)":"?(\d+)/g)].map((m) => Number(m[1]));
  const month = new Date().getMonth();
  return played.some((n) => n >= 38) && (month >= 7 || month <= 3) ? "this is last season's table" : undefined;
}

const PROMPTS: Scenario[] = [
  { name: "crypto", expect: "live", prompt: "Bitcoin and Ethereum price with 24 hour change" },
  { name: "currency", expect: "live", prompt: "US dollar to Philippine peso exchange rate" },
  { name: "air", expect: "live", prompt: "Air quality in Manila right now" },
  { name: "formula1", expect: "live", prompt: "Top 5 of the Formula 1 driver standings with points" },
  { name: "stock", expect: "live", prompt: "Apple stock price today" },
  { name: "football", expect: "live", prompt: "Premier League table, top 5 clubs with points", sane: currentSeason },
  { name: "news", expect: "live", prompt: "Latest 3 headlines from BBC World News" },
  { name: "website", expect: "live", prompt: "World population right now from https://en.wikipedia.org/wiki/World_population" },
  { name: "habit", expect: "none", prompt: "Water tracker, 8 glasses a day with a button to add one" },
  { name: "impossible", expect: "missing", prompt: "Live count of people inside my local gym, Iron Temple on Mabini Street" },
];

/** What a user would ask each app for. Others get a general prompt. */
const APP_PROMPTS: Record<string, string> = {
  notion: "My 4 most recently edited Notion pages, by title",
  asana: "My open Asana tasks, up to 4, with due dates",
  slack: "The newest messages in my Slack channels, up to 4",
};

const here = dirname(fileURLToPath(import.meta.url));
const outDir = join(here, "..", "out", "live");
const SOURCE_BASE = "https://live-check.example/source";
const resolve = async (host: string) => (await lookup(host, { all: true })).map((entry) => entry.address);

/** Real sign-ins, but widget sources stay in memory. */
class TestStore extends FileConnectorStore {
  readonly saved: SourceRecord[] = [];
  override async sources() { return this.saved; }
  override async source(token: string) { return this.saved.find((s) => s.token === token); }
  override async putSource(source: SourceRecord) { this.saved.push(source); }
}

const textOf = (html: string): string => html.replace(/<style[\s\S]*?<\/style>/g, "").replace(/<[^>]*>/g, " ").replace(/\s+/g, " ");

/** Changes every value while keeping its shape, as a later refresh would. */
function changed(value: unknown): unknown {
  if (typeof value === "number") return Number((value * 1.37 + 3).toFixed(Number.isInteger(value) ? 0 : 2));
  if (typeof value === "string") {
    if (/^\d{4}-\d\d-\d\d/.test(value)) return value;
    if (/^-?\d+(\.\d+)?$/.test(value)) return String(changed(Number(value)));
    return `Q${value.slice(1)}`;
  }
  if (Array.isArray(value)) return value.map(changed);
  if (value === null || typeof value !== "object") return value;
  return Object.fromEntries(Object.entries(value).map(([key, inner]) => [key, changed(inner)]));
}

function numbers(value: unknown): number[] {
  if (typeof value === "number") return [value];
  if (typeof value === "string" && /^-?\d+(\.\d+)?$/.test(value)) return [Number(value)];
  return value !== null && typeof value === "object" ? Object.values(value).flatMap(numbers) : [];
}

type Web = { url: string; mappings: Record<string, string>; refreshMinutes: number };
type Design = { bindings?: { web?: Web }; layouts: Record<string, unknown> };

async function runScenario(base: string, token: string, store: TestStore, web: ReturnType<typeof createWebTools>, call: (id: string, tool: string, args: Record<string, unknown>) => Promise<unknown>, scenario: Scenario): Promise<string[]> {
  const problems: string[] = [];
  const response = await fetch(`${base}/api/generate`, {
    method: "POST",
    headers: { "content-type": "application/json", authorization: `Bearer ${token}` },
    body: JSON.stringify({ mode: "create", prompt: scenario.prompt, sizes: ["small", "medium"], model: process.env["SILL_BRIDGE_MODEL"] ?? bridgeDefaultModel() }),
  });
  if (!response.ok) return [`the bridge answered ${response.status}: ${(await response.text()).slice(0, 200)}`];
  const events = (await response.text()).split("\n\n").filter((block) => block.startsWith("data: ")).map((block) => JSON.parse(block.slice(6)) as Record<string, unknown>);
  const steps = events.filter((e) => e["type"] === "tool" && e["state"] !== "running").map((e) => `${e["name"]}${e["state"] === "failed" ? " (failed)" : ""}`);
  if (steps.length > 0) console.log(`    ${steps.join(" > ")}`);
  const repairs = events.filter((e) => e["type"] === "repair").flatMap((e) => (e["errors"] as { code: string }[]).map((i) => i.code));
  if (repairs.length > 0) console.log(`    repaired: ${[...new Set(repairs)].join(", ")}`);
  const done = events.find((e) => e["type"] === "done") as { design: Design } | undefined;
  if (done === undefined) return [String(events.findLast((e) => e["type"] === "error")?.["message"] ?? "no design")];
  const design = done.design;
  const folder = join(outDir, scenario.name);
  mkdirSync(folder, { recursive: true });
  if (!scenario.private) writeFileSync(join(folder, "design.json"), JSON.stringify(design, null, 2));

  const binding = design.bindings?.web;
  const now = new Date();
  const render = (values: Record<string, unknown> | undefined): string => {
    const ctx = buildContext(design, { now, timeZone: "Asia/Manila", web: values as never });
    return Object.keys(design.layouts).map((size) => textOf(renderWidget(design, size as "small", { ctx }))).join(" ");
  };
  if (scenario.expect !== "live") {
    if (binding !== undefined) problems.push(`expected no live source, got ${binding.url}`);
    const text = render(undefined);
    if (scenario.expect === "missing" && !/--|no live|not available|unavailable/i.test(text)) problems.push(`nothing says the data is missing: ${text.slice(0, 160)}`);
    return problems;
  }
  if (binding === undefined) {
    const reason = events.find((e) => e["id"] === "data-missing")?.["label"];
    return [`the design is not bound to live data${reason ? ` (${reason})` : ""}`];
  }

  // The phone: GET the URL, map the paths.
  const own = binding.url.startsWith(`${SOURCE_BASE}/`);
  const url = own ? `${base}/source/${binding.url.slice(SOURCE_BASE.length + 1)}` : binding.url;
  const body = await fetch(url);
  if (!body.ok) return [`the widget's URL answered ${body.status}`];
  const answer: unknown = await body.json();
  const values = Object.fromEntries(Object.entries(binding.mappings).map(([alias, path]) => [alias, readPath(answer, path)]));
  console.log(`    ${own ? "server refresh" : new URL(binding.url).hostname}, every ${binding.refreshMinutes} min${scenario.private ? "" : `: ${JSON.stringify(values).slice(0, 200)}`}`);
  const empty = Object.entries(values).filter(([, v]) => v === undefined).map(([alias]) => alias);
  if (empty.length > 0) problems.push(`no value for ${empty.join(", ")}`);

  const wrong = scenario.sane?.(values);
  if (wrong) problems.push(wrong);

  const before = render(values);
  const later = Object.fromEntries(Object.entries(values).map(([alias, v]) => [alias, changed(v)]));
  const after = render(later);
  if (before === after) problems.push("the widget does not change when the data changes");
  const fresh = new Set(numbers(later));
  const stuck = [...new Set(numbers(values))].filter((n) => String(Math.abs(n)).replace(".", "").length >= 4 && !fresh.has(n))
    .filter((n) => [String(n), n.toLocaleString("en-US"), n.toFixed(2)].some((shape) => ` ${after} `.includes(shape)));
  if (stuck.length > 0) problems.push(`typed into the design instead of read live: ${stuck.join(", ")}`);

  if (own) {
    const source = await store.source(binding.url.slice(SOURCE_BASE.length + 1));
    if (source === undefined) return [...problems, "the refresh was not saved"];
    const next = await refreshSource(source, (id, tool, args) => id === "web" ? web.call(tool, args) : call(id, tool, args), Date.now());
    if (next.lastError) problems.push(`refresh failed: ${scenario.private ? "see the app's connection" : next.lastError}`);
  }
  if (!scenario.private) {
    // render-one draws saved data, so the live values are passed in a file.
    writeFileSync(join(folder, "values.json"), JSON.stringify(values, null, 2));
    execFileSync(process.execPath, [join(here, "render-one.ts"), join(folder, "design.json"), folder, join(folder, "values.json")], { stdio: "ignore" });
  }
  return problems;
}

const [mode = "all", ...rest] = process.argv.slice(2);
let failed = 0;
const report = (name: string, problems: string[], ms: number): void => {
  if (problems.length > 0) failed++;
  console.log(`${problems.length === 0 ? "PASS" : "FAIL"} ${name} (${(ms / 1000).toFixed(0)} s)${problems.map((p) => `\n    - ${p}`).join("")}`);
};

if (mode === "all" || mode === "sources") {
  const web = createWebTools({ resolve });
  for (const source of PUBLIC_SOURCES) {
    const started = Date.now();
    try {
      // A path that is not a plain leaf also proves large answers can be cut.
      const value = await web.call("fetch_source", source.columns ? { url: source.example, columns: source.columns } : source.fields ? { url: source.example, fields: source.fields } : { url: source.example, path: source.path });
      report(source.topic, value === undefined ? ["empty"] : [], Date.now() - started);
    } catch (error) {
      report(source.topic, [error instanceof Error ? error.message : String(error)], Date.now() - started);
    }
  }
}

if (mode !== "sources") {
  const token = "live-check";
  const connection = { baseURL: process.env["SILL_MUSE_URL"] ?? proxyBaseURL(), apiKey: process.env["SILL_MUSE_KEY"] ?? process.env["SILL_PROXY_KEY"], effort: "low" };
  const store = new TestStore();
  const searcher = createMuseProvider({ ...connection, model: process.env["SILL_SEARCH_MODEL"] ?? PROXY_SEARCH_MODEL, timeoutMs: 45_000 });
  const connectors = createConnectorBridge({
    token, store, sourceBase: SOURCE_BASE,
    toolModel: withFallback(createMuseProvider({ ...connection, model: process.env["SILL_MUSE_MODEL"] ?? MUSE_MODEL }), searcher),
    search: (query, signal) => searcher.search(query, signal),
  });
  const studio = createStudioServer({ bridge: { token, vision: false, connectors }, outDir: join(outDir, "sessions") });
  const { url } = await studio.listen(0);
  const web = createWebTools({ resolve });
  const scenarios: Scenario[] = [];
  if (mode === "ask") scenarios.push({ name: "ask", prompt: rest.join(" "), expect: "live" });
  if (mode === "all" || mode === "prompts") scenarios.push(...PROMPTS.filter((p) => rest.length === 0 || rest.includes(p.name)));
  if (mode === "all" || mode === "apps") {
    const connected = (await store.list(BRIDGE_USER)).filter((record) => record.status === "connected");
    if (connected.length === 0) console.log("No connected apps on this PC. Connect one from the app or the bridge first.");
    for (const record of connected) {
      scenarios.push({ name: record.connectorId, prompt: APP_PROMPTS[record.connectorId] ?? `My latest items from ${record.name}, up to 4, with their titles`, expect: "live", private: true });
    }
  }
  try {
    for (const scenario of scenarios) {
      console.log(`\n${scenario.name}: ${scenario.prompt}`);
      const started = Date.now();
      try {
        report(scenario.name, await runScenario(url, token, store, web, connectors.callConnector, scenario), Date.now() - started);
      } catch (error) {
        report(scenario.name, [error instanceof Error ? error.message : String(error)], Date.now() - started);
      }
    }
  } finally {
    await studio.close();
  }
}
console.log(failed === 0 ? "\nAll passed." : `\n${failed} failed.`);
process.exitCode = failed === 0 ? 0 : 1;
