// Shared request handler for generate-widget and edit-widget.
//
// Both functions run the same pipeline: POST + user JWT, validate the body at
// the trust boundary, verify Sill Pro, pick a provider, consume one credit, stream SSE events
// from ai/generate.ts, refund a credit when generation fails before any model
// output, and mark the usage row. Prompts and designs are user content, so
// they are never logged.

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { withoutArt } from "../../../ai/art.ts";
import { generateWithPen, withoutPen } from "../../../ai/pen.ts";
import { sizeEdit } from "../../../ai/generate.ts";
import type { GenerateEvent, Mode, Provider, Size } from "../../../ai/generate.ts";
import { check } from "../../../lang/checker.ts";
import { WIDGET_SIZES, isWidgetSize } from "../../../lang/types.ts";
import { json, readLimited, UUID_PATTERN } from "./http.ts";
import { createKeptBuildStore, type KeptBuildStore } from "./kept-builds.ts";
import { keepEvent, type KeptEvent } from "../../../ai/kept-events.ts";
import { selectProvider } from "./providers.ts";
import { knownTimeZone, prepareLiveData, sampleIssues, type LiveData } from "../../../ai/live-data.ts";
import { MAX_QUESTIONS, parseAnswers, wantsSample, parseEarlier, parseSupports, withAnswers, withPicture } from "../../../ai/ask.ts";
import { withFallback, type MuseProvider } from "../../../ai/providers/muse.ts";
import { connectorEnv, createServerWebTools, type ConnectorEnv } from "./connector-env.ts";
import { createRenderStore, phonePen, phoneRenderer, type RenderStore, type RenderWait } from "./render-review.ts";

export type GenerationKind = "generate" | "edit";

export type Caller = { id: string };

export type CreditResult = {
  ok: boolean;
  reason: string | null;
  retryAfterSeconds: number | null;
  usageId: number | null;
};

/**
 * The database surface the handler needs. Tests inject a fake. The real
 * implementation wraps the service role Supabase client.
 */
export type GenerationStore = {
  authenticate(token: string): Promise<Caller | null>;
  hasActivePlan(userId: string): Promise<boolean>;
  consumeCredit(userId: string, kind: GenerationKind, preview: boolean): Promise<CreditResult>;
  refundCredit(userId: string): Promise<void>;
  markUsage(usageId: number, ok: boolean, releasePreview: boolean): Promise<void>;
  /** Where the phone's pictures arrive. Without it designs are not reviewed by eye. */
  renders?: RenderStore;
  /** Where a build waits for a phone that left. Without it a build ends when the phone hangs up. */
  builds?: KeptBuildStore;
};

export type HandlerOptions = {
  env?: (name: string) => string | undefined;
  store?: GenerationStore;
  /** undefined selects from env, null means not configured. */
  provider?: Provider | null;
  /** undefined builds from env; null turns the connector data step off. */
  connectors?: ConnectorEnv | null;
  now?: () => Date;
  /** How long to wait for the phone's pictures. Tests shorten it. */
  renderWait?: RenderWait;
  /** How often to look for Stop once the phone is away. Tests shorten it. */
  stopPollMs?: number;
  /** Overrides SILL_BUILD_SECONDS. */
  buildMs?: number;
};

type ParsedBody = { prompt: string; sizes: Size[]; current?: unknown; earlier?: string[]; timeZone?: string; canAsk: boolean; sample?: boolean; supports: ReturnType<typeof parseSupports> };

/** Whether the app that asked answers `render-request`. Older builds say nothing. */
const canRender = (supports: unknown): boolean => Array.isArray(supports) && supports.includes("renders");

type Validation =
  | { ok: true; body: ParsedBody }
  | { ok: false; response: Response };

const MAX_PROMPT = 500;
const MAX_BODY_BYTES = 256 * 1024;
// Four drawings of up to 60k characters each, plus samples and JSON escaping.
// Only the checked drawing gets extra space. Ordinary requests keep their limit.
const MAX_EDIT_BYTES = 2 * 1024 * 1024;
const SIZES: readonly Size[] = WIDGET_SIZES;
const RATE_LIMIT_FALLBACK_SECONDS = 60;
/** Supabase stops a function after 150 seconds on the free plan. Raise SILL_BUILD_SECONDS on a paid one. */
const BUILD_SECONDS = 140;
/** No new drawing round starts after this, so the answer leaves before the function is stopped. */
const PEN_BUDGET_MS = 240_000;
/** A long silent wait for the model must not look like a dead connection. */
const KEEP_ALIVE_MS = 15_000;

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function bearerToken(header: string | null): string {
  if (!header?.startsWith("Bearer ")) return "";
  return header.slice(7).trim();
}

function parseSizes(value: unknown): Size[] | null {
  if (!Array.isArray(value) || value.length < 1 || value.length > SIZES.length) return null;
  const seen = new Set<Size>();
  for (const item of value) {
    if (!isWidgetSize(item)) return null;
    if (seen.has(item)) return null;
    seen.add(item);
  }
  return SIZES.filter((size) => seen.has(size));
}

function invalid(status: number, error: string, message?: string): Validation {
  return { ok: false, response: json(status, message ? { error, message } : { error }) };
}

function validate(kind: GenerationKind, raw: unknown, now: Date): Validation {
  if (!isRecord(raw)) return invalid(400, "invalid_body", "The body must be a JSON object.");

  const rawPrompt = raw["prompt"];
  if (typeof rawPrompt !== "string" || rawPrompt.trim().length === 0 || rawPrompt.length > MAX_PROMPT) {
    return invalid(400, "invalid_prompt", `prompt must be a non-empty string of at most ${MAX_PROMPT} characters.`);
  }

  const sizes = parseSizes(raw["sizes"]);
  if (!sizes) return invalid(400, "invalid_sizes", "sizes must be 1 to 4 unique values from small, medium, large, extraLarge.");

  const timeZone = knownTimeZone(raw["timeZone"]);
  const supports = parseSupports(raw["supports"], raw["onboardingPreview"] === true);
  const answers = parseAnswers(raw["answers"], supports.noConnectors);
  const prompt = withPicture(withAnswers(rawPrompt, answers), raw["picture"]);
  const canAsk = raw["canAsk"] === true && answers.length < MAX_QUESTIONS;

  if (kind === "edit") {
    const current = raw["current"];
    if (!isRecord(current)) return invalid(400, "invalid_design", "current must be a design object.");
    const result = check(current, { now });
    if (!result.ok) return { ok: false, response: json(400, { error: "invalid_design", issues: result.errors }) };
    return { ok: true, body: { prompt, sizes, current, earlier: parseEarlier(raw["earlier"]), timeZone, canAsk, ...(wantsSample(answers) ? { sample: true } : {}), supports } };
  }

  return { ok: true, body: { prompt, sizes, timeZone, canAsk, ...(wantsSample(answers) ? { sample: true } : {}), supports } };
}

function createStoreFromEnv(env: (name: string) => string | undefined): GenerationStore | null {
  const url = env("SUPABASE_URL");
  const serviceRoleKey = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !serviceRoleKey) return null;
  const admin = createClient(url, serviceRoleKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  return createSupabaseStore(admin);
}

/** Adapts the service role client to the small store interface. */
export function createSupabaseStore(admin: SupabaseClient): GenerationStore {
  return {
    async authenticate(token) {
      const { data, error } = await admin.auth.getUser(token);
      if (error || !data?.user?.id) return null;
      return { id: data.user.id.toLowerCase() };
    },

    async hasActivePlan(userId) {
      // The webhook maps production sill_pro to premium. This view computes
      // expiry at query time even if the expiration webhook hasn't arrived.
      const { data, error } = await admin.from("user_entitlements_active")
        .select("is_active").eq("user_id", userId).eq("entitlement_id", "premium").maybeSingle();
      if (error) throw new Error("entitlement check failed");
      return data?.is_active === true;
    },

    async consumeCredit(userId, kind, preview) {
      const rpc = preview ? "reserve_onboarding_preview" : "consume_generation_credit";
      const { data, error } = await admin.rpc(rpc, {
        p_user: userId,
        p_kind: kind,
      });
      if (error) throw new Error("credit check failed");
      const row = Array.isArray(data) ? data[0] : data;
      if (!row || typeof row !== "object") throw new Error("credit check returned no row");
      const record = row as {
        ok?: unknown;
        reason?: unknown;
        retry_after_seconds?: unknown;
        usage_id?: unknown;
      };
      const usageId = typeof record.usage_id === "number"
        ? record.usage_id
        : typeof record.usage_id === "string" && record.usage_id.trim().length > 0
        ? Number(record.usage_id)
        : null;
      return {
        ok: record.ok === true,
        reason: typeof record.reason === "string" ? record.reason : null,
        retryAfterSeconds:
          typeof record.retry_after_seconds === "number" ? record.retry_after_seconds : null,
        usageId: usageId !== null && Number.isFinite(usageId) ? usageId : null,
      };
    },

    async refundCredit(userId) {
      const { error } = await admin.rpc("refund_generation_credit", { p_user: userId });
      if (error) throw new Error("refund failed");
    },

    async markUsage(usageId, ok, releasePreview) {
      const values = releasePreview ? { ok, onboarding_preview: false } : { ok };
      const { error } = await admin.from("generation_usage").update(values).eq("id", usageId);
      if (error) throw new Error("usage update failed");
    },

    renders: createRenderStore(admin),
    builds: createKeptBuildStore(admin),
  };
}

type StreamInput = {
  mode: Mode;
  kind: GenerationKind;
  prompt: string;
  sizes: Size[];
  current?: unknown;
  earlier?: string[];
  timeZone?: string;
  canAsk: boolean; sample?: boolean;
  supports: ReturnType<typeof parseSupports>;
  provider: Provider;
  /** The same model at a quicker setting. */
  thinker?: Provider;
  now: Date;
  store: GenerationStore;
  userId: string;
  preview: boolean;
  usageId: number | null;
  requestSignal: AbortSignal;
  connectors: ConnectorEnv | null;
  /** Set when this phone can draw a design for the review. */
  renders?: RenderStore;
  renderWait?: RenderWait;
  /** Set when the phone can come back for this build. */
  kept?: { id: string; store: KeptBuildStore };
  buildMs: number;
  stopPollMs: number;
};

function streamGeneration(input: StreamInput): Response {
  const encoder = new TextEncoder();
  const abort = new AbortController();
  let sawDelta = false;
  let usageMarked = false;
  let refunded = false;
  let sentValues = "";

  const markUsage = async (ok: boolean): Promise<void> => {
    if (usageMarked || input.usageId === null) return;
    usageMarked = true;
    try {
      await input.store.markUsage(input.usageId, ok, input.preview && (!ok || refunded));
    } catch {
      console.error(`[generation] usage update failed for ${input.kind}`);
    }
  };

  const refund = async (): Promise<void> => {
    if (refunded) return;
    refunded = true;
    // An onboarding reservation never debited the customer's paid balance.
    if (input.preview) return;
    try {
      await input.store.refundCredit(input.userId);
    } catch {
      console.error(`[generation] refund failed for ${input.kind}`);
    }
  };

  // The phone hung up. A kept build goes on for it, any other one ends.
  let gone = false;
  let isKept = input.kept !== undefined;
  let watcher: ReturnType<typeof setInterval> | undefined;
  const watchForStop = () => {
    if (watcher !== undefined || input.kept === undefined) return;
    const { id, store } = input.kept;
    watcher = setInterval(() => {
      store.stopped(input.userId, id).then((stopped) => { if (stopped) abort.abort(); }, () => {});
    }, input.stopPollMs);
  };
  const onClientAbort = () => {
    gone = true;
    if (!isKept) abort.abort();
    else watchForStop();
  };

  const startedMs = Date.now();
  const kept: KeptEvent[] = [];
  let draft: unknown;
  let outcome: KeptEvent | undefined;
  let saving: Promise<void> = Promise.resolve();
  /** One write at a time, so an early draft cannot land on top of the result. */
  const save = (events: KeptEvent[], isOver: boolean): Promise<void> => saving = saving.then(async () => {
    if (!isKept || input.kept === undefined || abort.signal.aborted) return;
    // A few seconds longer than the build may take, for the last write.
    const seconds = isOver ? 0 : Math.ceil((input.buildMs - (Date.now() - startedMs)) / 1000) + 8;
    for (let attempt = 1; attempt <= 2; attempt++) {
      try {
        if (!await input.kept.store.save(input.userId, input.kept.id, events, seconds)) abort.abort();
        return;
      } catch {
        if (attempt === 2) console.error(`[generation] build not kept for ${input.kind}`);
      }
    }
  });

  let controller: ReadableStreamDefaultController<Uint8Array> | undefined;
  const body = new ReadableStream<Uint8Array>({
    start(opened) { controller = opened; },
    cancel: onClientAbort,
  });

  const run = async (): Promise<void> => {
      let closed = false;

      const finish = () => {
        if (closed) return;
        closed = true;
        try {
          controller?.close();
        } catch {
          // The stream was already closed or cancelled.
        }
      };

      const write = (event: KeptEvent) => {
        if (closed || gone || abort.signal.aborted) return;
        try {
          controller?.enqueue(encoder.encode(`event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`));
        } catch {
          onClientAbort();
        }
      };

      /** The last event waits until it is stored. A phone that has it may delete the row. */
      let over = false;
      const send = (raw: GenerateEvent) => {
        if (over) return;
        const event = raw as unknown as KeptEvent;
        if (event.type === "done" || event.type === "error" || event.type === "ask") {
          outcome = event;
          return;
        }
        keepEvent(kept, event);
        write(event);
      };

      // Out of time: whatever passed the checks by now is the widget.
      const late = new AbortController();
      const timer = input.kept && setTimeout(() => late.abort(), input.buildMs);
      const work = AbortSignal.any([abort.signal, late.signal]);

      // A kept build ends at buildMs. The drawing stops a little earlier, so its best version still counts.
      const penMs = input.kept ? Math.min(PEN_BUDGET_MS, input.buildMs * 0.95) : PEN_BUDGET_MS;
      const preparation = new AbortController();
      const limit = input.renders && input.supports.pen ? setTimeout(() => preparation.abort(), penMs) : undefined;
      const prepareSignal = AbortSignal.any([work, preparation.signal]);
      const keepAlive = setInterval(() => {
        if (closed || gone || abort.signal.aborted) return;
        try {
          controller?.enqueue(encoder.encode(": working\n\n"));
        } catch {
          // The next real event notices it.
        }
      }, KEEP_ALIVE_MS);

      try {
        if (input.requestSignal.aborted) onClientAbort();
        else input.requestSignal.addEventListener("abort", onClientAbort, { once: true });
        if (input.kept) {
          const { id, store } = input.kept;
          const seconds = Math.ceil(input.buildMs / 1000) + 8;
          // Nothing kept means nothing to come back to, so hanging up ends it again.
          const opened = await store.save(input.userId, id, [], seconds).catch(() => { isKept = false; return true; });
          // Hanging up this early is Stop: there was no row yet to mark.
          if (!opened || gone) abort.abort();
        }
        if (abort.signal.aborted) {
          await markUsage(false);
          await refund();
          return;
        }

        // Live data step: only when the provider can call tools. Best effort;
        // the design continues without it. Web lookups and the check for
        // made-up facts also run when no apps can be connected.
        let live: LiveData | undefined;
        const toolModel = (input.provider as Partial<MuseProvider>).respond ? input.provider as MuseProvider : undefined;
        if (!input.sample && toolModel && !sizeEdit({ ...input, extraLarge: input.supports.extraLarge })) {
          const connectors = input.connectors;
          try {
            live = await prepareLiveData({
              // The same model again: one retry when a turn hangs or fails.
              model: withFallback(toolModel, toolModel),
              prompt: input.prompt,
              current: withoutPen(withoutArt(input.current)),
              earlier: input.earlier,
              timeZone: input.timeZone,
              canAsk: input.canAsk,
              noConnectors: input.supports.noConnectors,
              connectionLibrary: input.supports.connectorCards && connectors ? () => connectors.service.library(input.userId) : undefined,
              pictures: input.supports.pictures,
              drawings: input.supports.art,
              pen: input.supports.pen,
              sizes: input.sizes,
              connectorTools: await connectors?.service.tools(input.userId, prepareSignal).catch(() => []) ?? [],
              callConnector: (connectionId, tool, args, signal) => connectors
                ? connectors.service.call(input.userId, connectionId, tool, args, signal)
                : Promise.reject(new Error("No apps are connected.")),
              web: createServerWebTools((query, signal) => toolModel.search(query, signal)),
              sourceBase: connectors?.urls.sourceBase,
              userId: input.userId,
              saveSource: async (source) => { await connectors?.store.putSource(source); },
              readSource: async (token) => await connectors?.store.source(token),
              signal: prepareSignal,
              onEvent: (event) => send(event as unknown as GenerateEvent),
            });
          } catch {
            if (work.aborted) throw new Error("aborted");
            console.error(`[generation] live data step failed for ${input.kind}`);
          }
        }

        clearTimeout(limit);
        if (preparation.signal.aborted) throw new Error("generation deadline");

        // A question costs nothing. The answer comes back as a new request.
        if (live?.ask) {
          send({ type: "ask", ...live.ask });
          await refund();
          await markUsage(true);
          return;
        }

        const phone = input.renders && {
          store: input.renders,
          userId: input.userId,
          signal: work,
          gone: () => gone,
          send: (event: Record<string, unknown>) => send(event as unknown as GenerateEvent),
          wait: input.renderWait,
        };
        const review = phone && phoneRenderer({ ...phone, web: (design) => live?.values(design) });

        const building = generateWithPen({
          provider: input.provider,
          thinker: input.thinker,
          drawPen: !input.sample && phone && input.supports.pen ? phonePen(phone) : undefined,
          budgetMs: penMs - (Date.now() - startedMs),
          combined: !input.sample,
          art: !input.sample && input.supports.art,
          context: live?.context,
          extraCheck: input.sample ? sampleIssues : live?.check,
          fonts: input.supports.fonts,
          fineCharts: input.supports.fineCharts,
          extraLarge: input.supports.extraLarge,
          liveValues: live?.values,
          mode: input.mode,
          prompt: input.prompt,
          sizes: input.sizes,
          current: input.current,
          signal: work,
          now: input.now,
          timeZone: input.timeZone,
          visionRevise: review !== undefined,
          judgeSelect: review !== undefined,
          renderForReview: review,
          onUsable: input.kept && ((design) => {
            draft = design;
            void save([...kept, { type: "done", design, attempts: 1, ok: true }], false);
          }),
          onEvent: (event) => {
            if (event.type === "delta" && event.text.length > 0) sawDelta = true;
            send(event);
            // The draft shows real values as soon as it maps them.
            if (event.type === "partial") {
              const web = JSON.stringify(live?.values(event.design));
              if (web !== undefined && web !== "{}" && web !== sentValues) {
                sentValues = web;
                send({ type: "values", web: JSON.parse(web) } as unknown as GenerateEvent);
              }
            }
          },
        });
        const cut = new Promise<undefined>((resolve) => work.addEventListener("abort", () => resolve(undefined), { once: true }));
        building.catch(() => {});
        let result = await Promise.race([building, cut]);
        if (late.signal.aborted && !abort.signal.aborted && !result?.ok) {
          if (draft === undefined) throw new Error("out of time");
          over = true;
          outcome = { type: "done", design: draft, attempts: 1, ok: true };
          result = { design: draft, attempts: 1, ok: true };
        }
        if (result === undefined) throw new Error("aborted");

        if (result.ok && live) {
          await live.finalize(result.design).catch(() => console.error(`[generation] source save failed for ${input.kind}`));
        }
        if ((!result.ok || result.attempts === 0) && !sawDelta) await refund();
        await markUsage(result.ok);
      } catch {
        if (!sawDelta) await refund();
        await markUsage(false);
        outcome = { type: "error", message: "generation_failed" };
      } finally {
        over = true;
        clearTimeout(timer);
        clearTimeout(limit);
        clearInterval(keepAlive);
        if (outcome) {
          await save([...kept, outcome], true);
          write(outcome);
        }
        clearInterval(watcher);
        input.requestSignal.removeEventListener("abort", onClientAbort);
        finish();
      }
  };

  // Supabase keeps the function alive for this after the phone hangs up.
  const running = run();
  (globalThis as { EdgeRuntime?: { waitUntil(work: Promise<unknown>): void } }).EdgeRuntime?.waitUntil(running);

  return new Response(body, {
    status: 200,
    headers: {
      "Content-Type": "text/event-stream; charset=utf-8",
      "Cache-Control": "no-store",
    },
  });
}

/** Builds the request handler. The entry points only pass the kind. */
export function createGenerationHandler(
  kind: GenerationKind,
  options: HandlerOptions = {},
): (request: Request) => Promise<Response> {
  return async function handler(request: Request): Promise<Response> {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });

    const env = options.env ?? ((name: string) => Deno.env.get(name));
    const store = options.store ?? createStoreFromEnv(env);
    if (!store) return json(503, { error: "server_not_configured" });

    const token = bearerToken(request.headers.get("Authorization"));
    if (!token) return json(401, { error: "unauthorized" });

    let caller: Caller | null;
    try {
      caller = await store.authenticate(token);
    } catch {
      return json(503, { error: "auth_unavailable" });
    }
    if (!caller) return json(401, { error: "unauthorized" });

    let text: string | null;
    try {
      text = await readLimited(request, kind === "edit" ? MAX_EDIT_BYTES : MAX_BODY_BYTES);
    } catch {
      return json(400, { error: "invalid_body" });
    }
    if (text === null) return json(413, { error: "payload_too_large" });

    let raw: unknown;
    try {
      raw = JSON.parse(text);
    } catch {
      return json(400, { error: "invalid_json" });
    }

    if (kind === "edit" && new TextEncoder().encode(text).length > MAX_BODY_BYTES) {
      if (!isRecord(raw) || !isRecord(raw["current"]) || !isRecord(raw["current"]["pen"])) {
        return json(413, { error: "payload_too_large" });
      }
      const ordinary = JSON.stringify({ ...raw, current: withoutPen(raw["current"]) });
      if (new TextEncoder().encode(ordinary).length > MAX_BODY_BYTES) return json(413, { error: "payload_too_large" });
    }

    const clock = options.now ?? (() => new Date());
    const now = clock();
    const validation = validate(kind, raw, now);
    if (!validation.ok) return validation.response;

    const mode = kind === "edit" ? "edit" : "create";
    // The client can request a preview, but only the database can reserve it.
    let preview = false;
    try {
      if (!(await store.hasActivePlan(caller.id))) {
        if (!isRecord(raw) || raw["onboardingPreview"] !== true) return json(403, { error: "subscription_required" });
        preview = true;
      }
    } catch {
      return json(503, { error: "entitlement_unavailable" });
    }

    const provider = options.provider !== undefined
      ? options.provider
      : selectProvider(env, sizeEdit({ ...validation.body, mode, extraLarge: validation.body.supports.extraLarge })?.sizes ?? validation.body.sizes);
    if (!provider) return json(503, { error: "provider_not_configured" });

    let credit: CreditResult;
    try {
      credit = await store.consumeCredit(caller.id, kind, preview);
    } catch {
      console.error(`[generation] credit check failed for ${kind}`);
      return json(500, { error: "credit_check_failed" });
    }

    if (!credit.ok) {
      if (credit.reason === "rate_limited") {
        return json(429, {
          error: "rate_limited",
          retry_after: credit.retryAfterSeconds ?? RATE_LIMIT_FALLBACK_SECONDS,
        });
      }
      if (preview) return json(403, { error: "subscription_required" });
      return json(402, { error: "out_of_credits" });
    }

    const buildId = (raw as Record<string, unknown>)["buildID"];
    return streamGeneration({
      mode,
      kind,
      prompt: validation.body.prompt,
      sizes: validation.body.sizes,
      current: validation.body.current,
      earlier: validation.body.earlier,
      timeZone: validation.body.timeZone,
      canAsk: validation.body.canAsk,
      sample: validation.body.sample,
      supports: validation.body.supports,
      provider,
      thinker: options.provider === undefined ? selectProvider(env, validation.body.sizes, "high") ?? undefined : undefined,
      now,
      store,
      userId: caller.id,
      preview,
      usageId: credit.usageId,
      requestSignal: request.signal,
      renders: canRender((raw as Record<string, unknown>)["supports"]) ? store.renders : undefined,
      renderWait: options.renderWait,
      kept: store.builds && typeof buildId === "string" && UUID_PATTERN.test(buildId) ? { id: buildId.toLowerCase(), store: store.builds } : undefined,
      buildMs: options.buildMs ?? (Number(env("SILL_BUILD_SECONDS")) || BUILD_SECONDS) * 1000,
      stopPollMs: options.stopPollMs ?? 5_000,
      connectors: validation.body.supports.noConnectors ? null : options.connectors !== undefined ? options.connectors : await connectorEnv(env).catch(() => null),
    });
  };
}
