import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { buildContext } from "./context.ts";
import { renderHasErrorBox, renderHasMissingLayout, renderWidget, widgetCss } from "./render.ts";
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

test("render failures use dedicated markers rather than color or text substrings", () => {
  const red = minimal({
    type: "vstack",
    background: "ground",
    children: [{ type: "text", value: "Alert", font: { size: 14 }, color: "ink" }],
  });
  red.palette = { ground: "#FFFFFF", ink: "#FF3B30" };
  const redHtml = render(red, "small");
  assert.ok(redHtml.includes("#FF3B30"), redHtml);
  assert.equal(renderHasErrorBox(redHtml), false);

  const spoof = minimal({
    type: "vstack",
    background: "ground",
    children: [{ type: "text", value: 'data-sill-error-box="true" No small layout', font: { size: 12 }, color: "ink" }],
  });
  const spoofHtml = render(spoof, "small");
  assert.equal(renderHasErrorBox(spoofHtml), false);
  assert.equal(renderHasMissingLayout(spoofHtml), false);

  const broken = render(minimal({ type: "vstack", children: [null] }), "small");
  assert.equal(renderHasErrorBox(broken), true);
  const missing = render(red, "medium");
  assert.equal(renderHasMissingLayout(missing), true);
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

test("single lines reserve space for wide glyphs before the ellipsis is drawn", () => {
  const size = (value: string, width: number, more: object = {}) => {
    const html = render(minimal({ type: "text", value, font: { size: 12.5, weight: "semibold" },
      lineLimit: 1, minimumScaleFactor: 0.88, frame: { width }, ...more }), "small");
    return Number(/font-size:([\d.]+)px/.exec(html)?.[1]);
  };
  assert.equal(size("WIDE", 75), 12.5);
  // Measured in the local preview face at 13 and 17 points. Integer
  // scroll widths missed both cuts by less than one CSS pixel.
  assert.ok(size("Thu 12 Jun", 67.5, {font:{size:13,weight:"semibold"}}) <= 12.87);
  assert.ok(size("365", 31, {font:{size:17,weight:"medium"}}) <= 16.77);
  assert.ok(size("0", 13.5, {font:{size:27,design:"monospaced"},minimumScaleFactor:.45}) <= 22.5);
  assert.ok(size("60", 40.5, {font:{size:32,weight:"semibold",design:"futura"}}) <= 31.5);
  assert.ok(size("420", 36.5, {font:{size:20,weight:"semibold",design:"futura"}}) <= 18.8);
  assert.equal(size("60", 56, {font:{size:32,weight:"semibold",design:"futura"}}),32);
  assert.equal(size("iiiiiiii", 42), 12.5);
  assert.equal(size("汉字汉字汉字", 40), 11);
  assert.ok(size("tomorrow", 74, {uppercase:true}) <= 12);
  assert.ok(size("Morning · paid → saved", 132, {font:{size:12,weight:"medium"}}) < 12);
  assert.equal(size("MMMMMMMM", 74, { minimumScaleFactor: 1 }), 12.5);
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

test("text line-height leaves room for descenders under overflow hidden", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    children: [
      {
        type: "text",
        value: "Vegetable",
        font: { size: 19, weight: "regular" },
        color: "ink",
        lineLimit: 1,
        frame: { width: 280, height: 42 },
      },
    ],
  });
  const html = render(design, "small");
  assert.ok(html.includes("line-height:1.2;padding-bottom:0.15em;margin-bottom:-0.15em"), html);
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
        background: "#767676", // Black and white are both easy to read on it.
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

test("path gradient stroke paints a linear gradient", () => {
  const design = minimal({ type: "vstack", padding: 16, children: [
    { type: "path", commands: [{ move: [0.05, 0.7] }, { quad: [0.4, 0.1, 0.95, 0.5] }],
      stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "#FFFFFF" }] }, strokeWidth: 4 },
  ]});
  const html = render(design, "small");
  assert.ok(html.includes("<linearGradient"), html);
  assert.ok(html.includes('stroke="url(#sill-paint-'), html);
  assert.ok(!html.includes("[object Object]") && !html.includes("undefined") && !html.includes("NaN"), html);
});

test("path gradient fill and gradient stroke get distinct paints", () => {
  const design = minimal({ type: "vstack", padding: 16, children: [
    { type: "path", commands: [{ move: [0.05, 0.7] }, { quad: [0.4, 0.1, 0.95, 0.5] }, { line: [0.95, 1] }, { line: [0.05, 1] }, { close: true }],
      fill: { kind: "linear", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
      stroke: { kind: "linear", stops: [{ color: "#000000" }, { color: "accent" }] }, strokeWidth: 3,
      frame: { height: 60, maxWidth: "infinity" } },
  ]});
  const html = render(design, "small");
  const ids = [...html.matchAll(/linearGradient id="([^"]+)"/g)].map((m) => m[1]);
  assert.equal(new Set(ids).size, 2, html);
});

test("string path stroke output is unchanged", () => {
  const design = minimal({ type: "vstack", padding: 16, children: [
    { type: "path", commands: [{ move: [0.05, 0.7] }, { quad: [0.4, 0.1, 0.95, 0.5] }],
      stroke: "accent", strokeWidth: 4 },
  ]});
  const html = render(design, "small");
  assert.ok(html.includes('stroke="#2447F9"'), html);
  assert.ok(!html.includes("<linearGradient"), html);
});

test("shape gradient stroke paints a gradient ring, not a black border", () => {
  const design = minimal({ type: "vstack", padding: 16, children: [
    { type: "shape", shape: "circle", fill: "#FFFFFF",
      stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "#000000" }] }, strokeWidth: 3,
      frame: { width: 40, height: 40 } },
  ]});
  const html = render(design, "small");
  assert.ok(html.includes("linear-gradient("), html);
  assert.ok(!html.includes("solid #000000"), html);
});

test("gradient stroke stop colors resolve from the dark palette", () => {
  const design = minimal({ type: "vstack", padding: 16, children: [
    { type: "path", commands: [{ move: [0.05, 0.7] }, { quad: [0.4, 0.1, 0.95, 0.5] }],
      stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "ink" }] }, strokeWidth: 4 },
  ]}, { paletteDark: { ground: "#000000", ink: "#EEEEEE", accent: "#FF0000" } });
  const dark = render(design, "small", true);
  assert.ok(dark.includes('stop-color="#FF0000"'), dark);
  assert.ok(dark.includes('stop-color="#EEEEEE"'), dark);
});

test("scene node renders sky, sun, seated boat and plant", () => {
  const design = {
    version: 1,
    name: "scene test",
    data: {},
    palette: { ground: "#FFFFFF", ink: "#111111" },
    layouts: {
      small: {
        type: "zstack",
        alignment: "center",
        children: [
          {
            type: "scene",
            frame: { width: 140, height: 120 },
            sky: { kind: "linear", angle: 180, stops: [{ color: "#F7B267", at: 0 }, { color: "#5B4B8A", at: 1 }] },
            sun: { x: 0.7, y: 0.35, r: 0.12, color: "#FFD9A0" },
            ridges: [{ color: "#3E3A63", points: [[0, 0.7], [0.5, 0.62], [1, 0.72]] }],
            water: { y: 0.78, color: "#2E2A4F", reflectSun: true },
            subjects: [
              { kind: "boat", x: 0.4, baseY: 0.82, height: 0.3, hull: "#17122B", sail: "#EDE7DA" },
              { kind: "plant", x: 0.8, baseY: 0.95, height: 0.4, fruit: 3, fruitColor: "#D64541", leafColor: "#3E7C4F", stemColor: "#2F5D3A" },
              { kind: "mound", x: 0.2, baseY: 0.97, height: 0.16, color: "#4A7A52", shade: "#356040" },
              { kind: "lantern", x: 0.62, baseY: 0.96, height: 0.32, color: "#FFC46B", post: "#2A2018" },
              { kind: "bush", x: 0.52, baseY: 0.94, height: 0.36, canopy: "#2F6136", shade: "#21402A", fruit: 5, fruitColor: "#C93A22" },
            ],
          },
        ],
      },
    },
  };
  const html = renderWidget(design, "small", { scale: 1 });
  assert.ok(html.includes("<svg"), html.slice(0, 400));
  assert.ok(html.includes('viewBox="0 0 140 120"'), html.slice(0, 400));
  assert.ok(html.includes('fill="#17122B"'), "boat hull painted");
  assert.ok(html.includes('fill="#D64541"'), "plant fruit painted");
  assert.ok(html.includes('fill="#356040"'), "mound shade painted");
  assert.ok(html.includes('fill="#FFC46B"'), "lantern glow painted");
  assert.ok(html.includes('fill="#2F6136"'), "bush canopy painted");
  assert.ok(html.includes('fill="#21402A"'), "bush shade painted");
  assert.ok(html.includes('fill="#C93A22"'), "bush fruit painted");
});

test("scene vine subject renders trellis, leaves and hanging fruit", () => {
  const design = {
    version: 1,
    name: "vine test",
    data: {},
    palette: { ground: "#FFFFFF", ink: "#111111" },
    layouts: {
      small: {
        type: "scene",
        frame: { width: 140, height: 120 },
        sky: "#BFD9E8",
        subjects: [
          { kind: "vine", x: 0.5, baseY: 0.95, height: 0.5, fruit: 4, fruitColor: "#C93A22", leafColor: "#2F6136", stemColor: "#21402A", trellis: "#7A5230" },
        ],
      },
    },
  };
  const html = renderWidget(design, "small", { scale: 1 });
  assert.ok(html.includes('fill="#7A5230"'), "trellis posts painted");
  assert.ok(html.includes('fill="#2F6136"'), "vine leaves painted");
  assert.ok(html.includes('fill="#C93A22"'), "vine fruit painted");
});

test("arc node seats the marker on the curve at the fraction", () => {
  const design = minimal({
    type: "arc",
    center: { x: 0.5, y: 1.35 },
    radius: 1.2,
    start: 238,
    end: 302,
    stroke: { kind: "linear", stops: [{ color: "#6FA8D8", at: 0 }, { color: "#F59A3C", at: 1 }] },
    strokeWidth: 5,
    marker: { at: 0.5, size: 0.22, fill: "accent", halo: 0.5, haloColor: "#F59A3C" },
    frame: { width: 142, height: 56 },
  });
  const html = render(design, "small");
  // Mid-angle is 270 degrees (the top): x is the frame centre, y is cy - ry
  // = 1.35*56 - 1.2*56 = 8.4. The marker centre sits exactly on the curve.
  assert.ok(html.includes('cx="71.00" cy="8.40"'), html.slice(0, 600));
  assert.ok(html.includes('fill="#2447F9"'), "marker fill from palette accent");
  assert.ok(html.includes('opacity="0.35"'), "halo disc painted behind the marker");
  assert.ok(!html.includes("NaN"), html.slice(0, 400));
});

test("arc marker lift moves the glyph above the line and rays draw around it", () => {
  const design = minimal({
    type: "arc",
    center: { x: 0.5, y: 1.35 },
    radius: 1.2,
    start: 238,
    end: 302,
    stroke: "accent",
    strokeWidth: 3,
    marker: { at: 0.5, size: 0.22, fill: "accent", rays: true, lift: 0.1 },
    frame: { width: 142, height: 56 },
  });
  const html = render(design, "small");
  // On-curve point at fraction 0.5 is (71, 8.4); lift 0.1 of height (5.6px)
  // outward (straight up at the top) moves the centre to (71, 2.8).
  assert.ok(html.includes('cx="71.00" cy="2.80"'), html.slice(0, 600));
  assert.ok(html.split("<line").length - 1 >= 8, "eight rays stroked around the marker");
});

test("widgetCss returns shared scoped styles", () => {
  const css = widgetCss();
  assert.ok(css.includes(".sill-widget"));
  assert.ok(css.includes("box-sizing:border-box"));
});

test("a button label turns dark on a pale fill in dark mode, and light on a deep fill in light mode", () => {
  const button = (background: unknown) => minimal({ type: "vstack", background: "ground", children: [
    { type: "button", label: "Add glass", action: "increment", stateKey: "glasses", background },
  ] });
  assert.ok(render(button("#EAF2F8"), "small", true).includes("line-height:1.2;color:#000000"));
  assert.ok(render(button("#10243A"), "small", false).includes("line-height:1.2;color:#FFFFFF"));
  // A see-through fill says nothing about what is behind it.
  assert.ok(render(button("#EAF2F822"), "small", true).includes("line-height:1.2;color:#FFFFFF"));
});

test("a line chart reads time and price pairs, and a repeated list in a row goes across", () => {
  const design = minimal({ type: "vstack", padding: 16, children: [
    { type: "bars", style: "line", values: "data.history", color: "accent", highlightIndex: 2, frame: { height: 60, maxWidth: "infinity" } },
    { type: "bars", values: "data.history", color: "accent", frame: { height: 60, maxWidth: "infinity" } },
  ] });
  (design as { data?: unknown }).data = { history: [[1, 44000], [2, "46000"], [3, 45000]] };
  const html = render(design, "small");
  // Lowest at the bottom, highest at the top, the middle halfway.
  assert.ok(html.includes('points="0.00,94.00 50.00,6.00 100.00,50.00"'), html);
  assert.ok(html.includes("left:100.00%;top:50.00%"), html);
  assert.ok(html.includes("height:95.65%"), html);
});

test("padding inside a chart does not undo the height of its frame", () => {
  const design = minimal({ type: "vstack", children: [{ type: "bars", style: "line", values: "data.history", color: "accent", padding: 4, frame: { height: 60, maxWidth: "infinity" } }] });
  (design as { data?: unknown }).data = { history: [1, 2] };
  assert.match(render(design, "small"), /height:60px;[^"]*"><div style="width:100%;height:100%;padding:4px/);
});

test("a missing album cover leaves the stand-in visible, a missing photo keeps its placeholder", () => {
  const design = (ref: string) => ({
    version: 1, name: "Song", bindings: { music: { mode: "recent" } },
    layouts: { small: { type: "zstack", children: [{ type: "symbol", name: "music.note" }, { type: "image", ref }] } },
  });
  assert.ok(!render(design("music-recent"), "small").includes("#E7E7EA"));
  assert.ok(render(design("photo-1"), "small").includes("#E7E7EA"));
});

test("a chart draws dated rows that hold one number, and not rows that hold two", () => {
  const draw = (rows: unknown[]) => renderWidget({
    schemaVersion: 1, name: "Rate", appearance: "auto", sizes: ["medium"], palette: { accent: { light: "#112233", dark: "#ddeeff" } },
    bindings: { web: { url: "https://x.test/a", refreshMinutes: 30, mappings: { rates: "rates" } } },
    layouts: { medium: { type: "bars", style: "line", values: "web.rates", color: "accent", frame: { width: 200, height: 40 } } },
  }, "medium", { ctx: { web: { rates: rows } } as never });
  assert.match(draw([{ date: "2026-12-21", USD: 1 }, { date: "2026-12-22", USD: 2 }]), /polyline/);
  assert.doesNotMatch(draw([{ USD: 1, EUR: 2 }, { USD: 2, EUR: 3 }]), /polyline/);
});

test("a clock hand turns with the time", () => {
  const html = renderWidget({
    version: 1, name: "Clock", palette: { ink: "#112233" },
    layouts: { small: { type: "shape", shape: "capsule", fill: "ink", rotation: 'date.minute * 6 + num("1,0")', frame: { width: 4, height: 40 } } },
  }, "small", { ctx: { date: { minute: 15 } } as never });
  assert.match(html, /rotate\(100deg\)/);
});

test("a line limit above one is written as CSS the browser knows", () => {
  const html = render(minimal({ type: "text", value: "A long headline that wraps", lineLimit: 2 }), "small");
  assert.match(html, /;-webkit-box-orient:vertical;-webkit-line-clamp:2;/);
});

test("a filling picture leaves the layers after it in place", () => {
  const design = { version: 1, name: "x", layouts: { small: { type: "zstack", alignment: "bottom", children: [
    { type: "image", ref: "p", contentMode: "fill" }, { type: "shape", shape: "rect", fill: "#000000", opacity: 0.5 }, { type: "text", value: "Hi", font: { size: 20 }, color: "#FFFFFF" },
  ] } } };
  const html = renderWidget(design, "small", { ctx: {}, dark: false, scale: 1, imageResolver: () => "data:image/png;base64,AA" } as any);
  assert.match(html, /<img[^>]*position:absolute;inset:0/);
  assert.ok((html.match(/z-index:\s*0/g) ?? []).length >= 3);
});

test("a button label takes the colour that reads better on a mid-tone fill", () => {
  const html = render(minimal({ type: "button", label: "Done", action: "toggle", stateKey: "done", background: "#3E7A2E" }), "small");
  assert.match(html, /color:\s*#FFFFFF[^>]*>\s*<span>Done/i);
});

test("text in a row shrinks to the room beside its neighbours", () => {
  const text = (value: string, more: object) => ({ type: "text", value, font: { size: 20 }, color: "#111111", lineLimit: 1, ...more });
  const design = { version: 1, name: "x", palette: {}, layouts: { small: { type: "hstack", spacing: 0, frame: { width: 140 }, children: [text("Call the dentist", { minimumScaleFactor: 0.5 }), text("Today", { frame: { width: 60 } })] } } };
  const size = Number(/font-size:([\d.]+)px[^>]*>Call the dentist/.exec(renderWidget(design, "small", { ctx: {} as never }))?.[1]);
  assert.ok(size >= 10 && size < 14, String(size));
});

test("a filling frame places its whole stack, as on the phone", () => {
  const text = { type: "text", value: "Hello", font: { size: 13 }, color: "#111111" };
  const html = (children: object[]) => renderWidget(minimal({ type: "vstack", alignment: "leading", frame: { maxWidth: "infinity", maxHeight: "infinity", alignment: "topTrailing" }, children }), "small");
  const column = (out: string) => /justify-content:flex-end[^>]*><div style="([^"]*)"/.exec(out)![1];
  assert.doesNotMatch(column(html([text])), /(^|;)\s*width:\s*100%/);
  // A part that fills the width still stretches the stack.
  for (const part of [{ type: "divider" }, { type: "hstack", children: [text, { type: "spacer" }, text] }, { ...text, frame: { maxWidth: "infinity" } }]) assert.match(column(html([part])), /(^|;)\s*width:\s*100%/);
});

test("path tracing tags design nodes and leaves the default output untouched", () => {
  const design = minimal({
    type: "vstack",
    background: "ground",
    padding: 12,
    children: [
      { type: "text", value: "One", font: { size: 16 }, color: "ink" },
      { type: "hstack", spacing: 4, children: [{ type: "text", value: "Two", font: { size: 12 }, color: "ink" }] },
    ],
  });
  const plain = render(design, "small");
  const traced = renderWidget(design, "small", { ctx: buildContext(design, { now: NOW }), paths: true });
  assert.ok(!plain.includes("data-sill-path"));
  assert.ok(traced.includes('data-sill-path="layouts.small"'));
  assert.ok(traced.includes('data-sill-path="layouts.small.children[0]"'));
  assert.ok(traced.includes('data-sill-path="layouts.small.children[1].children[0]"'));
  assert.equal(traced.replace(/ data-sill-path="[^"]*"/g, ""), plain);
});

test("a row with a button that fills takes the whole width", () => {
  const button = { type: "button", label: "Feed again", action: "increment", stateKey: "fed", amount: 1, background: "accent", frame: { height: 32, maxWidth: "infinity" } };
  const row = (more: object) => render(minimal({ type: "vstack", alignment: "leading", children: [{ type: "text", value: "Hi" }, { type: "hstack", ...more, children: [button] }] }), "small");
  assert.match(row({}), /align-self:stretch/);
  assert.doesNotMatch(row({ frame: { width: 90 } }), /align-self:stretch/);
});
