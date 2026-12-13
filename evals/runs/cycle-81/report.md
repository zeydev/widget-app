# Cycle 81 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 05feaf8 (cycle 80 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-81/prompts.json`, ten categories with two each. Probes: computed calendar reliability (deep plum, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (kitchen costs total 137), descender regressions after the cycle 73, 74, and 78 rules (tomato soup Vegetable loop, kale watering lines), small recipe completeness (muffins), symbol motifs (star meteor-watch pair on midnight blue), done-state texts (greengages, planks), hero temperature (Jyväskylä sleet), 30-row stepped ticks (kale), scene grammar v2 thirty-second full cycle (mountain lake, measured vstack scene brief with every element inside the frame).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no repairs. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the lake `scene-stripes` (five filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the lake scene carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS as generated, zero claimed P0s. Held as generated: deep plum calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the plum today fill; kitchen costs total 137 intact in every size with "this month" in every size and no ellipsised header; tomato soup Vegetable loop complete with its footer inside; muffins name whole with servings; greengages and planks done states in words with counts; Jyväskylä five-day rows with a true footer inside; kale 15 of 30 and 85 of 170 with stepped ticks and both names and counts in every size; meteor-watch pair with a clean star motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and lake `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (kept warnings), so the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 9, other-pale 7, warm-cream 4, dark 2 (the meteor-watch pair on midnight blue). Warm-cream with rust: 1. Explicit deep plum and midnight blue families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-second cycle: the mountain-lake scene passes blind with all text clear above a full-width panel anchored at the bottom padding (orange gradient sky, sun disc seated on the far ridge, tiny orange hut glyph at the right crest, reflection dashes on the flat water plane, pale shore-path line and dark occluder slopes); every element stays inside the panel. Residual flaws are the panel's hard side edges, the hut glyph reading as a small lantern icon rather than a summit hut, and the path line reading as a long scratch. Other minor flaws, none P0: the lagoon tile's gradient ground washes warm on one side; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 81 is blind-clean (22/22 PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests. Cycle 82 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-81/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c81/` plus the January calendar renders under `out/c81-jan/` and `out/c81-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
