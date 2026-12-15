# Parity cycle 7 QA report: best-of-N selection experiment (decisive test for the remaining lever)

Date: 2026-12-15. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 3787632 (parity cycle 6). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. This cycle changed no prompt, checker, or DSL code. It tested whether selecting the best of N samples at generation time can close the gap, using a production-feasible selector.

## Method

Pool: 8 samples per item under the identical cycle 6 prompt build — cycle 6 samples a–d (already generated and scored) plus 32 fresh samples e–h generated this cycle (delegates on `ember-go/muse-ember-1.1-free#max`, as generated, no repairs). Checker: 64/64 valid finals across the pool; the e–h sets added 13 fit warnings.

Selector (`scripts/select-best.ts`): checker-driven score per candidate — errors −1000, `appearance-same-both-modes` −25, fit warnings (text-overflow, contrast-low, symbol-contrast-low) −10, other warnings −3, plus 5 × hero-fill estimate (largest hero text estimated width / canvas width, capped 1.2). One pick per item. Full rankings in `selection.json`.

Scoring: eight fresh reviewers, one per item, all 8 samples in light and dark under protocol v2, blind to picks and prior scores. Three numbers per item: mean of 8 (random pick), selector pick, oracle best (upper bound for any selector).

## Results

| Item | Mean of 8 | Selector pick (score) | Oracle best |
|---|---:|---:|---:|
| ref-f1-sunset-countdown | 2.81 | b (2.0) | h (4.5) |
| ref-f2-weather-coat | 5.25 | d (4.5) | g (6.5) |
| ref-f1-word-poster | 5.25 | d (5.5) | f (7.0) |
| ref-f1-battery | 5.00 | c (3.0) | h (7.0) |
| ref-f6-harbour | 4.25 | f (6.0) | f (6.0) |
| ref-f6-garden | 3.00 | e (2.0) | f (5.0) |
| ref-f5-budget-pace | 5.30 | a (6.5) | a (6.5) |
| ref-f8-front-door | 6.38 | c (7.0) | e (8.5) |
| **Overall** | **4.66** | **4.56** | **6.38** |

The selector underperforms a random pick (4.56 vs 4.66) and hits the oracle on only 2 of 8 items. Its failures are systematic, not unlucky: checker-clean is not craft. It picked battery c ("78..." with the percent sign rendered as dots — zero checker warnings), garden e (an apple tree with floating fruit misidentified as tomatoes — fewest fit warnings in its pool), and sunset b (sun marker melted into the arc — clean layout, broken pictogram). The checker's warning surface and the reviewers' craft surface barely overlap beyond appearance separation, which is already mostly solved.

Even the oracle bound fails the bar by a wide margin: best-of-8 mean 6.38 against a required 8.5, and the per-item floor fails on five items (sunset oracle 4.5, garden 5.0, harbour 6.0, budget 6.5, weather 6.5). More samples would raise the oracle slowly (best-of-32 might reach ~7 mean) but cannot put sunset and garden scenes at 7; across seven cycles their best-ever samples are 5.5 and 5.

Measurement caveat: reviewer variance is large. The cycle 6 sunset reviewer scored samples b/c/d at 6.0/6.0/6.5; this cycle's sunset reviewer scored the same renders 2.0/2.5/2.5, capping the melted sun marker as an illegible hero where the earlier reviewer treated it as a finish gap. Item means move ±1.5 with reviewer assignment. The ceiling conclusion does not depend on this: it holds under either reviewer's scale, because even the generous cycle 6 readings peak at 6.5 on sunset.

## Conclusion: ceiling under current constraints

Seven parity cycles of evidence now bound what prompt teaching, DSL extension, checker enforcement, and selection can achieve with the mandated generator (Ember 1.1 max) on this DSL:

- Mean craft plateaus at 4.5–5.0 (cycles 4–6), with gains of +0.2–0.5 per cycle coming from defect-class elimination (dark-in-light caps, hero truncation), not from rising pictorial quality.
- Best-of-8 oracle is 6.38 mean with a 4.5 floor item; no selector available at generation time beats random.
- Scene family (harbour, garden) has never produced a sample above 5.5 in any cycle. The DSL's shape/path/symbol vocabulary, driven by this model, produces token pictograms on flat bands; that is a capability ceiling, not a teaching gap. Five cycles of increasingly specific scene teaching (full-bleed construction, seating rules) moved harbour 2.75 → 3.25–4.25 by this cycle's readout and garden 3.75 → 3.0, i.e. noise around a low ceiling.

The parity bar (mean ≥8.5, nothing below 7, twice consecutively) is **not reachable** under the current constraints: mandated model, current DSL, references drawn from professional photo/3D-rendered widgets. Per the loop's stop rule, this report records the ceiling rather than lowering the bar. Reaching the bar would require changing a constraint, in order of leverage: (1) a stronger generator model for pictorial items (a bake-off was previously parked by the owner, who then ruled out Sonnet-class models on cost/availability grounds — revisited only on owner instruction); (2) first-class scene primitives in the DSL (layered scene grammar with seated subjects), a much larger build than cycle 4's gradient stroke; (3) accepting the measured level for type-led items (front door, battery, poster, weather already reach 5–8.5 in their best samples under production's repair loop) and scoping parity claims accordingly.

What shipped and stands regardless: gradient stroke and new glyphs (cycle 4, backup preserved at `t3/parity-pre-dsl-backup`), mode-aware contrast + symbol contrast + appearance-separation warnings (cycle 5), hero-fill and signature-construction teaching (cycle 6), and the best-of-N selector as documented negative evidence (cycle 7, `scripts/select-best.ts`). Production generation with the existing repair loop remains materially better than these raw numbers: the checker now catches the capped defect classes at generation time, which the eval's single-shot delegates bypass by design.

## Status

Parity cycle 7: selector-picked 4.56/10, mean-of-8 4.66/10, oracle 6.38/10 under protocol v2; 64/64 checker-valid pool. Loop stopped on ceiling evidence per its own rule; bar unlowered and unmet. Artifacts: this report, `selection.json`, `summary-a..h.md`, `prompts.json` here; renders under `out/parity6a-sheets/`–`out/parity6d-sheets/` and `out/parity7e-sheets/`–`out/parity7h-sheets/`; raw designs local and gitignored under `evals/runs/parity6-raw/` and `evals/runs/parity7-raw/`; request dumps under `out/parity6-requests/` and `out/parity7-requests/`.
