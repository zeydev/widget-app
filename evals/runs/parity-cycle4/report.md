# Parity cycle 4 QA report: DSL extension (gradient stroke, new glyphs) + example teaching

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 339e052 (parity cycle 3). Backup of the pre-DSL version: branch `t3/parity-pre-dsl-backup` at 339e052. Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Measurements: baseline 5.3/10, cycle 1 4.7, cycle 2 4.6, cycle 3 5.44 (converted scale, no caps). This cycle changed the rubric to evaluation protocol v2 (fixed craft scale, verdict bands, hard-defect caps), so scores are not directly comparable with cycles 1-3; the baseline items are the honest reference point under the new rubric's caps, noted where they bite.

## What was built (swarm of 14 agents, all Ember max)

Research and candidate designs in `out/creative/` (gitignored): symbol audit, gradient-stroke spec, Swift parity audit, prompt symbol-gap quantification (122 symbols in the library, 13 named in the prompt prose, 8 demonstrated in examples; generations use a median of 1 distinct symbol per design), checker-gap spec with reproduced defects, borrow recipes per item, eval protocol v2, and hand-built candidate designs (weather, battery ring+bolt, front door with chip, full-bleed harbour and garden scenes).

Implemented this cycle:

1. **Gradient stroke** (`stroke` accepts a `Fill` on shape and path): `lang/types.ts`, `lang/schema.json`, `lang/checker.ts` (routes stroke through `checkFill`), `lang/render.ts` (per-paint def allocation for paths; layered-div gradient ring for shapes), Swift mirror in `Packages/WidgetCore` (`Design.swift` stroke `String?`→`Fill?` with back-compatible decode, `WidgetView.swift` strokes via `shapeStyle`). Docs updated (`docs/widget-language.md`, `ai/prompts/language.md`). New invalid fixtures 37 (unknown stop color) and 38 (stop limit) pin the stroke path; 11 new checker/render tests. Suite 303 green before generation. Swift toolchain is unavailable on this Windows box, so the Swift mirror is code-reviewed and fixture-synced (`scripts/sync-swift-fixtures.mjs`, which also picked up the Phase 4 coast-time/flashcard fixtures that had drifted) but not compiled here; rollout risk from the spec stands (old binaries reject gradient-stroke designs, so Swift must ship before generation emits them).
2. **New glyphs** in `lang/symbols.ts`: `lock.fill`, `sunset.fill`, `thermometer.snowflake` (all real SF names, Swift pass-through verified), `tomato.fill` (custom name, Swift needs a custom asset to match; flagged in code). Render-verified.
3. **Teaching**: subject see-also symbol rules in `ai/prompts/system.md` (bolt for charging, lock.fill not key.fill, sunset.fill not a noon sun, tomato.fill not red dots, filled forms preferred); full-bleed scene construction rules in family 6 (explicit canvas frames, layer order, text in quiet sky); the taught sunset arc example upgraded to a gradient stroke. Four few-shot examples replaced with swarm-built candidate designs: weather (icon row, attached degree, gradient ground), garden (full-bleed scene), harbour (full-bleed scene), battery (ring with bolt overlay). Examples stay at 14; bundle rebuilt.

## Batch and scoring

32 generations (8 items × 4 samples, delegates on `ember-go/muse-ember-1.1-free#max`, as generated, no repairs; two sunset samples relaunched fresh after stalled delegates). Checker: 32/32 valid finals across the four sample sets, 5 fit warnings total. Scoring: four fresh reviewers under protocol v2 (craft scale fixed in the brief, caps: hero truncated/illegible at most 3, wrong-mode ground at most 4), blind to prior scores.

Score: mean 4.5/10. Per item: sunset 3.75, weather-coat 6.0, word-poster 4.75, battery 5.75, harbour 2.75, garden 3.75, budget-pace 4.25, front-door 5.0.

## Reading of the result

The DSL extensions work mechanically (gradient arc renders, new glyphs render, full-bleed garden scene with tomato glyphs on a vine is a real jump in kind over the letterbox strip) and the generator adopts them unevenly: bolt and lock glyphs appear in most battery/door samples, the full-bleed pattern appears in garden samples, gradient strokes appear in some arcs. But the mean did not rise under the stricter v2 rubric, for three measurable reasons:

1. **Dark grounds shipped in light mode became the dominant capped defect** (sunset 3 of 4 samples, poster 2 of 4, battery 1 of 4). Root cause found after scoring: the taught arc example itself ships a dark ground with no light palette variant, teaching exactly this failure. The checker cannot catch it today because contrast resolution is light-first and appearance-blind (checker-gap spec, reproduced).
2. **Focal-element seating in scenes persists** (harbour mast bars, garden leaves floating over the vine, sun discs sliced by crests): full-bleed layout arrived, seated subjects did not reliably follow, and reviewers now score those defects directly.
3. **Signature encodings still missing where the DSL now allows them**: no pace trajectory or pill on budget pace in any sample, no ring on battery (bolt glyph adopted instead), no condition icon in 3 of 4 weather samples, poster illustration still impossible in-DSL.

This cycle is therefore recorded as no improvement on the headline mean, with the mechanism changed: the binding constraint is no longer vocabulary (symbols, gradients, full-bleed frames all exist and render), it is generation discipline (appearance separation, seating, adopting the taught encodings consistently). Cycle 5 targets exactly that with checker enforcement, which is the lever prose could not pull.

## Next cycle

Cycle 5 (checker enforcement, specs ready in `out/creative/checker-gaps-spec.md` and `checker-proto-report.md`): mode-aware contrast per appearance, `appearance-same-both-modes` warning calibrated so intentional dark tiles with differing accents still pass, symbol contrast in the contrast walk (before-sibling fills only, hue-gated per prototype), plus fixing the taught arc example to ship a proper light paletteDark. Then regenerate the same 4×8 batch and rescore under the same v2 rubric (comparable within v2). If the mean still does not move, the remaining levers are sample-selection at generation time (generate N, checker+heuristic pick best, which production can afford at Ember prices) or accepting the scene-family ceiling with evidence.

## Status

Parity cycle 4: 4.5/10 mean under protocol v2, 32/32 checker-valid, 5 fit warnings, suite 303 green, Swift mirror synced but not compiled on this box (flagged). DSL extension adopted into the working tree on the strength of measured capability (gradient arc, lock/sunset/tomato glyphs, full-bleed scenes all render and pass), with the pre-DSL version preserved at branch `t3/parity-pre-dsl-backup`. Artifacts: prompts at `evals/runs/parity-cycle4/prompts.json`, this report, `summary-a..d.md` here; renders under `out/parity4a-sheets/` through `out/parity4d-sheets/`; swarm outputs under `out/creative/`; raw designs local and gitignored under `evals/runs/parity4-raw/`; request dumps under `out/parity4-requests/`.
