# Widget studies and chat system

The page needed a product, not a promise. The studies give the waitlist something to look at, and the studio chat gives it something to do. Both use the same widget renderer, so a study and a chat build are the same object at different moments.

## What ships

Ten widget types, each rendered live in HTML and CSS:

| Type | Default title | Default size | Default theme | Chat prompt |
|---|---|---|---|---|
| Weather | Lisbon weather | Medium | Cool | a quiet weather tile for Lisbon |
| Countdown | Kyoto countdown | Small | Dark | a countdown to Kyoto, nothing else |
| Habits | Five quiet things | Medium | Sage | five quiet habits, one tile |
| Quote | One line | Small | Cobalt | one line I want to read every day |
| Week | This week | Large | White | my week, only the essentials |
| Light | Lisbon light | Medium | Sky | the light in Lisbon, at 7pm |
| Moon | Moon tonight | Small | Night | the moon, without the app |
| Focus | Focus timer | Small | White | a focus timer that leaves me alone |
| Playing | Now playing | Medium | White | what is playing, and nothing more |
| Steps | Today's steps | Small | Mist | how far I walked today |

There is an eleventh renderer, Note, used when a prompt is not a known widget type. It turns the line into a note tile instead of failing.

## Visual references

The widget look came from the category and from Home Screen inspiration, not from one app.

- **Bobble, "30 Aesthetic Widget Ideas for iOS 26."** The best examples compose small and medium widgets as pairs, and let the wallpaper carry the color. Take: each widget is a complete composition, not a card floating in a grid. Leave: pastel and cute as the default register.
- **Dribbble, clock widget search.** The strongest clock widgets use one oversized numeral or one strong silhouette. Take: the countdown makes the number the tile. Leave: skeuomorphic clock faces and drop shadows.
- **MacSparky, "My Super Boring (and Super Useful) iPhone Home Screen."** Widgetsmith used as a utility surface, with a Latin line as the only decoration. Take: a widget should answer one question at a glance. Leave: dense launcher grids and dozens of icons.
- **WidgetAI, Facet, Glance, Tilekit, and the rest of the category audit.** The quality bar for a small surface. Take: one idea per tile, generous type, a real preview. Leave: tilted phones, fake screenshots, and purple glow.

The study set deliberately mixes utility widgets (weather, week, steps, focus) with mood widgets (quote, light, moon, playing). A set of ten utility tiles would look like a settings screen. A set of ten mood tiles would not prove the product.

## Why this set

The set covers the range a Home Screen actually has:

- **A glance:** weather, steps.
- **A deadline:** countdown, week.
- **A practice:** habits, focus.
- **A mood:** light, moon, quote.
- **A companion:** now playing.

No two widgets use the same composition. The weather is a number and a forecast strip. The countdown is one number and a line. The week is a calendar. The light is a scene. The moon is an object. The focus is a ring. The playing is a cover and a title. The quote is type. The habits are a list. The steps are a number and bars.

That range is the point. A set of ten identical cards would not prove the product.

## Sizes

| Size | Label | Shape | Base type | Padding | Radius |
|---|---|---|---|---|---|
| Small | 2×2 | 1:1 | 6cqw | 8.4cqw | 9cqw, clamped |
| Medium | 4×2 | 2.14:1 | 3.65cqw | 5.4cqw | 6.4cqw, clamped |
| Large | 4×4 | 0.955:1 | 3.5cqw | 5.4cqw | 6.4cqw, clamped |

- A widget frame is a container query context. Type, padding, and radius are in `cqw`, so a widget stays proportional at 210px and at 430px.
- The frame class sets `--fs`, `--pad`, and `--rad`. The widget body sets `font-size: calc(var(--fs) * var(--tscale))`. Children use `em`, so a type refinement scales the whole composition.
- `--tscale` ranges from 0.86 to 1.2. `--rscale` ranges from 0.7 to 1.3.
- Radius is clamped to 16 to 40px so the widget never turns into a pill.
- The medium widget is not just the small widget stretched. Weather hides the forecast strip at small, the week hides the day row at small, and the playing widget becomes a full-bleed cover at small.

## Themes

| Theme | Ground | Ink | Use |
|---|---|---|---|
| Cool | Pale blue gradient | Near black | Weather |
| Warm | Clay gradient | Dark brown | Weather after "warmer" |
| Dark | Near black | White | Countdown |
| Sage | Pale green gradient | Near black | Habits |
| Cobalt | Brand cobalt | White | Quote |
| Night | Deep navy radial | Off white | Moon |
| Mist | Cool gray | Near black | Steps |
| Paper | Warm white | Near black | Note |
| White | White with hairline | Near black | Week, focus, playing |

Each widget type has a supported theme list. "Warmer" resolves to warm, then paper, then the default. "Darker" resolves only if the type supports dark. The moon stays night on purpose; a warm moon is not a better moon.

Theme changes are rendered as a new build card, not an in-place color tween. This keeps the chat history readable and shows the change as a product action.

## Layout rules

- Three zones: a small top row, one hero element, a bottom row. If a widget needs a fourth zone, it earns it with an actual data set, not decoration.
- The header is 0.78em uppercase with 0.13em tracking. It names the place, the day, or the state.
- The hero is the number, the scene, the quote, or the ring. Only one element gets to be the hero.
- The footer is metadata: high and low, a date, a count, a track time. It never repeats the hero.
- One accent per widget. Weather uses the sun, countdown uses clay, habits use ink, quote uses white on cobalt, week uses three event bars, focus uses cobalt, steps use cobalt for today.
- No nested cards. No glass. No shadows inside the widget except the moon's inset shadow and the widget's own elevation in chat.
- Sample data is specific and plausible. Lisbon is 21 and clear. Kyoto is 12 days away. The week has three events and two free evenings. It is not random lorem ipsum.

## Chat model

The studio is a chat with the widget inline. It parses the prompt locally, with no model call. That is deliberate for a landing page: the demo must work offline and load in one file.

### Build

1. Detect the type from nouns and verbs in the prompt.
2. Pull the place, title, size, theme, and any quoted line.
3. Merge with the type defaults.
4. Add a user bubble, a typing row, an assistant line, and a build card.
5. Animate the widget sweep and the three-zone stagger.
6. Offer three follow-up chips.

### Refine

A refinement applies to the newest widget when the prompt does not name a different type. Supported changes:

- Surface: warmer, cooler, darker, lighter.
- Type: 10% larger or smaller.
- Corners: rounder or sharper.
- Size: small, medium, large.
- Weather: add or hide the high, add or remove rain.
- Quote: another line.
- Countdown: one more or one fewer day.
- Light: sunrise or sunset.
- Habits: add a habit or check the next one.

A refinement adds a new card with an "Updated" state. It does not mutate the old card. The old card stays as history, which is how a chat should behave.

### Size switching

Every build card has S, M, L. The switch re-renders the widget at the new frame and keeps the same spec. If the card belongs to the newest widget, it becomes the target for the next refinement.

### Add to Home Screen

The button becomes "Added" and disables. This is a product state for the demo, not a real install. The page never claims the widget was installed.

## Build animation

- Card: 320ms rise and fade.
- Sweep: 900ms diagonal highlight, transform only.
- Content: 60ms stagger across the three zones.
- State label: "Building" for 950ms, then the size label. A refinement card says "Updated" for 2.2s.
- Reduced motion: no sweep, no stagger, no typing; the final state appears immediately.

## Chat copy

- The greeting is one sentence, not a paragraph: "Tell me what you want on your Home Screen. A sentence is enough."
- Build lines name the size and the one thing the widget does. They do not list features.
- Follow-ups offer two concrete next moves, not "What else can I do?".
- Refinement replies say what changed and what stayed: "Warmer. Same layout, just a softer surface."
- The fallback is honest: "I can change the surface, the type size, the corners, or the size."

## Content rules

- The studies are examples, not user claims. No ratings, testimonials, download counts, or "featured in".
- The widgets are live renders, not screenshots. Do not call them screenshots.
- Prompt captions are straight quotes.
- Sentence case. No em dashes.
- No fake scarcity. The waitlist is the only ask.
- No invented data source claims. Weather, steps, music, and calendar content are illustrative.

## Accessibility

- Each widget render is `aria-hidden="true"`. The chat text and the card label carry the meaning.
- The size switch uses `aria-pressed` and a group label.
- Each study is a static contact-sheet card. There is no picker action and no filter chrome.
- The composer has a screen-reader label and a polite status region for user actions.
- Reduced motion skips the intro and the build animation.
- Focus rings are never removed.

## Adding a widget

1. Add a `defaultSpec(type)` branch with the fields the renderer needs.
2. Add a `RENDER[type]` function that returns `widgetFrame(spec, inner)`.
3. Add the CSS block for the widget's zones and its size variants.
4. Add the type to `THEMES` with its supported surfaces.
5. Add detection terms to `detectType`.
6. Add the build line, follow-up, widget title, and suggestion set.
7. Add a `LIBRARY` entry with a prompt and spec.
8. Add a case to `specFromPrompt` if the prompt carries a place, title, or quoted line.
9. Test all three sizes in the QA grid and at 390px.
10. Check the chat build, one refinement, and one size change.

## QA checklist

- All ten widgets render at 320px and 390px with no clipping.
- No horizontal overflow at 360, 390, 768, 1024, 1440.
- The studies show ten cards with captions and size labels.
- A prompt builds a card; a refinement adds a second card.
- The size switch changes the frame and the widget layout.
- The add button reaches "Added" and disables.
- The intro ends with two cards and one warm surface.
- Replay restarts the intro; New clears it.
- Reduced motion skips the intro and shows a built widget.
- No console errors.
- The waitlist success and error states still work.

## Known limits

- The demo parser is local and intentionally small. It is not the real product model.
- Sample data does not refresh. The weather does not change; the countdown does not tick. The widgets are visual studies.
- The studies are concept work. There is no picker action; the cards sit on the page as a contact sheet.
- There are no real screenshots or real app data. The page says so by calling the section Studies and describing the widgets as drawn in the browser.
- The Paper file does not contain the studies or the interactive chat. Paper hit its weekly MCP limit before those were built. The HTML is the source of truth for this layer.
