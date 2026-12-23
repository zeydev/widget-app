// Expression context builder. Fills date, countdown, weather, health,
// web, calendar, reminders, and data for one timeline entry using
// Intl.DateTimeFormat so it runs the same in Node and Deno. The default
// time zone is UTC for deterministic tests. Health is omitted entirely
// when the design has no bindings.health or no sample is provided:
// never a sample, never 0. Web is omitted entirely when the design has
// no bindings.web.mappings or no web values are provided: never a
// sample, never a default.

import { MAX_LIST_ITEMS } from "./limits.ts";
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
  heartRate?: number;
  restingHeartRate?: number;
  hrv?: number;
  spo2?: number;
  respiratoryRate?: number;
  vo2Max?: number;
  activeEnergy?: number;
  basalEnergy?: number;
  exerciseMinutes?: number;
  standHours?: number;
  weight?: number;
  height?: number;
  flightsClimbed?: number;
  walkingSpeed?: number;
  stepLength?: number;
  bodyMassIndex?: number;
  latestWorkoutMinutesAgo?: number;
  latestWorkoutMinutes?: number;
  latestWorkoutEnergy?: number;
  latestWorkoutName?: string;
  deepSleepMinutes?: number;
  remSleepMinutes?: number;
  coreSleepMinutes?: number;
  awakeMinutes?: number;
  waterLiters?: number;
  mindfulMinutes?: number;
  moveGoal?: number;
  exerciseGoal?: number;
  standGoal?: number;
  /** Seven daily totals per field, oldest first, today last. */
  week?: { [field: string]: number[] };
  lastWeek?: { [field: string]: number[] };
};

export type LocationSample = {
  latitude: number;
  longitude: number;
  place?: string;
  accuracyMeters?: number;
  speedMetersPerSecond?: number;
  altitudeMeters?: number;
  courseDegrees?: number;
  timestamp: Date;
};

export type BirthdaySample = { name: string; nextDate: Date; turningAge: number | null; daysUntil: number };
export type ContactsSample = { birthdays: BirthdaySample[]; status: string };
export type PhotoSample = { assetID: string; mode: string; takenAt?: Date; place?: string };
export type FocusSample = { isOn?: boolean; status: "ok" | "denied" | "unavailable" };
export type MusicItemSample = { title: string; artist?: string; album?: string };
export type MusicSample = { items?: MusicItemSample[]; status: "ok" | "denied" | "unavailable" };

// Mirrors MusicContextData.maxItems in WidgetCore.
export const MUSIC_MAX_ITEMS = 10;
export type HomeItemSample = { name: string; room?: string; kind: string; value?: string | number };
export type HomeSample = { name?: string; items?: HomeItemSample[]; lightsOn?: number; temperature?: number; status: "ok" | "denied" | "unavailable" };

// Mirrors HomeContextData.maxItems in WidgetCore.
export const HOME_MAX_ITEMS = 12;
export type MotionSample = { steps?: number; floorsAscended?: number; floorsDescended?: number; distanceMeters?: number; activity?: string; isStationary?: boolean };
export type BatterySample = { level?: number; isCharging: boolean; state: string };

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

function clamp01(v: number): number {
  return Math.min(1, Math.max(0, v));
}

/**
 * Sunrise/sunset for one date and place via the NOAA solar calculator
 * (fractional-year series, accurate to a couple of minutes). `lat` and
 * `lon` are degrees; the result instants are absolute, so the caller's
 * time zone only affects which calendar date the computation uses.
 */
export function solarTimes(
  year: number,
  month: number,
  day: number,
  dayOfYear: number,
  hour: number,
  latDeg: number,
  lonDeg: number,
): { sunrise: Date; sunset: Date } {
  const gamma = ((2 * Math.PI) / 365) * (dayOfYear - 1 + (hour - 12) / 24);
  const eqtime =
    229.18 *
    (0.000075 +
      0.001868 * Math.cos(gamma) -
      0.032077 * Math.sin(gamma) -
      0.014615 * Math.cos(2 * gamma) -
      0.040849 * Math.sin(2 * gamma));
  const decl =
    0.006918 -
    0.399912 * Math.cos(gamma) +
    0.070257 * Math.sin(gamma) -
    0.006758 * Math.cos(2 * gamma) +
    0.000907 * Math.sin(2 * gamma) -
    0.002697 * Math.cos(3 * gamma) +
    0.00148 * Math.sin(3 * gamma);
  const latRad = (latDeg * Math.PI) / 180;
  const cosHA =
    Math.cos((90.833 * Math.PI) / 180) / (Math.cos(latRad) * Math.cos(decl)) -
    Math.tan(latRad) * Math.tan(decl);
  const clamped = Math.min(1, Math.max(-1, cosHA));
  const haDeg = (Math.acos(clamped) * 180) / Math.PI;
  const solarNoonMin = 720 - 4 * lonDeg - eqtime;
  const base = Date.UTC(year, month - 1, day);
  return {
    sunrise: new Date(base + (solarNoonMin - 4 * haDeg) * 60000),
    sunset: new Date(base + (solarNoonMin + 4 * haDeg) * 60000),
  };
}

function clockLabel(date: Date, tz: string): string {
  return new Intl.DateTimeFormat("en-US", {
    timeZone: tz,
    hour: "numeric",
    minute: "2-digit",
    hour12: true,
  }).format(date);
}

export function buildContext(
  design: unknown,
  opts: { now: Date; timeZone?: string; weather?: WeatherSample; health?: HealthSample; web?: { [alias: string]: Value }; calendar?: CalendarSample; reminders?: RemindersSample; location?: LocationSample; contacts?: ContactsSample; photos?: PhotoSample; motion?: MotionSample; focus?: FocusSample; music?: MusicSample; home?: HomeSample; feed?: { [alias: string]: Value }; battery?: BatterySample; state?: WidgetStateInput },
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
  let hasLocationBinding = false;
  let hasContactsBinding = false;
  let hasPhotosBinding = false;
  let hasMotionBinding = false;
  let hasFocusBinding = false;
  let hasMusicBinding = false;
  let hasHomeBinding = false;
  let feedAliases: string[] | null = null;
  let healthMetrics: unknown[] | null = null;
  let webAliases: string[] | null = null;
  let sunLat: number | null = null;
  let sunLon: number | null = null;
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
      hasLocationBinding = isPlainObject(bindings["location"]);
      hasContactsBinding = isPlainObject(bindings["contacts"]);
      hasPhotosBinding = isPlainObject(bindings["photos"]);
      hasMotionBinding = isPlainObject(bindings["motion"]);
      hasFocusBinding = isPlainObject(bindings["focus"]);
      hasMusicBinding = isPlainObject(bindings["music"]);
      hasHomeBinding = isPlainObject(bindings["home"]);
    }
    // The feed binding counts only with a non-empty mappings object,
    // mirroring the web gate above (the schema requires at least one mapping).
    if (isPlainObject(bindings) && isPlainObject(bindings["feed"])) {
      const mappings = bindings["feed"]["mappings"];
      if (isPlainObject(mappings) && Object.keys(mappings).length > 0) {
        feedAliases = Object.keys(mappings);
      }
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
    if (isPlainObject(bindings) && isPlainObject(bindings["sun"])) {
      const lat = bindings["sun"]["lat"];
      const lon = bindings["sun"]["lon"];
      if (typeof lat === "number" && typeof lon === "number") {
        sunLat = lat;
        sunLon = lon;
        // With the location binding, sun follows the user. lat/lon are the fallback.
        if (hasLocationBinding && opts.location) {
          sunLat = opts.location.latitude;
          sunLon = opts.location.longitude;
        }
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

  if (sunLat !== null && sunLon !== null) {
    const { sunrise, sunset } = solarTimes(p.year, p.month, p.day, dayOfYear, p.hour, sunLat, sunLon);
    const spanMs = sunset.getTime() - sunrise.getTime();
    ctx["sun"] = {
      sunrise,
      sunset,
      sunriseLabel: clockLabel(sunrise, tz),
      sunsetLabel: clockLabel(sunset, tz),
      isDay: now.getTime() >= sunrise.getTime() && now.getTime() <= sunset.getTime(),
      progress: spanMs > 0 ? clamp01((now.getTime() - sunrise.getTime()) / spanMs) : 0,
      sunsetInMinutes: Math.trunc((sunset.getTime() - now.getTime()) / 60000),
      sunriseInMinutes: Math.trunc((sunrise.getTime() - now.getTime()) / 60000),
      dayLengthMinutes: Math.trunc(spanMs / 60000),
    };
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
      for (const key of ["deepSleepMinutes", "remSleepMinutes", "coreSleepMinutes", "awakeMinutes"] as const) {
        const v = sample[key];
        if (typeof v === "number" && Number.isFinite(v)) healthObj[key] = v;
      }
    }
    if (bound("workouts") && sample.latestWorkoutName) healthObj["latestWorkoutName"] = sample.latestWorkoutName;
    for (const key of ["week", "lastWeek"] as const) {
      const days = Object.entries(sample[key] ?? {}).filter(([field]) => bound(field === "sleepMinutes" ? "sleep" : field));
      if (days.length > 0) healthObj[key] = Object.fromEntries(days);
    }
    // One-metric fields: binding metric name maps to sample field name.
    const single: Array<[string, keyof HealthSample]> = [
      ["heartRate", "heartRate"],
      ["restingHeartRate", "restingHeartRate"],
      ["hrv", "hrv"],
      ["spo2", "spo2"],
      ["respiratoryRate", "respiratoryRate"],
      ["vo2Max", "vo2Max"],
      ["activeEnergy", "activeEnergy"],
      ["basalEnergy", "basalEnergy"],
      ["exerciseMinutes", "exerciseMinutes"],
      ["standHours", "standHours"],
      ["weight", "weight"],
      ["height", "height"],
      ["flightsClimbed", "flightsClimbed"],
      ["walkingSpeed", "walkingSpeed"],
      ["stepLength", "stepLength"],
      ["bodyMassIndex", "bodyMassIndex"],
      ["workouts", "latestWorkoutMinutesAgo"],
      ["workouts", "latestWorkoutMinutes"],
      ["workouts", "latestWorkoutEnergy"],
      ["water", "waterLiters"],
      ["mindful", "mindfulMinutes"],
      ["rings", "moveGoal"],
      ["rings", "exerciseGoal"],
      ["rings", "standGoal"],
    ];
    for (const [metric, field] of single) {
      if (!bound(metric)) continue;
      const v = sample[field];
      if (typeof v === "number" && Number.isFinite(v)) healthObj[field] = v;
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
      // The window is whole days counting today, so 7 days never shows one weekday twice.
      const binding = (design as { bindings: { calendar: { lookaheadDays?: unknown } } }).bindings.calendar;
      const days = typeof binding.lookaheadDays === "number" ? binding.lookaheadDays : 7;
      const lastMs = startOfDayInTz(new Date(todayStartMs + (days + 0.5) * 86400000), tz).getTime();
      ctx["calendar"] = {
        events: today.map(toValue),
        upcoming: decorated.filter((d) => d.w[1] > nowMs && d.w[0] < lastMs).slice(0, MAX_LIST_ITEMS).map((d) => toValue(d.e)),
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

  if (hasLocationBinding && opts.location !== undefined && opts.location !== null) {
    const loc = opts.location;
    // Mirrors Swift LocationData.evalValue: ageMinutes is computed at the
    // entry time, and optional fields appear only when the fix carries
    // them. The namespace is omitted entirely without a binding or a fix.
    const locObj: { [k: string]: Value } = {
      latitude: loc.latitude,
      longitude: loc.longitude,
      timestamp: loc.timestamp,
      ageMinutes: Math.max(0, (now.getTime() - loc.timestamp.getTime()) / 60000),
    };
    if (typeof loc.place === "string" && loc.place.length > 0) locObj["place"] = loc.place;
    if (typeof loc.accuracyMeters === "number" && Number.isFinite(loc.accuracyMeters)) {
      locObj["accuracyMeters"] = loc.accuracyMeters;
    }
    if (typeof loc.speedMetersPerSecond === "number" && Number.isFinite(loc.speedMetersPerSecond)) {
      locObj["speedMetersPerSecond"] = loc.speedMetersPerSecond;
    }
    if (typeof loc.altitudeMeters === "number" && Number.isFinite(loc.altitudeMeters)) {
      locObj["altitudeMeters"] = loc.altitudeMeters;
    }
    if (typeof loc.courseDegrees === "number" && Number.isFinite(loc.courseDegrees)) {
      locObj["courseDegrees"] = loc.courseDegrees;
    }
    ctx["location"] = locObj;
  }

  if (hasContactsBinding) {
    const status = opts.contacts?.status ?? "unavailable";
    const birthdays = status === "ok" ? (opts.contacts?.birthdays ?? []) : [];
    const toValue = (b: BirthdaySample): { [k: string]: Value } => ({
      name: b.name,
      nextDate: b.nextDate,
      turningAge: b.turningAge,
      daysUntil: b.daysUntil,
    });
    ctx["contacts"] = {
      birthdays: birthdays.map(toValue),
      next: birthdays[0] !== undefined
        ? toValue(birthdays[0])
        : { name: null, nextDate: null, turningAge: null, daysUntil: null },
      status,
      hasAccess: status === "ok",
    };
  }

  if (hasPhotosBinding && opts.photos !== undefined && opts.photos !== null) {
    const ph = opts.photos;
    const photoObj: { [k: string]: Value } = {
      assetID: ph.assetID,
      mode: ph.mode,
    };
    if (ph.takenAt !== undefined) photoObj["takenAt"] = ph.takenAt;
    if (typeof ph.place === "string" && ph.place.length > 0) photoObj["place"] = ph.place;
    ctx["photos"] = photoObj;
  }

  if (hasMotionBinding && opts.motion !== undefined && opts.motion !== null) {
    // Only fields the sample carries reach the context; nil stays absent.
    const mo = opts.motion;
    const motionObj: { [k: string]: Value } = {};
    for (const key of ["steps", "floorsAscended", "floorsDescended", "distanceMeters"] as const) {
      const v = mo[key];
      if (typeof v === "number" && Number.isFinite(v)) motionObj[key] = v;
    }
    if (typeof mo.activity === "string" && mo.activity.length > 0) {
      motionObj["activity"] = mo.activity;
    }
    if (typeof mo.isStationary === "boolean") motionObj["isStationary"] = mo.isStationary;
    ctx["motion"] = motionObj;
  }

  if (hasFocusBinding && opts.focus !== undefined && opts.focus !== null) {
    // status always reaches the context; isOn only when the read succeeded.
    const fo = opts.focus;
    const focusObj: { [k: string]: Value } = { status: fo.status };
    if (fo.status === "ok" && typeof fo.isOn === "boolean") focusObj["isOn"] = fo.isOn;
    ctx["focus"] = focusObj;
  }

  if (hasMusicBinding && opts.music !== undefined && opts.music !== null) {
    // Mirrors Swift MusicContextData.evalValue: status always; items (at
    // most MUSIC_MAX_ITEMS) and latest only when the read succeeded.
    // Missing artist or album stays absent.
    const mu = opts.music;
    const musicObj: { [k: string]: Value } = { status: mu.status };
    if (mu.status === "ok") {
      const toValue = (it: MusicItemSample): { [k: string]: Value } => {
        const o: { [k: string]: Value } = { title: it.title };
        if (typeof it.artist === "string" && it.artist.length > 0) o["artist"] = it.artist;
        if (typeof it.album === "string" && it.album.length > 0) o["album"] = it.album;
        return o;
      };
      const items = (mu.items ?? []).slice(0, MUSIC_MAX_ITEMS).map(toValue);
      musicObj["items"] = items;
      if (items[0] !== undefined) musicObj["latest"] = items[0];
    }
    ctx["music"] = musicObj;
  }

  if (hasHomeBinding && opts.home !== undefined && opts.home !== null) {
    // Mirrors Swift HomeContextData.evalValue: status always; name, items
    // (at most HOME_MAX_ITEMS), lightsOn and temperature only when the
    // read succeeded. A missing room or value stays absent.
    const ho = opts.home;
    const homeObj: { [k: string]: Value } = { status: ho.status };
    if (ho.status === "ok") {
      if (typeof ho.name === "string" && ho.name.length > 0) homeObj["name"] = ho.name;
      homeObj["items"] = (ho.items ?? []).slice(0, HOME_MAX_ITEMS).map((it) => {
        const o: { [k: string]: Value } = { name: it.name, kind: it.kind };
        if (typeof it.room === "string" && it.room.length > 0) o["room"] = it.room;
        if (typeof it.value === "string" || (typeof it.value === "number" && Number.isFinite(it.value))) o["value"] = it.value;
        return o;
      });
      homeObj["lightsOn"] = Math.max(0, Math.floor(ho.lightsOn ?? 0));
      if (typeof ho.temperature === "number" && Number.isFinite(ho.temperature)) homeObj["temperature"] = ho.temperature;
    }
    ctx["home"] = homeObj;
  }

  if (feedAliases !== null && opts.feed !== undefined && opts.feed !== null) {
    // Only aliases the binding maps reach the context, mirroring web.
    const feedObj: { [k: string]: Value } = {};
    for (const alias of feedAliases) {
      if (Object.prototype.hasOwnProperty.call(opts.feed, alias)) {
        feedObj[alias] = opts.feed[alias];
      }
    }
    ctx["feed"] = feedObj;
  }

  // Battery needs no binding: the app publishes the last read, and the
  // namespace is absent until the first successful read lands.
  if (opts.battery !== undefined && opts.battery !== null) {
    const batObj: { [k: string]: Value } = {
      isCharging: opts.battery.isCharging,
      state: opts.battery.state,
    };
    if (typeof opts.battery.level === "number" && Number.isFinite(opts.battery.level)) {
      batObj["level"] = opts.battery.level;
    }
    ctx["battery"] = batObj;
  }

  ctx["data"] = dataObj;

  const stateObj: { [k: string]: Value } = {};
  if (opts.state) {
    // A key ending in Today belongs to one local day.
    const changed = opts.state.changedAt ?? {};
    const dayStart = startOfDayInTz(now, tz).getTime();
    const stale = (k: string): boolean => k.endsWith("Today") && changed[k] !== undefined && new Date(changed[k]).getTime() < dayStart;
    for (const [k, v] of Object.entries(opts.state.values)) if (!stale(k)) stateObj[k] = v;
    // System entries win on collision: a changedAt date overwrites a value
    // stored under the same derived "<key>ChangedAt" name.
    for (const [k, v] of Object.entries(changed)) {
      if (!stale(k)) stateObj[`${k}ChangedAt`] = v;
    }
  }
  ctx["state"] = stateObj;
  ctx["__timeZone"] = tz;
  return ctx;
}
