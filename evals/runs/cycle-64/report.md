# Cycle 64 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a747415 (cycle 63 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-64/prompts.json`, ten categories with two each. Probes: computed calendar reliability (plum), chart-label regression after the cycle 44 rule (orchard costs total 365), footer full-height regression (leek potato soup), small recipe completeness (oatcakes), symbol motifs (snowflake frost-fair pair), done-state texts (quinces, sit-ups), hero temperature (Kuopio frost), 28-tick row (tomato plants tied), scene grammar v2 fifteenth full cycle (harbour town), built-subject focal clause third full cycle (the cycle 61 rule, lighthouse glyph).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals. One generation repair: finish60 first output carried a trailing extra brace, coordinator-trimmed and revalidated as attempt 2. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and the orchard-path date `scene-stripes` (three filled bands). Creates with zero warnings on records: 18 of 20 (the calendar create and the orchard-path slot carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0, a text-on-decoration recurrence in a new variant:

- `c64-cal-small-orchardpath`, both modes: the tracked weekday "THURSDAY" lies across two green hill bands while a pale path apex rises into the middle of the word. The word stays readable, but glyph parts sit on the bands. Coordinator-verified.

No claimed P0 was rejected this cycle. Set D's slate-edit brief stated the base footer accurately this time and the edit passed with slate weekends and the plum today fill preserved.

Fix: `ai/prompts/system.md` line 69 gained a tracked-caps/path-apex example inside the existing weekday-on-band clause. Prompts rebuilt; suite green at 287. The focused rerun blind-passed at attempt one (one `scene-stripes` warning kept). Scored replacement: `c64-cal-small-orchardpath-r1`.

Held as generated: plum calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the plum today fill; orchard costs total 365 intact in every size with "this month" in every size and chart labels under their own bars in the right order; leek potato soup footer complete; oatcakes name whole with servings; quinces and sit-ups done states in words; Kuopio large hero rows with a true coldest footer fully inside; tomato plants tied 14 of 28 and 45 of 90 with both names and counts in every size; frost-fair pair with a clean snowflake symbol and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and the orchard-path rerun `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20 (both reruns slot and calendar carry warnings). One verified P0 as generated breaks strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 11, other-pale 8, warm-cream 2, dark 1 (the cello fund on deep plum). Warm-cream with rust: 0, the best diversity figure on this classifier. Explicit plum, winter blue, and spring tones rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fifteenth cycle: the harbour-town scene passes blind and bleeds to the left, right, and bottom edges for the first time in several cycles (gradient sky, sun disc on the far crest, lighthouse glyph seated on a ridge at a power point, dark leading lane, occluder at left); residual flaws are the sun's lower portion paling where a translucent plane overlaps it, reflection ticks clipped at the bottom tile edge, and the lane reading as a hard dark wedge. Other minor flaws, none P0 beyond the one fixed: orchard-path bands are simple stripes with hard ends; fishing-kit small icons generic (basket, dot) with complete text labels; orienteering right field sparse; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 64 produced one verified P0 (tracked weekday lying on its bands, the small-date weekday slot failing again after cycles 48, 52, 53, 54, 57, 60, and 62, now in readable-on-top form), fixed by a salient example in the existing rule and rerun-passed. The text-on-decoration family remains dominant; the durable checker lint for decoration-versus-text overlap remains the open structural fix in the verification audit. Cycle 65 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-64/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c64/` plus the January calendar render under `out/c64-jan/`. No parallel rendered review for this cycle was present at commit time.
