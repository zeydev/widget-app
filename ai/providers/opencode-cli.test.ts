// Model selector parsing for the opencode CLI provider. No network.

import assert from "node:assert/strict";
import { test } from "node:test";
import { DEFAULT_MODEL, parseModelSelector } from "./opencode-cli.ts";

test("parseModelSelector splits provider, model and variant", () => {
  assert.deepEqual(parseModelSelector("ember-go/muse-ember-1.1-free#max"), {
    providerID: "ember-go",
    id: "muse-ember-1.1-free",
    variant: "max",
  });
  assert.deepEqual(parseModelSelector("opencode-go/deepseek-v4.1-flash"), {
    providerID: "opencode-go",
    id: "deepseek-v4.1-flash",
  });
  assert.deepEqual(parseModelSelector("openrouter/anthropic/claude-sonnet-5.5#high"), {
    providerID: "openrouter",
    id: "anthropic/claude-sonnet-5.5",
    variant: "high",
  });
});

test("parseModelSelector rejects malformed selectors", () => {
  assert.throws(() => parseModelSelector("no-slash"));
  assert.throws(() => parseModelSelector("/model-only"));
  assert.throws(() => parseModelSelector("provider/"));
  assert.throws(() => parseModelSelector("provider/model#"));
  assert.throws(() => parseModelSelector("provider/#max"));
});

test("the default model is Ember with the max variant", () => {
  const parsed = parseModelSelector(DEFAULT_MODEL);
  assert.equal(parsed.providerID, "ember-go");
  assert.equal(parsed.id, "muse-ember-1.1-free");
  assert.equal(parsed.variant, "max");
});
