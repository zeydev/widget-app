# Cycle 68 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 1c5500b (cycle 67 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-68/prompts.json`, ten categories with two each. Probes: computed calendar reliability (rust red), chart-label regression after the cycle 44 rule (harbour fees total 1120), footer full-height regression (borlotti bean soup), small recipe completeness (Welsh cakes), symbol motifs (wind kite-festival pair), done-state texts (medlars, sit-ups), hero temperature (Pori mist), 18-tick row (footbridges cleared), scene grammar v2 nineteenth full cycle (waterfall), built-subject focal clause seventh full cycle (the cycle 61 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals. One generation repair: the kite-festival edit first output carried a trailing extra brace, coordinator-trimmed and revalidated as attempt 2. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders), tuba fund, finish64, waterfall scene, and footbridges progress `text-overflow` estimates (blind scorers read every affected line whole; warnings kept). Creates with zero warnings on records: 15 of 20 (calendar, tuba, finish64, waterfall, and bridges carry the warnings above).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both last-text-row-on-decoration failures:

- `c68-weather-small-pori`, both modes: the "Mist · Sample data" caption straddles the blue wave crest, its first word sitting on the wave. Coordinator-verified.
- `c68-training-medium-fellrunning`, both modes: the rest-days footer lies across two hill bands, its lower glyph halves on the dark band. Coordinator-verified.

No claimed P0 was rejected this cycle. Fix: `ai/prompts/system.md` line 69 gained a straddling-caption example in the small-tile caption clause and a twin-band footer example in the week-tile clause. Prompts rebuilt; suite green at 287. Focused reruns via generator subagents: fell running passed at attempt one with zero warnings; Pori needed two attempts (the first rerun still left a dome crest touching the caption baseline and was rejected on coordinator view before scoring; the scored second attempt drops the bottom decoration) and blind-passed. Scored replacements: `c68-weather-small-pori-r2`, `c68-training-medium-fellrunning-r1`.

Held as generated: rust-red calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the rust today fill; harbour fees total 1120 intact in every size with "this month" in every size and chart labels under their own bars; borlotti bean soup footer complete; Welsh cakes name whole with servings; medlars and sit-ups done states in words; Pori five-day rows with a true coldest footer fully inside; footbridges 9 of 18 with nine filled ticks and 25 of 50 river minutes read in every size; kite-festival pair with a clean wind motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence) and four `text-overflow` estimates (tuba, finish64, waterfall header row, bridges medium line) with no visible counterpart in blind scoring. All kept in the tally. Creates warnings-free in the scored set: 15 of 20 (both reruns warning-free). Two verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 12, other-pale 6, warm-cream 4, dark 0. Warm-cream with rust: 3 (the rust-red calendar pair and borlotti soup). Explicit rust red and sky blue rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 nineteenth cycle: the waterfall scene passes blind with all text clear above a rounded inset panel (horizontal orange-to-blue gradient sky, sun disc floating at the right crest, white leading path, reflection dashes, large dark occluder dome at lower right); residual flaws are the panel floating with rounded corners above the bottom edge, the sun disc hovering on the crest line, the crude white trapezoid falls shape, and the occluder reading as a plain dark circle. Other minor flaws, none P0 beyond the two fixed: dry-dock hull motif is a trapezoid on blocks (weekday itself clear); watch-kit small icons generic with complete labels; bridges large layout under-filled; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 68 produced two verified P0s in the text-on-decoration family (a sample caption straddling a wave crest and a week-tile footer across twin bands, the footer class recurring after cycles 53, 55, 57, and 59), fixed by salient examples in line 69 and rerun-passed. The family remains dominant; the durable checker lint for decoration-versus-text overlap remains the open structural fix in the verification audit. Cycle 69 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-68/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c68/` plus the January calendar render under `out/c68-jan/`. No parallel rendered review for this cycle was present at commit time.
