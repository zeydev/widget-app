// Sill studio server. Node only.
//
// Serves the studio page, transpiles the language modules for the browser,
// and streams generation events as server-sent events. Run with:
//
//   npm run studio
//
// Browser code cannot run TypeScript, so the language modules are served with
// stripTypeScriptTypes from node:module. Import paths already end in .ts, so
// the same source runs in Node, Deno, and the browser without a build step.

import { createServer } from "node:http";
import type { IncomingMessage, Server as HttpServer, ServerResponse } from "node:http";
import { mkdir, readFile, stat, writeFile } from "node:fs/promises";
import { stripTypeScriptTypes } from "node:module";
import { dirname, resolve, sep } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { withoutArt } from "../ai/art.ts";
import { generateWithPen, withoutPen, type PenDrawn, type PenJob } from "../ai/pen.ts";
import { literalCard } from "../ai/invented.ts";
import { plainFailure, sizeEdit } from "../ai/generate.ts";
import { MAX_QUESTIONS, parseAnswers, wantsSample, parseEarlier, parseSupports, withAnswers, withPicture, type Question } from "../ai/ask.ts";
import { knownTimeZone, sampleIssues } from "../ai/live-data.ts";
import type { GenerateEvent, Mode, Provider, ReviewImage, Size } from "../ai/generate.ts";
import { createOpencodeCliProvider, DEFAULT_MODEL } from "../ai/providers/opencode-cli.ts";
import { createProviderForSelector, liveModelGroups } from "../ai/providers/index.ts";
import { keepEvent, type KeptEvent } from "../ai/kept-events.ts";
import { MAX_RENDER_BODY_BYTES, parsePenDrawn, parseRenderAnswer } from "../ai/render-images.ts";
import type { createConnectorBridge } from "./connectors.ts";
import { validate as checkDesign } from "../lang/validator.ts";
import type { ValidationResult } from "../lang/validator.ts";
import { WIDGET_SIZES, isWidgetSize } from "../lang/types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(here, "..");
const DEFAULT_PORT = 5178;
const HOST = "127.0.0.1";
const MAX_BODY_BYTES = 2 * 1024 * 1024;
const MAX_PROMPT = 2000;
const MAX_MODEL = 200;

const SIZE_ORDER: readonly Size[] = WIDGET_SIZES;

// Personal bridge limits. The app posts rendered PNGs back for vision
// revision and judging, so the body cap is larger than the studio's.
const MAX_BRIDGE_BODY_BYTES = MAX_RENDER_BODY_BYTES;
const RENDER_TIMEOUT_MS = 120_000;

export type StudioRenderImage = ReviewImage;

type RenderPending = {
  design: unknown;
  sizes: Size[];
  /** The pictures, and the whole answer when it was a drawing. */
  resolve: (images: StudioRenderImage[], answer?: unknown) => void;
  timer: ReturnType<typeof setTimeout>;
};

type BridgeOptions = {
  token?: string;
  host?: string;
  vision?: boolean;
  visionRounds?: number;
  judgeRounds?: number;
  renderTimeoutMs?: number;
  /** Connector routes and the data step; absent when not configured. */
  connectors?: ReturnType<typeof createConnectorBridge>;
};

// Browser modules the studio may load. Everything here is pure logic and runs
// without Node built-ins.
const MODULE_FILES = new Set([
  "lang/render.ts",
  "lang/chart.ts",
  "lang/art.ts",
  "lang/fonts.ts",
  "lang/expr.ts",
  "lang/context.ts",
  "lang/symbols.ts",
  "lang/checker.ts",
  "lang/policy.ts",
  "lang/validator.ts",
  "lang/widgetkit.ts",
  "lang/layout.ts",
  "lang/glyphs.ts",
  "lang/limits.ts",
  "lang/types.ts",
  "ai/partial-json.ts",
]);

// Static files the studio may serve. server.ts itself stays off the wire.
const STATIC_FILES = new Set([
  "studio/index.html",
  "studio/app.js",
  "studio/styles.css",
]);

type CachedModule = { mtimeMs: number; code: string };

export type StudioOptions = {
  // A fixed provider. Tests pass this so no opencode process starts.
  provider?: Provider;
  // A factory used instead of the opencode CLI. Called once per request.
  createProvider?: (model: string) => Provider | Promise<Provider>;
  root?: string;
  outDir?: string;
  defaultModel?: string;
  /** Personal bridge settings. Absent means the studio page only. */
  bridge?: BridgeOptions;
};

export type StudioHandle = {
  url: string;
  port: number;
};

export type StudioServer = {
  server: HttpServer;
  listen: (port?: number) => Promise<StudioHandle>;
  close: () => Promise<void>;
};

type ParsedRequest = {
  /** Set when the phone can come back for this build. */
  buildID?: string;
  mode: Mode;
  prompt: string;
  sizes: Size[];
  current?: unknown;
  earlier?: string[];
  model: string;
  timeZone?: string;
  canAsk?: boolean;
  sample?: boolean;
  supports: ReturnType<typeof parseSupports>;
};

function messageOf(error: unknown): string {
  return error instanceof Error ? error.message : String(error);
}

function isObject(value: unknown): value is { [key: string]: unknown } {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function contentType(path: string): string {
  if (path.endsWith(".html")) return "text/html; charset=utf-8";
  if (path.endsWith(".js") || path.endsWith(".ts")) return "text/javascript; charset=utf-8";
  if (path.endsWith(".css")) return "text/css; charset=utf-8";
  if (path.endsWith(".json")) return "application/json; charset=utf-8";
  if (path.endsWith(".svg")) return "image/svg+xml";
  return "application/octet-stream";
}

function safeHeader(res: ServerResponse, type: string): void {
  res.setHeader("Content-Type", type);
  res.setHeader("Cache-Control", "no-store");
  res.setHeader("X-Content-Type-Options", "nosniff");
}

function sendText(res: ServerResponse, status: number, body: string, type = "text/plain; charset=utf-8"): void {
  if (res.writableEnded || res.destroyed) return;
  res.writeHead(status, {
    "Content-Type": type,
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
  });
  res.end(body);
}

function sendJson(res: ServerResponse, status: number, value: unknown): void {
  sendText(res, status, JSON.stringify(value), "application/json; charset=utf-8");
}

async function readBody(req: IncomingMessage): Promise<string> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of req) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    size += buffer.length;
    if (size > MAX_BODY_BYTES) throw new Error("The request body is too large.");
    chunks.push(buffer);
  }
  return Buffer.concat(chunks).toString("utf8");
}

// Maps a URL path to a repository-relative file, or null when the path is
// outside the studio, lang, and ai folders or tries to climb out of them.
function resolvePath(root: string, urlPath: string): { rel: string; absolute: string } | null {
  let decoded: string;
  try {
    decoded = decodeURIComponent(urlPath);
  } catch {
    return null;
  }
  if (decoded.includes("\0")) return null;
  const clean = decoded.replace(/\\/g, "/").replace(/^\/+/, "");
  const segments = clean.split("/");
  if (segments.some((segment) => segment === ".." || segment === ".")) return null;
  const rel = segments.filter((segment) => segment.length > 0).join("/");
  if (rel.length === 0) return null;
  if (!(rel.startsWith("lang/") || rel.startsWith("ai/") || rel.startsWith("studio/"))) return null;
  const absolute = resolve(root, rel);
  if (absolute !== root && !absolute.startsWith(root + sep)) return null;
  return { rel, absolute };
}

function parseRequest(body: unknown, defaultModel: string): ParsedRequest {
  if (!isObject(body)) throw new Error("The request body must be a JSON object.");
  const mode = body["mode"];
  if (mode !== "create" && mode !== "edit") throw new Error('mode must be "create" or "edit".');

  const rawPrompt = body["prompt"];
  if (typeof rawPrompt !== "string" || rawPrompt.trim().length === 0) {
    throw new Error("The prompt is empty.");
  }
  if (rawPrompt.trim().length > MAX_PROMPT) throw new Error(`The prompt is longer than ${MAX_PROMPT} characters.`);
  const supports = parseSupports(body["supports"], body["onboardingPreview"] === true);
  const answers = parseAnswers(body["answers"], supports.noConnectors);
  const prompt = withPicture(withAnswers(rawPrompt.trim(), answers), body["picture"]);
  const canAsk = body["canAsk"] === true && answers.length < MAX_QUESTIONS;

  const rawSizes = body["sizes"];
  if (!Array.isArray(rawSizes) || rawSizes.length === 0) {
    throw new Error("Pick at least one size.");
  }
  const picked = new Set<Size>();
  for (const raw of rawSizes) {
    if (!isWidgetSize(raw)) {
      throw new Error(`Unknown size "${String(raw)}".`);
    }
    picked.add(raw);
  }
  const sizes = SIZE_ORDER.filter((size) => picked.has(size));

  const rawModel = body["model"];
  let model = defaultModel;
  if (rawModel !== undefined) {
    if (typeof rawModel !== "string" || rawModel.trim().length === 0) {
      throw new Error("The model must be a non-empty string.");
    }
    model = rawModel.trim();
    if (model.length > MAX_MODEL) throw new Error(`The model name is longer than ${MAX_MODEL} characters.`);
  }

  if (mode === "edit") {
    const current = body["current"];
    if (!isObject(current)) throw new Error("An edit request needs the current design.");
    return { mode, prompt, sizes, current, earlier: parseEarlier(body["earlier"]), model, timeZone: knownTimeZone(body["timeZone"]), canAsk, ...(wantsSample(answers) ? { sample: true } : {}), supports };
  }
  return { mode, prompt, sizes, model, timeZone: knownTimeZone(body["timeZone"]), canAsk, ...(wantsSample(answers) ? { sample: true } : {}), supports };
}

function timestampName(date: Date): string {
  return date.toISOString().replace(/[:.]/g, "-");
}

type SessionRecord = {
  createdAt: string;
  prompt: string;
  mode: Mode;
  model: string;
  sizes: Size[];
  attempts: number;
  ok: boolean;
  design: unknown;
  check: ValidationResult | undefined;
  error: string | undefined;
  timings: { firstDeltaMs: number | null; totalMs: number };
  /** What happened when, so a slow build can be explained. */
  log?: string[];
  /** The question Sill ended with, when it was not sure. */
  asked?: Question;
  variantRequested?: string | null;
  variantObserved?: string | null;
  providerIDObserved?: string | null;
  modelIDObserved?: string | null;
};

export function createStudioServer(options: StudioOptions = {}): StudioServer {
  const root = options.root ?? ROOT;
  const outDir = options.outDir ?? resolve(root, "out", "studio");
  const defaultModel = options.defaultModel ?? process.env["SILL_MODEL"] ?? DEFAULT_MODEL;
  const fixedProvider = options.provider;
  const moduleCache = new Map<string, CachedModule>();
  const providers = new Map<string, Provider>();
  const bridge = options.bridge;
  const renderTimeoutMs = bridge?.renderTimeoutMs ?? RENDER_TIMEOUT_MS;
  let renderCounter = 0;
  const renderPending = new Map<string, RenderPending>();

  const saving = new Set<Promise<string>>();
  let busy = false;
  let closed = false;
  let active: AbortController | null = null;
  /** The newest builds by id, for a phone that left and comes back. Stands in for Sill's database. */
  const keptBuilds = new Map<string, { waiting: boolean; events: KeptEvent[]; stop: () => void }>();

  async function providerFor(model: string): Promise<Provider> {
    if (fixedProvider !== undefined) return fixedProvider;
    if (options.createProvider !== undefined) return options.createProvider(model);
    const existing = providers.get(model);
    if (existing !== undefined) return existing;
    // Prefixed selectors (proxy:, claude:, codex:) route through the multi-CLI
    // selector. Plain ids keep the historical OpenCode path.
    const created = model.includes(":")
      ? createProviderForSelector(model)
      : createOpencodeCliProvider({ model });
    providers.set(model, created);
    return created;
  }

  async function loadModule(rel: string): Promise<string> {
    const absolute = resolve(root, rel);
    const info = await stat(absolute);
    const cached = moduleCache.get(rel);
    if (cached !== undefined && cached.mtimeMs === info.mtimeMs) return cached.code;
    const source = await readFile(absolute, "utf8");
    let code: string;
    try {
      code = stripTypeScriptTypes(source, { mode: "strip" });
    } catch (error) {
      throw new Error(`Could not transpile ${rel}: ${messageOf(error)}`);
    }
    moduleCache.set(rel, { mtimeMs: info.mtimeMs, code });
    return code;
  }

  async function serveFile(res: ServerResponse, rel: string): Promise<void> {
    if (rel.endsWith(".ts")) {
      if (!MODULE_FILES.has(rel)) {
        sendJson(res, 404, { error: `No module at ${rel}.` });
        return;
      }
      const code = await loadModule(rel);
      safeHeader(res, contentType(rel));
      res.writeHead(200);
      res.end(code);
      return;
    }
    if (!STATIC_FILES.has(rel)) {
      sendJson(res, 404, { error: `No file at ${rel}.` });
      return;
    }
    const body = await readFile(resolve(root, rel), "utf8");
    safeHeader(res, contentType(rel));
    res.writeHead(200);
    res.end(body);
  }

  async function examples(): Promise<unknown[]> {
    const raw = await readFile(resolve(root, "lang", "examples", "index.json"), "utf8");
    const index: unknown = JSON.parse(raw);
    if (!Array.isArray(index)) return [];
    const out: unknown[] = [];
    for (const entry of index) {
      if (!isObject(entry)) continue;
      const file = entry["file"];
      if (typeof file !== "string" || !/^[A-Za-z0-9._-]+\.json$/.test(file) || file.includes("..")) continue;
      const designRaw = await readFile(resolve(root, "lang", "examples", file), "utf8");
      out.push({ ...entry, design: JSON.parse(designRaw) as unknown });
    }
    return out;
  }

  function sendEvent(res: ServerResponse, event: GenerateEvent): void {
    if (res.writableEnded || res.destroyed) return;
    res.write(`data: ${JSON.stringify(event)}\n\n`);
  }

  function sendRawEvent(res: ServerResponse, payload: unknown): void {
    if (res.writableEnded || res.destroyed) return;
    res.write(`data: ${JSON.stringify(payload)}\n\n`);
  }

  // Personal bridge render-back: ask the app to render a design, then wait
  // for its PNGs. One pending render at a time because generation is
  // single-flight. Any failure (timeout, wrong token, closed socket)
  // resolves empty, and generate.ts then falls back to the latest valid
  // design. The bridge never trusts pixels for a design the checker has
  // not accepted, so a stale or forged id cannot steer the pipeline.
  function renderForBridge(
    res: ServerResponse,
    design: unknown,
    sizes: Size[],
    now: Date,
    web?: Record<string, unknown>,
    moment = false,
  ): Promise<StudioRenderImage[]> {
    if (bridge === undefined) return Promise.resolve([]);
    // A moment is a frozen copy of a design that passed, so only its errors count.
    const checked = checkDesign(design, { now, web });
    if (moment ? !checked.ok : checked.findings.some((finding) => finding.action !== "advisory")) return Promise.resolve([]);
    const id = `r${++renderCounter}-${Date.now().toString(36)}`;
    return new Promise<StudioRenderImage[]>((resolve) => {
      const timer = setTimeout(() => {
        if (renderPending.delete(id)) resolve([]);
      }, renderTimeoutMs);
      renderPending.set(id, { design, sizes, resolve, timer });
      sendRawEvent(res, { type: "render-request", id, design, sizes, web });
    });
  }

  /** Runs and measures a drawing in the app. The code never runs on this PC. */
  function drawForBridge(res: ServerResponse, job: PenJob): Promise<PenDrawn | null> {
    const id = `p${++renderCounter}-${Date.now().toString(36)}`;
    return new Promise((resolve) => {
      const timer = setTimeout(() => {
        if (renderPending.delete(id)) resolve(null);
      }, renderTimeoutMs * 2);
      renderPending.set(id, { design: null, sizes: [job.size], resolve: (_, answer) => resolve(parsePenDrawn(answer)), timer });
      sendRawEvent(res, { type: "pen-request", id, pen: job });
    });
  }

  function handleRenderBack(req: IncomingMessage, res: ServerResponse): void {
    if (bridge?.token === undefined || bridge.token.length === 0) {
      sendJson(res, 404, { error: "Not found." });
      return;
    }
    if (req.headers["authorization"] !== `Bearer ${bridge.token}`) {
      sendJson(res, 401, { error: "unauthorized" });
      return;
    }
    void (async () => {
      let raw: string;
      try {
        const chunks: Buffer[] = [];
        let size = 0;
        for await (const chunk of req) {
          const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
          size += buffer.length;
          if (size > MAX_BRIDGE_BODY_BYTES) {
            sendJson(res, 413, { error: "The request body is too large." });
            return;
          }
          chunks.push(buffer);
        }
        raw = Buffer.concat(chunks).toString("utf8");
      } catch {
        sendJson(res, 400, { error: "Could not read the body." });
        return;
      }
      let body: unknown;
      try {
        body = JSON.parse(raw) as unknown;
      } catch {
        sendJson(res, 400, { error: "The body is not JSON." });
        return;
      }
      if (!isObject(body)) {
        sendJson(res, 400, { error: "The body must be a JSON object." });
        return;
      }
      const id = body["id"];
      if (typeof id !== "string" || id.length === 0) {
        sendJson(res, 400, { error: "The body needs a render id." });
        return;
      }
      const images = parseRenderAnswer(body);
      if (images === null) {
        sendJson(res, 400, { error: "The images are invalid." });
        return;
      }
      const pending = renderPending.get(id);
      if (pending === undefined) {
        sendJson(res, 404, { error: "No render is pending." });
        return;
      }
      renderPending.delete(id);
      clearTimeout(pending.timer);
      pending.resolve(Array.isArray(images) ? images : images.images, images);
      sendJson(res, 200, { ok: true });
    })();
  }

  /** The same two calls Sill's database answers: read_build and end_build. */
  async function handleKeptBuild(req: IncomingMessage, res: ServerResponse, isEnd: boolean): Promise<void> {
    if (!bridge?.token) return sendJson(res, 404, { error: "Not found." });
    if (req.headers["authorization"] !== `Bearer ${bridge.token}`) return sendJson(res, 401, { error: "unauthorized" });
    let body: unknown;
    try {
      body = JSON.parse(await readBody(req));
    } catch {
      return sendJson(res, 400, { error: "The body is not JSON." });
    }
    const id = isObject(body) && typeof body["p_build"] === "string" ? body["p_build"].toLowerCase() : "";
    const build = keptBuilds.get(id);
    if (!isEnd) return sendJson(res, 200, build === undefined ? null : { waiting: build.waiting, events: build.waiting ? [] : build.events });
    keptBuilds.delete(id);
    if (isObject(body) && body["p_stop"] === true && build?.waiting) build.stop();
    sendJson(res, 200, null);
  }

  async function saveSession(record: SessionRecord): Promise<string> {
    await mkdir(outDir, { recursive: true });
    const path = resolve(outDir, `${timestampName(new Date(record.createdAt))}.json`);
    await writeFile(path, JSON.stringify(record, null, 2) + "\n", "utf8");
    return path;
  }

  async function handleGenerate(req: IncomingMessage, res: ServerResponse): Promise<void> {
    if (bridge && (!bridge.token || req.headers.authorization !== `Bearer ${bridge.token}`)) {
      sendJson(res, 401, { error: "unauthorized" });
      return;
    }
    let parsed: ParsedRequest;
    try {
      const raw = await readBody(req);
      const body: unknown = raw.length === 0 ? undefined : JSON.parse(raw);
      parsed = parseRequest(body, defaultModel);
      const id = (body as { buildID?: unknown }).buildID;
      if (bridge?.token && typeof id === "string" && /^[0-9a-f-]{36}$/i.test(id)) parsed.buildID = id.toLowerCase();
    } catch (error) {
      sendJson(res, 400, { error: messageOf(error) });
      return;
    }

    // Check and set before any await, so two requests cannot both pass.
    if (busy) {
      sendJson(res, 409, {
        error: "A generation is already running. Wait for it to finish, then send again.",
      });
      return;
    }
    busy = true;

    const controller = new AbortController();
    active = controller;
    const startedAt = new Date();
    const startedMs = Date.now();
    let firstDeltaMs: number | null = null;
    let lastCheck: ValidationResult | undefined;
    const log: string[] = [];
    let settled = false;
    let sentValues = "";
    /** The phone hung up. A kept build goes on for it, any other one ends. */
    let gone = false;
    const kept: KeptEvent[] = [];
    if (parsed.buildID !== undefined) {
      for (const old of [...keptBuilds.keys()].slice(0, -19)) keptBuilds.delete(old);
      keptBuilds.set(parsed.buildID, { waiting: true, events: kept, stop: () => controller.abort() });
    }
    const keep = (event: unknown): void => {
      const item = event as KeptEvent;
      if (item.type === "done" || item.type === "error" || item.type === "ask") kept.push(item);
      else keepEvent(kept, item);
    };
    let asked: Question | undefined;

    res.on("close", () => {
      if (!settled) {
        gone = true;
        if (parsed.buildID === undefined) controller.abort();
        for (const [id, pending] of renderPending) {
          clearTimeout(pending.timer);
          renderPending.delete(id);
          pending.resolve([]);
        }
      }
    });
    res.on("error", () => {
      if (!settled && parsed.buildID === undefined) controller.abort();
    });

    res.writeHead(200, {
      "Content-Type": "text/event-stream; charset=utf-8",
      "Cache-Control": "no-store",
      Connection: "keep-alive",
      "X-Accel-Buffering": "no",
      "X-Content-Type-Options": "nosniff",
    });
    res.write(": sill studio stream\n\n");
    res.socket?.setNoDelay(true);

    let result: Awaited<ReturnType<typeof generateWithPen>> | undefined;
    let capturedRunInfo: { variantRequested: string | null; variantObserved: string | null; providerIDObserved: string | null; modelIDObserved: string | null } | undefined;
    try {
      const provider = await providerFor(parsed.model);
      // Connector routes also verify their own token.
      const connectors = bridge?.connectors;
      const card = literalCard(parsed);
      const data = !parsed.sample && !card && connectors !== undefined && connectors.authorized(req) && !sizeEdit({ ...parsed, extraLarge: parsed.supports.extraLarge })
        ? await connectors.dataStep({
          prompt: parsed.prompt,
          current: withoutPen(withoutArt(parsed.current)),
          earlier: parsed.earlier,
          timeZone: parsed.timeZone,
          canAsk: parsed.canAsk,
          connectorCards: parsed.supports.connectorCards,
          noConnectors: parsed.supports.noConnectors,
          pictures: parsed.supports.pictures,
          drawings: parsed.supports.art,
          pen: parsed.supports.pen,
          sizes: parsed.sizes,
          signal: controller.signal,
          onEvent: (event) => { keep(event); sendRawEvent(res, event); },
        })
        : undefined;
      const vision = provider.supportsImages !== false && bridge !== undefined && bridge.vision !== false;
      asked = data?.ask;
      if (asked) { keep({ type: "ask", ...asked }); sendEvent(res, { type: "ask", ...asked }); }
      result = asked ? { design: undefined, attempts: 0, ok: true } : await generateWithPen({
        provider,
        combined: !parsed.sample,
        thinker: /#(max|xhigh)$/.test(parsed.model) ? await providerFor(parsed.model.replace(/#\w+$/, "#high")).catch(() => provider) : provider,
        drawPen: !parsed.sample && !card && vision && parsed.supports.pen ? async (job) => {
          // Only the phone can draw. Once it left, the ordinary layout is the widget.
          if (gone) return null;
          const asked = Date.now(), drawn = await drawForBridge(res, job);
          const faults = drawn?.draws.flatMap((draw) => draw.error ?? draw.facts) ?? [];
          log.push(`${((asked - startedMs) / 1000).toFixed(1)}s ${job.size} drawn on the phone in ${((Date.now() - asked) / 1000).toFixed(1)}s: ${drawn === null ? "no answer" : drawn.error ?? `${faults.length} faults ${faults.join(" | ").slice(0, 400)}`}`);
          return drawn;
        } : undefined,
        art: !parsed.sample && !card && parsed.supports.art,
        planner: /#\w+$/.test(parsed.model) ? await providerFor(parsed.model.replace(/#\w+$/, "#low")).catch(() => provider) : provider,
        mode: parsed.mode,
        prompt: parsed.prompt,
        sizes: parsed.sizes,
        current: parsed.current,
        context: card?.context ?? data?.context,
        extraCheck: parsed.sample ? sampleIssues : card?.check ?? data?.check,
        fonts: parsed.supports.fonts,
        fineCharts: parsed.supports.fineCharts,
        extraLarge: parsed.supports.extraLarge,
        liveValues: data?.values,
        signal: controller.signal,
        now: startedAt,
        timeZone: parsed.timeZone,
        visionRevise: vision,
        visionRounds: bridge?.visionRounds ?? 1,
        judgeSelect: vision,
        judgeRounds: bridge?.judgeRounds ?? 1,
        renderForReview: vision
          ? async (design, sizes, moment) => gone ? [] : await renderForBridge(res, design, sizes, startedAt, data?.values(design), moment !== undefined)
          : undefined,
        onEvent: (event) => {
          if (event.type === "delta" && firstDeltaMs === null) {
            firstDeltaMs = Date.now() - startedMs;
          }
          if (event.type === "checked") lastCheck = event.result;
          if (event.type !== "delta" && event.type !== "partial" && event.type !== "done") {
            const why = event.type === "repair" ? ": " + event.errors.map((e) => `${e.code} ${e.message}`).join(" | ").slice(0, 600) : "";
            log.push(`${((Date.now() - startedMs) / 1000).toFixed(1)}s ${event.type}${why}`);
          }
          keep(event);
          sendEvent(res, event);
          // The draft shows real values as soon as it maps them.
          if (event.type === "partial") {
            const web = JSON.stringify(data?.values(event.design));
            if (web !== undefined && web !== "{}" && web !== sentValues) {
              sentValues = web;
              keep({ type: "values", web: JSON.parse(web) });
              sendRawEvent(res, { type: "values", web: JSON.parse(web) });
            }
          }
        },
      });
      if (result.ok && !asked && data !== undefined) await data.finalize(result.design).catch(() => {});
      const infoFn = (provider as { lastRunInfo?: unknown }).lastRunInfo;
      if (typeof infoFn === "function") {
        capturedRunInfo = (infoFn as () => typeof capturedRunInfo).call(provider);
      }
    } catch (error) {
      const message = messageOf(error);
      keep({ type: "error", message: plainFailure(message) });
      sendEvent(res, { type: "error", message: plainFailure(message) });
      result = { design: undefined, attempts: 0, ok: false, error: message };
    } finally {
      settled = true;
      const done = parsed.buildID === undefined ? undefined : keptBuilds.get(parsed.buildID);
      if (done) done.waiting = false;
      active = null;
      busy = false;
    }

    if (controller.signal.aborted || closed || result === undefined) {
      if (!res.writableEnded) res.end();
      return;
    }

    const runInfo = capturedRunInfo;
    const record: SessionRecord = {
      createdAt: startedAt.toISOString(),
      prompt: parsed.prompt,
      mode: parsed.mode,
      model: parsed.model,
      variantRequested: runInfo?.variantRequested ?? null,
      variantObserved: runInfo?.variantObserved ?? null,
      providerIDObserved: runInfo?.providerIDObserved ?? null,
      modelIDObserved: runInfo?.modelIDObserved ?? null,
      sizes: parsed.sizes,
      attempts: result.attempts,
      ok: result.ok,
      design: result.design ?? null,
      check: result.check ?? lastCheck,
      error: result.error,
      timings: { firstDeltaMs, totalMs: Date.now() - startedMs },
      log,
      asked,
    };
    const pending = saveSession(record);
    saving.add(pending);
    try {
      const path = await pending;
      console.log(`saved ${path}`);
    } catch (error) {
      console.error(`could not save the session: ${messageOf(error)}`);
    } finally {
      saving.delete(pending);
    }
    if (!res.writableEnded) res.end();
  }

  async function handle(req: IncomingMessage, res: ServerResponse): Promise<void> {
    const url = new URL(req.url ?? "/", `http://${HOST}`);
    const pathname = url.pathname;
    if (bridge?.connectors !== undefined && await bridge.connectors.handle(req, res, url)) return;

    if (req.method === "GET") {
      if (pathname === "/" || pathname === "/index.html") {
        await serveFile(res, "studio/index.html");
        return;
      }
      if (pathname === "/favicon.ico") {
        res.writeHead(204, { "Cache-Control": "no-store" });
        res.end();
        return;
      }
      if (pathname === "/api/config") {
        sendJson(res, 200, {
          model: defaultModel,
          requiresBridgeToken: bridge !== undefined,
          sizes: SIZE_ORDER,
          groups: (await liveModelGroups()).map((group) => {
            const bare = (model: string) => model.split("#")[0];
            return {
              kind: group.kind,
              label: group.label,
              // Bare full selectors (no `#effort`): the effort picker
              // composes `kind:model#effort` from the descriptors below.
              models: group.models.map((model) => `${group.kind}:${bare(model)}`),
              optionDescriptors: Object.fromEntries(
                Object.entries(group.optionDescriptors ?? {}).map(([model, descriptors]) => [
                  `${group.kind}:${bare(model)}`,
                  descriptors,
                ]),
              ),
            };
          }),
        });
        return;
      }
      if (pathname === "/api/examples") {
        try {
          const list = await examples();
          sendJson(res, 200, list);
        } catch (error) {
          sendJson(res, 500, { error: messageOf(error) });
        }
        return;
      }
      const target = resolvePath(root, pathname);
      if (target === null) {
        sendJson(res, 404, { error: "Not found." });
        return;
      }
      try {
        await serveFile(res, target.rel);
      } catch (error) {
        if ((error as { code?: string }).code === "ENOENT") {
          sendJson(res, 404, { error: "Not found." });
          return;
        }
        throw error;
      }
      return;
    }

    if (pathname === "/api/generate") {
      if (req.method !== "POST") {
        sendJson(res, 405, { error: "Use POST for /api/generate." });
        return;
      }
      await handleGenerate(req, res);
      return;
    }

    if ((pathname === "/api/read_build" || pathname === "/api/end_build") && req.method === "POST") {
      await handleKeptBuild(req, res, pathname === "/api/end_build");
      return;
    }

    if (pathname === "/api/render-back" && req.method === "POST") {
      handleRenderBack(req, res);
      return;
    }

    sendJson(res, 404, { error: "Not found." });
  }

  const server = createServer((req, res) => {
    void handle(req, res).catch((error) => {
      console.error(messageOf(error));
      if (!res.headersSent) sendJson(res, 500, { error: messageOf(error) });
      else if (!res.writableEnded) res.end();
    });
  });

  function listen(port = DEFAULT_PORT): Promise<StudioHandle> {
    const host = bridge?.host ?? HOST;
    return new Promise((resolveListen, reject) => {
      const onError = (error: Error): void => reject(error);
      server.once("error", onError);
      server.listen(port, host, () => {
        server.removeListener("error", onError);
        const address = server.address();
        if (address === null || typeof address === "string") {
          reject(new Error("The studio server did not bind to a port."));
          return;
        }
        resolveListen({ port: address.port, url: `http://${host}:${address.port}` });
      });
    });
  }

  async function close(): Promise<void> {
    if (closed) return;
    closed = true;
    for (const [id, pending] of renderPending) {
      renderPending.delete(id);
      clearTimeout(pending.timer);
      pending.resolve([]);
    }
    renderPending.clear();
    bridge?.connectors?.stop();
    active?.abort();
    await new Promise<void>((resolveClose) => {
      server.close(() => resolveClose());
      server.closeAllConnections();
    });
    // A client may close as soon as it receives done, before the write completes.
    await Promise.allSettled(saving);
    const disposals: Promise<void>[] = [];
    for (const provider of providers.values()) {
      const dispose = (provider as { dispose?: () => Promise<void> }).dispose;
      if (typeof dispose === "function") disposals.push(dispose.call(provider));
    }
    await Promise.all(disposals);
  }

  return { server, listen, close };
}

const invoked = process.argv[1] !== undefined && import.meta.url === pathToFileURL(process.argv[1]).href;
if (invoked) {
  const bridgeMode = process.argv.includes("--bridge");
  const { randomBytes: bridgeRandomBytes } = await import("node:crypto");
  const token = process.env["SILL_BRIDGE_TOKEN"] ?? (bridgeMode ? bridgeRandomBytes(18).toString("base64url") : "");
  const host = process.env["SILL_BRIDGE_HOST"] ?? (bridgeMode ? "0.0.0.0" : HOST);
  const { bridgeDefaultModel } = await import("../ai/providers/index.ts");
  const port = Number(process.env["SILL_STUDIO_PORT"] ?? DEFAULT_PORT);
  let connectors: ReturnType<typeof createConnectorBridge> | undefined;
  if (bridgeMode) {
    const { createConnectorBridge } = await import("./connectors.ts");
    const { createMuseProvider, MUSE_MODEL, withFallback } = await import("../ai/providers/muse.ts");
    const { proxyBaseURL, PROXY_SEARCH_MODEL } = await import("../ai/providers/proxy.ts");
    // Search needs a model whose endpoint really searches. Through the proxy
    // that is GPT or Claude; Muse searches only on Meta's own API.
    const searcher = createMuseProvider({
      baseURL: process.env["SILL_MUSE_URL"] ?? proxyBaseURL(),
      apiKey: process.env["SILL_MUSE_KEY"] ?? process.env["SILL_PROXY_KEY"],
      model: process.env["SILL_SEARCH_MODEL"] ?? (process.env["SILL_MUSE_URL"] ? process.env["SILL_MUSE_MODEL"] ?? MUSE_MODEL : PROXY_SEARCH_MODEL),
      effort: "low",
      timeoutMs: 90_000,
    });
    connectors = createConnectorBridge({
      token,
      search: (query, signal) => searcher.search(query, signal),
      // The data step: the Muse API in production settings, the local proxy
      // (same Responses format) by default for testing.
      // The search model steps in when Muse is out of quota.
      toolModel: withFallback(createMuseProvider({
        baseURL: process.env["SILL_MUSE_URL"] ?? proxyBaseURL(),
        apiKey: process.env["SILL_MUSE_KEY"] ?? process.env["SILL_PROXY_KEY"],
        model: process.env["SILL_MUSE_MODEL"] ?? MUSE_MODEL,
        effort: process.env["SILL_MUSE_DATA_EFFORT"] ?? "low",
      }), searcher),
      sourceBase: process.env["SILL_SOURCE_BASE_URL"],
      httpsRedirect: process.env["SILL_OAUTH_HTTPS_REDIRECT"],
      loopbackRedirect: `http://127.0.0.1:${port}/api/connectors/callback`,
    });
    connectors.startRefreshLoop();
  }
  const studio = createStudioServer({
    defaultModel: bridgeMode ? bridgeDefaultModel() : undefined,
    bridge: bridgeMode
      ? {
          token,
          host,
          vision: process.env["SILL_BRIDGE_VISION"] !== "0",
          visionRounds: 1,
          judgeRounds: 1,
          connectors,
        }
      : undefined,
  });
  if (!Number.isFinite(port) || port <= 0) {
    console.error("SILL_STUDIO_PORT must be a positive number.");
    process.exitCode = 1;
  } else {
    try {
      const handle = await studio.listen(port);
      console.log(`Sill studio at ${handle.url}`);
      if (bridgeMode) {
        console.log("Personal bridge: the debug app posts renders to /api/render-back.");
        // A code that was given is known already, so it stays out of logs.
        if (process.env["SILL_BRIDGE_TOKEN"]) console.log("Bridge token: the one in SILL_BRIDGE_TOKEN.");
        else console.log(`Bridge token: ${token}\nSet SILL_GENERATION_TOKEN to this value in Config.xcconfig.`);
      }
      console.log("One generation at a time. Press Ctrl+C to stop.");
      let stopping = false;
      const stop = (): void => {
        if (stopping) return;
        stopping = true;
        void studio.close().then(() => {
          process.exit(0);
        });
      };
      process.on("SIGINT", stop);
      process.on("SIGTERM", stop);
    } catch (error) {
      console.error(`Could not start the studio on ${HOST}:${port}: ${messageOf(error)}`);
      process.exitCode = 1;
    }
  }
}
