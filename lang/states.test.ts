import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { buildContext } from "./context.ts";
import { renderWidget } from "./render.ts";
import { moments } from "./states.ts";
import { validate } from "./validator.ts";

const now = new Date("2026-12-10T09:30:00Z");
const design = (children: unknown[], more: object = {}): Record<string, unknown> => ({ version: 1, name: "Test", palette: { ink: "#111111" }, layouts: { small: { type: "vstack", children } }, ...more });
const text = (value: string): object => ({ type: "text", value, font: { size: 20 }, color: "ink" });
const words = (value: unknown): string => renderWidget(value as never, "small", { ctx: buildContext(value, { now }), dark: false, scale: 1 }).replace(/<[^>]*>/g, " ");
const seen = (value: unknown): Record<string, string> => Object.fromEntries(moments(value, now).map((moment) => [moment.label, words(moment.design)]));

test("a counter is shown part way and at its own goal", () => {
  const shown = seen(design([text("{{ state.cups == null ? 0 : state.cups }} of 8 cups"), text("{{ (state.cups == null ? 0 : state.cups) >= 8 ? \"Done\" : \"Go on\" }}"), { type: "button", label: "Add", action: "increment", stateKey: "cups" }]));
  assert.match(shown["after some taps, 90 minutes after the last one"], /3 of 8 cups\s+Go on/);
  assert.match(shown["everything done, 90 minutes after the last tap"], /8 of 8 cups\s+Done/);
});

test("a goal kept in data counts too, in steps of the button", () => {
  const shown = seen(design([text("{{ state.saved == null ? 0 : state.saved }}"), text("{{ state.saved >= data.goal ? \"Yes\" : \"No\" }}"), { type: "button", label: "Add", action: "increment", stateKey: "saved", amount: 50 }], { data: { goal: 2000 } }));
  assert.match(shown["after some taps, 90 minutes after the last one"], /800\s+No/);
  assert.match(shown["everything done, 90 minutes after the last tap"], /2000\s+Yes/);
});

test("half the toggles are on, then all of them", () => {
  const rows = ["a", "b"].flatMap((key) => [text(`{{ state.${key} ? "${key} yes" : "${key} no" }}`), { type: "button", label: "Tap", action: "toggle", stateKey: key }]);
  const shown = seen(design(rows));
  assert.match(shown["after some taps, 90 minutes after the last one"], /a yes[\s\S]*b no/);
  assert.match(shown["everything done, 90 minutes after the last tap"], /a yes[\s\S]*b yes/);
});

test("a number the count is multiplied by is a unit, not a goal", () => {
  const shown = seen(design([text("{{ (state.cups == null ? 0 : state.cups) * 250 }} ml, {{ state.cups == null ? 0 : state.cups }} of 8"), { type: "button", label: "Add", action: "increment", stateKey: "cups" }]));
  assert.match(shown["everything done, 90 minutes after the last tap"], /2000 ml, 8 of 8/);
});

test("a design that counts from the tap is seen soon after it and a day later", () => {
  const left = "25 + minutesUntil(state.focusChangedAt)";
  const shown = seen(design([text(`{{ state.focus ? (${left} > 0 ? ${left} : "Over") : "Ready" }}`), { type: "button", label: "Start", action: "toggle", stateKey: "focus" }]));
  assert.deepEqual(Object.keys(shown), ["10 minutes after the last tap", "a day after the last tap"]);
  assert.match(shown["10 minutes after the last tap"], /\b15\b/);
  assert.match(shown["a day after the last tap"], /Over/);
});

test("the hours in a clock are not the goal of its counter", () => {
  const shown = seen(design([text("{{ state.fed == null ? 0 : state.fed }} feeds, {{ state.fed == null ? 0 : floor((0 - minutesUntil(state.fedChangedAt)) / 60) % 24 }} h"), { type: "button", label: "Fed", action: "increment", stateKey: "fed" }]));
  assert.match(shown["a day after the last tap"], /12 feeds/);
});

test("a date is moved wherever it is written", () => {
  const shown = seen(design([text("{{ daysUntil(\"2027-03-14\") }} days")]));
  assert.match(shown["the day after the date"], /-1 days/);
  assert.match(shown["one day before the date"], /\b1 days/);
});

test("a schedule of several dates is left alone, and so is a widget that never changes", () => {
  assert.deepEqual(moments(design([text("{{ daysUntil(\"2027-03-14\") }} {{ daysUntil(\"2027-04-14\") }}")]), now), []);
  assert.deepEqual(moments(design([text("Hello")]), now), []);
  assert.deepEqual(moments(null, now), []);
});

test("symbol names and the design it was given stay as they are", () => {
  const original = design([{ type: "symbol", name: "calendar.circle.fill", size: 20, color: "ink" }, text("{{ calendar.hasAccess ? calendar.todayCount : \"--\" }}")], { bindings: { calendar: { calendarID: "all", lookaheadDays: 7 } } });
  const before = JSON.stringify(original);
  const all = moments(original, now);
  assert.deepEqual(all.map((moment) => moment.label), ["a busy calendar", "an empty calendar"]);
  for (const moment of all) assert.ok(JSON.stringify(moment.design).includes('"calendar.circle.fill"'));
  assert.equal(JSON.stringify(original), before);
});

test("no example design becomes invalid at another moment", () => {
  const folder = new URL("./examples/", import.meta.url);
  let count = 0;
  for (const file of readdirSync(folder).filter((name) => name.endsWith(".json") && name !== "index.json")) {
    const example = JSON.parse(readFileSync(new URL(file, folder), "utf8"));
    if (!validate(example, { now }).ok) continue;
    for (const moment of moments(example, now)) {
      count++;
      assert.deepEqual(validate(moment.design, { now }).errors, [], `${file}, ${moment.label}`);
    }
  }
  assert.ok(count > 0);
});

test("review a checklist at the number of reachable rows even without a numeric goal",()=>{
  for(const [count,items,goal] of [[7,"data.steps",7],[5,"reverse(data.steps)",5],[25,"data.steps",20]] as const){
    const input=design([
      text("{{ state.rounds }} completed"),
      {type:"foreach",items,child:{...text("{{ item }}"),if:"index < state.rounds"}},
      {type:"button",label:"Next",action:"increment",stateKey:"rounds"}
    ],{data:{steps:Array.from({length:count},(_,i)=>"Task "+(i+1))}});
    const final=seen(input)["everything done, 90 minutes after the last tap"];
    assert(final.includes(goal+" completed"),final);
    assert(final.includes("Task "+goal),final);
    assert(!final.includes("Task "+(goal+1)),final);
  }
});
