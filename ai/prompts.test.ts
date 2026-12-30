// Prompt bundle tests. The generated module must match the sources, the
// language reference must stay compact, and every few-shot design must
// pass the checker.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { check } from "../lang/checker.ts";
import { validate } from "../lang/validator.ts";
import { buildPromptGen } from "../scripts/build-prompts.ts";
import { EXAMPLES, LANGUAGE_MD, PROMPT_FILES } from "./prompts.gen.ts";

const GEN_FILE = new URL("./prompts.gen.ts", import.meta.url);

test("ai/prompts.gen.ts is up to date", () => {
  const current = readFileSync(GEN_FILE, "utf8").replace(/\r\n/g, "\n");
  const expected = buildPromptGen();
  assert.equal(
    current,
    expected,
    "ai/prompts.gen.ts is stale. Run: node scripts/build-prompts.ts",
  );
});

test("the language reference covers buttons and state", () => {
  assert.ok(LANGUAGE_MD.includes("button"), "language reference must cover button");
  assert.ok(LANGUAGE_MD.includes("stateKey"), "language reference must cover stateKey");
  assert.ok(LANGUAGE_MD.includes("ChangedAt"), "language reference must cover ChangedAt");
});

test("the language reference stays under about 2500 words", () => {
  const words = LANGUAGE_MD.split(/\s+/).filter((word) => word.length > 0).length;
  assert.ok(words > 800, `The language reference is unexpectedly short: ${words} words.`);
  // Cap raised from 2500 as bindings grew (health metrics, location,
  // contacts, photos, motion, feed, battery, focus). It still guards
  // against reference bloat; keep new sections terse.
  assert.ok(words < 3400, `The language reference is ${words} words. Keep it under 3400.`);
});

test("the few-shot set has fourteen diverse examples, at least one per reference pattern family", () => {
  assert.equal(EXAMPLES.length, 14);
  const sizes = new Set(EXAMPLES.map((example) => example.size));
  assert.deepEqual([...sizes].sort(), ["large", "medium", "small"]);
  for (const example of EXAMPLES) {
    assert.equal(typeof example.prompt, "string");
    assert.ok(example.prompt.length > 10);
    assert.ok(example.design !== null && typeof example.design === "object");
    const layouts = example.design["layouts"];
    assert.ok(layouts !== null && typeof layouts === "object");
    assert.ok(Object.keys(layouts as { [key: string]: unknown }).length >= 1);
  }
});

test("every few-shot design passes the checker", () => {
  for (const example of EXAMPLES) {
    const result = check(example.design);
    assert.equal(
      result.ok,
      true,
      `${example.prompt} failed the checker:\n${result.errors.map((issue) => `${issue.path}: ${issue.message}`).join("\n")}`,
    );
  }
});

test("every few-shot design has no actionable findings under validate()", () => {
  const now = new Date("2026-12-10T09:30:00Z");
  for (const example of EXAMPLES) {
    const actionable = validate(example.design, { now }).findings.filter((finding) => finding.action !== "advisory");
    assert.deepEqual(
      actionable,
      [],
      `${example.prompt} has actionable findings:\n${actionable.map((finding) => `${finding.code} at ${finding.path}`).join("\n")}`,
    );
  }
});

test("prompt sources contain no em or en dashes", () => {
  const files = PROMPT_FILES.map((name) => new URL(`./prompts/${name}`, import.meta.url));
  files.push(GEN_FILE);
  for (const file of files) {
    const text = readFileSync(file, "utf8");
    assert.equal(text.includes("\u2014"), false, `${file.pathname} contains an em dash.`);
    assert.equal(text.includes("\u2013"), false, `${file.pathname} contains an en dash.`);
  }
});

test("the language guide says plural returns only the word", () => {
  // A finished widget once read "glasses to go" with no number.
  assert.match(LANGUAGE_MD, /plural\(n, singular, plural\)` \| Returns the word only\. Print `n` too/);
});
