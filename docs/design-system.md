# Sill design system v0.1

Status: pre-launch. Placeholder brand name. Waitlist only. No app store badges, ratings, testimonials, or featured-in logos.

## 1. Brand platform

### Name candidates

| Name | Why it fits | Risk |
|---|---|---|
| **Sill** (selected) | The ledge where you put small things. Short, domestic, warm without being cute. The double L gives the wordmark a stable base. | Some people will read it as a window part before a widget studio. That is acceptable for a pre-launch placeholder. |
| Tessera | A single tile in a mosaic. Precise and design-literate. | Harder to spell and say. Sounds like a design tool or a crypto product. |
| Pane | A pane of glass. Product-native, one syllable. | Generic. Many apps use window and pane metaphors. |
| Nook | A corner of your own. Friendly and personal. | Softer than the visual system. Sounds like a reading app. |
| Mica | A mineral that splits into thin sheets. Material and premium. | Existing apps use it. Less obvious connection to widgets. |

Selected placeholder: **Sill**. Use it consistently in the mockups and docs, and mark it as a placeholder in any founder-facing material.

### Wordmark direction

- Lowercase `sill` in Inter 550, tight tracking at -5%.
- A 32px black tile with a 12px white square sits to the left as the mark. The tile is the widget; the square is the content.
- The wordmark is flat. No gradients, no glow, no icon inside the letters.
- At small sizes, the mark can stand alone. The wordmark needs at least 88px of width to stay legible.
- Do not set the wordmark in a serif. The serif direction was rejected in review.

### One line

Sill turns a sentence into a Home Screen widget you can see, refine, and keep.

### Positioning

For people who know what they want their Home Screen to feel like but do not want to learn a design editor. The product is a conversation with a live preview. The page should feel like the product is already running.

## 2. Principles

1. **Product first.** Show the interaction before explaining it. The hero demo is the argument. The copy supports it.
2. **One accent.** Cobalt marks live state, focus, and the one word that matters. Widget surfaces carry the rest of the color.
3. **Room to breathe.** Generous vertical rhythm, few borders, no boxes inside boxes. Whitespace is the premium signal.
4. **Honest before launch.** No fake ratings, no invented users, no borrowed logos. The studies are clearly concept work, not a claim about shipped screenshots.

### Where the principles come from

| Source | What we studied | What we took | Where it shows |
|---|---|---|---|
| Moonjar (Chris Raroque) | Centered early access page, app icon, one field, product demo immediately below | The waitlist structure and the single decision | Hero order, one email field, fine print, demo directly below |
| WidgetAI | Product in motion, editorial confidence, floating widget range | The demo as the hero, the short declarative headline, the dark contrast band | Hero studio, dark how-it-works section |
| Linear | Product UI as the hero, quiet microcopy, density with calm | Product UI as proof, not screenshots of marketing art | Studio panel, feature language |
| Fangle | One hot color, oversized type, a headline with rhythm | Confidence in a single color moment, not a palette | Cobalt period, cobalt CTA, cobalt quote tile |
| Raycast | The interaction itself is the demo | Show the prompt, the build, and the refine step, not a static result | Studio prompt, preview stage, chat panel |
| Glance | Mono labels, playground honesty | Small labels and a system feel | Section eyebrows, size labels, tokens |
| Mercury | Editorial calm, numbers as trust | Restraint and specific claims | Type scale, footer, no hype |
| Ourlit | Emotional specificity | Name the moment, not the feature | Copy examples and gallery prompts |

### Skill checks

We ran `design-system`, `ui-ux-pro-max`, and `design-taste-frontend` as review lenses.

- `ui-ux-pro-max` confirmed the Inter and Geist direction and the waitlist pattern: hero with product teaser, email capture, no fake scarcity. Its generic palette suggestion (blue, purple, pink) was rejected because it is the category default.
- `design-taste-frontend` was used as a critique pass. We kept its structural checks: a two-line desktop headline, equal outer margins, full sections, real states, no fake proof, and a motion plan with reduced motion. Where its house rules conflict with the chosen references (centered hero, small labels, numbered steps, hairline rules), the references and this system win. The conflict is recorded rather than hidden.

## 3. Color

### Palette

| Token | Hex | Role | Notes |
|---|---|---|---|
| `--color-paper` | `#FFFFFF` | Page ground | The default surface |
| `--color-mist` | `#F4F5F7` | Section wash | Cool, never warm |
| `--color-hairline` | `#E7E7EA` | Borders and dividers | 1px only |
| `--color-muted` | `#6C7079` | Captions, metadata | 4.9:1 on paper, 4.6:1 on mist |
| `--color-graphite` | `#4B4E55` | Body copy | 8.6:1 on paper |
| `--color-ink` | `#0A0A0B` | Primary text and primary buttons | Near black, not pure black |
| `--color-cobalt` | `#2447F9` | The one accent | Live state, focus, active, the period |
| `--color-ice` | `#EDF0FF` | Selected tint and focus halo | Use behind cobalt, never as a large field |
| `--color-success` | `#14804A` | Saved state only | Do not use for decoration |
| `--color-error` | `#C4322E` | Form error only | Pair with a message, never color alone |
| `--color-night` | `#0A0A0B` | Dark bands and footer | Same as ink |
| `--color-night-soft` | `#17171A` | Raised surface on dark | Rare |
| `--color-night-hairline` | `#2A2A2F` | Rules on dark | 1px only |
| `--color-widget-blue` | `#DCE9F7` | Weather surface | Content color, not brand |
| `--color-widget-green` | `#E9EFE0` | Habits surface | Content color, not brand |
| `--color-widget-clay` | `#E8C3B5` | Warm weather surface | Content color, not brand |
| `--color-widget-night` | `#0B1120` | Moon and countdown ground | Content color, not brand |
| `--color-widget-paper` | `#FBFBF7` | Note surface | Content color, not brand |

### Color proportions

- 70% paper and mist.
- 20% ink, used in type, buttons, and the dark bands.
- 7% neutral hairlines and secondary text.
- 3% cobalt and widget colors combined.

Cobalt is not a background for page sections. The CTA button and the quote widget are the largest cobalt areas. The dark bands use ink, not cobalt.

### Contrast

- Body and captions are checked against paper and mist.
- Muted page text is never below 12px. Widget metadata scales with the widget and is not body copy.
- On dark, use `#FFFFFF` for headings and `#A2A6AF` for body. `#6C7079` fails on dark.
- Do not rely on color alone for state. Pair the live dot with "LIVE PREVIEW" and the error color with a message.

## 4. Type

### Families

- **Inter** for display, headings, and large numerals. Variable, optical sizing on. Weights 400 to 600.
- **Geist** for UI, body, labels, and captions. Weights 400 to 600.
- Two families maximum. No serif in the current direction.

### Scale

| Role | Family | Size / line | Tracking | Weight | Use |
|---|---|---|---|---|---|
| Display | Inter | 76 / 78 | -0.04em | 500 | Desktop hero only |
| Display small | Inter | 52 / 55 | -0.035em | 500 | Section headings |
| Heading 3 | Inter | 22 / 29 | -0.02em | 500 | Feature titles, card titles |
| Lead | Geist | 20 / 30 | 0 | 400 | Hero subcopy |
| Body | Geist | 18 / 27 | 0 | 400 | Section body |
| Body small | Geist | 15 / 23 | 0 | 400 | Card body |
| Caption | Geist | 14 / 21 | 0 | 400 | Fine print |
| Label | Geist | 11 / 16 | 0.15em | 500 | Uppercase section labels |
| Micro | Geist | 10 / 14 | 0.12em | 500 | Size tags, metadata |

### Type rules

- Headlines are two lines on desktop. Mobile can use two or three lines, never more.
- Left align by default. The hero is the one centered moment.
- Display tracking stays between -0.02em and -0.05em. Body tracking stays at 0.
- Do not set long paragraphs in Inter. Use Geist for reading.
- Big numerals use Inter 400 with -0.05em tracking. They are a visual asset, not body text.
- No italic. No outlined type. No gradient text.

## 5. Space, shape, and grid

### Spacing

Base unit: 4px.

`4, 8, 12, 16, 24, 32, 48, 64, 96, 128`

- Section padding desktop: 96px top, 88 to 104px bottom.
- Section padding mobile: 56px top and bottom.
- Page gutter desktop: 56px.
- Page gutter mobile: 20px.
- Header to content: 48 to 64px.
- Related items: 8 to 12px.
- Groups: 24px.
- New ideas: 40px or more.

### Grid

- Desktop content width: 1328px inside 1440px, 56px margins.
- 12 columns, 24px gutter. Most layouts use 4, 6, or 12 columns, not all 12.
- Hero copy measure: 560px. Body measure: 45 to 70 characters.
- Mobile content width: 350px inside 390px, 20px margins.

### Radius

| Token | Value | Use |
|---|---|---|
| `--radius-sm` | 8px | Small tags, icon tiles |
| `--radius-md` | 14px | Inputs, small cards |
| `--radius-lg` | 20px | Panels |
| `--radius-xl` | 28px | Widget tiles, large cards |
| `--radius-pill` | 999px | Pills only |

Buttons use 10 to 12px, not pills. The category overuses pill buttons. The only pills are chips, badges, and the nav CTA on mobile.

### Shadows

| Token | Value | Use |
|---|---|---|
| sm | `0 1px 2px rgba(10,10,11,0.06)` | Inputs, small lifts |
| md | `0 12px 32px -12px rgba(10,10,11,0.18)` | Cards |
| lg | `0 32px 80px rgba(10,10,11,0.10)` | Hero studio only |

No glow. No colored shadows. No shadows on text.

## 6. Components

### Nav

- Desktop: 88px tall, 56px padding, logo left, three links center, black CTA right, 1px bottom hairline.
- Mobile: 60px tall, 20px padding, logo left, compact "Join" pill right.
- No glass, no blur, no floating pill.
- Links are 14px Geist, graphite. The active link is ink, not cobalt.

### Buttons

| Variant | Fill | Text | Border | Height | Radius | Hover | Press |
|---|---|---|---|---|---|---|---|
| Primary | `--color-ink` | white | none | 56 desktop, 50 mobile | 12 | ink at 90% | scale 0.97, 120ms |
| Secondary | white | ink | hairline | 44 to 56 | 10 to 12 | border darkens | scale 0.98 |
| Accent | `--color-cobalt` | white | none | 56 | 12 | cobalt at 90% | scale 0.97 |
| Ghost | transparent | graphite | none | 44 | none | text ink | none |
| Disabled | mist | muted | none | 44 to 56 | 10 to 12 | none | none |

- One primary button per view. The hero has one. The CTA has one.
- Button labels are verbs or clear outcomes: "Join the waitlist", "Add to Home Screen".
- No arrows on every button. The hero and CTA may use one arrow.

### Inputs

- Height 56 desktop, 50 mobile.
- Radius 12.
- Border 1px `#D8DAE0`.
- Placeholder `#9A9DA5`.
- Focus: 1.5px cobalt border plus a 3px ice halo. The halo is the only focus decoration.
- Error: 1px `--color-error` border plus a 11px message below. The message is always present.
- Success: 1px `--color-success` border plus a check. Do not replace the field with a toast only.
- Labels: visible label above the field on forms with more than one field. For the single email field, the placeholder is acceptable if an `aria-label` exists.

### Badges and chips

- Badge height 26, pill radius, 10px uppercase with 0.06em tracking.
- Live badge: mist fill, green dot, graphite text.
- New badge: ice fill, cobalt text.
- Saved badge: pale green fill, success text.
- Size chip: white fill, hairline border, muted text.
- Suggestion chip: white fill, hairline border, 11px text. Chips are prompts, not settings.

### Cards and surfaces

- White surface, 1px hairline, 16 to 24px radius.
- No nested cards. If a card needs sections, use spacing and a single rule.
- The studio is the one elevated surface. It uses the lg shadow.
- Dark surfaces use `--color-night` and `--color-night-hairline`.

### Phone frame

- 280 x 560 in the system sheet; 300 x 620 on the landing page if needed.
- Outer radius 42, 8px black bezel, inner radius 34.
- Dynamic island: 78 x 22, black, pill.
- Screen: mist ground, 2x2 widget, 4 x 4 app icon grid. Icons are blank surfaces, never fake app logos.
- The phone frame is optional. The studio is the primary product image.

### Widget studies

- Ten studies: weather, countdown, habits, quote, week, light, moon, focus, now playing, and steps.
- Sizes: 2x2 (small), 4x2 (medium), 4x4 (large), 4x6 (extra large, iOS 27). The preview shapes are square, 2.14:1, 0.955:1 and 0.613:1.
- Each widget is a live HTML and CSS render from a spec. The same renderer powers the studies and the chat. Nothing in the studies is a screenshot.
- Example content is illustrative product content. The page does not present it as a user's Home Screen, an App Store screenshot, or a real usage claim.
- Each example uses one theme: cool, warm, dark, sage, cobalt, night, mist, paper, or white. The chat can switch a widget between the themes that fit its type.
- Type, padding, and radius scale with the widget through container query units. A widget stays legible at 210px and at 430px.
- Captions are the prompt, in straight quotes. The size label sits under the prompt. There is no picker action; the studies are meant to be looked at.
- The studies sit directly on paper, with no stage boxes. Small, medium, and large widgets keep their proportions. The arrangement is asymmetric and editorial, not a product grid.
- Radius scales with the widget and is clamped to 16 to 40px.
- No fake ratings, testimonials, user counts, or featured-in logos. Sample weather, dates, and step counts are clearly study content, not growth claims.

### Footer

- Desktop: 130 to 200px, wordmark at 56px, tagline, two link columns, hairline, copyright row.
- Mobile: compact, wordmark at 40px, links in one row, copyright, Apple disclaimer.
- Include "Not affiliated with Apple." on the landing page.
- No newsletter form in the footer. The waitlist is the hero and the CTA.

## 7. Motion

Full spec in `design/motion-spec.md`.

| Token | Value | Use |
|---|---|---|
| `--motion-press` | 120ms, standard | Button press |
| `--motion-hover` | 200ms, standard | Hover and focus |
| `--motion-reveal` | 600ms, entrance | Section entrance |
| `--motion-enter` | 600ms, entrance | Hero entrance |
| `--motion-build` | 950ms | Widget build sweep and stagger |
| `--motion-chat` | 280ms | Chat turn entrance |
| `--motion-type` | 1s | Scripted prompt typing |

- Standard: `cubic-bezier(0.2, 0.8, 0.2, 1)`.
- Entrance: `cubic-bezier(0.16, 1, 0.3, 1)`.
- Exit: `cubic-bezier(0.4, 0, 1, 1)`.
- No bounce, no spring overshoot, no parallax on text.
- Transform and opacity only. Do not animate width, height, top, or left.
- The studio is a chat, not a loop. One scripted intro types a prompt, builds a widget, then applies one refinement. It stops the moment the user types, clicks, or sends.
- Replay is explicit. There is no infinite autoplay and no pause control to manage.
- Reduced motion: skip the typing and the build sweep. Render the built widget and the chat history immediately.

## 8. Image direction

- Product UI is the main image. The studio, the prompt, the widget, and the chat are built as real interface fragments, not illustrations.
- The studies are a set of live HTML and CSS renders. They are clearly concept work, not a claim about shipped screenshots.
- No stock photography of hands holding phones.
- No 3D renders, no glass, no gradient blobs, no abstract AI art.
- If real screenshots are added later, use them at native aspect ratio, 2x, with a 1px hairline and a 28px radius. Do not put them on a tilted phone.
- The light widget is the one warm image, and it is content: a Lisbon sky at 7:04 pm. Everything else stays cool.

## 9. Accessibility

- Text contrast: 4.5:1 minimum for body, 3:1 for large text.
- Muted text on paper is 4.9:1. Muted text on mist is 4.6:1.
- Do not use muted text for body copy. It is for metadata only.
- Touch targets: 44 x 44px for primary actions. Compact studio chrome uses 28 to 36px with a visible focus ring, the same as in-product controls.
- Focus: 2px cobalt ring with a 3px ice halo. Never remove focus.
- Form: visible label or `aria-label`, inline error, `aria-live` for success, no color-only errors.
- Motion: respect `prefers-reduced-motion`. Skip the scripted typing and show the built widget immediately.
- The scripted intro stops on any user input. Replay is a button, not an endless loop. No autoplay audio.
- Keyboard: nav, form, prompt chips, studies, size switches, and the send button are reachable in order. The studio does not trap focus.
- Screen reader: the widget render is `aria-hidden="true"`. The chat text carries the same information. User actions update a polite status region; the scripted intro does not spam it.

## 10. Content rules

- Sentence case everywhere except small uppercase labels.
- No em dashes. Use a period or a comma.
- Straight quotes.
- Short sentences. One idea per sentence.
- No "not just X, but Y". No "endless possibilities". No "unlock".
- No fake numbers. Widget sample data is illustrative study content, not a growth claim.
- Do not invent users, ratings, downloads, funding, or press.
- Name the moment, not the feature: "a countdown to Kyoto", not "countdown widget".
- The waitlist promise is one email. Say it plainly.

## 11. Do and do not

Do:

- Use one accent and let the widget surfaces carry color.
- Keep the hero studio as the main image.
- Use whitespace to separate groups before adding a rule.
- Show the designed studies, rendered live, and label the section Studies.
- Keep the desktop headline to two lines.
- Use a single email field and a single button.
- Let the chat do the explaining. The widget is the proof.

Do not:

- Use purple gradients, indigo glows, or glass panels.
- Use a tilted iPhone with floating widgets.
- Use fake ratings, testimonials, user counts, or featured-in logos.
- Use a serif display with a purple glow.
- Use more than two families.
- Use pills for primary buttons.
- Add a countdown or fake scarcity.
- Add a feature card grid with icons if a simpler editorial layout would carry the same content.

## 12. Handoff

Doop canvas: `Sill · Waitlist prototype` (`https://doop.design/c/E2ef_5obyo`)

Pages:

1. `Waitlist`: desktop 1440 and mobile 390 frames.
2. `Components`: `Sill mark`, `Waitlist button`, `Waitlist email`.

The canvas tokens match the names in this document. The page frames use those components for both waitlist forms and both brand marks. The Doop frames are the current design reference. The Paper file `Sill: waitlist landing page` is an earlier static snapshot and does not include the studio chat or the studies.

The HTML implementation lives at `index.html`. It uses the same palette, type scale, spacing, components, and motion plan. The mobile headline fits two lines at 390px.

The studio is an interactive chat, not a looping mock. It runs one scripted intro on first view, then accepts prompts. The same renderer powers the ten-widget study set and every chat build. The studies and chat data live in `LIBRARY` and `defaultSpec` inside the page script. The iteration sources are `build/studio-v2.css` and `build/studio-v2.js`; `build/apply.cjs` injects them into the self-contained `index.html`.

To sync the page to Doop, run `node build/doop-page.cjs` from the project root. It writes `build/doop-page.html` with the canvas components in place of the inline marks and form controls, and with the studio held on its first scene. Set both page frames to that file and fit each frame to its height. Edit `index.html` first, then regenerate; do not edit `build/doop-page.html` by hand.

The waitlist form is a front-end demo. It validates the address, stores it in `localStorage`, and shows the success state. Before launch, set `data-endpoint` on each form and replace the demo branch with a POST to the email provider. Do not claim addresses are collected until that endpoint exists.

## 13. Source notes

- WidgetAI, Moonjar, Linear, Raycast, Glance, Fangle, Mercury, and Ourlit informed the structure and the restraint. The reference board records what was taken and what was left.
- The anti-pattern list comes from the category audit: purple glow, tilted phone, pastel gradient, fake proof, three identical icon cards.
- The typography decision follows Moonjar and Linear: one tight sans for display, one neutral sans for UI. It departs from WidgetAI's serif because the client rejected the serif direction.
- The white ground and cobalt accent are a deliberate departure from the category's warm cream and purple. The accent is cool, the page is neutral, and the widget surfaces provide the color.
