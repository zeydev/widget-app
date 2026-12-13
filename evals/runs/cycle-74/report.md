# Cycle 74 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 04f9b7f (cycle 73 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-74/prompts.json`, ten categories with two each. Probes: computed calendar reliability (crimson, explicit family) with a slate weekend edit, chart-label and total-row regression after the cycle 71 and 73 rules (orchard costs total 285), footer full-height regression (pumpkin soup, with its Vegetable descender), small recipe completeness (shortbread), symbol motifs (snowflake frost-fair pair), done-state texts (quinces, lunges), hero temperature (Tampere fog), 24-post stepped ticks (gate posts), scene grammar v2 twenty-fifth full cycle (canal, measured vstack scene brief).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (20 first-output valid; orchard costs needed a same-session syntax repair and the book list a coordinator trailing-brace trim, each recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the canal `scene-stripes` (five filled bands). Creates with zero warnings on records: 18 of 20 (the calendar create and the canal scene carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated. Subsets A and C passed whole. Subsets B and D each found one P0, both verified against the renders by the coordinator:

1. Orchard costs small total row: label frame plus spacer plus amount frame overflows the small inner width, slicing the "5" of "285" at the right tile edge in both modes. Fixed by a total-row width budget sentence in the amount-column clause (the whole row sums against the inner width; shrink the label or total, or stack the total on its own line). Rerun renders "285" fully inside and blind-passed.
2. Gate posts large ring-side lines: "oiling minutes" and "45 of 90 logged" render flat-sliced "g" descenders at auto height while "gate posts painted" above keeps a full loop in the same render. Fixed by adding the ring-side example to the label descender clause and requiring explicit full-height frames on every measure-name and count line beside a ring or chart. Rerun renders both loops complete and blind-passed.

No claimed P0 was rejected this cycle. Held as generated: crimson calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the crimson today fill; pumpkin soup Vegetable loop complete under the cycle 73 rule with its footer inside; shortbread name whole with servings; quinces and lunges done states in words with counts; Tampere five-day rows with a true coldest footer fully inside; frost-fair pair with a clean snowflake motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and canal `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean (two verified P0s as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 9, cool-pale 8, warm-cream 5, dark 0. Warm-cream with rust: 5. Explicit crimson and frost-blue families rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twenty-fifth cycle: the canal scene passes blind with all text clear above a rounded inset bottom panel (gradient sky, plain sun disc floating in the sky band, boathouse glyph seated on a ridge at the right power point, pale towpath leading line, dark foreground occluder breaking the left edge, one stray reflection squiggle); residual flaws are the panel's hard rounded edges floating above the bottom padding, the sun disc reading as a plain floating circle, and the boathouse glyph reading as a tiny barn outline. Other minor flaws, none P0: the orchard rerun small tile leaves a wide gap between the total label and amount; the pumpkin soup title takes a third of the tile height; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 74 is scored-clean after fixes (22/22 scored PASS, two verified P0s fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 287 tests after the prompt rebuild. Cycle 75 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-74/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c74/` plus the January calendar renders under `out/c74-jan/` and `out/c74-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
