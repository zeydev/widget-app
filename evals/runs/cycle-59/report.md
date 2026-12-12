# Cycle 59 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8243e25 (cycle 58 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-59/prompts.json`, ten categories with two each. Probes: computed calendar reliability (crimson), chart-label regression after the cycle 44 rule (market garden total 525), footer full-height regression (leek barley soup), small recipe completeness (dumplings), symbol motifs (leaf.fill harvest pair), done-state texts (chestnuts, skipping), hero temperature (Pori fog), 18-tick row (orchard posts), scene grammar v2 tenth full cycle (moorland), week-tile footer placement rule second full cycle (the cycle 57 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every design valid on its first output with no generation repairs. Warnings on records: calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and moorland `contrast-gradient` (wide-ranging gradient background; text contrast checked against the first stop only by the checker). Creates with zero warnings on records: 18 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0:

- `c59-training-medium-badminton`, both modes: the rest-days footer "Rest days between sessions" is crossed by wave bands covering its glyph bottoms (the fourth recurrence of the week-tile footer class, after cycles 53, 55, and 57). Coordinator-verified.

Fix: `ai/prompts/system.md` line 69 gained a drop-the-wave clause (if the stack ends near the bottom of the tile, drop the wave entirely; a week tile with no decoration passes, a footer under a wave fails). Prompts rebuilt; suite green at 287. Focused rerun via generator subagent blind-passed at attempt one with zero warnings. Scored replacement: `c59-training-medium-badminton-r1`.

Held as generated: crimson calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the crimson today fill; market garden total 525 intact in every size with a true largest-cost claim; leek barley soup footer complete; dumplings name whole with servings; chestnuts and skipping done states in words; Pori hero fog temperature and a true coldest-day claim; orchard posts 9 of 18 and 60 of 120 with both names and counts in every size; harvest pair with clean leaf motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence, kept in tally) and moorland `contrast-gradient` (background gradient range warning; all text readable on the renders, kept in tally). Creates warnings-free in the scored set: 18 of 20 (the badminton rerun is warning-free). One verified P0 as generated breaks strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 8, warm-cream 7, cool-pale 6, dark 1 (pier lanterns on navy). Warm-cream with rust: 5 (the harvest pair counting both designs on their shared copper ground, bakery proofing, dumplings, millstone). Explicit crimson and copper rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 tenth cycle: the moorland scene runs a full-bleed vertical gradient background with all text clear above an inset bottom panel (sun disc on the far crest at left, hut glyph seated at right, leading line, grass ticks, right occluder); scorer C passed it with the panel's hard top edge and bottom-margin float as quality notes, and grass marks clipped by the panel edge. The panel sits low enough that the bottom-anchor rule reads satisfied in spirit, though it does not bleed to the side edges. Other minor flaws, none P0 beyond the one fixed: finish55 and orchard-posts large fields sparse; sewing-kit icons generic with complete labels; Pori large reuses one cloud icon for fog and cloudy with correct words; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 59 generation was cleanest yet on first outputs (22/22 checker-valid, no repairs) but produced one verified P0 in the week-tile footer class, now covered by an explicit drop-the-decoration clause. Cycle 60 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-59/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c59/` plus the January calendar render under `out/c59-jan/`. No parallel rendered review for this cycle was present at commit time.
