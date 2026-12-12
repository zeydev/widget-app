# Cycle 36 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 3a588b5 (cycle 35 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-36/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (olive), decoration-overlap regression (market date weekday, archery rest-days footer), amount-column total and split headers at small (food truck costs), done-state texts (cakes, stretching), hero temperature (Helsinki sleet), 24-tick row (quilt blocks), layered-band smoothness and ferry-symbol motif craft (fjord), projector-line motif (film countdown).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 19 of 22 final-valid (17 first try; book list and quilts at attempt two), zero warnings in every record and a clean coordinator sweep. Three batch failures, all generation-side: the olive calendar returned incomplete JSON on all four attempts (280 seconds); food truck costs died on a provider `server_error`; the slate edit then failed at attempt zero for lack of a base design. Reruns recovered all three slots: food truck first-try (59 seconds), calendar on its second rerun at attempt two after a first rerun `server_error` (88 seconds, computed rolling grid verified in structure and at December and January renders), and the slate edit first-try from the recovered base (11 seconds). Batch generation 547.2 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS, no claimed P0 defects, nothing to verify or reject. Zero verified design P0 defects.

Held as generated: food truck total 655 intact in every size with \"this month\" present throughout, amounts summing correctly, and no header split; recovered olive calendar correct at December and January with the slate edit preserving its olive today marker and readable white numeral in both modes; quilts 12 of 24 blocks on a 24-tick row and 70 of 140 drawing minutes with both names in every size; Helsinki hero sleet temperature and five sequential sample-consistent rows; fjord both days named over smooth bands with real ferry symbols; archery rest-days line complete and clear of the target motif; market weekday fully readable; cakes and stretching done-states in words; projector-line fan clean on the film countdown and its edit. Snapshot offsets (film 218 days, dentist 343 days) sit within one day of the December 10 reference calculation.

## Warning analysis

No warnings to analyze: every scored design is warning-free and the sweep is clean, so creates with zero fit warnings are 20 of 20. The probed checker-invisible classes (decoration covering text, mid-word splits, sliced glyphs) did not recur. The remaining caveat is generation reliability in the calendar slot, which took roughly seven generations across batch and reruns before succeeding.

## Palette audit

22 scored cycle 36 designs: warm-cream 10, warm-cream with rust 4 (food truck costs, quilt progress, poached peaches, rice pudding; all warm subjects), cool-pale 5, other-pale 3, pale-neutral 2, dark 2. Explicit olive calendar and cinema crimson rendered as specified. Warm grounds ran heavy this cycle (10 of 22) even though rust pairing stayed within warm subjects; the classifier also flags gold and brown accents on the dark trumpet fund and cool fjord grounds, which are not warm-cream pairs.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: recovered olive calendar clean at both dates, fjord scene with smooth bands and ferry symbols instead of a drawn boat, projector fan and archery target as clean geometric line motifs, food truck costs recomposed per size. Minor flaws, none P0: generous whitespace below the calendar grid; the large quilts layout repeats both measures redundantly with empty bottom space (scorer-noted); one slightly angular ridge point on the fjord's middle band; warm-cream ground heaviness on unspecified prompts; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 36 by blind tally is clean (22 of 22 PASS, zero verified P0 defects, zero warnings on scored designs) with the generation caveat kept in the tally: 19 of 22 batch-final-valid before rerun recovery, the calendar slot needing two reruns. By the strict all-batch-valid convention the clean streak remains at zero. Cycle 37 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 36 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-36/prompts.json`, `rerun-prompts.json`, `rerun2-prompts.json`, and `rerun3-prompts.json`, renders under `out/c36/` plus the January calendar render under `out/c36-jan/`. No parallel rendered review for this cycle was present at commit time.
