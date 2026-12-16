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
