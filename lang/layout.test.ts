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

test("Extra Large is 364 by 594, and content past the bottom is reported", () => {
  const block = (height: number) => ({
    ...designFor({}),
    layouts: { extraLarge: { type: "vstack", background: "ground", frame: STACK, children: [{ type: "shape", shape: "rect", fill: "ink", frame: { width: 100, height } }] } },
  });
  const design = block(560);
  assert.deepEqual(validate(design).errors, []);
  const parsed = layoutWidgetHtml(renderWidget(design, "extraLarge", { ctx: buildContext(design, { now: NOW }), paths: true }), "extraLarge");
  assert.deepEqual([parsed.width, parsed.height], [364, 594]);
  assert.deepEqual(geometry(design, "extraLarge"), []);
  assert.ok(geometry(block(700), "extraLarge").length > 0);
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

test("large text with the renderer's descender margin is not reported as clipped or off canvas", () => {
  const zstack = designFor({
    type: "zstack",
    background: "ground",
    frame: STACK,
    children: [{ type: "text", value: "42", font: { size: 40 }, color: "ink" }],
  });
  assert.deepEqual(geometry(zstack), []);
  assert.deepEqual(
    validate(zstack, { now: NOW }).findings.filter((finding) => finding.action !== "advisory"),
    [],
  );

  for (const extra of [{ clip: true }, { cornerRadius: 12 }]) {
    const card = designFor({
      type: "vstack",
      background: "ground",
      frame: STACK,
      children: [
        {
          type: "vstack",
          background: "ground",
          frame: { width: 120 },
          ...extra,
          children: [{ type: "text", value: "42", font: { size: 40 }, color: "ink" }],
        },
      ],
    });
    assert.deepEqual(geometry(card), [], JSON.stringify(extra));
    assert.deepEqual(
      validate(card, { now: NOW }).findings.filter((finding) => finding.action !== "advisory"),
      [],
      JSON.stringify(extra),
    );
  }

  const bottom = designFor({
    type: "vstack",
    background: "ground",
    frame: STACK,
    children: [{ type: "spacer" }, { type: "text", value: "42", font: { size: 40 }, color: "ink" }],
  });
  assert.deepEqual(geometry(bottom), []);
  assert.deepEqual(
    validate(bottom, { now: NOW }).findings.filter((finding) => finding.action !== "advisory"),
    [],
  );
});

test("a multiline line limit reports text-ellipsis as a fit finding", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "text",
        value: "A long sentence that will wrap across more than two lines in a narrow widget",
        font: { size: 16 },
        color: "ink",
        lineLimit: 2,
        frame: { width: 120 },
      },
    ],
  });
  const found = geometry(design);
  const ellipsis = found.find((finding) => finding.code === "text-ellipsis");
  assert.ok(ellipsis !== undefined, JSON.stringify(found));
  assert.equal(ellipsis.path, "layouts.small.children[0]");
  assert.match(ellipsis.message, /line limit/);
  const full = validate(design, { now: NOW });
  const finding = full.findings.find((item) => item.code === "text-ellipsis");
  assert.ok(finding !== undefined);
  assert.equal(finding.action, "repair");

  const short = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "text",
        value: "Short",
        font: { size: 16 },
        color: "ink",
        lineLimit: 2,
        frame: { width: 120 },
      },
    ],
  });
  assert.equal(geometry(short).some((item) => item.code === "text-ellipsis"), false);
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

test("display type leaves room for its caption while a real overlap still fails", () => {
  const pair = (y: number) => geometry(designFor({
    type:"zstack",alignment:"topLeading",background:"ground",frame:STACK,
    children:[
      {type:"text",value:"88",font:{size:60},color:"ink",frame:{width:140,height:72,alignment:"topLeading"},offset:{x:15,y:10}},
      {type:"text",value:"kg",font:{size:16},color:"ink",frame:{width:140,height:20,alignment:"topLeading"},offset:{x:15,y}},
    ],
  })).some(f=>f.code==="text-collision");
  assert.equal(pair(75),false);
  assert.equal(pair(65),true);
});

test("a collision needs overlap on both axes of the same aligned line", () => {
  const line = (s:string, y:number, align="left") =>
    '<div style="position:absolute;top:'+y+'px;left:12px;width:120px;font-size:15px;line-height:1.2;white-space:pre-wrap;text-align:'+align+';">'+s+'</div>';
  const hits = (a:string,b:string) =>
    layoutFindings('<div class="sill-widget"><div style="position:relative;width:170px;height:170px;">'+a+b+'</div></div>',"small")
      .some(f=>f.code==="text-collision");
  assert.equal(hits(line("A",16),line("B",16,"right")),false);
  assert.equal(hits(line("A",16),line("B",16,"center")),false);
  assert.equal(hits(line("A wide line\ni",16),line("kg",32)),false);
  assert.equal(hits(line("A wide line\nink",16),line("kg",32)),true);
  assert.equal(hits(line("A",16,"right"),line("B",16,"right")),true);
});

test("faint decorative text behind content is not a collision", () => {
  const design = designFor({
    type: "zstack",
    background: "ground",
    frame: STACK,
    children: [
      {
        type: "text",
        value: "88",
        font: { size: 48, weight: "ultraLight" },
        color: "ink",
        opacity: 0.18,
        frame: { width: 100, height: 60 },
      },
      { type: "text", value: "Hours", font: { size: 20, weight: "semibold" }, color: "ink" },
    ],
  });
  const found = geometry(design);
  assert.equal(found.some((finding) => finding.code === "text-collision"), false, JSON.stringify(found));
  const full = validate(design, { now: NOW });
  assert.equal(full.findings.some((finding) => finding.code === "text-collision"), false, JSON.stringify(full.findings));
});

test("anywhere wrapping breaks a long unbroken word by character", () => {
  const design = designFor({
    type: "vstack",
    background: "ground",
    padding: 16,
    frame: STACK,
    children: [
      {
        type: "text",
        value: "AAAAAAAAAAAAAAAAAAAA",
        font: { size: 16 },
        color: "ink",
        frame: { width: 40 },
      },
    ],
  });
  const ctx = buildContext(design, { now: NOW });
  const html = renderWidget(design, "small", { ctx, paths: true });
  const parsed = layoutWidgetHtml(html, "small");
  const text = parsed.boxes.find((box) => box.isText);
  assert.ok(text !== undefined);
  assert.ok(text.lines.length > 1, `expected character wrapping, got ${text.lines.length} lines`);
  assert.deepEqual(parsed.findings, []);
});

test("raw grid rows and CSS edge and flex shorthands are parsed", () => {
  const html = [
    '<div class="sill-widget" style="width:170px;height:170px">',
    '<div style="position:relative;width:170px;height:170px;overflow:hidden">',
    '<div style="display:grid;grid-template-columns:1fr;width:100px;height:100px">',
    '<div data-grid-child="a" style="height:30px"></div>',
    '<div data-grid-child="b" style="height:40px"></div>',
    "</div>",
    '<div data-edge="one" style="padding:5px;width:20px;height:20px"></div>',
    '<div data-edge="two" style="padding:2px 6px;width:20px;height:20px"></div>',
    '<div data-edge="three" style="padding:1px 2px 3px;width:20px;height:20px"></div>',
    '<div data-inset="box" style="position:absolute;inset:4px 8px 12px 16px"></div>',
    '<div style="display:flex;flex-direction:row;width:100px;height:20px">',
    '<div data-flex="one" style="flex:1;height:10px"></div>',
    "</div>",
    '<div data-text="tight" data-sill-path="layouts.small.rawText" style="font-size:40px;line-height:1.2;height:48px;padding-bottom:6px;margin-bottom:-6px;overflow:hidden;white-space:pre-wrap">42</div>',
    "</div></div>",
  ].join("");
  const parsed = layoutWidgetHtml(html, "small");
  const byAttr = (attr: string, value: string) => {
    const box = parsed.boxes.find((item) => (item.node as unknown as { attrs: Record<string, string> }).attrs[attr] === value);
    assert.ok(box !== undefined, `${attr}=${value}`);
    return box;
  };
  const a = byAttr("data-grid-child", "a");
  const b = byAttr("data-grid-child", "b");
  assert.ok(b.y > a.y, `expected two grid rows, got y=${a.y} and y=${b.y}`);
  assert.deepEqual(byAttr("data-edge", "one").cs.padding, { t: 5, r: 5, b: 5, l: 5 });
  assert.deepEqual(byAttr("data-edge", "two").cs.padding, { t: 2, r: 6, b: 2, l: 6 });
  assert.deepEqual(byAttr("data-edge", "three").cs.padding, { t: 1, r: 2, b: 3, l: 2 });
  const inset = byAttr("data-inset", "box");
  assert.deepEqual([inset.x, inset.y, inset.w, inset.h], [16, 4, 146, 154]);
  const flex = byAttr("data-flex", "one");
  assert.equal(flex.cs.flexGrow, 1);
  assert.equal(flex.cs.flexShrink, 1);
  assert.equal(flex.w, 100);
  const tight = byAttr("data-text", "tight");
  assert.equal(tight.h, 48);
  assert.equal(
    parsed.findings.some((finding) => finding.code === "text-clipped" && finding.path === "layouts.small.rawText"),
    false,
    JSON.stringify(parsed.findings),
  );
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
