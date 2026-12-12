# Cycle 55 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2d77b42 (cycle 54 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-55/prompts.json`, ten categories with two each. Probes: computed calendar reliability (indigo), chart-label regression after the cycle 44 rule (florist costs total 580), footer full-height regression (lentil stew), small recipe completeness (oatcakes), symbol motifs (wheat harvest pair, vendored in cycle 49), done-state texts (blackberries, squats), hero temperature (Turku sleet), 20-tick row (gate posts), scene grammar v2 sixth full cycle (river), bottom-decoration height budget second full cycle (the cycle 53 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every design valid on its first output with no repair passes. Warnings on records: calendar pair `contrast-low` only (known today-numeral false positive, visually verified at December and January renders). Creates with zero warnings on records: 19 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both text-on-decoration variants of the recurring class:

- `c55-travel-large-river`, both modes: the captions "Willows trailing in slow water" and "One river · dawn to dusk" sit directly on the scene decoration (sky band and sky/hill boundary), and the scene floats as a rectangular inset panel ending well above the tile bottom with a large empty field below, against the prompt's bottom-edge scene. Coordinator-verified.
- `c55-training-medium-cycling`, both modes: decorative wavy bands pass through the footer "Rest days between sessions", splitting glyphs across contrasting bands behind their lower portions and descenders. Coordinator-verified.

Fix: `ai/prompts/system.md` line 69 now states generally that no text line sits on a decorative band, hill, wave, or scene panel even when text renders on top and stays readable (footers, captions, and day lines clear the decoration top edge by at least 8 points), and that a bottom scene anchors to the bottom edge with no empty field floating below it. Prompts rebuilt; suite green at 287. Focused reruns via generator subagents both blind-passed at attempt one with zero warnings. Scored replacements: `c55-travel-large-river-r1`, `c55-training-medium-cycling-r1`.

Held as generated: indigo calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the indigo today fill; florist total 580 intact in every size with a true largest-cost claim; lentil stew footer complete; oatcakes name whole with servings; blackberries and squats done states in words; Turku hero sleet temperature and a true coldest-day claim with the footer fully inside; gate posts 10 of 20 and 55 of 110 with both names and counts in every size; harvest pair with clean wheat motif and edit applied.

## Warning analysis

Calendar pair `contrast-low` warnings are false positives on visual evidence and stay in the tally. Creates warnings-free in the scored set: 19 of 20 (both reruns warning-free). Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 10, other-pale 6, warm-cream 5, dark 1 (squats on near-black). Warm-cream with rust: 5 (the harvest pair counting both designs on their shared amber ground, joinery bench, lentil stew, oatcakes; all warm subjects). Explicit indigo and amber rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 sixth cycle: the river rerun anchors its scene panel to the bottom edge with all text above it, a ferry glyph seated on the mid band, reflection dashes, and a foreground occluder; residual flaws are the abrupt rectangular gradient block at the panel top-right, the crude straight diagonal cut on the occluder, and a sun disc floating fully above the crest rather than occluded by it. The as-generated river also carried a straight-edged middle band with a hard pointed end. Scenes remain simple but structurally sounder each cycle. Other minor flaws, none P0 beyond the two fixed: finish51 and cycling rerun right fields sparse; camera-kit icons very simplified (single solid memory-card symbol) with complete labels; gate posts large has unused space; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 55 was generation-cleanest on first outputs (22/22 checker-valid, no repairs) but produced two verified P0s in the text-on-decoration family, now covered by a generalized rule plus the bottom-anchor requirement. The family has recurred in cycles 34, 48, 50, 52, 53, 54, and 55 in shifting variants; a durable checker lint for text-versus-decoration overlap remains the open structural fix (see verification audit). Cycle 56 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-55/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c55/` plus the January calendar render under `out/c55-jan/`. No parallel rendered review for this cycle was present at commit time.
