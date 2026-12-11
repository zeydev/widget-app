# Cycle 4 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: dab9afc (cycle 3).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-4/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates. Large list prompts stay inside the
footer reserve added in cycle 3.

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Renders use the fixed 2026-12-10 context in
`scripts/render-one.ts`, while generation ran on 2026-12-11, so date-derived
counts and sample weather labels can differ by one day between generation and
render. Those snapshot effects are noted per item and are not scored defects.

## Cycle 4 scores, original batch

Valid finals: 22 of 22 items. First try: 14. After repair: 8. Median total
about 38 seconds, slowest 155.5 seconds (weekly spending, all sizes).

P0 fails (2):

- `c4-countdown-small-train`: a bare "39" with no label, no unit word, and no
  date. The prompt asked for days until the train trip on January 19, 2027.
  The count is right for the generation date and the event is never named.
- `c4-travel-medium-pack`: vertical overflow at both edges. The header clips
  at the top and the footer clips at the bottom on the 170pt medium canvas.
  Four spaced rows plus header and footer pass the height in the renderer
  while passing every checker estimate.

Fit defects (2 items, grids correct):

- `c4-cal-large-month`: the December grid is correct in week rows with today
  circled on 10 and weekend numbers in clay red. The checker reports 5
  contrast-low warnings on the clay weekend numbers at cell size and 1
  text-overflow estimate on the header. Attempt one spent its repair on
  checker errors, so no turn remained for the fit warnings. The quieter
  calendar edit inherits the same 6 warnings while meeting its visual intent
  (weekend color dropped, today still circled).

Clean passes (18 items): monthday small, moving day medium (full width,
date and boxes on the right), garden and kitchen habit lists, plant and walk
and yoga tiles, rent and phone bill smalls, weekly spending at all sizes,
Sunday sauce large with the footer inside, fennel salad small, climbing
medium with every session named in text, alpine train large, cabin pack
names present (see P0 above for its clipping), both reading items, Kyoto and
Oslo weather smalls, Lisbon hours and three-days large, pages ring, code
ticks, progress all week at all sizes, winter travel edit. Minor notes:
counts computed at generation read one day off at the render date, the
three-day weather rows carry generation-date labels under a render-date
header, and the alpine train design invents a departure countdown frame
around the two named days. None of these block prompt intent.

Fit-clean creates: 19 of 20 (only the large calendar carries warnings).
Clean creates with no defect of any class: 17 of 20.

## Fixes landed in cycle 4

1. Pipeline (`ai/generate.ts`): the single fit repair per generation may now
   land on attempt two when attempt one was spent repairing checker errors.
   Before this change, a design that needed an error repair and then came
   back valid with fit warnings returned those warnings untouched, which is
   exactly the calendar outcome above. One fit repair per generation is
   still the cap, and the third attempt for unparseable output is unchanged.
   New unit test: invalid design, then warned design, then clean design
   returns ok at attempt three with two repair events.
2. Prompt (`ai/prompts/system.md`): a countdown renders three texts (count,
   unit word, event name or date), never a bare number. Medium height gets a
   worked count against 170pt (padding, header, rows at size times 1.3 plus
   spacing, footer) with the instruction to tighten spacing or type instead
   of clipping at either edge.
3. Prompt bundle rebuilt with `npm run build-prompts`.

`npm test` is 262 of 262. The Swift checker serif parity follow-up from
cycle 1 remains open outside the editable scope.

## Focused rerun of the 3 defective prompts

`evals/runs/cycle-4/rerun-prompts.json`, ids suffixed `-r1`, serial, 159.7s.

- `c4-countdown-small-train-r1`: FIXED first try. Header, count, unit, and
  date all render.
- `c4-travel-medium-pack-r1`: FIXED first try. Two-by-two item grid, header
  and footer fully inside the medium canvas.
- `c4-cal-large-month-r1`: NO DESIGN. The model did not return a complete
  JSON object on any of the three attempts (105.7s total). The month grid is
  the largest single-layout output in the batch, and the attempt-two fit
  repair path was never exercised because nothing parsed. The pipeline fix
  is unit-tested but still unproven on a real calendar. The original
  calendar design stands as scored, fit warnings included.

Focused reruns do not count toward the batch score.

## Lessons carried into cycle 5

- Bare numbers are the new truncation. A countdown with no event text passes
  every checker rule and fails the prompt. The three-text rule targets it
  directly, and the rerun shows the model follows it.
- Medium height clips at both edges when rows are spaced for large. The
  worked 170pt count is now in the prompt beside the large one.
- Month grids sit at the edge of what the model returns in one JSON object.
  Two of the last three calendar attempts produced either very large outputs
  or none. Cycle 5 keeps one month grid prompt and watches for the same
  failure.
- Weekend accent numbers at cell size need the darkened accent shade. The
  checker flags them reliably, and the pipeline can now spend a fit turn on
  them even after an error repair.

## Stop bar status

Cycle 4 fails the stop bar: 2 P0 defects, 1 fit-defective create, 18 clean
items of 22. Validity (22 of 22 valid finals) and fit-clean creates (19 of
20, above the 18 target) pass. Two consecutive clean fresh batches are still
required, and the clean-batch counter stays at zero. Cycle 5 is the next
fresh batch. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 4 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-4/prompts.json` and `evals/runs/cycle-4/rerun-prompts.json`,
renders under `out/c4/`.
