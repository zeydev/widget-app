// Provider selector for the local bridge and studio.
//
// One model string routes to one backend:
//   proxy:<model>#<eff>    CLIProxyAPI pool (default; Ember 1.1)
//   muse:<model>#<eff>     Responses API (Meta Model API in production;
//                          SILL_MUSE_URL points it at the proxy for tests)
//   opencode:<model>       existing opencode-cli provider
//   claude:<model>#<eff>   Claude Code CLI (-p, no tools)
//   codex:<model>#<eff>    Codex CLI (codex exec, ephemeral, read-only)
//   fake                   deterministic test provider (studio tests)
//
// Effort: every model in defaultModelGroups() carries optionDescriptors
// (modelled on T3 Code's per-model option system) listing every reasoning
// level its backend accepts, with one marked default. The phone picker and
// the studio page render from those descriptors and compose the selector as
// `kind:model#effort` when effort is not the model default. Selecting
// "model default" sends the bare selector and the backend picks.
//
// Plain model ids without a prefix keep working as OpenCode selectors for
// backwards compatibility with existing studio/eval configs.

import { createClaudeProvider } from "./claude-cli.ts";
import { createCodexProvider } from "./codex-cli.ts";
import { createOpencodeCliProvider } from "./opencode-cli.ts";
import { createMuseProvider, MUSE_BASE_URL } from "./muse.ts";
import { createProxyProvider, fetchProxyModels } from "./proxy.ts";
import type { Provider } from "../generate.ts";

export type CliKind = "proxy" | "muse" | "opencode" | "claude" | "codex" | "fake";

export type ParsedSelector =
  | { kind: "proxy"; model: string }
  | { kind: "muse"; model: string }
  | { kind: "opencode"; model: string }
  | { kind: "claude"; model: string }
  | { kind: "codex"; model: string }
  | { kind: "fake"; model: string };

const PREFIXES: CliKind[] = ["proxy", "muse", "opencode", "claude", "codex", "fake"];

export function parseSelector(selector: string): ParsedSelector {
  const trimmed = selector.trim();
  for (const kind of PREFIXES) {
    const prefix = `${kind}:`;
    if (trimmed.startsWith(prefix)) {
      const model = trimmed.slice(prefix.length);
      if (model.length === 0) {
        throw new Error(`Selector "${selector}" needs a model after "${prefix}".`);
      }
      return { kind, model } as ParsedSelector;
    }
  }
  return { kind: "opencode", model: trimmed };
}

export function selectorLabel(selector: string): string {
  const parsed = parseSelector(selector);
  return `${parsed.kind}:${parsed.model}`;
}

export type EffortOption = { id: string; label: string; isDefault?: boolean };

export type OptionDescriptor = {
  id: "reasoningEffort";
  label: string;
  type: "select";
  options: EffortOption[];
  currentValue?: string;
  role: "reasoning";
};

export type ModelGroup = {
  kind: CliKind;
  label: string;
  models: string[];
  optionDescriptors?: { [model: string]: OptionDescriptor[] };
};

type LevelSpec = { levels: string[]; default: string };

function effortDescriptor(spec: LevelSpec, id: string = "reasoningEffort"): OptionDescriptor {
  return {
    id: "reasoningEffort",
    label: "Reasoning",
    type: "select",
    options: spec.levels.map((level) => ({
      id: level,
      label: level,
      ...(level === spec.default ? { isDefault: true } : {}),
    })),
    currentValue: spec.default,
    role: "reasoning",
  };
}

const GENERIC_LEVELS = ["low", "medium", "high", "xhigh", "max"];

function genericDescriptor(defaultLevel: string): OptionDescriptor {
  return effortDescriptor({ levels: GENERIC_LEVELS, default: defaultLevel });
}

// Muse Spark 1.1 variants (none..max via opencode-go). The proxy pool
// forwards the same level names to the upstream /v1 endpoint.
const EMBER_LEVELS: LevelSpec = {
  levels: ["none", "minimal", "low", "medium", "high", "xhigh", "max"],
  // What the API does when no effort is sent. Also the best one here: on
  // 2026-12-23 max beat xhigh and high in blind picks and was no slower.
  default: "max",
};

// Claude effort map per T3 Code's manifest (opus 4-7 caps xhigh at max;
// haiku has no effort). Aliases sonnet/opus/haiku resolve backend-side and
// take the full generic set at high.
const CLAUDE_EFFORTS: { [alias: string]: LevelSpec } = {
  "claude-opus-4-7": { levels: ["low", "medium", "high", "xhigh", "max"], default: "high" },
  "claude-fable-5-2": { levels: ["low", "medium", "high", "xhigh", "max"], default: "low" },
  sonnet: { levels: GENERIC_LEVELS, default: "high" },
  opus: { levels: GENERIC_LEVELS, default: "high" },
  haiku: { levels: GENERIC_LEVELS, default: "high" },
};

function claudeDescriptor(model: string): OptionDescriptor[] {
  const spec = CLAUDE_EFFORTS[model];
  return [spec !== undefined ? effortDescriptor(spec) : genericDescriptor("high")];
}

// Codex levels from `codex debug models` (codex-cli 0.177.4): newer GPT
// models take low..ultra; gpt-6.3-astra adds persistent; luna caps at max.
const CODEX_EFFORTS: { [model: string]: LevelSpec } = {
  "gpt-6.3-astra": { levels: ["low", "medium", "high", "xhigh", "max", "ultra", "persistent"], default: "low" },
  "gpt-6.2-astra": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "low" },
  "gpt-6.2-sol": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "low" },
  "gpt-6.1-terra": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "low" },
  "gpt-6.1-sol": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "low" },
  "gpt-6-astra": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "low" },
  "gpt-6-sol": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "medium" },
  "gpt-6-luna": { levels: GENERIC_LEVELS, default: "medium" },
  "gpt-5.6-sol": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "low" },
  "gpt-5.6-terra": { levels: ["low", "medium", "high", "xhigh", "max", "ultra"], default: "medium" },
  "gpt-5.6-luna": { levels: GENERIC_LEVELS, default: "medium" },
};

function codexDescriptor(model: string): OptionDescriptor[] {
  const spec = CODEX_EFFORTS[model];
  return [spec !== undefined ? effortDescriptor(spec) : genericDescriptor("medium")];
}

function proxyDescriptor(selector: string): OptionDescriptor[] {
  const model = selector.replace(/^go\//, "");
  if (model.startsWith("muse-")) return [effortDescriptor(EMBER_LEVELS)];
  if (model.startsWith("claude-")) return claudeDescriptor(model);
  if (model.startsWith("gpt-")) return codexDescriptor(model);
  return [genericDescriptor("high")];
}

// OpenCode variants for the grouped models. The selector keeps `provider/id`
// and appends `#variant`; the descriptor id mirrors the variant option.
const OPENCODE_VARIANTS: { [model: string]: LevelSpec } = {
  "opencode-go/muse-ember-1.1": EMBER_LEVELS,
  "opencode-go/deepseek-v4.1-flash": { levels: GENERIC_LEVELS, default: "high" },
  "opencode-go/claude-haiku-5-5": { levels: GENERIC_LEVELS, default: "high" },
};

function opencodeDescriptor(selector: string): OptionDescriptor[] {
  const parsed = parseSelector(`opencode:${selector}`);
  const bare = parsed.kind === "opencode" ? parsed.model.split("#")[0] : selector;
  const spec = OPENCODE_VARIANTS[bare];
  return [spec !== undefined ? effortDescriptor(spec) : genericDescriptor("high")];
}

export function optionDescriptorsFor(selector: string): OptionDescriptor[] {
  const parsed = parseSelector(selector);
  switch (parsed.kind) {
    case "proxy":
      return proxyDescriptor(parsed.model.split("#")[0]);
    case "muse":
      return [effortDescriptor(EMBER_LEVELS)];
    case "opencode":
      return opencodeDescriptor(parsed.model);
    case "claude":
      return claudeDescriptor(parsed.model.split("#")[0]);
    case "codex":
      return codexDescriptor(parsed.model.split("#")[0]);
    case "fake":
      return [];
  }
}

export function defaultModelGroups(): ModelGroup[] {
  const proxyModels = [
    "muse-ember-1.1",
    "claude-opus-4-7",
    "claude-fable-5-2",
    "gpt-6.3-astra",
    "gpt-5.6-luna",
    "deepseek-v4.1-flash",
    "glm-5.3",
    "kimi-k3",
  ];
  const opencodeModels = [
    "opencode-go/muse-ember-1.1#max",
    "opencode-go/deepseek-v4.1-flash#max",
    "vercel/deepseek/deepseek-v4.1-flash-1214#max",
    "opencode-go/claude-haiku-5-5",
  ];
  const claudeModels = ["sonnet", "opus", "haiku", "sonnet#high", "opus#high"];
  const codexModels = ["gpt-6.3-astra", "gpt-5.6-sol", "gpt-5.6-luna", "gpt-5.6-sol#high"];
  const build = (models: string[], fn: (model: string) => OptionDescriptor[]) =>
    Object.fromEntries(models.map((model) => [model, fn(model)]));
  return [
    {
      kind: "proxy",
      label: "CLI Proxy (your subscriptions)",
      models: proxyModels,
      optionDescriptors: build(proxyModels, proxyDescriptor),
    },
    {
      kind: "opencode",
      label: "OpenCode CLI",
      models: opencodeModels,
      optionDescriptors: build(opencodeModels, opencodeDescriptor),
    },
    {
      kind: "claude",
      label: "Claude Code CLI",
      models: claudeModels,
      optionDescriptors: build(claudeModels, (model) => claudeDescriptor(model.split("#")[0])),
    },
    {
      kind: "codex",
      label: "Codex CLI",
      models: codexModels,
      optionDescriptors: build(codexModels, (model) => codexDescriptor(model.split("#")[0])),
    },
  ];
}

/**
 * The default groups with the proxy group replaced by what the proxy serves
 * now: the usual picks first, then everything else by name. Falls back to
 * the built-in list when the proxy is down.
 */
export async function liveModelGroups(fetchModels = fetchProxyModels): Promise<ModelGroup[]> {
  const groups = defaultModelGroups();
  const live = await fetchModels();
  if (live === undefined) return groups;
  return groups.map((group) => {
    if (group.kind !== "proxy") return group;
    const usual = group.models.filter((model) => live.includes(model));
    const models = [...usual, ...live.filter((model) => !usual.includes(model))];
    return {
      ...group,
      models,
      optionDescriptors: Object.fromEntries(models.map((model) => [model, proxyDescriptor(model)])),
    };
  });
}

export function createProviderForSelector(selector: string): Provider {
  const parsed = parseSelector(selector);
  switch (parsed.kind) {
    case "proxy":
      return createProxyProvider({ model: parsed.model });
    case "muse": {
      const [model, effort] = parsed.model.split("#");
      return createMuseProvider({
        baseURL: process.env["SILL_MUSE_URL"] ?? MUSE_BASE_URL,
        apiKey: process.env["SILL_MUSE_KEY"],
        model,
        effort,
      });
    }
    case "opencode":
      return createOpencodeCliProvider({ model: parsed.model });
    case "claude":
      return createClaudeProvider({ model: parsed.model });
    case "codex":
      return createCodexProvider({ model: parsed.model });
    case "fake":
      return {
        name: "fake",
        async *stream() {
          yield "{}";
        },
      };
  }
}

export function bridgeDefaultModel(): string {
  return process.env["SILL_BRIDGE_MODEL"] ?? "proxy:muse-ember-1.1";
}
