# Motion spec

The page should feel alive because the product is moving, not because the page is decorated. Motion explains state changes: a prompt is typed, a widget is assembled, a refinement lands, the widget becomes a different surface.

## Motion tokens

| Token | Value | Use |
|---|---|---|
| `--motion-press` | 120ms | Button press, chip press |
| `--motion-hover` | 200ms | Hover, focus, border shifts |
| `--motion-reveal` | 600ms | Scroll entrance |
| `--motion-build` | 950ms | Widget sweep and content stagger |
| `--motion-chat` | 280ms | Chat turn entrance |
| `--motion-type` | 1s | Scripted prompt typing |
| `--motion-card` | 320ms | Build card entrance |
| `--motion-swap` | 180ms | Size change crossfade |

Easings:

- Standard: `cubic-bezier(0.2, 0.8, 0.2, 1)`.
- Entrance: `cubic-bezier(0.16, 1, 0.3, 1)`.
- Exit: `cubic-bezier(0.4, 0, 1, 1)`.

Rules:

- Transform and opacity only. No width, height, top, left, or filter animation.
- No bounce, spring overshoot, or elastic easing.
- The studio runs one scripted intro, not an endless loop. It stops on any user input.
- Replay is explicit. There is no pause button because there is no continuous loop.
- Reduced motion removes typing, the build sweep, and the travel. The built state stays readable.

## The studio is a chat

The hero demo is a conversation with a widget inside it. It shows the three product truths in order:

1. A sentence goes in.
2. A widget is assembled in the chat.
3. A refinement changes the widget without starting over.

The chat is the product surface. There is no separate canvas or preview panel to explain.

### Scripted intro

The intro starts once, the first time the studio is at least 28% visible. It runs in this order:

| Time | Step | Detail |
|---|---|---|
| 0.00s | Clear | Greeting only. Starter prompts visible. |
| 0.52s | Type | `a weather tile for Lisbon, muted and clean` types at 18 to 26ms per character. |
| 1.80s | Send | The send button presses, then the prompt becomes a user bubble. |
| 1.86s | Think | A three-dot typing row appears for 560ms. |
| 2.42s | Explain | The assistant writes one line: what it is about to build. |
| 2.58s | Build | A build card appears. The widget sweeps and its header, number, and footer stagger in. |
| 3.53s | Ready | The state label changes from "Building" to the size label. |
| 4.45s | Hold | The first widget stays readable. |
| 5.90s | Refine | A user bubble says `warmer`. The assistant answers, then a second build card appears with the warm surface. |
| 7.00s | Handoff | The intro ends. The composer is ready. |

The intro never runs again by itself. If the user types, clicks a suggestion, resizes a widget, or sends a prompt, the intro stops and the user owns the studio.

### User-driven turns

- Every prompt becomes a user bubble.
- The assistant typing indicator lasts 560ms, or 40ms under reduced motion.
- A new build gets one explanatory line, a build card, then a follow-up question.
- A refinement gets a short reply and a new build card that shows the changed widget. History stays visible above it.
- The chat scrolls to the newest turn with smooth scrolling, or instant scrolling under reduced motion.

### Widget build

- The card enters with a 320ms rise and fade.
- The widget surface sweeps once with a soft highlight, 900ms.
- The widget's top row, main value, and footer enter with a 60ms stagger.
- The state label reads "Building" while the sweep runs, then switches to "Medium · 4×2" or "Updated".
- A refinement card keeps the same name and shows "Updated" for about 2.2 seconds before returning to the size label.
- A size change rebuilds the widget in place at the new frame. The card width snaps; the widget re-enters with the same build stagger.
- Do not animate the chat height. The composer is fixed to the bottom of the studio.

### Add to Home Screen

- The button changes to a green "Added" state with a check.
- It stays disabled after the change.
- This is a demo state, not a real install.

## Studies motion

- The studies reveal cards once as they enter the viewport. 600ms, 16px rise, stagger by column.
- Hovering a study lifts its widget 3px over 320ms.
- The studies are static concept work. There is no picker action and no filtering.
- Card heights follow the widget size, so the masonry column flow stays stable while it reveals.

## Section entrances

- Hero: icon, eyebrow, headline, subcopy, form, fine print, studio, prompt chips. Stagger 40ms, 600ms entrance, 16px rise.
- How it works: header first, then the three steps at 60ms intervals.
- Studies: header first, then cards as they enter. The studies are a masonry, so observe each card, not each row.
- Why Sill: header first, then the three rows at 60ms intervals.
- CTA: copy first, form 80ms later.
- Footer: no entrance.

Entrances trigger once. Do not replay on scroll up. Use `IntersectionObserver` with a root margin of `0px 0px -6% 0px` and a threshold of 0.05 for the studies, and the existing hero observer for the rest.

## Interaction feedback

| Element | Hover | Press | Focus |
|---|---|---|---|
| Primary button | Background lightens, 200ms | Scale 0.97, 120ms | 2px cobalt ring plus 3px ice halo |
| Secondary button | Border darkens, 200ms | Scale 0.98, 120ms | Same ring |
| Prompt chip | Border darkens, translateY(-1px), 200ms | Scale 0.98 | Same ring |
| Input | Border darkens | none | 1.5px cobalt border plus 3px ice halo |
| Studies | Widget lifts 3px | none | Focus stays on the page |
| Widget size button | Text darkens | Scale 0.96 | Same ring |
| Icon button | Border darkens | Scale 0.96 | Same ring |

No hover-only information. Every hover state has a focus equivalent.

## Form motion

- Invalid submit: input border to error color, 160ms. Error message appears below, 160ms. No shake.
- Submitting: button opacity 0.7, disabled, status text changes. No spinner unless the request takes longer than 800ms.
- Success: field and button hide, success card appears in place with a 320ms fade and 4px rise. The status is announced through `aria-live`.
- Do not animate the form height. Reserve the status line with `min-height` so the page does not jump.

## Reduced motion

- Set all durations to 0.001ms except opacity, which can run at 150ms.
- Remove translate and scale. Keep the final state.
- Do not type the scripted prompt.
- Do not run the intro. Render the greeting, the user prompt, the assistant line, the built weather widget, and the starter suggestions immediately.
- Disable smooth scrolling.
- Scroll entrances show immediately.
- The build sweep and content stagger do not run.

## Performance

- Animate only `transform` and `opacity`.
- The intro uses one timeout chain per step. Stop the chain when the intro token changes.
- The chat does not run timers while idle.
- Clear the typing indicator when a turn is cancelled.
- Keep the studio's scroll container contained with `overscroll-behavior: contain`.
- Do not animate the grid background, the study captions, or the widget shadows.
- The page renders its static copy without JavaScript. The studio and studies need JavaScript; both have a short `<noscript>` note.

## What not to do

- No infinite build loop.
- No parallax on the headline or the studio.
- No scroll-jacking.
- No autoplay video with sound.
- No bouncing dots that never resolve.
- No fake typing that types the same prompt forever without building.
- No animation that hides the product for more than 200ms.
- No more than one accent color animating at a time.
- No confetti, no particle field, no gradient blob behind the widget.
