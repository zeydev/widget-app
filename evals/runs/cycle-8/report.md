# Cycle 8 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 774fb6e (cycle 7).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-8/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the event named in text.

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`, while generation ran on 2026-12-11, so date-derived
counts and sample labels can differ by one day between generation and render.
Those snapshot effects are noted per item and are not scored defects.

## Cycle 8 scores, original batch

Valid finals: 21 of 22 items (20 of 20 creates, 1 of 2 edits). First try: 17.
After repair at attempt two: 3 (bike fund, scrambled eggs, bouldering week).
After repair at attempt three: 1 (large month calendar). Median total about
37 seconds. The slowest item, progress all week at 248.8s, includes one
eval-level retry after a transient provider error.

Highlight: `c8-cal-large-month` succeeded in batch at attempt three
(114.6s) with a correct week-row grid, today filled on 10, readable teal
weekends, and zero warnings. This is the first in-batch proof of the
cycle 7 compact encoding and fresh compact retry, on a calendar prompt
that produced no design at all in cycles 6 and 7.

Generation failure (1 item):

- `c8-edit-cal-warmer`: no complete JSON object at attempt two (49.6s).
  The base calendar design exists, so this is not a cascade. The first
  edit reply parsed but failed the checker, the repair reply truncated,
  and the loop ended generation because its retry guard keyed on
  ever-parsed state instead of latest-reply state.

P0 defect in one produced design:

- `c8-budget-all-bills`, medium layout: the total renders as "1,1..." at
  54pt in a half-width column beside the cost list. Small and large show
  1,135 correctly. The runtime record and the sweep both show zero
  warnings, so the checker missed this truncation. Cause analysis under
  Fixes below.

All other 20 produced designs pass visual scoring. Fit warnings at runtime:
zero on every valid item, including bills, which is why the truncation
needed a render to find. Minor notes: the ferry kit invents packed states
for its four named items, weather rows carry generation-date labels, and
countdown counts match the render date through bindings.

## Fixes landed in cycle 8

Pipeline (`ai/generate.ts`): an unparseable latest reply now restarts
fresh and compact at any attempt, including a truncated repair reply.
The one checker repair is tracked with a `checkerRepairSpent` flag
instead of an attempt-number check, so a fresh restart earns its own
single repair. The four-attempt loop bound and the one-fit-repair cap
are unchanged. Two new unit tests pin the truncated-repair recovery and
the fresh-restart repair.

Checker (`lang/checker.ts`): the `minimumScaleFactor` exemption inverted
its ratio. It compared `totalW / (lineLimit * availW)` against the scale
floor, which exceeds 1 whenever the line limit is exceeded, so any text
carrying a scale factor escaped the overflow warning entirely. The
required shrink is now `(lineLimit * availW) / totalW`, compared against
the floor. Two new tests cover shrinkable and unshrinkable text. Honest
limit: the corrected checker still estimates the bills hero fitting its
column (126pt available, required shrink 0.85 against a 0.6 floor), so
it does not catch this exact case. The prompt rule below carries it.

Prompt (`ai/prompts/system.md`, bundle rebuilt): the comma in a formatted
total counts as a character. A hero in a half-width split column is at
most 44 points for a four-digit total with a comma, or the comma is
dropped. `minimumScaleFactor` must not be treated as a rescue for
column-bound heroes.

`npm test` is 267 of 267.

## Focused rerun of the 2 failed items

`evals/runs/cycle-8/rerun-prompts.json`, ids suffixed `-r1`, serial, 167.8s.
The warmer edit keeps its original base (`c8-cal-large-month`).

- `c8-budget-all-bills-r1`: FIXED first try (61.5s). The medium layout is
  now a wide hero strip showing $1,135 in full, with all four amounts
  correct in every size and zero warnings.
- `c8-edit-cal-warmer-r1`: FIXED at attempt three (105.1s). Warmer brown
  weekend tone, teal today circle kept, footer in agreement, zero
  warnings.

Focused reruns do not count toward the batch score.

## Lessons carried into cycle 9

- Validity improved: every create produced a valid design. The remaining
  failure moved to an edit of the largest design, where a truncated
  repair reply previously ended generation.
- A checker exemption that can never fire hides a defect class. The
  inverted scale ratio silenced overflow warnings on exactly the hero
  numbers the prompt tells the model to protect with a scale factor.
- Rendered scoring remains load-bearing. The bills truncation was
  invisible to every automated signal in the record.

## Stop bar status

Cycle 8 fails the stop bar twice over: validity at 21 of 22 against the
100 percent target, and one P0 visual defect against the zero-P0 target.
Fit-clean creates meet the numeric threshold at 20 of 20 by checker
warnings, with the bills truncation scored here as the visual defect it
is. Clean-batch counter: 0. Cycle 9 is the next fresh batch and can
become clean batch one. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 8 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-8/prompts.json` and `evals/runs/cycle-8/rerun-prompts.json`,
renders under `out/c8/`.
