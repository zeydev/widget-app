# Cycle 26 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8f2a8eb (cycle 25 verification, committed by the parallel actor).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-26/prompts.json`, ten categories with two each. Probes: computed current-month calendar reliability in the batch slot (indigo), day-strip labels (archery), done-state texts (envelopes, core), hero temperature (Gothenburg), tick row at 18 (herb pots).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (19 first try, 3 after repair: calendar at attempt three, moorland at attempt two, slate edit at attempt three). Generation warnings only on the calendar pair (one `contrast-low` each). An early coordinator sweep also flagged each calendar title as `text-overflow`; a parallel checker refinement landed mid-cycle (included in this commit) resolves that flag, and the sweep now shows only the contrast warning on each calendar design. `variantObserved=max` on all 22 records. Batch generation 433.6 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS, no claimed P0 defects, nothing to verify or reject. Zero verified P0 defects.

The computed calendar succeeded in the batch slot this cycle after cycle 25's twelve-attempt struggle: December renders correct in both modes (1 under Tue, circled 10 under Thu, 31 under Thu, indigo weekends readable, fully bound footer), and the coordinator's January render rolls forward correctly (January 2027 title, circled 1 under Fri, 31 under Sun, bound footer consistent). The slate edit preserves the grid with today kept indigo. Other retests held: archery sessions and rest days named with no invented scores; envelopes and core done-states in words; Gothenburg hero hail temperature clear of the header; herbs counts (12 of 18 ticks, 100 of 200 at 50%) with both measure names in every size; florist scope and 835 total in every size with the roses-lead and 46% claims true (380 is the largest amount, 380/835 rounds to 46%); camping-day edit applied with the tent motif kept, its sentence-case event name in the base a welcome exception to the tracked-eyebrow house style. Snapshot offsets (camping 281 days, museum 68) within one day of the reference calculation, inside the briefed tolerance.

## Warning analysis

The calendar pair's remaining warning is the established checker false-positive class, verified on the renders: `contrast-low` compares the white today numeral against the ground rather than the indigo circle it sits on (readable in both modes). The sweep's earlier title `text-overflow` flags disappeared under the parallel checker's hstack label-width refinement (unframed one-line labels may take intrinsic widths when the row has room), included in this commit with its test; the suite passes at 282. Kept in the tally honestly: creates with zero fit warnings are 19 of 20 (the calendar create carries the contrast warning), above the 18 of 20 stop-bar threshold; the batch is not warnings-free solely because of the calendar pair.

## Palette audit

22 cycle 26 batch designs: warm-cream 3, warm-cream with rust 2 (library date on a warm cream ground, workshop jobs on warm wood tones; both warm subjects), cool-pale 10, other-pale 7, pale-neutral 2, dark 0. Explicit indigo calendar and forest-green camping countdown rendered as specified. No unspecified cool subject landed in the cream-and-rust pairing.

## Taste pass

Coordinator pass over the gallery. Strong: calendar with title-case weekday header and clean indigo weekends; moorland stones-and-path scene over smooth bands; camping countdown's full sentence-case event name under the count; herbs ticks horizontal at 18 in all sizes. Minor flaws, none P0: generous whitespace below the calendar grid in both December and January renders; the moorland standing stones are abstract vertical bars and the middle field is sparse (scorer C PASS); generic shells on the minimal countdown and recipe tiles where prompts asked for restraint; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 (two consecutive clean batches) and the loop continues per Zey's standing direction. Cycle 26 blind tally is 22 of 22 PASS with zero verified design P0 defects, generation 22 of 22 final-valid records, and fit-warning tally 19 of 20 creates warnings-free (the one exception is the verified contrast false positive on the calendar create). Calendar generation reliability improved this cycle (batch-slot success at attempt three, against cycle 25's twelve attempts across three rounds) but remains a watch item under the computed representation. Cycle 27 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 26 batch designs), `results.json`, prompts at `evals/runs/cycle-26/prompts.json`, renders under `out/c26/` plus the January calendar render under `out/c26-jan/`. No reruns were needed this cycle, and no parallel rendered review for this cycle was present at commit time.
