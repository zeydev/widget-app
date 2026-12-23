import assert from "node:assert/strict";
import { test } from "node:test";
import {
  evaluate, interpolate, parseExpr, staticCheck, staticCheckDetailed, ExprError,
} from "./expr.ts";
import type { Ctx } from "./expr.ts";
import { buildContext } from "./context.ts";
import type { CalendarEventSample, ReminderSampleItem } from "./context.ts";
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
  assert.match(staticCheck("calendar.foo", {})[0], /Unknown calendar field "foo"/);
  assert.match(staticCheck("reminders.foo", {})[0], /Unknown reminders field "foo"/);
});

test("staticCheck gates calendar and reminders on their bindings", () => {
  assert.match(staticCheck("calendar.todayCount", { hasCalendar: false })[0], /calendar needs bindings\.calendar/);
  assert.match(staticCheck("calendar", { hasCalendar: false })[0], /calendar needs bindings\.calendar/);
  assert.match(staticCheck("reminders.openCount", { hasReminders: false })[0], /reminders needs bindings\.reminders/);
  assert.match(staticCheck("reminders", { hasReminders: false })[0], /reminders needs bindings\.reminders/);
  assert.deepEqual(staticCheck("calendar.todayCount", { hasCalendar: true }), []);
  assert.deepEqual(staticCheck("calendar.next.title", { hasCalendar: true }), []);
  assert.deepEqual(staticCheck("reminders.openCount", { hasReminders: true }), []);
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

test("context builder has no calendar or reminders sample fallback", () => {
  const ctx = buildContext(BASE_DESIGN, { now: new Date(BASE_NOW.getTime()), timeZone: "UTC" });
  assert.equal(evaluate("calendar.status", ctx), "unavailable");
  assert.equal(evaluate("calendar.todayCount", ctx), 0);
  assert.equal(evaluate("calendar.next.title", ctx), null);
  assert.equal(evaluate("calendar.hasAccess", ctx), false);
  assert.equal(evaluate("len(calendar.events)", ctx), 0);
  assert.equal(evaluate("reminders.status", ctx), "unavailable");
  assert.equal(evaluate("reminders.openCount", ctx), 0);
  assert.equal(evaluate("reminders.hasAccess", ctx), false);
});

test("context builder drops calendar and reminders when the design has no such binding", () => {
  const design = { ...BASE_DESIGN, bindings: { countdown: { target: "2026-12-25T14:30:00Z" } } };
  const ctx = buildContext(design, { now: new Date(BASE_NOW.getTime()), timeZone: "UTC" });
  assert.equal(Object.prototype.hasOwnProperty.call(ctx, "calendar"), false);
  assert.equal(Object.prototype.hasOwnProperty.call(ctx, "reminders"), false);
  assert.equal(evaluate("calendar.todayCount", ctx), null);
  assert.equal(evaluate("reminders.openCount", ctx), null);
});

test("context builder computes calendar today in the context time zone", () => {
  const events = [
    { title: "Late show", start: new Date("2026-12-11T02:00:00Z"), end: new Date("2026-12-11T03:00:00Z"), location: null, isAllDay: false },
  ];
  const now = new Date("2026-12-10T23:30:00Z");
  const ny = buildContext(BASE_DESIGN, { now, timeZone: "America/New_York", calendar: { events, calendarStatus: "ok" } });
  assert.equal(evaluate("calendar.todayCount", ny), 1);
  const utc = buildContext(BASE_DESIGN, { now, timeZone: "UTC", calendar: { events, calendarStatus: "ok" } });
  assert.equal(evaluate("calendar.todayCount", utc), 0);
});

function calendarCtx(events: CalendarEventSample[], nowIso = "2026-12-10T09:30:00Z", tz = "UTC", status = "ok"): Ctx {
  return buildContext(BASE_DESIGN, { now: new Date(nowIso), timeZone: tz, calendar: { events, calendarStatus: status } });
}

function remindersCtx(openReminders: ReminderSampleItem[], nowIso = "2026-12-10T09:30:00Z", status = "ok"): Ctx {
  return buildContext(BASE_DESIGN, { now: new Date(nowIso), timeZone: "UTC", reminders: { openReminders, remindersStatus: status } });
}

const timed = (title: string, start: string, end: string): CalendarEventSample => ({
  title, start: new Date(start), end: new Date(end), location: null, isAllDay: false,
});
const allDay = (title: string, start: string, end: string): CalendarEventSample => ({
  title, start: new Date(start), end: new Date(end), location: null, isAllDay: true,
});

test("a Today key empties at local midnight, other keys stay", () => {
  const state = { values: { waterToday: 3, total: 9 }, changedAt: { waterToday: new Date("2026-12-22T15:59:00Z"), total: new Date("2026-12-22T15:59:00Z") } };
  const at = (iso: string) => buildContext(BASE_DESIGN, { now: new Date(iso), timeZone: "Asia/Manila", state });
  assert.equal(evaluate("state.waterToday", at("2026-12-22T15:59:30Z")), 3);
  assert.equal(evaluate("state.waterToday", at("2026-12-22T16:00:00Z")), null);
  assert.equal(evaluate("state.total", at("2026-12-22T16:00:00Z")), 9);
});

test("calendar upcoming runs past today and drops events that ended", () => {
  const event = (title: string, start: string, end: string) => ({ title, start: new Date(start), end: new Date(end), location: null, isAllDay: false });
  const ctx = buildContext(BASE_DESIGN, { now: new Date("2026-12-10T09:30:00Z"), calendar: { calendarStatus: "ok", events: [
    event("Later", "2026-12-14T08:00:00Z", "2026-12-14T09:00:00Z"),
    event("Ended", "2026-12-10T08:00:00Z", "2026-12-10T09:00:00Z"),
    event("Now", "2026-12-10T09:00:00Z", "2026-12-10T10:00:00Z"),
    event("Past the window", "2026-12-17T00:00:00Z", "2026-12-17T01:00:00Z"),
  ] } });
  assert.deepEqual((evaluate("calendar.upcoming", ctx) as { title: string }[]).map((e) => e.title), ["Now", "Later"]);
});

test("a weekday's place in a daily list holds on every day, even before a refresh", () => {
  const week = (start: number) => Array.from({ length: 8 }, (_, i) => new Date(Date.UTC(2026, 11, start + i)).toISOString().slice(0, 10));
  for (let day = 20; day < 27; day++) for (const late of [0, 1]) {
    const ctx = { ...buildContext(BASE_DESIGN, { now: new Date(`2026-12-${day}T09:30:00Z`), timeZone: "UTC" }), web: { times: week(day - late) } };
    assert.equal(evaluate('dateFormat(web.times[(14 - date.weekday) % 7 - daysUntil(web.times[0])], "EEE")', ctx), "Sat");
    assert.equal(evaluate('dateFormat(web.times[(15 - date.weekday) % 7 - daysUntil(web.times[0])], "EEE")', ctx), "Sun");
  }
});

test("dates without a zone read the same in every time zone", () => {
  for (const timeZone of ["America/Los_Angeles", "UTC", "Asia/Manila"]) {
    const ctx = buildContext(BASE_DESIGN, { now: new Date("2026-12-10T09:30:00Z"), timeZone });
    assert.equal(evaluate('dateFormat("2026-12-26", "EEE, MMM d")', ctx), "Sat, Dec 26");
    assert.equal(evaluate('dateFormat("2026-12-26T06:16", "h:mm a")', ctx), "6:16 AM");
  }
});

test("calendar next includes an event starting exactly now", () => {
  const ctx = calendarCtx([timed("Now", "2026-12-10T09:30:00Z", "2026-12-10T10:00:00Z")]);
  assert.equal(evaluate("calendar.todayCount", ctx), 1);
  assert.equal(evaluate("calendar.next.title", ctx), "Now");
});

test("calendar today excludes events ending at today start and starting at tomorrow start", () => {
  const ending = calendarCtx([timed("Before", "2026-12-09T23:00:00Z", "2026-12-10T00:00:00Z")]);
  assert.equal(evaluate("calendar.todayCount", ending), 0);
  assert.equal(evaluate("calendar.next.title", ending), null);
  const starting = calendarCtx([timed("Tomorrow", "2026-12-11T00:00:00Z", "2026-12-11T01:00:00Z")]);
  assert.equal(evaluate("calendar.todayCount", starting), 0);
});

test("calendar today includes an event spanning local midnight", () => {
  const ctx = calendarCtx([timed("Overnight", "2026-12-09T23:00:00Z", "2026-12-10T01:00:00Z")]);
  assert.equal(evaluate("calendar.todayCount", ctx), 1);
  assert.equal(evaluate("calendar.events[0].title", ctx), "Overnight");
});

test("calendar sort breaks same-start ties by end, then title", () => {
  const ctx = calendarCtx([
    timed("Alpha", "2026-12-10T10:00:00Z", "2026-12-10T12:00:00Z"),
    timed("Beta", "2026-12-10T10:00:00Z", "2026-12-10T11:00:00Z"),
    timed("Aardvark", "2026-12-10T10:00:00Z", "2026-12-10T11:00:00Z"),
  ]);
  assert.equal(evaluate("calendar.events[0].title", ctx), "Aardvark");
  assert.equal(evaluate("calendar.events[1].title", ctx), "Beta");
  assert.equal(evaluate("calendar.events[2].title", ctx), "Alpha");
  assert.equal(evaluate("calendar.next.title", ctx), "Aardvark");
});

test("calendar next tie between all-day and timed breaks by normalized end", () => {
  const ctx = calendarCtx([
    timed("Long haul", "2026-12-11T00:00:00Z", "2026-12-13T00:00:00Z"),
    allDay("Summit day", "2026-12-11T12:00:00Z", "2026-12-12T00:00:00Z"),
  ]);
  assert.equal(evaluate("calendar.next.title", ctx), "Summit day");
});

test("a multi-day all-day event is in today on each day of its window", () => {
  const events = [allDay("Conference", "2026-12-10T00:00:00Z", "2026-12-13T00:00:00Z")];
  assert.equal(evaluate("calendar.todayCount", calendarCtx(events, "2026-12-10T09:30:00Z")), 1);
  assert.equal(evaluate("calendar.todayCount", calendarCtx(events, "2026-12-11T09:30:00Z")), 1);
  assert.equal(evaluate("calendar.todayCount", calendarCtx(events, "2026-12-12T09:30:00Z")), 1);
  assert.equal(evaluate("calendar.todayCount", calendarCtx(events, "2026-12-13T09:30:00Z")), 0);
});

test("an all-day event ending at its start day counts as one day", () => {
  const events = [allDay("One day", "2026-12-10T00:00:00Z", "2026-12-10T00:00:00Z")];
  assert.equal(evaluate("calendar.todayCount", calendarCtx(events)), 1);
});

test("calendar content is gated out when the status is not ok", () => {
  const events = [timed("Today", "2026-12-10T11:00:00Z", "2026-12-10T12:00:00Z")];
  for (const status of ["denied", "notDetermined", "unavailable"]) {
    const ctx = calendarCtx(events, "2026-12-10T09:30:00Z", "UTC", status);
    assert.equal(evaluate("calendar.status", ctx), status);
    assert.equal(evaluate("calendar.hasAccess", ctx), false);
    assert.equal(evaluate("calendar.todayCount", ctx), 0);
    assert.equal(evaluate("len(calendar.events)", ctx), 0);
    assert.equal(evaluate("calendar.next.title", ctx), null);
  }
});

test("reminders content is gated out when the status is not ok", () => {
  const open = [
    { title: "Today", dueDate: new Date("2026-12-10T17:00:00Z") },
    { title: "Late", dueDate: new Date("2026-12-09T17:00:00Z") },
  ];
  for (const status of ["denied", "notDetermined", "unavailable"]) {
    const ctx = remindersCtx(open, "2026-12-10T09:30:00Z", status);
    assert.equal(evaluate("reminders.status", ctx), status);
    assert.equal(evaluate("reminders.hasAccess", ctx), false);
    assert.equal(evaluate("reminders.openCount", ctx), 0);
    assert.equal(evaluate("reminders.dueTodayCount", ctx), 0);
    assert.equal(evaluate("reminders.overdueCount", ctx), 0);
    assert.equal(evaluate("len(reminders.dueToday)", ctx), 0);
    assert.equal(evaluate("len(reminders.overdue)", ctx), 0);
  }
});

test("a reminder due exactly at tomorrow start is in neither list", () => {
  const ctx = remindersCtx([{ title: "Tomorrow", dueDate: new Date("2026-12-11T00:00:00Z") }]);
  assert.equal(evaluate("reminders.openCount", ctx), 1);
  assert.equal(evaluate("reminders.dueTodayCount", ctx), 0);
  assert.equal(evaluate("reminders.overdueCount", ctx), 0);
});

test("calendar splits survive the spring-forward DST day in New York", () => {
  // 2026-03-08: 01:30 EST is 06:30Z, 03:30 EDT is 07:30Z; now is 01:45 EST.
  const ctx = calendarCtx(
    [
      timed("After jump", "2026-03-08T07:30:00Z", "2026-03-08T08:30:00Z"),
      timed("Before jump", "2026-03-08T06:30:00Z", "2026-03-08T07:00:00Z"),
    ],
    "2026-03-08T06:45:00Z",
    "America/New_York",
  );
  assert.equal(evaluate("calendar.todayCount", ctx), 2);
  assert.equal(evaluate("calendar.next.title", ctx), "After jump");
});

test("calendar splits survive the 25-hour fall-back day in New York", () => {
  // 2026-11-01: 01:30 happens twice, 05:30Z (EDT) and 06:30Z (EST).
  const ctx = calendarCtx(
    [
      timed("Second 1:30", "2026-11-01T06:30:00Z", "2026-11-01T07:30:00Z"),
      timed("First 1:30", "2026-11-01T05:30:00Z", "2026-11-01T06:30:00Z"),
    ],
    "2026-11-01T12:00:00Z",
    "America/New_York",
  );
  assert.equal(evaluate("calendar.todayCount", ctx), 2);
  assert.equal(evaluate("calendar.events[0].title", ctx), "First 1:30");
  assert.equal(evaluate("calendar.events[1].title", ctx), "Second 1:30");
});

test("sun follows the phone when the design binds location", () => {
  const options = { now: new Date("2026-12-10T09:30:00Z"), timeZone: "Europe/Oslo" };
  const design = (bindings: object, extra = {}) => evaluate("sun.sunsetLabel", buildContext({ version: 1, name: "Sun", bindings, layouts: {} }, { ...options, ...extra }));
  const bergen = { lat: 60.39, lon: 5.32 };
  const here = { location: { latitude: 14.6, longitude: 121, timestamp: options.now } };
  const manila = design({ sun: { lat: 14.6, lon: 121 } });
  assert.equal(design({ sun: bergen, location: {} }, here), manila);
  assert.notEqual(design({ sun: bergen }, here), manila);
  assert.equal(design({ sun: bergen, location: {} }), design({ sun: bergen }));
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

test("dateFormat shows nothing for a day or time that does not exist", () => {
  const ctx = buildContext({ version: 1, name: "t", layouts: {} } as never, { now: new Date("2026-12-10T09:30:00Z"), timeZone: "Asia/Manila" });
  assert.equal(evaluate('dateFormat("2026-02-30", "MMM d")', ctx), null);
  assert.equal(evaluate('dateFormat("2026-12-24 24:00", "HH:mm")', ctx), null);
  assert.equal(evaluate('dateFormat("2026-12-24 20:00", "EEE HH:mm", "Asia/Tokyo")', ctx), "Thu 21:00");
});
