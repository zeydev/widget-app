// Connection lifecycle shared by the bridge and the Supabase functions:
// start a sign-in, finish it, keep tokens fresh, and expose read-only tools.
// Storage is injected; tokens never leave the server.

import { CONNECTORS, connectorById, type Connector } from "./catalog.ts";
import { keyName } from "../web/page.ts";
import { McpClient, McpError, type McpTool, type McpToolResult } from "./mcp.ts";
import {
  authorizeUrl,
  discover,
  exchangeCode,
  type FetchLike,
  needsRefresh,
  OAuthError,
  pkcePair,
  randomToken,
  refreshTokens,
  registerClient,
  type ClientRegistration,
  type ServerMetadata,
  type TokenSet,
} from "./oauth.ts";

export const APP_REDIRECT = "sill://connectors/callback";

export type ConnectionStatus = "connected" | "needs_auth" | "pending";

export type ConnectionRecord = {
  id: string;
  /** Catalog id, or "custom" for a pasted URL. */
  connectorId: string;
  name: string;
  serverUrl: string;
  meta: ServerMetadata;
  client: ClientRegistration;
  redirectUri: string;
  tokens?: TokenSet;
  status: ConnectionStatus;
  createdAt: string;
};

export type PendingAuth = {
  state: string;
  userId: string;
  connectionId: string;
  verifier: string;
  createdAt: number;
};

export interface ConnectionStore {
  list(userId: string): Promise<ConnectionRecord[]>;
  get(userId: string, id: string): Promise<ConnectionRecord | undefined>;
  put(userId: string, record: ConnectionRecord): Promise<void>;
  remove(userId: string, id: string): Promise<void>;
  putPending(pending: PendingAuth): Promise<void>;
  /** Atomically consumes only this owner's pending sign-in. */
  takePending(state: string, userId: string): Promise<PendingAuth | undefined>;
}

export type ServiceOptions = {
  store: ConnectionStore;
  fetchImpl?: FetchLike;
  /** HTTPS page that forwards `?code&state` to sill://connectors/callback. */
  httpsRedirect?: string;
  /** Hosted Client ID Metadata Document URL, when Sill serves one. */
  clientMetadataUrl?: string;
  /**
   * Apps Sill registered by hand with services that refuse self-registration,
   * keyed by catalog id. A listed connector with an MCP url becomes available
   * and signs in through the HTTPS bounce page.
   */
  preregistered?: Record<string, ClientRegistration>;
  /** Override the redirect for every sign-in (desktop tests use loopback). */
  redirectOverride?: string;
  now?: () => number;
};

export type ConnectorTool = {
  /** Model-facing name: `<connection slug>_<tool>`, at most 64 characters. */
  name: string;
  description: string;
  parameters: Record<string, unknown>;
  connectionId: string;
  connectorId: string;
  tool: string;
};

const PENDING_TTL_MS = 10 * 60_000;
const READ_VERBS = /^(get|list|search|fetch|read|find|query|retrieve|view|show|describe|lookup|count|summari[sz]e)/i;
const WRITE_WORDS = /(create|update|delete|remove|send|post|write|add|edit|archive|move|complete|close|set|cancel|invite|upload|reply|forward|draft|publish|assign|merge|trigger|run|execute)/i;

/**
 * Display only: a tool is exposed when the server marks it read-only, or when
 * it carries no hints and its name reads as a lookup. Destructive hints and
 * write-sounding names are always excluded.
 */
export function isReadOnly(tool: McpTool): boolean {
  const hints = tool.annotations;
  if (hints?.destructiveHint === true) return false;
  if (hints?.readOnlyHint === true) return true;
  if (hints?.readOnlyHint === false) return false;
  return READ_VERBS.test(tool.name) && !WRITE_WORDS.test(tool.name.replace(READ_VERBS, ""));
}

/**
 * Parses SILL_CONNECTOR_CLIENTS: {"<catalog id>": {"clientId": "...", "clientSecret": "..."}}.
 * Bad or missing input means no pre-registered apps, never a crash.
 */
export function preregisteredClients(raw: string | undefined): Record<string, ClientRegistration> {
  if (!raw) return {};
  try {
    const parsed = JSON.parse(raw) as Record<string, { clientId?: unknown; clientSecret?: unknown }>;
    const out: Record<string, ClientRegistration> = {};
    for (const [id, value] of Object.entries(parsed)) {
      if (typeof value?.clientId !== "string" || value.clientId.length === 0) continue;
      out[id] = typeof value.clientSecret === "string" ? { clientId: value.clientId, clientSecret: value.clientSecret } : { clientId: value.clientId };
    }
    return out;
  } catch {
    return {};
  }
}

export function toolName(slug: string, tool: string): string {
  const clean = `${slug}_${tool}`.replace(/[^a-zA-Z0-9_-]/g, "_");
  return clean.length <= 64 ? clean : clean.slice(0, 64);
}

/**
 * Some servers (Slack) answer with formatted text: a heading per item, then
 * "Key: value" lines. A widget can only loop over a list, so that text becomes
 * one record per heading. Other text comes back unchanged.
 */
export function textRecords(text: string): unknown {
  const records: Record<string, string>[] = [];
  let record: Record<string, string> | undefined;
  let open = "text";
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.replace(/<[@#!]?[^|<>]*\|([^<>]*)>/g, "$1").replace(/^\s*>\s+/, "").trim();
    const heading = /^(?:#{2,4}|===)\s+(.+?)(?:\s*===)?$/.exec(line);
    if (heading) {
      // Slack heads each message with the author's email, id and a raw time.
      const author = /^Message from (.+?)(?:\s+<[^>]*>)?\s+\([A-Z0-9]+\)(?:\s+at\s.*)?$/.exec(heading[1]);
      record = author ? { from: author[1] } : { title: heading[1] };
      records.push(record);
      open = "text";
      continue;
    }
    if (record === undefined || line.length === 0) continue;
    const pair = /^(?:[-*]\s+)?(\*\*)?([A-Z][\w ]{0,30}?):(?:\*\*)?(?:\s+(.*))?$/.exec(line);
    if (pair && (pair[1] || raw === raw.trimStart())) {
      const value = pair[3] ?? "";
      open = keyName(pair[2]);
      record[open] = /^\d{10}\.\d{6}$/.test(value) ? new Date(Number(value) * 1000).toISOString() : value;
      if (value.length > 0) open = "text";
    } else {
      record[open] = record[open] ? `${record[open]} ${line}` : line;
    }
  }
  const items = records.filter((r) => Object.keys(r).length > 1);
  return items.length > 0 ? items : text;
}

/** MCP results as plain JSON for the model and for widget snapshots. */
export function resultValue(result: McpToolResult): unknown {
  const value = rawValue(result);
  if (typeof value === "string") return textRecords(value);
  if (value === null || typeof value !== "object" || Array.isArray(value)) return value;
  return Object.fromEntries(Object.entries(value).map(([key, inner]) => [key, typeof inner === "string" ? textRecords(inner) : inner]));
}

function rawValue(result: McpToolResult): unknown {
  if (result.structuredContent !== undefined) return result.structuredContent;
  const texts = (result.content ?? []).filter((part) => part.type === "text" && typeof part.text === "string").map((part) => part.text as string);
  if (texts.length === 1) {
    try {
      return JSON.parse(texts[0]);
    } catch {
      return texts[0];
    }
  }
  return texts;
}

export class ConnectorService {
  private readonly fetchImpl: FetchLike;
  private readonly now: () => number;
  private readonly options: ServiceOptions;

  constructor(options: ServiceOptions) {
    this.options = options;
    this.fetchImpl = options.fetchImpl ?? fetch;
    this.now = options.now ?? Date.now;
  }

  /** The library with this user's status per connector, for the app screen. */
  async library(userId: string): Promise<Array<Connector & { connectionId?: string; status?: ConnectionStatus }>> {
    const records = await this.options.store.list(userId);
    const live = records.filter((record) => record.status !== "pending");
    const rows: Array<Connector & { connectionId?: string; status?: ConnectionStatus }> = CONNECTORS.map((connector) => {
      const record = live.find((r) => r.connectorId === connector.id);
      const unlocked = this.unlocked(connector) ? { kind: "ready" as const, redirect: "https" as const } : {};
      return { ...connector, ...unlocked, connectionId: record?.id, status: record?.status };
    });
    for (const record of live.filter((r) => r.connectorId === "custom")) {
      rows.push({
        id: "custom", name: record.name, kind: "custom", url: record.serverUrl, color: "6B7280", logo: "glyph",
        gives: "Your own MCP server", connectionId: record.id, status: record.status,
      });
    }
    return rows;
  }

  /** A not-yet-ready connector Sill holds a pre-registered app for. */
  private unlocked(connector: Connector): boolean {
    return connector.kind !== "ready" && connector.url !== undefined && this.options.preregistered?.[connector.id] !== undefined;
  }

  private redirectsFor(connector: Connector | undefined): string[] {
    if (this.options.redirectOverride) return [this.options.redirectOverride];
    const https = this.options.httpsRedirect;
    if (connector?.redirect === "https" || (connector && this.unlocked(connector))) return https ? [https] : [];
    if (connector?.redirect === "app") return [APP_REDIRECT];
    // Untested servers: try the app scheme, then the HTTPS bouncer.
    return https ? [APP_REDIRECT, https] : [APP_REDIRECT];
  }

  /**
   * Starts a sign-in. Returns the URL the phone opens in
   * ASWebAuthenticationSession. `customUrl` connects a pasted server.
   */
  async start(userId: string, input: { connectorId?: string; customUrl?: string }): Promise<{ authorizeUrl: string; connectionId: string }> {
    const connector = input.connectorId ? connectorById(input.connectorId) : undefined;
    let serverUrl: string;
    let name: string;
    if (input.customUrl !== undefined) {
      serverUrl = validateCustomUrl(input.customUrl);
      name = new URL(serverUrl).hostname;
    } else {
      if (connector === undefined) throw new OAuthError("Unknown connector.", "unknown_connector");
      if ((connector.kind !== "ready" && !this.unlocked(connector)) || connector.url === undefined) {
        throw new OAuthError(`${connector.name} is not available yet.`, "not_available");
      }
      serverUrl = connector.url;
      name = connector.name;
    }

    const meta = await discover(serverUrl, this.fetchImpl);
    const redirects = this.redirectsFor(connector);
    if (redirects.length === 0) {
      throw new OAuthError(`${name} needs an HTTPS sign-in callback, which is not configured.`, "needs_https_redirect");
    }

    let client: ClientRegistration | undefined = connector ? this.options.preregistered?.[connector.id] : undefined;
    let redirectUri = redirects[0];
    let lastError: unknown;
    for (const candidate of client ? [] : redirects) {
      try {
        client = await registerClient(meta, {
          redirectUris: [candidate],
          clientMetadataUrl: candidate === this.options.httpsRedirect ? this.options.clientMetadataUrl : undefined,
          fetchImpl: this.fetchImpl,
        });
        redirectUri = candidate;
        break;
      } catch (error) {
        lastError = error;
      }
    }
    if (client === undefined) throw lastError;

    const { verifier, challenge } = await pkcePair();
    const state = randomToken(24);
    const record: ConnectionRecord = {
      id: randomToken(12),
      connectorId: connector?.id ?? "custom",
      name,
      serverUrl,
      meta,
      client,
      redirectUri,
      status: "pending",
      createdAt: new Date(this.now()).toISOString(),
    };
    await this.options.store.put(userId, record);
    await this.options.store.putPending({ state, userId, connectionId: record.id, verifier, createdAt: this.now() });
    return {
      connectionId: record.id,
      authorizeUrl: authorizeUrl({ meta, clientId: client.clientId, redirectUri, state, challenge }),
    };
  }

  /** Finishes a sign-in from the callback's `code` and `state`. */
  async complete(input: { code: string; state: string }, userId: string): Promise<{ userId: string; connectionId: string }> {
    const pending = await this.options.store.takePending(input.state, userId);
    if (pending === undefined || pending.userId !== userId || this.now() - pending.createdAt > PENDING_TTL_MS) {
      throw new OAuthError("This sign-in expired. Start again.", "expired_state");
    }
    const record = await this.options.store.get(pending.userId, pending.connectionId);
    if (record === undefined) throw new OAuthError("The connection was removed.", "missing_connection");
    const tokens = await exchangeCode({
      meta: record.meta,
      client: record.client,
      code: input.code,
      verifier: pending.verifier,
      redirectUri: record.redirectUri,
      fetchImpl: this.fetchImpl,
    });
    // One connection per catalog connector: a reconnect replaces the old row.
    if (record.connectorId !== "custom") {
      for (const other of await this.options.store.list(pending.userId)) {
        if (other.connectorId === record.connectorId && other.id !== record.id) {
          await this.options.store.remove(pending.userId, other.id);
        }
      }
    }
    await this.options.store.put(pending.userId, { ...record, tokens, status: "connected" });
    return { userId: pending.userId, connectionId: record.id };
  }

  async disconnect(userId: string, connectionId: string): Promise<void> {
    await this.options.store.remove(userId, connectionId);
  }

  private async client(userId: string, record: ConnectionRecord): Promise<McpClient> {
    let tokens = record.tokens;
    if (tokens === undefined) throw new McpError("Not signed in.", "needs_auth");
    if (needsRefresh(tokens, this.now())) {
      try {
        tokens = await refreshTokens({ meta: record.meta, client: record.client, tokens, fetchImpl: this.fetchImpl });
        await this.options.store.put(userId, { ...record, tokens, status: "connected" });
      } catch {
        await this.options.store.put(userId, { ...record, status: "needs_auth" });
        throw new McpError(`${record.name} needs to sign in again.`, "needs_auth");
      }
    }
    return new McpClient(record.serverUrl, tokens.accessToken, this.fetchImpl);
  }

  private async withAuthCheck<T>(userId: string, record: ConnectionRecord, run: () => Promise<T>): Promise<T> {
    try {
      return await run();
    } catch (error) {
      if (error instanceof McpError && error.code === "needs_auth") {
        await this.options.store.put(userId, { ...record, status: "needs_auth" });
      }
      throw error;
    }
  }

  /** Read-only tools from every connected server. Failed servers are skipped. */
  async tools(userId: string, signal?: AbortSignal): Promise<ConnectorTool[]> {
    const records = (await this.options.store.list(userId)).filter((r) => r.status === "connected");
    const lists = await Promise.all(records.map(async (record) => {
      try {
        const client = await this.client(userId, record);
        const tools = await this.withAuthCheck(userId, record, () => client.listTools(signal));
        const slug = record.connectorId === "custom" ? `custom${record.id.slice(0, 4)}` : record.connectorId;
        return tools.filter(isReadOnly).map((tool): ConnectorTool => ({
          name: toolName(slug, tool.name),
          description: `${record.name}: ${tool.description ?? tool.annotations?.title ?? tool.name}`.slice(0, 1024),
          parameters: tool.inputSchema ?? { type: "object", properties: {} },
          connectionId: record.id,
          connectorId: record.connectorId,
          tool: tool.name,
        }));
      } catch {
        return [];
      }
    }));
    return lists.flat();
  }

  /** Calls one read-only tool. Refuses tools not in the read-only list. */
  async call(userId: string, connectionId: string, tool: string, args: Record<string, unknown>, signal?: AbortSignal): Promise<unknown> {
    const record = await this.options.store.get(userId, connectionId);
    if (record === undefined || record.status !== "connected") throw new McpError("Not connected.", "needs_auth");
    const client = await this.client(userId, record);
    const tools = await this.withAuthCheck(userId, record, () => client.listTools(signal));
    const found = tools.find((t) => t.name === tool);
    if (found === undefined || !isReadOnly(found)) throw new McpError(`${tool} is not a read-only tool.`, "tool");
    const result = await this.withAuthCheck(userId, record, () => client.callTool(tool, args, signal));
    if (result.isError) throw new McpError(`${tool} failed: ${JSON.stringify(resultValue(result)).slice(0, 300)}`, "tool");
    return resultValue(result);
  }
}

/** HTTPS only, no credentials, no private literal hosts. */
export function validateCustomUrl(raw: string): string {
  let url: URL;
  try {
    url = new URL(raw.trim());
  } catch {
    throw new OAuthError("That is not a valid URL.", "invalid_url");
  }
  if (url.protocol !== "https:") throw new OAuthError("The server URL must start with https://.", "invalid_url");
  if (url.username || url.password) throw new OAuthError("Remove the credentials from the URL.", "invalid_url");
  const host = url.hostname;
  if (host === "localhost" || host.endsWith(".local") || /^(127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.|100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.)/.test(host) || host.startsWith("[")) {
    // ponytail: literal check only; DNS-resolved private addresses are caught by the host's egress policy.
    throw new OAuthError("Sill can only reach public servers.", "invalid_url");
  }
  return url.toString();
}
