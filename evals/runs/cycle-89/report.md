# Cycle 89 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a00170e (cycle 88 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-89/prompts.json`, ten categories with two each. Probes: computed calendar reliability (spruce-green, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (kitchen costs total 164), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (beet soup Vegetable loop, peas watering lines, beekeeping steps), small recipe completeness (toasted teacakes), symbol motifs (leaf on harvest gold, lighthouse and sailboat glyphs in the scene), done-state texts (eighteen raspberries, squats), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Oulu kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Oulu named in header first try again), 36-row ticks at the 20-item stepped limit (peas), scene grammar v2 fortieth full cycle (harbour village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (20 first-output valid; the beekeeping habits tile and the finish85 reading tile each needed a coordinator trailing-brace trim, recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs), the same pair's `text-overflow` estimate on the calendar title frame (false positive on visual evidence: "December 2026" renders whole on one line in both modes and months), and the harbour `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the harbour scene carry the warnings above). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: spruce calendar correct at December and January renders (computed grid in structure, title whole despite the overflow estimate) with its slate edit keeping the spruce today fill; kitchen costs total 164 with "this month" in every size and no ellipsised header; beet soup Vegetable loop complete with its footer inside the canvas; peas 9 of 18 and 55 of 110 with both measure names in every size; Oulu five-day naming Oulu in its header with a true coldest footer (second consecutive first-try pass of this probe after the cycle 87 fix); toasted teacakes whole at small with time and servings; raspberries header whole at eighteen; harbour scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the spruce today circle kept, harvest supper words under the count with the leaf motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` and `text-overflow` (both false positives on visual evidence) and harbour `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 12, other-pale 7, warm-cream 3, dark 0. Warm-cream with rust: 3. The harvest-gold countdown is an explicit requested palette and classifies other-pale with a rust-flagged accent.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fortieth cycle: the harbour scene passes blind with all text clear above a full-width panel anchored at the bottom padding (teal-to-peach gradient sky, sun disc floating left of center in the sky, pale sailboat glyph on the dark water band, lighthouse glyph with beam ticks on the mid ridge at the right power point, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the sun disc floating unoccluded rather than seated on a ridge, and the bands reading flatter than the lakeland scene's (hence the kept `scene-stripes` warning). Other minor flaws, none P0: the harvest-gold tile is the brightest ground in the run by explicit request; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 89 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 90 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-89/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c89/` plus the January calendar renders under `out/c89-jan/` and `out/c89-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
