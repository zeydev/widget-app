# Cycle 70 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: e55328b (cycle 69 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-70/prompts.json`, ten categories with two each. Probes: computed calendar reliability (plum), chart-label regression after the cycle 44 rule (orchard costs total 365), footer full-height regression (leek potato soup), small recipe completeness (oatcakes), symbol motifs (snowflake frost-fair pair), done-state texts (quinces, sit-ups), hero temperature (Kuopio frost), 28-tick stepped row (tomato plants tied, stepped at generation under the item limit), scene grammar v2 twenty-first full cycle (harbour town, first with a measured vstack scene brief), built-subject focal clause ninth full cycle (the cycle 61 rule, lighthouse glyph).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every design valid on its first output with no generation repairs. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the orchard-path date `scene-stripes` (three filled bands). Creates with zero warnings on records: 18 of 20 (the calendar create and orchard-path date carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated with zero verified P0s. One claim was rejected with evidence: subset D held that the small tomato-plants tile slices the "g" descenders in "logged" in both modes. Coordinator verification shows complete descender loops in both renders, and the design frame is 29 points tall at 11pt font (1.32 times, meeting the full-height rule), so the open-tail hooks are intact glyphs, not slices (cycle 20 and cycle 44 r2 precedent).

No prompt change and no reruns this cycle. Held as generated: plum calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the plum today fill; orchard costs total 365 intact in every size with "this month" in every size and chart labels under their own bars; leek potato soup footer complete; oatcakes name whole with servings; quinces and sit-ups done states in words; Kuopio five-day rows with a true coldest footer fully inside; tomato plants 14 of 28 and 45 of 90 with stepped ticks and both names and counts in every size; frost-fair pair with a clean snowflake motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and orchard-path `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Blind-clean but not strict-clean under the zero-warning tally; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 9, other-pale 7, warm-cream 5, dark 1 (valley light). Warm-cream with rust: 3. Explicit plum and winter blue rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-first cycle: the harbour-town scene passes blind with all text clear above an inset bottom panel (horizontal gradient sky, sun disc straddling the pale crest, lighthouse glyph seated on a ridge, pale leading lane, reflection dashes clipped at the panel base, dark left occluder); residual flaws are the panel's hard side edges and floating base above the bottom padding, and the dashes clipped at the panel bottom. Other minor flaws, none P0: orchard-path bands are simple stripes; quay-market fish motif compressed; fishing-kit small icons generic with complete labels; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 70 is blind-clean (22/22 scored PASS after one rejected claim, zero verified P0s, no prompt change, cleanest generation yet at 22/22 first-output valid) but not strict-clean under the zero-warning tally (calendar false-positive warnings and one `scene-stripes` warning kept), so the strict streak stays at one. No text-on-decoration failures this cycle. Cycle 71 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-70/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c70/` plus the January calendar render under `out/c70-jan/`. No parallel rendered review for this cycle was present at commit time.
