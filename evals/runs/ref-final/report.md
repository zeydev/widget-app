# Final report: reference-pattern upgrade of the Sill widget generator

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`, based at `9b7ad19`. Nothing pushed; no PR opened; no merge. All generator and reviewer runs used `ember-go/muse-ember-1.1-free` variant `max` (confirmed via orchestrator capabilities before delegation; native subagent spawns began returning a provider training-data error in cycle 3, so generation and review ran through T3 delegates on the same mandated model). Edits stayed inside `ai/`, `lang/`, `evals/`, `scripts/`, and `docs/` scope; no `Packages/` or CONTRACT work was done or needed. One commit per cycle.

## What shipped (the prompt that remains)

The cycle 5 prompt, byte-identical to commit `08fcf1b`:

- Reference patterns section in `ai/prompts/system.md` (cycle 1): eight pattern families with when-to-use recipes replacing the vague direction-variety prose, plus the photo-subject tinted-field translation rule and cross-family elements.
- 12 few-shot examples (cycle 1, grown from 6), at least one per family, all checker-clean, enforced by `ai/prompts.test.ts`.
- Value coherence (cycle 2): recompute derived values, never render negative durations, fills anchor at the track start and match printed counts.
- Scene construction (cycle 3): family 6 scenes are full-width bottom strips under an explicit height budget, never inset panels, with no text inside the scene stack.
- Literal coherence (cycle 4): invented literals agree with the batch date, each other, and across sizes; overflow totals reconcile per size; no dangling labels.
- Sample-data honesty (cycle 5): `countdown` binds only supplied dates; unsupplied today-event facts render as literal sample durations, which fixed the sunset countdown after five failed batches.

The cycle 6 variety teach (skeleton menu plus two contrasting-skeleton examples) was tested on held-out prompts and reverted under its own ship criterion; see the cycle 6 section below. The pattern catalog at `ai/references/patterns.md` remains the living reference: eight families distilled from the 123 reference notes in `out/widget-references/INDEX.md` (41 categories), audited citation by citation (45 confirmed, 15 partial, 6 misattributed and fixed), with a DSL gaps table. The gaps table records what the language still cannot do (live data and refresh, runtime-bound geometry, analog clock hands, line and area chart series, accessory layout kinds); none justified a language extension on eval evidence inside this loop, and none was made.

## Scores by cycle (fresh batch each cycle, same 24 prompts unless noted)

Hard gates every cycle: 100 percent checker-valid finals (24/24; 12/12 held-out) and suite green at 292 tests. Blind PASS requires correct pattern, one-glance hero with whole words and coherent values, coherent decoration, and reference-level quality; reviewers were fresh-context and blind to rationale, cycle number, and prior scores.

| Batch | Prompt state | Checker | Fit warnings | Blind PASS | Pattern-match | Variety (held-out only) |
|---|---|---|---|---|---|---|
| Cycle 0 baseline | pre-teach, 6 examples | 24/24 | 1 | 18/24 (75%) | 19/24 | n/a |
| Cycle 1 teach | patterns + 12 examples | 24/24 | 1 | 20/24 (83%) | 23/24 | n/a |
| Cycle 2 | + value coherence | 24/24 | 3 | 16/24 | 23/24 | n/a |
| Cycle 3 | + scene construction | 24/24 | 1 | 20/24 | 23/24 | n/a |
| Cycle 4 | + literal coherence | 24/24 | 5 | 18/24 | 22/24 | n/a |
| Cycle 5 | + sample-data honesty | 24/24 | 2 | 20/24 | 24/24 | n/a |
| Held-out baseline (12) | cycle 5 prompt | 12/12 | 2 | 9/12 | 10/12 | 2.58/8 |
| Held-out taught (12) | + variety teach | 12/12 | 0 | 8/12 | 11/12 | 2.50/8 |

Before/after on the 24-prompt set: baseline 18/24 PASS and 19/24 pattern-match became 20/24 PASS and 24/24 pattern-match under the shipped prompt, with checker validity at 100 percent throughout and fit warnings between 1 and 5 depending on batch (2 in the final cycle 5 batch). The plateau rule (four consecutive cycles without exceeding the best PASS score) triggered after cycle 5 on the original track; per owner direction the loop pivoted to the held-out variety experiment instead of a sixth tuning cycle, and stopped after that experiment's verdict rather than lowering any bar. The target bar stated in cycle 3 (at least 22/24 PASS with pattern at least 23/24, at most 1 fit warning, twice consecutively) was never met and was not lowered.

## Cycle 6 variety experiment (held-out, not shipped)

The 12 held-out prompts (chess puzzle, sourdough feeding, podcast remaining, aurora strength, ferry times, houseplant watering, library books due, car charge and miles, marathon miles, newborn feeds, tidal pool walk, allotment jobs) live at `evals/heldout-prompts.json` and were never used for teaching; held-out outputs never entered the few-shot examples. Cycle 5 prompt baseline: 9/12 PASS, 10/12 pattern, variety 2.58/8 (ground 13, alignment 6, type 1, structure 10 of 12-item totals), checker 12/12 with 2 fit warnings. Taught run (skeleton menu: top-anchored, bottom-anchored, side-rail, full-bleed field, centered poster; ground and type fitted to subject; two contrasting-skeleton examples): 8/12 PASS, 11/12 pattern, variety 2.50/8, checker 12/12 with 0 warnings. Ship criterion required hard gates held, PASS drop at most 1 (met exactly), and variety improvement (not met, flat within reviewer noise). The teach was reverted in full; the shipped prompt is the cycle 5 prompt. Detail in `evals/runs/ref-cycle6/report.md`.

## Changes per cycle (one commit each)

- `4a91a23` Phase 0: pattern catalog from 123 references, audit corrections, DSL gaps table.
- `d029230` Cycle 0: baseline batch measurement (18/24), eval prompt set of 24 mapped to families.
- `85a8f94` Cycle 1: patterns teach plus examples 6 to 12; 20/24 PASS, pattern 23/24.
- `51d7596` Cycle 2: value-coherence rule; 16/24, first no-improvement cycle.
- `bc02ba2` Cycle 3: scene-strip construction; 20/24, harbour and coast-time pass.
- `98e5d1d` Cycle 4: literal coherence; 18/24, commute and birthdays fixed, sunset still failing.
- `08fcf1b` Cycle 5: sample-data honesty; 20/24 PASS, pattern 24/24, sunset passes first time, all three scenes pass together.
- `7ae3abf` Cycle 6: held-out variety experiment recorded, teach reverted under its ship criterion.
- Phase 4 commit (this report's commit): lock-in below.

Generation and review infrastructure added along the way (committed with the cycles they served): `scripts/dump-request.ts` (exact per-item request dumps for subagent generation), `scripts/check-batch.ts` (batch checker summaries), `scripts/contact-sheet.ts` (contact sheets and per-item renders), and an `--out` flag on `scripts/eval.ts` so batches do not resume-skip each other.

## Phase 4 lock-in

- Regression fixtures: two winning cycle 5 designs promoted into `lang/examples/` with explicit dark palettes, index entries, regenerated parity fixtures (`lang/fixtures/check-results.json` via `scripts/gen-fixtures.ts`), and the example-count assertions updated to 20. `lang/examples/coast-time.json` (cycle 5 `ref-f6-coast-time`, PASS: scene strip plus size ladder) and `lang/examples/flashcard.json` (cycle 5 `ref-f4-flashcard`, PASS: clean size ladder) now run under `lang/examples.test.ts` and the fixture parity suite on every test run. Suite green at 292 tests after lock-in; both fixtures render-verified in light and dark.
- Pattern catalog: `ai/references/patterns.md` stays as the living reference (gaps table included), cited by the cycle reports.
- Eval corpora committed: `evals/reference-prompts.json` (24) and `evals/heldout-prompts.json` (12), with per-cycle reports and checker summaries under `evals/runs/ref-cycle*/`.

## Contact sheets and artifacts

Renders are local and gitignored (sheet output), at these paths relative to the worktree root:

- Baseline: `out/ref-baseline-sheets/`; cycles 1-5: `out/ref-cycle1-sheets/` through `out/ref-cycle5-sheets/`.
- Held-out baseline: `out/held-baseline-sheets/`; held-out taught: `out/held-taught-sheets/`.
- Request dumps: `out/ref-cycle*-requests/`, `out/held-baseline-requests/`, `out/held-taught-requests/`; raw designs and results: `evals/runs/ref-*-raw/`, `evals/runs/held-*-raw/` (gitignored).
- Committed reports: `evals/runs/ref-baseline/report.md`, `evals/runs/ref-cycle1/report.md` through `evals/runs/ref-cycle6/report.md`, plus this final report.

## Remaining gaps (honest)

- Invented-literal arithmetic still fails intermittently on checker-clean renders: budget pace against a monthly total, ambient-vs-eval date drift (for example "through Dec 13" over a grid ending Dec 10), and cross-size overflow contradictions each failed at least one late batch (cycles 4-5). The rules name these modes; generation does not obey them reliably.
- Checker false negatives persist: ellipsised heroes and sliced edge lines (sourdough taught run, commute and next-task in cycles 4-5, chess header/footer slicing) render broken while the checker reports clean. Fit warnings therefore understate render failures; blind review remains load-bearing.
- Scene items are the highest-variance subset: each of harbour, garden, and coast-time has passed and failed under different fresh reviewers; focal-element seating (sliced sun, floating dots, glyph on a horizon) still fails intermittently even with the construction rule.
- Variety: the held-out experiment showed the skeleton-default bias is real (type treatment near-zero at baseline) but the taught skeleton menu did not measurably move blind variety scores (2.50 vs 2.58 of 8) while costing one PASS item. Whether a stronger or differently-shaped teach would move variety without costing correctness is untested; the loop stopped per the stated criterion rather than tuning until it passed.
- DSL gaps from the Phase 0 audit remain open by design: live data and refresh (the largest gap), runtime-bound geometry, analog clock hands, line/area chart series, and accessory layout kinds. No eval evidence inside this loop justified extending the language, and any such work is `Packages/`/CONTRACT territory requiring owner approval.
- Reviewer variance is roughly plus-or-minus 2 items per 24-item batch; single-batch PASS differences of 1-2 items (including the cycle 5 pattern-match best and the taught held-out drop) should be read as noise-level, which is why the plateau and ship rules were applied to best-so-far and pre-stated thresholds rather than to single-batch deltas.
