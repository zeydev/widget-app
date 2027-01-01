import assert from "node:assert/strict";
import { test } from "node:test";
import { literalCard, finishedText, inventedFacts, parseVerdict, shownText } from "./invented.ts";

const design = {
  data: { hours: [{ hour: "1 PM", rain: 70 }] },
  bindings: { weather: { place: "Manila" } },
  layouts: { small: { type: "vstack", children: [{ type: "text", value: "{{ weather.temp }}" }, { type: "text", value: "Sample hourly" }] } },
};

test("the checker sees typed data, text and live fields", () => {
  const lines = shownText(design).join("\n");
  for (const part of ["\"rain\":70", "Sample hourly", "{{ weather.temp }}", "Manila"]) assert.ok(lines.includes(part), part);
});

test("a verdict becomes repair issues, and ok becomes none", () => {
  assert.deepEqual(parseVerdict("ok"), []);
  assert.equal(parseVerdict("lost: light minutes, web.s1")[0].code, "dropped-fact");
  assert.equal(parseVerdict("leftover: humidity in the small print")[0].code, "leftover");
  const issues = parseVerdict("invented: 70% rain at 1 PM in data.hours\n- invented: Sample hourly");
  assert.equal(issues.length, 2);
  assert.equal(issues[0].code, "invented-fact");
});

test("an unreachable checker does not block the widget", async () => {
  const model = { respond: () => Promise.reject(new Error("down")) };
  assert.deepEqual(await inventedFacts({ model, prompt: "x", context: "", design }), []);
});

test("the finished text is read with the real values in it", () => {
  const widget = {
    bindings: { web: { url: "https://x.test", refreshMinutes: 30, mappings: { poles: "p", next: "n" } } },
    layouts: { small: { type: "vstack", children: [{ type: "text", value: "{{ web.poles }} poles" }, { type: "text", value: "in {{ web.next }} h" }] } },
  };
  const text = finishedText(widget, { web: { poles: "0+3+1" }, now: new Date("2026-12-24T00:00:00Z") });
  assert.match(text, /0\+3\+1 poles/);
  assert.match(text, /^in\s+h$/m);
  assert.match(text, /built from vstack, text/);
  assert.equal(parseVerdict('unfinished: "in h" has no number')[0].code, "unfinished-text");
});

test("chart claims follow the data and rendering, independent of JSON field order", () => {
  const rows = [["Tue", 19], null, ["Thu", 0], { when: "Fri", value: 8 }];
  const chart = { values: "data.rows", style: "line", detail: "fine", type: "bars" };
  const hidden = { type: "ring", progress: "data.done/5", if: "data.done > 0" };
  const widget = (node: object, done = 0) => ({
    data: { rows, done },
    layouts: { small: { type: "vstack", children: [node, hidden] } },
  });
  const expected = finishedText(widget(chart));
  assert.match(expected, /built from vstack, bars\)/);
  assert.match(expected, /chart of data.rows: 3 readings, 1 gap\)/);
  assert.equal(finishedText(widget({ type:"bars", values:"data.rows", detail:"fine", style:"line" })), expected);
  assert.match(finishedText(widget(chart, 3)), /built from vstack, bars, ring/);
  assert.doesNotMatch(finishedText(widget({ ...chart, if: "false" })), /bars|ring|chart of/);
  assert.match(shownText(widget(chart)).join("\n"), /line of data.rows/);
  assert.notDeepEqual(shownText(widget(chart)), shownText(widget({...chart, values:"reverse(data.rows)"})));
  assert.deepEqual(shownText(widget(chart)), shownText(widget({...chart, frame:{width:120}})));
});

test("a change in collection capacity or progress reaches the existing fact check", () => {
  const claims = (cells: number, progress: string) => shownText({
    layouts: { small: { type:"meter", cells, progress } },
  }).join("\n");
  assert.match(claims(8,"data.read/8"), /meter \(8 cells\) data.read\/8/);
  assert.notEqual(claims(8,"data.read/8"), claims(12,"data.read/8"));
  assert.notEqual(claims(8,"data.read/8"), claims(8,"data.read/12"));
  assert.doesNotMatch(claims(1,"data.read/8"), /cells/);
});

test("a static card separates design name, style, symbols and literal copy in every size", () => {
  const prompt = "Make a static midnight blue card with large cream text Hello Sill and a small gold star. Name it Welcome. No live data.";
  const input = { mode: "create", prompt, sizes: ["medium", "small"] };
  const card = literalCard(input)!;
  const text = { type: "text", value: "Hello Sill", font: { size: 28 } };
  const star = { type: "symbol", name: "star.fill", color: "accent" };
  const layout = { type: "vstack", children: [text, star] };
  const good = { name: "Welcome", palette: { accent: "#D9A84E" }, layouts: { medium: layout, small: layout } };
  assert.deepEqual(card.check(good), []);
  const evidence = shownText(good).join("\\n");
  for (const detail of ["layouts.medium", "star.fill", "#D9A84E", '"size":28']) assert.ok(evidence.includes(detail));
  for (const children of [[text], [star], [star, { ...text, value: "large cream text" }]]) {
    const issues = card.check({ ...good, layouts: { medium: layout, small: { ...layout, children } } });
    assert.deepEqual(issues.map(i => i.path), ["$.layouts.small"]);
  }
  assert.equal(card.check({ ...good, bindings: { weather: {} } })[0].code, "invented-fact");
  assert.equal(literalCard({ ...input, mode: "edit" }), undefined);
  for (const replacement of ["weather today", "Hello and a drawing", "Hello with a button", "a chart"]) {
    assert.equal(literalCard({ ...input, prompt: prompt.replace("Hello Sill", replacement) }), undefined);
  }
});
