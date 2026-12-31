# Sill build plan

Date: 2026-12-10. Status: draft, waiting on the Doop review.

## The loop we are building

1. The user picks a size: small, medium, large, or all three.
2. The user describes the widget in a chat.
3. The AI writes the widget code.
4. The user sees a live preview on a Home Screen mock.
5. The user asks for changes, and steps 3 and 4 repeat.
6. The user saves the widget and adds it to the Home Screen.
7. Later, the user opens the library to edit or permanently delete a widget.

## How the plan is split

The plan has two tracks with one decision gate between them.

- **Track A is safe to build now.** Every version of the app needs it, whatever the screens look like. It covers the widget language, the AI, the renderer, and the widget extension.
- **The gate is the Doop mockup.** You review the screens and make the product decisions.
- **Track B comes after the gate.** It covers the screens, payments, accounts, and launch. These can change based on what you decide in Doop.

Track A has one rule: build no screen UI past a bare debug screen. Anything visual waits for the gate.

## Decisions needed before Track A

Only two decisions block Track A.

1. **AI model provider.** Phase A3 needs it. The default is Claude through a Supabase edge function.
2. **Repo name.** The default is `sill-ios`, created from SwiftAppTemplate.

Every other decision waits for the gate.

## Track A: build before Doop

### A1. Widget language spec

The goal is the one format the AI writes, the app draws, and the widget shows.

- Building blocks: stacks (vertical, horizontal, layered), text, image, SF Symbol, shape, path, gradient, spacer, ring, bars, and list.
- Modifiers: padding, frame, alignment, offset, rotation, opacity, blur, corner radius, clip, overlay, font, weight, tracking, and number formatting.
- Expressions: a small safe language with date math, if and else, formatting, and loops over data. It has no network access and no unbounded loops.
- Data bindings: `{{date.*}}`, `{{countdown.*}}`, and `{{weather.*}}` placeholders, filled each time the widget refreshes.
- Sizes: one design can hold separate layouts for small, medium, and large.
- Limits: maximum node count, maximum nesting depth, minimum text size, and image size caps.

Output: `docs/widget-language.md` plus a JSON Schema file.

### A2. Checker, web renderer, and example widgets

The goal is to see and validate widgets on Windows.

- A TypeScript checker that parses a design, rejects invalid ones with clear errors, and lints contrast, minimum text size, and text that overflows at each size.
- A web renderer that draws the language in HTML and CSS. It reuses the Sill renderer styles from `Widget App Web`.
- 15 to 20 example widgets that become the AI's examples and the test fixtures. They come from `docs/widget-library.md` and `docs/widget-art/`.

The web renderer is a development tool. The SwiftUI renderer in A4 is what users see.

### A3. AI generation service

The goal is good widgets from plain prompts. This phase carries the most risk, so it starts early.

- Supabase edge functions `generate-widget` and `edit-widget`. The API key stays on the server.
- The system prompt includes the language spec, the design rules from `docs/design-system.md`, and the example widgets.
- An edit request sends the current design plus the change request. The function returns a full new design.
- A repair loop runs the checker on every result. If the design fails, the function sends the errors back to the model once.
- Results stream back, so the preview builds while the AI writes.
- The function counts credits and rate limits each user. Prices and amounts come after the gate.
- An eval set of 50 prompts, scored on a simple rubric: renders, fits the size, follows the prompt, and looks designed.

Done when at least 90% of the eval prompts produce a valid design on the first try or after one repair, and you like the look of the outputs in the web renderer.

### A4. Native foundation

The goal is the iOS app skeleton without real screens.

- A new repo from SwiftAppTemplate, with the bundle ID, App Group, and app name set.
- A `WidgetCore` Swift package shared by the app and the widget:
  - Codable models for the widget language.
  - A Swift port of the checker.
  - An expression evaluator.
  - A SwiftUI renderer.
  - Date and countdown data. Weather comes after the gate.
- Parity tests run each example widget through both the Swift and the TypeScript checkers and confirm they agree. CI runs these on GitHub's Mac runners.
- Storage: saved designs, version history for undo, and permanent delete through DataKit. Designs are shared with the widget through the App Group.
- The widget extension has one host widget per size. The user picks a saved design in Edit Widget through an App Intent. A deleted design shows a "removed" placeholder.
- A bare debug screen loads an example design and shows the real renderer at each size. It exists to prove the pipeline, not to be the product.

### A5. TestFlight from CI

The goal is to run the app on an iPhone without a Mac.

- A GitHub Actions job that builds, signs, and uploads to TestFlight with an App Store Connect API key.
- This needs an Apple Developer account and an iPhone to install TestFlight on.

## Gate: Doop mockups and your decisions

The goal is to see the whole journey before building screens.

Screens to mock up:

- First run and the empty library
- Size picker
- Create chat, including the streaming state and AI errors
- Preview with the size switcher, light and dark mode, and a Home Screen mock
- Edit chat on an existing widget
- Code tab, if you want one
- Save and the Add to Home Screen guide
- Library grid, widget detail, and delete confirmation
- Paywall and the out-of-credits state
- Settings

Use real example widgets from A2 inside the mockups, not placeholders.

Decisions you make at the gate:

1. One size per widget, or the AI makes all three at once.
2. Whether users see a code tab.
3. Chat-first or preview-first layout during editing.
4. The free tier, prices, and what the paywall covers.
5. Whether an account is required, or the library stays on the device.
6. Which data sources ship in v1. Weather, calendar, and battery are the candidates.
7. Lock Screen widgets and tappable widgets: in v1 or later.
8. AI-generated images inside widgets: yes or no.
9. The final name.

Anything decided here can change Track B. It should not change Track A beyond small API adjustments.

## Track B: build after the gate

### B1. App screens

Build the approved Doop screens in SwiftUI on top of `WidgetCore` and the generation service.

### B2. Payments and accounts

- The paywall and credits through BillingKit and RevenueCat.
- Sign-in through AccountKit, only if you chose to require accounts.
- Library sync through Supabase, only if accounts exist.
- Permanent delete removes local rows, synced rows, and widget timelines.

### B3. Extra features from the gate

Weather, calendar, Lock Screen, tappable widgets, and AI images, whichever you approved.

### B4. Device QA

- Install through TestFlight from A5.
- Check that the preview matches the Home Screen at every size, in light and dark mode.
- Check widget memory limits with the heaviest example widgets.
- Check how often widgets refresh, purchases, delete, and the Edit Widget picker.

### B5. Launch

- Privacy policy, the App Store privacy answers, and the AI data disclosure.
- App Review notes saying the AI writes a design format that the app draws, and that a widget may include a short drawing function that runs in JavaScriptCore with Sill's built-in kit, only draws that widget, has no network or device access, and can be read and edited in the app (guideline 2.5.2).
- ASO, screenshots, and moving the waitlist site from a prototype form to a real one.

## Order at a glance

1. Decide the model provider and the repo name.
2. A1 widget language spec.
3. A2 checker, web renderer, and example widgets.
4. A3 AI service with evals. A4 native foundation and A5 TestFlight from CI run alongside it.
5. Gate: Doop mockups and your decisions.
6. B1 screens.
7. B2 payments and accounts.
8. B3 extra features.
9. B4 device QA.
10. B5 launch.

## References

- Architecture diagram: `docs/build-plan-diagram.html`
- Scriptable ListWidget, the in-app preview model: https://scriptable.app/docs/reference/listwidget/
- Widgy, a JSON widget format with a shared SwiftUI renderer: https://github.com/lewlian/Widgy
- WidgetAI case study, on constrained output: https://www.quassum.com/case-studies/widgetai
- App Store Review Guidelines 2.5.2: https://developer.apple.com/app-store/review/guidelines/#software-requirements
