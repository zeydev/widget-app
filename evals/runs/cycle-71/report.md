# Cycle 71 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 739f1a3 (cycle 70 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-71/prompts.json`, ten categories with two each. Probes: computed calendar reliability (ochre, explicit family) with a slate weekend edit, chart-label descender regression after the cycle 44 rule (boat hire total 635), footer full-height regression (mushroom barley soup), small recipe completeness (parkin), symbol motifs (flower mayday-fair pair), done-state texts (medlars, press-ups), hero temperature (Tampere 9 degrees), 30-row stepped ticks (leek rows), scene grammar v2 twenty-second full cycle (fjord, second with a measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). The calendar and fjord generators died on their first attempts with the provider free-usage limit error and recovered on retry, recorded as attempt 2 for both. Result: 22 of 22 checker-valid finals (20 first-output valid). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) plus the same pair's header `text-overflow` estimate ("December 2026" and "January 2027" both render whole on their renders, so the estimate is kept in the tally as a false positive), and the fjord `scene-stripes` (five filled bands). Creates with zero warnings on records: 18 of 20 (the calendar create and the fjord carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated. Subset A 6/6, subset C 6/6, and subset D 4/4 passed whole. Subset B found two P0s, both verified against the renders by the coordinator:

1. Rowing week footer: the bottom-anchored wave crest crosses "Rest days between sessions" in both modes, burying the lower glyph halves along the left half of the footer (week-tile footer class, cycles 53, 55, 57, 59, 68). Fixed by a prompt example in the week-tile footer clause measuring the crest top at its peak against the footer frame bottom, not the baseline. Rerun dropped the wave entirely and blind-passed.
2. Boat hire large chart label: the bar-label "Mooring" ends in a flat-stem sliced "g" descender while the same word in the list below the chart keeps its full loop (cycle 44 r1 precedent; the 16pt frame at 12pt type met the old 1.3-times rule yet still sliced). Fixed by raising the chart-label frame rule in the bars clause to font size times 1.5. Rerun renders the loop complete and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: ochre calendar correct at December and January renders (computed grid in structure, today numeral light on the ochre fill in both modes) with its slate edit preserving the ochre today fill and advancing January correctly; boat-hire total 635 with "this month" in every size (large as generated held for the descender fix above); mushroom barley soup four-ingredient list with complete footer; parkin name whole with time and servings; medlars and press-ups done states in words with counts; Tampere five-day rows with a true coldest footer fully inside; leek rows 15 of 30 and 40 of 80 with stepped ticks and both names and counts in every size; mayday-fair pair with a clean flower motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` and header `text-overflow` estimates (false positives on visual evidence) and fjord `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (two verified P0s as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 10, cool-pale 8, warm-cream 4, dark 0. Warm-cream with rust: 4 (the explicitly ochre calendar pair, quayside date, and mushroom soup). Explicit ochre and slate tones rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-second cycle: the fjord scene passes blind with all text clear above an inset bottom panel (orange-to-blue gradient sky, haloed sun disc seated on the far crest, ship glyph, pale leading wedge, reflection dashes, dark foreground occluder at the left); residual flaws are the panel's hard side edges, the crude trapezoid path wedge, and the dashes reading as bare ticks. Other minor flaws, none P0: the calendar's six-row grid leaves a large empty band between the last week row and the pinned footer; boat-hire rerun bars are heavy solid blocks; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 71 is scored-clean after fixes (22/22 scored PASS, two verified P0s fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 72 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-71/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c71/` plus the January calendar renders under `out/c71-jan/` and `out/c71-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
