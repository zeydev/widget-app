# Cycle 96 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 524fc03 (cycle 95 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-96/prompts.json`, ten categories with two each. Probes: computed calendar reliability (burgundy, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (butcher costs total 269), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (parsnip soup Vegetable loop, spinach watering lines, soap-making steps), small recipe completeness (bath buns), symbol motifs (moon on moonlit silver, cottage glyph standing in for the crannog in the scene), done-state texts (twenty-six loganberries, wall sits), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Joensuu kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Joensuu named in header first try again), forecast temperature-column edge after the cycle 94 Kotka fix (Joensuu temperatures whole inside the padding first try), two-part scope completeness after the cycle 93 cabbages fix (spinach small header whole first try), 48-row ticks at the 20-item stepped limit (spinach), scene grammar v2 forty-seventh full cycle (loch village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no trims or repairs. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs), the horn small `text-overflow` estimate on the saved-amount line (false positive on visual evidence: "of 1440 dollars saved" renders whole on one line), and the loch `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 17 of 20 (calendar create, horn create, and loch scene carry warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: burgundy calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the burgundy today fill; butcher costs total 269 with "this month" in every size and no ellipsised header; horn amount line whole despite the overflow estimate; parsnip soup Vegetable loop complete with its footer inside the canvas; spinach 12 of 24 and 50 of 100 with both measure names and the full this-week-so-far scope in every size (third consecutive first-try pass of the scope probe after the cycle 93 fix); Joensuu five-day naming Joensuu in its header with every temperature whole inside the right padding and a true coldest footer (second consecutive first-try pass of the temperature-edge probe after the cycle 94 fix); bath buns whole at small with time and servings; loganberries header whole at twenty-six; loch scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the burgundy today circle kept, harvest moon words under the count with the moon motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low`, horn small `text-overflow` estimate, loch `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 17 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: warm-cream 7, cool-pale 7, other-pale 6, dark 2. Warm-cream with rust: 2 (cobnut countdown and bath buns, warm subjects; the explicit burgundy calendar pair falls outside the rust accent band). Best warm-cream+rust spread since cycle 90.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-seventh cycle: the loch scene passes blind with all text clear above a panel inset from the side padding (orange-to-pale gradient sky in a fill, rust sun disc seated on the far band, ship glyph for the morning ferry and cottage glyph for the crannog on the mid band, long pale shoreline line doubling as a scratch, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's still-parallel band edges (the `scene-stripes` warning is fair on taste grounds), the floating side margins, the scratch-like shoreline line, and the cottage glyph standing in for the crannog roundhouse. Other minor flaws, none P0: two dark-ground tiles returned this cycle (loganberry plum and wall-sits deep green) and read well in both modes; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 96 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 97 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-96/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c96/` plus the January calendar renders under `out/c96-jan/` and `out/c96-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
