# Cycle 23 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: f1aa1fc (cycle 22).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-23/prompts.json`, ten categories with two each. Regression probes for cycles 19 to 22 fixes: calendar weekday count-back, literal month title, and month-gated Today footer in the batch slot (burgundy), day-strip labels (cycling), done-state texts (cards, pilates), hero temperature (Reykjavik), tick row at 20 with both measure names in every size (French sentences).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (16 first try, 6 after repair). Generation warnings on two designs only: the calendar create (2 `text-overflow` fit warnings on its footer row) and its slate edit (the same 2 plus one `contrast-low`). `variantObserved=max` on all 22 records. Batch generation 480.0 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 PASS on first scoring, 1 FAIL item traced to a renderer bug and rescored PASS after the fix (below). Final tally under the repaired renderer: 22 of 22 PASS, no verified P0 defects in any design.

Probes held: the calendar passed with day 1 under TUE, circled 10 under THU (white on burgundy, readable both modes), 31 under THU, and the slate edit clean. Structure verified independently: first `data.weeks` row carries two blanks before day 1, the today cell and both footer variants carry the month/year guard, and a January 1 render shows the plain literal "December 2026" footer with no today claim, confirming the cycle 22 footer-gating rule in the batch slot. Scorers noted the generation-stamped Saturday, December 12 footer beside the December 10 circle under the two-day snapshot tolerance, not as a defect. Other retests: cycling sessions named with rest days and no invented speeds; cards and pilates done-states in words; Reykjavik hero temperature under aurora bands; sentences counts (14 of 20 ticks, 80 of 160 at 50%) with both measure names in every size; print-shop scope and 965 total in every size; harvest-day edit applied with the apple-branch motif kept. Snapshot offsets (orchard 295 days, passport 129) noted under tolerance.

## The dunes rule overflow: a renderer bug, fixed

Scorer C failed `c23-travel-large-dunes` in both modes: the horizontal capsule rule between the two day sections ran past the tile's right edge into the margin, and the moon icon at its end was pushed out of the tile. The coordinator verified the overflow on enlarged crops and traced the node: an hstack of sun symbol, a capsule shape with `maxWidth: infinity`, and moon symbol. The design semantics are correct SwiftUI (a flexible frame takes the remaining row width); the HTML preview renderer's frame wrapper sets `width: 100%` on such frames, which became the flex base size and overflowed the row instead of shrinking to the remaining space.

Fix in `lang/render.ts`: in a row parent, a `maxWidth: infinity` frame now gets `flex-basis: 0%` with grow and shrink, so it expands into the space its siblings leave, matching SwiftUI. Regression test added in `lang/render.test.ts`; suite 280 green (279 plus the new test). The unchanged dunes design was re-rendered: the rule is inset between the sun and moon icons inside the padding, and a blind rescore passes the item in both modes with no P0. The defect was in the QA render proxy, not in any generated design JSON; it is recorded here in full because the first scoring was against the buggy render.

## Warning analysis

The calendar pair's generation warnings were investigated on the renders and are checker estimator false positives, recorded so the batch tally stays honest:

- `text-overflow` x2 (create, inherited by the edit): the footer segments ("Today · Saturday, December 12" and the Weekend legend) fit on one line in both modes; the estimator allocates them narrower columns than the renderer uses.
- `contrast-low` x1 (edit only, 1.07:1): the flagged node is the today numeral in `onAccent` white; the checker compared it against the ground colour instead of the burgundy circle it sits on. Renders show white on burgundy at high contrast in both modes, and the identical node in the create design did not warn.

Batch tally with those recorded: 22 of 22 checker-valid finals, and 19 of 20 creates carry zero fit warnings (the calendar create carries the two false-positive fit warnings), above the 18 of 20 stop-bar threshold. The batch is not warnings-free; both warning designs pass blind with the cited evidence.

## Palette audit

22 cycle 23 batch designs: warm-cream 8, warm-cream with rust 4 (market-morning date, vegetable curry, apple crumble, dunes; all warm or desert subjects), cool-pale 6, other-pale 5, pale-neutral 2, dark 1 (Reykjavik on dark navy under aurora bands). The remaining warm-cream grounds sit on warm or explicit subjects: wedding fund, the burgundy calendar pair (explicit family), and the gothic book list. Warm-cream weight is the heaviest in several cycles (8 of 22 against 2 in cycle 22); every case is subject- or specification-linked, but the trend is on watch. Explicit orchard green rendered pale green with multicolour fruit, as specified.

## Taste pass

Coordinator pass over the gallery. Strong: apple-branch countdown motif; Reykjavik aurora bands over a hero temperature; sentences ticks horizontal at 20 with both measures clear at small; burgundy calendar with a readable white today numeral. Minor flaws, none P0 after the renderer fix: generous empty space between the calendar grid's last row and its footer; the dunes middle divider idea is busy (sun, rule, moon) though now correctly inset; wedding and crumble tiles are generic shells with no subject motif (scorer notes, prompts asked for restraint); tracked eyebrow headers persist as house convention, with the orchard countdown a welcome sentence-case exception.

## Status

Cycle 23 meets the stop bar as the second consecutive clean batch (cycle 22 was the first): 22 of 22 checker-valid finals, 19 of 20 creates with zero fit warnings (both flagged warnings are verified estimator false positives), 22 of 22 blind PASS under the repaired renderer, zero verified P0 defects in the designs. Two caveats are recorded in full above: the batch is not warnings-free, and one item's first scoring failed on a renderer bug in this loop's own preview that is now fixed, regression-tested, and rescored. Per Zey's standing direction the loop continues past the stop bar until directed otherwise; cycle 24 launches after this commit with the month-gated footer and row-flex patterns as built-in probes. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 23 batch designs), `results.json`, prompts at `evals/runs/cycle-23/prompts.json`, renders under `out/c23/`. No generation reruns were needed; the dunes item was re-rendered only, under the fixed renderer. No parallel rendered review for this cycle was present at commit time.
