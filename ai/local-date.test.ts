import assert from "node:assert/strict";
import { test } from "node:test";
import { gatherData } from "./agent.ts";

async function missingSource(need: string, prompt: string) {
  let turns = 0;
  const result = await gatherData({
    prompt, canAsk: true,
    tools: [{ name: "lookup", description: "Lookup", parameters: {}, connectionId: "test", tool: "lookup" }],
    call: async () => assert.fail("Unexpected lookup"),
    model: { respond: async () => {
      turns++;
      const facts = [{ need, from: "missing", ref: "no source" }];
      return { text: "", calls: [{ callId: "f", name: "finish_data", arguments: JSON.stringify({ facts }) }] };
    } },
  });
  return { result, turns };
}

test("local calendar components never require a live source or an extra turn", async () => {
  for (const need of ["weekday and date", "today's date", "current month and year", "local day of the week"]) {
    const { result, turns } = await missingSource(need, "Minimal calendar. Show the weekday and date in elegant type.");
    assert.equal(turns, 1);
    assert.equal(result.ask, undefined);
    assert.equal(result.missing, undefined);
    assert.deepEqual(result.facts, [{ need, from: "phone", ref: "date.now" }]);
  }
});

test("joined local date fields from the phone pass on the first turn", async () => {
  let turns = 0;
  const ref = "date.weekdayName, date.day, date.monthName, date.year";
  const result = await gatherData({
    prompt: "Show today's weekday and date on a calendar page.", canAsk: true,
    tools: [{ name: "lookup", description: "Lookup", parameters: {}, connectionId: "test", tool: "lookup" }],
    call: async () => assert.fail("Unexpected lookup"),
    model: { respond: async () => {
      turns++;
      return { text: "", calls: [{ callId: "f", name: "finish_data", arguments: JSON.stringify({
        facts: [{ need: "today's date and weekday", from: "phone", ref }],
      }) }] };
    } },
  });
  assert.equal(turns, 1);
  assert.equal(result.ask, undefined);
  assert.equal(result.missing, undefined);
  assert.deepEqual(result.facts, [{ need: "today's date and weekday", from: "phone", ref }]);
});

test("a missing event date, even alongside a weekday, cannot be replaced by today", async () => {
  for (const need of ["date", "weekday and date", "month and year", "release date", "weekday and date of my flight", "day and time of the next game"]) {
    const { result } = await missingSource(need, "When is the next game?");
    assert.ok(result.ask, need);
  }
});
