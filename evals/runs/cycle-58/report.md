# Cycle 58 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 11e0532 (cycle 57 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-58/prompts.json`, ten categories with two each. Probes: computed calendar reliability (navy), chart-label regression after the cycle 44 rule (print studio total 560), footer full-height regression (nettle soup), small recipe completeness (pancakes), symbol motifs (gift.fill thanksgiving pair on burgundy), done-state texts (cobnuts, stretches), hero temperature (Sundsvall hail), 12-tick row (tool handles), scene grammar v2 ninth full cycle (hill farm), week-tile footer placement rule first full cycle (the cycle 57 rule).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals; 21 valid on first output, Sundsvall five-day after one syntax-only repair pass (brace fault). Warnings on records: calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders), clarinet small `text-overflow` (the header truncation below, checker-visible), and hill farm `scene-stripes` (four bands, no gradient node). Creates with zero warnings on records: 17 of 20.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 19 of 22 PASS as generated, with three verified P0s:

- `c58-habits-medium-smokehouse`, both modes: a giant decorative dome covers the second and third list rows and the footer (only "Sto" of "Stoke the kiln" visible, footer showing "0 o"). Coordinator-verified.
- `c58-budget-small-clarinet`, both modes: tracked header truncated to "CLARINET FU..." beside its icon at small. Coordinator-verified (and checker-flagged at generation).
- `c58-travel-large-hillfarm`, both modes: the sun disc covers the "t" in "stone" ("The s●one wall"), both captions sit on the scene panel, and the scene floats as an inset panel ending well above the bottom with a large empty field below. Coordinator-verified.

Fixes in `ai/prompts/system.md`: line 68 gained a small-tile header frame budget beside an icon (shorten the label or drop the icon before ellipsis); line 69 gained a dome-past-the-first-row clause and a scene-element placement clause (sun, moon, and focal glyphs stay inside the scene area below the lowest text line; a sun disc overlapping a headline letter fails). Prompts rebuilt; suite green at 287. Focused reruns via generator subagents: clarinet and hill farm blind-passed at attempt one with zero warnings; smokehouse needed two attempts (attempt one fixed the layout but wrote literal escape sequences for the middle-dot separators in header and footer, caught on coordinator view before blind scoring; attempt two renders clean separators and blind-passed). Scored replacements: `c58-habits-medium-smokehouse-r1` (attempts 2), `c58-budget-small-clarinet-r1`, `c58-travel-large-hillfarm-r1`.

Held as generated: navy calendar correct at December and January renders (computed grid in structure, single-letter weekday headers aligned over the columns) with its slate edit preserving the navy today fill; print studio total 560 intact in every size with a true largest-cost claim; nettle soup footer complete; pancakes name whole with servings; cobnuts and stretches done states in words; Sundsvall hero hail temperature and a true range footer fully inside; tool handles 6 of 12 and 25 of 50 with both names and counts in every size; thanksgiving pair with clean gift motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only (false positives on visual evidence, kept in tally; both rerun slots and the clarinet and hill-farm replacements are warning-free). Creates warnings-free in the scored set: 19 of 20. Three verified P0s as generated break strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 10, other-pale 6, warm-cream 4, dark 2 (the thanksgiving pair on burgundy). Warm-cream with rust: 3 (smokehouse, quince slices, pancakes; warm subjects). Explicit navy and burgundy rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 ninth cycle: the hill-farm rerun anchors its scene panel at the bottom with all text above it, a shed glyph on a path leading line, and a sun disc inside the scene straddling the crest; residual flaws are the panel's hard top and side edges against the pale field and sparse tick marks. The as-generated scene additionally carried straight-edged stacked bands. Other minor flaws, none P0 beyond the three fixed: smokehouse rerun bottom band is a plain strip; calendar weekday headers as single letters (aligned and correct, terser than the usual three-letter house style); cobnuts and stretching tiles plain; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 58 produced three verified P0s (dome over list rows, small-tile header ellipsis, scene elements over headlines with a floating panel), each fixed by prompt and rerun-passed. The text-on-decoration family remains the loop's dominant defect class across cycles 48 to 58 in shifting variants; the durable checker lint for decoration-versus-text overlap remains open in the verification audit and is the highest-value structural follow-up. Cycle 59 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-58/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c58/` plus the January calendar render under `out/c58-jan/`. No parallel rendered review for this cycle was present at commit time.
