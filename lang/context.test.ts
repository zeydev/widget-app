import assert from "node:assert/strict";
import { test } from "node:test";
import { buildContext } from "./context.ts";
import { evaluate } from "./expr.ts";

const NOW = new Date("2026-12-10T10:00:00Z");
const CHANGED = new Date("2026-12-10T09:30:00Z");

test("buildContext exposes populated state values", () => {
  const ctx = buildContext({}, {
    now: NOW,
    state: { values: { glasses: 3 }, changedAt: { glasses: CHANGED } },
  });
  assert.equal(evaluate("state.glasses", ctx), 3);
  const at = evaluate("state.glassesChangedAt", ctx);
  assert.ok(at instanceof Date);
  assert.equal((at as Date).getTime(), CHANGED.getTime());
});

test("buildContext derived changedAt wins over a stored value with the same name", () => {
  const ctx = buildContext({}, {
    now: NOW,
    state: {
      values: { glasses: 2, glassesChangedAt: "stored" },
      changedAt: { glasses: CHANGED },
    },
  });
  assert.equal(evaluate("state.glasses", ctx), 2);
  const at = evaluate("state.glassesChangedAt", ctx);
  assert.ok(at instanceof Date);
  assert.equal((at as Date).getTime(), CHANGED.getTime());
});

test("buildContext missing state keys read as null", () => {
  const ctx = buildContext({}, {
    now: NOW,
    state: { values: { glasses: 3 } },
  });
  assert.equal(evaluate("state.missing", ctx), null);
});

test("buildContext exposes water, mindful, and ring goals only when their metric is bound", () => {
  const health = { steps: 4200, waterLiters: 1.5, mindfulMinutes: 12, moveGoal: 500, exerciseGoal: 30, standGoal: 12 };
  const all = buildContext({ bindings: { health: { metrics: ["water", "mindful", "rings"] } } }, { now: NOW, health });
  assert.equal(evaluate("health.waterLiters", all), 1.5);
  assert.equal(evaluate("health.mindfulMinutes", all), 12);
  assert.equal(evaluate("health.moveGoal", all), 500);
  assert.equal(evaluate("health.exerciseGoal", all), 30);
  assert.equal(evaluate("health.standGoal", all), 12);
  assert.equal(evaluate("health.steps", all), null);

  const stepsOnly = buildContext({ bindings: { health: { metrics: ["steps"] } } }, { now: NOW, health });
  assert.equal(evaluate("health.steps", stepsOnly), 4200);
  for (const field of ["waterLiters", "mindfulMinutes", "moveGoal", "exerciseGoal", "standGoal"]) {
    assert.equal(evaluate(`health.${field}`, stepsOnly), null, field);
  }
});

test("buildContext music includes items and latest only when status is ok", () => {
  const items = [
    { title: "Song A", artist: "Artist A", album: "Album A" },
    { title: "Song B" },
  ];
  const ok = buildContext({ bindings: { music: { mode: "recent" } } }, { now: NOW, music: { items, status: "ok" } });
  assert.equal(evaluate("music.status", ok), "ok");
  assert.equal(evaluate("music.latest.title", ok), "Song A");
  assert.equal(evaluate("music.latest.album", ok), "Album A");
  assert.equal(evaluate("music.items[1].title", ok), "Song B");
  assert.equal(evaluate("music.items[1].artist", ok), null);

  const many = Array.from({ length: 14 }, (_, i) => ({ title: `Song ${i}` }));
  const capped = buildContext({ bindings: { music: { mode: "recent" } } }, { now: NOW, music: { items: many, status: "ok" } });
  assert.equal((evaluate("music.items", capped) as unknown[]).length, 10);

  const empty = buildContext({ bindings: { music: { mode: "recent" } } }, { now: NOW, music: { items: [], status: "ok" } });
  assert.deepEqual(evaluate("music.items", empty), []);
  assert.equal(evaluate("music.latest", empty), null);

  for (const status of ["denied", "unavailable"] as const) {
    const ctx = buildContext({ bindings: { music: { mode: "recent" } } }, { now: NOW, music: { items, status } });
    assert.equal(evaluate("music.status", ctx), status);
    assert.equal(evaluate("music.items", ctx), null, status);
    assert.equal(evaluate("music.latest", ctx), null, status);
  }

  const unbound = buildContext({}, { now: NOW, music: { items, status: "ok" } });
  assert.equal(evaluate("music.status", unbound), null);

  const noSnapshot = buildContext({ bindings: { music: { mode: "recent" } } }, { now: NOW });
  assert.equal(evaluate("music.status", noSnapshot), null);
});

test("buildContext screenTime shows minutes only when ok and keeps the label", () => {
  const binding = { bindings: { screenTime: {} } };
  const ok = buildContext(binding, { now: NOW, screenTime: { minutes: 95.7, label: "Social", status: "ok" } });
  assert.equal(evaluate("screenTime.status", ok), "ok");
  assert.equal(evaluate("screenTime.minutes", ok), 95);
  assert.equal(evaluate("screenTime.label", ok), "Social");

  const zero = buildContext(binding, { now: NOW, screenTime: { minutes: 0, status: "ok" } });
  assert.equal(evaluate("screenTime.minutes", zero), 0);
  assert.equal(evaluate("screenTime.label", zero), null);

  for (const status of ["denied", "unavailable"] as const) {
    const ctx = buildContext(binding, { now: NOW, screenTime: { minutes: 40, label: "Games", status } });
    assert.equal(evaluate("screenTime.status", ctx), status);
    assert.equal(evaluate("screenTime.minutes", ctx), null, status);
    assert.equal(evaluate("screenTime.label", ctx), "Games", status);
  }

  const unbound = buildContext({}, { now: NOW, screenTime: { minutes: 40, status: "ok" } });
  assert.equal(evaluate("screenTime.status", unbound), null);

  const noSnapshot = buildContext(binding, { now: NOW });
  assert.equal(evaluate("screenTime.status", noSnapshot), null);
});

test("buildContext home exposes name, items, lightsOn and temperature only when ok", () => {
  const binding = { bindings: { home: {} } };
  const items = [
    { name: "Lamp", room: "Living", kind: "light", value: "on" },
    { name: "Sensor", kind: "temperature", value: 21.5 },
    { name: "Hub", kind: "other" },
  ];
  const ok = buildContext(binding, { now: NOW, home: { name: "Home", items, lightsOn: 1, temperature: 21.5, status: "ok" } });
  assert.equal(evaluate("home.status", ok), "ok");
  assert.equal(evaluate("home.name", ok), "Home");
  assert.equal(evaluate("home.items[0].value", ok), "on");
  assert.equal(evaluate("home.items[0].room", ok), "Living");
  assert.equal(evaluate("home.items[1].value", ok), 21.5);
  assert.equal(evaluate("home.items[1].room", ok), null);
  assert.equal(evaluate("home.items[2].value", ok), null);
  assert.equal(evaluate("home.lightsOn", ok), 1);
  assert.equal(evaluate("home.temperature", ok), 21.5);

  const many = Array.from({ length: 15 }, (_, i) => ({ name: `Light ${i}`, kind: "light", value: "off" }));
  const capped = buildContext(binding, { now: NOW, home: { items: many, status: "ok" } });
  assert.equal((evaluate("home.items", capped) as unknown[]).length, 12);
  assert.equal(evaluate("home.lightsOn", capped), 0);
  assert.equal(evaluate("home.temperature", capped), null);

  for (const status of ["denied", "unavailable"] as const) {
    const ctx = buildContext(binding, { now: NOW, home: { name: "Home", items, lightsOn: 1, temperature: 20, status } });
    assert.equal(evaluate("home.status", ctx), status);
    assert.equal(evaluate("home.name", ctx), null, status);
    assert.equal(evaluate("home.items", ctx), null, status);
    assert.equal(evaluate("home.lightsOn", ctx), null, status);
  }

  const unbound = buildContext({}, { now: NOW, home: { items, status: "ok" } });
  assert.equal(evaluate("home.status", unbound), null);
  assert.equal(evaluate("home.status", buildContext(binding, { now: NOW })), null);
});

test("buildContext focus needs the binding and hides isOn unless status is ok", () => {
  const on = buildContext({ bindings: { focus: {} } }, { now: NOW, focus: { isOn: true, status: "ok" } });
  assert.equal(evaluate("focus.isOn", on), true);
  assert.equal(evaluate("focus.status", on), "ok");

  const denied = buildContext({ bindings: { focus: {} } }, { now: NOW, focus: { isOn: true, status: "denied" } });
  assert.equal(evaluate("focus.isOn", denied), null);
  assert.equal(evaluate("focus.status", denied), "denied");

  const unbound = buildContext({}, { now: NOW, focus: { isOn: true, status: "ok" } });
  assert.equal(evaluate("focus.isOn", unbound), null);
  assert.equal(evaluate("focus.status", unbound), null);

  const noSnapshot = buildContext({ bindings: { focus: {} } }, { now: NOW });
  assert.equal(evaluate("focus.status", noSnapshot), null);
});
