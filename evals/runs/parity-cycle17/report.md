# Parity cycle 17 QA report: rubric alignment, coherence fixed, plateau at 5.8

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 87f1dcf (parity cycle 16). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Judge rubric alignment** (`ai/prompts/judge.md`): bound-data contradictions cap at 4; hero type far larger than the reference's and invented landscape/decoration each cost 2 points. Judges applied both penalties explicitly this cycle (sunset and door verdicts cite the deductions).
2. **Weather coherence** (`ai/prompts/system.md`): the verdict sentence is derived from the same bound condition/temperature it sits beside; hardcoded advice next to bound values fails.
3. **Harbour bound headline + thin arc**: headline values bound to the countdown binding; arc stroke about 3pt at small; scene sun r at most 0.08 seated on the line; reflection off.
4. **Sunset discipline**: headline at most about 28pt at small on a plain ground; thick dome arcs and invented horizon bands fail.
5. **Revision preserves mechanisms** (`ai/prompts/revise.md`): keep working constructions (bushes stay bushes, pace line stays a line pair); never hardcode advice beside bound values; fix contradicting verdict text.

Suite 321 green.

## Batch and scoring

Fresh pipeline batch, same shape: 2 samples/item, gen + rev1 + rev2. Checker: originals 16/16, rev1 16/16, rev2 14/16 (s1-rev2 budget excluded for a 34-command path over the 32 limit; s2-rev2 garden excluded for more than 8 scene subjects). Dual judges per item with 5-version pools for budget/garden (16 judges, rotated labels, summed scores, ties to single-judge max, then Judge A): sunset s2-rev1 (13, dead tie broken to Judge A), weather s1-rev1 (17), poster s1-rev2 (14), battery s2-rev1 (17), harbour s1-rev1 (15), garden s1-rev1 (15), budget s2-rev2 (15), door s1-rev1 (12, tie broken on single-judge max). Both judges agreed on the top pick for 4 of 8 items. Independent blind scoring of the 8 finals:

| Item | Cycle 16 final | Cycle 17 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 5 | s2-rev1 | 5 |
| ref-f2-weather-coat | 3 | s1-rev1 | 7 |
| ref-f1-word-poster | 7 | s1-rev2 | 6 |
| ref-f1-battery | 8 | s2-rev1 | 8 |
| ref-f6-harbour | 4 | s1-rev1 | 4 |
| ref-f6-garden | 5 | s1-rev1 | 3 |
| ref-f5-budget-pace | 7 | s2-rev2 | 6 |
| ref-f8-front-door | 8 | s1-rev1 | 7 |
| **Mean** | **5.88** | | **5.75** |

Independent means across full-pipeline batches: cycle 14: 6.00, cycle 15: 5.75, cycle 16: 5.88, cycle 17: 5.75. The architecture (generate, revise twice, judge-pick) is plateaued near 5.8; per-item wins keep rotating instead of accumulating, because fresh samples re-roll finish defects (pill size, cloned subjects, marker seating, annotation furniture) faster than teaching retires them. Cycle-specific findings:

- **Weather coherence fixed (3 → 7)**: the pick's sentence now agrees with the rendered clear/21° ("Mild and clear - no coat needed today"). Remaining gaps are finish: detached degree glyph, added BERGEN header row, heavy weights.
- **Judge alignment works where rubric can reach**: judges cited the new deductions verbatim and no longer pick contradiction-blind versions. Divergence persists on taste-level finish (garden pill dominance, tree pictograms) the rubric does not yet name.
- **Garden fell 5 → 3**: the ensemble pick (s1-rev1, both judges 15) uses three lollipop fruit trees and a dominant rust pill reading "Tomatoes ripening"; the independent reviewer reads cloned pictograms and an inverted pill borrow. Bushes were present in cycle 17 pools but judges preferred large fruiting trees. Two distinct defects: no clone penalty in the judge rubric, and bushes still read weaker than trees to judges at equal finish.
- **Harbour flat at 4 for the third cycle**: arc present, but the pick's headline is still static decorative text ("HARBOUR / Quiet sunset") with no countdown binding used, and the sun disc sits over the arc. The bound-headline teaching did not convert in the picked sample; separately, flat vector roots cannot reach the photo borrow's craft, and independent reviewers keep both halves of the dual borrow in force.
- **Sunset flat at 5**: the pendulum swung from thick dome (cycle 16) to hairline arc with the marker floating off the path (cycle 17). The construction needs both bounds stated together: stroke thick enough to read as a glowing band, marker centre on the curve.
- **Budget 6, door 7, poster 6**: chart form holds (solid vs dashed confirmed), but annotation furniture (legends, eyebrows, callouts explaining the diagram) and hero-framing inversions ("750 spent" over "2,350 left" demoted) are the new caps. Battery holds 8.

## Next cycle

Cycle 18 tests new routes rather than more teaching sentences:

1. **Third revision round (eval only)**: add rev3 delegates for all 16 chains; judge pools grow to 8 versions/item. Cycle 10 measured round 2 at +0.63 paired; round 3 is untested. Productionize only if finals move.
2. **Reflection rendering fix** (`lang/render.ts`): replace the sun-reflection trapezoid with short water glints; the stub has drawn a penalty in nearly every harbour/poster review. Swift mirror updated to match. Render test updated.
3. **Sunset two-sided arc bounds**: stroke at least about 4.5pt at small with the marker centre on the curve (seated, overlapping the line), replacing the thin-only guidance.
4. **Judge rubric additions**: explicit clone penalty (repeated identical subjects cost 2), annotation-furniture penalty (legends/callouts/eyebrow chrome the reference does not carry cost 1-2), and pill dominance (a status pill larger than the subject name inverts the borrow).
5. **Garden diorama construction teaching**: layered-shape alternative (moss slab, pond ellipse, rock ellipses, bushes on the slab) beside the scene-node recipe, since scene subjects alone have not produced the diorama read in five batches.

Success criterion: finals mean above 6.25 (outside the 5.75-6.00 plateau band) with harbour or garden finally moving off 4/3-5 oscillation. If rev3 and the renderer/rubric changes leave the mean inside the band again, the remaining routes are per-family layout templates and a renderer-level scene richness pass, in that order.

## Status

Parity cycle 17: finals 5.75/10 independent (floor 3), bar batch not met. Checker 46/48 valid (2 rev2 exclusions). Suite 321 green. Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity17s{1,2}-sheets/`, `out/parity17s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity17-raw/`; request dumps under `out/parity17-requests/`.
