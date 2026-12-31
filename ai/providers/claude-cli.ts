// Claude Code CLI provider. Node only.
//
// Runs `claude -p` as an isolated one-shot text generator on the user's
// Claude subscription: no tools, no session persistence, system prompt
// replaced wholesale, streamed JSON output parsed for text deltas.
// The subscription stays on this machine; the phone never sees it.

import { writeFile } from "node:fs/promises";
import { join } from "node:path";
import { createCliWorkspace, killTree, removeWorkspace, serializeForCli, sleep, spawnCli } from "./cli-exec.ts";
import type { Provider, StreamRequest } from "../generate.ts";

export const DEFAULT_CLAUDE_MODEL = "sonnet";

export type ClaudeOptions = {
  model?: string;
  bin?: string;
  effort?: string;
  timeoutMs?: number;
};

export type ClaudeProvider = Provider & {
  model: string;
  lastUsage(): { input: number; output: number; cacheRead: number } | undefined;
};

export function parseClaudeSelector(selector: string): { model: string; effort?: string } {
  const hash = selector.lastIndexOf("#");
  if (hash === -1) return { model: selector };
  const model = selector.slice(0, hash);
  const effort = selector.slice(hash + 1);
  if (model.length === 0 || effort.length === 0) {
    throw new Error(`Claude selector must look like model or model#effort. Got "${selector}".`);
  }
  return { model, effort };
}

export function createClaudeProvider(options: ClaudeOptions = {}): ClaudeProvider {
  const selector = options.model ?? process.env["SILL_CLAUDE_MODEL"] ?? DEFAULT_CLAUDE_MODEL;
  const { model, effort } = parseClaudeSelector(selector);
  const requestedEffort = options.effort ?? effort;
  const bin = options.bin ?? process.env["SILL_CLAUDE_BIN"] ?? "claude";
  const timeoutMs = options.timeoutMs ?? 600_000;
  let lastUsage: { input: number; output: number; cacheRead: number } | undefined;

  return {
    name: "claude-cli",
    supportsImages: false,
    model: selector,
    lastUsage() {
      return lastUsage;
    },
    async *stream(request: StreamRequest): AsyncGenerator<string> {
      const workspace = await createCliWorkspace(`${cliRoot()}`, "claude");
      // The system prompt is far too long for a Windows command line, so it
      // goes in a file the CLI reads instead of an argv entry.
      const systemPath = join(workspace, "system-prompt.txt");
      await writeFile(systemPath, request.system, "utf8");
      const args = [
        "-p",
        "--verbose",
        "--output-format=stream-json",
        "--include-partial-messages",
        "--no-session-persistence",
        "--model",
        model,
        "--system-prompt-file",
        systemPath,
        "--tools=",
      ];
      if (requestedEffort !== undefined && requestedEffort.length > 0) {
        args.push("--effort", requestedEffort);
      }
      const prompt = serializeForCli(request.messages);
      const child = spawnCli(bin, args, { cwd: workspace });

      const controller = { aborted: false };
      let timedOut = false;
      const timer = setTimeout(() => {
        timedOut = true;
        killTree(child);
      }, timeoutMs);
      const onAbort = (): void => {
        controller.aborted = true;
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
            const usage = extractUsage(event);
            if (usage !== undefined) lastUsage = usage;
            const errorText = extractError(event);
            if (errorText !== undefined && failure === undefined) failure = errorText;
          }
        }
      } catch (error) {
        if (timedOut) throw new Error(`Claude CLI did not finish within ${Math.round(timeoutMs / 1000)} seconds.`);
        if (controller.aborted || request.signal?.aborted) throw new Error("Generation was cancelled.");
        throw error;
      } finally {
        clearTimeout(timer);
        request.signal?.removeEventListener("abort", onAbort);
        if (child.exitCode === null) killTree(child);
        await sleep(150);
        await removeWorkspace(workspace);
      }

      if (failure !== undefined) throw new Error(`Claude CLI error: ${failure}`);
      if (!sawText) {
        throw new Error(`Claude CLI finished without text. ${stderr.trim().slice(0, 300)}`);
      }
    },
  };
}

function cliRoot(): string {
  const pub = process.env["PUBLIC"] ?? "C:\\Users\\Public";
  return process.platform === "win32"
    ? `${pub}\\Sill\\cli`
    : "/tmp/sill-cli";
}

function extractDelta(event: { [key: string]: unknown }): string | null {
  // Deltas only. The trailing assistant/result events repeat the full text,
  // so counting them would duplicate every response.
  if (event["type"] === "stream_event") {
    const inner = event["event"] as { [key: string]: unknown } | undefined;
    const delta = inner?.["delta"] as { [key: string]: unknown } | undefined;
    if (typeof delta?.["text"] === "string") return delta["text"] as string;
  }
  return null;
}

function extractUsage(event: { [key: string]: unknown }): { input: number; output: number; cacheRead: number } | undefined {
  const usage = event["usage"] as { [key: string]: unknown } | undefined;
  if (usage === undefined || event["type"] !== "result") return undefined;
  const number = (value: unknown): number => (typeof value === "number" ? value : 0);
  return {
    input: number(usage["input_tokens"]),
    output: number(usage["output_tokens"]),
    cacheRead: number(usage["cache_read_input_tokens"]),
  };
}

function extractError(event: { [key: string]: unknown }): string | undefined {
  if (event["type"] === "result" && event["is_error"] === true) {
    const result = event["result"];
    return typeof result === "string" && result.length > 0 ? result : "the request failed";
  }
  if (event["type"] === "error") {
    const message = event["message"];
    return typeof message === "string" ? message : "the request failed";
  }
  return undefined;
}

// Re-exported so the selector can build workspaces without importing internals.
export { createCliWorkspace as _createClaudeWorkspace };
