# Cycle 77 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 90d0e57 (cycle 76 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-77/prompts.json`, ten categories with two each. Probes: computed calendar reliability (amber, explicit family) with a slate weekend edit, split-header regression after the cycle 76 rule (garden costs total 147), footer and descender regressions after the cycle 73 and 74 rules (carrot soup Vegetable and ginger loops, squash-row watering lines), small recipe completeness (brownies), symbol motifs (lantern lantern-walk pair), done-state texts (pears, dips), hero temperature (Tampere cloud), 18-row stepped ticks (squash rows), scene grammar v2 twenty-eighth full cycle (estuary, measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the book list needed a coordinator trailing-brace trim recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the estuary `scene-stripes` (five filled bands). Creates with zero warnings on records: 18 of 20 (the calendar create and the estuary scene carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets B, C, and D passed whole. Subset A found one P0, verified against the render by the coordinator:

- Wharf small date: the tall wave hill's crest peak rises to touch and merge into the stem of the "T" in "Thursday" in both modes, at zero clearance measured at the peak (weekday-clearance class, cycles 48 through 66 in shifting variants). Fixed by adding the crest-peak-touching-the-initial example to the weekday clearance clause, measured at the peak not the tile edges. Rerun dropped the hill entirely and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: amber calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the amber today fill; garden costs total 147 intact in every size with "this month" in every size, medium split header whole, and every descender complete; carrot soup Vegetable and ginger loops complete with its footer inside; brownies name whole with servings; pears and dips done states in words with counts; Tampere five-day rows with true coldest and warmest footer claims fully inside; squash rows 9 of 18 and 25 of 50 with stepped ticks and both names and counts in every size; lantern-walk pair with a clean lantern motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and estuary `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (one verified P0 as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: warm-cream 8, cool-pale 7, other-pale 6, dark 1 (dips). Warm-cream with rust: 8, joint warmest tally on record (cycle 66) on unspecified subjects alongside the specified amber and lantern-gold families. Palette-reflex regression noted for the taste pass.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-eighth cycle: the estuary scene passes blind on text completeness but is the weakest scene in the v2 run on craft: a small postage-stamp panel floats mid-tile above the bottom padding instead of spanning the bottom edge, the sun symbol floats on the ground color outside the panel to its left, and the cottage glyph straddles the panel's right edge half in and half out, while the title, day blocks, and captions stay complete and clear. Recorded as a taste flaw, not a verified P0: the blind rubric scores required content and text clearance, both of which hold, and the scene-grammar stack-budget clause already requires the measured last-child frame this design nominally used; the failure is compositional discipline (elements escaping the scene frame), watchlisted for the next scene cycle without a prompt change hunted on this single pass. Other minor flaws, none P0: the garden-costs medium drops its chart for a list beside the total; the calendar's six-row grid leaves an empty band above the pinned footer; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 77 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 78 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-77/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c77/` plus the January calendar renders under `out/c77-jan/` and `out/c77-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
