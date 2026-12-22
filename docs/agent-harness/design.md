# Sill widget agent harness

**Status:** Draft, awaiting owner review. No code yet.

## Summary

Sill's generator designs well but works blind. It gets a prompt and the current design, returns one JSON design, and never checks whether real data exists for what it drew. Ask for "how much I lift per day" and it fills `data` with invented numbers.

This design turns the generator into a small, widget-shaped agent:

1. It sees a generated catalog of what it can read: bindings, plus the user's connected services.
2. It decides where every live value comes from before designing, and asks the user when there is no honest source.
3. It can call a few read-only tools to look at real data.
4. It streams its steps to the phone as a checklist.
5. Connected services (remote MCP servers, through OAuth) feed widgets through server-side scheduled jobs. Widgets read the results with the existing `web` binding.

The design borrows OpenCode's harness practices where they fit, and says where a widget agent should differ.

## Context

- `ai/generate.ts` runs a fixed pipeline: stream, parse, check, one checker repair, one fit repair, optional vision revision, optional judge, at most 4 attempts. It emits `delta`, `partial`, `checked`, `repair`, `revise`, `judge`, `done` and `error`.
- The prompt is `system.md` + `language.md` + `examples.json`, built into `ai/prompts.gen.ts`. `language.md` documents every binding except `web`, which is the most general data source and appears only in the key list.
- Production runs through `supabase/functions/_shared/generation.ts` (auth, credits, SSE). The debug bridge is `studio/server.ts --bridge`.
- The app (`App/SillChatSession.swift`) sends each turn as a prompt plus the current design. It renders `delta` and `partial` and ignores the step events.
- Widgets render offline in WidgetKit. The extension never fetches. Live data arrives as App Group snapshots written by the app (weather, health, web and the others).

## Goals

- Every live value in a generated design has a declared, real source, or the agent asks before designing.
- The agent's knowledge of its capabilities is generated from `lang/` and the user's connections, so it cannot drift from the checker.
- Users can connect popular services with one tap, or paste their own MCP server URL, from the phone.
- Widgets backed by a connection refresh on a schedule, optionally with a model summary (the morning email digest case).
- The phone shows clear live progress: planning, checking data, designing, checking, fixing, judging.
- No regression in design quality or the hard gates (checker-valid finals, fit warnings, suite green).

## Non-goals

- A general coding agent: no shell, no file system, no open-ended multi-step tasks.
- Running MCP servers on the phone, or local (stdio) MCP servers at all.
- Agents that take write actions on the user's behalf (sending mail, creating tasks) in v1.
- Changing how widgets render.

## How a widget agent differs from a coding agent

| Concern | Coding agent (OpenCode) | Widget agent (Sill) |
|---|---|---|
| Output | Many file edits over many steps | One design JSON, checked by a deterministic checker |
| Loop | Up to `agent.steps`, parallel tool fibers | Short and bounded: plan, at most 3 tool steps, design, check and repair |
| Tools | Dozens, discovered lazily through Code Mode | Fewer than 10, all read-only at build time |
| Context | Grows until it is compacted | The design is the state. The request is small every turn |
| Latency | Minutes are fine | Seconds matter, because someone is holding a phone |
| Truth check | Tests the agent runs | The checker plus renders, already in place |

The design copies OpenCode's structure (catalog, permissions, events, retries, question tool). It does not copy its scale: no Code Mode, no subagents, no long transcripts.

## Proposed design

### 1. Capability catalog (generated)

`scripts/build-prompts.ts` emits a `CAPABILITIES` block from `lang/` (binding keys, fields, required config, limits). At request time the server appends the user's connections. Each entry is one line: name, what it gives, what setup it needs. Full schemas load only when used. This follows OpenCode's Code Mode catalog (names first, `search()` for signatures) and the on-demand MCP plugin on this PC (one-line group descriptions, connect on demand).

Example lines:

```
health: today's steps, sleep, heart, workouts. Needs bindings.health.metrics. On device.
state: values the user taps into the widget with buttons. No setup.
feed: values a Shortcut pushes. Needs bindings.feed.mappings.
web: any public JSON URL, refreshed every 15 minutes or more. Needs url + mappings.
notion (connected): query_database, get_page. Read-only.
```

The `web` section is added to `language.md` either way. That is a bug fix.

### 2. Data plan before design

The first model step returns a short data plan instead of jumping straight to the design:

```json
{"type":"plan","subject":"daily lifting volume",
 "values":[{"name":"kg lifted today","source":"state","why":"user logs sets by tapping"}],
 "ask":null}
```

Rules in `system.md`:

- Each live value comes from a catalog source.
- A static `data` value is allowed only when the user typed it.
- `health`, `calendar` and similar sources are never faked.
- When no source fits, set `ask` instead of guessing.

The lift example produces an ask with options "Tap to log on the widget", "From a Shortcut or app", "From a web page or API", and "Something else". Plain requests with an obvious source (a countdown, the weather) skip straight to the design inside the same call, so there is no extra round trip.

### 3. Ask turn

`ask` mirrors OpenCode's question tool: a question, 2 to 4 options, and a free-text option the app adds itself. The run ends with an `ask` event. The user's answer arrives as the next turn, with the plan carried in the brief (section 6). Turns are already request/response, so the run doesn't need to pause and resume on a Deferred the way OpenCode's does.

### 4. Tools (build time, read-only)

| Tool | Purpose |
|---|---|
| `test_fetch(url, mappings)` | Fetch a public JSON URL through the same address policy and caps as the app's web fetcher, and return the mapped values. The model designs for real fields. |
| `<connector>_<tool>` | Read-only tools from the user's connected MCP servers (`readOnlyHint`), namespaced as in OpenCode. Used to sample real data shapes. |
| `render_preview` | The existing vision-revision render, exposed as a step. |

Harness rules taken from OpenCode:

- Tool output is truncated, with a cap of about 8 KB, since widget data is small.
- A tool error goes back to the model as content.
- At most 3 tool steps. On the last step tools are disabled and the model must design.
- Model calls retry with exponential backoff from 2s, capped at 10s per gap, honouring `retry-after`.

Tool calling needs a provider that supports it. Production calls the Muse API directly; the CLI providers in `ai/providers/` are for local testing only. On 2026-12-21, muse-ember-1.1 returned correct OpenAI-style `tool_calls` through the local proxy. Production target (Meta Model API docs, `dev.meta.ai/docs/tool-calling`, read 2026-12-21): use the Responses API. Developer tools run in our app (`function_call` out, `function_call_output` back with `previous_response_id`). There is no documented hosted MCP tool, so Sill stays the MCP client. Connector tools go in with `defer_loading: true` plus one `{"type":"tool_search"}`, so the model sees names and descriptions and loads schemas on demand. Limits: `tool_choice` is `auto` only, arguments are not guaranteed to validate (check them ourselves), and tool names match `^[a-zA-Z0-9_.-]+$` with at most one dot. Only the provider file depends on this format. A model without tool support falls back to plan, ask and design.

### 5. Step events

`GenerateEvent` gains `step` events shaped like OpenCode's: `{type:"step", id, label, state: "running"|"done"|"failed"}`, plus `{type:"tool", id, name, state}` and `{type:"ask", question, options}`. Deltas stay ephemeral. Step `done` events are durable, so a reconnecting client can replay the checklist. The app renders one row per step with a spinner, check or cross, and respects Reduce Motion. The labels already exist in the current events: Planning, Checking data, Designing, Checking, Fixing, Reviewing, Picking the best.

### 6. Context: a brief, not compaction

OpenCode compacts a growing transcript into a template summary (Objective, Decisions, Work state, Next move) and keeps the newest 15k tokens verbatim. Sill doesn't need the general machinery, because the design itself is the state. Each request carries:

- the cached system prompt and catalog,
- the current design,
- a **brief** of about 150 words, updated by the model each turn: subject, chosen data sources, style decisions, rejected ideas, pending asks,
- the last 4 user turns verbatim.

Older turns drop off, and the brief carries their facts. This keeps requests small and fast on every turn, which is what OpenCode's ceiling exists to protect.

### 7. Connectors (remote MCP through OAuth)

```
Phone                      Sill backend (Supabase)                 MCP server
tap "Notion" ----------->  start OAuth (PKCE, CIMD client id) --->  sign-in page
ASWebAuthenticationSession  <---- code via sill:// callback
                           exchange code, store tokens (Vault) <--  tokens
chat: "my reading list" -> agent sees notion_* tools; samples -->   tools/call
                           design + source spec saved
scheduler (cron) -------->  call tool, optional summarize -------->  tools/call
                           write per-widget snapshot JSON
widget's web binding  <--  app fetches snapshot, App Group, render
```

- **Library:** a curated list of official remote MCP servers, plus a hosted aggregator for providers whose APIs need a verified app (Gmail's read scope is restricted and requires Google's security assessment). The user sees one list.
- **Custom URL:** discovery through Protected Resource Metadata (RFC 9728). The client identifies itself with a Client ID Metadata Document at a Sill HTTPS URL, which the current MCP spec prefers, so there is no per-server registration. Dynamic registration is the fallback, and an API key or no auth covers simple servers. PKCE with S256 is required, and the client refuses servers that don't advertise it, per the spec.
- **Transport:** Streamable HTTP only, the same as OpenCode.
- **Timeouts:** connect 30s, list 30s, call 30s. A 401 marks the connection `needs_auth` and the app shows Reconnect, following OpenCode's status values.

### 8. Scheduled sources

A design can carry a `source` spec, stored next to the widget and owned by the server:

```json
{"connector":"gmail","tool":"search_threads","args":{"query":"newer_than:1d"},
 "transform":{"summarize":"3 lines, sender and gist, most important first"},
 "schedule":"daily 07:00", "shape":{"lines":"array of strings"}}
```

A cron edge function runs due sources:

1. Call the tool, read-only only.
2. Optionally run one small summarize call with the declared output shape. The checker validates the shape.
3. Write the snapshot to a per-widget endpoint.

The widget reads it with a `web` binding pointed at that endpoint, so WidgetKit and the strict decoder don't change. Refresh frequency and summarize calls are gated by plan, because each run costs money.

## Interfaces and data changes

- `ai/`: catalog block, plan/ask envelope, brief, step/tool/ask events, the tool loop. Additive to `GenerateEvent`.
- `lang/`: a checker rule that flags live-looking `data` constants with no user source (warning first), and a `source` spec schema.
- Backend: tables `connections` (user, server URL, status, scopes, vault ref), `widget_sources` (widget, connector, tool, args, transform, schedule, last run). Edge functions `connect-start`, `connect-callback`, `run-sources`. Endpoint `GET /source/<widget>` for snapshots.
- App: Connectors screen, ask chips in chat, step checklist, Reconnect state.
- `CONTRACT.md`: an Accepted change entry for the new events and the source spec. **Packages and App work needs owner approval** (see Decision).

## Alternatives considered

- **A full general agent with Code Mode, as in OpenCode.** It's powerful, but slow for a phone chat, its long transcripts need compaction, and the checker-centred pipeline would lose its tight repair loop. It loses on latency and quality control.
- **An MCP client on the phone.** iOS can make the HTTPS calls, but background refresh is unreliable, tokens would sit on the device, and summaries would need a model on the device. It fails the scheduled-widget goal.
- **Aggregator only (one hosted connector service).** Fastest to ship and already carries Google's verification. But every call goes through a third party with its own pricing, and it doesn't cover paste-your-own-server. It's kept as a provider inside the library, not as the whole design.
- **Native integration per service.** It doesn't scale. MCP exists to avoid exactly this.
- **Tool calling for everything, including asks.** CLI providers don't all support tools. A JSON envelope for plan and ask works with every provider, and tools stay optional.

## Tradeoffs

- The plan step adds a few hundred output tokens to each first turn. When the source is obvious, the plan and the design come in one reply, so there is no extra round trip.
- The brief loses detail that a full transcript would keep. That's acceptable, because the design JSON holds the visual state exactly.
- Server-held OAuth tokens give Sill a security responsibility and change the privacy label. That's the price of scheduled refresh.
- Read-only build tools mean the agent can't create the Notion database for you. Write tools with confirmation are a later step.

## Cross-cutting concerns

- **Security:** tokens live in Supabase Vault and never reach the phone or the model. The scheduler only calls tools with `readOnlyHint`. Tool output is treated as data: the summarize prompt says so, and summaries are shape-checked, which limits prompt injection from email. `test_fetch` reuses the web fetcher's address policy (public addresses only, size and time caps).
- **Privacy:** connected data is processed server-side. Update the privacy policy, App Store labels and in-app consent per connector. Account deletion removes connections, sources and snapshots, and keeps the existing `deleted`/`not_deleted`/`unknown` contract.
- **Cost:** source runs and summaries count against credits. The minimum interval is 15 minutes, matching `web`, and summaries are daily by default.
- **Observability:** each step and tool call is logged with duration and outcome. Evals gain a "data honesty" score.
- **Reliability:** a failed source run keeps the last snapshot, and the widget shows its age. Three failures in a row mark the connection `needs_auth` or `failed` and notify the user.

## Rollout

| Phase | Scope | Where | Gate |
|---|---|---|---|
| 0 | `web` docs, generated catalog, data-source rules, plan/ask envelope, brief. Evals: 10 "no honest source" prompts must ask, 0 invented live values, no score regression | `ai/`, `lang/`, `evals/`, `studio/` (bridge) | Suite green, reviewer score holds |
| 1 | Step checklist and ask chips in the app, new SSE events in production | App, `_shared/generation.ts`, CONTRACT | Owner approval; UI tests |
| 2 | Tool loop with `test_fetch` | `ai/`, backend | Real-shape evals |
| 3 | Connectors: library, OAuth, Vault, build-time sampling | Backend, App | Security review (`docs/SECURITY.md`) |
| 4 | Scheduled sources and summaries | Backend, `lang/` | Cost cap, privacy copy |
| 5 | Paste-your-own MCP URL | Backend, App | Spec conformance tests |

Phase 0 sits inside the current branch scope and can start right after approval. Each later phase can be shipped and backed out on its own.

## Open questions

1. Which connectors go in the launch library? Proposed list in [connectors.md](connectors.md).
2. Aggregator choice and its pricing, plus whether its data path is acceptable for launch.
3. How a widget authenticates to its snapshot endpoint: the user's token from the app, or a per-widget secret URL. This affects CONTRACT.
4. Do scheduled summaries count as premium only?
5. Should write tools with in-chat confirmation come in v1 or later?

## Decision

Recommended: approve Phase 0 now, inside the current branch scope. Review phases 1 to 5 as a direction, and approve each one separately before any App, Packages or backend work. Reviewer: owner.

## Public web data

An MCP server is for a service the user signs in to. Public data (prices, scores, rates, news, any website) needs no connector: the data step finds a source and tests it.

1. `ai/web/catalog.ts` lists free sources that need no key. The model tries these first.
2. `web_search` finds others, through the hosted `web_search` tool of the Responses API. Meta documents it for Muse. Through the local proxy only GPT and Claude really search, so the bridge uses `SILL_SEARCH_MODEL` (default `gpt-6-luna`).
3. `open_page` shows a page's text, tables and feeds. `fetch_source` tests JSON, RSS or Atom, or values from a page. Only `fetch_source` results can feed a widget.
4. The checker step (`bindingIssues` in `ai/live-data.ts`) rejects a design that binds an untested URL, maps a path that is not in the answer, or ignores the data. With no source, the design is told to show `--`, never an invented value.

Refresh: one plain JSON source is fetched by the phone. Everything else goes through the private source URL and is replayed on the server with no model. A page value is found by the text around it. If that text is gone, the last good value stays and `updatedAt` keeps its old time.

Safety: HTTPS on the default port only, private addresses refused by name and by DNS on every redirect, size and time limits, robots.txt respected for pages. Page text is data, never instructions. Public lookups switch off once a connected app was read, so a page cannot make the model leak private data through a URL.

Sources a widget has not loaded for 14 days are no longer refreshed (`widget_sources.read_at`).

## Testing without a phone

`npm run live` starts the real bridge, sends prompts as the app does, then acts as the phone: it fetches the widget's URL, maps the values and renders the design. It then changes the data and checks that the widget follows and that no old number was typed into the design. `npm run live -- sources`, `prompts`, `apps` and `ask "<prompt>"` run one part. Pictures go to `out/live/`. It needs the local CLI proxy, so it does not run in CI. It uses the TypeScript renderer, so it does not test WidgetKit, the Swift fetcher or background refresh timing.
