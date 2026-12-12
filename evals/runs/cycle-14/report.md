# Cycle 14 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 1bc05c0 (cycle 13, stop bar met).

This cycle is a post-stop-bar direction pass, not a new stop-bar attempt. Direction from Zey after cycle 13: palette must be diverse unless the request specifies colors, designs leaning minimalist should still stand out through subject-linked composition, and online widget design references should be checked. Research recorded in `docs/ai-qa/references.md` (Apple HIG widgets, Apple HIG best practices, WWDC20 "Design great widgets", current widget-app patterns; patterns only, nothing copied). Image-background widgets stay out of scope while the bundled asset catalog is empty.

## Prompt changes before the batch

Two rules landed in `ai/prompts/system.md` and the bundle was rebuilt (`ai/prompts.gen.ts`), tests 269 of 269 green:

- Palette follows the request first. Warm cream ground with rust accent is no longer the default. It is reserved for warm, earthy, food, autumn, wood, sunset, or cozy subjects. Other subjects rotate ground families by subject (cool mist, ink navy or charcoal, forest or sage, plum or berry, sand or olive, icy white-blue, saturated accent field). Dark mode stays in the chosen family. Color never carries meaning alone.
- Minimal is not generic. Each tile needs one subject-linked signature motif or compositional twist drawn with shapes, paths, or symbols, kept clear of text. A generic header, hero, footer shell on any pale ground is called out as the thing to avoid.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total, saved at
`evals/runs/cycle-14/prompts.json`. Ten categories with two prompts each:
calendar, countdown, habits, budget, recipe, training, travel, reading,
weather, progress. Sizes rotate across small, medium, large, and all.
Most prompts deliberately leave color unspecified (allotment, kayak fund,
Bergen weather, greenhouse progress, and others) so the audit measures the
new default behavior. A few specify color explicitly (deep teal calendar,
deep sea blue regatta countdown) to confirm explicit requests still win.

Generator: `ember-go/muse-ember-1.1-free#max`, run folder
`evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12`. Records show
`variantRequested=max`. `variantObserved=max` on every record except
`c14-habits-small-seedtrays`, where the observed field came back null. The
report records that gap rather than claiming evidence the run does not have.

Scoring was blind, as restored from cycle 9. Four fresh subagents scored
the 21 produced items in subsets (6, 6, 5, 4), each with only its item
prompts, light and dark render paths at every claimed size, and the rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior,
plus a distinctiveness note. A P0 defect fails the item. The brief stated
the date setup: renders use the fixed December 10, 2026 context, generation
ran December 12, 2026, and up to a two-day header or sample-row offset with
sequential rows is a snapshot artifact, not a scored defect. The canyon
prompt produced no design (below), so 21 items were scored instead of 22.
The coordinator verified every claimed P0 against the renders. Both claims
verified. No P0 claim was rejected this cycle.

## Generation result

Valid first try: 18 of 22. After repair at attempt two: 2 (large month
calendar, small climbing tile). Final valid by runner record: 20 of 22.
Batch wall time 436.8 seconds, median total 33.8 seconds, P90 total 85.8
seconds (runner printed figures).

Two provider server errors hit the batch:

- `c14-travel-large-canyon` failed on attempt one with a provider internal
  server error and produced no design at all.
- `c14-training-medium-trail` failed on its repair turn with the same
  provider error. Its attempt one design was saved: checker-valid with
  zero errors and six fit warnings (text-overflow estimates in narrow
  columns the render shows as clean layout). Blind scoring passed the
  render: Monday ridge loop, Wednesday river intervals, and Sunday forest
  long run all named in text, no invented paces.

Creates final-valid: 18 of 20, all 18 with zero warnings. Produced creates
with zero warnings: 18. The trail design carries the six fit warnings and
the canyon prompt has no design, so the fit count and the valid-final count
are both below a clean batch even though the trail render passed blind
scoring.

## Blind scores and verified P0s

Subset A (calendar pair, both countdowns, both habits): 6 PASS, no P0.
Subset B (kayak budget, harbour budget, both recipes, both training):
harbour FAIL, 5 PASS. Subset C (desert kit, both reading, both weather):
5 PASS, no P0. Subset D (greenhouse progress, all-week progress, both
edits): all-week progress FAIL, 3 PASS. Total: 19 PASS, 2 FAIL, both
verified by the coordinator on the renders.

Verified P0 one, `c14-progress-all-week`, all sizes. Small renders almost
blank: only a dashed tick column clipped at the left edge, no counts, no
measure names. Medium shows only the cycling side; the left side is blank
with ticks clipped at the top and bottom edges. Large clips the climbing
count to character tops and the ring covers part of the routes-to-go line
and the footer. Root cause in the design file: the 20-tick `foreach` is a
direct child of a vertical stack, so each tick rendered on its own row and
the column overflowed the tile, pushing the counts off canvas. The cycle 13
all-week design put its tick `foreach` inside a horizontal stack and
passed. The checker did not catch this: the design passed with zero
warnings, so this is a layout encoding defect, not a checker-visible one.

Verified P0 two, `c14-budget-all-harbour`, small size. Small reads
"HARBOUR COSTS" and "TOTAL 1,300" with the four amounts, but the words
"this season" from the prompt appear nowhere. Medium and large carry
"total this season" and "TOTAL this season" correctly. Under the cycle 10
precedent on dropped qualifiers, a scope word missing at one claimed size
is a fidelity P0 at that size.

Distinctiveness notes from scorers, none of them P0: strong subject-linked
motifs on the regatta sail countdown, the deep berry hibiscus tea, Bergen
rain strokes at the edge, the eight seed-tray blocks, and the winter sea
wave line. Minor generic-shell notes on the kayak savings bar, the linguine
recipe card, the climbing completion tile, the centred direct debit
countdown, and the conventional calendars. Generic composition alone did
not fail any item.

## Palette audit

Measured on the design files with `out/palette-audit.mjs`. Cycle 14 counts
cover the 21 produced batch designs (including the saved trail design,
excluding the missing canyon design, excluding reruns).

| Ground family | Cycle 13 (22) | Cycle 14 (21) |
|---|---|---|
| Warm cream | 16 | 2 |
| Warm cream with rust accent | 9 | 2 |
| Cool pale | 4 | 9 |
| Other pale (green family) | 1 | 5 |
| Pale neutral | 1 | 2 |
| Dark | 0 | 3 |

The two warm cream plus rust designs in cycle 14 are the crab linguine
(food) and the desert hike kit (desert), both subjects the new rule
reserves that combination for. Every other unspecified prompt landed in a
different subject-linked family: blues for harbour, kayak, weather, and
both calendars, greens for allotment, seed trays, trail, and both progress
tiles, deep navy for the regatta countdown, deep berry for hibiscus tea.
Explicit requests were obeyed (deep teal calendar, deep sea blue regatta).
Rerun palettes followed the same pattern: progress rerun pale green,
harbour rerun cool pale with teal, canyon rerun warm sand with rust, which
fits the desert subject. The clustering that remains is subject-linked
(many blue water and weather subjects, many green garden and progress
subjects in this prompt set), not one house palette. Conclusion: the
diversity rule works on this batch. It is a prompt-level default, not a
batch-level rotation, so a future batch full of same-family subjects can
still cluster.

## Fixes landed in cycle 14 and focused reruns

Two prompt rules landed after blind scoring, bundle rebuilt, tests 269 of
269 green:

- Scope words are part of the subject. "This season", "this week",
  "tonight", and "this month" stay in the text in every size, in the header
  or the footer. If a tracked header cannot hold them at small, the design
  untracks it or moves them to the total line. Dropping the scope at small
  renames the measure.
- A `foreach` follows its parent stack. A horizontal tick row is one
  `hstack` whose child is the `foreach`, never a `foreach` as a direct
  child of a `vstack`. Width is counted before writing: item count times
  tick width plus spacing must fit the inner width, and the row adds one
  tick height to the height budget, never one per item.

Focused reruns (saved at `evals/runs/cycle-14/rerun-prompts.json`, same
prompt texts, do not count toward the batch), all final-valid with zero
checker warnings and `variantObserved=max`: progress all-week after repair
at attempt two (215.1 seconds), harbour costs first try (93.4 seconds),
canyon large first try (55.9 seconds). A fresh blind scorer passed all
three reruns with no P0 claims. The coordinator spot-verified the key
sizes on the renders: the progress small now shows a horizontal tick row
with "12 of 20 climbing routes topped" and "90 of 150 cycling minutes
logged" readable, the harbour small now carries "This season" under the
total, and the canyon large names both days (river crossing at dawn, rim
trail at dusk) with the layered silhouette clear of the text.

## Stop bar status: not met by this batch

This diversity batch does not meet the stop bar: 20 of 22 runner-valid
finals (target 100 percent), two verified P0 items in the scored batch,
and one produced create carrying fit warnings. Fit-clean final-valid
creates number 18 of 20, which meets the count threshold on its own, but
validity and P0 elements fail. The QA loop itself stopped at cycle 13
under the stop bar. Whether to open a new loop is Zey's call; nothing was
changed to lower any target.

Known follow-ups outside this loop's editable scope remain open: Swift
checker parity for the 0.62 serif advance factor (cycle 1) and for nested
foreach item sampling (cycle 9) sits in `Packages/`, which this loop was
not permitted to edit. The cycle 14 tick-axis defect also passed the TS
checker with zero warnings, so overlap and stack-overflow rendering remain
a checker gap worth a future look.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/`
(cycle 14 batch and rerun designs), `results.json`, prompts at
`evals/runs/cycle-14/prompts.json` and `rerun-prompts.json`, renders under
`out/c14/`.
