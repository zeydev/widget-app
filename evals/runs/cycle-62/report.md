# Cycle 62 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 23c52ed (cycle 61 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-62/prompts.json`, ten categories with two each. Probes: computed calendar reliability (slate blue), chart-label regression after the cycle 44 rule (bakery oven total 410), footer full-height regression (cauliflower soup), small recipe completeness (drop scones), symbol motifs (waves solstice-swim pair, vendored in cycle 49), done-state texts (sloes, step ups), hero temperature (Joensuu fog), 18-tick row (raised beds watered), scene grammar v2 thirteenth full cycle (woodland), built-subject focal clause first full cycle (the cycle 61 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, every design valid on its first output with no generation repairs. Warnings on records: calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders), smokehouse packing `text-overflow` estimates on two medium lines (blind scorer A read every label whole; warnings kept), and woodland `scene-stripes` (six filled bands, gradient in a fill rather than a sky node). Creates with zero warnings on records: 17 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both text-under-decoration recurrences in small tiles:

- `c62-cal-small-millrace`, both modes: the wave band slices through the weekday word, covering its lower glyph parts so "Thursday" is not fully readable. Coordinator-verified.
- `c62-weather-small-joensuu`, both modes: the blue hill shape covers the first letters of the "Sample · Fog" caption. Coordinator-verified.

Fix: `ai/prompts/system.md` line 69 gained an explicit small-tile caption clause (captions beside a hero temperature clear the decoration top edge like every other text line; a hill covering the first letters of a sample caption fails). Prompts rebuilt; suite green at 287. Focused reruns via generator subagents both blind-passed at attempt one with zero warnings. Scored replacements: `c62-cal-small-millrace-r1`, `c62-weather-small-joensuu-r1`.

Held as generated: slate-blue calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the slate-blue today fill; bakery oven total 410 intact in every size with whole labels; cauliflower soup footer complete; drop scones name whole with servings; sloes and step ups done states in words; Joensuu large hero rows with a true range footer fully inside; raised beds watered 9 of 18 and 30 of 60 with both names and counts in every size; solstice swim pair with clean waves motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence), smokehouse packing `text-overflow` estimates (no visible counterpart; every label read whole by the blind scorer), and woodland `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 17 of 20 (both reruns warning-free). Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 9, cool-pale 7, warm-cream 4, dark 2 (the solstice-swim pair on deep blue). Warm-cream with rust: 4 (bakery oven, finish58, cauliflower soup, drop scones; warm subjects). Explicit slate blue and deep blue rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 thirteenth cycle: the woodland scene passes blind with all text clear above an inset bottom panel (gradient sky, sun half-disc behind the far crest, pine glyph seated on a ridge, path leading line, grass ticks, left occluder); residual flaws are the panel's hard straight top edge and side insets against the pale field, the sun reading as a plain dome behind the crest, and sparse tick marks. Other minor flaws, none P0 beyond the two fixed: smokehouse packing carries two overflow estimates with no visible counterpart; finish58 right field sparse; archery-kit small icons abstract with complete labels; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 62 generation was the cleanest yet on first outputs (22/22 checker-valid, no repairs) but produced two verified P0s in small tiles (weekday under its band; weather caption under its hill), fixed by an explicit small-caption clause and rerun-passed. The text-on-decoration family remains dominant (small-date weekday slots alone have failed in cycles 48, 52, 53, 54, 57, 60, and 62); the durable checker lint for decoration-versus-text overlap remains the open structural fix in the verification audit. Cycle 63 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-62/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c62/` plus the January calendar render under `out/c62-jan/`. No parallel rendered review for this cycle was present at commit time.
