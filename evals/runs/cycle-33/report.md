# Cycle 33 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: dcd65c1 (cycle 32 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-33/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (forest green), amount-column total and split headers at small (bakery costs), done-state texts (postcards, steps), hero temperature (Vienna rain), 26-tick row (plant pots), travel header at full line height and object motifs under the new symbol-first prompt policy (orchard; user feedback on cycle 31's hand-stacked lighthouse motif prompted the policy and the glyph library below).

Generator: `ember-go/muse-ember-1.1-free#max`. The batch eval process died mid-run at 14 of 22 items with a stale lock; after verifying no eval process was running, the lock was cleared and the run resumed, skipping the 14 completed ids. Final batch tally: 21 of 22 final-valid (19 first try; calendar at attempt three, bakery costs at attempt two), with the slate edit failing on incomplete JSON across all four attempts (170 seconds) and recovered by focused rerun `c33-edit-cal-slate-r1` (valid after repair, attempt three). One generation warning: the calendar create's `contrast-low`, the established ground-vs-fill false positive, verified on December and January renders. `variantObserved=max` on all batch and rerun records. Creates with zero fit warnings: 19 of 20.

## Motif-craft fix (user-directed, landed this cycle)

Cycle 31's lighthouse scene stacked a triangle roof, circle lamp, and trapezoid tower by eye and read janky at phone size. Two changes land with this cycle:

1. **Symbol-first prompt policy** in `ai/prompts/system.md`: prefer a known symbol for any object; freehand paths only for horizon bands, waves, and ridges; primitive-built objects only as simple symmetric shapes on one axis, at most three parts. Cycle 33 generated under the first version of this bullet; scorers this cycle explicitly noted clean motifs (the orchard's five aligned tree symbols, the apple-on-line countdown motif, the kayak droplet).
2. **Glyph library expansion** in `lang/symbols.ts`: 29 motif glyphs vendored from Lucide (ISC License, credited in-file) under SF Symbols names verified against Apple's catalog (tent.fill, sailboat.fill, ferry.fill, bicycle, bird.fill, fish.fill, gift.fill, crown.fill, basket.fill, trophy.fill, pawprint.fill, balloon.fill, ticket.fill, backpack.fill, storefront.fill, paintpalette.fill, hammer.fill, scissors, tshirt.fill, tree.fill, mountain.2.fill, lamp.desk, carrot.fill, fork.knife, mug.fill, key.fill, cat.fill, dog.fill, wrench.and.screwdriver.fill). The checker and prompt known-symbols list pick them up automatically. The set was visually verified on a light/dark contact sheet before landing, and `lang/symbols.test.ts` now regression-tests the motif names and glyph integrity. Subjects with no SF symbol (lighthouse, lantern, wheat, anchor) remain primitive/band compositions under the policy; a custom-asset path for those names would need Swift-side work outside this loop's editable scope. Cycle 34 is the first batch whose prompt lists all 113 known symbols.

Skills consulted for the glyph work: `svg-creator` and `icon-design` (installed this cycle via the Skills CLI after a find-skills search; the top `icon-design` listing proved stale and `arnavpuri/designskills@icon-design` was installed instead), with `design-taste-frontend`, `impeccable`, and `apple-design` already in use for review.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4, the D subset scoring the recovered slate rerun): 22 of 22 PASS on scored designs, no claimed P0 defects, nothing to verify or reject. Zero verified design P0 defects.

Held as generated: bakery total 775 intact in every size with the flour-largest claim true, calendar correct at December and January with its slate rerun preserving the forest-green today marker, plant-pot counts (13 of 26 ticks, 85 of 170 ring) with both names in every size, Vienna hero rain temperature and five sequential rows with no contradictory claim, orchard header complete at full height with both days named, postcards and steps done-states in words, harvest edit adding its words under the count with the apple motif kept. Snapshot offsets (orchard 304 days, electrician 129) within one day of the reference calculation.

## Warning analysis

The single calendar `contrast-low` warning is the verified ground-vs-fill false positive, kept in the tally: creates with zero fit warnings are 19 of 20, above the 18 of 20 stop-bar threshold. The batch-side tally is 21 of 22 final-valid before the rerun recovery, which is recorded plainly: the slate edit's incomplete-JSON failure is a generation reliability miss, not a design defect.

## Palette audit

22 scored cycle 33 designs (21 batch-valid plus the slate rerun): warm-cream 8, warm-cream with rust 5 (bakery costs, apiary jobs, oranges progress, goulash, flatbread; all warm subjects), cool-pale 7, other-pale 7, dark 0. Explicit forest-green calendar and orchard red rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: forest-green calendar clean at both dates, orchard travel scene with aligned tree motifs and complete header, bakery costs recomposed per size with the intact 775, Vienna rows aligned with matching icons. Minor flaws, none P0: generous whitespace below the calendar grid and inside the orchard scene's middle; the plant-pot tile has no literal pot illustration (ticks and ring carry it); tracked eyebrow headers persist as house convention. Motif craft is visibly improved on the probed items versus cycle 31's stacked lighthouse, with the fuller test coming in cycle 34 now that the expanded symbol list is in the prompt.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 33 by blind tally is clean (22 of 22 PASS on scored designs, zero verified P0 defects) with generation caveats kept in the tally: 21 of 22 batch-final-valid before rerun recovery, one false-positive warning (19 of 20 creates warnings-free, meeting the numeric fit threshold), and a mid-run process death recovered by resume. By the strict zero-warning, all-batch-valid convention the clean streak remains at zero. Cycle 34 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 33 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-33/prompts.json` and `rerun-prompts.json`, renders under `out/c33/` plus the January calendar render under `out/c33-jan/`, glyph contact sheet retained in session temp. No parallel rendered review for this cycle was present at commit time.
