import assert from "node:assert/strict";
import { test } from "node:test";
import {
  evaluate, interpolate, parseExpr, staticCheck, ExprError,
} from "./expr.ts";
import type { Ctx } from "./expr.ts";
import { buildContext } from "./context.ts";
import { BASE_DESIGN, EXPR_CASES, baseCtx } from "./expr-cases.ts";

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

test("staticCheck flags bad format and date patterns", () => {
  assert.match(staticCheck('format(1, "0.000")', {})[0], /Unknown format pattern/);
  assert.match(staticCheck('dateFormat(date.now, "YYYY")', {})[0], /Unknown date pattern/);
  assert.deepEqual(staticCheck('dateFormat(date.now, "EEE HH:mm")', {}), []);
});

test("context builder honours the time zone", () => {
  const ctx = ctxFor();
  assert.equal(evaluate("date.hour", ctx), 9);
  const late = buildContext(BASE_DESIGN, { now: new Date("2026-12-10T23:30:00Z"), timeZone: "America/New_York" });
  assert.equal(evaluate("date.hour", late), 18);
  assert.equal(evaluate("date.day", late), 10);
});

test("context builder computes sun times for a bound place", () => {
  const design = {
    version: 1,
    name: "Bergen sunset",
    bindings: { sun: { lat: 60.39, lon: 5.32 } },
    layouts: {},
  };
  const ctx = buildContext(design, { now: new Date("2026-12-10T09:30:00Z"), timeZone: "Europe/Oslo" });
  // Bergen sunset on 2026-12-10 falls mid-afternoon Oslo time (about 15:32 CET).
  assert.match(String(evaluate("sun.sunsetLabel", ctx)), /^3:[23][0-9] PM$/);
  const inMin = evaluate("sun.sunsetInMinutes", ctx) as number;
  assert.ok(inMin > 280 && inMin < 400, `sunsetInMinutes=${inMin}`);
  assert.equal(evaluate("sun.isDay", ctx), true);
  const progress = evaluate("sun.progress", ctx) as number;
  assert.ok(progress > 0.05 && progress < 0.4, `progress=${progress}`);
  const night = buildContext(design, { now: new Date("2026-12-10T20:00:00Z"), timeZone: "Europe/Oslo" });
  assert.equal(evaluate("sun.isDay", night), false);
  assert.equal(evaluate("sun.progress", night), 1);
  assert.ok((evaluate("sun.sunsetInMinutes", night) as number) < 0);
});
