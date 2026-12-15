# Parity cycle 6 QA report: hero-fill floor, signature constructions, scene seating (prompt teaching)

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2ce3612 (parity cycle 5). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Measurement history under protocol v2: cycle 4 4.5/10, cycle 5 4.74/10. This cycle is directly comparable.

## What changed (teaching only, `ai/prompts/system.md`, bundle rebuilt)

1. **Hero width floor**: hero text estimated width (glyphs × font size × 0.55–0.62) must reach at least 80 percent of the inner canvas width; raise the font size instead of pre-shrinking. Concrete anchor: a three-character percent at small needs roughly 72 points or more.
2. **Signature constructions from primitives**: pace verdict as a rounded-rect pill with the delta text on it plus a plan tick at even-pace proportion; battery level as a ring around the bolt or a filled battery outline with the bolt inside; state-first lockup with the glyph centred in a pale disc at top-right, small accent state word, tiny-caps room line, bottom-anchored; weather always states its condition as icon or word.
3. **Scene seating**: every focal element seated on its plane, nothing floats — hull bottom at the waterline with mast from hull centre, sun reflection as a vertical smear directly under the sun, vine path through fruit centres with leaves attached, sun fully above its ridge unless setting.

Suite 309 green. No checker or DSL changes this cycle.

## Batch and scoring

32 generations (8 items × 4 samples, delegates on `ember-go/muse-ember-1.1-free#max`, as generated, no repairs; two stalls relaunched fresh). Checker: 32/32 valid finals, 18 fit warnings (up from 8 in cycle 5 — the width floor pushes font sizes into the checker's overflow estimates; production's repair loop consumes these, raw eval samples ship them).

Score: mean 4.96/10 (cycle 5: 4.74). Per item cycle 5 → 6: sunset 4.0 → 5.4, weather 4.0 → 5.25, word-poster 5.75 → 4.9, battery 7.0 → 6.1, harbour 3.0 → 3.25, garden 3.0 → 4.25, budget-pace 4.6 → 5.0, front-door 6.6 → 5.5.

## Reading of the result

The teaching landed where it aimed: sunset gained over a point (gradient arcs and legible countdowns now common; one sample still truncated its hero at the higher font size), weather recovered with condition stated in the sentence, garden produced its first correctly vined plants (two samples at 5), budget pills appeared in all four samples, and hero-fill is visibly adopted (full-width percents and words). Three regressions are measurement-relevant, not noise:

1. **Dark-in-light returned in 5 of 32 samples** (poster b/c capped at 4, door b capped, harbour a/b scored 2). Cycle 5 had 1 of 32. The checker flags this class reliably, but the raw eval path has no repair turn, so palette discipline still depends on generation-time mood. This is the strongest argument for running the checker inside generation (production already does) and for best-of-N selection.
2. **Battery c rendered its percent sign as baseline dots ("78...")** — the width floor pushed the hero to a size where the percent glyph truncates. Hero-fill without a fit guard trades one cap for another.
3. **Scenes remain the floor**: harbour best sample is 5, garden best is 5, across six cycles. Even correct seating and full-bleed layout do not produce reference-grade scene craft from this generator; reviewers consistently name token pictograms on flat bands.

Mean movement per cycle is now +0.2 to +0.5 with the bar at 8.5 and a per-item floor of 7 that no scene item has approached (best-ever harbour sample: 5; garden: 5). Cycle 7 is the decisive experiment for the remaining lever, best-of-N selection, measured honestly: 8 fresh samples per item, a checker-based selector (warnings weighted, fit warnings heaviest, then hero-fill estimate), reviewer scores for every sample, and three numbers reported per item — mean of 8, selector pick, oracle best. If the selector-picked mean lands under ~6, the evidence supports declaring the DSL/model ceiling and closing the loop with a final report rather than lowering the bar.

## Status

Parity cycle 6: 4.96/10 mean under protocol v2, 32/32 checker-valid, 18 fit warnings, suite 309 green. Artifacts: prompts at `evals/runs/parity-cycle6/prompts.json`, this report, `summary-a..d.md` here; renders under `out/parity6a-sheets/` through `out/parity6d-sheets/`; raw designs local and gitignored under `evals/runs/parity6-raw/`; request dumps under `out/parity6-requests/`.
