# Parity cycle 3 QA report: example teaching vs references

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 5c3fa99 (parity cycle 2). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Measurements so far on the same 8 items: baseline (cycle 5 prompt) 5.3/10, parity cycle 1 4.7/10, parity cycle 2 4.6/10.

## The one improvement

Teach by example instead of prose: add two hand-built, checker-clean few-shot examples demonstrating the encodings directly, and generate two samples per item to cut generation variance.

1. "sunset countdown, just the arc" (small): gradient-dark ground, caps label, light-weight duration hero, a stroked arc path with a rayed sun symbol riding it, sample footer. Render-verified.
2. "phone battery level" (small): ring whose progress binds to the level value with the numeral as ring overlay, charging state word below. Render-verified, accent darkened until contrast-clean.

Examples 12→14 (count assertion in `ai/prompts.test.ts` updated), bundle rebuilt, suite green at 292 tests. The cycle 1-2 prose rules stay in place; this cycle changes only the teaching lever and the sample count.

## Batch and scoring

16 generations (8 items × 2 fresh subagents on `ember-go/muse-ember-1.1-free#max`, designs as generated, no repairs). Checker: sample set A 8/8 valid with 0 warnings, set B 8/8 valid with 1 fit warning (subset artifacts for the other 16 prompts aside). Two fresh comparison reviewers scored every sample against the reference screenshots, blind to prior scores. Disclosure: both reviewers inverted the brief's gap scale and scored distance-from-reference (0 = parity) instead of craft (10 = parity); their verdict words ("Close", scores 3.0-4.5) match the distance reading, so scores below are converted as craft = 10 − gap before averaging. Item score = mean of its two samples.

Score: mean 5.44/10 (subset A craft 6.25, subset B craft 4.63), against baseline 5.3, cycle 1 4.7, cycle 2 4.6 — flat within reviewer noise after three different levers. Per item (craft, mean of 2 samples): sunset 5.5 (sample A copies the taught arc almost exactly; sample B adds a redundant line and ships a dark ground in light mode indistinguishable from its dark sheet), weather-coat 6.5 (borrow formula nailed in both samples; still no condition pictogram, dead lower tile), word-poster 6.0 (serif word fills width in A; B ships black in light mode and drifts dictionary-card; no illustrating image possible in DSL), battery 7.0 (both samples clean type-only numerals, no ring despite the ring example; best battery score of the loop so far on typography alone), harbour 3.75 (letterbox strip in both samples, no countdown or arc data, sailboat glyph near-invisible in A), garden 2.25 (worst measurement of the loop: tomato dots plus detached leaf or bare dots on the horizon in both samples, letterbox strip over empty ground, dark-mode contrast failures), budget-pace 5.75 (honest bar-plus-tick, labels anchored in B, but no currency, no pace trajectory or pill, "Sample" shipped in B's corner), front-door 6.75 (hierarchy exact in both; A has no icon, B adds a wrong key glyph, state word still uncoloured, dead bottom half).

## Reading of the result

Example teaching transferred where the encoding is a single DSL shape (sunset sample A reproduces the taught arc with rayed sun; battery stabilised at a clean numeral even without copying the ring) and did not transfer where the reference is a picture the DSL cannot hold (garden diorama, harbour photo, poster illustration: all samples still letterbox strips with dots and discs, unchanged across four measurements). The two prose cycles and the example cycle together show the same plateau: type-led families sit at 5.5-7 craft, picture-led families at 2.25-3.75, and no prompt lever tried moves the picture-led group. Remaining hard defects are generation-variance classes (dark ground shipped in light mode twice in set B, wrong-object glyph, Sample leaks), which are exactly the defects a stronger model or a checker extension would have to carry.

## Next step needs an owner decision

Parity at 8.5/10 mean with nothing below 7 is not reachable by prompt edits alone on current evidence. The remaining levers sit outside the current mandate: a stronger generation model (bake-off was parked as research-only), a DSL extension (richer symbol set such as bolt/lock/cloud-sun, gradient strokes, edge-to-edge scene bleed; Packages/CONTRACT scope), or rescoping parity for photo/diorama families to the catalog's tinted-field translation as accepted house style. Decision requested before cycle 4; the loop does not lower its bar on its own. (Decision recorded in the parity-cycle3 commit that follows the owner's answer, or in a closing report if the answer is to stop.)

## Status

Parity cycle 3: 5.44/10 mean craft (baseline 5.3, cycle 1 4.7, cycle 2 4.6), 16/16 checker-valid across both sample sets (1 fit warning total), suite green at 292 tests. Flat for a third consecutive parity cycle on prompt levers. Artifacts: prompts at `evals/runs/parity-cycle3/prompts.json`, this report; renders under `out/parity3a-sheets/` and `out/parity3b-sheets/`; raw designs local and gitignored under `evals/runs/parity3-raw/`; request dumps under `out/parity3-requests/`.
