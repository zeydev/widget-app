# Cycle 95 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 88a1414 (cycle 94 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-95/prompts.json`, ten categories with two each. Probes: computed calendar reliability (russet, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (grocer costs total 74), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (nettle soup Vegetable loop, broccoli watering lines, threshing steps), small recipe completeness (eccles cakes), symbol motifs (sun on midsummer gold, cottage glyph standing in for the bothy in the scene), done-state texts (twenty-two cherries, sit-ups), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Kuopio kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Kuopio named in header first try again), forecast temperature-column edge after the cycle 94 Kotka fix (Kuopio temperatures whole inside the padding first try), two-part scope completeness after the cycle 93 cabbages fix (broccoli small header whole first try), 40-row ticks at the 20-item stepped limit (broccoli), scene grammar v2 forty-sixth full cycle (glen village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the glen scene needed a same-session JSON syntax repair in its final path commands, recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs), the grocer small `text-overflow` estimate on a label frame (false positive on visual evidence: every row and the total render whole at small), and the glen `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 17 of 20 (calendar create, grocer create, and glen scene carry warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: russet calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the russet today fill; grocer costs total 74 with "this month" in every size and no ellipsised header (small total row whole despite the overflow estimate); nettle soup Vegetable loop complete with its footer inside the canvas; broccoli 10 of 20 and 45 of 90 with both measure names and the full this-week-so-far scope in every size (second consecutive first-try pass of the scope probe after the cycle 93 fix); Kuopio five-day naming Kuopio in its header with every temperature whole inside the right padding and a true coldest footer (first clean pass of the temperature-edge probe after the cycle 94 fix); eccles cakes whole at small with time and servings; cherries header whole at twenty-two; glen scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the russet today circle kept, midsummer swim words under the count with the sun motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low`, grocer small `text-overflow` estimate, glen `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 17 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 10, warm-cream 7, cool-pale 5, dark 0. Warm-cream with rust: 5 (explicit russet calendar pair, midsummer gold pair, threshing straw; grocer warm-cream ground on a sage accent).

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-sixth cycle: the glen scene passes blind with all text clear above a full-width panel anchored at the bottom padding (orange-to-pale gradient sky, rust sun disc seated on the far ridge, cottage glyph outline for the bothy on the near ridge at the right power point, long pale path line running to it, dark foreground occluder cropped at the right edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the path line reading as a long scratch, and the cottage glyph standing in for the bothy. Other minor flaws, none P0: the broccoli small tile lists its measures in lowercase against tracked-header house style without harming readability; the grocer small tile is text-only with no chart marks; tracked eyebrow headers persist as house convention elsewhere.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 95 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 96 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-95/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c95/` plus the January calendar renders under `out/c95-jan/` and `out/c95-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
