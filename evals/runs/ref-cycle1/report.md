# Reference-pattern cycle 1 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: d029230 (cycle 0 baseline). This cycle is the Phase 1 teach: the change under test for the whole cycle.

## The one improvement

Replace the Direction variety prose in `ai/prompts/system.md` with a compact Reference patterns section (8 families distilled in `ai/references/patterns.md`, exactly one pattern per widget chosen from the subject, photo-to-tinted-field translation, cross-family pill/freshness/zero-count/done-goes-quiet elements), and grow `ai/prompts/examples.json` from 6 to 12 checker-clean examples covering every family (added focus, water-tracker, date-tile, world-clock, now-playing, moon from the hand-authored `lang/examples/` set). Prompt bundle rebuilt with `scripts/build-prompts.ts`; `ai/prompts.test.ts` updated for the 12-example count. System prompt grew about 3 percent in words; the example messages double. Suite green at 292 tests after the rebuild.

## Batch and generation

Same 24 prompts as cycle 0 (`evals/runs/ref-cycle1/prompts.json`). Generation route unchanged: one fresh subagent per item on `ember-go/muse-ember-1.1-free#max`, exact `buildRequest` dumps, one design file each, no checker repairs. Result: 24 of 24 checker-valid finals, all first-try. Fit warnings: 1 (`contrast-gradient` estimate on `ref-f6-harbour` small background). Total warnings: 1; 23 of 24 items warning-free. Details in `summary.md` here; raw results and designs local and gitignored.

## Blind scoring

Four fresh subagents, same protocol as cycle 0 (prompts, contact sheets, checker rows, catalog entries, Borrow lines; no rationale, batch label, or prior scores).

Score: 20 of 24 PASS (83%), up from 18 of 24 (75%) at baseline. Pattern-match: 23 of 24, up from 19 of 24. Hard gates unchanged: 100 percent checker-valid finals, 1 fit warning, suite green. This is objective improvement under the loop definition.

Fixed since baseline:

- `ref-f3-departures`: PASS. Fixed columns, next-train line, and counted overflow now agree; no contradictory stamp.
- `ref-f6-harbour`: PASS. One low bottom scene strip with gradient sky and ridges, text whole and clear.
- `ref-f6-coast-time`: PASS at every size. Time and date whole above the scene, no text on any band.
- `ref-f7-spending`: PASS. Bars now anchor at a fixed left pitch per row and the hero total equals the sum of the four amounts.

New failures (both checker-clean, both regressions from baseline passes):

- `ref-f3-birthdays`: footer "All before Dec 26" contradicts a "16 days" row at the Dec 13 batch date (Dec 13 + 16 days is Dec 29).
- `ref-f5-budget-pace`: words say 225 under plan, but the green bar segment sits right of the plan tick, reading as over pace.

Repeat failures:

- `ref-f1-sunset-countdown`: pattern now correct (hero numeral plus sun glyph, no dome over text), but the value is still negative and contradictory: "-72:00 hours to go" beside "Sunset at 5:30 PM".
- `ref-f6-garden`: still an inset side panel, and "Ripening now" is sliced across a dark ridge band, near-illegible in light mode.

Pattern-match failures: 1 of 24 (garden). The other three failures are pattern-correct designs whose printed values or bar encoding contradict their own text.

## Warning analysis

One fit warning (`ref-f6-harbour`, gradient-stops estimate). Sunset's negative duration, the birthdays footer date, the budget-pace bar position, and garden's sliced text are all checker false negatives.

## Next cycle

Cycle 2 targets the value-coherence cluster (sunset, birthdays, budget-pace: three failures, one class): derived claims must be recomputed from the rendered values, durations must never render negative, and a progress/pacing fill must start at the track's left edge and stop at the spent proportion relative to its marker. Garden's scene-panel failure is the remaining pattern-match failure and is held for a later focused cycle if it recurs.

## Status

Cycle 1 improves objective scores (PASS 18 to 20 of 24, pattern-match 19 to 23 of 24) with no hard-gate regression. Loop continues. Artifacts: prompts at `evals/runs/ref-cycle1/prompts.json`, this report, `summary.md` here; renders under `out/ref-cycle1-sheets/`; raw results and designs local and gitignored under `evals/runs/ref-cycle1-raw/`.
