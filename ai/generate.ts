// Provider agnostic widget generation.
//
// This module must run in Deno and Node. It imports only the language
// checker and the generated prompt bundle, never Node built-ins.

import { check, formatIssues } from "../lang/checker.ts";
import type { CheckResult, Issue } from "../lang/checker.ts";
import { EDIT_MD, EXAMPLES, LANGUAGE_MD, REPAIR_MD, REVISE_MD, SYSTEM_MD } from "./prompts.gen.ts";
import type { PromptExample } from "./prompts.gen.ts";
import { parsePartialJson } from "./partial-json.ts";

export type Size = "small" | "medium" | "large";
export type Mode = "create" | "edit";

export type TextPart = { type: "text"; text: string };
export type ImagePart = {
  type: "image";
  mediaType: "image/png" | "image/jpeg";
  /** Base64-encoded image bytes. */
  data: string;
  /** What the image shows, e.g. "small light render". */
  alt: string;
};
export type ContentPart = TextPart | ImagePart;

export type Message = { role: "user" | "assistant"; content: string | ContentPart[] };

/** One rendered appearance of a design, handed to a vision revision turn. */
export type ReviewImage = {
  size: Size;
  dark: boolean;
  mediaType: "image/png" | "image/jpeg";
  data: string;
};

export type StreamRequest = {
  system: string;
  messages: Message[];
  signal?: AbortSignal;
};

export type Provider = {
  name: string;
  stream(req: StreamRequest): AsyncIterable<string>;
};

export type BuiltRequest = {
  system: string;
  messages: Message[];
  sizes: Size[];
};

export type GenerateEvent =
  | { type: "delta"; text: string }
  | { type: "partial"; design: unknown }
  | { type: "checked"; result: CheckResult }
  | { type: "repair"; errors: Issue[] }
  | { type: "revise"; images: number }
  | { type: "done"; design: unknown; attempts: number; ok: boolean }
  | { type: "error"; message: string };

export type GenerateOptions = {
  provider: Provider;
  mode: Mode;
  prompt: string;
  sizes: Size[];
  current?: unknown;
  signal?: AbortSignal;
  now?: Date;
  onEvent?: (event: GenerateEvent) => void;
  /**
   * When true and renderForReview is supplied, a checker-passing design gets
   * one vision revision turn: the caller renders it, the model sees the
   * pictures, and fixes visible defects. A revision that fails the checker
   * falls back to the pre-revision design.
   */
  visionRevise?: boolean;
  renderForReview?: (
    design: unknown,
    sizes: Size[],
  ) => Promise<ReviewImage[]> | ReviewImage[];
};

export type GenerateResult = {
  design: unknown;
  attempts: number;
  ok: boolean;
  check?: CheckResult;
  error?: string;
};

const SIZE_ORDER: Size[] = ["small", "medium", "large"];

function isObject(value: unknown): value is { [key: string]: unknown } {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function normalizeSizes(sizes: Size[]): Size[] {
  const seen = new Set<Size>();
  for (const size of sizes) {
    if (!SIZE_ORDER.includes(size)) throw new Error(`Unknown size "${String(size)}".`);
    seen.add(size);
  }
  if (seen.size === 0) throw new Error("At least one size is required.");
  return SIZE_ORDER.filter((size) => seen.has(size));
}

function isoDay(now: Date): string {
  return now.toISOString().slice(0, 10);
}

function sizeList(sizes: Size[]): string {
  return sizes.join(", ");
}

function pruneLayouts(design: unknown, sizes: Size[]): { [key: string]: unknown } | undefined {
  if (!isObject(design)) return undefined;
  const layouts = design["layouts"];
  if (!isObject(layouts)) return undefined;
  const kept: { [key: string]: unknown } = {};
  let count = 0;
  for (const size of sizes) {
    if (layouts[size] !== undefined) {
      kept[size] = layouts[size];
      count++;
    }
  }
  if (count === 0) return undefined;
  return { ...design, layouts: kept };
}

function exampleMessages(sizes: Size[], now: Date): Message[] {
  const messages: Message[] = [];
  for (const example of EXAMPLES as PromptExample[]) {
    const pruned = pruneLayouts(example.design, sizes);
    if (pruned === undefined) continue;
    const kept = Object.keys(pruned["layouts"] as { [key: string]: unknown }) as Size[];
    messages.push({
      role: "user",
      content: `Create a ${sizeList(kept)} Sill widget. Today is ${isoDay(now)}.\n\n${example.prompt}`,
    });
    messages.push({ role: "assistant", content: JSON.stringify(pruned, null, 2) });
  }
  return messages;
}

export function buildRequest(input: {
  mode: Mode;
  prompt: string;
  sizes: Size[];
  current?: unknown;
  now?: Date;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const trimmed = input.prompt.trim();
  if (trimmed.length === 0) throw new Error("The prompt is empty.");

  if (input.mode === "edit") {
    if (input.current === undefined) throw new Error("An edit request needs the current design.");
    const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${EDIT_MD}`;
    const messages: Message[] = [
      {
        role: "user",
        content: [
          "Current design:",
          "```json",
          JSON.stringify(input.current, null, 2),
          "```",
          "",
          `Change request: ${trimmed}`,
          "",
          `Requested sizes: ${sizeList(sizes)}.`,
          `Today is ${isoDay(now)}.`,
        ].join("\n"),
      },
    ];
    return { system, messages, sizes };
  }

  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}`;
  const messages: Message[] = exampleMessages(sizes, now);
  messages.push({
    role: "user",
    content: [
      `Design a Sill widget for these sizes: ${sizeList(sizes)}.`,
      `Today is ${isoDay(now)}.`,
      "",
      `Request: ${trimmed}`,
    ].join("\n"),
  });
  return { system, messages, sizes };
}

export function buildRepairRequest(input: {
  sizes: Size[];
  current: unknown;
  errors: Issue[];
  now?: Date;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${REPAIR_MD}`;
  const errorText = input.errors
    .map((issue, index) => `${index + 1}. [${issue.code}] at ${issue.path}: ${issue.message}`)
    .join("\n");
  const messages: Message[] = [
    {
      role: "user",
      content: [
        "The previous design:",
        "```json",
        JSON.stringify(input.current, null, 2),
        "```",
        "",
        "Checker errors:",
        errorText,
        "",
        `Requested sizes: ${sizeList(sizes)}.`,
        `Today is ${isoDay(now)}.`,
        "Return the full corrected design as one JSON object.",
      ].join("\n"),
    },
  ];
  return { system, messages, sizes };
}

export function buildVisionRevisionRequest(input: {
  sizes: Size[];
  current: unknown;
  images: ReviewImage[];
  now?: Date;
}): BuiltRequest {
  const sizes = normalizeSizes(input.sizes);
  const now = input.now ?? new Date();
  const system = `${SYSTEM_MD}\n\n${LANGUAGE_MD}\n\n${REVISE_MD}`;
  const parts: ContentPart[] = [
    {
      type: "text",
      text: [
        "The current design passed the checker. It is rendered below in light and dark for every requested size.",
        "",
        "Current design:",
        "```json",
        JSON.stringify(input.current, null, 2),
        "```",
        "",
        `Requested sizes: ${sizeList(sizes)}.`,
        `Today is ${isoDay(now)}.`,
        "Revise the design for visible defects in the renders and return the full corrected design as one JSON object.",
      ].join("\n"),
    },
  ];
  for (const image of input.images) {
    parts.push({
      type: "image",
      mediaType: image.mediaType,
      data: image.data,
      alt: `${image.size} ${image.dark ? "dark" : "light"} render`,
    });
  }
  return { system, messages: [{ role: "user", content: parts }], sizes };
}

// Extracts the first complete JSON object from model text. Tolerates
// markdown fences and prose before or after the object.
export function extractJsonObject(text: string): unknown | undefined {
  const trimmed = text.trim();
  if (trimmed.startsWith("{")) {
    try {
      return JSON.parse(trimmed);
    } catch {
      // Fall through to brace matching.
    }
  }
  const start = text.indexOf("{");
  if (start < 0) return undefined;
  let depth = 0;
  let inString = false;
  let escaped = false;
  for (let i = start; i < text.length; i++) {
    const ch = text[i];
    if (inString) {
      if (escaped) escaped = false;
      else if (ch === "\\") escaped = true;
      else if (ch === '"') inString = false;
      continue;
    }
    if (ch === '"') inString = true;
    else if (ch === "{") depth++;
    else if (ch === "}") {
      depth--;
      if (depth === 0) {
        try {
          return JSON.parse(text.slice(start, i + 1));
        } catch {
          return undefined;
        }
      }
    }
  }
  return undefined;
}

export function sizeIssues(design: unknown, sizes: Size[]): Issue[] {
  const wanted = normalizeSizes(sizes);
  if (!isObject(design)) {
    return [{ path: "$", code: "sizes-missing", message: "Design is not a JSON object." }];
  }
  const layouts = design["layouts"];
  if (!isObject(layouts)) {
    return [{ path: "layouts", code: "sizes-missing", message: "A design needs a layouts object." }];
  }
  const issues: Issue[] = [];
  for (const size of wanted) {
    if (layouts[size] === undefined) {
      issues.push({
        path: `layouts.${size}`,
        code: "sizes-missing",
        message: `The request asked for ${size}, but the design has no ${size} layout.`,
      });
    }
  }
  for (const key of Object.keys(layouts)) {
    if (!wanted.includes(key as Size)) {
      issues.push({
        path: `layouts.${key}`,
        code: "sizes-extra",
        message: `The design has a ${key} layout, but only ${wanted.join(", ")} was requested.`,
      });
    }
  }
  return issues;
}

function withSizeIssues(result: CheckResult, sizes: Size[], design: unknown): CheckResult {
  const extra = sizeIssues(design, sizes);
  if (extra.length === 0) return result;
  const errors = [...result.errors, ...extra];
  return { ok: false, errors, warnings: result.warnings };
}

async function streamOnce(
  provider: Provider,
  request: BuiltRequest,
  onDelta: (text: string) => void,
  signal?: AbortSignal,
): Promise<string> {
  let text = "";
  for await (const chunk of provider.stream({
    system: request.system,
    messages: request.messages,
    signal,
  })) {
    if (typeof chunk !== "string" || chunk.length === 0) continue;
    text += chunk;
    onDelta(chunk);
  }
  return text;
}

export async function generateWidget(options: GenerateOptions): Promise<GenerateResult> {
  const emit = (event: GenerateEvent): void => {
    options.onEvent?.(event);
  };
  const sizes = normalizeSizes(options.sizes);
  const now = options.now ?? new Date();

  let request: BuiltRequest;
  try {
    request = buildRequest({
      mode: options.mode,
      prompt: options.prompt,
      sizes,
      current: options.current,
      now,
    });
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    emit({ type: "error", message });
    return { design: undefined, attempts: 0, ok: false, error: message };
  }

  let attempts = 0;
  let design: unknown;
  let checked: CheckResult | undefined;
  let lastText = "";
  let checkerRepairSpent = false;
  let fitRepairSpent = false;
  let visionSpent = false;
  let fallback: { design: unknown; check: CheckResult } | undefined;

  try {
    for (let attempt = 1; attempt <= 4; attempt++) {
      attempts = attempt;
      let emittedLength = 0;
      let streaming = "";
      lastText = await streamOnce(
        options.provider,
        request,
        (chunk) => {
          streaming += chunk;
          emit({ type: "delta", text: chunk });
          const partial = parsePartialJson(streaming);
          if (partial !== undefined) {
            const length = JSON.stringify(partial).length;
            if (length > emittedLength) {
              emittedLength = length;
              emit({ type: "partial", design: partial });
            }
          }
        },
        options.signal,
      );

      const parsed = extractJsonObject(lastText);
      if (parsed === undefined) {
        const message = "The model did not return a complete JSON object.";
        // Extra attempts are spent only while the latest reply produced no
        // complete JSON object. A truncated repair reply restarts fresh
        // below instead of ending the generation, even when an earlier
        // attempt parsed. The four-attempt loop bound still applies.
        if (attempt < 4 && lastText.trim().length > 0) {
          const repairErrors: Issue[] = [
            { path: "$", code: "output-not-json", message: "Return exactly one complete JSON object with no prose or fences." },
          ];
          emit({ type: "repair", errors: repairErrors });
          // A truncated reply carries no design to repair, and quoting it back
          // invites the model to repeat the same over-long output. Restart
          // from the original request with a compactness instruction instead.
          const fresh = buildRequest({
            mode: options.mode,
            prompt: options.prompt,
            sizes,
            current: options.current,
            now,
          });
          fresh.messages.push({
            role: "user",
            content:
              "Your previous reply was not one complete JSON object, most likely because it was truncated. Regenerate the complete design from scratch in a compact form: put repeated values in data arrays, render them with foreach, define each repeated node once, and drop optional decoration before dropping required content. Return exactly one complete JSON object.",
          });
          request = fresh;
          continue;
        }
        emit({ type: "error", message });
        return { design: undefined, attempts, ok: false, error: message };
      }

      design = parsed;
      checked = withSizeIssues(check(parsed, { now }), sizes, parsed);
      emit({ type: "checked", result: checked });

      // A vision revision that breaks the checker falls back to the
      // checker-passing design it was asked to improve.
      if (fallback !== undefined && !checked.ok) {
        emit({ type: "done", design: fallback.design, attempts, ok: true });
        return { design: fallback.design, attempts, ok: true, check: fallback.check };
      }

      if (checked.ok) {
        const fitIssues = checked.warnings.filter(
          (issue) => issue.code === "text-overflow" || issue.code.startsWith("contrast"),
        );
        // The fit repair may land on attempt two when attempt one was spent
        // repairing checker errors. One fit repair per generation.
        if (!fitRepairSpent && attempt < 4 && fitIssues.length > 0) {
          fitRepairSpent = true;
          emit({ type: "repair", errors: fitIssues });
          request = buildRepairRequest({ sizes, current: parsed, errors: fitIssues, now });
          continue;
        }
        if (options.visionRevise && options.renderForReview && !visionSpent && attempt < 4) {
          visionSpent = true;
          let images: ReviewImage[] = [];
          try {
            images = await options.renderForReview(parsed, sizes);
          } catch {
            images = [];
          }
          if (images.length > 0) {
            fallback = { design: parsed, check: checked };
            emit({ type: "revise", images: images.length });
            request = buildVisionRevisionRequest({ sizes, current: parsed, images, now });
            continue;
          }
        }
        emit({ type: "done", design: parsed, attempts, ok: true });
        return { design: parsed, attempts, ok: true, check: checked };
      }

      if (!checkerRepairSpent && attempt < 4) {
        checkerRepairSpent = true;
        emit({ type: "repair", errors: checked.errors });
        request = buildRepairRequest({ sizes, current: parsed, errors: checked.errors, now });
        continue;
      }
      break;
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    emit({ type: "error", message });
    return { design, attempts, ok: false, check: checked, error: message };
  }

  const message = checked ? `The design still fails the checker after one repair.\n${formatIssues(checked)}` : "Generation failed.";
  emit({ type: "error", message });
  return { design, attempts, ok: false, check: checked, error: message };
}
