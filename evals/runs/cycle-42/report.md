# Cycle 42 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 198f733 (cycle 41 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-42/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (claret), label-frame budget after the cycle 41 fix (stable yard amounts), footer full-height regression (barley stew), bell and basket symbol motifs (morris pair, picnic kit), decoration overlap (canal weekday, squash rest-days line), done-state texts (eggs, press-ups), hero temperature (Oslo flurries), 36-tick row (fence panels).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 21 of 22 final-valid (18 first try; calendar at attempt three, hedgerow jobs and slate edit at attempt two) in 459.2 seconds, with one generation warning (calendar `contrast-low`, the established ground-vs-fill false positive, verified on December and January renders). The canal small date died on a provider `server_error` with no design returned and recovered first-try on focused rerun. All 22 scored designs exist after that recovery.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS on scored designs, no claimed P0 defects, nothing to verify or reject. Zero verified design P0 defects.

Held as generated: claret calendar correct at December and January (computed grid verified in structure) with its slate edit preserving the claret today marker and a readable light numeral in both modes; stable yard total 880 intact in every size with every label whole beside its amount (cycle 41 label fix held on first generation) and the hay-largest claim true; barley stew footer complete; fence panels 18 of 36 ticks and 55 of 110 varnishing minutes with both names in every size and the halfway claim matching both measures; Oslo hero flurry temperature and five sequential rows with a non-contradictory footer; marsh both days named over smooth bands with clean bird glyphs clear of the footer baseline; basket motif a clean symmetrical symbol; bell-line motif aligned on the morris pair and edit; Middlemarch and Emma rows complete; eggs and press-ups done-states in words.

## Warning analysis

One warning, kept in the tally: the calendar `contrast-low` false positive. Creates with zero fit warnings: 19 of 20. No checker-invisible defect classes recurred on the probed surfaces this cycle.

## Palette audit

22 scored cycle 42 designs: warm-cream 3, warm-cream with rust 1 (ginger tea; warm subject), cool-pale 7, other-pale 10, pale-neutral 1, dark 1. Explicit claret calendar and village green rendered as specified. The classifier flags rust-toned accents on other-pale grounds (fence progress, marsh, picnic kit) and the dark press-ups ground; none is a warm-cream pair. Grounds ran cool this cycle with no warm reflex to correct.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: claret calendar clean at both dates, marsh editorial layout with glyph birds over smooth bands, basket and bell symbols clean, stable yard chart labels whole under discipline from the new rule. Minor flaws, none P0: generous whitespace below the calendar grid and inside the roof-inspection tile (scorer-noted sparse generic composition); the calendar footer splits its date and \"Today\" to opposite corners, correct but unusual (scorer read it as the standard footer); tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 42 by blind tally is clean (22 of 22 PASS, zero verified P0 defects) with generation caveats kept in the tally: 21 of 22 batch-final-valid before the canal rerun recovery, and one false-positive warning leaving 19 of 20 creates warnings-free. By the strict all-batch-valid, zero-warning convention it is not a strict-clean batch, so the strict-clean streak stays at one (cycle 40). Cycle 43 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 42 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-42/prompts.json` and `rerun-prompts.json`, renders under `out/c42/` plus the January calendar render under `out/c42-jan/`. No parallel rendered review for this cycle was present at commit time.
