// Expression context builder. Fills date, countdown, weather, health,
// web, calendar, reminders, and data for one timeline entry using
// Intl.DateTimeFormat so it runs the same in Node and Deno. The default
// time zone is UTC for deterministic tests. Health is omitted entirely
// when the design has no bindings.health or no sample is provided:
// never a sample, never 0. Web is omitted entirely when the design has
// no bindings.web.mappings or no web values are provided: never a
// sample, never a default.

import type { Ctx, Value } from "./expr.ts";
import type { WidgetStateInput } from "./types.ts";

export type WeatherHourly = { hour: string; temp: number; symbol: string };

export type WeatherSample = {
  place: string;
  temp: number;
  high: number;
  low: number;
  condition: string;
  symbol: string;
  hourly?: WeatherHourly[];
};

export type CalendarEventSample = { title: string; start: Date; end: Date; location: string | null; isAllDay: boolean };
export type CalendarSample = { events: CalendarEventSample[]; calendarStatus: string };
export type ReminderSampleItem = { title: string; dueDate: Date | null };
export type RemindersSample = { openReminders: ReminderSampleItem[]; remindersStatus: string };

export type HealthSample = {
  steps?: number;
  distance?: number;
  sleepMinutes?: number;
  sleepAverageMinutes?: number;
  sleepLabel?: string;
};

const MONTHS_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const MONTHS_LONG = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const WEEKDAYS_LONG = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const WEEKDAY_INDEX: { [k: string]: number } = { Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6 };

export const SAMPLE_WEATHER: WeatherSample = {
  place: "Lisbon",
  temp: 21,
  high: 24,
  low: 15,
  condition: "Clear",
  symbol: "sun.max.fill",
};

function validTimeZone(tz: string): string {
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: tz });
    return tz;
  } catch {
    return "UTC";
  }
}

type Parts = {
  year: number; month: number; day: number;
  hour: number; minute: number; second: number;
  weekdayShort: string; monthLong: string; weekdayLong: string;
};

function partsInTz(date: Date, tz: string): Parts {
  const fmt = new Intl.DateTimeFormat("en-US", {
    timeZone: tz,
    year: "numeric", month: "numeric", day: "numeric",
    hour: "numeric", minute: "2-digit", second: "2-digit",
    hourCycle: "h23", weekday: "short",
  });
  const raw: { [k: string]: string } = {};
  for (const p of fmt.formatToParts(date)) raw[p.type] = p.value;
  const monthName = raw.month;
  return {
    year: Number(raw.year),
    month: Number(raw.month),
    day: Number(raw.day),
    hour: Number(raw.hour) % 24,
    minute: Number(raw.minute),
    second: Number(raw.second),
    weekdayShort: raw.weekday,
    monthLong: MONTHS_LONG.includes(monthName) ? monthName : MONTHS_LONG[Number(raw.month) - 1],
    weekdayLong: WEEKDAYS_LONG[WEEKDAY_INDEX[raw.weekday] ?? 0],
  };
}

// Instant of local midnight for a wall-clock date in tz, found by
// measuring the tz offset at a guess and correcting (converges in a
// couple of passes, including across DST transitions).
function startOfDayForYMD(year: number, month: number, day: number, tz: string): Date {
  const targetUtc = Date.UTC(year, month - 1, day, 0, 0, 0);
  let guess = targetUtc;
  for (let i = 0; i < 3; i++) {
    const gp = partsInTz(new Date(guess), tz);
    const gpAsUtc = Date.UTC(gp.year, gp.month - 1, gp.day, gp.hour, gp.minute, gp.second);
    const offset = gpAsUtc - Math.floor(guess / 1000) * 1000;
    const next = targetUtc - offset;
    if (next === guess) break;
    guess = next;
  }
  return new Date(guess);
}

function startOfDayInTz(date: Date, tz: string): Date {
  const p = partsInTz(date, tz);
  return startOfDayForYMD(p.year, p.month, p.day, tz);
}

function startOfNextDayInTz(date: Date, tz: string): Date {
  const p = partsInTz(date, tz);
  const nd = new Date(Date.UTC(p.year, p.month - 1, p.day + 1));
  return startOfDayForYMD(nd.getUTCFullYear(), nd.getUTCMonth() + 1, nd.getUTCDate(), tz);
}

function isPlainObject(v: unknown): v is { [k: string]: unknown } {
  return v !== null && typeof v === "object" && !Array.isArray(v);
}

function defaultHourly(nowParts: Parts, temp: number, symbol: string): WeatherHourly[] {
  const offsets = [0, 1, 2, 1, -1, -3];
  const out: WeatherHourly[] = [];
  for (let i = 0; i < 6; i++) {
    const hour = (nowParts.hour + 1 + i) % 24;
    out.push({
      hour: `${String(hour).padStart(2, "0")}:00`,
      temp: temp + offsets[i],
      symbol,
    });
  }
  return out;
}

export function buildContext(
  design: unknown,
  opts: { now: Date; timeZone?: string; weather?: WeatherSample; health?: HealthSample; web?: { [alias: string]: Value }; calendar?: CalendarSample; reminders?: RemindersSample; state?: WidgetStateInput },
): Ctx {
  const tz = validTimeZone(opts.timeZone ?? "UTC");
  const now = opts.now;
  const p = partsInTz(now, tz);
  const weekdayNum = (WEEKDAY_INDEX[p.weekdayShort] ?? 0) + 1;
  const dayOfYear = Math.round(
    (Date.UTC(p.year, p.month - 1, p.day) - Date.UTC(p.year, 0, 1)) / 86400000,
  ) + 1;

  const dateObj: { [k: string]: Value } = {
    now,
    year: p.year,
    month: p.month,
    day: p.day,
    weekday: weekdayNum,
    hour: p.hour,
    minute: p.minute,
    monthName: MONTHS_LONG[p.month - 1],
    weekdayName: WEEKDAYS_LONG[WEEKDAY_INDEX[p.weekdayShort] ?? 0],
    dayOfYear,
    isWeekend: weekdayNum === 1 || weekdayNum === 7,
  };

  const ctx: Ctx = {};
  ctx["date"] = dateObj;

  let dataObj: { [k: string]: Value } = {};
  let countdownTarget: string | null = null;
  let hasCalendarBinding = false;
  let hasRemindersBinding = false;
  let healthMetrics: unknown[] | null = null;
  let webAliases: string[] | null = null;
  if (isPlainObject(design)) {
    if (isPlainObject(design["data"])) dataObj = design["data"] as { [k: string]: Value };
    const bindings = design["bindings"];
    if (isPlainObject(bindings) && isPlainObject(bindings["countdown"])) {
      const target = bindings["countdown"]["target"];
      if (typeof target === "string" && target.length > 0) countdownTarget = target;
    }
    if (isPlainObject(bindings)) {
      hasCalendarBinding = isPlainObject(bindings["calendar"]);
      hasRemindersBinding = isPlainObject(bindings["reminders"]);
    }
    // The health binding counts only with a non-empty metrics array,
    // matching the Swift decoder, which rejects an empty metrics list.
    if (isPlainObject(bindings) && isPlainObject(bindings["health"])) {
      const metrics = bindings["health"]["metrics"];
      if (Array.isArray(metrics) && metrics.length > 0) healthMetrics = metrics;
    }
    // The binding counts only with a non-empty mappings object, mirroring
    // the health gate above (the schema requires at least one mapping).
    if (isPlainObject(bindings) && isPlainObject(bindings["web"])) {
      const mappings = bindings["web"]["mappings"];
      if (isPlainObject(mappings) && Object.keys(mappings).length > 0) {
        webAliases = Object.keys(mappings);
      }
    }
  }

  if (countdownTarget !== null) {
    const targetDate = new Date(countdownTarget);
    if (!Number.isNaN(targetDate.getTime())) {
      const diffMs = targetDate.getTime() - now.getTime();
      const totalSeconds = Math.trunc(diffMs / 1000);
      const days = Math.trunc(totalSeconds / 86400);
      const remAfterDays = totalSeconds % 86400;
      const hours = Math.trunc(remAfterDays / 3600);
      const remAfterHours = remAfterDays % 3600;
      const minutes = Math.trunc(remAfterHours / 60);
      const tp = partsInTz(targetDate, tz);
      ctx["countdown"] = {
        days,
        hours,
        minutes,
        totalHours: Math.trunc(totalSeconds / 3600),
        isPast: diffMs <= 0,
        targetLabel: `${MONTHS_SHORT[tp.month - 1]} ${tp.day}, ${tp.year}`,
      };
    }
  }

  const weather = opts.weather ?? SAMPLE_WEATHER;
  const hourly = weather.hourly ?? defaultHourly(p, weather.temp, weather.symbol);
  ctx["weather"] = {
    temp: weather.temp,
    high: weather.high,
    low: weather.low,
    condition: weather.condition,
    symbol: weather.symbol,
    place: weather.place,
    hourly: hourly.map((h) => ({ hour: h.hour, temp: h.temp, symbol: h.symbol })),
  };

  if (healthMetrics !== null && opts.health !== undefined && opts.health !== null) {
    // Only fields whose metric the binding asks for reach the context.
    const bound = (metric: string): boolean => healthMetrics.includes(metric);
    const healthObj: { [k: string]: Value } = {};
    const sample = opts.health;
    if (bound("steps") && typeof sample.steps === "number" && Number.isFinite(sample.steps)) {
      healthObj["steps"] = sample.steps;
    }
    if (bound("distance") && typeof sample.distance === "number" && Number.isFinite(sample.distance)) {
      healthObj["distance"] = sample.distance;
    }
    if (bound("sleep")) {
      for (const key of ["sleepMinutes", "sleepAverageMinutes"] as const) {
        const v = sample[key];
        if (typeof v === "number" && Number.isFinite(v)) healthObj[key] = v;
      }
      if (typeof sample.sleepLabel === "string" && sample.sleepLabel.length > 0) {
        healthObj["sleepLabel"] = sample.sleepLabel;
      }
    }
    ctx["health"] = healthObj;
  }

  if (webAliases !== null && opts.web !== undefined && opts.web !== null) {
    // Only aliases the binding maps reach the context.
    const webObj: { [k: string]: Value } = {};
    for (const alias of webAliases) {
      if (Object.prototype.hasOwnProperty.call(opts.web, alias)) {
        webObj[alias] = opts.web[alias];
      }
    }
    ctx["web"] = webObj;
  }
  if (hasCalendarBinding || hasRemindersBinding) {
    const todayStart = startOfDayInTz(now, tz);
    const tomorrowStart = startOfNextDayInTz(now, tz);
    const todayStartMs = todayStart.getTime();
    const tomorrowStartMs = tomorrowStart.getTime();
    const nowMs = now.getTime();

    if (hasCalendarBinding) {
      const status = opts.calendar?.calendarStatus ?? "unavailable";
      const rawEvents = status === "ok" ? (opts.calendar?.events ?? []) : [];
      // Normalized window: all-day events snap to [startOfDay(start),
      // startOfDay(end)) in tz (one day when end is at or before the start
      // day), timed events keep [start, end). Sorting, today membership,
      // and next-event picking all use this window.
      const normalizedWindow = (e: CalendarEventSample): [number, number] => {
        if (!e.isAllDay) return [e.start.getTime(), e.end.getTime()];
        const s = startOfDayInTz(e.start, tz).getTime();
        let en = startOfDayInTz(e.end, tz).getTime();
        if (en <= s) en = startOfNextDayInTz(e.start, tz).getTime();
        return [s, en];
      };
      const decorated = rawEvents.map((e) => ({ e, w: normalizedWindow(e) }));
      decorated.sort((a, b) => {
        if (a.w[0] !== b.w[0]) return a.w[0] - b.w[0];
        if (a.w[1] !== b.w[1]) return a.w[1] - b.w[1];
        return a.e.title < b.e.title ? -1 : a.e.title > b.e.title ? 1 : 0;
      });
      const today = decorated
        .filter((d) => d.w[0] < tomorrowStartMs && d.w[1] > todayStartMs)
        .map((d) => d.e);
      const nextEvent = decorated.find((d) => d.w[0] >= nowMs)?.e;
      const toValue = (e: CalendarEventSample): { [k: string]: Value } => ({
        title: e.title,
        start: e.start,
        end: e.end,
        location: e.location,
        isAllDay: e.isAllDay,
      });
      ctx["calendar"] = {
        events: today.map(toValue),
        next: nextEvent
          ? toValue(nextEvent)
          : { title: null, start: null, end: null, location: null, isAllDay: null },
        todayCount: today.length,
        status,
        hasAccess: status === "ok",
      };
    }

    if (hasRemindersBinding) {
      const status = opts.reminders?.remindersStatus ?? "unavailable";
      const open = status === "ok" ? (opts.reminders?.openReminders ?? []) : [];
      const dueToday = open.filter(
        (r) => r.dueDate !== null && r.dueDate.getTime() >= todayStartMs && r.dueDate.getTime() < tomorrowStartMs,
      );
      const overdue = open.filter((r) => r.dueDate !== null && r.dueDate.getTime() < todayStartMs);
      const toValue = (r: ReminderSampleItem): { [k: string]: Value } => ({
        title: r.title,
        dueDate: r.dueDate,
      });
      ctx["reminders"] = {
        openCount: open.length,
        dueTodayCount: dueToday.length,
        overdueCount: overdue.length,
        dueToday: dueToday.map(toValue),
        overdue: overdue.map(toValue),
        status,
        hasAccess: status === "ok",
      };
    }
  }

  ctx["data"] = dataObj;

  const stateObj: { [k: string]: Value } = {};
  if (opts.state) {
    for (const [k, v] of Object.entries(opts.state.values)) stateObj[k] = v;
    // System entries win on collision: a changedAt date overwrites a value
    // stored under the same derived "<key>ChangedAt" name.
    for (const [k, v] of Object.entries(opts.state.changedAt ?? {})) {
      stateObj[`${k}ChangedAt`] = v;
    }
  }
  ctx["state"] = stateObj;
  ctx["__timeZone"] = tz;
  return ctx;
}
