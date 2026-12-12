# Cycle 41 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a2ca1a8 (cycle 40 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-41/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (mulberry, attempt four), label-frame budgeting in split amount rows (candle workshop medium), lighthouse motif craft with no SF symbol available (bands plus a minimal aligned form required), moon.fill and camera symbol motifs (stargazing pair, camera kit), decoration overlap (boathouse weekday, rowing rest-days line), chart and footer regressions after cycle 39/37 fixes (candle large, leek soup footer), done-state texts (jam jars, plank), hero temperature (Reykjavik sleet), 30-tick row (tiles).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every record. Result: 22 of 22 final-valid (19 first try; calendar at attempt four, candle workshop and rowing at attempt two) in 550.9 seconds, with zero warnings in every record and a clean coordinator sweep. The mulberry calendar verifies at December and January with the computed rolling-grid structure.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0 defect owned by scorer B and confirmed by the coordinator on the medium render. No rejected claims.

1. **c41-budget-all-candleworkshop, medium (both modes):** the four row labels render truncated to \"W\", \"W\", \"J..\", \"L.\" because the label column was starved to a sliver beside the amounts; Wax and Wicks become indistinguishable and Jars/Lids end in dots. Small and large passed as generated with every label whole and the total 555 intact. Diagnosis: prompt layer. The amount-column rule budgeted the amount column and warned against narrowing labels first, but never required the label frame to hold its longest label before amounts took their share. Fix: the rule now budgets the label column first (longest label whole at characters × size × 0.6), naming initial-and-dot truncation as a failed render, with shrink/wrap/stack as the remedies. Focused rerun `c41-budget-all-candleworkshop-r1` (attempt two, 131 seconds) shows Wax/Wicks/Jars/Lids whole in every size and blind-passed.

Everything else held as generated: mulberry calendar correct at both dates with its slate edit preserving the mulberry today marker; tiles 15 of 30 and 45 of 90 kiln minutes with both names in every size; stargazing crescent moon clean on midnight blue in base and edit (\"clear night\" added correctly); Reykjavik hero sleet temperature with five rows whose coldest-day footer claim is true of the displayed values; leek soup footer complete; camera kit header whole with a clean outline camera symbol; Dorian Gray and Great Gatsby rows complete; jam and plank done-states in words.

## Warning analysis

No warnings on any scored design; creates with zero fit warnings are 20 of 20 by the checker. The candle defect was checker-invisible: the estimates passed labels whose real frame was far narrower than the row budget implied, reinforcing that frame-level label budgeting belongs in the prompt until a checker lint covers it.

## Palette audit

22 scored cycle 41 designs: warm-cream 5, warm-cream with rust 2 (candle workshop, tile progress; both warm subjects), cool-pale 7, other-pale 5, dark 5. Explicit mulberry and midnight blue rendered as specified. Five dark grounds this cycle (stargazing pair, piano tuning, book list, harbour reading line) carry gold accents the classifier flags as rust-toned; none is a warm-cream pair.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: mulberry calendar clean at both dates, crescent moons and camera outline as clean symbols, Reykjavik footer claim verified true, candle rerun rows aligned. Minor flaws, none P0: the lighthouse motif is a hand-stacked pill with a circle top and horizontal band rather than a clean form (scorer C explicit; no SF lighthouse symbol exists, so it remains on the motif watchlist — far better than cycle 31's triangle stack, still not a symbol); piano-tuning adds a row of blunt piano-key rectangles despite \"nothing else\" (scorer A minor note, obscures nothing); the boathouse motif is highly abstract (scorer A); unexplained dashes beside the vineyard list; generous whitespace below the calendar grid; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 41 as generated: 22 of 22 final-valid, zero warnings, 21 of 22 blind PASS with one verified P0 in the label-frame class, fixed at the prompt layer and blind-passed on focused rerun. Cycle 41 is therefore not strict-clean, and the strict-clean streak stays at one (cycle 40). Cycle 42 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 41 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-41/prompts.json` and `rerun-prompts.json`, renders under `out/c41/` plus the January calendar render under `out/c41-jan/`. No parallel rendered review for this cycle was present at commit time.
