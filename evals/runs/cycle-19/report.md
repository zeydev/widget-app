# Cycle 19 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 63d3381 (cycle 18).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-19/prompts.json`, ten categories with two each. Regression probes: 20-tick row at small, small-weather hero, split-column train kit header, done-state texts (jam, morning run).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (18 first try, 3 after repair at attempt two, 1 at attempt four for climbing). Zero warnings in every record and in the checker sweep. `variantObserved=max` on all 22 records.

## Blind scoring and verified defects

Four fresh subagents (subsets 6, 6, 6, 4): 19 PASS, 3 FAIL items across two defect classes, all verified by the coordinator on the renders. No rejected claims.

Defect class one, calendar stack overflow: `c19-cal-large-month` and its slate edit both slice the "December 2026" title glyphs horizontally in both modes. The grid, weekday alignment, today marking, and weekends are otherwise correct. Root cause in the design file: a 30-point serif title with no frame inside a stack whose counted height (padding 40, spacing, title, divider, weekday row, five week rows, footer) exceeds the 382-point large canvas, so the centered overflow clips the first line. The checker cannot see this class.

Defect class two, ellipsised day labels: `c19-training-medium-climbing` weekday dot strip reads "M..." and "W..." for Mon and Wed in both modes, while Tue, Thu, Fri, Sat, Sun fit. Cells too narrow for three-letter labels at their font size.

Everything else passed, including both remaining edits (boarding day added with the plane-line motif kept), the 20-tick words row at small with both counts readable in every size, bakery scope and math in every size (320, 210, 95, 60 sum to 685; flour share claim true), jam and morning-run done-state texts, Helsinki hero temperature, and the train kit header complete in its column. Snapshot offsets (flight 69 days, weather header versus Dec 12 rows) noted as artifacts under the briefed tolerance.

## Fixes landed

Two prompt rules in `ai/prompts/system.md`, bundle rebuilt, tests 278 green:

- Calendar height is counted as a written sum before designing: padding top and bottom, title at font size times 1.3, divider, weekday row, every actual week row in `data.weeks` at its cell height (December 2026 needs five rows, not six), footer, and stack spacing between every pair of blocks. Total under 382 points on large, or shrink cell height or title size.
- Day labels in a strip are never ellipsised: each label gets a cell at least as wide as its full text at its font size, or one letter for every day consistently.

## Focused reruns

- Climbing (`c19-training-medium-climbing-r1`): valid first try, zero warnings. Blind PASS: all seven day labels complete, sessions named, no grades invented.
- Calendar create and edit: the first two rerun rounds (`-r1`, `-r2`) each exhausted four attempts with incomplete JSON and their edits cascaded at attempt zero. No design was produced in those rounds. The third retry (`-r3`, after repair at attempt two; edit after repair at attempt three) generated clean, zero warnings, max variant. Blind scoring PASS for both: month title glyphs fully intact in both modes, grid correct, slate weekends applied in the edit with teal today preserved. The coordinator verified both renders by eye before scoring. The two truncated rounds are recorded as generation-length failures on the longest prompt shape, not design defects; cycle 20 carries a fresh calendar prompt as the watch item.

Reruns do not count toward the batch.

## Palette audit

22 cycle 19 batch designs: warm-cream 6, warm-cream with rust 3, cool-pale 11, other-pale 2, pale-neutral 2, saturated-mid 1 (jam tile's saturated red ground, subject-linked). Explicit sky blue flight field rendered pale sky, obeyed. Weather and water subjects account for the cool weight. No unspecified cool subject landed warm-cream.

## Taste pass

Coordinator pass over the gallery. Strong: jam tile (saturated red field, subject and count unmistakable in words); Helsinki hero temperature holding for the third consecutive small-weather prompt; vintage-book finish list with spine bars; train kit with route line under the title. Minor flaws, none P0 beyond the classes above: calendar rerun today numeral is dark on teal (readable, lower contrast than the edit's white-on-teal); generous whitespace under the calendar grid and above the shoreline band; climbing rerun hill silhouette ends in a sharp peak at its right edge; tracked eyebrow headers persist as house convention.

## Status

Cycle 19 does not meet the stop bar: 22 of 22 valid finals and warnings-free, but three FAIL items across two verified defect classes in the scored batch. Both classes are fixed at prompt level and proven on reruns, with the calendar generation truncation rounds recorded honestly. The loop continues per Zey's direction; cycle 20 launches after this commit with calendar height and day-strip labels as built-in probes. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 19 batch designs, climbing rerun, calendar rerun round 3 and its edit), `results.json`, prompts at `evals/runs/cycle-19/prompts.json`, `rerun-prompts.json`, `rerun-edit.json`, `rerun2-prompts.json`, `rerun2-edit.json`, `rerun3-prompts.json`, `rerun3-edit.json`, renders under `out/c19/`.
