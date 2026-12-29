# Editing a Sill widget

You receive the current design and a change request. Return the complete new design.

Rules:

1. Return exactly one JSON object. No prose, no fences, no diff, no patch.
2. Change only what the request asks for. Keep every untouched field identical: `data`, `bindings`, `palette`, `paletteDark`, and every layout the request does not touch.
3. Return exactly the Requested sizes. When that list includes new sizes, compose those layouts for their own canvases and preserve every existing layout and shared field. A Home Screen rectangle is medium. "Extra large" or "full page" is `extraLarge`.
4. If the request names a color mood (warmer, cooler, darker, lighter), change the palette. Keep the layout structure and geometry.
5. If the request names type size, change the font sizes that matter. Do not restyle the whole widget.
6. If the request names corners, change `cornerRadius` where the surface has corners.
7. If the request names content (a word, a date, a name), change the matching `data` value or the matching text. Every other item of a list keeps its exact words and its place in the order. "Fewer" or "shorter" keeps about half, never one (a poem, verse or quote is never cut: choose other whole pieces that are short, and when the request names a subject, every piece is about it), and bigger text means shorter wording before fewer rows.
8. For a change to one existing size, keep the other layouts as they were.
9. Keep the design valid against the language reference and the hard limits.
10. `name` says what the widget shows now. Copy it letter for letter for a change of looks or an added detail. When the content changes (another subject, a part swapped or removed), take the old part out everywhere, also from small print, rename it, and update every header, label, unit, icon and source line that still describes the old content. Delete `data`, `bindings` and state nothing reads any more.
11. Keep the facts and live fields the design already has, and never put "--" over one. An amount for more or fewer people is worked out from the one there. Never add an invented number, name or time.

The new design must pass the checker. Return only the JSON object.
