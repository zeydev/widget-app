# Parity cycle 1 QA report: pictorial encoding fix vs references

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8f1e045 (final lock-in). This loop is different from cycles 0-6: outputs are compared side by side against the actual reference screenshots (`out/widget-references/<category>/`) and scored for craft parity (gap score /10, 10 = indistinguishable craft). Parity bar, stated up front and not lowered: mean at least 8.5/10 with no item below 7, on two consecutive fresh batches, hard gates held (100% checker-valid, suite green).

Baseline parity measurement (cycle 5 shipped prompt, same 8 items, same references, same rubric): mean 5.3/10. Sunset 4, weather-coat 7, word-poster 5, battery 6, harbour 3, garden 4, budget-pace 6.5, front-door 7. No item matched its reference; biggest gap class named independently by both reviewers: pictorial encoding (in references the picture carries the data; in ours glyphs are token-sized or pasted as flat strips).

## The one improvement

Add a "Pictorial encoding" paragraph to the Reference patterns section of `ai/prompts/system.md`: every motif must encode the fact (arc marker position, ring/fill proportion, pace slope) or be cut; token corner glyphs that encode nothing fail; natural encodings (sun-path arc, battery ring, pace line) are part of the hero at shared-tile size, never a strip or corner token; remaining scene strips must be subject-specific (harbour masts and water, garden beds and vines) or replaced by the data encoding; no dead ground (hero plus encoding compose one field, empty thirds get filled, anchored, or cut). Bundle rebuilt; suite green at 292 tests.

## Batch and scoring

Same 8 prompts (`prompts.json` here, subset of `evals/reference-prompts.json`). Generation via delegates on `ember-go/muse-ember-1.1-free#max`, designs as generated, no repairs. Checker on the generated subset: 8/8 valid finals, 2 fit warnings (battery contrast estimate, weather overflow estimate); the summary's missing-design rows for the other 16 prompts are subset artifacts. Two fresh comparison reviewers (same protocol as the baseline parity measurement, blind to baseline scores) scored against the reference screenshots.

Score: mean 4.7/10, down from the 5.3/10 baseline. Per item: sunset 4→6 (arc with marker now present, still shallow and single-colour, "Sample" reads as a placeholder place), weather-coat 7→5 (detached degree glyph reads as "4 o", centred numeral against left-aligned sentence, no condition glyph, "SAMPLE" in header), word-poster 5→6 (hierarchy disciplined, word still under-fills the large tile, pink dash stands in for LookUp's full-bleed image), battery 6→2 (hard defect: hero ellipsises to "6..." in both modes, checker-clean false negative, no ring or glyph encoding at all), harbour 3→3 (still an inset letterbox strip with outline sailboat glyph and flat sun disc, no data carried, dead middle), garden 4→3.5 (still generic hills, sun doodle, pine outline, red dots on the ground line; pine near-invisible in dark mode), budget-pace 6.5→5 (bottom axis labels overlap and overprint in both modes, unlabeled hero number, bar-plus-tick still replaces Copilot's pace trajectory), front-door 7→7 (borrow executed cleanly; still no icon chip, colour spent nowhere, dead bottom third).

## Reading of the result

The encoding rule moved the two items where a concrete encoding shape exists in the DSL (sun arc, poster hierarchy) and failed where generation variance or the scene family dominates: the generator ignored the subject-specific scene demand (garden is materially unchanged), regressed battery into a truncation the checker missed, and produced a new axis-label collision on budget-pace. Single-generation-per-item variance is large relative to the fix; the loop continues rather than concluding from one batch, but cycle 1 counts as no improvement over the parity baseline.

## Next cycle

Cycle 2 targets the regression causes, one focused edit: encoding integrity. The hero numeral keeps its full measured width first (encodings never share its row unless sized for the remaining column at scale 1; an ellipsised hero fails the design however good the encoding); pictograms integrate or vanish (degree glyph attached to its numeral, one alignment axis per stack, condition glyphs at readable size or absent); chart axis labels sit only at anchored ends and never share a baseline collision; the Sample tag moves to the footer only, never header or fake place name; and a scene that would render as an inset letterbox with outline pictograms is dropped in favour of the data encoding or a tinted full-bleed ground with caption (harbour and garden both failed this way in both measurements).

## Status

Parity cycle 1: 4.7/10 mean (baseline 5.3/10), 8/8 checker-valid subset, 2 fit warnings, suite green. No improvement; loop continues to cycle 2. Artifacts: prompts at `evals/runs/parity-cycle1/prompts.json`, this report, `summary.md` here; renders under `out/parity1-sheets/`; raw designs local and gitignored under `evals/runs/parity1-raw/`; request dumps under `out/parity1-requests/`.
