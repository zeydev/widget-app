// What the phone can put on a widget, in one place. The data step reads it as
// text, and code checks every "from the phone" fact against it. Field names
// come from the expression language, so this list cannot drift from it.

import {
  BATTERY_FIELDS, CALENDAR_FIELDS, CONTACTS_FIELDS, COUNTDOWN_FIELDS, DATE_FIELDS, FOCUS_FIELDS, HEALTH_FIELDS, HEALTH_WEEK_FIELDS, HOME_FIELDS,
  LOCATION_FIELDS, MOTION_FIELDS, MUSIC_FIELDS, PHOTOS_FIELDS, REMINDERS_FIELDS, SUN_FIELDS, WEATHER_FIELDS,
} from "./expr.ts";

type Source = { fields: string[]; about: string; items?: Record<string, string[]>; notHere?: string };

export const PHONE_SOURCES: Record<string, Source> = {
  weather: {
    fields: WEATHER_FIELDS, items: { hourly: ["hour", "temp", "symbol"] },
    about: "now and today for one named place. hourly is the next 6 hours",
    notHere: "rain chance, wind, humidity, UV, feels like, any later day",
  },
  sun: { fields: SUN_FIELDS, about: "sunrise and sunset today at fixed coordinates" },
  date: { fields: DATE_FIELDS, about: "the current date and time, here and in any other city or time zone. A world clock needs no lookup, only the city names" },
  countdown: { fields: COUNTDOWN_FIELDS, about: "time to one date", notHere: "the date of an event the user did not give. Look that up, except a holiday on the same date every year, such as Christmas" },
  health: {
    fields: HEALTH_FIELDS, items: { week: HEALTH_WEEK_FIELDS, lastWeek: HEALTH_WEEK_FIELDS },
    about: "today's totals, last night's sleep and the latest readings from Apple Health. week is a total per day for the last 7 days, oldest first and today last, for a chart: workouts is how many each day, so sum(health.week.workouts) is this week's count; restingHeartRate and hrv hold only days with a reading, so draw them as a line without day letters. lastWeek is the 7 days before (no sleep, resting rate or hrv). latestWorkoutName, latestWorkoutMinutes, latestWorkoutEnergy and latestWorkoutMinutesAgo describe the last workout",
    notHere: "days more than two weeks ago, daily history of anything else, and sets, reps or weight lifted",
  },
  calendar: {
    fields: CALENDAR_FIELDS, items: { events: ["title", "start", "end", "location", "isAllDay"], upcoming: ["title", "start", "end", "location", "isAllDay"], next: ["title", "start", "end", "location", "isAllDay"] },
    about: "events is today's list, upcoming is the list from now up to 30 days ahead, next is the next one", notHere: "past days",
  },
  reminders: { fields: REMINDERS_FIELDS, items: { dueToday: ["title", "dueDate"], overdue: ["title", "dueDate"] }, about: "open, due today and overdue reminders" },
  location: { fields: LOCATION_FIELDS, about: "where the phone is now", notHere: "a way to look up web data for that place, because the server never sees it" },
  contacts: {
    fields: CONTACTS_FIELDS, items: { birthdays: ["name", "nextDate", "turningAge", "daysUntil"], next: ["name", "nextDate", "turningAge", "daysUntil"] },
    about: "upcoming birthdays only",
  },
  photos: { fields: PHOTOS_FIELDS, about: "one photo from the library" },
  motion: { fields: MOTION_FIELDS, about: "today's movement" },
  focus: { fields: FOCUS_FIELDS, about: "whether a Focus is on" },
  music: { fields: MUSIC_FIELDS, items: { items: ["title", "artist", "album"], latest: ["title", "artist", "album"] }, about: "recently played Apple Music songs", notHere: "what is playing right now" },
  home: { fields: HOME_FIELDS, items: { items: ["name", "room", "kind", "value"] }, about: "smart home readings from the last time the app was open" },
  battery: { fields: BATTERY_FIELDS, about: "this iPhone's battery" },
};

export function phoneCatalogText(): string {
  return Object.entries(PHONE_SOURCES).map(([name, source]) => {
    const fields = source.fields.map((field) => source.items?.[field] ? `${field} (${source.items[field].join(", ")})` : field).join(", ");
    return `- ${name}: ${source.about}. Fields: ${fields}.${source.notHere ? ` NOT here: ${source.notHere}.` : ""}`;
  }).join("\n");
}

/** Why `weather.hourly.rain` is not a phone field, or undefined when it is one. */
export function phoneFieldProblem(ref: string): string | undefined {
  // One need may cover several fields: "date.weekdayName, date.day".
  const parts = ref.split(/\s*(?:,|;|\+|\band\b)\s*(?=[a-z_]+\.[A-Za-z])/);
  if (parts.length > 1) return parts.map((part) => phoneFieldProblem(part)).find(Boolean);
  const [root, field, ...rest] = ref.replace(/\[[^\]]*\]/g, "").split(".").map((part) => part.trim());
  const source = Object.hasOwn(PHONE_SOURCES, root) ? PHONE_SOURCES[root] : undefined;
  if (source === undefined) return `"${root}" is not a phone source. Phone sources: ${Object.keys(PHONE_SOURCES).join(", ")}.`;
  if (!source.fields.includes(field)) return `${ref} is not on the phone. ${root} has only: ${source.fields.join(", ")}.`;
  const items = source.items?.[field];
  if (rest.length > 0 && !(items ?? []).includes(rest[0])) {
    return `${ref} is not on the phone. ${root}.${field} has only: ${(items ?? ["one value"]).join(", ")}.`;
  }
  return undefined;
}
