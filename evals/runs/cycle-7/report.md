# Cycle 7 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 59045c1 (cycle 6).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-7/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the event named in text.

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`, while generation ran on 2026-12-11, so date-derived
counts and sample labels can differ by one day between generation and render.
Those snapshot effects are noted per item and are not scored defects.

## Cycle 7 scores, original batch

Valid finals: 20 of 22 items (19 of 20 creates, 1 of 2 edits). First try: 16.
After repair at attempt two: 4 (visa countdown, giving all sizes, progress
all week, graduation countdown edit). Median total about 37 seconds, slowest
valid item 121.0 seconds (progress all week).

Generation failures (2 items, no design produced):

- `c7-cal-large-month`: no complete JSON object on any of four attempts
  (101.3s, about 3176 output tokens on the last attempt record). The month
  grid remains the largest single-layout output in the batch.
- `c7-edit-cal-cooler`: failed at 0.0s because its base design
  (`c7-cal-large-month`) produced no design. A cascading harness failure,
  not a generation attempt.

Rendered outputs: all 20 produced designs pass visual scoring with zero P0
defects, zero warnings at runtime, and zero in the December 10 sweep.
Fit-clean creates against the batch target: 19 of 20, which meets the
numeric threshold once the invalid calendar is counted. Minor notes: the
graduation count of 183 days matches the generation date, and the five-day
weather rows carry generation-date labels (Dec 11 to 15) under the Dec 10
render header. Neither blocks prompt intent.

## Fix landed in cycle 7

Prompt (`ai/prompts/system.md`, bundle rebuilt): the output contract now
requires compact data-driven encoding, and the Calendars section mandates
one `foreach` over `data.weeks` with a nested `foreach` over the week's day
values, defining the cell once. The previous text allowed seven explicit
cells per row, which repeats the cell node 35 times and truncates before
the object closes.

Pipeline (`ai/generate.ts`): an unparseable reply now restarts from the
original request plus a compactness instruction, instead of quoting the
truncated text back as a previous design in a repair request. Quoting a
truncated output invites the model to repeat the same over-long form.
Parsed designs still get exactly one checker repair and at most one fit
repair. A new unit test proves the truncated text is not quoted back, and
the never-JSON and extra-attempt tests still pass. `npm test` is 263 of 263.

## Focused rerun of the 2 failed prompts

`evals/runs/cycle-7/rerun-prompts.json`, ids suffixed `-r1`, serial, 137.3s.
The edit item is rebased on the rerun calendar and runs after it.

- `c7-cal-large-month-r1`: FIXED at attempt three (108.8s). The final
  design is 3492 characters, against 6986 for the cycle 5 calendar, and
  renders a correct week-row grid with today filled on 10, readable plum
  weekends, and zero warnings.
- `c7-edit-cal-cooler-r1`: FIXED first try (27.3s). Slate weekend tone,
  plum today circle kept, zero warnings.

Focused reruns do not count toward the batch score.

## Lessons carried into cycle 8

- Validity remains the binding constraint, and the month grid is its main
  risk. Cycles 5 to 7 produced zero P0 defects in rendered outputs. What
  breaks clean batches is generation failure on the largest prompt.
- Output length is a validity input. The compact nested foreach encoding
  roughly halves calendar JSON size, and the fresh compact retry avoids
  re-quoting truncated text.
- An edit whose base fails fails for free at 0.0s. The calendar edit is
  kept in cycle 8 at the same difficulty, now with the compact encoding
  as the expected path.

## Stop bar status

Cycle 7 fails the stop bar on validity alone: 20 of 22 valid finals against
the 100 percent target. Fit-clean creates meet the numeric threshold at
19 of 20, and no rendered output carries a P0 or visual defect. Clean-batch
counter: 0. Cycle 8 is the next fresh batch and can become clean batch one.
Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 7 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-7/prompts.json` and `evals/runs/cycle-7/rerun-prompts.json`,
renders under `out/c7/`.
