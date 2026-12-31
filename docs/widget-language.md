# Widget language

Status: phase A1. This document fixes the one format the AI writes, the app draws, and the widget shows. The machine readable form is `lang/schema.json`. The TypeScript types in `lang/types.ts` match the schema. The limits in `lang/limits.ts` match the numbers in this document.

## Why not code

App Store guideline 2.5.2 bans apps that download and run executable code. The AI writes a design in JSON, and the app and its widget extension draw it with their own renderer. A design may also carry `pen`: a small JavaScript function that draws the widget with Sill's built-in kit. It runs in JavaScriptCore, which is part of iOS, and it gets the widget's values and nothing else: no network, files, device features or app code. It changes how one widget looks, never what the app does, and the person can read and change it in the app. The layouts stay in the design as its backup. See `pen/README.md`. Everything else in a design is data and is never executed. The expression language below is a small set of pure reads and math with no assignment, no loops of its own, no network, and no way to call app code. That keeps the design inside the rule and keeps the TypeScript and Swift renderers in step.

## Document shape

A design is one JSON object.

```json
{
  "version": 1,
  "name": "Kyoto countdown",
  "data": { "trip": "Kyoto", "habits": [{ "name": "Read", "done": true }] },
  "bindings": { "countdown": { "target": "2027-03-14T09:00:00" } },
  "palette": { "ground": "#0A0A0B", "ink": "#FFFFFF", "accent": "#C9653E" },
  "paletteDark": { "ground": "#0A0A0B", "ink": "#FFFFFF", "accent": "#E07A52" },
  "layouts": { "small": {}, "medium": {}, "large": {}, "extraLarge": {} }
}
```

### Top level fields

| Field | Required | Type | Notes |
|---|---|---|---|
| `version` | Yes | `1` | The only valid value in this version. Unknown values are rejected. |
| `name` | Yes | string | Human name. At most `MAX_STRING` characters. |
| `data` | No | object | The design's own constants. Read as `data.*`. Keys and arrays are capped. See limits. |
| `bindings` | No | object | Inputs the app fills per widget. Keys: `countdown.target`, `sun.lat`/`sun.lon`, `weather`, `health.metrics`, `web` (`url`, `mappings`, `refreshMinutes`), `calendar`, and `reminders`. |
| `palette` | No | object of colors | Named colors for light mode. At most 16 entries. |
| `paletteDark` | No | object of colors | Overrides from `palette` in dark mode. Same caps. |
| `lockScreen` | No | object | Optional focus by accessory family. See below. |
| `layouts` | Yes | object | At least one of `small`, `medium`, `large`, `extraLarge`. Each value is a root node. |
| `art` | No | object | The picture drawn behind a size, over the root background, as SVG text. At most 16000 characters and 140 shapes. The subset is in `lang/art.ts` and `ArtScene.swift`: basic shapes, paths, groups, clips and gradients, with `#RRGGBB` colours. No text, images, styles, filters, scripts or addresses. iOS removes the background and the art on a tinted Home Screen. |

Unknown fields are rejected at every level. The schema sets `additionalProperties: false` on node objects and on the top level object. A renderer must not guess at a field it does not know.

### Sizes and reference canvases

Units are SwiftUI points on a reference canvas. Renderers scale uniformly to the real size, so a design keeps its layout at any screen density.

| Size | Reference canvas | Shape |
|---|---|---|
| `small` | 170 by 170 | 2 by 2 |
| `medium` | 364 by 170 | 4 by 2 |
| `large` | 364 by 382 | 4 by 4 |
| `extraLarge` | 364 by 594 | 4 by 6 |

`extraLarge` fills the Home Screen page above the dock. It needs iOS 27 and an app built with Xcode 27. A request for all sizes means the first three, so Extra Large is only made when asked for by name. App builds before it reject a design that has it, so the app lists `extraLarge` in `supports` and the server never adds the layout without it.

Each layout root fills the whole widget. The root node may set `background`, which becomes the widget container background. A design may hold a separate layout per size, or one size only. If a size is missing, the widget for that size shows a removed placeholder in the app. The renderer does not invent a layout for a missing size.

### Colors

Any color field accepts `#RRGGBB`, `#RRGGBBAA`, or a palette name such as `ground`, `ink`, or `accent`. Palette names match the pattern of a letter followed by letters, digits, underscore, or hyphen. A name that is not in `palette` (or `paletteDark` in dark mode) is a checker error. When both palettes are present, every name used by a layout must exist in both (`palette-missing-in-mode`). The checker resolves each name before contrast lint runs. Raw hex colors belong in the palettes; a raw hex color in a layout warns `color-raw-hex`, except a fully transparent fade (`#RRGGBB00`) and the dark button scrim (`#000000A6`).

## Lock Screen

Every compatible design supplies a compact summary automatically. The app and extension read the saved design locally. The Home Screen `layouts` keys, timeline, data bindings and button actions stay unchanged.

- Rectangular tries medium, small, large, then extra large. It uses the most prominent eligible text, a distinct secondary line and the first symbol when space permits.
- Circular tries the same sizes in the same order to keep readings consistent. It looks for a short reading across sizes before settling on a plain label. It can fall back to an icon or ring if text does not fit. Both families skip decoration, buttons and repeated rows. A ring uses its evaluated fraction clamped to 0 through 1.
- Text candidates are short labels (up to 26 characters rectangular or 8 circular), complete numbers and live templates. Resolve conditions and templates at display time. Try complete lines at native sizes, dropping supporting content as needed. Large numbers may use localized compact notation. No Home Screen canvas is scaled or cropped.
- The picker checks structural compatibility before data arrives. Missing live content shows a waiting symbol. Photo-only or decorative designs without an eligible summary stay out of the picker.

An optional focus overrides automatic selection for just the named families. Omit the object for automatic selection on both. The object must contain at least one of `rectangular` and `circular`. Each accepts `value`, `icon`, `valueAndIcon`, `gauge`, `temperature`, `weatherIcon` or `temperatureAndIcon`. The last three require a weather binding. A design without one keeps its current layouts and chat explains how to set up weather. The checker validates shape and vocabulary. The picker checks content availability separately.

```json
"lockScreen": { "rectangular": "temperatureAndIcon", "circular": "temperature" }
```

In an existing design's chat, ask "For the Lock Screen version, just show the temperature and weather icon" or "Reset the circular Lock Screen to automatic". These local edits support the focus choices above and use normal save, version and undo behavior. Omitting the shape targets both. A request for unavailable content, conflicting shapes or mixed Home Screen and Lock Screen changes leaves the design unchanged. Send separate prompts for different shapes. Local changes stay out of subsequent generation history.

## Nodes

Nodes are discriminated by `type`. Every node may carry the common modifiers listed below. A node has no other fields.

### Containers

| Node | Fields | Notes |
|---|---|---|
| `vstack` | `spacing`, `alignment` (`leading`, `center`, `trailing`), `children` | Lays children out in a column. Needs at least one child. |
| `hstack` | `spacing`, `alignment` (`top`, `center`, `bottom`), `children` | Lays children out in a row. Needs at least one child. |
| `zstack` | `alignment` (any alignment value), `children` | Layers children. Later children draw on top. |
| `foreach` | `items` (array expression), `child` (one node template) | Repeats `child` once per item, at most `MAX_LIST_ITEMS` times. Binds `item` and `index` inside the template. |

Example of `foreach` over design data:

```json
{
  "type": "foreach",
  "items": "data.habits",
  "child": {
    "type": "text",
    "value": "{{ index + 1 }}. {{ item.name }}",
    "font": { "size": 13, "weight": "regular" },
    "color": "ink"
  }
}
```

### Leaves

| Node | Fields | Notes |
|---|---|---|
| `text` | `value`, `font`, `color`, `tracking`, `lineLimit`, `align`, `uppercase`, `minimumScaleFactor`, `monospacedDigits` | Draws one text run. See the text section. |
| `image` | `asset` or `ref`, `contentMode` (`fit`, `fill`) | Exactly one of `asset` and `ref` is required. See below. |
| `symbol` | `name`, `color`, `fontSize` | An SF Symbol. `name` is a symbol name, or one live `{{ expression }}` that gives one, such as `{{ weather.symbol }}`. See the symbol section. |
| `shape` | `shape`, `fill`, `stroke`, `strokeWidth`, `radius` | `shape` is `rect`, `roundedRect`, `capsule`, or `circle`. `radius` applies to `roundedRect`. |
| `path` | `commands`, `fill`, `stroke`, `strokeWidth` | A restricted path in unit coordinates. See below. |
| `arc` | `center`, `radius`, `start`, `end`, `stroke`, `strokeWidth`, `marker` | An elliptical sun-path arc with a marker seated on the curve by construction. See below. |
| `gradient` | `gradient` | A linear or radial gradient fill that fills its frame. |
| `spacer` | `minLength` | Pushes siblings apart in a stack. |
| `ring` | `progress` (expression 0 to 1), `lineWidth`, `color`, `track`, `detail`, `colors` | A circular progress ring. `track` is the background arc color. `detail` and `colors`: see Fine charts. |
| `meter` | `progress` (expression 0 to 1), `color`, `track`, `colors`, `cells` | A striped scale, or one cell per unit when `cells` is an integer from 1 to 120. |
| `bars` | `values` (array expression), `style`, `color`, `highlightIndex`, `gap`, `radius`, `detail`, `colors`, `scale`, `minSpan` | One bar per value. Values may be numbers, numeric strings or `[time, value]` pairs. `style` is `bars` (default, starts at zero) or `line` (runs from the lowest value to the highest). `highlightIndex` is a number or an expression string. On a line it marks that point. The last four fields: see Fine charts. |
| `divider` | `color` | A hairline rule aligned to the stack axis. |
| `button` | `label`, `symbol`, `action`, `stateKey`, `amount`, `value` | A tappable control that writes `state.<stateKey>`. See below. |
| `scene` | `sky`, `sun`, `ridges`, `water`, `subjects` | Declarative landscape in frame fractions (0 to 1), needs a numeric frame. `sky` is a Fill. `sun` is `{x, y, r, color}` with r a fraction of frame height. `ridges` holds up to 6 `{color, points}` smoothed landmasses reaching the frame bottom. `water` is `{y, color, reflectSun}`. `subjects` holds up to 8 seated figures drawn last: `boat` (hull bottom at baseY, mast from hull centre), `plant` (staked vine with attached leaves and hanging fruit), `tree` (grounded trunk, canopy cluster, fruit seated on the canopy), `mound` (shaded ground dome on baseY), `lantern` (grounded post with glowing head), `bush` (short trunk with a varied canopy-lobe cluster and fruit seated on the canopy, for tomato and berry gardens), `vine` (trellis posts and rails, a stem wired to the rails with leaves at the nodes and fruit hanging in clusters below them, for tomato vines). Fruit dots in a tree canopy read as orchard apples, so vine crops use `vine` or `bush`, never a fruiting `tree`, and a scene carries at most one background tree before it reads as an orchard row. Seating is by construction, so nothing floats. |

#### Fine charts

`"detail": "fine"` on `bars` or `ring` hands the craft to the renderer: spacing, faint gridlines, fades and the end marker are fixed, and `gap` and `radius` are ignored. Without it both nodes draw as before. App builds from before this field refuse a design that uses it.

- Bars and lines pick how many marks fit the width (about 30 across a small, 55 across a medium). With more values, a line keeps each group's highest and bars its average. The newest value stays exact. A missing reading is a gap in a line and a dim stub in bars. On the zero scale a zero keeps its slot empty. Small positive heights get at least one point of ink.
- `highlightIndex` marks one bar in the ink colour, or one line point with a glowing dot.
- `scale`: `zero` starts at zero (default for bars), `fit` starts a little under the lowest value (default for a line). `minSpan` is the smallest range that fills the height, in the values' own unit, so a flat series does not look like mountains.
- `colors`: 2 to 5 colours. On bars they run from the bottom of the chart to the top. On a ring they run along the lit part. A line uses `color`.
- A fine ring is a dial of up to 56 ticks. The tick the value ends in is part lit. `lineWidth` is the tick length and is best left out.

Use a `meter` for a proportion with a known denominator. For continuous quantities such as money, omit `cells` for stripes or use `"cells":1` with a single `color` for a solid bar. For a fixed collection, use the real total, for example `{"type":"meter","progress":"state.owned / 40","cells":40,"colors":["leaf","lime"],"frame":{"maxWidth":"infinity","height":52}}`. The renderer chooses the row and column counts. The 2 to 5 colours in an optional ramp run across the full scale. A partial mark changes width. A missing value leaves the meter blank, zero shows an empty track, and the drawing clamps to the range 0 to 1. Label overruns in text. Earlier app builds cannot decode this node.

The maths is in `lang/chart.ts` and `ChartMath.swift`.

#### Text

`value` is a string with `{{ expr }}` interpolation. Text outside the braces is literal. `font` is required and holds `size` in points, `weight` (`ultraLight`, `thin`, `light`, `regular`, `medium`, `semibold`, `bold`, `heavy`, `black`), and `design` (`default`, `rounded`, `serif`, `monospaced`, or a typeface that comes with iOS: `avenir`, `futura`, `condensed`, `didot`, `slab`, `typewriter`, `engraved`, `script`, `marker`, `chalk`). The list is `lang/fonts.ts`. App builds from before these typefaces refuse them, so the server sends the closest basic one unless the app says it supports `fonts`. `tracking` is in em. `align` is `leading`, `center`, or `trailing`. `lineLimit` truncates after that many lines. `uppercase` uppercases the rendered string. `minimumScaleFactor` (0 to 1) lets the renderer shrink text to fit. `monospacedDigits` aligns digits in a row of numbers. Number formatting lives in the expression language, not on text. Use `format`, `pad`, and `plural` instead of a format field.

```json
{
  "type": "text",
  "value": "{{ countdown.days }}",
  "font": { "size": 64, "weight": "regular" },
  "color": "ink",
  "monospacedDigits": true,
  "lineLimit": 1
}
```

#### Image

`asset` names an image from the bundled asset list that ships with the app. `ref` is a per-user photo asset id: the app downsizes a picked photo to JPEG at most 1600px on its longest side and at most `MAX_IMAGE_BYTES` (2MB), stores it in the App Group asset store, and the design stores only the id. The checker validates the id form (1 to 64 characters, starting with a letter or digit, then letters, digits, underscore, or hyphen; no dots, slashes, or spaces); the size caps are enforced by the app when it stores the photo, and the extension never decodes the full-size original. If the asset is missing at render time the image renders the design ground/background color. `contentMode` is `fit` (keep aspect, letterbox) or `fill` (cover the frame, crop overflow).

#### Symbol

`name` is an SF Symbol name. It must match the pattern of a lowercase letter or digit followed by lowercase letters, digits, or dots. For example `sun.max.fill`, `airplane`, `checkmark.circle.fill`, `mappin.and.ellipse`, and `cloud.sun.fill` are valid. The Swift renderer draws the real SF Symbol. The web renderer has no SF Symbols, so it draws a fallback glyph from a small built in map and an empty box for a name it does not know. The checker warns on a name outside the known map but does not reject it, because the Swift renderer may still find it.

#### Shape

`shape` picks the outline. `fill` is a color or a gradient fill. `stroke` is a color or a gradient fill, and `strokeWidth` is in points. A shape with neither fill nor stroke draws nothing and the checker warns.

#### Path

`commands` is a list of at most `MAX_PATH_COMMANDS` commands in unit coordinates from 0 to 1 on each axis. Coordinates are relative to the node frame. The allowed commands are `move` (two numbers), `line` (two numbers), `quad` (four numbers: control x, control y, end x, end y), `curve` (six numbers: two control points then the end point), and `close` (`true`). Example:

```json
{
  "type": "path",
  "commands": [
    { "move": [0.05, 0.7] },
    { "line": [0.35, 0.3] },
    { "quad": [0.65, 0.1, 0.95, 0.45] },
    { "close": true }
  ],
  "fill": "accent",
  "opacity": 0.25
}
```

#### Arc

`center` (`{x, y}`) and `radius` are required, in frame fractions. The arc is an ellipse with radii `radius` times the frame width and height, so a wide frame gives a shallow arc and a square frame a round one. `center` may sit outside 0 to 1: a center below the frame with a large radius makes a shallow arc. For a sun path keep both endpoints inside the frame (a contained arc whose feet land inside the card); a stroke that runs off an edge without a visible end reads as truncated. `start` and `end` are angles in degrees (0 is east, increasing clockwise, so the top of the arc is 270), defaulting to 180 and 360 for the top semicircle from left to right; the sweep from `start` to `end` must be positive and at most 360. `stroke` is a color or gradient fill and `strokeWidth` is in points. `marker` is `{at, size, fill, halo, haloColor}`: `at` is the fraction along the arc from `start` to `end`, either a number from 0 to 1 or an expression such as `sun.progress` evaluated at render time, and the marker centre sits exactly on the curve at that fraction. `size` and `halo` are diameters as fractions of frame height; `halo` draws a soft disc behind the marker at 35 percent opacity, the glow around a sun. Keep the marker small (about 0.07 of frame height for a sun) and the halo at most twice the marker, or an oversized disc straddling the stroke obscures the gradient. `rays` (boolean) draws eight short rays around the marker so it reads as a sun glyph. `lift` (0 to 0.5, a fraction of frame height) offsets the marker outward from the arc centre so the glyph sits just above the stroke instead of straddling it. Give the arc an explicit numeric frame, like `scene`. Use it for a sun path (sunset, sunrise, day progress, a harbour sky) instead of a hand-drawn path plus a symbol placed by offset, which is how markers end up floating off the line:

```json
{
  "type": "arc",
  "center": { "x": 0.5, "y": 0.95 },
  "radius": 0.66,
  "start": 228,
  "end": 312,
  "stroke": { "kind": "linear", "stops": [{ "color": "#6FA8D8", "at": 0 }, { "color": "#F59A3C", "at": 1 }] },
  "strokeWidth": 3.5,
  "marker": { "at": "sun.progress", "size": 0.16, "fill": "accent", "rays": true, "lift": 0.05 },
  "frame": { "width": 142, "height": 72 }
}
```

#### Gradient

A gradient value has `kind` (`linear` or `radial`) and `stops`. Each stop has `color` and an optional `at` from 0 to 1. A linear gradient may set `angle` in degrees. A radial gradient may set `center` (unit x and y) and `radius` (unit). At most `MAX_GRADIENT_STOPS` stops are allowed. A gradient may stand alone as a `gradient` node, or fill a `background`, a shape `fill`, a path `fill`, a shape `stroke`, or a path `stroke`.

#### Button

Tapping a button writes one `state` key for the saved design (see State below). `action` is `increment`, `decrement`, `toggle`, or `set`. `stateKey` is required and matches `[A-Za-z][A-Za-z0-9_]*`. At least one of `label` or `symbol` is required: `label` is display text with `{{ expr }}` interpolation as in text, and `symbol` is an SF Symbol name. `amount` is a number with default 1, allowed only with `increment` and `decrement`. `value` is a number, boolean, or string, required for `set` and allowed only with `set`. `toggle` takes neither `amount` nor `value`. Example:

```json
{
  "type": "button",
  "label": "+1",
  "symbol": "plus",
  "action": "increment",
  "stateKey": "glasses",
  "amount": 1
}
```

## Common modifiers

Modifiers are flat optional properties on every node. Renderers apply them in this fixed order, the same order SwiftUI would read them. A renderer must not reorder them.

1. `if` decides whether the node renders at all.
2. `padding` adds space around the node.
3. `frame` sets size and alignment.
4. `offset` moves the node.
5. `rotation` rotates in degrees.
6. `opacity` sets alpha from 0 to 1.
7. `blur` blurs by a radius in points, capped at `MAX_BLUR`.
8. `background` draws behind the node. It is a color or a gradient fill.
9. `overlay` draws one node on top, front centered unless the frame alignment says otherwise.
10. `cornerRadius` rounds the corners and `clip` clips content to the rounded rect when true.

| Modifier | Type | Notes |
|---|---|---|
| `padding` | number or object | Object keys are `top`, `leading`, `bottom`, `trailing`, `horizontal`, `vertical`. Each value is 0 to `MAX_PADDING`. |
| `frame` | object | `width`, `height`, `minWidth`, `maxWidth`, `minHeight`, `maxHeight`, `alignment`. `maxWidth` and `maxHeight` accept the string `"infinity"`. |
| `offset` | object | `x` and `y` in points. |
| `rotation` | number or expression | Degrees, clockwise. An expression such as `date.minute * 6` turns a clock hand. |
| `opacity` | number | 0 to 1. |
| `blur` | number | Radius in points, 0 to `MAX_BLUR`. |
| `cornerRadius` | number | 0 to `MAX_CORNER_RADIUS`. |
| `clip` | boolean | Clips to the node bounds after corner radius. |
| `background` | color or gradient fill | Drawn behind the node. On the root it becomes the widget container background. |
| `overlay` | one node | Drawn in front of the node. |
| `if` | expression string | The node renders only when the expression is truthy. |

Example with several modifiers:

```json
{
  "type": "text",
  "value": "Lisbon",
  "font": { "size": 12, "weight": "semibold" },
  "color": "ink",
  "tracking": 0.13,
  "uppercase": true,
  "padding": { "horizontal": 10, "vertical": 6 },
  "background": "card",
  "cornerRadius": 10,
  "clip": true,
  "if": "weather.temp > 15"
}
```

## Expressions

Expressions appear in `{{ }}` inside text and button `label`s, in `if`, in `items`, in `progress`, in `values`, and in a string `highlightIndex`. An expression is a string of at most `MAX_EXPR_LENGTH` characters. The evaluator takes at most `MAX_EXPR_STEPS` steps per expression. These caps keep one timeline entry cheap.

### Grammar

The language has literals (number, string in double quotes, `true`, `false`, `null`), member access (`date.hour`, `item.name`, `data.habits`), indexing with a number (`data.habits[0]`), arithmetic `+ - * / %`, comparison (`==`, `!=`, `<`, `<=`, `>`, `>=`), logic (`&&`, `||`, `!`), ternary `a ? b : c`, and parentheses. There is no assignment, no user defined function, no loop, no network, and no regular expression. Only `foreach` nodes iterate.

Precedence, loosest to tightest: ternary, `||`, `&&`, comparison, additive, multiplicative, unary, member access and calls.

### Functions

Only these pure functions exist. Each one is bounded and has no side effect.

| Function | Args | Meaning |
|---|---|---|
| `format(n, pattern)` | number, string | Formats `n`. Pattern `"0"` gives an integer. Pattern `"0.0"` gives one decimal. Pattern `"#,##0"` groups thousands. |
| `pad(n, width)` | number, width | Left pads the integer form of `n` with zeros to `width`. For clocks and dates. |
| `round(n)` | number | Rounds to the nearest integer. |
| `floor(n)` | number | Rounds down. |
| `ceil(n)` | number | Rounds up. |
| `min(a, b)` | numbers | The smaller value. |
| `max(a, b)` | numbers | The larger value. |
| `abs(n)` | number | Absolute value. |
| `num(s)` | number | A number that arrives as text, such as `"1,234.50"`. Other text is null. |
| `sum(list)` | number | Adds a list of numbers, also ones that arrive as text. Null when the list is empty or holds anything else. |
| `sum(a, b, c)` | up to 12 numbers | Adds them. A null counts as 0. Null when one is other text. |
| `upper(s)` | string | Uppercases. |
| `lower(s)` | string | Lowercases. |
| `len(v)` | string or array | Length. |
| `reverse(list)` | array | The list in the opposite order, for a chart of a source that lists the newest first. |
| `count(array, field)` | array, string | Counts items where `field` is truthy. For habits done counts. |
| `count(list, sign, value)` | array, string, any | Counts the values of a plain list that compare true. `sign` is `"=="`, `"!="`, `"<"`, `"<="`, `">"` or `">="`. Numbers that arrive as text compare as numbers. |
| `dateFormat(date, pattern, zone)` | date value, string, optional string | Formats a date. Patterns below. `zone` is a city time zone name such as `"Asia/Tokyo"`, or `"UTC"`. Without it the time is the user's local time. |
| `daysUntil(isoDate)` | string | Whole days from today to that ISO date. Negative when past. |
| `minutesUntil(when)` | date value, string, number | Minutes from now to an ISO date, a Unix time, or a clock time today such as `"18:03"` or `"6:03 PM"`. Rounded up, negative once over. |
| `plural(n, singular, plural)` | number, string, string | Returns `singular` when `n` is 1, else `plural`. |

Allowed `dateFormat` patterns are a small fixed set: `"EEE"` (short weekday), `"MMM d"` (short month and day), `"MMMM d"` (long month and day), `"HH:mm"` (24 hour clock), `"h:mm a"` (12 hour clock with marker), and `"EEE, MMM d"` (short weekday, month, and day). An unknown pattern is a checker error.

Examples:

```text
{{ countdown.days }} {{ plural(countdown.days, "day", "days") }}
{{ pad(date.hour, 2) }}:{{ pad(date.minute, 2) }}
{{ count(data.habits, "done") }} of {{ len(data.habits) }}
{{ weather.high > weather.temp ? "Warm" : "Cool" }}
```

### Failure rule

An unknown identifier, a member access on `null`, an index out of range, or a type error evaluates to `null`. In text, `null` renders as an empty string. In `if`, `null` is falsy. In `items` or `values`, `null` renders nothing. The evaluator never throws into the renderer. The checker reports the same problem as an error at check time, so a design the AI returns with a bad identifier is rejected before it reaches the widget.

## Precise semantics

The TypeScript engine in `lang/expr.ts` fixes the points the grammar above leaves open. The Swift port in A4 must match these decisions.

- Truthiness: `null`, `false`, `0`, `""`, and empty arrays are falsy. Everything else is truthy.
- `+` adds two numbers or concatenates two strings. String plus number is a type error and gives `null`.
- `-`, `*`, `/`, and `%` take numbers only. Division or modulo by zero gives `null`. `%` is the remainder with the sign of the dividend, so `-5 % 3` is `-2`.
- `<`, `<=`, `>`, and `>=` compare two numbers or two strings. Any other pair, including mismatched types, gives `false`.
- `==` and `!=` compare primitives by type and value, arrays and objects by deep equality, and dates by time. Mismatched types are unequal.
- `&&` and `||` return booleans from truthiness and short circuit. `!` negates truthiness. Unary `-` takes a number only.
- Member access reads a field of a plain object only. Access on `null`, an array, a date, or a primitive gives `null`, as does a missing field.
- Indexing reads an array by an integer index from any expression. Out of range, negative, non-integer, or a non-array base gives `null`.
- String literals support the escapes `\"`, `\\`, `\n`, `\t`, `\r`, `\/`, and `\uXXXX`. Any other escape is a syntax error.
- Each visited syntax node counts one evaluation step. Past `MAX_EXPR_STEPS` the whole result is `null`.
- In interpolation, numbers render with no trailing `.0` for integers, booleans render as `true` or `false`, and `null`, arrays, objects, and dates render as empty strings. An unclosed `{{` renders as literal text and an empty `{{ }}` renders as empty.
- `format` accepts the patterns `"0"`, `"0.0"`, `"0.00"`, `"#,##0"`, `"#,##0.0"`, and `"#,##0.00"`. Rounding is half away from zero and the comma patterns group thousands.
- `round` is half away from zero, so `round(-2.5)` is `-3`.
- `pad` truncates its number toward zero to an integer, then left pads with zeros. A negative number keeps its sign first and the width counts the sign, so `pad(-5, 3)` is `"-05"` and `pad(-5, 2)` is `"-5"`. Width must be an integer from 0 to 100.
- `len` on a string counts UTF-16 code units in TypeScript. The Swift port counts UTF-16 code units too so the two agree on emoji.
- `dateFormat` keeps English names. Beyond the fixed patterns above, any composite built from the same tokens (`EEE`, `MMM`, `MMMM`, `d`, `HH`, `mm`, `h`, `a`) joined by spaces, commas, colons, slashes, or dashes is valid, for example `"EEE HH:mm"` as used in `lang/examples/weather.json`. A pattern with any other letter is a checker error and evaluates to `null`.
- `daysUntil` counts whole calendar days in the context time zone from the context date to the given ISO date. It is negative for past dates.
- Countdown components come from the remaining seconds truncated toward zero. `days`, `hours`, `minutes`, and `totalHours` therefore share the sign of the remaining time, with `hours` in 0 to 23 while the target is still ahead. `isPast` is true once the remaining time is zero or less.
- The sample weather hourly list starts at the next whole hour in the context time zone and carries temps 21, 22, 23, 22, 20, 18 for the default sample.
- Calendar today and next split per entry from the bound calendar's raw events in the context time zone, sorted by normalized start, then normalized end, then title. An all-day event normalizes to the window from local start-of-day of its start to local start-of-day of its end, so a multi-day all-day event covers each day it spans (an end at or before the start day counts as one day); timed events keep their raw start and end. An event already under way is today but not next. There is no sample calendar: a binding with no snapshot reads as `unavailable` with empty lists and zero counts.
- Linear gradient angles follow the common SwiftUI angle helper: 0 degrees runs from leading to trailing, 90 degrees runs from top to bottom, and the angle grows clockwise. The web renderer adds 90 degrees to get the CSS `linear-gradient` angle. A radial gradient `radius` is a unit fraction of the painted box on each axis.
- A `bars` node with `highlightIndex` paints that bar in `color` at full opacity. Every other bar paints in `color` at 35 percent opacity, so the highlighted value reads as the one that matters.
- The web renderer applies `minimumScaleFactor` when a node has a `lineLimit` and a known width. It estimates a single line from the preview font's measured glyph widths and uses average advances for wrapped lines. It never shrinks below the requested scale.
- Ring progress starts at 12 o'clock and runs clockwise, with rounded caps. The track, when present, sits behind the progress arc.

Checker lint defaults that the spec leaves open:

- A text node with no `color` is treated as `#000000` and a missing background as `#FFFFFF` for contrast.
- Palette resolution reads `palette` first, then `paletteDark`. Contrast lint runs on both the light and dark palettes.
- A gradient background warns when the contrast ratio between its first and last stops is over 3 to 1.
- The overflow lint is an estimate. It uses an average advance of 0.55 em for regular text, 0.6 em for semibold and heavier, 0.62 em for monospaced and serif designs, and its own estimate for each named typeface, plus tracking, wrapped greedily by words at the width left by frames, padding, and stack siblings.
- Rule 10 checks that `ref` matches the per-user photo asset id form (see Image) and that `asset` appears in `KNOWN_ASSETS`, which is empty until the bundled asset catalog lands. Photo size caps are enforced by the app at store time, not by the checker.

## Data bindings

Bindings are filled each time the widget refreshes. The expression context is built per timeline entry.

### Date

| Field | Type | Notes |
|---|---|---|
| `date.now` | date | The entry time. |
| `date.year` | number | Four digit year. |
| `date.month` | number | 1 to 12. |
| `date.day` | number | 1 to 31. |
| `date.weekday` | number | 1 to 7, Sunday is 1. |
| `date.hour` | number | 0 to 23. |
| `date.minute` | number | 0 to 59. |
| `date.monthName` | string | Long month name, for example `March`. |
| `date.weekdayName` | string | Long weekday name, for example `Friday`. |
| `date.dayOfYear` | number | 1 to 366. |
| `date.isWeekend` | boolean | True on Saturday and Sunday. |

### Countdown

`countdown.*` requires `bindings.countdown.target`, an ISO date or date time string such as `"2027-03-14T09:00:00"`. Without that binding the fields below are `null` and the checker errors.

| Field | Type | Notes |
|---|---|---|
| `countdown.days` | number | Whole 24 hour days left, for use beside `countdown.hours`. For "N days to go" on its own use `daysUntil`, which counts calendar days (warning `countdown-days`). |
| `countdown.hours` | number | Hours left in the current day, 0 to 23. |
| `countdown.minutes` | number | Minutes left in the current hour, 0 to 59. |
| `countdown.totalHours` | number | Whole hours left in total. |
| `countdown.isPast` | boolean | True once the target has passed. |
| `countdown.targetLabel` | string | Short label such as `Mar 14, 2027`. |

### Sun

`sun.*` requires `bindings.sun` with `lat` and `lon` in degrees (lat between -66 and 66, lon between -180 and 180). Sunrise and sunset for the entry date and place are computed with the NOAA solar calculator. Without that binding the fields below are `null` and the checker errors.

| Field | Type | Notes |
|---|---|---|
| `sun.sunrise` | date | Sunrise instant for the entry date at the bound place. |
| `sun.sunset` | date | Sunset instant for the entry date at the bound place. |
| `sun.sunriseLabel` | string | Sunrise clock time such as `7:58 AM`. |
| `sun.sunsetLabel` | string | Sunset clock time such as `7:58 PM`. |
| `sun.isDay` | boolean | True between sunrise and sunset. |
| `sun.progress` | number | Fraction of the day elapsed between sunrise and sunset, clamped to 0 to 1. |
| `sun.sunsetInMinutes` | number | Whole minutes until sunset; negative once past. |
| `sun.sunriseInMinutes` | number | Whole minutes until sunrise; negative once past. |
| `sun.dayLengthMinutes` | number | Minutes between sunrise and sunset. |

### Weather

Live weather is a snapshot the app fetches from Open-Meteo (no API key) and writes to the App Group. The widget extension also fetches weather and web values when they are due, so a widget stays live while the app is closed. Weather is place based. Only when the person asks, `bindings.weather.followsLocation: true` with `bindings.location` makes it follow the phone, and the position goes to Open-Meteo rounded to about a kilometer. With `bindings.location`, `sun.*` follows the phone, because it is worked out on the device.

| Field | Type | Notes |
|---|---|---|
| `weather.temp` | number | Current degrees. |
| `weather.high` | number | Today high. |
| `weather.low` | number | Today low. |
| `weather.condition` | string | Short text, for example `Clear`. |
| `weather.symbol` | string | SF Symbol name for the condition. |
| `weather.place` | string | Place name. |
| `weather.hourly` | array | Items with `hour` (label), `temp`, and `symbol`. |

`bindings.weather` is the per widget config. The strict decoder and the TypeScript checker accept exactly this shape, and the app owns it (designs do not write it):

| Field | Type | Notes |
|---|---|---|
| `bindings.weather.place` | string | Display name. Non-empty. |
| `bindings.weather.latitude` | number | -90 to 90. Resolved from the place at save. |
| `bindings.weather.longitude` | number | -180 to 180. Resolved at save. |
| `bindings.weather.units` | string | `"metric"` or `"imperial"`. The locale default is applied when the place is first set in widget detail, editable per widget. |

Snapshot values replace the sample when present. With no snapshot (fresh install, offline, corrupt snapshot) the renderer falls back to the sample above and the widget still draws. A failed fetch keeps the last snapshot values and records the failed attempt; widget detail shows the freshness and a stale state. Fetches coalesce by coordinates and units: widgets sharing both share one request per cycle. Refresh runs when the app comes to the foreground, after a save or edit, and from a background refresh task targeting every 30 minutes (best effort). After a fetch the app reloads timelines once, and only when at least one fetch succeeded.

### Calendar

Calendar data stays on the device. The app reads the bound calendar on-device and writes a snapshot the widget reads; nothing about the calendar leaves the device. `calendar.*` requires `bindings.calendar`. Without that binding the fields below are absent and the checker errors with `calendar-missing-binding`.

| Field | Type | Notes |
|---|---|---|
| `calendar.events` | array | Events overlapping local today in the context time zone, sorted by normalized start, then normalized end, then title. Items have `title`, `start`, `end`, `location` (string or null), and `isAllDay`. |
| `calendar.upcoming` | array | Events that have not ended and start within `lookaheadDays` days counting today (1 is today only), same order and items, at most 20. |
| `calendar.next` | object | The next upcoming event, or an object whose fields are all null when there is none. |
| `calendar.todayCount` | number | Count of `calendar.events`. |
| `calendar.status` | string | One of `ok`, `notDetermined`, `denied`, or `unavailable`. |
| `calendar.hasAccess` | boolean | True when `calendar.status` is `ok`. |

`bindings.calendar` is the per widget config. The strict decoder and the TypeScript checker accept exactly this shape, and the app owns it (designs do not write it):

| Field | Type | Notes |
|---|---|---|
| `bindings.calendar.calendarID` | string | EventKit calendar identifier. Non-empty, at most 400 characters. |
| `bindings.calendar.lookaheadDays` | integer | Snapshot window in days, 1 to 30. |

Today and next are computed per timeline entry in the context time zone. Each event has a normalized window: a timed event keeps `[start, end)`, and an all-day event snaps to `[startOfDay(start), startOfDay(end))` in the context time zone, so a multi-day all-day event spans each day in between and an end at or before the start day counts as a single day. An event is in today when its normalized window overlaps the local day. Sorting uses normalized start, then normalized end, then title, and the next event is the first by that order whose normalized start is at or after the entry time, so an event already under way is in today but is not next. When access is not determined, denied, or unavailable, `events` is empty, the `next` fields are null, and `todayCount` is 0, with `status` saying which. Branch on `calendar.hasAccess` or `calendar.status` to draw a permission state instead of blank content. With a binding but no snapshot yet, the status is `unavailable` and the lists are empty; there is no sample fallback.

### Reminders

Reminder data stays on the device, read on-device like the calendar. `reminders.*` requires `bindings.reminders`. Without that binding the fields below are absent and the checker errors with `reminders-missing-binding`.

| Field | Type | Notes |
|---|---|---|
| `reminders.openCount` | number | Count of all open reminders, whatever their due date. |
| `reminders.dueTodayCount` | number | Count due within local today. |
| `reminders.overdueCount` | number | Count due before local today starts. |
| `reminders.dueToday` | array | Reminders due within local today. Items have `title` and `dueDate`. |
| `reminders.overdue` | array | Reminders due before local today starts. Items have `title` and `dueDate`. |
| `reminders.status` | string | One of `ok`, `notDetermined`, `denied`, or `unavailable`. |
| `reminders.hasAccess` | boolean | True when `reminders.status` is `ok`. |

`bindings.reminders` carries no fields. Its presence is the opt-in: `{}`. Any key inside it is a schema error.

Due-today and overdue are computed per timeline entry in the context time zone: due today means the due date falls inside the local day, overdue means it falls before local midnight at the start of today, and a reminder with no due date is in neither list (it still counts in `openCount`, which counts every open reminder regardless of due date). When access is not determined, denied, or unavailable, the counts are 0 and the lists are empty, with `status` saying which. Branch on `reminders.hasAccess` or `reminders.status`. With a binding but no snapshot yet, the status is `unavailable`; there is no sample fallback.

### Health

Health is the user's own HealthKit data, read by the app and handed to the renderer as a snapshot. Unlike weather there is no sample: missing health data is never replaced with invented values.

| Field | Type | Notes |
|---|---|---|
| `health.steps` | number | Step count today. |
| `health.distance` | number | Distance today, in meters. |
| `health.sleepMinutes` | number | Last night's sleep, in minutes. |
| `health.sleepAverageMinutes` | number | Sleep average over the last 7 nights with data, in minutes. |
| `health.sleepLabel` | string | Night range label, for example `Dec 9 – Dec 10`. |
| `health.deepSleepMinutes` | number | Deep-sleep minutes in the same last night, in minutes. Only when stage data exists. |
| `health.remSleepMinutes` | number | REM-sleep minutes in the same last night, in minutes. Only when stage data exists. |
| `health.coreSleepMinutes` | number | Core-sleep minutes in the same last night, in minutes. Only when stage data exists. |
| `health.awakeMinutes` | number | Awake minutes inside that night window, in minutes. Only when awake samples exist. |
| `health.heartRate` | number | Latest heart rate today, in beats per minute. |
| `health.restingHeartRate` | number | Latest resting heart rate, in beats per minute. |
| `health.hrv` | number | Latest heart-rate variability (SDNN), in milliseconds. |
| `health.spo2` | number | Latest blood oxygen saturation as a fraction 0 to 1. |
| `health.respiratoryRate` | number | Latest respiratory rate, in breaths per minute. |
| `health.vo2Max` | number | Latest VO2 max estimate, in ml/kg/min. |
| `health.activeEnergy` | number | Active energy today, in kilocalories. |
| `health.basalEnergy` | number | Basal (resting) energy today, in kilocalories. |
| `health.exerciseMinutes` | number | Exercise minutes today, in minutes. |
| `health.standHours` | number | Stand hours today, in hours. |
| `health.weight` | number | Latest body weight, in kilograms. |
| `health.height` | number | Latest body height, in meters. |
| `health.flightsClimbed` | number | Flights climbed today. |
| `health.walkingSpeed` | number | Latest walking speed, in meters per second. |
| `health.stepLength` | number | Latest average step length, in meters. |
| `health.bodyMassIndex` | number | Latest body mass index, in kg/m². |
| `health.latestWorkoutMinutesAgo` | number | Minutes since the most recent workout ended, in minutes. |
| `health.latestWorkoutMinutes` | number | Length of that workout, in minutes. |
| `health.latestWorkoutEnergy` | number | Active energy of that workout, in kilocalories. |
| `health.latestWorkoutName` | string | Its kind, such as "Run". "Workout" when unnamed. |
| `health.waterLiters` | number | Water logged today, in liters. |
| `health.mindfulMinutes` | number | Mindful session minutes today (sum of session durations), in minutes. |
| `health.moveGoal` | number | Today's Move ring goal, in kilocalories. |
| `health.exerciseGoal` | number | Today's Exercise ring goal, in minutes. |
| `health.standGoal` | number | Today's Stand ring goal, in hours. |
| `health.week` | object of lists | Seven daily totals each for `steps`, `distance`, `activeEnergy`, `exerciseMinutes` and `sleepMinutes`, oldest first, today last. A day without data is 0. Also `workouts` (how many per day), and `restingHeartRate` and `hrv` (daily averages; days without a reading are left out). |
| `health.lastWeek` | object of lists | The seven days before `health.week`, without `sleepMinutes`, `restingHeartRate` and `hrv`. |

`health.*` requires a health binding. The binding is the per widget config, and the strict decoder and the TypeScript checker accept exactly this shape:

| Field | Type | Notes |
|---|---|---|
| `bindings.health.metrics` | array | Required, non-empty, no duplicates. Each item is one of `steps`, `distance`, `sleep`, `heartRate`, `restingHeartRate`, `hrv`, `spo2`, `respiratoryRate`, `vo2Max`, `activeEnergy`, `basalEnergy`, `exerciseMinutes`, `standHours`, `weight`, `height`, `flightsClimbed`, `walkingSpeed`, `stepLength`, `bodyMassIndex`, `workouts`, `water`, `mindful`, `rings`. |

Only the fields whose metric the binding asks for reach the context: a `steps`-only widget never sees sleep or heart values. The sleep stage fields (`health.deepSleepMinutes`, `health.remSleepMinutes`, `health.coreSleepMinutes`, `health.awakeMinutes`) ride the `sleep` metric. The `latestWorkout` fields ride the `workouts` metric. `waterLiters` rides `water`, `mindfulMinutes` rides `mindful`, and the ring goals (`moveGoal`, `exerciseGoal`, `standGoal`, from today's Activity summary) ride `rings`. The ring values themselves are `activeEnergy`, `exerciseMinutes`, and `standHours`, so a rings widget asks for those metrics as well. Today metrics (including water, mindful minutes, and the ring goals) are dropped at day rollover until the next refresh.

Without `bindings.health.metrics` the fields above are `null` and the checker errors with `health-missing-binding`. With no health data (permission denied, or no sample for a metric) the `health` namespace is omitted entirely, never filled with a sample or zeros, so expressions read as `null` and render as empty text. When permission is denied the widget shows its empty state.

Expression gating for health is checker-enforced: using `health.*` without `bindings.health.metrics` is a `health-missing-binding` error, and an unknown health field is an `expr-unknown-field` error. The Swift decoder validates the binding shape itself (non-empty, duplicate-free `metrics`), and at render time a missing binding or metric simply reads as `null`.

### Contacts

Contacts data stays on the device. The app reads upcoming birthdays on-device and writes a snapshot the widget reads; nothing about contacts leaves the device. `contacts.*` requires `bindings.contacts`. Without that binding the fields below are absent and the checker errors with `contacts-missing-binding`.

| Field | Type | Notes |
|---|---|---|
| `contacts.birthdays` | array | Upcoming birthdays soonest first. Items have `name`, `nextDate`, `turningAge` (null for year-less birthdays), and `daysUntil`. |
| `contacts.next` | object | The soonest birthday, or an object whose fields are all null when there is none. |
| `contacts.status` | string | One of `ok`, `notDetermined`, `denied`, or `unavailable`. |
| `contacts.hasAccess` | boolean | True when `contacts.status` is `ok`. |

`bindings.contacts` is the per widget config, edited in widget detail (picked contacts or all upcoming, plus the cap), and the strict decoder and the TypeScript checker accept exactly this shape:

| Field | Type | Notes |
|---|---|---|
| `bindings.contacts.contactIDs` | array | Contacts identifiers to include. Empty (or absent from the picker) means every upcoming birthday. At most 50, no duplicates. |
| `bindings.contacts.limit` | integer | Snapshot cap, 1 to 50. |

When access is not determined, denied, or unavailable, `birthdays` is empty, the `next` fields are null, with `status` saying which. Branch on `contacts.hasAccess` or `contacts.status` to draw a permission state instead of blank content. With a binding but no snapshot yet, the status is `unavailable` and the list is empty; there is no sample fallback. Day counts are computed at fetch time against the fetch day; a snapshot older than a day still renders (its `nextDate` is absolute), so a widget never shows a birthday that already passed this week as upcoming without the app refreshing.

### Location

Location is the device's current fix, read by the app with CoreLocation on-device and handed to the renderer as a snapshot. Like health there is no sample: a denied permission means the `location` namespace is absent, never a fake coordinate. The widget extension never locates; it only reads the snapshot the app wrote. A fix older than a day still renders (its `location.ageMinutes` says how old), because location here is a day-scale fact for auto-placed weather and sun, not a live tracker.

| Field | Type | Notes |
|---|---|---|
| `location.latitude` | number | Latitude in degrees, -90 to 90. |
| `location.longitude` | number | Longitude in degrees, -180 to 180. |
| `location.place` | string | Reverse-geocoded place name, such as a city. Absent when geocoding has no answer. |
| `location.accuracyMeters` | number | Horizontal accuracy of the fix, in meters. Absent when unknown. |
| `location.speedMetersPerSecond` | number | Speed over ground, in meters per second. Absent when stationary or unknown. |
| `location.altitudeMeters` | number | Altitude, in meters. Absent when unknown. |
| `location.courseDegrees` | number | Course over ground, in degrees. Absent when stationary or unknown. |
| `location.timestamp` | date | When the fix was taken. |
| `location.ageMinutes` | number | Minutes between the fix and the entry time, in minutes. Computed per entry. |

`location.*` requires `bindings.location`. The binding carries no fields; its presence is the opt-in: `{}`. Any key inside it is a schema error.

Without `bindings.location` the fields above are `null` and the checker errors with `location-missing-binding`. With no location permission, or no fix yet, the `location` namespace is omitted entirely, so expressions read as `null` and render as empty text. There is no sample fallback.

### Photos

Photos are a library photo the app copies on-device into the App Group asset store and rotates on refresh. The image itself rides the normal asset pipeline: when a widget binds `photos` and a snapshot exists, the provider substitutes the snapshot's `assetID` for the design's first image `ref` at render time, so the design never names a library id and never reads photo bytes through expressions. The copy is downsampled by `PhotoEncoding` under the same image caps (`MAX_IMAGE_BYTES`, `MAX_IMAGE_DIMENSION`) as an authored photo ref.

| Field | Type | Notes |
|---|---|---|
| `photos.assetID` | string | App Group asset id of the downsampled copy (`photo-<component(widgetID)>`). |
| `photos.mode` | string | How the fetcher picked it: `random`, `recent`, `onThisDay`, `favourite`. |
| `photos.takenAt` | date | The asset's creation date. Absent when unknown. |
| `photos.place` | string | Reverse-geocoded city of the asset's location. Absent when the asset has none. |

`photos.*` requires `bindings.photos`. The binding carries one required field:

| Field | Type | Notes |
|---|---|---|
| `bindings.photos.mode` | string | One of `random`, `recent`, `onThisDay`, `favourite`. Unknown values are schema errors. |

Modes: `random` picks a random library image and rotates on each refresh (excluding the currently shown library id when alternatives exist); `recent` is the newest image; `onThisDay` is a same month/day photo from any year; `favourite` picks from favourite images. Without the binding the design's image refs render as authored and the checker errors with `photos-missing-binding`. Without photo access there is no snapshot: the namespace is absent, expressions read `null`, and the design's refs render as authored. The per-widget asset file joins the publish orphan sweep's keep-set, so a publish right after a rotation can never delete the live photo.

### Motion

Motion is today totals and current activity from the motion coprocessor, read by the app with CoreMotion on-device. Like location there is no sample fallback: a denied or unavailable coprocessor means the `motion` namespace is absent, never a fake zero. The widget extension never queries the coprocessor; it reads the snapshot the app wrote.

| Field | Type | Notes |
|---|---|---|
| `motion.steps` | number | Steps today. Absent when no step data. |
| `motion.floorsAscended` | number | Floors climbed today. Absent when no data. |
| `motion.floorsDescended` | number | Floors descended today. Absent when no data. |
| `motion.distanceMeters` | number | Distance today, in meters. Absent when no data. |
| `motion.activity` | string | Current classified activity: `walking`, `running`, `cycling`, `automotive`, `stationary`. Absent when unclassified. |
| `motion.isStationary` | boolean | Whether the device reports itself stationary. |

`motion.*` requires `bindings.motion`. The binding carries no fields; its presence is the opt-in: `{}`. Any key inside it is a schema error. Without `bindings.motion` the fields above are `null` and the checker errors with `motion-missing-binding`. Motion needs no permission prompt: queries run only when the fetcher was asked for a motion-bound widget, and a denied or unavailable coprocessor throws, so the coordinator keeps the last snapshot.

### Focus

Focus is whether any Focus (Do Not Disturb, Sleep, Work, and so on) is on, read by the app with `INFocusStatusCenter` on-device. The app asks for Focus status permission from the permission primer, like the other on-device sources. The widget extension never queries Focus; it reads the snapshot the app wrote, so the value is as fresh as the last app refresh (foreground, publish, or the background task).

| Field | Type | Notes |
|---|---|---|
| `focus.status` | string | One of `ok`, `denied`, or `unavailable`. |
| `focus.isOn` | boolean | Whether a Focus is on. Present only when `focus.status` is `ok`. |

`focus.*` requires `bindings.focus`. The binding carries no fields; its presence is the opt-in: `{}`. Any key inside it is a schema error. Without `bindings.focus` the fields above are `null` and the checker errors with `focus-missing-binding`. When permission is denied the snapshot records `denied` with no `isOn`; when permission was never asked or the read has no answer it records `unavailable`. With a binding but no snapshot yet the namespace is absent; there is no sample fallback.

### Music

Music is the user's Apple Music listening, read by the app with MusicKit on-device. The app asks for Apple Music permission from the permission primer and never prompts during a fetch. The widget extension never queries MusicKit; it reads the snapshot the app wrote, so the songs are as fresh as the last app refresh (foreground, publish, or the background task). Text only: artwork is not exposed yet.

| Field | Type | Notes |
|---|---|---|
| `music.status` | string | One of `ok`, `denied`, or `unavailable`. |
| `music.items` | array | Up to 10 songs for the mode. Items have `title`, `artist`, `album` (strings; `artist` and `album` absent when the library has none). Present only when `music.status` is `ok`. |
| `music.latest` | object | The first item, same shape. Present only when `music.status` is `ok` and there is at least one song. |

`music.*` requires `bindings.music`. The binding carries one required field:

| Field | Type | Notes |
|---|---|---|
| `bindings.music.mode` | string | `recent` (recently played songs, newest first) or `heavyRotation` (library songs by play count, most played first). Unknown values are schema errors. |

Without `bindings.music` the fields above are `null` and the checker errors with `music-missing-binding`. When permission is denied or restricted the snapshot records `denied` with no songs; when permission was never asked or the device cannot read Apple Music it records `unavailable`. With a binding but no snapshot yet the namespace is absent; there is no sample fallback. `foreach` over `music.items` exposes `item.title`, `item.artist`, `item.album`.

### Home

Home is the user's Apple Home accessories, read by the app with HomeKit. HomeKit gives data only while the app runs in the foreground, so the app reads the primary home when it opens and when a design is published, and writes a snapshot with its time; the widget shows values as of the last app open, kept as stale when a later read fails. The app asks for Home access from the permission primer and never creates a home manager (which would prompt) before that.

| Field | Type | Notes |
|---|---|---|
| `home.status` | string | One of `ok`, `denied`, or `unavailable`. |
| `home.name` | string | The primary home's name. Present only when `home.status` is `ok`. |
| `home.items` | array | Up to 12 accessories, known kinds first. Items have `name`, `room` (absent when unassigned), `kind`, and `value` (absent when unread). Present only when `home.status` is `ok`. |
| `home.lightsOn` | number | Lights that are on, counted over every accessory, not only the 12 listed. Present only when `ok`. |
| `home.temperature` | number | The first temperature reading in Celsius, one decimal. Absent when no accessory reports one. |

`kind` and `value`:

| `kind` | `value` |
|---|---|
| `light`, `outlet` | `on` or `off` |
| `temperature` | number, Celsius, one decimal (HomeKit reports Celsius whatever the user's unit) |
| `humidity` | number, percent 0 to 100 |
| `lock` | `locked`, `unlocked`, or `jammed` |
| `door` | `open`, `closed`, `opening`, `closing`, or `stopped` (doors, garage doors, windows, contact sensors) |
| `other` | `on` or `off` when it has a power switch, otherwise absent |

`home.*` requires `bindings.home`. The binding carries no fields; its presence is the opt-in: `{}`. Any key inside it is a schema error. Without `bindings.home` the fields above are `null` and the checker errors with `home-missing-binding`. When access is denied or restricted the snapshot records `denied`; when access was never asked it records `unavailable`. With a binding but no snapshot yet the namespace is absent; there is no sample fallback. `foreach` over `home.items` exposes `item.name`, `item.room`, `item.kind`, `item.value`.

### Feed

Feed is values pushed onto the device by a Shortcut (or the share sheet) and read like the web namespace, but nothing is fetched: the app appends a pushed item to the widget's feed store and reloads its timeline. `feed.*` requires `bindings.feed.mappings` (alias to JSON path, the same grammar and limits as the web binding, with `MAX_FEED_MAPPINGS`, `MAX_FEED_PATH_LENGTH`, `MAX_FEED_PATH_SEGMENTS`). The strict decoder and the TypeScript checker accept exactly this shape:

| Field | Type | Notes |
|---|---|---|
| `bindings.feed.mappings` | object | Required, 1 to `MAX_FEED_MAPPINGS` entries. Each key is an alias, each value a JSON path. |

An alias is a letter followed by up to 31 letters, digits, or underscores. A path's first segment is the feed key the Shortcut supplied, and the remainder walks the pushed value: a Shortcut that pushes `{"temp": 21}` under key `room` with mapping `"roomTemp": "room.temp"` makes `feed.roomTemp` read `21`. A plain-text push arrives as a string value under its key, so a path with one segment reads the whole push. Extraction mirrors web: a missing key, a wrong-type step, a `null` in the middle, or an out-of-range index makes only that alias read as `null`. Only aliases listed in the mappings reach the context, and an alias outside the mappings is an `expr-unknown-field` error naming the known aliases (`feed-missing-binding` when there is no feed binding at all).

Pushing. The app handles `sill://feed/<widget id>?key=<k>&value=<v>`: a Shortcut's Open URL action appends one item, parsing `value` as JSON first (so objects and arrays push whole) and falling back to a plain string. Items are pruned at 30 days, so a Shortcut that stops sending cannot pin stale facts forever. The share extension receives text or one web URL, stores it under the key `shared`, and appends it to the newest feed-bound widget; both paths reload timelines after the write. The widget extension never writes feed data.

Silent pushes. The app also offers an App Intent, "Update Sill Widget", in the Shortcuts app. It takes the widget, a key, and a value, appends the item the same way as the URL (the same JSON-first parsing with string fallback), and reloads timelines without opening the app, so a Shortcuts automation can push values in the background.

### Battery

Battery is the device battery level and charging state. It needs no binding and no permission: the app process reads UIKit (`UIDevice.batteryLevel`, `batteryState`) on every refresh cycle and publishes the last read to the App Group defaults; the widget extension reads that copy. Only the app can enable battery monitoring, so the values are only as fresh as the last app refresh (foreground, publish, or the background task). `battery.*` is a day-scale fact (low battery, charging), not a live gauge; designs should not promise minute-fresh precision.

| Field | Type | Notes |
|---|---|---|
| `battery.level` | number | Fraction 0 to 1. Absent when UIKit reports the level unknown (-1). |
| `battery.isCharging` | boolean | True while charging or full. |
| `battery.state` | string | `charging`, `full`, `unplugged`, or `unknown` (the UIKit state names). |

There is no `battery-missing-binding` error: the namespace is always available when a read has been published, and absent (expressions read `null`) until the first successful read lands. Unknown `battery.*` fields are still `expr-unknown-field` errors.

### Web

A web binding points a widget at one JSON endpoint. The app or the widget fetches the endpoint, extracts the mapped fields, and hands them to the renderer as the `web` namespace, so any JSON API can feed a widget with no per-provider code and no custom code of any kind. The widget fetches when the refresh interval has passed, even with the app closed.

`web.*` requires a web binding. The binding is the per widget config, edited in widget detail (URL, mappings, refresh interval, with a test-fetch before saving), and the strict decoder and the TypeScript checker accept exactly this shape:

| Field | Type | Notes |
|---|---|---|
| `bindings.web.url` | string | HTTPS URL of a JSON endpoint, at most `MAX_WEB_URL_LENGTH` characters. Credentials in the URL are rejected. |
| `bindings.web.mappings` | object | Required, 1 to `MAX_WEB_MAPPINGS` entries. Each key is an alias, each value a JSON path. |
| `bindings.web.refreshMinutes` | integer | Minutes between fetches. At least `WEB_MIN_REFRESH_MINUTES` (15). |

An alias is a letter followed by up to 31 letters, digits, or underscores. It becomes a field you can read, for example `web.price`. A JSON path is dot-separated object fields with optional array indexes: `price`, `data.price`, `items[0].bid`, `a[0][1].b`. An empty bracket takes that value from every row, so `rates[].USD` is a plain list for a chart. Paths are at most `MAX_WEB_PATH_LENGTH` characters and `MAX_WEB_PATH_SEGMENTS` segments, with no whitespace. Extraction is a fixed lookup, never code: a missing key, a wrong-type step, a `null` in the middle, or an out-of-range index makes only that alias read as `null`, and the other aliases keep their values.

The decoder and the checker enforce the URL shape (no leading or trailing whitespace, no whitespace or backslash anywhere, an explicit `https://` prefix, no "@" in the authority, and port 443 only), the alias and path grammar, and the refresh minimum. A private or reserved IP literal in the URL is rejected by the checker and by settings validation when the binding is saved, and again by the fetcher at fetch time. Names that resolve to private addresses are rejected by the fetcher, which stays authoritative for DNS.

Worked example. Suppose an endpoint returns a stock quote:

```json
{
  "symbol": "AAPL",
  "data": { "price": 232.14, "changePct": 0.82, "high": 235.0 }
}
```

The binding maps three fields and refreshes every 30 minutes:

```json
"bindings": {
  "web": {
    "url": "https://api.example.com/quote/AAPL",
    "mappings": {
      "price": "data.price",
      "changePct": "data.changePct",
      "high": "data.high"
    },
    "refreshMinutes": 30
  }
}
```

Expressions then read the mapped values like any other namespace: `{{ web.price }}` in text, `web.changePct > 0 ? "Up" : "Down"` in an `if`, and a `ring` or `bars` progress expression over `web.price / web.high`. Mapped values keep their JSON types (number, string, boolean, array, object), so arrays work with `foreach` the same way `weather.hourly` does.

Without `bindings.web.mappings` the fields above are `null` and the checker errors with `web-missing-binding`. An alias that is not in the mappings is an `expr-unknown-field` error naming the known aliases. At render time a missing binding, a missing snapshot, or an unknown alias simply reads as `null` and never crashes. Only aliases listed in the mappings reach the context.

Fetch rules are hard caps, enforced by the app fetcher and tested with a fake client:

| Rule | Value |
|---|---|
| Scheme | HTTPS only. Non-HTTPS URLs are rejected at decode, in the checker, and at save. |
| Port | 443 only (explicit default port allowed; other ports rejected). |
| Response size | At most 256 KB, aborted while streaming. A larger body is rejected whole. |
| Timeout | 10 seconds for the fetch; DNS resolution has its own 5 second bound on redirect checks. A stuck DNS lookup can outlast the 10 second fetch deadline in the background; the widget keeps its last snapshot. |
| Redirects | Followed only to public HTTPS hosts, at most 5. Address checks run before connecting and again on every redirect hop. A redirect to a non-HTTPS or private-address target is rejected and no request is issued to it. |
| Target addresses | The initial host and every resolved address must be public at check time. Private, loopback, link-local, CGNAT, documentation, benchmarking, multicast, and unique-local addresses are rejected, whether written as an IP literal or resolved from a hostname. |
| Method and body | GET only, no body. No auth headers or tokens in this version. |
| Refresh interval | At least 15 minutes (`WEB_MIN_REFRESH_MINUTES`). Smaller values are rejected, not clamped, in the decoder, the checker, and widget settings. |

Residual risk, stated plainly. DNS is resolved for the check and then resolved again by the system for the connection, so an attacker-controlled DNS server that flips its answers between the two lookups (DNS rebinding) is narrowed by the checks before connecting and on every hop, not eliminated. TLS certificate validation for the hostname still applies on the connection itself.

Fetches coalesce by URL and mappings: widgets bound to the same endpoint with the same mappings share one request per cycle. The app fetches when a widget is due: its refresh interval has elapsed since the last successful fetch, with a short backoff after a failed attempt instead of a retry on every foreground. A save or edit, and the background refresh task (best effort), also trigger a due check. A failed fetch (offline, timeout, oversized or non-JSON body, rejected redirect) keeps the last snapshot and its `fetchedAt`, records the failed attempt, and widget detail shows the freshness plus a stale state. The widget keeps drawing the last values and never blanks. A corrupt snapshot file reads as no snapshot, the same degradation as weather. The app reloads timelines after a fetch in which at least one widget succeeded.

### Design data

`data.*` reads the design's own `data` object. `data.habits[0].name` and `item.name` inside a `foreach` use the same member rules. Design data is constant until the design is edited.

### State

`state.*` reads values that buttons wrote for the saved design. State is per saved design, not per placed widget: every placed instance of the same design reads and writes the same keys. Keys are design-defined and need no declaration; any key a button writes can be read. `state.<key>` is the current value for that key. `state.<key>ChangedAt` is the date of the last write to that key.

A key that ends in `Today` (such as `waterToday`) belongs to one local day. Once that day is over it reads as `null`, its `ChangedAt` does too, and the next tap counts from zero.

A key no button has written yet reads as `null`. In text `null` renders empty, and arithmetic or `format` on `null` gives `null`, so guard state reads with the ternary before use: `{{ state.glasses == null ? 0 : state.glasses }}` shows `0` until the first tap. There is no coalesce operator; `== null` plus the ternary is the fallback idiom.

Button writes are read-modify-write serialized under an advisory file lock when the lock is taken. If the lock cannot be taken within a short bound, the write proceeds unlocked and whole-file last-write-wins may lose a tap silently. Reset and tap resolve in lock-acquisition order: a tap that locks after a reset recreates its single key. `changedAt` has whole-second precision.

### Refresh model

WidgetKit asks for a timeline of entries at chosen times. The app picks those times from the bindings the design actually uses.

1. If the design uses `countdown` and the target is under one hour away, entries are one per minute for one hour.
2. If the design uses date fields that change by the minute (such as `date.minute`), entries are one per minute for one hour.
3. Otherwise, including a countdown one hour or more away, entries are one every fifteen minutes for twelve hours.
4. If the design has a web binding, entries are spaced by its `refreshMinutes` (at least 15), up to 48 entries covering twelve hours. The per-minute rules above still win when they apply.
5. Weather bindings do not change entry spacing. The app fetches on a 30 minute target and reloads timelines after a fetch in which at least one widget succeeded.
6. Calendar and reminders bindings do not change entry spacing either (entries follow the rules above). The app refreshes the snapshots when it comes to the foreground and from background refresh, and reloads timelines after a save or edit. The calendar snapshot window is `lookaheadDays`, and the today/next and due splits are recomputed per entry date from that snapshot, so they roll over at the next entry.
7. Location and contacts bindings do not change entry spacing either. The app refreshes their snapshots on foreground, after a save or edit, and from background refresh. `location.ageMinutes` and the contacts day counts are computed per entry from the snapshot, so they stay honest as entries roll over.
8. Photos, motion, and feed bindings do not change entry spacing either. The app refreshes photo and motion snapshots on foreground, after a save or edit, and from background refresh (a photos-bound widget's image rotates on each refresh). Feed entries reload when a Shortcut or the share sheet pushes an item, not on a timer. Battery needs no binding and no spacing rule: the app re-reads it on the same refresh cycles and every entry sees the last published copy.

The next timeline is requested one step past the last entry.

The timeline plans at most `TIMELINE_DAYS` days ahead. Each entry evaluates the full expression context again. The preview in the app evaluates one entry at the current time with the latest weather snapshot when one exists, otherwise sample weather.

## Limits

All limits live in `lang/limits.ts`. The checker in A2 enforces them. The Swift checker in A4 enforces the same values.

| Limit | Value | Why |
|---|---|---|
| `MAX_NODES` | 120 | A Home Screen tile stays readable and the widget renders fast. One count covers all layouts. |
| `MAX_DEPTH` | 12 | Deep nesting is hard to read and hard to lay out. The root is depth 1. |
| `MIN_TEXT_SIZE` | 9 | Points. Under 9pt text fails on a Home Screen at arm length. |
| `MAX_TEXT_SIZE` | 96 | Points. Caps hero type so one glyph cannot cover the tile by accident. |
| `MAX_LIST_ITEMS` | 20 | Largest `foreach` render. Keeps one timeline entry bounded. |
| `MAX_STRING` | 400 | Characters. Bounds text, names, and ids. |
| `MAX_EXPR_LENGTH` | 200 | Characters per expression. Long expressions hide bugs. |
| `MAX_EXPR_STEPS` | 100 | Steps per evaluation. A hard stop for runaway math. |
| `MAX_PALETTE_COLORS` | 16 | Entries per palette. More colors mean no system. |
| `MAX_GRADIENT_STOPS` | 6 | Stops per gradient. |
| `MAX_PATH_COMMANDS` | 400 | Commands per path. |
| `MAX_IMAGE_BYTES` | 2097152 | Bytes per stored photo JPEG. The extension has about 30 MB total, shared across widgets. |
| `MAX_IMAGE_DIMENSION` | 1600 | Pixels on the longest side of a stored photo JPEG. |
| `MAX_BLUR` | 24 | Points. Large blur is costly on the extension. |
| `MAX_PADDING` | 64 | Points per side. |
| `MAX_CORNER_RADIUS` | 60 | Points. |
| `MAX_CHILDREN` | 24 | Children per stack. |
| `MAX_DATA_KEYS` | 32 | Keys per level in design data. |
| `MAX_DATA_ITEMS` | 50 | Items per array in design data. |
| `WEB_MIN_REFRESH_MINUTES` | 15 | Smallest allowed web refresh interval in minutes. Protects battery, data, and the endpoint. |
| `MAX_WEB_MAPPINGS` | 16 | Aliases per web binding. |
| `MAX_WEB_URL_LENGTH` | 400 | Characters in a web binding URL. |
| `MAX_WEB_PATH_LENGTH` | 200 | Characters in one JSON path in a web mapping. |
| `MAX_WEB_PATH_SEGMENTS` | 8 | Dot-separated segments in one JSON path. |
| `MAX_FEED_MAPPINGS` | 16 | Aliases per feed binding. Mirrors `MAX_WEB_MAPPINGS`. |
| `MAX_FEED_PATH_LENGTH` | 200 | Characters in one JSON path in a feed mapping. Mirrors `MAX_WEB_PATH_LENGTH`. |
| `MAX_FEED_PATH_SEGMENTS` | 8 | Dot-separated segments in one JSON path. Mirrors `MAX_WEB_PATH_SEGMENTS`. |
| `TIMELINE_DAYS` | 7 | Days of timeline the widget plans ahead. |

## Checker rules

A2 builds the checker. The rules it must enforce are fixed here so A2 and A4 agree.

1. Schema validity. Unknown fields, wrong types, and missing required fields are errors.
2. Node, depth, string, list, image, and expression limits from the table above.
3. Minimum text size. Any `font.size` or `fontSize` under 9 points is an error.
4. Unknown identifiers and type errors in expressions are errors, even though the evaluator falls back to `null` at render time.
5. Palette names must resolve in both `palette` and `paletteDark` when both are present (`palette-missing-in-mode`). Hex colors resolve directly, and raw hex in a layout warns `color-raw-hex` unless it is a transparent fade or the button scrim.
6. Contrast lint. Text under 18 points needs 4.5 to 1 against the nearest background. Text at 18 points or more needs 3 to 1. The nearest background is the closest ancestor `background` or gradient stop, or the root background. A gradient background uses its first stop for the lint and warns when stops differ widely.
7. Text overflow lint. For each size with a layout, the checker estimates text width from font size, tracking, and the reference canvas, and flags text that overflows its frame or its line limit. This is a lint with measured font metrics in A2, not a guess in the schema.
8. `countdown.*` used without `bindings.countdown.target` is an error. `sun.*` used without `bindings.sun` {lat, lon} is an error (`sun-missing-binding`). `health.*` used without `bindings.health.metrics` is likewise an error (`health-missing-binding`). `web.*` used without `bindings.web.mappings` is likewise an error (`web-missing-binding`), and a `web` alias outside the mappings is an `expr-unknown-field` error. `calendar.*` without `bindings.calendar` (`calendar-missing-binding`), `reminders.*` without `bindings.reminders` (`reminders-missing-binding`), `location.*` without `bindings.location` (`location-missing-binding`), and `contacts.*` without `bindings.contacts` (`contacts-missing-binding`) are errors the same way. `photos.*` without `bindings.photos` (`photos-missing-binding`), `motion.*` without `bindings.motion` (`motion-missing-binding`), `focus.*` without `bindings.focus` (`focus-missing-binding`), `music.*` without `bindings.music` (`music-missing-binding`), `home.*` without `bindings.home` (`home-missing-binding`), and `feed.*` without `bindings.feed.mappings` (`feed-missing-binding`, with a `feed` alias outside the mappings an `expr-unknown-field` error) are errors the same way. `battery.*` needs no binding and has no missing-binding error; unknown battery fields are still `expr-unknown-field`.
9. A `foreach` over a non-array expression is an error when the checker can prove the type. Runtime `null` still renders nothing.
10. Image `ref` is a per-user photo asset id; its form is checked here and its existence and size caps are enforced by the app when the photo is stored. A missing asset renders the ground/background color. `asset` must appear in `KNOWN_ASSETS`.

Each error carries the node path, for example `layouts.small.children[2]`, so the AI repair loop in A3 can fix one spot.

### Error and warning codes

| Code | Meaning |
|---|---|
| `schema-unknown-field` | A field the schema does not define at that level. |
| `schema-missing-field` | A required field is absent. |
| `schema-wrong-type` | A field has the wrong JSON type. |
| `schema-bad-value` | A value is outside its enum, range, pattern, or the fixed `version` 1. |
| `schema-bad-color` | A color is not `#RRGGBB`, `#RRGGBBAA`, or a palette name. |
| `palette-unknown-color` | A palette name is in neither `palette` nor `paletteDark`. |
| `palette-missing-in-mode` | A palette name is in only one of `palette` and `paletteDark` when both are present. |
| `limit-nodes` | The design has more than `MAX_NODES` nodes. |
| `limit-depth` | Node nesting is deeper than `MAX_DEPTH`. |
| `limit-children` | A stack has more than `MAX_CHILDREN` children. |
| `limit-string` | A string is longer than `MAX_STRING`. |
| `limit-palette` | A palette has more than `MAX_PALETTE_COLORS` entries. |
| `limit-data-keys` | A data object level has more than `MAX_DATA_KEYS` keys. |
| `limit-data-items` | A data array has more than `MAX_DATA_ITEMS` items. |
| `limit-gradient-stops` | A gradient has more than `MAX_GRADIENT_STOPS` stops. |
| `limit-path-commands` | A path has more than `MAX_PATH_COMMANDS` commands. |
| `arc-sweep` | An arc's sweep from `start` to `end` is not positive or exceeds 360 degrees. |
| `limit-list-items` | A `foreach` would render more than `MAX_LIST_ITEMS` items. |
| `limit-text-size` | A text size is over `MAX_TEXT_SIZE`. |
| `text-too-small` | A text size is under `MIN_TEXT_SIZE` (rule 3). |
| `expr-syntax` | An expression does not parse. |
| `expr-too-long` | An expression is longer than `MAX_EXPR_LENGTH`. |
| `expr-unknown-function` | A call names a function outside the whitelist. |
| `expr-arity` | A whitelisted function got the wrong number of arguments. |
| `expr-unknown-identifier` | An expression root is not a known binding name. |
| `expr-unknown-field` | A `date`, `countdown`, `weather`, `health`, `web`, `calendar`, `reminders`, `location`, `contacts`, `photos`, `motion`, `focus`, `music`, `home`, `feed`, `battery`, or `item` field does not exist. For `web` and `feed`, the message names the mapped aliases. |
| `expr-unknown-data-key` | A `data.*` key or index does not exist in the design data. |
| `expr-bad-pattern` | A `format` or `dateFormat` pattern literal is not known. |
| `item-outside-foreach` | `item` or `index` is used outside a `foreach` child. |
| `countdown-missing-binding` | `countdown.*` is used without `bindings.countdown.target` (rule 8). |
| `health-missing-binding` | `health.*` is used without `bindings.health.metrics` (rule 8). |
| `web-missing-binding` | `web.*` is used without `bindings.web.mappings` (rule 8). |
| `calendar-missing-binding` | `calendar.*` is used without `bindings.calendar` (rule 8). |
| `reminders-missing-binding` | `reminders.*` is used without `bindings.reminders` (rule 8). |
| `location-missing-binding` | `location.*` is used without `bindings.location` (rule 8). |
| `contacts-missing-binding` | `contacts.*` is used without `bindings.contacts` (rule 8). |
| `photos-missing-binding` | `photos.*` is used without `bindings.photos` (rule 8). |
| `motion-missing-binding` | `motion.*` is used without `bindings.motion` (rule 8). |
| `focus-missing-binding` | `focus.*` is used without `bindings.focus` (rule 8). |
| `music-missing-binding` | `music.*` is used without `bindings.music` (rule 8). |
| `home-missing-binding` | `home.*` is used without `bindings.home` (rule 8). |
| `feed-missing-binding` | `feed.*` is used without `bindings.feed.mappings` (rule 8). |
| `sun-missing-binding` | `sun.*` is used without `bindings.sun` (rule 8). |
| `foreach-non-array` | A `foreach` items expression is provably not an array (rule 9). |
| `image-source` | An image has neither or both of `asset` and `ref` (rule 10). |
| `unknown-asset` | An image `asset` is not in `KNOWN_ASSETS` (rule 10). |

Warnings do not block `check()`. The warning codes are `contrast-low` for text under its contrast threshold, `contrast-gradient` for gradient stops that differ widely, `content-too-tall` and `content-too-wide` for content that exceeds its stack, `text-overflow` for estimated text that exceeds its line limit or the canvas, `color-raw-hex` for palette-less layout colors, `shape-empty` for a shape with no fill or stroke, `symbol-unknown` for an SF Symbol name outside the known fallback map, `arc-hairline` and `arc-empty` for an arc stroke under 2.5pt or with neither stroke nor marker, `path-hairline` and `path-jagged` for path strokes and sawtooth bands, `scene-stripes` for flat horizontal scene bands, `scene-tree-fruit` for fruit dots in a tree canopy, `scene-tree-row` for a scene with 3 or more trees, `foreach-axis` for a decorative foreach stacking vertically, and `appearance-same-both-modes` when light and dark resolve identically.

`validate()` adds five layout geometry warnings when the instant checker has no errors: `text-clipped`, `text-ellipsis`, `content-overflow`, `content-off-canvas`, and `text-collision`. Faint text at or below 35% effective opacity is treated as decoration and skipped for `text-collision`. Fit codes are `contrast*`, `content-too-tall`, `content-too-wide`, and the five geometry codes; `text-overflow` is advisory and is not a fit code.

### Findings and actions

Every error and warning becomes a finding through `lang/policy.ts`: `{ code, severity, path, message, fix, action }`. `action` is `block` for errors, `repair` for findings that must be fixed before a design is accepted, and `advisory` for optional review notes.

- `repair`: fit and contrast findings, the five geometry findings, `color-raw-hex`, the structural warnings (`scene-stripes`, `path-jagged`, `foreach-axis`), and the semantic warnings `state-never-set`, `state-not-daily`, `zone-label`, `countdown-days`, `fixed-next`, `all-day-time`, `count-without-access`, `fixed-day`, `empty-not-handled`, `symbol-unknown`, `live-value-blank`, `arc-lopsided`, `moon-fixed`, `needle-off-centre`, and `typed-live`.
- `advisory`: `text-overflow`, `symbol-contrast-low`, `appearance-same-both-modes`, `shape-empty`, `arc-empty`, `arc-hairline`, `path-hairline`, `scene-tree-fruit`, and `scene-tree-row`.

The generation pipeline groups repair findings by action and fix text in the repair prompt, the studio panel lists findings, the eval fit score counts `isFitCode` findings, and the bridge asks for a render only when no repair finding remains.

Check a design file from the command line:

```powershell
npm run check -- lang/examples/countdown.json
npm run check -- lang/examples/countdown.json --json
npm run check -- lang/examples/countdown.json --now 2026-12-10T09:30:00Z
```

Exit code `0` means no `block` or `repair` findings (advisories may still print), `1` means rule failures, and `2` means a usage or JSON parse error. `--json` prints one report for one file and an array for several; each report is `{ file, ok, findings }`.

## Edits and versioning

Edits always return a full new document. There is no patch format. The AI receives the current design plus the change request and returns the whole design again. The app stores each returned document as a new version for undo. This keeps one code path for create and edit, and it keeps the checker simple: it validates whole documents only.

`version` is the document version. Only `1` is valid now. A future version adds fields by rule: new optional fields may appear, existing fields keep their meaning, and a breaking change bumps `version`. Unknown fields are rejected in every version, so a newer design never silently loses meaning on an older app.

## Annotated example

A small countdown layout, field by field.

```json
{
  "type": "vstack",
  "spacing": 6,
  "alignment": "leading",
  "background": "ground",
  "padding": 16,
  "frame": { "maxWidth": "infinity", "maxHeight": "infinity", "alignment": "leading" },
  "children": [
    {
      "type": "text",
      "value": "{{ data.trip }}",
      "font": { "size": 11, "weight": "semibold" },
      "color": "accent",
      "tracking": 0.13,
      "uppercase": true
    },
    {
      "type": "text",
      "value": "{{ countdown.days }}",
      "font": { "size": 64, "weight": "regular" },
      "color": "ink",
      "monospacedDigits": true,
      "lineLimit": 1
    },
    {
      "type": "text",
      "value": "{{ plural(countdown.days, \"day\", \"days\") }} to go",
      "font": { "size": 13, "weight": "regular" },
      "color": "muted"
    }
  ]
}
```

The root `vstack` fills the tile and paints `ground` behind everything. `padding` insets the column. The first text is the header, uppercased by `uppercase` with tracking from the layout rules. The hero number uses `monospacedDigits` so it does not jitter each minute. The last line picks a singular or plural word with `plural`. Full designs for all three sizes live in `lang/examples/countdown.json` and `lang/examples/weather.json`.

## Swift mapping

A4 ports this table to SwiftUI. The web renderer in A2 maps the same nodes to HTML and CSS.

| Language | SwiftUI |
|---|---|
| `vstack` | `VStack(spacing:alignment:)` |
| `hstack` | `HStack(spacing:alignment:)` |
| `zstack` | `ZStack(alignment:)` |
| `foreach` | `ForEach`, with `item` and `index` bound per row |
| `text` | `Text` with a `Font.system(size:weight:design:)`, or `Font.custom(_:fixedSize:)` for a named typeface, and `tracking`, `lineLimit`, `multilineTextAlignment`, `textCase`, `minimumScaleFactor`, and monospaced digits |
| `image` | `Image` from the asset catalog or a pre-rendered `UIImage`, with `resizable` and `scaledToFit` or `scaledToFill` |
| `symbol` | `Image(systemName:)` |
| `shape` | `Rectangle`, `RoundedRectangle`, `Capsule`, or `Circle`, with `fill`, `strokeBorder`, and `lineWidth` |
| `path` | `Path` built from the command list, with unit coordinates scaled to the frame |
| `arc` | `Path` sampled along the ellipse with a gradient stroke, plus `Circle` views for the halo and marker positioned on the curve at the evaluated fraction |
| `gradient` | `LinearGradient` or `RadialGradient` |
| `spacer` | `Spacer(minLength:)` |
| `ring` | A stroked `Circle` trimmed by `progress`, with a track circle behind it |
| `meter` | A bounded set of slanted or rounded paths drawn from the live proportion |
| `bars` | An `HStack` of rounded rectangles, heights scaled to the largest value |
| `divider` | `Divider` |
| `button` | `Button` that applies `action` to `state.<stateKey>` |
| `scene` | `ZStack` of `LinearGradient` sky, `Circle` sun with a radial halo, filled `Path` ridges smoothed through the points, a water `Rectangle` with a sun reflection path, and subject `Path`/`Circle` groups (boat hull and sails, plant stem with leaf ellipses and fruit circles, tree trunk and canopy circles) positioned from the normalized coordinates |
| `padding` | `.padding` |
| `frame` | `.frame(width:height:)` and the min and max variants, with `alignment` |
| `offset` | `.offset(x:y:)` |
| `rotation` | `.rotationEffect(.degrees)` |
| `opacity` | `.opacity` |
| `blur` | `.blur(radius:)` |
| `background` | `.background` |
| `overlay` | `.overlay` |
| `cornerRadius` and `clip` | `.cornerRadius` then `.clipped` when `clip` is true |
| `if` | A conditional branch in the renderer. The node is absent when falsy. It does not map to a SwiftUI modifier. |

## Files

| File | Role |
|---|---|
| `docs/widget-language.md` | This spec. |
| `lang/schema.json` | JSON Schema draft 2020-12 for a design document. |
| `lang/types.ts` | TypeScript types that match the schema. |
| `lang/limits.ts` | Every limit as a named constant. |
| `lang/examples/countdown.json` | Small, medium, and large countdown design. |
| `lang/examples/weather.json` | Small, medium, and large weather design. |
| `lang/examples/button-tracker.json` | Small, medium, and large water design with tappable buttons. |
| `lang/schema.test.ts` | Structural tests for the schema and the examples. |
| `lang/expr.ts` | Expression parser, evaluator, interpolator, and static checker. |
| `lang/context.ts` | Builds the per entry expression context (date, countdown, weather, health, calendar, reminders, data, state). |
| `lang/checker.ts` | The instant design checker for rules 1 to 10 plus palette, contrast, overflow, and structural lints. |
| `lang/glyphs.ts` | Glyph width table used by the layout estimate. |
| `lang/layout.ts` | Pure TypeScript layout solver and the five geometry checks. |
| `lang/policy.ts` | Finding shape, action policy, fix text, and grouping shared by generation, studio, evals, and the CLI. |
| `lang/validator.ts` | Full validation: instant checker plus layout geometry, returning `findings`. |
| `scripts/widget-check.ts` | Command line checker (`npm run check`). |
| `lang/fixtures/` | Parity fixtures the Swift tests in A4 replay. Regenerate with `node scripts/gen-fixtures.ts`. |
