# Parity cycle 5 QA report: checker enforcement (mode-aware contrast, symbol contrast, appearance separation)

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: d5b1081 (parity cycle 4). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Measurement history: baseline 5.3/10 (pre-v2 rubric), cycle 3 5.44 (converted, no caps), cycle 4 4.5/10 (protocol v2, fixed craft scale with hard-defect caps). This cycle is directly comparable with cycle 4 under the same v2 rubric.

## What changed

1. **Mode-aware contrast** in `lang/checker.ts`: `resolveColor` takes an appearance and walks each layout in light and dark, so paletteDark failures surface at check time instead of shipping dark grounds in light mode. Gradient backgrounds are scored against their worst stop.
2. **Symbol contrast** (`symbol-contrast-low`): glyphs are checked against their effective background at a 3:1 threshold, with a hue gate so complementary intentional pairs (sun on sky) stay exempt. Before-sibling fills only, per the prototype calibration.
3. **`appearance-same-both-modes` warning**: fires when every used color resolves identically in both modes, and when the light ground is dark (luminance under 0.12) and its dark counterpart is barely different (contrast under 1.5). Advisory only; intentional dark tiles still pass with a warning, and two existing generate tests now filter this code where their fixture is an intentional dark tile.
4. **Fixed the taught sunset arc example** (`ai/prompts/examples.json`): it previously shipped a dark ground with no `paletteDark`, teaching exactly the dark-in-light failure that dominated cycle 4 caps. It now ships a proper light palette with a dark variant. Prompt bundle rebuilt.

Calibration evidence: running the new checker over the cycle 4 designs flags every dark-in-light defect the reviewers capped (sunset a/c/d, poster a/c, battery d) and the garden symbol-contrast defect in all four samples, with no false positives on the correctly separated samples. Suite: 309 green (6 new checker tests, 2 generate assertions adjusted). Regenerated `lang/fixtures/check-results.json`.

## Batch and scoring

32 generations (8 items × 4 samples, delegates on `ember-go/muse-ember-1.1-free#max`, as generated, no repairs; three stalled delegates relaunched fresh). Checker: 32/32 valid finals, 8 fit warnings total across sets. The `appearance-same-both-modes` warning fired on exactly 1 of 32 cycle 5 designs (poster d), against 6 capped dark-in-light samples in cycle 4. Scoring: four fresh reviewers under protocol v2, blind to prior scores.

Score: mean 4.74/10 (cycle 4: 4.5). Per item, cycle 4 → cycle 5: sunset 3.75 → 4.0, weather 6.0 → 4.0, word-poster 4.75 → 5.75, battery 5.75 → 7.0, harbour 2.75 → 3.0, garden 3.75 → 3.0, budget-pace 4.25 → 4.6, front-door 5.0 → 6.6.

## Reading of the result

The targeted defect class is fixed: no reviewer applied the dark-ground cap this cycle (sunset/weather reviewers explicitly confirmed clean light/dark separation in all samples), and the gains landed where the caps had bitten (battery +1.25, door +1.6, poster +1.0). The headline move is small (+0.24) because two items regressed for unrelated reasons: weather lost its condition line in two samples (required-content cap) and one sample truncated the verdict sentence, and garden regressed on wrong plant form (tomatoes as apple-tree fruit and floating discs) despite one genuinely full-bleed sample. Reviewer variance across batches is real (weather read 6.0 last cycle on materially similar output), so item-level deltas under ~1 point should not be over-read; the cap-elimination is the reliable signal.

The remaining gap classes, consistent across all four reviewers: signature encodings still missing where the DSL allows them (budget pace line and pill, battery ring/outline, Eve's disc chip, weather condition icon), heroes under-scaled in dead ground (poster, battery numerals), and scene subjects unseated or wrong in kind (bead tomatoes, outline sailboats, fragmented reflections). Checker enforcement removed the appearance class; these classes are generation-discipline problems prose has not fixed in five cycles.

## Next cycle

Options on the table, in order of expected value:

1. **Best-of-N selection at generation time**: generate several samples, pick by checker cleanliness plus simple heuristics (hero fill, mode separation, symbol use). At Ember prices this is affordable and directly attacks sample variance, which is now the dominant term (battery spanned 6-8 within one batch). Production already has a repair loop this slots into.
2. **Hero-fill checker warning**: warn when the largest text spans under half the canvas width in large/medium layouts, pushing posters and numerals to reference scale.
3. **Scene subject seating**: extend the taught scene grammar with explicit seating rules (sailboat hull at waterline, vine path through tomato centers, sun fully above horizon unless setting) — prose again, lower confidence.

## Status

Parity cycle 5: 4.74/10 mean under protocol v2, 32/32 checker-valid, 8 fit warnings, 1 appearance-same warning in 32 (vs 6 capped samples in cycle 4), suite 309 green. Artifacts: prompts at `evals/runs/parity-cycle5/prompts.json`, this report, `summary-a..d.md` here; renders under `out/parity5a-sheets/` through `out/parity5d-sheets/`; raw designs local and gitignored under `evals/runs/parity5-raw/`; request dumps under `out/parity5-requests/`.
