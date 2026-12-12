# Cycle 63 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 116b2d4 (cycle 62 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-63/prompts.json`, ten categories with two each. Probes: computed calendar reliability (moss green), chart-label regression after the cycle 44 rule (bakery stall hire total 350), footer full-height regression (parsnip pear soup), small recipe completeness (fruit scones), symbol motifs (gift.fill lambing-day pair), done-state texts (medlars, burpees), hero temperature (Rovaniemi snow), 24-tick row (bean poles tied), scene grammar v2 fourteenth full cycle (coastal path), built-subject focal clause second full cycle (the cycle 61 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals. One generation repair: parsnip pear soup first output carried a premature `]}` before its divider (a subagent repair reply did not change the file; the coordinator removed the premature closer and revalidated it as attempt 2). Warnings on records: weir pool date `path-jagged` (its bottom band renders as stepped rectangles; blind scorer A read the weekday whole and clear, warning kept) and the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders). Creates with zero warnings on records: 18 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both last-text-row-under-dome failures:

- `c63-countdown-small-hedgelaying`, both modes: twin hill domes cover the glyph bottoms of the "February 6, 2027" date line. Coordinator-verified.
- `c63-habits-medium-bakeryglaze`, both modes: a large central dome covers the footer after "none don". Coordinator-verified.

One further claim was rejected with evidence: subset D held that `c63-edit-cal-slate` fails because its footer lacks "Today ·". The base design's footer is `{{ dateFormat(date.now, "EEE, MMM d") }}` with no "Today" wording (confirmed in both design files), the edit prompt asks only for a weekend-tone change with today kept filled, and subset A passed the base with the same footer. The D brief misstated the base footer; the edit preserves it exactly.

Fix: `ai/prompts/system.md` line 69 gained a dome crest cap (crest top at most about a quarter of the tile height above the bottom edge, about 30 points at small; the last text row ends at least 8 points clear of the crest top where the crest peaks, not only at the tile edges). Prompts rebuilt; suite green at 287. Focused reruns via generator subagents: hedge laying passed at attempt one with zero warnings; bakery glaze needed two attempts (the first rerun still left a decorative spike under the footer's first word and was rejected on coordinator view before scoring; the scored second attempt carries no bottom decoration, after a coordinator trailing-brace syntax trim) and blind-passed. Scored replacements: `c63-countdown-small-hedgelaying-r1`, `c63-habits-medium-bakeryglaze-r2`.

Held as generated: moss-green calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the moss today fill; bakery stall hire total 350 intact in every size with "this month" in every size and chart labels under their own bars; parsnip pear soup footer complete; fruit scones name whole with servings; medlars and burpees done states in words; Rovaniemi large hero rows with a true coldest footer fully inside; bean poles tied 12 of 24 and 50 of 100 with both names and counts in every size; lambing-day pair with clean gift motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and weir pool `path-jagged` (stepped-rectangle band, weekday clear). All kept in the tally. Creates warnings-free in the scored set: 18 of 20 (both reruns warning-free). Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 12, cool-pale 6, warm-cream 4, dark 0. Warm-cream with rust: 2 (bakery stall hire, bakery glaze; warm subjects). Explicit moss green and spring green rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fourteenth cycle: the coastal scene passes blind with all text clear above an inset bottom panel (smooth gradient sky, sun disc on the far crest left of centre, station glyph seated on a ridge, path leading line, sparse ticks, dark left occluder); residual flaws are the panel's hard straight edges against the pale field, the angular straight-segment path, the crude barn-like station glyph, and the hard diagonal foreground edge. Other minor flaws, none P0 beyond the two fixed: weir pool bottom band reads as stepped rectangles rather than a smooth pool form; finish59 left-heavy with a large empty right field; Rovaniemi snow cue floats right of the degree sign rather than at the tile edge; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 63 produced two verified P0s in the text-on-decoration family, this time domes and hills swallowing the last text row (a countdown date line, a habits footer), fixed by a dome crest cap in line 69 and rerun-passed. The family remains dominant across small-date weekdays, week-tile footers, captions, and now dome crests; the durable checker lint for decoration-versus-text overlap remains the open structural fix in the verification audit. Cycle 64 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-63/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c63/` plus the January calendar render under `out/c63-jan/`. No parallel rendered review for this cycle was present at commit time.
