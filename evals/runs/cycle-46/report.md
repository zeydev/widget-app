# Cycle 46 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: d8012ef (cycle 45 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-46/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (chestnut), chart-label regression after the cycle 44 rule (tea room total 735), small recipe completeness after the cycle 45 rule (cheese scones servings), footer full-height regression (mushroom stroganoff), balloon.fill symbol motif (fiesta pair), done-state texts (bulbs, cycle commute), hero temperature (Trondheim gusts), 32-tick row (garden stones).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 21 of 22 records final-valid (20 first try; slate edit at attempt two) in 530.8 seconds. The chestnut calendar record failed at attempt four on a provider `server_error`, but a candidate design was saved by the runner; coordinator-verified correct at December and January renders (computed grid in structure) and scored on that basis, the cycle 24 precedent. The candidate carries the established `contrast-low` false-positive warning. All 22 scored designs exist.

Mid-cycle prompt change: after Zey flagged the cycle 45 moor scene vector as looking bad (polygon hut blob, pill peat cuttings, hard floating band ends, sun ball on the crest), the landscape motif rules in `ai/prompts/system.md` were tightened during this cycle's generation (no primitive object silhouettes inside bands; bands bleed cleanly; sun and moon clear of the crest or behind the front band). Generation had already loaded the previous bundle, so cycle 46 designs predate the tightening; it takes full effect from cycle 47. Prompts rebuilt; suite green at 284.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS, no claimed P0 defects, nothing to verify or reject. Zero verified design P0 defects.

Held as generated: chestnut calendar candidate correct at December and January with its slate edit preserving the chestnut today marker; tea room total 735 intact in every size with whole labels and chart labels under their own bars; cheese scones keeps "Serves six" at small (cycle 45 rule held on first generation); garden stones 16 of 32 ticks and 50 of 100 mortar minutes with both names in every size; Trondheim hero gust temperature with five rows and no contradictory footer; Secret History and Piranesi rows complete; bulbs and cycle commute done-states in words; balloon outline motif clean in base and edit.

## Warning analysis

One warning, on the saved calendar candidate: the `contrast-low` false positive. Creates with zero fit warnings: 19 of 20. No checker-invisible design defects were found by the blind pass.

## Palette audit

22 scored cycle 46 designs: warm-cream 8, cool-pale 7, other-pale 6, pale-neutral 1. Warm-cream with rust: 5 (horn fund, chestnut calendar pair explicit, mushroom stroganoff, cheese scones; warm subjects). Explicit chestnut and fiesta coral rendered as specified. The harbour travel accent reads rust on a cool-pale ground, not a warm-cream pair.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: tea room recomposed per size with whole labels, harbour village uses clean fish and sailboat symbols with bands only (no hut blob or pill stacks, an improvement on the cycle 45 moor scene), balloon outline clean. Remaining flaws against the new bar, none P0: the harbour bands still terminate in straight vertical ends inset from the tile edges and the sun disc sits astride the right-hand crest (scorer C noted both; generated before the tightening landed); the balloon edit's outline has a hooked tail (scorer-noted); finish42 titles sit offset from their authors with ragged alignment; generous whitespace below the calendar grids; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 46 by blind tally is clean (22 of 22 PASS, zero verified P0 defects) with generation caveats kept in the tally: the calendar record failed on `server_error` with its saved candidate scored after verification, and one false-positive warning leaves 19 of 20 creates warnings-free. By the strict convention it is not strict-clean, so the strict-clean streak stays at one (cycle 40). Cycle 47 launches after this commit with the tightened landscape motif rules in force. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 46 batch designs), `results.json`, prompts at `evals/runs/cycle-46/prompts.json`, renders under `out/c46/` plus the January calendar render under `out/c46-jan/`. No parallel rendered review for this cycle was present at commit time.
