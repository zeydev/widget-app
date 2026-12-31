import { test } from "node:test";
import assert from "node:assert/strict";
import { chartBreaks, chartRange, chartResample, chartSlotOf, chartSlots, dialTicks, meterPlan, meterPosition } from "./chart.ts";
import { renderWidget } from "./render.ts";
import { check } from "./checker.ts";
import { buildContext } from "./context.ts";

// Same cases as ChartMathTests.swift.
test("density follows the width", () => {
  assert.deepEqual([chartSlots(138, "bars"), chartSlots(332, "bars"), chartSlots(138, "line"), chartSlots(332, "line"), chartSlots(3, "bars")], [30, 54, 31, 55, 2]);
  assert.deepEqual([dialTicks(69), dialTicks(76), dialTicks(40), dialTicks(10)], [56, 56, 32, 24]);
});

test("a line keeps spikes, bars keep averages, and both keep the newest value", () => {
  const values = [1, 9, 1, 1, null, null, 2, 4];
  assert.deepEqual(chartResample(values, 4, "line"), [9, 1, null, 4]);
  assert.deepEqual(chartResample(values, 4, "bars"), [5, 1, null, 4]);
  assert.deepEqual(chartResample([1, 2], 4, "bars"), [1, 2]);
  assert.deepEqual([chartSlotOf(1, 8, 4), chartSlotOf(7, 8, 4), chartSlotOf(4, 8, 4), chartSlotOf(3, 5, 9)], [0, 3, 2, 3]);
});

test("a resampled index names the group that holds it", () => {
  for (const [count, slots] of [[55, 31], [56, 30], [100, 54], [57, 56]]) {
    for (let i = 0; i < count - 1; i++) {
      const slot = chartSlotOf(i, count, slots);
      assert.ok(Math.floor((slot * count) / slots) <= i && i < Math.floor(((slot + 1) * count) / slots), `${i} of ${count} in ${slots}`);
    }
  }
});

test("the range starts at zero or fits, and a small wobble stays small", () => {
  assert.deepEqual(chartRange([10, 40], "zero"), { low: 0, high: 40 });
  assert.deepEqual(chartRange([10, 40], "zero", 100), { low: 0, high: 100 });
  assert.deepEqual(chartRange([10, 40], "fit"), { low: 0, high: 40 });
  assert.deepEqual(chartRange([4, 7], "fit", 30), { low: -6, high: 34 });
  assert.deepEqual(chartRange([0, 0], "zero"), { low: 0, high: 1 });
  assert.deepEqual(chartRange([], "zero"), { low: 0, high: 1 });
  const flat = chartRange([50, 50], "fit");
  assert.ok(flat.low < 50 && flat.high > 50);
});

const design = (node: object, history: unknown = Array.from({ length: 50 }, (_, i) => i + 1)) => ({
  version: 1, name: "Chart", palette: { ground: "#060606", ink: "#FFFFFF", a: "#8FCB5F", b: "#F4FA96" }, data: { history, share: 0.53 },
  layouts: { small: { type: "vstack", background: "ground", padding: 16, children: [node] } },
});
const frame = { height: 60, maxWidth: "infinity" };
const draw = (node: object, history?: unknown) => {
  const d = design(node, history);
  return renderWidget(d, "small", { dark: true, ctx: buildContext(d, { now: new Date("2026-12-10T09:30:00Z") }) });
};

test("fine charts pass the checker and draw", () => {
  const bars = { type: "bars", values: "data.history", detail: "fine", color: "a", colors: ["a", "b"], scale: "fit", minSpan: 40, highlightIndex: 49, frame };
  const line = { type: "bars", style: "line", values: "data.history", detail: "fine", color: "a", scale: "zero", highlightIndex: 49, frame };
  const dial = { type: "ring", progress: "data.share", detail: "fine", colors: ["a", "b"], frame: { width: 138, height: 138 } };
  for (const node of [bars, line, dial]) assert.deepEqual(check(design(node)).errors, []);
  assert.equal(draw(bars).match(/data-bar/g)?.length, 30);
  assert.match(draw(line), /stroke-dasharray/);
  // 56 ticks, 29 lit, and the one 53% ends in part lit over its dim one.
  assert.equal(draw(dial).match(/<rect/g)?.length, 57);
  assert.match(draw(dial), /fill-opacity="0.68"/);
});

test("zero-based bars distinguish no rain, a trace, and a missing hour", () => {
  const node = { type: "bars", values: "data.history", detail: "fine", colors: ["a","b"], color:"a", scale:"zero", highlightIndex:0, frame };
  const mixed = draw(node, [0, 0.01, 2, null, 10]);
  assert.equal(mixed.match(/data-bar/g)?.length, 3);
  assert.equal(mixed.match(/data-gap/g)?.length, 1);
  assert.equal(mixed.match(/data-zero/g)?.length, 1);
  assert.match(mixed, /height:0.1%;min-height:1px/);
  const dry = draw(node, Array(24).fill(0));
  assert.equal(dry.match(/data-zero/g)?.length, 24);
  assert.doesNotMatch(dry, /data-bar|data-gap|NaN|Infinity/);
});

test("missing readings leave a gap, not a drop to zero", () => {
  const html = draw({ type: "bars", style: "line", values: "data.history", detail: "fine", color: "a", frame }, [5, 6, null, 7, 8]);
  assert.equal(html.match(/data-line/g)?.length, 2);
  assert.ok(!draw({ type: "bars", values: "data.history", detail: "fine", color: "a", frame }, [null, null]).includes("NaN"));
});

test("a gap inside a downsampled group still separates the line and cannot receive a marker", () => {
  const history: (number | null)[] = Array.from({ length: 62 }, (_, i) => i + 1);
  history[12] = null;
  assert.deepEqual([...chartBreaks(history, 31)], [6]);
  const line = { type: "bars", values: "data.history", style: "line", detail: "fine", color: "a", frame };
  const missing = draw({ ...line, highlightIndex: 12 }, history);
  assert.equal(missing.match(/data-line/g)?.length, 2);
  assert.doesNotMatch(missing, /radial-gradient/);
  assert.doesNotMatch(draw({ ...line, highlightIndex: 99 }, history), /radial-gradient/);
  assert.match(draw({ ...line, highlightIndex: 61 }, history), /radial-gradient/);
  const descending = [9, null, 7, 6, null, 4];
  assert.deepEqual([...chartBreaks(descending, 3)], [1, 2]);
});

test("a bounded collection meter keeps every slot and a striped meter shows partial progress", () => {
  const meter = { type: "meter", progress: "data.share", colors: ["a", "b"], frame };
  assert.deepEqual(check(design({ ...meter, cells: 40 })).errors, []);
  const marks = (html: string) => [html.match(/data-meter="lit"/g)?.length ?? 0, html.match(/data-meter="track"/g)?.length ?? 0];
  for (const [progress, lit] of [["0", 0], ["27 / 40", 27], ["1", 40], ["-1", 0], ["3", 40]] as const) {
    const html = draw({ ...meter, cells: 40, progress });
    assert.deepEqual(marks(html), [lit, 40 - lit]);
    assert.doesNotMatch(html, /NaN|Infinity/);
  }
  assert.deepEqual(marks(draw(meter)), [12, 10]);
  // Floating point roundoff must not add a sliver or paint a ghost track.
  for (const [n, cells] of [[7, 25], [15, 22], [29, 100]]) {
    assert.deepEqual(marks(draw({ ...meter, cells, progress: n + " / " + cells })), [n, cells - n]);
  }
  assert.deepEqual(marks(draw({ ...meter, cells: 25, progress: "7.25 / 25" })), [8, 18]);
  assert.deepEqual(marks(draw({ ...meter, progress: "null" })), [0, 0]);
  for (const cells of [0, 0.5, 121, "10"]) {
    assert.ok(check(design({ ...meter, cells })).errors.some(e => e.path.endsWith(".cells")));
  }
  assert.ok(check(design({ ...meter, progress: "data.missing" })).errors.length);
});

test("all supported totals fit small, narrow and medium rectangles without a spurious row", () => {
  for (let cells = 1; cells <= 120; cells++) {
    for (let n = 0; n <= cells; n++) assert.equal(meterPosition(n / cells, cells), n);
    for (const [w, h] of [[138, 52], [332, 75], [70, 140], [48, 12]]) {
      const { count, rows, columns, gap } = meterPlan(w, h, cells);
      assert.equal(count, cells);
      assert.equal(rows, Math.ceil(cells / columns));
      assert.ok(gap >= 0 && gap * columns < w && gap * rows < h);
    }
  }
  assert.equal(meterPlan(138, 52, 40).columns, 10);
  assert.equal(meterPlan(138, 52, 41).columns, 11);
});

test("fine settings are refused where they would do nothing", () => {
  const codes = (node: object) => check(design(node)).errors.map((e) => `${e.path.split(".").at(-1)} ${e.code}`);
  assert.deepEqual(codes({ type: "bars", values: "data.history", color: "a", minSpan: 4, frame }), ["minSpan schema-bad-value"]);
  assert.deepEqual(codes({ type: "bars", style: "line", values: "data.history", detail: "fine", color: "a", colors: ["a", "b"], frame }), ["colors schema-bad-value"]);
  assert.deepEqual(codes({ type: "ring", progress: "data.share", detail: "fine", colors: ["a"], frame }), ["colors schema-bad-value"]);
  assert.ok(codes({ type: "ring", progress: "data.share", detail: "shiny", frame }).length > 0);
});
