# Cycle 86 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a1e9d57 (cycle 85 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-86/prompts.json`, ten categories with two each. Probes: computed calendar reliability (crimson, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (travel costs total 150), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (turnip soup Vegetable loop, leeks watering lines), small recipe completeness (teabread), symbol motifs (lantern ice-lantern pair on amber), done-state texts (long-word elderberries header at twenty-two, burpees), hero temperature (Kokkola frost hills beside the caption), 40-row ticks at the 20-item stepped limit (leeks), scene grammar v2 thirty-seventh full cycle (flower meadow, measured vstack scene brief with every element inside the frame). The reading probe carried an apostrophe title (Tess of the d'Urbervilles).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (20 first-output valid; the Kokkola five-day needed a coordinator trailing-brace trim and the meadow scene a same-session quad-command repair, each recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the meadow `scene-stripes` (four filled bands, gradient in a fill rather than a node). Creates with zero warnings on records: 18 of 20 (the calendar create and the meadow scene carry the warnings above). All renders in this cycle use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated. Subsets A, B, and D passed whole (subset C's scorer first verified the meadow header glyphs on a crop, an intact-render check, not a defect). Subset C found one P0, verified against the renders by the coordinator:

- Kokkola small weather: the right frost hill covers the last letters of the "Sample · Right now" caption in both modes, the caption sitting at hill-crest height beside the hero temperature (caption-on-decoration class, cycles 62 and 68 in shifting variants; earlier prompt examples covered a hill over a caption's first letters and a caption straddling a crest, not its last letters under a peak). Fixed by adding the Kokkola caption-tail example to the decoration-clearance clause. Rerun dropped the hills, kept a snowflake cue at the edge, and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: crimson calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the crimson today fill; travel costs total 150 intact in every size with "this month" in every size and no ellipsised header; turnip soup Vegetable loop complete under the fixed renderer with its footer inside (first recipe cycle with no descender claim); teabread name whole with servings; elderberries header whole at twenty-two with its done state and count in words; Kokkola five-day rows with a true footer inside; leeks 20 of 40 and 66 of 132 with stepped ticks and both names and counts in every size; ice-lantern pair with a clean lantern motif and edit applied; both Hardy rows complete with the apostrophe intact.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and meadow `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (one verified P0 as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: warm-cream 10, other-pale 7, cool-pale 3, dark 2 (weightlifting on charcoal and trombone on dark plum). Warm-cream with rust: 5. Palette-reflex regression noted for the taste pass (warmest ground count since cycle 77).

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirty-seventh cycle: the flower meadow scene passes blind with all text clear above a full-width panel anchored at the bottom padding (orange gradient sky, sun disc seated on the far ridge, flower glyphs on the near ground, cottage glyph for the hay barn at the right power point with a pale path line running to it, wheat glyph at right, dark foreground slope at left); every element stays inside the panel. Residual flaws are the panel's hard side edges, the barn glyph reading as a cottage, and the path line reading as a long scratch. Other minor flaws, none P0: the weightlifting tile's dark ground is the heaviest in the run and its ring motif competes with the session list; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 86 is scored-clean after one fix (22/22 scored PASS, one verified P0 fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 288 tests. Cycle 87 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-86/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c86/` plus the January calendar renders under `out/c86-jan/` and `out/c86-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
