// Studio server tests. No network and no opencode process: a fake provider is
// injected, and the server binds to a random port on 127.0.0.1.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { mkdtemp, readFile, readdir, rm } from "node:fs/promises";
import { request as httpRequest } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { check } from "../lang/checker.ts";
import type { GenerateEvent, Provider } from "../ai/generate.ts";
import { createStudioServer } from "./server.ts";
import type { StudioServer } from "./server.ts";

const HERE = import.meta.dirname!;
const EXAMPLES = join(HERE, "..", "lang", "examples");
const NOW = new Date("2026-12-10T09:30:00Z");

type Running = {
  studio: StudioServer;
  url: string;
  port: number;
  outDir: string;
};

function smallDesign(): { [key: string]: unknown } {
  const raw = readFileSync(join(EXAMPLES, "countdown.json"), "utf8");
  const design = JSON.parse(raw) as { [key: string]: unknown };
  const layouts = design["layouts"] as { [key: string]: unknown };
  return { ...design, layouts: { small: layouts["small"] } };
}

function textProvider(text: string, chunkSize = 11): Provider {
  return {
    name: "fake",
    async *stream() {
      for (let index = 0; index < text.length; index += chunkSize) {
        yield text.slice(index, index + chunkSize);
      }
    },
  };
}

async function start(provider: Provider): Promise<Running> {
  const outDir = await mkdtemp(join(tmpdir(), "sill-studio-test-"));
  const studio = createStudioServer({ provider, outDir });
  const handle = await studio.listen(0);
  return { studio, url: handle.url, port: handle.port, outDir };
}

async function stop(running: Running): Promise<void> {
  await running.studio.close();
  await rm(running.outDir, { recursive: true, force: true });
}

function parseEvents(text: string): GenerateEvent[] {
  const events: GenerateEvent[] = [];
  for (const block of text.split("\n\n")) {
    const data = block
      .split("\n")
      .filter((line) => line.startsWith("data:"))
      .map((line) => line.slice(5).trim())
      .join("");
    if (data.length === 0) continue;
    events.push(JSON.parse(data) as GenerateEvent);
  }
  return events;
}

function rawGet(port: number, path: string): Promise<{ status: number; body: string }> {
  return new Promise((resolve, reject) => {
    const request = httpRequest({ host: "127.0.0.1", port, path, method: "GET" }, (response) => {
      let body = "";
      response.setEncoding("utf8");
      response.on("data", (chunk: string) => {
        body += chunk;
      });
      response.on("end", () => resolve({ status: response.statusCode ?? 0, body }));
    });
    request.on("error", reject);
    request.end();
  });
}

test("serves the page, browser modules, and config with the right content types", async () => {
  const running = await start(textProvider("{}"));
  try {
    const page = await fetch(`${running.url}/`);
    assert.equal(page.status, 200);
    assert.match(page.headers.get("content-type") ?? "", /^text\/html/);
    const pageText = await page.text();
    assert.match(pageText, /Sill studio/);
    assert.match(pageText, /id="bridgeToken" type="password"/);

    const app = await fetch(`${running.url}/studio/app.js`);
    assert.equal(app.status, 200);
    assert.match(app.headers.get("content-type") ?? "", /^text\/javascript/);
    const appText = await app.text();
    assert.match(appText, /renderWidget/);
    assert.match(appText, /findingFor/);
    assert.match(appText, /validate/);

    const css = await fetch(`${running.url}/studio/styles.css`);
    assert.equal(css.status, 200);
    assert.match(css.headers.get("content-type") ?? "", /^text\/css/);

    const render = await fetch(`${running.url}/lang/render.ts`);
    assert.equal(render.status, 200);
    assert.match(render.headers.get("content-type") ?? "", /^text\/javascript/);
    const renderText = await render.text();
    assert.match(renderText, /export function renderWidget/);
    assert.doesNotMatch(renderText, /export type RenderOptions/);

    const checker = await fetch(`${running.url}/lang/checker.ts`);
    assert.equal(checker.status, 200);
    assert.match(await checker.text(), /export function check/);

    for (const [path, pattern] of [
      ["/lang/policy.ts", /export function findingFor/],
      ["/lang/validator.ts", /export function validate/],
      ["/lang/layout.ts", /export function layoutFindings/],
      ["/lang/glyphs.ts", /GLYPH_WIDTHS/],
    ] as const) {
      const module = await fetch(`${running.url}${path}`);
      assert.equal(module.status, 200, path);
      assert.match(module.headers.get("content-type") ?? "", /^text\/javascript/, path);
      assert.match(await module.text(), pattern, path);
    }

    const partial = await fetch(`${running.url}/ai/partial-json.ts`);
    assert.equal(partial.status, 200);
    assert.match(await partial.text(), /export function parsePartialJson/);

    const server = await fetch(`${running.url}/studio/server.ts`);
    assert.equal(server.status, 404);

    const unknown = await fetch(`${running.url}/lang/unknown.ts`);
    assert.equal(unknown.status, 404);

    const config = await fetch(`${running.url}/api/config`);
    assert.equal(config.status, 200);
    const configBody = (await config.json()) as { model: string; sizes: string[]; requiresBridgeToken: boolean };
    assert.equal(typeof configBody.model, "string");
    assert.equal(configBody.requiresBridgeToken, false);
    assert.deepEqual(configBody.sizes, ["small", "medium", "large", "extraLarge"]);

    const examples = await fetch(`${running.url}/api/examples`);
    assert.equal(examples.status, 200);
    const list = (await examples.json()) as { file: string; design: unknown }[];
    assert.ok(list.length > 0);
    assert.ok(list.every((entry) => typeof entry.file === "string" && entry.design !== undefined));
  } finally {
    await stop(running);
  }
});

test("the studio can load every local import used by the browser renderer", async () => {
  const running = await start(textProvider("{}"));
  try {
    const pending = new Set([running.url + "/studio/app.js"]);
    for (const url of pending) {
      const response = await fetch(url);
      assert.equal(response.status, 200, new URL(url).pathname);
      assert.match(response.headers.get("content-type") ?? "", /^text\/javascript/);
      const code = await response.text();
      // The server strips type-only imports. Follow the runtime graph it sends.
      for (const [, path] of code.matchAll(/^\s*(?:import|export)\s+(?:[^;"']*?\s+from\s+)?["']([./][^"']+)["']/gm)) {
        const dep = new URL(path, url);
        assert.equal(dep.origin, new URL(running.url).origin);
        pending.add(dep.href);
      }
    }
    assert.ok(pending.has(running.url + "/lang/chart.ts"));
  } finally {
    await stop(running);
  }
});

test("rejects path traversal and files outside the studio folders", async () => {
  const running = await start(textProvider("{}"));
  try {
    for (const path of [
      "/package.json",
      "/lang/%2e%2e/package.json",
      "/studio/..%2fpackage.json",
      "/lang/..%5cpackage.json",
      "/%2e%2e%2fpackage.json",
    ]) {
      const response = await rawGet(running.port, path);
      assert.equal(response.status, 404, `expected 404 for ${path}`);
      assert.doesNotMatch(response.body, /"name":\s*"sill"/, `leaked package.json for ${path}`);
    }
  } finally {
    await stop(running);
  }
});

test("streams delta, partial, checked, and done events, then saves the session", async () => {
  const design = smallDesign();
  const checked = check(design, { now: NOW });
  assert.equal(checked.ok, true, "the fixture design must pass the checker");

  const running = await start(textProvider(JSON.stringify(design)));
  try {
    const response = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        mode: "create",
        prompt: "a countdown to Kyoto",
        sizes: ["small"],
        model: "fake/model",
      }),
    });
    assert.equal(response.status, 200);
    assert.match(response.headers.get("content-type") ?? "", /^text\/event-stream/);

    const events = parseEvents(await response.text());
    const types = events.map((event) => event.type);
    assert.ok(types.includes("delta"), "expected a delta event");
    assert.ok(types.includes("partial"), "expected a partial event");
    assert.ok(types.includes("checked"), "expected a checked event");
    assert.ok(types.includes("done"), "expected a done event");
    assert.equal(types.at(-1), "done");

    const done = events.find((event) => event.type === "done");
    assert.ok(done !== undefined && done.type === "done");
    assert.equal(done.ok, true);
    assert.equal(done.attempts, 1);
    const doneDesign = done.design as { layouts: { small?: unknown } };
    assert.ok(doneDesign.layouts.small !== undefined);

    const checkedEvent = events.find((event) => event.type === "checked");
    assert.ok(checkedEvent !== undefined && checkedEvent.type === "checked");
    assert.equal(checkedEvent.result.ok, true);
    const checkedResult = checkedEvent.result as typeof checkedEvent.result & {
      findings?: { code: string; severity: string; action: string; path: string; message: string; fix: string }[];
    };
    assert.ok(Array.isArray(checkedResult.findings), "checked event carries findings");
    const advisory = checkedResult.findings.find((finding) => finding.code === "appearance-same-both-modes");
    assert.ok(advisory !== undefined, JSON.stringify(checkedResult.findings));
    assert.equal(advisory.severity, "warning");
    assert.equal(advisory.action, "advisory");
    assert.equal(typeof advisory.fix, "string");

    const files = await readdir(running.outDir);
    assert.equal(files.length, 1);
    const saved = JSON.parse(await readFile(join(running.outDir, files[0]), "utf8")) as {
      prompt: string;
      mode: string;
      model: string;
      sizes: string[];
      attempts: number;
      ok: boolean;
      design: unknown;
      timings: { totalMs: number };
    };
    assert.equal(saved.prompt, "a countdown to Kyoto");
    assert.equal(saved.mode, "create");
    assert.equal(saved.model, "fake/model");
    assert.deepEqual(saved.sizes, ["small"]);
    assert.equal(saved.attempts, 1);
    assert.equal(saved.ok, true);
    assert.ok(saved.design !== null);
    assert.ok(saved.timings.totalMs >= 0);
  } finally {
    await stop(running);
  }
});

test("a second generation gets 409 while one is running", async () => {
  let release = (): void => undefined;
  const gate = new Promise<void>((resolve) => {
    release = resolve;
  });
  const provider: Provider = {
    name: "gated",
    async *stream() {
      yield "{";
      await gate;
      yield "}";
    },
  };

  const running = await start(provider);
  try {
    const body = JSON.stringify({
      mode: "create",
      prompt: "a slow widget",
      sizes: ["small"],
      model: "fake/model",
    });
    const first = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body,
    });
    assert.equal(first.status, 200);

    const second = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body,
    });
    assert.equal(second.status, 409);
    const secondBody = (await second.json()) as { error: string };
    assert.match(secondBody.error, /already running/i);

    release();
    const firstText = await first.text();
    assert.ok(firstText.includes('"type":"error"') || firstText.includes('"type":"checked"'));
  } finally {
    release();
    await stop(running);
  }
});

function bridgeImage(): { size: string; dark: boolean; mediaType: string; data: string } {
  return {
    size: "small",
    dark: false,
    mediaType: "image/png",
    data: Buffer.from("fake-png-bytes").toString("base64"),
  };
}

const TEST_TOKEN = "bridge-test" + "-secret";

async function startBridge(
  provider: Provider,
  rounds: { visionRounds?: number; judgeRounds?: number } = { visionRounds: 1, judgeRounds: 1 },
): Promise<Running> {
  const outDir = await mkdtemp(join(tmpdir(), "sill-bridge-test-"));
  const studio = createStudioServer({
    provider,
    outDir,
    bridge: { token: TEST_TOKEN, host: "127.0.0.1", ...rounds, renderTimeoutMs: 2000 },
  });
  const handle = await studio.listen(0);
  return { studio, url: handle.url, port: handle.port, outDir };
}

type StreamReader = {
  next: () => Promise<{ event: unknown; done: boolean }>;
  cancel: () => Promise<void>;
};

function streamReader(response: Response): StreamReader {
  const reader = response.body?.getReader();
  if (reader === null || reader === undefined) throw new Error("the stream has no body");
  const decoder = new TextDecoder();
  let buffer = "";
  return {
    async next() {
      let split = buffer.indexOf("\n\n");
      while (split < 0) {
        const chunk = await reader.read();
        if (chunk.done) return { event: undefined, done: true };
        buffer += decoder.decode(chunk.value, { stream: true });
        split = buffer.indexOf("\n\n");
      }
      const block = buffer.slice(0, split);
      buffer = buffer.slice(split + 2);
      const data = block
        .split("\n")
        .filter((line) => line.startsWith("data:"))
        .map((line) => line.slice(5).trim())
        .join("");
      if (data.length === 0) return this.next();
      return { event: JSON.parse(data) as unknown, done: false };
    },
    async cancel() {
      await reader.cancel().catch(() => undefined);
    },
  };
}

test("chat bridge adds a rectangle, returns one design and keeps both layouts on the next edit", async () => {
  const current = { ...smallDesign(), name: "My Kyoto trip" };
  const { layouts } = JSON.parse(readFileSync(join(EXAMPLES, "countdown.json"), "utf8"));
  const running = await startBridge({
    name: "fake",
    async *stream(request) {
      if (JSON.stringify(request.messages).includes("make it warmer")) {
        yield JSON.stringify({ ...current, layouts: { small: layouts.small, medium: layouts.medium }, name: "Warm Kyoto" });
      } else {
        yield JSON.stringify({ name: "Wrong", layouts: { medium: layouts.medium }, bindings: {} });
      }
    },
  }, { visionRounds: 0 });
  try {
    async function edit(prompt: string, design: unknown, sizes: string[]) {
      const response = await fetch(running.url + "/api/generate", {
        method: "POST",
        headers: { "content-type": "application/json", authorization: "Bearer " + TEST_TOKEN },
        body: JSON.stringify({ mode: "edit", current: design, prompt, sizes, supports: ["fonts", "pictures", "art"] }),
      });
      assert.equal(response.status, 200);
      const events = parseEvents(await response.text());
      const done = events.filter(e => e.type === "done");
      assert.equal(done.length, 1);
      assert.equal(done[0].ok, true);
      return done[0].design;
    }
    const both = await edit("ok can you generate another one thats rectangle", current, ["small"]);
    const expected = { ...current, layouts: { small: layouts.small, medium: layouts.medium } };
    assert.deepEqual(both, expected);
    const revised = await edit("make it warmer", both, ["small", "medium"]);
    assert.deepEqual(revised, { ...expected, name: "Warm Kyoto" });
  } finally {
    await stop(running);
  }
});

test("the bridge asks the app to render, accepts the post-back, and finishes", async () => {
  const design = smallDesign();
  const provider: Provider = {
    name: "fake",
    async *stream() {
      yield JSON.stringify(design);
    },
  };
  const running = await startBridge(provider);
  try {
    const response = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json", authorization: "Bearer " + TEST_TOKEN },
      body: JSON.stringify({ mode: "create", prompt: "a countdown", sizes: ["small"] }),
    });
    assert.equal(response.status, 200);
    const reader = streamReader(response);
    const seen: string[] = [];
    let renderID: string | undefined;
    let done: { type: string; ok?: boolean } | undefined;
    for (;;) {
      const step = await reader.next();
      if (step.done) break;
      const event = step.event as { type: string; id?: string };
      seen.push(event.type);
      if (event.type === "render-request") {
        renderID = event.id;
        const posted = await fetch(`${running.url}/api/render-back`, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            authorization: `Bearer ${TEST_TOKEN}`,
          },
          body: JSON.stringify({ id: renderID, images: [bridgeImage()] }),
        });
        assert.equal(posted.status, 200);
      }
      if (event.type === "done") {
        done = event as { type: string; ok?: boolean };
        break;
      }
    }
    await reader.cancel();
    assert.ok(seen.includes("render-request"), "the bridge must ask for renders");
    assert.ok(renderID !== undefined);
    await running.studio.close();
    const files = await readdir(running.outDir);
    assert.equal(files.length, 1);
    const record = await readFile(join(running.outDir, files[0]!), "utf8");
    assert.equal(JSON.parse(record).ok, true);
    assert.ok(!record.includes(TEST_TOKEN));
    assert.ok(done !== undefined && done.ok === true, "generation must finish after the render-back");
  } finally {
    await stop(running);
  }
});

test("bridge generation requires the token before parsing or calling a model", async () => {
  let calls = 0;
  const running = await startBridge({ name: "unused", async *stream() { calls++; yield "{}"; } });
  try {
    const config = await (await fetch(running.url + "/api/config")).json() as { requiresBridgeToken: boolean };
    assert.equal(config.requiresBridgeToken, true);
    assert.ok(!JSON.stringify(config).includes(TEST_TOKEN));
    for (const authorization of ["", "Bearer wrong"]) {
      const response = await fetch(running.url + "/api/generate", {
        method: "POST", headers: { authorization }, body: JSON.stringify({ mode: "create", prompt: "test", sizes: ["small"] }),
      });
      assert.equal(response.status, 401);
      await response.text();
    }
    assert.equal(calls, 0);
  } finally {
    await stop(running);
  }
});

test("the bridge rejects a render-back without the token", async () => {
  const running = await startBridge(textProvider("{}"));
  try {
    const response = await fetch(`${running.url}/api/render-back`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ id: "r1", images: [bridgeImage()] }),
    });
    assert.equal(response.status, 401);
  } finally {
    await stop(running);
  }
});

test("the studio without a bridge has no render-back endpoint", async () => {
  const running = await start(textProvider("{}"));
  try {
    const response = await fetch(`${running.url}/api/render-back`, {
      method: "POST",
      headers: { "content-type": "application/json", authorization: "Bearer anything" },
      body: JSON.stringify({ id: "r1", images: [bridgeImage()] }),
    });
    assert.equal(response.status, 404);
  } finally {
    await stop(running);
  }
});

test("an edit request without a current design is a 400", async () => {
  const running = await start(textProvider("{}"));
  try {
    const response = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ mode: "edit", prompt: "make it warmer", sizes: ["small"] }),
    });
    assert.equal(response.status, 400);
    const body = (await response.json()) as { error: string };
    assert.match(body.error, /current design/i);
  } finally {
    await stop(running);
  }
});

test("the bridge does not ask for a render when the design has repair findings", async () => {
  const warned = smallDesign() as { layouts: { small: { children: { color?: string }[] } } };
  warned.layouts.small.children[0].color = "#FFFFFF";
  const running = await startBridge(textProvider(JSON.stringify(warned)));
  try {
    const response = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json", authorization: "Bearer " + TEST_TOKEN },
      body: JSON.stringify({ mode: "create", prompt: "a countdown", sizes: ["small"] }),
    });
    assert.equal(response.status, 200);
    const events = parseEvents(await response.text());
    assert.ok(!events.some((event) => (event as { type: string }).type === "render-request"), "repair findings gate the render");
    assert.ok(events.some((event) => event.type === "repair"));
    const done = events.find((event) => event.type === "done");
    assert.ok(done !== undefined && done.type === "done" && done.ok === true);
  } finally {
    await stop(running);
  }
});

test("the bridge defaults to one judge round", async () => {
  const first = smallDesign();
  const revised = structuredClone(first) as { [key: string]: unknown };
  revised["name"] = "Revised countdown";
  let judgeCalls = 0;
  const provider: Provider = {
    name: "fake",
    async *stream(request) {
      if (request.system.includes("# Judging Sill widget")) {
        judgeCalls++;
        yield '{"scores": [9, 2]}';
        return;
      }
      if (request.system.includes("# Revising a Sill widget")) {
        yield JSON.stringify(revised);
        return;
      }
      yield JSON.stringify(first);
    },
  };
  const running = await startBridge(provider, {});
  try {
    const response = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json", authorization: "Bearer " + TEST_TOKEN },
      body: JSON.stringify({ mode: "create", prompt: "a countdown", sizes: ["small"] }),
    });
    assert.equal(response.status, 200);
    const reader = streamReader(response);
    const seen: string[] = [];
    let done: { type: string; ok?: boolean } | undefined;
    for (;;) {
      const step = await reader.next();
      if (step.done) break;
      const event = step.event as { type: string; id?: string; ok?: boolean };
      seen.push(event.type);
      if (event.type === "render-request" && typeof event.id === "string") {
        const posted = await fetch(`${running.url}/api/render-back`, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            authorization: `Bearer ${TEST_TOKEN}`,
          },
          body: JSON.stringify({ id: event.id, images: [bridgeImage()] }),
        });
        assert.equal(posted.status, 200);
      }
      if (event.type === "done") {
        done = event;
        break;
      }
    }
    await reader.cancel();
    assert.equal(judgeCalls, 1);
    assert.ok(seen.includes("judge"));
    assert.ok(done !== undefined && done.ok === true);
  } finally {
    await stop(running);
  }
});

test("the bridge defaults to one vision revision round", async () => {
  const design = smallDesign();
  const provider: Provider = {
    name: "fake",
    async *stream(request) {
      if (request.system.includes("# Judging Sill widget")) {
        yield '{"scores": [9, 2]}';
        return;
      }
      yield JSON.stringify(design);
    },
  };
  const running = await startBridge(provider, {});
  try {
    const response = await fetch(`${running.url}/api/generate`, {
      method: "POST",
      headers: { "content-type": "application/json", authorization: "Bearer " + TEST_TOKEN },
      body: JSON.stringify({ mode: "create", prompt: "a countdown", sizes: ["small"] }),
    });
    assert.equal(response.status, 200);
    const reader = streamReader(response);
    const seen: string[] = [];
    let done: { type: string; ok?: boolean } | undefined;
    for (;;) {
      const step = await reader.next();
      if (step.done) break;
      const event = step.event as { type: string; id?: string; ok?: boolean };
      seen.push(event.type);
      if (event.type === "render-request" && typeof event.id === "string") {
        const posted = await fetch(`${running.url}/api/render-back`, {
          method: "POST",
          headers: {
            "content-type": "application/json",
            authorization: `Bearer ${TEST_TOKEN}`,
          },
          body: JSON.stringify({ id: event.id, images: [bridgeImage()] }),
        });
        assert.equal(posted.status, 200);
      }
      if (event.type === "done") {
        done = event;
        break;
      }
    }
    await reader.cancel();
    // The widget now and at two other moments.
    assert.equal(seen.filter((type) => type === "render-request").length, 3);
    assert.equal(seen.filter((type) => type === "revise").length, 1);
    assert.ok(done !== undefined && done.ok === true);
  } finally {
    await stop(running);
  }
});

const BUILD = "11111111-2222-4333-8444-555555555555";

/** Answers once `go` is called, so a test can hang up first. */
function heldProvider(): { provider: Provider; go: () => void; aborted: () => boolean } {
  let go!: () => void;
  const ready = new Promise<void>((resolve) => { go = resolve; });
  let signal: AbortSignal | undefined;
  return {
    go, aborted: () => signal?.aborted === true,
    provider: {
      name: "fake",
      async *stream(request) {
        signal = request.signal;
        yield "";
        await Promise.race([ready, new Promise((_, reject) => request.signal?.addEventListener("abort", () => reject(new Error("stopped"))))]);
        yield JSON.stringify(smallDesign());
      },
    },
  };
}

async function leaveBuild(running: Running): Promise<(path: string, body?: object) => Promise<any>> {
  const headers = { "content-type": "application/json", authorization: `Bearer ${TEST_TOKEN}` };
  const response = await fetch(`${running.url}/api/generate`, {
    method: "POST", headers, body: JSON.stringify({ mode: "create", prompt: "a countdown", sizes: ["small"], buildID: BUILD }),
  });
  const reader = response.body!.getReader();
  await reader.read();
  await reader.cancel();
  return async (path, body = {}) =>
    await (await fetch(`${running.url}/api/${path}`, { method: "POST", headers, body: JSON.stringify({ p_build: BUILD, ...body }) })).json();
}

async function until<T>(read: () => Promise<T>, ok: (value: T) => boolean): Promise<T> {
  for (let i = 0; i < 200; i++) {
    const value = await read();
    if (ok(value)) return value;
    await new Promise((resolve) => setTimeout(resolve, 10));
  }
  throw new Error("it never happened");
}

test("a phone that left gets its finished widget from the bridge", async () => {
  const held = heldProvider();
  const running = await startBridge(held.provider);
  try {
    const call = await leaveBuild(running);
    await new Promise((resolve) => setTimeout(resolve, 50));
    assert.equal(held.aborted(), false);
    assert.deepEqual(await call("read_build"), { waiting: true, events: [] });
    held.go();
    const build = await until(() => call("read_build"), (value) => !value.waiting);
    assert.equal(build.events.at(-1).type, "done");
    assert.equal(build.events.at(-1).ok, true);
    await call("end_build", { p_stop: false });
    assert.equal(await call("read_build"), null);
  } finally {
    await stop(running);
  }
});

test("Stop ends a bridge build that no longer has a phone", async () => {
  const held = heldProvider();
  const running = await startBridge(held.provider);
  try {
    const call = await leaveBuild(running);
    await call("end_build", { p_stop: true });
    await until(async () => held.aborted(), Boolean);
    assert.equal(await call("read_build"), null);
  } finally {
    await stop(running);
  }
});
