# Cycle 84 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2b7f033 (cycle 83 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-84/prompts.json`, ten categories with two each. Probes: computed calendar reliability (burgundy, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (heating costs total 262), descender regressions after the cycle 73, 74, 78, and 83 rules at the new 2.0 frames (sweet potato soup Vegetable and ginger loops, onions watering lines), small recipe completeness (bagels), symbol motifs (leaf autumn-equinox pair on russet), done-state texts (currants, stretches), hero temperature (Kotka sleet), 32-row stepped ticks (onions), scene grammar v2 thirty-fifth full cycle (tidal causeway, measured vstack scene brief with every element inside the frame).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no repairs. Warnings on records: joinery `path-jagged` (a straight-segment decorative path in the header area), heating `contrast-low` times five (its amber accent measures 4.43:1, just under the 4.5 line; the renders show every line readable), and finish80 `text-overflow` estimate (the render shows both book rows whole). Creates with zero warnings on records: 17 of 20 (joinery, heating, and finish80 carry the warnings above). The calendar pair and the tidal scene earned zero warnings.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS as generated, zero claimed P0s. Held as generated: burgundy calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the burgundy today fill; heating costs total 262 intact in every size with "this month" in every size and no ellipsised header; sweet potato soup Vegetable and ginger loops complete at the cycle 83 taller frames with its footer inside; bagels name whole with servings; currants and stretches done states in words with counts; Kotka five-day rows with a true footer inside; onions 16 of 32 and 36 of 72 with stepped ticks and both names and counts in every size; autumn-equinox pair with a clean leaf motif and edit applied.

## Warning analysis

Scored-set warnings: joinery `path-jagged`, heating `contrast-low` times five (kept; readable on the renders but below the line), and finish80 `text-overflow` estimate (false positive on the render). All kept in the tally. Creates warnings-free in the scored set: 17 of 20. Not strict-clean (kept warnings), so the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 9, other-pale 8, warm-cream 5, dark 0. Warm-cream with rust: 5. Explicit burgundy and russet families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-fifth cycle: the tidal causeway scene passes blind with all text clear above a full-width panel anchored at the bottom padding (blue-rust gradient sky, sun disc seated on the far ridge with reflection dashes below, pale causeway path line running the panel width to the lighthouse glyph at the right power point, dark foreground slope at left); every element stays inside the panel. Residual flaws are the panel's hard side edges, the path line reading as a long scratch ending at the lighthouse base, and the reflection dashes reading as bare ticks. Other minor flaws, none P0: the joinery header path is the jagged sawtooth the checker flagged; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 84 is blind-clean (22/22 PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests. Cycle 85 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-84/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c84/` plus the January calendar renders under `out/c84-jan/` and `out/c84-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
