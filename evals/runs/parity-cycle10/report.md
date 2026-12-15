# Parity cycle 10 QA report: second vision-revision round (diminishing returns measured)

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 227b0c8 (parity cycle 9). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Eval-only cycle; no code changes.

## Method

The cycle 9 round-1 revised designs (8/8 checker-valid) went through a second vision revision pass: delegate per item viewed round-1 renders plus the reference and rewrote the design. Checker on round-2 output: 8/8 valid, 2 fit warnings. Scoring: four fresh reviewers, paired round-1 vs round-2 per item, same rubric and caps as cycle 9.

## Results

| Item | Round 1 | Round 2 | Delta |
|---|---:|---:|---:|
| ref-f1-sunset-countdown | 5 | 6 | +1 |
| ref-f2-weather-coat | 6 | 5 | −1 |
| ref-f1-word-poster | 5 | 6 | +1 |
| ref-f1-battery | 6 | 7 | +1 |
| ref-f6-harbour | 5 | 6 | +1 |
| ref-f6-garden | 5 | 4 | −1 |
| ref-f5-budget-pace | 5 | 7 | +2 |
| ref-f8-front-door | 6 | 7 | +1 |
| **Mean** | **5.38** | **6.00** | **+0.63** |

Six items up, two down. Round 2 still nets positive (+0.63 vs round 1's +1.44), with budget the standout (dashed pace projection, pointer pill, restored "$ left" hero: 5 → 7). The regressions are instructive: weather round 2 detached the degree glyph to a superscript and orphaned "coat." on its own line; garden round 2 shrank the plants and turned the corner pill into a 182×26 capsule under the headline. Neither regression trips the checker — production's current fallback (accept revision iff checker-clean) would ship both. Revision is not monotone; each round is a fresh draw from a distribution centered on better-than-blind output, not a ratchet.

Cumulative picture across the three generations of the cycle 9 starting samples (paired scales differ per cycle, so read deltas, not levels): originals 4.88 → round 1 +1.44 → round 2 +0.63. Marginal value is decaying roughly by half per round; a third round plausibly adds ~+0.3. The remaining gaps after round 2 are reference-fidelity limits (flat bands vs photographic/diorama texture, Lumy's glow, Copilot's currency framing) rather than broken geometry.

## Next cycle

Cycle 11 tests portfolio selection with a vision judge instead of more revision rounds: fresh judges score all three existing versions per item (original, round 1, round 2) blind and pick one. Compared against random-version and oracle numbers from the paired scores, this measures whether a production judge turn (one extra vision call per widget, affordable at Ember prices) captures the per-item best — the version portfolio already contains a 7+ for budget/battery/door and 6s elsewhere, but no single round owns them all. If judge picks track the oracle, production becomes: generate → revise (×1–2) → judge-select over versions, all checker-gated. If judges pick no better than chance, selection joins the cycle 7 checker selector as a negative result and the remaining lever is accept-the-distribution (ship round-1 output, ~6.3) plus targeted DSL texture work for scenes.

## Status

Parity cycle 10: round-2 mean 6.00/10 paired (+0.63 over round 1; 6 up, 2 down). 8/8 round-2 designs checker-valid. Artifacts: this report, `summary-revised2.md`, `prompts.json` here; renders under `out/parity10-revised2-sheets/`; raw designs local and gitignored under `evals/runs/parity10-raw/`.
