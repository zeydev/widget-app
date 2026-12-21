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
  timeoutMs?: number;
  fetchImpl?: typeof fetch;
};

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

export type MuseProvider = Provider & ToolModel & { model: string };

export function createMuseProvider(options: MuseOptions = {}): MuseProvider {
  const baseURL = (options.baseURL ?? MUSE_BASE_URL).replace(/\/+$/, "");
  const model = options.model ?? MUSE_MODEL;
  const timeoutMs = options.timeoutMs ?? 600_000;
  const doFetch = options.fetchImpl ?? fetch;

  async function post(body: Record<string, unknown>, signal?: AbortSignal): Promise<{ response: Response; done: () => void }> {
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
      const response = await doFetch(`${baseURL}/responses`, {
        method: "POST",
        headers,
        body: JSON.stringify({
          model,
          stream: true,
          store: false,
          ...(options.effort ? { reasoning: { effort: options.effort } } : {}),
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

    async respond(request): Promise<ToolTurn> {
      const tools = request.tools.map((tool) => ({ type: "function", ...tool }));
      const { response, done } = await post({
        instructions: request.instructions,
        input: request.input,
        ...(tools.length > 0 ? { tools } : {}),
      }, request.signal);
      let text = "";
      const calls: ToolCall[] = [];
      try {
        for await (const event of sseEvents(response.body!)) {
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
