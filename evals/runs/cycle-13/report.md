# Cycle 13 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 12d514a (cycle 12, clean batch one).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-13/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the full event name.
The all-size budget prompt carries four named amounts and their total in
every size.

Scoring was blind. Four fresh subagents scored the 22 items in parallel
subsets (6, 6, 6, 4), each with only its item prompts, the light and dark
render paths at every claimed size, and the rubric: validity, fit, prompt
fidelity, size parity, visual quality, edit behavior, with a P0 defect
failing the item. The brief stated the date setup explicitly: renders use
the fixed December 10, 2026 context, generation ran December 11, 2026, and
a one-day header/sample-row offset with sequential rows is a snapshot
artifact, not a scored defect. Month-calendar criteria included the
weekday header aligned over its columns with December 1, 2026 on Tuesday.
Edit-item briefs described the actual base renders, checked by the
coordinator before scoring, correcting the cycle 12 subset D briefing
error. Subagents received no prior cycle results, defect history, fixes,
coordinator scores, or stop-bar expectations, and scored only. No P0 was
claimed, so no coordinator adjudication was required.

## Cycle 13 scores

Valid finals: 22 of 22 items (20 of 20 creates, 2 of 2 edits). First try:
18. After repair at attempt two: 3 (groceries all sizes, finishing books,
progress all week). After repair at attempt three: 1 (large month
calendar). Median total about 38 seconds, slowest item 126.1 seconds
(progress all week).

Fit: runtime records and the December 10 sweep show zero warnings on all
22 designs. Fit-clean creates: 20 of 20.

Blind verdicts: subset A (calendar pair, both countdowns, both habits)
6 PASS. Subset B (both budgets, both recipes, both training) 6 PASS.
Subset C (travel, reading, weather) 6 PASS. Subset D (quilt progress,
progress all week, both edits) 4 PASS. P0 defects claimed: none in any
subset. Scored outcome: 22 clean passes, zero verified P0 defects, zero
invalid finals, zero fit warnings.

Standing fixes held in this batch: the calendar weekday header renders
aligned over the columns with today readable inside its filled circle in
both the create and the sandstone edit; the dental check-up appointment
and winter book club meeting countdowns carry their full qualified event
names; both progress measures (chess puzzles, guitar chord changes)
appear by name in every size; the groceries largest-stop claim matches
the displayed 310 as the highest amount; the Oslo weather coldest-day
footer matches its rows; and the re-read qualifier stays attached to its
book. One-day countdown and weather offsets are snapshot artifacts under
the briefed date setup.

## Fixes landed in cycle 13

None. No verified defect required a change and no focused rerun was run.

## Stop bar status: met

Cycle 13 meets every element of the stop bar on its own: zero verified
P0 defects, 100 percent checker-valid finals (22 of 22), 20 of 20 creates
with zero fit warnings (target at least 18), and every output passing
blind visual quality. Cycle 12 met the same elements. Two consecutive
fresh batches are clean, so the QA loop stops here. Targets were not
lowered at any point in cycles 1 to 13.

Known follow-ups outside this loop's editable scope remain open and are
not hidden by the stop-bar result: Swift checker parity for the 0.62
serif advance factor (cycle 1) and for nested foreach item sampling
(cycle 9) sits in `Packages/`, which this loop was not permitted to edit.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 13 designs), `results.json`, prompts at
`evals/runs/cycle-13/prompts.json`, renders under `out/c13/`.
