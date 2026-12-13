# Cycle 72 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: fbe1160 (cycle 71 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-72/prompts.json`, ten categories with two each. Probes: computed calendar reliability (teal, explicit family) with a slate weekend edit, chart-label descender regression after the cycle 71 rule (cider press total 715), footer full-height regression (roasted squash soup), small recipe completeness (teacakes), symbol motifs (leaf.fill harvest-supper pair), done-state texts (sloes, step-ups), hero temperature (Oulu minus one), 16-tick stepped row (gate posts), scene grammar v2 twenty-third full cycle (estuary, measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (20 first-output valid; teacakes and the book list needed coordinator trailing-brace trims, recorded as attempt 2). Warnings on records: only the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders). Creates with zero warnings on records: 19 of 20 (the calendar create carries the false positive).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS with zero claimed P0s. No prompt change and no reruns this cycle. Held as generated: teal calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the teal today fill; cider press total 715 intact in every size with "this month" in every size, chart labels under their own bars, and every descender complete; squash soup footer complete; teacakes name whole with servings; sloes and step-ups done states in words with counts; Oulu five-day rows with a true coldest footer fully inside; gate posts 8 of 16 and 35 of 70 with ticks and both names and counts in every size; harvest-supper pair with a clean leaf motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only (false positives on visual evidence), kept in the tally. Creates warnings-free in the scored set: 19 of 20. Blind-clean but not strict-clean under the zero-warning tally; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 8, warm-cream 7, other-pale 6, dark 1 (step-ups). Warm-cream with rust: 7, the warmest tally since cycle 66 (eight) outside explicitly warm subjects: the specified harvest-amber pair plus unspecified warm grounds on cider press, smokery clean, squash soup, teacakes, and baking kit. Palette-reflex regression noted for the taste pass; no prompt change hunted on palette this cycle beyond recording it.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-third cycle: the estuary scene passes blind with all text clear above an inset bottom panel (gradient sky, sun disc straddling the far crest at the right power point, hut glyph seated on a ridge, dark foreground occluder breaking the left edge); residual flaws are the panel's hard side edges and the hut glyph reading as a small barn outline. Other minor flaws, none P0: the Oulu five-day stack leaves a large empty band between the last row divider and the pinned footer; cider-press bars are heavy solid blocks; towpath date decoration is two bare stripes; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 72 is blind-clean (22/22 scored PASS, zero claimed P0s, no prompt change) but not strict-clean under the zero-warning tally (calendar false-positive warnings kept), so the strict streak stays at one. No text-on-decoration failures this cycle. Cycle 73 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-72/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c72/` plus the January calendar renders under `out/c72-jan/` and `out/c72-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
