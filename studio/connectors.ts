// Connector routes and the data step for the personal bridge.
//
// Routes (all but /source and the loopback callback need the bridge token):
//   GET    /api/connectors              library with status
//   POST   /api/connectors/start        {connectorId} | {customUrl} -> {authorizeUrl}
//   POST   /api/connectors/complete     {code, state} from sill://connectors/callback
//   DELETE /api/connectors/<id>         disconnect
//   GET    /api/connectors/callback     loopback redirect for desktop sign-in tests
//   GET    /source/<token>              a widget's data snapshot (token is the secret)
//
// Sources refresh every minute when due. The widget can only fetch a public
// HTTPS URL, so live sources need SILL_SOURCE_BASE_URL (for example a
// Tailscale Funnel URL ending in /source). Without it the data step still
// runs and the design gets a one-time snapshot.

import type { IncomingMessage, ServerResponse } from "node:http";
import { lookup } from "node:dns/promises";
import { prepareLiveData, type LiveData } from "../ai/live-data.ts";
import { createWebTools, WEB_CONNECTION, type Search } from "../ai/web/tools.ts";
import { ConnectorService, preregisteredClients } from "../ai/connectors/service.ts";
import { isDue, refreshSource } from "../ai/connectors/sources.ts";
import type { ToolModel } from "../ai/providers/muse.ts";
import { FileConnectorStore } from "./connector-store.ts";

export const BRIDGE_USER = "bridge";

export type ConnectorBridgeOptions = {
  token: string;
  toolModel: ToolModel;
  /** Web search. Without it only known sources and given URLs are used. */
  search?: Search;
  store?: FileConnectorStore;
  sourceBase?: string;
  httpsRedirect?: string;
  loopbackRedirect?: string;
  fetchImpl?: typeof fetch;
};

function send(res: ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" });
  res.end(JSON.stringify(body));
}

async function body(req: IncomingMessage): Promise<Record<string, unknown>> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of req) {
    size += (chunk as Buffer).length;
    if (size > 64 * 1024) throw new Error("Body too large.");
    chunks.push(chunk as Buffer);
  }
  const text = Buffer.concat(chunks).toString("utf8");
  const parsed = text.length > 0 ? JSON.parse(text) : {};
  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error("Body must be a JSON object.");
  return parsed;
}

export function createConnectorBridge(options: ConnectorBridgeOptions) {
  const store = options.store ?? new FileConnectorStore();
  const preregistered = preregisteredClients(process.env.SILL_CONNECTOR_CLIENTS);
  const desktopService = options.loopbackRedirect
    ? new ConnectorService({ store, fetchImpl: options.fetchImpl, redirectOverride: options.loopbackRedirect, preregistered })
    : undefined;
  const service = new ConnectorService({ store, fetchImpl: options.fetchImpl, httpsRedirect: options.httpsRedirect, preregistered });

  const web = createWebTools({
    search: options.search,
    fetchImpl: options.fetchImpl,
    resolve: async (host) => (await lookup(host, { all: true })).map((entry) => entry.address),
  });
  const callTool = (userId: string, connectionId: string, tool: string, args: Record<string, unknown>, signal?: AbortSignal): Promise<unknown> =>
    connectionId === WEB_CONNECTION ? web.call(tool, args, signal) : service.call(userId, connectionId, tool, args, signal);

  const authorized = (req: IncomingMessage): boolean =>
    options.token.length > 0 && req.headers["authorization"] === `Bearer ${options.token}`;

  /** Returns true when the request was a connector route. */
  async function handle(req: IncomingMessage, res: ServerResponse, url: URL): Promise<boolean> {
    const path = url.pathname;

    if (req.method === "GET" && path.startsWith("/source/")) {
      const source = await store.source(path.slice("/source/".length));
      if (source === undefined) send(res, 404, { error: "not_found" });
      else send(res, 200, source.snapshot);
      return true;
    }

    if (req.method === "GET" && path === "/api/connectors/callback") {
      const code = url.searchParams.get("code");
      const state = url.searchParams.get("state");
      res.writeHead(200, { "Content-Type": "text/html; charset=utf-8" });
      if (!code || !state || desktopService === undefined) {
        res.end("<p>Sign-in was cancelled or is missing its code.</p>");
        return true;
      }
      try {
        await desktopService.complete({ code, state }, BRIDGE_USER);
        res.end("<p>Connected. You can close this tab.</p>");
      } catch (error) {
        res.end(`<p>Sign-in failed: ${String(error instanceof Error ? error.message : error).replace(/</g, "&lt;")}</p>`);
      }
      return true;
    }

    if (!path.startsWith("/api/connectors")) return false;
    if (!authorized(req)) {
      send(res, 401, { error: "unauthorized" });
      return true;
    }

    try {
      if (req.method === "GET" && path === "/api/connectors") {
        send(res, 200, { connectors: await service.library(BRIDGE_USER) });
      } else if (req.method === "POST" && path === "/api/connectors/start") {
        const input = await body(req);
        const desktop = input["desktop"] === true && desktopService !== undefined;
        const started = await (desktop ? desktopService! : service).start(BRIDGE_USER, {
          connectorId: typeof input["connectorId"] === "string" ? input["connectorId"] : undefined,
          customUrl: typeof input["customUrl"] === "string" ? input["customUrl"] : undefined,
        });
        send(res, 200, started);
      } else if (req.method === "POST" && path === "/api/connectors/complete") {
        const input = await body(req);
        if (typeof input["code"] !== "string" || typeof input["state"] !== "string") {
          send(res, 400, { error: "code and state are required" });
        } else {
          const done = await service.complete({ code: input["code"], state: input["state"] }, BRIDGE_USER);
          send(res, 200, { connectionId: done.connectionId });
        }
      } else if (req.method === "DELETE" && path.startsWith("/api/connectors/")) {
        await service.disconnect(BRIDGE_USER, decodeURIComponent(path.slice("/api/connectors/".length)));
        send(res, 200, { ok: true });
      } else {
        send(res, 404, { error: "not_found" });
      }
    } catch (error) {
      const code = (error as { code?: string }).code ?? "failed";
      send(res, 400, { error: code, message: error instanceof Error ? error.message : String(error) });
    }
    return true;
  }

  /** Runs the data step for an authorized generate request. */
  async function dataStep(input: {
    prompt: string;
    current?: unknown;
    earlier?: string[];
    timeZone?: string;
    canAsk?: boolean;
    connectorCards?: boolean;
    noConnectors?: boolean;
    pictures?: boolean;
    drawings?: boolean;
    pen?: boolean;
    sizes?: string[];
    signal?: AbortSignal;
    onEvent?: Parameters<typeof prepareLiveData>[0]["onEvent"];
  }): Promise<LiveData> {
    return await prepareLiveData({
      ...input,
      model: options.toolModel,
      connectionLibrary: !input.noConnectors && input.connectorCards ? () => service.library(BRIDGE_USER) : undefined,
      connectorTools: input.noConnectors ? [] : await service.tools(BRIDGE_USER, input.signal),
      callConnector: (connectionId, tool, args, signal) => input.noConnectors ? Promise.reject(new Error("Apps unavailable")) : service.call(BRIDGE_USER, connectionId, tool, args, signal),
      web,
      sourceBase: input.noConnectors ? undefined : options.sourceBase,
      userId: BRIDGE_USER,
      saveSource: (source) => store.putSource(source),
      readSource: input.noConnectors ? undefined : (token) => store.source(token),
      // Older apps send no zone. The bridge PC sits next to the phone.
      timeZone: input.timeZone ?? Intl.DateTimeFormat().resolvedOptions().timeZone,
    });
  }

  let timer: ReturnType<typeof setInterval> | undefined;
  let running = false;
  async function refreshDue(): Promise<void> {
    if (running) return;
    running = true;
    try {
      const now = Date.now();
      for (const source of (await store.sources()).filter((s) => isDue(s, now))) {
        const next = await refreshSource(source, (connectionId, tool, args) => callTool(source.userId, connectionId, tool, args), now);
        await store.putSource(next);
      }
    } finally {
      running = false;
    }
  }

  return {
    handle,
    dataStep,
    callConnector: (connectionId: string, tool: string, args: Record<string, unknown>) => service.call(BRIDGE_USER, connectionId, tool, args),
    authorized,
    refreshDue,
    startRefreshLoop(intervalMs = 60_000) {
      timer ??= setInterval(() => void refreshDue().catch(() => {}), intervalMs);
    },
    stop() {
      if (timer) clearInterval(timer);
      timer = undefined;
    },
  };
}
