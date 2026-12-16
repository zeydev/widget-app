# WidgetCore

The shared core that draws Sill widgets. One JSON design, one SwiftUI renderer, used for both the in-app preview and the WidgetKit widget extension. The language it implements is fixed in `docs/widget-language.md` and `lang/schema.json`.

## What is in the package

| File | Owns |
|---|---|
| `Sources/WidgetCore/Design.swift` | `WidgetDesign`, `Node`, `Modifiers`, `JSONValue`, and every supporting type. Decoding rejects unknown fields and unknown node types at every level, and rejects any `version` other than 1. |
| `Sources/WidgetCore/Expression.swift` | The expression engine: tokenizer, parser with the spec precedence, evaluator, all whitelisted functions, a 200 character limit, a 100 step limit, template interpolation, and the null failure rule. An error always evaluates to null and never throws into the renderer. |
| `Sources/WidgetCore/Context.swift` | `WidgetContext.make(design:now:timeZone:weather:health:web:calendarData:state:)`. Builds `date.*`, `countdown.*` (only when `bindings.countdown.target` exists and parses), `weather.*` (fixed Lisbon sample by default), `health.*` (only when `bindings.health` exists and a `HealthData` snapshot is passed; fields whose metric is not in `bindings.health.metrics` are dropped, and nil fields are omitted, never zero), `web.*` (only when `bindings.web` exists and values are passed; only aliases in `bindings.web.mappings` reach the context), `calendar.*` and `reminders.*` (only when `bindings.calendar`/`bindings.reminders` exist; when bound without an ok snapshot they are present but unavailable: real status, `hasAccess` false, empty values), `state.*` (empty object when no state is passed), and `data.*`. |
| `Sources/WidgetCore/WidgetView.swift` | `WidgetView`, the SwiftUI renderer. It draws the layout at the reference canvas size (small 170 by 170, medium 364 by 170, large 364 by 382 points) and scales uniformly to the proposed size. |

Expression semantics follow the spec and the shared rules with the TypeScript engine: null, false, 0, the empty string, and the empty array are falsy. `+` adds two numbers or concatenates two strings. Any other operand pair, including string plus number, is a type error and gives null. Comparing mismatched types with `<`, `<=`, `>`, or `>=` gives false, except `!=` which gives true. Division and modulo by zero give null. Whole numbers print with no trailing `.0`. `format` patterns are `"0"`, `"0.0"`, `"0.00"`, `"#,##0"`, and `"#,##0.0"`, rounding half away from zero. `round` also rounds half away from zero. `pad(n, w)` zero pads the integer part to width `w` and keeps a leading minus; `w` must be an integer from 0 to 100. `len` on a string counts UTF-16 code units, the same as the TypeScript engine. `daysUntil` counts whole calendar days in the context time zone. `dateFormat` supports `"EEE"`, `"MMM d"`, `"MMMM d"`, `"HH:mm"`, `"h:mm a"`, and `"EEE, MMM d"`, plus any composite built from the same tokens (`EEE`, `MMM`, `MMMM`, `d`, `HH`, `mm`, `h`, `a`) joined by spaces, commas, colons, slashes, or dashes, such as `"EEE HH:mm"`. Names are English. A pattern with any other letter gives null.

Countdown decomposition: the remaining interval is floored into whole days, then remaining hours (0 to 23) and minutes (0 to 59). `totalHours` is whole hours in total and goes negative once past. Once past, days is negative and hours and minutes keep their 0 to 23 and 0 to 59 ranges because the decomposition floors.

The renderer maps every node and modifier from the spec table, applied in the fixed order: `if`, `padding`, `frame`, `offset`, `rotation`, `opacity`, `blur`, `background`, `overlay`, `cornerRadius`, then `clip` when true. Palette names resolve through `paletteDark` in dark mode and fall back to `palette`, then to the primary color. `foreach` renders at most 20 items. `if` with a falsy value renders nothing. A missing layout for the requested size draws a "Not available at this size" placeholder. Images named by `asset` load from the asset catalog. Images named by `ref` resolve through the injectable `ImageResolver` closure, which draws nothing by default.

Renderer details that follow the spec's Precise semantics:

- Linear gradient angles use the SwiftUI angle helper: 0 degrees runs from leading to trailing, 90 degrees runs from top to bottom, and the angle grows clockwise.
- A radial gradient radius is a unit fraction of the painted box.
- A `bars` node with `highlightIndex` paints that bar at full opacity and every other bar at 35 percent opacity. With no highlight every bar is full opacity.
- A `ring` starts at 12 o'clock, runs clockwise, and uses round caps with the track behind the progress arc.

## How the app and the widget use it

Neither target links this package yet. A later task wires it in.

In the app, the preview decodes a design, builds a context with `WidgetContext.make` at the current time with sample weather, and shows `WidgetView` at the size the user picks.

In the widget extension, the timeline provider decodes the stored design, builds one context per timeline entry with `WidgetContext.make`, and shows `WidgetView` with the entry size and the current color scheme. The widget renders one entry per time the plan in the spec asks for.

## Tests

`WidgetCoreTests` decodes every design in `lang/examples/` (`index.json` lists the examples and is skipped; the files are copied into `Tests/WidgetCoreTests/Fixtures/examples/` by `node scripts/sync-swift-fixtures.mjs` from the repo root), round-trips them, checks unknown field and unknown node type rejection, runs expression cases from the spec, checks context fields for a fixed date of 2026-12-10 09:30 UTC with a countdown target two days out, and renders every example at every size through `ImageRenderer`.

## Parity status

Parity with the TypeScript engine is active. `node scripts/sync-swift-fixtures.mjs` syncs `lang/fixtures/expressions.json` into `Fixtures/expressions.json` (the 172 shared lang cases, preserving any Swift-side cases appended after that prefix and failing loudly if the prefix diverges), and `ParityTests` replays all 307 cases through the Swift evaluator. Numbers compare with a small relative tolerance. Numbers, booleans, strings, null, arrays, and objects all compare by value. A disagreement fails the `WidgetCore` CI job, so the two engines cannot drift apart without a red build on one side.

The fixture stores `date.now` as an ISO string because JSON has no date type. The test lifts it back to a `Date` before evaluating, so `dateFormat` sees the same value the TypeScript context builder produced.
