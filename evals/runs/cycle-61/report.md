# Cycle 61 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: b22f3ae (cycle 60 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-61/prompts.json`, ten categories with two each. Probes: computed calendar reliability (olive), chart-label regression after the cycle 44 rule (pottery kiln total 585), footer full-height regression (turnip soup), small recipe completeness (welsh cakes), symbol motifs (lantern procession pair, custom vendored glyph), done-state texts (figs, sit ups), hero temperature (Kemi snow), 20-tick row (bean poles), scene grammar v2 twelfth full cycle (market town), stack-budget clause first full cycle (the cycle 60 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals; 20 valid on first output, Kemi five-day and finish57 after syntax-only repair passes (trailing extra braces). Warnings on records: calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders), ferry steps `path-jagged` (straight-segment stepped silhouette; blind scorer A read the tiers as clean rectangles, warning kept), pottery kiln `contrast-low` at 4.49:1 on muted small labels (blind scorer B found them clearly readable in both modes; warnings kept), bean poles `text-overflow` estimate on one large label (blind scorer D read every size whole; warning kept), and market town `scene-stripes`. Creates with zero warnings on records: 16 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0:

- `c61-travel-large-markettown`, both modes: the required layered town scene along the bottom edge is instead a floating inset panel with side and bottom margins, containing only abstract wavy bands, a dark blob, tick marks, and a diagonal stroke — no town buildings, roofs, or clock-tower forms despite the named built subject. Coordinator-verified (panel margins and absence of any focal building form confirmed on the render).

Fix: `ai/prompts/system.md` line 69 gained a built-subject focal clause (when the prompt names a built subject such as a clock tower, mill, lighthouse, hut, or shed, seat one recognizable glyph or simple symmetric silhouette for it on a ridge inside the scene; bands alone do not satisfy a named built subject). Prompts rebuilt; suite green at 287. Focused rerun via generator subagent blind-passed at attempt one (bands bleed full width, clock-tower silhouette with clock face seated on the ridge, houses at both sides; one `scene-stripes` warning kept in the tally). Scored replacement: `c61-travel-large-markettown-r1`.

Held as generated: olive calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the olive today fill; pottery kiln total 585 intact in every size with a true largest-cost claim and readable muted labels; turnip soup footer complete; welsh cakes name whole with servings; figs and sit ups done states in words; Kemi hero snow temperature and a true coldest-day footer; bean poles 10 of 20 and 45 of 90 with both names and counts in every size; lantern procession pair with clean lantern motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` (false positives on visual evidence), ferry steps `path-jagged`, pottery kiln `contrast-low` at 4.49:1 (readable on the renders per blind scoring), bean poles `text-overflow` estimate (no visible counterpart), and market-town rerun `scene-stripes`. All kept in the tally. Creates warnings-free in the scored set: 15 of 20. One verified P0 as generated breaks strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: other-pale 9, warm-cream 6, cool-pale 5, dark 2 (the lantern pair on indigo). Warm-cream with rust: 4 (pottery kiln, bakery slicing, welsh cakes, market town; the olive calendar pair sits on warm grounds with olive accents outside the rust band). Explicit olive and indigo rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 twelfth cycle: the market-town rerun finally seats a recognizable clock tower with pointed roof and clock face on the ridge between two small houses, bands bleeding full width to a bottom-anchored base under a gradient dawn sky; residual flaws are the panel's square bottom corners against the rounded tile and sparse fence ticks. The as-generated scene had no focal form at all. Other minor flaws, none P0 beyond the one fixed: pottery kiln muted labels sit at the contrast floor (4.49:1) though readable; bean poles large has a text-overflow estimate with no visible counterpart; ferry-steps tiers are straight-segment geometry whose jagged warning stands despite reading clean; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 61 produced one verified P0 (town scene floating inset with no built focal forms), fixed by a built-subject focal clause and rerun-passed. Cycle 62 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-61/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c61/` plus the January calendar render under `out/c61-jan/`. No parallel rendered review for this cycle was present at commit time.
