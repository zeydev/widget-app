// How the data step ends: a list of every fact the widget will show and where
// each one comes from. Code checks the list, so "rain chance from the phone's
// weather" is refused instead of turning into made-up numbers later.

import { readsEmptyList } from "./web/tools.ts";
import type { Issue } from "../lang/checker.ts";
import { phoneFieldProblem } from "../lang/capabilities.ts";
import type { GatheredCall } from "./agent.ts";
import type { ToolSpec } from "./providers/muse.ts";

const ORIGINS = ["phone", "live", "user", "tap", "written", "page", "missing"] as const;
export type Fact = { need: string; from: typeof ORIGINS[number]; ref: string };

export const FINISH_TOOL: ToolSpec = {
  name: "finish_data",
  description: "Finish: List every fact the widget will show and where it comes from. Always call this last, also when no lookup was needed. A widget with no facts, such as a drawing, gives an empty list.",
  parameters: {
    type: "object",
    properties: {
      facts: {
        type: "array",
        items: {
          type: "object",
          properties: {
            need: { type: "string", description: "The fact in a few words, for example: hourly rain chance." },
            from: { type: "string", enum: [...ORIGINS] },
            ref: {
              type: "string",
              description: "phone: the field, such as health.steps. live: the result and path, such as s1.hourly.precipitation_probability. user: the words from the request. tap: a short key for a value the user changes with buttons on the widget. written: a quote, joke, tip, verse or word the user asked you to choose, or general advice that does not change, in short whole sentences. Never a current number or a fact about today. page: something fixed that a page or search result you read here states, such as opening or trading hours, open days, holiday dates, a height or a limit: the value itself, short, with its time zone, such as Mon to Fri 8:00 to 16:30 Europe/London, closed 25 Dec, 28 Dec. Never a value that changes from day to day. missing: why no source has it.",
            },
          },
          required: ["need", "from", "ref"],
        },
      },
      note: { type: "string", description: "Only when the widget differs from what the user asked for: one plain sentence to them, at most 25 words, saying what you did instead and why. Never how data is stored, looked up or converted, and never an instruction. Example: Kraken could not be reached, so this price comes from CoinGecko. Also for what a widget cannot do, such as translating live headlines, playing sound or typing." },
    },
    required: ["facts"],
  },
};

/** The note is shown to the user as written, so it stays one short plain sentence. */
export function parseNote(args: Record<string, unknown> | undefined): string | undefined {
  const raw = args?.["note"];
  if (typeof raw !== "string") return undefined;
  const text = raw.replace(/\s+/g, " ").replace(/\s*[\u2013\u2014]\s*/g, ", ").trim();
  if (text.length < 8 || text.length > 200 || /https?:|[{}<>`]|\bs\d+\b/.test(text)) return undefined;
  // Talk about how it works inside means nothing to the user.
  if (/\b(urls?|json|api|endpoints?|utc|mapping|fetch\w*|bindings?|widget reads)\b/i.test(text)) return undefined;
  return /[.!?]$/.test(text) ? text : `${text}.`;
}

/** Like readPath, but `rows.Team`, `rows[].Team` and `rows[*].Team` read the first row. */
export function readRef(value: unknown, path: string): unknown {
  let current = value;
  for (const part of path.replace(/\[(\*|)\]/g, "").split(/[.[\]]+/).filter((p) => p.length > 0)) {
    if (Array.isArray(current) && !/^\d+$/.test(part)) current = current[0];
    if (current === null || typeof current !== "object" || !Object.hasOwn(current, part)) return undefined;
    current = (current as Record<string, unknown>)[part];
  }
  return current;
}

/** A page writes a half as one sign, and the widget as 1/2. */
const plainFractions = (text: string): string => text.replace(/[\u00bc-\u00be\u2150-\u215e]/g, (sign) => ` ${sign.normalize("NFKD").replace("\u2044", "/")}`);

/** "400 g flour (200 x 2 = 400)": the numbers that follow from ones the page states. */
function scaled(ref: string, known: Set<string>): Set<string> {
  const out = new Set<string>();
  const value = (text: string): number => text.trim().split(/\s+/).reduce((sum, part) => sum + (part.includes("/") ? Number(part.split("/")[0]) / Number(part.split("/")[1]) : Number(part)), 0);
  const amount = "(\\d+(?:\\.\\d+)?(?:\\s+\\d+\\/\\d+|\\/\\d+)?)";
  for (const [, base, by, result] of plainFractions(ref).matchAll(new RegExp(`${amount}\\s*[a-z]*\\s*[x\u00d7*]\\s*${amount}\\s*=\\s*${amount}`, "gi"))) {
    // Eggs and spoons are rounded, so it need not be exact.
    if (!numbersIn(base).every((n) => stated(n, known)) || Math.abs(value(base) * value(by) - value(result)) > Math.max(0.5, value(result) * 0.1)) continue;
    for (const n of numbersIn(`${by} ${result}`)) out.add(n);
  }
  return out;
}

/** 16:30 on the widget may be 4:30 pm on the page. */
const stated = (n: string, read: Set<string>): boolean => [n, String(Number(n)), n.padStart(2, "0"), ...(Number(n) > 12 && Number(n) < 24 ? [String(Number(n) - 12)] : [])].some((form) => read.has(form));

const numbersIn = (text: string): string[] => text.match(/\d+/g) ?? [];

const MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
const MONTH = /\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)(?:uary|ruary|ch|il|e|y|ust|t|tember|ober|ember)?\b/gi;
/** Days people name without a number. The date is worked out, not made up. */
const NAMED_DAY = /\b(today|tonight|tomorrow|(?:mon|tues|wednes|thurs|fri|satur|sun)days?|weekend|(?:next|this|in) (?:\w+ )?(?:days?|weeks?|months?|years?)|christmas|new year'?s?|halloween|valentine'?s?)\b/i;
const WRITTEN_DATE = /\b(\d{4})-(\d\d)-(\d\d)(?:[T ](\d\d):(\d\d)(?::\d\d(?:\.\d+)?)?(?:Z|[+-]\d\d:?\d\d)?)?/g;

/**
 * The user's words with their dates and times written in the words' own form.
 * "January 14 at 10:25" is also 2027-01-14T10:25:00, and 7 pm is also 19:00.
 * A part the user did not give stays as it is, so it still counts as made up.
 */
function asSaid(ref: string, prompt: string, now: Date): string {
  const said = new Set(numbersIn(prompt).map(Number));
  const months = new Set([...prompt.matchAll(MONTH)].map(([, name]) => MONTHS.indexOf(name.toLowerCase()) + 1));
  const named = NAMED_DAY.test(prompt);
  // Without a year they mean the next time that date comes around.
  const years = months.size > 0 || named ? [now.getUTCFullYear(), now.getUTCFullYear() + 1] : [];
  const year = (n: string): string => years.includes(Number(n)) ? "" : n;
  const clock = (hour: string, minute: string): string => {
    const h = Number(hour), m = Number(minute);
    // Midnight is how a date without a time is written.
    if (h === 0 && m === 0) return "";
    return `${said.has(h) || (h > 12 && said.has(h - 12)) ? "" : hour} ${m === 0 || said.has(m) ? "" : minute}`;
  };
  return ref
    .replace(WRITTEN_DATE, (_, y: string, month: string, day: string, hour?: string, minute?: string) =>
      `${year(y)} ${named || months.has(Number(month)) || said.has(Number(month)) ? "" : month} ${named || said.has(Number(day)) ? "" : day} ${hour && minute ? clock(hour, minute) : ""}`)
    .replace(/\b(\d{1,2}):(\d\d)(?::00)?\b/g, (_, hour: string, minute: string) => clock(hour, minute))
    .replace(/\b20\d\d\b/g, year);
}

function problemWith(fact: Fact, calls: GatheredCall[], prompt: string, read: string, now: Date): string | undefined {
  switch (fact.from) {
    case "phone": {
      // Models list fields and say what they are for: "countdown.days, hours, minutes; next January 14".
      const listed = fact.ref.replace(/^(\w+):\s*/, "$1.").split(/;|\(|\s(?:to|for|until|with|where|target\w*)\s/)[0];
      const root = listed.split(".")[0].trim();
      return listed.split(/\s*(?:,|\+|\band\b)\s*/).map((ref) => ref.trim()).filter(Boolean)
        .map((ref) => phoneFieldProblem(ref.includes(".") ? ref : `${root}.${ref}`)).find(Boolean) ?? (listed.trim() ? undefined : phoneFieldProblem(fact.ref));
    }
    case "live": {
      // Models join fields: "s1.rows[].Time and s1.rows[].Date".
      const parts = fact.ref.split(/\s*(?:,|;|\band\b|\+)\s*(?=s\d)/);
      if (parts.length > 1) return parts.map((ref) => problemWith({ ...fact, ref }, calls, prompt, read, now)).find(Boolean);
      const [, alias, path] = /^(s\d+)\.?(\S*)/.exec(fact.ref) ?? [];
      const call = calls.find((c) => c.alias === alias);
      if (call === undefined) return `"${fact.ref}" names no fetched result. A live ref looks like s1.path. Results: ${calls.map((c) => c.alias).join(", ") || "none yet, so call fetch_source first"}.`;
      return readRef(call.value, path) === undefined && !readsEmptyList(call.value, path) ? `Nothing at "${path}" in ${alias}.` : undefined;
    }
    case "user": {
      const known = numbersIn(prompt);
      const strange = numbersIn(asSaid(fact.ref, prompt, now)).filter((n) => !known.includes(n));
      return strange.length > 0 ? `The user did not say ${strange.join(", ")}.` : undefined;
    }
    case "written": return /\d/.test(fact.ref) ? "Numbers cannot be written from memory. Find a source or mark it missing." : undefined;
    case "page": {
      if (read === "") return "No page was read. Open one that states it, or mark it missing.";
      const known = new Set(numbersIn(plainFractions(`${read} ${prompt}`)));
      for (const n of scaled(fact.ref, known)) known.add(n);
      const strange = numbersIn(plainFractions(fact.ref)).filter((n) => Number(n) !== 0 && !stated(n, known));
      if (strange.length > 0) return `No page you read says ${strange.join(", ")}.`;
      // A measured value of today is typed once and wrong tomorrow. Clock times such as 9.30 am are fine.
      const measured = fact.ref.replace(/\b\d{1,2}[.:]\d\d\s*(?:am|pm|a\.m|p\.m)/gi, "").match(/\d[\d,]*\.\d+/);
      return measured && /\b(today|tonight|now|current(ly)?|latest|live|price|rate)\b/i.test(`${fact.need} ${prompt.split("\n")[0]}`)
        ? `${measured[0]} changes from day to day, so it cannot be fixed. Read it with fetch_source and give it as live, or mark it missing.` : undefined;
    }
    default: return undefined;
  }
}

/** Reads the call's arguments. Models may break the schema, so nothing is trusted. */
export function parseFacts(args: Record<string, unknown> | undefined): Fact[] | undefined {
  if (!Array.isArray(args?.["facts"])) return undefined;
  const text = (value: unknown, most = 200): string => typeof value === "string" ? value.trim().slice(0, most) : "";
  return args["facts"].slice(0, 40).flatMap((item) => {
    const raw = (item ?? {}) as Record<string, unknown>;
    const from = ORIGINS.find((origin) => origin === raw["from"]);
    return from && text(raw["need"]) ? [{ need: text(raw["need"]), from, ref: text(raw["ref"], 600) }] : [];
  });
}

/** `read` is the text of every page, search and source that answered. */
export function factProblems(facts: Fact[], calls: GatheredCall[], prompt: string, read = "", now = new Date()): { fact: Fact; problem: string }[] {
  return facts.flatMap((fact) => {
    const problem = problemWith(fact, calls, prompt, read, now);
    return problem === undefined ? [] : [{ fact, problem }];
  });
}

const TELL: Record<Fact["from"], (ref: string) => string> = {
  phone: (ref) => `read ${ref}`,
  live: (ref) => `live data at ${ref}`,
  user: (ref) => `the user said: ${ref}`,
  tap: (ref) => `state "${ref}", changed by a button on the widget and starting at zero or empty (at 1 when something is divided by it, such as people sharing a bill, so the first look already works). Something that is used up, such as hit points, lives, slots or a budget, starts full: keep the amount used and show the total minus it`,
  written: (ref) => `for one thing of the day (a quote, word, tip), write at least 7 real, well-known ones in full in a data list and show data.list[date.dayOfYear % len(data.list)], so it changes by the day; for a list whose items all belong on the widget (packing, steps, ideas), write each item once as its own fixed row and never rotate them: ${ref}`,
  page: (ref) => `fixed, a page states it: ${ref}. Type these values into data. For hours, work the answer out from the clock there and show it in a word or two, such as Open or Closed, with the next opening or closing time: num(dateFormat(date.now, "HH", "Europe/London")) * 60 + num(dateFormat(date.now, "mm", "Europe/London")) is the minute of the day in that place and dateFormat(date.now, "EEE", "Europe/London") its weekday, and "MMM d" its date for holidays. Never show the hours as a sentence`,
  missing: (ref) => `NO SOURCE (${ref}). Show "--" or leave it out`,
};

/** The list as the designer reads it. */
export function factsText(facts: Fact[], stripAlias: boolean): string {
  if (facts.length === 0) return "";
  return [
    "Facts for this widget, each with its checked source. Show no other fact:",
    ...facts.map((fact) => `- ${fact.need}: ${TELL[fact.from](stripAlias && fact.from === "live" ? fact.ref.replace(/\bs\d+\.?/g, "") || "the whole answer" : fact.ref)}`),
  ].join("\n");
}

const MUST_READ = new Set(["weather", "health", "calendar", "reminders", "contacts", "music", "home", "battery"]);

/** Facts the finished design forgot to read or cannot change. */
export function factUseIssues(design: unknown, facts: Fact[]): Issue[] {
  const text = JSON.stringify(design ?? null);
  const issues: Issue[] = [];
  const phoneRoots = facts.filter((f) => f.from === "phone").flatMap((f) => f.ref.split(/\s*(?:,|;|\+|\band\b)\s*(?=[a-z_]+\.[A-Za-z])/).map((part) => part.split(".")[0].trim()));
  for (const root of new Set(phoneRoots)) {
    if (MUST_READ.has(root) && !text.includes(`${root}.`)) {
      issues.push({ path: "layouts", code: "fact-unused", message: `Nothing reads ${root}.*, but the widget needs: ${facts.filter((f) => f.ref.startsWith(`${root}.`)).map((f) => f.need).join(", ")}.` });
    }
  }
  const taps = facts.filter((f) => f.from === "tap");
  if (taps.length > 0 && !(text.includes('"type":"button"') && text.includes("state."))) {
    issues.push({ path: "layouts", code: "fact-unused", message: `The user changes these by tapping, so add a button that writes state and text that reads it: ${taps.map((f) => f.need).join(", ")}.` });
  }
  return issues;
}
