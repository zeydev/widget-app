# Cycle 30 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 57cdf41 (cycle 29 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-30/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (teal), amount-column total at small (workshop costs), done-state texts (jam jars, plank), hero temperature (Tallinn sleet), 28-tick row (scarves), five-day headline above its rule (Tallinn).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (20 first try; calendar and workshop costs after one repair each), zero generation warnings in every record, `variantObserved=max` on all 22, coordinator sweep clean. The computed calendar verifies at December and January renders with a white numeral readable inside the teal fill in both modes. Batch generation 381.3 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one claimed P0 defect, verified by the coordinator against the renders. No rejected claims.

1. **c30-budget-all-workshop, small (both modes):** the tracked header shares its row with the "This month" scope text and splits mid-word, reading "WORKSHO / P" on two lines. Amounts, the intact 570 total, and scope words were otherwise correct in every size, and medium and large passed. Fix: the split-column header rule now names a mid-word split as the same failed render as an ellipsis, with untracking or moving the scope words to the total line as the remedies. Focused rerun `c30-budget-all-workshop-r1` (zero warnings) puts "WORKSHOP COSTS" full-width on one line with "Total this month 570" carrying the scope, and blind-passed in every size.

Everything else held as generated, including the cycle 27 and 28 retests: totals intact on one line (workshop at medium and large, violin 515 of 1030), curry and pancakes titles intact at word boundaries, Tallinn headline complete above its rule with sequential sleet rows and no contradictory footer, calendar correct at both dates with its slate edit preserving the teal today marker, scarves counts (14 of 28 ticks, 45 of 90 ring, "Halfway on both" true) with both names in every size, kites halfway ring, jars and plank done-states in words, harvest edit adding "supper day" with the wheat motif kept. Snapshot offsets (harvest 289 days, vet 185) within tolerance.

## Warning analysis

No record warnings and a clean sweep, yet one defect shipped: the header split happens inside a wrapping frame whose estimate fits, the same checker-invisible family as cycle 28's mid-word title break, now in a tracked header. The prompt rule is extended; a checker lint for mid-word breaks remains open, as does Swift checker parity.

## Palette audit

22 cycle 30 batch designs: warm-cream 9, warm-cream with rust 6 (workshop costs, small library date, harvest countdown pair, bakery jobs, pancakes), cool-pale 9, other-pale 2, pale-neutral 2, dark 0. Five of the six rust pairings are warm subjects (wood workshop, harvest, bakery, pancakes, with the harvest pair explicitly gold); the exception is the small library date, a neutral subject that took a warm-cream ground with a brown accent. Warm-cream grounds rose this cycle (9 of 22 against 5 in cycle 29), a palette-reflex watch item recorded here though no scorer scored ground choice as a defect. Explicit teal calendar and harvest gold rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: teal calendar clean at both dates, harvest countdown's wheat-line motif on pale gold, canal layered scene with lock gates and lit inn, scarves ticks/ring separation in plum. Minor flaws, none P0: generous whitespace below the calendar grid and in the canal quote tile; the bakery jobs' side motif is generic bars rather than bakery imagery; the cycling week has no bicycle motif; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 30 as generated: 22 of 22 final-valid records, zero warnings, 21 of 22 blind PASS with one verified P0 defect (mid-word header split), fixed at the prompt layer and blind-passed on rerun. The clean streak therefore resets: cycle 29 was clean batch 1, cycle 30 does not extend it, and the stop bar is not re-met. Cycle 31 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 30 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-30/prompts.json` and `rerun-prompts.json`, renders under `out/c30/` plus the January calendar render under `out/c30-jan/`. No parallel rendered review for this cycle was present at commit time.
