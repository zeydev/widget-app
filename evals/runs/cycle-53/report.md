# Cycle 53 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: b94dc11 (cycle 52 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-53/prompts.json`, ten categories with two each. Probes: computed calendar reliability (plum), chart-label regression after the cycle 44 rule (pottery studio total 695), footer full-height regression (tomato lentil soup), small recipe completeness (rice pudding), symbol motifs (ticket.fill book fair pair), done-state texts (damsons, wall sit), hero temperature (Bergen rain), 18-tick row (garden gates), scene grammar v2 fourth full cycle (canal).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited on 2026-12-13), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals; 20 valid on first output, 2 after one syntax-only repair pass (sketching kit bracket fault, Bergen five-day brace fault). Warnings on records: calendar pair `contrast-low` only (known today-numeral false positive, visually verified at December and January renders in both palettes). Creates with zero warnings on records: 19 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two verified P0s, both in the recurring decoration-over-text class:

- `c53-cal-small-millleat`, both modes: layered hill crests slice across the weekday glyphs, covering their bottoms ("Thursday" partially buried). Coordinator-verified.
- `c53-training-medium-rowing`, both modes: giant decorative waves cover the day-name column ("Tuesday" reduced to "Tuesd", "Thursday" to "Th", "Saturday" to "S") and part of the rest-days footer. Coordinator-verified.

Fix: `ai/prompts/system.md` line 69 gained a hard bottom-decoration height budget (small tiles: hill/wave band at most about 30 points tall, crest clear of the lowest text baseline; medium and large content tiles: decoration inside the bottom strip, at most about a quarter of tile height, below every text row including day labels and footers). Prompts rebuilt; suite green at 287. Focused reruns via generator subagents: mill-leat rerun blind-passed at attempt one with the weekday fully clear; rowing rerun needed two attempts (attempt one left footer descenders of "days" and "between" cut by the wave edge; attempt two lowered the wave strip clear of the footer and blind-passed). Scored replacements recorded accordingly (rowing at attempts 2).

Held as generated: plum calendar correct at December and January with its slate edit preserving the plum today fill; pottery studio total 695 intact in every size with a true largest-cost claim; tomato lentil soup footer complete; rice pudding name whole with servings; damsons and wall sit done states in words; Bergen hero rain temperature and a true warmest-day claim; garden gates 9 of 18 and 40 of 80 with both names and counts in every size; book fair pair with clean ticket motif and edit applied.

## Warning analysis

Calendar pair `contrast-low` warnings are false positives on visual evidence and stay in the tally. Creates warnings-free in the scored set: 19 of 20 (mill-leat and rowing reruns are warning-free). Two verified P0s as generated break strict-clean status; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 12, other-pale 5, warm-cream 4, dark 1 (mill reading line on navy). Warm-cream with rust: 4 (pottery studio, banjo, tomato lentil soup, rice pudding; all warm subjects). Explicit plum and mulberry rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fourth cycle: the canal scene bleeds along the bottom edge with a vertical gradient sky, overlapping ridges, an inn glyph seated on the mid ridge, a towpath leading line, reflection dashes, and a flat-topped water band (the one exempt calm plane); residual flaws are the hard straight water top edge, the towpath line ending in a floating tip, a thin orange sliver clipped at the very bottom edge, and the sun disc straddling the far crest. Depth and occlusion improve each cycle; the scenes still read simple at widget size. Other minor flaws, none P0 beyond the two fixed: finish49 and the rowing rerun carry large empty right-side fields; sketching-kit icons are flat-generic (palette for the tin, notched book) with complete labels; the mill reading line sits on a navy ground far from the pale house style elsewhere in the batch.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 53 produced two verified P0s in the decoration-over-text class (its fifth recurrence across the loop), fixed by a hard height-budget rule and rerun-passed. The class is now prompt-guarded with numeric budgets in small, medium, and large tiles; a durable checker lint for decoration-versus-text overlap remains open work (see verification audit). Cycle 54 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-53/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c53/` plus the January calendar render under `out/c53-jan/`. No parallel rendered review for this cycle was present at commit time.
