# Sill widget language reference

A design is one JSON object. Unknown fields are rejected at every level.

## Document

Top level: `version` (must be `1`), `name` (1 to 400 characters), `data`, `bindings`, `palette`, `paletteDark`, `layouts`.

| Field | Required | Notes |
|---|---|---|
| `data` | No | Constants read as `data.*`. Objects at most 32 keys, arrays at most 50 items. |
| `bindings` | No | Keys `countdown`, `weather`, `health`, `calendar`, `reminders`, `web`, `sun`, `location`, `contacts`, `photos`, `motion`, `focus`, `music`, `home`, `feed`. All app-owned. |
| `palette`, `paletteDark` | No | Light and dark colors. At most 16 entries each. |
| `layouts` | Yes | Keys `small`, `medium`, `large`. At least one root node. |

Each layout root fills the widget. The root may set `background`, which becomes the widget background.

Reference canvases: small 170 by 170, medium 364 by 170, large 364 by 382. Units are points. Renderers scale the whole design uniformly.

Colors accept `#RRGGBB`, `#RRGGBBAA`, or a palette name. A palette name must exist in `palette` or `paletteDark`. Palette names match `[A-Za-z][A-Za-z0-9_-]*`.

## Countdown binding

`bindings.countdown.target` is an ISO date or date time string. `countdown.*` without it is a checker error.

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
| `button` | `label`, `symbol`, `action`, `stateKey`, `amount`, `value` |
| `image` | `ref` (app-supplied id; never invent one), `contentMode` |

#### text

`value` is a string. `{{ expression }}` interpolation is allowed. Text outside braces is literal.

`font` is required: `{ "size": 14, "weight": "regular", "design": "default" }`.
- `size`: 9 to 96 points.
- `weight`: `ultraLight`, `thin`, `light`, `regular`, `medium`, `semibold`, `bold`, `heavy`, `black`.
- `design`: `default`, `rounded`, `serif`, `monospaced`, `avenir`, `futura`, `condensed`, `didot`, `slab`, `typewriter`, `engraved`, `script`, `marker`, `chalk`.

Other fields: `tracking` in em, `lineLimit` integer, `align`: `leading`, `center`, `trailing`, `uppercase` boolean, `minimumScaleFactor` 0 to 1, `monospacedDigits` boolean.

```json
{ "type": "text", "value": "{{ daysUntil(\"2027-01-04\") }}",
  "font": { "size": 64, "weight": "regular" }, "color": "ink",
  "monospacedDigits": true, "lineLimit": 1 }
```

#### symbol

`name` is a lowercase SF Symbol name such as `sun.max.fill`, `moon.fill`, `bolt.fill`, `drop.fill`, `leaf.fill`, or one live name: `{{ weather.symbol }}`. The system prompt ends with the known symbols. `fontSize` follows the text size limits. Unknown names only warn.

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

An elliptical sun-path arc. `center` {x, y} and `radius` (required) are frame fractions (radii scale with frame width and height). The center may sit outside 0 to 1, but keep both endpoints inside the frame. `start`/`end` are degrees (0 east, clockwise, top 270; defaults 180/360); sweep positive, at most 360. `stroke` takes a color or gradient; `strokeWidth` in points (about 3 for a sun path). `marker` `{at, size, fill, halo, haloColor, rays, lift}`: `at` is a fraction or an expression such as `sun.progress`, seated on the curve; `size` and `halo` are fractions of frame height (sun about 0.07, halo at most twice the marker); `rays` draws short rays; `lift` (0 to 0.5) offsets outward above the stroke. Needs a numeric frame. Prefer it over a hand path plus offset symbol for sun paths.

```json
{ "type": "arc", "center": { "x": 0.5, "y": 0.95 }, "radius": 0.66,
  "start": 228, "end": 312,
  "stroke": { "kind": "linear", "stops": [{ "color": "#6FA8D8", "at": 0 }, { "color": "#F59A3C", "at": 1 }] },
  "strokeWidth": 3.5,
  "marker": { "at": "sun.progress", "size": 0.16, "fill": "accent", "rays": true, "lift": 0.05 },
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

`values` is an array expression such as `data.temps`, of numbers or `[time, value]` pairs. `style` is `bars` (default, from zero) or `line` (lowest to highest, for prices, weight, temperature). `highlightIndex` (number or expression) marks one. `gap` and `radius` shape the bars.

#### divider

`color` only. A hairline rule aligned to the stack axis.

#### button

Tapping writes `state.<stateKey>`. `action` is `increment`, `decrement`, `toggle`, or `set`. `stateKey` is required and matches `[A-Za-z][A-Za-z0-9_]*`. At least one of `label` (text with `{{ }}` interpolation) or `symbol` (SF Symbol name) is required. `amount` (default 1) only for `increment` and `decrement`; `value` (number, boolean, or string) required for `set` and only for `set`.

```json
{ "type": "button", "label": "+1", "symbol": "plus",
  "action": "increment", "stateKey": "glasses", "amount": 1 }
```

#### scene

A landscape with seating by construction. Coordinates are frame fractions (0 to 1); the node needs an explicit numeric `frame`. `sky` is a Fill painted first. `sun` `{x, y, r, color}` (r is a fraction of frame height). `ridges`: up to 6 `{color, points}` layers back to front; points are `[x, y]` pairs (2 to 12) smoothed into a landmass reaching the frame bottom. `water` `{y, color, reflectSun}`: a plane from y down, with a reflection smear under the sun when `reflectSun` is true. `subjects`: up to 8 seated figures (each grounded at `baseY`, so nothing floats): `boat` `{x, baseY, height, hull, sail}` (hull bottom at baseY, mast from hull centre; put baseY at the waterline), `plant` `{x, baseY, height, fruit, fruitColor, leafColor, stemColor}` (staked vine: stem, attached leaves, fruit hanging from the stem), `tree` `{x, baseY, height, canopy, trunk, fruit, fruitColor}` (grounded trunk, canopy with seated fruit), `mound` `{x, baseY, height, color, shade}` (shaded ground dome for beds), `lantern` `{x, baseY, height, color, post}` (grounded post, glowing head, the dusk focal point), `bush` `{x, baseY, height, canopy, shade, fruit, fruitColor}` (leafy cluster, fruit seated on the canopy; mass 2 to 3 on a mound for berry gardens), `vine` `{x, baseY, height, fruit, fruitColor, leafColor, stemColor, trellis}` (trellised tomato vine, fruit in clusters below the rails). Use `vine` or `bush` for tomatoes and berries, never a fruiting `tree` (canopy fruit reads as orchard apples), and keep at most one tree. Prefer one scene node over hand-stacked shapes for harbour, garden, coast, and sunset subjects.

## Common modifiers

Modifiers are flat optional fields on every node. Renderers apply them in this order: `if`, `padding`, `frame`, `offset`, `rotation`, `opacity`, `blur`, `background`, `overlay`, `cornerRadius`, `clip`.

| Modifier | Type |
|---|---|
| `padding` | number, or `{ top, leading, bottom, trailing, horizontal, vertical }`, each 0 to 64 |
| `frame` | `{ width, height, minWidth, maxWidth, minHeight, maxHeight, alignment }`. `maxWidth` and `maxHeight` may be `"infinity"`. |
| `offset` | `{ x, y }` in points |
| `rotation` | degrees, or an expression |
| `opacity` | 0 to 1 |
| `blur` | 0 to 24 points |
| `cornerRadius` | 0 to 60 |
| `clip` | boolean |
| `background` | color or gradient |
| `overlay` | one node |
| `if` | expression string; the node renders only when truthy |

Frame alignments: `leading`, `center`, `trailing`, `top`, `bottom`, `topLeading`, `topTrailing`, `bottomLeading`, `bottomTrailing`.

## Expressions

Expressions appear in `{{ }}` (text and button labels), `if`, `items`, `progress`, `values`, and a string `highlightIndex`, at most 200 characters each. Grammar: numbers, double-quoted strings, `true`, `false`, `null`, member access, numeric indexing, arithmetic, comparison, logic, ternary, and parentheses. No assignment, loops, function definitions, network, or regex.

### Functions

| Function | Meaning |
|---|---|
| `format(n, pattern)` | Patterns: `0`, `0.0`, `0.00`, `#,##0`, `#,##0.0`, `#,##0.00`. |
| `pad(n, width)` | Left pads the integer with zeros. `pad(7, 2)` is `07`. |
| `round(n)`, `floor(n)`, `ceil(n)` | Round to an integer. |
| `min(a, b)`, `max(a, b)`, `abs(n)`, `num(text)`, `sum(list)`, `min(list)`, `max(list)` | Helpers. Lists hold plain numbers, also as text: map `prices[][1]` for one column. |
| `sum(a, b, c)` | Adds up to 12 values. One that is still null counts as 0, so a total of counters is one short expression: `sum(state.r1, state.r2, state.r3)`. |
| `upper(s)`, `lower(s)` | Case conversion. |
| `len(v)` | Length of a string or array. |
| `reverse(list)` | For a chart of a newest-first source. |
| `count(array, field)` | Counts items whose `field` is truthy. |
| `count(list, sign, value)` | Counts the values of a plain list that compare true, with `"=="`, `"!="`, `"<"`, `"<="`, `">"` or `">="`: podiums are `count(web.finishes, "<=", 3)`. Add several of these for a total. Never compare item by item. |
| `dateFormat(date, pattern, zone)` | Formats a date or Unix time, in local time unless `zone` is given, such as `"Asia/Tokyo"`. |
| `daysUntil(isoDate)` | Calendar days to an ISO date, for "N days to go". |
| `minutesUntil(when)` | Minutes from now to a date, a Unix time or a clock time today such as `"18:03"`, negative once over, null when unknown. For every "time left": `{{ floor(minutesUntil(calendar.next.start) / 60) }}h {{ minutesUntil(calendar.next.start) % 60 }}m`. All-day events too. Tomorrow: add 1440. |
| `upcoming(array, field, skip?)` | The soonest item whose date `field` is not over, else null, for "next race" or "next holiday": `upcoming(web.s1, "date").name`. `skip` lists words of unwanted items in a mixed list: `"practice, qualifying, sprint"`. |
| `plural(n, singular, plural)` | Picks the word for the number. |

`dateFormat` patterns join `EEE`, `MMM`, `MMMM`, `d`, `HH`, `mm`, `h`, `a` with spaces, commas, colons, slashes, or dashes (such as `"h:mm a"` or `"EEE, MMM d"`).

Examples:

```text
{{ pad(date.hour, 2) }}:{{ pad(date.minute, 2) }}
{{ count(data.habits, "done") }} of {{ len(data.habits) }}
{{ weather.high > weather.temp ? "Warm" : "Cool" }}
```

Failure rule: unknown identifiers, member access on null, out-of-range indexes, and type errors evaluate to null (empty in text, falsy in `if`); the checker still reports them, so avoid them.

## Bindings

### date

`date.now` (date), `date.year`, `date.month` (1 to 12), `date.day`, `date.weekday` (1 is Sunday), `date.hour` (0 to 23), `date.minute`, `date.monthName`, `date.weekdayName`, `date.dayOfYear`, `date.isWeekend`.

### countdown

Requires `bindings.countdown.target`: `countdown.days`, `countdown.hours` (0 to 23), `countdown.minutes` (0 to 59), `countdown.totalHours`, `countdown.isPast`, `countdown.targetLabel` (`Jun 6, 2027`). Days alone need `daysUntil("<date>")`, words at 0 or less.

### sun

Requires `bindings.sun` `{lat, lon}` in degrees (lat -66 to 66, lon -180 to 180). Fields: `sun.sunrise`, `sun.sunset` (dates for the entry date and place), `sun.sunriseLabel`, `sun.sunsetLabel` (such as `7:58 PM`), `sun.isDay`, `sun.progress` (0 to 1 between sunrise and sunset), `sun.sunsetInMinutes`, `sun.sunriseInMinutes` (whole minutes, negative once past), `sun.dayLengthMinutes`. For a sunset headline compute the time left: `in {{ floor(sun.sunsetInMinutes / 60) }}h {{ sun.sunsetInMinutes % 60 }}m`. Computed sun values need no Sample tag.

### weather

Requires `bindings.weather` `{place, latitude, longitude, units}`, units `metric` or `imperial`. `followsLocation: true` plus `bindings.location` only if asked to follow the user. Fields: `weather.temp`, `weather.high`, `weather.low`, `weather.condition`, `weather.symbol`, `weather.place`, `weather.hourly` (the next 6 hours; items have only `hour`, `temp`, `symbol`). No rain chance, wind, humidity, UV or later day: show those only from `web.*`, never typed into `data`.

### health

Requires `bindings.health.metrics`: a non-empty list without duplicates, each item `steps`, `distance`, `sleep`, `heartRate`, `restingHeartRate`, `hrv`, `spo2`, `respiratoryRate`, `vo2Max`, `activeEnergy`, `basalEnergy`, `exerciseMinutes`, `standHours`, `weight`, `height`, `flightsClimbed`, `walkingSpeed`, `stepLength`, `bodyMassIndex`, `workouts`, `water`, `mindful`, or `rings`. Fields: `health.steps` (today), `health.distance` (meters today), `health.sleepMinutes` (last night), `health.sleepAverageMinutes` (last 7 nights with data), `health.sleepLabel`, `health.deepSleepMinutes`, `health.remSleepMinutes`, `health.coreSleepMinutes`, `health.awakeMinutes` (its stages), `health.heartRate` (latest today, bpm), `health.restingHeartRate` (latest, bpm), `health.hrv` (latest SDNN, milliseconds), `health.spo2` (latest fraction 0 to 1), `health.respiratoryRate` (latest, breaths per minute), `health.vo2Max` (latest, ml/kg/min), `health.activeEnergy` (kilocalories today), `health.basalEnergy` (kilocalories today), `health.exerciseMinutes` (minutes today), `health.standHours` (hours today), `health.weight` (latest, kilograms), `health.height` (latest, meters), `health.flightsClimbed` (today), `health.walkingSpeed` (latest, meters per second), `health.stepLength` (latest, meters), `health.bodyMassIndex` (latest), `health.latestWorkoutMinutesAgo` (minutes since the last workout ended; rides `workouts`, as do `health.latestWorkoutName`, `health.latestWorkoutMinutes` and `health.latestWorkoutEnergy`, kilocalories), `health.waterLiters` (liters today), `health.mindfulMinutes` (today), `health.moveGoal` (kilocalories), `health.exerciseGoal` (minutes), `health.standGoal` (hours) (today's ring goals; they ride `rings`; ring values need `activeEnergy`, `exerciseMinutes`, `standHours`). Only fields whose metric the binding asks for reach the context. `health.week.steps` holds 7 daily totals for `bars`, today last; also `distance`, `activeEnergy`, `exerciseMinutes`, `sleepMinutes`, `workouts` (how many), and `restingHeartRate` and `hrv` (only days with a reading: a line, no day letters). `health.lastWeek` is the 7 days before, without the last two and sleep. Letter under bar i: `data.days[(date.weekday + i) % 7]`, days starting Sunday. Missing data or denied permission removes the whole namespace: expressions read `null` and render empty. Never invent zeros or sample values, and never fake health values through `data`.

### calendar

Requires `bindings.calendar` (`calendarID`: `all` unless bound, `lookaheadDays`: 1 to 30). Fields: `calendar.events` (today's; items have `title`, `start`, `end`, `location`, `isAllDay`), `calendar.upcoming` (next `lookaheadDays` days counting today: 7 for a week), `calendar.next` (next event, or null fields; hide a "date · time" line with `if` when they are null), `calendar.todayCount`, `calendar.status` (`ok`, `notDetermined`, `denied`, `unavailable`), `calendar.hasAccess`. Branch on `hasAccess` or `status`: without access events are empty, counts 0; no snapshot reads `unavailable`. `calendar.*` without the binding errors. Starts read `item.isAllDay ? "All day" : dateFormat(item.start,"h:mm a")`.

### reminders

Requires `bindings.reminders` (`{}`). Fields: `reminders.openCount`, `reminders.dueTodayCount`, `reminders.overdueCount`, `reminders.dueToday`, `reminders.overdue` (items have `title`, `dueDate`), `reminders.status`, `reminders.hasAccess`. Read on-device; branch on `hasAccess` or `status` as with calendar. Without the binding it errors.

### location

Requires `bindings.location` (`{}`). Fields: `location.latitude`, `location.longitude` (degrees), `location.place` (reverse-geocoded city; absent when geocoding has no answer), `location.accuracyMeters`, `location.speedMetersPerSecond`, `location.altitudeMeters`, `location.courseDegrees` (each absent when the fix does not carry it), `location.timestamp`, `location.ageMinutes` (minutes since the fix, per entry). With it, `sun.*` follows the user (its coordinates: fallback). Not for named cities. Without permission the namespace is absent and expressions read `null`; without the binding `location.*` is a checker error. Never fake coordinates through `data`.

### contacts

Requires `bindings.contacts` (`contactIDs` plus `limit`, 1 to 50). Fields: `contacts.birthdays` (upcoming birthdays soonest first; items have `name`, `nextDate`, `turningAge` (null for year-less birthdays), `daysUntil`), `contacts.next` (the soonest birthday, or null fields), `contacts.status` (`ok`, `notDetermined`, `denied`, `unavailable`), `contacts.hasAccess`. An empty `contactIDs` means every upcoming birthday; otherwise only the picked contacts. Branch on `hasAccess` or `status`: without access the list is empty and `next` fields are null. Even with access, test `contacts.next.name != null`. `contacts.*` without the binding errors.

### photos

Requires `bindings.photos` (`mode`: `random`, `recent`, `onThisDay`, `favourite`). Fields: `photos.assetID` (the renderer substitutes it for the design's first image ref), `photos.mode`, `photos.takenAt` (creation date, absent when unknown), `photos.place` (city, absent when unknown). The app copies one library photo per refresh (random rotates; onThisDay matches month and day). Without the binding `photos.*` errors. Without access there is no snapshot and the namespace is absent.

### motion

Requires `bindings.motion` (`{}`). Fields: `motion.steps` (today), `motion.floorsAscended`, `motion.floorsDescended`, `motion.distanceMeters` (today), `motion.activity` (`walking`, `running`, `cycling`, `automotive`, `stationary`; absent when unclassified), `motion.isStationary`. Absent fields are null, never zero. Without the binding `motion.*` errors.

### focus

Requires `bindings.focus` (`{}`). Fields: `focus.isOn` (only when `ok`), `focus.status` (`ok`, `denied`, `unavailable`). Without the binding `focus.*` errors.

### music

Requires `bindings.music` (`mode`: `recent` or `heavyRotation`). Fields: `music.status` (`ok`, `denied`, `unavailable`), `music.items` (up to 10 of `title`, `artist`, `album`), `music.latest` (first item); both only when `ok`. A widget about one song shows its album cover: an `image` with `ref` `music-recent` (or `music-heavyRotation`), in a `zstack` over a `music.note` tile that shows when there is no cover. Without the binding `music.*` errors.

### home

Requires `bindings.home` (`{}`). Fields: `home.status` (`ok`, `denied`, `unavailable`); when `ok`: `home.name`, `home.items` (up to 12 `{name, room, kind, value}`; `kind` is `light`, `temperature`, `humidity`, `lock`, `door`, `outlet`, `other`), `home.lightsOn`, `home.temperature` (Celsius). Updated at app open.

### web

Requires `bindings.web`: `url` (public HTTPS JSON), `mappings` (alias to JSON path like `items[0].bid`, `s1.tasks`, `s1.rates[].USD` for `bars`), `refreshMinutes` (at least 15). A mapped array works with `foreach`. Bind only a URL the request or its live data section gives. With neither, show `--` for live public values, never a made-up number.

### feed

Requires `bindings.feed.mappings` (alias to JSON path, same grammar as web). Fields: `feed.<alias>` is the value a Shortcut (or the share sheet, under key `shared`) pushed on this device, resolved through the alias's path; values that are plain text arrive as strings, JSON pushes arrive as objects. A design reads `feed.*` like `web.*` but nothing is fetched: the app only reloads after a push. The Update Sill Widget Shortcuts action pushes silently. Unknown aliases error; without the binding `feed.*` errors.

### battery

Needs no binding and no permission. Fields: `battery.level` (fraction 0 to 1, absent when UIKit reports unknown), `battery.isCharging`, `battery.state` (`charging`, `full`, `unplugged`, `unknown`). It updates on app refresh. Absent until the first read.

### data

Read design constants: `data.trip`, `data.habits[0].name`, `data.temps`. Inside a `foreach`, use `item.field` and `index`.

### state

`state.<key>` is the value buttons wrote for this saved design, shared by every placed widget. A key ending in `Today` empties at local midnight. `state.<key>ChangedAt` dates the last write. An untapped key is `null` and renders empty; guard it: `{{ state.glasses == null ? 0 : state.glasses }}` (arithmetic on `null` stays `null`).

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

Errors include unknown fields, missing required fields, wrong types, bad enum values, unknown palette names, text under 9 or over 96 points, too many nodes or children, bad expressions, `countdown.*`, `sun.*`, `health.*`, `web.*`, `calendar.*`, `reminders.*`, `location.*`, `contacts.*`, `photos.*`, `motion.*`, or `feed.*` without its binding, a `foreach` over a non-array, and depth over 12.

Warnings include low text contrast, estimated text overflow, a shape with no fill or stroke, an unknown SF Symbol, and a gradient whose stops differ widely. Aim to avoid warnings too.

## Design data example

`data` holds constants such as `"trip": "Kyoto"`, a `habits` array of objects, and a `temps` array of numbers. A `foreach` over `data.habits` may read `item.name` and `item.done`; over `data.temps`, `item` is a number.
