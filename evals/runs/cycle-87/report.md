# Cycle 87 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 54d934a (cycle 86 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-87/prompts.json`, ten categories with two each. Probes: computed calendar reliability (teal, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (pet costs total 184), descender regressions after the cycle 73-86 rules under the fixed renderer line-height (leek soup Vegetable loop, beets watering lines, spinning steps), small recipe completeness (hot cross buns), symbol motifs (flame on smoky plum, lantern pair carried into edits), done-state texts (long-word gooseberries header at thirty, sit-ups), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Kemi dropped its hills and kept a snowflake cue), 40-row ticks at the 20-item stepped limit (beets), scene grammar v2 thirty-eighth full cycle (snowfield village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the Kemi five-day needed a same-session JSON syntax repair at the foreach/footer closers, recorded as attempt 2, and still shipped its defect below). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs) and the snowfield `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the snowfield scene carry the warnings above). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets A, B, and D passed whole. Subset C found one P0, verified against the renders by the coordinator:

- Kemi five-day forecast: the tile never names Kemi anywhere in either mode; its header says only "Sample forecast" and "Next five days" while every row is complete and its coldest footer is true. The generation brief stressed rows, labeling, and footer truth but not place naming, and the sample-weather prompt clause required the sample label without requiring the place in text. Fixed by adding a place-naming sentence to that clause (a forecast for a named place names it in header or footer text in every size). Rerun heads "KEMI · SAMPLE FORECAST" with a true coldest footer and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: teal calendar correct at December and January renders (computed grid in structure, Jan 1 2027 a Friday in the Friday column) with its slate edit keeping the teal today fill; pet costs total 184 with "this month" in every size and no ellipsised header; leek soup Vegetable loop complete with its footer inside the canvas; beets 10 of 20 and 30 of 60 with both measure names in every size; hot cross buns whole at small with time and servings; Kemi small caption whole with the frost cue kept as a symbol at the edge (the cycle 86 caption-tailing fix held); gooseberries header whole at thirty; snowfield scene with all text clear above the panel; both edits applied (slate weekends with the teal today circle kept, bonfire night words under the count with the flame motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and snowfield `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (one verified P0 as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 9, cool-pale 8, warm-cream 3, dark 2 (beech mast on forest green and tennis on deep court green). Warm-cream with rust: 3, down sharply from cycle 86's 10 grounds and 5 pairs; the reflex regression did not repeat.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-eighth cycle: the snowfield scene passes blind with all text clear above a full-width panel anchored at the bottom padding (three-stop dawn gradient sky, sun disc seated on the far pale ridge, cottage glyph on the mid ridge at the right power point, pale path line running down-right, dark foreground slope cropped at the left edge); every element stays inside the panel. Residual flaws are the panel's hard side edges, the path line reading as a long scratch, and the dark foreground block ending in an abrupt rectangle at the left. Other minor flaws, none P0: the tennis tile's deep green ground is the heaviest light-mode ground in the run and its lime accent competes with the session list; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 87 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 288 tests. Cycle 88 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-87/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c87/` plus the January calendar renders under `out/c87-jan/` and `out/c87-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
