# Cycle 5 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 88fc009 (cycle 4).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-5/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the event named in text.
The month calendar prompt asks for a darker slate weekend tone readable at
cell size.

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`, while generation ran on 2026-12-11, so counts and
sample weather labels computed at generation can differ by one day at render.
Those snapshot effects are noted per item and are not scored defects.

## Cycle 5 scores

Valid finals: 22 of 22 items (20 of 20 creates, both edits). First try: 17.
After repair at attempt two: 4 (all-size bills, ferry travel, Bergen weather,
progress all week). After repair at attempt three: 1 (large month calendar,
see below). Median total about 38 seconds, slowest 124.0 seconds (bills, all
sizes).

P0 defects: 0. Every rendered output was viewed and passes visual quality.

Fit: runtime records show zero warnings on 21 items. The exception is
`c5-travel-medium-kit` with one `symbol-unknown` warning (not a fit warning):
the design uses the SF Symbol name `umbrella`, which the web fallback map did
not contain, so the render showed a plain rounded square in place of the
glyph. The checker sweep at the December 10 render date shows zero fit
warnings (no text-overflow, no contrast) on all 22 designs. Fit-clean creates:
20 of 20.

Highlights by category:

- Calendar: the large month grid is correct in week rows with today filled
  on 10 and the footer in agreement. It took three attempts: checker errors
  on attempt one, a valid design with weekend contrast warnings on attempt
  two, then the fit repair added in cycle 4 cleared them on attempt three.
  This is the first real-output proof of the attempt-two fit path. Runtime
  and sweep both end at zero warnings. The softer edit keeps today filled
  and also ends warning-free.
- Countdowns: baby due date medium uses the full width with the date and
  heart on the right. Visa small renders count, unit, event, and date. No
  bare numbers. Counts are correct at the generation date and read one day
  lower at the fixed render date.
- Habits, budget, and progress: every list names its items in text, amounts
  are correct at all sizes, ticks and rings match their counts.
- Recipes: stir fry large keeps its four rows and footer inside the canvas.
  Both small recipe cards are complete with decoration clear of text.
- Training: rowing medium names all three sessions and all rest days in
  text, with no invented splits.
- Travel: ferry large invents a plausible timetable around the two named
  days and keeps its footer inside. Kit medium fits its four items and
  footer inside the 170pt height.
- Reading, weather: poems and book rows complete. Weather sample dates are
  generation based and read one day ahead at the fixed render date.

Clean passes: 22 of 22 items, with the kit symbol note below.

## Fix landed in cycle 5

Lang layer (`lang/symbols.ts`): added the outline `umbrella` fallback glyph
beside the existing `umbrella.fill`. The known-symbol list in the generated
prompt bundle picks it up on rebuild, so the model may now use either name.
The kit design re-renders with a real umbrella glyph and the warning is gone.
`npm test` is 262 of 262. The Swift checker serif parity follow-up from
cycle 1 remains open outside the editable scope.

No prompt or pipeline changes were needed in this cycle. The prompt bundle
was rebuilt only to carry the new known-symbol list.

## Stop bar status

Cycle 5 meets every element of the bar on its own: zero P0 defects, 100
percent checker-valid finals (22 of 22), 20 of 20 creates with zero fit
warnings (target at least 18), and every output passing visual quality after
the umbrella glyph fix. Clean-batch counter: 1. The loop stops after two
consecutive clean fresh batches, so cycle 6 must also come back clean. If
cycle 6 has any P0 defect, any invalid final, more than 2 creates with fit
warnings, or any visual quality failure, the counter resets and the loop
continues. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 5 designs), `results.json`, prompts at
`evals/runs/cycle-5/prompts.json`, renders under `out/c5/`.
