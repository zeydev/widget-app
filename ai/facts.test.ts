import assert from "node:assert/strict";
import { test } from "node:test";
import { phoneFieldProblem, PHONE_SOURCES } from "../lang/capabilities.ts";
import { bindingIssues, fixedPlaceIssues, homeText, rawDateIssues, shiftedTimeIssues, weatherFollowIssues } from "./live-data.ts";
import { onlyAdds } from "./invented.ts";
import { emptyNote, withoutTraps } from "./web/tools.ts";
import { repairLabel } from "./generate.ts";
import { gatherData, plainNeed, takeSay, todayText, unitsText, type DataTool } from "./agent.ts";
import { factProblems, factUseIssues, parseFacts, parseNote, readRef, type Fact } from "./facts.ts";
import { LANGUAGE_MD } from "./prompts.gen.ts";
import type { ToolTurn } from "./providers/muse.ts";

test("phone facts must be real phone fields", () => {
  for (const good of ["weather.temp", "weather.hourly[0].temp", "health.steps", "calendar.next.title"]) assert.equal(phoneFieldProblem(good), undefined, good);
  assert.match(phoneFieldProblem("weather.hourly.rain")!, /only: hour, temp, symbol/);
  assert.match(phoneFieldProblem("weather.humidity")!, /not on the phone/);
  assert.match(phoneFieldProblem("stocks.aapl")!, /not a phone source/);
});

test("phone facts may list several real fields for one need", () => {
  const good = "date.weekdayName, date.day, date.monthName, date.year";
  assert.equal(phoneFieldProblem(good), undefined);
  assert.equal(phoneFieldProblem("date.weekdayName and date.day"), undefined);
  assert.match(phoneFieldProblem("date.weekdayName, date.nope")!, /not on the phone/);
  assert.equal(phoneFieldProblem("weather.temp and humidity") !== undefined, true);
  assert.deepEqual(factProblems([{ need: "today's weekday and date", from: "phone", ref: good }], [], "Show today's weekday and date on a calendar page."), []);
  const roots = factUseIssues({}, [{ need: "day and battery", from: "phone", ref: "date.day, battery.level" }]);
  assert.equal(roots.length, 1);
  assert.match(roots[0].message, /battery\.\*/);
});

test("an empty list for today is an answer, not a missing source", () => {
  const none = { count: 0, features: [] };
  assert.equal(factProblems([{ need: "strongest today", from: "live", ref: "s1.features[0].properties.mag" }], [{ ...call, value: none }], "x").length, 0);
  assert.equal(factProblems([{ need: "x", from: "live", ref: "s1.nothing[0].mag" }], [{ ...call, value: none }], "x").length, 1);
  const url = "https://a.com/x", design = (path: string) => ({ bindings: { web: { url, mappings: { mag: path } } } });
  assert.deepEqual(bindingIssues(design("features[0].properties.mag"), { url, value: none, allowed: "" }), []);
  assert.equal(bindingIssues(design("rows[0].mag"), { url, value: none, allowed: "" }).length, 1);
  assert.match(emptyNote(none), /None so far today/);
  assert.equal(emptyNote({ features: [{ mag: 5 }], alerts: [] }), "");
  assert.equal(emptyNote({ rate: 5 }), "");
});

test("a field that reads as a wrong previous close never reaches the designer", () => {
  assert.deepEqual(withoutTraps({ meta: { price: 342, chartPreviousClose: 326 }, rows: [{ close: 1 }] }), { meta: { price: 342 }, rows: [{ close: 1 }] });
});

test("a place's own clock time is not shifted again", () => {
  const design = (value: string) => ({ layouts: { medium: { type: "text", value } } });
  const zoned = design('{{ dateFormat(web.sunrise, "HH:mm", "Atlantic/Reykjavik") }}');
  assert.equal(shiftedTimeIssues(zoned, { sunrise: "2026-12-24T11:22" })[0].code, "time-shifted");
  assert.deepEqual(shiftedTimeIssues(zoned, { sunrise: "2026-12-24T11:22:00Z" }), []);
  assert.deepEqual(shiftedTimeIssues(design('{{ dateFormat(web.sunrise, "HH:mm") }}'), { sunrise: "2026-12-24T11:22" }), []);
  assert.equal(shiftedTimeIssues(design('{{ dateFormat(item.dep, "HH:mm", "Europe/Zurich") }}'), { rows: [{ dep: "2026-12-24T09:32" }] }).length, 1);
});

test("an added photo leaves nothing to clear away", () => {
  for (const said of ["photo of the beach", "add ticks I can tap", "ok add my steps", "make it bigger", "add a photo of tulips"]) assert.ok(onlyAdds(said), said);
  for (const said of ["only the evening one", "use todoist instead", "just the number, huge", "add todoist instead of notion", "remove the weather again", "a photo, no text", "swap to Reykjavik"]) assert.ok(!onlyAdds(said), said);
});

test("a date is written the way people do", () => {
  const design = (value: string) => ({ version: 1, name: "R", bindings: { web: { url: "https://a.com/x", mappings: { date: "date" } } }, layouts: { small: { type: "text", value, font: { size: 11 }, color: "#000000" } } });
  assert.equal(rawDateIssues("usd to php", design("{{ web.date }}"), { date: "2026-12-23" })[0].code, "raw-date");
  assert.deepEqual(rawDateIssues("usd to php", design('{{ dateFormat(web.date, "MMM d") }}'), { date: "2026-12-23" }), []);
  assert.equal(rawDateIssues("high tide", design("{{ web.date }}"), { date: "America/Los_Angeles" })[0].code, "raw-zone");
  assert.deepEqual(rawDateIssues("a clock with the ISO date", design("{{ web.date }}"), { date: "2026-12-23" }), []);
});

test("every catalog field is documented for the designer", () => {
  for (const [root, source] of Object.entries(PHONE_SOURCES)) {
    for (const field of source.fields) assert.ok(LANGUAGE_MD.includes(`${root}.${field}`), `${root}.${field} is not in language.md`);
  }
});

const call = { alias: "s1", connectionId: "web", toolName: "f", tool: "f", args: {}, value: { price: 10, rows: [{ Team: "UP" }] } };
const problem = (from: Fact["from"], ref: string, prompt = "8 glasses of water") => factProblems([{ need: "x", from, ref }], [call], prompt)[0]?.problem;

test("each origin is checked", () => {
  assert.equal(problem("live", "s1.price"), undefined);
  assert.equal(problem("live", "s1.rows[].Team"), undefined);
  assert.equal(problem("live", "s1.price and s1.rows[].Team"), undefined);
  assert.match(problem("live", "s1.price, s1.cost")!, /Nothing at "cost"/);
  assert.match(problem("live", "s1.cost")!, /Nothing at "cost"/);
  assert.match(problem("live", "s4.price")!, /names no fetched result/);
  assert.equal(problem("user", "8 glasses"), undefined);
  assert.match(problem("user", "10 glasses")!, /did not say 10/);
  assert.match(problem("written", "about 40% rain")!, /Numbers/);
  const page = (ref: string, read?: string) => factProblems([{ need: "x", from: "page", ref }], [call], "is it open", read)[0]?.problem;
  assert.equal(page("Mon to Fri 08:00 to 16:30 Europe/London", "Trading runs from 8.00am until 4:30pm"), undefined);
  assert.match(page("Mon to Fri 08:00 to 17:15 Europe/London", "Trading runs from 8.00am until 4:30pm")!, /says 17, 15/);
  assert.match(factProblems([{ need: "distance today", from: "page", ref: "0.979 AU" }], [call], "how far is mars", "0.979 AU")[0].problem, /changes from day to day/);
  assert.equal(factProblems([{ need: "opens today", from: "page", ref: "9.30 am to 4.30 pm" }], [call], "is it open now", "9.30 am to 4.30 pm").length, 0);
  assert.match(page("08:00 to 16:30")!, /No page was read/);
  assert.equal(problem("missing", "nobody publishes it"), undefined);
  assert.equal(readRef([{ a: 1 }], "a"), 1);
  assert.equal(parseFacts({ facts: "no" }), undefined);
  assert.deepEqual(parseFacts({ facts: [{ need: "a", from: "nowhere", ref: "" }, null] }), []);
});

const tool: DataTool = { name: "fetch_source", description: "Test: x", parameters: {}, connectionId: "web", tool: "fetch_source", web: true };
const turnOf = (...calls: [string, unknown][]): ToolTurn => ({ text: "", calls: calls.map(([name, args], i) => ({ callId: `c${i}`, name, arguments: JSON.stringify(args) })) });

async function gather(turns: ToolTurn[], callTool: (args: Record<string, unknown>) => Promise<unknown> = async () => ({ price: 10 })) {
  const outputs: string[] = [];
  let used = 0;
  const result = await gatherData({
    tools: [tool], prompt: "gold price", call: (_, args) => callTool(args),
    model: { respond: async (request) => {
      outputs.length = 0;
      outputs.push(...request.input.flatMap((item) => "output" in item ? [item.output] : []));
      used++;
      return turns.shift() ?? { text: "none", calls: [] };
    } },
  });
  return { result, outputs, used };
}

test("a wrong source is sent back with the reason, then fixed", async () => {
  const { result, outputs } = await gather([
    turnOf(["finish_data", { facts: [{ need: "rain", from: "phone", ref: "weather.hourly.rain" }] }]),
    turnOf(["fetch_source", { url: "a" }]),
    turnOf(["finish_data", { facts: [{ need: "rain", from: "live", ref: "s1.price" }] }]),
  ]);
  assert.match(outputs[0], /rain: weather\.hourly\.rain is not on the phone/);
  assert.deepEqual(result.calls.map((c) => c.alias), ["s1"]);
  assert.equal(result.facts?.[0].from, "live");
});

test("a source that is never fixed becomes missing", async () => {
  const bad = () => turnOf(["finish_data", { facts: [{ need: "rain", from: "phone", ref: "weather.rain" }] }]);
  const { result, used } = await gather([bad(), bad(), bad()]);
  assert.equal(used, 3);
  assert.equal(result.missing, "rain");
});

test("lookups in one turn run together and keep their order", async () => {
  let open = 0, most = 0;
  const { result, outputs } = await gather([
    turnOf(["fetch_source", { url: "slow" }], ["fetch_source", { url: "fast" }]),
    turnOf(["fetch_source", { url: "fast" }]),
    turnOf(["finish_data", { facts: [{ need: "a", from: "live", ref: "s1.url" }, { need: "b", from: "live", ref: "s2.url" }] }]),
  ], async (args) => {
    most = Math.max(most, ++open);
    await new Promise((resolve) => setTimeout(resolve, args["url"] === "slow" ? 20 : 1));
    open--;
    return { url: args["url"] };
  });
  assert.equal(most, 2);
  assert.deepEqual(result.calls.map((c) => (c.value as { url: string }).url), ["slow", "fast"]);
  assert.match(outputs[2], /Already tried/);
});

test("a listed fact must be used by the design", () => {
  const facts: Fact[] = [{ need: "steps", from: "phone", ref: "health.steps" }, { need: "lift", from: "tap", ref: "lift" }];
  assert.deepEqual(factUseIssues({ layouts: { small: { type: "text", value: "hi" } } }, facts).map((i) => i.code), ["fact-unused", "fact-unused"]);
  assert.deepEqual(factUseIssues({ layouts: { small: { type: "button", value: "{{ state.lift + health.steps }}" } } }, facts), []);
});

test("today is the user's day", () => {
  const now = new Date("2026-12-22T23:40:00Z");
  assert.equal(todayText(now, "Asia/Manila"), "Today is 2026-12-23 (Wednesday), 07:40 in Asia/Manila.");
});

test("the step line is the model's own and never reaches a lookup", () => {
  const args: Record<string, unknown> = { say: "The phone has no rain chance, so I check a forecast.", url: "u" };
  assert.equal(takeSay(args), "The phone has no rain chance, so I check a forecast");
  assert.deepEqual(args, { url: "u" });
  for (const bad of ["", "calling fetch_source", "see https://x.y", "x".repeat(150)]) assert.equal(takeSay({ say: bad }), undefined, bad);
});

test("a repair step names the real problem", () => {
  const label = (...codes: string[]) => repairLabel(codes.map((code) => ({ path: "", code, message: "" })));
  assert.equal(label("contrast-low"), "Making faint text easier to read");
  assert.equal(label("contrast-low", "invented-fact"), "Replacing facts that have no real source");
  assert.equal(label("fixed-place"), "Fixing which place it uses");
  assert.equal(label("limit-nodes"), "Fixing a mistake in the design");
});

test("a note to the user is one plain sentence", () => {
  assert.equal(parseNote({ note: "Kraken did not answer,  so this uses CoinGecko" }), "Kraken did not answer, so this uses CoinGecko.");
  for (const bad of ["", "see https://x.y", "Dates are stored in UTC; show them converted", "The previous source URL is gone", "uses s1.price instead", 4, "x".repeat(201)]) assert.equal(parseNote({ note: bad }), undefined, String(bad));
});

test("missing facts read as plain words, and units fit the place", () => {
  assert.equal(plainNeed("Philippines score from a fetch_source result, and confirmation this is the game"), "Philippines score");
  assert.equal(plainNeed("Linear issues assigned to me"), "Linear issues assigned to me");
  assert.match(unitsText("Asia/Manila"), /Celsius/);
  assert.match(unitsText("America/Chicago"), /Fahrenheit/);
  assert.match(unitsText("America/Toronto"), /Celsius/);
});

test("weather follows the user only when they ask", () => {
  const fixed = { bindings: { weather: {} } };
  const following = { bindings: { weather: { followsLocation: true }, location: {} } };
  const codes = (prompt: string, design: unknown, current?: unknown) => weatherFollowIssues(prompt, design, current).map((issue) => issue.code);
  assert.deepEqual(codes("Weather today", fixed), []);
  assert.deepEqual(codes("Weather where I am", following), ["follow-not-asked"]);
  assert.deepEqual(codes("Yeah make it follow me", fixed, fixed), ["follow-missing"]);
  assert.deepEqual(codes("Weather at my current location", following), []);
  assert.deepEqual(codes("Make the text bigger", following, following), []);
  assert.deepEqual(codes("Stop following me, use Paris", fixed, following), []);
  assert.deepEqual(codes("Bitcoin price, follow the market", { bindings: {} }), []);
});

test("where I am follows the phone, not a guessed city", () => {
  const sun = { bindings: { sun: { lat: 14.6, lon: 121 } } };
  const codes = (prompt: string, design: unknown) => fixedPlaceIssues(prompt, design).map((issue) => issue.code);
  assert.deepEqual(codes("Sunrise and sunset times where I am", sun), ["fixed-place"]);
  assert.deepEqual(codes("Sunset where I\u2019m", sun), ["fixed-place"]);
  assert.deepEqual(codes("Weather where I am", { bindings: { weather: {} } }), []);
  assert.deepEqual(codes("Sunrise where I am", { bindings: { ...sun.bindings, location: {} } }), []);
  assert.deepEqual(codes("Sunrise in Paris", sun), []);
  assert.deepEqual(codes("Coffee near me", { bindings: {} }), []);
  assert.match(homeText("Asia/Manila"), /location\.place : "Manila"/);
});

test("the designer knows the user's city", () => {
  assert.match(homeText("Asia/Manila"), /for Manila.*Celsius/);
  assert.match(homeText("America/New_York"), /for New York.*Fahrenheit/);
  assert.equal(homeText("UTC"), "");
  assert.equal(homeText("Etc/GMT+8"), "");
  assert.equal(homeText(undefined), "");
});

test("a source's own \"seconds ago\" is refused, because it goes stale", () => {
  const url = "https://example.com/gold";
  const codes = (value: string) => bindingIssues({ bindings: { web: { url, mappings: { at: "at" } } } }, { url, value: { at: value }, allowed: "" }).map((i) => i.code);
  assert.deepEqual(codes("a few seconds ago"), ["live-data-stale"]);
  assert.deepEqual(codes("2026-12-22T22:40:00Z"), []);
});

test("amounts for more people follow from the ones on the page", () => {
  const page = (ref: string) => factProblems([{ need: "flour", from: "page", ref }], [], "for 8 people", "200 g flour, 1 1/2 tsp salt, 3 eggs")[0]?.problem;
  assert.equal(page("flour 400 g (200 x 2 = 400)"), undefined);
  assert.equal(page("salt 3 tsp (1 1/2 x 2 = 3)"), undefined);
  assert.equal(page("2 eggs (3 x 0.5 = 2)"), undefined);
  const half = (ref: string) => factProblems([{ need: "soy sauce", from: "page", ref }], [], "adobo", "\u00bd cup soy sauce, 1\u00bc cups water")[0]?.problem;
  assert.equal(half("1/2 cup"), undefined);
  assert.equal(half("1 cup (1/2 x 2 = 1)"), undefined);
  assert.equal(half("\u00bd cup"), undefined);
  assert.match(page("flour 900 g (200 x 2 = 900)")!, /900/);
  assert.match(page("flour 700 g (350 x 2 = 700)")!, /350/);
  assert.match(page("flour 400 g")!, /400/);
});

test("a date the user gave may be written in any normal form", () => {
  const now = new Date("2026-12-31T09:00:00Z");
  const problem = (prompt: string, ref: string) => factProblems([{ need: "countdown", from: "user", ref }], [], prompt, "", now)[0]?.problem;
  const flight = "Countdown to my flight to Tokyo on January 14 at 10:25 in the morning";
  for (const ref of ["January 14, 2027 at 10:25", "2027-01-14T10:25:00", "2027-01-14T10:25:00+08:00", "2027-01-14"]) assert.equal(problem(flight, ref), undefined, ref);
  assert.equal(problem("Dinner on March 3 at 7 pm", "2027-03-03T19:00"), undefined);
  assert.equal(problem("Days until 5/6/2027", "2027-06-05"), undefined);
  assert.equal(problem("Countdown to Christmas", "2027-12-25T00:00:00"), undefined);
  // A part they never gave is still made up.
  assert.match(problem(flight, "2027-02-14T10:25:00")!, /did not say 02/);
  assert.match(problem(flight, "2027-01-15T10:25:00")!, /did not say 15/);
  assert.match(problem(flight, "2027-01-14T11:40:00")!, /did not say 11, 40/);
  assert.match(problem(flight, "2031-01-14")!, /did not say 2031/);
  assert.match(problem("Countdown to my exam", "2027-01-14")!, /did not say 2027, 01, 14/);
  assert.match(problem("Drink water", "2000 ml")!, /did not say 2000/);
});

test("one fact may name several phone fields, and every one is still checked", () => {
  for (const good of ["countdown.days, countdown.hours, countdown.minutes", "countdown.days, hours, minutes, targetLabel; next January 14 is January 14, 2027", "countdown: days, hours", "countdown.days, countdown.isPast (target 2027-01-14 10:25)", "countdown.days, countdown.isPast to 2027-01-14 10:25 Asia/Manila", "weather.hourly[0].temp and weather.temp"]) assert.equal(problem("phone", good), undefined, good);
  assert.match(problem("phone", "weather.temp, rain chance")!, /not on the phone/);
  assert.match(problem("phone", "health.steps, health.mood")!, /not on the phone/);
  assert.match(problem("phone", "")!, /not a phone source/);
});
