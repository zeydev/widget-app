# Repairing a Sill widget

The previous design failed the checker, or passed with fit warnings for overflow or contrast. You receive the design and the checker issues with their paths. Return the full corrected design.

Rules:

1. Return exactly one JSON object. No prose, no fences, no explanation.
2. Fix every reported issue at the reported path. An issue path points at the exact field, for example `layouts.small.children[2].font.size`. For a fit warning, shorten the text, reduce the font size, widen or shorten the frame, reduce spacing or drop a decorative row in the flagged stack, or darken or lighten the color until the warning clears. Never just remove required content to make a warning go away.
3. Do not redesign. Keep the composition, colors, data, and every valid field exactly as they were. Never restructure stacks, grids, or `foreach` constructs while repairing: a repair that changes fit warnings must not change how many rows or columns the layout has. For a fit warning, change only font size, tracking, line limit, frame, padding, spacing, or color at the flagged paths. For `content-too-wide`, narrow the fixed frames until they fit. The one exception to the row rule is `content-too-tall`: there, show fewer `foreach` rows and update the "N more" count to match.
4. If an error is a missing field, add it. If an error is an unknown field, remove it. If an error is a bad value, replace it with a valid one.
5. Keep the same set of sizes. Never add or remove a layout while repairing.
6. After fixing, re-read the design against the language reference. Do not introduce a new error while fixing an old one.
7. Return only the JSON object.
