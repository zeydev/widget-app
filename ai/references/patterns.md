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
translation, never a fake photo. The subject's dominant colour becomes the
full-bleed ground (palette `ground`), or a large quiet shape field in that
colour at one edge, with one caption lockup in the quiet corner (ink or
onAccent-weight text, name over date/count). Do not stack fake photo
elements (multiple discs, frames, overlays) to imitate a photograph.
Sources: photos-memories/ref1 (Locket), photos-memories/ref2, photos-memories/ref3,
countdowns-events/ref2 (Days), travel-trips-maps/ref2 (Days Until),
social-media/ref1, style-photo-editorial/ref1-3, pets-plants-garden/ref1.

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
  oversized number plus sentence, see family 2 for sentence), car-ev/ref2
  (one hero number, one thin bar, two lines, nothing else), social-media/ref3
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
  (one-word verdict "Good" plus one progress bar), spirituality-inspiration/ref1
  (now/next card plus done-count ring plus relative countdown),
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
  on time, picked today), never glyph alone.
- Sources: calendars-dates/ref3 (counted overflow "1 more event" instead of
  cutting a row), lists-shopping/ref2 (solid header band, full-size rows,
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
  into the large agenda), countdowns-events/ref2 (same lockup at medium,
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
  weekly bars), finance-budget/ref1 (pace-vs-plan line plus status pill).
- Anti-pattern: progress shown only as ticks/rings with no readable count
  text; a ring, bars, and ticks all together; a tick row one item per
  line; a fill whose proportion contradicts the printed count.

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
- Sources: style-photo-editorial/ref2 (one short data overlay in the
  quietest part, never over the subject), travel-trips-maps/ref2 (countdown
  sentence in the calm sky area using the photo translation rule when no
  image exists), astronomy-sun-moon/ref1 (sun arc with position marker as
  the whole small widget), pets-plants-garden/ref2-3 (one scene, status as
  one small line inside or beside it), aesthetic-homescreens/ref3 (photo
  hero, everything else recedes).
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

## Category to family index

| Family | Reference categories that feed it |
|---|---|
| 1 Hero numeral | style-typography-heavy, weather, car-ev, apple-system-widgets, clocks-timers, battery-device-status, social-media, health-sleep-mindfulness |
| 2 Hero + voice | weather, fitness-activity, spirituality-inspiration, education-study, astronomy-sun-moon, habits-productivity |
| 3 State rows + overflow | calendars-dates, lists-shopping, food-recipes, interactive-widgets, countdowns-events, transit-commute, reading-books-news, email-messages, habits-productivity |
| 4 Size ladder | education-study, email-messages, transit-commute, health-sleep-mindfulness, calendars-dates, countdowns-events, travel-trips-maps |
| 5 Progress fill | countdowns-events, style-analog-handmade, health-sleep-mindfulness, habits-productivity, gaming, focus-pomodoro, finance-budget, fitness-activity |
| 6 Scene at edge | astronomy-sun-moon, travel-trips-maps, pets-plants-garden, style-photo-editorial, aesthetic-homescreens, weather |
| 7 Dashboard columns | style-data-dashboards, transit-commute, battery-device-status, finance-budget, clocks-timers, sports, smart-home |
| 8 Lock-screen quiet | lock-screen, smart-home, standby, notes-journaling, habits-productivity, style-dark-minimal, focus-pomodoro |
