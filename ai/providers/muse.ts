// Muse provider on the Meta Model API Responses endpoint (production), or on
// any Responses-compatible endpoint (the local CLIProxyAPI for testing).
//
// Two surfaces:
//   stream()   text deltas for the design pipeline (Provider contract)
//   respond()  one tool-calling turn for the data step (ToolModel contract)
//
// Requests use store:false and replay their own items, so no user data is
// kept server-side and the same code works where stored responses are
// unavailable (Vertex). Web APIs only; runs in Node and Deno. Settings come
// from options, never from process.env, so the Supabase function can pass
// its own secrets.
//
// Reference: dev.meta.ai/docs/protocols/responses and /docs/tool-calling
// (read 2026-12-21). tool_choice accepts "auto" only, so it is never sent.

import type { Message, Provider, StreamRequest } from "../generate.ts";

export const MUSE_BASE_URL = "https://api.meta.ai/v1";
export const MUSE_MODEL = "muse-ember-1.1";

export type MuseOptions = {
  baseURL?: string;
  apiKey?: string;
  model?: string;
  effort?: string;
  /** Effort for tool turns, fact checks and search. Default: the same as effort. */
  dataEffort?: string;
  timeoutMs?: number;
  fetchImpl?: typeof fetch;
  /** Waits before each retry of a busy or unreachable server. */
  retryDelaysMs?: number[];
  /** Token counts of each finished call. Counts only, never any text. */
  onUsage?: (usage: MuseUsage) => void;
};

export type MuseUsage = { step: string; input: number; cached: number; output: number; thinking: number };

/** A short stable name for a fixed prompt, so calls that share it reach the same cache. */
export function promptKey(instructions: string): string {
  let hash = 0x811c9dc5;
  for (let i = 0; i < instructions.length; i++) hash = Math.imul(hash ^ instructions.charCodeAt(i), 0x01000193);
  return `sill-${(hash >>> 0).toString(16)}`;
}

export type ToolSpec = { name: string; description: string; parameters: Record<string, unknown> };

/** Responses input items the agent loop replays between turns. */
export type InputItem =
  | { role: "user" | "assistant"; content: Array<Record<string, unknown>> }
  | { type: "function_call"; call_id: string; name: string; arguments: string }
  | { type: "function_call_output"; call_id: string; output: string };

export type ToolCall = { callId: string; name: string; arguments: string };

export type ToolTurn = { text: string; calls: ToolCall[] };

export type ToolModel = {
  respond(request: {
    instructions: string;
    input: InputItem[];
    tools: ToolSpec[];
    signal?: AbortSignal;
  }): Promise<ToolTurn>;
};

export function toInput(messages: Message[]): InputItem[] {
  return messages.map((message) => {
    const textType = message.role === "assistant" ? "output_text" : "input_text";
    if (typeof message.content === "string") {
      return { role: message.role, content: [{ type: textType, text: message.content }] };
    }
    return {
      role: message.role,
      content: message.content.map((part) =>
        part.type === "text"
          ? { type: textType, text: part.text }
          : { type: "input_image", image_url: `data:${part.mediaType};base64,${part.data}` }
      ),
    };
  });
}

type SseEvent = { type?: string; delta?: string; response?: Record<string, unknown>; error?: { message?: string } };

/** Yields parsed SSE `data:` payloads from a Responses stream. */
export async function* sseEvents(body: ReadableStream<Uint8Array>): AsyncGenerator<SseEvent> {
  const reader = body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      let split = buffer.search(/\r?\n\r?\n/);
      while (split >= 0) {
        const block = buffer.slice(0, split);
        buffer = buffer.slice(split).replace(/^\r?\n\r?\n/, "");
        const data = block.split(/\r?\n/).filter((line) => line.startsWith("data:")).map((line) => line.slice(5).trim()).join("");
        if (data.length > 0 && data !== "[DONE]") {
          try {
            yield JSON.parse(data) as SseEvent;
          } catch {
            // Skip malformed frames.
          }
        }
        split = buffer.search(/\r?\n\r?\n/);
      }
    }
  } finally {
    await reader.cancel().catch(() => undefined);
  }
}

export type MuseProvider = Provider & ToolModel & {
  model: string;
  /** One hosted web search, as text with source URLs. */
  search(query: string, signal?: AbortSignal): Promise<string>;
};

const SEARCH_INSTRUCTIONS = `Search the web and answer for a program that needs live public data.
List up to 5 sources that work without a key, login or payment. For each give the full request URL, the format (JSON, RSS or web page) and one line on what it returns. Put JSON APIs first, then feeds, then plain web pages that show the value in their HTML. Give exact URLs from the results or the API's documentation, never a guess.`;

export function createMuseProvider(options: MuseOptions = {}): MuseProvider {
  const baseURL = (options.baseURL ?? MUSE_BASE_URL).replace(/\/+$/, "");
  const model = options.model ?? MUSE_MODEL;
  const timeoutMs = options.timeoutMs ?? 600_000;
  const doFetch = options.fetchImpl ?? fetch;

  // Meta's own settings (docs/prompt-caching, read 2026-12-31). Another endpoint may refuse them.
  const metaCache = new URL(baseURL).hostname === "api.meta.ai";
  const count = (event: SseEvent, instructions: string): void => {
    if (event.type !== "response.completed" || !options.onUsage) return;
    const usage = event.response?.["usage"] as { input_tokens?: number; output_tokens?: number; input_tokens_details?: { cached_tokens?: number }; output_tokens_details?: { reasoning_tokens?: number } } | undefined;
    if (!usage) return;
    try {
      options.onUsage({ step: promptKey(instructions), input: usage.input_tokens ?? 0, cached: usage.input_tokens_details?.cached_tokens ?? 0, output: usage.output_tokens ?? 0, thinking: usage.output_tokens_details?.reasoning_tokens ?? 0 });
    } catch {
      // Counting must never cost a widget.
    }
  };

  const retryDelays = options.retryDelaysMs ?? [2_000, 5_000];

  /** Retries 429, 5xx and network errors. Nothing was streamed yet, so it is safe. */
  async function fetchWithRetry(url: string, init: RequestInit & { signal: AbortSignal }): Promise<Response> {
    for (let attempt = 0;; attempt++) {
      const delay = retryDelays[attempt];
      let wait = delay;
      try {
        const response = await doFetch(url, init);
        if (delay === undefined || !(response.status === 429 || response.status >= 500)) return response;
        const after = Number(response.headers.get("retry-after"));
        if (after > 30) return response;
        if (after > 0) wait = after * 1000;
        await response.body?.cancel().catch(() => undefined);
      } catch (error) {
        if (delay === undefined || init.signal.aborted) throw error;
      }
      await new Promise((resolve) => setTimeout(resolve, wait));
      init.signal.throwIfAborted();
    }
  }

  async function post(body: Record<string, unknown>, signal?: AbortSignal, effort = options.effort): Promise<{ response: Response; done: () => void }> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    const onAbort = (): void => controller.abort();
    signal?.addEventListener("abort", onAbort);
    if (signal?.aborted) controller.abort();
    const headers: Record<string, string> = { "content-type": "application/json", accept: "text/event-stream" };
    if (options.apiKey) headers["authorization"] = `Bearer ${options.apiKey}`;
    const done = (): void => {
      clearTimeout(timer);
      signal?.removeEventListener("abort", onAbort);
    };
    try {
      const response = await fetchWithRetry(`${baseURL}/responses`, {
        method: "POST",
        headers,
        body: JSON.stringify({
          model,
          stream: true,
          store: false,
          ...(effort ? { reasoning: { effort } } : {}),
          ...(metaCache && typeof body["instructions"] === "string" ? { prompt_cache_key: promptKey(body["instructions"]), prompt_cache_retention: "24h" } : {}),
          ...body,
        }),
        signal: controller.signal,
      });
      if (!response.ok || response.body === null) {
        const text = await response.text().catch(() => "");
        done();
        throw new Error(`Muse ${baseURL} failed with ${response.status}: ${text.slice(0, 400)}`);
      }
      return { response, done };
    } catch (error) {
      done();
      if (controller.signal.aborted && !signal?.aborted) {
        throw new Error(`Muse did not finish within ${Math.round(timeoutMs / 1000)} seconds.`);
      }
      throw error;
    }
  }

  return {
    name: "muse",
    model,

    async *stream(request: StreamRequest): AsyncGenerator<string> {
      const { response, done } = await post({ instructions: request.system, input: toInput(request.messages) }, request.signal);
      let sawText = false;
      try {
        for await (const event of sseEvents(response.body!)) {
          count(event, request.system);
          if (event.type === "response.output_text.delta" && typeof event.delta === "string" && event.delta.length > 0) {
            sawText = true;
            yield event.delta;
          } else if (event.type === "response.failed" || event.type === "error") {
            const message = (event.response?.["error"] as { message?: string } | undefined)?.message ?? event.error?.message;
            throw new Error(`Muse failed: ${message ?? "unknown error"}`);
          }
        }
      } finally {
        done();
      }
      if (!sawText) throw new Error("Muse returned no text.");
    },

    async search(query, signal): Promise<string> {
      const { response, done } = await post({
        instructions: SEARCH_INSTRUCTIONS,
        input: [{ role: "user", content: [{ type: "input_text", text: query }] }],
        tools: [{ type: "web_search" }],
      }, signal, options.dataEffort);
      let text = "";
      let searched = false;
      try {
        for await (const event of sseEvents(response.body!)) {
          count(event, SEARCH_INSTRUCTIONS);
          if (event.type === "response.output_text.delta" && typeof event.delta === "string") text += event.delta;
          if (event.type?.startsWith("response.web_search_call")) searched = true;
          if (event.type === "response.failed") throw new Error("Search failed.");
          if (event.type === "response.completed" && Array.isArray(event.response?.["output"])) {
            searched ||= (event.response!["output"] as Array<Record<string, unknown>>).some((item) => item["type"] === "web_search_call");
          }
        }
      } finally {
        done();
      }
      if (text.length === 0) throw new Error("Search returned nothing.");
      // Without a real search the URLs come from memory. They may still work,
      // and fetch_source tests every one, so say so instead of failing.
      return searched ? text : `(No web search ran. These are from memory, so test them.)\n${text}`;
    },

    async respond(request): Promise<ToolTurn> {
      const tools = request.tools.map((tool) => ({ type: "function", ...tool }));
      const { response, done } = await post({
        instructions: request.instructions,
        input: request.input,
        ...(tools.length > 0 ? { tools } : {}),
      }, request.signal, options.dataEffort);
      let text = "";
      const calls: ToolCall[] = [];
      try {
        for await (const event of sseEvents(response.body!)) {
          count(event, request.instructions);
          if (event.type === "response.output_text.delta" && typeof event.delta === "string") text += event.delta;
          if (event.type === "response.failed") {
            throw new Error(`Muse failed: ${(event.response?.["error"] as { message?: string } | undefined)?.message ?? "unknown error"}`);
          }
          if (event.type === "response.completed" && Array.isArray(event.response?.["output"])) {
            for (const item of event.response!["output"] as Array<Record<string, unknown>>) {
              if (item["type"] === "function_call" && typeof item["name"] === "string") {
                calls.push({
                  callId: String(item["call_id"] ?? item["id"] ?? `call_${calls.length}`).slice(0, 64),
                  name: item["name"] as string,
                  arguments: typeof item["arguments"] === "string" ? item["arguments"] as string : "{}",
                });
              }
            }
          }
        }
      } finally {
        done();
      }
      return { text, calls };
    },
  };
}

/** Uses the backup model for a turn the first one could not answer. */
/** A data step turn takes seconds. One that hangs should not hold up the widget. */
const TURN_MS = 45_000;

export function withFallback(first: ToolModel, backup: ToolModel, turnMs = TURN_MS): ToolModel {
  return {
    async respond(request) {
      try {
        const limit = AbortSignal.timeout(turnMs);
        return await first.respond({ ...request, signal: request.signal ? AbortSignal.any([request.signal, limit]) : limit });
      } catch (error) {
        if (request.signal?.aborted) throw error;
        return await backup.respond(request);
      }
    },
  };
}
