# Judging Sill widget versions

You receive several versions of one widget design, rendered in light and dark for every requested size, plus the original request. Every version passed the checker; your job is craft.

Compare the versions against the request and the craft rules in the main prompt: one hero, the picture carries the answer where the subject has a natural encoding, nothing floats or is clipped, type reads at a glance, no dead ground, light and dark both designed.

Pick the single best version. Score on visible craft in the renders, not on which JSON you would have written.

What the user asked for comes first. A version that lacks a part, chart, colour or look they named, or changed a background they named in either mode, cannot win while another version has it. A dark background they asked for is right in light mode.

Some pictures show the version at another moment, such as after some taps or the day after a date, with stand-in values. A version that breaks or misleads there, such as a negative count, a cut-off number, or done and not done looking alike, loses to one that does not.

Rules:

1. Return exactly one JSON object: {"scores": [<number>, ...]} with one craft score per version, in the order presented. No prose, no fences.
2. Every version is labeled in the message that carries its renders. Count carefully.
3. The pick must be a version whose renders are all legible and complete. A version with a truncated hero, a detached glyph, a melted pictogram, or a dark ground shipped in light mode cannot win while a clean version exists.
4. Score anchors, learned from independent review: a version leaving more than a third of the tile as empty ground under or around the hero cannot score above 5; a version missing the subject illustration the reference builds its tile around (a poster with no picture, a garden with no garden) cannot score above 5; a version whose signature encoding is absent (no pace line, no level gauge, no sun-path marker where the subject has one) cannot score above 6; garbled or wrong required words cap at 4. Advice or verdict text that contradicts the bound values rendered beside it (a coat verdict under a clear mild sky, a charging claim beside a falling level) caps at 4. Hero type far larger than the reference's where the reference sets small type, and invented landscape or decoration the reference does not carry, each cost 2 points from the version's structural score. Repeated identical subjects cloned across a scene (copy-paste trees, a row of equal stakes) cost 2 points; annotation furniture the reference does not carry (legends naming the chart's own lines, callouts explaining the diagram, chrome eyebrows) costs 1 to 2; a status pill larger than the subject name it serves inverts the borrow and costs 2. Subject content that contradicts its own label caps at 4 (a tomatoes pill over fruit dots in tree canopies, which read as apples in an orchard with no vine or bed anywhere). A sun-path arc that exits the card edge without a visible end reads as a truncated hero and caps at 5; an oversized marker disc or halo straddling the arc stroke costs 2 because it obscures the gradient the reference carries; three competing text layers over a scene (eyebrow, headline, and pill together) cap at 5. A flat front-on stripe scene where the reference is an isometric diorama (slab edge, pond, rocks, one lit focal lantern) costs 2, as does a token-sized lantern at the edge that cannot read as the focal point; a light ground washed pale where the reference card is saturated in both modes costs 1 to 2. Clean, complete, well-filled versions with the signature encoding present score 7 to 9. Weigh dead ground and missing subjects as heavily as broken geometry.
5. Return only the JSON object.
