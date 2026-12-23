import assert from "node:assert/strict";
import { test } from "node:test";
import { inventedFacts, parseVerdict, shownText } from "./invented.ts";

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
  assert.equal(parseVerdict("leftover: humidity in the small print")[0].code, "leftover");
  const issues = parseVerdict("invented: 70% rain at 1 PM in data.hours\n- invented: Sample hourly");
  assert.equal(issues.length, 2);
  assert.equal(issues[0].code, "invented-fact");
});

test("an unreachable checker does not block the widget", async () => {
  const model = { respond: () => Promise.reject(new Error("down")) };
  assert.deepEqual(await inventedFacts({ model, prompt: "x", context: "", design }), []);
});
