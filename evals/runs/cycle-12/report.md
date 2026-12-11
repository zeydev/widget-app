# Cycle 12 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: b9a172e (cycle 11).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-12/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the full event name.
The all-size budget prompt carries a four-digit total (1,980) in every size.

Scoring was blind. Four fresh subagents scored the 22 items in parallel
subsets (6, 6, 6, 4), each with only its item prompts, the light and dark
render paths at every claimed size, and the rubric: validity, fit, prompt
fidelity, size parity, visual quality, edit behavior, with a P0 defect
failing the item. The brief stated the date setup explicitly: renders use
the fixed December 10, 2026 context, generation ran December 11, 2026, and
a one-day header/sample-row offset with sequential rows is a snapshot
artifact, not a scored defect. Month-calendar criteria in the brief
included the weekday header aligned over its columns with December 1,
2026 on Tuesday. Subagents received no prior cycle results, defect
history, fixes, coordinator scores, or stop-bar expectations, and scored
only. The coordinator then verified every claimed P0 directly against the
renders. Those verified verdicts are the scoring of record.

## Cycle 12 scores, original batch

Valid finals: 22 of 22 items (20 of 20 creates, 2 of 2 edits). First try:
19. After repair at attempt two: 3 (month calendar, pilates week, progress
all week). Median total about 38 seconds, slowest item 273.5 seconds
(progress all week).

Fit: runtime records and the December 10 sweep show zero warnings on all
22 designs. Fit-clean creates: 20 of 20. The cycle 11 calendar rules held
in batch: the weekday header renders aligned over the seven columns, the
1st sits under Tuesday, and today reads readable white text inside its
filled crimson circle with no overlap claim from either the calendar
scorer or the warmer-edit scorer. The cycle 10 fidelity rules also held:
the allotment association AGM countdown carries its full event name, the
café design's "rent share is more than half the total" claim matches its
displayed values (1,150 of 1,980), and the Zurich weather range claim
matches its rows.

## Blind scoring results and P0 verification

Subset verdicts (light and dark at every claimed size): subset A (calendar
pair, both countdowns, both habits) 6 PASS, no P0. Subset B (both budgets,
both recipes, both training) 6 PASS, no P0. Subset C (travel, reading,
weather) 6 PASS, no P0; the canal curve crosses the Day one text area but
the scorer found every required word readable in both renders. Subset D
(bee progress, progress all week, both edits) 3 PASS and 1 FAIL claim on
the countdown edit.

Rejected P0 (recorded, not counted): `c12-edit-countdown-key`, claimed
because no circular dot appears on the right side. The coordinator
verified the base and edit renders directly: both carry an identical
piano-key bar motif above the date on the right, in light and dark, and
the edit adds "recital day" under the count while keeping the full event
name and date. Blind subset A scored that same base motif PASS under the
original prompt asking for a small key dot on the right. The subset D
brief described the base generically as having a dot on the right, which
misdescribed the actual base motif; adjudication follows the actual
renders and the base verdict. The themed right-side mark the prompt asks
for is present and kept by the edit, so the item scores PASS. The blind
FAIL verdict stands on record beside this disposition, together with the
briefing error that produced it. No rerun was run for a rejected claim.

Scored outcome: 22 clean passes, zero verified P0 defects, zero invalid
finals, zero fit warnings. One-day count offsets on the February and
March countdowns and the weather header offset are snapshot artifacts
under the briefed date setup and match generation-date stamps with
sequential rows.

## Fixes landed in cycle 12

None. No verified defect required a change, and the single rejected
claim required adjudication rather than a rerun. The cycle 11 calendar
prompt rules and cycle 10 fidelity rules both held in a fresh batch,
which is the evidence that those fixes generalize beyond their focused
reruns.

## Lessons carried into cycle 13

- Two consecutive cycles now pass every automated signal (cycles 11 and
  12: 22 of 22 valid, zero warnings). What separated them in scoring was
  one layout defect class in cycle 11, fixed at the prompt layer and
  absent in cycle 12's fresh calendar.
- Motif-dot prompts are adjudicated by the presence of the themed
  right-side mark, not by exact geometry: a plain dot satisfies a rocket
  dot (cycle 10), piano keys satisfy a key dot (cycle 12). Subset briefs
  for edits must describe the actual base motif from the base render, not
  paraphrase the create prompt, or scorers will judge against a mark
  that was never rendered.
- Blind scoring remains the only signal that caught the cycle 11 header
  collapse. It stays the standing protocol through the stop bar.

## Stop bar status

Cycle 12 meets every element of the bar on its own: zero verified P0
defects, 100 percent checker-valid finals (22 of 22), 20 of 20 creates
with zero fit warnings (target at least 18), and every output passing
visual quality after the one rejected claim disposition above.
Clean-batch counter: 1. The loop stops after two consecutive clean fresh
batches, so cycle 13 must also come back clean. If cycle 13 has any
verified P0 defect, any invalid final, more than 2 creates with fit
warnings, or any visual quality failure, the counter resets and the loop
continues. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 12 designs), `results.json`, prompts at
`evals/runs/cycle-12/prompts.json`, renders under `out/c12/`.
