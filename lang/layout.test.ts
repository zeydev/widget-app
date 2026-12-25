import assert from "node:assert/strict";
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { buildContext } from "./context.ts";
import { layoutFindings, layoutWidgetHtml } from "./layout.ts";
import { renderWidget } from "./render.ts";
import { validate } from "./validator.ts";
import type { WidgetSize } from "./types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const NOW = new Date("2026-12-10T09:30:00Z");

function designFor(layout: { [key: string]: unknown }): { [key: string]: unknown } {
  return {
    version: 1,
    name: "Geometry",
    palette: { ground: "#0A0A0B", ink: "#FFFFFF" },
    paletteDark: { ground: "#F5F0E8", ink: "#1A1712" },
    layouts: { small: layout },
  };
}

function geometry(design: { [key: string]: unknown }, size: WidgetSize = "small") {
  const ctx = buildContext(design, { now: NOW });
  const html = renderWidget(design, size, { ctx, paths: true });
  return layoutFindings(html, size);
}

const STACK = { maxWidth: "infinity", maxHeight: "infinity" };

test("the layout solver reports the canvas and boxes for a rendered widget", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [{ type: "text", value: "Hello", font: { size: 20 }, color: "ink" }],
  });
  const ctx = buildContext(design, { now: NOW });
  const html = renderWidget(design, "small", { ctx, paths: true });
  const parsed = layoutWidgetHtml(html, "small");
  assert.equal(parsed.width, 170);
  assert.equal(parsed.height, 170);
  assert.deepEqual(parsed.findings, []);
  assert.ok(parsed.boxes.length > 0);
  assert.ok(parsed.root.w > 0 && parsed.root.h > 0);
});

test("a long single line reports text-ellipsis at its node path", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "text",
        value: "A very long text that cannot fit",
        font: { size: 20, weight: "semibold" },
        color: "ink",
        lineLimit: 1,
      },
    ],
  });
  const found = geometry(design);
  const ellipsis = found.find((finding) => finding.code === "text-ellipsis");
  assert.ok(ellipsis !== undefined, JSON.stringify(found));
  assert.equal(ellipsis.path, "layouts.small.children[0]");
  assert.match(ellipsis.message, /ellipsis/);
  assert.match(ellipsis.message, /needs \d+px, has \d+px/);
  const checked = validate(design, { now: NOW });
  const finding = checked.findings.find((item) => item.code === "text-ellipsis");
  assert.ok(finding !== undefined);
  assert.equal(finding.action, "repair");
});

test("a clipped fixed-height text reports text-clipped", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "text",
        value: "A long text that wraps across several lines in this narrow widget",
        font: { size: 16 },
        color: "ink",
        clip: true,
        frame: { width: 100, height: 20 },
      },
    ],
  });
  const found = geometry(design);
  const clipped = found.find((finding) => finding.code === "text-clipped");
  assert.ok(clipped !== undefined, JSON.stringify(found));
  assert.equal(clipped.path, "layouts.small.children[0]");
  assert.match(clipped.message, /clipped/);
});

test("an element outside the canvas reports content-off-canvas", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "text",
        value: "Off the side",
        font: { size: 16 },
        color: "ink",
        offset: { x: 200, y: 0 },
      },
    ],
  });
  const found = geometry(design);
  const off = found.find((finding) => finding.code === "content-off-canvas");
  assert.ok(off !== undefined, JSON.stringify(found));
  assert.equal(off.path, "layouts.small.children[0]");
  assert.match(off.message, /outside the small widget canvas/);
});

test("overlapping text in a zstack reports text-collision", () => {
  const design = designFor({
    type: "zstack",
    background: "ground",
    frame: STACK,
    children: [
      { type: "text", value: "Overlap A", font: { size: 20 }, color: "ink" },
      { type: "text", value: "Overlap B", font: { size: 20 }, color: "ink" },
    ],
  });
  const found = geometry(design);
  const collision = found.find((finding) => finding.code === "text-collision");
  assert.ok(collision !== undefined, JSON.stringify(found));
  assert.equal(collision.path, "layouts.small.children[0]");
  assert.match(collision.message, /overlaps/);
});

test("content wider than a grid container reports content-overflow", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "zstack",
        frame: { width: 60, height: 30 },
        children: [
          { type: "text", value: "Wide text", font: { size: 20 }, color: "ink", frame: { width: 140 } },
        ],
      },
    ],
  });
  const found = geometry(design);
  const overflow = found.find((finding) => finding.code === "content-overflow");
  assert.ok(overflow !== undefined, JSON.stringify(found));
  assert.equal(overflow.path, "layouts.small.children[0]");
  assert.match(overflow.message, /Content overflows/);
});

test("safe examples and layouts produce no geometry findings", () => {
  const directory = join(here, "examples");
  const names = readdirSync(directory).filter((name) => name.endsWith(".json") && name !== "index.json").sort();
  assert.equal(names.length, 21);
  for (const name of names) {
    const design = JSON.parse(readFileSync(join(directory, name), "utf8")) as { [key: string]: unknown };
    const ctx = buildContext(design, { now: NOW });
    for (const size of ["small", "medium", "large"] as const) {
      const html = renderWidget(design, size, { ctx, dark: false, paths: true });
      const found = layoutFindings(html, size);
      assert.deepEqual(found, [], `${name} ${size}: ${JSON.stringify(found)}`);
    }
  }
});
