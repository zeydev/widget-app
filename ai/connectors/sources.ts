// Widget data sources: the read-only calls the data step made, replayed on a
// schedule. The snapshot is served at a private URL that the widget's web
// binding fetches, so WidgetKit and the strict decoder need no changes.
//
// No model runs on refresh: the same tool calls are repeated as-is.

import type { GatheredCall } from "../agent.ts";
import { pathSafe } from "../web/tools.ts";

export const MIN_REFRESH_MINUTES = 15;
export const MAX_SNAPSHOT_BYTES = 200_000;

/**
 * The object a widget's web binding reads: { s1: ..., s2: ..., updatedAt }.
 * `updatedAt` is when every value was last fresh, so a widget can show it.
 */
export function snapshotOf(calls: Array<Pick<GatheredCall, "alias" | "value">>, now: number): Record<string, unknown> {
  return { ...Object.fromEntries(calls.map((call) => [call.alias, pathSafe(call.value)])), updatedAt: new Date(now).toISOString() };
}

export type SourceCall = Pick<GatheredCall, "alias" | "connectionId" | "tool" | "args">;

export type SourceRecord = {
  /** Secret in the widget's data URL. */
  token: string;
  userId: string;
  calls: SourceCall[];
  refreshMinutes: number;
  snapshot: Record<string, unknown>;
  updatedAt: number;
  /** Set when the last refresh failed; the previous snapshot is kept. */
  lastError?: string;
  createdAt: number;
};

export function sourceUrl(base: string, token: string): string {
  return `${base.replace(/\/+$/, "")}/${token}`;
}

/** Reads the refresh interval the design chose, if it bound this source. */
export function boundRefreshMinutes(design: unknown, url: string): number | undefined {
  const web = (design as { bindings?: { web?: { url?: unknown; refreshMinutes?: unknown } } } | null)?.bindings?.web;
  if (web?.url !== url) return undefined;
  const minutes = typeof web.refreshMinutes === "number" ? web.refreshMinutes : 30;
  return Math.max(MIN_REFRESH_MINUTES, Math.floor(minutes));
}

export function newSource(input: {
  token: string;
  userId: string;
  calls: GatheredCall[];
  refreshMinutes: number;
  now: number;
}): SourceRecord {
  return {
    token: input.token,
    userId: input.userId,
    calls: input.calls.map(({ alias, connectionId, tool, args }) => ({ alias, connectionId, tool, args })),
    refreshMinutes: Math.max(MIN_REFRESH_MINUTES, input.refreshMinutes),
    snapshot: snapshotOf(input.calls, input.now),
    updatedAt: input.now,
    createdAt: input.now,
  };
}

export function isDue(source: SourceRecord, now: number): boolean {
  return now - source.updatedAt >= source.refreshMinutes * 60_000;
}

/**
 * Re-runs every call. A failed call keeps that alias's previous value, so the
 * widget never blanks; the error is recorded for the app to show.
 */
export async function refreshSource(
  source: SourceRecord,
  call: (connectionId: string, tool: string, args: Record<string, unknown>) => Promise<unknown>,
  now: number,
): Promise<SourceRecord> {
  const snapshot = { ...source.snapshot };
  const errors: string[] = [];
  for (const entry of source.calls) {
    try {
      snapshot[entry.alias] = pathSafe(await call(entry.connectionId, entry.tool, entry.args));
    } catch (error) {
      errors.push(`${entry.alias}: ${error instanceof Error ? error.message : String(error)}`);
    }
  }
  if (errors.length === 0) snapshot["updatedAt"] = new Date(now).toISOString();
  // The app's web fetcher rejects bodies over 256 KB whole; keep the old
  // snapshot rather than serve one the widget would drop.
  if (new TextEncoder().encode(JSON.stringify(snapshot)).length > MAX_SNAPSHOT_BYTES) {
    return { ...source, updatedAt: now, lastError: "The data grew past the widget size limit; showing the last snapshot." };
  }
  return {
    ...source,
    snapshot,
    updatedAt: now,
    lastError: errors.length > 0 ? errors.join("; ").slice(0, 500) : undefined,
  };
}
