# Parity cycle 21 QA report: contained arc recovers sunset to 5, finals 6.00

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 9acfdc77 (parity cycle 20). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

Teaching and rubric only (no DSL change this cycle):

1. **Sunset/harbour arc parameters reversed**: contained arc with both endpoints visible inside the card (no edge exit), thin stroke (about 3pt at small), small marker (about 0.07 of frame height, halo at most twice the marker or none), arc seated low anchoring the lower tile. Applied in `ai/prompts/system.md` (patterns 1 and 6), `ai/prompts/revise.md` rule 7, `docs/widget-language.md`, `ai/prompts/language.md`, and the sunset/harbour few-shot examples (sunset arc now center y 1.05 radius 0.72 start 228 end 312, stroke 3.5, marker 0.14 with no halo).
2. **Judge alignment for arcs**: an arc exiting the card edge without a visible end caps at 5 (truncation risk); an oversized marker disc or halo straddling the stroke costs 2; three competing text layers over a scene cap at 5.
3. **Garden text discipline**: exactly one text layer speaks at size (eyebrow plus oversized headline plus central pill fails). **Weather numeral integrity**: temperature and degree sign in one text node. The stale honesty line that said sunset cannot bind was corrected to point at `bindings.sun`.

## Batch and scoring

Fresh pipeline batch: 2 samples/item × (gen + rev1 + rev2) = 48 generations in waves of 8. Checker-valid 48/48. Two delegate files arrived with trailing bytes after the JSON (s1 weather original, s1 weather rev2); both were repaired by deterministic truncation at the exact JSON end and are disclosed here. No judge failures this cycle. Dual judges per item (16 verdicts, pools of 6, rotated labels, summed scores, ties to single-judge max then Judge A): sunset s2orig (13.5), weather s2-rev1 (13), poster s1-rev2 (14-14 tie, single-judge max 8), battery s2orig (16-16 tie, single-judge max 9), harbour s2-rev1 (16, both agreed), garden s2orig (13), budget s2-rev2 (13.5), door s1-rev2 (16.5, both agreed). Three ensemble picks are unrevised originals (sunset, battery, garden): revisions regressed those pools often enough that the judges caught it. Independent blind scoring of the 8 finals:

| Item | Cycle 20 final | Cycle 21 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 3 | s2orig | 5 |
| ref-f2-weather-coat | 6 | s2-rev1 | 6 |
| ref-f1-word-poster | 6 | s2-rev2 | 6 |
| ref-f1-battery | 7 | s2orig | 7 |
| ref-f6-harbour | 6 | s2-rev1 | 6 |
| ref-f6-garden | 5 | s2orig | 4 |
| ref-f5-budget-pace | 6 | s2-rev2 | 6 |
| ref-f8-front-door | 7 | s1-rev2 | 8 |
| **Mean** | **5.75** | | **6.00** |

Eight-batch independent means: 6.00, 5.75, 5.88, 5.75, 5.88, 6.38, 5.75, 6.00. Findings:

- **Sunset recovered 3 to 5; the truncation cap is gone.** Contained endpoints, thin stroke, and a small marker removed the cycle 20 cap. The reviewer now describes the Lumy borrow precisely and consistently with cycle 19's reading: a single DESCENDING blue-to-orange arc segment (not a complete symmetrical dome), a small sun-with-rays glyph sitting ABOVE the line on its descent (not a plain dot straddling it), a soft radial glow, a near-black luminous ground, and a headline whose hierarchy is inverted from ours: the event name ("Sunset") dominant in muted title case, the countdown subordinate under it in words ("in 2 hr, 1 min"). Our picks keep making the countdown the hero under a tracked-caps eyebrow on a flat ground. Five cycles at 5 (and one at 3) have now named the same remaining gaps: segment shape, glyph form, glow, and headline hierarchy. All four are addressable: segment and glyph are arc-node parameters, glow is a radial background, hierarchy is example teaching.
- **Harbour flat at 6 for the third cycle**, now with the same description: thin glowing arc with a rayed glyph above it (ours is thick and flat with a plain disc on the line), photographic texture we cannot reach, and overlay type that should sit small and subordinate under the event name (the cycle 20 reviewer wanted the countdown bolder, this one wants both lines smaller; the invariant is subordinate-to-the-picture, which neither pick achieves while also carrying both signatures).
- **Garden slipped 5 to 4 on pick variance**: the judges' full-bleed trellis original (13) reads to the independent reviewer as crowded crossing zigzag vines, an oversized pill covering a bush, a lantern shrunk to the left edge colliding with the trellis, and a sun disc that merely pales in dark mode. The vine mechanism itself is no longer capped (no botanical-contradiction cap this cycle), but judge/independent divergence on garden remains the widest of any item: judges reward filled trellis scenes, the independent reviewer wants the isometric diorama (moss slab, pond, rocks, one lit stone lantern focal) that the shape-diorama teaching describes but generation rarely builds.
- **Weather flat at 6**: degree glyph still reads detached/high to the independent reviewer in a pick one judge called integrated, plus a location eyebrow and Sample footer the small CARROT card does not carry, a line-drawn sun against CARROT's filled cloud-and-sun, and a rust/yellow verdict against the reference's white. The light ground remains a pale wash where the reference is a saturated blue card in both modes.
- **Poster 6, battery 7, budget 6 flat; door 8 (+1)** back to its cycle 19 level. No structural change touched those families this cycle.
- **Revisions are not reliably additive**: three of eight ensemble picks are originals, and in the garden pool both revisions of the s2 chain introduced capped defects (orchard canopies) the original did not have. The judge ensemble catching regressions is working as designed; production keeps the original in the pool, which the current pipeline already does.

## Next cycle

Cycle 22, built around the now-consistent Lumy description:

1. **Arc marker form (DSL)**: add `rays` (boolean) and `lift` (fraction of frame height, offset outward from the arc centre) to the marker, across TS/Swift/checker/schema/docs/tests, so the sun glyph can sit small, rayed, and just above the line with a tiny halo instead of a disc straddling the stroke.
2. **Sunset construction**: descending segment only (start about 255, end about 338, both ends contained), thin gradient stroke, rayed lifted marker at `sun.progress`, radial glow background (near-black luminous dark ground; warm radial in light), and the flipped headline: event name dominant in title case centered, countdown subordinate under it in words ("in 4 hr, 42 min"). Example rewritten to match.
3. **Harbour overlay subordinate**: event name leads small, countdown under it smaller still, both under the arc-as-hero hierarchy; same segment/rayed-glyph recipe.
4. **Garden diorama first**: concrete shape-diorama recipe (stretched-circle moss slab, pond, rocks, bushes on the slab, lantern at focal size 0.35 or more of scene height) taught as the primary garden construction, with the trellis scene as the alternative; judge dock for flat front-on stripes against a diorama reference and for a token-sized edge lantern.
5. **Weather light ground**: judge dock when the light ground is a pale wash where the reference card is saturated in both modes.

Success criterion: mean at or above 6.25 with sunset at 6 or better (segment/glyph/hierarchy gaps closed); if sunset still caps on hierarchy, the next route is a per-family layout template for the countdown-arc pattern.

## Status

Parity cycle 21: finals 6.00/10 independent (floor 4), bar batch not met. Checker 48/48 valid (2 trailing-byte delegate files repaired by deterministic truncation, disclosed above). Suite 332 green. Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity21s{1,2}-sheets/`, `out/parity21s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity21-raw/`; request dumps under `out/parity21-requests/`.
