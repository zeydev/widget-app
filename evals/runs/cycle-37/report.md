# Cycle 37 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 92433eb (cycle 36 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-37/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (saffron), footer glyph slicing on a large recipe (tagine), decoration overlap (station weekday, fencing rest-days line), amount-column total and split headers at small (bistro costs), done-state texts (windows, lunch walk), hero temperature (Tromso aurora cue), 22-tick row (socks), layered-band smoothness and cable-car motif craft (alpine), nutcracker-line motif craft (countdown pair).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every record. The batch was interrupted by a T3 server restart after 19 of 22 items; the dead lock was verified stale, cleared, and the run resumed to completion (final 3 items in 110 seconds) with all prior records preserved. Final tally: 22 of 22 final-valid (19 first try; calendar, bistro costs, and book list at attempt two), zero warnings in every record and a clean coordinator sweep. Summed item time 1164 seconds across the two segments.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one claimed P0 defect, verified by the coordinator against both renders. No rejected claims.

1. **c37-recipe-large-tagine, large (both modes):** the footer \"35 minutes · Serves three\" sits near the bottom edge with glyph bottoms sliced flat along the baseline; descenders are cut even though the text remains legible. Title, all four ingredients, and footer content were otherwise correct. Diagnosis: prompt layer. The full-line-height rule covered headlines, headers, and eyebrows but never named footers, so the footer frame was budgeted at font size instead of font size times 1.3. Fix: the rule now explicitly covers every footer and caption line, requiring a full-height frame with glyph bottoms inside the bottom padding. Focused rerun `c37-recipe-large-tagine-r1` (first try, 34 seconds) shows complete footer glyphs in both modes and blind-passed.

Everything else held as generated, including the saffron calendar at December and January (computed grid verified in structure) with its slate edit preserving the saffron today marker, bistro total 680 intact in every size with \"this month\" throughout, socks 11 of 22 ticks and 95 of 190 piano-tuning minutes with both names in every size, Tromso hero temperature with five sequential rows and a non-contradictory footer, alpine header complete over smooth hills with a clean simple cable car, fencing rest-days line clear, and both edits applying cleanly. The nutcracker countdown count (367) sits within the two-day snapshot allowance.

## Warning analysis

No warnings on any scored design; creates with zero fit warnings are 20 of 20 by the checker. The tagine defect is again checker-invisible (a footer frame shorter than its line height passes every fit estimate), which is why the mitigation lives in the prompt budget rules. A durable checker lint for frame height versus line height remains open alongside Swift parity.

## Palette audit

22 scored cycle 37 designs: warm-cream 8, warm-cream with rust 6 (saffron calendar pair under explicit spec, apricots, tagine, hummus, knitting kit; the rest warm subjects), cool-pale 7, other-pale 3, saturated-mid 2 (the theatre-crimson nutcracker pair), dark 2. Explicit saffron and theatre crimson rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: saffron calendar clean at both dates, alpine scene with smooth bands and a restrained cable-car line motif, bistro costs recomposed per size, Tromso aurora band smooth along the top edge. Minor flaws, none P0: the nutcracker motif reads as crude stacked rectangles and an oval — pawn-like rather than a refined figure — flagged independently by two scorers and the clearest remaining primitive-stack motif this cycle; knitting-kit yarn loops are abstract scribbles, cleanly contained; generous whitespace below the calendar grid and inside the alpine middle; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 37 as generated: 22 of 22 final-valid across a restart resume, zero warnings, 21 of 22 blind PASS with one verified P0 in the footer-slicing class, fixed at the prompt layer and blind-passed on focused rerun. No clean streak extends. Cycle 38 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 37 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-37/prompts.json` and `rerun-prompts.json`, renders under `out/c37/` plus the January calendar render under `out/c37-jan/`. No parallel rendered review for this cycle was present at commit time.
