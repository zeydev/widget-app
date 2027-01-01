// One call instead of three for a widget the phone will draw.
//
// The ordinary way asks for a whole finished layout, then for the fields the
// drawing reads, then for a plan. The drawing replaces the layout, so here one
// answer holds the data, the buttons, the fields and the plan, and the backup
// layout is put together in code. It passes the same checks as any design. When
// anything about it is refused, every prepared part is dropped and the ordinary
// calls run instead.

import { LANGUAGE_MD, PEN_EXAMPLES, PEN_INPUTS_MD, PEN_PLANNER_MD, SYSTEM_MD } from "./prompts.gen.ts";
import { extractJsonObject, type Provider, type Size } from "./generate.ts";

type Obj = { [key: string]: unknown };
const isObj = (value: unknown): value is Obj => value !== null && typeof value === "object" && !Array.isArray(value);

/** A piece of a prompt between two of its own headings. A renamed heading fails the tests, not a widget. */
function part(text: string, from: string, to: string): string {
  const start = text.indexOf(from), end = text.indexOf(to, start + from.length);
  if (start < 0 || end < 0) throw new Error(`Missing prompt section: ${from} / ${to}`);
  return text.slice(start, end).trim();
}

let cached: string | undefined;
export function setupPrompt(): string {
  return cached ??= `Prepare one Sill widget. A separate artist draws it. Return one JSON object with four keys:
1. setup: {name,data,bindings,lines,buttons}. Use real bindings for device facts and live sources. No invented readings. Use the next occurrence of an undated event. lines is 1-3 short plain text strings with {{ expression }} interpolation for a working backup. Include all requested facts in data or bindings even if the backup is brief. buttons is an array of {label,action,stateKey} entries only when requested. Each is a real state writer. Keep labels short. No layouts or palette.
${part(SYSTEM_MD, "What a tap means depends on the request:", "## The look")}
${part(SYSTEM_MD, "- Use the supplied facts as the source of truth.", "## Calm and finished")}
${part(LANGUAGE_MD, "## Countdown binding", "## Nodes")}
${part(LANGUAGE_MD, "#### button", "#### scene")}
${part(LANGUAGE_MD, "## Expressions", "## Hard limits")}
2. fields: ${part(PEN_INPUTS_MD, "inputs:", "Answer with JSON").replaceAll("layouts", "setup")} Use object {inputs,others,note}. Every stateKey must have an input. Supply calendar events as calendar.upcoming and dates in milliseconds.
A currency or unit is never a field of its own. Money is written with its everyday sign, such as € or $, never a code such as EUR: put the sign and the units in note.
3. current: a plausible first sample to reason from, not used for the actual data.
4. plan: use these planning rules for current and others.
${PEN_PLANNER_MD.replace("EXAMPLES", () => PEN_EXAMPLES.map((e) => `${e.id} (${e.w}x${e.h}): ${e.shape}`).join("\n"))}
The last JSON schema is the plan field only. Return {setup,fields,current,plan} as one compact JSON object.`;
}

/** The three answers the ordinary calls would have given. Undefined when a part is missing. */
function unpack(raw: string, sizes: Size[]): { design: string; fields: string; plan: string } | undefined {
  const found = extractJsonObject(raw);
  if (!isObj(found) || !isObj(found["setup"]) || !isObj(found["fields"]) || !isObj(found["fields"]["inputs"]) || !isObj(found["plan"])) return undefined;
  const { setup, fields, plan } = found as { setup: Obj; fields: Obj; plan: Obj };
  // Reminder widgets came out worse this way in every test, so they keep the ordinary calls.
  if (isObj(setup["bindings"]) && setup["bindings"]["reminders"]) return undefined;
  const lines = setup["lines"], buttons = setup["buttons"] ?? [];
  if (typeof plan["question"] !== "string" || !Array.isArray(plan["must"])) return undefined;
  if (!Array.isArray(lines) || lines.length === 0 || !lines.every((line) => typeof line === "string") || !Array.isArray(buttons) || !buttons.every(isObj)) return undefined;
  const children = [
    ...lines.slice(0, 3).map((value, i) => ({ type: "text", value, font: { size: i ? 14 : 18, weight: i ? "regular" : "bold" }, color: "ink", lineLimit: 1, minimumScaleFactor: 0.65 })),
    ...buttons.map((button) => ({ ...button, type: "button", background: "accent", cornerRadius: 8, frame: { height: 32 } })),
  ];
  const palette = { ink: "#FFFFFF", ground: "#142333", accent: "#31619D" };
  const root = { type: "vstack", alignment: "leading", spacing: 4, padding: 10, background: "ground", children };
  const design = { version: 1, palette, paletteDark: palette, name: setup["name"], data: setup["data"], bindings: setup["bindings"], layouts: Object.fromEntries(sizes.map((size) => [size, root])) };
  return { design: JSON.stringify(design), fields: JSON.stringify(fields), plan: JSON.stringify(plan) };
}

/**
 * Wraps the model for one new widget. Use the same instance for every role.
 * A prepared part is only given for exactly the call it was made for.
 */
export function combinedSetup(sizes: Size[]): (provider: Provider) => Provider {
  let phase: "start" | "fields" | "plan" | "done" = "start";
  let bundle: ReturnType<typeof unpack>;
  return (provider) => ({
    ...provider,
    async *stream(request) {
      const content = request.messages.at(-1)?.content;
      if (phase === "start" && typeof content === "string" && content.startsWith("Design a Sill widget for these sizes:")) {
        phase = "done";
        let raw = "";
        for await (const chunk of provider.stream({ ...request, system: setupPrompt(), messages: request.messages.slice(-1) })) {
          raw += chunk;
          // The caller sees that the model is at work, not the raw answer.
          yield "";
        }
        bundle = unpack(raw, sizes);
        if (bundle) {
          phase = "fields";
          yield bundle.design;
          return;
        }
      } else if (bundle && typeof content === "string" && request.messages.length === 1) {
        if (phase === "fields" && request.system.startsWith("You prepare the numbers")) {
          phase = sizes.length === 1 ? "plan" : "done";
          yield bundle.fields;
          return;
        }
        if (phase === "plan" && request.system.startsWith("You read a request")) {
          phase = "done";
          yield bundle.plan;
          return;
        }
      }
      phase = "done";
      yield* provider.stream(request);
    },
  });
}
