# Vector scene research for the Sill generation pipeline (2026-12-13)

Commissioned by Zey after judging widget scenes "very basic... a bunch of colors stacked up on each other" (example: cycle 45 moor, cycle 49 millpond: three flat stripes, hard square ends, floating sun disc). Text and layout quality are not in question; only vector scenes. Three research tracks: flat-illustration craft at widget sizes, generative scene grammar, icon system construction. Full source lists are in the track reports summarized here; key URLs retained.

## Diagnosis: why our scenes collapse into stripes

1. **The prompt asks for stripes.** "Layered scene along the bottom edge" names a silhouette, not a scene. It specifies no plane count, no value structure, no focal element, no edge differentiation, so the model fills the vacuum with its cheapest valid prior.
2. **Primitive collage is the low-risk optimum for LLMs.** A full-width wavy band is one closed path that always renders; organic contours are high-risk (bulges, self-intersections). Research on LLM SVG generation confirms models settle for geometric collage and "overly simplistic shapes" without templates (Baidu SVG root-cause analysis; Chat2SVG, CVPR 2025; LLM4SVG supplement).
3. **No element ever overlaps anything.** Depth-perception research identifies mutual overlap plus height-in-picture-plane as the primary pictorial depth cues. Our bands butt against each other and the sun touches nothing, so no depth is generated at all.
4. **All planes at full saturation, unrelated hues.** Professional scenes compress value with distance (near 4-5 value steps, far 1-1.5) and mix distant fills toward the sky color. Equal-strength bands read as stripes by construction.
5. **Horizon dead center, sun centered or floating.** Both are named amateur tells in the minimalist-landscape and stripey-painting literature.

## What professional flat scenes do instead (consensus across sources)

- **4-5 named depth planes** (sky, far, mid, near, foreground occluder), each with different value range, saturation, edge quality, and detail density. Detail motifs live only on the nearest 1-2 planes, sitting exactly on their ridge lines, never on a flat baseline.
- **Atmospheric ramp**: far layer mixed 55-70% toward the sky color, desaturated to 35% of foreground saturation, hue shifted cooler; mid 25-40% toward sky; near at local color. Worked procedural examples (Kwa SVG landscapes, Lumitree terrain art) ramp amplitude, frequency, saturation, and detail monotonically toward the viewer on exactly this pattern.
- **Horizon on a thirds line** (33-38% ground-weighted or 62-68% sky-weighted), never 50%. Focal element at a power point (x about 33% or 66%), one leading line from a foreground corner to the focal point, one one-sided foreground occluder cropped by the frame covering 12-25% of width, darkest value in scene, breaking at least one band edge.
- **Non-parallel edges**: consecutive ridges never share wavelength, amplitude, or crest position; alternate rise/fall; unequal band heights. The "stripey painting" fix literature: add diagonals, opposing curvature, varied widths.
- **Sky is a designed layer**: minimum 3 gradient stops, warm stop front-loaded within 15% above the horizon, with an analogous bridge hue between warm and cool (orange-to-purple direct blends go muddy; insert coral pink). Sun/moon offset at x 25-32% or 68-75%, partly occluded by the far ridge, optional halo. Never a flat rectangle identical in weight to the ground.
- **Texture is sparse and plane-assigned**: max 3 texture types per scene, only on near/foreground planes: grass tick clusters on crests, water glitter dashes under the light source dimming downward, mist gradient bands (transparent edges) laid between planes, reflection as broken dashes at 20-25% opacity, never a full mirror. Fine grain fails the scale-down test at 170pt.
- **One shape language per scene** (all-rounded or all-sharp), one light direction, dominant color 40-60% of area, at most 3 base hues with everything else as tints/shades of them. Detail budget goes to one focal silhouette; negative space is the largest single area (Duolingo shape-language system: fewest details, exaggerated focal shape, silhouette space).

## Icon system findings

- Construction consensus (Lucide spec, Tabler guide, Material keylines): 24x24 canvas, 20x20 live area, one centered 2px stroke with round caps/joins, keylines circle 20 / square 18 / portrait 16x20 / landscape 20x16, 2-unit minimum gaps, corner radii 2 units (1 under 8px elements), whole-unit skeleton nodes.
- **Filled glyphs must be native drawings, not stroke conversions.** Outlining a 2px stroke shrinks every counter by 4 units total and yields rings, not silhouettes (Tabler unstroke documentation; Phosphor fill weights are redrawn, not converted). Minimums at 24px render: solid features 2 units, enclosed counters 3-4 units, or they plug shut and read as blobs (our book.fill at small sizes is the mild version of this).
- Missing scenic glyphs mostly exist in our current license family (verified): Lucide (ISC) has lighthouse, anchor, wheat, drum, sailboat, flower-2, waves-horizontal, mountain, tree-pine, tent-tree, castle, sunset. Tabler (MIT) adds building-cottage (the hut) and a sailboat that includes its own wave line. Phosphor (MIT) has true filled weights but needs rescale from 256 grid. The one true gap everywhere is lantern (custom-author or MingCute lantern, Apache 2.0).
- Hybrid pattern that fits our renderer: landscape fills drawn as filled shapes (no stroke clash), focal object as a real glyph on the ground line (60-80% of motif width when the motif box is small), secondary details as single-stroke marks. One focal glyph plus at most two grounding marks per motif.
- Authoring pipeline that works (Noo Studio case study): write numeric law first, skeleton in whole squares then round, derive fill from same skeleton, automated refusal checks (live area, min gaps, no broken solids), proof at 16/24/32/48 in both modes, independent judge agent, per-glyph license manifest.

## Proposed scene recipe slots (from the grammar track)

Replace "layered scene along the bottom edge" with a slotted block per landscape type (coast, moor, forest, harbour, mountain-lake): sky+light with gradient stops and sun position; far/mid/near ridges with staggered base Y, wavelengths and amplitudes increasing toward viewer; focal element and its power point; foreground occluder and corner; leading line; palette ramp derived from the accent hue (far = hue-15deg, S x0.35, L66-74 sky-mixed; mid = S x0.75, L42-50; near = S x1.0, L30-38; foreground L16-24); texture set with counts; build order back-to-front (sky, light, far, mist, mid, focal, near, occluder, texture, reflection). Validation checklist: 5+ planes, thirds horizon, monotonic value compression, no shared ridge wavelength, exactly one focal and one occluder, texture only near/foreground, sky 3+ stops, silhouette readable with texture removed.

Worked example (harbour at dusk): 4-stop sunset sky (coral at horizon, pink bridge, violet, indigo top), lighthouse lamp glow as focal light at left power point, distant headland entering from left edge only with tiny masts, calm water plane (the one exempt flat layer) with reflection dashes under the lamp, pier as leading diagonal from bottom-right to lighthouse base, moored hulls along the pier, cropped bollard stack as foreground occluder.

## Sources (selected)

- Depth in flat vector illustration (saturation/opacity table, 3:2:1 scale, squint test): https://www.mmwaxmodels.com/how-to-create-depth-in-flat-vector-illustrations-5-techniques-that-work/
- Pictorial depth cues (overlap + height in plane primary): https://pmc.ncbi.nlm.nih.gov/articles/PMC3485790/
- Duolingo shape language (fewest details, silhouette space, exaggeration): https://blog.duolingo.com/shape-language-duolingos-art-style/
- Stripey painting fixes (diagonals, opposing curvature): https://streamlinepublishing.com/inside-art/how-to-avoid-stripey-paintings-2/
- Procedural SVG landscapes (layer ramps, radial sky stops, fog): https://kwa.ng/procedurally-generated-svg-landscapes
- Generative terrain art (5-layer ramps, trees on ridge function, flipped reflection, mist): https://lumitree.art/blog/terrain-generation
- Flat mountain landscape tutorial (named layers, two-tone trees, texture stamps): https://design.tutsplus.com/tutorials/how-to-create-mountain-landscape-in-flat-style--cms-28759
- Value compression 4-5/3/2/1-1.5 steps: https://willkempartschool.com/how-to-create-depth-in-landscape-painting-understanding-value-compression
- Sunset gradient recipes (pink bridge vs muddy midpoint): https://www.virse.ai/blog/sunset-color-palettes
- LLM SVG failure analysis (primitive collage optimum, semantic planning, template skeletons): https://intl.cloud.baidu.com/en/article/9764082 and https://intl.cloud.baidu.com/en/article/9774812
- Lucide icon specification (24 grid, 2px stroke, radii, gaps): https://lucide.dev/contribute/icons/specification
- Tabler unstroke (stroke-to-fill boolean union, failure modes): https://github.com/tabler/unstroke
- Noo Studio icon pipeline case study: https://noo-studio.com/paper/designing-icons-with-ai/
