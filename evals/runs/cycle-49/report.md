# Cycle 49 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 648d97d (cycle 48 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-49/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (aubergine), chart-label regression after the cycle 44 rule (ironmonger total 550 with the locks-half claim), small recipe completeness (orangeade servings), footer full-height regression (sweet potato curry), gearshape.fill motif (steam rally pair), done-state texts (wool, rowing machine), hero temperature (Vaasa drizzle), 34-tick row (deck boards).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 22 of 22 final-valid (19 first try; calendar and gymnastics at attempt three, curry at attempt two) in 502.4 seconds, zero warnings on every record, including a warning-free aubergine calendar verified correct at December and January renders (computed grid in structure). Cleanest generation records of the loop so far.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0:

- `c49-habits-small-wool`, both modes: tracked header truncated to "WOOL WOUND TOD...", losing the required word "today" to an ellipsis. Coordinator-verified on both renders.

Fix: the prompt's split-column header rule (system.md line 70) gained a done-state sentence: shorten the header to the subject and carry "today" in the meta line, never an ellipsis header. Prompts rebuilt; suite green at 287 after the grammar work below. Focused rerun `c49-habits-small-wool-r1` (attempt one, 73 seconds, zero warnings) reads "WOOL WOUND" whole with "today" in the meta line and blind-passed. Scored design stands.

Held as generated: aubergine calendar correct at December and January with its slate edit preserving the aubergine today marker (first-try slate generation this cycle); ironmonger total 550 intact in every size with whole labels, chart labels under their own bars, and the locks-half claim exactly true; deck boards 17 of 34 ticks and 60 of 120 screwing minutes with both names in every size and the both-halfway claim matching; Vaasa hero drizzle temperature with five rows and a consistent footer; Hobbit and Fellowship rows complete with the long second title wrapping between words; rowing machine done-state in words; steam rally gear motif clean in base and edit.

## Vector scene grammar v2 (user-directed pipeline work this cycle)

Zey judged the cycle 45 moor and cycle 49 millpond scenes basic stacked stripes and commissioned deep research (three tracks: flat-illustration craft, generative scene grammar, icon systems), saved at `docs/ai-qa/vector-research.md`. Zey approved option 1, scene grammar v2 plus glyphs; design note at `docs/ai-qa/vector-scene-grammar-v2.md`. Implemented this cycle in the same commit:

- Prompt: scenes planned as depth planes (sky, far, mid, focal, near, one foreground occluder) with thirds horizons, staggered non-parallel ridges, mandatory overlap chain, atmospheric tint ramp (far mixed 55-70% toward sky, mid 25-40%), minimum three-stop gradient skies, focal element at a power point with a leading line, exactly one cropped foreground occluder, texture only on near/foreground planes, back-to-front build order.
- Checker: new `scene-stripes` warning when a layout holds three or more full-width filled bands (maxWidth infinity or width at least 240, height at most 120) with no gradient node; three regression tests added. Retroactive sweep flags the as-generated millpond (3 bands, no gradient); generation-time records remain zero-warning under the checker that existed then.
- Glyphs: vendored Lucide lighthouse, anchor, wheat, drum, flower, waves (ISC), Tabler building-cottage as `cottage` (MIT), and a custom `lantern` into `lang/symbols.ts`, with the motif test list updated (the old unknown-symbol example was `lighthouse`). These names sit outside the SF Symbols catalog; Swift parity would need custom assets in Packages (out of editable scope, flagged in the design note).

Validation probe `c49-travel-large-millpond-r1` (same millpond prompt under v2, attempt one, 63 seconds) blind-passed and is visibly improved over the scored original: gradient glow behind an offset haloed sun partly occluded by the far ridge, dark foreground occluder triangle at bottom-left, reflection dashes under the sun, and the new `waves` and `cottage` glyphs in use. It still reads somewhat stripe-led with hard rectangular strip ends, and the checker flags it (four bands; the model's gradient lives in a fill, which the checker does not count as a sky node). The probe is evidence, not a scored replacement: the as-generated millpond remains the scored design. Full validation is cycle 50 onward under the v2 player rules.

## Warning analysis

Zero generation warnings as recorded. Creates with zero fit warnings: 20 of 20 at generation time. The wool defect was checker-invisible. Under the new checker the millpond scene-stripe class is now detectable going forward.

## Palette audit

22 scored cycle 49 designs, recreated classifier: cool-pale 8, other-pale 7, warm-cream 6, dark 1. Warm-cream with rust: 4 (wool rerun shares the original warm ground, deck boards, sweet potato curry, orangeade; warm subjects). Explicit aubergine and engine red rendered as specified; the steam rally accent reads red rather than rust-toned under the classifier hue band.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: ironmonger recomposed per size with true claims, aubergine calendar clean at both dates, Hobbit/Fellowship rows complete. Minor flaws, none P0 beyond the fixed wool header: millpond original bands end in hard floating inset ends with a detached sun disc (scorer C noted; the v2 probe improves all three); the Vaasa large bottom wave band has hard inset ends; stable jobs carries a small unlabeled bar motif (scorer A noted); finish45 second title wraps mid-list; generous whitespace below the calendar grids; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 49 generation records are the cleanest yet (22 of 22 valid, zero warnings), but one verified design P0 (wool header ellipsis) breaks strict-clean status; it was fixed by prompt and rerun-passed. The strict-clean streak stays at one (cycle 40). Cycle 50 launches after this commit with scene grammar v2 in force for its travel scene; cycle 50 and 51 prompt buffers were recreated during cycles 48-49 generation after the reset losses. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 49 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-49/prompts.json` and `rerun-prompts.json`, renders under `out/c49/` plus the January calendar render under `out/c49-jan/`, research at `docs/ai-qa/vector-research.md` and design note at `docs/ai-qa/vector-scene-grammar-v2.md`. No parallel rendered review for this cycle was present at commit time.
