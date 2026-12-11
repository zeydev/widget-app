# Cycle 9 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2a15581 (cycle 8).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-9/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the event named in text.
The all-size budget prompt carries a four-digit total (1,020) in every size.

Scoring was redone blind after this report was first committed. Four fresh
subagents scored the 22 items in parallel subsets (6, 6, 6, 4), each with
only its item prompts, the light and dark render paths at every claimed
size, and the rubric: validity, fit, prompt fidelity, size parity, visual
quality, edit behavior, with a P0 defect failing the item. They received no
prior cycle results, defect history, fixes, coordinator scores, or stop-bar
expectations, and scored only. The coordinator then verified every claimed
P0 directly against the renders. Those verified verdicts are the scoring of
record below; coordinator reads served as verification, not as scores.

Renders use the fixed 2026-12-10 context in `scripts/render-one.ts`, while
generation ran on 2026-12-11, so date-derived counts and sample labels can
differ by one day between generation and render. That generation/render
offset is the documented harness snapshot effect and is not scored. A
disagreement inside one render is scored on the sample rows themselves
being sequential and consistent, per the verification notes below.

## Cycle 9 scores, original batch

Valid finals: 21 of 22 items (19 of 20 creates, 2 of 2 edits). First try: 15.
After repair at attempt two: 5 (spending all sizes, pancakes, cycling week,
ridge hike, finishing books). After repair at attempt three: 1 (cooler
calendar edit). Median total about 37 seconds, slowest valid item 165.5
seconds (cooler calendar edit).

Generation failure (1 item):

- `c9-cal-large-month`: still fails the checker after one repair at
  attempt four (151.2s). The single error is `foreach-non-array` on the
  inner week loop: the design stores weeks as plain day-number arrays and
  iterates the inner loop over `item`. The design also carries two fit
  warnings (a low-contrast cell estimate and a header overflow estimate
  at 150pt). See Fixes below: rendered directly, this design draws a
  fully correct month grid, so the error is a checker false positive.

Rendered outputs, blind scored: 20 of 22 items pass outright. One further
item passes after P0 verification (weather, below). One item carries a
verified P0 (progress all week, small size). The calendar create passes
visual scoring but remains invalid on generation validity. The medium
spending total (1,020) fits its half-width column with no truncation, the
first in-batch evidence for the cycle 8 prompt rule. Fit warnings at
runtime: zero on every valid item. Fit-clean creates: 19 of 20, meeting
the numeric threshold. Minor notes: the cycling medium combines Wednesday
and Thursday rests and omits Monday, which precedes the first session. The
ridge hike invents distances around its two named days. Weather rows carry
generation-date labels under the render-date header (see verification).

## Blind scoring results and P0 verification

Subset verdicts (light and dark at every claimed size): subset A (calendar
small, calendar large, both countdowns, both habits) 6 PASS, no P0. Subset
B (both budgets, both recipes, both training) 6 PASS, no P0. Subset C
(travel, reading, weather small) 5 PASS; weather large FAIL with a claimed
P0. Subset D (swim, progress all week, both edits) swim and both edits
PASS; progress all week FAIL at small only, medium and large PASS.

Verified P0 (counted): `c9-progress-all-week` at small. Both small renders
show "6/7" over "sessions" with no visible word "yoga" anywhere, while
medium and large read "yoga sessions done". The prompt names yoga sessions
as the measure, so the small size loses required fidelity content its
sibling sizes carry. Coordinator re-read both small renders and confirmed
the absence directly. This is the one scored visual defect of the batch,
and it is a defect the coordinator's own earlier pass missed.

Rejected P0 (recorded, not counted): `c9-weather-large-five`, claimed
because the header reads "Thu, Dec 10" while the first row reads "Today
Dec 11". Coordinator verified both texts in both renders. Rejected under
the standing snapshot rule: the header is a date binding rendered at the
fixed December 10 context, and the sample rows were authored at generation
on December 11. The rows run sequentially December 11 to 15 with no
internal break. The one-day offset is the documented harness snapshot
effect, not a design defect. The blind FAIL verdict stands on record
beside this disposition.

`c9-cal-large-month` blind-scored PASS on its render (correct grid, today
filled on 10, readable weekends, footer in agreement). Its batch failure
is generation validity only, from the checker false positive fixed below.

Harness note: the cooler edit succeeded at attempt three even though its
base create was invalid, because the eval runner saved the parsed design
from the failed generation and the edit used it as its base. The edit
renders correctly (slate weekends, today filled, footer in agreement),
so it scores as a valid edit. The create still fails the batch.

## Fix landed in cycle 9

Lang (`lang/checker.ts`, `lang/expr.ts`, tests): the checker sampled a
nested foreach item as a data-shaped object. Against that sample, an
inner loop over `item` evaluated as a non-array and errored, while an
inner loop over `item.days` evaluated to undefined and passed by
accident. Every previously successful calendar used the object shape
only because the array shape was rejected. The scope now carries the
sampled outer item value (`itemValue`) into nested loops, so `item`
resolves to the actual first week array or object. Two new tests cover
array-of-arrays and week-object shapes. `npm test` is 269 of 269.

Verified directly: the failed cycle 9 calendar design now checks
`ok=true` with its two fit warnings remaining. The Swift checker in
`Packages/` carries the same sampling approach and its nested-shape
behavior is unverified; parity for this case is a follow-up outside the
editable scope, like the serif factor divergence from cycle 1.

## Focused rerun of the 1 failed prompt

`evals/runs/cycle-9/rerun-prompts.json`, id suffixed `-r1`, 129.7s.

- `c9-cal-large-month-r1`: FIXED at attempt two (129.0s). The design
  again uses plain week arrays (3611 characters) and now passes end to
  end: correct week-row grid, today filled on 10 in rust, readable rust
  weekends, footer in agreement, zero warnings at runtime and in the
  sweep.

No edit rerun was needed: the cooler edit already produced a valid
design in batch. Focused reruns do not count toward the batch score.

## Lessons carried into cycle 10

- Checker sampling fidelity is a validity input. When the checker's
  sample differs from the renderer's, valid designs burn their one
  repair against a phantom error and fail.
- The calendar's failure mode has moved through three layers in three
  cycles: prompt encoding length (cycle 7), pipeline retry state
  (cycle 8), and now checker sample semantics. Each fix is covered by a
  unit test at its own layer.
- An edit can recover a parsed-but-invalid base. Batch scoring still
  counts the base create as failed, correctly.
- Blind scoring caught a small-size fidelity loss (the missing "yoga"
  qualifier) that coordinator self-scoring had passed. Independent
  scorers without investment in the batch outcome apply size parity
  more strictly. Blind scoring is now the standing protocol.

## Stop bar status

Cycle 9 fails the stop bar on validity and on one verified P0 defect:
21 of 22 valid finals against the 100 percent target, and the small
progress layout losing its named measure. Fit-clean creates meet the
numeric threshold at 19 of 20. Clean-batch counter: 0. Cycle 10 is the
next fresh batch and can become clean batch one. Targets are not lowered
mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 9 designs plus `-r1` rerun), `results.json`, prompts at
`evals/runs/cycle-9/prompts.json` and `evals/runs/cycle-9/rerun-prompts.json`,
renders under `out/c9/`.
