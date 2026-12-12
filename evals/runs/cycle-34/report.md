# Cycle 34 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: f605fe3 (cycle 33 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-34/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (violet), amount-column total and split headers at small (market costs), done-state texts (thank-you cards, core circuit), hero temperature (Stockholm snow), 20-tick row (curtains), travel header at full line height and motif craft under the expanded 113-symbol prompt list (wine valley, forage kit).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 21 of 22 final-valid (17 first try; calendar at attempt three, cider countdown and book list at attempt two, slate edit at attempt three after an outer transient retry) with zero generation warnings in every record and a clean coordinator sweep. The small bakery date failed its batch slot on a provider `server_error` with no design returned; its first rerun (`c34-cal-small-bakery-r1`) produced a valid but defective design (below), and the scored design is the second rerun (`c34-cal-small-bakery-r2`, first try). Two items needed outer transient retries recorded at attempt one (core circuit 318 seconds, slate edit 352 seconds). The computed calendar verifies at December with a white numeral readable inside the violet fill in both modes. Batch generation 711.0 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two claimed P0 defects in one class, both verified by the coordinator against the renders. No rejected claims.

1. **c34-cal-small-bakery-r1, small (both modes):** a tan dome rises from the bottom edge and covers the weekday line under the numeral; only glyph tops peek above it and "Thursday" is unreadable. The December header and serif numeral were correct. Fix: the decorative-overlap prompt rule now budgets dome/hill/band crest heights inside the stack and requires text after decoration in z-order so text renders on top. Focused rerun `c34-cal-small-bakery-r2` (first try) shows "THURSDAY" fully readable under the numeral with a small sun glyph, and blind-passed.
2. **c34-training-medium-triathlon, medium (both modes):** the teal hill crest in the left column slices through the "Rest days between" footer, covering the lower glyphs of "days". All three sessions, rest rows, and the no-invented-scores requirement were otherwise correct. Same fix as above. Focused rerun `c34-training-medium-triathlon-r1` (first try) moves the rest-days line clear at top right with full weekday rows, and blind-passed.

Everything else held as generated, including the cycle 33 motif probes: market total 585 intact in every size with the transport-largest claim true and no header split, calendar correct with its slate edit preserving the violet today marker, curtains counts (10 of 20 ticks, 100 of 200 ring) with both names in every size, lemons halfway ring, Stockholm hero snow temperature and five rows with a footer range matching the displayed temperatures, forage basket icon clean, cards and core done-states in words, cider edit adding "festival day" with the press motif kept. One motif-craft note carried honestly: scorer D found the cider press motif abstract stacked bars and a trapezoid rather than a recognizable press — intact and readable, scored a distinctiveness flaw, not a defect; it remains the clearest remaining example of the primitive-stacking habit the symbol-first policy is meant to retire, and no SF symbol exists for an apple press.

## Warning analysis

No warnings to analyze: every batch record is warning-free and the sweep is clean. Both verified defects are again checker-invisible (a shape overlapping text inside a zstack passes every fit estimate), reinforcing that the overlap class needs either the prompt budgeting now landed or a checker lint comparing shape bounds against text bounds, still open alongside Swift parity.

## Palette audit

22 scored cycle 34 designs (20 batch-valid creates, the bakery rerun counted once, edits included): warm-cream 7, warm-cream with rust 4 (small bakery date, cider countdown pair, kiln jobs; all warm subjects), cool-pale 11, other-pale 4, dark 0. Explicit violet calendar and cider copper rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: violet calendar clean with single-letter weekday headers aligned, market costs recomposed per size with a clean storefront mark, forage kit's clean basket icon, Stockholm hero temperature centered. Minor flaws, none P0: generous whitespace below the calendar grid and inside the valley scene; the cider press motif reads abstract (above); wine-valley dark-mode lowest band is low contrast (scorer-noted, nothing obscured); tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 34 as generated: 21 of 22 final-valid records (one provider-slot failure recovered by rerun), zero warnings, 20 of 22 blind PASS with two verified P0 defects in the decorative-overlap class, both fixed at the prompt layer and blind-passed on focused reruns. No clean streak extends. Cycle 35 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 34 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-34/prompts.json`, `rerun-prompts.json`, and `rerun2-prompts.json`, renders under `out/c34/` plus the January calendar render under `out/c34-jan/`. No parallel rendered review for this cycle was present at commit time.
