# Cycle 75 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2668e03 (cycle 74 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-75/prompts.json`, ten categories with two each. Probes: computed calendar reliability (slate-blue, explicit family) with a slate weekend edit, total-row width regression after the cycle 74 rule (boat hire total 720), footer and descender regressions after the cycle 73 and 74 rules (kale soup Vegetable loop, strawberry watering lines), small recipe completeness (flapjacks), symbol motifs (lantern snow-lantern pair), done-state texts (apricots, planks), hero temperature (Oulu wind), 40-runner stepped ticks (strawberries), scene grammar v2 twenty-sixth full cycle (lighthouse, measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the book list needed a coordinator trailing-brace trim recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the lighthouse `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the lighthouse scene carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS with zero claimed P0s. No prompt change and no reruns this cycle. Held as generated: slate-blue calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the slate-blue today fill; boat hire total 720 intact in every size with "this month" in every size, the small total row fully inside the padding, and every descender complete; kale soup Vegetable loop complete with its footer inside; flapjacks name whole with servings; apricots and planks done states in words with counts; Oulu five-day rows with a true coldest footer fully inside; strawberries 20 of 40 and 60 of 120 with stepped ticks and both names and counts in every size; snow-lantern pair with a clean lantern motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and lighthouse `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Blind-clean but not strict-clean under the zero-warning tally; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 11, other-pale 6, warm-cream 4, dark 1 (planks). Warm-cream with rust: 4. Explicit slate-blue, dusk violet, and frost tones rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-sixth cycle: the lighthouse scene passes blind with all text clear above a rounded inset bottom panel (gradient sky, plain sun disc seated on the far crest, vendored lighthouse glyph focal at the right power point with its beacon marks, pale leading path line crossing the bands, dark foreground occluder at the left, two stray reflection ticks); residual flaws are the panel's hard rounded edges floating above the bottom padding, the path line reading as a scratch across the water band, and the sun disc sitting plain without a halo. Other minor flaws, none P0: the strawberries large tile repeats its counts in three places; the calendar's six-row grid leaves an empty band above the pinned footer; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 75 is blind-clean (22/22 scored PASS, zero claimed P0s, no prompt change) but not strict-clean under the zero-warning tally (calendar false-positive warnings and one `scene-stripes` warning kept), so the strict streak stays at one. No text-on-decoration failures this cycle. Cycle 76 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-75/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c75/` plus the January calendar renders under `out/c75-jan/` and `out/c75-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
