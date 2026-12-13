# Cycle 85 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 649a8d7 (cycle 84 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-85/prompts.json`, ten categories with two each. Probes: computed calendar reliability (deep violet, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (school costs total 240), descender regressions after the cycle 73, 74, 78, and 83 rules at the 2.0 frames (squash soup Vegetable loop, spinach watering lines, school chart label "bag"), small recipe completeness (english muffins, the longest small dish name yet), symbol motifs (sun midwinter-sunrise pair on gold), done-state texts (long-word boysenberries header, wall sits), hero temperature (Pori wind), 28-row stepped ticks (spinach), scene grammar v2 thirty-sixth full cycle (moorland, measured vstack scene brief with every element inside the frame).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no repairs. Warnings on records: horn `text-overflow` estimate (the render shows the header genuinely ellipsised, below) and finish81 `text-overflow` estimate (the render shows the header whole). Creates with zero warnings on records: 18 of 20 (horn and finish81 carry the warnings above). The calendar pair and the moorland scene earned zero warnings.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 19 of 22 PASS as generated. Subsets A, C, and D passed whole. Subset B found three P0s, all verified against the renders by the coordinator:

1. Horn fund small tile: the tracked header ellipsises to "HORN FUND SAV..." beside its music icon at small (generator fault; the checker's overflow estimate was correct here). Fixed by adding the horn example to the small-tile tracked-header clause. Rerun shortened the header to "HORN FUND" with the saved words in the lines below and blind-passed.
2. School costs chart labels: the "bag" label's "g" descender is flat-sliced to a q-like stem in medium and large at full 2.0-times frames. 
3. Squash soup ingredient list: "Vegetable" flat-slices its "g" to a stem plus detached speck at a 42pt frame for 19pt type (2.21 times, above every prior rule).

Items 2 and 3 share one root cause, and it is not the designs: crop comparison of a passing and a failing render at near-identical frames showed the slice is position-sensitive, and the TS renderer sets text line-height 1.2 with overflow hidden on line-limited text, clipping descender ink that extends past the line box. SwiftUI draws those glyphs whole (no line-box clipping), so the renders were failing designs the app would draw correctly. Fixed at the root in `lang/render.ts`: text and root line-height 1.2 to 1.35, with a regression test. The two designs are unchanged; re-rendered under the fixed renderer both blind-pass with loops complete, and spot re-renders of the batch (moorland scene, boysenberries tile, finish81 list) show no layout regression. The prompt frame rules from cycles 73-83 stand as harmless margin.

No claimed P0 was rejected this cycle. Held as generated: deep violet calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the violet today fill; school costs total 240 intact in every size with "this month" in every size and no ellipsised header; english muffins name whole with servings at small; boysenberries and wall sits done states in words with counts and the long header whole; Pori five-day rows with a true footer inside; spinach 14 of 28 and 48 of 96 with stepped ticks and both names and counts in every size; midwinter-sunrise pair with a clean sun motif and edit applied.

## Warning analysis

Scored-set warnings: finish81 `text-overflow` estimate only (false positive on the render; the horn warning left with its rerun). All kept in the tally. Creates warnings-free in the scored set: 19 of 20. Not strict-clean (three verified P0s as generated plus the kept warning); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 11, warm-cream 6, other-pale 5, dark 0. Warm-cream with rust: 6. Explicit deep violet and gold families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-sixth cycle: the moorland scene passes blind with all text clear above a full-width panel anchored at the bottom padding (orange gradient sky, small sun glyph seated on the far ridge crest, cottage glyph for the shepherd hut at the right power point, pale path line running to it, dark foreground slope at left); every element stays inside the panel. Residual flaws are the panel's wide empty sky (the sparsest composition since cycle 83), the hut glyph reading as a barn, and the path line reading as a long scratch. Other minor flaws, none P0: the horn rerun stacks its saved line under the amount in a quieter order than the original; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 85 is scored-clean after fixes (22/22 scored PASS; one generator P0 fixed by prompt and rerun-passed, two renderer-artifact P0s fixed in `lang/render.ts` with designs unchanged and re-rendered blind-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 288 tests after the renderer regression test. Cycle 86 launches after this commit on the T3-endpoint route, rendering under the fixed line-height from here on. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-85/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c85/` plus the January calendar renders under `out/c85-jan/` and `out/c85-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
