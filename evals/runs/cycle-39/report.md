# Cycle 39 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 060ce09 (cycle 38 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-39/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (copper), large chart height budget under a hero total (glazier), footer full-height regression (ratatouille), symbol-first motif craft with the expanded glyph list (sailboat.fill sailing pair, scissors sewing kit), decoration overlap (station weekday, orienteering footer), done-state texts (apples, lunges), hero temperature (Gothenburg hail), 28-tick row (rug rows).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 21 of 22 final-valid (20 first try; copper calendar at attempt three after 502 seconds) with one generation warning (calendar `contrast-low`, the established ground-vs-fill false positive, verified on December and January renders). The slate edit failed at attempt zero because its calendar base had not run yet under concurrency; it recovered on focused rerun at attempt two from the finished base. Batch generation 564.5 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS on scored designs as generated, with one verified P0 defect owned by scorer B and confirmed by the coordinator on both large renders. No rejected claims.

1. **c39-budget-all-glazier, large (both modes):** under the hero total, the bar chart's per-item labels stack vertically under the first bar instead of sitting under their own bars; the stack runs off the bottom edge (\"175\" sliced at the edge, Frames and Delivery labels and the 90 amount off-tile). Small and medium passed as generated with the total 550 intact. Diagnosis: prompt layer, height-budget subclass — existing large rules counted list rows and footers but never a hero-plus-chart stack, and nothing required labels to sit under their own bars. Fix: the large height rule now requires chart labels under their own bars in one two-line row, counted with the tallest bar and hero block against 382 before writing. Focused rerun `c39-budget-all-glazier-r1` (first try, 117 seconds) shows every label under its bar with the largest-item claim true, and blind-passed in all sizes.

Everything else held as generated: copper calendar correct at December and January (computed grid verified in structure) with its slate rerun preserving the copper today marker; ratatouille footer complete (cycle 37 fix held); rugs 14 of 28 ticks and 80 of 160 loom minutes with both names in every size; Gothenburg hero hail temperature and five rows with a non-contradictory footer; dunes both days named over smooth bands with clean figure and house glyphs; sailing pair with a clean line sailboat symbol — the symbol-first replacement for the stacked-triangle sail flagged in cycle 32; sewing-kit scissors as a clean open-blades symbol; Anna Karenina and War and Peace rows complete; apples and lunges done-states in words.

## Warning analysis

One warning, kept in the tally: the calendar `contrast-low` false positive. Creates with zero fit warnings: 19 of 20. The glazier overflow passed the checker with zero warnings, so the height-budget mitigation remains prompt-side; a checker lint summing framed chart heights against canvas height remains open alongside Swift parity.

## Palette audit

22 scored cycle 39 designs: warm-cream 8, warm-cream with rust 7 (copper calendar pair under explicit specification, brewery jobs, rug progress, dunes reading line, mulled cider, dunes travel; all warm subjects), cool-pale 9, other-pale 4, pale-neutral 1, dark 0. Explicit copper and harbour teal rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: dunes editorial composition with smooth bands and real glyphs, sailboat symbol cleanly formed in place of cycle 32's triangle sail, glazier rerun chart aligned per bar, copper calendar clean at both dates. Minor flaws, none P0: the Gothenburg hail cue uses diagonal streaks rather than dotted hail marks (scorer-noted, no wrong condition word shown); a thin decorative wave sliver clips at the weather tile's bottom edge obscuring nothing; the ratatouille fork-and-knife motif is somewhat ambiguous in form; generous whitespace below the calendar grid; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 39 as generated: 21 of 22 batch-final-valid (slate recovered on rerun), one warning (19 of 20 creates warnings-free), 21 of 22 blind PASS with one verified P0 in the large height-budget class, fixed at the prompt layer and blind-passed on focused rerun. No clean streak extends. Cycle 40 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 39 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-39/prompts.json`, `rerun-prompts.json` (slate recovery), and `rerun2-prompts.json` (glazier fix), renders under `out/c39/` plus the January calendar render under `out/c39-jan/`. No parallel rendered review for this cycle was present at commit time.
