# Competitor and reference design systems

Audit date: 4 December 2026. Sources: live sites, public App Store pages, and extracted CSS. Hex values are read from the page or its stylesheet unless marked estimated.

## Scope

Two groups.

- Widget apps: WidgetAI, Facet, Glance, Tilekit, Widgen, Widgee, Fangle, Ourlit, Widgetsmith.
- Premium product pages outside the category: Moonjar, Linear, Raycast, Vercel, Framer, Superhuman, Flighty, Mercury.

The second group is not here to be copied visually. It is here for motion, layout, waitlist discipline, and the way a product page can feel premium without decoration.

## Group A: widget apps

| App | Hero layout | Headline style | Typefaces | Palette | Spacing and shape | Button style | Motion | Copy tone | Proof | How widgets are shown |
|---|---|---|---|---|---|---|---|---|---|---|
| WidgetAI | Centered. App icon, two line headline, one subline, pill CTAs, then a wide floating widget collage behind and below. | Short declarative pairs. "Build any widget. Just by asking." | Fraunces display, Geist UI and mono | `#5B4BFF` indigo, `#0A0A0B` near black, `#FFFFFF`, `#F5F5F5`, emerald `#34D399` | 160px tiles, 28px tile radius, soft offset shadows, generous vertical space | Fully rounded pills, black or indigo, 48px tall | Floating tile marquee, hover scale 1.03, 200ms transitions | Confident, plain, almost no adjectives | Apple download CTA, "3,000+ users" claim off site, no ratings on site | A dense tile collage, then a phone with chat and a widget. The product is the visual. |
| Facet | Centered. Small lavender label, two line headline, subline, then a tall stack of mixed size widgets. No phone in the main hero. | Direct command. "Describe it. Get a widget." | SF Pro or similar system sans, bold | Lavender wash, white, near black, dark glass. Approximate: `#E9E4FA`, `#FFFFFF`, `#111111` | Large 28 to 36px widget radii, tight vertical stacking, little chrome | None in hero. App Store only. | Static in hero, subtle card float | Utilitarian, clear, feature-led | Two App Store ratings, 5.0, not shown on site | Widgets as a deck of cards with real content, mixed light and dark surfaces |
| Glance | Split. Left headline and CTA, right three stacked rounded tiles. | Large, plain, developer-facing. "Create iPhone widgets without building an app" | Inter, JetBrains Mono for labels | `#FFFFFF`, `#0E0E0E`, `#7A6EA8`, `#5D7DA8`, `#F7F7F7` | 12 to 28px radii, hairline borders, restrained shadows, 3D stack | White and black pills, 12px radius | 3D tile stack, playground interaction, subtle hover | Technical, calm, product-led, no hype | No ratings on site, playground as proof | Interactive playground, widget tree, subscriber counts for public widgets |
| Tilekit (Vibeland) | Split. Left copy, right phone and floating tiles. | "Describe a widget. See it on your screen." | Geist | `#34D399` and `#10B981` green, white, near black | 1.5rem and 2.5rem radii, 12 to 32px shadows | Pills and rounded rectangles | Floating tiles, phone tilt, scroll reveals | Practical, feature-dense, privacy-aware | No public ratings on site, "toward 10,000" prompt counter | Phone plus live tiles, data source atoms, on-device privacy callout |
| Widgen | Split. Left headline, right phone with AI editor. | "Describe a widget. Make it yours." | Google Sans display, Lilita One accent | Orange `#F97316`, white `#FFFFFF`, near black, gray `#F5F5F5` | 1rem base radius, 2rem panels, soft SaaS shadows | Solid orange or black, rounded 10 to 14px | Step animations, editor UI, scroll reveal | Instructional, feature-led, Pro pricing explained early | No ratings on site | Phone with AI plus visual editor, design elements list |
| Widgee | Split. Left serif headline, right phone screenshot with a speech bubble. | "Your idea. Your widget." | Inter with a serif accent for "more you" style lines | `#F4F5F2` sage white, `#1C271A` ink, muted greens | 12 to 25px radii, soft warm shadows, 99px pills | Small pill and text links | Gentle float, chat typing, soft reveal | Warm, personal, lowercase, "a little more you" | TestFlight link, Chinese and English | Phone chat and widget, then a three step how it works |
| Fangle | Split. Oversized headline left with a coral highlight block, tilted phone right with floating widgets. | "Say a line. Light a tile." | System SF Pro, rounded numerals | `#FFF6EF` cream, `#FF5B4A` coral, `#1E2026` ink, `#FF9457` apricot, `#F3ECE0` | 18px cards, 26px widgets, almost no borders, strong offset shadows | Solid coral, 8 to 10px radius, white or ink text | Canvas tile field, float, reveal, theme switching | Playful, rhythmic, short | App Store link, no ratings on site | A tilted phone and floating widgets in six visual styles |
| Ourlit | Centered App Store page. Serif headline with an italic color word, phone in the middle, floating cards. | "Make your home screen more you." | High contrast serif plus italic, sans body | Blush `#FCE7EF`, ink `#1A1A1A`, rose `#E7A6B8`, white, mauve `#8A5A68` | 20 to 30px cards, soft pink shadows, rounded everything | App Store CTA only | Static page, card float | Emotional, personal, slightly romantic | 4.8 rating and "loved by widget lovers" on the App Store art | Phone plus floating cards, feature strip at the bottom |
| Widgetsmith | Editorial Squarespace page. Huge product name, then full bleed photography and device shots. | "Make your phone your own." | System sans, uppercase labels | Neutral photography, black, white, warm gray. No brand accent. | Full bleed, minimal radius, very generous spacing | Text links and small black buttons | Slow image reveals, parallax photography | Craft, ownership, calm | Longevity implied, no numbers on hero | Device photography, wallpapers, widget examples in context |

### Widget category patterns

1. Every product says the same sentence in a different voice: describe it, get a widget. Differentiation comes from the demonstration, not the claim.
2. The category defaults to either a pastel gradient or a dark glow. WidgetAI is indigo on near black. Fangle is cream and coral. Ourlit is blush. Widgen is orange. The middle is crowded.
3. Most heroes show a phone. The better ones show the interaction: chat on one side, widget on the other. WidgetAI and Fangle are the clearest.
4. Type is split between editorial serif (WidgetAI, Ourlit) and tight sans (Facet, Glance, Widgen, Widgee). The serif reads more premium but is now a category cliché when paired with a purple glow.
5. Motion is mostly floating cards, marquees, and scroll reveals. Almost no one animates the actual build sequence.
6. Social proof is thin across the category. Several App Store pages use ratings that are too small to be meaningful. This is an opening: a pre-launch page should not fake proof.
7. Widget previews are almost always realistic. Blank or wireframe previews are rare, which makes a placeholder system feel honest and unfinished in a useful way.

### What WidgetAI does well

- The headline is plain and memorable. It explains the product in eight words.
- The product is the hero. The floating tile field shows range in one glance, then the phone shows the chat and the result.
- The serif display gives it an editorial confidence that most AI tools lack.
- The copy is short. There is no feature list above the fold.
- The dark ground makes the widget colors pop. The page feels like a product, not a pitch.

### What is generic across the category

- Purple or indigo glow on near black.
- A tilted iPhone with floating widgets around it.
- A three step "describe, customize, add" section with the same icons.
- A pastel gradient with a soft serif and rounded cards.
- Claims about "endless possibilities" without showing a single specific widget.
- Fake or thin social proof.

## Group B: premium product pages

| Reference | Hero layout | Type and scale | Palette | Motion | Waitlist or conversion flow | What makes it feel premium |
|---|---|---|---|---|---|---|
| Moonjar (Chris Raroque) | Centered. App icon, mono eyebrow, one sentence, one lead, one email field, fine print, then a large product demo. | Inter Variable 500, 64px, 1.02 line height, -3% tracking. Body 22px. | `#FCFAF7` paper, `#F2EFE8` wash, `#2A2A27` ink, `#8A8880` muted | Small, practical transitions. 200ms ease `(.22,.8,.26,1)`. No spectacle. | Early access. One email, one button, "I will send you a build." No countdown, no fake numbers. | Restraint and clarity. The page asks for one decision, then shows the product. It feels like a person built it. |
| Linear | Product UI fills the hero. Centered headline over a live looking workspace. | Inter, tight, 64 to 80px, -3% to -4%. | `#08090A` near black, `#F7F8F8` text, `#8A8F98` muted, `#5E6AD2` indigo | Product UI animation, subtle parallax, short hover transitions | Live signup. "Start building" and "Talk to sales." | Density with calm. The UI is the proof, and the copy never oversells. |
| Raycast | Dark hero with a launcher window and keyboard keys. | Inter, large but not huge, 56 to 72px. | `#070921` navy black, `#FF6363` coral red, white, `#2ED469` green | Interactive keyboard demo, command palette motion, short 150 to 250ms transitions | Download for Mac. Homebrew as a secondary path. | The interaction is the demo. You understand the product by watching a keystroke. |
| Vercel | Monochrome. Enormous plain headline, then a terminal and deploy flow. | Geist, very large, tight, black on white. | `#000000`, `#FAFAFA`, gray only | Deployment log, triangle motif, restrained gradient light | Deploy now and Talk to sales. | Confidence through plainness. One typeface, one idea, no decoration. |
| Framer | Bright canvas. Headline left, product canvas right, agent prompts visible. | Inter, tight, 64 to 80px. | `#1A1A1A`, `#CBFF00` lime, white, `#8A58FF` violet accent | Cursor motion, canvas edits, video loops, spring hover | Get started for free. | The product is shown doing the work, not described. |
| Superhuman | Warm paper ground, product UI collage, centered promise. | Super Sans, large, 56 to 72px, tight. | `#FCFAF7`, `#F2F0EB`, `#141413`, `#714CB6` mulberry | Product UI loops, subtle card motion, no bounce | Get Superhuman. Historically a waitlist with onboarding. | Warmth plus speed. The palette feels human, the product feels fast. |
| Flighty | Dark atmospheric hero with live flight cards. | Inter, large, 64px, tight. | `#05010D`, `#250160` deep violet, `#F7AB38` amber, `#FAF8F7` | Live status cards, departure board motion, gradient sky | Get the app. Free download. | Drama from content, not chrome. The data itself is the visual. |
| Mercury | Editorial serif headline over muted photography. | Arcadia display, large, 64 to 80px, serif. | `#F7F5F2`, `#272735`, `#535461`, `#D8D3CA` | Slow image reveals, GSAP scroll moments, restrained | Apply in 10 minutes. A waitlist-like application with a clear time promise. | Trust through editorial calm and specific numbers. |

### Premium patterns worth borrowing

1. One decision above the fold. Moonjar asks for an email. Linear asks you to start. Mercury asks you to apply. None of them ask you to choose a plan first.
2. The product demo is the second thing you see. Copy earns attention, then the product pays it off.
3. Type does the heavy lifting. Large, tight display type and small, quiet labels create hierarchy without decoration.
4. The accent is rationed. Raycast red, Framer lime, Mercury almost none. The page is not a rainbow.
5. Motion is short and functional. 150 to 320ms for UI, longer only for product loops. Nothing bounces.
6. Copy is specific and unadorned. "Leave your email and I will send you a build" beats "Join the future of widgets."
7. Proof is either real or absent. Linear shows customer logos because it has them. Moonjar shows no numbers because it does not need them yet.

## Comparison: what we take and what we leave

| Source | Take | Leave |
|---|---|---|
| WidgetAI | Product in motion, editorial confidence, short declarative copy, dark contrast section | Indigo glow, floating tile marquee, serif plus purple, chat bolted onto the hero |
| Moonjar | Centered waitlist discipline, app icon, one field, demo directly below, Inter 500 display | Warm paper tint. We keep the structure and use white. |
| Facet | Widgets as a deck, mixed sizes, real content in previews | Lavender gradient and generic bold sans |
| Glance | System clarity, mono labels, playground honesty | Purple and blue stacked tiles, developer density |
| Fangle | One hot color, oversized type, a headline with rhythm | Cream and coral, tilted phone, sticker clutter |
| Widgen | Clear three step explanation, visual editor credibility | Orange SaaS palette, feature list above the fold |
| Ourlit | Emotional specificity, one moment named clearly | Fake rating, blush wash, floating cards everywhere |
| Widgetsmith | Craft and ownership, photography as product proof | Full bleed editorial photography that a pre-launch page cannot support |
| Linear | UI as hero, quiet microcopy, density with calm | Dense feature matrix, dark ambient glow |
| Raycast | The interaction is the demo | Neon accent on near black |
| Vercel | One typeface, one idea, plain confidence | Developer terminal as the main metaphor |
| Framer | Show the work happening, not the output alone | Lime accent and canvas clutter |
| Superhuman | Warmth plus speed, human palette | Warm paper for a cool product |
| Flighty | Content as drama, live status language | Deep violet sky and travel photography |
| Mercury | Editorial calm, specific numbers, clear time promise | Finance photography and warm neutral ground |

## Reference board

The visual board lives in Paper on the page "03 · References". It contains eight cards, split into widget apps and premium product pages. Each card records the palette, the type pairing, one principle to take, and one surface treatment to leave.

Board structure:

- Group A, widget apps: WidgetAI, Fangle, Glance, Ourlit.
- Group B, premium pages: Moonjar, Linear, Raycast, Mercury.
- Bottom synthesis: product in motion over screenshots, one accent and a lot of white, one decision per waitlist. Leave purple gradients, glass, fake ratings, featured-in logos, and the tilted phone.

## What this means for Sill

- Go white, not warm cream and not dark glow. The category is saturated with both.
- Keep the centered waitlist structure from Moonjar: icon, one sentence, one field, demo.
- Borrow WidgetAI's product-in-motion idea, but make the demo a workbench, not a phone collage.
- Use sans display type. The user rejected the serif direction. Inter 500 at 76px with tight tracking gives the Moonjar and Linear feel without copying the Fraunces category cliché.
- Ration color to one cobalt accent, then let the widget surfaces carry blue, green, black, and clay.
- Show blank widget placeholders. The category is full of fake content and fake ratings. Blank is more honest and more distinctive before launch.
- No app store badges, no ratings, no testimonials, no featured-in logos.

## Sources

- WidgetAI: https://getwidgetai.com
- Facet: https://apps.apple.com/us/app/facet-ai-widget-maker-theme/id6792223571
- Glance: https://glance.cool
- Tilekit: https://widget.vibeland.app
- Widgen: https://opiray.com/widgen
- Widgee: https://widgee.cc
- Fangle: https://fangle.app
- Ourlit: https://apps.apple.com/us/app/ourlit-home-screen-widgets/id6795436853
- Widgetsmith: https://widgetsmith.app
- Color Widgets: https://colorwidgets.com
- Moonjar early access: https://moonjar.ai/early-access
- Linear: https://linear.app
- Raycast: https://www.raycast.com
- Vercel: https://vercel.com
- Framer: https://www.framer.com
- Superhuman: https://superhuman.com
- Flighty: https://flighty.com
- Mercury: https://mercury.com

## Waitlist design rules

Added 4 December 2026. Sources: LaunchList's 15 teardowns, Flowjam, Hatchlist, Waitlyze, Spynra, and UX Signal Studio, plus the live Moonjar and Rook pages.

### The sequence

1. One offer, in one line.
2. One sentence of how, and who it is for.
3. One email field. No name, company, or survey.
4. A button that names the exchange: "Join the waitlist", not "Submit".
5. A trust line under the form: when they hear from you, and how often.
6. Proof the product is real, directly under the form.
7. A truthful reason to join now.
8. Answers to the obvious doubts: cost, devices, launch window, data.
9. A second form near the end of a long page.
10. A confirmation state that says what happens next and gives one action.
11. A short privacy and terms footer.
12. A phone check at 390 wide, with no heavy hero video.

### What the teardowns agree on

- Nine of the fifteen pages in LaunchList's set ask for one email and nothing else.
- The conversion line is the button, not the form. Name what the visitor gets.
- Real proof beats invented social proof. Before launch, absence is more credible than a fake count.
- Moonjar: "Leave your email and I will send you a build." Founder voice, one promise, no countdown.
- Rook: "First wave gets a month of Rook Pro free", then a confirmation state with a referral link. A real reason now plus a next action.
- Dropping navigation removes escape routes. One page, one action.

### Sill against the check

Built: one field, form above the fold, trust line, product proof (chat and widget), plain button copy.

Missing: a launch window, an FAQ, a confirmation state, a second form, a privacy link.

Sharpen: the headline names the mechanism, not the outcome. That is approved and it works with the phone. Put the outcome in the supporting sentence.

### Type

The hero display started at 93.6px with a 17px subcopy and 12px fine print. It is now 80px display, 19.5px body, 13px fine print. Reference range is 56 to 80px display and 18 to 22px body. The display to body ratio is 24 percent, inside the Moonjar and Linear range.
