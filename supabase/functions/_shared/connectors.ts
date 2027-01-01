// Supabase storage for connectors, plus the token sealing they need.
//
// Tokens and client secrets are sealed with AES-GCM (CONNECTOR_TOKEN_KEY,
// 32 random bytes, base64) before they reach the database. The tables are
// service role only (migration 20270103000000_connectors.sql).

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { ConnectionRecord, ConnectionStore, PendingAuth } from "../../../ai/connectors/service.ts";
import type { ClientRegistration, TokenSet } from "../../../ai/connectors/oauth.ts";
import type { SourceRecord } from "../../../ai/connectors/sources.ts";

function bytes(base64: string): Uint8Array<ArrayBuffer> {
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
}

function base64(data: Uint8Array): string {
  let out = "";
  for (const byte of data) out += String.fromCharCode(byte);
  return btoa(out);
}

export async function importSealKey(rawBase64: string): Promise<CryptoKey> {
  const raw = bytes(rawBase64);
  if (raw.length !== 32) throw new Error("CONNECTOR_TOKEN_KEY must be 32 bytes, base64.");
  return await crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["encrypt", "decrypt"]);
}

export async function seal(key: CryptoKey, value: unknown): Promise<string> {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipher = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, new TextEncoder().encode(JSON.stringify(value))));
  return `v1.${base64(iv)}.${base64(cipher)}`;
}

export async function unseal<T>(key: CryptoKey, sealed: string): Promise<T> {
  const [version, iv, cipher] = sealed.split(".");
  if (version !== "v1" || !iv || !cipher) throw new Error("Unknown sealed format.");
  const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: bytes(iv) }, key, bytes(cipher));
  return JSON.parse(new TextDecoder().decode(plain)) as T;
}

type Secret = { tokens?: TokenSet; clientSecret?: string };

type Row = {
  id: string;
  user_id: string;
  connector_id: string;
  name: string;
  server_url: string;
  meta: ConnectionRecord["meta"];
  client_id: string;
  redirect_uri: string;
  sealed: string | null;
  status: ConnectionRecord["status"];
  created_at: string;
};

export class SupabaseConnectionStore implements ConnectionStore {
  private readonly db: SupabaseClient;
  private readonly key: CryptoKey;

  constructor(db: SupabaseClient, key: CryptoKey) {
    this.db = db;
    this.key = key;
  }

  private async toRecord(row: Row): Promise<ConnectionRecord> {
    const secret: Secret = row.sealed ? await unseal<Secret>(this.key, row.sealed) : {};
    const client: ClientRegistration = { clientId: row.client_id, clientSecret: secret.clientSecret };
    return {
      id: row.id, connectorId: row.connector_id, name: row.name, serverUrl: row.server_url, meta: row.meta,
      client, redirectUri: row.redirect_uri, tokens: secret.tokens, status: row.status, createdAt: row.created_at,
    };
  }

  async list(userId: string): Promise<ConnectionRecord[]> {
    const { data, error } = await this.db.from("connector_connections").select("*").eq("user_id", userId);
    if (error) throw new Error("connections read failed");
    return await Promise.all((data as Row[]).map((row) => this.toRecord(row)));
  }

  async get(userId: string, id: string): Promise<ConnectionRecord | undefined> {
    const { data, error } = await this.db.from("connector_connections").select("*").eq("user_id", userId).eq("id", id).maybeSingle();
    if (error) throw new Error("connection read failed");
    return data ? await this.toRecord(data as Row) : undefined;
  }

  async put(userId: string, record: ConnectionRecord): Promise<void> {
    const secret: Secret = { tokens: record.tokens, clientSecret: record.client.clientSecret };
    const { error } = await this.db.from("connector_connections").upsert({
      id: record.id, user_id: userId, connector_id: record.connectorId, name: record.name,
      server_url: record.serverUrl, meta: record.meta, client_id: record.client.clientId,
      redirect_uri: record.redirectUri, sealed: await seal(this.key, secret), status: record.status,
      created_at: record.createdAt, updated_at: new Date().toISOString(),
    });
    if (error) throw new Error("connection write failed");
  }

  async remove(userId: string, id: string): Promise<void> {
    // Widget data first, so a failure leaves the connection in place to retry.
    const { error: sourcesError } = await this.db.from("widget_sources").delete().eq("user_id", userId).contains("calls", [{ connectionId: id }]);
    if (sourcesError) throw new Error("widget data delete failed");
    const { error } = await this.db.from("connector_connections").delete().eq("user_id", userId).eq("id", id);
    if (error) throw new Error("connection delete failed");
  }

  async putPending(pending: PendingAuth): Promise<void> {
    await this.db.from("connector_pending").delete().lt("created_at", new Date(Date.now() - 3_600_000).toISOString());
    const { error } = await this.db.from("connector_pending").insert({
      state: pending.state, user_id: pending.userId, connection_id: pending.connectionId,
      verifier: pending.verifier, created_at: new Date(pending.createdAt).toISOString(),
    });
    if (error) throw new Error("pending write failed");
  }

  async takePending(state: string, userId: string): Promise<PendingAuth | undefined> {
    // Delete-returning makes the state single use even under a double submit.
    const { data, error } = await this.db.from("connector_pending").delete().eq("user_id", userId).eq("state", state).select().maybeSingle();
    if (error || !data) return undefined;
    const row = data as { state: string; user_id: string; connection_id: string; verifier: string; created_at: string };
    return { state: row.state, userId: row.user_id, connectionId: row.connection_id, verifier: row.verifier, createdAt: Date.parse(row.created_at) };
  }

  async source(token: string): Promise<SourceRecord | undefined> {
    const { data } = await this.db.from("widget_sources").select("*").eq("token", token).maybeSingle();
    return data ? fromSourceRow(data as SourceRow) : undefined;
  }

  async dueSources(now: number, limit = 50): Promise<SourceRecord[]> {
    // ponytail: scans the oldest 200 and filters in code; a due_at column with an index if sources grow past that.
    const { data, error } = await this.db.from("widget_sources").select("*").gte("read_at", new Date(now - UNUSED_AFTER_MS).toISOString()).order("updated_at", { ascending: true }).limit(200);
    if (error) throw new Error("sources read failed");
    return (data as SourceRow[]).map(fromSourceRow).filter((s) => now - s.updatedAt >= s.refreshMinutes * 60_000).slice(0, limit);
  }

  async putSource(source: SourceRecord): Promise<void> {
    const { error } = await this.db.from("widget_sources").upsert({
      token: source.token, user_id: source.userId, calls: source.calls, refresh_minutes: source.refreshMinutes,
      snapshot: source.snapshot, last_error: source.lastError ?? null,
      updated_at: new Date(source.updatedAt).toISOString(), created_at: new Date(source.createdAt).toISOString(),
    });
    if (error) throw new Error("source write failed");
  }
}

/** A widget not loaded for this long was removed. It resumes if loaded again. */
const UNUSED_AFTER_MS = 14 * 86_400_000;

type SourceRow = {
  token: string; user_id: string; calls: SourceRecord["calls"]; refresh_minutes: number;
  snapshot: Record<string, unknown>; last_error: string | null; updated_at: string; created_at: string;
};

function fromSourceRow(row: SourceRow): SourceRecord {
  return {
    token: row.token, userId: row.user_id, calls: row.calls, refreshMinutes: row.refresh_minutes,
    snapshot: row.snapshot, lastError: row.last_error ?? undefined,
    updatedAt: Date.parse(row.updated_at), createdAt: Date.parse(row.created_at),
  };
}

/** Public URLs of the connector functions, derived from SUPABASE_URL. */
export function connectorUrls(supabaseUrl: string) {
  const base = `${supabaseUrl.replace(/\/+$/, "")}/functions/v1`;
  return {
    httpsRedirect: `${base}/connector-callback`,
    clientMetadataUrl: `${base}/connector-callback/client.json`,
    sourceBase: `${base}/widget-source`,
  };
}
