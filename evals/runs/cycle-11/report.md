# Cycle 11 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2eacc35 (cycle 10).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-11/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the full event name.
The all-size budget prompt carries a four-digit total (2,110) in every size.

Scoring was blind. Four fresh subagents scored the 22 items in parallel
subsets (6, 6, 6, 4), each with only its item prompts, the light and dark
render paths at every claimed size, and the rubric: validity, fit, prompt
fidelity, size parity, visual quality, edit behavior, with a P0 defect
failing the item. The brief stated the date setup explicitly: renders use
the fixed December 10, 2026 context, generation ran December 11, 2026, and
a one-day header/sample-row offset with sequential rows is a snapshot
artifact, not a scored defect. Subagents received no prior cycle results,
defect history, fixes, coordinator scores, or stop-bar expectations, and
scored only. The coordinator then verified every claimed P0 directly
against the renders. Those verified verdicts are the scoring of record.

## Cycle 11 scores, original batch

Valid finals: 22 of 22 items (20 of 20 creates, 2 of 2 edits). First try:
14. After repair at attempt two: 8 (garage tidy, month calendar, festival
fund, vinyasa, household all sizes, rowing week, finishing books, progress
all week). Median total about 38 seconds, slowest item 171.7 seconds
(progress all week).

Fit: runtime records and the December 10 sweep show zero warnings on all
22 designs. Fit-clean creates: 20 of 20, the strongest automated batch
since cycle 5. The cycle 10 prompt rules held in batch: the boiler annual
inspection and winter exhibition opening countdowns carry their full
qualified event names, the progress design names pottery classes and
Spanish words in every size, and the household design's "largest bill"
claim matches its highest displayed amount.

## Blind scoring results and P0 verification

Subset verdicts (light and dark at every claimed size): subset A (calendar
pair, both countdowns, both habits) 5 PASS, calendar FAIL with two defect
aspects. Subset B (both budgets, both recipes, both training) 6 PASS, no
P0. Subset C (travel, reading, weather) 6 PASS, no P0. Subset D (orchard
progress, progress all week, both edits) 3 PASS, cooler calendar edit FAIL
with the same two defect aspects as its base.

Verified P0s (counted, 2 items, one root cause):

- `c11-cal-large-month`: the weekday labels SUN through SAT render as a
  vertical stack down the left side with a large blank area beside them,
  not as a header row over the seven date columns. The filled today
  circle overlaps the "3" in the row above in light and dark, and in
  light mode the "10" inside the dark green circle is dark text on dark
  fill. The coordinator verified all three observations directly in both
  renders. The checker reported zero warnings on this design.
- `c11-edit-cal-cooler`: inherits the identical header stack, circle
  overlap, and low-contrast today number, while correctly applying the
  requested slate weekend tone. Coordinator verified in the light render.
  The edit applied its requested change; the output still carries the
  base layout defects, so the item fails visual scoring.

Scored outcome: 20 clean passes, 2 items failing on the same verified
layout defects, zero invalid finals, zero fit warnings.

## Fix landed in cycle 11

Prompt (`ai/prompts/system.md`, bundle rebuilt to 96573 characters): two
calendar rules. The weekday header is one seven-cell `hstack` row at the
same fixed width and pitch as the day cells, never a vertical stack or a
list apart from the grid. The today circle fits inside its cell frame
(diameter at most the cell height, about 36 points in a 40 point row),
week-row spacing keeps circles clear of adjacent rows, and the day number
on the filled circle uses the light `onAccent` color. `npm test` is 269
of 269. No pipeline or checker change was needed; the checker has no
layout-geometry estimate for header pitch or circle overlap, which is
why blind rendered scoring is load-bearing for this class.

## Focused rerun of the 2 failed items

`evals/runs/cycle-11/rerun-prompts.json`, ids suffixed `-r1`, serial,
133.2s. The cooler edit is rebased on the rerun calendar and runs after
it. Each rerun render was blind-scored by a fresh single-item scorer
under the same rubric and date setup, including header alignment and
circle fit.

- `c11-cal-large-month-r1`: FIXED at attempt three (107.2s). Blind PASS:
  single-letter weekday header aligned over the seven columns, 1st in the
  Tuesday column, today in a filled forest circle with readable white
  text, readable weekend tone, footer in agreement, zero warnings.
- `c11-edit-cal-cooler-r1`: FIXED first try (24.7s). Blind PASS: header
  aligned, slate weekends readable, today kept filled in forest green
  with readable text, zero warnings.

Focused reruns do not count toward the batch score.

## Lessons carried into cycle 12

- The cycle 10 fidelity rules generalize: full qualified names and
  verified comparative claims held across all 22 items with no blind
  claim in those classes.
- Calendar layout geometry is the remaining checker-blind class. Header
  collapse and circle overflow both pass every automated signal. The
  prompt now pins header pitch and circle bounds explicitly, and the
  rerun shows the model following both.
- An edit faithfully preserves base layout defects while applying its
  requested change. Scoring the edit output, not the edit intent, is
  what catches the inheritance.

## Stop bar status

Cycle 11 fails the stop bar on exactly one element: zero-P0. Validity is
22 of 22 against the 100 percent target and fit-clean creates are 20 of
20 against the at-least-18 target, but two items carry verified P0
defects from one layout root cause. Clean-batch counter: 0. Cycle 12 is
the next fresh batch and can become clean batch one. Targets are not
lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 11 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-11/prompts.json` and `evals/runs/cycle-11/rerun-prompts.json`,
renders under `out/c11/`.
