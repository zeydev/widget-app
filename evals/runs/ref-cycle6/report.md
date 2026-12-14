# Reference-pattern cycle 6 QA report: held-out variety experiment, Sill widget generation pipeline

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 08fcf1b (cycle 5). This cycle pivots from tuning on the 24 reference prompts to a held-out variety experiment, per owner direction: hard gates first (100 percent checker-valid, fits, contrast), variety second, pattern-match third. Patterns are starting structures to mutate, not molds.

## Held-out set

12 new prompts with subjects never used for teaching and not in `evals/reference-prompts.json`: chess puzzle, sourdough feeding, podcast remaining, aurora strength, ferry times, houseplant watering, library books due, car charge and miles, marathon miles, newborn feeds, tidal pool walk (size ladder), allotment jobs (size ladder). Full list with intents and families at `evals/heldout-prompts.json` (copy in this folder as `prompts.json`). Held-out outputs were never added to the few-shot examples: no leakage. Generation route as before: one fresh subagent per item on `ember-go/muse-ember-1.1-free#max` via T3 delegates, exact `buildRequest` dumps, designs scored as generated, no checker repairs. One taught-batch reviewer failed on a provider error and was relaunched fresh with the same protocol.

## Baseline (cycle 5 prompt, held-out 12)

Checker: 12/12 valid finals, 2 fit warnings (one contrast, one overflow estimate), 10/12 warning-free. Blind review (3 fresh reviewers x 4 items, PASS criteria plus variety 0-8 per item on ground/alignment/type/structure): PASS 9/12, pattern-match 10/12, variety mean 2.58/8 (dimension totals over 12 items: ground 13, alignment 6, type 1, structure 10). Failures: chess board replaces the family 1 hero numeral; library books on a lone sliced square glyph; tidal pool large inverts the ladder (one walk row where medium shows three, oversized inset scene panel). Type treatment was near-zero across the set: default sans almost everywhere, top-left label-hero-footer skeletons predominant. Summaries in `summary-baseline.md`; renders under `out/held-baseline-sheets/` (local, gitignored like other sheet output).

## The one improvement (taught run)

Two changes, then reverted (see verdict):

1. Skeleton mutation rules in `ai/prompts/system.md`: patterns named as structures to mutate; a five-skeleton menu (top-anchored for neutral utility only, bottom-anchored, side-rail, full-bleed field, centered poster) chosen from the subject; ground follows the subject world; type treatment follows the subject; alignment follows the skeleton; an explicit anti-default check (if two subjects would produce the same skeleton, ground, alignment, and type, mutate further); all hard rules restated as binding every skeleton.
2. Two contrasting-skeleton few-shot examples (12 to 14; count assertion in `ai/prompts.test.ts` updated): a side-rail small (hstack rail with sun glyph and UV count, main column verdict; prompt "uv index, one word") and a bottom-anchored small (frame-anchored block low on a dark field; prompt "what time is sunrise"). Both hand-built, checker-clean, render-verified before use. Prompt bundle rebuilt; suite green at 292 tests. System prompt grew from 62,881 to 64,389 characters (two examples plus the skeleton paragraph).

## Taught run (same held-out 12)

Checker: 12/12 valid finals, 0 warnings, 12/12 warning-free (baseline had 2 fit warnings). Blind review, same protocol, fresh reviewers, blind to baseline/taught labels: PASS 8/12, pattern-match 11/12, variety mean 2.50/8 (ground 11, alignment 5, type 2, structure 9). Per subset: A 2/4 PASS variety 3.0 (baseline A 3/4, 2.75), B 3/4 PASS variety 2.5 (baseline B 3/4, 2.25), C 3/4 PASS variety 2.0 (baseline C 3/4, 2.75).

What changed item by item:

- Fixed: tidal pool ladder now reconciles at every size (large lists five stops with footer and a low strip; failed at baseline on the inverted ladder and inset panel, failed taught only on a star glyph sliced by the pool ellipse in its scene); library books pass with serif titles (type treatment 2, the only type-dimension improvement in either batch); pattern-match rose net (chess still the sole pattern failure in both batches).
- Regressed: sourdough hero ellipsises ("2h 15...") on the render despite 0 checker warnings, a checker false negative the hard rules name explicitly; houseplants fail on "Due Sunday" against a Sunday header date and on centered names drifting from the glyph column.
- Variety by dimension: type treatment improved only marginally (library serif, 1 to 2 total points over 12 items); ground and structure scored flat to lower under the taught reviewers, who were stricter on pale tints than the baseline reviewers. Within reviewer noise, variety did not move.

## Ship verdict: criterion not met, change reverted

Stated ship criterion: taught run stays 100 percent checker-valid with low fit warnings (met: 12/12, 0 warnings, better than baseline), PASS drops by at most 1 versus the held-out baseline (met exactly: 9/12 to 8/12), and variety improves (not met: 2.50/8 versus 2.58/8, flat within noise). Because the criterion is conjunctive, the mutation rules and the two new examples were reverted: `ai/prompts/system.md`, `ai/prompts/examples.json`, and `ai/prompts.test.ts` restored to the cycle 5 commit (08fcf1b) and `ai/prompts.gen.ts` rebuilt byte-identical to cycle 5 (suite green at 292 tests, verified after revert). The experiment record (this report, both summaries, held-out prompts, sheet paths below) is committed; the prompt itself is unchanged from cycle 5. No further tuning cycle on the same 24 prompts was run.

## Status

Cycle 6: held-out baseline 9/12 PASS, pattern 10/12, variety 2.58/8, checker 12/12 with 2 fit warnings. Held-out taught 8/12 PASS, pattern 11/12, variety 2.50/8, checker 12/12 with 0 warnings. Verdict: variety teach does not ship; cycle 5 prompt retained as best known. Phase 4 lock-in follows in the final report (`evals/runs/ref-final/report.md`). Artifacts: prompts at `evals/runs/ref-cycle6/prompts.json` and `evals/heldout-prompts.json`; renders under `out/held-baseline-sheets/` and `out/held-taught-sheets/`; raw results and designs local and gitignored under `evals/runs/held-baseline-raw/` and `evals/runs/held-taught-raw/`; request dumps under `out/held-baseline-requests/` and `out/held-taught-requests/`.
