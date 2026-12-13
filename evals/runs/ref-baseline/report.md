# Reference-pattern baseline QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 9b7ad19 (cycle 136 final record). This batch measures the pre-teach generator (6-example bundle, Direction variety prose in `ai/prompts/system.md`) on the new reference-mapped prompts, before the Reference patterns teach lands. It is the "before" half of the before/after comparison; the teach itself is cycle 1.

## Batch and generation

24 creates at `evals/reference-prompts.json` (copy at `evals/runs/ref-baseline/prompts.json`), eight pattern families with three prompts each, mapped to reference categories in `ai/references/patterns.md`.

Generation route: one fresh subagent per item on `ember-go/muse-ember-1.1-free#max` (Go Responses route, variant max), each receiving the exact `buildRequest` system+messages dump for its prompt (`scripts/dump-request.ts`) and writing one design file. The first attempt via `scripts/eval.ts` (opencode serve) was abandoned: the provider returned repeated `provider.invalid-output` errors and 300s timeouts (4 of 5 items failed in one sequential chunk), while the subagent route produced 24/24 designs. No checker repairs were applied in either batch of this loop: checker-valid designs stand as generated, warnings recorded as generated, so attempt counts are 1 for every item in scored batches. Checker errors, if any appear in later cycles, get one repair subagent and are recorded as attempt 2.

Result: 24 of 24 checker-valid finals. Fit warnings: 1 (`text-overflow` estimate on `ref-f3-departures` medium header). Total warnings: 1; 23 of 24 items warning-free. Details in `summary.md` in this folder; full results and designs stay local and gitignored (`evals/runs/ref-baseline-raw/`).

## Blind scoring

Four fresh subagents on `ember-go/muse-ember-1.1-free#max` (subsets of 6, families 1-2, 3-4, 5-6, 7-8) scored only the prompts, rendered contact sheets, checker rows, pattern-catalog entries, and reference Borrow lines. They did not see any change rationale, batch label, or prior scores. PASS requires correct pattern, one clear hero with all words whole, coherent decoration, and quality matching or beating the reference Borrow lines.

Score: 18 of 24 PASS (75%). Pattern-match: 19 of 24.

Failures, all checker-clean (zero warnings except departures' one fit estimate):

- `ref-f1-sunset-countdown` (family 1): decorative dome covers the hero numeral's last digit and truncates the lower line to "sunset has passe"; values render as negative `-72:-30`, so the widget does not answer "how long until sunset". Three P0 defects.
- `ref-f3-departures` (family 3): fixed columns and next-train line present (pattern-match yes), but times contradict: a 09:30 stamp after every listed departure, an 08:42 row still "Boarding", and "Next train in 6 min" matching neither. One P0.
- `ref-f6-harbour`, `ref-f6-garden`, `ref-f6-coast-time` (family 6): all three scenes are floating inset panels with empty field below or detached clip-art elements over a band, not edge-anchored strips clear of text. Three P0s. Family 6 is 0 of 3 at baseline.
- `ref-f7-spending` (family 7): Food, Travel, and Books bar fills are centred fragments on their tracks while Housing fills its whole track, so bar starts drift by row and misread against the printed amounts. One P0.

The other 18 items pass, including every family 4 size ladder, every family 5 progress encoding (ring fill matches 400/800, dot count matches footer, pace bar consistent), and every family 8 quiet small tile.

## Warning analysis

One fit warning total (`ref-f3-departures`, text-overflow estimate at its medium header). The sunset-countdown dome overlap, the floating scene panels, and the centred spending bars are checker false negatives: zero warnings never prove quality, and blind rendered scoring remains the gate, as in cycle 136.

## What cycle 1 must fix

The Reference patterns teach (cycle 1) targets exactly the failure clusters: family 1 forbids a scene beside the hero numeral; family 6 defines the scene as an edge-anchored strip with its base at the tile edge; family 7 defines bars at a fixed pitch anchored alike per row; family 3 keeps fixed columns. Departures-style time contradiction is a data-coherence failure of a kind the existing comparative-claim rule covers only for superlatives; if it recurs in cycle 1 it gets its own focused cycle.

## Status

Baseline recorded. Suite green at 292 tests before and after the baseline batch (no generator files changed for this batch). Artifacts: prompts at `evals/runs/ref-baseline/prompts.json`, this report, `summary.md` in this folder; renders under `out/ref-baseline-sheets/` (per-item PNGs plus sheet-1 to sheet-6); raw results and designs local and gitignored under `evals/runs/ref-baseline-raw/`.
