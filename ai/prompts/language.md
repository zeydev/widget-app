# Sill widget language reference

A design is one JSON object. Unknown fields are rejected at every level. This reference lists every valid field.

## Document

```json
{
  "version": 1,
  "name": "Kyoto countdown",
  "data": { "trip": "Kyoto" },
  "bindings": { "countdown": { "target": "2027-03-14T09:00:00" } },
  "palette": { "ground": "#0A0A0B", "ink": "#FFFFFF", "muted": "#A2A6AF", "accent": "#C9653E" },
  "paletteDark": { "ground": "#0A0A0B", "ink": "#FFFFFF", "muted": "#A2A6AF", "accent": "#E07A52" },
  "layouts": { "small": { "...": "root node" } }
}
```

| Field | Required | Notes |
|---|---|---|
| `version` | Yes | Must be `1`. |
| `name` | Yes | Human name, 1 to 400 characters. |
| `data` | No | Constants for the design. Read as `data.*`. Objects have at most 32 keys, arrays at most 50 items. |
| `bindings` | No | The keys are `countdown` and `sun`. |
| `palette` | No | Light mode colors. At most 16 entries. |
| `paletteDark` | No | Dark mode colors. At most 16 entries. |
| `layouts` | Yes | Keys are `small`, `medium`, `large`. At least one. Each value is a root node. |

Each layout root fills the widget. The root may set `background`, which becomes the widget background.

Reference canvases: small 170 by 170, medium 364 by 170, large 364 by 382. Units are points. Renderers scale the whole design uniformly.

Colors accept `#RRGGBB`, `#RRGGBBAA`, or a palette name. A palette name must exist in `palette` or `paletteDark`. Palette names match `[A-Za-z][A-Za-z0-9_-]*`.

## Countdown binding

```json
"bindings": { "countdown": { "target": "2027-06-06T09:00:00" } }
```

`target` is an ISO date or date time string. `countdown.*` used without this binding is a checker error.

## Nodes

Every node has a `type` and the fields listed for it, plus the common modifiers. No other fields are allowed.

### Containers

| Type | Fields |
|---|---|
| `vstack` | `children` (required), `spacing`, `alignment`: `leading`, `center`, `trailing` |
| `hstack` | `children` (required), `spacing`, `alignment`: `top`, `center`, `bottom` |
| `zstack` | `children` (required), `alignment`: any alignment value |
| `foreach` | `items` (array expression), `child` (one node) |

`foreach` repeats `child` once per item, at most 20 times. Inside the child, `item` and `index` are bound. Example:

```json
{ "type": "foreach", "items": "data.habits", "child": {
  "type": "text", "value": "{{ index + 1 }}. {{ item.name }}",
  "font": { "size": 13, "weight": "regular" }, "color": "ink"
} }
```

### Leaves

| Type | Fields |
|---|---|
| `text` | `value`, `font`, `color`, `tracking`, `lineLimit`, `align`, `uppercase`, `minimumScaleFactor`, `monospacedDigits` |
| `symbol` | `name`, `color`, `fontSize` |
| `shape` | `shape`, `fill`, `stroke`, `strokeWidth`, `radius` |
| `path` | `commands`, `fill`, `stroke`, `strokeWidth` |
| `arc` | `center`, `radius`, `start`, `end`, `stroke`, `strokeWidth`, `marker` |
| `gradient` | `gradient` |
| `spacer` | `minLength` |
| `ring` | `progress`, `lineWidth`, `color`, `track` |
| `bars` | `values`, `color`, `highlightIndex`, `gap`, `radius` |
| `divider` | `color` |
| `image` | `asset` or `ref`, `contentMode` |

Do not use `image`. The bundled asset catalog is empty, so `asset` fails the checker.

#### text

`value` is a string. `{{ expression }}` interpolation is allowed. Text outside braces is literal.

`font` is required: `{ "size": 14, "weight": "regular", "design": "default" }`.
- `size`: 9 to 96 points.
- `weight`: `ultraLight`, `thin`, `light`, `regular`, `medium`, `semibold`, `bold`, `heavy`, `black`.
- `design`: `default`, `rounded`, `serif`, `monospaced`.

Other fields: `tracking` in em, `lineLimit` a positive integer, `align`: `leading`, `center`, `trailing`, `uppercase` boolean, `minimumScaleFactor` 0 to 1, `monospacedDigits` boolean.

```json
{ "type": "text", "value": "{{ countdown.days }}",
  "font": { "size": 64, "weight": "regular" }, "color": "ink",
  "monospacedDigits": true, "lineLimit": 1 }
```

#### symbol

`name` is a lowercase SF Symbol name such as `sun.max.fill`, `sunset.fill`, `airplane`, `checkmark.circle.fill`, `mappin.and.ellipse`, `moon.fill`, `star.fill`, `heart.fill`, `bolt.fill`, `lock.fill`, `drop.fill`, `leaf.fill`, `tomato.fill`, `flame.fill`, `wind`, `snowflake`, `thermometer.snowflake`. The system prompt closes with the full known-symbol list grouped by need; search it by subject word. Filled forms read at smaller sizes than outline forms. `fontSize` follows the text size limits. Unknown names warn but do not fail.

#### shape

`shape` is `rect`, `roundedRect`, `capsule`, or `circle`. `fill` is a color or gradient. `stroke` is a color or a gradient. `strokeWidth` is in points. `radius` applies to `roundedRect`, 0 to 60. A shape with no fill and no stroke is a warning.

#### path

`commands` is 1 to 32 commands in unit coordinates from 0 to 1 on both axes, relative to the node frame.

```json
{ "type": "path", "commands": [
  { "move": [0.05, 0.7] }, { "line": [0.35, 0.3] },
  { "quad": [0.65, 0.1, 0.95, 0.45] }, { "close": true }
], "fill": "accent", "opacity": 0.25 }
```

Allowed commands: `move` two numbers, `line` two numbers, `quad` four numbers, `curve` six numbers, `close` true. Each command object has exactly one key.

#### arc

An elliptical sun-path arc. `center` {x, y} and `radius` (both required) are frame fractions; radii are `radius` times frame width and height. Center may sit outside 0 to 1 for a shallow arc, but keep both endpoints inside the frame for a sun path (a stroke leaving the card reads as truncated). `start` and `end` are degrees (0 east, clockwise, top is 270; defaults 180 and 360); sweep must be positive, at most 360. `stroke` takes a color or gradient, `strokeWidth` in points (about 3 for a sun path). `marker` `{at, size, fill, halo, haloColor}`: `at` is a fraction 0 to 1 or an expression like `sun.progress`, and the marker centre sits exactly on the curve there; `size` and `halo` are diameters as fractions of frame height (sun marker about 0.07, halo at most twice the marker or none). Give it an explicit numeric frame. Prefer an arc node over a hand-drawn path plus an offset symbol for sunset, sunrise, and harbour skies.

```json
{ "type": "arc", "center": { "x": 0.5, "y": 1.05 }, "radius": 0.72,
  "start": 228, "end": 312,
  "stroke": { "kind": "linear", "stops": [{ "color": "#6FA8D8", "at": 0 }, { "color": "#F59A3C", "at": 1 }] },
  "strokeWidth": 3.5,
  "marker": { "at": "sun.progress", "size": 0.14, "fill": "accent" },
  "frame": { "width": 142, "height": 72 } }
```

#### gradient

```json
{ "kind": "linear", "angle": 160,
  "stops": [{ "color": "ground", "at": 0 }, { "color": "accent", "at": 1 }] }
```

`kind` is `linear` or `radial`. A linear gradient may set `angle` in degrees. A radial gradient may set `center: { "x": 0.5, "y": 0.4 }` and `radius` from 0 to 1. Each stop has `color` and optional `at` from 0 to 1. At most 6 stops.

A gradient may stand alone as a `gradient` node, or fill a `background`, a shape `fill`, a path `fill`, a shape `stroke`, or a path `stroke`. A path `stroke` also takes `strokeWidth` in points.

#### spacer

`minLength` is a number of points.

#### ring

`progress` is an expression from 0 to 1. `lineWidth` is in points. `color` is the arc. `track` is the background arc. Example: `{ "type": "ring", "progress": "0.68", "lineWidth": 8, "color": "accent", "track": "hairline" }`.

#### bars

`values` is an array expression such as `data.temps`. `color` is the bar color. `highlightIndex` is a number or an expression string. `gap` is the space between bars. `radius` rounds the bar tops.

#### divider

`color` only. A hairline rule aligned to the stack axis.

#### scene

A declarative landscape with guaranteed seating. All coordinates are fractions of the scene frame (0 to 1); the node needs an explicit `frame` with numeric width and height. `sky` is a Fill painted first. `sun` is `{x, y, r, color}` (r is a fraction of frame height) drawn over the sky. `ridges` is up to 6 `{color, points}` layers drawn back to front; points are `[x, y]` pairs (2 to 12) smoothed into a filled landmass reaching the frame bottom. `water` is `{y, color, reflectSun}`: a filled plane from y to the bottom, with a reflection smear under the sun when `reflectSun` is true. `subjects` is up to 8 seated figures drawn last: `boat` `{x, baseY, height, hull, sail}` (hull bottom exactly at baseY, mast rising from hull centre; put baseY at the waterline), `plant` `{x, baseY, height, fruit, fruitColor, leafColor, stemColor}` (a staked vine from the ground: stem, attached leaves, fruit hanging from the stem), `tree` `{x, baseY, height, canopy, trunk, fruit, fruitColor}` (trunk grounded at baseY, canopy cluster with fruit seated on it), `mound` `{x, baseY, height, color, shade}` (a shaded ground dome sitting on baseY, for garden beds and mossy masses), `lantern` `{x, baseY, height, color, post}` (a garden lantern: post grounded at baseY, glowing head with halo and cap, the single warm focal point of a dusk scene), `bush` `{x, baseY, height, canopy, shade, fruit, fruitColor}` (a leafy cluster on a short trunk: overlapping canopy lobes that vary with x, fruit seated on the canopy; mass 2 to 3 on a mound bed for tomato and berry gardens instead of repeated vine stakes), `vine` `{x, baseY, height, fruit, fruitColor, leafColor, stemColor, trellis}` (a trellised tomato vine: posts and rails, the stem wired to them with leaves at the nodes and fruit hanging in clusters below; use vine or bush for tomatoes and berries, never a fruiting tree, whose canopy fruit reads as orchard apples, and keep at most one tree in a scene). Subjects sit on their baseY plane by construction, so nothing floats. Prefer one scene node over hand-stacked shapes and paths for harbour, garden, coast, and sunset subjects.

## Common modifiers

Modifiers are flat optional fields on every node. Renderers apply them in this order: `if`, `padding`, `frame`, `offset`, `rotation`, `opacity`, `blur`, `background`, `overlay`, `cornerRadius`, `clip`.

| Modifier | Type |
|---|---|
| `padding` | number, or `{ top, leading, bottom, trailing, horizontal, vertical }`, each 0 to 64 |
| `frame` | `{ width, height, minWidth, maxWidth, minHeight, maxHeight, alignment }`. `maxWidth` and `maxHeight` may be `"infinity"`. |
| `offset` | `{ x, y }` in points |
| `rotation` | degrees, clockwise |
| `opacity` | 0 to 1 |
| `blur` | 0 to 24 points |
| `cornerRadius` | 0 to 60 |
| `clip` | boolean |
| `background` | color or gradient |
| `overlay` | one node |
| `if` | expression string; the node renders only when truthy |

Frame alignments: `leading`, `center`, `trailing`, `top`, `bottom`, `topLeading`, `topTrailing`, `bottomLeading`, `bottomTrailing`.

A full-bleed root usually looks like:

```json
{ "type": "vstack", "spacing": 8, "alignment": "leading", "background": "ground",
  "padding": 16, "frame": { "maxWidth": "infinity", "maxHeight": "infinity", "alignment": "leading" },
  "children": [] }
```

## Expressions

Expressions appear inside `{{ }}` in text, in `if`, in `items`, in `progress`, in `values`, and in a string `highlightIndex`. An expression is at most 200 characters.

Grammar: number, double quoted string, `true`, `false`, `null`, member access (`date.hour`, `item.name`), numeric indexing (`data.habits[0]`), `+ - * / %`, `== != < <= > >=`, `&& || !`, ternary `a ? b : c`, and parentheses. There is no assignment, no loop, no function definition, no network, and no regex.

### Functions

| Function | Meaning |
|---|---|
| `format(n, pattern)` | Patterns: `0`, `0.0`, `0.00`, `#,##0`, `#,##0.0`. |
| `pad(n, width)` | Left pads the integer with zeros. `pad(7, 2)` is `07`. |
| `round(n)`, `floor(n)`, `ceil(n)` | Round to an integer. |
| `min(a, b)`, `max(a, b)`, `abs(n)` | Numeric helpers. |
| `upper(s)`, `lower(s)` | Case conversion. |
| `len(v)` | Length of a string or array. |
| `count(array, field)` | Counts items whose `field` is truthy. |
| `dateFormat(date, pattern)` | Formats a date. |
| `daysUntil(isoDate)` | Whole days from today to an ISO date. Negative in the past. |
| `plural(n, singular, plural)` | Picks the word for the number. |

Allowed `dateFormat` patterns are built from `EEE`, `MMM`, `MMMM`, `d`, `HH`, `mm`, `h`, and `a`, joined by spaces, commas, colons, slashes, or dashes. Examples: `"EEE"`, `"MMM d"`, `"MMMM d"`, `"HH:mm"`, `"h:mm a"`, `"EEE, MMM d"`, `"EEE HH:mm"`. Any other pattern is a checker error.

Examples:

```text
{{ countdown.days }} {{ plural(countdown.days, "day", "days") }}
{{ pad(date.hour, 2) }}:{{ pad(date.minute, 2) }}
{{ count(data.habits, "done") }} of {{ len(data.habits) }}
{{ weather.high > weather.temp ? "Warm" : "Cool" }}
```

Failure rule: unknown identifiers, member access on null, out of range indexes, and type errors evaluate to null. In text, null renders as empty. In `if`, null is falsy. The checker still reports these as errors, so avoid them.

## Bindings

### date

`date.now` (date), `date.year`, `date.month` (1 to 12), `date.day`, `date.weekday` (1 is Sunday), `date.hour` (0 to 23), `date.minute`, `date.monthName`, `date.weekdayName`, `date.dayOfYear`, `date.isWeekend`.

### countdown

Requires `bindings.countdown.target`: `countdown.days`, `countdown.hours` (0 to 23), `countdown.minutes` (0 to 59), `countdown.totalHours`, `countdown.isPast`, `countdown.targetLabel` (for example `Jun 6, 2027`).

### sun

Requires `bindings.sun` with `lat` and `lon` in degrees (lat -66 to 66, lon -180 to 180): `sun.sunrise` and `sun.sunset` (dates computed for the entry date and place), `sun.sunriseLabel` and `sun.sunsetLabel` (clock times such as `7:58 PM`), `sun.isDay`, `sun.progress` (fraction of the day between sunrise and sunset, 0 to 1), `sun.sunsetInMinutes` and `sun.sunriseInMinutes` (whole minutes, negative once past), `sun.dayLengthMinutes`. For a sunset countdown headline bind the place and write the remaining time from the numbers, for example `in {{ floor(sun.sunsetInMinutes / 60) }}h {{ sun.sunsetInMinutes % 60 }}m`. Computed sun values are true values and need no Sample tag.

### weather

`weather.temp`, `weather.high`, `weather.low`, `weather.condition`, `weather.symbol`, `weather.place`, `weather.hourly` (items with `hour`, `temp`, `symbol`). Weather is fixed sample data in development: Lisbon, 21, clear. Do not rely on it for a different city.

### data

Read design constants: `data.trip`, `data.habits[0].name`, `data.temps`. Inside a `foreach`, use `item.field` and `index`.

## Hard limits

| Limit | Value |
|---|---|
| Nodes across all layouts | 120 |
| Nesting depth | 12 |
| Children per stack | 24 |
| `foreach` items | 20 |
| Palette colors | 16 |
| Gradient stops | 6 |
| Path commands | 32 |
| String length | 400 |
| Expression length | 200 |
| Text size | 9 to 96 |
| Padding per side | 64 |
| Corner radius | 60 |
| Blur | 24 |

## Checker behavior

Errors block a design. Warnings do not.

Errors include unknown fields, missing required fields, wrong types, bad enum values, unknown palette names, text under 9 points or over 96, too many nodes or children, expressions with unknown identifiers or bad patterns, `countdown.*` without a binding, a `foreach` over a non-array, and node depth over 12.

Warnings include low text contrast, estimated text overflow, a shape with no fill or stroke, an unknown SF Symbol, and a gradient whose stops differ widely. Aim to avoid warnings too.

## Design data example

```json
"data": {
  "trip": "Kyoto",
  "habits": [
    { "name": "Read", "done": true },
    { "name": "Walk", "done": true },
    { "name": "Stretch", "done": false }
  ],
  "temps": [18, 19, 21, 20, 22]
}
```

A `foreach` over `data.habits` may read `item.name` and `item.done`. A `foreach` over `data.temps` may read `item` as a number.
