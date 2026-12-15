# Parity cycle 9 QA report: vision revision productionized, scene fixes, stacked eval

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 59c02c5 (parity cycle 8). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Vision revision in the generation core** (`ai/generate.ts`): new `visionRevise` option plus a caller-supplied `renderForReview(design, sizes)` returning PNG renders per size/appearance. After the checker passes (and after the existing fit repair), one revision turn sends the design JSON plus image parts to the model under a new `ai/prompts/revise.md` prompt; the revision is re-checked and accepted only if it passes, otherwise the pre-revision design ships unchanged. `Message` content is now `string | ContentPart[]` (text/image parts); the OpenAI-compatible CLI provider flattens image parts to an explicit text-only omission note. Three new tests (happy path with image parts asserted, checker-failure fallback, off-by-default). The iOS app supplies renders via SwiftUI snapshot in the app target; that wiring is outside this repo slice.
2. **Scene node fixes**: removed the sun halo disc (bisected by horizon ridges in every cycle 8 scene sample; TS render and Swift mirror), and taught a numeric frame floor in family 6: place-subject scenes are full-canvas or at least 80 percent of canvas height; strip-height frames only for the scene-at-edge pattern. Suite 316 green.

## Stacked eval

Fresh single samples for all 8 items under the cycle 9 prompt (checker 8/8 valid, 4 fit warnings; garden adopted the full-bleed scene frame immediately, harbour still chose a strip). Each was then vision-revised by a delegate viewing its renders plus the reference (the same revision the production loop now performs), checker 8/8 valid on revisions (3 fit warnings). Paired blind scoring, same reviewer per item for both versions:

| Item | Original | Revised | Delta |
|---|---:|---:|---:|
| ref-f1-sunset-countdown | 5 | 6 | +1 |
| ref-f2-weather-coat | 5 | 7 | +2 |
| ref-f1-word-poster | 6 | 6.5 | +0.5 |
| ref-f1-battery | 6 | 8 | +2 |
| ref-f6-harbour | 3 | 5 | +2 |
| ref-f6-garden | 4 | 5 | +1 |
| ref-f5-budget-pace | 4 | 6 | +2 |
| ref-f8-front-door | 6 | 7 | +1 |
| **Mean** | **4.88** | **6.31** | **+1.44** |

Second consecutive batch where vision revision improves every item (cycle 8: +2.19 on worse starting picks; cycle 9: +1.44 on fresh samples). One revision round lands at 6.3–6.4 mean regardless of starting point. Notable firsts: the budget revision built Copilot's actual signature encoding (diagonal pace line, ringed endpoint at plan proportion, pill anchored under the endpoint) from paths, and the battery revision added a proportional battery bar. Harbour revised to full-bleed but keeps a detached trapezoid reflection under the sun and a dark dusk light ground; garden revised to grounded vines but remains flat token bands. Scene items sit at 5, their ceiling band across all routes so far.

## Next cycle

Cycle 10 tests a second revision round on the cycle 9 revised designs (paired scoring vs round 1), to measure diminishing returns before deciding whether production should spend two vision turns. If round 2 adds under ~0.5 mean, one round is the production default and remaining effort goes to the scene family's flat-band craft (texture/depth primitives) or to accepting ~6.3 as the shipped level for scene items while type-led items sit at 6.5–8.

## Status

Parity cycle 9: originals 4.88 → vision-revised 6.31/10 (paired, every item positive). 8/8 originals and 8/8 revisions checker-valid. Suite 316 green. Artifacts: this report, `summary-originals.md`, `summary-revised.md`, `prompts.json` here; renders under `out/parity9-sheets/` and `out/parity9-revised-sheets/`; raw designs local and gitignored under `evals/runs/parity9-raw/`; request dumps under `out/parity9-requests/`.
