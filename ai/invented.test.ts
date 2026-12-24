import assert from "node:assert/strict";
import { test } from "node:test";
import { finishedText, inventedFacts, parseVerdict, shownText } from "./invented.ts";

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
