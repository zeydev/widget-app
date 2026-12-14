# Reference-pattern cycle 3 QA report, Sill widget generation pipeline

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 51d7596 (cycle 2). This cycle is one focused improvement: scene-strip construction.

Target bar for the loop, stated explicitly here and not lowered: blind PASS at least 22 of 24 with pattern-match at least 23 of 24, 100 percent checker-valid finals, at most 1 fit warning, and suite green, on two consecutive fresh batches. Plateau is measured against the best score so far (20 of 24 PASS, cycle 1), not against the previous cycle alone.

## The one improvement

Extend family 6 in the Reference patterns section of `ai/prompts/system.md` with fixed construction: the scene is the final block of the root vstack (or bottom-aligned in a zstack) spanning the full inner width with its base at the bottom padding, under an explicit frame-height budget (about 30 points at small, a quarter of tile height at medium and large); never an inset panel (no padding frame, corner-radius card, background panel, or side margins, no floating framed picture); a side scene only as a full-height column touching the tile edge; no text node inside the scene stack (status lines live in the text block above); if the scene cannot read inside its budget, cut planes or the focal element, never the text size. Prompt bundle rebuilt; suite green at 292 tests.

## Batch and generation

Same 24 prompts (`evals/runs/ref-cycle3/prompts.json`). Generation route: one fresh subagent per item on `ember-go/muse-ember-1.1-free#max`. Five items whose first subagents hit provider `auth_unavailable` errors were regenerated with fresh subagents (three via T3 delegates after native spawns began returning a provider training-data error); front-door and coast-time each landed from two generator attempts, scored as generated once. No checker repairs. Result: 24 of 24 checker-valid finals. Fit warnings: 1 (the recurring `text-overflow` estimate on a `ref-f5-budget-pace` header line, render-verified whole). Total warnings 1; 23 of 24 items warning-free.

## Blind scoring

Four fresh subagents via T3 delegates on `ember-go/muse-ember-1.1-free#max`, same protocol (prompts, sheets, checker rows, catalog entries, Borrow lines; no rationale, batch label, or prior scores).

Score: 20 of 24 PASS (83%), up from 16 of 24 in cycle 2 and equal to the cycle 1 best. Pattern-match: 23 of 24, equal to cycles 1 and 2. Hard gates recovered: 100 percent checker-valid, fit warnings back to 1, suite green. Against the best-so-far bar this cycle is flat (20 of 24 equals cycle 1), so it counts as the second consecutive cycle without improvement over the best, after cycle 2.

Scene results, the cycle target: `ref-f6-harbour` PASS (low clear strip, gradient sky, overlapping ridges, hero unobstructed) and `ref-f6-coast-time` PASS (clock clear above a low strip at every size), both failed at cycle 2 under a stricter reviewer and at baseline. `ref-f6-garden` still FAILs, on new defects: the sun disc is sliced by ridge planes into a semicircle protruding into the green field, three tomato dots float unsupported on the horizon, the scene reads as generic hills rather than a garden, and a large empty void sits between hero text and strip. The construction rule fixed panel geometry; focal-element seating remains.

Other failures:

- `ref-f1-sunset-countdown`: FAIL for the fourth consecutive batch, third mode: no countdown numeral or arc, "Sunset passed" words instead of a duration. The invented countdown target keeps landing in the past relative to the render date.
- `ref-f2-streak-track` (new): hero shrunk to the top-left with a large void, an illegible square header glyph, awkward sentence wrap.
- `ref-f4-commute` (new): overflow counts contradict across sizes (medium says four more trains after the next; large lists four later trains plus "4 more trains this morning", implying eight more), and the small label "Leave for the" dangles incomplete. Pattern and columns are correct; the same total does not reconcile across sizes.

Fixed since cycle 2: birthdays PASS (rows whole, three shown matches three upcoming), budget-pace PASS again with all arithmetic closing, device and spending PASS again (device was failed at cycle 2 on column drift).

## Warning analysis

One fit warning (budget-pace header estimate, render-verified whole). Sunset's missing duration hero, streak-track's void and square glyph, commute's cross-size overflow contradiction, and garden's sliced sun are checker false negatives.

## Next cycle

Cycle 4 targets invented-literal coherence, the cluster behind sunset (target date in the past for a today event), commute (overflow totals that do not reconcile across sizes), and the cycle 2 birthdays "-1 days" mode: every literal the model invents (dates, clock times, counts in `data`) must agree with the batch date in the request, with each other, and across every size of the same design. Garden's focal seating is recorded as the remaining scene gap after cycle 4.

## Status

Cycle 3 recovers cycle 1's best score (20 of 24 PASS, 23 of 24 pattern-match, 24/24 checker-valid, 1 fit warning) but does not exceed it. Second consecutive cycle without improvement over the best; target bar (22/24 twice) not met. Loop continues to cycle 4. Artifacts: prompts at `evals/runs/ref-cycle3/prompts.json`, this report, `summary.md` here; renders under `out/ref-cycle3-sheets/`; raw results and designs local and gitignored under `evals/runs/ref-cycle3-raw/`.
