# Cycle 27 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: c194fe3 (cycle 26 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-27/prompts.json`, ten categories with two each. Probes: computed current-month calendar reliability in the batch slot (crimson), done-state texts (library books, breathwork), hero temperature (Hamburg thunderstorm), 30-tick row (calligraphy strokes), split-column picnic kit header.

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (19 first try, 3 after repair: calendar at attempt two, watch fund at attempt two, slate edit at attempt two), zero generation warnings in every record, `variantObserved=max` on all 22. Batch generation 434.7 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 20 of 22 PASS with two claimed P0 defects, both verified by the coordinator against the renders. No rejected claims.

1. **c27-budget-all-bakery, small (both modes):** the total renders split as "69" over "5" beside "Total this month" instead of the intact numeral 695. The amount column was too narrow for the large total type at small. Medium and large were correct, the four amounts and the flour-largest claim true in every size. Fix: a prompt rule now budgets right-aligned amount columns for the widest numeral at its font size, narrow the label column first, and treats a total wrapping across two lines as a failed render. Focused rerun `c27-budget-all-bakery-r1` (first try, zero warnings) shows 695 intact on one line in every size and blind-passed.
2. **c27-cal-large-month, large-light:** the today numeral renders in ink black inside the filled crimson circle (measured about 3.4:1 against the fill, against about 6.2:1 for the intended light onAccent, which the dark palette used correctly). The existing prompt rule already required onAccent; the clause now says so explicitly for both palettes and names ink-on-fill as the failure. Focused rerun `c27-cal-large-month-r1` shows a white numeral readable in both modes, correct December grid and footer, and a correct January rollover render; its slate edit replay `c27-edit-cal-slate-r2` (the first replay returned incomplete JSON on all attempts) preserves the fix with slate weekends. Both blind-passed.

Everything else held as generated: Hamburg hero thunderstorm temperature clear of the header, five-day rows sequential with a footer claim matching the rows, fencing sessions named with rest days and no invented scores, books and breathwork done-states in words, strokes counts (15 of 30 ticks, 65 of 130 ring) with both measure names in every size, seeds halfway ring, picnic kit header complete, both long book titles untruncated, harbour edit adds "festival day" with the lighthouse motif kept. Snapshot offsets (harbour 191 days, window cleaner 113) within one day of the reference calculation, inside the briefed tolerance.

## Warning analysis

The batch records carry zero warnings, which is exactly how both defects escaped the checker this cycle: the overflow estimate allowed the amount frame to wrap the total instead of overflowing, and the contrast lint compares text against the ground, so ink text over a crimson sibling fill passed while the correct white numeral on the rerun now flags at 1.03:1 against the light ground. The rerun calendar also carries a title `text-overflow` flag that renders flatly false (the title fits one line in both modes and at January). Both rerun flags are the established checker false-positive classes, verified on renders; the batch-side misses are the same ground-comparison limitation in the other direction and are recorded here as a checker gap. Creates with zero warnings as generated: 20 of 20, but two of them hid verified defects the checker cannot see, so the warnings tally does not extend any clean streak.

## Palette audit

22 cycle 27 batch designs: warm-cream 3, warm-cream with rust 3 (bakery costs, chicken pie, pear tart; all warm food subjects), cool-pale 12, other-pale 7, dark 0. Explicit crimson calendar and harbour blue rendered as specified. No unspecified cool subject landed in the cream-and-rust pairing.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: reservoir layered scene with smooth bands and named days, Hamburg hero temperature, harbour countdown's lighthouse in harbour blue, bakery rerun's clean total row. Minor flaws, none P0: generous whitespace below the calendar grid in both December and January renders; unexplained pill bars along the bottom of the window-cleaner tile; abstract tartan blocks on the picnic kit; a low-contrast accent bar on the second book row; the storm row of the Hamburg forecast reuses a rain icon while its word label stays explicit; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 27 as generated: 22 of 22 final-valid records, zero record warnings, 20 of 22 blind PASS with two verified P0 defects (one fit class, one contrast class), both fixed at the prompt layer and blind-passed on focused reruns, so no clean streak extends. Calendar generation under the computed representation succeeded in the batch slot at attempt two; its reliability watch continues because the rerun needed three attempts and the edit replay failed once on incomplete JSON. Cycle 28 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 27 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-27/prompts.json`, `rerun-prompts.json`, and `rerun2-prompts.json`, renders under `out/c27/` plus January calendar renders under `out/c27-jan/` and `out/c27-calr1-jan/`. No parallel rendered review for this cycle was present at commit time.
