# Parity cycle 18 QA report: rev3 test, glint reflection, dispatch protocol, plateau holds

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: efa163a (parity cycle 17). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Sun reflection glints** (`lang/render.ts`, Swift mirror): the water reflection trapezoid, penalized in nearly every harbour/poster review, is replaced by three short rounded glint dashes under the sun.
2. **Sunset two-sided arc bounds**: readable band (about 4.5pt at small) with the marker centre on the curve; hairline and floating-marker guidance from cycle 17 replaced.
3. **Garden shape diorama** construction taught beside the scene-node recipe (stretched-circle slab/pond/rocks, bushes, lantern).
4. **Judge rubric**: cloned-subject, annotation-furniture, and dominant-pill penalties added.
5. **Third revision round (eval only)**: rev3 delegates for all 16 chains; judge pools grew to 8 versions/item. Production `visionRounds` unchanged pending measurement.
6. **Delegate dispatch protocol** (`docs/parity-dispatch.md`): no verification shells by delegates (the known stall trigger), waves of 8, early disk checks with immediate relaunch of missing files only, per-item pipelining of judges.

Suite 321 green.

## Batch and scoring

Fresh pipeline batch: 2 samples/item × (gen + rev1 + rev2 + rev3) = 64 generations. Checker-valid: originals 16/16, rev1 16/16 (one delegate wrote trailing bytes after the JSON; deterministic truncate repair, disclosed here), rev2 14/16 (both garden rev2s excluded: subject-count and palette limits), rev3 16/16. The generation batch initially failed wholesale on a provider rate-limit cooldown and was relaunched in waves; one rev3 delegate stalled without writing and was relaunched. Dual judges per item (16 judges, pools of 8, garden 6 after exclusions, rotated labels, summed scores, ties to single-judge max then Judge A): sunset s2-rev2 (13, tie), weather s2-rev2 (16), poster s1-rev2 (16), battery s2-rev2 (17), harbour s1-rev3 (15, tie), garden s1-rev3 (14), budget s2-rev3 (15, tie), door s1-rev3 (15). All 16 judge verdicts landed first-try under the new dispatch briefs. Independent blind scoring of the 8 finals:

| Item | Cycle 17 final | Cycle 18 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 5 | s2-rev2 | 5 |
| ref-f2-weather-coat | 7 | s2-rev2 | 6 |
| ref-f1-word-poster | 6 | s1-rev2 | 8 |
| ref-f1-battery | 8 | s2-rev2 | 7 |
| ref-f6-harbour | 4 | s1-rev3 | 5 |
| ref-f6-garden | 3 | s1-rev3 | 3 |
| ref-f5-budget-pace | 6 | s2-rev3 | 6 |
| ref-f8-front-door | 7 | s1-rev3 | 7 |
| **Mean** | **5.75** | | **5.88** |

Five-batch independent means: 6.00, 5.75, 5.88, 5.75, 5.88. Findings:

- **Rev3 does not break the plateau.** Rev3 versions won 4 of 8 ensemble picks (harbour, garden, budget, door), yet their finals are harbour 5 (best in four cycles, +1), garden 3, budget 6, door 7 — the same band. Rev3 also produced regressions judges had to cap (both weather rev3s truncated headers). Verdict: keep production at two revision rounds; the third round costs 33% more revision calls for no measured mean gain.
- **Glints retire the trapezoid penalty.** No final review this cycle names the orphan trapezoid; two judges called glints "stray dashes" on non-picked versions, which is the lesser defect and partly a teaching matter (water dashes need a sun above them to read as reflection).
- **Harbour +1 to 5, its best since cycle 12**, on a clean one-overlay full-bleed tile. Remaining caps are structural: the headline is still static poetic text with no countdown content bound, the sun disc is oversized over the arc, and flat vector craft cannot reach the photo borrow. The bound-headline teaching has not converted in any picked sample across three cycles; cycle 19 first establishes whether the countdown binding is even offered in the harbour request fixture.
- **Garden stays the widest judge/independent divergence**: ensemble pick s1-rev3 (14) reads to the independent reviewer as cloned canopy trees, a banner pill naming the crop, and tomatoes botanically wrong (cap). Every garden pick across five batches has used trees or plant stakes despite bush/diorama teaching; judges consistently prefer large fruiting trees, independent reviewers consistently cap them.
- **Sunset flat at 5 a third cycle**: marker floats off the path again despite two-sided bounds; the arc/band/marker assembly is placed by the generator as separate nodes with estimated offsets, and seating precision is the recurring failure. This points at a renderer-level primitive rather than more prose.
- **Dispatch protocol worked**: 16/16 judge verdicts first-try under no-verification briefs; the one stalled rev3 delegate's file was confirmed on disk immediately and needed no second relaunch. The cycle's only wholesale failure was the pre-protocol 16-wide generation launch hitting the rate limit.

## Next cycle

Cycle 19:

1. **Harbour binding investigation**: inspect the harbour request fixture's offered bindings and the picked designs' data. If the countdown binding is not offered, teach declaring/binding it explicitly in the design (the language already supports design-declared bindings); if offered and ignored, teach the exact bound headline pattern.
2. **Arc primitive (DSL)**: a dedicated arc node — gradient stroke with optional taper, sun marker seated at a fraction along the curve by construction — across TS/Swift/checker/docs/teaching, replacing hand-placed path-plus-symbol assemblies for sunset and harbour. Marker seating by construction removes the recurring float/clip defect class instead of policing it in prose.
3. **Garden subject restriction**: teach explicitly that garden tiles use bushes/vines on beds and at most one background tree; tree rows are the known cap. If no version in the pool escapes trees, consider a checker warning for 3+ tree subjects in one scene.

Success criterion: finals mean above 6.25 with sunset or harbour moving; if the arc primitive lands and the mean still sits in band, the next route is per-family layout templates (cycle 17 report fallback).

## Status

Parity cycle 18: finals 5.88/10 independent (floor 3), bar batch not met. Checker 62/64 valid (2 garden rev2 exclusions). Suite 321 green. Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2,rev3}-check.md`, `prompts.json` here; renders under `out/parity18s{1,2}-sheets/`, `out/parity18s{1,2}rev{1,2,3}-sheets/`; raw designs local and gitignored under `evals/runs/parity18-raw/`; request dumps under `out/parity18-requests/`.
