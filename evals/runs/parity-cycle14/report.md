# Parity cycle 14 QA report: scene texture subjects, sunset headline, judge ensemble

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8552ebe (parity cycle 13). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Scene texture subjects** (`lang/types.ts`, `lang/schema.json`, `lang/checker.ts`, `lang/render.ts`, Swift mirror, docs, `ai/prompts/language.md`): `mound` (shaded ground dome seated on baseY, for beds and mossy masses) and `lantern` (grounded post, glowing head with halo and cap — the single warm focal point of a dusk scene). One new checker test plus render assertions; generation delegates used mounds in garden revisions this cycle.
2. **Sunset headline teaching** (`ai/prompts/system.md`): countdown-to-a-daily-event inverts the hero pattern — the arc/sky picture is the hero filling the tile and the countdown is a small centered headline over it, never an oversized numeral with the arc squeezed below.
3. **Judge ensemble** (eval method; productionized next cycle): two independent judges per item with different version rotations, pick by summed scores, ties broken by the higher single-judge maximum.

Suite 319 green. Swift mirror written, not compiled on this box.

## Batch and scoring

Fresh pipeline batch, same shape as cycle 13 but 2 samples/item (16 generations → 16 rev1 → 16 rev2; checker 16/16, 16/16, 16/16 valid — the 96pt cap teaching held, zero exclusions). Dual calibrated judges per item (rotated labels, summed scores): sunset s2-rev2 (12), weather s2-rev1 (14, tie-break on single-judge max 8), poster s1-rev2 (15), battery s1-rev2 (15), harbour s2-rev1 (13), garden s1-rev2 (14, tie-break on single-judge max 8), budget s2-rev2 (15), door s2-rev2 (13). Both judges agreed on the top pick for 5 of 8 items. Independent blind scoring of the 8 finals:

| Item | Cycle 13 final | Cycle 14 final | Independent |
|---|---:|---:|---:|
| ref-f1-sunset-countdown | 5 | s2-rev2 | 6 |
| ref-f2-weather-coat | 6 | s2-rev1 | 7 |
| ref-f1-word-poster | 6 | s1-rev2 | 6 |
| ref-f1-battery | 7 | s1-rev2 | 7 |
| ref-f6-harbour | 3 | s2-rev1 | 3 |
| ref-f6-garden | 4 | s3-rev1* | 4 |
| ref-f5-budget-pace | 5 | s2-rev2 | 7 |
| ref-f8-front-door | 7 | s2-rev2 | 8 |
| **Mean** | **5.38** | | **6.00** |

*Cycle 13 garden pick for reference.

Mean rises 5.38 → 6.00 on the third consecutive full-pipeline batch. Six items at 6–8; the floor is harbour (3) and garden (4), both scene items, and both for composition reasons the current teaching does not reach:

- **Harbour**: independent reviewers consistently treat the Lumy borrow (sun-path arc with position marker + countdown headline) as the harbour item's signature, not only the Widgetsmith photo bleed. Every harbour final ships the photo composition without the arc encoding and is capped by reviewers for it, across all cycles. The item's two references pull in different directions and the prompt never tells the generator to carry both.
- **Garden**: reviewers want the WidgetGarden borrow implemented as composition (tiny corner pill inside the artwork, one focal lantern light, plants massed on a shared bed inside the frame), while generations keep producing a three-line text block over evenly spaced stake pictograms whose bases run off the bottom edge. Mound/lantern subjects exist now but the composition recipe is not taught.

## Next cycle

Cycle 15:

1. **Harbour composition teaching**: harbour-at-sunset carries both borrows — full-bleed scene with the sun-path arc drawn across the sky (gradient stroke path over the scene, sun marker seated on it) and the countdown headline in the quiet band. Teach as one construction in family 6.
2. **Garden composition recipe**: corner pill status inside the artwork (small capsule, one line), lantern as the single warm focal at the bed corner, plants massed center-right on mound beds with bases inside the frame, headline demoted to a small eyebrow. Teach as one construction.
3. **Judge ensemble in production**: `judge.md` returns per-version scores; `judgeSelect` runs the judge `judgeRounds` times (default 1, eval measured 2) and picks by summed scores. Tests updated.

Success criterion: finals mean above 6.0 with floor at least 5 (harbour/garden are the whole game now).

## Status

Parity cycle 14: finals 6.00/10 independent (floor 3), bar batch not met. Checker 48/48 valid across stages. Suite 319 green. Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity14s{1,2}-sheets/`, `out/parity14s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity14-raw/`; request dumps under `out/parity14-requests/`.
