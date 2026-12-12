# AI pipeline QA references

Date: 2026-12-12. Cycle 1 reference notes for the Sill generation pipeline QA loop. Patterns only. No reference design, layout composition, brand asset, or code is copied from any source here.

## Rubric targets (set before cycle 1 scoring, never lowered mid-loop)

- Batch size: 20 fresh creates per scored batch, covering at least 10 categories with 2 or more each, sizes rotated across small, medium, large, and all-sizes. At least 2 edit turns per cycle on top of the scored creates. Focused reruns of failing prompts stay small and do not count toward the batch.
- Stop bar: two consecutive fresh batches of 20 with zero P0 defects, 100 percent checker-valid finals, at least 18 of 20 with zero fit warnings, and every output passing the visual quality line.
- P0: any validity error, any fit warning at a claimed size, wrong or invented content, missing requested element, cropped large layout sold as small, blank zone, symbol on a title, or an edit that drops, duplicates, or fails to change what was asked.
- Scored lines per output: validity, fit, prompt fidelity, size parity, visual quality, edit behavior on edit turns.

## Repo references read first

| Source | Pattern taken |
|---|---|
| `docs/widget-language.md`, `lang/schema.json` | One hero per tile, padding discipline, per-size layouts are separate compositions. |
| `docs/design-system.md` | One accent, generous whitespace, no nested cards, muted text only where contrast still passes. |
| `docs/widget-library.md` | Three zones (top row, hero, bottom row). Footer is metadata and never repeats the hero. Medium and large hide or add zones instead of stretching small. |
| `docs/track-a-report.md` | December DeepSeek baseline to beat: 50 of 50 valid after repair, 38 of 50 with no overflow or contrast warning, median total about 40 seconds. Weak spots were truncated heroes, a symbol on a title, blank bars, a missing grid, and one duplicated edit entry. |
| `docs/gallery/contact-sheet.png` | The 18 example widgets as the quality floor for hierarchy and spacing. |

## Online references (Apple, read-only research 2026-12-12)

| Source | Pattern taken |
|---|---|
| Apple HIG, Widgets (developer.apple.com) | Standard 16 point margins. Small shows a single piece of information, larger sizes add layers without stretching the small layout. Text at 11 points or larger for glance legibility. Color supports content and never carries meaning alone. |
| WWDC20, "Design great widgets" | A small widget shows at most four pieces of information. Each size is designed for the information that fits it, not scaled up from the smaller size. |
| WWDC21, "Principles of great widgets" | Support the sizes that add value. Use standard padding and text styles so the widget feels native at arm's length. |
| WWDC20, "Meet WidgetKit" | At the smallest size people only peek. The primary value must land in one glance. |
| OpenCode model docs (opencode.ai/docs/models) | Variant selectors use `provider/model#variant`. Session model objects carry an optional variant. This is the basis for the provider change in `ai/providers/opencode-cli.ts`. |

## Doop canvas (read-only, 2026-12-12)

Canvas `Sill · iOS app screens` (https://doop.design/c/l_xc-4PGWx), named in `docs/b1-verification.md`. The guide topic `doop-instructions` was loaded first, then the canvas inventory was read. No canvas edits were made.

Pages seen: Screens, Open decisions, Design direction, Reference board, Apple kit Examples, Apple kit Materials, Components. Widget component frames include Mount Tam (large), Stinson and Steps (medium), Bolinas, Markets, Class, Air, Focus, Moon, Weekend. Screen frames include Library empty and filled, Size picker, Create chat empty, streaming, error and built states, Preview light and Preview dark large, Edit chat, Saved, Add to Home Screen guide, Widget detail, and Delete confirmation.

Pattern taken: previews are shown on a Home Screen mock in light and dark, and widget components exist at each size as finished compositions. The QA loop mirrors that check with the studio and eval renders.

## Waitlist site project (read-only, 2026-12-12)

Found at `C:\Users\ZEY\Desktop\Widget App Web` on this PC. It holds `index.html`, `assets/`, `docs/` (copy deck, design system, widget library, market report, competitor systems), `reference/` (foundations, app and waitlist reference boards, waitlist anatomy, directions), and `screenshots/`. Its README confirms it is the Sill waitlist site and that the repo design docs derive from the same system. Pattern taken: the widget studies rule that each widget type gets a distinct composition (weather is a number plus strip, countdown is one number, week is a calendar, focus is a ring) rather than ten identical cards.

## Design direction note from Zey (2026-12-12)

The system prompt itself is varied in addition to the test prompts: it now carries a "Direction variety" section that asks the model to pick a composition per subject (typographic poster, split field, scene at the edge, ring foreground, list forward, chart forward, symmetric quote) and to vary ground, type design, and alignment with intent. Test prompt batches are also varied in mood and category so variety is measured, not assumed.

## Palette diversity and distinctiveness research (2026-12-12, post-stop-bar direction)

Direction from Zey: palette should be diverse unless the user specifies colors for a widget. Themes to pick from may come later and are not implemented yet. The current lean is minimalist widgets, with other widget types such as image-background widgets possible later. Patterns only; no reference layout, palette, or asset is copied.

| Source | Pattern taken |
|---|---|
| Apple HIG, Widgets (current) | Create a custom design for the content in each context. Widgets appear in full-color, tinted, and clear appearances, and the system may desaturate content, so meaning must never rely on color alone. Use full-color images judiciously, reserve them for media content, and keep them smaller than the widget. Support light and dark appearances. Small shows a single piece of information; larger sizes add layers instead of stretching the small layout. |
| Apple HIG, Widgets best practices (current) | Choose a simple idea tied to the content. Balance information density. Look for opportunities to surprise and delight with a unique visual treatment. Use brand elements thoughtfully without overpowering information. Use standard margins, system type or a sparing custom face for large text, SF Symbols, and text at 11 points or larger. |
| WWDC20, "Design great widgets" | Design content and personality together. Personality can come from the content domain or app icon treatment, such as weather-condition backgrounds, a purple gradient, or a yellow gradient. Layouts either expand across sizes or are unique per size. A small widget shows at most four pieces of information. Both light and dark appearances are designed, not inverted as an afterthought. |
| Current widget-app ecosystem (Widgetsmith, Color Widgets, Pretty Progress, iScreen; search results 2026-12-12) | Themed kits apply one visual direction across a home screen, which argues for cohesion within a user's screen and diversity across generated widgets rather than one house palette for every subject. Minimalist setups pair bold glanceable digits and whitespace with one accent. Photo widgets use curated images and transparent blending is a distinct later widget type, not a default for data widgets. Dark-mode and saturated-field variants are established families alongside pale minimalist ones. |

Pattern applied after cycle 13: when a request does not specify color, the generator must not default to a warm cream ground with a rust accent. It picks a ground family from the subject (cool mist, ink navy or charcoal, forest or sage, plum or berry, sand or olive, icy white-blue, or a saturated accent field) and reserves warm cream with rust for warm, earthy, food, autumn, wood, or sunset subjects. Minimal remains the default register, but each widget needs one subject-linked signature motif or compositional twist drawn from shapes, paths, and symbols, clear of text. Image-background widgets stay out of scope while the bundled asset catalog is empty.
