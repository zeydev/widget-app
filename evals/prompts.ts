// Prompt loading and edit-base resolution for the eval runner. Pure helpers,
// so the tests can use them without starting a model.

import { readFileSync } from "node:fs";
import { isAbsolute, join } from "node:path";
import type { Size } from "../ai/generate.ts";
import type { EvalPrompt, ItemResult } from "./types.ts";

const SIZES: Size[] = ["small", "medium", "large"];

function isObj(value: unknown): value is { [key: string]: unknown } {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function loadPrompts(path: string): EvalPrompt[] {
  const parsed: unknown = JSON.parse(readFileSync(path, "utf8"));
  if (!Array.isArray(parsed)) throw new Error(`${path} must hold a JSON array of prompts.`);
  const prompts: EvalPrompt[] = [];
  const ids = new Set<string>();
  for (const [index, raw] of parsed.entries()) {
    if (!isObj(raw)) throw new Error(`Prompt ${index} is not an object.`);
    const id = raw["id"];
    const prompt = raw["prompt"];
    const intent = raw["intent"];
    const mode = raw["mode"];
    const sizes = raw["sizes"];
    if (typeof id !== "string" || id.length === 0) throw new Error(`Prompt ${index} needs an id.`);
    if (ids.has(id)) throw new Error(`Prompt id "${id}" appears twice.`);
    ids.add(id);
    if (typeof prompt !== "string" || prompt.trim().length === 0) throw new Error(`Prompt "${id}" needs prompt text.`);
    if (typeof intent !== "string" || intent.trim().length === 0) throw new Error(`Prompt "${id}" needs an intent line.`);
    if (mode !== "create" && mode !== "edit") throw new Error(`Prompt "${id}" needs mode create or edit.`);
    if (!Array.isArray(sizes) || sizes.length === 0) throw new Error(`Prompt "${id}" needs at least one size.`);
    for (const size of sizes) {
      if (!SIZES.includes(size as Size)) throw new Error(`Prompt "${id}" has unknown size "${String(size)}".`);
    }
    const base = raw["base"];
    if (mode === "edit" && typeof base !== "string") throw new Error(`Edit prompt "${id}" needs a base.`);
    if (mode === "create" && base !== undefined) throw new Error(`Create prompt "${id}" must not set base.`);
    prompts.push({
      id,
      prompt,
      sizes: sizes as Size[],
      mode,
      ...(typeof base === "string" ? { base } : {}),
      intent,
    });
  }
  return prompts;
}

export function selectPrompts(prompts: EvalPrompt[], only?: string[], limit?: number): EvalPrompt[] {
  let selected = prompts;
  if (only !== undefined && only.length > 0) {
    const wanted = new Set(only);
    const known = new Set(prompts.map((prompt) => prompt.id));
    const unknown = only.filter((id) => !known.has(id));
    if (unknown.length > 0) throw new Error(`Unknown prompt ids: ${unknown.join(", ")}`);
    selected = prompts.filter((prompt) => wanted.has(prompt.id));
  }
  if (limit !== undefined) {
    if (!Number.isFinite(limit) || limit < 0) throw new Error("--limit must be zero or a positive number.");
    selected = selected.slice(0, Math.floor(limit));
  }
  return selected;
}

export function modelSlug(model: string): string {
  return model
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "");
}

export function pruneDesign(design: unknown, sizes: Size[]): unknown {
  if (!isObj(design)) throw new Error("The edit base design is not a JSON object.");
  const layouts = design["layouts"];
  if (!isObj(layouts)) throw new Error("The edit base design has no layouts object.");
  const kept: { [key: string]: unknown } = {};
  for (const size of SIZES) {
    if (sizes.includes(size) && layouts[size] !== undefined) kept[size] = layouts[size];
  }
  for (const size of sizes) {
    if (kept[size] === undefined) throw new Error(`The edit base has no ${size} layout.`);
  }
  return { ...design, layouts: kept };
}

// The base is either a repo relative JSON path such as lang/examples/week.json,
// or the id of an earlier eval item in the same run.
export function resolveBaseDesign(input: {
  base: string;
  sizes: Size[];
  root: string;
  items: ItemResult[];
}): unknown {
  const looksLikePath = input.base.endsWith(".json") || input.base.includes("/") || input.base.includes("\\");
  if (looksLikePath) {
    const path = isAbsolute(input.base) ? input.base : join(input.root, input.base);
    return pruneDesign(JSON.parse(readFileSync(path, "utf8")), input.sizes);
  }
  const item = input.items.find((candidate) => candidate.id === input.base);
  if (item === undefined) throw new Error(`The edit base "${input.base}" has not run yet.`);
  if (item.design === undefined) throw new Error(`The edit base "${input.base}" produced no design.`);
  return pruneDesign(item.design, input.sizes);
}
