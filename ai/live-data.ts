// Live data for one generation, shared by the PC bridge and the Supabase
// functions: gather it, tell the design about it, reject a design that is not
// really bound to it, and save the refresh spec.
//
// Two ways for a widget to refresh:
//   direct    one public JSON source: the phone fetches that URL itself
//   snapshot  anything else: our private /source/<token> URL, refreshed by the
//             server with the same calls (connected apps, pages, feeds)

import { chartValue, type Issue } from "../lang/checker.ts";
import { EDIT_RULE, ON_PICTURE, earlierText, hasAttachment, pictureGuard, type Question } from "./ask.ts";
import { factsText, factUseIssues } from "./facts.ts";
import { buildContext } from "../lang/context.ts";
import { evaluate, isTruthy } from "../lang/expr.ts";
import { onlyAdds, finishedText, inventedFacts, shownText } from "./invented.ts";
import { gatherData, truncate, unitsText, type DataStepEvent, type DataTool, type GatheredCall } from "./agent.ts";
import type { Connector } from "./connectors/catalog.ts";
import { randomToken } from "./connectors/oauth.ts";
import { boundRefreshMinutes, newSource, snapshotOf, sourceUrl, type SourceRecord } from "./connectors/sources.ts";
import type { ToolModel } from "./providers/muse.ts";
import { findPicture, PICTURE_TOOL, pictureText, type FoundPicture } from "./picture.ts";
import { emptyNote, readsEmptyList, readPath, relativeDates, WEB_CONNECTION, type WebTools } from "./web/tools.ts";

export type LiveData = {
  /** Extra text for the design request. Empty when no data is needed. */
  context: string;
  /** Passed to generateWidget as extraCheck. */
  check: (design: unknown) => Issue[] | Promise<Issue[]>;
  /** Saves the refresh spec once the finished design uses it. */
  finalize: (design: unknown) => Promise<void>;
  calls: GatheredCall[];
  missing?: string;
  /** The question to put to the user. The caller sends it and designs nothing. */
  ask?: Question;
  /** A real picture for the widget, already sent to the app. */
  picture?: FoundPicture;
  /** The live values a design would show, so a review render is not blank. */
  values: (design: unknown) => Record<string, unknown> | undefined;
};

type Binding = { url?: unknown; mappings?: unknown };

/** The zone name a phone sent, or undefined when it is not a real one. */
export function knownTimeZone(value: unknown): string | undefined {
  if (typeof value !== "string" || !/^[A-Za-z0-9_+/-]{1,64}$/.test(value)) return undefined;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: value });
    return value;
  } catch {
    return undefined;
  }
}

function webBinding(design: unknown): Binding | undefined {
  return (design as { bindings?: { web?: Binding } } | null | undefined)?.bindings?.web;
}

/** "query1.finance.yahoo.com" reads as "yahoo.com", "feeds.bbci.co.uk" as "bbci.co.uk". */
function siteName(url: string): string {
  const labels = new URL(url).hostname.split(".");
  return labels.slice((labels.at(-2) ?? "").length <= 3 && (labels.at(-1) ?? "").length === 2 ? -3 : -2).join(".");
}

const MISSING_RULE = "Never show an invented number, name, score or price as if it were real. Show \"--\" where the value would go, with a short line such as \"Not available right now\". That line is only for the missing thing. When only one row or cell of several is missing, show \"--\" there with no line, or leave the row out. When a real source answered and simply has nothing yet, say that instead, such as \"Next date not announced\", and leave out the \"--\". When it lives in an app Sill can connect that is not connected, the line is \"Connect Linear in Sill\" with that app's name. Phone data without access says what to allow, such as \"Allow Music in Sill\". Title the widget for what it can really show: \"Recently played\", not \"Now playing\".";

export function bindingIssues(design: unknown, input: { url?: string; value?: unknown; allowed: string }): Issue[] {
  const web = webBinding(design);
  if (web === undefined) {
    return input.url === undefined ? [] : [{ path: "bindings.web", code: "live-data-unused", message: `Bind the live data: bindings.web.url must be "${input.url}" and the live values must come from web.*.` }];
  }
  if (typeof web.url !== "string") return [];
  if (web.url !== input.url) {
    if (input.url === undefined && input.allowed.includes(web.url)) return [];
    return [{ path: "bindings.web.url", code: "live-data-unverified", message: input.url === undefined ? "This URL was never tested. Remove bindings.web and every web.* value." : `Only the tested URL works: "${input.url}".` }];
  }
  return [...chartOrderIssues(design, input.value), ...Object.entries((web.mappings ?? {}) as Record<string, unknown>).flatMap(([alias, path]) => {
    if (typeof path !== "string") return [];
    const at = `bindings.web.mappings.${alias}`;
    const found = readPath(input.value, path);
    if (found === undefined && readsEmptyList(input.value, path)) return [];
    if (found === undefined) return [{ path: at, code: "live-data-path", message: `Nothing at "${path}" in the live data. Use a path that exists in the snapshot.` }];
    // The widget shows it unchanged until the next refresh, so it goes stale at once.
    if (typeof found === "string" && found.length < 40 && /\b(ago|just now)\s*$/i.test(found)) {
      return [{ path: at, code: "live-data-stale", message: `"${found}" is only true at the moment of the lookup. Remove it, or map the timestamp and show it with dateFormat.` }];
    }
    return [];
  })];
}

export function mappedValues(design: unknown, value: unknown): Record<string, unknown> | undefined {
  const mappings = webBinding(design)?.mappings;
  if (mappings === null || typeof mappings !== "object") return undefined;
  return Object.fromEntries(Object.entries(mappings).flatMap(([alias, path]) => {
    const found = typeof path === "string" ? readPath(value, path) : undefined;
    return found === undefined ? [] : [[alias, found]];
  }));
}

type PrepareInput = {
  model: ToolModel;
  prompt: string;
  /** The design being edited, if any. */
  current?: unknown;
  /** What the user asked for before in this chat, oldest first. */
  earlier?: string[];
  connectorTools: DataTool[];
  callConnector: (connectionId: string, tool: string, args: Record<string, unknown>, signal?: AbortSignal) => Promise<unknown>;
  web?: WebTools;
  /** Public base of the snapshot endpoint. Without it such data is shown once. */
  sourceBase?: string;
  userId: string;
  saveSource: (source: SourceRecord) => Promise<void>;
  /** A source saved by an earlier build, so an edit still sees its values. */
  readSource?: (token: string) => Promise<SourceRecord | undefined>;
  signal?: AbortSignal;
  onEvent?: (event: DataStepEvent | { type: "picture"; url: string; credit: string }) => void;
  now?: () => number;
  timeZone?: string;
  canAsk?: boolean;
  noConnectors?: boolean;
  connectionLibrary?: () => Promise<Array<Pick<Connector, "id" | "name" | "kind"> & { status?: string }>>;
  /** The app that asked can download a picture and put it where the design says "attached". */
  pictures?: boolean;
  /** The app can also show drawings, which are planned after this step. */
  drawings?: boolean;
  /** The app draws every widget from code. */
  pen?: boolean;
  /** The widget sizes being made. A picture has to survive their crop. */
  sizes?: string[];
};

/** Where the user is, as far as the phone's time zone tells. Without it the designer picked a city itself. */
export function homeText(timeZone: string | undefined): string {
  if (timeZone === undefined || !/^(?!Etc\/)\w+\//.test(timeZone)) return "";
  const city = timeZone.split("/").at(-1)!.replaceAll("_", " ");
  return `The user's time zone is ${timeZone}. If the request names no place, weather, sunrise and other local facts are for ${city}, and the widget names it. If it says where the user is (here, where I am, my location), add bindings.location {} to a sun widget: it then follows the phone, and its heading is {{ location.place != null ? location.place : "${city}" }}. Weather stays on ${city}, unless the request asks it to follow the user or use their current location: then set bindings.weather.followsLocation true with bindings.location {}, and show weather.place. Only weather.* can follow, not web.*. Never pick another city. Do not mention ${city} for anything else: it is not where a photo was taken or where an event is. ${unitsText(timeZone)}`;
}

const HERE = /\b(where I am|where I'm|wherever I|my (current )?(location|area|place|city)|current location|near me|around me|right here)\b/i;

/** "Where I am" must follow the phone, not the city its time zone suggests. */
export function fixedPlaceIssues(prompt: string, design: unknown): Issue[] {
  const bindings = (design as { bindings?: Record<string, unknown> } | null)?.bindings;
  if (bindings?.["sun"] === undefined || bindings?.["location"] !== undefined || !HERE.test(prompt.replaceAll("\u2019", "'"))) return [];
  return [{ path: "bindings.sun", code: "fixed-place", message: "The user asked about where they are, and this stays on one city. Add bindings.location {} so sun follows the phone, and write the place name as location.place and the city only when location.place is null." }];
}

const FOLLOW = /\b(follow\w*|wherever I|moves? with me|gps|current location|(use|to|from|for|at|in) my location|when I travel)\b/i;

/** Following the user sends their rough position to the weather service, so it is on only when they ask. */
export function weatherFollowIssues(prompt: string, design: unknown, current?: unknown): Issue[] {
  const weather = (value: unknown) => (value as { bindings?: { weather?: { followsLocation?: boolean } } } | null | undefined)?.bindings?.weather;
  const now = weather(design);
  if (now === undefined) return [];
  const follows = now.followsLocation === true;
  if (follows && weather(current)?.followsLocation !== true && !FOLLOW.test(prompt)) {
    return [{ path: "bindings.weather.followsLocation", code: "follow-not-asked", message: "The user did not ask for weather that follows them. Remove followsLocation and name the city." }];
  }
  // Asking to stop also says "follow", so an existing widget may turn it off.
  if (!follows && weather(current)?.followsLocation !== true && FOLLOW.test(prompt) && !/\b(don'?t|not|stop|never)\b/i.test(prompt.replaceAll("\u2019", "'"))) {
    return [{ path: "bindings.weather", code: "follow-missing", message: "The user asked for weather that follows them. Set followsLocation true, add bindings.location {}, and show weather.place instead of a typed city." }];
  }
  return [];
}

/** The dates of the rows a mapping such as `s1.rows[].price` reads, when they run from new to old. */
function newestFirst(value: unknown, path: string): boolean {
  const rows = path.includes("[]") ? readPath(value, path.slice(0, path.indexOf("[]")) || "[]") : undefined;
  if (!Array.isArray(rows) || rows.length < 3) return false;
  const time = (item: unknown): number => typeof item === "number" ? (item > 1e9 ? item : NaN) : typeof item === "string" && /\d{4}/.test(item) ? Date.parse(item) : NaN;
  return Object.keys(rows[0] ?? {}).some((key) => {
    const times = rows.map((row) => time((row as Record<string, unknown> | null)?.[key]));
    return times.every((at, i) => !Number.isNaN(at) && (i === 0 || at <= times[i - 1])) && times[0] > times.at(-1)!;
  });
}

export function chartOrderIssues(design: unknown, value: unknown): Issue[] {
  const mappings = (webBinding(design)?.mappings ?? {}) as Record<string, unknown>;
  const issues: Issue[] = [];
  const walk = (node: unknown, path: string): void => {
    if (Array.isArray(node)) return node.forEach((item, i) => walk(item, `${path}[${i}]`));
    if (node === null || typeof node !== "object") return;
    const { type, values } = node as { type?: unknown; values?: unknown };
    const alias = type === "bars" && typeof values === "string" ? /^\s*web\.(\w+)\s*$/.exec(values)?.[1] : undefined;
    const from = alias === undefined ? undefined : mappings[alias];
    if (typeof from === "string" && newestFirst(value, from)) {
      issues.push({ path: `${path}.values`, code: "chart-backwards", message: `This source lists the newest first, so the chart runs backwards. Use reverse(web.${alias}), and point highlightIndex at the last item if the newest is marked.` });
    }
    for (const [key, inner] of Object.entries(node)) walk(inner, `${path}.${key}`);
  };
  walk((design as { layouts?: unknown } | null)?.layouts, "layouts");
  return issues;
}

/** A chart of live data that gets no numbers draws nothing, under a heading that promises it. */
export function chartIssues(design: unknown, web: Record<string, unknown> | undefined, now = new Date(), timeZone?: string): Issue[] {
  if (web === undefined) return [];
  const issues: Issue[] = [];
  const ctx = buildContext(design, { now, timeZone, web: web as Parameters<typeof buildContext>[1]["web"] });
  const walk = (node: unknown, path: string): void => {
    if (Array.isArray(node)) return node.forEach((item, i) => walk(item, `${path}[${i}]`));
    if (node === null || typeof node !== "object") return;
    const { type, values, if: condition } = node as { type?: unknown; values?: unknown; if?: unknown };
    // Empty sources can legitimately show a fallback instead of a graph.
    // Leave per-row conditions to the checker, which has the item context.
    if (typeof condition === "string" && !/\b(item|index)\b/.test(condition) && !isTruthy(evaluate(condition, ctx))) return;
    if (type === "bars" && typeof values === "string" && /\bweb\./.test(values)) {
      const got = evaluate(values, ctx);
      // Use the same interpretation of timestamps, single-value records and
      // gaps as the widget. A second format check used to reject valid charts.
      const count = Array.isArray(got) ? got.filter((item) => chartValue(item) !== null).length : 0;
      if (count < 2) issues.push({ path: `${path}.values`, code: "chart-empty", message: `${values} has fewer than two usable readings. Map a numeric series, dated pairs or rows with one number. For several numbers select one column such as rows[].price. If there is no history, hide the chart and its labels and say so briefly.` });
    }
    for (const [key, value] of Object.entries(node)) walk(value, `${path}.${key}`);
  };
  walk((design as { layouts?: unknown } | null)?.layouts, "layouts");
  return issues;
}

/** "Keep the photo", and nothing about another one. */
export function keepsPicture(prompt: string): boolean {
  const thing = "(?:photo|picture|pic|image|background|wallpaper)";
  return new RegExp(`\\b(?:keep|same|leave|don'?t (?:change|touch|replace))\\b[^.,;]{0,30}\\b${thing}`, "i").test(prompt.replaceAll("\u2019", "'")) && !new RegExp(`\\b(?:new|different|another|other)\\b[^.,;]{0,20}\\b${thing}`, "i").test(prompt);
}

/** "2026-12-24T11:22" without an offset already is the clock of its place, so a zone shifts it by hours. */
export function shiftedTimeIssues(design: unknown, web?: Record<string, unknown>): Issue[] {
  const local = new Set<string>(), exact = new Set<string>();
  const walk = (value: unknown, key: string): void => {
    if (Array.isArray(value)) value.forEach((item) => walk(item, key));
    else if (value !== null && typeof value === "object") for (const [name, inner] of Object.entries(value)) walk(inner, name);
    else if (typeof value === "string" && /^\d{4}-\d\d-\d\d[T ]\d\d:\d\d/.test(value)) (/(Z|[+-]\d\d:?\d\d)$/.test(value) ? exact : local).add(key);
  };
  walk(web ?? {}, "");
  const text = JSON.stringify((design as { layouts?: unknown } | null)?.layouts ?? {}).replaceAll('\\"', '"');
  const bad = [...text.matchAll(/dateFormat\(([\w.[\]]+),\s*("[^"]*"),\s*"[A-Za-z]+\/[\w/+-]+"\)/g)].find(([, ref]) => {
    const name = ref.replace(/\[\d+\]/g, "").split(".").at(-1)!;
    return local.has(name) && !exact.has(name);
  });
  return bad ? [{ path: "layouts", code: "time-shifted", message: `${bad[0]} shifts the time by hours: the value has no offset, so it already is the clock of its place. Write dateFormat(${bad[1]}, ${bad[2]}) without the zone, everywhere.` }] : [];
}

/** "2026-12-23" is how a computer writes a date. */
export function rawDateIssues(prompt: string, design: unknown, web?: Record<string, unknown>): Issue[] {
  const finished = finishedText(design, { web });
  const zone = /\b(?:America|Europe|Asia|Africa|Australia|Atlantic|Pacific|Indian)\/[A-Z]\w+/.exec(finished)?.[0];
  if (zone !== undefined) return [{ path: "layouts", code: "raw-zone", message: `The widget shows ${zone}, which is a computer's name for a time zone. Say it like a person, such as "San Francisco time", or leave it out.` }];
  const raw = /\b20\d\d-\d\d-\d\d(?:T[\d:.]+Z?)?/.exec(finished)?.[0];
  return raw === undefined || /20\d\d-\d\d|\biso\b/i.test(prompt) ? [] : [{ path: "layouts", code: "raw-date", message: `The widget shows the date as ${raw}. Write it the way people do: dateFormat(value, "MMM d").` }];
}

const LIVE = /\b(?:health|weather|calendar|reminders|sun|battery|music|home|motion|contacts|location|countdown|state|web)\.\w+/g;

/** "Photo of a mountain trail" on a step counter adds the photo. The steps stay. */
export function contentLost(prompt: string, current: unknown): (design: unknown) => Issue[] {
  const read = (design: unknown): string[] => [...new Set(JSON.stringify((design as { layouts?: unknown } | null | undefined)?.layouts ?? {}).match(LIVE) ?? [])];
  const before = current !== undefined && onlyAdds(prompt) ? read(current) : [];
  let left = 2;
  return (design) => {
    // Aliases may be renamed and a line may go for space, but not all of a source.
    const now = new Set(read(design).map((field) => field.split(".")[0]));
    const gone = before.filter((field) => !now.has(field.split(".")[0]));
    if (gone.length === 0 || left-- <= 0) return [];
    return [{ path: "layouts", code: "content-lost", message: `The user only added something, and the widget no longer shows ${gone.slice(0, 4).join(", ")}. Put what it showed before back, together with what is new. On a picture it goes in the strip along the bottom edge.` }];
  };
}

/** A typed fact the widget already had, such as the ingredients, is not replaced by "--". Asked twice. */
export function blankedFacts(current: unknown): (design: unknown) => Issue[] {
  const facts = (design: unknown): [string, unknown][] => Object.entries((design as { data?: Record<string, unknown> } | null | undefined)?.data ?? {});
  const dashes = (value: unknown): number => value === null || value === "" ? 1 : JSON.stringify(value).match(/(?<![\w-])--(?![\w-])/g)?.length ?? 0;
  const had = new Map(facts(current).map(([key, value]) => [key, dashes(value)]));
  let left = 2;
  return (design) => {
    const blank = facts(design).filter(([key, value]) => dashes(value) > (had.get(key) ?? Infinity)).map(([key]) => key);
    if (blank.length === 0 || left-- <= 0) return [];
    return [{ path: `data.${blank[0]}`, code: "fact-blanked", message: `The widget had a value for ${blank.join(", ")} and now shows nothing there. Put it back. When the change needs another amount, work it out from the value that was there.` }];
  };
}

const luminance = (hex: string): number => [1, 3, 5].reduce((sum, at, i) => sum + parseInt(hex.slice(at, at + 2), 16) / 255 * [0.3, 0.59, 0.11][i], 0);

/** A dark widget that turns light, or the other way round, when the edit was about something else. Asked once. */
export function lookFlipped(prompt: string, current: unknown): (design: unknown) => Issue[] {
  const grounds = (design: unknown): Record<string, string> => {
    const { palette, layouts } = (design ?? {}) as { palette?: Record<string, unknown>; layouts?: Record<string, { background?: unknown }> };
    return Object.fromEntries(Object.entries(layouts ?? {}).flatMap(([size, root]) => {
      const named = root?.background, colour = typeof named === "string" ? palette?.[named] ?? named : undefined;
      return typeof colour === "string" && /^#[0-9a-f]{6}/i.test(colour) ? [[size, colour]] : [];
    }));
  };
  const before = grounds(current);
  let asked = /\b(dark|light|bright\w*|black|white|colou?rs?|coloured|look|style|theme|mood|vibe|design|different|photo|picture|background|red|blue|green|yellow|pink|purple|orange|brown|gr[ea]y|gold|neon|retro|vintage|instead)\b/i.test(prompt);
  return (design) => {
    if (asked) return [];
    const after = grounds(design);
    const size = Object.keys(before).find((key) => after[key] !== undefined && Math.abs(luminance(before[key]) - luminance(after[key])) > 0.5);
    if (size === undefined) return [];
    asked = true;
    return [{ path: `layouts.${size}.background`, code: "look-changed", message: `The background was ${before[size]} and is now ${after[size]}, though the user only asked for something else. Keep the palette, paletteDark and backgrounds as they were, and give what is new a colour that reads well on them.` }];
  };
}

/** An edit that says nothing about the picture and loses it is asked once to put it back. */
export function pictureLost(prompt: string, current: unknown): (design: unknown) => Issue[] {
  const picture = /\{[^{}]*"type":"image"[^{}]*"ref":"(?!music-)[^"]*"/;
  let asked = !picture.test(JSON.stringify(current) ?? "") || (!keepsPicture(prompt) && /\b(photos?|pictures?|pics?|images?|background|wallpaper)\b/i.test(prompt));
  return (design) => {
    if (asked || picture.test(JSON.stringify(design) ?? "")) return [];
    asked = true;
    return [{ path: "layouts", code: "picture-lost", message: "The widget had a picture and it is gone, though the user did not ask to remove it. Put the same image node back, filling the widget, with the text in the strip along its bottom edge. Leave it out only when the widget is now about something else that the picture does not show." }];
  };
}

/** The sample route never reads a connector or creates a refresh source. */
export function sampleIssues(design: unknown): Issue[] {
  const issues: Issue[] = [];
  const widget = design as { layouts?: Record<string, unknown>; bindings?: Record<string, unknown> };
  if (Object.keys(widget?.bindings ?? {}).length > 0) {
    issues.push({ code: "sample-source", path: "bindings", message: "Remove all bindings. Use static sample data." });
  }
  const layouts = widget?.layouts ?? {};
  for (const [size, layout] of Object.entries(layouts)) {
    if (!/\bsample data\b/i.test(finishedText({ ...widget, layouts: { [size]: layout } }))) {
      issues.push({ code: "sample-label", path: "layouts." + size, message: "Show the words Sample data on this preview." });
    }
  }
  return issues;
}

/** Live data plus the last check: no design may show a fact nobody supplied. */
export async function prepareLiveData(input: PrepareInput): Promise<LiveData> {
  let picture: FoundPicture | undefined;
  const gathered = await gatherLiveData(input, (found) => { picture = found; });
  if (picture && !gathered.ask) input.onEvent?.({ type: "picture", url: picture.url, credit: picture.credit });
  const live = { ...gathered, context: [homeText(input.timeZone), input.current === undefined ? "" : earlierText(input.earlier), input.current === undefined ? "" : EDIT_RULE, JSON.stringify(input.current)?.includes('"type":"image"') && !picture ? ON_PICTURE : "", picture ? pictureText(picture) : "", gathered.context].filter(Boolean).join("\n") };
  let accepted: string | undefined;
  const pictureIssues = pictureGuard(input.prompt, picture !== undefined);
  const lostIssues = picture ? () => [] : pictureLost(input.prompt, input.current);
  const lookIssues = lookFlipped(input.prompt, input.current);
  const contentIssues = contentLost(input.prompt, input.current);
  const blankIssues = blankedFacts(input.current);
  return {
    ...live,
    picture,
    check: async (design) => {
      const web = live.values(design);
      const now = new Date((input.now ?? Date.now)());
      const issues = [...await live.check(design), ...fixedPlaceIssues(input.prompt, design), ...weatherFollowIssues(input.prompt, design, input.current), ...chartIssues(design, web, now, input.timeZone), ...pictureIssues(design), ...lostIssues(design), ...lookIssues(design), ...contentIssues(design), ...blankIssues(design), ...rawDateIssues(input.prompt, design, web), ...shiftedTimeIssues(design, web)];
      if (issues.length > 0) return issues;
      // A layout-only repair says nothing new, so it is not read again.
      const claims = shownText(design).join("\n");
      if (claims === accepted) return [];
      const invented = await inventedFacts({ model: input.model, prompt: input.prompt, current: input.current, context: live.context, design, web, now, timeZone: input.timeZone, signal: input.signal });
      if (invented.length === 0) accepted = claims;
      return invented;
    },
  };
}

/** The saved lookups behind an edited widget, when they are this user's. */
async function savedSource(input: PrepareInput, url: unknown): Promise<SourceRecord | undefined> {
  if (typeof url !== "string" || !input.sourceBase || !url.startsWith(sourceUrl(input.sourceBase, ""))) return undefined;
  const source = await input.readSource?.(url.slice(sourceUrl(input.sourceBase, "").length)).catch(() => undefined);
  return source?.userId === input.userId ? source : undefined;
}

/** What the edited widget's own source answers now. Undefined when it cannot be read. */
async function boundValue(input: PrepareInput, url: unknown): Promise<Record<string, unknown> | undefined> {
  if (typeof url !== "string") return undefined;
  try {
    if (input.sourceBase && url.startsWith(sourceUrl(input.sourceBase, ""))) {
      return (await savedSource(input, url))?.snapshot;
    }
    const value = await input.web?.call("fetch_source", { url }, input.signal);
    return value !== null && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : undefined;
  } catch {
    return undefined;
  }
}

async function gatherLiveData(input: PrepareInput, onPicture: (found: FoundPicture) => void): Promise<LiveData> {
  const now = input.now ?? Date.now;
  // A restored snapshot must not fall back to a public fetch when the
  // private source store is unavailable during onboarding.
  const snapshotURL = (url: unknown) => input.noConnectors && typeof url === "string"
    && (/\/functions\/v1\/widget-source\//i.test(url) || /^https?:\/\/[^/]+\/source\/[\w-]{32}(?:[?#]|$)/i.test(url));
  const binding = webBinding(input.current);
  const bound = snapshotURL(binding?.url) ? undefined : binding;
  // Without these an edit repeats a lookup with other settings, and a value the user did not touch changes.
  const before: Pick<GatheredCall, "connectionId" | "tool" | "args">[] = (await savedSource(input, bound?.url))?.calls
    ?? (typeof bound?.url === "string" && input.web ? [{ connectionId: WEB_CONNECTION, tool: "fetch_source", args: { url: bound.url } }] : []);
  const lookups = before.map((call) => `- ${call.tool} ${JSON.stringify(call.args).slice(0, 500)}`);
  const allowed = `${input.prompt}\n${typeof bound?.url === "string" ? bound.url : ""}`;
  const data = (input.current as { data?: unknown } | undefined)?.data;
  const typed = data === undefined ? "" : JSON.stringify(data).slice(0, 2_000);
  const hasPicture = /"type":"image"[^{}]*"ref":"(?!music-)/.test(JSON.stringify(input.current) ?? "");
  const tools: DataTool[] = [
    ...input.connectorTools,
    ...(input.web?.tools ?? []).map((tool) => ({ ...tool, connectionId: WEB_CONNECTION, web: true })),
    // A picture the user attached wins over one from the web.
    ...(input.pictures && input.web?.bytes && !hasAttachment(input.prompt) && !(hasPicture && keepsPicture(input.prompt)) ? [{ ...PICTURE_TOOL, tool: PICTURE_TOOL.name, explore: true, connectionId: WEB_CONNECTION, web: true }] : []),
  ];
  async function picture(args: Record<string, unknown>, signal?: AbortSignal): Promise<unknown> {
    const found = await findPicture({ args, sizes: input.sizes, request: input.prompt, model: input.model, get: input.web!.bytes!, search: input.web!.tools.some((tool) => tool.tool === "web_search") ? async (query) => String(await input.web!.call("web_search", { query }, signal)) : undefined, signal });
    onPicture(found);
    return { found: found.shows, note: "It is on the widget now. Do not list it in finish_data." };
  }
  const dated = (args: Record<string, unknown>): Record<string, unknown> =>
    typeof args["url"] === "string" ? { ...args, url: relativeDates(args["url"], new Date(now()), input.timeZone, input.prompt) } : args;
  const { calls: made, missing, facts = [], ask, note } = await gatherData({
    model: input.model,
    tools,
    prompt: input.current === undefined ? input.prompt : [
      `${input.prompt}`,
      `This changes an existing widget named ${JSON.stringify((input.current as { name?: unknown }).name ?? "")}${bound ? `, which already reads ${JSON.stringify(lookups.length > 0 ? { mappings: bound.mappings } : bound).slice(0, 1500)}` : ""}.`,
      ...(lookups.length > 0 ? [`Its values come from these lookups. When you need one again, repeat it with the same arguments, except for what the user changes:\n${lookups.join("\n")}`] : []),
      ...(input.earlier?.length ? [earlierText(input.earlier)] : []),
      ...(typed ? [`Fixed values already on it, checked before. Give the ones still needed as page facts without looking them up again: ${typed}`] : []),
      EDIT_RULE,
      ...(hasPicture ? ["It shows a picture, which stays by itself whatever else changes. Call find_picture only when the user asks for another picture or names something else to show in it, never when they say to keep it."] : []),
      "A value it reads live stays live. Never turn it into a tap value.",
      "If the change needs no new data, call finish_data with only the facts the change adds, or an empty list, and look nothing up. If it needs new live data, fetch everything the widget will show, including what it already shows.",
    ].join("\n"),
    known: typed,
    now: new Date(now()),
    timeZone: input.timeZone,
    canAsk: input.canAsk,
    connectorCards: !!input.connectionLibrary,
    noConnectors: input.noConnectors,
    editing: input.current !== undefined,
    drawings: input.drawings,
    pen: input.pen,
    signal: input.signal,
    onEvent: input.onEvent,
    call: (tool, args, signal) => snapshotURL(args["url"]) ? Promise.reject(new Error("Private source unavailable")) :
      tool.tool === PICTURE_TOOL.name ? picture(args, signal) : tool.web ? input.web!.call(tool.tool, dated(args), signal) : input.callConnector(tool.connectionId, tool.tool, args, signal),
  });

  // Only the authenticated catalog can authorize an offer. Never take a URL
  // or an app name from the model, and ignore references in old widget data.
  if (!ask && input.canAsk && input.connectionLibrary && facts.some(f => f.from === "missing")) {
    const library = await input.connectionLibrary().catch(() => []);
    const words = [input.prompt.split("\n\nSill asked:")[0], ...input.prompt.matchAll(/^The user answered: (.*)$/gm)].map(
      part => typeof part === "string" ? part : part[1]
    ).join(" ");
    const app = library.find(item => {
      if (item.kind !== "ready" || item.status === "connected" || item.id === "custom") return false;
      const name = item.name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
      const named = new RegExp(`\\b${name}\\b`, "i");
      return named.test(words) && !new RegExp(`\\b${name}[- ](?:inspired|style|themed|like|gradient)\\b`, "i").test(words)
        && !input.prompt.includes(`Sill asked: Connect ${item.name}?`)
        && facts.some(f => f.from === "missing" && f.ref === "connect:" + item.id);
    });
    if (app) return { context: "", check: () => [], finalize: async () => {}, calls: [], values: () => undefined,
      ask: { question: `Connect ${app.name}?`, options: ["Use sample data"], connectorId: app.id } };
  }
  if (ask) return { context: "", check: () => [], finalize: async () => {}, calls: [], values: () => undefined, ask };

  const calls = made.map((call) => call.connectionId === WEB_CONNECTION ? { ...call, args: dated(call.args) } : call);
  // New data must not push out what the widget already shows, so its own lookups come along.
  if (calls.length > 0) {
    const known = new Set(calls.map((call) => `${call.tool} ${JSON.stringify(call.args)}`));
    const kept = await Promise.all(before.filter((call) => !known.has(`${call.tool} ${JSON.stringify(call.args)}`)).slice(0, 4).map(async (call, index) => {
      try {
        const value = call.connectionId === WEB_CONNECTION ? await input.web?.call(call.tool, call.args, input.signal) : await input.callConnector(call.connectionId, call.tool, call.args, input.signal);
        return value === undefined ? [] : [{ ...call, alias: `was${index + 1}`, toolName: call.tool, value }];
      } catch {
        return [];
      }
    }));
    calls.push(...kept.flat());
  }

  if (note) input.onEvent?.({ type: "step", id: "data-note", label: note, state: "done" });
  if (missing) input.onEvent?.({ type: "step", id: "data-missing", label: `No live source: ${missing}`, state: "failed" });
  const missingText = missing ? `No live source was found for this: ${missing}. ${input.noConnectors ? "Omit unavailable values. Never invent private data or suggest connecting an app." : MISSING_RULE}` : "";
  const base = { calls, missing, finalize: async () => {}, values: () => undefined };
  const kept = calls.length === 0 ? await boundValue(input, bound?.url) : undefined;
  if (kept !== undefined) {
    const url = bound!.url as string;
    return {
      ...base,
      context: [
        `The widget reads ${url}, which answers this now. Keep that URL for what still comes from it, and add a mapping with a JSON path that exists here to show another of its values. When the request drops or replaces something, delete its text, its mapping, and bindings.web once nothing reads it:`,
        "```json",
        truncate(kept, 6_000),
        "```",
        factsText(facts, false),
        missingText,
      ].filter(Boolean).join("\n"),
      check: (design) => [...(webBinding(design) === undefined ? [] : bindingIssues(design, { url, value: kept, allowed })), ...factUseIssues(design, facts)],
      values: (design) => webBinding(design) === undefined ? undefined : mappedValues(design, kept),
    };
  }
  if (calls.length === 0) {
    return { ...base, context: [factsText(facts, false), missingText].filter(Boolean).join("\n"), check: (design) => [...bindingIssues(design, { allowed }), ...factUseIssues(design, facts)] };
  }

  const at = now();
  // The phone reads the whole answer, so a lookup that kept a part of it goes through Sill's source instead.
  const whole = calls.length === 1 && Object.entries(calls[0].args).every(([key, value]) => key === "url" || key === "limit" || value === "" || value == null);
  const only = whole && calls[0].connectionId === WEB_CONNECTION ? String(calls[0].args["url"]) : undefined;
  const direct = only !== undefined && input.web?.phoneReadable(only) ? only : undefined;
  const snapshot = snapshotOf(calls, at);
  if (direct === undefined && !input.sourceBase) {
    return {
      ...base,
      context: [
        `Real data fetched at ${snapshot["updatedAt"]}. Live refresh is not available for this widget, so put the values the widget shows into data and render them from there, with a small "as of" time. Store that time as the exact UTC timestamp above in data.asOf and show it with dateFormat(data.asOf, "h:mm a") so it appears in the user's time zone. Never write a clock time as text yourself.`,
        "```json",
        truncate(snapshot, 8_000),
        "```",
        "Use only these real values. Never invent values.",
        factsText(facts, false),
        missingText,
      ].join("\n").trim(),
      check: (design) => [...bindingIssues(design, { allowed }), ...factUseIssues(design, facts)],
    };
  }

  const token = randomToken(24);
  const url = direct ?? sourceUrl(input.sourceBase!, token);
  const value = direct ? calls[0].value : snapshot;
  const hosts = [...new Set(calls.filter((c) => c.connectionId === WEB_CONNECTION).map((c) => siteName(String(c.args["url"]))))];
  return {
    ...base,
    context: [
      "Real data is available for this widget.",
      `Bind it with bindings.web: url "${url}" exactly, refreshMinutes 30 (15 for fast-changing values, 360 for daily ones), and mappings whose JSON paths exist in this answer:`,
      ...(calls.some((call) => call.alias.startsWith("was")) ? ["Lookups named was1, was2 and so on are what the widget showed before this change. Keep using them for everything the user did not ask to change."] : []),
      ...(direct ? [] : calls.map((call) => `- ${call.alias}: ${call.toolName} ${JSON.stringify(call.args).slice(0, 400)}`)),
      "Current answer (design for these exact fields; arrays can be mapped whole and rendered with foreach; long lists are shortened here):",
      "```json",
      truncate(value, 8_000),
      "```",
      ...calls.filter((call) => emptyNote(call.value)).map((call) => `${direct ? "" : `${call.alias}: `}${emptyNote(call.value).trim()}`),
      "Every live value on the widget must come from these mappings, including names, dates and units that can change. Never copy a value from the answer into text or data, and never invent one.",
      "Before the first refresh a mapped value is null. Guard the hero value: {{ web.x == null ? \"--\" : web.x }}.",
      ...(direct ? [] : ["The path updatedAt is the time of the last refresh. In medium and large show it small with dateFormat, which gives the user's local time."]),
      'Trains, flights, opening hours, sunrise and tides are shown in the time of their place, with its zone as the third argument: dateFormat(x, "HH:mm", "Europe/Zurich"). That is for a time with an offset or a Z. A time without one, such as 2026-12-24T11:22, already is the clock of that place: leave the zone out, or it is shifted. Matches, launches and releases are in the user\'s own time, with no zone.',
      ...(hosts.length > 0 ? [`In medium and large, credit the source in small text: ${hosts.join(", ")}.`] : []),
      factsText(facts, direct !== undefined),
      missingText,
    ].join("\n").trim(),
    check: (design) => [...bindingIssues(design, { url, value, allowed }), ...factUseIssues(design, facts)],
    values: (design) => mappedValues(design, value),
    finalize: async (design) => {
      const minutes = boundRefreshMinutes(design, url);
      if (direct !== undefined || minutes === undefined) return;
      const paths = Object.values((webBinding(design)?.mappings ?? {}) as Record<string, unknown>).map(String);
      const used = calls.filter((call) => !call.alias.startsWith("was") || paths.some((path) => path.startsWith(`${call.alias}.`) || path.startsWith(`${call.alias}[`) || path === call.alias));
      await input.saveSource(newSource({ token, userId: input.userId, calls: used, refreshMinutes: minutes, now: at }));
    },
  };
}
