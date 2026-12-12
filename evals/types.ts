// Shared eval types. These are plain data so results.json, the report, and
// the tests all agree on one shape.

import type { Mode, Size } from "../ai/generate.ts";
import type { Issue } from "../lang/checker.ts";

export type EvalPrompt = {
  id: string;
  prompt: string;
  sizes: Size[];
  mode: Mode;
  base?: string;
  intent: string;
};

export type RenderSizeResult = {
  rendered: boolean;
  errorBoxes: boolean;
  missingLayout: boolean;
};

export type RenderScore = {
  renders: boolean;
  fits: boolean;
  sizes: { [size: string]: RenderSizeResult };
};

export type TokenUsage = {
  input: number;
  output: number;
  cacheRead: number;
};

export type ItemResult = {
  id: string;
  prompt: string;
  intent: string;
  sizes: Size[];
  mode: Mode;
  base?: string;
  startedAt: string;
  finishedAt: string;
  okFirstTry: boolean;
  okAfterRepair: boolean;
  finalOk: boolean;
  attempts: number;
  errors: Issue[];
  warnings: Issue[];
  rubric: RenderScore;
  follows: number | null;
  designed: number | null;
  timeToFirstDeltaMs: number | null;
  totalMs: number;
  tokens: TokenUsage | null;
  model?: string;
  variantRequested?: string | null;
  variantObserved?: string | null;
  providerIDObserved?: string | null;
  modelIDObserved?: string | null;
  error?: string;
  design?: unknown;
};

export type EvalRun = {
  model: string;
  date: string;
  createdAt: string;
  updatedAt: string;
  prompts: number;
  items: ItemResult[];
};
