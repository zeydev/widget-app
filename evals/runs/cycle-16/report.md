# Cycle 16 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: e976532 (cycle 15).

Zey asked what limits continuing the loop. Answer recorded in-thread: the original stop bar (met at cycles 12 and 13), session-bound run cost, and decisions that need Zey (Swift parity scope, theme picker, image widgets). Nothing technical blocks further cycles, so the loop continues. Cycle 16 is a fresh confirmation batch under all standing rules, with targeted retests of the cycle 15 taste findings.

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-16/prompts.json`, ten categories with two each. Retests built into the prompts: smooth cliff band (travel large), 15-tick row (progress all), this-quarter scope words (budget all), small-weather hero hierarchy (Reykjavik small), book-list alignment (reading medium).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (15 first try, 6 after repair at attempt two, 1 at attempt three for the books medium). Zero warnings in every record and in the checker sweep, including zero triggers of `path-jagged`, `path-hairline`, and `foreach-axis`. `variantObserved=max` on all 22 records. Slowest: vocabulary progress at 141 seconds on attempt one.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4) with the standard rubric plus line quality: 22 PASS, zero P0 claims, no adjudication required. Standing fixes held at batch level: forest calendar grid correct under Tuesday and Thursday with readable today fill; slate weekend edit applied while today stays forest-filled; marathon route-line edit adds "race day" and keeps the motif; cafe totals and percentages agree in every size (780, 340, 150, 260 sum to 1,530; beans share claim true at 51 percent); vocabulary ticks horizontal with both measure names in every size; Reykjavik rows sequential with the two-day header offset noted as the known snapshot artifact; passport renewal qualifier intact. Countdown counts (marathon 289, passport 145) sit within the permitted two-day tolerance.

## Palette audit

22 cycle 16 designs by the same classifier as cycles 13 to 15: warm-cream 3 (cafe, curry, mango lassi, all food subjects inside the reserved warm set), warm-cream with rust-classified accent 2, cool-pale 8, other-pale 6, dark 3, saturated-mid 2 (the explicitly requested burnt orange marathon field and its edit). Explicit indigo and burnt orange requests were obeyed. Diversity holds for a third consecutive measured batch.

## Taste pass and the one fix landed

Coordinator taste pass over the full gallery, criteria as cycle 15. Improvements confirmed: book-list alignment flaw from cycle 15 did not repeat (both titles leading, aligned rails); cliff bands smooth in both modes; route line on the marathon is a clean pale stroke at proper width; cafe percentages and scope read well.

One recurring flaw repeated for the second consecutive cycle: temperature-only small weather puts the temperature in a corner as a minor label under a header with a void in the middle (Tromsoe cycle 15, Reykjavik cycle 16, called out by blind scorer C in both cycles). That is a defect class, so it got a rule:

- Prompt (`ai/prompts/system.md`): a temperature-only small widget makes the temperature the hero, the largest text on the tile at 48 points or more, centered or lower-centered with the place name above it and the condition cue at an edge. An empty middle means the hero is too small or misplaced.

Focused rerun (`rerun-prompts.json`, same prompt): valid first try, zero warnings, max variant. Blind scoring judged the temperature the hero in both modes, large and centered under the place name. Fix proven. Reruns do not count toward the batch.

Minor flaws recorded, none P0, no rule change: the cliffs lighthouse mark reads as a detached letter i in light mode and merges into the lowest band in dark mode (single ambiguous glyph, not a repeated class); cafe small has notable empty space below the total and invents pound signs the prompt did not specify; rowing underline bars vary in length without a stated meaning; mango lassi carries an unexplained pill ornament; turntable savings motif is only a spindle dot; passport countdown carries a small unlabeled dash; tracked uppercase eyebrow headers remain the house convention on nearly every tile, noted again as the known monotony risk.

## Edit-chain spot check

Two-step chain on the cliffs widget through `scripts/edit-chain.ts` (`edit-chain-step1.json`, `edit-chain-step2.json`): remove the cliff scene and center the days, then add back a smooth deep-teal solid-fill band. Both steps blind-verified APPLIED with both day names preserved and clean band edges, zero P0 claims. The coordinator verified the step 2 render by eye. Batch edits (calendar slate, race day route) also passed blind in subset D. Edit fidelity now has two consecutive cycles of chain evidence (cycle 15 five chains, cycle 16 spot chain).

## Tests and status

`npm test` green at 277 tests after rebuilding the prompt bundle (run in the rerun shell sequence and again before commit).

Cycle 16 meets every stop-bar element on its own: zero verified P0 defects, 22 of 22 checker-valid finals, 20 of 20 creates with zero fit warnings (target at least 18), every output passing blind visual quality including line quality. Per Zey's direction the loop does not stop here; cycle 17 launches immediately after this commit. Targets remain unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 16 batch, rerun, and chain designs), `results.json`, prompts at `evals/runs/cycle-16/prompts.json`, `rerun-prompts.json`, `edit-chain-step1.json`, `edit-chain-step2.json`, renders under `out/c16/`.
