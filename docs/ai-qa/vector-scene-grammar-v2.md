# Vector scene grammar v2: design (2026-12-13)

Approved by Zey 2026-12-13 (option: scene grammar v2 plus glyphs). Research basis: docs/ai-qa/vector-research.md.

## Problem

Travel and reading scenes render as 2-3 full-width flat bands with a floating sun disc and hard square ends. Root causes: the prompt asks for layered bands; no plane ever overlaps another; all layers sit at full saturation in unrelated hues; horizon sits mid-tile; no focal element, occluder, or texture assignment.

## Design

1. **Prompt grammar (ai/prompts/system.md)**: scenes are planned as depth planes (sky, far, mid, focal, near, one foreground occluder; minimum five including sky on large travel scenes). Horizon on a third of the scene height. Ridges staggered with growing wavelength/amplitude toward the viewer, non-parallel, alternating rise/fall, mandatory overlap chain. Atmospheric palette ramp from at most three base hues (far mixed 55-70% toward sky, mid 25-40%, near local, foreground darkest), sky gradient minimum three stops with front-loaded warm stop and bridge hue. One focal element at a power point plus one leading line; exactly one cropped foreground occluder; sun/moon offset and partly occluded or haloed. Texture sparse, max three types, near/foreground planes only, motifs on ridge heights. Build order back-to-front. Still water is the one flat-top exempt plane.
2. **Checker warning (lang/checker.ts)**: `scene-stripes` warns when a layout holds three or more full-width filled band paths (maxWidth infinity or width at least 240, height at most 120) and no gradient node. Gradient skies and fewer bands exempt it. Warning only, counted in the fit tally like other warnings.
3. **Glyph library (lang/symbols.ts)**: vendor Lucide lighthouse, anchor, wheat, drum, flower, waves (ISC), Tabler building-cottage as `cottage` (MIT), and a custom `lantern`, all 24-grid 2px stroke round language matching existing entries. These names are outside the SF Symbols catalog; the web renderer draws them from the map and Swift parity would need custom assets (out of editable scope, flagged here).
4. **Validation**: cycle 49 wool P0 fixed by a header-qualifier sentence in the same commit. Millpond rerun under v2 as a validation probe (scored design remains the as-generated millpond; the probe is evidence for the grammar, judged blind alongside). Full validation is the cycle 50 travel scene under the new player rules.

## Non-goals

No code templates for scenes (rejected option 2 for now; revisit if grammar v2 underdelivers after two cycles). No stroke-to-fill conversions. No Swift Packages changes.
