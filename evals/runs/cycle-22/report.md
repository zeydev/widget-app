# Cycle 22 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: d1a273a (cycle 21).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-22/prompts.json`, ten categories with two each. Regression probes for cycles 19 to 21 fixes: calendar weekday count-back and literal month title in the batch slot itself (navy), day-strip labels (swimming), done-state texts (photos, meditation), hero temperature (Stockholm), tick row at 16 with both measure names in every size (chess puzzles).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (19 first try, 3 after repair at attempt two: calendar, iced tea, puzzles). Zero warnings in every record and in the checker sweep. `variantObserved=max` on all 22 records. Batch generation 387.8 seconds, the shortest full batch since cycle 14.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS, no claimed P0 defects, nothing to verify or reject. Zero verified P0 defects.

Cycle 21's count-back held on the first batch attempt: the calendar scores PASS with day 1 under TUE, the circled 10 under THU, and 31 under THU; the coordinator verified the structure independently (first `data.weeks` row is two blanks then 1 to 5, last row ends 31 then blanks, today condition carries the month/year guard, only date binding in the design is the footer day number beside the literal month). The slate edit preserved the aligned grid. Other retests held: swimming sessions named with rest days and no invented times; photos and meditation done-states in words; Stockholm hero temperature; puzzles counts (9 of 16, 45 of 90, 56% and 50% claims true) with both measure names in every size; bookshop scope and 2,280 total in every size with the "rent is the largest cost" claim true (1,200 is the largest amount); regatta-day edit applied with the sail motif kept. Snapshot offsets (regatta 156 days, visa 271, the December 10 header against December 12 sample rows) noted under the briefed two-day tolerance. The coastal item's lowest band is low-contrast against the dark background in dark mode but obscures no content (scorer note, taste item below).

## Parallel review and the remaining rollover residual

A parallel rendered review of this batch is at `evals/runs/cycle-22/rendered-review.md`; it is not the scoring of record. It passes the batch on its automated checks and fails its rollover gate on two items, both verified structurally by the coordinator:

- The calendar footer ("31 days · Today · December {{date.day}}") is not month-gated, so at a January 1 render it reads "31 days · Today · December 1" over the December grid with no circle. The grid, title, and today marker are correct at every date; only the word Today goes stale outside December.
- The Stockholm sample forecast rows stay fixed at December 12 to 16 as the clock advances. Same open sample-data class as cycles 18 to 21; the language has no date arithmetic for future rows and the design labels its footer as sample data.

## Fix landed

One prompt sentence in the Calendars section of `ai/prompts/system.md` (bundle rebuilt, tests 279 green): any footer text that says Today is gated by the same month and year condition as the today circle, with a plain literal month footer outside the grid's month. Cycle 23's calendar is the probe; no rerun was needed because no scored render at the fixed December context shows the defect.

## Palette audit

22 cycle 22 batch designs: warm-cream 2, warm-cream with rust 2 (studio jobs on a warm canvas-toned ground, lentil soup), cool-pale 13, other-pale 2, pale-neutral 1, dark 4 (deep-navy regatta countdown and its edit, harbour quote on dark navy, iced tea on dark green). Explicit deep navy for the regatta rendered dark navy as specified, and the calendar's navy today circle is navy in light mode this cycle. No unspecified cool subject landed in the cream-and-rust pairing.

## Taste pass

Coordinator pass over the gallery. Strong: calendar with a true navy circle and white 10; regatta sailboat motif on deep navy; coastal bands smooth in both modes; Stockholm hero temperature with its wind cue; puzzles recomposed per size with the ticks horizontal at 16. Minor flaws, none P0: generous empty space below the calendar grid and a duplicated "31 days" (header corner and footer); the coastal dark band's low contrast in dark mode; three unexplained decorative rectangles at the studio tile's bottom left (scorer A note); the ski kit's generic snow mound with no ski drawing; tracked eyebrow headers persist as house convention.

## Status

Cycle 22 is clean batch 1 toward the stop bar under the scoring of record: 22 of 22 final-valid and warnings-free, 22 of 22 blind PASS, zero verified P0 defects. Cycle 21 reset the streak, so one more consecutive clean batch is required; cycle 23 launches after this commit with the month-gated Today footer as a built-in calendar probe. The parallel rollover gate remains open only on sample-data staleness (tracked since cycle 18) and the calendar Today footer now prompt-fixed. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 22 batch designs), `results.json`, prompts at `evals/runs/cycle-22/prompts.json`, parallel review at `evals/runs/cycle-22/rendered-review.md`, renders under `out/c22/`. No reruns were needed this cycle.
