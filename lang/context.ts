// Expression context builder. Fills date, countdown, weather, and data
// for one timeline entry using Intl.DateTimeFormat so it runs the same
// in Node and Deno. The default time zone is UTC for deterministic tests.

import type { Ctx, Value } from "./expr.ts";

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
  opts: { now: Date; timeZone?: string; weather?: WeatherSample },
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
  let sunLat: number | null = null;
  let sunLon: number | null = null;
  if (isPlainObject(design)) {
    if (isPlainObject(design["data"])) dataObj = design["data"] as { [k: string]: Value };
    const bindings = design["bindings"];
    if (isPlainObject(bindings) && isPlainObject(bindings["countdown"])) {
      const target = bindings["countdown"]["target"];
      if (typeof target === "string" && target.length > 0) countdownTarget = target;
    }
    if (isPlainObject(bindings) && isPlainObject(bindings["sun"])) {
      const lat = bindings["sun"]["lat"];
      const lon = bindings["sun"]["lon"];
      if (typeof lat === "number" && typeof lon === "number") {
        sunLat = lat;
        sunLon = lon;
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

  ctx["data"] = dataObj;
  ctx["__timeZone"] = tz;
  return ctx;
}
