# Cycle 78 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: e4415cc (cycle 77 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-78/prompts.json`, ten categories with two each. Probes: computed calendar reliability (indigo, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (bicycle costs total 273), descender regressions after the cycle 73 and 74 rules (split pea Vegetable loop, sweetcorn watering lines), small recipe completeness (pikelets), symbol motifs (waves midwinter-swim pair), done-state texts (plums, crunches), hero temperature (Oulu rain), 32-row stepped ticks (sweetcorn), scene grammar v2 twenty-ninth full cycle (pine valley, measured vstack scene brief with every element inside the frame).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (18 first-output valid; pear harvest and bakery Tuesday and the knitting kit needed coordinator trailing-brace trims and archery a same-session syntax repair, each recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders), the pine-valley `scene-stripes` (four filled bands, gradient in a fill rather than a node), and sweetcorn small `text-overflow` estimate (the small render shows every line whole, kept as a false positive). Creates with zero warnings on records: 17 of 20 (the calendar create, the pine-valley scene, and sweetcorn carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated. Subsets A and D passed whole. Subsets B and C each found one P0, both verified against the renders by the coordinator:

1. Knitting kit split column: the stroked yarn squiggle path crosses the glyphs of the "4 items" count line in both modes. Fixed by a split-column path-clearance sentence in the decoration clause (squiggle, wave, and yarn paths clear every text line in their column by at least 8 points, count lines included, or drop the path). Rerun dropped the path and blind-passed.
2. Split pea soup ingredient list: "Vegetable" renders its "g" descender sliced diagonally to a detached speck in both modes, at a 30pt frame for 19pt type (1.58 times, above the cycle 73 rule). Fixed by raising descender-bearing label frames to font size times 1.8 in the label clause, with this recurrence as the example and a recount at the taller frames. Rerun renders the loop complete and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: indigo calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the indigo today fill; bicycle costs total 273 intact in every size with "this month" in every size, medium split header whole, and every descender complete; pikelets name whole with servings; plums and crunches done states in words with counts; Oulu five-day rows with a true footer inside; sweetcorn 16 of 32 and 40 of 80 with stepped ticks and both names and counts in every size and complete watering loops; midwinter-swim pair with a clean waves motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence), pine-valley `scene-stripes`, and sweetcorn small `text-overflow` estimate (false positive on the render). All kept in the tally. Creates warnings-free in the scored set: 17 of 20. Not strict-clean (two verified P0s as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: cool-pale 10, other-pale 9, warm-cream 3, dark 0. Warm-cream with rust: 3. Explicit indigo and winter-teal families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-ninth cycle: the pine-valley scene passes blind with all text clear above a full-width inset panel anchored at the bottom padding (gradient sky, sun disc seated on the far crest, lighthouse-like fire-tower glyph at the right power point with beacon marks, three pine glyphs on ridges, pale leading path line, dark foreground occluder at the right); every element stays inside the panel this cycle, unlike cycle 77. Residual flaws are the panel's hard side edges, the path line reading as a scratch across the bands, and the tower glyph reading as a lighthouse. Other minor flaws, none P0: the sweetcorn large tile repeats its watering count beside the ring and in the footer line; the knitting rerun's three-dot motif under "items" is unexplained; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 78 is scored-clean after fixes (22/22 scored PASS, two verified P0s fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 79 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-78/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c78/` plus the January calendar renders under `out/c78-jan/` and `out/c78-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
