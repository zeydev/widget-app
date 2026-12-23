// When Sill is not sure what the user means, the data step ends with one
// question instead of a guess. The app shows it with tappable answers and
// sends the same request again with what the user said.

import { CONNECTORS } from "./connectors/catalog.ts";
import type { ToolSpec } from "./providers/muse.ts";

/** Questions per widget. After that the model works with what it has. */
export const MAX_QUESTIONS = 2;

export type Question = { question: string; options: string[] };
export type Answer = { question: string; answer: string };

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

export const ASK_RULES = `

When you are not sure, ask. Call ask_user instead of guessing when the request can mean different things and the answer changes which facts the widget shows:
- One particular thing they did not name: my team, my flight, my gym, the game, the exam, the trip.
- A name that fits several things, such as a city, a coin or a team that exists twice.
- Personal records that could be typed in or read from an app, such as "my workouts" or "my tasks", when more than one way would work.
- No topic at all, such as "make me a widget": ask what it should show, with four different everyday ideas.
- Nothing they asked for can be shown: no app may read it (WhatsApp, Screen Time, bank balance, another app's notifications), or every source you tried failed. An empty widget is no answer. Say so in the question and offer close things that do work, for example: "Apps can't read WhatsApp. What should I show instead?" Not for a part of a request, and not for an app Sill can connect: ${CONNECTORS.map((c) => c.name).join(", ")}.
- A vague topic with very different widgets behind it, such as "sports" or "something for work".
Do not ask when a lookup, a connected app or the phone settles it, or when there is an obvious default: weather, rain or air quality without a place (use the city of their time zone), a price in US dollars, the current season. "The next flight", "the latest" and "tonight" already say which one: the first that fits. "Everything" and "all" mean everything the phone or app has. If they name an app from that list that is not connected, such as Notion, mark it missing without asking: Sill then offers to connect it. Never ask for a detail no source could use: drive time with live traffic has none, so do not ask for an address. Never ask about size, colours, layout or units, for permission, or for passwords and other secrets. "Surprise me" and "something for my desk" ask you to choose, so choose.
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

/** Reads the answers an app sent. Anything malformed is dropped. */
export function parseAnswers(raw: unknown): Answer[] {
  if (!Array.isArray(raw)) return [];
  return raw.slice(-MAX_QUESTIONS).flatMap((item) => {
    const question = clean(item?.question, 200), answer = clean(item?.answer, 500);
    return question && answer ? [{ question, answer }] : [];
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
export const EDIT_RULE = "The request changes the widget the user is looking at, so first read it as being about something already on it: a part to keep, drop, swap, move or restyle. When it keeps only some parts, every other value, row, chart, icon and small print goes, with its mapping. When it removes or swaps a part, that part goes everywhere. A new topic starts only when nothing on the widget fits the words.";

/** The request as every later step reads it, with what the user added. */
export function withAnswers(prompt: string, answers: Answer[]): string {
  if (answers.length === 0) return prompt;
  return [prompt, "", ...answers.map((a) => `Sill asked: ${a.question}\nThe user answered: ${a.answer}`), "Use the answer. If it does not settle the question, pick the most common meaning and name it on the widget. If the answer is a new request, follow that instead."].join("\n");
}
