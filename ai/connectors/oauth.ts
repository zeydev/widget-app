// OAuth for remote MCP servers, per the MCP authorization spec (2026-07-28).
//
// Discovery: RFC 9728 protected resource metadata (from WWW-Authenticate or
// the well-known URI), then RFC 8414 / OpenID Connect authorization server
// metadata. Registration: a Client ID Metadata Document when the server
// supports it and Sill hosts one, else dynamic client registration (RFC 7591),
// else a pre-registered client id. PKCE S256 is mandatory: a server that does
// not advertise it is refused, as the spec requires.
//
// Runs in Node and Deno. Web APIs only (fetch, crypto.subtle).

export type FetchLike = typeof fetch;

export type ServerMetadata = {
  resource: string;
  authorizationEndpoint: string;
  tokenEndpoint: string;
  registrationEndpoint?: string;
  supportsCimd: boolean;
  scopes?: string[];
  /** The token endpoint takes the client secret in the body, not HTTP Basic (Slack). */
  secretInBody?: boolean;
};

export type ClientRegistration = { clientId: string; clientSecret?: string };

export type TokenSet = {
  accessToken: string;
  refreshToken?: string;
  /** Epoch milliseconds, or undefined when the server gave no lifetime. */
  expiresAt?: number;
  scope?: string;
};

export class OAuthError extends Error {
  readonly code: string;
  constructor(message: string, code: string) {
    super(message);
    this.code = code;
    this.name = "OAuthError";
  }
}

const TIMEOUT_MS = 15_000;

function timed(fetchImpl: FetchLike, url: string, init: RequestInit = {}): Promise<Response> {
  return fetchImpl(url, { ...init, signal: init.signal ?? AbortSignal.timeout(TIMEOUT_MS) });
}

async function getJson(fetchImpl: FetchLike, url: string): Promise<Record<string, unknown> | undefined> {
  try {
    const response = await timed(fetchImpl, url, { headers: { accept: "application/json" } });
    if (!response.ok) return undefined;
    const body = await response.json();
    return body !== null && typeof body === "object" ? body as Record<string, unknown> : undefined;
  } catch {
    return undefined;
  }
}

function strip(path: string): string {
  return path.replace(/\/+$/, "");
}

/** Reads `resource_metadata="..."` from a WWW-Authenticate header. */
export function resourceMetadataFromHeader(header: string | null): string | undefined {
  return header?.match(/resource_metadata="([^"]+)"/)?.[1];
}

/**
 * Finds the authorization server for an MCP server URL. Sends one
 * unauthenticated initialize to read WWW-Authenticate, then falls back to the
 * well-known paths.
 */
export async function discover(serverUrl: string, fetchImpl: FetchLike = fetch): Promise<ServerMetadata> {
  const server = new URL(serverUrl);
  let hinted: string | undefined;
  try {
    const probe = await timed(fetchImpl, serverUrl, {
      method: "POST",
      headers: { "content-type": "application/json", accept: "application/json, text/event-stream" },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 0,
        method: "initialize",
        params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "Sill", version: "1" } },
      }),
    });
    hinted = resourceMetadataFromHeader(probe.headers.get("www-authenticate"));
    await probe.body?.cancel().catch(() => {});
  } catch {
    // Discovery continues with the well-known paths.
  }

  const candidates = hinted !== undefined ? [hinted] : [
    `${server.origin}/.well-known/oauth-protected-resource${strip(server.pathname)}`,
    `${server.origin}/.well-known/oauth-protected-resource`,
  ];
  let resourceMeta: Record<string, unknown> | undefined;
  for (const candidate of candidates) {
    resourceMeta = await getJson(fetchImpl, candidate);
    if (resourceMeta !== undefined) break;
  }

  const servers = resourceMeta?.["authorization_servers"];
  const issuer = Array.isArray(servers) && typeof servers[0] === "string" ? servers[0] : server.origin;
  const issuerUrl = new URL(issuer);
  const path = strip(issuerUrl.pathname);
  const asCandidates = [
    `${issuerUrl.origin}/.well-known/oauth-authorization-server${path}`,
    `${issuerUrl.origin}/.well-known/openid-configuration${path}`,
    `${issuerUrl.origin}${path}/.well-known/openid-configuration`,
  ];
  let as: Record<string, unknown> | undefined;
  for (const candidate of asCandidates) {
    as = await getJson(fetchImpl, candidate);
    if (as !== undefined) break;
  }
  if (as === undefined) throw new OAuthError("No authorization server metadata found.", "no_metadata");

  const methods = as["code_challenge_methods_supported"];
  if (!Array.isArray(methods) || !methods.includes("S256")) {
    throw new OAuthError("The server does not advertise PKCE S256, so Sill cannot connect safely.", "no_pkce");
  }
  const authorizationEndpoint = as["authorization_endpoint"];
  const tokenEndpoint = as["token_endpoint"];
  if (typeof authorizationEndpoint !== "string" || typeof tokenEndpoint !== "string") {
    throw new OAuthError("Authorization server metadata is missing endpoints.", "bad_metadata");
  }
  const resource = typeof resourceMeta?.["resource"] === "string" ? resourceMeta["resource"] as string : serverUrl;
  const scopes = resourceMeta?.["scopes_supported"];
  const auth = as["token_endpoint_auth_methods_supported"];
  const secretInBody = Array.isArray(auth) && auth.includes("client_secret_post") && !auth.includes("client_secret_basic");
  return {
    resource,
    authorizationEndpoint,
    tokenEndpoint,
    registrationEndpoint: typeof as["registration_endpoint"] === "string" ? as["registration_endpoint"] as string : undefined,
    supportsCimd: as["client_id_metadata_document_supported"] === true,
    scopes: Array.isArray(scopes) ? scopes.filter((s): s is string => typeof s === "string") : undefined,
    ...(secretInBody ? { secretInBody } : {}),
  };
}

/**
 * Picks how Sill identifies itself. CIMD first when Sill hosts a metadata
 * document, then dynamic registration, then a pre-registered id.
 */
export async function registerClient(
  meta: ServerMetadata,
  options: {
    redirectUris: string[];
    clientMetadataUrl?: string;
    preregistered?: ClientRegistration;
    fetchImpl?: FetchLike;
  },
): Promise<ClientRegistration> {
  if (options.preregistered) return options.preregistered;
  if (meta.supportsCimd && options.clientMetadataUrl) return { clientId: options.clientMetadataUrl };
  if (meta.registrationEndpoint === undefined) {
    throw new OAuthError("This server needs Sill registered as an app first.", "needs_preregistration");
  }
  const response = await timed(options.fetchImpl ?? fetch, meta.registrationEndpoint, {
    method: "POST",
    headers: { "content-type": "application/json", accept: "application/json" },
    body: JSON.stringify({
      client_name: "Sill",
      redirect_uris: options.redirectUris,
      grant_types: ["authorization_code", "refresh_token"],
      response_types: ["code"],
      token_endpoint_auth_method: "none",
    }),
  });
  const body = await response.json().catch(() => ({})) as Record<string, unknown>;
  if (!response.ok || typeof body["client_id"] !== "string") {
    const detail = typeof body["error_description"] === "string" ? body["error_description"] : `HTTP ${response.status}`;
    throw new OAuthError(`Registration failed: ${detail}`, "registration_failed");
  }
  return {
    clientId: body["client_id"] as string,
    clientSecret: typeof body["client_secret"] === "string" ? body["client_secret"] as string : undefined,
  };
}

function base64url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

export function randomToken(bytes = 32): string {
  return base64url(crypto.getRandomValues(new Uint8Array(bytes)));
}

export async function pkcePair(): Promise<{ verifier: string; challenge: string }> {
  const verifier = randomToken(48);
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier));
  return { verifier, challenge: base64url(new Uint8Array(digest)) };
}

/**
 * Sill only displays data, so it asks for the read side of a server's
 * scopes: write-sounding scopes are dropped when anything else remains
 * (Linear offers read beside write). A server with only a read-write scope
 * (Todoist) keeps it; the read-only tool filter still blocks every write.
 */
export function readScopes(scopes: string[] | undefined): string[] | undefined {
  if (!scopes || scopes.length === 0) return undefined;
  const read = scopes.filter((scope) => !/(write|update|admin|delete|manage|modify|control)/i.test(scope));
  return read.length > 0 ? read : scopes;
}

export function authorizeUrl(input: {
  meta: ServerMetadata;
  clientId: string;
  redirectUri: string;
  state: string;
  challenge: string;
  scope?: string;
}): string {
  const url = new URL(input.meta.authorizationEndpoint);
  url.searchParams.set("response_type", "code");
  url.searchParams.set("client_id", input.clientId);
  url.searchParams.set("redirect_uri", input.redirectUri);
  url.searchParams.set("state", input.state);
  url.searchParams.set("code_challenge", input.challenge);
  url.searchParams.set("code_challenge_method", "S256");
  url.searchParams.set("resource", input.meta.resource);
  const scope = input.scope ?? readScopes(input.meta.scopes)?.join(" ");
  if (scope) url.searchParams.set("scope", scope);
  return url.toString();
}

async function tokenRequest(
  meta: ServerMetadata,
  params: Record<string, string>,
  client: ClientRegistration,
  fetchImpl: FetchLike,
): Promise<TokenSet> {
  const body = new URLSearchParams({ ...params, client_id: client.clientId });
  const headers: Record<string, string> = {
    "content-type": "application/x-www-form-urlencoded",
    accept: "application/json",
  };
  if (client.clientSecret && meta.secretInBody) {
    body.set("client_secret", client.clientSecret);
  } else if (client.clientSecret) {
    headers["authorization"] = `Basic ${btoa(`${encodeURIComponent(client.clientId)}:${encodeURIComponent(client.clientSecret)}`)}`;
  }
  const response = await timed(fetchImpl, meta.tokenEndpoint, { method: "POST", headers, body });
  const json = await response.json().catch(() => ({})) as Record<string, unknown>;
  if (!response.ok || typeof json["access_token"] !== "string") {
    const code = typeof json["error"] === "string" ? json["error"] as string : "token_failed";
    throw new OAuthError(`Token request failed (${code}).`, code);
  }
  const expiresIn = typeof json["expires_in"] === "number" ? json["expires_in"] as number : undefined;
  return {
    accessToken: json["access_token"] as string,
    refreshToken: typeof json["refresh_token"] === "string" ? json["refresh_token"] as string : undefined,
    expiresAt: expiresIn !== undefined ? Date.now() + expiresIn * 1000 : undefined,
    scope: typeof json["scope"] === "string" ? json["scope"] as string : undefined,
  };
}

export function exchangeCode(input: {
  meta: ServerMetadata;
  client: ClientRegistration;
  code: string;
  verifier: string;
  redirectUri: string;
  fetchImpl?: FetchLike;
}): Promise<TokenSet> {
  return tokenRequest(input.meta, {
    grant_type: "authorization_code",
    code: input.code,
    code_verifier: input.verifier,
    redirect_uri: input.redirectUri,
    resource: input.meta.resource,
  }, input.client, input.fetchImpl ?? fetch);
}

export async function refreshTokens(input: {
  meta: ServerMetadata;
  client: ClientRegistration;
  tokens: TokenSet;
  fetchImpl?: FetchLike;
}): Promise<TokenSet> {
  if (!input.tokens.refreshToken) throw new OAuthError("No refresh token.", "no_refresh_token");
  const next = await tokenRequest(input.meta, {
    grant_type: "refresh_token",
    refresh_token: input.tokens.refreshToken,
    resource: input.meta.resource,
  }, input.client, input.fetchImpl ?? fetch);
  // Servers that do not rotate refresh tokens omit a new one.
  return { ...next, refreshToken: next.refreshToken ?? input.tokens.refreshToken };
}

/** True when the access token is missing or expires within a minute. */
export function needsRefresh(tokens: TokenSet, now = Date.now()): boolean {
  return tokens.expiresAt !== undefined && tokens.expiresAt - now < 60_000;
}
