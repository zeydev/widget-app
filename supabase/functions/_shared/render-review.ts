// Lets the hosted generator see its own widgets. The stream asks the phone to
// draw a design, the phone posts the pictures to `render-back`, and because
// that request can land on another server they meet in `generation_renders`.
// Everything here is best effort: no picture only means no review.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { ReviewImage, Size } from "../../../ai/generate.ts";
import type { PenDrawn, PenJob } from "../../../ai/pen.ts";
import { MAX_RENDER_BODY_BYTES, parsePenDrawn, parseRenderAnswer, parseRenderImages } from "../../../ai/render-images.ts";
import { json, UUID_PATTERN } from "./http.ts";

/** Pictures, or pictures with what a drawing measured. Both go in the `images` column. */
export type RenderAnswer = NonNullable<ReturnType<typeof parseRenderAnswer>>;

export type RenderStore = {
  /** Starts one wait and returns its id. */
  open(userId: string): Promise<string>;
  /** The posted pictures, or null while there are none. */
  read(id: string): Promise<unknown>;
  /** False when this user has no such wait open, or it was already answered. */
  save(userId: string, id: string, images: RenderAnswer): Promise<boolean>;
  close(id: string): Promise<void>;
};

export function createRenderStore(admin: SupabaseClient): RenderStore {
  const table = () => admin.from("generation_renders");
  return {
    async open(userId) {
      // A server that stopped mid-wait leaves its row behind.
      await table().delete().eq("user_id", userId).lt("created_at", new Date(Date.now() - 600_000).toISOString());
      const { data, error } = await table().insert({ user_id: userId }).select("id").single();
      if (error || typeof data?.id !== "string") throw new Error("render wait failed");
      return data.id;
    },
    async read(id) {
      // Asking only for answered rows keeps each empty poll a few bytes.
      const { data, error } = await table().select("images").eq("id", id).not("images", "is", null).maybeSingle();
      if (error) throw new Error("render read failed");
      return data?.images ?? null;
    },
    async save(userId, id, images) {
      const { data, error } = await table().update({ images }).eq("id", id).eq("user_id", userId).is("images", null).select("id");
      if (error) throw new Error("render save failed");
      return (data?.length ?? 0) > 0;
    },
    async close(id) {
      await table().delete().eq("id", id);
    },
  };
}

export type RenderWait = { timeoutMs?: number; pollMs?: number };

type Phone = {
  store: RenderStore;
  userId: string;
  signal: AbortSignal;
  send: (event: Record<string, unknown>) => void;
  wait?: RenderWait;
};

/**
 * Sends the phone one question and waits for its answer. A phone that does not
 * answer once, for example because Sill went to the background, is not waited
 * for again.
 */
function phoneAsker({ store, userId, signal, send, wait }: Phone, usualMs: number): (event: Record<string, unknown>) => Promise<unknown> {
  const timeoutMs = wait?.timeoutMs ?? usualMs;
  const pollMs = wait?.pollMs ?? 250;
  let silent = false;

  return async (event) => {
    if (silent || signal.aborted) return null;
    let id: string | undefined;
    try {
      id = await store.open(userId);
      send({ ...event, id });
      const until = Date.now() + timeoutMs;
      while (!signal.aborted && Date.now() < until) {
        await new Promise((resolve) => setTimeout(resolve, pollMs));
        const answer = await store.read(id);
        if (answer !== null) return answer;
      }
      silent = true;
      return null;
    } catch {
      silent = true;
      console.error("[generation] picture review skipped");
      return null;
    } finally {
      if (id !== undefined) await store.close(id).catch(() => {});
    }
  };
}

/** Pictures of an ordinary design. */
export function phoneRenderer(options: Phone & { web: (design: unknown) => Record<string, unknown> | undefined }): (design: unknown, sizes: Size[]) => Promise<ReviewImage[]> {
  const ask = phoneAsker(options, 20_000);
  return async (design, sizes) => parseRenderImages(await ask({ type: "render-request", design, sizes, web: options.web(design) })) ?? [];
}

/** Runs and measures a drawing on the phone. The code never runs here. Sizes are drawn one after another there, so it gets longer. */
export function phonePen(options: Phone): (job: PenJob) => Promise<PenDrawn | null> {
  const ask = phoneAsker(options, 45_000);
  return async (job) => parsePenDrawn(await ask({ type: "pen-request", pen: job }));
}

/** The body as text, or null once it is larger than allowed. */
async function readLimited(request: Request, limit: number): Promise<string | null> {
  if (Number(request.headers.get("Content-Length") ?? 0) > limit) return null;
  const decoder = new TextDecoder();
  let size = 0;
  let text = "";
  for await (const chunk of request.body ?? []) {
    size += chunk.byteLength;
    if (size > limit) return null;
    text += decoder.decode(chunk, { stream: true });
  }
  return text + decoder.decode();
}

/** `POST render-back` with `{id, images}` or `{id, images, report}`, the same body the PC bridge takes. */
export function createRenderBackHandler(options: {
  authenticate: (token: string) => Promise<{ id: string } | null>;
  store: RenderStore;
}): (request: Request) => Promise<Response> {
  return async (request) => {
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" });
    const header = request.headers.get("Authorization") ?? "";
    const token = header.startsWith("Bearer ") ? header.slice(7).trim() : "";
    if (!token) return json(401, { error: "unauthorized" });
    let caller: { id: string } | null;
    try {
      caller = await options.authenticate(token);
    } catch {
      return json(503, { error: "auth_unavailable" });
    }
    if (!caller) return json(401, { error: "unauthorized" });

    let body: unknown;
    try {
      const text = await readLimited(request, MAX_RENDER_BODY_BYTES);
      if (text === null) return json(413, { error: "payload_too_large" });
      body = JSON.parse(text);
    } catch {
      return json(400, { error: "invalid_json" });
    }
    const { id } = (body ?? {}) as { id?: unknown };
    const images = parseRenderAnswer(body);
    if (typeof id !== "string" || !UUID_PATTERN.test(id) || images === null) return json(400, { error: "invalid_body" });
    try {
      return await options.store.save(caller.id, id, images) ? json(200, { ok: true }) : json(404, { error: "not_pending" });
    } catch {
      return json(503, { error: "render_store_unavailable" });
    }
  };
}
