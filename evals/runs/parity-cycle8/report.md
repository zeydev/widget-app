# Parity cycle 8 QA report: vision revision loop (Route A) and declarative scene node (Route B)

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 4720218 (parity cycle 7, ceiling declared under old constraints). The owner rejected the ceiling conclusion and authorized creative routes beyond model changes, including DSL changes. This cycle ran two such routes in parallel. Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## Route A: vision revision (generate, render, look, fix)

Method: the cycle 7 selector picks (the weakest reasonable starting points, mean craft 4.25–4.56) were revised by a fresh delegate per item that viewed the pick's light/dark renders plus the reference widget, then rewrote the design JSON. No checker input. Scoring: four fresh reviewers, each scoring both versions blind (order unknown to them is not guaranteed; versions labeled 1/2) — paired scoring removes the inter-reviewer variance that plagued cycle 7 comparisons.

Paired results (v1 pick → v2 revised):

| Item | v1 | v2 | Delta |
|---|---:|---:|---:|
| ref-f1-sunset-countdown | 5 | 7 | +2 |
| ref-f2-weather-coat | 5 | 6 | +1 |
| ref-f1-word-poster | 5 | 7 | +2 |
| ref-f1-battery | 3 | 8 | +5 |
| ref-f6-harbour | 4 | 6 | +2 |
| ref-f6-garden | 2 | 4.5 | +2.5 |
| ref-f5-budget-pace | 5 | 6 | +1 |
| ref-f8-front-door | 5 | 7 | +2 |
| **Mean** | **4.25** | **6.44** | **+2.19** |

Every item improved. The revision delegate fixed exactly the visible defect classes blind generation cannot see: melted sun markers replaced with seated discs, the broken "78..." percent rebuilt as a ring around a bolt (3 → 8, the single largest gain), floating fruit re-seated on a vine through every fruit centre, inset letterbox strips expanded to full-bleed scenes, detached plan ticks given seated markers with labels, stranded room captions pulled into tight stacks. Remaining gaps are now mostly reference-fidelity limits (flat vector bands vs photographic texture, missing pace-line chart, oversized numerals vs Lumy's small headline) rather than broken geometry.

Checker: revised set 8/8 valid, 9 fit warnings.

## Route B: declarative `scene` node (DSL)

Built this cycle: a `scene` node type in `lang/types.ts`, `lang/schema.json`, `lang/checker.ts` (structure, bounds, kinds, limits: 6 ridges, 8 subjects), `lang/render.ts` (SVG sky/sun/ridges/water/subjects), Swift mirror in `Packages/WidgetCore` (Design.swift decode/encode, WidgetView.swift rendering; uncompiled on this Windows box, fixture-synced), docs (`docs/widget-language.md`, `ai/prompts/language.md`), prompt teaching (family 6 prefers the scene node for harbour/garden/coast/sunset), and hand-built scene-node harbour/garden few-shot examples replacing the previous full-bleed examples (semantically verified: only those two examples changed). Suite 313 green (4 new tests: scene checker accept/reject cases, render output).

Coordinates are frame fractions (0–1). Subjects are seated by construction: boat hull bottom exactly at baseY with mast from hull centre, plant stem from baseY with leaves attached along it and fruit hanging from stem points, tree trunk grounded with fruit seated on the canopy circle. Render-verified example frames look correct.

Measured result: 4 fresh samples each for harbour and garden with the new teaching. Harbour mean 4.0 (cycle 7 pool: mean-of-8 4.25, best 6; scene best 5). Garden mean 3.5 (pool: 3.0, best 5; scene best 5). **No improvement.** Diagnosis from reviewer notes: the generator uses the scene node with a small frame height as a bottom strip under a text panel (3 of 4 harbour, 2 of 4 garden), defeating the full-bleed construction the examples demonstrate; the sun halo circle is bisected by the horizon ridge and its reflection reads as a dangling stub; garden plants come out icon-small in strip mode. Seating defects are gone (no floating fruit, no melted markers in scene samples) but scale/placement defects replaced them. The node enforces seating, not composition.

## Reading and next cycle

Route A is the first lever in eight cycles that moved every item, by +1 to +5. It works because the remaining defect classes are visible-in-render and invisible in JSON: the generator cannot seat what it cannot see. Route B proves the complementary point: guarantees by construction help only where the generator's choices are the bottleneck; composition choices (frame size, full-bleed vs strip) remain free variables it gets wrong.

Cycle 9 stacks the routes and productionizes Route A:

1. **Vision revision in the production path** (`ai/generate.ts`): after generation and checker repair, optionally render the design, attach the PNG(s) to a revision turn, and let the model fix visible defects; checker re-runs on the revision. Behind a request option, off by default until measured. Unit tests with the fake provider.
2. **Scene node fixes**: drop the sun halo disc (bisected-halo defect), teach a numeric frame floor for place subjects (scene frame at least 80 percent of canvas height when the reference fills the tile; strip mode only when the pattern is scene-at-edge), and regenerate harbour/garden.
3. **Stacked eval**: fresh harbour/garden (fixed scene teaching) plus vision revision on every item's fresh sample, scored paired against unrevised originals. Success criterion for continuing: revised mean rises above cycle 8's 6.44 with no item below 5.

## Status

Parity cycle 8: Route A revised mean 6.44/10 (paired, +2.19 over picks), Route B scene samples harbour 4.0 / garden 3.5 (no gain over pool). 8/8 revised and 8/8 scene designs checker-valid. Suite 313 green. Swift scene mirror written but not compiled here. Artifacts: this report, `summary-revised.md`, `summary-scene-a..d.md`, `prompts.json` here; renders under `out/parity8-revised-sheets/`, `out/parity8scene{a,b,c,d}-sheets/`, `out/parity8-scene-sheets/`; raw designs local and gitignored under `evals/runs/parity8-raw/`; request dumps under `out/parity8-requests/`.
