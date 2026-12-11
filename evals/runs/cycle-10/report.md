# Cycle 10 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: b1ef304 (cycle 9 blind amendment).
Generator: `ember-go/muse-ember-1.1-free#max`. Every scored record shows
`variantRequested=max` and `variantObserved=max`.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-10/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Countdown prompts state target dates and require the event named in text.
The all-size budget prompt carries a four-digit total (2,260) in every size.

Scoring was blind. Four fresh subagents scored the 22 items in parallel
subsets (6, 6, 6, 4), each with only its item prompts, the light and dark
render paths at every claimed size, and the rubric: validity, fit, prompt
fidelity, size parity, visual quality, edit behavior, with a P0 defect
failing the item. The brief stated the date setup explicitly: renders use
the fixed December 10, 2026 context in `scripts/render-one.ts`, generation
ran December 11, 2026, and a one-day disagreement between a binding-rendered
header and generation-stamped sequential sample rows is a snapshot artifact,
not a scored defect. Subagents received no prior cycle results, defect
history, fixes, coordinator scores, or stop-bar expectations, and scored
only. The coordinator then verified every claimed P0 directly against the
renders. Those verified verdicts are the scoring of record below.

## Cycle 10 scores, original batch

Valid finals: 22 of 22 items (20 of 20 creates, 2 of 2 edits). This is the
first batch with no generation failure since cycle 5. First try: 16. After
repair at attempt two: 5 (bench reset, course fund, electricity all sizes,
lakes travel, warmer calendar edit). After repair at attempt three: 1
(large month calendar). Median total about 38 seconds, slowest item
108.3 seconds (electricity all sizes).

Fit: runtime records show zero warnings on 21 items. The exception is
`c10-cal-large-month` with one `contrast-low` estimate (1.07:1) on a cell
node, the same path signature as cycle 9. The December 10 sweep agrees.
Blind scoring passes that cell as legible in both renders, so the warning
counts against the fit budget only. Fit-clean creates: 19 of 20, meeting
the numeric threshold (target at least 18).

## Blind scoring results and P0 verification

Subset verdicts (light and dark at every claimed size): subset A (calendar
pair, both countdowns, both habits) 4 PASS, 2 FAIL claims. Subset B (both
budgets, both recipes, both training) 6 PASS, no P0. Subset C (travel,
reading, weather) 5 PASS, 1 FAIL claim. Subset D (swim progress, progress
all week, both edits) 4 PASS, no P0. The electricity total renders in full
at every size, continuing the cycle 8 prompt rule's in-batch record.

Verified P0s (counted, 2 items):

- `c10-weather-large-five`: the footer reads "Wrap up warm. Coldest day is
  Monday." while its own rows show Sunday at 1° and Monday at 2°. The
  coordinator verified both texts in light and dark. A superlative claim
  contradicted by the values displayed in the same design is a prompt
  fidelity defect. It is not a snapshot artifact: the rows are sequential
  and the claim is wrong on the design's own numbers.
- `c10-countdown-small-renewal`: the header reads "LIBRARY CARD" and the
  word "renewal" appears nowhere, in light and dark. The prompt's named
  event is "library card renewal". Dropping the qualifier renames the
  event, the same class as cycle 9's verified small-size "yoga" loss.
  Coordinator verified in both renders.

Rejected P0 (recorded, not counted): `c10-countdown-medium-launch`, claimed
because the right-side element is a plain circle with no rocket shape or
text. The coordinator verified a visible violet dot on the right in both
renders. The prompt asks for "a small rocket dot on the right": the
requested element is a dot, and it is present. Cycle 9's lantern dot was
blind-passed on the same basis, so counting this claim would apply the
rubric inconsistently across cycles. The rocket-glyph reading is rejected
and the item scores PASS. The blind FAIL verdict stands on record beside
this disposition.

Scored outcome: 20 clean passes, 2 items failing on verified P0 defects,
zero invalid finals.

## Fix landed in cycle 10

Prompt (`ai/prompts/system.md`, bundle rebuilt to 95880 characters): two
rules in the named-item section. First, the full event or measure name from
the request renders in text including qualifier words, in every size;
shortening "library card renewal" to "library card" or "yoga sessions" to
"sessions" loses the named thing. Second, every comparative or superlative
claim is checked against the values rendered in the same design; a claim
that does not hold for the displayed numbers is fixed or dropped.
`npm test` is 269 of 269. No pipeline or checker change was needed.

## Focused rerun of the 2 verified-P0 prompts

`evals/runs/cycle-10/rerun-prompts.json`, ids suffixed `-r1`, serial, 94.4s.
Each rerun render was blind-scored by a fresh single-item scorer under the
same rubric and date setup.

- `c10-weather-large-five-r1`: FIXED first try (54.9s). Blind PASS: five
  sequential rows with temperatures and sun or rain words, footer a plain
  sample-data range with no contradicted claim, zero warnings.
- `c10-countdown-small-renewal-r1`: FIXED first try (38.3s). Blind PASS:
  "Library card renewal" in full with count, unit word, and date, zero
  warnings.

No rerun was run for the rejected launch claim. Focused reruns do not
count toward the batch score.

## Lessons carried into cycle 11

- Validity and fit now pass their numeric targets in the same batch for
  the first time since cycle 5 (22 of 22 valid, 19 of 20 fit-clean). The
  remaining failure class is fidelity of labels and claims: qualifier
  words dropped from named events, and invented superlatives contradicted
  by the design's own numbers. Both are invisible to the checker.
- Blind scoring with an explicit date setup classified the snapshot
  artifact correctly in every subset. The setup text is now part of the
  standing scorer brief.
- Adjudications must stay consistent across cycles. The dot-element
  ruling follows the cycle 9 lantern-dot precedent; the qualifier-loss
  ruling follows the cycle 9 yoga precedent.

## Stop bar status

Cycle 10 fails the stop bar on exactly one element: zero-P0. Validity is
22 of 22 against the 100 percent target and fit-clean creates are 19 of
20 against the at-least-18 target, but two items carry verified P0
defects. Clean-batch counter: 0. Cycle 11 is the next fresh batch and can
become clean batch one. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(cycle 10 designs plus `-r1` reruns), `results.json`, prompts at
`evals/runs/cycle-10/prompts.json` and `evals/runs/cycle-10/rerun-prompts.json`,
renders under `out/c10/`.
