# Cycle 90 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 53e6257 (cycle 89 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-90/prompts.json`, ten categories with two each. Probes: computed calendar reliability (plum, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (office costs total 277), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (celeriac soup Vegetable loop, lettuce watering lines, drywalling steps), small recipe completeness (seed cake), symbol motifs (flower on orchard rose, cottage glyph standing in for the stone circle in the scene), done-state texts (twelve redcurrants, plank minutes), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Tampere kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Tampere named in header first try again), 32-row ticks at the 20-item stepped limit (lettuce), scene grammar v2 forty-first full cycle (moorland village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the harp fund tile needed a coordinator trailing-brace trim, recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs) and the moorland `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the moorland scene carry the warnings above). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: plum calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the plum today fill; office costs total 277 with "this month" in every size and no ellipsised header; celeriac soup Vegetable loop complete with its footer inside the canvas; lettuce 8 of 16 and 40 of 80 with both measure names in every size; Tampere five-day naming Tampere in its header with a true coldest footer (third consecutive first-try pass of this probe after the cycle 87 fix); seed cake whole at small with time and servings; redcurrants header whole at twelve; moorland scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the plum today circle kept, orchard open day words under the count with the flower motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and moorland `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 10, other-pale 10, warm-cream 2, dark 0. Warm-cream with rust: 1 (the cliff date tile, a warm morning subject). Best palette spread since the classifier recreation.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-first cycle: the moorland scene passes blind with all text clear above a full-width panel anchored at the bottom padding (orange-to-pale gradient sky, pale sun disc seated on the far ridge, cottage glyph on the near ridge at the right power point with a pale path line running to it, four plum stone dots along the path, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the path line reading as a long scratch, the cottage glyph standing in for the stone circle, and the stone dots reading as bare ticks. Other minor flaws, none P0: the cliff date tile's warm ground suits its dawn subject; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 90 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 91 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-90/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c90/` plus the January calendar renders under `out/c90-jan/` and `out/c90-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
