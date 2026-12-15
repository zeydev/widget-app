# Parity cycle 15 QA report: harbour dual signature, garden composition, judge ensemble

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: c0506b0 (parity cycle 14). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Harbour dual-signature teaching** (`ai/prompts/system.md`): a harbour at sunset carries the full-bleed scene and the sun-path arc across the sky together, gradient-stroked path with the sun marker seated on it, countdown headline small in the quiet sky band.
2. **Garden composition teaching**: mound beds across the lower scene, plants massed on them with every base in frame, one lantern at the bed corner as the single warm focal, subject name as a small eyebrow, status as one tiny corner pill inside the artwork.
3. **Judge ensemble productionized** (`ai/generate.ts`, `ai/prompts/judge.md`): the judge returns per-version scores; `judgeSelect` runs it `judgeRounds` times (default 1) and picks by summed scores, ties to the highest single round. One new test (ensemble sum + tie-break); suite 320 green.

## Batch and scoring

Fresh pipeline batch, same shape as cycles 13-14: 2 samples/item, gen + rev1 + rev2 (48 generations, checker 48/48 valid, no exclusions). Dual calibrated judges per item (16 judges, rotated labels, summed scores, ties to single-judge max, then Judge A priority): sunset s1-rev1 (16), weather s1-rev2 (16), poster s1-rev1 (15, dead tie with s2-rev2 broken to Judge A's pick), battery s2-rev2 (16, tie with s1-rev1 broken on single-judge max 9), harbour s1-rev1 (14, both judges agreed), garden s1-rev2 (15), budget s1-rev2 (16, both agreed), door s1-rev2 (15, dead tie with s2-rev1 broken to Judge A's pick). Both judges agreed on the top pick for 4 of 8 items (sunset, weather, harbour, budget). Independent blind scoring of the 8 finals:

| Item | Cycle 14 final | Cycle 15 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 6 | s1-rev1 | 6 |
| ref-f2-weather-coat | 7 | s1-rev2 | 7 |
| ref-f1-word-poster | 6 | s1-rev1 | 8 |
| ref-f1-battery | 7 | s2-rev2 | 6 |
| ref-f6-harbour | 3 | s1-rev1 | 4 |
| ref-f6-garden | 4 | s1-rev2 | 3 |
| ref-f5-budget-pace | 7 | s1-rev2 | 5 |
| ref-f8-front-door | 8 | s1-rev2 | 7 |
| **Mean** | **6.00** | | **5.75** |

Per-item movement is within fresh-reviewer variance except poster (+2, best poster final yet) and harbour (+1). Three honest findings:

- **Judge picks and independent scores diverge on finish.** Judges scored the s1-rev2 budget bar+tick 8/8 twice; the independent reviewer capped it at 5 because the Copilot borrow is a cumulative line against a dashed projection, not a bar. The generator prompt itself teaches both (signature constructions say "plan tick on the bar"; pictorial encoding says actual line against pace line), so samples split by which sentence they follow. Judges reward signature presence; independent reviewers also punish wrong chart form.
- **Harbour arc landed, headline did not.** Both judges picked s1-rev1 as the only version combining the full-bleed scene with the arc reaching its sun marker, and the independent score rose 3 → 4. The remaining caps: the arc is a thick solid line, not blue-to-orange gradient; the overlay is static poster type ("HARBOUR / Quiet sunset") instead of the Lumy countdown headline; the water reflection trapezoid still reads as an orphan shape; two text overlays where the photo borrow allows one.
- **Garden regressed under independent review (4 → 3)** despite a 15-point judge ensemble win. The pill exists but carries headline text ("Tomatoes ripening") instead of a tiny variant word, and the plant pictograms still read as identical stakes with detached fruit dots. Prompt teaching reached composition; it cannot fix the repeated pictogram render.

## Next cycle

Cycle 16:

1. **Bush scene subject** (DSL): a leafy canopy cluster with fruit seated on the canopy and a short trunk, across types/schema/checker/render/Swift/docs/tests. Garden teaching switches tomato/berry gardens to massed bushes on mound beds with one tree anchor and the lantern focal; the corner pill carries only a tiny variant word.
2. **Budget line alignment**: signature-constructions text rewritten so pace is the line pair (solid actual against dashed even-pace projection to a hollow ring endpoint, pill under the endpoint), never a bar with a tick; the bar rules stay for fill-style progress items only.
3. **Harbour one-overlay rule**: exactly one overlay, the two-line countdown headline in the quiet sky, over a gradient-stroked arc with the marker on it; water reflection off (the trapezoid stub). Sunset headline sharpened to exactly two lines (event, countdown), no duplicated time phrase.

Success criterion: finals mean back above 6.0 with the floor at least 4, and harbour/garden moving on the specific caps above, not just on reviewer variance.

## Status

Parity cycle 15: finals 5.75/10 independent (floor 3), bar batch not met. Checker 48/48 valid across stages. Suite 320 green. Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity15s{1,2}-sheets/`, `out/parity15s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity15-raw/`; request dumps under `out/parity15-requests/`.
