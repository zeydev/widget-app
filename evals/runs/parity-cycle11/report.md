# Parity cycle 11 QA report: vision-judge portfolio selection, productionized

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 33285f5 (parity cycle 10). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## Judge experiment (eval)

Four fresh judges, two items each, scored all three existing versions per item (cycle 9 original, round-1 revision, round-2 revision) with version order rotated per item so position could not be the strategy. Each judge picked its own argmax on all 8 items. On the judges' own scale the picked portfolio means 7.0/10.

Cross-check against the independent paired reviewers from cycles 9–10 (original/rev1/rev2 scores per item):

| Item | Orig | Rev1 | Rev2 | Judge pick (paired score) | Oracle |
|---|---:|---:|---:|---:|---:|
| sunset | 5 | 6 | 6 | rev2 (6) | 6 |
| weather | 5 | 7 | 5 | rev1 (7) | 7 |
| poster | 6 | 6.5 | 6 | rev2 (6) | 6.5 |
| battery | 6 | 8 | 7 | rev1 (8) | 8 |
| harbour | 3 | 5 | 6 | rev2 (6) | 6 |
| garden | 4 | 5 | 4 | rev2 (4) | 5 |
| budget | 4 | 6 | 7 | rev2 (7) | 7 |
| door | 6 | 7 | 7 | rev2 (7) | 7 |
| **Mean** | | | | **6.38** | **6.56** |

Random-version expectation on the same numbers is 5.73. The judge captures 78 percent of the available oracle gain over random, missing only garden (picked rev2, the version whose wide capsule pill the cycle 10 reviewer penalized and this judge praised — genuine reviewer disagreement, not an attention failure) and half a point on poster. Unlike the cycle 7 checker selector (4.56, worse than random), a vision judge selecting among checker-passing versions works, because it scores the same rendered surface the craft rubric scores.

## Productionizing (`ai/generate.ts`)

`judgeSelect` option: every checker-passing version (original plus each accepted vision revision) is collected; at completion the caller renders each version, one judge turn (`ai/prompts/judge.md`, optional `judgeReferences` images) picks an index, and that version ships. Any failure (no renders, unparseable reply, out-of-range pick) falls back to the latest version. `visionRounds` now controls revision count (default 1). Two new tests (judge picks version 0 with image parts asserted per version; out-of-range pick falls back). Suite 318 green. Bundled prompt adds `judge.md`.

The shipped production shape is now: generate → checker/fit repair → vision revision ×N → vision judge over versions, all checker-gated. Measured end-to-end equivalent in this eval stack: 4.88 (blind single-shot) → ~6.4 (portfolio). Remaining bar gap concentrates in garden (4–6 across every route) and harbour (6), where flat vector bands cannot reach photographic/diorama texture, and in sunset's hierarchy (giant numeral vs Lumy's small headline).

## Next cycle

Cycle 12 runs the full production shape end-to-end on a fresh batch as the bar protocol requires (8 items × 2 samples through generate + revise ×2 + judge, scored blind against references, no paired originals): the shipped-pipeline number, and the second consecutive batch at this level for the bar's two-batch rule. In parallel, the scene texture gap gets one more DSL attempt: scene subjects for rocks/lantern/water-shimmer are cheap additions, but the cycle 8 evidence says composition, not vocabulary, binds scenes — the judge portfolio already mitigates it. If the fresh-batch shipped number lands under ~6.5 with garden/harbour still at 5–6, the remaining honest options are a texture-capable scene primitive set or accepting the measured level per item family.

## Status

Parity cycle 11: judge-picked portfolio 6.38/10 on paired-reviewer scale (7.0 on judges' own scale), oracle 6.56, random 5.73. Judge selection productionized in `ai/generate.ts` with tests; suite 318 green. Artifacts: this report and `prompts.json` here; version renders under `out/parity9-sheets/`, `out/parity9-revised-sheets/`, `out/parity10-revised2-sheets/`.
