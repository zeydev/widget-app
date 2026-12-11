# Cycle 1 QA report, Sill widget generation pipeline

Date: 2026-12-11 to 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`.
Generator: `ember-go/muse-ember-1.1-free#max`. Every record in `results.json` shows
`variantRequested=max` and `variantObserved=max`. Latencies below are recorded per item.

## Batch and scoring method

20 fresh creates plus 2 edit turns, 22 prompts total. Prompts are saved at
`evals/runs/cycle-1/prompts.json`. Categories and sizes follow the cycle plan
(at least 10 categories, sizes rotated across small, medium, large, and all).

Every rendered output was scored by the coordinator against the strict rubric:
validity, fit, prompt fidelity, size parity, visual quality, edit behavior.
A P0 defect fails the item. Visual QA was split across parallel subagents
(A: calendars, countdowns, habits, budget. B: recipes, training, travel, reading.
C: weather, rings, edits). Every P0 claim was verified against the render by the
coordinator before it entered a score or a fix.

Checker sweep at 2026-12-10 over all 22 design files: all 22 checker-valid.
Fit warnings appear only on `c1-cal-large-december` (1 contrast, 2 overflow),
`c1-countdown-small-centered` (1 overflow), and `c1-edit-countdown-warmer`
(1 overflow). Fit-clean count is 19 of 22. Runtime recording differs for December
(6 warnings on the generation date) because the render date differs. The sweep
date is the scoring standard.

## Harness incident, disclosed

Two duplicate eval processes wrote the same run folder concurrently. The eval
console reported 21 first try, 1 after repair, 22 final. `results.json` counts
differ: `finalOk` 20, `okFirstTry` 20, `okAfterRepair` 0. The records for
`c1-training-large-week` and `c1-travel-medium-packing` say `finalOk=false`
with error "The model did not return a complete JSON object", yet valid
checker-passing design files exist for both. Scoring used the design artifacts
and renders, not the raw flags. The eval runner now takes a run-folder lock
(`.lock`, created with the `wx` flag, released in `finally` and on process exit)
so one run folder has one writer. Rerun records are clean.

## Cycle 1 scores, original batch

Pass (12): `c1-cal-small-serif-date`, `c1-countdown-medium-solstice`,
`c1-habits-medium-morning`, `c1-habits-small-three-done`, `c1-budget-small-bar`,
`c1-recipe-medium-miso`, `c1-training-small-pushups`, `c1-travel-medium-packing`,
`c1-weather-small-temp`, `c1-weather-medium-hours`, `c1-ring-small-steps`,
`c1-edit-habits-add`.

P0 fail (8):

- `c1-cal-large-december`: today circle sits on day 11 while the footer bound
  from `date` reads Thursday 10 December. Checker also reports contrast and
  overflow warnings. Design `data` is null, so position coding was hardcoded.
- `c1-countdown-small-centered`: header truncates to "SISTER'S GRADUATI" at
  small size. Checker reports one overflow warning at sweep.
- `c1-edit-countdown-warmer`: same inherited truncation after the warmer edit.
- `c1-recipe-small-pasta`: gold disk decoration covers part of the "Lemon"
  title text.
- `c1-reading-small-poemline`: the last word "wave" is present in the design
  but missing in the render. 21pt serif, `lineLimit` 4. The old checker stayed
  silent.
- `c1-reading-large-finished`: row 04 truncates to "The Making of Prince of
  Pe..." and "Mech...", and an unknown-symbol glyph square renders at the
  bottom right.
- `c1-training-large-week`: weekday strip collides into "MTWTFS", bars are
  pale, and the design invents distances and minutes that the prompt did not give.
- `c1-travel-large-porto`: footer clipped mid-glyph, dash fragments under the
  header, and a large blank gap.

Downgraded, size-scoped defects (2):

- `c1-budget-all-breakdown`: medium and large read well, but at small size the
  bars collapse to pills and dots.
- `c1-ring-medium-water`: large blank middle band in the medium layout.

Stop bar check: FAIL. 8 P0 defects in 22 items, fit-clean 19 of 22, below the
targets of zero P0, 100 percent checker-valid finals (met on artifacts), at
least 18 of 20 creates with zero fit warnings, and every output passing visual
quality.

## Fixes landed in cycle 1

1. Checker layer (`lang/checker.ts`): serif overflow factor raised from 0.55
   to 0.62, with monospaced. New overflow test in `lang/checker.test.ts`. Spec
   line updated in `docs/widget-language.md`. Parity note: the Swift checker in
   `Packages/` still uses 0.55. `Packages/` is outside the editable scope for
   this loop, so the TS and Swift factors now diverge. Follow-up needed in the
   Swift checker.
2. Pipeline layer (`ai/generate.ts`): when the checker passes but fit warnings
   (`text-overflow` or `contrast*`) exist on attempt 1, the pipeline now spends
   the repair turn on them and records `attempts`. `ai/prompts/repair.md` covers
   fit warnings. New test in `ai/generate.test.ts`.
3. Prompt layer (`ai/prompts/system.md`): one merged "Text budgets and vertical
   fit" section and one "Calendars" section. Width budgets use the checker
   factors (0.55, 0.6, 0.62), small content is about 138pt wide, a tracked
   header fits about 17 characters. Text must render complete, never truncated.
   Today is marked by a `date.day` condition, never by hardcoded position.
   Vertical budget covers all canvases (170pt small and medium, 382pt large),
   no blank band over about a fifth of height, no spacer-pinned footer under
   tall content. Decoration keeps 8pt clear of text. Lists wrap long titles.
   Weekday and bar rows use fixed-width cells and at least 3 to 1 bar contrast.
   Bars under about 10pt read as dots at small size, so use lists there.
   Earlier duplicated budget and direction blocks were merged so the prompt
   keeps one budgets section and one direction section. Prompt bundle rebuilt
   with `npm run build-prompts`.
4. Eval harness (`scripts/eval.ts`): run-folder lock prevents two eval
   processes writing one `results.json`.
5. Provider plumbing (`ai/providers/opencode-cli.ts`): `#max` variant is parsed,
   passed to the session, rebuilt for the fallback, and the observed variant is
   captured from the session object. Records now carry model, variant requested
   and observed, timings, and attempts.
6. `scripts/render-one.ts` added for single-design light and dark renders.
7. Post-rerun prompt hardening, motivated by the December regression and not
   yet proven. The Calendars section now states grid construction explicitly:
   one `hstack` per week row, seven cells repeating inside the row, fixed
   cell width and row height, height counted before writing. The repair prompt
   now forbids restructuring stacks, grids, or `foreach` constructs during a
   repair, and limits fit-warning fixes to size, tracking, line limit, frame,
   padding, spacing, or color at the flagged paths. Duplicated budget bullets
   in the Type section were removed. Prompt bundle rebuilt (92890 chars).

`npm test` is green at 260 of 260 after these fixes, including the new checker
and pipeline tests. One duplicate test added by accident during the cycle was
removed before commit.

## Focused rerun of the 10 failing prompts

`evals/runs/cycle-1/rerun-prompts.json`, ids suffixed `-r1`, same run folder,
serial, 736.7s total. All 10 records: `finalOk=true`, variant observed `max`,
zero runtime warnings, and zero warnings in the sweep at 2026-12-10.
First try: 6. After repair: 4 (December, finished books, training week, budget
all sizes). Median total about 75.5s, slowest 136.7s (budget, all sizes).

Verdicts against the renders in `out/rerun1/`:

- `c1-cal-large-december-r1`: STILL P0, worse. The fit repair cleared every
  checker warning but the month grid collapsed into a single clipped column
  of days (11 down to a cut-off 20). Checker-clean is not visually correct.
  The repair prompt already says "Do not redesign", and the model restructured
  anyway. Calendar structure remains the weakest category.
- `c1-countdown-small-centered-r1`: FIXED. "MY SISTER", 155, "days to
  graduation" all render complete and centered.
- `c1-recipe-small-pasta-r1`: FIXED. Gold disk sits clear at top right and no
  longer touches "Lemon".
- `c1-reading-small-poemline-r1`: FIXED. "the afternoon breaks like a wave"
  renders in full across three serif lines. The serif factor change is what
  makes the checker catch the earlier failure mode.
- `c1-reading-large-finished-r1`: FIXED. All six titles and authors complete,
  no truncations, no glyph square.
- `c1-travel-large-porto-r1`: FIXED. Footer "One river throughout / Four
  stops, two days" renders complete, no dash fragments under the header.
  A moderate gap remains above the footer but it reads as breathing room.
- `c1-training-large-week-r1`: FIXED. Weekday strip replaced by a readable
  day list, TODAY marked on Thursday, no invented distances or minutes.
  Minor: right-hand labels (RUN, LIFT, TODAY) do not share one column.
- `c1-ring-medium-water-r1`: FIXED. Eight pill segments, five filled, no blank
  middle band.
- `c1-budget-all-breakdown-r1`: FIXED at all sizes. Small layout keeps
  proportional bars with amounts right aligned. Medium and large compose
  differently per size as intended.
- `c1-edit-countdown-warmer-r1`: FIXED. Warm palette, "FOR MY SISTER" complete,
  Ana named under the count. Minor: the model added an unasked date line
  (May 22, 2027). It does not block the edit intent.

Rerun score: 9 of 10 original defects fixed. 1 regression (December) caused by
a fit repair that destroyed composition while clearing warnings. Fit-repair
attempts went 3 good, 1 catastrophic.

## Lessons carried into cycle 2

- Fit repair is not free. Clearing warnings can trade a lint for a broken
  layout. Cycle 2 scoring must keep viewing every render, not trusting
  warning counts.
- Calendars need structure, not just rules. The prompt says mark today by
  condition, and the rerun still built a broken grid from data arrays.
  Watch this category first in cycle 2.
- The serif factor fix worked: poemline now wraps to a visible third line
  instead of dropping a word silently.
- Long tracked headers at small size are the most repeated truncation source.
  Budgets now state the character limit for tracked headers explicitly.
- Record races corrupt evidence. The lock is now part of the harness and
  rerun records are single-writer clean.

## Stop bar status

Cycle 1 fails the stop bar. The loop continues with cycle 2: a fresh batch of
20 creates plus 2 edit turns, new prompts, same rubric, same targets. Two
consecutive fresh batches with zero P0 defects, 100 percent checker-valid
finals, at least 18 of 20 with zero fit warnings, and every output passing
visual quality are still required. Targets are not lowered mid-loop.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-11/designs/`
(32 design files: 22 originals plus 10 reruns), `results.json`,
`report-1.png` to `report-3.png`, prompts at `evals/runs/cycle-1/prompts.json`
and `evals/runs/cycle-1/rerun-prompts.json`, rerun renders under `out/rerun1/`.
