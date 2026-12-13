# Cycle 76 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: e559811 (cycle 75 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-76/prompts.json`, ten categories with two each. Probes: computed calendar reliability (forest-green, explicit family) with a slate weekend edit, split-layout header regression after the cycle 58 and 70 rules (orchard costs total 850), footer and descender regressions after the cycle 73 and 74 rules (parsnip soup Vegetable loop, bean-row watering lines), small recipe completeness (fruit crumble), symbol motifs (drum harvest-dance pair), done-state texts (medlars, burpees), hero temperature (Kuopio hail), 20-row stepped ticks (bean rows), scene grammar v2 twenty-seventh full cycle (fjord, measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every design valid on its first output with no generation repairs. Warnings on records: only the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders). Creates with zero warnings on records: 19 of 20 (the calendar create carries the false positive).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets A, C, and D passed whole. Subset B found one P0, verified against the render by the coordinator:

- Orchard costs medium split layout: the left-rail tracked header ellipsises to "ORCHAR..." inside its rail frame beside the divider in both modes (split-column header class, cycles 58 and 70, here at medium in a third-width rail). Fixed by adding the medium split-rail example to the split-column header clause (shorten to the subject noun, drop the rail icon, or cut tracking until the header ends at least 8 points before the divider, carrying the full name in the title or total line). Rerun renders "ORCHARD" whole in the rail with costs carried in the total line and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: forest-green calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the forest-green today fill; parsnip soup Vegetable loop complete with its footer inside; fruit crumble name whole with servings; medlars and burpees done states in words with counts; Kuopio five-day rows with a true coldest footer fully inside; bean rows 10 of 20 and 30 of 60 with stepped ticks and both names and counts in every size; harvest-dance pair with a clean drum motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only (false positives on visual evidence), kept in the tally. Creates warnings-free in the scored set: 19 of 20. Not strict-clean (one verified P0 as generated plus the kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 10, cool-pale 6, warm-cream 3, dark 3 (harvest dance pair and medlars). Warm-cream with rust: 2. Explicit forest-green, barn-red, and violet families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-seventh cycle: the fjord scene passes blind with all text clear above an inset bottom panel (gradient sky, plain sun disc seated on the far crest at the right power point, ferry glyph and three pine glyphs on ridges, two reflection dashes, dark foreground occluder breaking the left edge) and earns no `scene-stripes` warning; residual flaws are the panel's hard side edges, the sun disc reading as a plain floating circle, and the empty sky band taking the largest share of the panel. Other minor flaws, none P0: the bean-rows large tile repeats its measure names above and beside the ring; the orchard rerun medium drops the chart for a list at that size; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 76 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 77 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-76/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c76/` plus the January calendar renders under `out/c76-jan/` and `out/c76-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
