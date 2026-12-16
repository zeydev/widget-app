import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { check, formatIssues } from "./checker.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

function loadJson(path: string): any {
  return JSON.parse(readFileSync(path, "utf8"));
}

function validDesign(): any {
  return {
    version: 1,
    name: "Test widget",
    data: {
      trip: "Kyoto",
      habits: [
        { name: "Read", done: true },
        { name: "Walk", done: false },
      ],
    },
    bindings: { countdown: { target: "2027-03-14T09:00:00Z" } },
    palette: { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#C9653E", muted: "#A2A6AF" },
    layouts: {
      small: {
        type: "vstack",
        background: "ground",
        padding: 16,
        children: [
          {
            type: "text",
            value: "{{ countdown.days }}",
            font: { size: 32, weight: "regular" },
            color: "ink",
            lineLimit: 1,
          },
        ],
      },
    },
  };
}

function firstText(d: any): any {
  return d.layouts.small.children[0];
}

function codes(result: ReturnType<typeof check>): string[] {
  return result.errors.map((e) => e.code);
}

test("both examples pass with zero errors", () => {
  for (const file of ["countdown.json", "weather.json"]) {
    const design = loadJson(join(root, "lang", "examples", file));
    const result = check(design);
    assert.deepEqual(result.errors, [], `${file}: ${formatIssues(result)}`);
    assert.equal(result.ok, true);
  }
});

test("the minimal valid design passes", () => {
  const result = check(validDesign());
  assert.deepEqual(result.errors, [], formatIssues(result));
});

type Variant = { name: string; code: string; path: string; mutate: (d: any) => void };

const VARIANTS: Variant[] = [
  {
    name: "unknown top level field", code: "schema-unknown-field", path: "bogus",
    mutate: (d) => { d.bogus = 1; },
  },
  {
    name: "bad version", code: "schema-bad-value", path: "version",
    mutate: (d) => { d.version = 2; },
  },
  {
    name: "missing name", code: "schema-missing-field", path: "name",
    mutate: (d) => { delete d.name; },
  },
  {
    name: "empty layouts", code: "schema-bad-value", path: "layouts",
    mutate: (d) => { d.layouts = {}; },
  },
  {
    name: "unknown layout size", code: "schema-unknown-field", path: "layouts.tiny",
    mutate: (d) => { d.layouts.tiny = d.layouts.small; },
  },
  {
    name: "unknown node field", code: "schema-unknown-field", path: "layouts.small.children[0].bogus",
    mutate: (d) => { firstText(d).bogus = 1; },
  },
  {
    name: "wrong type font size", code: "schema-wrong-type", path: "layouts.small.children[0].font.size",
    mutate: (d) => { firstText(d).font.size = "big"; },
  },
  {
    name: "bad enum alignment", code: "schema-bad-value", path: "layouts.small.alignment",
    mutate: (d) => { d.layouts.small.alignment = "middle"; },
  },
  {
    name: "bad color format", code: "schema-bad-color", path: "layouts.small.children[0].color",
    mutate: (d) => { firstText(d).color = "#12"; },
  },
  {
    name: "unknown palette color", code: "palette-unknown-color", path: "layouts.small.children[0].color",
    mutate: (d) => { firstText(d).color = "accnt"; },
  },
  {
    name: "text too small", code: "text-too-small", path: "layouts.small.children[0].font.size",
    mutate: (d) => { firstText(d).font.size = 8; },
  },
  {
    name: "text too large", code: "limit-text-size", path: "layouts.small.children[0].font.size",
    mutate: (d) => { firstText(d).font.size = 97; },
  },
  {
    name: "expression syntax error", code: "expr-syntax", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ 1 + }}"; },
  },
  {
    name: "unknown function", code: "expr-unknown-function", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ nope(1) }}"; },
  },
  {
    name: "wrong argument count", code: "expr-arity", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ pad(1) }}"; },
  },
  {
    name: "unknown identifier", code: "expr-unknown-identifier", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ foo.bar }}"; },
  },
  {
    name: "unknown date field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ date.foo }}"; },
  },
  {
    name: "unknown weather field", code: "expr-unknown-field", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ weather.foo }}"; },
  },
  {
    name: "unknown data key", code: "expr-unknown-data-key", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ data.nope }}"; },
  },
  {
    name: "bad format pattern", code: "expr-bad-pattern", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = '{{ format(1, "0.000") }}'; },
  },
  {
    name: "bad date pattern", code: "expr-bad-pattern", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = '{{ dateFormat(date.now, "YYYY") }}'; },
  },
  {
    name: "item outside foreach", code: "item-outside-foreach", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = "{{ item.name }}"; },
  },
  {
    name: "countdown without binding", code: "countdown-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { delete d.bindings; },
  },
  {
    name: "sun without binding", code: "sun-missing-binding", path: "layouts.small.children[0].value",
    mutate: (d) => { d.bindings = { countdown: { target: "2027-03-14T09:00:00Z" } }; firstText(d).value = "{{ sun.progress }}"; },
  },
  {
    name: "foreach over a string", code: "foreach-non-array", path: "layouts.small.children[0].items",
    mutate: (d) => {
      d.layouts.small.children[0] = {
        type: "foreach", items: "data.trip",
        child: { type: "text", value: "x", font: { size: 12 } },
      };
    },
  },
  {
    name: "too many children", code: "limit-children", path: "layouts.small.children",
    mutate: (d) => {
      d.layouts.small.children = Array.from({ length: 25 }, () => ({
        type: "text", value: "x", font: { size: 12 }, color: "ink",
      }));
    },
  },
  {
    name: "missing font", code: "schema-missing-field", path: "layouts.small.children[0].font",
    mutate: (d) => { delete firstText(d).font; },
  },
  {
    name: "bad symbol name", code: "schema-bad-value", path: "layouts.small.children[0].name",
    mutate: (d) => {
      d.layouts.small.children[0] = { type: "symbol", name: "Sun Max", fontSize: 14 };
    },
  },
  {
    name: "padding too large", code: "schema-bad-value", path: "layouts.small.padding",
    mutate: (d) => { d.layouts.small.padding = 65; },
  },
  {
    name: "opacity out of range", code: "schema-bad-value", path: "layouts.small.children[0].opacity",
    mutate: (d) => { firstText(d).opacity = 2; },
  },
  {
    name: "image with no source", code: "image-source", path: "layouts.small.children[0]",
    mutate: (d) => { d.layouts.small.children[0] = { type: "image" }; },
  },
  {
    name: "unknown asset", code: "unknown-asset", path: "layouts.small.children[0].asset",
    mutate: (d) => { d.layouts.small.children[0] = { type: "image", asset: "hero.png" }; },
  },
  {
    name: "too many palette colors", code: "limit-palette", path: "palette",
    mutate: (d) => {
      for (let i = 0; i < 13; i++) d.palette[`extra${i}`] = "#123456";
    },
  },
  {
    name: "too many data keys", code: "limit-data-keys", path: "data",
    mutate: (d) => {
      for (let i = 0; i < 31; i++) d.data[`k${i}`] = i;
    },
  },
  {
    name: "gradient with too many stops", code: "limit-gradient-stops", path: "layouts.small.background.stops",
    mutate: (d) => {
      d.layouts.small.background = {
        kind: "linear",
        stops: Array.from({ length: 7 }, () => ({ color: "ground" })),
      };
    },
  },
  {
    name: "path with too many commands", code: "limit-path-commands", path: "layouts.small.children[0].commands",
    mutate: (d) => {
      d.layouts.small.children[0] = {
        type: "path",
        commands: Array.from({ length: 33 }, () => ({ line: [0.5, 0.5] })),
        fill: "accent",
      };
    },
  },
  {
    name: "string too long", code: "limit-string", path: "name",
    mutate: (d) => { d.name = "x".repeat(401); },
  },
  {
    name: "expression too long", code: "expr-too-long", path: "layouts.small.children[0].value",
    mutate: (d) => { firstText(d).value = `{{ ${"1+".repeat(120)}1 }}`; },
  },
];

for (const v of VARIANTS) {
  test(`checker rejects: ${v.name}`, () => {
    const d = validDesign();
    v.mutate(d);
    const result = check(d);
    assert.equal(result.ok, false);
    const hit = result.errors.find((e) => e.code === v.code && e.path === v.path);
    assert.ok(hit, `expected ${v.code} at ${v.path}, got ${formatIssues(result)}`);
  });
}

test("checker rejects nesting deeper than the limit", () => {
  const d = validDesign();
  let node: any = d.layouts.small;
  for (let i = 0; i < 13; i++) {
    const child: any = { type: "vstack", children: [] };
    node.children = [child];
    node = child;
  }
  node.children = [{ type: "text", value: "deep", font: { size: 12 } }];
  const result = check(d);
  assert.ok(codes(result).includes("limit-depth"), formatIssues(result));
});

test("checker rejects more than the node limit", () => {
  const d = validDesign();
  // 13 stacks with 10 text children each, plus the root, is over 120.
  const kids: any[] = [];
  for (let i = 0; i < 13; i++) {
    kids.push({
      type: "vstack",
      children: Array.from({ length: 10 }, () => ({
        type: "text", value: "x", font: { size: 12 }, color: "ink",
      })),
    });
  }
  d.layouts.small.children = kids;
  const result = check(d);
  assert.ok(codes(result).includes("limit-nodes"), formatIssues(result));
});

test("contrast lint warns on low contrast small text", () => {
  const d = validDesign();
  firstText(d).color = "#777777";
  firstText(d).font.size = 12;
  const result = check(d);
  assert.deepEqual(result.errors, []);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint blends alpha text over its background", () => {
  const d = validDesign();
  firstText(d).color = "#FFFFFF14";
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint compares zstack text against the preceding sibling fill", () => {
  const d = validDesign();
  d.palette = { ground: "#FAF5EE", ink: "#2E231C", accent: "#A0522D", onAccent: "#FFF7ED", muted: "#75665B" };
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "shape", shape: "circle", fill: "accent", frame: { width: 28, height: 28 }, if: 'data.trip == "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "onAccent", if: 'data.trip == "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "regular" }, color: "ink", if: 'data.trip != "Kyoto"' },
    ],
  };
  const result = check(d);
  assert.deepEqual(result.errors, []);
  assert.ok(!result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint keeps a sibling fill pending past non-matching variants", () => {
  const d = validDesign();
  d.palette = { ground: "#FAF5EE", ink: "#2E231C", accent: "#5B2A63", onAccent: "#FFF7ED", muted: "#75665B", weekend: "#7A1F3D" };
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "shape", shape: "circle", fill: "accent", frame: { width: 28, height: 28 }, if: 'data.trip == "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "regular" }, color: "ink", if: 'data.trip != "Kyoto"' },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "weekend", if: 'data.trip == "Oslo"' },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "onAccent", if: 'data.trip == "Kyoto"' },
    ],
  };
  const result = check(d);
  assert.deepEqual(result.errors, []);
  assert.ok(!result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint still warns when zstack text clashes with the sibling fill", () => {
  const d = validDesign();
  d.palette = { ground: "#FAF5EE", ink: "#2E231C", accent: "#A0522D", onAccent: "#FFF7ED", muted: "#75665B" };
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "shape", shape: "circle", fill: "accent", frame: { width: 28, height: 28 } },
      { type: "text", value: "10", font: { size: 15, weight: "semibold" }, color: "ink" },
    ],
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("contrast lint warns when gradient stops differ widely", () => {
  const d = validDesign();
  d.layouts.small.background = {
    kind: "linear",
    stops: [{ color: "#FFFFFF" }, { color: "#000000" }],
  };
  firstText(d).color = "#000000";
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-gradient"), JSON.stringify(result.warnings));
});

test("overflow lint warns when text exceeds its line limit", () => {
  const d = validDesign();
  firstText(d).value = "A very long line of text that cannot fit in one line";
  firstText(d).font.size = 20;
  firstText(d).lineLimit = 1;
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("overflow lint allows a calendar header to use more space than its weekday tag", () => {
  const d = validDesign();
  const title = { type: "text", value: "{{ date.monthName }} {{ date.year }}", font: { size: 28, weight: "semibold" }, color: "ink", lineLimit: 1 };
  const tag = { type: "text", value: "{{ dateFormat(date.now, \"EEE\") }}", font: { size: 11 }, color: "ink", lineLimit: 1 };
  d.layouts.large = { type: "hstack", spacing: 8, children: [title, { type: "spacer", minLength: 8 }, tag] };
  const fit = check(d);
  assert.ok(!fit.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(fit.warnings));
  title.value = "A long calendar heading that cannot fit on this row";
  const overflow = check(d);
  assert.ok(overflow.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(overflow.warnings));
});

test("overflow lint estimates serif text wider than default text", () => {
  const d = validDesign();
  firstText(d).value = "Twelve chars";
  firstText(d).font.size = 20;
  firstText(d).font.design = "serif";
  firstText(d).lineLimit = 1;
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("overflow lint warns when minimumScaleFactor cannot shrink text enough", () => {
  const d = validDesign();
  firstText(d).value = "A very long line of text that cannot fit in one line";
  firstText(d).font.size = 20;
  firstText(d).lineLimit = 1;
  firstText(d).minimumScaleFactor = 0.9;
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("overflow lint stays quiet when minimumScaleFactor can shrink text enough", () => {
  const d = validDesign();
  firstText(d).value = "A very long line of text that cannot fit in one line";
  firstText(d).font.size = 20;
  firstText(d).lineLimit = 1;
  firstText(d).minimumScaleFactor = 0.1;
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("nested foreach over array-of-arrays resolves the inner item as an array", () => {
  const d = validDesign();
  d.data.weeks = [[0, 1, 2], [3, 4, 5]];
  d.layouts.small.children = [
    {
      type: "foreach",
      items: "data.weeks",
      child: {
        type: "hstack",
        spacing: 4,
        children: [
          {
            type: "foreach",
            items: "item",
            child: {
              type: "text",
              value: "{{ item }}",
              font: { size: 14, weight: "regular" },
              color: "ink",
              lineLimit: 1,
            },
          },
        ],
      },
    },
  ];
  const result = check(d);
  assert.ok(!result.errors.some((e) => e.code === "foreach-non-array"), formatIssues(result));
  assert.equal(result.ok, true, formatIssues(result));
});

test("nested foreach over week objects still resolves item.days", () => {
  const d = validDesign();
  d.data.weeks = [{ days: [0, 1, 2] }, { days: [3, 4, 5] }];
  d.layouts.small.children = [
    {
      type: "foreach",
      items: "data.weeks",
      child: {
        type: "hstack",
        spacing: 4,
        children: [
          {
            type: "foreach",
            items: "item.days",
            child: {
              type: "text",
              value: "{{ item }}",
              font: { size: 14, weight: "regular" },
              color: "ink",
              lineLimit: 1,
            },
          },
        ],
      },
    },
  ];
  const result = check(d);
  assert.ok(!result.errors.some((e) => e.code === "foreach-non-array"), formatIssues(result));
  assert.equal(result.ok, true, formatIssues(result));
});

test("overflow lint stays quiet for short text", () => {
  const result = check(validDesign());
  assert.ok(!result.warnings.some((w) => w.code === "text-overflow"), JSON.stringify(result.warnings));
});

test("shape with no fill or stroke warns", () => {
  const d = validDesign();
  d.layouts.small.children[0] = { type: "shape", shape: "rect" };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "shape-empty"), JSON.stringify(result.warnings));
});

function gradientStrokeDesign(overrides: any = {}): any {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [{ move: [0.05, 0.7] }, { quad: [0.4, 0.1, 0.95, 0.5] }],
    stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
    strokeWidth: 4,
    ...overrides,
  };
  return d;
}

test("path with a linear gradient stroke passes", () => {
  const result = check(gradientStrokeDesign());
  assert.ok(result.ok, JSON.stringify(result.errors));
});

test("path with a radial gradient stroke passes", () => {
  const d = gradientStrokeDesign({
    stroke: { kind: "radial", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
  });
  assert.ok(check(d).ok, JSON.stringify(check(d).errors));
});

test("shape with a gradient stroke passes and is not shape-empty", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "shape", shape: "circle",
    stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "#FFFFFF" }] },
    strokeWidth: 3,
  };
  const result = check(d);
  assert.ok(result.ok, JSON.stringify(result.errors));
  assert.ok(!result.warnings.some((w) => w.code === "shape-empty"), JSON.stringify(result.warnings));
});

test("gradient stroke over the stop limit errors", () => {
  const stops = Array.from({ length: 7 }, () => ({ color: "accent" }));
  const result = check(gradientStrokeDesign({ stroke: { kind: "linear", stops } }));
  assert.ok(result.errors.some((e) => e.code === "limit-gradient-stops" && e.path === "layouts.small.children[0].stroke.stops"), JSON.stringify(result.errors));
});

test("gradient stroke with an unknown stop color errors", () => {
  const d = gradientStrokeDesign({
    stroke: { kind: "linear", stops: [{ color: "accent" }, { color: "nope-not-palette" }] },
  });
  const result = check(d);
  assert.ok(result.errors.some((e) => e.path === "layouts.small.children[0].stroke.stops[1].color"), JSON.stringify(result.errors));
});

test("thin gradient path stroke still warns hairline", () => {
  const result = check(gradientStrokeDesign({ strokeWidth: 1 }));
  assert.ok(result.warnings.some((w) => w.code === "path-hairline"), JSON.stringify(result.warnings));
});

test("contrast is checked in dark appearance too", () => {
  const d = validDesign();
  d.paletteDark = { ground: "#101010", ink: "#1A1A1A", accent: "#C9653E", muted: "#A2A6AF" };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "contrast-low"), JSON.stringify(result.warnings));
});

test("symbol on a matching dark band warns symbol-contrast-low", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack", alignment: "center",
    children: [
      { type: "shape", shape: "rect", fill: "#14301F", frame: { width: 80, height: 40 } },
      { type: "symbol", name: "leaf.fill", color: "#1C4630", fontSize: 24 },
    ],
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "symbol-contrast-low"), JSON.stringify(result.warnings));
});

test("complementary symbol on sky is exempt from symbol contrast", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack", alignment: "center",
    children: [
      { type: "shape", shape: "rect", fill: "#2E5F8A", frame: { width: 80, height: 40 } },
      { type: "symbol", name: "sun.max.fill", color: "#5A3A1E", fontSize: 24 },
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "symbol-contrast-low"), JSON.stringify(result.warnings));
});

test("single-palette dark design warns appearance-same-both-modes", () => {
  const d = validDesign();
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "appearance-same-both-modes"), JSON.stringify(result.warnings));
});

test("dark ground in both modes warns even with a differing accent", () => {
  const d = validDesign();
  d.paletteDark = { ground: "#0A0A0B", ink: "#FFFFFF", accent: "#E07A52", muted: "#A2A6AF" };
  d.layouts.small.children[0] = { ...d.layouts.small.children[0], color: "accent" };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "appearance-same-both-modes"), JSON.stringify(result.warnings));
});

test("visibly different grounds clear appearance-same-both-modes", () => {
  const d = validDesign();
  d.palette = { ground: "#FFF7ED", ink: "#2A1810", accent: "#A83E16", muted: "#7C5A4A" };
  d.paletteDark = { ground: "#211410", ink: "#FFF3E8", accent: "#F28C4C", muted: "#D3B09C" };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "appearance-same-both-modes"), JSON.stringify(result.warnings));
});

test("filled path of straight peaks warns as jagged", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [
      { move: [0, 0.8] }, { line: [0.2, 0.4] }, { line: [0.4, 0.7] }, { line: [0.6, 0.3] },
      { line: [0.8, 0.6] }, { line: [1, 0.5] }, { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "path-jagged"), JSON.stringify(result.warnings));
});

test("tall narrow filled silhouette path stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    frame: { width: 36, height: 66 },
    commands: [
      { move: [0, 0.8] }, { line: [0.2, 0.4] }, { line: [0.4, 0.7] }, { line: [0.6, 0.3] },
      { line: [0.8, 0.6] }, { line: [1, 0.5] }, { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "path-jagged"), JSON.stringify(result.warnings));
});

test("filled path with curves stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [
      { move: [0, 0.8] }, { quad: [0.3, 0.3, 0.6, 0.6] }, { quad: [0.8, 0.8, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "path-jagged"), JSON.stringify(result.warnings));
});

test("three full-width filled bands without a gradient warn as stripes", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = { type: "zstack", children: [band, band, band] };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("two full-width filled bands stay quiet", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = { type: "zstack", children: [band, band] };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("a gradient sky exempts the stripe warning", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      { type: "gradient", gradient: { stops: [{ color: "accent", at: 0 }, { color: "ground", at: 1 }] } },
      band, band, band,
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("a gradient-filled sky shape exempts the stripe warning", () => {
  const band = {
    type: "path",
    frame: { maxWidth: "infinity", height: 60 },
    commands: [
      { move: [0, 0.6] }, { quad: [0.5, 0.2, 1, 0.5] },
      { line: [1, 1] }, { line: [0, 1] }, { close: true },
    ],
    fill: "accent",
  };
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "zstack",
    children: [
      {
        type: "shape", shape: "rect",
        fill: { kind: "linear", stops: [{ color: "#BFD4E6" }, { color: "#F2E3C1" }] },
        frame: { maxWidth: "infinity", height: 80 },
      },
      band, band, band,
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "scene-stripes"), JSON.stringify(result.warnings));
});

test("hairline path stroke warns", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "path",
    commands: [{ move: [0, 0.5] }, { quad: [0.5, 0.2, 1, 0.5] }],
    stroke: "accent",
    strokeWidth: 1,
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "path-hairline"), JSON.stringify(result.warnings));
});

test("decorative foreach directly in a vstack warns about the axis", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "data.habits",
    child: { type: "shape", shape: "rect", fill: "accent", frame: { width: 5, height: 12 } },
  };
  const result = check(d);
  assert.ok(result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("decorative foreach inside an hstack stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "hstack",
    children: [
      {
        type: "foreach",
        items: "data.habits",
        child: { type: "shape", shape: "rect", fill: "accent", frame: { width: 5, height: 12 } },
      },
    ],
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("foreach of text rows in a vstack stays quiet", () => {
  const d = validDesign();
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "data.habits",
    child: { type: "text", value: "{{ item.name }}", font: { size: 12 } },
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

test("nested foreach grid in a vstack stays quiet", () => {
  const d = validDesign();
  d.data.rows = [[1, 1, 1], [1, 1, 1]];
  d.layouts.small.children[0] = {
    type: "foreach",
    items: "data.rows",
    child: {
      type: "hstack",
      spacing: 10,
      children: [
        {
          type: "foreach",
          items: "item",
          child: { type: "shape", shape: "rect", fill: "accent", frame: { width: 12, height: 18 } },
        },
      ],
    },
  };
  const result = check(d);
  assert.ok(!result.warnings.some((w) => w.code === "foreach-axis"), JSON.stringify(result.warnings));
});

function sceneDesign(scene: { [key: string]: unknown }): ReturnType<typeof validDesign> {
  const d = validDesign();
  d.layouts.small.children[0] = { type: "scene", frame: { width: 140, height: 120 }, ...scene };
  return d;
}

test("valid scene node passes", () => {
  const d = sceneDesign({
    sky: { kind: "linear", angle: 180, stops: [{ color: "#F7B267", at: 0 }, { color: "#5B4B8A", at: 1 }] },
    sun: { x: 0.7, y: 0.35, r: 0.12, color: "#FFD9A0" },
    ridges: [{ color: "#3E3A63", points: [[0, 0.7], [0.5, 0.62], [1, 0.72]] }],
    water: { y: 0.78, color: "#2E2A4F", reflectSun: true },
    subjects: [{ kind: "boat", x: 0.4, baseY: 0.82, height: 0.3, hull: "#17122B", sail: "#EDE7DA" }],
  });
  const result = check(d);
  assert.ok(result.ok, JSON.stringify(result.errors));
});

test("scene rejects unknown subject kind and wild coordinates", () => {
  const d = sceneDesign({
    subjects: [{ kind: "castle", x: 1.7, baseY: 0.8, height: 0.4 }],
  });
  const result = check(d);
  assert.ok(!result.ok);
  assert.ok(result.errors.some((e) => e.code === "schema-bad-value"), JSON.stringify(result.errors));
});

test("scene mound and lantern subjects pass; mound requires color", () => {
  const ok = sceneDesign({
    subjects: [
      { kind: "mound", x: 0.3, baseY: 0.92, height: 0.18, color: "#4A7A52", shade: "#356040" },
      { kind: "lantern", x: 0.8, baseY: 0.95, height: 0.3, color: "#FFC46B", post: "#2A2018" },
    ],
  });
  assert.ok(check(ok).ok, JSON.stringify(check(ok).errors));
  const bad = sceneDesign({
    subjects: [{ kind: "mound", x: 0.3, baseY: 0.92, height: 0.18 }],
  });
  assert.ok(!check(bad).ok);
});

test("scene bush subject passes; bush requires canopy", () => {
  const ok = sceneDesign({
    subjects: [
      { kind: "bush", x: 0.5, baseY: 0.95, height: 0.35, canopy: "#2F6136", shade: "#21402A", fruit: 5, fruitColor: "#C93A22" },
    ],
  });
  assert.ok(check(ok).ok, JSON.stringify(check(ok).errors));
  const bad = sceneDesign({
    subjects: [{ kind: "bush", x: 0.5, baseY: 0.95, height: 0.35 }],
  });
  assert.ok(!check(bad).ok);
});

test("scene vine subject passes", () => {
  const d = sceneDesign({
    subjects: [
      { kind: "vine", x: 0.5, baseY: 0.92, height: 0.45, fruit: 6, fruitColor: "#C93A22", leafColor: "#2F6136", stemColor: "#21402A", trellis: "#7A5230" },
    ],
  });
  assert.ok(check(d).ok, JSON.stringify(check(d).errors));
});

test("scene tree row and fruiting tree warn", () => {
  const tree = (x: number, fruit?: number) => ({ kind: "tree", x, baseY: 0.92, height: 0.5, canopy: "#2F6136", ...(fruit === undefined ? {} : { fruit, fruitColor: "#C93A22" }) });
  const row = sceneDesign({ subjects: [tree(0.2), tree(0.5, 4), tree(0.8)] });
  const result = check(row);
  assert.ok(result.ok, JSON.stringify(result.errors));
  assert.ok(result.warnings.some((w) => w.code === "scene-tree-row"), JSON.stringify(result.warnings));
  assert.ok(result.warnings.some((w) => w.code === "scene-tree-fruit"), JSON.stringify(result.warnings));
  const garden = sceneDesign({ subjects: [tree(0.8)] });
  assert.ok(!check(garden).warnings.some((w) => w.code === "scene-tree-row"));
});

function arcDesign(overrides: any = {}, withSun = true): any {
  const d: any = validDesign();
  if (withSun) d.bindings = { sun: { lat: 59.91, lon: 10.75 } };
  d.layouts.small.children[0] = {
    type: "arc",
    center: { x: 0.5, y: 1.35 },
    radius: 1.2,
    start: 238,
    end: 302,
    stroke: { kind: "linear", stops: [{ color: "#6FA8D8", at: 0 }, { color: "#F59A3C", at: 1 }] },
    strokeWidth: 5,
    marker: { at: "sun.progress", size: 0.22, fill: "accent", halo: 0.5, haloColor: "#F59A3C" },
    frame: { width: 142, height: 56 },
    ...overrides,
  };
  return d;
}

test("arc node with a sun.progress marker passes", () => {
  const result = check(arcDesign());
  assert.ok(result.ok, JSON.stringify(result.errors));
});

test("arc marker expression without a sun binding errors", () => {
  const result = check(arcDesign({}, false));
  assert.ok(!result.ok);
  assert.ok(result.errors.some((e) => e.code === "sun-missing-binding" && e.path === "layouts.small.children[0].marker.at"), JSON.stringify(result.errors));
});

test("arc rejects a backwards or full-circle-exceeding sweep and a zero radius", () => {
  const backwards = check(arcDesign({ start: 300, end: 240 }));
  assert.ok(backwards.errors.some((e) => e.code === "arc-sweep"), JSON.stringify(backwards.errors));
  const tooFar = check(arcDesign({ start: 0, end: 400 }));
  assert.ok(tooFar.errors.some((e) => e.code === "arc-sweep"), JSON.stringify(tooFar.errors));
  const flat = check(arcDesign({ radius: 0 }));
  assert.ok(!flat.ok, JSON.stringify(flat.errors));
});

test("arc with neither stroke nor marker warns, and a hairline stroke warns", () => {
  const bare = arcDesign({ stroke: undefined, marker: undefined });
  const bareResult = check(bare);
  assert.ok(bareResult.warnings.some((w) => w.code === "arc-empty"), JSON.stringify(bareResult.warnings));
  const thin = check(arcDesign({ strokeWidth: 1 }));
  assert.ok(thin.warnings.some((w) => w.code === "arc-hairline"), JSON.stringify(thin.warnings));
});

test("arc marker rays and lift pass; bad types and ranges error", () => {
  assert.ok(check(arcDesign({ marker: { at: 0.5, rays: true, lift: 0.05 } })).ok, JSON.stringify(check(arcDesign({ marker: { at: 0.5, rays: true, lift: 0.05 } })).errors));
  const badRays = check(arcDesign({ marker: { at: 0.5, rays: "yes" } }));
  assert.ok(badRays.errors.some((e) => e.code === "schema-wrong-type" && e.path === "layouts.small.children[0].marker.rays"), JSON.stringify(badRays.errors));
  const badLift = check(arcDesign({ marker: { at: 0.5, lift: 0.9 } }));
  assert.ok(!badLift.ok, JSON.stringify(badLift.errors));
});

test("sun binding requires in-range lat and lon", () => {
  const ok = validDesign() as { bindings?: unknown };
  ok.bindings = { countdown: { target: "2027-03-14T09:00:00Z" }, sun: { lat: 60.39, lon: 5.32 } };
  assert.ok(check(ok).ok, JSON.stringify(check(ok).errors));
  const bad = validDesign() as { bindings?: unknown };
  bad.bindings = { countdown: { target: "2027-03-14T09:00:00Z" }, sun: { lat: 91, lon: 5.32 } };
  assert.ok(!check(bad).ok);
});

test("scene requires boat hull and tree canopy colors", () => {
  const d = sceneDesign({
    subjects: [
      { kind: "boat", x: 0.3, baseY: 0.8, height: 0.3 },
      { kind: "tree", x: 0.7, baseY: 0.9, height: 0.5 },
    ],
  });
  const result = check(d);
  assert.ok(!result.ok, JSON.stringify(result.errors));
});

test("formatIssues numbers the errors", () => {
  const result = check({ version: 2 });
  const text = formatIssues(result);
  assert.match(text, /^1\. /);
  assert.equal(formatIssues(check(validDesign())), "No errors.");
});
