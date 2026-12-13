# Cycle 82 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: c8162a6 (cycle 81 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-82/prompts.json`, ten categories with two each. Probes: computed calendar reliability (burnt orange, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (pantry costs total 81), descender regressions after the cycle 73, 74, and 78 rules (parsnip soup Vegetable loop, carrots watering lines), small recipe completeness (pancakes), symbol motifs (snowflake frost-fair pair on icy blue), done-state texts (blackberries, lunges), hero temperature (Rovaniemi frost), 40-row ticks at the 20-item stepped limit (carrots), scene grammar v2 thirty-third full cycle (pine forest, measured vstack scene brief with every element inside the frame). The reading probe carried the Brontë diacritic.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no repairs. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the frost-fair pair `contrast-low` (the unit word "days" set in the icy accent at 3.99:1 for 15pt; the render shows it readable, kept in the tally). Creates with zero warnings on records: 18 of 20 (the calendar create and the frost-fair create carry the warnings above). The pine forest scene earned zero warnings.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS as generated, zero claimed P0s. Held as generated: burnt orange calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the orange today fill; pantry costs total 81 intact in every size with "this month" in every size and no ellipsised header; parsnip soup Vegetable loop complete with its footer inside; pancakes name whole with servings; blackberries and lunges done states in words with counts; Rovaniemi five-day rows with a true footer inside; carrots 20 of 40 and 60 of 120 with stepped ticks and both names and counts in every size; frost-fair pair with a clean snowflake motif and edit applied; both Brontë author rows complete with the diacritic intact.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence), frost-fair pair `contrast-low` (kept; the unit word reads but below the 4.5 line at small size), and no scene warning. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (kept warnings), so the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 10, other-pale 7, warm-cream 5, dark 0. Warm-cream with rust: 4. Explicit burnt orange and icy blue families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-third cycle: the pine forest scene passes blind with all text clear above a full-width panel anchored at the bottom padding (orange gradient sky, sun disc seated on the far ridge, small pine glyphs on the near ground, cottage glyph for the bothy at the right power point with a pale path line running to it, dark foreground slope at left); every element stays inside the panel. Residual flaws are the panel's hard side edges, the bothy glyph reading as a barn, and the path line reading as a long scratch ending at the bothy door. Other minor flaws, none P0: the frost-fair unit word sits pale against the icy ground; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 82 is blind-clean (22/22 PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests. Cycle 83 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-82/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c82/` plus the January calendar renders under `out/c82-jan/` and `out/c82-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
