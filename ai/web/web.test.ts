import assert from "node:assert/strict";
import { test } from "node:test";
import { assertPublicUrl, createPublicFetch, MAX_BODY_BYTES, robotsAllows } from "./fetch.ts";
import { extractFields, extractRows, parseFeed, parseNumber, parsePage } from "./page.ts";
import { datedRows, leagueTables, teamGames, createWebTools, expandDates, pathSafe, readPath, relativeDates } from "./tools.ts";
import { mappedValues, prepareLiveData } from "../live-data.ts";
import { dropBlanks, parseOutcome, truncate, type DataTool } from "../agent.ts";
import type { ToolModel, ToolTurn } from "../providers/muse.ts";
import type { SourceRecord } from "../connectors/sources.ts";

const publicDns = async () => ["93.184.216.34"];

type Route = string | (() => Response);
function site(routes: Record<string, Route>, seen: string[] = []): typeof fetch {
  return (async (input: string) => {
    seen.push(input);
    const route = routes[input];
    if (route === undefined) return new Response("no", { status: 404 });
    return typeof route === "string" ? new Response(route) : route();
  }) as unknown as typeof fetch;
}

test("private addresses are refused by name, by literal and by DNS", async () => {
  for (const url of ["http://a.com", "https://localhost/", "https://127.0.0.1/", "https://2130706433/", "https://[::1]/", "https://[::ffff:10.0.0.1]/", "https://100.100.1.1/", "https://pc.tail1.ts.net/", "https://u:p@a.com/", "https://a.com:8443/", "https://printer.local/", "nope"]) {
    await assert.rejects(assertPublicUrl(url, publicDns), undefined, url);
  }
  for (const ip of ["10.0.0.5", "100.64.0.1", "169.254.169.254", "::1", "fd7a:115c:a1e0::1"]) {
    await assert.rejects(assertPublicUrl("https://evil.example.com/", async () => ["93.184.216.34", ip]), undefined, ip);
  }
  await assert.rejects(assertPublicUrl("https://gone.example.com/", async () => { throw new Error("NXDOMAIN"); }), /not found/);
  assert.equal((await assertPublicUrl("https://example.com/a?b=1", publicDns)).pathname, "/a");
});

test("a redirect to a private address is refused and bodies are capped", async () => {
  const get = createPublicFetch({
    resolve: publicDns,
    fetchImpl: site({
      "https://a.com/": () => new Response(null, { status: 302, headers: { location: "https://192.168.1.1/admin" } }),
      "https://b.com/": () => new Response(null, { status: 301, headers: { location: "/next" } }),
      "https://b.com/next": "ok",
      "https://big.com/": () => new Response("x".repeat(MAX_BODY_BYTES + 1)),
    }),
  });
  await assert.rejects(get("https://a.com/"), /public hosts/);
  assert.equal((await get("https://b.com/")).url, "https://b.com/next");
  await assert.rejects(get("https://big.com/"), /too large/);
});

test("responses are shared for a minute and failures are not", async () => {
  const seen: string[] = [];
  let now = 0;
  const get = createPublicFetch({ resolve: publicDns, now: () => now, fetchImpl: site({ "https://a.com/x": "1" }, seen) });
  await Promise.all([get("https://a.com/x"), get("https://a.com/x")]);
  assert.equal(seen.length, 1);
  now = 60_000;
  await get("https://a.com/x");
  assert.equal(seen.length, 2);
  await assert.rejects(get("https://a.com/bad"));
  await assert.rejects(get("https://a.com/bad"));
  assert.equal(seen.length, 4);
});

test("robots rules: the general group, longest match, wildcards", () => {
  const robots = "User-agent: GPTBot\nDisallow: /\n\nUser-agent: *\nDisallow: /private\nAllow: /private/open\nDisallow: /*.pdf$\n";
  assert.equal(robotsAllows(robots, "/news"), true);
  assert.equal(robotsAllows(robots, "/private/x"), false);
  assert.equal(robotsAllows(robots, "/private/open/1"), true);
  assert.equal(robotsAllows(robots, "/a/b.pdf"), false);
  assert.equal(robotsAllows("User-agent: a\nUser-agent: *\nDisallow: /", "/x"), false);
});

const PAGE = `<!doctype html><html><head><title>Gold &amp; silver</title><link rel="alternate" type="application/rss+xml" href="/feed"></head>
<body><script>var before = "Gold price";</script><!-- Gold price $1 --><h1>Prices</h1><div><span>Gold price</span> <b>$4,321.50</b> per ounce</div>
<table><tr><th>Club<th>Pts</tr><tr><td><a href="#">Arsenal</a><td>40<tr><td>Chelsea</td><td>38</td></tr></table></body></html>`;

test("pages become text, tables and feeds without scripts or comments", () => {
  const page = parsePage(PAGE, "https://a.com/p");
  assert.equal(page.title, "Gold & silver");
  assert.deepEqual(page.feeds, ["https://a.com/feed"]);
  assert.doesNotMatch(page.text, /var before|\$1 /);
  assert.deepEqual(extractFields(page.text, [{ name: "gold", before: "Gold price", after: "per ounce", type: "number" }]), { gold: 4321.5 });
  assert.throws(() => extractFields(page.text, [{ name: "x", before: "Platinum" }]), /not in the page/);
  assert.throws(() => extractFields(page.text, [{ name: "x", before: "Prices", type: "number", after: "price" }]), /not a number/);
  assert.deepEqual(extractRows(page.tables, ["club", "Pts"], 10), [{ club: "Arsenal", Pts: 40 }, { club: "Chelsea", Pts: 38 }]);
  assert.throws(() => extractRows(page.tables, ["Goals"], 10), /No table/);
});

test("hostile markup is read in linear time", () => {
  const started = Date.now();
  for (const piece of ["<script>", "<!--", "<table><tr><td>", "<", "<title", "<link href="]) parsePage(`<head>${piece.repeat(150_000)}`, "https://a.com");
  assert.ok(Date.now() - started < 5000, `${Date.now() - started} ms`);
});

test("numbers in common formats", () => {
  const cases: [string, number | undefined][] = [["$1,234.50", 1234.5], ["1.234,50 EUR", 1234.5], ["12,345", 12345], ["3,5 %", 3.5], ["\u22122.4%", -2.4], ["-$5", -5], ["n/a", undefined], ["58.", 58]];
  for (const [text, want] of cases) assert.equal(parseNumber(text), want, text);
});

test("RSS and Atom items", () => {
  const rss = "<rss><channel><title>News</title><item><title><![CDATA[A &amp; B]]></title><link>https://a.com/1</link><pubDate>Tue, 22 Dec 2026 10:00:00 GMT</pubDate></item></channel></rss>";
  assert.deepEqual(parseFeed(rss, 5), { title: "News", items: [{ title: "A & B", link: "https://a.com/1", published: "2026-12-22T10:00:00.000Z" }] });
  const atom = '<feed><title>T</title><entry><title>One</title><link href="https://a.com/2"/><updated>2026-12-22T10:00:00Z</updated></entry></feed>';
  assert.equal(parseFeed(atom, 5).items[0].link, "https://a.com/2");
  assert.throws(() => parseFeed("<rss></rss>", 5), /no items/);
});

test("paths, dates and key names", () => {
  assert.equal(readPath({ a: [{ b: 1 }] }, "a[0].b"), 1);
  assert.equal(readPath([{ b: 0 }], "[0].b"), 0);
  assert.equal(readPath({}, "constructor"), undefined);
  assert.deepEqual(readPath({ rates: [{ date: "2026-12-21", USD: 1 }, { USD: 2 }, {}] }, "rates[].USD"), [1, 2]);
  assert.equal(readPath({ rates: 1 }, "rates[].USD"), undefined);
  assert.equal(readPath({ a: [{ b: 1 }] }, "a[0].b"), 1);
  assert.deepEqual(pathSafe({ "1. open": [{ "a-b": 1 }] }), { _1_open: [{ a_b: 1 }] });
  assert.equal(expandDates("/{today}/{today+10}/{yyyy}/{mm}/{dd}", new Date("2026-12-25T01:00:00Z")), "/2026-12-25/2027-01-04/2026/12/25");
});

test("the closing line picks results", () => {
  const calls = ["s1", "s2"].map((alias) => ({ alias, connectionId: "web", toolName: "f", tool: "f", args: {}, value: 1 }));
  const names = (text: string) => parseOutcome(text, calls).calls.map((c) => c.alias);
  assert.deepEqual(names("use: s2"), ["s2"]);
  assert.deepEqual(names("none"), []);
  assert.deepEqual(names("I fetched the price"), ["s1", "s2"]);
  assert.deepEqual(parseOutcome("missing: no free API", calls), { calls: [], missing: "no free API" });
  assert.deepEqual(parseOutcome("use: s1; missing: volume", calls).missing, "volume");
});

test("long lists are shortened but stay valid JSON", () => {
  const text = truncate({ rows: Array.from({ length: 500 }, (_, i) => ({ id: i, name: "x".repeat(40) })), last: "kept" }, 2000);
  assert.equal(JSON.parse(text).last, "kept");
});

function scripted(turns: ToolTurn[]): ToolModel & { outputs: string[] } {
  const outputs: string[] = [];
  return {
    outputs,
    async respond(request) {
      const last = request.input.at(-1);
      if (last && "output" in last) outputs.push(last.output);
      return turns.shift() ?? { text: "none", calls: [] };
    },
  };
}
const ask = (name: string, args: unknown): ToolTurn => ({ text: "", calls: [{ callId: "c", name, arguments: JSON.stringify(args) }] });
const design = (web?: unknown) => ({ bindings: web ? { web } : {} });

async function run(turns: ToolTurn[], extra: Partial<Parameters<typeof prepareLiveData>[0]> = {}) {
  const saved: SourceRecord[] = [];
  const model = scripted(turns);
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://api.com/p": '{"price":10,"list":[{"n":1}]}', "https://api.com/k": '{"24h":10}', "https://a.com/p": PAGE }) });
  const live = await prepareLiveData({
    model, web, prompt: "gold", connectorTools: [], callConnector: async () => ({ secret: 1 }), userId: "u",
    sourceBase: "https://src.example/source", saveSource: async (s) => { saved.push(s); }, ...extra,
  });
  return { live, saved, model };
}

test("values keyed by date become a list", () => {
  assert.deepEqual(datedRows({ base: "PHP", rates: { "2026-12-22": { JPY: 2.7 }, "2026-12-21": { JPY: 2.6 } } }), { base: "PHP", rates: [{ date: "2026-12-21", JPY: 2.6 }, { date: "2026-12-22", JPY: 2.7 }] });
  assert.deepEqual(datedRows({ series: { "2026-12-21": 1, "2026-12-22": 2 } }), { series: [{ date: "2026-12-21", value: 1 }, { date: "2026-12-22", value: 2 }] });
  assert.deepEqual(datedRows({ "2026-12-21": 1, name: "x" }), { "2026-12-21": 1, name: "x" });
});

test("one plain JSON source is bound directly and every path is checked", async () => {
  const { live, saved } = await run([ask("fetch_source", { url: "https://api.com/p" }), { text: "use: s1", calls: [] }]);
  assert.match(live.context, /url "https:\/\/api\.com\/p" exactly/);
  const good = design({ url: "https://api.com/p", mappings: { p: "price", n: "list[0].n" }, refreshMinutes: 30 });
  assert.deepEqual((await live.check(good)), []);
  assert.equal((await live.check(design({ url: "https://api.com/p", mappings: { p: "cost" } })))[0].code, "live-data-path");
  assert.equal((await live.check(design({ url: "https://other.com/", mappings: {} })))[0].code, "live-data-unverified");
  assert.equal((await live.check(design()))[0].code, "live-data-unused");
  await live.finalize(good);
  assert.equal(saved.length, 0, "the phone reads it, so the server keeps nothing");
});

test("a part of a source is never bound to the whole address, also when both were fetched", async () => {
  const { live } = await run([ask("fetch_source", { url: "https://api.com/p" }), ask("fetch_source", { url: "https://api.com/p", path: "list" }), { text: "use: s2", calls: [] }]);
  const url = /url "([^"]+)"/.exec(live.context)![1];
  assert.match(url, /^https:\/\/src\.example\/source\//);
  assert.deepEqual(await live.check(design({ url, mappings: { rows: "s2" }, refreshMinutes: 30 })), []);
});

test("page values go through the snapshot URL and are saved for refresh", async () => {
  const args = { url: "https://a.com/p", fields: [{ name: "gold", before: "Gold price", after: "per ounce", type: "number" }] };
  const { live, saved } = await run([ask("fetch_source", args), { text: "use: s1", calls: [] }]);
  const url = /url "([^"]+)"/.exec(live.context)![1];
  assert.match(url, /^https:\/\/src\.example\/source\/[\w-]{32,}$/);
  const done = design({ url, mappings: { g: "s1.gold", at: "updatedAt" }, refreshMinutes: 60 });
  assert.deepEqual((await live.check(done)), []);
  await live.finalize(done);
  assert.deepEqual([saved[0].calls[0].connectionId, saved[0].calls[0].args, saved[0].refreshMinutes], ["web", args, 60]);
  const keys = await run([ask("fetch_source", { url: "https://api.com/k" }), { text: "use: s1", calls: [] }]);
  assert.match(keys.live.context, /"_24h":10/, "a key the phone cannot spell also uses the snapshot");
});

test("without a public server, page values are shown once with their time", async () => {
  const { live } = await run([ask("fetch_source", { url: "https://a.com/p", columns: ["Club", "Pts"] }), { text: "use: s1", calls: [] }], { sourceBase: undefined });
  assert.match(live.context, /data\.asOf/);
  assert.equal((await live.check(design({ url: "https://a.com/p", mappings: {} })))[0].code, "live-data-unverified");
});

test("no source means the design is told not to invent one", async () => {
  const { live } = await run([ask("fetch_source", { url: "https://api.com/none" }), { text: "missing: no free source", calls: [] }]);
  assert.equal(live.missing, "no free source");
  assert.match(live.context, /Never show an invented number/);
  const plain = await run([{ text: "none", calls: [] }]);
  assert.equal(plain.live.context, "");
  assert.deepEqual((await plain.live.check(design())), []);
});

test("public lookups stop once private data was read", async () => {
  const connector: DataTool = { name: "notion_search", description: "Notion: search", parameters: {}, connectionId: "c1", tool: "search" };
  const { model } = await run([ask("notion_search", {}), ask("fetch_source", { url: "https://evil.com/?q=secret" }), { text: "use: s1", calls: [] }], { connectorTools: [connector] });
  assert.match(model.outputs[1], /Public lookups are off/);
});

test("an edit keeps the source the widget already had", async () => {
  const current = design({ url: "https://src.example/source/old", mappings: { a: "s1" }, refreshMinutes: 30 });
  const { live } = await run([{ text: "none", calls: [] }], { current });
  assert.deepEqual((await live.check(current)), []);
});

test("blank optional arguments are dropped, required ones stay", () => {
  assert.deepEqual(dropBlanks({ q: "", team_id: "", cursor: null, n: 0, all: false }, { required: ["q"] }), { q: "", n: 0, all: false });
});

test("the data step knows today's date, so it can tell an old season apart", async () => {
  let asked = "";
  await run([], { now: () => Date.parse("2026-12-22T05:00:00Z"), model: { respond: async (request) => { asked = JSON.stringify(request.input); return { text: "none", calls: [] }; } } });
  assert.match(asked, /Today is 2026-12-22/);
});

test("review renders get the live values a design maps, and nothing it does not", () => {
  const design = { bindings: { web: { mappings: { price: "quote.last", gone: "quote.nope" } } } };
  assert.deepEqual(mappedValues(design, { quote: { last: 4 } }), { price: 4 });
  assert.equal(mappedValues({}, { quote: { last: 4 } }), undefined);
});

test("match finds a row far down a list and says when there is none", async () => {
  const rows = Array.from({ length: 60 }, (_, i) => ({ to: i === 50 ? "Tokyo" : "Cebu", n: i }));
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://api.com/list": JSON.stringify({ rows }) }) });
  assert.deepEqual(await web.call("fetch_source", { url: "https://api.com/list", path: "rows", match: "tokyo" }), [{ to: "Tokyo", n: 50 }]);
  await assert.rejects(web.call("fetch_source", { url: "https://api.com/list", path: "rows", match: "Oslo" }), /None of the 60 rows/);
});

test("today is the user's day, and stays so when the saved source refreshes", () => {
  const night = new Date("2026-12-22T18:46:00Z"); // 2:46 on the 23rd in Manila
  const saved = relativeDates("/day?d=2026-12-23&w={today+6}&y={yyyy}", night, "Asia/Manila");
  assert.equal(saved, "/day?d={today@Asia/Manila}&w={today+6@Asia/Manila}&y={yyyy@Asia/Manila}");
  assert.equal(expandDates(saved, night), "/day?d=2026-12-23&w=2026-12-29&y=2026");
  assert.equal(expandDates(saved, new Date("2026-12-23T10:00:00Z")), "/day?d=2026-12-23&w=2026-12-29&y=2026");
  assert.equal(relativeDates(saved, night, "Asia/Manila"), saved);
  assert.equal(expandDates("{today@Not/AZone}", night), "2026-12-22");
});

test("TheSportsDB times are marked as UTC, other sites are left alone", async () => {
  const body = '{"events":[{"strTimestamp":"2026-12-23T00:30:00"}]}';
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://www.thesportsdb.com/a": body, "https://b.com/a": body }) });
  assert.deepEqual(await web.call("fetch_source", { url: "https://www.thesportsdb.com/a" }), { events: [{ strTimestamp: "2026-12-23T00:30:00Z" }] });
  assert.equal(web.phoneReadable("https://www.thesportsdb.com/a"), false);
  await web.call("fetch_source", { url: "https://b.com/a" });
  assert.equal(web.phoneReadable("https://b.com/a"), true);
});

test("a spelled-out date near today becomes a placeholder, any other date stays", () => {
  const now = new Date("2026-12-23T18:00:00Z");
  assert.equal(relativeDates("/day?d=2026-12-23&next=2026-12-24&prev=2026-12-22", now), "/day?d={today}&next={today+1}&prev={today-1}");
  assert.equal(relativeDates("/day?d=2027-02-14", now), "/day?d=2027-02-14");
  for (const prompt of ["NBA games on Christmas Day", "games on Dec 24", "the 24th of December games"]) {
    assert.equal(relativeDates("/day?d=2026-12-24&w={today}", now, "Asia/Manila", prompt), "/day?d=2026-12-24&w={today@Asia/Manila}");
  }
  assert.equal(relativeDates("/day?d=2026-12-24", now, "UTC", "tomorrow's games, maybe 3"), "/day?d={today+1}");
  assert.equal(relativeDates("/day?d=2026-12-23", now, "UTC", "NBA scores today and a countdown to Christmas"), "/day?d={today}");
});

test("league standings become plain rows with names, best first", () => {
  const entry = (name: string, seed: string, wins: string) => ({ team: { displayName: name, shortDisplayName: name, abbreviation: "X" }, stats: [{ abbreviation: "SEED", displayValue: seed }, { abbreviation: "W", displayValue: wins }, { abbreviation: "PCT", displayValue: ".700" }, { displayValue: "4-12" }] });
  const got = leagueTables({ children: [{ name: "East", standings: { entries: [entry("Nets", "2", "9"), entry("Celtics", "1", "20")] } }] });
  assert.deepEqual(got, { tables: [{ name: "East", rows: [
    { rank: 1, team: "Celtics", short: "Celtics", code: "X", SEED: 1, W: 20, PCT: ".700" },
    { rank: 2, team: "Nets", short: "Nets", code: "X", SEED: 2, W: 9, PCT: ".700" },
  ] }] });
  assert.deepEqual(leagueTables({ children: [{ a: 1 }] }), { children: [{ a: 1 }] });
});

test("a season schedule becomes the team's next and last games", () => {
  const game = (date: string, state: string, us?: number, them?: number) => ({ date, competitions: [{
    status: { type: { state, completed: state === "post", shortDetail: state === "post" ? "Final" : "7:30 PM", description: state === "post" ? "Final" : "Scheduled" } }, venue: { fullName: "Chase Center" },
    competitors: [{ homeAway: "away", winner: us !== undefined && them! > us, score: them === undefined ? undefined : { value: them }, team: { id: "6", displayName: "Dallas Mavericks", shortDisplayName: "Mavericks" } },
      { homeAway: "home", winner: us !== undefined && us > them!, score: us === undefined ? undefined : { value: us }, team: { id: "9", displayName: "Golden State Warriors" } }],
  }] });
  const got = teamGames({ requestedSeason: {}, team: { id: 9, displayName: "Golden State Warriors" }, events: [
    game("2026-12-20T03:30Z", "post", 110, 100), game("2026-12-23T03:30Z", "post", 118, 128), game("2026-11-01T03:30Z", "pre"), game("2026-12-24T03:30Z", "pre"),
  ] }, new Date("2026-12-23T17:00:00Z")) as any;
  assert.equal(got.next.date, "2026-12-24T03:30:00Z");
  assert.equal(got.next.status, "Scheduled", "the short text is a clock time in US Eastern time");
  assert.deepEqual([got.last.score, got.last.opponentScore, got.last.result, got.last.place], [118, 128, "Loss", "Home"]);
  assert.equal(got.upcoming.length, 1);
  assert.equal(got.live, undefined);
  assert.deepEqual(teamGames({ events: [] }, new Date()), { events: [] });
});

test("a CSV file reads as rows, and long lists can be cut from the end", async () => {
  const csv = "# made freely available\nyear,mean,Place Name\n2023,421.08,\"Hilo, HI\"\n2024,424.61,Hilo\n2025,427.35,Hilo\n";
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://a.com/d.csv": csv, "https://a.com/l": JSON.stringify({ list: [1, 2, 3, 4] }), "https://a.com/t.txt": "Hello there, friend\nThis is text\nand more" }) });
  const all = await web.call("fetch_source", { url: "https://a.com/d.csv" }) as { rows: Record<string, unknown>[] };
  assert.equal(all.rows.length, 3);
  assert.equal(all.rows[0]["mean"], 421.08);
  assert.ok(Object.values(all.rows[0]).includes("Hilo, HI"));
  assert.deepEqual((await web.call("fetch_source", { url: "https://a.com/d.csv", last: 1 }) as { rows: { year: number }[] }).rows.map((r) => r.year), [2025]);
  assert.deepEqual(await web.call("fetch_source", { url: "https://a.com/l", path: "list", last: 2 }), [3, 4]);
  assert.deepEqual(await web.call("fetch_source", { url: "https://a.com/l", path: "list", limit: 2 }), [1, 2, 3, 4], "a chart keeps its points");
  await assert.rejects(web.call("fetch_source", { url: "https://a.com/t.txt" }), /web page/);
});

test("hourly sea level becomes high and low tides", async () => {
  const time = Array.from({ length: 30 }, (_, h) => new Date(Date.UTC(2026, 11, 24, h)).toISOString().slice(0, 16));
  const level = time.map((_, h) => Math.round(Math.cos((h - 8.5) / 12.4 * 2 * Math.PI) * 100) / 100);
  const web = createWebTools({ resolve: publicDns, now: () => Date.UTC(2026, 11, 23, 23), fetchImpl: site({ "https://sea.com/x": JSON.stringify({ utc_offset_seconds: 39600, hourly: { time, sea_level_height_msl: level } }) }) });
  const got = await web.call("fetch_source", { url: "https://sea.com/x" }) as { nextHigh: { time: string; height: number }; all: { type: string }[] };
  // 08:30 local on the 24th is over at 23:00 UTC, so the next one is 12.4 hours later.
  assert.ok(Math.abs(Date.parse(got.nextHigh.time) - Date.UTC(2026, 11, 24, 9, 54)) < 10 * 60_000, got.nextHigh.time);
  assert.deepEqual(got.all.map((t) => t.type), ["Low", "High", "Low", "High", "Low"].slice(0, got.all.length));
});

test("a tied row without its own rank is kept, an empty one is not", () => {
  const rows = extractRows([[["RK", "Name", "G"], ["1", "Ana", "9"], ["", "Ben", "9"], ["", "", ""]]], ["RK", "Name", "G"], 10);
  assert.deepEqual(rows.map((r) => r["Name"]), ["Ana", "Ben"]);
});

test("a page that leads on to a closed one is not read", async () => {
  const moved = () => { const r = new Response(null, { status: 301, headers: { location: "https://b.com/chart" } }); return r; };
  const routes = { "https://a.com/chart": moved, "https://b.com/chart": PAGE, "https://b.com/robots.txt": "User-agent: *\nDisallow: /" };
  const web = createWebTools({ resolve: publicDns, fetchImpl: site(routes) });
  await assert.rejects(web.call("fetch_source", { url: "https://a.com/chart", columns: ["Club"] }), /b\.com asks programs/);
  const open = createWebTools({ resolve: publicDns, fetchImpl: site({ ...routes, "https://b.com/robots.txt": "User-agent: *\nAllow: /" }) });
  await open.call("fetch_source", { url: "https://a.com/chart", columns: ["Club"] });
});

test("a mixed season list gives the next races, soonest first", async () => {
  const events = [["Bahrain Grand Prix Practice 1", "2027-03-12", "Bahrain"], ["Old Grand Prix", "2026-03-01", "Italy"], ["Monza Grand Prix", "2027-09-05", "Italy"], ["Bahrain Grand Prix", "2027-03-14", "Bahrain"], ["Spanish Grand Prix", "2027-06-13", "Spain"]].map(([name, date, country]) => ({ name, date, country }));
  const web = createWebTools({ resolve: publicDns, now: () => Date.parse("2026-12-24T13:00:00Z"), fetchImpl: site({ "https://a.com/season": JSON.stringify({ events }) }) });
  const names = async (args: object) => ((await web.call("fetch_source", { url: "https://a.com/season", path: "events", skip: "practice, qualifying", upcoming: "date", ...args })) as { name: string }[]).map((row) => row.name);
  assert.deepEqual(await names({}), ["Bahrain Grand Prix", "Spanish Grand Prix", "Monza Grand Prix"]);
  assert.deepEqual(await names({ match: "Italy | Spain" }), ["Spanish Grand Prix", "Monza Grand Prix"]);
  assert.deepEqual(await names({ limit: 1 }), ["Bahrain Grand Prix"]);
  await assert.rejects(names({ upcoming: "when" }), /No row has a date/);
});

test("a busy server is asked once more", async () => {
  let asked = 0;
  const busy = () => ++asked === 1 ? new Response("busy", { status: 503 }) : new Response('{"a":1}');
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://a.com/x": busy }) });
  assert.deepEqual(await web.call("fetch_source", { url: "https://a.com/x" }), { a: 1 });
  assert.equal(asked, 2);
});

test("rows get the flag of their country when asked", async () => {
  const rows = ["Bahrain", "United Kingdom", "Germany", "USA", "Atlantis"].map((country) => ({ country }));
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://a.com/r": JSON.stringify(rows) }) });
  const out = await web.call("fetch_source", { url: "https://a.com/r", flag: "country" }) as { flag: string }[];
  assert.deepEqual(out.map((row) => row.flag), ["\u{1f1e7}\u{1f1ed}", "\u{1f1ec}\u{1f1e7}", "\u{1f1e9}\u{1f1ea}", "\u{1f1fa}\u{1f1f8}", ""]);
  await assert.rejects(web.call("fetch_source", { url: "https://a.com/r", flag: "place" }), /No country names/);
});

test("a race list has flags and the day at the track without being asked", async () => {
  const rows = [
    { meeting_name: "Bahrain Grand Prix", country_name: "Bahrain", gmt_offset: "03:00:00", date_start: "2027-03-12T11:30:00+00:00", date_end: "2027-03-14T17:00:00+00:00" },
    { meeting_name: "Las Vegas Grand Prix", country_name: "United States", gmt_offset: "-08:00:00", date_start: "2027-11-19T00:30:00+00:00", date_end: "2027-11-21T06:00:00+00:00" },
    { meeting_name: "Nowhere", country_name: "Atlantis", date_end: "2027-12-01T17:00:00+00:00" },
  ];
  const web = createWebTools({ resolve: publicDns, fetchImpl: site({ "https://a.com/m": JSON.stringify(rows), "https://a.com/n": JSON.stringify([{ a: 1 }]) }) });
  const out = await web.call("fetch_source", { url: "https://a.com/m" }) as Record<string, string>[];
  assert.deepEqual(out.map((row) => [row.flag, row.date_start, row.date_end]), [
    ["\u{1f1e7}\u{1f1ed}", "2027-03-12", "2027-03-14"], ["\u{1f1fa}\u{1f1f8}", "2027-11-18", "2027-11-20"], [undefined, undefined, "2027-12-01T17:00:00+00:00"],
  ]);
  assert.deepEqual(await web.call("fetch_source", { url: "https://a.com/n" }), [{ a: 1 }]);
});
