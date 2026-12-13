# Cycle 92 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 73cc9ae (cycle 91 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-92/prompts.json`, ten categories with two each. Probes: computed calendar reliability (chestnut-brown, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (workshop costs total 122), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (kohlrabi soup Vegetable loop, onions watering lines, coppicing steps), small recipe completeness (saffron cake), symbol motifs (waves on ember copper, cottage glyph standing in for the shepherd hut in the scene), done-state texts (twenty whitecurrants, star jumps), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Pori kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Pori named in header first try again), 24-row ticks at the 20-item stepped limit (onions), scene grammar v2 forty-third full cycle (downland village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every one first-output valid (no trims or repairs this cycle, the first such batch since generation moved to this route). Warnings on records: only the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs). The downland scene earned zero warnings, including no `scene-stripes`. Creates with zero warnings on records: 19 of 20 (only the calendar create carries the false positive). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: chestnut calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the chestnut today fill; workshop costs total 122 with "this month" in every size and no ellipsised header; kohlrabi soup Vegetable loop complete with its footer inside the canvas; onions 6 of 12 and 30 of 60 with both measure names in every size; Pori five-day naming Pori in its header with a true coldest footer (fifth consecutive first-try pass of this probe after the cycle 87 fix); saffron cake whole at small with time and servings; whitecurrants header whole at twenty; downland scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the chestnut today circle kept, ember night swim words under the count with the waves motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only (false positives on visual evidence). All kept in the tally. Creates warnings-free in the scored set: 19 of 20. Not strict-clean under the zero-warning tally despite the blind-clean, all-first-output result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 9, warm-cream 7, cool-pale 6, dark 0. Warm-cream with rust: 7, back up this cycle; the tally is driven by explicit requested palettes (chestnut calendar, ember-copper countdown) and warm subjects (workshop timber, saffron cake, downland dawn). Noted for the taste pass; no unspecified warm-cream default was observed on a cool subject.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-third cycle: the downland scene passes blind with zero checker warnings and all text clear above a full-width panel anchored at the bottom padding (peach-to-sage gradient sky, rust sun disc seated on the far ridge beside the spending point, cottage glyph for the shepherd hut on the near ridge, short pale path line running to it, dark foreground occluder cropped at the left edge); every element stays inside the panel, whose rounded corners soften the usual hard edges. Residual flaws are the cottage glyph standing in for the shepherd hut and the path line reading as a short scratch. Other minor flaws, none P0: the chestnut calendar's serif title and centered footer depart from the sans house layout without harming readability; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 92 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because the calendar false positives are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 93 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-92/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c92/` plus the January calendar renders under `out/c92-jan/` and `out/c92-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
