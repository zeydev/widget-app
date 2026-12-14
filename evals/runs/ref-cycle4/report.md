# Reference-pattern cycle 4 QA report, Sill widget generation pipeline

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: bc02ba2 (cycle 3). This cycle is one focused improvement: invented-literal coherence.

## The one improvement

Add one rule to `ai/prompts/system.md` beside the cycle 2 value-coherence bullets: every invented literal agrees with the batch date in the request, with each other literal, and across every size. A today/tonight countdown binds its target to the request's today date at the clock time its text states, never a past date; static upcoming counts in `data` are never negative and any written date equals batch date plus count; the same total reconciles in every size (shown rows plus overflow, recomputed per size, never another size's overflow number repeated); no label dangles incomplete. Prompt bundle rebuilt; suite green at 292 tests.

## Batch and generation

Same 24 prompts (`evals/runs/ref-cycle4/prompts.json`). Generation via T3 delegates on `ember-go/muse-ember-1.1-free#max` (native subagent spawns began returning a provider training-data error mid-cycle 3; delegates on the same mandated model completed every item). One garden delegate ended without writing and was relaunched fresh. No checker repairs. Result: 24 of 24 checker-valid finals. Fit warnings: 5, up from 1 (overflow estimates on sunset, focus-day, journal-dots, and spending headers; one gradient contrast estimate on harbour). Total warnings 5; 20 of 24 items warning-free. Details in `summary.md` here.

## Blind scoring

Four fresh subagents via T3 delegates, same protocol (prompts, sheets, checker rows, catalog entries, Borrow lines; no rationale, batch label, or prior scores).

Score: 18 of 24 PASS (75%), down from 20 of 24 in cycles 1 and 3. Pattern-match: 22 of 24, down from 23 of 24. Fit warnings 5 against a hard-gate expectation of about zero. Cycle 4 is not an objective improvement by any reading: it is below the best score (20/24) for the third consecutive cycle (cycle 2: 16/24, cycle 3: 20/24 flat, cycle 4: 18/24).

What the rule fixed: `ref-f4-commute` PASS again (49-minute leg recomputes, ladder coherent, no dangling label, no cross-size overflow contradiction) and `ref-f3-birthdays` PASS with no negative literal. What it did not fix:

- `ref-f1-sunset-countdown`: FAIL for the fifth consecutive batch (baseline through cycle 4), now on an ellipsised "SUNSET TOD..." header over a "Sunset passed" hero. The model still binds an invented past target instead of today's date at its stated clock time, despite the rule naming exactly that.
- `ref-f3-departures` (regression): a 09:30 header time sits after the 08:42 next train still billed as upcoming. The header clock is an invented literal the rule covers, and it still contradicts the rows.
- `ref-f5-budget-pace` (regression): reviewer recomputes even pace at Dec 13 as 600-650 and fails the printed 500 plan-to-date (the 460-vs-500 delta alone is correct). Pace literals depend on invented totals and the day-of-month, and generators keep choosing totals whose pace does not recompute at the batch date.
- `ref-f5-journal-dots` (regression): "through Dec 13" contradicts a grid ending Dec 10. Generator subagents write the ambient real date (Dec 13/14) into designs while the request dump states the eval date (Dec 10), so invented date literals drift between the two clocks.
- `ref-f6-harbour` and `ref-f6-coast-time`: FAIL again under this reviewer (floating ridge ends, sideways gradient, sailboat glyph on the horizon crest duplicating the sun). `ref-f6-garden` finally PASSes (filled bottom strip, hero whole, hills clear of text). Scene items remain the highest-variance subset: across five batches each scene item has passed and failed under different fresh reviewers.

## Warning analysis

Five fit warnings. Sunset's header truncation is real on the render (checker estimate matches). The other four overflow estimates render whole. Departures' header contradiction, budget-pace's pace arithmetic, journal-dots' date drift, and the scene glyph placements are checker false negatives.

## Next cycle

Cycle 5 is the last cycle before the plateau stop rule triggers if it does not beat the best score (20/24). Its one focused improvement targets the oldest persistent failure: sample-data honesty for facts the DSL cannot bind. For a today-event question with no supplied date (sunset, sunrise), the generator must not bind `countdown` to an invented date at all; the hero is literal sample duration text with the event clock time stated beside it, internally consistent, so no render-time state flip can turn it into a passed-date or negative-duration widget. If cycle 5 does not exceed 20/24, the loop stops on the plateau rule (four consecutive cycles without improvement over the best: cycles 2, 3, 4, 5) and reports honestly.

## Status

Cycle 4: 18/24 PASS, 22/24 pattern-match, 24/24 checker-valid, 5 fit warnings. No improvement over the best (20/24). Third consecutive such cycle. Artifacts: prompts at `evals/runs/ref-cycle4/prompts.json`, this report, `summary.md` here; renders under `out/ref-cycle4-sheets/`; raw results and designs local and gitignored under `evals/runs/ref-cycle4-raw/`.
