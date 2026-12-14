# Parity cycle 2 QA report: encoding integrity fix vs references

Date: 2026-12-14. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a1466e3 (parity cycle 1). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held. Baseline parity measurement (cycle 5 prompt): 5.3/10. Parity cycle 1: 4.7/10.

## The one improvement

Add an "Encoding integrity" paragraph to `ai/prompts/system.md` after the cycle 1 pictorial-encoding paragraph: the hero numeral keeps its full measured width first and encodings never share its row unless sized for the remaining column at scale 1 (an ellipsised hero fails the design); pictograms integrate or vanish (degree glyph attached to its numeral, one alignment axis per stack, condition glyphs readable or absent); chart axis labels only at anchored ends, never colliding on one baseline; a scene that would render as an inset letterbox with outline pictograms is dropped for the data encoding or a tinted full-bleed ground; the Sample tag sits once in the footer only. Bundle rebuilt; suite green at 292 tests.

## Batch and scoring

Same 8 prompts. Generation via delegates on `ember-go/muse-ember-1.1-free#max`, as generated, no repairs. Checker on the generated subset: 8/8 valid finals, 1 fit warning. Two fresh comparison reviewers, same protocol and references as the baseline and cycle 1 measurements, blind to prior scores.

Score: mean 4.6/10 (subset A 4.9, subset B 4.3), effectively flat against cycle 1 (4.7) and below the 5.3 baseline within reviewer noise. Per item vs baseline: sunset 4→3.5 (arc now a filled hill silhouette, invisible in dark mode; Sample moved to the footer but still reads as placeholder leak), weather-coat 7→5 (degree ring still detached, right half void, "Sample · cold rain" in the condition line), word-poster 5→6 (unchanged from cycle 1; word well set, tile still mostly empty, dash rule stands in for the missing illustrative image), battery 6→5 (ellipsised hero fixed, 72% whole and tabular, but encoding dropped entirely: no ring, glyph, or bolt, empty bottom third), harbour 3→3 (letterbox strip persists, wave glyph illegible at size, mood copy carries no data), garden 4→3 (two tomato discs and one leaf on the horizon line, pale sun semicircle reads as a notch, leaf near-invisible in dark mode), budget-pace 6.5→6 (axis collision fixed, tick and fill honest at 520/645/2000, but bar-plus-tick still replaces Copilot's pace trajectory and pill, tick label misaligned to the tick), front-door 7→5 (hierarchy still clean, but this generation puts state colour on the room line instead of the state word and ships no icon chip over a dead bottom half).

## Reading of the result

Two prose-rule cycles have not moved the mean. The integrity rule fixed the two hard defects it targeted (battery ellipsis, budget axis collision) and both items recovered to mid-pack, which is real but small. Everything else is generation variance at one sample per item: the same defect classes recur in new forms (detached degree glyph, misaligned tick label, colour on the wrong line, letterbox scenes with clip-art pictograms, Sample leaks escaping the footer rule). Scenes have now scored 3-4/10 in three consecutive measurements across three prompt versions; the generator consistently produces inset strips with outline pictograms despite two different rule formulations, which reads as both a teaching-strength problem (prose rules are weaker than examples) and a likely DSL ceiling for photo and diorama references.

## Next cycle

Cycle 3 changes lever from prose to examples, and doubles samples per item to beat generation variance: add two hand-built, checker-clean few-shot examples that demonstrate the encodings directly (a sun-path arc with marker and gradient for countdowns, a ring-plus-numeral for level/battery), generate each of the 8 items twice, and score both samples per item (item score = mean of its samples). If scenes still cannot exceed roughly 4/10 with example teaching, that is evidence for the DSL ceiling on photo/diorama families, to be reported honestly with the ceiling options (accept tinted-field translation as the house style for those families, or scope a language extension for approval) rather than more prompt prose.

## Status

Parity cycle 2: 4.6/10 mean (baseline 5.3, cycle 1 4.7), 8/8 checker-valid subset, 1 fit warning, suite green. No improvement over baseline for a second consecutive parity cycle; loop continues to cycle 3 with a changed lever. Artifacts: prompts at `evals/runs/parity-cycle2/prompts.json`, this report, `summary.md` here; renders under `out/parity2-sheets/`; raw designs local and gitignored under `evals/runs/parity2-raw/`; request dumps under `out/parity2-requests/`.
