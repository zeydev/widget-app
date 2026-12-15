# Parity cycle 16 QA report: bush subject, budget line alignment, selector divergence

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 1ed6a3f (parity cycle 15). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **`bush` scene subject** (`lang/types.ts`, `lang/schema.json`, `lang/checker.ts`, `lang/render.ts`, Swift `WidgetView.swift`, `docs/widget-language.md`, `ai/prompts/language.md`): a leafy canopy cluster on a short trunk, golden-angle lobes rotated by an x seed so bushes vary, fruit seated on the canopy. One checker test + render assertions; suite 321 green. Garden few-shot example rebuilt on bushes/mound/tree/lantern.
2. **Budget line alignment** (`ai/prompts/system.md`): the signature-constructions rule now teaches pace as the solid actual line against the dashed even-pace projection ending in a hollow ring (the earlier bar-plus-tick wording contradicted the pictorial-encoding rule and split samples).
3. **Harbour one-overlay rule**: exactly one overlay (the two-line countdown headline), gradient arc, water reflection off; the harbour example gained the gradient arc path and `reflectSun: false`.
4. **Sunset two-line headline** sharpened in the countdown pattern rule.

## Batch and scoring

Fresh pipeline batch, same shape as cycles 13-15: 2 samples/item, gen + rev1 + rev2 (48 generations, checker 48/48 valid, no exclusions). Dual calibrated judges per item (16 judges, rotated labels, summed scores, ties to single-judge max, then Judge A priority): sunset s1-rev1 (15, dead tie with s2-rev1 broken to Judge A), weather s2-rev2 (16), poster s2-rev1 (15), battery s2-rev2 (18), harbour s1-rev1 (16), garden s2-rev2 (14, tie with s2-rev1 broken on single-judge max 9), budget s2-rev2 (16), door s1-rev2 (18). Both judges agreed on the top pick for 5 of 8 items. Independent blind scoring of the 8 finals:

| Item | Cycle 15 final | Cycle 16 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 6 | s1-rev1 | 5 |
| ref-f2-weather-coat | 7 | s2-rev2 | 3 |
| ref-f1-word-poster | 8 | s2-rev1 | 7 |
| ref-f1-battery | 6 | s2-rev2 | 8 |
| ref-f6-harbour | 4 | s1-rev1 | 4 |
| ref-f6-garden | 3 | s2-rev2 | 5 |
| ref-f5-budget-pace | 5 | s2-rev2 | 7 |
| ref-f8-front-door | 7 | s1-rev2 | 8 |
| **Mean** | **5.75** | | **5.88** |

Mean roughly flat (5.75 → 5.88) with large per-item swings. What actually moved:

- **Budget +2 (5 → 7)**: the realigned teaching landed. Both judges' top pick is now a true solid-vs-dashed pace chart with the pill under the endpoint; the independent reviewer confirms the chart form and scores 7 (remaining gaps: hero reads "360 spent" instead of "$578 left", oversized/detached pill, legend furniture Copilot omits).
- **Garden +2 (3 → 5)**, best garden final yet under independent review, though the picked s2-rev2 chain used plant stakes (its revision reverted the bushes both originals had; the bush-keeping s1 chain scored lower with judges). Bush adoption at generation is now 2/2; revision preservation is the open defect.
- **Battery +2 (6 → 8)**, door +1 (7 → 8), poster −1 (8 → 7): type-led items hold 7-8.
- **Weather collapsed 7 → 3 (capped)**: the pick hardcodes the verdict "You need a coat." beside bound `weather.condition`/`weather.temp` values that render as clear/21°, contradicting the advice. Both judges scored it 8/8 on structure and missed the contradiction. Content coherence against bound data is the defect class; judges do not currently cap for it.
- **Harbour flat at 4**: arc and one overlay present, but the overlay is static poetic text ("HARBOUR / Quiet sunset / Calm water at dusk", no data or bindings in the design) instead of a bound countdown headline, and the sun disc is oversized over the arc. The flat-render ceiling against the photo borrow is also in evidence across five batches (5, 3, 3, 4, 4).
- **Sunset −1 (6 → 5)**: thick dome arc, invented horizon bands under it, and an oversized countdown compressing the arc, despite the two-line/small-headline teaching. Judges rewarded the large legible countdown the independent reviewer penalizes.

The dominant remaining error term is selector divergence: judges optimize signature presence and structure; independent reviewers also cap content contradiction, hero-size misses, and invented decoration. Cycle 17 aligns the judge rubric with those caps and fixes the three content defects directly.

## Next cycle

Cycle 17:

1. **Judge rubric alignment** (`ai/prompts/judge.md`): cap at 4 when rendered advice/content contradicts the bound values shown beside it; penalize hero type far larger than the reference's where the reference type is small; penalize invented landscape/decoration the reference does not carry.
2. **Weather coherence teaching**: the verdict sentence is derived from the same bound condition and temperature values it sits beside; never hardcode advice text next to bound condition/temp.
3. **Harbour bound headline**: the two-line headline takes its countdown from the sunset binding (bound values, not static poetic lines), thin arc stroke, small sun marker seated on the arc.
4. **Sunset discipline**: countdown headline capped in points (small type over the arc, not a hero numeral); plain ground under the arc, no invented horizon bands for countdown widgets.
5. **Revision preserves mechanisms** (`ai/prompts/revise.md`): keep the original's scene-subject constructions when they match the reference mechanism; do not revert bushes to repeated stakes.

Success criterion: finals mean above 6.0 with no cap-driven item below 5, and judge picks agreeing with independent caps on weather-type defects.

## Status

Parity cycle 16: finals 5.88/10 independent (floor 3, weather cap), bar batch not met. Checker 48/48 valid across stages. Suite 321 green. Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity16s{1,2}-sheets/`, `out/parity16s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity16-raw/`; request dumps under `out/parity16-requests/`.
