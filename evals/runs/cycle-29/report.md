# Cycle 29 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 96cda4c (cycle 28 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-29/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (plum), amount-column total at small (kitchen costs), done-state texts (letters, stretching), hero temperature (Reykjavik wind), 22-tick row (jam jars), five-day headline above its rule (Reykjavik).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (19 first try; calendar, beach kit, and slate edit after one repair each), zero generation warnings in every record, `variantObserved=max` on all 22, coordinator sweep clean. The computed calendar verifies at December and January renders with a white numeral readable inside the plum fill in both modes. Batch generation 419.2 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS, no claimed P0 defects, nothing to verify or reject. Zero verified P0 defects.

Cycle 28's two fix classes held on their retests: the kitchen total 710 reads intact on one line in every size with the groceries-largest claim true of the displayed amounts, the tomato soup title reads intact beside its motif, and the Reykjavik five-day headline sits complete above its rule with sequential rows, a sample footer, and no contradictory claim. The computed calendar succeeded in the batch slot at attempt two; its slate edit preserves the plum today marker with slate weekends. Jars counts (11 of 22 ticks, 120 of 240 ring at 50%) carry both measure names in every size; ribbons sit at the halfway ring; letters and stretching done-states name subject and state in words; the book-fair edit adds "fair day" under the count with the open-book motif kept. Snapshot offsets (book fair 295 days, dentist 146) within one day of the reference calculation, inside the briefed tolerance.

## Warning analysis

No warnings to analyze: every record is warning-free and the sweep is clean. This is the first batch since cycle 26 with zero record warnings, and unlike cycles 27 and 28 the zero-warning tally is corroborated by blind scoring rather than hiding checker-invisible defects (the two known invisible classes, headline line-height cropping and mid-word title breaks, were specifically probed this cycle and did not recur).

## Palette audit

22 cycle 29 batch designs: warm-cream 5, warm-cream with rust 2 (apple crumble, beach kit; both warm subjects), cool-pale 10, other-pale 4, dark 3 (bicycle fund on dark navy by choice, book-fair pair on the requested deep burgundy). Explicit plum calendar and burgundy book fair rendered as specified. No unspecified cool subject landed in the cream-and-rust pairing.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: plum calendar with serif title and clean grid at both dates, book-fair countdown's gold open-book line on burgundy, island layered scene with lighthouse pillar, kitchen ledger with the intact 710. Minor flaws, none P0: generous whitespace below the calendar grid; the letters tile leaves "today" alone on its second line and the stretching tile wraps "15 / minutes" (both read intact, noted by scorers as composition only); uneven divider lengths in the Reykjavik rows; the dentist tile's small top bar is unexplained decoration; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 29 is a clean batch: 22 of 22 final-valid records, zero warnings, 22 of 22 blind PASS, zero verified P0 defects. It is clean batch 1 since the cycle 28 reset; one more consecutive clean batch would re-meet the stop bar, and the loop continues regardless per standing direction. Cycle 30 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 29 batch designs), `results.json`, prompts at `evals/runs/cycle-29/prompts.json`, renders under `out/c29/` plus the January calendar render under `out/c29-jan/`. No reruns were needed this cycle, and no parallel rendered review for this cycle was present at commit time.
