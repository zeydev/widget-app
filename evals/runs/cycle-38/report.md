# Cycle 38 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 31bec8b (cycle 37 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-38/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (rust, explicitly specified in the prompt), split-column medium hero and header budgets (florist costs), footer full-height regression after the cycle 37 fix (dumplings), desert band smoothness (red rocks), book-symbol motif craft (bookbinding pair), 30-tick row (dolls), done-state texts (pears, balance board), hero temperature (Akureyri snow).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every record. Result: 22 of 22 final-valid (19 first try; calendar, florist costs, and judo at attempt two) in 532.1 seconds, with one generation warning (desert `path-jagged`). The rust calendar verifies at December and January with the computed rolling-grid structure.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0 defect owned by scorer B and confirmed by the coordinator on both medium renders. No rejected claims.

1. **c38-budget-all-florist2, medium (both modes):** the hero total renders truncated as \"7…\" with an ellipsis, and the tracked header \"FLORIST COSTS\" runs through the vertical divider, its final glyph sliced by the rule. Small and large passed as generated (total 755 intact, roses-majority claim true). Diagnosis: prompt layer, split-column subclass of the cycle 28/30/31 budget rules — the header was measured against the tile instead of the actual column frame beside the divider, and the hero numeral was sized against a nominal half-width column rather than its real frame, so it truncated instead of shrinking. Fix: the split-column header rule now requires the header to end at least 8 points before the divider measured against the actual frame, and the hero rule names ellipsis truncation as a failed render with the digit-width arithmetic (digits × size × 0.62 plus tracking inside the frame minus padding). Focused rerun `c38-budget-all-florist2-r1` (first try, 122 seconds) shows \"755\" intact and the header clear in every size, and blind-passed.

Everything else held as generated: rust calendar correct at both dates with its slate edit preserving the rust today marker, dumplings footer complete with glyph bottoms intact (cycle 37 fix held), dolls 15 of 30 ticks and 65 of 130 sewing minutes with both names in every size, Akureyri hero snow temperature and five sequential rows, bookbinding edit adding \"workshop day\" with the motif kept, pears and balance-board done-states in words.

## Warning analysis

One warning, kept in the tally: the desert scene's `path-jagged`. Unlike the cycle 35 ferry case, this warning has a visible counterpart — scorer C and the coordinator both read the red-rock mesas as crude straight-edged trapezoids with the oasis pool as a flat teal pill — scored a craft flaw, not a P0, because nothing is obscured. Creates with zero warnings: 19 of 20. The florist defect was checker-invisible: the estimates passed a hero whose real column frame was narrower than budgeted.

## Palette audit

22 scored cycle 38 designs: warm-cream 9, warm-cream with rust 7 (rust calendar pair under explicit specification, fermentation jobs, dumplings, spiced cider, desert travel, tapestry kit; all warm subjects), cool-pale 8, other-pale 3, pale-neutral 1, dark 1. Explicit rust calendar and binder's teal rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: rust calendar clean at both dates, dumplings footer now complete, dolls recomposed per size with ticks and ring, Akureyri rows aligned. Minor flaws, none P0: desert mesas as flat trapezoids over smooth bands (above); the book motif is a crude solid block over a line rather than a recognizable book symbol (scorer-noted on base and edit); the balance-board tile has a thin stretched pointed motif under its text (scorer-noted quality flaw); tapestry kit's left motif is abstract pill bars; generous whitespace below the calendar grid; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 38 as generated: 22 of 22 final-valid, one warning (19 of 20 creates warnings-free), 21 of 22 blind PASS with one verified P0 in the split-column class, fixed at the prompt layer and blind-passed on focused rerun. No clean streak extends. Cycle 39 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 38 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-38/prompts.json` and `rerun-prompts.json`, renders under `out/c38/` plus the January calendar render under `out/c38-jan/`. No parallel rendered review for this cycle was present at commit time.
