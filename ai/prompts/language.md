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
| `bindings` | No | Keys are `countdown`, `weather`, `health`, `calendar`, and `reminders`. All are app-owned: designs do not write them. |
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
| `gradient` | `gradient` |
| `spacer` | `minLength` |
| `ring` | `progress`, `lineWidth`, `color`, `track` |
| `bars` | `values`, `color`, `highlightIndex`, `gap`, `radius` |
| `divider` | `color` |
| `button` | `label`, `symbol`, `action`, `stateKey`, `amount`, `value` |
| `image` | `asset` or `ref`, `contentMode` |

Do not use `asset`: the bundled asset catalog is empty, so `asset` fails the checker. Use `image` with `ref` only when the app supplies a featured photo asset id for it; never invent a `ref` value.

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

`name` is a lowercase SF Symbol name such as `sun.max.fill`, `airplane`, `checkmark.circle.fill`, `mappin.and.ellipse`, `moon.fill`, `star.fill`, `heart.fill`, `bolt.fill`, `drop.fill`, `leaf.fill`, `flame.fill`, `wind`, `snowflake`. `fontSize` follows the text size limits. Unknown names warn but do not fail.

#### shape

`shape` is `rect`, `roundedRect`, `capsule`, or `circle`. `fill` is a color or gradient. `stroke` is a color. `strokeWidth` is in points. `radius` applies to `roundedRect`, 0 to 60. A shape with no fill and no stroke is a warning.

#### path

`commands` is 1 to 32 commands in unit coordinates from 0 to 1 on both axes, relative to the node frame.

```json
{ "type": "path", "commands": [
  { "move": [0.05, 0.7] }, { "line": [0.35, 0.3] },
  { "quad": [0.65, 0.1, 0.95, 0.45] }, { "close": true }
], "fill": "accent", "opacity": 0.25 }
```

Allowed commands: `move` two numbers, `line` two numbers, `quad` four numbers, `curve` six numbers, `close` true. Each command object has exactly one key.

#### gradient

```json
{ "kind": "linear", "angle": 160,
  "stops": [{ "color": "ground", "at": 0 }, { "color": "accent", "at": 1 }] }
```

`kind` is `linear` or `radial`. A linear gradient may set `angle` in degrees. A radial gradient may set `center: { "x": 0.5, "y": 0.4 }` and `radius` from 0 to 1. Each stop has `color` and optional `at` from 0 to 1. At most 6 stops.

A gradient may stand alone as a `gradient` node, or fill a `background`, a shape `fill`, or a path `fill`.

#### spacer

`minLength` is a number of points.

#### ring

`progress` is an expression from 0 to 1. `lineWidth` is in points. `color` is the arc. `track` is the background arc. Example: `{ "type": "ring", "progress": "0.68", "lineWidth": 8, "color": "accent", "track": "hairline" }`.

#### bars

`values` is an array expression such as `data.temps`. `color` is the bar color. `highlightIndex` is a number or an expression string. `gap` is the space between bars. `radius` rounds the bar tops.

#### divider

`color` only. A hairline rule aligned to the stack axis.

#### button

Tapping writes `state.<stateKey>` (see Bindings). `action` is `increment`, `decrement`, `toggle`, or `set`. `stateKey` is required and matches `[A-Za-z][A-Za-z0-9_]*`. At least one of `label` (display text, `{{ }}` interpolation as in text) or `symbol` (SF Symbol name) is required. `amount` is a number, default 1, only for `increment` and `decrement`. `value` is a number, boolean, or string, required for `set` and only for `set`. `toggle` takes neither.

```json
{ "type": "button", "label": "+1", "symbol": "plus",
  "action": "increment", "stateKey": "glasses", "amount": 1 }
```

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

Expressions appear inside `{{ }}` in text and button labels, in `if`, in `items`, in `progress`, in `values`, and in a string `highlightIndex`. An expression is at most 200 characters.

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

### weather

`weather.temp`, `weather.high`, `weather.low`, `weather.condition`, `weather.symbol`, `weather.place`, `weather.hourly` (items with `hour`, `temp`, `symbol`). Weather is live: the app fetches a snapshot for the widget's `bindings.weather` place and the widget shows it. When no snapshot exists yet, the renderer falls back to sample weather (Lisbon, 21, clear), so design for the fields above, not for that sample city.

### health

Requires `bindings.health.metrics`, a non-empty list with no duplicates, each item `steps`, `distance`, or `sleep`. `health.steps` is the step count today. `health.distance` is meters today. `health.sleepMinutes` is last night's sleep in minutes. `health.sleepAverageMinutes` is the average over the last 7 nights with data, in minutes. `health.sleepLabel` is a night range label such as `Dec 9 - Dec 10`. `health.*` without that binding is a checker error. When health data is missing, or permission is denied, the whole `health` namespace is absent, so expressions read `null` and render empty. Never invent zeros or sample values for health, and never fake health values through `data`.

### calendar

Requires `bindings.calendar` (`calendarID` plus `lookaheadDays`, 1 to 30). Fields: `calendar.events` (today's events in the context time zone, items with `title`, `start`, `end`, `location`, `isAllDay`), `calendar.next` (the next upcoming event, or null fields when there is none), `calendar.todayCount`, `calendar.status` (`ok`, `notDetermined`, `denied`, `unavailable`), `calendar.hasAccess`. Calendar data stays on the device. Branch on `calendar.hasAccess` or `calendar.status`: without access, events are empty and the counts are 0. With a binding but no snapshot yet, the status is `unavailable`; there is no sample calendar to design against. `calendar.*` without the binding is a checker error.

### reminders

Requires `bindings.reminders` (`{}` with no fields; its presence is the opt-in). Fields: `reminders.openCount`, `reminders.dueTodayCount`, `reminders.overdueCount`, `reminders.dueToday` and `reminders.overdue` (items with `title`, `dueDate`), `reminders.status` (`ok`, `notDetermined`, `denied`, `unavailable`), `reminders.hasAccess`. Reminders are read on-device. Branch on `reminders.hasAccess` or `reminders.status` the same way. `reminders.*` without the binding is a checker error.

### data

Read design constants: `data.trip`, `data.habits[0].name`, `data.temps`. Inside a `foreach`, use `item.field` and `index`.

### state

`state.<key>` is the value buttons wrote for this saved design, shared by every placed widget of it. Keys are design-defined; there is no declaration step. `state.<key>ChangedAt` is the date of the last write to that key. A key nobody tapped yet is `null` and renders empty. Guard it with the ternary: `{{ state.glasses == null ? 0 : state.glasses }}`. Arithmetic or `format` on `null` gives `null`, so wrap state in that ternary first. Writes serialize under a lock when it is taken; if the lock times out a write proceeds unlocked and may lose a tap, reset and tap resolve in lock order, and changedAt has whole-second precision.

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

Errors include unknown fields, missing required fields, wrong types, bad enum values, unknown palette names, text under 9 points or over 96, too many nodes or children, expressions with unknown identifiers or bad patterns, `countdown.*`, `health.*`, `calendar.*`, or `reminders.*` without its binding, a `foreach` over a non-array, and node depth over 12.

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
