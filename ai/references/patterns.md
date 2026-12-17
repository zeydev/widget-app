# Sill reference patterns

Distilled 2026-12-13 from the 123 verified reference screenshots in
`out/widget-references/` (41 categories x 3, index in
`out/widget-references/INDEX.md`, mirrored on DOOP canvas
" Sill - Widget references " ksSVdMUv-i). Each category notes.md ends with a
"Borrow" line; this catalog groups those Borrow lines into the families the
generator can actually execute in the Sill DSL (text, symbols, shapes,
paths, gradients, rings, bars; no images, no shadows, no glass).

Rule for the generator: exactly one pattern per widget, chosen from the
subject. Decoration is the pattern's one signature, never a second pattern
stacked on top. If a design needs two families to feel finished, pick the
family the subject belongs to and demote the other to metadata.

Photo translation rule: photo-heavy references (Locket, Days Until,
Widgetsmith Photos, Days, Google Photos Memories) get a tinted-field
translation, never a fake photo. The tinted dominant-colour ground is a
Sill DSL invention, not a Borrow claim: the sources prescribe a real
full-bleed photo. What the sources do support is one quiet caption and no
competing chrome. Caption placement varies by source: title plus date as
two quiet lines in one corner (photos-memories/ref3), a tiny name-or-date
overlay (photos-memories/ref1, Locket), a duration-over-name lockup at the
bottom (countdowns-events/ref2, Days), one countdown sentence in the
calmest area (travel-trips-maps/ref2, Days Until), or the label kept
outside/under the image (style-photo-editorial/ref1, pets-plants-garden/ref1).
Sill's canonical translation picks one of those forms, usually a caption
lockup in the quiet corner of a tinted field (name over date/count), and
never stacks fake photo furniture (multiple discs, frames, overlays) to
imitate a photograph. One source, photos-memories/ref2, does offer an
inset frame for a real photo; that option has no DSL equivalent and is
not translated.

## 1. Hero numeral, type as the widget

- When: the subject has one answer number (temperature, countdown, steps,
  streak, time, UV, battery, price, score) or one answer word (date,
  word of the day).
- DSL recipe: root ground is a flat tint or strong accent field. One text
  node at 48-88pt (small hero 48-80, medium 52-80, large 64-88) owns the
  tile; a tiny caps label (10-12pt, semibold, tracking) above it names the
  place or measure. At most one metadata line below. No chart, no ring,
  no scene unless the number itself is the chart. Donate all empty space
  around the hero; do not fill it.
- Sources: style-typography-heavy/ref1 (single number/word fills width,
  tiny caps above), style-typography-heavy/ref3 (date/countdown: label
  over enormous number, no icon, no border), weather/ref1 (CARROT small:
  oversized number plus sentence, see family 2 for sentence), social-media/ref3
  (hero number, rest demoted to a right column), apple-system-widgets/ref2
  (one oversized numeral, one small status glyph), health-sleep-mindfulness/ref2
  (hero number first, everything else supporting text).
- Anti-pattern: hero number shrunk into a corner under a full header with
  a void in the middle; a row of tiny stats competing with the hero;
  hero plus ring plus bars plus scene all at once.

## 2. Hero plus one voice sentence

- When: a single number or fact benefits from one plain-language sentence
  that interprets it (weather, streak verdict, sleep, focus, sunrise
  quality, planting/watering state).
- DSL recipe: hero numeral or word as in family 1, plus exactly one short
  sentence (at most about 6 words, 13-16pt) directly under it, in muted or
  regular ink. The sentence carries state words (picked, done, good,
  clear, left) and scope words (today, this week). Nothing else editorial.
  If there is no hero number, the sentence itself is the hero at 20-28pt
  with a one-line attribution in the footer.
- Sources: weather/ref1 (CARROT personality line under 72 degrees),
  style-typography-heavy/ref2 (hero number plus one short voice sentence,
  secondary values muted in same column), fitness-activity/ref3 (verdict-
  first sentence backed by a simple visual scale), astronomy-sun-moon/ref2
  (one-word verdict "Good" only; its progress bar belongs to family 5),
  education-study/ref3 (one mantra line in a deep-tone fill).
- Anti-pattern: two sentences, a sentence that repeats the hero verbatim,
  a voice line that drops the state verb or scope word to save width, or a
  hero with no sentence when the prompt asks what the number means.

## 3. State-first rows plus counted overflow

- When: a list, agenda, checklist, forecast, departure board, reading
  queue, or habit set where each row is name plus state.
- DSL recipe: small tracked header; rows are `foreach` over data with a
  fixed row template (state glyph or left rule, name in its own text node,
  right-aligned amount/time/state word in fixed-width columns). Show fewer
  rows than the data holds and close with a counted overflow line in every
  size ("N more", "4 more this week", "9 more") computed from the data,
  never an ellipsis on a row name. State is words plus glyph (done/later,
  on time, picked today), never glyph alone. One alternative row encoding
  is allowed instead of glyph-plus-word state: whole-row tinting as the
  category code, or whole-row inversion for completion (lists-shopping/ref1,
  lists-shopping/ref3). Pick one encoding per widget.
- Sources: calendars-dates/ref3 (counted overflow "1 more event" instead of
  cutting a row), lists-shopping/ref1-3 (whole-row tint, header band plus
  counted overflow, whole-row completion inversion), lists-shopping/ref2 (solid header band, full-size rows,
  "N more" overflow), food-recipes/ref1 (Paprika: header band, full-size
  checklist rows, "9 more..."), interactive-widgets/ref1 (checkbox rows,
  urgency ring, "N more later"), countdowns-events/ref1 (name left,
  days-left column right), transit-commute/ref3 (fixed columns time,
  destination, platform, status), weather/ref2 (day rows with chips),
  reading-books-news/ref1 (source and read time on the row itself).
- Anti-pattern: ellipsised row names, hidden overflow (showing first 3 of
  8 with no count), shrinking type to fit every row, state shown only by
  colour or a dot with no word, rows that drop the qualifier word at small.

## 4. Size ladder

- When: a design is requested at more than one size, or a subject naturally
  has a one-thing version and a many-things version.
- DSL recipe: one idea, composed per size. Small: one thing only (the hero,
  the next item, the question without its answer). Medium: hero plus the
  top supporting block or the first rows plus counted overflow. Large:
  hero, the fuller list/chart, and the footer. The same palette, accent,
  and header words recur; layouts are separate root nodes and never a
  stretched copy. A fact that is the subject (event name, measure name,
  scope words) must appear at every size, even if the small layout drops
  the rows.
- Sources: education-study/ref1 (term only at small, term plus gloss at
  medium, gloss shrinks instead of truncating), email-messages/ref1
  (count widget, then preview widget, no repeats), transit-commute/ref1
  (small action, wide current trip, large departure board),
  health-sleep-mindfulness/ref3 (glyph only, total plus remaining, total
  plus remaining plus actions), calendars-dates/ref2-3 (week strip grows
  into the large agenda), pets-plants-garden/ref2 (each size gets its own
  scene, portrait at small and landscape at wide, status as one line),
  countdowns-events/ref2 (same lockup at medium,
  small, and Lock Screen without a photo).
- Anti-pattern: medium or large that is the small layout centred in a
  bigger frame; a size that drops the subject name, state verb, or scope
  words; per-size palette changes.

## 5. Progress as physical fill, rings, bars, or ticks

- When: the subject is progress toward a goal, elapsed versus remaining
  time, a streak, hydration, budget pace, or a cycle count.
- DSL recipe: pick exactly one encoding and pair it with the count in
  text in every size. Encodings: a `ring` with the count as its overlay
  or beside it; `bars` with per-item amount and name labels in fixed
  cells at the bar pitch; a tick/dot `foreach` inside one `hstack` whose
  filled count matches the text count; a physical fill (one shape or path
  whose filled proportion is the progress) for water, day, or season.
  The encoding must earn its width: if ticks divide the tile width below
  about 5pt per tick at small, use one bar beside the count instead.
- Sources: countdowns-events/ref3 (dot strip or ring from start to event,
  number stays primary), style-analog-handmade/ref1 (Waterllama: progress
  as a physical fill of one friendly shape), health-sleep-mindfulness/ref1
  (glass/moon/ring fill changes by category), habits-productivity/ref1
  (ring, week bars, dot calendar, streak number as alternate glances),
  gaming/ref3 (seven-dot streak row), focus-pomodoro/ref3 (session dots
  under the time), fitness-activity/ref1 (target line over segmented
  weekly bars), finance-budget/ref1 (pace-vs-plan line plus status pill),
  car-ev/ref2 (one hero number, one thin progress bar, two lines, nothing
  else), astronomy-sun-moon/ref2 (one-word verdict plus a single progress
  bar), language-learning/ref1 (state-driven widget where the done state
  goes quiet and pale instead of a filled ring).
- Anti-pattern: progress shown only as ticks/rings with no readable count
  text; a ring, bars, and ticks all together; a tick row one item per
  line; a fill whose proportion contradicts the printed count. Exception
  from language-learning/ref1: a done state may go quiet and pale with the
  state in words instead of a celebratory filled ring, when the subject
  is a streak that should not nag.

## 6. Scene at the edge, clear of text

- When: the subject is a place, landscape, sky, season, or mood (sunset,
  harbour, garden, travel destination) and a scene carries identity.
- DSL recipe: text block first (header, hero, footer), then one scene
  strip anchored to one edge (usually the bottom) inside a hard budget:
  at most about a quarter of tile height at medium/large, about 30pt at
  small, crest at least 8pt below the lowest glyph bottoms. One scene
  grammar: gradient sky (at least three stops, warm stop near the horizon),
  three or four staggered ridge/wave planes built back to front with
  smooth quad/curve segments, one focal element at a power point (verified
  symbol preferred) and one darkest foreground occluder cropped by an edge.
  Text renders after decoration in a zstack or above the strip so nothing
  sits on a band.
- Sources (fragmentary support only): style-photo-editorial/ref2 (one
  short data overlay in the quietest part, never over the subject),
  travel-trips-maps/ref2 (one countdown sentence in the calmest area of a
  full-bleed photo; via the photo translation rule when no image exists),
  astronomy-sun-moon/ref1 (a single arc line with a position marker as the
  whole small widget), pets-plants-garden/ref3 (one scene at two sizes
  with a corner status pill). Honesty note: no Borrow line supports this
  family's strip geometry (quarter-height budget, three-stop gradient sky,
  staggered planes, power-point focal element, darkest occluder). That
  grammar is Sill's own established scene grammar from the earlier QA loop
  (see the Scenes rules in ai/prompts/system.md), kept here because it is
  the only scene form that renders cleanly at widget size; the references
  support only its fragments: quiet text placement, a calm-area sentence,
  a focal arc, and one scene reused across sizes.
- Anti-pattern: stacked full-width stripes with no gradient sky and no
  overlap between planes; a dome or wave crossing any text line; a scene
  panel that floats with empty field below it; primitive-object clip art
  pasted on bands; text legible only because it renders on top.

## 7. Dashboard columns plus glyph micro-history

- When: a medium or large tile must answer several related questions
  (totals by category, a week of values, device status, budget split,
  world clocks, departure board).
- DSL recipe: fixed-width columns that never drift. A hero total or first
  column owns the left field; supporting columns carry label plus amount
  at the bar pitch, or a one-line glyph micro-history (one-letter day
  headers with done/missed/partial glyphs, mini bars, or dot rows) under
  the hero when height is scarce. Amounts right-align in one column with
  a frame that ends inside the right padding. Three metrics maximum at
  medium; large adds rows, not more columns.
- Sources: style-data-dashboards/ref1 (fixed trailing columns for the two
  most-scanned numbers, one accent for the third), style-data-dashboards/ref2
  (one-letter day header plus status glyphs as micro-history under a hero),
  style-data-dashboards/ref3 (labelled-endpoint range bar, numbers at the
  bar ends), transit-commute/ref3 (fixed time/destination/platform/status
  columns), battery-device-status/ref2 (percentage paired with absolute
  amount free), finance-budget/ref3 (headline number plus comparison
  column and second time horizon), clocks-timers/ref2 (one tiny analog
  face per city plus signed offset).
- Anti-pattern: drifting amount columns, a separate labels row squeezed
  under first bars, chart labels truncated by cell width, a dashboard with
  no hero (every column the same weight), more metrics than the size can
  hold at readable type.

## 8. Quiet lock-screen minimalism

- When: the subject is a glance-and-go fact or intention (next up, one
  question, one word, one line, one state) and the small tile should feel
  like system furniture.
- DSL recipe: no card chrome of its own. Ground is transparent-feeling
  (flat dark or pale tint with no inner card), one glyph or one short line
  carries everything: name plus state ("Off", "Locked", "21.5 deg"), or a
  single sentence in regular type, or hero plus one footer line. The
  state word leads; the subject name follows; room or scope is tiny caps
  last. Decorative elements are limited to the subject glyph at one edge.
- Sources: lock-screen/ref1 (no background, white glyph plus one number),
  lock-screen/ref2 (inline single short line, no glyph at all),
  lock-screen/ref3 (glyph inside a tinted disc, no labels), smart-home/ref3
  (state first, then name, then room in tiny caps), habits-productivity/ref3
  (next up only: relative time plus the single next milestone),
  notes-journaling/ref1 (the prompt is the entire widget), standby/ref3
  (hierarchy by warmth: time large, date one step down, conditions smallest).
- Anti-pattern: a lock-screen-small tile with a header, hero, chart, and
  footer (four zones at small), a card inside the tile, a glyph with no
  word when the subject needs naming, or colour spent on decoration
  instead of state.

## Cross-family elements

Small elements that attach to any family. They are not patterns on their
own and never outrank the chosen family's hero.

- Status pill, separate from the metric, placed where it applies. Battery
  state pills sit directly above the percentage (battery-device-status/ref1);
  a weather alert pill sits on the timeline at its start time, not in a
  banner above the data (weather/ref3); one next-action line carries a
  coloured pill for the key fact, such as a gate (travel-trips-maps/ref1).
  In the DSL a pill is a filled capsule shape with one short text word,
  contrast-checked against its fill.
- Freshness stamp. Live-subject widgets print when the data was updated
  inside the tile (car-ev/ref1: always print the last-updated time;
  social-media/ref3: an "Xm ago" label so live stats never look like stale
  screenshots). Footer position, muted small type.
- Zero counts stay visible. Per-category counts keep empty groups at zero
  under a plain-language total instead of hiding them (email-messages/ref3: "8 new messages" with zero counts kept).
- State-driven re-skin. Morning, at-risk, and done states can change
  ground, copy, and artwork together, and the done state goes quiet and
  pale instead of showing a filled ring (language-learning/ref1). In the
  DSL this means the palette and copy differ by state (`if` variants), not
  a louder progress encoding.
- Multi-day span bar. A multi-day event is one continuous bar across a
  week strip instead of repeated per-day chips (kids-family/ref1).
- Accent-spending discipline. One accent colour is spent on exactly one
  element (apple-system-widgets/ref3: the moving hand), or only as a thin
  left rule plus a time label, never filling the row or colouring the title
  (style-dark-minimal/ref2). Shape alone (a filled pill, a bold numeral)
  can carry today/emphasis with no extra colour (calendars-dates/ref1).
- Deliberate override. style-dark-minimal/ref1 endorses letting cut text
  signal overflow for tiny lock-screen lists. Sill overrides this: counted
  overflow (family 3) wins, because cropped names failed rendered review
  repeatedly in the earlier QA loop. The reference is noted here so the
  choice is conscious, not an oversight.

## Language gaps (Phase 2 audit)

Default is translation into existing DSL (tinted fields, shapes, paths,
rings, bars, gradients, symbols). Anything below marked deferred needs
Swift/Packages or asset-catalog work and is not attempted in this loop
without owner approval.

| Reference capability | DSL today | Decision |
|---|---|---|
| Full-bleed photos, artwork, friend pictures | `image` accepts `ref` (checker-validated format only, store existence checked at save time) but rejects every `asset` because `KNOWN_ASSETS` is empty; generator docs ban `image` outright | Translate to tinted field plus one caption (see photo rule above). A future photo path would use `ref` plus a resolver, not the bundled asset catalog; deferred either way. |
| Tappable rows, check circles, play/pause pills, toggles | Static JSON designs; no actions, no WidgetKit intents in the language | Deferred. State is shown in words and glyphs only. Interactive widgets need Packages/Widget work. |
| Maps with a sun path or route drawn on streets | Paths in unit coordinates only; no map tiles | Translate to one route/arc line with endpoint codes and times. |
| Live sun position on an arc, moon illumination fraction | No sun/moon bindings; weather is fixed sample data. `date.hour` plus `if` can select among a few pre-authored markers, and `ring.progress` is an expression | Translate to a static arc with a marker shape (hour-bucketed ifs at most), or the `moon.fill` symbol plus its name. True elevation/azimuth: deferred. |
| Analog clock faces with moving hands | Hands cannot bind to time at all: path coordinates, rotation, offset, and frame are static numeric literals, and expressions exist only in text, `if`, `items`, `ring.progress`, `bars.values`, and string `highlightIndex` | Translate to digital hero time plus tick marks, or one static tick face. Duplicating static hands behind `if` is impractical at minute resolution under the 120-node cap. |
| Shadows, glass, materials, wallpaper tint sampling | No shadow or material fields; the look rule bans glass and shadows. `blur` 0-24 is a legal modifier but reads as glass, so the generator is told not to use it | Keep excluded. Lock Screen tinting is the system renderer's job, not the design's. |
| Scrollable or paged lists, flip-card study sessions | `foreach` caps at 20 items per loop, one static layout per size | Translate to counted overflow rows (family 3) and the size ladder (family 4). |
| Chart axes, legends, gridlines, line/area series | `bars` is one values array, one colour, one optional highlight; no axis, legend, line, area, or per-point colour fields. A static path polyline is capped at 32 commands | Translate to labelled endpoints and per-bar amount/name cells (family 7). |
| Audio waveform scrubbing | Approximated by `bars` (see the now-playing example); no live playback binding, only static `data` | Translate; no extension needed unless evals show a concrete failure. |
| Live data and refresh (weather, transit, battery, health, media) | Only `date` and optional `countdown` are dynamic; weather is a fixed Lisbon sample and everything else is frozen `data` captured at generation. No calendar, health, battery, transit, media, or location bindings, and no timeline/reload field | Designs in these subjects silently go stale; this is the largest gap. Deferred: needs new bindings plus a refresh contract in Packages. Until then, keep dated or timed data honest in text (sample labels, updated-at lines). |
| Runtime-bound geometry and styling | Expressions cannot reach path coordinates, rotation, offset, frame, symbol names, colours, or font sizes; per-item variation needs duplicated nodes behind `if`, capped at 120 nodes. No animation fields | Any future binding (sun position, clock hands) also needs expression-capable geometry. Deferred as a language extension; requires eval evidence first. |
| Accessory (Lock Screen) layout kinds | Layout keys are only `small`, `medium`, `large` on fixed home-screen canvases; no inline, circular, or rectangular accessory compositions | Family 8 is emulated on the small home canvas. True accessory layouts: deferred, needs a CONTRACT change. |

No DSL extension is made on speculation. An extension requires eval
evidence from the reference batch (a repeated blind-reviewer failure that
translation cannot fix), recorded per cycle in evals/runs/.

## Category to family index

| Family | Reference categories that feed it |
|---|---|
| 1 Hero numeral | style-typography-heavy, weather, apple-system-widgets, social-media, health-sleep-mindfulness |
| 2 Hero + voice | weather, fitness-activity, education-study, astronomy-sun-moon (verdict word) |
| 3 State rows + overflow | calendars-dates, lists-shopping, food-recipes, interactive-widgets, countdowns-events, transit-commute, weather, reading-books-news |
| 4 Size ladder | education-study, email-messages, transit-commute, health-sleep-mindfulness, calendars-dates, countdowns-events, pets-plants-garden |
| 5 Progress fill | countdowns-events, style-analog-handmade, health-sleep-mindfulness, habits-productivity, gaming, focus-pomodoro, fitness-activity, finance-budget, car-ev, astronomy-sun-moon, language-learning |
| 6 Scene at edge | style-photo-editorial, travel-trips-maps, astronomy-sun-moon, pets-plants-garden (fragmentary support; strip grammar is Sill's own, see family 6) |
| 7 Dashboard columns | style-data-dashboards, transit-commute, battery-device-status, finance-budget, clocks-timers |
| 8 Lock-screen quiet | lock-screen, smart-home, habits-productivity, notes-journaling, standby |
| Photo rule | photos-memories, countdowns-events (Days), travel-trips-maps (Days Until), social-media, style-photo-editorial, pets-plants-garden |
| Cross-family elements | battery-device-status, weather, travel-trips-maps, car-ev, social-media, email-messages, language-learning, kids-family, apple-system-widgets, style-dark-minimal, calendars-dates |
