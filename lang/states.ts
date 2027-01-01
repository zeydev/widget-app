// A widget is reviewed as it looks right now, but it lives on through other
// moments: some taps, everything done, the last day of a countdown, an empty
// calendar. These build copies of a design frozen in those moments. The values
// go into `data`, so any app that can draw the design can draw the copy.

import { buildContext, type CalendarSample, type HealthSample, type RemindersSample } from "./context.ts";
import type { WidgetStateInput } from "./types.ts";
import { evaluate, type Ctx } from "./expr.ts";
import { MAX_LIST_ITEMS } from "./limits.ts";

export type Moment = {
  label: string;
  design: unknown;
  /** The words in it are long stand-ins for the person's own, so an ellipsis on one is fine. */
  longNames?: boolean;
};

type Obj = { [k: string]: unknown };
const isObj = (v: unknown): v is Obj => v !== null && typeof v === "object" && !Array.isArray(v);

function walk(value: unknown, visit: (node: Obj, lists: number[]) => void, data: Obj, lists: number[] = []): void {
  if (Array.isArray(value)) for (const item of value) walk(item, visit, data, lists);
  else if (isObj(value)) {
    // Match renderForeach. A row count is meaningful only for the loop's
    // child. An overlay lives outside the item and index scope.
    const expression = value["type"] === "foreach" ? value["items"] : undefined;
    const source = typeof expression === "string" ? evaluate(expression, { data } as Ctx) : undefined;
    const inside = Array.isArray(source) ? [...lists, Math.min(source.length, MAX_LIST_ITEMS)] : lists;
    visit(value, lists);
    for (const [key,child] of Object.entries(value)) walk(child, visit, data, key === "child" ? inside : lists);
  }
}

type Button = { action: string; amount: number; value: unknown };

/** What the design's own buttons can reach: some of the way, and all of it. */
function tapped(design: Obj): { partly: WidgetStateInput["values"]; full: WidgetStateInput["values"] } | undefined {
  const data = isObj(design["data"]) ? design["data"] : {};
  const buttons = new Map<string, Button[]>();
  walk(design["layouts"], (node) => {
    if (node["type"] !== "button" || typeof node["stateKey"] !== "string") return;
    const amount = typeof node["amount"] === "number" ? node["amount"] : 1;
    buttons.set(node["stateKey"], [...(buttons.get(node["stateKey"]) ?? []), { action: String(node["action"]), amount, value: node["value"] }]);
  }, data);
  if (buttons.size === 0) return undefined;

  const goals = new Map<string, number>();
  const raise = (key: string, goal: number, step: number): void => {
    if (goal >= 2 * step && goal <= 1000 * step) goals.set(key, Math.max(goals.get(key) ?? 0, goal));
  };
  walk(design["layouts"], (node, lists) => {
    for (const text of Object.values(node)) {
      if (typeof text !== "string") continue;
      for (const [key, list] of buttons) {
        if (!new RegExp(`\\bstate\\.${key}\\b`).test(text)) continue;
        const step = Math.min(...list.filter((b) => b.action === "increment").map((b) => b.amount));
        if (!Number.isFinite(step)) continue;
        // A number the count is multiplied by is a unit, such as 250 ml a glass.
        // Beside a clock, 24 and 60 turn minutes into hours and days.
        const clock = text.includes("minutesUntil(");
        for (const [word] of text.matchAll(/(?<![\w.#]|\*\s*)(?:\d+(?:\.\d+)?(?![\w.])|\bdata\.\w+)(?!\w|\s*\*)/g)) {
          const goal = word.startsWith("data.") ? data[word.slice(5)] : Number(word);
          if (clock && (goal === 24 || goal === 60 || goal === 1440)) continue;
          if (typeof goal === "number") raise(key, goal, step);
        }
        if (/\bindex\b/.test(text) && lists.length > 0) raise(key, lists[lists.length - 1] * step, step);
      }
    }
  }, data);

  const partly: WidgetStateInput["values"] = {};
  const full: WidgetStateInput["values"] = {};
  let toggles = 0;
  for (const [key, list] of buttons) {
    const up = list.find((b) => b.action === "increment");
    const set = list.filter((b) => b.action === "set").map((b) => b.value as number | boolean | string);
    if (up) {
      const step = Math.min(...list.filter((b) => b.action === "increment").map((b) => b.amount));
      const goal = goals.get(key) ?? 12 * step;
      full[key] = goal;
      partly[key] = Math.max(1, Math.round(goal / step / 2.5)) * step;
    } else if (set.length > 0) {
      full[key] = set[set.length - 1];
      partly[key] = set[0];
    } else if (list.some((b) => b.action === "toggle")) {
      full[key] = true;
      if (toggles++ % 2 === 0) partly[key] = true;
    }
  }
  return Object.keys(full).length === 0 ? undefined : { partly, full };
}

/** Puts the values of a namespace into `data` and points every expression there. */
function freeze(design: Obj, spaces: { [space: string]: unknown }): Obj {
  const data: Obj = { ...(isObj(design["data"]) ? design["data"] : {}) };
  let layouts = design["layouts"];
  for (const [space, values] of Object.entries(spaces)) {
    // One letter, so an expression near the length limit stays under it.
    const name = [..."stuvwxyzabcdefgh"].find((letter) => !(letter in data)) ?? `now_${space}`;
    const known = JSON.parse(JSON.stringify(values ?? {})) as Obj;
    // A field with no value is null in a live widget, but an unknown one in `data` is an error.
    for (const [, field] of JSON.stringify(design["layouts"]).matchAll(new RegExp(`(?<![\\w.])${space}\\.([A-Za-z]\\w*)`, "g"))) known[field] ??= null;
    data[name] = known;
    const find = new RegExp(`(?<![\\w.])${space}\\.(?=[A-Za-z])`, "g");
    const swap = (value: unknown, key?: string): unknown => {
      if (key === "type" || key === "name" || key === "symbol" || key === "stateKey") return typeof value === "string" && value.includes("{{") ? inExpressions(value, find, `data.${name}.`) : value;
      if (typeof value === "string") return key === "in" || key === "if" || key === "values" || key === "at" ? value.replace(find, `data.${name}.`) : inExpressions(value, find, `data.${name}.`);
      if (Array.isArray(value)) return value.map((item) => swap(item, key));
      if (isObj(value)) return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, swap(v, k)]));
      return value;
    };
    layouts = swap(layouts);
  }
  return { ...design, data, layouts };
}

/** Text around `{{ }}` is prose. A field without braces is one expression. */
const inExpressions = (text: string, find: RegExp, to: string): string =>
  text.includes("{{") ? text.replace(/\{\{[\s\S]*?\}\}/g, (part) => part.replace(find, to)) : /\s[a-z]+\s[a-z]+\s/i.test(text) ? text : text.replace(find, to);

const LONG_EVENTS = ["Quarterly planning review with the design team", "Dentist appointment", "Call with Alexandra about the lease", "Parent teacher conference", "Dinner"];

/** The one date a design counts to, as it is written in it. Several dates are a schedule, which moves on by itself. */
function oneDate(design: Obj): string | undefined {
  const text = JSON.stringify(design);
  if (!/\bcountdown\.|\bdaysUntil\(|\bminutesUntil\(/.test(text)) return undefined;
  const dates = new Set(text.match(/\b20\d\d-\d\d-\d\d(?=\b|T)/g) ?? []);
  return dates.size === 1 ? [...dates][0] : undefined;
}

/** The moments worth looking at for this design, the most telling first. */
export function moments(design: unknown, now: Date, timeZone?: string): Moment[] {
  if (!isObj(design) || !isObj(design["layouts"])) return [];
  const kinds: Moment[][] = [];
  const group = (): Moment[] => { const list: Moment[] = []; kinds.push(list); return list; };
  const text = JSON.stringify(design["layouts"]);
  const uses = (space: string): boolean => new RegExp(`(?<![\\w.])${space}\\.[A-Za-z]`).test(text);
  const bindings = isObj(design["bindings"]) ? design["bindings"] : {};
  const at = (hours: number): Date => new Date(now.getTime() + hours * 3_600_000);

  const taps = tapped(design);
  if (taps) {
    const out = group();
    // A design that counts from the tap is a clock: it is worth seeing early on and long after.
    const clock = /\bminutesUntil\(\s*state\.\w+ChangedAt/.test(text);
    const kinds = clock
      ? [["10 minutes after the last tap", taps.partly, -1 / 6], ["a day after the last tap", taps.full, -26]] as const
      : [["after some taps, 90 minutes after the last one", taps.partly, -1.5], ["everything done, 90 minutes after the last tap", taps.full, -1.5]] as const;
    for (const [label, values, hours] of kinds) {
      const changedAt = Object.fromEntries(Object.keys(values).map((key) => [key, at(hours)]));
      out.push({ label, design: freeze(design, { state: buildContext(design, { now, timeZone, state: { values, changedAt } })["state"] }) });
    }
  }
  const date = oneDate(design);
  if (date) {
    const out = group();
    const day = (days: number): string => new Date(now.getTime() + days * 86_400_000).toISOString().slice(0, 10);
    for (const [label, days] of [["the day after the date", -1], ["one day before the date", 1], ["128 days before the date", 128]] as const)
      out.push({ label, design: JSON.parse(JSON.stringify(design).replaceAll(date, day(days))) });
  }
  if (isObj(bindings["calendar"]) && uses("calendar")) {
    const out = group();
    const busy: CalendarSample = { calendarStatus: "ok", events: LONG_EVENTS.map((title, i) => ({ title, start: at(1 + i * 2), end: at(2 + i * 2), location: "Building 4, room 210", isAllDay: false })) };
    const free: CalendarSample = { calendarStatus: "ok", events: [] };
    for (const [label, calendar] of [["a busy calendar", busy], ["an empty calendar", free]] as const)
      out.push({ label, longNames: true, design: freeze(design, { calendar: buildContext(design, { now, timeZone, calendar })["calendar"] }) });
  }
  if (isObj(bindings["reminders"]) && uses("reminders")) {
    const out = group();
    const busy: RemindersSample = { remindersStatus: "ok", openReminders: LONG_EVENTS.map((title, i) => ({ title, dueDate: at(i === 0 ? -30 : 0) })) };
    const none: RemindersSample = { remindersStatus: "ok", openReminders: [] };
    for (const [label, reminders] of [["many reminders", busy], ["no reminders", none]] as const)
      out.push({ label, longNames: true, design: freeze(design, { reminders: buildContext(design, { now, timeZone, reminders })["reminders"] }) });
  }
  if (isObj(bindings["health"]) && uses("health")) {
    const out = group();
    const week = (day: number): number[] => [0.7, 1.1, 0.4, 0.9, 1.2, 0.8, 1].map((part) => Math.round(day * part));
    const strong: HealthSample = {
      steps: 23456, distance: 18240, sleepMinutes: 512, sleepAverageMinutes: 463, sleepLabel: "8h 32m", heartRate: 128, restingHeartRate: 58, hrv: 64, spo2: 98, respiratoryRate: 15,
      vo2Max: 46, activeEnergy: 1240, basalEnergy: 1720, exerciseMinutes: 118, standHours: 14, weight: 104.5, height: 1.82, flightsClimbed: 32, walkingSpeed: 1.4, stepLength: 0.74, bodyMassIndex: 24.1,
      latestWorkoutMinutesAgo: 190, latestWorkoutMinutes: 75, latestWorkoutEnergy: 640, latestWorkoutName: "Functional Strength Training", deepSleepMinutes: 74, remSleepMinutes: 112, coreSleepMinutes: 326, awakeMinutes: 18,
      waterLiters: 2.75, mindfulMinutes: 25, moveGoal: 600, exerciseGoal: 30, standGoal: 12,
      week: { steps: week(23456), sleepMinutes: week(512), activeEnergy: week(1240), exerciseMinutes: week(118), distance: week(18240) },
      lastWeek: { steps: week(19000), sleepMinutes: week(450), activeEnergy: week(900), exerciseMinutes: week(80), distance: week(15000) },
    };
    for (const [label, health] of [["a big day", strong], ["nothing recorded yet", {}]] as const)
      out.push({ label, design: freeze(design, { health: buildContext(design, { now, timeZone, health })["health"] }) });
  }
  // One of each kind before the second of any, so two pictures say the most.
  const longest = Math.max(0, ...kinds.map((list) => list.length));
  return Array.from({ length: longest }, (_, i) => kinds.flatMap((list) => list.slice(i, i + 1))).flat();
}
