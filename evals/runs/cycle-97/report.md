# Cycle 97 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 727dd27 (cycle 96 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-97/prompts.json`, ten categories with two each. Probes: computed calendar reliability (deep plum, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (baker costs total 115), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (leek soup Vegetable loop, kale watering lines, hedge-laying steps), small recipe completeness (seed cake), symbol motifs (leaf on orchard green, cottage glyph standing in for the tide mill in the scene), done-state texts (thirty blackberries, plank holds), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Oulu kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Oulu named in header first try again), forecast temperature-column edge after the cycle 94 Kotka fix (Oulu temperatures whole inside the padding first try), two-part scope completeness after the cycle 93 cabbages fix (kale small header whole first try), 56-row ticks at the 20-item stepped limit (kale), long-title wrap at medium (Tess of the d'Urbervilles named whole in the finish list), scene grammar v2 forty-eighth full cycle (harbour village, measured vstack scene brief with every element inside the frame).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the harbour scene needed a coordinator trailing-brace trim, recorded as attempt 2). Warnings on records: only the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs); the harbour scene earned zero warnings, including no `scene-stripes` (gradient sky carried as a node). Creates with zero warnings on records: 19 of 20 (only the calendar create carries a warning). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: deep plum calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the deep plum today fill; baker costs total 115 with "this month" in every size and no ellipsised header; leek soup Vegetable loop complete with its footer inside the canvas; kale 14 of 28 and 55 of 110 with both measure names and the full this-week-so-far scope in every size (fourth consecutive first-try pass of the scope probe after the cycle 93 fix); Oulu five-day naming Oulu in its header with every temperature whole inside the right padding and a true coldest footer (third consecutive first-try pass of the temperature-edge probe after the cycle 94 fix); Tess title whole at medium; seed cake whole at small with time and servings; blackberries header whole at thirty; harbour scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the deep plum today circle kept, blackberry picking words under the count with the leaf motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only, both false positives on visual evidence. Creates warnings-free in the scored set: 19 of 20, the best tally band under the calendar FP. Not strict-clean under the zero-warning tally because the calendar FP warnings are kept; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 10, other-pale 9, warm-cream 3, dark 0. Warm-cream with rust: 2 (baker sand and medlar countdown; explicit deep plum calendar pair falls outside the rust accent band). Cool-pale becomes the modal family this cycle.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-eighth cycle: the harbour scene passes blind with zero checker warnings and all text clear above a full-width inset panel (blue-to-orange gradient sky node, rust sun disc floating unoccluded at the right, sailboat glyph for the fleet on the far water, cottage glyph for the tide mill on the near band, long pale path line doubling as a scratch, reflection dashes at the base reading as bare ticks, dark foreground occluder cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the floating unoccluded sun, the scratch-like path line, and the cottage glyph standing in for the tide mill. Other minor flaws, none P0: the kale small tile sets its measure lines lowercase against tracked-header house style without harming readability; Oulu's positive cloudy temperatures are plausible invented detail; tracked eyebrow headers persist as house convention elsewhere.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 97 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because the calendar FP warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 98 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-97/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c97/` plus the January calendar renders under `out/c97-jan/` and `out/c97-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
