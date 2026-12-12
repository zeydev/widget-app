# Cycle 57 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 25156cc (cycle 56 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-57/prompts.json`, ten categories with two each. Probes: computed calendar reliability (forest green), chart-label regression after the cycle 44 rule (bakery wholesale total 665), footer full-height regression (parsnip soup), small recipe completeness (scones), symbol motifs (lantern solstice pair, custom vendored glyph), done-state texts (quinces, bicycle ride), hero temperature (Lulea snow), 24-tick row (orchard ladders), scene grammar v2 eighth full cycle (fishing village), no-text-on-decoration rule second full cycle (the cycle 55 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals; 21 valid on first output, pond clearing after one syntax-only repair pass (trailing extra brace). Warnings on records: calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and fishing village `contrast-gradient` plus `scene-stripes` (its gradient lives in the layout background, which the stripe checker does not count as a gradient sky node, and it carries five filled bands). Creates with zero warnings on records: 18 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both text-on-decoration recurrences:

- `c57-cal-small-signalbox`, both modes: "Thursday" sits astride the dark silhouette band under the numeral, glyph bottoms and the y descender lying on the band with muddy low contrast in light mode. Coordinator-verified.
- `c57-training-medium-athletics`, both modes: the footer "Rest days between sessions" is crossed by horizontal wavy bands covering its glyph bottoms. Coordinator-verified.

Fix: `ai/prompts/system.md` line 69 gained a week-tile clause (in week and session tiles the footer is the last text row; its full-height frame ends at least 8 points above the decoration strip, which starts below it). The signal-box failure repeats the cycle 54 weekday-off-bands defect despite that rule; its rerun brief restated the stack order explicitly (numeral, weekday full-height frame, clear gap, decoration). Prompts rebuilt; suite green at 287. Focused reruns via generator subagents both blind-passed at attempt one with zero warnings. Scored replacements: `c57-cal-small-signalbox-r1`, `c57-training-medium-athletics-r1`.

Held as generated: forest calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the forest today fill; bakery wholesale total 665 intact in every size with a verified sum and per-bar labels; parsnip soup footer complete; scones name whole with servings; quinces and bicycle ride done states in words; Lulea hero snow temperature and a true coldest-day claim with complete footer; orchard ladders 12 of 24 and 45 of 90 with both names and counts in every size; solstice pair with clean lantern motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence, kept in tally) and fishing village `contrast-gradient` plus `scene-stripes` (the scene is judged below; warnings kept in tally). Creates warnings-free in the scored set: 18 of 20 (both reruns warning-free). Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 10, cool-pale 6, warm-cream 4, dark 2 (the solstice pair on deep green). Warm-cream with rust: 2 (bakery wholesale, signal box; the signal-box warm ground is the defect slot since replaced, whose rerun ground is cool-pale). Explicit forest green and deep green rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 eighth cycle: the fishing village scene runs a full-bleed vertical gradient background (dark teal to orange to pale blue) behind all text with overlapping bottom bands, a sun straddling the far crest, a boat glyph seated at right, reflection dashes, and corner occluders; text stays complete and readable over the gradient. Residual flaws, none P0 beyond the two fixed: band ends float inset with hard cuts rather than bleeding cleanly, a dark diagonal stripe intersects the boat glyph, the lowest reflection dash clips at the bottom edge (decoration sliver, obscures nothing), and the gradient's vertical banding reads metallic. The scene-stripes checker warning fires because the gradient is a layout background rather than a gradient node; whether background gradients should exempt the warning is an open checker question worth a look. Other minor flaws: orchard pruning crops a decorative hill arc and triangle at the bottom edge (scorer-noted finish flaw, obscures nothing); climbing kit has no per-item icons; finish53 and orchard-ladders large fields sparse; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 57 produced two verified P0s in the text-on-decoration family (its eighth recurrence across the loop in shifting variants: small-date weekday over bands and week-tile footer under waves). Both slots are now covered by numeric prompt rules; the durable structural fix remains a checker lint for text-versus-decoration overlap, still open in the verification audit. Cycle 58 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-57/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c57/` plus the January calendar render under `out/c57-jan/`. No parallel rendered review for this cycle was present at commit time.
