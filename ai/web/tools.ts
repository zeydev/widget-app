// The web tools of the data step. `web_search` and `open_page` are for
// looking around. `fetch_source` is the only one whose result can feed a
// widget: it proves a source works now, and the same call is replayed on
// every refresh, with no model involved.

import type { ToolSpec } from "../providers/muse.ts";
import { createBytesFetch, createPublicFetch, robotsAllows, type Fetched, type FetchedBytes, type FetchOptions } from "./fetch.ts";
import { extractFields, extractRows, isFeed, keyName, parseFeed, parsePage, type Field } from "./page.ts";

export const WEB_CONNECTION = "web";
const MAX_ITEMS = 20;
const MAX_VALUE_BYTES = 150_000;
const MAX_PHONE_URL = 400;
/** The phone refuses a larger picture too. */
const MAX_PICTURE_BYTES = 12_000_000;

export type Search = (query: string, signal?: AbortSignal) => Promise<string>;

export type WebTools = {
  tools: (ToolSpec & { tool: string; explore: boolean })[];
  call(tool: string, args: Record<string, unknown>, signal?: AbortSignal): Promise<unknown>;
  /** True when the phone can fetch this URL itself and read the same answer. */
  phoneReadable(url: string): boolean;
  /** One guarded download of a public file, for pictures. */
  bytes?: (url: string, signal?: AbortSignal) => Promise<FetchedBytes>;
};

const text = (description: string) => ({ type: "string", description });

/** The calendar day in a time zone, as YYYY-MM-DD. */
function dayIn(zone: string, now: Date, days: number): string {
  let local = now;
  try {
    const parts = new Intl.DateTimeFormat("en-US", { timeZone: zone, year: "numeric", month: "2-digit", day: "2-digit" }).formatToParts(now);
    const part = (type: string): string => parts.find((p) => p.type === type)?.value ?? "";
    local = new Date(`${part("year")}-${part("month")}-${part("day")}T00:00:00Z`);
  } catch { /* An unknown zone reads as UTC. */ }
  return new Date(local.getTime() + days * 86_400_000).toISOString().slice(0, 10);
}

/**
 * `{today}`, `{today+3}`, `{yyyy}`, `{mm}`, `{dd}`, so a dated URL stays
 * current. `{today@Asia/Manila}` is the day there, any other one the UTC day.
 */
export function expandDates(url: string, now: Date): string {
  return url.replace(/\{(today|yyyy|mm|dd)([+-]\d{1,3})?(?:@([A-Za-z0-9_+/-]+))?\}/g, (_, name: string, days?: string, zone?: string) => {
    const day = dayIn(zone ?? "UTC", now, Number(days ?? 0));
    return name === "today" ? day : day.split("-")[["yyyy", "mm", "dd"].indexOf(name)];
  });
}

const MONTH = "(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\.?";
const NAMED_DAY = new RegExp(`\\b(?:${MONTH} \\d{1,2}|\\d{1,2}(?:st|nd|rd|th)? (?:of )?${MONTH}|\\d{4}-\\d\\d-\\d\\d|\\d{1,2}/\\d{1,2}|christmas|xmas|boxing day|nye\\b|new year|halloween|valentine|thanksgiving|easter)`, "i");

const MOVING_DAY = /\b(?:today|tonight|tomorrow|yesterday|daily|every day|each day|current|latest|live)\b/i;

/**
 * The reverse, for a URL the model spelled out with yesterday's, today's or
 * tomorrow's date. Saved like that, the widget would show that day forever.
 * "Today" is the user's day, so every placeholder also gets their zone.
 * A day the request names, such as Christmas or Dec 25, is meant to stay.
 */
export function relativeDates(url: string, now: Date, zone = "UTC", prompt = ""): string {
  const at = zone === "UTC" ? "" : `@${zone}`;
  const zoned = url.replace(/\{(today|yyyy|mm|dd)([+-]\d{1,3})?\}/g, (_, name: string, days = "") => `{${name}${days}${at}}`);
  if (NAMED_DAY.test(prompt) && !MOVING_DAY.test(prompt)) return zoned;
  return ["", "+1", "-1"].reduce((out, days) => out.replaceAll(dayIn(zone, now, Number(days)), `{today${days}${at}}`), zoned);
}

/** TheSportsDB sends UTC times without saying so, and they would read as local. */
function markUtc(url: string, body: string): string {
  if (!/(^|\.)thesportsdb\.com$/.test(new URL(url).hostname)) return body;
  return body.replace(/("strTimestamp"\s*:\s*"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)"/g, '$1Z"');
}

/** Reads `a.b[0].c`. A leading index such as `[0].c` is allowed here. */
/** Yahoo's chartPreviousClose is the close before the whole chart, not yesterday's, and reads as a wrong "previous close". */
export function withoutTraps(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(withoutTraps);
  if (value === null || typeof value !== "object") return value;
  return Object.fromEntries(Object.entries(value).filter(([key]) => key !== "chartPreviousClose").map(([key, inner]) => [key, withoutTraps(inner)]));
}

/** `rows[0].name` while `rows` has nothing in it: a real path with no answer right now, such as no earthquake yet today. */
export function readsEmptyList(value: unknown, path: string): boolean {
  let current = value;
  for (const part of path.split(/[.[\]]+/).filter((p) => p.length > 0)) {
    if (Array.isArray(current) && current.length === 0) return true;
    if (Array.isArray(current) && !/^\d+$/.test(part)) current = current[0];
    if (current === null || typeof current !== "object" || !Object.hasOwn(current, part)) return false;
    current = (current as Record<string, unknown>)[part];
  }
  return false;
}

/** An answer whose only lists are empty found nothing. That can be the answer. */
export function emptyNote(value: unknown): string {
  let empty = false, filled = false;
  const walk = (item: unknown, depth: number): void => {
    if (Array.isArray(item)) { if (item.length === 0) empty = true; else if (typeof item[0] === "object") filled = true; }
    else if (item !== null && typeof item === "object" && depth < 3) for (const inner of Object.values(item)) walk(inner, depth + 1);
  };
  walk(value, 0);
  return empty && !filled ? "\nThis list is empty right now. When the lookup is right and covers a short time, such as today, that is the answer and not a missing source: the live paths its rows would have, such as rows[0].name, may be used, and the widget says so in its own words while they are null, such as \"None so far today\", never \"--\" or \"no source\"." : "";
}

export function readPath(value: unknown, path: string): unknown {
  // `rates[].USD` takes that value from every row, as a plain list for a chart.
  const each = path.indexOf("[]");
  if (each >= 0) {
    const rows = each === 0 ? value : readPath(value, path.slice(0, each));
    const rest = path.slice(each + 2);
    return Array.isArray(rows) ? rows.map((row) => rest === "" ? row : readPath(row, rest)).filter((item) => item !== undefined && item !== null) : undefined;
  }
  let current = value;
  for (const part of path.split(/[.[\]]+/).filter((p) => p.length > 0)) {
    if (current === null || typeof current !== "object") return undefined;
    if (!Object.hasOwn(current, part)) return undefined;
    current = (current as Record<string, unknown>)[part];
  }
  return current;
}

/** Renames keys a widget's JSON path cannot spell, such as "24h_change". */
export function pathSafe(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(pathSafe);
  if (value === null || typeof value !== "object") return value;
  return Object.fromEntries(Object.entries(value).map(([key, inner]) => [/^[A-Za-z_][A-Za-z0-9_]*$/.test(key) ? key : keyName(key), pathSafe(inner)]));
}

/** `{"2026-12-22": {"JPY": 2.7}}` as `[{"date": "2026-12-22", "JPY": 2.7}]`, oldest first. The keys move every day, so no path could follow them. */
export function datedRows(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(datedRows);
  if (value === null || typeof value !== "object") return value;
  const entries = Object.entries(value);
  if (entries.length > 1 && entries.every(([key]) => /^\d{4}-\d\d-\d\d(?:T[\d:.]+Z?)?$/.test(key))) {
    return entries.sort(([a], [b]) => a < b ? -1 : 1).map(([date, inner]) => inner !== null && typeof inner === "object" && !Array.isArray(inner) ? { date, ...inner } : { date, value: inner });
  }
  return Object.fromEntries(entries.map(([key, inner]) => [key, datedRows(inner)]));
}

/** ESPN standings keep each number in a list of 25 stats, best team first or last. Gives `{ tables: [{ name, rows: [{ rank, team, short, W, L }] }] }`. */
export function leagueTables(value: unknown): unknown {
  // A league without groups, such as the AFL, has its table at the top.
  const top = value as { children?: any[]; standings?: unknown } | null;
  const groups = top?.children?.length ? top.children : top?.standings ? [top] : undefined;
  if (!Array.isArray(groups) || groups.length === 0 || !groups.every((group) => Array.isArray(group?.standings?.entries))) return value;
  const text = (raw: unknown): string => String(raw ?? "");
  return {
    tables: groups.map((group) => {
      const rows = group.standings.entries.map((entry: any) => {
        const row: Record<string, string | number> = { team: text(entry?.team?.displayName), short: text(entry?.team?.shortDisplayName), code: text(entry?.team?.abbreviation) };
        for (const stat of Array.isArray(entry?.stats) ? entry.stats : []) {
          const key = text(stat?.abbreviation), shown = text(stat?.displayValue);
          if (/^[A-Z][A-Z0-9]{0,5}$/.test(key) && row[key] === undefined && shown.length < 12) row[key] = /^-?\d+(\.\d+)?$/.test(shown) ? Number(shown) : shown;
        }
        return row;
      });
      const order = rows.every((row: any) => typeof row["R"] === "number") ? "R" : "SEED";
      rows.sort((a: any, b: any) => Number(a[order] ?? 0) - Number(b[order] ?? 0));
      return { name: text(group.name), rows: rows.map((row: object, i: number) => ({ rank: i + 1, ...row })) };
    }),
  };
}

type Game = Record<string, string | number>;

/** An ESPN team schedule is over a megabyte for a whole season. Gives that team's next and last games. */
export function teamGames(value: unknown, now: Date): unknown {
  const source = value as { team?: { id?: unknown; displayName?: unknown }; events?: any[]; requestedSeason?: unknown } | null;
  if (source?.requestedSeason === undefined || source.team?.id === undefined || !Array.isArray(source.events)) return value;
  const id = String(source.team.id);
  const score = (raw: any): number | undefined => typeof raw?.value === "number" ? raw.value : undefined;
  const games = source.events.flatMap((event: any): { state: string; game: Game }[] => {
    const played = event?.competitions?.[0];
    const us = played?.competitors?.find((c: any) => String(c?.team?.id) === id);
    const them = played?.competitors?.find((c: any) => String(c?.team?.id) !== id);
    const at = new Date(event?.date);
    if (!us || !them || Number.isNaN(at.getTime())) return [];
    const kind = played.status?.type ?? {};
    const ours = score(us.score), theirs = score(them.score);
    return [{
      state: String(kind.state),
      game: {
        date: at.toISOString().replace(".000Z", "Z"), opponent: String(them.team.displayName), opponentShort: String(them.team.shortDisplayName ?? them.team.displayName),
        place: us.homeAway === "home" ? "Home" : "Away", ...(played.venue?.fullName ? { venue: String(played.venue.fullName) } : {}), // Before a game the short text is its start in US Eastern time. The date says that in the user's own time.
        status: String((kind.state === "pre" ? kind.description : kind.shortDetail) ?? kind.description ?? ""),
        ...(ours !== undefined && theirs !== undefined ? { score: ours, opponentScore: theirs, ...(kind.completed === true ? { result: us.winner === true ? "Win" : them.winner === true ? "Loss" : "Draw" } : {}) } : {}),
      },
    }];
  }).sort((a, b) => a.game["date"] < b.game["date"] ? -1 : 1);
  const live = games.find((g) => g.state === "in")?.game;
  // A postponed game can stay "pre" long after its day.
  const upcoming = games.filter((g) => g.state === "pre" && Date.parse(String(g.game["date"])) > now.getTime() - 3 * 3_600_000).map((g) => g.game).slice(0, 5);
  const results = games.filter((g) => g.state === "post" && g.game["result"] !== undefined).map((g) => g.game).reverse().slice(0, 5);
  return { team: String(source.team.displayName), ...(live ? { live } : {}), ...(upcoming.length > 0 ? { next: upcoming[0], upcoming } : {}), ...(results.length > 0 ? { last: results[0], results } : {}) };
}

/** Turns hourly sea level into the high and low tides, with the turn between two hours worked out. */
function tides(json: unknown, now: Date): unknown {
  const source = json as { utc_offset_seconds?: number; hourly?: { time?: string[]; sea_level_height_msl?: (number | null)[] } } | null | undefined;
  const at = source?.hourly?.time, level = source?.hourly?.sea_level_height_msl;
  if (!Array.isArray(at) || !Array.isArray(level)) return json;
  const offset = (source?.utc_offset_seconds ?? 0) * 1000;
  const turns = level.flatMap((mid, i) => {
    const before = level[i - 1], after = level[i + 1];
    if (typeof before !== "number" || typeof mid !== "number" || typeof after !== "number") return [];
    const high = mid > before && mid >= after;
    if (!high && !(mid < before && mid <= after)) return [];
    const shift = (before - after) / (2 * (before - 2 * mid + after));
    const time = Date.parse(`${at[i]}:00Z`) - offset + Math.round(shift * 60) * 60_000;
    return [{ type: high ? "High" : "Low", time: new Date(time).toISOString().replace(".000Z", "Z"), height: Math.round((mid - (before - after) * shift / 4) * 100) / 100 }];
  });
  const next = turns.filter((turn) => Date.parse(turn.time) > now.getTime());
  return { nextHigh: next.find((t) => t.type === "High"), nextLow: next.find((t) => t.type === "Low"), next: next.slice(0, 8), all: turns };
}

function parseJson(body: string): unknown {
  const start = body.trimStart();
  if (!/^[[{]/.test(start)) return undefined;
  try {
    return JSON.parse(start);
  } catch {
    return undefined;
  }
}

/** Plain data files, such as NOAA's or a statistics office's: a header line, then rows. */
function parseCsv(body: string): { rows: Record<string, string | number>[] } | undefined {
  if (/^\s*[<[{]/.test(body)) return undefined;
  const lines = body.split(/\r?\n/).filter((line) => line.trim().length > 0 && !line.startsWith("#"));
  const mark = [",", ";", "\t"].find((m) => (lines[0]?.split(m).length ?? 0) > 1);
  if (mark === undefined || lines.length < 3) return undefined;
  // ponytail: a quoted cell keeps its separator, a line break inside one is not supported.
  const cells = (line: string): string[] => line.split(new RegExp(`${mark}(?=(?:[^"]*"[^"]*")*[^"]*$)`)).map((cell) => cell.trim().replace(/^"|"$/g, "").replaceAll('""', '"'));
  const head = cells(lines[0]).map((name) => keyName(name));
  const rows = lines.slice(1).map(cells);
  if (rows.slice(0, 20).some((row) => row.length !== head.length)) return undefined;
  return { rows: rows.map((row) => Object.fromEntries(head.map((name, i) => [name, /^-?\d+(\.\d+)?$/.test(row[i] ?? "") ? Number(row[i]) : row[i] ?? ""]))) };
}

function strings(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((v): v is string => typeof v === "string" && v.trim().length > 0) : [];
}

/** Keeps the rows that mention the text, such as one team or one city. */
/** The first table with these columns, or with match, the first one that holds such a row: a league page has a table per group. */
export function tableRows(tables: string[][][], columns: string[], match: string, limit: number, nth = 0): Record<string, string | number>[] {
  if (nth > 1) {
    const fitting = tables.filter((table) => { try { return extractRows([table], columns, 1).length > 0; } catch { return false; } });
    if (fitting.length < nth) throw new Error(`Only ${fitting.length} table${fitting.length === 1 ? " has" : "s have"} the columns ${columns.join(", ")}.`);
    return tableRows([fitting[nth - 1]], columns, match, limit);
  }
  if (match.length === 0) return extractRows(tables, columns, limit);
  for (const table of tables) {
    try {
      const rows = matching(extractRows([table], columns, 2000), match);
      if (rows.length > 0) return rows.slice(0, limit);
    } catch { /* Another table may have the columns. */ }
  }
  return matching(extractRows(tables, columns, 2000), match).slice(0, limit);
}

function matching<T>(rows: T[], match: string): T[] {
  if (match.length === 0) return rows;
  const words = match.toLowerCase().split("|").map((word) => word.trim()).filter(Boolean);
  const kept = rows.filter((row) => { const text = JSON.stringify(row).toLowerCase(); return words.some((word) => text.includes(word)); });
  if (kept.length === 0) throw new Error(`None of the ${rows.length} rows mention "${match}".`);
  return kept;
}

/** Leaves out rows that mention an unwanted word, and rows whose date is over, soonest first. */
export function wanted(rows: unknown[], skip: string, dateField: string, today: string): unknown[] {
  const words = skip.toLowerCase().split(",").map((word) => word.trim()).filter(Boolean);
  let kept = rows.filter((row) => { const text = Object.values(row ?? {}).filter((v) => typeof v === "string").join("\n").toLowerCase(); return !words.some((word) => text.includes(word)); });
  if (dateField.length > 0) {
    const dayOf = (row: unknown): string => /^\d{4}-\d\d-\d\d/.exec(String((row as Record<string, unknown> | null)?.[dateField] ?? ""))?.[0] ?? "";
    if (rows.length > 0 && !rows.some(dayOf)) throw new Error(`No row has a date like 2026-12-31 in "${dateField}".`);
    kept = kept.filter((row) => dayOf(row) >= today).sort((a, b) => String((a as any)[dateField]) < String((b as any)[dateField]) ? -1 : 1);
  }
  return kept;
}

let regions: Map<string, string> | undefined;

/** The flag of a country by its English name or two-letter code. */
export function flagOf(country: unknown): string {
  if (regions === undefined) {
    regions = new Map([["usa", "US"], ["united states of america", "US"], ["uk", "GB"], ["great britain", "GB"], ["england", "GB"], ["scotland", "GB"], ["wales", "GB"], ["uae", "AE"], ["korea", "KR"], ["turkey", "TR"], ["czech republic", "CZ"], ["hong kong", "HK"], ["ivory coast", "CI"]]);
    const names = new Intl.DisplayNames(["en"], { type: "region", fallback: "none" });
    for (let a = 65; a <= 90; a++) for (let b = 65; b <= 90; b++) {
      const code = String.fromCharCode(a, b), name = names.of(code)?.toLowerCase();
      // Old codes, such as DD for East Germany, share a name with the one in use.
      if (name && !regions.has(name) && new Intl.Locale("und", { region: code }).region === code) regions.set(name, code);
      if (name) regions.set(code.toLowerCase(), code);
    }
  }
  const code = regions.get(String(country ?? "").trim().toLowerCase());
  return code === undefined ? "" : String.fromCodePoint(...[...code].map((letter) => 0x1f1a5 + letter.charCodeAt(0)));
}

/** Adds what a widget would otherwise get wrong in a list: a flag for each row's country, and the day at the place itself when a row says how far that is from GMT. */
export function placedRows(value: unknown): unknown {
  if (!Array.isArray(value)) return value;
  return value.map((row) => {
    if (row === null || typeof row !== "object" || Array.isArray(row)) return row;
    const out: Record<string, unknown> = { ...row };
    const flag = "flag" in out ? "" : flagOf(out["country_name"] ?? out["countryName"] ?? out["country"]);
    if (flag !== "") out["flag"] = flag;
    const offset = /^([+-]?)(\d\d):(\d\d)(?::\d\d)?$/.exec(String(out["gmt_offset"] ?? ""));
    if (offset) for (const key of ["date_start", "date_end"]) {
      const at = /T.*(Z|[+-]\d\d:\d\d)$/.test(String(out[key])) ? Date.parse(String(out[key])) : NaN;
      if (!Number.isNaN(at)) out[key] = new Date(at + (offset[1] === "-" ? -1 : 1) * (Number(offset[2]) * 60 + Number(offset[3])) * 60_000).toISOString().slice(0, 10);
    }
    return out;
  });
}

function fieldsOf(value: unknown): Field[] {
  if (!Array.isArray(value)) return [];
  return value.slice(0, 12).map((raw) => {
    const field = raw as Partial<Field> | null;
    if (typeof field?.name !== "string" || typeof field.before !== "string") throw new Error("Each field needs name and before.");
    return { name: keyName(field.name), before: field.before, after: typeof field.after === "string" ? field.after : undefined, type: field.type === "number" ? "number" as const : "text" as const };
  });
}

export function createWebTools(options: FetchOptions & { search?: Search }): WebTools {
  const get = createPublicFetch(options);
  const now = options.now ?? Date.now;
  const readable = new Set<string>();

  async function getPage(url: string, signal?: AbortSignal): Promise<Fetched> {
    const open = async (address: string): Promise<void> => {
      const target = new URL(address);
      const robots = await get(`${target.origin}/robots.txt`, signal).catch(() => undefined);
      if (robots && !/^\s*</.test(robots.text) && !robotsAllows(robots.text, target.pathname + target.search)) {
        throw new Error(`${target.hostname} asks programs not to read this page. Use another source.`);
      }
    };
    await open(url);
    const page = await get(url, signal);
    // The address may lead on to a page of another site, with rules of its own.
    if (page.url !== url) await open(page.url);
    return page;
  }

  async function openPage(args: Record<string, unknown>, signal?: AbortSignal): Promise<unknown> {
    const page = await getPage(expandDates(String(args["url"] ?? ""), new Date(now())), signal);
    const json = parseJson(page.text) ?? parseCsv(page.text);
    if (json !== undefined) return { kind: "json", hint: "Use fetch_source with this URL.", value: json };
    if (isFeed(page.contentType, page.text)) return { kind: "feed", hint: "Use fetch_source with this URL.", ...parseFeed(page.text, 3) };
    const parsed = parsePage(page.text, page.url);
    if (parsed.text.length < 40 && parsed.tables.length === 0) throw new Error("This page is empty without a browser. Use another source.");
    const find = typeof args["find"] === "string" ? args["find"].trim() : "";
    const at = find.length > 0 ? parsed.text.toLowerCase().indexOf(find.toLowerCase()) : -1;
    return {
      kind: "page",
      title: parsed.title,
      ...(find.length > 0 && at < 0 ? { note: `"${find}" is not on this page.` } : {}),
      feeds: parsed.feeds.slice(0, 5),
      tables: parsed.tables.slice(0, 8).map((rows) => ({ rows: rows.length, first: rows.slice(0, 2).map((row) => row.slice(0, 12).map((cell) => cell.slice(0, 40))) })),
      text: at < 0 ? parsed.text.slice(0, 5000) : parsed.text.slice(Math.max(0, at - 1200), at + 2500),
    };
  }

  async function fetchSource(args: Record<string, unknown>, signal?: AbortSignal): Promise<unknown> {
    const url = expandDates(String(args["url"] ?? ""), new Date(now()));
    const columns = strings(args["columns"]).slice(0, 8);
    const fields = fieldsOf(args["fields"]);
    const limit = Math.min(MAX_ITEMS, Math.max(1, Math.floor(Number(args["limit"]) || 10)));
    const match = typeof args["match"] === "string" ? args["match"].trim() : "";
    const reading = columns.length > 0 || fields.length > 0;
    const fetched = reading ? await getPage(url, signal) : await get(url, signal);

    let value: unknown;
    const body = markUtc(url, fetched.text);
    const parsedJson = parseJson(body) ?? parseCsv(body);
    const json = datedRows(tides(teamGames(leagueTables(parsedJson), new Date(now())), new Date(now())));
    if (json !== undefined) {
      const path = typeof args["path"] === "string" ? args["path"].trim() : "";
      value = path.length > 0 ? readPath(json, path) : json;
      if (value === undefined || value === null) throw new Error(`Nothing at path "${path}". Top level keys: ${Object.keys(json as object).slice(0, 20).join(", ")}.`);
      if (typeof value === "object" && Object.keys(value).length === 0) throw new Error("The source answered with no data.");
      const listed = value;
      value = placedRows(value);
      if (JSON.stringify(value) === JSON.stringify(listed)) value = listed;
      const skip = String(args["skip"] ?? "").trim(), coming = String(args["upcoming"] ?? "").trim();
      if (skip.length > 0 || coming.length > 0) {
        if (!Array.isArray(value)) throw new Error("skip and upcoming need a list. Set path to the list.");
        // A day earlier in UTC still is today somewhere.
        value = wanted(value, skip, coming, new Date(now() - 12 * 3_600_000).toISOString().slice(0, 10));
        if (args["limit"] !== undefined && match.length === 0) value = (value as unknown[]).slice(0, limit);
      }
      const flag = String(args["flag"] ?? "").trim();
      if (flag.length > 0) {
        if (!Array.isArray(value)) throw new Error("flag needs a list. Set path to the list.");
        value = value.map((row) => row !== null && typeof row === "object" ? { ...row, flag: flagOf(readPath(row, flag)) } : row);
        if (!(value as { flag?: string }[]).some((row) => row?.flag)) throw new Error(`No country names in "${flag}".`);
      }
      if (match.length > 0) {
        if (!Array.isArray(value)) throw new Error("match needs a list. Set path to the list.");
        value = matching(value, match).slice(0, limit);
      }
      // A long list is cut only when asked, so a chart keeps all its points.
      const last = Math.min(400, Math.floor(Number(args["last"]) || 0));
      const cut = (list: unknown[]): unknown[] => last > 0 ? list.slice(-last) : args["limit"] !== undefined && JSON.stringify(list).length > MAX_VALUE_BYTES ? list.slice(0, limit) : list;
      if (Array.isArray(value)) value = cut(value);
      else if (Array.isArray((value as { rows?: unknown }).rows)) value = { ...(value as object), rows: cut((value as { rows: unknown[] }).rows) };
      const error = (json as Record<string, unknown>)["error"];
      if (path.length === 0 && error !== undefined && error !== null && error !== false) throw new Error(`The source answered with an error: ${JSON.stringify(error).slice(0, 200)}`);
    } else if (isFeed(fetched.contentType, fetched.text)) {
      const feed = parseFeed(fetched.text, match.length > 0 ? 200 : limit);
      value = { ...feed, items: matching(feed.items, match).slice(0, limit) };
    } else if (reading) {
      const page = parsePage(fetched.text, fetched.url);
      value = {
        ...(fields.length > 0 ? extractFields(page.text, fields) : {}),
        ...(columns.length > 0 ? { rows: tableRows(page.tables, columns, match, limit, Number(args["table"]) || 0) } : {}),
      };
    } else {
      throw new Error("This is a web page, not JSON or a feed. Call open_page, then call fetch_source with fields or columns.");
    }
    if (new TextEncoder().encode(JSON.stringify(value)).length > MAX_VALUE_BYTES) {
      throw new Error("The answer is too large for a widget. Set path to the list you need, with limit for its first rows or last for its newest ones.");
    }
    if (value === json && JSON.stringify(json) === JSON.stringify(parsedJson) && body === fetched.text && json !== null && !Array.isArray(json) && url === args["url"] && url.length <= MAX_PHONE_URL && JSON.stringify(pathSafe(json)) === JSON.stringify(json)) {
      readable.add(url);
    }
    return value;
  }

  const url = text("Public https URL. For a dated URL write {today}, {today+6}, {today-30} (YYYY-MM-DD) or {yyyy} {mm} {dd}, never a fixed date.");
  const tools: WebTools["tools"] = [
    {
      name: "open_page", tool: "open_page", explore: true,
      description: "Read a web page: Shows a public page's text, tables and feeds so you can choose what to read from it. The result is not kept.",
      parameters: { type: "object", properties: { url, find: text("Optional words to jump to.") }, required: ["url"] },
    },
    {
      name: "fetch_source", tool: "fetch_source", explore: false,
      description: "Read live data: Fetches public JSON, a CSV file (as rows[]), an RSS or Atom feed, or values from a web page, and keeps it as a source the widget refreshes from. For a page give fields or columns, copied from what open_page showed.",
      parameters: {
        type: "object",
        properties: {
          url,
          path: text("JSON only, optional: the part to keep, for example data.items. Use it when the answer is large. For a chart, rows[].price gives a plain list of that number. A chart draws only such a list, never separate fields named by date."),
          fields: {
            type: "array",
            description: "Pages only: single values, found by the exact page text around them.",
            items: {
              type: "object",
              properties: {
                name: text("Short key, letters and underscores."),
                before: text("Exact page text right before the value. Pick a label that stays the same when the value changes."),
                after: text("Optional exact text right after the value. Without it the value ends at the next \" | \"."),
                type: { type: "string", enum: ["number", "text"] },
              },
              required: ["name", "before", "type"],
            },
          },
          columns: { type: "array", items: { type: "string" }, description: "Pages only: header names of the table to read. Rows arrive as rows[]." },
          table: { type: "integer", description: "Pages only: which of the tables with these columns, counted from 1, for a page with one per group, conference or day. Default 1. For all groups call once per table." },
          match: text("Lists, feeds and tables: keep only rows that contain this text, for example Tokyo, or one of several: Italy | Spain | France. Use it when the wanted row is not near the top."),
          skip: text("JSON lists: leave out rows that contain any of these words, for example: practice, qualifying, sprint."),
          upcoming: text("JSON lists: the name of the date field. Rows before today are left out and the soonest comes first, so the first rows are the next ones, every day. A widget only sees the first 20 rows of a list, so use this for a season, a schedule or holidays."),
          flag: text("JSON lists: the name of a field that holds each row's country. Every row then also has flag, the flag emoji. Use it when flags are asked for."),
          limit: { type: "integer", description: "Most rows or feed items, up to 20." },
          last: { type: "integer", description: "JSON and CSV lists: keep only this many rows from the end, up to 400. For a long history whose newest row comes last." },
        },
        required: ["url"],
      },
    },
  ];
  if (options.search) {
    tools.unshift({
      name: "web_search", tool: "web_search", explore: true,
      description: "Search the web: Finds public sources. Describe only the public data. Never include names, private details or connected app data.",
      parameters: { type: "object", properties: { query: text("What to find, for example: free keyless JSON API for NBA scores.") }, required: ["query"] },
    });
  }

  return {
    tools,
    bytes: createBytesFetch(options, MAX_PICTURE_BYTES),
    phoneReadable: (target) => readable.has(target),
    async call(tool, args, signal) {
      if (tool === "web_search" && options.search) {
        const query = String(args["query"] ?? "").trim().slice(0, 300);
        if (query.length === 0) throw new Error("The query is empty.");
        return await options.search(query, signal);
      }
      if (tool === "open_page") return await openPage(args, signal);
      if (tool === "fetch_source") return await fetchSource(args, signal);
      throw new Error(`Unknown web tool ${tool}.`);
    },
  };
}
