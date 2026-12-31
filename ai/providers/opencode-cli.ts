// OpenCode CLI provider. Node only.
//
// This provider is a development tool for the local studio and evals. The
// production edge function will use an HTTP API provider instead.
//
// How it works:
// - Start or reuse one `opencode serve` child on a free localhost port.
// - For each request, create an isolated workspace with an opencode agent
//   definition whose system prompt is the Sill system prompt. Every tool is
//   denied, so the model acts as a plain text generator.
// - Create a session at that workspace, subscribe to /api/event, send the
//   prompt, and yield session.text.delta chunks as they arrive.
//
// Measured input tokens for a minimal call: ~600 (the agent prompt, the
// model identity line, the global AGENTS.md, date, and environment). The
// default coding agent prompt is about 46k tokens, so this is a large win.
//
// If streaming is unavailable, pass `fallbackToRun: true` to use
// `opencode run --format json` and yield the final text once.

import { spawn } from "node:child_process";
import type { ChildProcess } from "node:child_process";
import { randomBytes } from "node:crypto";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { Provider, StreamRequest } from "../generate.ts";

export const DEFAULT_MODEL = "ember-go/muse-ember-1.1-free#max";

export type OpencodeUsage = { input: number; output: number; cacheRead: number };

export type OpencodeRunInfo = {
  model: string;
  variantRequested: string | null;
  variantObserved: string | null;
  providerIDObserved: string | null;
  modelIDObserved: string | null;
};

export type OpencodeProvider = Provider & {
  model: string;
  lastUsage(): OpencodeUsage | undefined;
  lastRunInfo(): OpencodeRunInfo | undefined;
  dispose(): Promise<void>;
};

export type OpencodeOptions = {
  model?: string;
  bin?: string;
  timeoutMs?: number;
  fallbackToRun?: boolean;
};

type Json = { [key: string]: unknown };

export function parseModelSelector(model: string): { providerID: string; id: string; variant?: string } {
  const slash = model.indexOf("/");
  if (slash <= 0 || slash === model.length - 1 || model.indexOf("#") === 0) {
    throw new Error(`SILL_MODEL must look like provider/model or provider/model#variant. Got "${model}".`);
  }
  const providerID = model.slice(0, slash);
  const rest = model.slice(slash + 1);
  const hash = rest.lastIndexOf("#");
  if (hash === -1) return { providerID, id: rest };
  const id = rest.slice(0, hash);
  const variant = rest.slice(hash + 1);
  if (id.length === 0 || variant.length === 0) {
    throw new Error(`SILL_MODEL must look like provider/model or provider/model#variant. Got "${model}".`);
  }
  return { providerID, id, variant };
}

function splitModel(model: string): { providerID: string; id: string; variant?: string } {
  return parseModelSelector(model);
}

function getPort(): Promise<number> {
  return new Promise((resolve, reject) => {
    const server = createServer();
    server.unref();
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      if (address === null || typeof address === "string") {
        server.close();
        reject(new Error("Could not find a free port."));
        return;
      }
      const port = address.port;
      server.close(() => resolve(port));
    });
  });
}

function spawnOpencode(
  bin: string | undefined,
  args: string[],
  options: { cwd?: string; env?: Record<string, string | undefined>; stdio: ["ignore" | "pipe", "pipe", "pipe"] },
): ChildProcess {
  const explicit = bin ?? process.env["SILL_OPENCODE_BIN"];
  if (explicit !== undefined) {
    return spawn(explicit, args, { ...options, shell: false, windowsHide: true });
  }
  if (process.platform === "win32") {
    // The npm install is a .cmd shim. Run it through cmd.exe with a single
    // command string. No user text goes into the command line.
    const command = process.env["ComSpec"] ?? "cmd.exe";
    return spawn(command, ["/d", "/s", "/c", ["opencode", ...args].join(" ")], {
      ...options,
      shell: false,
      windowsHide: true,
    });
  }
  return spawn("opencode", args, { ...options, shell: false, windowsHide: true });
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

// Workspace root must sit outside the user home so opencode does not load
// the developer's global AGENTS.md files from C:\Users\<name>. The public
// profile is writable by normal users on Windows.
function workspaceRoot(): string {
  if (process.platform === "win32") {
    const pub = process.env["PUBLIC"] ?? "C:\\Users\\Public";
    return join(pub, "Sill", "opencode");
  }
  return join(tmpdir(), "sill-opencode");
}

async function createWorkspace(root: string, system: string): Promise<string> {
  await mkdir(root, { recursive: true });
  const dir = await mkdtemp(join(root, "run-"));
  await mkdir(join(dir, ".opencode", "agents"), { recursive: true });
  const agent = [
    "---",
    "description: Sill widget generator",
    "mode: primary",
    "---",
    "",
    system.trimEnd(),
    "",
  ].join("\n");
  await writeFile(join(dir, ".opencode", "agents", "sill.md"), agent, "utf8");
  const config = {
    $schema: "https://opencode.ai/config.json",
    agents: {
      sill: {
        permissions: [{ action: "*", resource: "*", effect: "deny" }],
      },
    },
    instructions: [],
    snapshots: false,
  };
  await writeFile(join(dir, "opencode.json"), JSON.stringify(config, null, 2), "utf8");
  // Stop opencode from falling back to CLAUDE.md in an ancestor.
  await writeFile(join(dir, "AGENTS.md"), "", "utf8");
  return dir;
}

function serializeMessages(messages: StreamRequest["messages"]): string {
  const blocks = messages.map((message) => {
    if (typeof message.content === "string") return `--- ${message.role} ---\n${message.content}`;
    // The CLI prompt is text-only; note each render instead of dropping it silently.
    const rendered = message.content
      .map((part) =>
        part.type === "text"
          ? part.text
          : `[render omitted, this provider cannot see images: ${part.alt}]`,
      )
      .join("\n");
    return `--- ${message.role} ---\n${rendered}`;
  });
  return [
    "The blocks below are turns in a conversation. Answer the final user block.",
    "",
    ...blocks,
  ].join("\n");
}

async function* sseEvents(response: Response): AsyncGenerator<Json> {
  if (response.body === null) return;
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let buffer = "";
  try {
    while (true) {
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
        if (data.length > 0) {
          try {
            const parsed: unknown = JSON.parse(data);
            if (parsed !== null && typeof parsed === "object") yield parsed as Json;
          } catch {
            // Ignore a malformed event.
          }
        }
        split = buffer.indexOf("\n\n");
      }
    }
  } finally {
    await reader.cancel().catch(() => undefined);
  }
}

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

class Server {
  model: string;
  bin: string | undefined;
  timeoutMs: number;
  password!: string;
  root: string;
  port = 0;
  child: ChildProcess | undefined;
  stderr = "";
  ready: Promise<void> | undefined;
  usage: OpencodeUsage | undefined;
  observed: { variant: string | null; providerID: string | null; modelID: string | null } | undefined;
  private disposed = false;

  constructor(options: OpencodeOptions) {
    this.model = options.model ?? process.env["SILL_MODEL"] ?? DEFAULT_MODEL;
    this.bin = options.bin;
    this.timeoutMs = options.timeoutMs ?? 600_000;
    this.root = join(workspaceRoot(), `p-${randomBytes(6).toString("hex")}`);
  }

  get baseUrl(): string {
    return `http://127.0.0.1:${this.port}`;
  }

  get auth(): string {
    const token = Buffer.from(`opencode:${this.password}`).toString("base64");
    return `Basic ${token}`;
  }

  async start(): Promise<void> {
    if (this.disposed) throw new Error("The opencode provider was disposed.");
    if (this.ready !== undefined) return this.ready;
    this.ready = this.startServer();
    return this.ready;
  }

  private async startServer(): Promise<void> {
    this.password = randomBytes(24).toString("base64url");
    this.port = await getPort();
    const child = spawnOpencode(
      this.bin,
      ["serve", "--port", String(this.port), "--hostname", "127.0.0.1"],
      {
        env: { ...process.env, OPENCODE_PASSWORD: this.password },
        stdio: ["ignore", "pipe", "pipe"],
      },
    );
    this.child = child;
    child.stderr?.setEncoding("utf8");
    child.stderr?.on("data", (chunk: string) => {
      this.stderr = (this.stderr + chunk).slice(-4000);
    });
    let exited = false;
    child.on("exit", () => {
      exited = true;
    });
    child.on("error", (error) => {
      exited = true;
      this.stderr = `${this.stderr}\n${errorMessage(error)}`.trim();
    });

    const deadline = Date.now() + 30_000;
    while (Date.now() < deadline) {
      if (exited) {
        throw new Error(
          `Could not start opencode. Is the opencode CLI installed and on PATH? ${this.stderr}`.trim(),
        );
      }
      try {
        const response = await fetch(`${this.baseUrl}/api/info`, { headers: { authorization: this.auth } });
        if (response.ok) return;
      } catch {
        // Server not up yet.
      }
      await sleep(250);
    }
    throw new Error(`opencode serve did not become ready in 30 seconds. ${this.stderr}`.trim());
  }

  async api(method: string, path: string, body?: unknown, signal?: AbortSignal): Promise<Json> {
    const response = await fetch(`${this.baseUrl}${path}`, {
      method,
      headers: {
        authorization: this.auth,
        ...(body === undefined ? {} : { "content-type": "application/json" }),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
      signal,
    });
    const text = await response.text();
    if (!response.ok) {
      throw new Error(`opencode ${method} ${path} failed with ${response.status}: ${text.slice(0, 500)}`);
    }
    if (text.length === 0) return {};
    const parsed: unknown = JSON.parse(text);
    return parsed !== null && typeof parsed === "object" ? (parsed as Json) : {};
  }

  async readLastAssistant(sessionID: string): Promise<{ text: string; error: string | undefined }> {
    const response = await this.api("GET", `/api/session/${sessionID}/message`);
    const data = Array.isArray(response["data"]) ? (response["data"] as Json[]) : [];
    let text = "";
    let failure: string | undefined;
    for (const message of data) {
      if (message["type"] !== "assistant") continue;
      const content = Array.isArray(message["content"]) ? (message["content"] as Json[]) : [];
      const parts = content
        .filter((part) => part["type"] === "text" && typeof part["text"] === "string")
        .map((part) => part["text"] as string);
      if (parts.length > 0) text = parts.join("");
      if (typeof message["variant"] === "string" || typeof message["providerID"] === "string" || typeof message["modelID"] === "string") {
        this.observed = {
          variant: typeof message["variant"] === "string" ? (message["variant"] as string) : null,
          providerID: typeof message["providerID"] === "string" ? (message["providerID"] as string) : null,
          modelID: typeof message["modelID"] === "string" ? (message["modelID"] as string) : null,
        };
      }
      const tokens = message["tokens"];
      if (tokens !== null && typeof tokens === "object") {
        const usage = tokens as Json;
        const cache = usage["cache"];
        this.usage = {
          input: typeof usage["input"] === "number" ? usage["input"] : 0,
          output: typeof usage["output"] === "number" ? usage["output"] : 0,
          cacheRead:
            cache !== null && typeof cache === "object" && typeof (cache as Json)["read"] === "number"
              ? ((cache as Json)["read"] as number)
              : 0,
        };
      }
      const error = message["error"];
      if (error !== null && typeof error === "object") {
        const details = error as Json;
        failure = [details["type"], details["status"], details["message"]]
          .filter((value) => value !== undefined && value !== null && value !== "")
          .join(" ");
      }
      if (message["finish"] === "error" && failure === undefined) failure = "The model request failed.";
    }
    return { text, error: failure };
  }

  async *stream(request: StreamRequest): AsyncGenerator<string> {
    await this.start();
    const { providerID, id, variant } = splitModel(this.model);
    this.observed = undefined;
    const workspace = await createWorkspace(this.root, request.system);
    const session = await this.api("POST", "/api/session", {
      agent: "sill",
      model: { providerID, id, ...(variant !== undefined ? { variant } : {}) },
      location: { directory: workspace },
    });
    const info = session["data"];
    const sessionModel = info !== null && typeof info === "object" ? (info as Json)["model"] : undefined;
    if (sessionModel !== null && typeof sessionModel === "object") {
      const sm = sessionModel as Json;
      this.observed = {
        variant: typeof sm["variant"] === "string" ? (sm["variant"] as string) : null,
        providerID: typeof sm["providerID"] === "string" ? (sm["providerID"] as string) : null,
        modelID: typeof sm["id"] === "string" ? (sm["id"] as string) : typeof sm["modelID"] === "string" ? (sm["modelID"] as string) : null,
      };
    }
    if (info === null || typeof info !== "object" || typeof (info as Json)["id"] !== "string") {
      throw new Error(`opencode did not return a session id. ${JSON.stringify(session).slice(0, 300)}`);
    }
    const sessionID = (info as Json)["id"] as string;

    const controller = new AbortController();
    let timedOut = false;
    const timer = setTimeout(() => {
      timedOut = true;
      controller.abort();
    }, this.timeoutMs);
    const onAbort = (): void => controller.abort();
    request.signal?.addEventListener("abort", onAbort);
    if (request.signal?.aborted) controller.abort();

    let streamError: string | undefined;
    let sawText = false;
    let finished = false;

    const query = [
      "session.text.delta",
      "session.reasoning.delta",
      "session.idle",
      "session.execution.succeeded",
      "session.execution.failed",
      "session.retry.scheduled",
    ]
      .map((type) => `types=${encodeURIComponent(type)}`)
      .join("&");

    try {
      const events = await fetch(`${this.baseUrl}/api/event?${query}`, {
        headers: { authorization: this.auth, accept: "text/event-stream" },
        signal: controller.signal,
      });
      if (!events.ok) {
        throw new Error(`opencode event stream failed with ${events.status}: ${(await events.text()).slice(0, 300)}`);
      }

      await this.api("POST", `/api/session/${sessionID}/prompt`, {
        text: serializeMessages(request.messages),
      }, controller.signal);

      for await (const event of sseEvents(events)) {
        const data = event["data"];
        if (data === null || typeof data !== "object") continue;
        const payload = data as Json;
        if (payload["sessionID"] !== sessionID) continue;
        const type = event["type"];
        if (type === "session.text.delta") {
          const delta = payload["delta"];
          if (typeof delta === "string" && delta.length > 0) {
            sawText = true;
            yield delta;
          }
        } else if (type === "session.reasoning.delta") {
          yield "";
        } else if (type === "session.execution.failed") {
          streamError = "opencode reported that the model request failed.";
          finished = true;
          break;
        } else if (type === "session.retry.scheduled") {
          // A rate limit or a bad model will never succeed on retry. Fail
          // now instead of waiting through opencode's backoff.
          const retry = payload["error"];
          const status =
            retry !== null && typeof retry === "object" && typeof (retry as Json)["status"] === "number"
              ? ((retry as Json)["status"] as number)
              : undefined;
          const retryType =
            retry !== null && typeof retry === "object" && typeof (retry as Json)["type"] === "string"
              ? ((retry as Json)["type"] as string)
              : "";
          if (status === 429 || retryType.includes("free-limit")) {
            streamError = `opencode rate limited the model (${retryType || status}). Wait a moment, or set SILL_MODEL to another model.`;
            finished = true;
            break;
          }
          if (status !== undefined && status >= 400 && status < 500) {
            streamError = `opencode rejected the model request (${retryType || status}).`;
            finished = true;
            break;
          }
        } else if (type === "session.idle" || type === "session.execution.succeeded") {
          finished = true;
          break;
        }
      }
    } catch (error) {
      if (timedOut) {
        throw new Error(`opencode did not finish within ${Math.round(this.timeoutMs / 1000)} seconds.`);
      }
      if (controller.signal.aborted) throw new Error("Generation was cancelled.");
      throw error;
    } finally {
      clearTimeout(timer);
      request.signal?.removeEventListener("abort", onAbort);
      if (!finished) {
        await this.api("POST", `/api/session/${sessionID}/interrupt`).catch(() => undefined);
      }
      // Tear down the SSE connection so undici does not keep the process
      // alive after the CLI finishes.
      controller.abort();
      await rm(workspace, { recursive: true, force: true, maxRetries: 2 }).catch(() => undefined);
    }

    const last = await this.readLastAssistant(sessionID).catch(() => ({ text: "", error: undefined }));
    if (last.error !== undefined) {
      if (last.error.includes("429") || last.error.includes("free-limit")) {
        throw new Error(
          `opencode rate limited the model (${last.error}). Wait a moment, or set SILL_MODEL to another model.`,
        );
      }
      throw new Error(`opencode model error: ${last.error}`);
    }
    if (!sawText && last.text.length > 0) yield last.text;
    if (!sawText && last.text.length === 0 && streamError === undefined) {
      throw new Error("opencode finished without returning any text.");
    }
    if (streamError !== undefined) throw new Error(streamError);
  }

  async dispose(): Promise<void> {
    this.disposed = true;
    const child = this.child;
    this.child = undefined;
    if (child !== undefined && child.exitCode === null) {
      // On Windows, spawn with shell:true creates a cmd.exe parent. Killing
      // only that process leaves the real opencode server running, which
      // keeps the CLI's stdio handles open. Kill the whole tree.
      if (process.platform === "win32" && child.pid !== undefined) {
        const killer = spawn("taskkill", ["/PID", String(child.pid), "/T", "/F"], {
          windowsHide: true,
          stdio: "ignore",
        });
        killer.on("error", () => child.kill());
      } else {
        child.kill("SIGTERM");
      }
      await sleep(200);
      if (child.exitCode === null) child.kill("SIGKILL");
    }
    child?.stdout?.destroy();
    child?.stderr?.destroy();
    child?.stdin?.destroy();
    child?.unref();
    await rm(this.root, { recursive: true, force: true, maxRetries: 2 }).catch(() => undefined);
  }
}

export function createOpencodeCliProvider(options: OpencodeOptions = {}): OpencodeProvider {
  const server = new Server(options);
  return {
    name: "opencode-cli",
    supportsImages: false,
    model: server.model,
    async *stream(request: StreamRequest): AsyncGenerator<string> {
      if (options.fallbackToRun === true) {
        yield await runFallback(server, request);
        return;
      }
      yield* server.stream(request);
    },
    lastUsage() {
      return server.usage;
    },
    lastRunInfo(): OpencodeRunInfo {
      const parsed = splitModel(server.model);
      return {
        model: server.model,
        variantRequested: parsed.variant ?? null,
        variantObserved: server.observed?.variant ?? null,
        providerIDObserved: server.observed?.providerID ?? null,
        modelIDObserved: server.observed?.modelID ?? null,
      };
    },
    async dispose() {
      await server.dispose();
    },
  };
}

async function runFallback(server: Server, request: StreamRequest): Promise<string> {
  const workspace = await createWorkspace(server.root, request.system);
  server.lastUsage = undefined;
  const { providerID, id, variant } = splitModel(server.model);
  server.observed = undefined;
  const prompt = serializeMessages(request.messages);
  const child = spawnOpencode(
    server.bin,
    ["run", "--format", "json", "--archived", "--model", `${providerID}/${id}${variant !== undefined ? `#${variant}` : ""}`, "--agent", "sill"],
    {
      cwd: workspace,
      env: { ...process.env },
      stdio: ["pipe", "pipe", "pipe"],
    },
  );
  let stdout = "";
  let stderr = "";
  child.stdout?.setEncoding("utf8");
  child.stderr?.setEncoding("utf8");
  child.stdout?.on("data", (chunk: string) => {
    stdout += chunk;
  });
  child.stderr?.on("data", (chunk: string) => {
    stderr = (stderr + chunk).slice(-4000);
  });
  child.stdin?.end(prompt);
  const exitCode: number | null = await new Promise((resolve, reject) => {
    child.on("error", reject);
    child.on("exit", (code) => resolve(code));
  });
  await rm(workspace, { recursive: true, force: true, maxRetries: 2 }).catch(() => undefined);
  if (exitCode !== 0) throw new Error(`opencode run failed with exit code ${exitCode}. ${stderr}`.trim());
  const text = extractRunText(stdout);
  if (text.length === 0) throw new Error(`opencode run returned no text. ${stderr}`.trim());
  return text;
}

function extractRunText(stdout: string): string {
  // `opencode run --format json` emits one JSON object per line. Text parts
  // look like {"type":"text","part":{"text":"..."}}. Fall back to raw output.
  const parts: string[] = [];
  for (const line of stdout.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed.startsWith("{")) {
      if (trimmed.length > 0) parts.push(trimmed);
      continue;
    }
    try {
      const value: unknown = JSON.parse(trimmed);
      if (value !== null && typeof value === "object") {
        const record = value as Json;
        const part = record["part"];
        const partText = part !== null && typeof part === "object" ? (part as Json)["text"] : undefined;
        const text = record["text"] ?? partText;
        if (typeof text === "string") parts.push(text);
      }
    } catch {
      parts.push(trimmed);
    }
  }
  return parts.join("").trim();
}
