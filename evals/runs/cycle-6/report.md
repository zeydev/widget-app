# Cycle 6 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: b02c091 (cycle 5).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-6/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the event named in text.

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`, while generation ran on 2026-12-11, so date-derived
counts and sample labels can differ by one day between generation and render.
Those snapshot effects are noted per item and are not scored defects.

## Cycle 6 scores, original batch

Valid finals: 19 of 22 items (18 of 20 creates, 1 of 2 edits). First try: 17.
After repair at attempt two: 2 (progress all week, countdown marathon edit).
Median total about 38 seconds, slowest valid item 134.2 seconds (progress
all week).

Generation failures (3 items, no design produced):

- `c6-cal-large-month`: no complete JSON object on any of three attempts
  (94.7s, about 3063 output tokens on the last attempt record). The month
  grid is the largest single-layout output in the batch.
- `c6-habits-medium-balcony`: no complete JSON object on any of three
  attempts (44.3s total, about 633 output tokens). Short truncated outputs,
  no parseable design.
- `c6-edit-cal-warmer`: failed at 0.0s because its base design
  (`c6-cal-large-month`) produced no design. A cascading harness failure,
  not a generation attempt.

Rendered outputs: all 19 produced designs pass visual scoring with zero P0
defects, zero fit warnings at runtime, and zero in the December 10 sweep.
Fit-clean creates among valid designs: 18 of 18, which is 18 of 20 against
the batch target once the two invalid creates are counted. Minor notes: the
marathon medium displays Apr 18, 2027 against a prompt date of April 19
while its count of 129 days matches April 19 at the generation date, and
the four-day weather rows carry generation-date labels under a render-date
header. Neither blocks prompt intent.

## Fix landed in cycle 6

Pipeline (`ai/generate.ts`): the attempt loop now runs to four attempts, and
the extra attempts are spent only while no complete JSON object has been
parsed yet. A parsed design still gets exactly one checker repair and at
most one fit repair, so the cap change cannot extend repair chains on
parseable output. The never-JSON unit test now expects four attempts.
`npm test` is 262 of 262.

## Focused rerun of the 3 failed prompts

`evals/runs/cycle-6/rerun-prompts.json`, ids suffixed `-r1`, serial, 145.5s.
The edit item is rebased on the rerun calendar and runs after it.

- `c6-cal-large-month-r1`: FIXED first try (89.0s). Correct week-row grid,
  today filled on 10, footer in agreement, zero warnings.
- `c6-habits-medium-balcony-r1`: FIXED first try (29.1s). All three jobs
  named in text at 0 of 3.
- `c6-edit-cal-warmer-r1`: FIXED first try (25.7s). Warmer brown weekend
  tone, today circle kept, zero warnings.

All three succeeded on attempt one, so the raised cap was not exercised by
the rerun. The failures look stochastic (truncated streams) rather than
systematic, and the cap raise is a bounded cost hedge: at most one extra
generation when nothing has parsed. Focused reruns do not count toward the
batch score.

## Lessons carried into cycle 7

- Validity is now the binding constraint. Cycles 5 and 6 produced zero P0
  defects in rendered outputs. What breaks clean batches is generation
  failure on the largest prompts (month grids, all-size layouts) and the
  occasional short truncation on a medium.
- An edit whose base fails fails for free at 0.0s. Batch design should keep
  edit bases on prompts that are not the largest single-layout risk, or
  accept the cascade as scored.
- The attempt-two fit repair from cycle 4 and the attempt-four unparseable
  cap from this cycle together bound every failure mode except a model that
  returns nothing parseable four times running.

## Stop bar status

Cycle 6 fails the stop bar on validity alone: 19 of 22 valid finals against
the 100 percent target. Fit-clean creates meet the numeric threshold at
18 of 20, and no rendered output carries a P0 or visual defect. Because the
two consecutive clean batches must be consecutive fresh batches, cycle 5 no
longer counts. Clean-batch counter: 0. Cycle 7 is the next fresh batch and
can become clean batch one. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 6 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-6/prompts.json` and `evals/runs/cycle-6/rerun-prompts.json`,
renders under `out/c6/`.
