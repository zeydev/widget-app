# Cycle 43 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: d189f99 (cycle 42 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-43/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (teal), label-frame and chart regressions after the cycle 41/39 fixes (print studio total and labels), footer full-height regression (lentil dahl), decorative foreach waves (winter swimming countdown), fish.fill symbol motif (fishing kit), done-state texts (labels, wall sit), hero temperature (Bergen mist), 40-tick row (book pages, the largest tick stress yet).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 20 of 22 final-valid (15 first try; calendar and print studio at attempt three, crumble, badminton, and slate edit at attempt two) in 668.9 seconds. Book pages and the winterswim edit died on provider `server_error` with no design returned and both recovered first-try on focused reruns. Three warnings on scored designs, all kept in the tally: the calendar `contrast-low` false positive (verified on December and January renders, inherited by its slate edit) and the winterswim `foreach-axis` warning on its decorative waves foreach (inherited by its edit rerun).

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS on scored designs, no claimed P0 defects, nothing to verify or reject. Zero verified design P0 defects.

Held as generated: teal calendar correct at December and January (computed grid verified in structure) with its slate edit preserving the teal today marker; print studio total 745 intact in every size with every label whole beside its amount and chart labels under their own bars (cycle 41/39 fixes held on first generation); book pages 20 of 40 ticks and 75 of 150 gilding minutes with both names in every size at the 40-tick stress level; lentil dahl footer complete; Bergen hero mist temperature with five rows and a footer claim true of every row; canal both days named over smooth bands with the sun clear of the dusk baseline; fish motif a clean single-weight outline symbol; Persuasion and Jane Eyre rows complete with correct author pairing; labels and wall-sit done-states in words; winterswim waves smooth and clear of text in both base and edit (the `foreach-axis` warning has no visible counterpart here, as with the cycle 35 ferry case).

## Warning analysis

Three warnings across scored designs, all kept in the tally. Creates with zero fit warnings: 18 of 20 (calendar `contrast-low` false positive; winterswim `foreach-axis` with no visual defect observed by two scorers or the coordinator). The slate edit and winterswim edit inherit their bases' warnings. No checker-invisible design defects were found this cycle.

## Palette audit

22 scored cycle 43 designs: cool-pale 15, warm-cream 5, pale-neutral 2. Warm-cream with rust: 5 (smokehouse jobs, book pages progress, medlars, lentil dahl, apple crumble; all warm subjects). Explicit teal calendar and loch blue rendered as specified. Grounds ran cool-pale heavy with no dark designs this cycle; rust-flagged accents on cool grounds (tuba fund gold, footbridge, canal rust) are not warm-cream pairs.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: teal calendar clean at both dates, print studio recomposed per size with whole labels, fish outline symbol clean, canal bands smooth. Minor flaws, none P0: generous whitespace below the calendar grid and in the slate edit's lower tile; the winterswim edit's added \"swim weekend\" label sits offset from the count and reads plain against the full event name (scorer-noted); the lentil swoosh motif is abstract (scorer-noted, obscures nothing); tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 43 by blind tally is clean (22 of 22 PASS, zero verified P0 defects) with generation caveats kept in the tally: 20 of 22 batch-final-valid before rerun recovery, and two create warnings leaving 18 of 20 creates warnings-free. By the strict convention it is not strict-clean, so the strict-clean streak stays at one (cycle 40). Cycle 44 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 43 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-43/prompts.json` and `rerun-prompts.json`, renders under `out/c43/` plus the January calendar render under `out/c43-jan/`. No parallel rendered review for this cycle was present at commit time.
