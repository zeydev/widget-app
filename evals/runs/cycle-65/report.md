# Cycle 65 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 29bf679 (cycle 64 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-65/prompts.json`, ten categories with two each. Probes: computed calendar reliability (ochre), chart-label regression after the cycle 44 rule (boat hire total 635), footer full-height regression (mushroom barley soup), small recipe completeness (parkin), symbol motifs (flower mayday-fair pair), done-state texts (medlars, press-ups), hero temperature (Tampere rain), 30-tick row (leek rows hoed, rendered as stepped ticks with the count in text), scene grammar v2 sixteenth full cycle (fjord), built-subject focal clause fourth full cycle (the cycle 61 rule, ferry glyph).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals. One generation repair: figs halved first output carried a trailing extra brace, coordinator-trimmed and revalidated as attempt 2. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the fjord scene `scene-stripes` (four filled bands, gradient in a fill rather than a sky node). Creates with zero warnings on records: 18 of 20 (the calendar create and the fjord scene carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS as generated, zero claimed P0s. No prompt change this cycle and no reruns. The ochre calendar is correct at December and January renders (computed grid in structure, "Today ·" footer advancing correctly), and its slate edit preserves the ochre today fill with readable slate weekends. Boat hire total 635 is intact in every size with "this month" in every size; mushroom barley soup footer is complete; parkin reads whole with servings; medlars and press-ups done states read in words; Tampere five-day rows and coldest footer are true of the shown values; leek rows and watering minutes counts and names read in every size; the mayday-fair pair keeps a clean flower motif with the edit applied under the count.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and fjord `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Blind-clean but not strict-clean under the zero-warning tally; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 9, other-pale 8, warm-cream 4, dark 1 (press-ups on navy). Warm-cream with rust: 4 (the ochre calendar pair, mushroom barley soup, parkin; warm subjects). Explicit ochre and meadow green rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 sixteenth cycle: the fjord scene passes blind with all text clear above an inset bottom panel (smooth gradient sky, sun halo disc overlapping the far crest on the right, ferry glyph seated at the waterline, straight leading line, dark occluder wedge at lower left); residual flaws are the panel's hard inset edges, the crude straight-segment leading line, the pale ferry glyph intersecting the sun's reflection dashes, and a small sliver cut at the panel bottom. Other minor flaws, none P0: the mayday flower loop petals read slightly tangled; quayside date sits left-of-centre on a gradient field; leek-rows ticks step by three rows per tick (count stated in text); tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 65 is blind-clean (22/22 PASS, zero claimed P0s, no prompt change) but not strict-clean under the zero-warning tally (calendar false-positive warnings and one `scene-stripes` warning kept), so the strict streak stays at one. No text-on-decoration failures this cycle after the cycle 63 dome cap and cycle 64 tracked-weekday example. Cycle 66 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-65/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c65/` plus the January calendar render under `out/c65-jan/`. No parallel rendered review for this cycle was present at commit time.
