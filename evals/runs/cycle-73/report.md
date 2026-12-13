# Cycle 73 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 82cf37c (cycle 72 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-73/prompts.json`, ten categories with two each. Probes: computed calendar reliability (plum, explicit family) with a slate weekend edit, chart-label descender regression after the cycle 71 rule (garden tools total 215), footer full-height regression (tomato and lentil soup), small recipe completeness (scones), symbol motifs (snowflake solstice-market pair), done-state texts (damsons, squats), hero temperature (Kuopio minus eight), 30-pole stepped ticks (bean poles), scene grammar v2 twenty-fourth full cycle (pine forest, measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (19 first-output valid; the solstice countdown needed a same-session syntax repair and plums and the book list needed coordinator trailing-brace trims, each recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the pine-forest `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the pine-forest scene carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets A, C, and D passed whole. Subset B found one P0, verified against the render by the coordinator:

- Tomato and lentil soup ingredient list: "Vegetable" renders its "g" descender sliced to a detached fleck under the baseline in both modes (the design's only "g"; other rows carry no descenders to compare). Its 26pt frame at 19pt type met the old 1.3-times label rule yet still clipped. Fixed by raising the label frame rule in the amount-column clause from font size times 1.3 to times 1.5, with the fleck example added. Rerun needed two attempts (the first used an unknown `item.name` field on a scalar string array, repaired on the same session) and blind-passed with the loop complete.

No claimed P0 was rejected this cycle. Held as generated: plum calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the plum today fill; garden tools total 215 intact in every size with "this month" in every size and chart labels under their own bars; scones name whole with servings; damsons and squats done states in words with counts; Kuopio five-day rows with a true coldest footer fully inside; bean poles 15 of 30 and 50 of 100 with stepped ticks and both names and counts in every size; solstice-market pair with a clean snowflake motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and pine-forest `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (one verified P0 as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 11, other-pale 7, warm-cream 4, dark 0. Warm-cream with rust: 2 (bakery oven and the lentil soup rerun; the specified winter-blue and plum families rendered as specified). Palette diversity recovered from cycle 72's warm tally.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-fourth cycle: the pine-forest scene passes blind with all text clear above an inset bottom panel (gradient sky, sun disc seated on the far crest, three pine glyphs on ridges, pale leading path line, dark foreground occluder at the left); residual flaws are the panel's hard side edges, the path reading as a thin scratch across the bands, and the sun sitting plain on the crest without a halo. Other minor flaws, none P0: the tennis tile's lone green dot motif is unexplained; the calendar's six-row grid leaves an empty band above the pinned footer; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 73 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 74 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-73/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c73/` plus the January calendar renders under `out/c73-jan/` and `out/c73-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
