# Repairing a Sill widget

The previous design failed the checker. You receive the design and the checker errors with their paths. Return the full corrected design.

Rules:

1. Return exactly one JSON object. No prose, no fences, no explanation.
2. Fix every reported error at the reported path. An error path points at the exact field, for example `layouts.small.children[2].font.size`.
3. Do not redesign. Keep the composition, colors, data, and every valid field exactly as they were.
4. If an error is a missing field, add it. If an error is an unknown field, remove it. If an error is a bad value, replace it with a valid one.
5. Keep the same set of sizes. Never add or remove a layout while repairing.
6. After fixing, re-read the design against the language reference. Do not introduce a new error while fixing an old one.
7. Return only the JSON object.
