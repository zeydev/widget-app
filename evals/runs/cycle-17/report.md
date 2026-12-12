# Cycle 17 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: bbd17cb (cycle 16).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-17/prompts.json`, ten categories with two each. Retests built in: hero temperature on small weather (cycle 16 rule), 12-tick row (progress all), this-year scope (budget all), smooth ridge band (travel large).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (16 first try, 6 after repair at attempt two). Zero warnings in every record and in the checker sweep, including zero triggers of `path-jagged`, `path-hairline`, and `foreach-axis`. `variantObserved=max` on all 22 records.

## Blind scoring and verified P0s

Four fresh subagents (subsets 6, 6, 6, 4) with line-quality criteria: 20 PASS, 2 FAIL, both FAIL claims verified by the coordinator on the renders. No rejected claims.

Verified P0 one, `c17-travel-medium-beachkit` (medium): the split-column header truncates to "BEACH MORNI..." with an ellipsis in both modes. The header was budgeted by tile width instead of its narrow left column. The checker stayed silent (zero warnings), because its overflow estimate does not model nested column widths.

Verified P0 two, `c17-training-small-swimdone` (small): a filled wave mound rises through the footer line, leaving only "Do" readable of "done today", and a sharp clipped triangle fragment sits at the bottom-right corner. Decorative path overlapping text and crossing the tile edge, in both modes.

Everything else passed, including both batch edits (slate weekends with indigo today kept; departure day added with the track motif kept), the studio budget in every size (amounts sum to 7,110, rent share claim true, this-year scope present in every size), the chapters tick row in every size, and the Oslo small tile where the hero-temperature rule held on a fresh prompt (blind scorer C judged the temperature the hero, centered). Apiary header weekday (Thursday from the fixed render date versus Saturday in the prompt) is the known two-day snapshot artifact, noted not scored.

## Fixes landed and focused reruns

Two prompt rules in `ai/prompts/system.md`, bundle rebuilt, tests 277 green:

- A header inside a split column budgets by column width, not tile width. Shorten the label, drop the icon from the header row, or reduce tracking. An ellipsis on a header is a failed render.
- A bottom wave, ridge, or hill band sits below the last text line with its crest clear of every baseline, its height counted in the stack budget. Decorative paths stay fully inside the padding; no fragment crosses the tile edge or rounded corner.

Reruns (`rerun-prompts.json`, same prompt texts, not counted toward the batch): both valid first try with zero warnings and max variant. Blind scoring passed both with no P0 claims: beach header complete in full at top, swim footer fully readable with the wave reduced to a clean line below the text. The coordinator verified both renders by eye before scoring.

## Palette audit

22 cycle 17 designs: warm-cream 1 (hand-knit socks, warm craft subject), warm-cream with rust 1, cool-pale 13, other-pale 5, dark 2, saturated-mid 1 (the apiary tile's honey-gold ground, subject-linked). Explicit indigo calendar, deep green train field, and rust-free unspecified subjects all behaved. Diversity holds for a fourth consecutive measured batch; the cool-pale weight follows a cold-and-water-heavy prompt set.

## Taste pass

Coordinator pass over the gallery. Strong: sleeper train countdown (gold rails and sleeper ticks on deep green, date exact at 35 days from the render date); studio ledger (claim math correct at every size, scope attached to the total); clouds large (smooth layered blues, serif day titles); soup list (steam motif, aligned notes). Minor flaws, none P0, no rule change beyond the two fixes above: beach rerun duplicates its sun motif top-right and left; swim rerun leaves the bottom third empty once the wave drops below the text; clouds tile has a wide empty middle between day two and the band with a white sliver between band layers; soup footer sits low under a fifth-of-tile void; apiary middle row indents off the other two; tracked eyebrow headers persist as house convention.

## Status

Cycle 17 does not meet the stop bar: 22 of 22 valid finals and 20 of 20 creates warnings-free, but two verified P0 items in the scored batch. Both defect classes are fixed at prompt level and proven on focused reruns. The loop continues per Zey's direction; cycle 18 launches after this commit with a split-column header regression probe included by design. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 17 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-17/prompts.json` and `rerun-prompts.json`, renders under `out/c17/`.
