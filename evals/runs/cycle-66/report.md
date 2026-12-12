# Cycle 66 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8fbfd22 (cycle 65 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-66/prompts.json`, ten categories with two each. Probes: computed calendar reliability (teal), chart-label regression after the cycle 44 rule (cider press total 715), footer full-height regression (roasted squash soup), small recipe completeness (teacakes), symbol motifs (leaf.fill harvest-supper pair), done-state texts (sloes, step ups), hero temperature (Oulu sleet), 16-tick row (gate posts repaired), scene grammar v2 seventeenth full cycle (estuary), built-subject focal clause fifth full cycle (the cycle 61 rule, ferry-hut glyph).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals. Generation repairs (recorded as attempt 2): the month calendar first output carried three extra closing braces (coordinator deleted them at the grid close and tail, checker-validated before scoring); the estuary scene first output carried one extra closer near the end (deleted and checker-validated; an initial wrong single deletion that moved scene children inside a frame was caught by checker schema errors and reverted before the correct deletion); gate posts ticks used an invalid `item.done` condition on a boolean array (coordinator replaced it with `index < 8` at all three sizes). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders) and smokery clean `contrast-low` at 4.31:1 on 11pt header text (blind scorer A read the header whole in both modes; warning kept). Creates with zero warnings on records: 18 of 20 (the calendar create and smokery clean carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0, a text-on-decoration recurrence in the small-date weekday slot:

- `c66-cal-small-locksidem`, both modes: the weekday straddles the teal band top, so its lower glyph parts lie on the band. Coordinator-verified.

No claimed P0 was rejected this cycle. Fix: `ai/prompts/system.md` line 69 gained a straddling-weekday example inside the existing weekday-on-band clause (after the cycle 64 tracked-caps example). Prompts rebuilt; suite green at 287. The focused rerun blind-passed at attempt one with zero warnings. Scored replacement: `c66-cal-small-locksidem-r1`.

Held as generated: teal calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the teal today fill and "Today ·" footer; cider press total 715 intact in every size with "this month" in every size and chart labels under their own bars (the large bars float at differing vertical positions, a minor note only); roasted squash soup footer complete; teacakes name whole with servings; sloes and step ups done states in words; Oulu five-day rows with a true coldest footer fully inside; gate posts 8 of 16 with eight filled ticks and 35 of 70 fence minutes read in every size; harvest-supper pair with a clean leaf motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and smokery clean `contrast-low` at 4.31:1 (kept; the header read whole to the blind scorer). Creates warnings-free in the scored set: 18 of 20 (the rerun is warning-free). One verified P0 as generated breaks strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: warm-cream 8, cool-pale 7, other-pale 7, dark 0. Warm-cream with rust: 8, the warmest batch on this classifier in many cycles, a palette-reflex regression against the cycle 14 rule (most unspecified prompts landed on cream grounds this cycle). Explicit teal and harvest amber rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 seventeenth cycle: the estuary scene passes blind with all text clear above a rounded inset panel (gradient sky, half-sun sunk behind the far crest, hut glyph seated on a ridge, stroked leading line to the hut, reflection dashes, dark left occluder); residual flaws are the panel floating with rounded corners above the bottom edge instead of bleeding, and dashes reading as plain texture marks. Other minor flaws, none P0 beyond the one fixed: cider-press large bars float at differing heights instead of sharing a baseline; lockside original band is a plain rectangle; harvest-supper centre sparse; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 66 produced one verified P0 (small-date weekday straddling its band, the slot having failed in cycles 48, 52, 53, 54, 57, 60, 62, and 64 in shifting variants), fixed by a salient straddle example and rerun-passed. Generation syntax faults also spiked this cycle (three attempts-2 repairs including a calendar brace cluster). The text-on-decoration family remains dominant; the durable checker lint for decoration-versus-text overlap remains the open structural fix in the verification audit. Cycle 67 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-66/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c66/` plus the January calendar render under `out/c66-jan/`. No parallel rendered review for this cycle was present at commit time.
