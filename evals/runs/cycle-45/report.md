# Cycle 45 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 40e0d88 (cycle 44 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-45/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (indigo), chart-cell regression after the cycle 44 rule (nursery total 410), small recipe completeness (porridge servings), footer full-height regression (chicken curry), moon-line motif (orchard lantern walk), done-state texts (chutney, squats), hero temperature (Turku showers), 26-tick row (stone steps).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 21 of 22 final-valid (18 first try; calendar at attempt four, beekeeping kit and stone steps at attempt two) in 509.8 seconds, with one generation warning (calendar `contrast-low`, the established ground-vs-fill false positive, verified on December and January renders). The slate calendar edit failed incomplete JSON at attempt four in the batch, on a provider `server_error` on rerun one, and incomplete JSON again on rerun two; it recovered at attempt four on rerun three, inheriting the base calendar's warning. All 22 scored designs exist after that recovery.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0:

- `c45-recipe-small-porridge`, both modes: visible text was only "Porridge" and "12 minutes"; the required "serves one" line was absent, and the bowl shape ran cut off at the bottom edge. Coordinator-verified on both renders.

Fix: the prompt's full-text rule (system.md line 49) now states that a small recipe card keeps both meta lines (time and servings) in text, and a motif that pushes the servings line off the tile is a failed render: shrink the motif or drop it before dropping required text. Prompts rebuilt; suite green at 284. Focused rerun `c45-recipe-small-porridge-r1` (attempt one, 32 seconds, zero warnings) restored "Serves one" in both modes inside the tile and blind-passed. Scored design stands.

Held as generated: indigo calendar correct at December and January (computed grid verified in structure) with its slate edit (r3) preserving the indigo today marker; nursery total 410 intact in every size with whole labels and clean rows (cycle 44 chart rule held); stone steps 13 of 26 ticks and 85 of 170 polishing minutes with both names in every size; Turku hero shower temperature with five rows and no contradictory footer; moor both days named over smooth bands with the hut silhouette clear of text; Remains of the Day and Never Let Me Go rows complete; chutney and squat done-states in words; lantern-walk crescent-and-line motif clean in base and edit.

## Warning analysis

One warning on scored designs, kept in the tally: the calendar `contrast-low` false positive, inherited by the slate edit. Creates with zero fit warnings: 19 of 20. The porridge defect was checker-invisible; no other checker-invisible design defects were found.

## Palette audit

22 scored cycle 45 designs: warm-cream 10, cool-pale 9, pale-neutral 2, other-pale 1. Warm-cream with rust: 7 designs (orchard lantern walk countdown and its edit, chestnuts progress, chicken curry, porridge, moor travel, beekeeping kit; all warm subjects, the porridge rerun sharing the original ground). Explicit indigo calendar and ember orange rendered as specified. Rust-toned accents on cool grounds (clarinet fund gold, dockyard) are not warm-cream pairs.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: indigo calendar clean at both dates, nursery lists whole in every size, moor serif day rows over smooth bands, crescent-line motif aligned. Minor flaws, none P0: the moor hut silhouette is a simple dark house shape and two offset bars on the dark band look slightly hand-stacked (scorer-noted, obscures nothing); the porridge bowl in the scored rerun is an abstract pill; generous whitespace below the calendar grids; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 45 by blind tally is clean on scored designs (22 of 22 PASS after the porridge rerun, zero verified P0 defects remaining) with generation caveats kept in the tally: 21 of 22 batch-final-valid before the slate recovery, one false-positive warning leaving 19 of 20 creates warnings-free, and one verified P0 fixed by prompt and rerun-passed. By the strict convention it is not strict-clean, so the strict-clean streak stays at one (cycle 40). Cycle 46 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 45 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-45/prompts.json` and `rerun-prompts.json` through `rerun4-prompts.json`, renders under `out/c45/` plus the January calendar render under `out/c45-jan/`. No parallel rendered review for this cycle was present at commit time.
