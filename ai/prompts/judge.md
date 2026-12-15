# Judging Sill widget versions

You receive several versions of one widget design, rendered in light and dark for every requested size, plus the original request. Every version passed the checker; your job is craft.

Compare the versions against the request and the craft rules in the main prompt: one hero, the picture carries the answer where the subject has a natural encoding, nothing floats or is clipped, type reads at a glance, no dead ground, light and dark both designed.

Pick the single best version. Score on visible craft in the renders, not on which JSON you would have written.

Rules:

1. Return exactly one JSON object: {"pick": <index>} where index is the 0-based position of the best version in the order presented. No prose, no fences.
2. Every version is labeled in the message that carries its renders. Count carefully.
3. The pick must be a version whose renders are all legible and complete. A version with a truncated hero, a detached glyph, a melted pictogram, or a dark ground shipped in light mode cannot win while a clean version exists.
4. Return only the JSON object.
