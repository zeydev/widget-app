// The numbers behind the fine charts. Packages/WidgetCore/.../ChartMath.swift
// is the same maths; chart.test.ts and ChartMathTests.swift share their cases.

export type ChartScale = "zero" | "fit";

/** Snap floating point noise at whole-item boundaries. Preserve partial marks. */
export function meterPosition(progress: number, count: number): number {
  const filled = Math.min(1, Math.max(0, progress)) * count;
  const nearest = Math.round(filled);
  return Math.abs(filled - nearest) < 1e-10 ? nearest : filled;
}

/** A fixed number of things gets one cell per thing. Otherwise the stripes
 * form a continuous scale, independent of any invented target count. */
export function meterPlan(width: number, height: number, cells?: number) {
  const w = Math.max(1, width), h = Math.max(1, height);
  if (cells === undefined) {
    const count = Math.max(5, Math.min(60, Math.round(w / (w < 200 ? 6.5 : 9))));
    const lean = Math.min(h * 0.36, w / count * 1.3);
    return { count, columns: count, rows: 1, lean, gap: (w - lean) / count * 0.24 };
  }
  const count = Math.min(120, Math.max(1, Math.round(cells)));
  // Prefer full rows, with near-square cells. A prime total may need a short row.
  let columns = count, best = Infinity;
  for (let c = 1; c <= count; c++) {
    const rows = Math.ceil(count / c);
    const loss = Math.abs(Math.log(w * rows / (h * c))) + 2 * (c * rows - count) / count;
    if (loss < best) { best = loss; columns = c; }
  }
  const rows = Math.ceil(count / columns);
  return { count, columns, rows, lean: 0, gap: Math.min(3, w / columns * 0.19, h / rows * 0.19) };
}

/** Partition line points at missing input, even inside a compressed column.
 * Use the same representative as chartResample (first maximum, then latest). */
export function chartBreaks(values: (number | null)[], slots: number): Set<number> {
  const breaks = new Set<number>();
  if (values.length <= slots || !values.includes(null)) return breaks;
  let previous = -1;
  for (let i = 0; i < slots; i++) {
    const start = Math.floor(i * values.length / slots), end = Math.floor((i + 1) * values.length / slots);
    let at = -1;
    for (let j = start; j < end; j++) {
      if (values[j] !== null && (at < 0 || values[j]! > values[at]!)) at = j;
    }
    if (i === slots - 1) at = values.length - 1;
    if (at < 0) continue;
    if (previous >= 0 && values.slice(previous + 1, at).includes(null)) breaks.add(i);
    previous = at;
  }
  return breaks;
}

/** How many bars or points fit a width before they blur together. */
export function chartSlots(width: number, style: "bars" | "line"): number {
  const pitch = width < 200 ? 4.6 : 6.1;
  return Math.max(2, Math.floor(width / pitch + 0.5) + (style === "line" ? 1 : 0));
}

/** Too many values: group them. A line keeps each group's highest so a spike survives, bars its average. The newest value always stays exact. */
export function chartResample(values: (number | null)[], slots: number, style: "bars" | "line"): (number | null)[] {
  const n = values.length;
  if (n <= slots) return values;
  const out = Array.from({ length: slots }, (_, i) => {
    const part = values.slice(Math.floor((i * n) / slots), Math.floor(((i + 1) * n) / slots)).filter((v): v is number => v !== null);
    if (part.length === 0) return null;
    return style === "line" ? Math.max(...part) : part.reduce((a, b) => a + b, 0) / part.length;
  });
  out[slots - 1] = values[n - 1];
  return out;
}

/** Where an old index lands after resampling. */
export function chartSlotOf(index: number, count: number, slots: number): number {
  if (count <= slots) return index;
  if (index >= count - 1) return slots - 1;
  return Math.min(slots - 1, Math.floor(((index + 1) * slots - 1) / count));
}

/**
 * Bottom and top of the chart. "fit" leaves a quarter under the lowest value.
 * minSpan is the smallest range worth a full-height chart, so a flat series stays flat.
 */
export function chartRange(values: (number | null)[], scale: ChartScale, minSpan = 0): { low: number; high: number } {
  const known = values.filter((v): v is number => v !== null);
  const min = known.length > 0 ? Math.min(...known) : 0;
  const max = known.length > 0 ? Math.max(...known) : 0;
  if (scale === "zero") {
    const low = Math.min(0, min);
    const span = Math.max(minSpan, max - low);
    return { low, high: low + (span > 0 ? span : 1) };
  }
  const span = Math.max(minSpan, max - min) || Math.abs(max) * 0.1 || 1;
  return { low: min - span / 3, high: min + span };
}

/** Ticks round a dial of this radius: always even, so one sits at the top and one at the bottom. */
export function dialTicks(radius: number): number {
  return Math.min(56, Math.max(24, 2 * Math.floor(radius * 0.405 + 0.5)));
}
