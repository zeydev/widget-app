// Streaming partial JSON tests. Every example is truncated at many cut
// points and the parser must never throw. Most cut points should recover
// an object so the live preview has something to draw.

import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { test } from "node:test";
import { parsePartialJson } from "./partial-json.ts";

const EXAMPLES = new URL("../lang/examples/", import.meta.url);

function exampleTexts(): string[] {
  return readdirSync(EXAMPLES)
    .filter((name) => name.endsWith(".json") && name !== "index.json")
    .map((name) => JSON.stringify(JSON.parse(readFileSync(new URL(name, EXAMPLES), "utf8")), null, 2));
}

test("parsePartialJson recovers objects from every example truncation", () => {
  const texts = exampleTexts();
  assert.ok(texts.length >= 18, `Expected at least 18 examples, found ${texts.length}.`);

  let total = 0;
  let objects = 0;
  for (const text of texts) {
    const step = Math.max(1, Math.floor(text.length / 160));
    for (let cut = 1; cut <= text.length; cut += step) {
      const slice = text.slice(0, cut);
      let value: unknown;
      assert.doesNotThrow(() => {
        value = parsePartialJson(slice);
      }, `Threw on a cut at ${cut} of ${text.length}`);
      total++;
      if (value !== undefined) {
        objects++;
        assert.equal(typeof value, "object");
        assert.notEqual(value, null);
      }
    }
  }
  const ratio = objects / total;
  assert.ok(ratio > 0.9, `Only ${(ratio * 100).toFixed(1)}% of cut points recovered an object.`);
});

test("parsePartialJson handles early truncations character by character", () => {
  const text = exampleTexts()[0];
  for (let cut = 1; cut < Math.min(500, text.length); cut++) {
    assert.doesNotThrow(() => parsePartialJson(text.slice(0, cut)));
  }
});

test("parsePartialJson closes strings, arrays, and objects", () => {
  assert.deepEqual(parsePartialJson('{"a": [1, 2'), { a: [1, 2] });
  assert.deepEqual(parsePartialJson('{"a": "he'), { a: "he" });
  assert.deepEqual(parsePartialJson('{"a": {"b": true'), { a: { b: true } });
  assert.deepEqual(parsePartialJson('{"a": 12'), { a: 12 });
});

test("parsePartialJson drops an incomplete key or value", () => {
  assert.deepEqual(parsePartialJson('{"a": 1, "b'), { a: 1 });
  assert.deepEqual(parsePartialJson('{"a": 1, "b":'), { a: 1 });
  assert.deepEqual(parsePartialJson('{"a": 1, "b": tru'), { a: 1 });
  assert.deepEqual(parsePartialJson('{"a": 1, "b": -'), { a: 1 });
  assert.deepEqual(parsePartialJson('{"a": 1,'), { a: 1 });
  assert.deepEqual(parsePartialJson('{"a": "x\\'), { a: "x" });
});

test("parsePartialJson ignores prose and fences and returns undefined without an object", () => {
  assert.deepEqual(parsePartialJson('Here you go:\n```json\n{"a": 1}\n```'), { a: 1 });
  assert.equal(parsePartialJson("no object here"), undefined);
  assert.equal(parsePartialJson(""), undefined);
  assert.equal(parsePartialJson("   "), undefined);
});
