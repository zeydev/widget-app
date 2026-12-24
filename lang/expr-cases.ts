// Shared expression cases for lang/expr.test.ts and the Swift parity
// fixtures in lang/fixtures/expressions.json. Cases run against the
// context built from BASE_DESIGN at BASE_NOW (UTC) unless ctx overrides
// a root key. The generator script scripts/gen-fixtures.ts serializes
// that full context into each fixture entry.

import { buildContext } from "./context.ts";
import type { CalendarEventSample, CalendarSample, RemindersSample } from "./context.ts";
import type { Ctx, Value } from "./expr.ts";

export const BASE_NOW = new Date("2026-12-10T09:30:00Z");

export const BASE_DESIGN = {
  version: 1,
  name: "Fixture base",
  data: {
    trip: "Kyoto",
    habits: [
      { name: "Read", done: true },
      { name: "Walk", done: true },
      { name: "Stretch", done: false },
    ],
    temps: [18, 19, 21, 20, 22],
    note: "Light jacket",
    owner: { name: "Zey" },
    empty: [],
  },
  bindings: {
    countdown: { target: "2026-12-25T14:30:00Z" },
    calendar: { calendarID: "fixture-calendar", lookaheadDays: 7 },
    reminders: {},
  },
  palette: { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#C9653E", muted: "#A2A6AF" },
  layouts: {
    small: {
      type: "text",
      value: "base",
      font: { size: 12 },
    },
  },
};

// Sample calendar events for BASE_NOW (2026-12-10T09:30:00Z, UTC),
// deliberately unsorted. Today holds All hands, Standup, Review, Dentist;
// the next event is Review at 11:00. Standup started at 09:00, so it is
// today but not next; the all-day All hands normalizes to local midnight.
const SAMPLE_CALENDAR: CalendarSample = {
  calendarStatus: "ok",
  events: [
    { title: "Dentist", start: new Date("2026-12-10T14:00:00Z"), end: new Date("2026-12-10T15:00:00Z"), location: null, isAllDay: false },
    { title: "Standup", start: new Date("2026-12-10T09:00:00Z"), end: new Date("2026-12-10T09:30:00Z"), location: "Office", isAllDay: false },
    { title: "Flight", start: new Date("2026-12-11T08:00:00Z"), end: new Date("2026-12-11T10:00:00Z"), location: "Airport", isAllDay: false },
    { title: "All hands", start: new Date("2026-12-10T00:00:00Z"), end: new Date("2026-12-11T00:00:00Z"), location: "Hall", isAllDay: true },
    { title: "Gym", start: new Date("2026-12-09T18:00:00Z"), end: new Date("2026-12-09T19:00:00Z"), location: null, isAllDay: false },
    { title: "Review", start: new Date("2026-12-10T11:00:00Z"), end: new Date("2026-12-10T12:00:00Z"), location: "Office", isAllDay: false },
    { title: "Holiday prep", start: new Date("2026-12-11T00:00:00Z"), end: new Date("2026-12-12T00:00:00Z"), location: null, isAllDay: true },
  ],
};

const SAMPLE_REMINDERS: RemindersSample = {
  remindersStatus: "ok",
  openReminders: [
    { title: "Buy gifts", dueDate: new Date("2026-12-10T17:00:00Z") },
    { title: "Pay rent", dueDate: new Date("2026-12-09T23:00:00Z") },
    { title: "Call mom", dueDate: null },
    { title: "Submit report", dueDate: new Date("2026-12-10T00:00:00Z") },
    { title: "Book flight", dueDate: new Date("2026-12-12T09:00:00Z") },
  ],
};

// Out of order. BASE_NOW is Dec 10, 09:30 UTC.
const RACES = [
  { name: "Last week", at: "2026-12-03T10:00:00Z", day: "2026-12-03" },
  { name: "Earlier today", at: "2026-12-10T08:00:00Z", day: "2026-12-10" },
  { name: "Later", at: "2026-12-20T10:00:00Z", day: "2026-12-20" },
  { name: "Next", at: "2026-12-14T15:00:00", day: "2026-12-14" },
  { name: "No date", at: "TBC", day: null },
];

const SESSIONS = [
  { name: "Bahrain Grand Prix Practice 1", day: "2026-12-12" },
  { name: "Bahrain Grand Prix Qualifying", day: "2026-12-13" },
  { name: "Bahrain Grand Prix", day: "2026-12-14" },
];

export function baseCtx(): Ctx {
  return buildContext(BASE_DESIGN, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    calendar: SAMPLE_CALENDAR,
    reminders: SAMPLE_REMINDERS,
  });
}

// Built calendar root for per-case ctx overrides: runs the real context
// builder over a variant event list at BASE_NOW (UTC) so parity fixtures
// pin the builder's sort/split output, not a hand-written object.
function calendarValue(events: CalendarEventSample[]): Value {
  const ctx = buildContext(BASE_DESIGN, {
    now: new Date(BASE_NOW.getTime()),
    timeZone: "UTC",
    calendar: { events, calendarStatus: "ok" },
  });
  return ctx["calendar"] ?? null;
}

const HEALTH_CTX = {
  health: {
    steps: 8420,
    distance: 6100,
    sleepMinutes: 452,
    sleepAverageMinutes: 438,
    sleepLabel: "Dec 9 – Dec 10",
  },
};

const WEB_CTX = {
  web: {
    price: 232.14,
    changePct: 0.82,
  },
};

export type ExprCase = { expr: string; ctx?: { [k: string]: Value }; expected: Value };

const longOk = Array.from({ length: 40 }, () => "1").join("+");
const longOver = Array.from({ length: 55 }, () => "1").join("+");

export const EXPR_CASES: ExprCase[] = [
  { expr: "1 + 2 * 3", expected: 7 },
  { expr: "(1 + 2) * 3", expected: 9 },
  { expr: "10 - 4 - 3", expected: 3 },
  { expr: "2 * 3 % 4", expected: 2 },
  { expr: "-5 % 3", expected: -2 },
  { expr: "7 / 2", expected: 3.5 },
  { expr: "1 / 0", expected: null },
  { expr: "1 % 0", expected: null },
  { expr: "-2 * -3", expected: 6 },
  { expr: "!true", expected: false },
  { expr: "!0", expected: true },
  { expr: '"" ? 1 : 2', expected: 2 },
  { expr: "data.habits ? 1 : 2", expected: 1 },
  { expr: "data.empty ? 1 : 2", expected: 2 },
  { expr: "null ? 1 : 2", expected: 2 },
  { expr: '"a" + "b"', expected: "ab" },
  { expr: '"a" + 1', expected: null },
  { expr: '"a" - "b"', expected: null },
  { expr: "1 < 2", expected: true },
  { expr: '1 < "a"', expected: false },
  { expr: '"a" < "b"', expected: true },
  { expr: '"b" <= "a"', expected: false },
  { expr: "null == null", expected: true },
  { expr: '1 == "1"', expected: false },
  { expr: "1 != 2", expected: true },
  { expr: "data.temps == data.temps", expected: true },
  { expr: "true && false", expected: false },
  { expr: "true || false", expected: true },
  { expr: "0 || \"x\"", expected: true },
  { expr: 'weather.high > weather.temp ? "Warm" : "Cool"', expected: "Warm" },
  { expr: "weather.temp > 25 ? \"Warm\" : \"Cool\"", expected: "Cool" },
  { expr: "nope", expected: null },
  { expr: "nope.field", expected: null },
  { expr: "date.foo", expected: null },
  { expr: "1 +", expected: null },
  { expr: "nope(1)", expected: null },
  { expr: "pad(1)", expected: null },
  { expr: "date.year", expected: 2026 },
  { expr: "date.month", expected: 12 },
  { expr: "date.day", expected: 10 },
  { expr: "date.weekday", expected: 5 },
  { expr: "date.hour", expected: 9 },
  { expr: "date.minute", expected: 30 },
  { expr: "date.monthName", expected: "December" },
  { expr: "date.weekdayName", expected: "Thursday" },
  { expr: "date.dayOfYear", expected: 344 },
  { expr: "date.isWeekend", expected: false },
  { expr: "countdown.days", expected: 15 },
  { expr: "countdown.hours", expected: 5 },
  { expr: "countdown.minutes", expected: 0 },
  { expr: "countdown.totalHours", expected: 365 },
  { expr: "countdown.isPast", expected: false },
  { expr: "countdown.targetLabel", expected: "Dec 25, 2026" },
  { expr: "weather.temp", expected: 21 },
  { expr: "weather.high", expected: 24 },
  { expr: "weather.low", expected: 15 },
  { expr: "weather.condition", expected: "Clear" },
  { expr: "weather.place", expected: "Lisbon" },
  { expr: "weather.symbol", expected: "sun.max.fill" },
  { expr: "weather.hourly[0].temp", expected: 21 },
  { expr: "weather.hourly[5].hour", expected: "15:00" },
  { expr: "weather.hourly[9]", expected: null },
  { expr: "data.trip", expected: "Kyoto" },
  { expr: "data.habits[0].name", expected: "Read" },
  { expr: "data.habits[1 + 1].done", expected: false },
  { expr: "data.habits[9].name", expected: null },
  { expr: "data.temps[1.5]", expected: null },
  { expr: "data.owner.name", expected: "Zey" },
  { expr: "data.missing", expected: null },
  { expr: "item.name", ctx: { item: { name: "Read", done: true } }, expected: "Read" },
  { expr: "index + 1", ctx: { index: 2 }, expected: 3 },
  { expr: "round(2.5)", expected: 3 },
  { expr: "round(-2.5)", expected: -3 },
  { expr: "round(2.4)", expected: 2 },
  { expr: "floor(2.9)", expected: 2 },
  { expr: "floor(-2.1)", expected: -3 },
  { expr: "ceil(2.1)", expected: 3 },
  { expr: "ceil(-2.9)", expected: -2 },
  { expr: "abs(-7)", expected: 7 },
  { expr: 'num("1,234.50") + 1', expected: 1235.5 },
  { expr: 'num(" -7 ")', expected: -7 },
  { expr: "num(3)", expected: 3 },
  { expr: 'num("12 km")', expected: null },
  { expr: 'num("")', expected: null },
  { expr: "sum(data.list)", ctx: { data: { list: [1, 2.5, 3] } }, expected: 6.5 },
  { expr: "sum(data.list)", ctx: { data: { list: [1, "2"] } }, expected: 3 },
  { expr: "sum(data.list)", ctx: { data: { list: [] } }, expected: null },
  { expr: "min(3, 7)", expected: 3 },
  { expr: "max(3, 7)", expected: 7 },
  { expr: "min(1, max(0, (weather.temp - weather.low) / max(1, weather.high - weather.low)))", expected: 0.6666666666666666 },
  { expr: 'upper("kyoto")', expected: "KYOTO" },
  { expr: 'lower("KYOTO")', expected: "kyoto" },
  { expr: "upper(5)", expected: null },
  { expr: "len(data.habits)", expected: 3 },
  { expr: 'len("hello")', expected: 5 },
  { expr: "len(5)", expected: null },
  { expr: 'count(data.habits, "done")', expected: 2 },
  { expr: 'count(data.temps, "done")', expected: 0 },
  { expr: 'count("x", "done")', expected: null },
  { expr: 'format(1234.5, "#,##0")', expected: "1,235" },
  { expr: 'format(-1234.5, "#,##0")', expected: "-1,235" },
  { expr: 'format(2.25, "0.0")', expected: "2.3" },
  { expr: 'format(0.125, "0.00")', expected: "0.13" },
  { expr: 'format(2.5, "0")', expected: "3" },
  { expr: 'format(-2.5, "0")', expected: "-3" },
  { expr: 'format(12345.67, "#,##0.0")', expected: "12,345.7" },
  { expr: 'format(5, "0.000")', expected: null },
  { expr: 'format("5", "0")', expected: null },
  { expr: "pad(5, 2)", expected: "05" },
  { expr: "pad(0, 2)", expected: "00" },
  { expr: "pad(123, 2)", expected: "123" },
  { expr: "pad(-5, 3)", expected: "-05" },
  { expr: "pad(-5, 2)", expected: "-5" },
  { expr: "pad(9.9, 2)", expected: "09" },
  { expr: "pad(date.hour, 2)", expected: "09" },
  { expr: 'plural(1, "day", "days")', expected: "day" },
  { expr: 'plural(15, "day", "days")', expected: "days" },
  { expr: 'plural(countdown.days, "day", "days")', expected: "days" },
  { expr: 'daysUntil("2026-12-25")', expected: 15 },
  { expr: 'daysUntil("2026-12-01")', expected: -9 },
  { expr: 'daysUntil("2026-12-10T23:00:00Z")', expected: 0 },
  { expr: 'daysUntil("not-a-date")', expected: null },
  { expr: 'upcoming(data.races, "at").name', ctx: { data: { races: RACES } }, expected: "Next" },
  { expr: 'daysUntil(upcoming(data.races, "at").at)', ctx: { data: { races: RACES } }, expected: 4 },
  { expr: 'upcoming(data.races, "day").name', ctx: { data: { races: RACES } }, expected: "Earlier today" },
  { expr: 'upcoming(data.races, "nope").name', ctx: { data: { races: RACES } }, expected: null },
  { expr: 'upcoming(data.races, "at") == null ? "Season over" : "On"', ctx: { data: { races: RACES.slice(0, 2) } }, expected: "Season over" },
  { expr: 'upcoming(data.trip, "at")', expected: null },
  { expr: 'upcoming(data.sessions, "day", "practice, Qualifying").name', ctx: { data: { sessions: SESSIONS } }, expected: "Bahrain Grand Prix" },
  { expr: 'upcoming(data.sessions, "day", "").name', ctx: { data: { sessions: SESSIONS } }, expected: "Bahrain Grand Prix Practice 1" },
  { expr: 'upcoming(data.sessions, "day", "bahrain")', ctx: { data: { sessions: SESSIONS } }, expected: null },
  { expr: 'dateFormat(date.now, "EEE")', expected: "Thu" },
  { expr: 'dateFormat(date.now, "MMM d")', expected: "Dec 10" },
  { expr: 'dateFormat(date.now, "MMMM d")', expected: "December 10" },
  { expr: 'dateFormat(date.now, "HH:mm")', expected: "09:30" },
  { expr: 'dateFormat(date.now, "h:mm a")', expected: "9:30 AM" },
  { expr: 'dateFormat(date.now, "EEE, MMM d")', expected: "Thu, Dec 10" },
  { expr: 'dateFormat(date.now, "EEE HH:mm")', expected: "Thu 09:30" },
  { expr: 'dateFormat(date.now, "YYYY")', expected: null },
  { expr: 'dateFormat(date.now, "EEE HH:mm", "Asia/Tokyo")', expected: "Thu 18:30" },
  { expr: 'dateFormat("2026-12-24 20:00", "EEE HH:mm")', expected: "Thu 20:00" },
  { expr: 'dateFormat("2026-12-24 20:00", "EEE HH:mm", "Asia/Tokyo")', expected: "Fri 05:00" },
  { expr: 'dateFormat(date.now, "h:mm a", "America/New_York")', expected: "4:30 AM" },
  { expr: 'dateFormat("2026-07-01T12:00:00Z", "HH:mm", "Europe/London")', expected: "13:00" },
  { expr: 'dateFormat(date.now, "HH:mm", "EST")', expected: null },
  { expr: 'dateFormat(date.now, "HH:mm", "Mars/Base")', expected: null },
  { expr: 'format(3598.84, "#,##0.00")', expected: "3,598.84" },
  { expr: '"a\\nb"', expected: "a\nb" },
  { expr: '"\\u0041"', expected: "A" },
  { expr: '"quote: \\""', expected: 'quote: "' },
  { expr: longOk, expected: 40 },
  { expr: longOver, expected: null },
  { expr: "1 + 2 == 3 && 4 > 3 ? \"yes\" : \"no\"", expected: "yes" },
  { expr: "!countdown.isPast", expected: true },
  { expr: "weather.temp - weather.low", expected: 6 },
  { expr: "calendar.todayCount", expected: 4 },
  { expr: "calendar.next.title", expected: "Review" },
  { expr: "calendar.next.isAllDay", expected: false },
  { expr: "calendar.next.location", expected: "Office" },
  { expr: "calendar.status", expected: "ok" },
  { expr: "calendar.hasAccess", expected: true },
  { expr: "calendar.events[0].title", expected: "All hands" },
  { expr: "calendar.events[2].title", expected: "Review" },
  { expr: "len(calendar.events)", expected: 4 },
  { expr: 'dateFormat(calendar.next.start, "HH:mm")', expected: "11:00" },
  { expr: "calendar.events[9]", expected: null },
  { expr: "reminders.openCount", expected: 5 },
  { expr: "reminders.dueTodayCount", expected: 2 },
  { expr: "reminders.overdueCount", expected: 1 },
  { expr: "reminders.dueToday[0].title", expected: "Buy gifts" },
  { expr: "reminders.dueToday[1].title", expected: "Submit report" },
  { expr: "reminders.overdue[0].title", expected: "Pay rent" },
  { expr: "reminders.status", expected: "ok" },
  { expr: "reminders.hasAccess", expected: true },
  // Normalized sort: the all-day event's raw start (15:00Z) is after the
  // timed 06:00 event, but its normalized start (local midnight) is
  // earlier, so it sorts first in today.
  {
    expr: "calendar.events[0].title",
    ctx: {
      calendar: calendarValue([
        { title: "Early shift", start: new Date("2026-12-10T06:00:00Z"), end: new Date("2026-12-10T07:00:00Z"), location: null, isAllDay: false },
        { title: "All-day retreat", start: new Date("2026-12-10T15:00:00Z"), end: new Date("2026-12-11T00:00:00Z"), location: null, isAllDay: true },
      ]),
    },
    expected: "All-day retreat",
  },
  {
    expr: "calendar.events[1].title",
    ctx: {
      calendar: calendarValue([
        { title: "Early shift", start: new Date("2026-12-10T06:00:00Z"), end: new Date("2026-12-10T07:00:00Z"), location: null, isAllDay: false },
        { title: "All-day retreat", start: new Date("2026-12-10T15:00:00Z"), end: new Date("2026-12-11T00:00:00Z"), location: null, isAllDay: true },
      ]),
    },
    expected: "Early shift",
  },
  // Next-event pick uses normalized keys: the all-day event normalizes to
  // Dec 11 local midnight with a Dec 12 normalized end, ahead of the long
  // timed event that runs to Dec 13.
  {
    expr: "calendar.next.title",
    ctx: {
      calendar: calendarValue([
        { title: "Long haul", start: new Date("2026-12-11T05:00:00Z"), end: new Date("2026-12-13T00:00:00Z"), location: null, isAllDay: false },
        { title: "All-day summit", start: new Date("2026-12-11T12:00:00Z"), end: new Date("2026-12-12T00:00:00Z"), location: null, isAllDay: true },
      ]),
    },
    expected: "All-day summit",
  },
  // A multi-day all-day event covers each day of its window, so Dec 10
  // (BASE_NOW) is inside a Dec 10 to Dec 13 all-day event.
  {
    expr: "calendar.todayCount",
    ctx: {
      calendar: calendarValue([
        { title: "Conference", start: new Date("2026-12-10T00:00:00Z"), end: new Date("2026-12-13T00:00:00Z"), location: "Center", isAllDay: true },
      ]),
    },
    expected: 1,
  },
  { expr: "health.steps", ctx: HEALTH_CTX, expected: 8420 },
  { expr: "health.distance", ctx: HEALTH_CTX, expected: 6100 },
  { expr: "health.sleepMinutes", ctx: HEALTH_CTX, expected: 452 },
  { expr: "health.sleepAverageMinutes", ctx: HEALTH_CTX, expected: 438 },
  { expr: "health.sleepLabel", ctx: HEALTH_CTX, expected: "Dec 9 – Dec 10" },
  { expr: "health.sleepMinutes + 8", ctx: HEALTH_CTX, expected: 460 },
  { expr: 'health.steps > 8000 ? "Goal" : "Keep going"', ctx: HEALTH_CTX, expected: "Goal" },
  { expr: 'format(health.steps, "#,##0")', ctx: HEALTH_CTX, expected: "8,420" },
  { expr: "health.distance", ctx: { health: { steps: 3200 } }, expected: null },
  { expr: "web.price", ctx: WEB_CTX, expected: 232.14 },
  { expr: 'web.price > web.changePct ? "Up" : "Down"', ctx: WEB_CTX, expected: "Up" },
  { expr: "web.toString", ctx: WEB_CTX, expected: null },
  { expr: "state.glasses + 1", ctx: { state: { glasses: 2 } }, expected: 3 },
  { expr: "state.missing == null", ctx: { state: { glasses: 2 } }, expected: true },
  { expr: "state.missing == null", expected: true },
  { expr: "state.goalMet ? \"done\" : \"tap\"", ctx: { state: { goalMet: true } }, expected: "done" },
  { expr: 'state.note + "!"', ctx: { state: { note: "hi" } }, expected: "hi!" },
  { expr: 'dateFormat(state.glassesChangedAt, "HH:mm")', ctx: { state: { glasses: 2, glassesChangedAt: new Date("2026-12-10T09:30:00Z") } }, expected: "09:30" },
  { expr: 'state.glassesChangedAt == null ? "none" : "tapped"', ctx: { state: { glassesChangedAt: new Date("2026-12-10T09:30:00Z") } }, expected: "tapped" },
  { expr: "max(web.prices)", ctx: { web: { prices: [3, 9.5, 4] } }, expected: 9.5 },
  { expr: "min(web.prices)", ctx: { web: { prices: [3, 9.5, 4] } }, expected: 3 },
  { expr: "max(web.prices)", ctx: { web: { prices: [3, "x"] } }, expected: null },
  { expr: "min(web.prices)", ctx: { web: { prices: [] } }, expected: null },
  { expr: 'dateFormat(web.at, "MMM d, HH:mm")', ctx: { web: { at: 1765359000 } }, expected: "Dec 10, 09:30" },
  { expr: 'dateFormat(web.at, "MMM d, HH:mm")', ctx: { web: { at: 1765359000000 } }, expected: "Dec 10, 09:30" },
  { expr: 'dateFormat(web.at, "MMM d")', ctx: { web: { at: 42 } }, expected: null },
  { expr: "sum(web.wins)", ctx: { web: { wins: ["1", "2", 3] } }, expected: 6 },
  { expr: "count(web.finishes, \"<=\", 3)", ctx: { web: { finishes: ["1", "3", "12", "R", 2, null] } }, expected: 3 },
  { expr: "count(web.finishes, \"==\", \"R\")", ctx: { web: { finishes: ["1", "R", "R"] } }, expected: 2 },
  { expr: "count(web.finishes, \"~\", 3)", ctx: { web: { finishes: [1] } }, expected: null },
  { expr: "sum(state.r1, state.r2, state.r3, 2)", ctx: { state: { r1: 4, r3: "1" } }, expected: 7 },
  { expr: "sum(state.r1, state.note)", ctx: { state: { r1: 4, note: "hi" } }, expected: null },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "11:45" } }, expected: 135 },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "6:03 PM" } }, expected: 513 },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "09:00" } }, expected: -30 },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "2026-12-11" } }, expected: 870 },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "2026-12-10T10:00:00Z" } }, expected: 30 },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: 1796895000 } }, expected: 0 },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "soon" } }, expected: null },
  { expr: "minutesUntil(web.at)", ctx: { web: { at: "25:10" } }, expected: null },
  { expr: "reverse(web.p)", ctx: { web: { p: [3, 1, 2] } }, expected: [2, 1, 3] },
  { expr: "reverse(web.p)", ctx: { web: { p: "abc" } }, expected: null },
];
