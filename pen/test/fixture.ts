// What the Swift tests read: one design with everything a drawing can hold, and
// the steps this kit makes of it. Write it with `node pen/test/fixture.ts`.
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { open } from "./load.ts";

export const path = join(import.meta.dirname!, "../../Packages/WidgetCore/Tests/WidgetCoreTests/Fixtures/pen.json");
const code = `function widget(d) {
  const water = Math.max(0, d.water);
  return tile(170, "#12324A", "#0B2233",
    '<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7FD6FF"/><stop offset="1" stop-color="#2B8FD0" stop-opacity=".8"/></linearGradient><clipPath id="c"><circle cx="50" cy="96" r="30"/></clipPath><mask id="m"><rect x="20" y="66" width="60" height="60" fill="#fff"/><circle cx="50" cy="96" r="8" fill="#000"/></mask></defs>'
    + '<g mask="url(#m)"><g clip-path="url(#c)"><rect x="20" y="' + (126 - Math.min(1, water / d.goal) * 60) + '" width="60" height="60" fill="url(#g)"/></g></g>'
    + '<circle cx="50" cy="96" r="30" fill="none" stroke="#FFFFFF" stroke-width="2" stroke-dasharray="4 3" opacity=".6"/>'
    + tx(16, 31, "Water", 13, "#FFFFFF") + tx(154, 104, String(water), 34, "#FFFFFF", { a: "end", w: 600 })
    + timer(154, 31, 13, "#FFFFFF", { to: d.next, a: "end" })
    + tapArea(110, 116, 44, 44, { key: "water", add: 1, say: "Add a glass" }));
}`;

export function fixture() {
  const samples = [{ water: 3, goal: 8, next: 1_800_003_600_000 }, { water: 8, goal: 8, next: 1_800_007_200_000 }];
  const pen = open(code, 170, 170, samples);
  const design = {
    version: 1, name: "Water", data: { goal: 8, next: 1_800_003_600_000 }, bindings: {}, palette: { ground: "#12324A", ink: "#FFFFFF" },
    layouts: { small: { type: "text", value: "{{ state.water > 0 ? state.water : 0 }} of {{ data.goal }}", font: { size: 17 }, color: "ink", background: "ground" } },
    pen: { inputs: { water: "state.water > 0 ? state.water : 0", goal: "data.goal", next: "data.next" }, samples, code: { small: code }, fit: { small: pen.fit } },
  };
  return { now: 1_800_000_000_000, design, steps: pen.draw(samples[0], { now: 1_800_000_000_000 }) };
}

if (process.argv[1] === import.meta.filename) writeFileSync(path, JSON.stringify(fixture(), null, 1) + "\n");
export const saved = (): unknown => JSON.parse(readFileSync(path, "utf8"));
