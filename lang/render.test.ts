import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { buildContext } from "./context.ts";
import { renderWidget, widgetCss } from "./render.ts";
import type { WidgetSize } from "./types.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");
const NOW = new Date("2026-12-10T09:30:00Z");

function loadJson(path: string): any {
  return JSON.parse(readFileSync(path, "utf8"));
}

function render(design: any, size: WidgetSize, dark = false): string {
  const ctx = buildContext(design, { now: NOW });
  return renderWidget(design, size, { ctx, dark });
}

function minimal(layout: any, extra: Record<string, unknown> = {}): any {
  return {
    version: 1,
    name: "Render test",
    data: {},
    palette: { ground: "#FFFFFF", ink: "#000000", accent: "#2447F9" },
    layouts: { small: layout },
    ...extra,
  };
}

const index = loadJson(join(here, "examples", "index.json"));

test("every example renders at every size in light and dark", () => {
  for (const entry of index) {
    const design = loadJson(join(here, "examples", entry.file));
    for (const size of ["small", "medium", "large"] as WidgetSize[]) {
      for (const dark of [false, true]) {
        const html = render(design, size, dark);
        const where = `${entry.file} ${size} ${dark ? "dark" : "light"}`;
        assert.equal(typeof html, "string", where);
        assert.ok(html.startsWith("<div"), `${where}: output must be a fragment`);
        assert.ok(html.includes("sill-widget"), `${where}: missing widget class`);
        assert.ok(!html.includes("undefined"), `${where}: contains undefined`);
        assert.ok(!html.includes("NaN"), `${where}: contains NaN`);
        assert.ok(!html.includes("[object Object]"), `${where}: contains object leak`);
        assert.ok(!html.includes("[object Map]"), `${where}: contains map leak`);
      }
    }
  }
});

test("text is escaped and never rendered as HTML", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "text",
        value: "{{ data.evil }}",
        font: { size: 14, weight: "regular" },
        color: "ink",
      },
    ],
  });
  design.data = { evil: '<script>alert("x")</script>' };
  const html = render(design, "small");
  assert.ok(html.includes("&lt;script&gt;alert(&quot;x&quot;)&lt;/script&gt;"), html);
  assert.ok(!html.includes("<script>"), "raw script tag leaked into the output");
});

test("a false if removes the node", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      { type: "text", value: "kept", font: { size: 12 }, color: "ink" },
      { type: "text", value: "gone", font: { size: 12 }, color: "ink", if: "false" },
    ],
  });
  const html = render(design, "small");
  assert.ok(html.includes("kept"), html);
  assert.ok(!html.includes("gone"), html);
});

test("foreach binds item and index and respects the cap", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "foreach",
        items: "data.items",
        child: {
          type: "text",
          value: "item-{{ index }}",
          font: { size: 12 },
          color: "ink",
        },
      },
    ],
  });
  design.data = { items: Array.from({ length: 25 }, (_, i) => i) };
  const html = render(design, "small");
  assert.ok(html.includes("item-0"), html);
  assert.ok(html.includes("item-19"), html);
  assert.ok(!html.includes("item-20"), "foreach rendered past MAX_LIST_ITEMS");
});

test("bars highlight one bar and dim the rest to 35 percent", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "bars",
        values: "data.values",
        color: "accent",
        highlightIndex: 1,
        gap: 4,
        radius: 2,
        frame: { height: 40, maxWidth: "infinity" },
      },
    ],
  });
  design.data = { values: [1, 3, 2] };
  const html = render(design, "small");
  assert.equal((html.match(/opacity:0\.35/g) ?? []).length, 2, html);
  assert.equal((html.match(/opacity:1/g) ?? []).length, 1, html);
});

test("maxWidth infinity shape in a row flexes instead of overflowing", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "hstack",
        spacing: 8,
        children: [
          { type: "text", value: "L", font: { size: 12 }, color: "ink" },
          { type: "shape", shape: "capsule", fill: "accent", frame: { height: 2, maxWidth: "infinity" } },
          { type: "text", value: "R", font: { size: 12 }, color: "ink" },
        ],
      },
    ],
  });
  const html = render(design, "small");
  assert.ok(html.includes("flex-basis:0%"), html);
});

test("paletteDark overrides palette in dark mode only", () => {
  const design = minimal(
    {
      type: "vstack",
      background: "ground",
      children: [{ type: "text", value: "x", font: { size: 12 }, color: "ink" }],
    },
    { paletteDark: { ground: "#000000", ink: "#FFFFFF", accent: "#8FA2FF" } },
  );
  design.palette = { ground: "#FFFFFF", ink: "#111111", accent: "#2447F9" };
  const light = render(design, "small", false);
  const dark = render(design, "small", true);
  assert.ok(light.includes("background-color:#FFFFFF"), light);
  assert.ok(!light.includes("background-color:#000000"), "dark palette leaked into light mode");
  assert.ok(dark.includes("background-color:#000000"), dark);
  assert.ok(!dark.includes("background-color:#FFFFFF"), "light palette leaked into dark mode");
});

test("a missing size renders a neutral placeholder instead of throwing", () => {
  const design = minimal({
    type: "text",
    value: "small only",
    font: { size: 12 },
    color: "ink",
  });
  const html = render(design, "medium");
  assert.ok(html.includes("No medium layout"), html);
  assert.ok(html.startsWith("<div"), html);
});

test("a symbol retains its intrinsic size in a top-trailing flexible frame", () => {
  const design = minimal({
    type: "zstack",
    children: [{
      type: "symbol",
      name: "cloud.heavyrain.fill",
      color: "accent",
      fontSize: 24,
      frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "topTrailing" },
    }],
  });
  assert.match(render(design, "small"), /justify-content:flex-end;align-items:flex-start;width:100%;height:100%;[^"]*"><div style="width:24px;height:24px;/);
});

test("an unknown symbol renders the rounded square fallback", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [{ type: "symbol", name: "not.a.real.symbol", color: "ink", fontSize: 20 }],
  });
  const html = render(design, "small");
  assert.ok(html.includes("border-radius:24%"), html);
  assert.ok(!html.includes("undefined"), html);
});

test("minimumScaleFactor shrinks text by the width estimate", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "text",
        value: "A very long line that cannot possibly fit",
        font: { size: 40, weight: "regular" },
        color: "ink",
        lineLimit: 1,
        minimumScaleFactor: 0.4,
        frame: { width: 120 },
      },
    ],
  });
  const html = render(design, "small");
  const match = html.match(/font-size:([0-9.]+)px/);
  assert.ok(match, html);
  const size = Number(match[1]);
  assert.ok(size < 40, `font did not shrink: ${size}`);
  assert.ok(size >= 16 - 0.01, `font shrank below the floor: ${size}`);
});

test("a button renders inert label and symbol content", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "button",
        label: "+1 glass",
        symbol: "plus",
        action: "increment",
        stateKey: "glasses",
        amount: 1,
        background: "accent",
        cornerRadius: 10,
        padding: { horizontal: 12, vertical: 8 },
      },
    ],
  });
  const html = render(design, "small");
  assert.ok(html.includes("+1 glass"), html);
  assert.ok(html.includes("<svg"), html);
  assert.ok(!html.includes("#FF3B30"), html);
});

test("button tracker renders state glasses count", () => {
  const design = loadJson(join(here, "examples", "button-tracker.json"));
  const ctx = buildContext(design, {
    now: NOW,
    state: { values: { glasses: 3 }, changedAt: { glasses: NOW } },
  });
  const html = renderWidget(design, "small", { ctx });
  assert.ok(html.includes("3 of 8"), html);
  assert.ok(html.includes("750"), html);
});

test("a button label uses adaptive primary in dark mode", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "button",
        label: "+1 glass",
        symbol: "plus",
        action: "increment",
        stateKey: "glasses",
        amount: 1,
        background: "accent",
        cornerRadius: 10,
        padding: { horizontal: 12, vertical: 8 },
      },
    ],
  });
  const light = render(design, "small", false);
  const dark = render(design, "small", true);
  assert.ok(light.includes("font-weight:600;line-height:1.2;color:#000000"), light);
  assert.ok(dark.includes("font-weight:600;line-height:1.2;color:#FFFFFF"), dark);
});

test("widgetCss returns shared scoped styles", () => {
  const css = widgetCss();
  assert.ok(css.includes(".sill-widget"));
  assert.ok(css.includes("box-sizing:border-box"));
});
