// When Sill is not sure what the user means, the data step ends with one
// question instead of a guess. The app shows it with tappable answers and
// sends the same request again with what the user said.

import { CONNECTORS } from "./connectors/catalog.ts";
import type { ToolSpec } from "./providers/muse.ts";

/** Questions per widget. After that the model works with what it has. */
export const MAX_QUESTIONS = 2;

export type Question = { question: string; options: string[]; connectorId?: string };
export type Answer = { question: string; answer: string; sampleConnectorId?: string };

export const ASK_TOOL: ToolSpec = {
  name: "ask_user",
  description: "Ask the user: Ends this step with one short question when you are not sure what they mean. They tap an option or type an answer, and you continue with it.",
  parameters: {
    type: "object",
    properties: {
      question: { type: "string", description: "One plain question of at most 15 words, for example: Which team do you follow?" },
      options: { type: "array", items: { type: "string" }, description: "3 or 4 likely answers of 1 to 5 words each. Tapping beats typing, so always give them when popular choices exist, such as well-known stocks, teams, sports or habits, even if theirs may be another one. Only things that exist. Give an empty list only for a date, a number or a private name. Never add Other: they can always type." },
    },
    required: ["question", "options"],
  },
};

export const askRules = (noConnectors = false) => `

When you are not sure, ask. Call ask_user instead of guessing when the request can mean different things and the answer changes which facts the widget shows:
- One particular thing they did not name: my team, my flight, my gym, the game, the exam.
- A name that fits several things, such as a city, a coin or a team that exists twice.
- Personal records that could be typed in or read from an app, such as "my workouts" or "my tasks", when more than one way would work. ${noConnectors ? "Offer manual or phone-based options only." : 'Not when they name the app: "my Todoist tasks" means the open ones, the soonest first.'}
- No topic at all, such as "make me a widget": ask what it should show, with four different everyday ideas.
- Nothing they asked for can be shown: no app may read it (WhatsApp, Screen Time, bank balance, another app's notifications), or every source you tried failed. An empty widget is no answer. Say so in the question and offer close things that do work, for example: "Apps can't read WhatsApp. What should I show instead?" Not for a part of a request.${noConnectors ? "" : " This exception also applies to apps Sill can connect: " + CONNECTORS.map((c) => c.name).join(", ") + "."}
- A list or checklist of their own people or things without the names, such as "4 people I owe a text": ask for the names in one question, with no options. Not for a list anyone could write, such as what to pack, a tent, a first aid kit, cleaning or moving house: write the usual items yourself.
- A vague topic with very different widgets behind it, such as "sports" or "something for work".
Do not ask when a lookup, a connected app or the phone settles it, or when the widget works without the answer (a countdown, trip, flight or event with its date needs no place, airport or year: a date without a year is the next time it comes around), or when there is an obvious default: weather, rain or air quality without a place (use the city of their time zone), a price in US dollars, the current season. "The next flight", "the latest" and "tonight" already say which one: the first that fits. "Everything" and "all" mean everything the phone or app has. ${noConnectors ? "Private apps are unavailable. Never suggest signing in or connecting an app. Offer an alternative using phone data or a manual list." : "If they name an app from that list that is not connected, such as Notion, mark it missing without asking: Sill then offers to connect it."} Never ask for a detail no source could use: drive time with live traffic has none, so do not ask for an address. Never ask about size, colours, layout or units, for permission, or for passwords and other secrets. "Surprise me" and "something for my desk" ask you to choose, so choose.
When there is a widget already and the words describe a subject, a mood or a picture for it, such as "about the sea" for a poem, change that widget and do not ask.
Ask before you look things up. This replaces marking a fact missing only because the user did not say which one they mean.`;

const clean = (value: unknown, max: number): string => typeof value === "string" ? value.replace(/\s+/g, " ").replace(/\s*[\u2013\u2014]\s+/g, ", ").trim().slice(0, max) : "";

/** Reads the call's arguments. Undefined when there is no usable question. */
export function parseQuestion(args: Record<string, unknown> | undefined): Question | undefined {
  const question = clean(args?.["question"], 200);
  if (question.length === 0) return undefined;
  const raw = Array.isArray(args?.["options"]) ? args["options"] : [];
  const options = [...new Set(raw.map((option) => clean(option, 60)))].filter((o) => o.length > 0 && !/^(other|something else)\b/i.test(o)).slice(0, 4);
  // One option is not a choice.
  return { question, options: options.length > 1 ? options : [] };
}

/** A question the widget works without: where or which year, for a trip that has its date, or which few to keep of a list it already shows. */
export function needlessQuestion(question: string, prompt: string, editing: boolean): boolean {
  const few = "(?:\\d+|one|two|three|four|five|six)";
  if (editing && /^(which|what)\b/i.test(question) && new RegExp(`\\b(?:only|just|first|top)\\s+${few}\\b`, "i").test(prompt)) return true;
  const dated = /\b(jan|feb|mar|apr|may|june?|july?|aug|sept?|oct|nov|dec)[a-z]*\.?\s+\d{1,2}\b|\b\d{1,2}(st|nd|rd|th)?\s+(of\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)|\b\d{4}-\d\d-\d\d\b/i.test(prompt);
  if (!dated) return false;
  const place = /^(where\b|(which|what)\b.*\b(place|city|town|location|destination|campsite|venue|airport|terminal|station))/i.test(question);
  // A date without a year is the next one, unless the event is about the past.
  if (/^(which|what)\b.*\b(year|date)\b/i.test(question) && !/\b(since|born|ago|anniversary|birthday|started|married)\b/i.test(prompt)) return true;
  // Counting down to a date works the same wherever it is.
  if (place && /\b(count(ing)?[ -]?down|days? (until|till|to|left)|how long (until|till))\b/i.test(prompt) && !/\b(weather|rain|forecast|status|delay|gate|time (in|there)|map)\b/i.test(prompt)) return true;
  return place
    && !/\b(weather|rain|forecast|temperature|sun\w*|tide|traffic|flights?|trains?|time (in|there)|map)\b/i.test(prompt);
}

/** Reads the answers an app sent. Anything malformed is dropped. */
export function parseAnswers(raw: unknown, noConnectors = false): Answer[] {
  if (!Array.isArray(raw)) return [];
  return raw.slice(-MAX_QUESTIONS).flatMap((item) => {
    const question = clean(item?.question, 200), answer = clean(item?.answer, 500);
    const sampleConnectorId = !noConnectors && clean(item?.sampleConnectorId, 64);
    return question && answer ? [{ question, answer, ...(sampleConnectorId ? { sampleConnectorId } : {}) }] : [];
  });
}

/** What the user asked for earlier in this chat, oldest first, as an app sends it. */
export function parseEarlier(raw: unknown): string[] {
  if (!Array.isArray(raw)) return [];
  return raw.map((item) => clean(item, 800)).filter((text) => text.length > 0).slice(-10);
}

/** Lets "both", "the first one" and "like before" mean something in an edit. */
export function earlierText(earlier: string[] | undefined): string {
  if (!earlier?.length) return "";
  return ["Earlier in this chat the user asked, oldest first:", ...earlier.map((text, i) => `${i + 1}. ${text}`), "These are done and are only here to explain words in the new request, such as \"both\", \"the first one\", \"like before\" or \"put it back\". An address after \"this read\" is where that version got its values: to go back to a source, fetch that address again. The new request always wins: what it drops or replaces must go, also when this list asked for it."].join("\n");
}

/** Goes with every edit. A short request is about the widget on screen, whatever its wording or language. */
export const EDIT_RULE = "The request changes the widget the user is looking at, so first read it as being about something already on it: a part to keep, drop, swap, move or restyle. When it keeps only some parts, every other value, row, chart, icon and small print goes, with its mapping. When it removes or swaps a part, that part goes everywhere. \"A instead of B\" swaps B alone: when B is one item in a list, only that item changes, and the title, place, picture and other items stay word for word. Words that name colours, a style, a mood or a font, such as \"the team's colours\" or \"like an old terminal\", say how this widget should look: restyle it and keep its content, and never list or name the colours on it. Asked-for colours are plain to see at once: the main one fills the background or another large part, the second one marks what matters. A new topic starts only when nothing on the widget fits the words.";

/** A sample preview is an explicit choice, never a fallback for failed authorization. */
export function wantsSample(answers: Answer[]): boolean {
  const last = answers.at(-1);
  return last?.answer === "Use sample data" && CONNECTORS.some(app => app.id === last.sampleConnectorId && last.question === `Connect ${app.name}?`);
}

/** The request as every later step reads it, with what the user added. */
export function withAnswers(prompt: string, answers: Answer[]): string {
  if (answers.length === 0) return prompt;
  if (wantsSample(answers)) {
    return [prompt, ...answers.map(a => a.answer), "This is a static sample preview. Use realistic fictional examples for the requested app. Show the literal words Sample data in a visible text node on every layout. Use static values only. Do not include bindings or claim the examples are live."].join("\n");
  }
  return [prompt, "", ...answers.map((a) => `Sill asked: ${a.question}\nThe user answered: ${a.answer}`), "Use the answer. If it does not settle the question, pick the most common meaning and name it on the widget. If the answer is a new request, follow that instead."].join("\n");
}

/** Goes with every widget that has a picture: nobody knows what is behind text placed on one. */
export const ON_PICTURE = `Text on top of a picture goes into one strip along its bottom edge and nowhere else: {"type": "zstack", "alignment": "bottom", "children": [the image node, {"type": "hstack", "background": "#000000B8", "padding": 12, "frame": {"maxWidth": "infinity"}, "children": [the text]}]}. The strip may be a vstack too. Everything in it is white, in light and dark mode. It takes at most half the height, so choose smaller text, and the picture still fills the widget to its edges. Text beside a picture needs no strip.`;

const PICTURE = "The user attached a picture";

/** What the phone tells about an attached picture. The picture itself never leaves the phone. */
export function withPicture(prompt: string, raw: unknown): string {
  if (typeof raw !== "object" || raw === null) return prompt;
  const { colors, shape } = raw as { colors?: unknown; shape?: unknown };
  const main = (Array.isArray(colors) ? colors : []).filter((c): c is string => typeof c === "string" && /^#[0-9a-f]{6}$/i.test(c)).slice(0, 6);
  const unread = "If the request needs what is written or shown in it, such as a timetable, a menu or a receipt, say that Sill can't read it and ask them to type it. Never guess what it shows.";
  if (main.length === 0) return `${prompt}\n\nThe user attached a file that Sill can't open. ${unread}`;
  return `${prompt}\n\n${PICTURE}${shape === "wide" || shape === "tall" || shape === "square" ? ` (${shape})` : ""}. Its main colours, most common first: ${main.join(", ")}. You can't see it. ${unread}
Read the request for what the picture is for:
- Its colours, style or mood: build the palette from the colours above and leave the picture out.
- Anything else, also when the request does not say: show it. Every size gets one image node with "ref": "attached", contentMode fill, filling the widget behind the content unless they ask for another place or size. It replaces an earlier picture. It needs no binding, so do not use bindings.photos for it. Review pictures show it as an empty area, which is right.
When they ask for nothing but the picture, the whole layout is that image node with "frame": {"maxWidth": "infinity", "maxHeight": "infinity"}: no caption, label, date, shape or other extra.
${ON_PICTURE}`;
}

export const hasAttachment = (prompt: string): boolean => prompt.includes(`\n\n${PICTURE}`);

/** What the app that asked can do. Older builds say nothing. */
export function parseSupports(raw: unknown, preview = false) {
  const has = (name: string): boolean => Array.isArray(raw) && raw.includes(name);
  const connectors: { noConnectors?: boolean; connectorCards?: boolean } = {};
  if (preview || has("noConnectors")) connectors.noConnectors = true;
  else if (has("connectorCards")) connectors.connectorCards = true;
  return { ...connectors, fonts: has("fonts"), pictures: has("pictures"), art: has("art"), fineCharts: has("fineCharts"), pen: has("pen"), extraLarge: has("extraLarge") };
}

/** Keeps an attached picture in the design: asks once when it is missing, and always when a later draft loses it. */
export function pictureGuard(prompt: string, found = false): (design: unknown) => { code: string; path: string; message: string }[] {
  const at = prompt.indexOf(`\n\n${PICTURE}`);
  let placed = false, asked = found ? false : at < 0 || /colou?r|palette|style|mood|vibe/i.test(prompt.slice(0, at));
  return (design) => {
    if (at < 0 && !found) return [];
    if (JSON.stringify(design)?.includes('"ref":"attached"')) { placed = true; return []; }
    if (!placed && asked) return [];
    asked = true;
    return [{ code: "picture-missing", path: "layouts", message: found ? 'The picture that was found is not on the widget. Add the image node with "ref": "attached" as described.' : 'The attached picture is not on the widget. Add the image node with "ref": "attached" as the request describes. Only when the user wants no more than its colours or style may it stay out.' }];
  };
}
