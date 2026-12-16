# Parity cycle 20 QA report: arc primitive and vine land, sunset teaching regresses, finals 5.75

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 1697cfae (parity cycle 19). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Arc primitive (DSL)**: new `arc` node across TS types/schema/checker/render, Swift `Design.swift` decode/encode and `WidgetView.swift` rendering, docs and teaching. `center` {x, y} and `radius` are frame fractions (ellipse radii are radius times frame width and height); `start`/`end` are degrees (0 east, clockwise, top 270, defaults 180/360); `stroke` takes a color or gradient. The marker `{at, size, fill, halo, haloColor}` is seated on the curve by construction: `at` is a fraction 0 to 1 or an expression (`sun.progress`) evaluated at render time, `size`/`halo` are diameters as fractions of frame height. Checker validates center/radius/sweep (positive, at most 360), hairline and empty warnings, and the marker expression in scope. This removes the hand path-plus-offset-symbol assembly whose marker seating failed in cycles 16-19.
2. **Vine subject (DSL)**: new scene subject `vine` (trellis posts and rails, wired stem, leaves at nodes, fruit hanging in clusters) across TS/Swift/checker/schema/docs/teaching. Checker warnings added: `scene-tree-row` (3 or more trees) and `scene-tree-fruit` (fruit dots in a tree canopy).
3. **Teaching and examples**: sunset pattern now prescribes the arc node cropped at the frame edges with a halo marker; harbour uses an arc overlay with the marker as the sun and a headline-weight bound countdown; tomatoes use vine subjects, at most one fruitless tree; weather carries no place-header row, verdict directly under the numeral, saturated light ground. Sunset, harbour, and garden few-shot examples converted. `revise.md` gained a sun-path construction rule; `judge.md` gained a subject-content cap (a label contradicted by the pictured subject caps at 4).
4. **Tests**: 8 new (arc validation, sweep, sun-missing-binding on marker.at, hairline/empty warnings, vine, tree warnings, arc seating render, vine render). Suite 332 green (was 324).

## Batch and scoring

Fresh pipeline batch: 2 samples/item × (gen + rev1 + rev2) = 48 generations in waves of 8. Checker-valid 48/48 (originals 16/16, rev1 16/16, rev2 16/16), the first fully-valid batch. Adoption at generation: sunset 2/2 arc + sun binding, harbour 2/2 arc + sun binding, garden 2/2 vine; all retained through both revisions in all 6 versions per item. Two judge delegates failed on provider errors and were relaunched. Dual judges per item (16 verdicts, pools of 6, rotated labels, summed scores, ties to single-judge max then Judge A): sunset s2-rev1 (12), weather s2-rev1 (16, both agreed), poster s2-rev2 (14-14 tie, single-judge max 8), battery s1-rev2 (14-14 tie, single-judge max 8), harbour s2-rev1 (15-15 tie, Judge A priority), garden s2-rev1 (11-11 tie, Judge A priority), budget s2-rev2 (14, both agreed), door s1-rev1 (15.5). Independent blind scoring of the 8 finals:

| Item | Cycle 19 final | Cycle 20 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 5 | s2-rev1 | 3 |
| ref-f2-weather-coat | 6 | s2-rev1 | 6 |
| ref-f1-word-poster | 7 | s2-rev2 | 6 |
| ref-f1-battery | 8 | s1-rev2 | 7 |
| ref-f6-harbour | 6 | s2-rev1 | 6 |
| ref-f6-garden | 4 | s2-rev1 | 5 |
| ref-f5-budget-pace | 7 | s2-rev2 | 6 |
| ref-f8-front-door | 8 | s1-rev2 | 7 |
| **Mean** | **6.38** | | **5.75** |

Seven-batch independent means: 6.00, 5.75, 5.88, 5.75, 5.88, 6.38, 5.75. Findings:

- **Sunset regressed 5 to 3, and the mechanism is not the cause.** The arc primitive worked as designed: every sunset version seats the marker on the curve, and judges praised the seating. The picked version's parameters failed: the arc runs off the right card edge with no visible terminating end, which the independent reviewer scored under the truncated-hero cap (at most 3); the marker is a large disc with a halo blob straddling a thick stroke, obscuring the gradient; the lower third is dead ground. Cycle 20 teaching prescribed exactly this (edge-cropped arc, halo marker) from a reading of the Lumy borrow. The cycle 19 reviewer read the same borrow the opposite way (cropped edge-to-edge arc, small glyph above the line) and this cycle's reviewer reads it as a contained arc finishing inside the card with a small rayed glyph over a thin arc. Reviewers disagree on the reference, but they agree on the invariant defects across all four sunset cycles at 5, 5, 5, 3: dead lower ground, oversized countdown type, and a marker that is either merged, floating, or oversized. The judges also misaligned this cycle: both rewarded edge-to-edge crop and glow that the independent reviewer capped.
- **Garden improved 4 to 5 and the content cap is gone.** The picked version uses trellised vines, and the independent reviewer no longer caps it for botanical contradiction; the new judge cap was applied to the apple-canopy versions in the pool. Remaining caps are composition: three competing text layers (eyebrow, oversized headline, central pill), flat side-on stripes against the isometric borrow, and a dark mode that is a palette swap with no night-specific detail.
- **Harbour flat at 6.** Judges loved the edge-to-edge arc versions (two 8s); the independent reviewer again dings the clipped arc ends, flat vector water against the photo borrow, and a low-contrast light-mode headline. The arc-through-the-disc defect from cycle 19 is fixed (marker is the sun now); the crop reading is the same judge/independent split as sunset.
- **Weather flat at 6 with a new defect**: the degree glyph floats detached from the numeral in the picked version, plus the header row and bottom-pinned verdict persist despite new teaching. Poster, battery, budget, door each slipped 1 (7, 8, 7, 8 to 6, 7, 6, 7) on items with no structural change this cycle; fresh-reviewer variance (about ±1.5) is the likely explanation, and no mechanism conclusion is drawn from those four moves.
- **Validity is now boring**: 48/48 checker-valid first-try at generation, the first such batch. The checker and dispatch protocol are no longer the constraint; teaching parameters and judge alignment are.

## Next cycle

Cycle 21:

1. **Sunset/harbour arc parameters reversed**: contained arc with both endpoints visible inside the card (no edge exit), thin stroke (about 3pt at small), small marker (about 0.07 of frame height, halo at most twice the marker or none), arc seated low so its feet anchor the lower tile instead of leaving a dead third, small centered two-line headline. Update system teaching, `revise.md` rule 7, and the sunset/harbour examples to match; the Lumy borrow's two readings agree that the sun glyph is small and the arc is thin.
2. **Judge alignment for arcs**: an arc exiting the card edge without a visible end docks as truncation risk; an oversized halo or disc straddling the stroke costs 2 (it obscures the gradient the borrow carries). Add both to `judge.md`.
3. **Garden text discipline**: one small status line only (tiny corner pill or in-artwork line), never eyebrow plus headline plus pill stacked over the scene; add the corresponding judge cap for three competing text layers.
4. **Weather numeral integrity**: temperature and degree in one text node so the glyph cannot detach; verdict sentence in the numeral ink directly under the numeral.

Success criterion: mean back above 6.25 with sunset at 5 or better (no truncation cap); if sunset caps again on composition rather than construction, the next route is a per-family layout template for the countdown-arc pattern (cycle 17 fallback).

## Status

Parity cycle 20: finals 5.75/10 independent (floor 3), bar batch not met. Checker 48/48 valid. Suite 332 green. Swift arc/vine mirror uncompiled (no Swift toolchain on this box). Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity20s{1,2}-sheets/`, `out/parity20s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity20-raw/`; request dumps under `out/parity20-requests/`.
