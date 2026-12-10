# WidgetCore

The shared core that draws Sill widgets. One JSON design, one SwiftUI renderer, used for both the in-app preview and the WidgetKit widget extension. The language it implements is fixed in `docs/widget-language.md` and `lang/schema.json`.

## What is in the package

| File | Owns |
|---|---|
| `Sources/WidgetCore/Design.swift` | `WidgetDesign`, `Node`, `Modifiers`, `JSONValue`, and every supporting type. Decoding rejects unknown fields and unknown node types at every level, and rejects any `version` other than 1. |
| `Sources/WidgetCore/Expression.swift` | The expression engine: tokenizer, parser with the spec precedence, evaluator, all whitelisted functions, a 200 character limit, a 100 step limit, template interpolation, and the null failure rule. An error always evaluates to null and never throws into the renderer. |
| `Sources/WidgetCore/Context.swift` | `WidgetContext.make(design:now:timeZone:weather:)`. Builds `date.*`, `countdown.*` (only when `bindings.countdown.target` exists and parses), `weather.*` (fixed Lisbon sample by default), and `data.*`. |
| `Sources/WidgetCore/WidgetView.swift` | `WidgetView`, the SwiftUI renderer. It draws the layout at the reference canvas size (small 170 by 170, medium 364 by 170, large 364 by 382 points) and scales uniformly to the proposed size. |

Expression semantics follow the spec and the shared rules with the TypeScript engine: null, false, 0, the empty string, and the empty array are falsy. `+` with a string on either side concatenates. Comparing mismatched types gives false, except `!=` which gives true. Division and modulo by zero give null. Whole numbers print with no trailing `.0`. `format` patterns are `"0"`, `"0.0"`, `"0.00"`, `"#,##0"`, and `"#,##0.0"`, rounding half away from zero. `round` also rounds half away from zero. `pad(n, w)` zero pads the integer part to width `w` and keeps a leading minus. `daysUntil` counts whole calendar days in the context time zone. `dateFormat` supports exactly `"EEE"`, `"MMM d"`, `"MMMM d"`, `"HH:mm"`, `"h:mm a"`, and `"EEE, MMM d"` with `en_US_POSIX` names. Any other pattern gives null.

Countdown decomposition: the remaining interval is floored into whole days, then remaining hours (0 to 23) and minutes (0 to 59). `totalHours` is whole hours in total and goes negative once past. Once past, days is negative and hours and minutes keep their 0 to 23 and 0 to 59 ranges because the decomposition floors.

The renderer maps every node and modifier from the spec table, applied in the fixed order: `if`, `padding`, `frame`, `offset`, `rotation`, `opacity`, `blur`, `background`, `overlay`, `cornerRadius`, then `clip` when true. Palette names resolve through `paletteDark` in dark mode and fall back to `palette`, then to the primary color. `foreach` renders at most 20 items. `if` with a falsy value renders nothing. A missing layout for the requested size draws a "Not available at this size" placeholder. Images named by `asset` load from the asset catalog. Images named by `ref` resolve through the injectable `ImageResolver` closure, which draws nothing by default.

## How the app and the widget use it

Neither target links this package yet. A later task wires it in.

In the app, the preview decodes a design, builds a context with `WidgetContext.make` at the current time with sample weather, and shows `WidgetView` at the size the user picks.

In the widget extension, the timeline provider decodes the stored design, builds one context per timeline entry with `WidgetContext.make`, and shows `WidgetView` with the entry size and the current color scheme. The widget renders one entry per time the plan in the spec asks for.

## Tests

`WidgetCoreTests` decodes every file in `lang/examples/` (copied into `Tests/WidgetCoreTests/Fixtures/examples/` by `node scripts/sync-swift-fixtures.mjs` from the repo root), round-trips them, checks unknown field and unknown node type rejection, runs expression cases from the spec, checks context fields for a fixed date of 2026-12-10 09:30 UTC with a countdown target two days out, and renders every example at every size through `ImageRenderer`.

## Parity plan

The TypeScript side writes `lang/fixtures/expressions.json` in a parallel phase. Each entry has a source expression, a fixed context, and the expected value. A later task adds a test here that replays that fixture file through the Swift engine, so the two engines cannot drift apart without a red build on one side.

One known gap by design: the weather example uses the `dateFormat` pattern `"EEE HH:mm"`, which is outside the six supported patterns. The Swift engine evaluates it to null, so that text renders empty. The checker reports the pattern at check time.
