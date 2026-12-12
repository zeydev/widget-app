# Cycle 25 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: f627b4c (cycle 24).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-25/prompts.json`, ten categories with two each. Probes: computed current-month calendar in the batch slot (rust-red), day-strip labels (volleyball), done-state texts (quilt squares, balance), hero temperature (Bergen), tick row at 32 (Spanish flashcards).

Generator: `ember-go/muse-ember-1.1-free#max`. Batch result: 20 of 22 records final-valid (19 first try, 1 after repair; the volleyball and canal items also consumed outer eval-level transient retries, 370 and 315 seconds end to end at one recorded attempt each). The calendar slot exhausted four attempts with incomplete JSON and produced no design; its slate edit cascaded at attempt zero. The 20 produced designs swept checker-valid with zero warnings. Batch generation 702.0 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4, with the calendar pair scored in subset A after rerun round 2). Final tally on scored designs: 22 of 22 PASS, no claimed P0 defects from any scorer. Two slots were scored on focused-rerun designs, recorded below; no claims needed coordinator rejection.

Held retests: volleyball sessions and rest days named with no invented scores; quilt and balance done-states in words; cafe scope and 845 total in every size; flashcards counts (16 of 32, 55 of 110) with both measure names in every size, the 32 ticks wrapping to two horizontal rows at small and medium inside the tile (scorer D PASS, an acceptable adaptation at that count); boat-day edit applied with the bridge motif kept; Bergen five-day rows sequential under relative sample labeling with a true footer claim. Snapshot offsets (canal 212 days, library card 84) within the briefed tolerance.

## Defects and reruns

Calendar generation reliability (pipeline defect, not a design defect): the computed-calendar prompt shape truncated repeatedly. Batch slot: four attempts, incomplete JSON, no design. Rerun round 1 (`-r1` pair): four attempts, incomplete JSON again, edit cascaded. Rerun round 2 (`-r2` pair): create valid on attempt four, edit valid on attempt two, both `variantObserved=max`. The successful candidate was verified by the coordinator on December and January renders: December grid correct (1 under TUE, circled 10 under THU, 31 under THU), January rolls forward correctly (January 2027 title, circled 1 under FRI, 31 under SUN, bound footer consistent), and the slate edit preserves the grid with rust-red today. Scorer A PASS for both. The create carries one `contrast-low` fit warning of the established today-numeral false-positive class (checker compares against the ground, not the filled circle; the numeral is white on rust-red and readable in both modes). Twelve generation attempts across three rounds produced one valid calendar: the long repeated date-arithmetic expressions are the prime suspect for output-length failures, and a more compact computed representation is the recorded next experiment (the parallel review reaches the same conclusion independently). Reruns do not count toward the batch.

Bergen icon overlap (renderer defect, fixed by the parallel actor): the batch Bergen tile placed its rain symbol over the "BERGEN" header, obscuring letters. Diagnosis in the parallel review: the symbol sat in a full-width top-trailing frame and the web renderer stretched the inner symbol box to the frame width, centering the glyph over the title. Fix in `lang/render.ts` (symbols keep intrinsic size inside flexible alignment frames) with a regression test; suite 281 green. The coordinator re-rendered the unchanged batch design under the fix: header clear with a visible gap to the corner icon. A fresh rerun design (`-r1`, first try, zero warnings) separates header and icon in its own layout and passed scorer C in the Bergen slot. The fix and test are included in this commit with provenance.

## Palette audit

20 batch designs present at audit time (calendar slot missing): warm-cream 4, warm-cream with rust 4 (cafe costs, knitted squares, mushroom stroganoff, ginger tea; all warm food or craft subjects), cool-pale 6, other-pale 6, pale-neutral 3, dark 1 (volleyball on dark green). Explicit canal blue rendered pale canal blue as specified. Rerun calendar designs (warm cream ground, explicit rust-red) are excluded from the batch count following prior-cycle practice.

## Taste pass

Coordinator pass over the gallery. Strong: fens tile with drainage-mill silhouette and sun disc over smooth bands; flashcards recomposed per size with the tick wrap reading clearly; canal bridge-arch silhouette; Bergen rerun's clean corner icon and hero temperature. Minor flaws, none P0 beyond the classes above: calendar whitespace below the grid; the canal bridge block is comparatively prominent; generic shells on the minimal recipe and countdown tiles where the prompts asked for restraint; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 (two consecutive clean batches) and the loop continues per Zey's standing direction. Cycle 25 blind tally is 22 of 22 PASS on scored designs with zero verified design P0 defects after the renderer fix; generation reliability is not clean, because the calendar slot needed three rounds (12 attempts) to produce its design and the batch record tally stands at 20 of 22 final-valid. Both issues are recorded with evidence and a named next experiment for the calendar representation. Cycle 26 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 25 batch designs, Bergen rerun, calendar rerun round 2 pair), `results.json`, prompts at `evals/runs/cycle-25/prompts.json`, `rerun-prompts.json`, `rerun-edit.json`, `rerun2-prompts.json`, `rerun2-edit.json`, `rerun-bergen.json`, parallel review and renderer evidence images in this directory, renders under `out/c25/`.
