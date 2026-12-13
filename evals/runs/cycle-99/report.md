# Cycle 99 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 021c742 (cycle 98 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-99/prompts.json`, ten categories with two each. Probes: computed calendar reliability (burnt ochre, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (florist costs total 217), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (split pea soup Vegetable loop, peas watering lines, charcoal steps), count-label frame width after the cycle 98 beans estimates (wide frames instructed; peas and florist earned zero warnings), small recipe completeness (fat rascal), symbol motifs (vendored drum glyph on hop green, cottage glyph standing in for the shepherd hut in the scene), done-state texts (fifty gooseberries, squats), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Tampere kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Tampere named in header first try again), forecast temperature-column edge after the cycle 94 Kotka fix (Tampere temperatures whole inside the padding first try), two-part scope completeness after the cycle 93 cabbages fix (peas small header whole first try), 72-row ticks at the 20-item stepped limit (peas), scene grammar v2 fiftieth full cycle (downland village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no trims or repairs. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs) and the downland `scene-stripes` (four filled bands, gradient in fills rather than a node). Creates with zero warnings on records: 18 of 20 (calendar create and downland scene carry warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: burnt ochre calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the burnt ochre today fill; florist costs total 217 with "this month" in every size and no ellipsised header; split pea Vegetable loop complete with its footer inside the canvas; peas 18 of 36 and 70 of 140 with both measure names and the full this-week-so-far scope in every size (sixth consecutive first-try pass of the scope probe after the cycle 93 fix, and zero overflow estimates after the wide-frame instruction); Tampere five-day naming Tampere in its header with every temperature whole inside the right padding and a true coldest footer (fifth consecutive first-try pass of the temperature-edge probe after the cycle 94 fix); fat rascal whole at small with time and servings; gooseberries header whole at fifty; downland scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the burnt ochre today circle kept, hop harvest words under the count with the drum motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` and downland `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 13, warm-cream 6, cool-pale 3, dark 0. Warm-cream with rust: 6 (explicit burnt-ochre calendar pair now inside the rust accent band, walnut, charcoal taupe, fat rascal, downland sand). Other-pale stays modal.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fiftieth cycle: the downland scene passes blind with all text clear above a rounded inset panel (blue-to-orange gradient sky in fills, haloed rust sun disc floating at the right, cottage glyph for the shepherd hut on the mid band, long pale path line doubling as a scratch to the hut, short dash ticks scattered on the near band reading as bare marks, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's still-hard edges, the floating haloed sun, the scratch-like path, and the cottage glyph standing in for the shepherd hut. Other minor flaws, none P0: the peas small tile repeats "rows" in its count line ("18 of 36 rows" under "pea rows thinned") without harming completeness; its lowercase centered scope line matches the cycle 98 beans style; tracked eyebrow headers persist as house convention elsewhere.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 99 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 100 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-99/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c99/` plus the January calendar renders under `out/c99-jan/` and `out/c99-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
