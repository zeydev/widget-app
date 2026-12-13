# Reference-pattern cycle 2 QA report, Sill widget generation pipeline

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 85a8f94 (cycle 1). This cycle is one focused improvement: value coherence.

## The one improvement

Extend the comparative-claim rule in `ai/prompts/system.md` with three bullets: recompute every derived value from the rendered values in every size (footer date claims from day counts, totals from parts, remaining from goal minus spent, under/over pace from spent, plan, and bar); never render a negative duration (bounded `countdown.hours`/`minutes` for time-until heroes, passed-state words when `countdown.isPast`); progress and pacing fills anchor at the track start with the plan tick at the plan proportion, never centred or floating past the marker. Prompt bundle rebuilt; suite green at 292 tests.

## Batch and generation

Same 24 prompts (`evals/runs/ref-cycle2/prompts.json`), same subagent generation route on `ember-go/muse-ember-1.1-free#max`, no checker repairs. Result: 24 of 24 checker-valid finals, all first-try, on the first attempt everywhere (one generator subagent needed a finish-now nudge to write its file; the design itself was attempt 1). Fit warnings: 3, up from 1 in cycles 0 and 1 (`text-overflow` estimates on two `ref-f5-budget-pace` footer lines at 98pt, render-verified whole in both modes by the coordinator pass; one `contrast-low` on `ref-f6-garden`). Total warnings 3; 22 of 24 items warning-free. Details in `summary.md` here.

## Blind scoring

Four fresh subagents, same protocol as cycles 0 and 1.

Score: 16 of 24 PASS (67%), down from 20 of 24 in cycle 1 and 18 of 24 at baseline. Pattern-match: 23 of 24, unchanged from cycle 1. By the loop definition (pass-rate rises with no hard-gate regression) cycle 2 is not an objective improvement: PASS fell and fit warnings rose from 1 to 3. This is the first consecutive no-improvement cycle; the stop rule needs four.

What the fix did and did not do, item by item for its target cluster:

- `ref-f5-budget-pace`: PASS (was FAIL in cycle 1). Fill now starts at the track start and ends before the plan tick; 780 spent, 220 under the 1,000 plan, 2,320 left of 3,100 all close. The two fit warnings on this item are checker estimates; both lines render whole.
- `ref-f1-sunset-countdown`: still FAIL, third failure mode in three batches. The negative duration is gone ("Sunset passed at 5:18 PM today"), but the reviewer fails it for having no time-remaining hero or arc and a stray bottom band: the passed state answers a question the prompt did not ask.
- `ref-f3-birthdays`: still FAIL, new mode. The footer date contradiction is gone, but a row now reads "-1 days" for an upcoming birthday. The cycle 2 rule bound countdown durations, not invented static day-count literals in `data`.

Failures outside the target cluster:

- `ref-f4-commute` (new): large route line stops short of the destination dot, which floats detached and misaligned with its label.
- `ref-f6-harbour`, `ref-f6-garden`, `ref-f6-coast-time`: all FAIL under this cycle's reviewer on scene construction: tall inset panels instead of low edge strips, glyphs and status text on bands, garden contrast 2.54:1. The same three items scored 0/3, 2/3, and 0/3 across cycles 0, 1, and 2 under three different fresh reviewers, so scene items carry high reviewer variance as well as a real construction weakness.
- `ref-f7-device` (new): trailing amount column is centre-aligned with measurable edge drift instead of a fixed right-aligned column.
- `ref-f7-spending` (new): header glyph renders as an unexplained solid rectangle in the web renderer.

## Warning analysis

Three fit warnings (two overflow estimates on budget-pace footers that render whole, one garden contrast estimate that the reviewer confirmed on the render). Sunset's missing duration hero, birthdays' -1 days, commute's detached dot, and device's drifting column are checker false negatives.

## Next cycle

Cycle 3 targets scene construction, the only family with repeated failures in every batch: a scene is a full-width strip built as the last block of the root stack at the bottom edge, with explicit height inside budget, no inset frame or padding around it, and no text inside the scene (status lines live in the text block above it). The negative-literal mode (birthdays) and the sunset passed-state mode are recorded as remaining gaps for a later cycle; neither is hidden by this choice.

## Status

Cycle 2 does not improve objective scores and is recorded as the first no-improvement cycle. The value-coherence rule stays (it fixed its clearest target and negative rendered durations are defects regardless of this batch's reviewer draw), and the loop continues to cycle 3. Artifacts: prompts at `evals/runs/ref-cycle2/prompts.json`, this report, `summary.md` here; renders under `out/ref-cycle2-sheets/`; raw results and designs local and gitignored under `evals/runs/ref-cycle2-raw/`.
