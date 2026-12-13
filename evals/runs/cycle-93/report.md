# Cycle 93 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 6d25617 (cycle 92 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-93/prompts.json`, ten categories with two each. Probes: computed calendar reliability (olive-green, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (bakery costs total 156), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (jerusalem artichoke soup Vegetable loop with a long first ingredient, cabbages watering lines, charcoaling steps), small recipe completeness (parkin), symbol motifs (snowflake on ice blue, cottage glyph standing in for the ferry inn in the scene), done-state texts (fourteen haw berries, high knees), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Rauma kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Rauma named in header first try again), 20-row ticks at the 20-item stepped limit (cabbages), scope-phrase completeness across sizes (this week so far), scene grammar v2 forty-fourth full cycle (estuary village, measured vstack scene brief with every element inside the frame). The reading probe carried the apostrophe title at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every one first-output valid (no trims or repairs, second consecutive such batch). Warnings on records: only the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs). The estuary scene earned zero warnings, including no `scene-stripes`. Creates with zero warnings on records: 19 of 20 (only the calendar create carries the false positive). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets A, B, and C passed whole. Subset D found one P0, verified against all three size renders by the coordinator:

- Cabbages progress: the small and medium headers read only "THIS WEEK" while the large layout alone carries "This week so far" in its footer; the requested two-part scope phrase was shortened in two of three sizes. The standing scope-words clause named "this week" but no two-part example, so "so far" read as droppable. Fixed by adding the two-part scope example to that clause (a two-part scope stays whole in every size). Rerun carries "this week so far" whole at small, medium, and large with both counts and names, and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: olive calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the olive today fill; bakery costs total 156 with "this month" in every size and no ellipsised header; jerusalem artichoke soup with its long first ingredient whole, Vegetable loop complete, and footer inside the canvas; Rauma five-day naming Rauma in its header with a true coldest footer (sixth consecutive first-try pass of this probe after the cycle 87 fix); parkin whole at small with time and servings; haw berries header whole at fourteen; estuary scene with all text clear above the panel and every element inside the frame; Tess apostrophe intact; both edits applied (slate weekends with the olive today circle kept, frost fair words under the count with the snowflake motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only (false positives on visual evidence). All kept in the tally. Creates warnings-free in the scored set: 19 of 20. Not strict-clean (one verified P0 as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 10, other-pale 8, warm-cream 4, dark 0. Warm-cream with rust: 4 (bakery, charcoaling, jerusalem soup, parkin; the estuary scene accent flags rust on an other-pale ground).

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-fourth cycle: the estuary scene passes blind with zero checker warnings and all text clear above a full-width panel anchored at the bottom padding (sage-to-orange gradient sky, rust sun disc seated on the far ridge, small pale glitter dashes on the mudflat band, cottage glyph outline for the ferry inn on the near ridge at the right power point, pale path line running to it, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the path line reading as a long scratch, the glitter dashes reading as bare ticks, and the cottage glyph standing in for the ferry inn. Other minor flaws, none P0: tidy tracked headers persist as house convention; the Rauma header drops to sentence case against house style without harming readability.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 93 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 288 tests. Cycle 94 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-93/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c93/` plus the January calendar renders under `out/c93-jan/` and `out/c93-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
