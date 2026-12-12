# Cycle 24 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 40d256e (cycle 23).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-24/prompts.json`, ten categories with two each. Probes: computed current-month calendar in the batch slot (forest green), day-strip labels (badminton), done-state texts (socks, stretching), hero temperature (Tallinn), tick row at 22 (guitar chords).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 21 of 22 records final-valid (19 first try, 2 after repair). The calendar slot's attempt-1 candidate was checker-valid with one warning and was saved, but its repair attempt died on a provider `server_error` after 262 seconds, so the record closed `finalOk=false` with no valid final from the pipeline. Generation warnings: the calendar pair each carry one `contrast-low` fit warning (below), and the van kit carries one non-fit `path-jagged` warning. `variantObserved=max` on all 22 records. Batch generation 462.3 seconds. The first launch attempt was refused by the run-folder lock held by the parallel actor's cycle 23 rerun eval; cycle 24 queued behind it and started on its exit, with no lock interference.

## Prompt regime change during this cycle (provenance)

Mid-cycle, the parallel actor sharing this worktree rewrote the Calendars section of `ai/prompts/system.md` and rebuilt the bundle: current-month calendars now bind the title and compute every cell from date bindings over 42 slots with stored month lengths and leap-year handling, while literal week rows are reserved for explicitly named months. The same edit added a sample-weather labeling bullet (relative Today/Day 2 to Day 5 labels with a Sample label and no fixed dates, or a dated range with no relative claims). Cycle 24 generated under that regime. The change is included in this commit for consistency with the artifacts it produced; the rewrite also removed this loop's literal-grid count-back and whole-stack-height bullets, superseded by the computed formula and the retained spacing budget. Tests 280 green, bundle verified consistent by rebuild.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS on the rendered designs, no claimed P0 defects, nothing to reject. The calendar slot was scored on its saved attempt-1 candidate: December grid correct in both modes (1 under TUE, circled 10 under THU, 31 under THU, footer fully bound), slate edit clean. The coordinator independently rendered the candidate at January 1: title rolls to January 2027, day 1 circled under FRI (correct), 31 under SUN, footer consistent. The parallel review additionally clock-checked a six-row month (May 2027) and leap day (February 2028) with correct grids and today markers. Computed current-month calendars therefore close the rollover class that literal snapshots could only mitigate.

Other retests held: badminton sessions and rest days named with no invented scores; socks and stretching done-states in words; Tallinn hero temperature with sleet cue and visible sample label; the five-day forecast uses relative Today/Day 2 to Day 5 rows with a sample footer and no fixed dates, consistent at the January fixture per the parallel review; chords counts (11 of 22 ticks, 70 of 140 at 50%) with both measure names in every size; restaurant scope and 1,465 total in every size with true largest/smallest claims and correct percentages; cabin-day edit applied with the pine motif kept. Snapshot offsets (cabin 18 days, driving test 246) within the briefed two-day tolerance.

## Warning analysis

- Calendar pair `contrast-low` (1.08:1, one each, fit warnings): the flagged node is the today numeral in `onAccent`; the checker compares it against the ground colour rather than the filled circle beneath it. The parallel review measured the real foreground/background pairs at 5.28:1 (light) and 7.66:1 (dark); both renders show the numeral readable on its circle. Recorded as a checker false positive and kept in the tally: creates with zero fit warnings are 19 of 20 (the calendar create carries this one). The parallel review notes the warning also spent a repair attempt in generation, a cost recorded here for the checker backlog.
- Van kit `path-jagged` (1, non-fit): the straight-segment van silhouette. It renders as a deliberate, if highly abstract, vehicle profile; scorer C passed the item with all text readable. Taste note only.

## Palette audit

22 cycle 24 batch designs: warm-cream 3, warm-cream with rust 1 (bakery jobs, a warm food subject), cool-pale 9, other-pale 7, pale-neutral 2, dark 1 (embroidered stars, gold on dark indigo). Explicit forest-green calendar and pine-green cabin countdown rendered as specified; pasta and smoothie warm grounds sit on tomato and banana subjects. No unspecified cool subject landed in the cream-and-rust pairing, and the warm weight fell back from cycle 23's 8 grounds.

## Taste pass

Coordinator pass over the gallery. Strong: the rolling calendar is calm and correct at two dates; snow-country bands are smooth, though the lowest band is near-white against the pale ground and the bands end flat inside the padding; chords ticks stay horizontal at 22 with both measures clear at small; Tallinn's relative sample labeling reads cleanly. Minor flaws, none P0: generous whitespace below the calendar grid; the van silhouette is blocky and hard to recognize (parallel review P2); snow quote and finish list treatments are generic; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 (two consecutive clean batches, 22 and 23) and the loop continues per Zey's standing direction. Cycle 24 does not extend the clean streak on the generation tally: 21 of 22 records final-valid because the calendar repair attempt died on a provider error, even though its saved candidate is checker-valid, renders correctly at December and January (and, per the parallel clock checks, at a six-row month and leap day), and passes blind scoring. Blind tally is 22 of 22 PASS with zero verified design P0 defects; the only batch defects are pipeline- and checker-level, recorded above. Cycle 25 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 24 batch designs, including the saved calendar candidate), `results.json`, prompts at `evals/runs/cycle-24/prompts.json`, parallel review at `evals/runs/cycle-24/rendered-review.md`, prompt regime change in `ai/prompts/system.md` and `ai/prompts.gen.ts` (parallel actor, included here), renders under `out/c24/`.
