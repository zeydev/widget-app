# Cycle 54 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: f39b28f (cycle 53 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-54/prompts.json`, ten categories with two each. Probes: computed calendar reliability (teal), chart-label regression after the cycle 44 rule (ironmonger stock total 575), footer full-height regression (barley stew), small recipe completeness (rice balls), symbol motifs (basket.fill craft fair pair), done-state texts (eggs, press-ups), hero temperature (Oulu snow), 16-tick row (fence panels), scene grammar v2 fifth full cycle (pine forest), bottom-decoration height budget first full cycle (the cycle 53 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every design valid on its first output with no repair passes. Warnings on records: calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and ironmonger stock `text-overflow` on the large header estimate (no visible truncation counterpart; the header fits whole on the renders). Creates with zero warnings on records: 18 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s:

- `c54-cal-small-harbourwall`, both modes: the weekday word "Thursday" lies across the two decorative harbour-wall bands under the numeral, glyph portions on both bands. Coordinator-verified on both renders.
- `c54-weather-large-five`, both modes: the footer "Coldest: Day 2 · -6°" is sliced by the bottom tile edge, glyph bottoms cut off (the claim itself is true). Coordinator-verified.

Fixes in `ai/prompts/system.md`: the footer rule (line 68) now requires counting the whole stack against the canvas height minus padding, dropping spacers before spending footer space; the small-date rule (line 69) now states weekday glyph bottoms must end at least 8 points above any decorative band top, never placing weekday text over a band even when text renders on top. Prompts rebuilt; suite green at 287. Focused reruns via generator subagents both blind-passed at attempt one with zero warnings. Scored replacements: `c54-cal-small-harbourwall-r1`, `c54-weather-large-five-r1`.

Held as generated: teal calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the teal today fill; ironmonger total 575 intact in every size with per-bar labels and a true largest-line claim; barley stew footer complete; rice balls name whole with servings; eggs and press-ups done states in words; Oulu small hero temperature; fence panels 8 of 16 and 35 of 70 with both names and counts in every size; craft fair pair with clean basket motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence, kept in tally) and ironmonger `text-overflow` (no visible counterpart, kept in tally). Creates warnings-free in the scored set: 18 of 20. Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 13, cool-pale 6, warm-cream 2, dark 1 (press-ups on navy). Warm-cream with rust: 0 — the two warm-cream grounds (barley stew, rice balls) carry green accents, and both are warm food subjects. Best palette diversity by this classifier since the recreated audit began. Explicit teal and willow green rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fifth cycle: the pine forest scene carries a gradient sky panel, overlapping ridges, seated pine glyphs on the ridges, a chapel glyph at a power point, a path leading line, and a cropped foreground occluder, with no `scene-stripes` warning; residual flaws are the hard straight top edge of the inset scene panel, the sun straddling the crest, the barn-like chapel glyph, and the dark occluder covering the path end. The scenes keep improving structurally while staying simple at widget size. Other minor flaws, none P0 beyond the two fixed: finish50 and greenhouse right fields sparse; orchard reading line has a stray trailing comma in its rendering per scorer C's transcription (the sentence itself reads complete; coordinator view confirms the line present whole); press-ups tile is very plain; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 54 was generation-cleanest on first outputs (22/22 checker-valid, no repairs) but produced two verified P0s: the weekday-over-bands variant and the footer-sliced-by-tile variant of the decoration/height classes. Both are now prompt-guarded with numeric rules (band clearance from glyph bottoms; whole-stack height counting). Cycle 55 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-54/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c54/` plus the January calendar render under `out/c54-jan/`. No parallel rendered review for this cycle was present at commit time.
