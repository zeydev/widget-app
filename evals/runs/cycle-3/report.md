# Cycle 3 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a8d7272 (cycle 2).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-3/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state their target dates. Medium prompts ask for a hero on
one side and support on the other, after the cycle 2 medium width defect.

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`, while generation ran on 2026-12-11, so date-derived
counts can differ by one day between generation and render. Sample weather
day labels carry the generation date for the same reason. These are harness
snapshot effects, noted per item where they appear, not scored as defects.

## Cycle 3 scores, original batch

Valid finals: 22 of 22 items (20 of 20 creates, both edits). First try: 21.
After repair: 1 (swim medium). Median total about 37 seconds, slowest 95.6
seconds (subscriptions, all sizes). Checker sweep at the December 10 render
date: every design valid with zero fit warnings. Runtime records also show
zero warnings on all 22 items.

P0 fails (2):

- `c3-recipe-large-curry`: the footer clips at the bottom edge. "30 minutes"
  and "Serves two" render half cut. The checker reported nothing. The design
  stacks a title block, a subtitle, and six two-line ingredient rows over the
  footer on a 382pt canvas, and the total height passes the canvas in the
  renderer while passing the checker's text estimates.
- `c3-training-medium-swim`: the Monday drills and Wednesday endurance
  sessions never render as text. Only dots mark those days, and the hero says
  "Friday · today" as hardcoded text. Two named sessions are missing content
  and the weekday text disagrees with the render date.

Visual defect below P0 (1):

- `c3-cal-large-weekview`: dates and today column are correct, but seven
  empty vertical stems fill the lower half of the large canvas. The week
  reads as unfinished tracks instead of a calendar.

Clean passes (19 items): weekday small, anniversary medium (full width used
this time), exam small, garden habits medium, reading habit small, rent due
small, subscriptions at all sizes, tacos small, yoga small, Lisbon trams
large, day pack medium, haiku small, shelf large, Kyoto weather small, Lisbon
hours large, reading pages ring small, progress all day at all sizes, golden
hour travel edit, bolder budget edit. Minor notes: the anniversary and exam
counts read one day lower in render than at generation because both were
computed against the generation date, and the rent reminder is sparse on the
right half of the small tile. Neither blocks its prompt intent.

## Fix attempted and reverted in this cycle

A checker height lint was implemented first: a total-height estimate per
layout (stack children, frames, padding, foreach counts) warning past the
canvas height, wired into the fit-repair trigger. It was reverted before
commit for two measured reasons. It missed the curry overflow entirely, and
it false-warned on shipped examples that render correctly (estimates of
173pt to 245pt against the 170pt small canvas on designs that fit, and
1766pt on the correct cycle 2 calendar, from nested foreach counting). A lint
that warns on good designs and sleeps through the real defect costs repair
turns and trust. `lang/checker.ts` and `ai/generate.ts` carry no height lint
in this commit.

The fix that landed is prompt layer only (`ai/prompts/system.md`, rebuilt
bundle, `ai/prompts/repair.md`):

- Reserve the footer height before adding list rows on large. The guidance
  now counts a six two-line-row list with title block and footer against
  382pt and says to cap rows at four, drop the note line, or shrink the
  title, then recount before writing the footer.
- Every named item renders as text. Sessions, stops, books, and jobs named
  in a prompt each get a text node. A dot or bar can mark an item but never
  replaces its name. Weekday names and today markers come from bindings.
- The repair prompt now allows dropping a decorative row or reducing spacing
  inside the flagged stack as a fit repair, still without restructuring.

`npm test` is 261 of 261. The TS and Swift checker serif parity follow-up from
cycle 1 remains open and outside the editable scope.

## Focused rerun of the 2 P0 prompts

`evals/runs/cycle-3/rerun-prompts.json`, ids suffixed `-r1`, serial, 150.2s.
Both valid after one repair, zero warnings in records and in the sweep.

- `c3-recipe-large-curry-r1`: FIXED. Seven single-line ingredient rows, footer
  "30 minutes · Serves two" fully inside the canvas.
- `c3-training-medium-swim-r1`: FIXED. Mon Drills, Wed Endurance, and Fri
  Open water all render as text. Thu Rest carries TODAY from bindings and the
  date line reads Thu, Dec 10, in agreement with the render.

Focused reruns do not count toward the batch score.

## Lessons carried into cycle 4

- Total height is the remaining blind spot. The checker estimates text per
  line and width well, but nothing sums a whole stack reliably yet. The
  prompt now forces the arithmetic at write time, and the rerun shows the
  model can follow it.
- Fidelity failures now take the form of missing names, not truncations.
  Dots and bars that stand in for named items are the pattern to keep scoring
  hard.
- Vertical stems and other empty-track decorations pass every check and read
  as unfinished. Visual scoring stays manual for exactly this class.
- Validity and fit are now stable across two batches: 22 of 22 valid finals
  and 22 of 22 fit-clean in cycle 3, after 20 of 22 valid in cycle 2.

## Stop bar status

Cycle 3 fails the stop bar: 2 P0 defects, 1 visual defect, 19 clean passes.
Validity (22 of 22), fit-clean creates (20 of 20), and zero invalid finals
all pass. Two consecutive clean fresh batches are still required, and cycle 3
does not count as clean batch one. Cycle 4 is the next fresh batch. Targets
are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 3 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-3/prompts.json` and `evals/runs/cycle-3/rerun-prompts.json`,
renders under `out/c3/`.
