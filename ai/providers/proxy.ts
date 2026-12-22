// CLIProxyAPI provider. Node and Deno.
//
// Talks to the user's local CLIProxyAPI (router-for-me/CLIProxyAPI), which
// pools their CLI subscriptions (Claude, Codex, OpenCode Go, and API-key
// upstreams) behind one OpenAI-compatible endpoint. When an account hits its
// limit the proxy cools it down and routes to the next account, so the bridge
// never needs its own failover.
//
// The proxy is local-only (127.0.0.1). The phone never sees it or any key:
// the bridge on the PC calls it, the phone only talks to the bridge.
//
// Env:
//   SILL_PROXY_URL   base URL, default http://127.0.0.1:8318/v1
//   SILL_PROXY_KEY   optional access.api-keys entry from the proxy config

import type { Provider, StreamRequest } from "../generate.ts";

export const DEFAULT_PROXY_URL = "http://127.0.0.1:8318/v1";
export const DEFAULT_PROXY_MODEL = "muse-ember-1.1";

/** Searches the web through the proxy. Checked 2026-12-22. */
export const PROXY_SEARCH_MODEL = "gpt-6-luna";

export type ProxyOptions = {
  baseURL?: string;
  apiKey?: string;
  model?: string;
  effort?: string;
  timeoutMs?: number;
  fetchImpl?: typeof fetch;
};

export function parseProxySelector(selector: string): { model: string; effort?: string } {
  const hash = selector.lastIndexOf("#");
  if (hash === -1) return { model: selector };
  const model = selector.slice(0, hash);
  const effort = selector.slice(hash + 1);
  if (model.length === 0 || effort.length === 0) {
    throw new Error(`Proxy selector must look like model or model#effort. Got "${selector}".`);
  }
  return { model, effort };
}

export type ProxyProvider = Provider & {
  model: string;
  lastUsage(): { input: number; output: number; cacheRead: number } | undefined;
};

type ChatMessage = { role: string; content: unknown };

function toChatMessages(request: StreamRequest): ChatMessage[] {
  const messages: ChatMessage[] = [{ role: "system", content: request.system }];
  for (const message of request.messages) {
    if (typeof message.content === "string") {
      messages.push({ role: message.role, content: message.content });
      continue;
    }
    const parts = message.content.map((part) => {
      if (part.type === "text") return { type: "text", text: part.text };
      return {
        type: "image_url",
        image_url: { url: `data:${part.mediaType};base64,${part.data}` },
      };
    });
    messages.push({ role: message.role, content: parts });
  }
  return messages;
}

export function proxyBaseURL(): string {
  return (process.env["SILL_PROXY_URL"] ?? DEFAULT_PROXY_URL).replace(/\/+$/, "");
}

/**
 * Text models the proxy serves right now, so new upstream models appear
 * without a code change. Undefined when the proxy cannot be reached.
 */
export async function fetchProxyModels(
  options: Pick<ProxyOptions, "baseURL" | "apiKey" | "fetchImpl" | "timeoutMs"> = {},
): Promise<string[] | undefined> {
  const baseURL = (options.baseURL ?? proxyBaseURL()).replace(/\/+$/, "");
  const apiKey = options.apiKey ?? process.env["SILL_PROXY_KEY"] ?? "";
  try {
    const response = await (options.fetchImpl ?? fetch)(`${baseURL}/models`, {
      headers: apiKey.length > 0 ? { Authorization: `Bearer ${apiKey}` } : {},
      signal: AbortSignal.timeout(options.timeoutMs ?? 3000),
    });
    if (!response.ok) return undefined;
    const body = await response.json() as { data?: { id?: unknown }[] };
    const ids = new Set((body.data ?? []).map((model) => model.id).filter((id): id is string => typeof id === "string"));
    const models = [...ids].filter((id) =>
      !/^(go\/)?(gpt-image|codex-auto-review)/.test(id) &&
      // `go/x` is the same model as `x` when both are listed.
      !(id.startsWith("go/") && ids.has(id.slice(3)))
    );
    return models.length > 0 ? models.sort() : undefined;
  } catch {
    return undefined;
  }
}

export function createProxyProvider(options: ProxyOptions = {}): ProxyProvider {
  const baseURL = (options.baseURL ?? proxyBaseURL()).replace(/\/+$/, "");
  const apiKey = options.apiKey ?? process.env["SILL_PROXY_KEY"] ?? "";
  const selector = options.model ?? process.env["SILL_PROXY_MODEL"] ?? DEFAULT_PROXY_MODEL;
  const { model, effort } = parseProxySelector(selector);
  const requestedEffort = options.effort ?? effort;
  const timeoutMs = options.timeoutMs ?? 600_000;
  const doFetch = options.fetchImpl ?? fetch;
  let lastUsage: { input: number; output: number; cacheRead: number } | undefined;

  return {
    name: "cliproxy",
    model,
    lastUsage() {
      return lastUsage;
    },
    async *stream(request: StreamRequest): AsyncGenerator<string> {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), timeoutMs);
      const onAbort = (): void => controller.abort();
      request.signal?.addEventListener("abort", onAbort);
      if (request.signal?.aborted) controller.abort();

      try {
        const headers: { [key: string]: string } = { "content-type": "application/json" };
        if (apiKey.length > 0) headers["authorization"] = `Bearer ${apiKey}`;
        const response = await doFetch(`${baseURL}/chat/completions`, {
          method: "POST",
          headers,
          body: JSON.stringify({
            model,
            messages: toChatMessages(request),
            stream: true,
            stream_options: { include_usage: true },
            ...(requestedEffort !== undefined && requestedEffort.length > 0
              ? { reasoning_effort: requestedEffort }
              : {}),
          }),
          signal: controller.signal,
        });
        if (!response.ok || response.body === null) {
          const text = await response.text().catch(() => "");
          throw new Error(
            `CLIProxyAPI ${baseURL} failed with ${response.status}: ${text.slice(0, 400)}`,
          );
        }

        const reader = response.body.getReader();
        const decoder = new TextDecoder();
        let buffer = "";
        let sawText = false;
        try {
          for (;;) {
            const { value, done } = await reader.read();
            if (done) break;
            buffer += decoder.decode(value, { stream: true });
            let split = buffer.indexOf("\n\n");
            while (split >= 0) {
              const block = buffer.slice(0, split);
              buffer = buffer.slice(split + 2);
              const data = block
                .split("\n")
                .filter((line) => line.startsWith("data:"))
                .map((line) => line.slice(5).trim())
                .join("");
              if (data.length === 0 || data === "[DONE]") {
                split = buffer.indexOf("\n\n");
                continue;
              }
              let parsed: unknown;
              try {
                parsed = JSON.parse(data);
              } catch {
                split = buffer.indexOf("\n\n");
                continue;
              }
              if (parsed !== null && typeof parsed === "object") {
                const record = parsed as { [key: string]: unknown };
                const usage = record["usage"] as { [key: string]: unknown } | null | undefined;
                if (usage !== undefined && usage !== null) {
                  const details = usage["prompt_tokens_details"] as { [key: string]: unknown } | null | undefined;
                  lastUsage = {
                    input: typeof usage["prompt_tokens"] === "number" ? usage["prompt_tokens"] : 0,
                    output: typeof usage["completion_tokens"] === "number" ? usage["completion_tokens"] : 0,
                    cacheRead: typeof details?.["cached_tokens"] === "number" ? (details["cached_tokens"] as number) : 0,
                  };
                }
                const choices = Array.isArray(record["choices"]) ? record["choices"] : [];
                for (const choice of choices) {
                  const delta = (choice as { delta?: { content?: unknown } })?.delta;
                  const content = delta?.content;
                  if (typeof content === "string" && content.length > 0) {
                    sawText = true;
                    yield content;
                  }
                }
              }
              split = buffer.indexOf("\n\n");
            }
          }
        } finally {
          await reader.cancel().catch(() => undefined);
        }
        if (!sawText) {
          throw new Error("CLIProxyAPI returned no text. Check that the proxy is running (cpa status).");
        }
      } catch (error) {
        if (controller.signal.aborted && request.signal?.aborted) {
          throw new Error("Generation was cancelled.");
        }
        if (controller.signal.aborted) {
          throw new Error(`CLIProxyAPI did not finish within ${Math.round(timeoutMs / 1000)} seconds.`);
        }
        throw error;
      } finally {
        clearTimeout(timer);
        request.signal?.removeEventListener("abort", onAbort);
      }
    },
  };
}
