import assert from "node:assert/strict";
import { test } from "node:test";
import {
  evaluate, interpolate, parseExpr, staticCheck, staticCheckDetailed, ExprError,
} from "./expr.ts";
import type { Ctx } from "./expr.ts";
import { buildContext } from "./context.ts";
import { BASE_DESIGN, BASE_NOW, EXPR_CASES, baseCtx } from "./expr-cases.ts";

function ctxFor(overrides?: { [k: string]: unknown }): Ctx {
  return { ...baseCtx(), ...(overrides ?? {}) } as Ctx;
}

for (const c of EXPR_CASES) {
  test(`expr ${c.expr.slice(0, 60)}`, () => {
    assert.deepEqual(evaluate(c.expr, ctxFor(c.ctx)), c.expected);
  });
}

test("parseExpr throws ExprError with position on bad syntax", () => {
  assert.throws(
    () => parseExpr("1 +"),
    (e: unknown) => e instanceof ExprError && typeof e.pos === "number" && e.message.length > 0,
  );
});

test("parseExpr rejects expressions over the length limit", () => {
  assert.throws(() => parseExpr("1".repeat(201)), ExprError);
  assert.throws(() => parseExpr('"unterminated'), ExprError);
  assert.throws(() => parseExpr("1 @ 2"), ExprError);
  assert.throws(() => parseExpr('"bad \\q escape"'), ExprError);
});

test("evaluate never throws on junk input", () => {
  const ctx = baseCtx();
  for (const src of ["", "(", "a b", "1 ? 2", "x[", "()"]) {
    assert.equal(evaluate(src, ctx), null, src);
  }
});

test("interpolate renders values and drops nulls", () => {
  const ctx = baseCtx();
  assert.equal(interpolate("{{ countdown.days }} days", ctx), "15 days");
  assert.equal(interpolate("{{ nope }}x", ctx), "x");
  assert.equal(interpolate("{{ 2.0 }}", ctx), "2");
  assert.equal(interpolate("{{ 2.5 }}", ctx), "2.5");
  assert.equal(interpolate("{{ true }}", ctx), "true");
  assert.equal(interpolate("plain text", ctx), "plain text");
  assert.equal(interpolate("{{ pad(date.hour, 2) }}:{{ pad(date.minute, 2) }}", ctx), "09:30");
});

test("interpolate keeps an unclosed interpolation literal", () => {
  assert.equal(interpolate("a {{ 1", baseCtx()), "a {{ 1");
});

test("staticCheck reports syntax errors", () => {
  const msgs = staticCheck("1 +", {});
  assert.equal(msgs.length, 1);
  assert.match(msgs[0], /Syntax error/);
});

test("staticCheck reports unknown functions and arity", () => {
  assert.match(staticCheck("nope(1)", {})[0], /Unknown function "nope"/);
  assert.match(staticCheck("pad(1)", {})[0], /pad takes 2 arguments, got 1/);
});

test("staticCheck reports unknown roots and fields", () => {
  assert.match(staticCheck("foo.bar", {})[0], /Unknown identifier "foo"/);
  assert.match(staticCheck("date.foo", {})[0], /Unknown date field "foo"/);
  assert.match(staticCheck("weather.foo", {})[0], /Unknown weather field "foo"/);
  assert.match(staticCheck("countdown.foo", {})[0], /Unknown countdown field "foo"/);
});

test("staticCheck gates web to a binding with mappings", () => {
  const missing = staticCheckDetailed("web.price", { webAliases: null });
  assert.equal(missing[0].code, "web-missing-binding");
  assert.match(missing[0].message, /web needs bindings\.web\.mappings/);
  // No scope at all counts as no binding, matching the checker's null.
  assert.equal(staticCheckDetailed("web.price", {})[0].code, "web-missing-binding");
  assert.equal(staticCheckDetailed("web", {})[0].code, "web-missing-binding");

  const unknown = staticCheckDetailed("web.nope", { webAliases: ["price"] });
  assert.equal(unknown[0].code, "expr-unknown-field");
  assert.match(unknown[0].message, /Unknown web field "nope"\. Known: price\./);

  assert.deepEqual(staticCheck("web.price", { webAliases: ["price"] }), []);
  assert.deepEqual(staticCheck("web", { webAliases: ["price"] }), []);
});

test("staticCheck gates item and index to foreach scopes", () => {
  assert.match(staticCheck("item.name", {})[0], /only valid inside a foreach/);
  assert.deepEqual(staticCheck("item.name", { inForeach: true, itemFields: ["name", "done"] }), []);
  assert.match(
    staticCheck("item.size", { inForeach: true, itemFields: ["name", "done"] })[0],
    /Unknown item field "size"/,
  );
});

test("staticCheck checks data keys against the design data", () => {
  const scope = { data: { trip: "Kyoto", habits: [{ name: "Read", done: true }] } };
  assert.deepEqual(staticCheck("data.trip", scope), []);
  assert.match(staticCheck("data.nope", scope)[0], /Unknown data key "nope"/);
  assert.match(staticCheck("data.habits[0].size", scope)[0], /Unknown data key "size"/);
});

test("staticCheck allows any state field", () => {
  assert.deepEqual(staticCheck("state.glasses + 1", {}), []);
  assert.deepEqual(staticCheck("state.glassesChangedAt", {}), []);
  assert.deepEqual(staticCheck("state.anything.at.all", {}), []);
});

test("staticCheck flags bad format and date patterns", () => {
  assert.match(staticCheck('format(1, "0.000")', {})[0], /Unknown format pattern/);
  assert.match(staticCheck('dateFormat(date.now, "YYYY")', {})[0], /Unknown date pattern/);
  assert.deepEqual(staticCheck('dateFormat(date.now, "EEE HH:mm")', {}), []);
});

test("context builder includes health only with a binding and a sample", () => {
  const design = { ...BASE_DESIGN, bindings: { health: { metrics: ["steps", "distance", "sleep"] } } };
  const withSample = buildContext(design, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    health: { steps: 8420, distance: 6100, sleepMinutes: 452, sleepAverageMinutes: 438, sleepLabel: "Dec 9 - Dec 10" },
  });
  assert.equal(evaluate("health.steps", withSample), 8420);
  assert.equal(evaluate("health.distance", withSample), 6100);
  assert.equal(evaluate("health.sleepLabel", withSample), "Dec 9 - Dec 10");

  const noSample = buildContext(design, { now: new Date(BASE_NOW.getTime()), timeZone: "UTC" });
  assert.equal("health" in noSample, false);
  assert.equal(evaluate("health.steps", noSample), null);

  const noBinding = buildContext(BASE_DESIGN, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    health: { steps: 8420 },
  });
  assert.equal("health" in noBinding, false);

  const partial = buildContext(design, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    health: { steps: 3200, distance: Number.NaN, sleepLabel: "" },
  });
  assert.equal(evaluate("health.steps", partial), 3200);
  assert.equal(evaluate("health.distance", partial), null);
  assert.equal(evaluate("health.sleepLabel", partial), null);
});

test("context builder filters health fields by bound metrics", () => {
  const sample = {
    steps: 8420, distance: 6100, sleepMinutes: 452, sleepAverageMinutes: 438, sleepLabel: "Dec 9 - Dec 10",
  };

  const emptyMetrics = buildContext(
    { ...BASE_DESIGN, bindings: { health: { metrics: [] } } },
    { now: new Date(BASE_NOW.getTime()), timeZone: "UTC", health: sample },
  );
  assert.equal("health" in emptyMetrics, false);
  assert.equal(evaluate("health.steps", emptyMetrics), null);

  const stepsOnly = buildContext(
    { ...BASE_DESIGN, bindings: { health: { metrics: ["steps"] } } },
    { now: new Date(BASE_NOW.getTime()), timeZone: "UTC", health: sample },
  );
  assert.equal(evaluate("health.steps", stepsOnly), 8420);
  assert.equal(evaluate("health.distance", stepsOnly), null);
  assert.equal(evaluate("health.sleepMinutes", stepsOnly), null);
  assert.equal(evaluate("health.sleepLabel", stepsOnly), null);
});

test("context builder includes web only with a binding and values, filtered to mappings", () => {
  const design = {
    ...BASE_DESIGN,
    bindings: {
      web: {
        url: "https://example.com/feed.json",
        mappings: { price: "data.price", bid: "items[0].bid" },
        refreshMinutes: 30,
      },
    },
  };
  const withValues = buildContext(design, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    web: { price: 42, bid: 41, extra: 99 },
  });
  assert.equal(evaluate("web.price", withValues), 42);
  assert.equal(evaluate("web.bid", withValues), 41);
  assert.equal(evaluate("web.extra", withValues), null);
  assert.deepEqual(withValues["web"], { price: 42, bid: 41 });

  const noValues = buildContext(design, { now: new Date(BASE_NOW.getTime()), timeZone: "UTC" });
  assert.equal("web" in noValues, false);
  assert.equal(evaluate("web.price", noValues), null);

  const noBinding = buildContext(BASE_DESIGN, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    web: { price: 42 },
  });
  assert.equal("web" in noBinding, false);

  const partial = buildContext(design, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    web: { price: 42 },
  });
  assert.equal(evaluate("web.price", partial), 42);
  assert.equal(evaluate("web.bid", partial), null);
});

test("member access never reads the prototype chain", () => {
  const design = {
    ...BASE_DESIGN,
    bindings: {
      web: {
        url: "https://example.com/feed.json",
        mappings: { toString: "data.price", constructor: "data.price", valueOf: "data.price", hasOwnProperty: "data.price", price: "data.price" },
        refreshMinutes: 30,
      },
    },
  };
  const ctx = buildContext(design, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    web: { price: 1 },
  });
  for (const field of ["toString", "constructor", "valueOf", "hasOwnProperty"]) {
    assert.equal(evaluate(`web.${field}`, ctx), null, field);
  }
  assert.equal(evaluate("web.price", ctx), 1);
  assert.equal(evaluate("data.toString", ctx), null);
  assert.equal(evaluate("web.toString", { web: { price: 1 } } as Ctx), null);

  const present = buildContext(design, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    web: { price: 1, toString: "own value" },
  });
  assert.equal(evaluate("web.toString", present), "own value");
});

test("context builder honours the time zone", () => {
  const ctx = ctxFor();
  assert.equal(evaluate("date.hour", ctx), 9);
  const late = buildContext(BASE_DESIGN, { now: new Date("2026-12-10T23:30:00Z"), timeZone: "America/New_York" });
  assert.equal(evaluate("date.hour", late), 18);
  assert.equal(evaluate("date.day", late), 10);
});
