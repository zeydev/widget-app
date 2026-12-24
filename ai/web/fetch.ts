// Fetches public web data for widgets. The URL can come from a model, a user
// or a hostile page, so every hop is checked: HTTPS on the default port, no
// credentials, no private address by name or by DNS, bounded time and size.
//
// DNS is checked just before the request, not pinned to it. A name that
// re-resolves to a private address in between still has to present a valid
// certificate for that name, which an internal service cannot do.
//
// Runs in Node and Deno. The DNS resolver is injected.

import { isPrivateLiteralHostname } from "../../lang/checker.ts";

export const FETCH_TIMEOUT_MS = 10_000;
export const MAX_BODY_BYTES = 4_000_000;
const MAX_HOPS = 4;
const CACHE_MS = 60_000;
const USER_AGENT = "Mozilla/5.0 (compatible; WidgetDataFetcher/1.0)";

/** All A and AAAA addresses for a host name. */
export type Resolve = (host: string) => Promise<string[]>;
export type Fetched = { url: string; contentType: string; text: string };
export type FetchedBytes = { url: string; contentType: string; bytes: Uint8Array };
export type FetchOptions = { resolve: Resolve; fetchImpl?: typeof fetch; now?: () => number };

export async function assertPublicUrl(raw: string, resolve: Resolve): Promise<URL> {
  let url: URL;
  try {
    url = new URL(raw);
  } catch {
    throw new Error("That is not a valid URL.");
  }
  if (url.protocol !== "https:") throw new Error("Only https:// URLs work.");
  if (url.username || url.password) throw new Error("The URL must not contain credentials.");
  if (url.port !== "") throw new Error("The URL must use the default HTTPS port.");
  const host = url.hostname.replace(/\.$/, "");
  if (!host.includes(".") && !host.startsWith("[")) throw new Error("Only public hosts work.");
  if (/\.(local|localhost|internal|lan|home|arpa|ts\.net)$/i.test(host) || isPrivateLiteralHostname(host)) {
    throw new Error("Only public hosts work.");
  }
  if (host.startsWith("[") || /^[\d.]+$/.test(host)) return url;
  let addresses: string[];
  try {
    addresses = await resolve(host);
  } catch {
    addresses = [];
  }
  if (addresses.length === 0) throw new Error(`${host} was not found.`);
  if (addresses.some((ip) => isPrivateLiteralHostname(ip.includes(":") ? `[${ip}]` : ip))) {
    throw new Error("Only public hosts work.");
  }
  return url;
}

async function readCapped(response: Response, most = MAX_BODY_BYTES): Promise<Uint8Array> {
  if (response.body === null) return new Uint8Array();
  const reader = response.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { value, done } = await reader.read();
    if (done) break;
    size += value.length;
    if (size > most) {
      await reader.cancel().catch(() => undefined);
      throw new Error("The response is too large. Ask the source for less data.");
    }
    chunks.push(value);
  }
  const out = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) {
    out.set(chunk, offset);
    offset += chunk.length;
  }
  return out;
}

function decode(bytes: Uint8Array, contentType: string): string {
  const charset = /charset=["']?([\w-]+)/i.exec(contentType)?.[1] ?? "utf-8";
  try {
    return new TextDecoder(charset).decode(bytes);
  } catch {
    return new TextDecoder().decode(bytes);
  }
}

export type PublicFetch = (url: string, signal?: AbortSignal) => Promise<Fetched>;

/** One guarded download, as it arrives. */
export function createBytesFetch(options: FetchOptions, most = MAX_BODY_BYTES): (url: string, signal?: AbortSignal) => Promise<FetchedBytes> {
  const doFetch = options.fetchImpl ?? fetch;
  return async (raw, signal) => {
    const timeout = AbortSignal.timeout(FETCH_TIMEOUT_MS);
    const combined = signal ? AbortSignal.any([signal, timeout]) : timeout;
    let target = raw;
    for (let hop = 0; hop < MAX_HOPS; hop++) {
      const url = await assertPublicUrl(target, options.resolve);
      const response = await doFetch(url.toString(), {
        redirect: "manual",
        headers: { "user-agent": USER_AGENT, accept: "application/json, application/rss+xml, application/atom+xml, text/html;q=0.9, */*;q=0.5" },
        signal: combined,
      });
      const location = response.headers.get("location");
      if (response.status >= 300 && response.status < 400 && location) {
        await response.body?.cancel().catch(() => undefined);
        target = new URL(location, url).toString();
        continue;
      }
      if (!response.ok) {
        await response.body?.cancel().catch(() => undefined);
        throw new Error(`${url.hostname} answered ${response.status}.`);
      }
      const contentType = response.headers.get("content-type") ?? "";
      return { url: url.toString(), contentType, bytes: await readCapped(response, most) };
    }
    throw new Error("Too many redirects.");
  };
}

/** A fetcher that reuses each successful response for a minute. */
export function createPublicFetch(options: FetchOptions): PublicFetch {
  const get = createBytesFetch(options);
  const now = options.now ?? Date.now;
  const cache = new Map<string, { at: number; value: Promise<Fetched> }>();

  async function load(raw: string, signal?: AbortSignal): Promise<Fetched> {
    // A busy server often answers the second time.
    const { url, contentType, bytes } = await get(raw, signal).catch(async (error: unknown) => {
      const passing = error instanceof TypeError || (error as { name?: unknown } | null)?.name === "TimeoutError" || /answered 5\d\d\./.test(String(error));
      if (!passing || signal?.aborted) throw error;
      return await get(raw, signal);
    });
    return { url, contentType, text: decode(bytes, contentType) };
  }

  return (url, signal) => {
    for (const [key, entry] of cache) if (now() - entry.at >= CACHE_MS) cache.delete(key);
    const hit = cache.get(url);
    if (hit) return hit.value;
    const value = load(url, signal);
    cache.set(url, { at: now(), value });
    value.catch(() => cache.delete(url));
    return value;
  };
}

/** Whether robots.txt lets a general crawler read this path. */
export function robotsAllows(robots: string, path: string): boolean {
  let applies = false;
  let inAgents = false;
  let best = { length: -1, allow: true };
  for (const line of robots.split(/\r?\n/)) {
    const match = /^\s*(user-agent|allow|disallow)\s*:\s*([^#]*)/i.exec(line);
    if (!match) continue;
    const field = match[1].toLowerCase();
    const value = match[2].trim();
    if (field === "user-agent") {
      applies = (inAgents && applies) || value === "*";
      inAgents = true;
      continue;
    }
    inAgents = false;
    if (!applies || value.length === 0 || !robotsMatch(value, path)) continue;
    const allow = field === "allow";
    if (value.length > best.length || (value.length === best.length && allow)) best = { length: value.length, allow };
  }
  return best.allow;
}

function robotsMatch(rule: string, path: string): boolean {
  const anchored = rule.endsWith("$");
  const parts = (anchored ? rule.slice(0, -1) : rule).split("*");
  if (!path.startsWith(parts[0])) return false;
  let at = parts[0].length;
  for (const part of parts.slice(1)) {
    const found = path.indexOf(part, at);
    if (found < 0) return false;
    at = found + part.length;
  }
  return !anchored || at === path.length || (parts.length > 1 && path.endsWith(parts[parts.length - 1]));
}
