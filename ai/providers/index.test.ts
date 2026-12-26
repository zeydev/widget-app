// Provider selector tests. No CLI process starts: construction only.

import assert from "node:assert/strict";
import { test } from "node:test";
import {
  bridgeDefaultModel,
  createProviderForSelector,
  defaultModelGroups,
  liveModelGroups,
  optionDescriptorsFor,
  parseSelector,
  selectorLabel,
} from "./index.ts";

test("parseSelector routes each prefix", () => {
  assert.deepEqual(parseSelector("proxy:muse-ember-1.1"), { kind: "proxy", model: "muse-ember-1.1" });
  assert.deepEqual(parseSelector("opencode:opencode-go/muse-ember-1.1#max"), {
    kind: "opencode",
    model: "opencode-go/muse-ember-1.1#max",
  });
  assert.deepEqual(parseSelector("claude:opus#high"), { kind: "claude", model: "opus#high" });
  assert.deepEqual(parseSelector("codex:gpt-5.6-sol"), { kind: "codex", model: "gpt-5.6-sol" });
  assert.deepEqual(parseSelector("fake"), { kind: "opencode", model: "fake" });
});

test("plain model ids stay OpenCode selectors", () => {
  assert.deepEqual(parseSelector("opencode-go/deepseek-v4.1-flash#max"), {
    kind: "opencode",
    model: "opencode-go/deepseek-v4.1-flash#max",
  });
});

test("selectorLabel round-trips", () => {
  assert.equal(selectorLabel("proxy:muse-ember-1.1"), "proxy:muse-ember-1.1");
  assert.equal(selectorLabel("claude:opus#high"), "claude:opus#high");
});

test("default groups cover proxy, opencode, claude, codex", () => {
  const groups = defaultModelGroups();
  assert.deepEqual(groups.map((g) => g.kind), ["proxy", "opencode", "claude", "codex"]);
  for (const group of groups) assert.ok(group.models.length > 0, group.kind);
  assert.ok(groups[0].models.includes("muse-ember-1.1"));
});

test("createProviderForSelector constructs every kind without starting processes", () => {
  assert.equal(createProviderForSelector("proxy:muse-ember-1.1").name, "cliproxy");
  assert.equal(createProviderForSelector("opencode:opencode-go/muse-ember-1.1#max").name, "opencode-cli");
  assert.equal(createProviderForSelector("claude:sonnet").name, "claude-cli");
  assert.equal(createProviderForSelector("codex:gpt-5.6-sol").name, "codex-cli");
});

test("bridge default is the proxy Ember model", () => {
  assert.equal(bridgeDefaultModel(), "proxy:muse-ember-1.1");
});

test("every grouped model exposes reasoning effort descriptors", () => {
  for (const group of defaultModelGroups()) {
    assert.ok(group.optionDescriptors, group.kind);
    for (const model of group.models) {
      const descriptors = group.optionDescriptors[model];
      assert.ok(descriptors && descriptors.length > 0, `${group.kind}:${model}`);
      const effort = descriptors[0];
      assert.equal(effort.id, "reasoningEffort");
      assert.equal(effort.type, "select");
      assert.equal(effort.role, "reasoning");
      assert.ok(effort.options.length >= 2, `${group.kind}:${model}`);
      assert.equal(
        effort.options.filter((option) => option.isDefault).length,
        1,
        `${group.kind}:${model}`,
      );
      assert.equal(effort.currentValue, effort.options.find((option) => option.isDefault)?.id);
    }
  }
});

test("codex catalog matches codex debug models", () => {
  const astra = optionDescriptorsFor("codex:gpt-6.3-astra")[0];
  assert.deepEqual(
    astra.options.map((option) => option.id),
    ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"],
  );
  assert.equal(astra.currentValue, "low");

  const luna = optionDescriptorsFor("codex:gpt-5.6-luna")[0];
  assert.deepEqual(luna.options.map((option) => option.id), ["low", "medium", "high", "xhigh", "max"]);
  assert.equal(luna.currentValue, "medium");
});

test("proxy and opencode descriptors reuse their backend catalogs", () => {
  const ember = optionDescriptorsFor("proxy:muse-ember-1.1#max")[0];
  assert.ok(ember.options.some((option) => option.id === "max"));
  assert.ok(ember.options.some((option) => option.id === "none"));

  const proxyOpus = optionDescriptorsFor("proxy:claude-opus-4-7")[0];
  assert.deepEqual(proxyOpus.options.map((option) => option.id), ["low", "medium", "high", "xhigh", "max"]);

  const opencode = optionDescriptorsFor("opencode:opencode-go/claude-haiku-5-5")[0];
  assert.ok(opencode.options.length >= 2);
});

test("every grouped model exposes reasoning effort descriptors", () => {
  for (const group of defaultModelGroups()) {
    assert.ok(group.optionDescriptors, group.kind);
    for (const model of group.models) {
      const descriptors = group.optionDescriptors[model];
      assert.ok(descriptors && descriptors.length > 0, `${group.kind}:${model}`);
      const effort = descriptors[0];
      assert.equal(effort.id, "reasoningEffort");
      assert.equal(effort.type, "select");
      assert.equal(effort.role, "reasoning");
      assert.ok(effort.options.length >= 2, `${group.kind}:${model}`);
      assert.equal(
        effort.options.filter((option) => option.isDefault).length,
        1,
        `${group.kind}:${model}`,
      );
      assert.equal(effort.currentValue, effort.options.find((option) => option.isDefault)?.id);
    }
  }
});

test("codex catalog matches codex debug models", () => {
  const astra = optionDescriptorsFor("codex:gpt-6.3-astra")[0];
  assert.deepEqual(
    astra.options.map((option) => option.id),
    ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"],
  );
  assert.equal(astra.currentValue, "low");

  const luna = optionDescriptorsFor("codex:gpt-5.6-luna")[0];
  assert.deepEqual(luna.options.map((option) => option.id), ["low", "medium", "high", "xhigh", "max"]);
  assert.equal(luna.currentValue, "medium");
});

test("proxy and opencode descriptors reuse their backend catalogs", () => {
  const ember = optionDescriptorsFor("proxy:muse-ember-1.1#max")[0];
  assert.ok(ember.options.some((option) => option.id === "max"));
  assert.ok(ember.options.some((option) => option.id === "none"));

  const proxyOpus = optionDescriptorsFor("proxy:claude-opus-4-7")[0];
  assert.deepEqual(proxyOpus.options.map((option) => option.id), ["low", "medium", "high", "xhigh", "max"]);

  const opencode = optionDescriptorsFor("opencode:opencode-go/claude-haiku-5-5")[0];
  assert.ok(opencode.options.length >= 2);
});

test("every grouped model exposes reasoning effort descriptors", () => {
  for (const group of defaultModelGroups()) {
    assert.ok(group.optionDescriptors, group.kind);
    for (const model of group.models) {
      const descriptors = group.optionDescriptors[model];
      assert.ok(descriptors, `${group.kind}:${model}`);
      const effort = descriptors.find((d) => d.id === "reasoningEffort" && d.type === "select");
      assert.ok(effort, `${group.kind}:${model} needs an effort descriptor`);
      const options = (effort as { options: { id: string; isDefault?: boolean }[] }).options;
      assert.ok(options.length >= 2, `${group.kind}:${model} needs multiple levels`);
      assert.equal(options.filter((o) => o.isDefault).length, 1, `${group.kind}:${model} needs one default`);
      assert.ok(options.every((o) => o.id.length > 0 && o.id !== "default"));
    }
  }
});

test("known catalogs match the live providers", () => {
  // codex debug models (2026-12): gpt-6.3-astra takes persistent, default low.
  const astra = optionDescriptorsFor("codex:gpt-6.3-astra");
  const astraEffort = astra.find((d) => d.type === "select") as { options: { id: string; isDefault?: boolean }[] };
  assert.deepEqual(astraEffort.options.map((o) => o.id), ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"]);
  assert.equal(astraEffort.options.find((o) => o.isDefault)?.id, "low");

  // gpt-5.6-luna caps at max, default medium.
  const luna = optionDescriptorsFor("codex:gpt-5.6-luna")[0] as { options: { id: string; isDefault?: boolean }[] };
  assert.deepEqual(luna.options.map((o) => o.id), ["low", "medium", "high", "xhigh", "max"]);
  assert.equal(luna.options.find((o) => o.isDefault)?.id, "medium");

  // Muse aliases take the generic ladder at high; opus caps xhigh to max.
  const opus = optionDescriptorsFor("claude:opus")[0] as { options: { id: string; isDefault?: boolean }[] };
  assert.deepEqual(opus.options.map((o) => o.id), ["low", "medium", "high", "xhigh", "max"]);
  assert.equal(opus.options.find((o) => o.isDefault)?.id, "high");

  // Proxy Ember exposes the measured ladder, default max.
  const ember = optionDescriptorsFor("proxy:muse-ember-1.1")[0] as { options: { id: string; isDefault?: boolean }[] };
  assert.deepEqual(ember.options.map((o) => o.id), ["none", "minimal", "low", "medium", "high", "xhigh", "max"]);
  assert.equal(ember.options.find((o) => o.isDefault)?.id, "max");

  // Proxy unknown models fall back to the generic ladder.
  const fallback = optionDescriptorsFor("proxy:deepseek-v4.1-flash")[0];
  assert.equal(fallback.type, "select");
});

test("every grouped model exposes effort options with one default", () => {
  for (const group of defaultModelGroups()) {
    assert.ok(group.optionDescriptors, group.kind);
    for (const model of group.models) {
      const descriptors = group.optionDescriptors[model];
      assert.ok(descriptors !== undefined && descriptors.length > 0, `${group.kind}:${model}`);
      const descriptor = descriptors[0];
      assert.equal(descriptor.type, "select");
      assert.equal(descriptor.role, "reasoning");
      assert.ok(descriptor.options.length >= 2, `${group.kind}:${model}`);
      assert.equal(descriptor.options.filter((o) => o.isDefault).length, 1, `${group.kind}:${model}`);
      assert.ok(descriptor.options.some((o) => o.id === descriptor.currentValue), `${group.kind}:${model}`);
    }
  }
});

test("codex descriptors carry live levels and defaults", () => {
  const descriptor = optionDescriptorsFor("codex:gpt-6.3-astra")[0];
  assert.deepEqual(
    descriptor.options.map((o) => o.id),
    ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"],
  );
  assert.equal(descriptor.currentValue, "low");
  assert.equal(optionDescriptorsFor("codex:gpt-5.6-luna")[0].currentValue, "medium");
});

test("proxy descriptors reuse codex and claude catalogs", () => {
  assert.equal(optionDescriptorsFor("proxy:gpt-6.3-astra")[0].options.length, 7);
  const opus = optionDescriptorsFor("proxy:claude-opus-4-7")[0];
  assert.deepEqual(opus.options.map((o) => o.id), ["low", "medium", "high", "xhigh", "max"]);
  assert.equal(optionDescriptorsFor("proxy:muse-ember-1.1")[0].currentValue, "max");
  assert.ok(optionDescriptorsFor("proxy:muse-ember-1.1")[0].options.some((o) => o.id === "max"));
});

test("claude and opencode descriptors expose their level sets", () => {
  assert.deepEqual(
    optionDescriptorsFor("claude:sonnet")[0].options.map((o) => o.id),
    ["low", "medium", "high", "xhigh", "max"],
  );
  const opencode = optionDescriptorsFor("opencode:opencode-go/muse-ember-1.1#max")[0];
  assert.ok(opencode.options.some((o) => o.id === "max"));
  // Bare "fake" has no colon, so parseSelector treats it as an OpenCode
  // selector (legacy behavior) and gets the generic ladder. The prefixed
  // form is the test provider and carries no effort options.
  assert.equal(optionDescriptorsFor("fake")[0].options.length, 5);
  assert.deepEqual(optionDescriptorsFor("fake:dummy"), []);
});

test("live groups list new proxy models and fall back when the proxy is down", async () => {
  const { fetchProxyModels } = await import("./proxy.ts");
  const reply = (async () => Response.json({ data: [
    { id: "claude-opus-9" }, { id: "muse-ember-1.1" }, { id: "go/muse-ember-1.1" },
    { id: "go/muse-next-2" }, { id: "gpt-image-2" },
  ] })) as typeof fetch;
  const groups = await liveModelGroups(() => fetchProxyModels({ fetchImpl: reply }));
  assert.deepEqual(groups[0].models, ["muse-ember-1.1", "claude-opus-9", "go/muse-next-2"]);
  assert.ok(groups[0].optionDescriptors?.["go/muse-next-2"][0].options.some((o) => o.id === "minimal"));
  assert.equal(groups[1].kind, "opencode");

  const down = (async () => { throw new Error("refused"); }) as typeof fetch;
  assert.deepEqual(await liveModelGroups(() => fetchProxyModels({ fetchImpl: down })), defaultModelGroups());
});

test("the bridge offers Vercel DeepSeek and only image-capable transports review renders", () => {
  const id = "vercel/deepseek/deepseek-v4.1-flash-1214#max";
  assert.ok(defaultModelGroups().some(group => group.kind === "opencode" && group.models.includes(id)));
  for (const selector of ["opencode:" + id, "claude:sonnet", "codex:gpt-5.6-sol"]) {
    assert.equal(createProviderForSelector(selector).supportsImages, false);
  }
  assert.notEqual(createProviderForSelector("proxy:muse-ember-1.1#max").supportsImages, false);
});
