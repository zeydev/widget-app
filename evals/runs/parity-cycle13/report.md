# Parity cycle 13 QA report: poster illustration, hero cap, judge calibration, larger pools

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 5adc975 (parity cycle 12). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Poster teaching** (`ai/prompts/system.md`): a word of the day at large now carries a full-bleed illustrating scene node under a tight top-left type block; bare type on flat ground is named as a failure. Hero sizes are taught against the 96pt checker cap with `minimumScaleFactor` fitting instead of raw oversize.
2. **Garden massing teaching**: scene plants mass as 3–5 varied overlapping specimens on one bed line; evenly spaced specimens named as clip-art failure.
3. **Judge calibration** (`ai/prompts/judge.md`): score anchors from independent review — over a third dead ground caps at 5, missing subject illustration caps at 5, absent signature encoding caps at 6, garbled required words cap at 4.
4. **Larger judge pools**: 3 samples × 3 stages (orig/rev1/rev2) for weather, poster, battery, garden (9 versions, poster 8 after one exclusion); 2 samples for the rest (6 versions).

Suite 318 green (one em-dash prompt lint caught and fixed).

## Batch and scoring

20 generations → 20 rev1 → 20 rev2 (all delegates on `ember-go/muse-ember-1.1-free#max`). Checker validity: orig 20/20, rev1 20/20, rev2 19/20 (s3 poster rev2 again over the 96pt cap at 112pt despite the new teaching; excluded from its pool as production does). Calibrated judges picked: sunset s2-rev2, weather s1-rev2, poster s3-rev1, battery s3-rev2, harbour s1-rev2, garden s3-rev1, budget s2-rev2, door s2-rev1 (judge-scale mean 7.13). Independent blind scoring of the 8 finals:

| Item | Cycle 12 final | Cycle 13 final | Independent |
|---|---:|---:|---:|
| ref-f1-sunset-countdown | 6 | s2-rev2 | 5 |
| ref-f2-weather-coat | 5 | s1-rev2 | 6 |
| ref-f1-word-poster | 4 | s3-rev1 | 6 |
| ref-f1-battery | 6 | s3-rev2 | 7 |
| ref-f6-harbour | 5 | s1-rev2 | 3 |
| ref-f6-garden | 4 | s3-rev1 | 4 |
| ref-f5-budget-pace | 7 | s2-rev2 | 5 |
| ref-f8-front-door | 6 | s2-rev1 | 7 |
| **Mean** | **5.38** | | **5.38** |

Same mean, redistributed: poster +2 and battery/weather/door +1 (illustration teaching and larger pools worked where aimed), budget −2 and harbour −2 (judge picks that independent reviewers score much lower — harbour's pick lacks the Lumy arc/countdown encoding this reviewer treats as signature, budget's pick buries its endpoint dot under an oversized pill). Garden unchanged at 4 despite massing teaching (the rev1/rev2 garden samples did mass plants; independent reviewers still read flat clip-art repetition and a missing corner pill/diorama depth).

Judge calibration narrowed but did not close the judge/independent gap (judge mean 7.13 vs independent 5.38; harbour judge 6 vs independent 3). Single-judge selection variance is now a measured error term: with 6–9 versions per item, the pick is only as good as one judge's taste alignment with independent reviewers.

## Next cycle

Cycle 14, three stacked changes on a fresh batch (same shape as cycle 13 for comparability):

1. **Judge ensemble**: two independent judges per item, pick by summed scores. Halves single-judge variance at trivial cost; directly targets the harbour/budget pick misses.
2. **Scene texture subjects**: add `mound` and `lantern` subjects to the scene node (shaded ground masses and a glowing focal light) so garden/harbour depth stops being flat bands; Swift mirror included.
3. **Sunset headline teaching**: countdown-to-sunset pattern states the arc is the hero and the countdown is a small centered headline over it (Lumy's hierarchy), not an oversized numeral with the arc as footnote.

Success criterion unchanged: shipped finals mean above 5.38 with floor at least 5, two consecutive batches for the bar.

## Status

Parity cycle 13: finals 5.38/10 independent (floor 3), bar batch not met. Checker: orig 20/20, rev1 20/20, rev2 19/20 valid. Suite 318 green. Artifacts: this report, `summary-s{1,2,3}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity13s{1,2,3}-sheets/`, `out/parity13s{1,2,3}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity13-raw/`; request dumps under `out/parity13-requests/`.
