# Cycle 60 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 073ef50 (cycle 59 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-60/prompts.json`, ten categories with two each. Probes: computed calendar reliability (burgundy), chart-label regression after the cycle 44 rule (bakery stall total 555), footer full-height regression (swede soup), small recipe completeness (crumpets), symbol motifs (bird.fill bird-fair pair), done-state texts (plums bottled, waist twists), hero temperature (Gävle sleet), 22-tick row (hive boxes), scene grammar v2 eleventh full cycle (chalk stream), no-text-on-decoration rule third full cycle (the cycle 55 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals; 21 valid on first output, bird fair after one syntax-only repair pass (trailing extra brace). Warnings on records: calendar pair `contrast-low` only (known today-numeral false positive, visually verified at December and January renders). Creates with zero warnings on records: 19 of 20. Both verified P0s below were checker-invisible.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both text-on-decoration recurrences:

- `c60-cal-small-millpond`, both modes: weekday glyph bottoms lie on the teal millpond band under the numeral. Coordinator-verified.
- `c60-travel-large-chalkstream`, both modes: the scene panel overlaps both day blocks — the sun ring covers part of "dawn", the DAY TWO label sits washed-out on a translucent band, reflection bars cross "mill race" — and the panel floats mid-tile above a large empty field instead of running along the bottom edge. Coordinator-verified.

Fix: `ai/prompts/system.md` line 69 gained a stack-budget clause (budget text rows plus scene height against the canvas before writing; if they exceed it, shrink the scene or spacing, never let the panel top edge rise into the last text rows). Prompts rebuilt; suite green at 287. Focused reruns via generator subagents both blind-passed at attempt one (millpond zero warnings; chalk stream one `scene-stripes` warning kept in the tally). Scored replacements: `c60-cal-small-millpond-r1`, `c60-travel-large-chalkstream-r1`.

Held as generated: burgundy calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the burgundy today fill; bakery stall total 555 intact in every size with a verified sum and true largest-cost claim; swede soup footer complete; crumpets name whole with servings; plums bottled and waist twists done states in words; Gävle hero sleet temperature and a true coldest-day footer fully inside; hive boxes 11 of 22 and 50 of 100 with both names and counts in every size; bird fair pair with clean bird motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence, kept in tally) and chalk-stream rerun `scene-stripes` (six filled bands with the gradient in a fill rather than a sky node; the scene itself judged below). Creates warnings-free in the scored set: 18 of 20. Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 8, cool-pale 7, warm-cream 5, dark 2 (tuba on navy, forge jobs on near-black). Warm-cream with rust: 3 (bakery stall, hive boxes, crumpets; the burgundy calendar pair sits on warm grounds with burgundy accents outside the classifier rust band). Explicit burgundy and slate blue rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 eleventh cycle: the chalk-stream rerun anchors its panel at the bottom with all text above it, a mill glyph seated on the far ridge, a sun disc inside the panel straddling the crest, reflection dashes, and a left occluder; residual flaws are the hard-edged inset rectangle, the crude straight-edged trapezoid path at centre, and reflection dashes flush-clipped at the panel bottom edge. The as-generated scene additionally carried a muddy gradient band and a sun ring crossing the dawn headline. Other minor flaws, none P0 beyond the two fixed: forge jobs and tuba tiles are very dark grounds (both readable in both modes); finish56 and hive-boxes large fields sparse; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 60 produced two verified P0s in the text-on-decoration family (small-date weekday over its band; scene panel over day blocks), fixed by a stack-budget clause and rerun-passed. The family remains the loop's dominant defect class; the durable checker lint for decoration-versus-text overlap remains open in the verification audit. Cycle 61 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-60/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c60/` plus the January calendar render under `out/c60-jan/`. No parallel rendered review for this cycle was present at commit time.
