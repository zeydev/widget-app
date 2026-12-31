// The drawing a widget is made of, written as code for Sill's own kit (pen/).
// Node and Deno.
//
// The ordinary design comes first. It holds the data, the live sources and the
// buttons, and it stays in the widget as the backup. Here the same request is
// then drawn freely: a short reading says what must be readable, the model
// writes widget(d), the phone runs and measures it with ordinary and extreme
// data, a critic looks at the pictures, and the faults go back to the model.
// The code only ever runs on the phone. This file never runs it.

import { check } from "../lang/checker.ts";
import { buildContext } from "../lang/context.ts";
import { evaluate, type Value } from "../lang/expr.ts";
import { moments } from "../lang/states.ts";
import { generateWithArt, withoutArt, type ArtOptions } from "./art.ts";
import { combinedSetup } from "./pen-setup.ts";
import { extractJsonObject, normalizeSizes, sizeEdit, type ContentPart, type GenerateEvent, type GenerateResult, type Message, type Provider, type Size } from "./generate.ts";
import { PEN_CRITIC_MD, PEN_EXAMPLES, PEN_GUIDE_MD, PEN_INPUTS_MD, PEN_PLANNER_MD, LANGUAGE_MD } from "./prompts.gen.ts";

type Obj = { [key: string]: unknown };
const isObj = (value: unknown): value is Obj => value !== null && typeof value === "object" && !Array.isArray(value);

/** What the phone is asked to draw: the code with a few samples of its data. */
export type PenJob = { size: Size; code: string; samples: Obj[]; hard: Obj[]; lists: boolean };
/** Where the words of one drawing are, in widget units. */
export type PenBox = { s: string; z: number; k?: number; l: number; r: number; t: number; b: number };
export type PenDraw = { error?: string; facts: string[]; boxes: PenBox[]; taps: string[] };
export type PenPicture = { mediaType: "image/png" | "image/jpeg"; data: string };
export type PenDrawn = {
  /** Set when the code could not be read at all. */
  error?: string;
  /** Sizes that are the same in every sample, for the saved design. */
  fit?: Obj;
  /** The samples first, then the hard ones. */
  draws: PenDraw[];
  /** The samples in one picture, then the hard ones in another. */
  pictures: PenPicture[];
};

export type PenDesign = { inputs: { [name: string]: string }; samples: Obj[]; code: { [size in Size]?: string }; fit?: { [size in Size]?: Obj } };

export type PenOptions = ArtOptions & {
  /** The app that asked can run and draw pen code. Null means nobody answered. */
  drawPen?: (job: PenJob) => Promise<PenDrawn | null>;
  /** A quicker setting of the same model for reading, judging and fixing. */
  thinker?: Provider;
  /** One call prepares the data, the fields and the plan of a new widget. */
  combined?: boolean;
  /** Only other sizes of a drawn widget are made. Set inside. */
  added?: boolean;
  /** No new round starts after this many milliseconds from the start. */
  budgetMs?: number;
};

const CANVAS: Record<Size, [number, number]> = { small: [170, 170], medium: [364, 170], large: [364, 382], extraLarge: [364, 594] };
const FORMS = /^(headline|sentence|low|wide|ledger|panel|level|above|scene)$/;
const LETTERS = "ABCDE";
const MAX_ROUNDS = 4;
const INPUT_NAME = /^[A-Za-z][A-Za-z0-9_]{0,31}$/;

export function withoutPen(design: unknown): unknown {
  if (!isObj(design) || !("pen" in design)) return design;
  const { pen: _, ...bare } = design;
  return bare;
}

/** A photo cannot be drawn by the pen, so such a widget stays an ordinary design. */
export const holdsPhoto = (design: unknown): boolean => /"type"\s*:\s*"image"|"ref"\s*:/.test(JSON.stringify(isObj(design) ? design["layouts"] : null));

const sizeWords = (w: number, h: number): string => w < 200 ? "small, 170 by 170" : h > 400 ? "extra large, 364 by 594, a whole Home Screen page" : h > 200 ? "large, 364 by 382" : "medium, 364 by 170";

async function ask(provider: Provider, system: string, messages: Message[], signal?: AbortSignal): Promise<string> {
  for (let attempt = 0; ; attempt++) {
    let text = "";
    try {
      for await (const chunk of provider.stream({ system, messages, signal })) text += chunk;
      if (text.trim().length > 0 || attempt >= 2) return text;
    } catch (error) {
      if (signal?.aborted || attempt >= 2) throw error;
    }
  }
}

/** The last js block that defines widget(d). */
export function codeIn(answer: string): string | undefined {
  return [...answer.matchAll(/```(?:js|javascript)?\s*\n([\s\S]*?)```/g)].map((m) => m[1]!).filter((c) => /\bwidget\b/.test(c)).at(-1)?.trim();
}

// ---------- the data ----------

/** A value as the drawing sees it. A moment becomes milliseconds, as on the phone. */
export function plainValue(value: Value | undefined): unknown {
  if (value === undefined || value === null) return null;
  if (value instanceof Date) return value.getTime();
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (Array.isArray(value)) return value.map(plainValue);
  if (typeof value === "object") return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, plainValue(v)]));
  return value;
}

/** A full date and time as milliseconds. Anything else stays as it is. */
const asMoment = (value: unknown): unknown => typeof value === "string" && /^\d{4}-\d\d-\d\dT\d\d:\d\d/.test(value) && Number.isFinite(Date.parse(value)) ? Date.parse(value) : value;

type Reading = { now: Date; timeZone?: string; web?: Obj };

function read(design: Obj, inputs: PenDesign["inputs"], reading: Reading): Obj {
  const { now, timeZone, web } = reading;
  const soon = (hours: number): Date => new Date(now.getTime() + hours * 3_600_000);
  const bindings = isObj(design["bindings"]) ? design["bindings"] : {};
  const ctx = buildContext(design, {
    now, timeZone, web: web as { [alias: string]: Value } | undefined,
    // Ordinary entries, so a list has rows. The person's own never leave the phone.
    ...(isObj(bindings["calendar"]) ? { calendar: { calendarStatus: "ok", events: ["Team standup", "Lunch with Mia", "Farmers market", "Family dinner"].map((title, i) => ({ title, start: soon(1 + i * 3), end: soon(2 + i * 3), location: i % 2 ? "Cafe Luna" : null, isAllDay: false })) } } : {}),
    ...(isObj(bindings["reminders"]) ? { reminders: { remindersStatus: "ok", openReminders: ["Water the plants", "Call the dentist", "Book train tickets"].map((title, i) => ({ title, dueDate: soon(i * 5) })) } } : {}),
    ...(isObj(bindings["health"]) ? { health: { steps: 6432, distance: 4800, sleepMinutes: 432, sleepAverageMinutes: 441, sleepLabel: "7h 12m", heartRate: 68, restingHeartRate: 58, hrv: 52, activeEnergy: 420, exerciseMinutes: 24, standHours: 8, moveGoal: 600, exerciseGoal: 30, standGoal: 12, waterLiters: 1.2, week: { steps: [8210, 6400, 9120, 7300, 10240, 5100, 6432], sleepMinutes: [410, 432, 465, 398, 440, 502, 432], activeEnergy: [510, 380, 620, 450, 700, 300, 420] } } } : {}),
  });
  // A tap in a frozen moment is stored as text. The phone gives a drawing milliseconds, so the sample must too.
  return Object.fromEntries(Object.entries(inputs).map(([name, expression]) => {
    const value = plainValue(evaluate(expression, ctx));
    return [name, /ChangedAt\b/.test(expression) ? asMoment(value) : value];
  }));
}

const penFaults = (design: unknown, { now, web }: Reading): string[] =>
  check(design, { now, web }).errors.filter((e) => e.path.startsWith("pen")).map((e) => `${e.path.replace("pen.inputs.", "")}: ${e.message}`);

const shapeOf = (value: unknown): string => value === null ? "null" : Array.isArray(value) ? "list" : typeof value;

/** Every sample has the same fields, and each field the same kind of value or null. */
function sameShape(first: Obj, other: Obj): Obj | undefined {
  const out: Obj = {};
  for (const [name, value] of Object.entries(first)) {
    const theirs = name in other ? other[name] : value;
    if (theirs !== null && value !== null && shapeOf(theirs) !== shapeOf(value)) return undefined;
    out[name] = theirs;
  }
  return out;
}

/** The fields the drawing reads, checked one by one against the real design. */
export async function readInputs(options: PenOptions, design: Obj, reading: Reading): Promise<{ inputs: PenDesign["inputs"]; samples: Obj[]; note: string }> {
  const thinker = options.thinker ?? options.provider;
  const messages: Message[] = [{ role: "user", content: `Request: ${options.prompt}\n\nThe widget:\n${JSON.stringify(withoutPen(withoutArt(design)))}` }];
  for (let attempt = 0; ; attempt++) {
    const answer = await ask(thinker, `${PEN_INPUTS_MD}\n# The language\n\n${LANGUAGE_MD}`, messages, options.signal);
    const parsed = extractJsonObject(answer);
    const raw = isObj(parsed) && isObj(parsed["inputs"]) ? parsed["inputs"] : {};
    const inputs: PenDesign["inputs"] = {};
    const faults: string[] = [];
    for (const [name, expression] of Object.entries(raw).slice(0, 24)) {
      if (!INPUT_NAME.test(name) || typeof expression !== "string") { faults.push(`"${name}" needs a plain name and one expression as text.`); continue; }
      inputs[name] = expression.replace(/^\s*\{\{([\s\S]*)\}\}\s*$/, "$1").trim();
    }
    // The checker knows the language, the bindings and the limits. It has the last word on each expression.
    faults.push(...penFaults({ ...design, pen: { inputs, samples: [], code: {} } }, reading));
    if (Object.keys(inputs).length === 0) faults.push("There is no field.");
    if (faults.length === 0) {
      const first = read(design, inputs, reading);
      const probe = { ...design, layouts: { ...design["layouts"] as Obj, pen: Object.values(inputs).map((values) => ({ type: "bars", values })) } };
      const later = moments(probe, reading.now, reading.timeZone).map((moment) => {
        const frozen = moment.design as Obj;
        const list = (frozen["layouts"] as Obj)["pen"] as { values: string }[];
        return read(frozen, Object.fromEntries(Object.keys(inputs).map((name, i) => [name, list[i]!.values])), reading);
      });
      const moment = (name: string): boolean => /ChangedAt\b/.test(inputs[name] ?? "");
      const others = (Array.isArray((parsed as Obj)["others"]) ? (parsed as Obj)["others"] as unknown[] : []).filter(isObj)
        .map((set) => Object.fromEntries(Object.entries(set).map(([name, value]) => [name, moment(name) ? asMoment(value) : value])));
      const samples: Obj[] = [first], seen = new Set([JSON.stringify(first)]);
      // One real later moment, then the days the model thought of, then any other moment.
      for (const next of [...later.slice(0, 1), ...others, ...later.slice(1)]) {
        const fitted = sameShape(first, next), key = JSON.stringify(fitted);
        if (samples.length < 3 && fitted && !seen.has(key)) { seen.add(key); samples.push(fitted); }
      }
      return { inputs, samples, note: typeof (parsed as Obj)["note"] === "string" ? String((parsed as Obj)["note"]).slice(0, 600) : "" };
    }
    if (attempt >= 2) throw new Error(`No usable fields: ${faults[0]}`);
    messages.push({ role: "assistant", content: answer.slice(0, 20_000) }, { role: "user", content: `These must be fixed:\n${faults.slice(0, 12).join("\n")}\nAnswer with the whole JSON again.` });
  }
}

// ---------- the plan ----------

type Must = { key: string; max?: number; drawn?: boolean };
export type PenBrief = {
  ask: string; note: string; w: number; h: number; sets: Obj[]; hard: Obj[]; buttons: string[];
  must: Must[]; names: string[]; style: string[]; series: string[]; text: string; examples: typeof PEN_EXAMPLES;
};

const samplesText = (sets: Obj[], from = 0): string => sets.map((set, i) => `${LETTERS[from + i]}: ${JSON.stringify(set)}`).join("\n");
const strings = (value: unknown): string[] => (Array.isArray(value) ? value : []).filter((v): v is string => typeof v === "string" && v.trim().length > 0);
const exampleSize = (e: { w: number; h: number }): string => sizeWords(e.w, e.h).split(",")[0]!;

async function plan(options: PenOptions, brief: PenBrief): Promise<Obj | undefined> {
  const system = PEN_PLANNER_MD.replace("EXAMPLES", () => PEN_EXAMPLES.map((e) => `${e.id} (${exampleSize(e)}): ${e.shape}`).join("\n"));
  for (let attempt = 0; attempt < 2; attempt++) {
    const answer = await ask(options.thinker ?? options.provider, system, [{ role: "user", content: `Request: "${brief.ask}"\nSize: ${sizeWords(brief.w, brief.h)}\n${brief.note}\nSamples:\n${samplesText(brief.sets)}` }], options.signal);
    const found = extractJsonObject(answer);
    if (isObj(found) && typeof found["question"] === "string" && Array.isArray(found["must"])) return found;
  }
  return undefined;
}

/** Turns the reading into the words the maker gets, and the facts that are checked afterwards. */
export function settle(brief: PenBrief, found: Obj | undefined): PenBrief {
  const usual = brief.w < 200 ? ["knitting", "ev"] : brief.h > 200 ? ["cycling", "packing"] : ["surf", "piano"];
  const wanted = [...strings(found?.["examples"]).map((id) => id.split(/[ (]/)[0]!), ...usual];
  const examples = [...new Set(wanted)].map((id) => PEN_EXAMPLES.find((e) => e.id === id)).filter((e): e is typeof PEN_EXAMPLES[number] => e !== undefined).slice(0, 2);
  if (!found) return { ...brief, examples, text: "none. Decide everything yourself." };
  const seen = new Set<string>();
  const must = (found["must"] as unknown[]).filter(isObj)
    .map((m) => ({ key: String(m["key"]).split(/[.\[ ]/)[0]!, max: typeof m["max"] === "number" ? m["max"] : 0, drawn: m["drawn"] === true }))
    .filter((m) => brief.sets.some((set) => m.key in set) && !seen.has(m.key) && seen.add(m.key));
  // A thing that is drawn names itself. Asking for its word as well printed a stray "fox" under the fox.
  const pictured = must.filter((m) => m.drawn).flatMap((m) => brief.sets.map((set) => fold(set[m.key]).trim()));
  const words = strings(found["names"]), names = words.some((name) => pictured.includes(fold(name).trim())) ? [] : words, style = strings(found["style"]);
  const kind = /^(plain|graph|picture|look)$/.test(String(found["kind"])) ? String(found["kind"]) : "";
  const forms = strings(found["forms"]).filter((form) => FORMS.test(form) && !(form === "panel" && brief.w < 200)).join(", ");
  const hard = (Array.isArray(found["hard"]) ? found["hard"] : []).filter(isObj).map((set) => sameShape(brief.sets[0]!, set)).filter((set): set is Obj => set !== undefined).slice(0, 2);
  const series = /^\s*none\b/i.test(String(found["graphs"])) ? [] : Object.keys(brief.sets[0]!).filter((key) => brief.sets.filter((set) => { const v = set[key]; return Array.isArray(v) && v.length >= 6 && v.every((n) => typeof n === "number"); }).length >= 2);
  const readable = must.filter((m) => !m.drawn).map((m) => m.key + (m.max ? ` (first ${m.max})` : "")).join(", ");
  const drawn = must.filter((m) => m.drawn).map((m) => m.key).join(", ");
  const lines = [
    `The question: ${found["question"]}`, `The subject to name: ${found["subject"] ?? ""}`,
    names.length ? `In every sample at least one of these words is on the widget: ${names.join(", ")}` : "",
    style.length ? `Look only, never printed as words: ${style.join(", ")}` : "",
    `Readable in every sample: ${readable}`,
    found["absent"] ? `Not in the data, so leave it out and do not mention it: ${found["absent"]}` : "",
    drawn ? `Shown by the drawing, exact and not printed: ${drawn}` : "",
    `Graph: ${found["graphs"] ?? "none"}`, `Would mislead: ${found["avoid"] ?? ""}`,
    kind ? `Kind of widget: ${kind}${found["why"] ? `, because ${found["why"]}` : ""}` : "",
    forms ? `Layouts that would fit, best first: ${forms}` : "",
    `These are suggestions from a first reading. You choose the tools: before the code, write one line "Tools:" naming the layout, the graph, drawing or neither, and why each earns its place for this person. Leave out what does not. Colours and voice are yours. Your function will also be drawn with unusual data you have not seen: longer names, more or fewer items, zero. Choose what serves this request best; a number at the top is fine when it is the best answer.`,
  ];
  return { ...brief, must, names, style, series, hard, examples, text: lines.filter(Boolean).join("\n") };
}

// ---------- faults anyone can see in the finished words ----------

type Placed = PenBox & { n: string };
const quote = (text: string): string => `"${text}"`;

/** Cut words, bare dashes and hidden names. */
export function plainFaults(boxes: Placed[], brief: Pick<PenBrief, "sets">): string[] {
  return boxes.flatMap((box) => {
    const alone = !boxes.some((q) => q !== box && q.n === box.n && Math.abs(q.z - box.z) < 1 && Math.abs(q.l - box.l) < 2 && Math.abs(q.t - box.t) < box.z * 1.5);
    const s = box.s.trim();
    const longName = /…$/.test(s) && brief.sets.some((set) => Object.values(set).flat().some((v) => typeof v === "string" && v.length > 34 && v.includes(s.slice(0, -1).trim())));
    if (longName) return [];
    if (/…$|\.\.\.$/.test(s)) return [`${box.n}: ${quote(s)} is cut off`];
    if (/^(\+|and |plus )?\s*\d+ (more|others?)\b(?! (days?|weeks?|months?|hours?|minutes?|to go|left|until|than)\b)/i.test(s) && brief.sets.some((set) => Object.values(set).some((v) => Array.isArray(v) && v.length > 1 && v.some((q) => typeof q === "string" || isObj(q) && (q["name"] || q["title"]))))) return [`${box.n}: ${quote(s)} hides names; show them all or only the number asked for`];
    if (/^[-–—]+$/.test(s)) return [`${box.n}: a bare dash; say in words what is not known`];
    if (alone && /^(none|nothing|n\/a|null|true|false)$/i.test(s)) return [`${box.n}: ${quote(s)} on its own does not say what; write 0 with its unit, or name what is missing`];
    return [];
  });
}

const fold = (text: unknown): string => String(text).replaceAll("&nbsp;", " ").toLowerCase().normalize("NFKD").replace(/[\u0300-\u036f]/g, "").replace(/[\u2018\u2019]/g, "'");
const MONTHS = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec";
const DATES = new RegExp(`\\b\\d{1,2}(?:st|nd|rd|th)? (?=${MONTHS})|(?<=(?:${MONTHS})[a-z]* )\\d{1,2}\\b|\\b\\d{1,2}:\\d{2}\\b`, "g");

/** The signs people write instead of a currency code. */
const MONEY: { [code: string]: string[] } = { EUR: ["€"], USD: ["$"], GBP: ["£"], JPY: ["¥"], CNY: ["¥"], INR: ["₹"], KRW: ["₩"], PHP: ["₱"], BRL: ["r$"], AUD: ["$"], CAD: ["$"], MXN: ["$"], SGD: ["$"], NZD: ["$"] };

/** Every asked fact is really there, in every sample. It reads the finished words, so it cannot be talked round. */
export function missingFacts(boxes: Placed[], brief: Pick<PenBrief, "sets" | "must" | "names" | "style" | "note">): string[] {
  const out: string[] = [];
  brief.sets.forEach((set, i) => {
    const letter = LETTERS[i]!, words = boxes.filter((b) => b.n === letter).map((b) => b.s), text = fold(words.join(" | ")), flat = text.replace(/ \| /g, " ");
    const numbers = new Set((text.replace(DATES, " ").replace(/(\d)[\s,\u00a0\u202f](?=\d{3}\b)/g, "$1").match(/\d+(?:\.\d+)?/g) ?? []).map(Number));
    const hasNumber = (v: number): boolean => {
      const size = Math.abs(v);
      if (v === 0 || numbers.has(size) || numbers.has(Math.round(size)) || numbers.has(+size.toFixed(1))) return true;
      if (size <= 1 && new RegExp(`(^|[^\\d.])${Math.round(size * 100)}(\\.\\d+)?\\s?%`).test(text)) return true;
      if (v === 1 && /\b(done|complete|completed|finished|full|ready)\b/.test(text) && brief.sets.some((s) => Object.values(s).some((x) => typeof x === "number" && x > 0 && x < 1))) return true;
      if (size < 1 && (/\b(shares?|fractions?)\b/.test(brief.note) || /\b(today|now)\b/.test(text))) return true;
      return size === 1 && /\b(tomorrow|yesterday|one)\b/.test(text);
    };
    /** Minutes may be read as a clock or as hours and days: 950 is "15:50" or "15 h 50 min". */
    const hasWait = (key: string, v: number): boolean => {
      const total = /min(ute)?s?($|[A-Z_])/i.test(key) ? Math.abs(v) : /hours?($|[A-Z_])/i.test(key) ? Math.abs(v) * 60 : 0;
      if (total < 60) return false;
      const all = Math.round(total), days = Math.floor(all / 1440), hours = Math.floor(all / 60), minutes = all % 60;
      if (new RegExp(`(^|[^\\d:])0?${hours}:${String(minutes).padStart(2, "0")}(?!\\d)`).test(text)) return true;
      const shown = (...parts: number[]): boolean => parts.every((part) => part === 0 || numbers.has(part));
      return shown(hours, minutes) || days > 0 && (shown(days, hours % 24, minutes) || shown(days, hours % 24));
    };
    const has = (v: unknown, key = ""): boolean => {
      if (typeof v === "number") return hasNumber(v) || hasWait(key, v);
      if (typeof v === "string" && (MONEY[v.trim().toUpperCase()] ?? []).some((sign) => text.includes(sign))) return true;
      const all = fold(v).match(/[\p{L}\d]+/gu) ?? [];
      if (all.length === 0 || /^(none|n\/?a|null|unknown)$/.test(fold(v).trim())) return true;
      const rest = all.filter((q) => !/^(mon|tue|wed|thu|fri|sat|sun)(day|s|sday|nesday|rsday|urday)?$/.test(q));
      const need = (rest.length ? rest : all).filter((q) => q.length > 2 || /\d/.test(q));
      return need.length === 0 || need.filter((q) => text.includes(q)).length >= need.length * 0.75;
    };
    const shortened = (name: string): boolean => {
      const parts = fold(name).trim().split(/\s+/);
      for (let k = parts.length - 1; k >= 3; k--) if (flat.includes(parts.slice(0, k).join(" ").replace(/[,;:]$/, "") + "...")) return true;
      return false;
    };
    for (const fact of brief.must) {
      const v = set[fact.key];
      // A moment is written as a clock or a wait, never as its milliseconds.
      if (fact.drawn || v == null || v === "" || typeof v === "boolean" || typeof v === "number" && Math.abs(v) > 1e11) continue;
      if (Array.isArray(v)) {
        const list = (fact.max ? v.slice(0, fact.max) : v).map((q) => isObj(q) ? q["name"] ?? q["title"] ?? q["text"] ?? q["label"] : q).filter((q): q is string => typeof q === "string");
        const gone = list.filter((name) => !has(name) && !shortened(name));
        if (gone.length > 0) out.push(`${letter}: asked for but not on the widget: ${gone.join(", ")}`);
      } else if (typeof v !== "object" && !has(v, fact.key)) out.push(`${letter}: asked for but not on the widget: ${fact.key} ${v}`);
    }
    if (brief.names.length > 0 && !brief.names.some((name) => flat.includes(fold(name).trim()))) out.push(`${letter}: nothing names the subject; use one of: ${brief.names.join(", ")}`);
    for (const word of brief.style) if (words.some((s) => fold(s).trim() === fold(word).trim())) out.push(`${letter}: ${quote(word)} only describes the look; do not print it`);
  });
  return out;
}

/** The main number must not wander between samples. */
export function driftFaults(boxes: Placed[]): string[] {
  const largest = new Map<string, Placed>();
  for (const box of boxes) if (!box.k && box.z > (largest.get(box.n)?.z ?? 0)) largest.set(box.n, box);
  const main = [...largest.values()], spread = (k: "t" | "l"): number => Math.max(...main.map((b) => b[k])) - Math.min(...main.map((b) => b[k]));
  return main.length > 1 && (spread("t") > 20 || spread("l") > 30)
    ? ["The main number or word sits in a different place in different samples; use the same groups, columns and art place in every sample and change only the words and marks"] : [];
}

function undrawn(brief: PenBrief, code: string): string[] {
  if (brief.w < 200 || brief.series.length === 0) return [];
  return brief.series.some((key) => new RegExp(`\\b${key}\\b`).test(code)) ? []
    : [`The data holds a real history (${brief.series.join(", ")}) and nothing draws it; show its shape, as large as the asked facts allow`];
}

const HARD_FAULT = /outside the|overlap|run into|sits on top|hidden behind|nearly touches|do not fit|does not fit|too tight|^label .* is cut/;

/** All measured faults of one drawing, the ones the phone found and the ones its words show. */
export function measure(brief: PenBrief, code: string, drawn: PenDrawn): string[] {
  const ordinary = drawn.draws.slice(0, brief.sets.length), hard = drawn.draws.slice(brief.sets.length);
  const boxes = ordinary.flatMap((d, i) => d.boxes.map((b) => ({ ...b, n: LETTERS[i]! })));
  // Two areas of one button may touch: either way the same thing happens.
  let facts = ordinary.flatMap((d, i) => d.facts.filter((fact) => d.taps.length < 2 || new Set(d.taps).size > 1 || !/^the buttons .* overlap$/.test(fact)).map((fact) => `${LETTERS[i]}: ${fact}`));
  // One sample may do without a large word, and a drawing full of names has none.
  const small = facts.filter((fact) => /largest text is only/.test(fact));
  if (small.length < brief.sets.length || /\bsay\s*:|\blabel\(/.test(code)) facts = facts.filter((fact) => !small.includes(fact));
  facts.push(...plainFaults(boxes, brief), ...driftFaults(boxes), ...missingFacts(boxes, brief), ...undrawn(brief, code));
  const zone = boxes.find((b) => /\b(UTC|GMT)\b/.test(b.s));
  if (zone && !/\b(UTC|GMT)\b/i.test(brief.ask)) facts.push(`${zone.n}: ${quote(zone.s)} names a time zone nobody asked for; write times with clockText(ms), which is already right on this phone`);
  for (const key of brief.buttons) if (!drawn.draws.some((d) => d.taps.includes(key))) facts.push(`There is no tapArea for the button ${quote(key)}, so nothing can be tapped`);
  for (const key of new Set(drawn.draws.flatMap((d) => d.taps))) if (!brief.buttons.includes(key)) facts.push(`The tapArea key ${quote(key)} is not one of the buttons, so a tap changes nothing`);
  hard.forEach((d, i) => {
    if (d.error) facts.push(`Unusual data, ${LETTERS[3 + i]}: it crashes: ${d.error.slice(0, 200)}`);
    else facts.push(...d.facts.filter((fact) => HARD_FAULT.test(fact)).slice(0, 5).map((fact) => `Unusual data, ${LETTERS[3 + i]}: ${fact}`));
  });
  return facts;
}

/** What is wrong with a version, as one number. Lower is better. */
export function cost(facts: string[], critic: string): number {
  const weigh = (fact: string): number => /asked for but not|no tapArea/.test(fact) ? 5 : /it crashes|hidden behind|bare dash|hides names|cut|left out|run into|outside the|overlap|sits on top|do not fit/.test(fact) ? 3 : 1;
  return facts.reduce((sum, fact) => sum + weigh(fact), 0) + (critic.match(/^MAJOR/gm)?.length ?? 0) * 2 + (critic.match(/^MINOR/gm)?.length ?? 0) * 0.5;
}

// ---------- drawing ----------

type Version = { code: string; fit?: Obj; cost: number };

async function drawSize(options: PenOptions, brief: PenBrief, size: Size, old: string | undefined, startedMs: number): Promise<Version | undefined> {
  const { drawPen, signal } = options, thinker = options.thinker ?? options.provider, budget = options.budgetMs ?? Infinity;
  const picture = (p: PenPicture, alt: string): ContentPart => ({ type: "image", mediaType: p.mediaType, data: p.data, alt });
  const example = (e: typeof PEN_EXAMPLES[number]): string => `Request: "${e.ask}"\nSize: ${sizeWords(e.w, e.h)}${e.data ? `\nOne sample of d: ${JSON.stringify(e.data)}` : ""}\n\`\`\`js\n${e.js}\n\`\`\``;
  const lists = brief.sets.some((set) => Object.values(set).some((v) => Array.isArray(v) && v.some((q) => typeof q !== "number")));
  const buttons = brief.buttons.length ? `\nButtons, each with its key for tapArea: ${brief.buttons.join(", ")}` : "";
  const change = old && options.added ? `\n\nThe person already has this widget in another size. Draw the same widget for this size: keep its idea, look, colours and lettering, and lay it out anew for the space:\n\`\`\`js\n${old}\n\`\`\`` : old ? `\n\nThis widget exists already. The request changes it. Keep its idea, look, colours and everything the request does not touch:\n\`\`\`js\n${old}\n\`\`\`` : "";
  const first: Message = {
    role: "user",
    content: `Request: "${brief.ask}"\nSize: ${sizeWords(brief.w, brief.h)}\n${brief.note}${buttons}\nSamples of d:\n${samplesText(brief.sets)}\n\nPlan: ${brief.text}${change}\n\nTwo finished widgets of a like shape:\n${brief.examples.map(example).join("\n\n")}\n\nNow your own, for "${brief.ask}". First write one line for each of ${LETTERS.slice(0, brief.sets.length).split("").join(", ")} with the exact words the widget will show, and check them against the request. Then the "Tools:" line. Then the whole function in one js block.`,
  };
  const hardText = brief.hard.length ? `\n${samplesText(brief.hard, 3)}` : "";
  let messages: Message[] = [first], best: Version | undefined, rounds = 0, broken = 0;
  while (rounds < MAX_ROUNDS && broken < 3 && !signal?.aborted) {
    if ((rounds > 0 || broken > 0) && Date.now() - startedMs > budget) break;
    let answer: string;
    try { answer = await ask(rounds === 0 ? options.provider : thinker, PEN_GUIDE_MD, messages, signal); }
    catch (error) { if (best) break; throw error; }
    const code = codeIn(answer);
    if (!code) { broken++; continue; }
    const drawn = await drawPen!({ size, code, samples: brief.sets, hard: brief.hard, lists });
    // Nobody can look at it, so it cannot be trusted on a Home Screen.
    if (drawn === null) return best;
    const failure = drawn.error ?? drawn.draws.slice(0, brief.sets.length).find((d) => d.error)?.error;
    if (failure || drawn.draws.length < brief.sets.length) {
      broken++;
      messages = [first, { role: "assistant", content: answer }, { role: "user", content: `It failed: ${(failure ?? "nothing was drawn").slice(0, 500)}\nAnswer with the whole corrected function in one js block.` }];
      continue;
    }
    rounds++;
    const facts = measure(brief, code, drawn), [seen, seenHard] = drawn.pictures;
    let critic = "";
    if (seen) {
      const settled = brief.text.split("\n").filter((line) => !/^(Graph|Layouts?)\b/.test(line)).join("\n");
      critic = (await ask(thinker, PEN_CRITIC_MD, [{ role: "user", content: [
        { type: "text", text: `Request: "${brief.ask}"\n${brief.note}\nData:\n${samplesText(brief.sets)}\nAlready settled about this request, do not ask against it:\n${settled}\nThe widget is ${sizeWords(brief.w, brief.h)} units.${options.added ? "\nThis is another size of a widget the person already has: judge how it uses this size." : old ? "\nThis is a change of a widget the person already has: judge what they asked to change, and do not ask for another idea." : ""}${seenHard ? `\nThe second picture is the same widget with unusual data that its maker has not seen:${hardText}` : ""}` },
        picture(seen, "samples A, B and C"), ...(seenHard ? [picture(seenHard, "unusual data D and E")] : []),
      ] }], signal).catch(() => "")).trim();
    }
    const version: Version = { code, fit: drawn.fit, cost: cost(facts, critic) };
    if (!best || version.cost <= best.cost) best = version;
    if (facts.length === 0 && !/^MAJOR/m.test(critic)) break;
    messages = [first, { role: "assistant", content: `\`\`\`js\n${code}\n\`\`\`` }, { role: "user", content: [
      { type: "text", text: `Your widget with samples ${LETTERS.slice(0, brief.sets.length)}.${facts.length ? `\nMeasured faults, all must go:\n${facts.join("\n")}` : ""}${critic ? `\nA critic who had not seen your code said:\n${critic}` : ""}\nLook at the picture yourself. Fix every measured fault and every MAJOR point, and MINOR ones where they are right. Where the critic is wrong about the request or data, keep yours. Do not break what already works, and keep the same groups in the same places in all samples.${hardText ? ` D and E are unusual data, shown in the second picture when it could be drawn:${hardText}\nHandle such data by a rule in the code, and never make A, B or C weaker for it.` : ""}\nAnswer with the whole improved function in one js block.` },
      ...(seen ? [picture(seen, "samples A, B and C")] : []), ...(seenHard ? [picture(seenHard, "unusual data D and E")] : []),
    ] }];
  }
  return best;
}

/** The keys the ordinary design's buttons change. */
export function buttonKeys(design: unknown): string[] {
  const keys = new Set<string>();
  (function walk(value: unknown): void {
    if (Array.isArray(value)) value.forEach(walk);
    else if (isObj(value)) { if (value["type"] === "button" && typeof value["stateKey"] === "string") keys.add(value["stateKey"]); Object.values(value).forEach(walk); }
  })(isObj(design) ? design["layouts"] : undefined);
  return [...keys];
}

/** generateWithArt, then the drawing. Whatever goes wrong with the drawing, the ordinary widget is still there. */
export async function generateWithPen(options: PenOptions): Promise<GenerateResult> {
  const before = isObj(options.current) && isObj(options.current["pen"]) ? options.current["pen"] : undefined;
  const plain: PenOptions = { ...options, current: withoutPen(options.current) };
  if (!options.drawPen) return generateWithArt(plain);

  const startedMs = Date.now(), sizes = normalizeSizes(options.sizes), emit = options.onEvent ?? (() => {});
  // The drawing replaces what these two would polish. A widget with a photo keeps both.
  const photo = holdsPhoto(options.current) || /The user attached a (picture|file)|"ref"\s*:\s*"attached"/.test(`${options.prompt}\n${options.context ?? ""}`);
  // Another size of a widget that has no drawing stays like the sizes beside it.
  const edit = sizeEdit(options), simple = photo || (edit !== undefined && !before);
  const quiet = (event: GenerateEvent): void => { if (event.type !== "done") emit(event); };
  const full = (): Promise<GenerateResult> => generateWithArt({ ...plain, ...(simple ? {} : { art: false, visionRevise: false, judgeSelect: false }), onEvent: quiet });
  const joined = options.combined === true && options.mode === "create" && !simple;
  let result: GenerateResult;
  if (joined) {
    const wrap = combinedSetup(sizes), provider = wrap(options.provider);
    options = { ...options, provider, thinker: wrap(options.thinker ?? options.provider) };
    result = await generateWithArt({ ...plain, provider, art: false, visionRevise: false, judgeSelect: false, onEvent: (event) => { if (event.type !== "error") quiet(event); } });
    if (!result.ok && !options.signal?.aborted) result = await full();
  } else result = await full();
  if (!result.ok) return result;
  const finish = (design: unknown): GenerateResult => {
    emit({ type: "done", design, attempts: result.attempts, ok: true });
    return { ...result, design };
  };
  if (simple || holdsPhoto(result.design) || !isObj(result.design)) return finish(result.design);

  const design = result.design, label = "Drawing your widget";
  const kept = edit ? before as PenDesign | undefined : undefined;
  emit({ type: "step", id: "pen", label, state: "running" });
  try {
    const reading: Reading = { now: options.now ?? new Date(), timeZone: options.timeZone, web: options.liveValues?.(design) };
    const { inputs, samples, note } = kept ? { inputs: kept.inputs, samples: kept.samples, note: "" } : await readInputs(options, design, reading);
    const used = Object.values(inputs).join(" "), buttons = buttonKeys(design).filter((key) => new RegExp(`\\bstate\\.${key}\\b`).test(used));
    const old = isObj(before?.["code"]) ? before["code"] as { [size: string]: unknown } : {};
    const drawn = await Promise.all((edit ? edit.added : sizes).map(async (size) => {
      const [w, h] = CANVAS[size];
      const brief: PenBrief = { ask: options.prompt, note, w, h, sets: samples, hard: [], buttons, must: [], names: [], style: [], series: [], text: "", examples: [] };
      try {
        const model = kept ? kept.code.large ?? kept.code.medium ?? kept.code.small ?? kept.code.extraLarge : old[size];
        const version = await drawSize({ ...options, added: kept !== undefined }, settle(brief, await plan(options, brief)), size, typeof model === "string" ? model : undefined, startedMs);
        return version ? [size, version] as const : undefined;
      } catch { return undefined; }
    }));
    const good = drawn.filter((d) => d !== undefined);
    if (kept) {
      // The sizes the person already has stay exactly as they are.
      const pen: PenDesign = { ...kept, code: { ...kept.code, ...Object.fromEntries(good.map(([size, v]) => [size, v.code])) }, fit: { ...kept.fit, ...Object.fromEntries(good.filter(([, v]) => v.fit).map(([size, v]) => [size, v.fit!])) } };
      emit({ type: "step", id: "pen", label, state: good.length > 0 ? "done" : "failed" });
      return finish({ ...design, pen });
    }
    if (good.length === 0) throw new Error("nothing could be drawn");
    const pen: PenDesign = { inputs, samples, code: Object.fromEntries(good.map(([size, v]) => [size, v.code])) };
    const fits = good.filter(([, v]) => v.fit && Object.keys(v.fit).length > 0);
    if (fits.length > 0) pen.fit = Object.fromEntries(fits.map(([size, v]) => [size, v.fit!]));
    const finished = { ...design, pen }, faults = penFaults(finished, reading);
    if (faults.length > 0) throw new Error(faults[0]);
    emit({ type: "step", id: "pen", label, state: "done" });
    return finish(finished);
  } catch {
    emit({ type: "step", id: "pen", label, state: "failed" });
    // The backup from the short setup is very plain. Without a drawing the person gets a real layout.
    if (joined && !options.signal?.aborted) {
      const whole = await full();
      if (whole.ok) { result = whole; return finish(whole.design); }
    }
    return finish(kept ? { ...design, pen: kept } : design);
  }
}
