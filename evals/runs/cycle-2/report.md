# Cycle 2 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 236425f (cycle 1).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-2/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Moods vary by prompt (quiet paper, playful rounded, dusky evening, cool blue).

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`. Checker sweep uses the same date.

Harness note: the first launch was killed at 120 seconds with 8 of 22 done.
No eval process was running after the kill, so the stale run lock was removed
by hand and the same command resumed from saved records (17 to run, 5 already
done at resume). Three superseded first-launch design files
(`c2-cal-small-bigdate`, `c2-habits-small-streak`, `c2-budget-small-savings`)
remain in the run folder and are not part of the scored set. The scored set is
the 22 ids in `cycle-2/prompts.json`. All records are single-writer clean under
the lock.

## Cycle 2 scores, original batch

Valid final designs: 20 of 22 items in the batch run (18 of 20 creates, both
edits). Checker sweep over every design file in the run folder: all valid,
zero fit warnings. Runtime records for valid designs also show zero warnings.
Fit-repair turn was spent on the large calendar, the bike savings bar, and the
all-size budget breakdown. All three repairs kept their composition this time.

Clean passes (19 items):

- `c2-cal-small-todaynum`: huge day numeral with weekday, complete.
- `c2-cal-large-month`: correct December grid in week rows, day 1 in the
  Tuesday column, today circled on 10, footer "Thursday, December 10" in
  agreement. The calendar grid construction guidance held.
- `c2-countdown-small-birthday`: complete header, clear confetti dot. Minor:
  the 60th is dropped from the label and the target date is invented.
- `c2-habits-medium-evening`: 0 of 4 with the four named items unchecked.
- `c2-habits-small-meditation`: done check with 12 day streak.
- `c2-budget-small-savingsgoal`: $640 of $1,000 with a proportional bar.
- `c2-budget-all-spending`: four amounts correct at all three sizes, composed
  differently per size, no dot-sized bars at small.
- `c2-recipe-large-sheetpan`: ingredients list with time and servings.
- `c2-recipe-small-soup`: complete name, time, and servings, decoration clear.
- `c2-training-medium-week`: Tue, Thu, Sat named with rests between, no
  invented distances. Minor: a small stray tick sits under Friday.
- `c2-training-small-run`: 5K with done check.
- `c2-travel-large-kyoto`: three days complete with a full footer.
- `c2-travel-medium-packing`: four items with a snow cue.
- `c2-reading-small-begin`: the full line renders in serif, centered.
- `c2-reading-medium-currently`: both titles and authors complete.
- `c2-weather-small-reykjavik`: sample temperature hero, wind cue clear.
- `c2-progress-small-focus`: 40 of 90 minutes with a ring just under half.
- `c2-edit-budget-calmer`: warmer ground at all sizes, percentages dropped,
  amounts and structure kept.
- `c2-edit-travel-dusk`: deep blue dusk ground, all three days kept.

Visual defect (1 item):

- `c2-countdown-medium-flight`: text is complete (118 days, Apr 8 2027), but
  the right half of the medium canvas is empty. The count, label, and date sit
  in the left half with no supporting block. Scored as a visual defect, below
  P0 because nothing truncates, collides, or clips.

Generation failures (2 items, no design produced):

- `c2-weather-large-week` and `c2-progress-all-day`: the model did not return
  a complete JSON object on either attempt. Both were the largest prompts in
  the batch, a five-day large weather layout and a three-size progress layout.

Fix landed in this cycle (pipeline layer, `ai/generate.ts`): the pipeline now
spends a third attempt only when no complete JSON object has been parsed yet.
A parsed design still gets exactly one repair. A new unit test covers two
unparseable outputs followed by a valid design. `npm test` is 261 of 261.

## Focused rerun of the 2 failed prompts

`evals/runs/cycle-2/rerun-prompts.json`, ids suffixed `-r1`, serial.
Both returned valid designs first try (48.4s and 163.8s), zero warnings in
records and in the sweep. The third-attempt path was not needed, so the fix is
unit-tested but not yet proven on real failures.

- `c2-weather-large-week-r1`: PASS. Today plus four day rows with sample
  temperatures and condition words. Minor note: the sample day labels are
  generation-date based, so they read one day ahead of the fixed render date.
- `c2-progress-all-day-r1`: PASS at all sizes. Steps ring near 70 percent and
  six of eight water ticks at small, medium, and large, composed per size.

Focused reruns do not count toward the batch score.

## Lessons carried into cycle 3

- Medium layouts still waste width. The flight countdown left the right half
  empty. The size composition guidance says the medium is not the small
  layout stretched, and this is the failure that remains.
- When a prompt gives no target date, the model invents one. Countdown prompts
  in cycle 3 should either give the date or ask for the count only.
- The largest prompts can fail to return complete JSON at all. The bounded
  third attempt for unparseable output is the pipeline answer. Watch whether
  cycle 3 still produces any.
- Calendar and fit fixes from cycle 1 held across this batch: no truncations,
  no collisions, no clipped footers, no collapsed grids in 20 rendered outputs.

## Stop bar status

Cycle 2 fails the stop bar on validity alone: 20 of 22 batch finals valid,
below the 100 percent target, with one additional visual defect. Zero P0
defects were found in rendered cycle 2 outputs. Two consecutive clean fresh
batches are still required. Cycle 3 is the next fresh batch and is the first
that can count as clean batch one. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 2 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-2/prompts.json` and `evals/runs/cycle-2/rerun-prompts.json`,
renders under `out/c2/`.
