# Reference-pattern cycle 5 QA report, Sill widget generation pipeline

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 98e5d1d (cycle 4). This cycle is one focused improvement: sample-data honesty for facts the DSL cannot bind.

## The one improvement

Add one rule to `ai/prompts/system.md`: bind `countdown` only to a date or time the request actually supplies. For a today-event fact the DSL cannot bind (sunset or sunrise time, tide times), never invent a countdown target date; render the invented duration as literal sample text (hero duration, label, stated clock time with a Sample label, mutually consistent). Supplied future dates (trips, deadlines, birthdays) still use the countdown binding. Prompt bundle rebuilt; suite green at 292 tests.

## Batch and generation

Same 24 prompts (`evals/runs/ref-cycle5/prompts.json`). Generation via T3 delegates on `ember-go/muse-ember-1.1-free#max` (native subagent spawns were returning a provider training-data error; delegates on the same mandated model completed every item, with two relaunches for delegates that ended without writing). No checker repairs. Result: 24 of 24 checker-valid finals. Fit warnings: 2 (`text-overflow` estimates on `ref-f3-groceries` and `ref-f5-bicycle-fund` lines). Total warnings 2; 22 of 24 items warning-free.

## Blind scoring

Four fresh subagents via T3 delegates, same protocol (prompts, sheets, checker rows, catalog entries, Borrow lines; no rationale, batch label, or prior scores).

Score: 20 of 24 PASS (83%), equal to the best (cycles 1 and 3). Pattern-match: 24 of 24, the best yet (cycles 1-3: 23/24, cycle 4: 22/24). Checker 100 percent valid; fit warnings 2 against the at-most-1 target-bar line. Against the best-score bar (20/24 PASS) cycle 5 is flat on PASS and ahead on pattern-match, so it does not count as improvement over the best under the strict reading; the plateau counter stands at four cycles (2, 3, 4, 5) without exceeding 20/24 PASS.

Target item result: `ref-f1-sunset-countdown` PASSes for the first time in six batches. The literal sample duration hero ("2h 14m until sunset today", sun glyph clear at the edge, "At 5:42 PM - Sample" footer) removes the invented-target failure modes of cycles 0-4 (dome overlap, negative duration, passed-state hero, ellipsised header).

Remaining failures, all pattern-correct (pattern-match yes on every item):

- `ref-f4-commute`: large layout headers and bottom lines sliced at the tile edges in both modes (checker-clean false negative).
- `ref-f5-budget-pace`: even pace at Dec 13 against a 1,550 monthly total is 600-650, not the printed 500 planned-to-date, so the under-plan verdict is wrong. Pace literals still depend on invented totals and the ambient batch date.
- `ref-f5-journal-dots`: a "through Dec 13" footer over a grid ending Dec 10; the streak claim is stale as rendered. Same ambient-date drift as cycle 4 (generator subagents write the real calendar date into designs while the request dump states the eval date).
- `ref-f8-next-task`: the second line is sliced/overlapped by the first in both modes (checker-clean false negative).

Scene items: harbour, garden, and coast-time all PASS under this reviewer, the first batch in which all three scenes pass together.

## Warning analysis

Two fit warnings (overflow estimates on groceries and bicycle-fund lines). Commute's sliced edges and next-task's sliced line are checker false negatives; budget-pace and journal-dots arithmetic/date failures are also checker-clean.

## Status and next step

Cycle 5: 20/24 PASS (equal best), 24/24 pattern-match (best), 24/24 checker-valid, 2 fit warnings. The loop does not stop on the plateau rule here: per owner direction from the side chat, priorities now reorder to hard gates first, variety second, pattern-match third, and cycle 6 runs a held-out variety experiment (12 new subjects, cycle 5 prompt as held-out baseline, then a mutation teach with a variety score added to blind review). Ship criterion and revert path are recorded in the cycle 6 report. Artifacts: prompts at `evals/runs/ref-cycle5/prompts.json`, this report, `summary.md` here; renders under `out/ref-cycle5-sheets/`; raw results and designs local and gitignored under `evals/runs/ref-cycle5-raw/`.
