# Cycle 28 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 6b7a2fd (cycle 27 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-28/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (emerald), amount-column total at small (garden costs, after cycle 27's split total), done-state texts (apples, mobility), hero temperature (Oslo snow), 16-tick row (loaves).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (21 first try; climbing week after one repair), zero generation warnings in every record, `variantObserved=max` on all 22, coordinator sweep clean. The computed calendar succeeded first-try with zero warnings and verifies at December and January renders (white numeral on emerald in both modes, bound footer). Batch generation 347.6 seconds, the fastest clean-record batch so far.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with three claimed P0 defects: two verified, one rejected with evidence.

1. **c28-weather-large-five, large (both modes):** the "Next five days" headline is sliced through its lower half by the divider rule beneath it; only glyph tops show. The five rows, sample label, and the "Coldest: Day 2 at -4°" footer were otherwise correct and true. Fix: a prompt rule now gives a headline above a divider its full line height (font size times 1.3) plus spacing before the rule, and names a sliced baseline as a failed render even when nothing overflows. Focused rerun `c28-weather-large-five-r1` (first try, zero warnings) shows the headline complete with clear space above the rule, and blind-passed.
2. **c28-recipe-large-risotto, large (both modes):** the title breaks mid-word beside the motif circle, reading "Mushroo / m risotto"; list and footer were correct. Fix: a prompt rule now budgets a title beside a motif by its column width (at least about 60 percent beside a motif circle), wrapping at word boundaries or shrinking to one line. Focused rerun `c28-recipe-large-risotto-r1` (first try, zero warnings) wraps as "Mushroom / risotto" at the word boundary, and blind-passed.
3. **Rejected claim, c28-edit-cal-slate:** scorer D failed the edit for a missing weekday at top right. The base calendar render shows that corner blank as well: this cycle's base never carried a top-right weekday element (the brief's base description had carried the element over from earlier cycles' bases, which did). The edit render preserves the title, aligned weekday row, grid, emerald today marker with white numeral, slate weekends, and bound footer. Recorded as a brief error, not a design defect.

Everything else held as generated: garden total 640 intact on one line in every size with the tools-highest claim true (amount rule from cycle 27 working), lantern countdown on a dark plum ground with hanging amber lanterns (its secondary hours-left line and the piano tile's decorative square row are minor notes inside snapshot tolerance), apples and mobility done-states in words, Oslo hero snow temperature, loaves 8 of 16 ticks and 90 of 180 piano minutes with both names in every size, postcards halfway ring, both book titles complete. Snapshot offsets (lantern 331 days, piano 88) within tolerance.

## Warning analysis

All 22 batch records and the sweep are warning-free, yet two defects shipped: both are checker-invisible classes added to the record this cycle. A headline whose frame height crops its own glyph bottoms under a following rule passes the overflow estimate, and a title wrapping mid-word inside a flexible frame estimates as fitting. The prompt rules above are the current mitigation; a checker lint for line-height cropping and mid-word breaks remains open, as does Swift checker parity for the recent lints.

## Palette audit

22 cycle 28 batch designs: warm-cream 7, warm-cream with rust 3 (market date, loaves progress, risotto; all warm subjects), cool-pale 8, other-pale 4, pale-neutral 1, dark 2 (the lantern countdown pair on dark plum). Explicit emerald calendar and lantern amber rendered as specified; the lantern ground chose dark plum rather than a pale amber wash, within the prompt's latitude.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: emerald calendar with serif title and white today numeral at both dates, vineyard layered bands with sun/moon and cellar doorway, lantern countdown's dark-ground lantern row, garden costs with the intact 640 total. Minor flaws, none P0: generous whitespace below the calendar grid in both December and January renders; lanterns render as filled ovals rather than a line motif and carry an unexplained hours-left line; the piano tile's square row and the studio kit's generic numbered list go past their prompts' restraint without obscuring anything; the sorbet tile's plain yellow circle is weakly lemon-specific.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 28 as generated: 22 of 22 final-valid records, zero warnings, 20 of 22 blind PASS with two verified P0 defects (one fit class, one line-height class), both fixed at the prompt layer and blind-passed on focused reruns, so no clean streak extends despite the cleanest generation record yet. Calendar reliability under the computed representation is now two consecutive batch-slot successes (cycle 27 attempt two in the batch, cycle 28 first try). Cycle 29 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 28 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-28/prompts.json` and `rerun-prompts.json`, renders under `out/c28/` plus the January calendar render under `out/c28-jan/`. No parallel rendered review for this cycle was present at commit time.
