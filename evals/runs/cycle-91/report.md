# Cycle 91 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: f6da88b (cycle 90 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-91/prompts.json`, ten categories with two each. Probes: computed calendar reliability (steel-blue, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (studio costs total 231), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (swede soup Vegetable loop, beans watering lines, thatching steps), small recipe completeness (fat rascals), symbol motifs (lantern on dusk violet, cottage glyph standing in for the watermill in the scene), done-state texts (sixteen blackcurrants, lunges), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Turku kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Turku named in header first try again), 28-row ticks at the 20-item stepped limit (beans), scene grammar v2 forty-second full cycle (valley village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the tool kit tile needed a coordinator trailing-brace trim, recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs), the tool kit header `contrast-low` at 4.46:1 (marginal miss of the 4.5 threshold; the header renders readable in both modes and passed blind, kept in the tally), and the Turku five-day `text-overflow` estimate on its header frame (false positive on visual evidence: "TURKU · SAMPLE FORECAST" renders whole on one line). The valley scene earned zero warnings, including no `scene-stripes`. Creates with zero warnings on records: 17 of 20 (calendar create, tool kit, and Turku five-day carry warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: steel-blue calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the steel-blue today fill; studio costs total 231 with "this month" in every size and no ellipsised header; swede soup Vegetable loop complete with its footer inside the canvas; beans 7 of 14 and 35 of 70 with both measure names in every size; Turku five-day naming Turku in its header with a true coldest footer (fourth consecutive first-try pass of this probe after the cycle 87 fix); fat rascals whole at small with time and servings; blackcurrants header whole at sixteen; valley scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the steel-blue today circle kept, lantern procession words under the count with the lantern motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low`, tool kit header `contrast-low` 4.46:1, Turku `text-overflow` estimate. All kept in the tally. Creates warnings-free in the scored set: 17 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 10, warm-cream 5, other-pale 5, dark 2 (lantern pair on dusk violet, explicit). Warm-cream with rust: 5, up from cycle 90's 1; the warm grounds track warm subjects this cycle (dune morning, quince harvest, thatching straw, swede and fat-rascal food tiles).

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-second cycle: the valley scene passes blind with zero checker warnings and all text clear above a full-width panel anchored at the bottom padding (sage sky into an orange dusk gradient on the right, rust sun disc floating left of center, cottage glyph for the watermill on the near ridge at the right power point, pale path line running to it, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the sun disc floating unoccluded in flat sky, the gradient living only in the right half of the sky, the path line reading as a long scratch, and the cottage glyph standing in for the watermill. Other minor flaws, none P0: the lantern tile is the darkest ground in the run by explicit request; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 91 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 92 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-91/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c91/` plus the January calendar renders under `out/c91-jan/` and `out/c91-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
