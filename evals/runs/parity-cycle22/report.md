# Parity cycle 22 QA report: rayed lifted arc marker, descending-segment recipe, finals 7.13 on DeepSeek V4.1 Flash

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 18f91315 (parity cycle 21). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## Model change (disclosed confound)

The free Ember model (`ember-go/muse-ember-1.1-free`) was deprecated by the provider at the start of this cycle's generation wave: seven of eight wave-1 delegates failed with "Model muse-ember-1.1-free has been deprecated. Use muse-ember-1.1 instead." On the owner's instruction, generation and all downstream delegates (revisions, judges, finals) were switched to `opencode-go/deepseek-v4.1-flash` with variant `max`. All cycle 22 outputs come from DeepSeek V4.1 Flash max: the two files that had landed on Ember before deprecation (battery, poster originals) were regenerated on DeepSeek so the batch is single-model. The cycle-22 score therefore measures the new model plus the cycle-22 mechanism together; the gain cannot be attributed to the mechanism alone. Baseline for the new model is this cycle.

## What changed

1. **Arc marker `rays` and `lift` (DSL)**: `marker.rays` (boolean, eight short rays around the marker) and `marker.lift` (0 to 0.5, fraction of frame height, offsets the marker outward from the arc centre so the glyph sits just above the stroke) across TS types/schema/checker/render, Swift `Design.swift`/`WidgetView.swift`, docs, language reference, and tests. Suite 334 green (was 332).
2. **Sunset construction reversed to the Lumy reading the cycle 21 reviewer described**: one descending segment (right limb only, start about 255, end about 338, endpoints inside the card), thin gradient stroke (about 3pt at small), small rayed glyph lifted above the line at `sun.progress`, radial glow background behind the arc, event-first headline hierarchy (event name dominant in title case centered, countdown subordinate in words under it). Sunset and harbour few-shot examples rewritten to match; `docs/widget-language.md` and `ai/prompts/language.md` updated.
3. **Harbour overlay subordinate**: one small overlay (event name leading, bound countdown smaller still) instead of a headline block competing with the scene.
4. **Garden diorama first**: diorama construction (moss slab, pond, rocks, vine and bush subjects on the slab, lantern at focal size at least 0.35 of scene height) taught as the primary garden, trellis scene as the alternative; judge dock for flat front-on stripes where the reference is a diorama, token edge lanterns, and pale-wash light grounds.

## Batch and scoring

Fresh pipeline batch: 2 samples/item × (gen + rev1 + rev2) = 48 generations in waves of 8 on DeepSeek V4.1 Flash max. Wave-2 s2 originals hit a transient provider connection error (ECONNREFUSED) on all eight delegates; six were relaunched, all landed on retry. Checker-valid 48/48; no trailing-byte repairs and no judge failures this cycle. Adoption at generation: sunset 2/2 arc + rays + lift, harbour 2/2 arc + rays + lift, garden 2/2 vine; arc/rays/lift and vine retained through both revisions in every version. Dual judges per item (16 verdicts, pools of 6, rotated labels, summed scores, ties to single-judge max then Judge A): sunset s1-rev2 (16.5, split judges 8.5/8), weather s2orig (17.5, both agreed), poster s1-rev2 (18, both agreed), battery s2-rev2 (17.8, both agreed), harbour s1-rev2 (17.2, split 8.5/8.7), garden s1-rev1 (13, split 6/7), budget s2-rev2 (16.4, both agreed), door s2-rev1 (17.2, split 8.7/8.5). Independent blind scoring of the 8 finals:

| Item | Cycle 21 final | Cycle 22 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 5 | s1-rev2 | 7 |
| ref-f2-weather-coat | 6 | s2orig | 8 |
| ref-f1-word-poster | 6 | s1-rev2 | 8 |
| ref-f1-battery | 7 | s2-rev2 | 8 |
| ref-f6-harbour | 6 | s1-rev2 | 6 |
| ref-f6-garden | 4 | s1-rev1 | 5 |
| ref-f5-budget-pace | 6 | s2-rev2 | 7 |
| ref-f8-front-door | 8 | s2-rev1 | 8 |
| **Mean** | **6.00** | | **7.13** |

Nine-batch independent means: 6.00, 5.75, 5.88, 5.75, 5.88, 6.38, 5.75, 6.00, 7.13. Findings:

- **First batch above 7, best batch to date**, under the new model. Caveat: reviewers (judges and finals) are also DeepSeek now and a fresh finals reviewer set each cycle, so score levels are not strictly comparable across the model switch; the relative picture within this batch (harbour and garden lowest) is the usable signal.
- **Sunset +2 to 7, its best result in six measured cycles (5, 5, 5, 3, 5, 7), and the first time no structural cap is named.** The cycle-21 description was built literally (descending segment, rayed lifted glyph, glow, event-first hierarchy) and reviewers stopped dinging missing data, truncation, dead ground, or marker seating. Remaining gaps are refinements: serif display event name against Lumy's compact sans block with the countdown in the same weight family, marker larger and twelve heavy rays against a finer restrained glyph, light peach ground illustrative against a black luminous card, headline centered while the arc sits left-anchored. Note judges in this cycle reapplied the halo-straddle penalty to some rivals, and the independent harbour reviewer now says the glyph should sit ON the path rather than above it; reviewer preferences on above-versus-on are inconsistent, but the rayed small glyph is the closest yet.
- **Weather +2 to 8 (best), poster +2 to 8 (best, ties cycle 18), battery +1 to 8, budget +1 to 7.** Weather: the saturated-blue-both-modes original (s2orig) won both judges; the independent reviewer's remaining gaps are competing bold weights between hero and verdict, a sun icon beside the numeral instead of above it, a BERGEN eyebrow, and flat grounds. Poster: editorial serif hero reads strongly; gloss too large as a second deck, header adds a tier, landscape vector reads generic. Battery: charging capsule adds a third shape, ring reads as a small top badge, heavy grotesque. Budget: green actual line confined to the left third, pill detached under the ring, extra header rows.
- **Harbour flat at 6**: arc and glow work, but the reviewer wants the sun on the path rather than floating above the apex, calls the eight-ray outline with dots "emoji-like", and reads boats/water as clip-art against the photo borrow; the two overlay lines sit at similar weight. The photo-texture gap remains the hard ceiling for flat vector craft.
- **Garden 5 (up from 4), lowest item again**: judges picked the widest fruit-laden trellis (s1-rev1, split 6/7); the independent reviewer dings thin sticks with detached oval leaves, geometric lamp/bushes, dark mode as a colour swap rather than dusk lighting, and the large saturated "Ripening" pill competing with the title. Judge/independent divergence on garden persists.
- **Door 8, flat**: Eve hierarchy and tinted chips land; reviewer wants the state-name-room stack tighter (ENTRY reads as footer), the chip to carry the accessory symbol rather than a lock repeating the state word, and separate accent roles for state versus room.

## Next cycle

Cycle 23 (keep DeepSeek V4.1 Flash max; baseline 7.13):

1. **Sunset refinement**: same-weight sans block for event and countdown (drop the serif display line), marker 0.06 with halo at most 1.6 times and eight fine rays (ray width about 0.22 of radius), tighter localized glow on a darker card, arc and headline aligned on one axis. Judge note: treat above-line versus on-line marker as a stylistic choice, dock only hovering markers or those obscuring the gradient.
2. **Harbour marker placement**: set lift to 0 on the harbour arc so the glyph sits on the path, reduce ray weight, single restrained overlay with clear size drop from event to countdown, add horizon reflection glints and vary boat silhouettes to move away from clip-art.
3. **Garden diorama adoption**: the diorama-first teaching produced vine scenes, not shape dioramas, in this batch; next cycle teaches the diorama as one concrete overlaid composition (stretched-circle moss slab, pond, rocks, focal lantern at 0.35 of scene height or more, no front-on stripe bands) and tracks diorama adoption in the pool. The judge docks for flat stripes and token lanterns are already in place.
4. **Weather second pass**: keep s2orig recipe (saturated both modes) and teach the verdict in regular weight under a lighter oversized numeral, glyph above the numeral, no place eyebrow.

Success criterion: mean at or above 7.13 with harbour or garden moving to 7; a drop back below 6.5 sends the next cycle to per-family templates.

## Status

Parity cycle 22: finals 7.13/10 independent (floor 5), bar batch not met (need mean 8.5, no item below 7). Checker 48/48 valid. Suite 334 green. Swift `rays`/`lift` mirror uncompiled (no Swift toolchain on this box). Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity22s{1,2}-sheets/`, `out/parity22s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity22-raw/`; request dumps under `out/parity22-requests/`.
