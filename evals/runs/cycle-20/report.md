# Cycle 20 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: e8cf207 (cycle 19).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-20/prompts.json`, ten categories with two each. Regression probes for cycle 19 fixes: calendar whole-stack height, day-strip labels (tennis), done-state texts (bread, evening walk), hero temperature (Vienna), tick row at 14 with both measure names in every size (diagrams).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (16 first try, 6 after repair at attempt two). Zero warnings in every record and in the checker sweep. `variantObserved=max` on all 22 records. Batch generation 473.7 seconds.

## Blind scoring and rejected claim

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS after coordinator verification. No verified P0 defects.

One claimed P0 was rejected with evidence. Scorer D claimed the final "g" in "90 minutes still to log" (diagrams, large) had a sliced descender in both modes. Coordinator zoomed crops of the render show the preview font's single-story open-tail "g": the same complete hook glyph appears in "diagrams" at 13 points, "logged" at 15, and "labelled" at 17, with no straight slice edge. The glyph is intact; the claim mistook the font's open-tail form for truncation.

Cycle 19 regression probes all held on fresh prompts: the calendar month title is intact and the slate edit preserves it; tennis day labels are complete with rest days named (Tuesday, Thursday, Friday); bread and walk done-states name subject and state in text; the Vienna temperature is the hero of its tile; the diagrams tick row (10 of 14) and ring (90 of 180, 50%) read correctly in all three sizes; tailor costs show "this month", all four amounts, and the 1,045 total in every size with correct percentages on large (540, 85, 120, 300). Both edits applied cleanly (slate weekends with today kept; "departure day" added with the route-dot motif kept). Snapshot offsets within two days noted as artifacts under the briefed tolerance.

## Parallel review and the rollover class

A parallel rendered review of this batch is at `evals/runs/cycle-20/rendered-review.md`; it is not the scoring of record and was produced outside this loop's blind pass. It fails the batch on its stricter data-truth and state-resilience gates: advancing the clock to January 1 relabels the calendar's literal December grid as January, and the sample forecast rows stay fixed.

The coordinator verified the calendar half directly. Rendered at 2027-01-01, the original `c20-cal-large-month` shows title "January 2027" over December's grid (1 under TUE) with the today circle on the 1 cell, because the title and footer bind `date.monthName`/`date.year`/`date.weekdayName` while `data.weeks` is a static December matrix and the today condition is a bare `item == date.day`. The sample-forecast half (rows labeled "Today / Dec 12" stay fixed as the clock advances) is the same open class recorded in the cycle 18 and 19 parallel reviews; the expression language has no date arithmetic to generate future rows, and this design honestly labels itself "Sample forecast", so it remains tracked open under the fixed-context rubric rather than counted against this batch, consistent with prior cycles.

## Fix landed

One prompt rule in the Calendars section of `ai/prompts/system.md` (bundle rebuilt, tests 278 green): the grid in `data.weeks` is one literal month and the language cannot compute a grid from the date, so every month name and year in the title and footer is a literal naming that month, never a `date.monthName`, year, or month `dateFormat` binding; the today condition also requires the grid's month and year (`item == date.day && date.month == 12 && date.year == 2026` with the grid's own values), so no cell is marked today outside the grid's month. After the rerun below showed the footer weekday still binding, the rule was tightened the same day: weekday names in a calendar footer are literals for the grid month too, because a bound weekday pairs the render date's weekday with the literal month.

## Focused rerun

`c20-cal-large-month-r1`: valid after repair at attempt two, zero warnings, max variant, 135 seconds. December renders blind PASS (independent scorer): title glyphs fully intact in both modes, header aligned, 1 under TUE, 10 under THU in its circle, weekends readable. Structure verified by the coordinator: title is the literal "December 2026", today conditions carry the month/year guard, and a January 1 render keeps the December title and grid with no cell marked today. One residual in the rerun design: its footer weekday still binds, reading "Fri, Dec 1" at the January render (December 1, 2026 was a Tuesday). The tightened rule above covers cycle 21's calendar as the probe. Reruns do not count toward the batch.

## Palette audit

22 cycle 20 batch designs: warm-cream 5, warm-cream with rust 5, cool-pale 10, other-pale 3, pale-neutral 3, dark 1 (spiced cocoa's subject-linked chocolate ground). All five warm-cream grounds sit on warm subjects: lantern date, bread dough, mittens, ember quote, beef stew. Explicit slate blue for the night bus countdown rendered as specified. No unspecified cool subject landed warm-cream.

## Taste pass

Coordinator pass over the gallery. Strong: tailor small with its stitch-dash rule and clear total, campkit with the header complete in its column and a subject-linked tent silhouette, Vienna hero temperature with fog bars below, cocoa on its dark ground, diagrams small holding both measures clearly. Minor flaws, none P0: the specified navy today fill renders pale blue in light mode in both the calendar and its rerun (readable, wrong shade); the gorge bridge line reads as a clothesline across the bands with a small stairs fragment at the bottom left and a sparse middle field; the beef stew right half is largely empty; the mittens ring is duplicated by a filled/hollow dot pair; tracked eyebrow headers persist as house convention.

## Status

Cycle 20 is clean batch 1 toward the stop bar under the scoring of record: 22 of 22 final-valid and warnings-free, 22 of 22 blind PASS, zero verified P0 defects, one rejected claim recorded with evidence. The parallel review's rollover gate remains partially open (sample forecast staleness, tracked since cycle 18; calendar relabeling now prompt-fixed and rerun-proven, footer weekday residual carried into cycle 21 as a probe). The loop continues per Zey's direction; cycle 21 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 20 batch designs and the calendar rerun), `results.json`, prompts at `evals/runs/cycle-20/prompts.json` and `rerun-prompts.json`, parallel review at `evals/runs/cycle-20/rendered-review.md`, renders under `out/c20/`.
