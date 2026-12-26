// Codex CLI provider. Node only.
//
// Runs `codex exec` as an isolated one-shot text generator on the user's
// Codex subscription: ephemeral session, read-only sandbox, JSON events
// parsed for agent text deltas. If the direct Codex account is limited, use
// the proxy provider instead (the pool routes around it).

import { createCliWorkspace, cliWorkspaceRoot, killTree, removeWorkspace, serializeForCli, sleep, spawnCli } from "./cli-exec.ts";
import type { Provider, StreamRequest } from "../generate.ts";

export const DEFAULT_CODEX_MODEL = "gpt-5.6-sol";

export type CodexOptions = {
  model?: string;
  bin?: string;
  effort?: string;
  timeoutMs?: number;
};

export type CodexProvider = Provider & {
  model: string;
};

export function parseCodexSelector(selector: string): { model: string; effort?: string } {
  const hash = selector.lastIndexOf("#");
  if (hash === -1) return { model: selector };
  const model = selector.slice(0, hash);
  const effort = selector.slice(hash + 1);
  if (model.length === 0 || effort.length === 0) {
    throw new Error(`Codex selector must look like model or model#effort. Got "${selector}".`);
  }
  return { model, effort };
}

export function createCodexProvider(options: CodexOptions = {}): CodexProvider {
  const selector = options.model ?? process.env["SILL_CODEX_MODEL"] ?? DEFAULT_CODEX_MODEL;
  const { model, effort } = parseCodexSelector(selector);
  const requestedEffort = options.effort ?? effort;
  const bin = options.bin ?? process.env["SILL_CODEX_BIN"] ?? "codex";
  const timeoutMs = options.timeoutMs ?? 600_000;

  return {
    name: "codex-cli",
    supportsImages: false,
    model: selector,
    async *stream(request: StreamRequest): AsyncGenerator<string> {
      const workspace = await createCliWorkspace(cliWorkspaceRoot(), "codex");
      const args = [
        "exec",
        "--json",
        "--ephemeral",
        "--sandbox",
        "read-only",
        "--skip-git-repo-check",
        "--model",
        model,
      ];
      if (requestedEffort !== undefined && requestedEffort.length > 0) {
        args.push("-c", `model_reasoning_effort="${requestedEffort.replace(/"/g, "")}"`);
      }
      const prompt = `${request.system}\n\n${serializeForCli(request.messages)}`;
      const child = spawnCli(bin, args, { cwd: workspace });

      let timedOut = false;
      let aborted = false;
      const timer = setTimeout(() => {
        timedOut = true;
        killTree(child);
      }, timeoutMs);
      const onAbort = (): void => {
        aborted = true;
        killTree(child);
      };
      request.signal?.addEventListener("abort", onAbort);
      if (request.signal?.aborted) onAbort();

      let stderr = "";
      child.stderr?.setEncoding("utf8");
      child.stderr?.on("data", (chunk: string) => {
        stderr = (stderr + chunk).slice(-4000);
      });
      child.stdin?.on("error", () => undefined);
      child.stdin?.end(prompt, "utf8");

      let sawText = false;
      let failure: string | undefined;
      let buffer = "";
      const decoder = new TextDecoder();

      try {
        for await (const chunk of child.stdout as AsyncIterable<Uint8Array>) {
          buffer += decoder.decode(chunk, { stream: true });
          let split = buffer.indexOf("\n");
          while (split >= 0) {
            const line = buffer.slice(0, split);
            buffer = buffer.slice(split + 1);
            split = buffer.indexOf("\n");
            if (line.trim().length === 0) continue;
            let event: { [key: string]: unknown };
            try {
              event = JSON.parse(line) as { [key: string]: unknown };
            } catch {
              continue;
            }
            const delta = extractDelta(event);
            if (delta !== null && delta.length > 0) {
              sawText = true;
              yield delta;
            }
            const errorText = extractError(event);
            if (errorText !== undefined && failure === undefined) failure = errorText;
          }
        }
      } catch (error) {
        if (timedOut) throw new Error(`Codex CLI did not finish within ${Math.round(timeoutMs / 1000)} seconds.`);
        if (aborted || request.signal?.aborted) throw new Error("Generation was cancelled.");
        throw error;
      } finally {
        clearTimeout(timer);
        request.signal?.removeEventListener("abort", onAbort);
        if (child.exitCode === null) killTree(child);
        await sleep(150);
        await removeWorkspace(workspace);
      }

      if (failure !== undefined) throw new Error(`Codex CLI error: ${failure}`);
      if (!sawText) {
        throw new Error(`Codex CLI finished without text. ${stderr.trim().slice(0, 300)}`);
      }
    },
  };
}

function extractDelta(event: { [key: string]: unknown }): string | null {
  if (event["type"] === "item.completed") {
    const item = event["item"] as { [key: string]: unknown } | undefined;
    if (item?.["type"] === "agent_message" && typeof item["text"] === "string") {
      return item["text"] as string;
    }
  }
  if (event["type"] === "item.updated") {
    const item = event["item"] as { [key: string]: unknown } | undefined;
    if (item?.["type"] === "agent_message" && typeof item["text"] === "string") {
      return null;
    }
  }
  return null;
}

function extractError(event: { [key: string]: unknown }): string | undefined {
  if (event["type"] === "error") {
    const message = event["message"];
    return typeof message === "string" ? message : "the request failed";
  }
  if (event["type"] === "turn.failed") {
    const error = event["error"] as { message?: unknown } | undefined;
    return typeof error?.message === "string" ? (error.message as string) : "the turn failed";
  }
  return undefined;
}
