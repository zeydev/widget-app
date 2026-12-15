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

    const app = await fetch(`${running.url}/studio/app.js`);
    assert.equal(app.status, 200);
    assert.match(app.headers.get("content-type") ?? "", /^text\/javascript/);
    assert.match(await app.text(), /renderWidget/);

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

    const partial = await fetch(`${running.url}/ai/partial-json.ts`);
    assert.equal(partial.status, 200);
    assert.match(await partial.text(), /export function parsePartialJson/);

    const server = await fetch(`${running.url}/studio/server.ts`);
    assert.equal(server.status, 404);

    const unknown = await fetch(`${running.url}/lang/unknown.ts`);
    assert.equal(unknown.status, 404);

    const config = await fetch(`${running.url}/api/config`);
    assert.equal(config.status, 200);
    const configBody = (await config.json()) as { model: string; sizes: string[] };
    assert.equal(typeof configBody.model, "string");
    assert.deepEqual(configBody.sizes, ["small", "medium", "large"]);

    const examples = await fetch(`${running.url}/api/examples`);
    assert.equal(examples.status, 200);
    const list = (await examples.json()) as { file: string; design: unknown }[];
    assert.ok(list.length > 0);
    assert.ok(list.every((entry) => typeof entry.file === "string" && entry.design !== undefined));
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
