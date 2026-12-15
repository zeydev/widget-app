# Parity cycle 12 QA report: full production shape end-to-end (fresh batch, bar-protocol measurement)

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 7abbfb5 (parity cycle 11). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Eval-only cycle; no code changes. This is the first batch measured exactly as production ships: generate → checker/fit repair (simulated by checker-validity gating) → vision revision ×2 → vision judge over checker-passing versions → independent blind scoring of the one shipped final per item.

## Method

2 fresh samples per item (16 generations, delegates on `ember-go/muse-ember-1.1-free#max`). Each went through two vision-revision rounds (32 revision delegates viewing renders + references). Checker gating as production does: originals 16/16 valid, rev1 16/16, rev2 14/16 — both invalid rev2s are word-poster heroes at 100pt/108pt over the 96pt text-size limit, excluded from judging exactly as `judgeSelect` excludes them (it only collects checker-passing versions). Eight judges (one per item, rotated labels A–F) picked one final per item from the 4–6 valid versions. Four fresh reviewers scored only the 8 finals, blind to versions and picks.

Judge picks: sunset s1-rev2, weather s1-rev1, poster s2-rev1, battery s2-rev2, harbour s1-rev2, garden s2-rev1, budget s1-rev2, door s2-rev2. Judge-scale scores for picks: 7, 6, 6.5, 9, 7, 7, 8, 7.5 (mean 7.25).

## Results (independent scoring of finals)

| Item | Final | Independent score | Judge's score |
|---|---|---:|---:|
| ref-f1-sunset-countdown | s1-rev2 | 6 | 7 |
| ref-f2-weather-coat | s1-rev1 | 5 | 6 |
| ref-f1-word-poster | s2-rev1 | 4 | 6.5 |
| ref-f1-battery | s2-rev2 | 6 | 9 |
| ref-f6-harbour | s1-rev2 | 5 | 7 |
| ref-f6-garden | s2-rev1 | 4 | 7 |
| ref-f5-budget-pace | s1-rev2 | 7 | 8 |
| ref-f8-front-door | s2-rev2 | 6 | 7.5 |
| **Mean** | | **5.38** | 7.25 |

Bar: not met (needs ≥8.5 mean, ≥7 floor, twice consecutively; this is batch one at 5.38 with floor 4).

Two measured facts dominate the reading:

1. **Judges are systematically optimistic** by about +1.9 against independent scorers on the same renders (poster: judge 6.5 → independent 4; battery: 9 → 6; garden: 7 → 4). Pick quality is still real (finals beat the blind-generation band of 4.5–4.9 on most items), but judge scores cannot be reported as craft scores, and the judge's argmax is anchored to what the generating model finds salient, which underweights dead ground and missing illustration — the exact defects independent reviewers punish hardest.
2. **The hero-fill rule now collides with the 96pt text limit.** Both poster rev2s overshot (100pt, 108pt) trying to fill the large tile width and were excluded, shrinking the poster pool to rev1 versions whose dead-ground defect the judge then underweighted. The prompt teaches an 80-percent width floor with no ceiling; at large canvas the floor exceeds the limit for serif words. Teaching fix: cap hero size at the limit and use `minimumScaleFactor` to fit, or use a sans poster face whose narrower glyphs reach the floor under 96pt.

Per-item independent readings: budget 7 is the pipeline's best (pace line + pill now reproduce), sunset/door/battery 6, weather/harbour 5, poster/garden 4. Garden's judge pick (s2-rev1, four massed vines) still reads as clip-art repetition to an independent reviewer; poster's pick has no illustration at all.

## Next cycle

Cycle 13, three measured changes, one fresh batch (×2 samples/item, same pipeline):

1. **Poster teaching**: word-of-the-day pattern gains the illustrating-scene construction (full-bleed scene node under a tight top-left type block, as the cycle 10 round-2 poster that paired-scored +1), and hero sizes are taught against the 96pt cap with `minimumScaleFactor` instead of raw font size.
2. **Judge calibration**: the production judge prompt gains the independent reviewers' defect weights (dead ground and missing illustration called out by name, scores anchored: "a version with a third of the tile empty cannot exceed 5"), and the judge pool grows to 3 samples × 3 stages = 9 versions per item for poster/battery/weather (the items with the largest judge/independent gaps).
3. **Garden massing**: scene teaching for garden subjects specifies overlapping plant clusters (3–5 plants with varied heights sharing one bed line) instead of evenly spaced specimens — the repetition defect independent reviewers name.

Success criterion: shipped finals mean above 5.38 with floor at least 5, second batch pending.

## Status

Parity cycle 12: full-pipeline finals 5.38/10 independent (floor 4), bar batch one not met. Checker: orig 16/16, rev1 16/16, rev2 14/16 valid (2 poster font-limit exclusions). Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity12s{1,2}-sheets/`, `out/parity12s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity12-raw/`; request dumps under `out/parity12-requests/`.
