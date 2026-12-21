// Minimal MCP client over Streamable HTTP: initialize, tools/list, tools/call.
//
// Only what Sill needs to read data for widgets. No server-initiated
// requests, no resumable streams, no legacy SSE transport (OpenCode makes the
// same choice). Runs in Node and Deno.

import type { FetchLike } from "./oauth.ts";

export const PROTOCOL_VERSION = "2025-06-18";

export type McpTool = {
  name: string;
  description?: string;
  inputSchema?: Record<string, unknown>;
  annotations?: { readOnlyHint?: boolean; destructiveHint?: boolean; title?: string };
};

export type McpToolResult = {
  content?: Array<{ type: string; text?: string }>;
  structuredContent?: unknown;
  isError?: boolean;
};

export type McpErrorCode = "needs_auth" | "forbidden" | "protocol" | "http" | "tool";

export class McpError extends Error {
  readonly code: McpErrorCode;
  constructor(message: string, code: McpErrorCode) {
    super(message);
    this.code = code;
    this.name = "McpError";
  }
}

const TIMEOUT_MS = 30_000;

/** Pulls the JSON-RPC response with `id` out of a JSON or SSE body. */
export function pickResponse(body: string, contentType: string, id: number): Record<string, unknown> | undefined {
  const messages: unknown[] = [];
  if (contentType.includes("text/event-stream")) {
    for (const block of body.split(/\r?\n\r?\n/)) {
      const data = block.split(/\r?\n/).filter((line) => line.startsWith("data:")).map((line) => line.slice(5).trimStart()).join("\n");
      if (data.length === 0) continue;
      try {
        messages.push(JSON.parse(data));
      } catch {
        // Ignore keep-alives and partial frames.
      }
    }
  } else {
    try {
      const parsed = JSON.parse(body);
      messages.push(...(Array.isArray(parsed) ? parsed : [parsed]));
    } catch {
      return undefined;
    }
  }
  for (const message of messages) {
    if (message !== null && typeof message === "object" && (message as { id?: unknown }).id === id) {
      return message as Record<string, unknown>;
    }
  }
  return undefined;
}

export class McpClient {
  private sessionId: string | undefined;
  private nextId = 1;
  private initialized = false;

  readonly url: string;
  private readonly accessToken: string | undefined;
  private readonly fetchImpl: FetchLike;

  constructor(url: string, accessToken: string | undefined, fetchImpl: FetchLike = fetch) {
    this.url = url;
    this.accessToken = accessToken;
    this.fetchImpl = fetchImpl;
  }

  private headers(): Record<string, string> {
    const headers: Record<string, string> = {
      "content-type": "application/json",
      accept: "application/json, text/event-stream",
    };
    if (this.accessToken) headers["authorization"] = `Bearer ${this.accessToken}`;
    if (this.sessionId) headers["mcp-session-id"] = this.sessionId;
    if (this.initialized) headers["mcp-protocol-version"] = PROTOCOL_VERSION;
    return headers;
  }

  private async post(payload: Record<string, unknown>, signal?: AbortSignal): Promise<Response> {
    const response = await this.fetchImpl(this.url, {
      method: "POST",
      headers: this.headers(),
      body: JSON.stringify(payload),
      signal: signal ?? AbortSignal.timeout(TIMEOUT_MS),
    });
    if (response.status === 401) {
      await response.body?.cancel().catch(() => {});
      throw new McpError("The connection needs to sign in again.", "needs_auth");
    }
    if (response.status === 403) {
      await response.body?.cancel().catch(() => {});
      throw new McpError("The server refused this request.", "forbidden");
    }
    return response;
  }

  private async request(method: string, params: Record<string, unknown>, signal?: AbortSignal): Promise<Record<string, unknown>> {
    const id = this.nextId++;
    const response = await this.post({ jsonrpc: "2.0", id, method, params }, signal);
    const session = response.headers.get("mcp-session-id");
    if (session) this.sessionId = session;
    const body = await response.text();
    if (!response.ok) throw new McpError(`${method} failed with HTTP ${response.status}.`, "http");
    const message = pickResponse(body, response.headers.get("content-type") ?? "", id);
    if (message === undefined) throw new McpError(`${method} returned no response.`, "protocol");
    const error = message["error"] as { message?: string } | undefined;
    if (error) throw new McpError(`${method} failed: ${error.message ?? "unknown error"}`, "protocol");
    return (message["result"] ?? {}) as Record<string, unknown>;
  }

  async initialize(signal?: AbortSignal): Promise<void> {
    if (this.initialized) return;
    await this.request("initialize", {
      protocolVersion: PROTOCOL_VERSION,
      capabilities: {},
      clientInfo: { name: "Sill", version: "1" },
    }, signal);
    this.initialized = true;
    const response = await this.post({ jsonrpc: "2.0", method: "notifications/initialized" }, signal);
    await response.body?.cancel().catch(() => {});
  }

  async listTools(signal?: AbortSignal): Promise<McpTool[]> {
    await this.initialize(signal);
    const tools: McpTool[] = [];
    let cursor: string | undefined;
    // ponytail: 5 pages max; no widget connector we know of lists more.
    for (let page = 0; page < 5; page++) {
      const result = await this.request("tools/list", cursor ? { cursor } : {}, signal);
      const list = result["tools"];
      if (Array.isArray(list)) tools.push(...list.filter((t): t is McpTool => typeof t?.name === "string"));
      cursor = typeof result["nextCursor"] === "string" ? result["nextCursor"] as string : undefined;
      if (!cursor) break;
    }
    return tools;
  }

  async callTool(name: string, args: Record<string, unknown>, signal?: AbortSignal): Promise<McpToolResult> {
    await this.initialize(signal);
    return await this.request("tools/call", { name, arguments: args }, signal) as McpToolResult;
  }
}
