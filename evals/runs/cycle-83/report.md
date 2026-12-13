# Cycle 83 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a165ab2 (cycle 82 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-83/prompts.json`, ten categories with two each. Probes: computed calendar reliability (olive-green, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (fuel costs total 129), descender regressions after the cycle 73, 74, and 78 rules (celeriac soup Vegetable loop, peas watering lines), small recipe completeness (waffles), symbol motifs (moon harvest-moon pair on copper), done-state texts (raspberries, steps), hero temperature (Turku rain), 24-row stepped ticks (peas), scene grammar v2 thirty-fourth full cycle (chalk valley, measured vstack scene brief with every element inside the frame).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (20 first-output valid; camera kit and the Eliot book list needed coordinator trailing-brace trims recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` plus `text-overflow` (known today-numeral false positive on visual evidence at December and January renders, and an estimate against the "THIS MONTH" eyebrow that the render shows whole on one line). Creates with zero warnings on records: 19 of 20 (the calendar create carries the warnings above). The chalk valley scene earned zero warnings.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets A, C, and D passed whole. Subset B found one P0, verified against the render by the coordinator:

- Celeriac soup ingredient list: "Vegetable" renders its "g" descender flat-sliced in both modes at a 36pt frame for 19pt type (1.89 times, above the cycle 78 rule; a near-identical 35pt frame rendered complete last cycle, so the margin is position-sensitive). Fixed by raising descender-bearing label frames to font size times 2.0 in the label clause, with this recurrence as the example. Rerun renders the loop complete and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: olive calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the olive today fill; fuel costs total 129 intact in every size with "this month" in every size and no ellipsised header; waffles name whole with servings; raspberries and steps done states in words with counts; Turku five-day rows with a true footer inside; peas 12 of 24 and 45 of 90 with stepped ticks and both names and counts in every size; harvest-moon pair with a clean moon motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` and `text-overflow` (false positives on visual evidence). All kept in the tally. Creates warnings-free in the scored set: 19 of 20. Not strict-clean (one verified P0 as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: warm-cream 9, cool-pale 7, other-pale 6, dark 0. Warm-cream with rust: 7, the second-warmest tally on record on unspecified subjects alongside the specified olive and copper families. Palette-reflex regression noted for the taste pass.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-fourth cycle: the chalk valley scene passes blind with all text clear above a full-width panel anchored at the bottom padding, but it is the sparsest scene in the recent run: a wide empty gradient sky fills most of the panel while the ridges compress into a thin strip at its base, the beacon flame glyph sits tiny at center-left, and the sun disc hangs at right over a near-flat horizon. Recorded as a taste flaw, not a verified P0: the blind rubric scores required content and text clearance, both of which hold. Other minor flaws, none P0: the celeriac rerun's carrot glyph in the corner is unexplained; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 83 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 84 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-83/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c83/` plus the January calendar renders under `out/c83-jan/` and `out/c83-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
