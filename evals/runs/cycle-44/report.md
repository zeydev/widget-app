# Cycle 44 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 4f96f33 (cycle 43 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-44/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (plum), chart label placement after the cycle 39 height rule (pottery studio), footer full-height regression (tomato soup), leaf-line and wreath motifs (orchid countdown), done-state texts (seed packets, step-ups), hero temperature (Uppsala frost), 18-tick row (scarf rows).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 22 of 22 final-valid (19 first try; calendar, oboe fund, and slate edit at attempt two) in 489.3 seconds, zero warnings on every record. No rerun was needed for generation validity.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. One verified P0, in scorer B's subset:

- `c44-budget-all-potterystudio` large, both modes: chart labels clustered under the first bars ("190 Clay", "120 Glaze", "260 Firing", "95 Pac..."), "Packing" truncated with an ellipsis, amounts under the wrong bars, and the rightmost bar unlabeled. Coordinator-verified on the large light and dark renders.

Fix: the prompt's bars audit line (system.md line 63) now requires each bar with its amount and name inside one fixed-width column, labels centered under their own bars at the bar pitch, and a counted cell width (inner width divided by item count) that holds the longest name whole at characters × size × 0.6 plus tracking, with 8 points to spare; shrink the label size or narrow bars and gaps instead of truncating. Prompts rebuilt; suite green at 284.

Focused rerun `c44-budget-all-potterystudio-r1` (attempt one, 84 seconds, zero warnings) fixed the large chart: every label sits whole under its own bar in both modes. Its blind rerun scorer then claimed the small "Firing" descender sliced flat, and the coordinator crop agreed: in that render "Packing" kept its full loop while "Firing" ended in a blunt stem, unlike the cycle 20 open-tail case where the same complete glyph appeared throughout. The label rule gained a frame-height sentence (every label frame at least font size × 1.3 tall so descenders render complete). Second rerun `c44-budget-all-potterystudio-r2` (attempt one, 95 seconds, zero warnings) is the scored design. Its blind scorer claimed the large chart-label "g" descenders slice flat while footer "g" forms stay complete. That claim is rejected with enlarged-crop evidence: the chart-label descenders curve left into the same open-tail terminal as the footer glyphs in the same render, with no straight slice edge, and both words read whole. Scored design stands.

Held as generated: plum calendar correct at December and January (computed grid verified in structure) with its slate edit preserving the plum today marker; Uppsala hero frost temperature with five rows and the footer frost-count claim true of the rows; tomato soup footer complete; scarves 9 of 18 rows and 40 of 80 blocking minutes with both names in every size; Raven and Dracula rows complete; orchid leaf-line motif clean and clear of text in base and edit; seed packets and step-ups done-states in words.

## Warning analysis

Zero warnings on all 22 batch records and both reruns. Creates warnings-free: 20 of 20. The one verified defect (pottery studio large chart labels) was checker-invisible; the checker sweep and blind reads are what carry this class.

## Palette audit

22 scored cycle 44 designs: warm-cream 6, other-pale 9, cool-pale 6, pale-neutral 1. Warm-cream with rust: 5 (pottery studio, oboe fund, scarves, hazelnuts, campfire kit; warm subjects). Explicit plum calendar and orchid mauve rendered as specified. The level-crossing date carries a rust-toned accent on a cool-pale ground, not a warm-cream pair.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: plum calendar clean at both dates, pottery studio r2 chart labels aligned under their bars, Uppsala hero and footer arithmetic, orchid leaf sprig minimal and clean. Minor flaws, none P0: pine forest tree caps are chevron tips cut by the front hill with a plain pond pill overlapping a tree base, and the campfire flame has a detached triangular tip over a floating bar (scorer-noted, obscures nothing); generous whitespace below the calendar grids; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 44 generation was the cleanest yet on records (22 of 22 valid, zero warnings), but one verified design P0 (pottery studio large chart labels) breaks strict-clean status; it was fixed by prompt and rerun-passed, with one later descender claim rejected on crop evidence. The strict-clean streak stays at one (cycle 40). Cycle 45 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 44 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-44/prompts.json`, `rerun-prompts.json`, and `rerun2-prompts.json`, renders under `out/c44/` plus the January calendar render under `out/c44-jan/`. No parallel rendered review for this cycle was present at commit time.
