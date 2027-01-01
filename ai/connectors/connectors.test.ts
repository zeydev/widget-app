import assert from "node:assert/strict";
import { test } from "node:test";
import { gatherData, MAX_STEPS, type DataTool } from "../agent.ts";
import { createMuseProvider, type ToolModel, type ToolTurn } from "../providers/muse.ts";
import { CONNECTORS } from "./catalog.ts";
import { pickResponse } from "./mcp.ts";
import { OAuthError } from "./oauth.ts";
import {
  APP_REDIRECT,
  ConnectorService,
  isReadOnly,
  preregisteredClients,
  resultValue,
  toolName,
  validateCustomUrl,
  type ConnectionRecord,
  type ConnectionStore,
  type PendingAuth,
} from "./service.ts";
import { boundRefreshMinutes, isDue, MAX_SNAPSHOT_BYTES, newSource, refreshSource } from "./sources.ts";

class MemoryStore implements ConnectionStore {
  rows = new Map<string, ConnectionRecord[]>();
  pending: PendingAuth[] = [];
  async list(userId: string) { return this.rows.get(userId) ?? []; }
  async get(userId: string, id: string) { return (await this.list(userId)).find((r) => r.id === id); }
  async put(userId: string, record: ConnectionRecord) { this.rows.set(userId, [...(await this.list(userId)).filter((r) => r.id !== record.id), record]); }
  async remove(userId: string, id: string) { this.rows.set(userId, (await this.list(userId)).filter((r) => r.id !== id)); }
  async putPending(p: PendingAuth) { this.pending.push(p); }
  async takePending(state: string, userId: string) {
    const index = this.pending.findIndex(x => x.state === state && x.userId === userId);
    return index < 0 ? undefined : this.pending.splice(index, 1)[0];
  }
}

const json = (body: unknown, init: ResponseInit = {}) => new Response(JSON.stringify(body), { headers: { "content-type": "application/json" }, ...init });

/** A fake MCP server + authorization server, enough for the whole flow. */
function fakeServer(options: { pkce?: boolean; tools?: unknown[] } = {}) {
  const seen: { registration?: Record<string, unknown>; token?: URLSearchParams; calls: string[] } = { calls: [] };
  const tools = options.tools ?? [
    { name: "find-tasks", description: "Find tasks", inputSchema: { type: "object" }, annotations: { readOnlyHint: true } },
    { name: "add-task", description: "Add a task", inputSchema: { type: "object" } },
  ];
  const fetchImpl = (async (input: string | URL | Request, init: RequestInit = {}) => {
    const url = String(input);
    const auth = new Headers(init.headers).get("authorization");
    if (url === "https://mcp.example.com/mcp") {
      if (auth !== "Bearer access-1") {
        return new Response(null, { status: 401, headers: { "www-authenticate": 'Bearer resource_metadata="https://mcp.example.com/.well-known/oauth-protected-resource/mcp"' } });
      }
      const message = JSON.parse(String(init.body));
      if (message.id === undefined) return new Response(null, { status: 202 });
      seen.calls.push(message.method);
      const result = message.method === "tools/list"
        ? { tools }
        : message.method === "tools/call"
        ? { content: [{ type: "text", text: JSON.stringify({ tasks: [{ content: "Buy milk" }] }) }] }
        : { protocolVersion: "2025-06-18", capabilities: {} };
      // Answer as an SSE stream, the harder of the two shapes.
      return new Response(`event: message\ndata: ${JSON.stringify({ jsonrpc: "2.0", id: message.id, result })}\n\n`, {
        headers: { "content-type": "text/event-stream", "mcp-session-id": "sess-1" },
      });
    }
    if (url === "https://mcp.example.com/.well-known/oauth-protected-resource/mcp") {
      return json({ resource: "https://mcp.example.com/mcp", authorization_servers: ["https://auth.example.com"] });
    }
    if (url === "https://auth.example.com/.well-known/oauth-authorization-server") {
      return json({
        authorization_endpoint: "https://auth.example.com/authorize",
        token_endpoint: "https://auth.example.com/token",
        registration_endpoint: "https://auth.example.com/register",
        code_challenge_methods_supported: options.pkce === false ? ["plain"] : ["S256"],
      });
    }
    if (url === "https://auth.example.com/register") {
      seen.registration = JSON.parse(String(init.body));
      return json({ client_id: "client-1" }, { status: 201 });
    }
    if (url === "https://auth.example.com/token") {
      seen.token = new URLSearchParams(String(init.body));
      return json({ access_token: "access-1", refresh_token: "refresh-1", expires_in: 3600 });
    }
    return new Response("not found", { status: 404 });
  }) as typeof fetch;
  return { fetchImpl, seen };
}

async function connect(service: ConnectorService, store: MemoryStore) {
  const started = await service.start("u1", { customUrl: "https://mcp.example.com/mcp" });
  const state = new URL(started.authorizeUrl).searchParams.get("state")!;
  await service.complete({ code: "code-1", state }, "u1");
  return { started, state, record: (await store.list("u1"))[0] };
}

test("only the owner can consume a pending sign-in, and only once", async () => {
  const { fetchImpl, seen } = fakeServer();
  const store = new MemoryStore();
  const service = new ConnectorService({ store, fetchImpl });
  const start = await service.start("owner", { customUrl: "https://mcp.example.com/mcp" });
  const state = new URL(start.authorizeUrl).searchParams.get("state")!;
  const input = { state, code: "callback" };
  await assert.rejects(service.complete(input, "other"), OAuthError);
  assert.equal(seen.token, undefined);
  assert.equal((await store.get("owner", start.connectionId))?.status, "pending");
  const results = await Promise.allSettled([service.complete(input, "owner"), service.complete(input, "owner")]);
  assert.equal(results.filter(r => r.status === "fulfilled").length, 1);
  assert.equal((await store.get("owner", start.connectionId))?.status, "connected");
});

test("sign-in: discovery, registration, PKCE authorize URL, and code exchange", async () => {
  const { fetchImpl, seen } = fakeServer();
  const store = new MemoryStore();
  const service = new ConnectorService({ store, fetchImpl });
  const { started, record } = await connect(service, store);

  const authorize = new URL(started.authorizeUrl);
  assert.equal(authorize.origin + authorize.pathname, "https://auth.example.com/authorize");
  assert.equal(authorize.searchParams.get("code_challenge_method"), "S256");
  assert.equal(authorize.searchParams.get("client_id"), "client-1");
  assert.equal(authorize.searchParams.get("redirect_uri"), APP_REDIRECT);
  assert.equal(authorize.searchParams.get("resource"), "https://mcp.example.com/mcp");
  assert.deepEqual(seen.registration?.["redirect_uris"], [APP_REDIRECT]);
  assert.equal(seen.registration?.["token_endpoint_auth_method"], "none");
  assert.equal(seen.token?.get("grant_type"), "authorization_code");
  assert.ok((seen.token?.get("code_verifier") ?? "").length >= 43);
  assert.equal(record.status, "connected");
  assert.equal(record.tokens?.accessToken, "access-1");
  assert.equal(store.pending.length, 0, "the state is single use");
});

test("sign-in refuses a server that does not advertise PKCE S256", async () => {
  const { fetchImpl } = fakeServer({ pkce: false });
  const service = new ConnectorService({ store: new MemoryStore(), fetchImpl });
  await assert.rejects(service.start("u1", { customUrl: "https://mcp.example.com/mcp" }), (e: unknown) => e instanceof OAuthError && e.code === "no_pkce");
});

test("a replayed or unknown state is rejected", async () => {
  const { fetchImpl } = fakeServer();
  const store = new MemoryStore();
  const service = new ConnectorService({ store, fetchImpl });
  const { state } = await connect(service, store);
  await assert.rejects(service.complete({ code: "code-2", state }, "u1"), (e: unknown) => e instanceof OAuthError && e.code === "expired_state");
});

test("only read-only tools are exposed, and write tools are refused on call", async () => {
  const { fetchImpl } = fakeServer();
  const store = new MemoryStore();
  const service = new ConnectorService({ store, fetchImpl });
  const { record } = await connect(service, store);
  const tools = await service.tools("u1");
  assert.deepEqual(tools.map((t) => t.tool), ["find-tasks"]);
  assert.match(tools[0].name, /^[a-zA-Z0-9_-]{1,64}$/);
  assert.deepEqual(await service.call("u1", record.id, "find-tasks", {}), { tasks: [{ content: "Buy milk" }] });
  await assert.rejects(service.call("u1", record.id, "add-task", { content: "x" }), /not a read-only tool/);
});

test("read-only heuristics: hints win, names decide only without hints", () => {
  assert.equal(isReadOnly({ name: "send_email", annotations: { readOnlyHint: true } }), true);
  assert.equal(isReadOnly({ name: "get_page", annotations: { readOnlyHint: false } }), false);
  assert.equal(isReadOnly({ name: "get_page", annotations: { destructiveHint: true } }), false);
  assert.equal(isReadOnly({ name: "list_issues" }), true);
  assert.equal(isReadOnly({ name: "search" }), true);
  assert.equal(isReadOnly({ name: "create_issue" }), false);
  assert.equal(isReadOnly({ name: "get_and_delete" }), false);
  assert.equal(toolName("todoist", "find tasks!").length <= 64, true);
  assert.equal(toolName("x".repeat(40), "y".repeat(40)).length, 64);
});

test("results: structured content first, then JSON text, then plain text", () => {
  assert.deepEqual(resultValue({ structuredContent: { a: 1 }, content: [{ type: "text", text: "ignored" }] }), { a: 1 });
  assert.deepEqual(resultValue({ content: [{ type: "text", text: '{"b":2}' }] }), { b: 2 });
  assert.equal(resultValue({ content: [{ type: "text", text: "hello" }] }), "hello");
  assert.deepEqual(pickResponse('data: {"jsonrpc":"2.0","method":"note"}\n\ndata: {"jsonrpc":"2.0","id":3,"result":{"x":1}}\n\n', "text/event-stream", 3), { jsonrpc: "2.0", id: 3, result: { x: 1 } });
});

test("custom URLs must be public https without credentials", () => {
  assert.equal(validateCustomUrl(" https://mcp.example.com/mcp "), "https://mcp.example.com/mcp");
  for (const bad of ["http://mcp.example.com", "https://user:pw@example.com", "https://localhost/mcp", "https://192.168.1.2/mcp", "https://100.101.1.1/mcp", "nope"]) {
    assert.throws(() => validateCustomUrl(bad), OAuthError, bad);
  }
});

test("every catalog entry is well formed and ready entries have an https MCP url", () => {
  assert.equal(CONNECTORS.length, 23);
  assert.equal(new Set(CONNECTORS.map((c) => c.id)).size, CONNECTORS.length);
  for (const c of CONNECTORS) {
    assert.match(c.color, /^[0-9A-F]{6}$/i, c.id);
    if (c.kind === "ready") assert.ok(c.url?.startsWith("https://"), c.id);
  }
});

test("refresh keeps the previous value for a failed call and refuses oversized snapshots", async () => {
  const calls = [
    { alias: "s1", connectionId: "c", toolName: "t_a", tool: "a", args: {}, value: 1 },
    { alias: "s2", connectionId: "c", toolName: "t_b", tool: "b", args: {}, value: 2 },
  ];
  const source = newSource({ token: "tok", userId: "u", calls, refreshMinutes: 5, now: 0 });
  assert.equal(source.refreshMinutes, 15, "clamped to the web binding minimum");
  assert.equal(isDue(source, 14 * 60_000), false);
  assert.equal(isDue(source, 15 * 60_000), true);
  const next = await refreshSource(source, async (_c, tool) => {
    if (tool === "b") throw new Error("boom");
    return 10;
  }, 1000);
  assert.deepEqual(next.snapshot, { s1: 10, s2: 2, updatedAt: new Date(0).toISOString() }, "a failed call keeps its value and the old time");
  assert.match(next.lastError ?? "", /s2: boom/);
  const huge = await refreshSource(source, async () => "x".repeat(MAX_SNAPSHOT_BYTES), 2000);
  assert.deepEqual(huge.snapshot, source.snapshot);
  assert.equal(boundRefreshMinutes({ bindings: { web: { url: "https://s/tok", refreshMinutes: 60 } } }, "https://s/tok"), 60);
  assert.equal(boundRefreshMinutes({ bindings: { web: { url: "https://other" } } }, "https://s/tok"), undefined);
});

function scripted(turns: ToolTurn[]): ToolModel & { seen: number[] } {
  const seen: number[] = [];
  return {
    seen,
    async respond(request) {
      seen.push(request.tools.length);
      return turns.shift() ?? { text: "done", calls: [] };
    },
  };
}

const tool: DataTool = { name: "todoist_find", description: "Todoist: find", parameters: { type: "object" }, connectionId: "c1", tool: "find" };

test("data step: tool results become aliases; errors and unknown tools go back to the model", async () => {
  const model = scripted([
    { text: "", calls: [{ callId: "1", name: "todoist_find", arguments: '{"filter":"today"}' }, { callId: "2", name: "nope", arguments: "{}" }] },
    { text: "", calls: [{ callId: "3", name: "todoist_find", arguments: '{"filter":"overdue"}' }] },
  ]);
  let n = 0;
  const { calls } = await gatherData({
    model, tools: [tool], prompt: "tasks",
    call: async (_t, args) => {
      if (++n === 2) throw new Error("rate limited");
      return { filter: args["filter"] };
    },
  });
  assert.deepEqual(calls.map((c) => [c.alias, c.args]), [["s1", { filter: "today" }]]);
  assert.deepEqual(model.seen, [2, 2, 2, 2], "the tool and finish_data every turn, plus one reminder to finish");
  const looping = scripted(Array.from({ length: MAX_STEPS }, (_, i) => ({ text: "", calls: [{ callId: String(i), name: "todoist_find", arguments: "{}" }] })));
  let ran = 0;
  await gatherData({ model: looping, tools: [tool], prompt: "x", call: async () => ++ran });
  assert.deepEqual(looping.seen.slice(-2), [2, 1], "past the last step only finish_data is left");
  assert.equal(looping.seen.length, MAX_STEPS + 1);
  assert.equal(ran, 1, "the same lookup never runs twice");
});

test("data step is skipped without tools and survives a model failure", async () => {
  const never: ToolModel = { respond: async () => { throw new Error("should not run"); } };
  assert.deepEqual(await gatherData({ model: never, tools: [], prompt: "x", call: async () => 1 }), { calls: [] });
  assert.deepEqual(await gatherData({ model: never, tools: [tool], prompt: "x", call: async () => 1 }), { calls: [], missing: "the live data lookup failed" });
});

test("muse provider: sends store false and collects streamed text and function calls", async () => {
  let sent: Record<string, unknown> = {};
  const sse = (events: unknown[]) => new Response(events.map((e) => `data: ${JSON.stringify(e)}\n\n`).join("") + "data: [DONE]\n\n", { headers: { "content-type": "text/event-stream" } });
  const fetchImpl = (async (_url: string, init: RequestInit) => {
    sent = JSON.parse(String(init.body));
    return sent["tools"]
      ? sse([{ type: "response.output_text.delta", delta: "Checking" }, { type: "response.completed", response: { output: [{ type: "function_call", call_id: "c1", name: "todoist_find", arguments: '{"a":1}' }] } }])
      : sse([{ type: "response.output_text.delta", delta: '{"ok"' }, { type: "response.output_text.delta", delta: ":true}" }]);
  }) as typeof fetch;
  const muse = createMuseProvider({ baseURL: "https://api.test/v1", apiKey: "k", effort: "low", fetchImpl });
  let text = "";
  for await (const chunk of muse.stream({ system: "sys", messages: [{ role: "user", content: "hi" }] })) text += chunk;
  assert.equal(text, '{"ok":true}');
  assert.equal(sent["store"], false);
  assert.equal(sent["instructions"], "sys");
  assert.deepEqual(sent["reasoning"], { effort: "low" });
  const turn = await muse.respond({ instructions: "i", input: [], tools: [{ name: "todoist_find", description: "d", parameters: {} }] });
  assert.deepEqual(turn, { text: "Checking", calls: [{ callId: "c1", name: "todoist_find", arguments: '{"a":1}' }] });
  assert.equal((sent["tools"] as Array<{ type: string }>)[0].type, "function");
  assert.equal(sent["tool_choice"], undefined, "Meta accepts auto only, so it is never sent");
});

test("sign-in asks for read scopes when the server offers them", async () => {
  const { readScopes } = await import("./oauth.ts");
  assert.deepEqual(readScopes(["read", "write"]), ["read"]);
  assert.deepEqual(readScopes(["data:read_write"]), ["data:read_write"]);
  assert.deepEqual(readScopes(["meeting:read:search", "meeting:update:meeting", "docs:update:collaborator"]), ["meeting:read:search"]);
  assert.deepEqual(readScopes(["default"]), ["default"]);
  assert.deepEqual(readScopes(["user-read-playback-state", "user-modify-playback-state", "app-remote-control", "playlist-modify-public", "user-library-read"]), ["user-read-playback-state", "user-library-read"]);
  assert.equal(readScopes(undefined), undefined);
});

test("a pre-registered app unlocks a needs-app connector through the HTTPS bounce", async () => {
  const preregistered = preregisteredClients('{"asana":{"clientId":"a-1","clientSecret":"s-1"},"bad":{},"zoom":{"clientId":""}}');
  assert.deepEqual(preregistered, { asana: { clientId: "a-1", clientSecret: "s-1" } });
  assert.deepEqual(preregisteredClients("not json"), {});
  assert.deepEqual(preregisteredClients(undefined), {});

  const store = new MemoryStore();
  const locked = await new ConnectorService({ store }).library("u1");
  assert.equal(locked.find((c) => c.id === "asana")?.kind, "needs-app");

  const unlocked = await new ConnectorService({ store, preregistered, httpsRedirect: "https://x.example/cb" }).library("u1");
  const asana = unlocked.find((c) => c.id === "asana");
  assert.equal(asana?.kind, "ready");
  assert.equal(asana?.redirect, "https");
  assert.equal(unlocked.find((c) => c.id === "googlecalendar")?.kind, "needs-app", "no url means no unlock");
});

test("the client secret goes in the body when the server only takes client_secret_post", async () => {
  const { exchangeCode } = await import("./oauth.ts");
  const seen: { auth?: string; body?: string }[] = [];
  const fetchImpl = (async (_url: string, init: RequestInit) => {
    seen.push({ auth: (init.headers as Record<string, string>)["authorization"], body: String(init.body) });
    return new Response(JSON.stringify({ access_token: "t" }), { status: 200 });
  }) as typeof fetch;
  const meta = { resource: "https://mcp.example.com", authorizationEndpoint: "https://a", tokenEndpoint: "https://t", supportsCimd: false };
  const input = { client: { clientId: "id", clientSecret: "s3cret" }, code: "c", verifier: "v", redirectUri: "https://r", fetchImpl };
  await exchangeCode({ ...input, meta: { ...meta, secretInBody: true } });
  await exchangeCode({ ...input, meta });
  assert.equal(seen[0].auth, undefined);
  assert.match(seen[0].body!, /client_secret=s3cret/);
  assert.match(seen[1].auth!, /^Basic /);
  assert.doesNotMatch(seen[1].body!, /client_secret/);
});

test("formatted text answers become lists a widget can loop over", async () => {
  const { textRecords } = await import("./service.ts");
  assert.deepEqual(textRecords("## My Channels (1 of 1)\n\n### #general\n- **ID:** C1\n- **Archived:** No\n"), [{ title: "#general", ID: "C1", Archived: "No" }]);
  assert.deepEqual(
    textRecords("Channel: #x (C1)\n\n=== Message from Ann Lee <ann@example.com> (U1) at 2023-11-14 22:13:20 CST\nMessage TS: 1700000000.000000\n> <@U1|Ann> joined\nsecond line"),
    [{ from: "Ann Lee", Message_TS: "2023-11-14T22:13:20.000Z", text: "Ann joined second line" }],
  );
  assert.deepEqual(textRecords("### Result 1 of 1\nFrom: Ann\nText:\nHello there"), [{ title: "Result 1 of 1", From: "Ann", Text: "Hello there" }]);
  assert.equal(textRecords("# Search Results for: x\n\nNo results found."), "# Search Results for: x\n\nNo results found.");
  assert.equal(textRecords("Just a sentence: with a colon."), "Just a sentence: with a colon.");
});

test("data step: fixed values an edited widget already shows count as read", async () => {
  const facts = [{ need: "hours", from: "page", ref: "09:30 to 23:00 Europe/Paris" }];
  const finish = () => scripted([{ text: "", calls: [{ callId: "1", name: "finish_data", arguments: JSON.stringify({ facts }) }] }]);
  const run = (known?: string) => gatherData({ model: finish(), tools: [tool], prompt: "is it open now", known, call: async () => 1 });
  assert.deepEqual((await run('{"open":"9:30","close":"23:00"}')).facts, facts);
  assert.notDeepEqual((await run()).facts, facts, "nobody read these hours");
});
