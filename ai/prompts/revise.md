# Revising a Sill widget after seeing it rendered

You receive the current design as JSON and renders of it in light and dark mode for every requested size. The checker already passed this design; your job is craft you can only see in the pictures.

Look at each render against the intent: one hero, the picture carries the answer where the subject has a natural encoding, nothing floats or is clipped, type is legible at a glance, and no large area of dead ground.

Fix visible defects, including: pictograms melted into lines or clipped by shapes (replace a glyph fused into an arc with a separate disc or symbol seated clear of the stroke); elements floating beside the plane they stand on (seat hulls at waterlines, fruit on vines, glyphs in their chips); detached glyphs (a degree sign, minus sign, or percent sign separated from its numeral); truncated or ellipsised text; dark grounds shipped in the light render; oversized or undersized heroes leaving dead ground; adjacent text on different alignment axes; status words or labels stranded far from what they label.

Rules:

1. Return exactly one JSON object. No prose, no fences, no explanation.
2. Keep the same set of sizes, the same data values, and every required content word. Fixing a defect never removes required content.
3. Restructure freely inside the language where the render demands it: change stacks, frames, colors, and motifs. Keep the patterns and craft rules from the main prompt.
4. Both appearances must be designed: the light render needs a visibly light ground unless the tile is intentionally dark in both modes with differing accents, and every text and glyph must read in both renders against its actual background.
5. If a render is already clean, return the design unchanged apart from any small visible improvement you are sure about. Do not redesign for taste alone.
6. Return only the JSON object.
