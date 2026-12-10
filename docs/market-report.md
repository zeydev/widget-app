# AI prompt-to-widget apps on iOS

Report date: December 4, 2026. Store: US App Store. Source: Sensor Tower (free account), Apple App Store API.

## Headline

The category exists and is crowded, with at least 14 live apps, but it is pre-traction.

Every app that Sensor Tower returned sits in its smallest bucket: **under 5,000 downloads and under $5,000 revenue in the last 30 days worldwide**. None has a US top-200 category rank. The strongest public signal is WidgetAI's developer claiming 3,000+ users since launch.

In plain terms: no one has won this category yet, and most of these apps launched in the last few months.

## Downloads and revenue

Sensor Tower free tier, worldwide, last month. Values are buckets, not exact estimates.

| App | Released | Downloads | Revenue | US rank | App Store ratings |
|---|---|---|---|---|---|
| WidgetAI (Quassum MB) | Jun 28, 2026 | < 5k | < $5k | none | 2 (3.5) |
| Facet | Aug 3, 2026 | < 5k | < $5k | none | 2 (5.0) |
| Tilekit | May 30, 2026 | < 5k | < $5k | none | 0 |
| Glance | Mar 6, 2026 | < 5k | < $5k | none | 5 (5.0) |
| Widgen (formerly Widgety) | Jun 17, 2026 | < 5k | < $5k | none | 0 |
| Widget Ninja | Nov 10, 2026 | < 5k | < $5k | none | 2 (5.0) |
| Widgetica / Widgify | Dec 2, 2026 | < 5k | < $5k | none | 0 |
| Fangle | Nov 25, 2026 | < 5k | < $5k | none | 0 |
| twidge | Nov 24, 2026 | < 5k | < $5k | none | 0 |
| Widgee | Nov 24, 2026 | < 5k | < $5k | none | 3 (5.0) |
| WidgetAI (Faris Alsaadi) | Nov 10, 2026 | < 5k* | < $5k* | none | 0 |
| MiniForge | Nov 18, 2026 | < 5k* | < $5k* | none | 1 (5.0) |
| EvoWidget AI | Jul 3, 2026 | < 5k* | < $5k* | none | 1 (5.0) |
| Ourlit | Aug 2, 2026 | < 5k | < $5k | none | 0 |

\* Sensor Tower's free tier rate-limited these three before they could be queried. AppSprint, a second estimator, returned the same smallest bucket for each.

Ourlit was found after the first pass. It turns one sentence into a suggested widget layout, colors and copy, and it is a genuine prompt-to-widget app. It was missing from the initial 13 because it did not rank for the first set of search terms in the US store. That is the point: this list is not provably exhaustive.

## Other estimator tools checked

I used a second estimator, AppSprint, which is free and needs no login. It returned the same numbers as Sensor Tower for WidgetAI, Glance and Scripting: under 5K downloads and under $5K revenue per month.

The tool can produce real numbers for bigger apps. For Widgetsmith, it shows 1.0M downloads and $200K revenue per month in the US, with a US Productivity rank of #38. That is the benchmark that matters: the estimator is not stuck at <5K. It is telling us the AI widget apps are below its measurement floor.

Other tools that estimate downloads and revenue:

- **Appfigures**: free monthly worldwide snapshot for any app. Paid plans add daily data and competitor tracking.
- **AppMagic**: free rounded worldwide estimates. Now Sensor Tower's SMB product.
- **AppTweak**: free Market Intelligence Starter with last-month and lifetime estimates.
- **Apptopia**: paid, sales-led.
- **AppGazers**: free plan with an 80% uncertainty band.
- **Peekly**: free limited account.
- **Sensor Tower**: full data is paid. The free account gives buckets.

All of these model from store signals, so they get coarse or empty for apps with no chart rank. That is why every AI widget app lands in the same bucket.

## Website traffic (Similarweb, October 2026)

Only two apps have enough traffic for Similarweb to estimate:

| Site | Visits per month | Global rank |
|---|---|---|
| getwidgetai.com (WidgetAI) | 4.1K | #3.9M |
| glance.cool (Glance) | 2.3K | #6.9M |

Every other app site is below Similarweb's reporting threshold: widget.vibeland.app, fangle.app, twidge.ai, widgee.cc, widget.ninja, evowidgetai.com, widgetaiapp.com, facetwidgets.com and opiray.com. That means under roughly 1,000 visits per month, not zero.

This is website traffic, not app users. It still shows how small the audience is.

## What the data says

### The only app with a public user number

WidgetAI (Quassum MB) is the closest thing to a leader. Its developer case study claims **3,000+ users**, it has the most built-out feature set, and it ranks #1 in App Store search for "widget ai". It is not the oldest app (Glance, Tilekit and Widgen launched earlier), but it has the strongest combination of age, features and search position. Its weakness is rating quality: 2 ratings at 3.5 stars.

### The most engaged small app

Glance has the most App Store ratings (5) after 272 days. It is the only one with an MCP server, so ChatGPT or Claude can build widgets for you, plus a creator marketplace and extra-large widgets. Its rating count is still tiny, but it has the most product surface beyond the basic builder.

### The fastest starter

Widgee launched November 24 and already has 3 ratings in 9 days. That is roughly 10 ratings per month, the highest early velocity in the category. The sample is too small to call a trend, but it is the only app launched in the last two weeks with any ratings at all.

### The well-built but quiet group

Facet and Widget Ninja each have 2 ratings. Facet has the strongest data integrations and background painting. Widget Ninja has a full editor plus gallery. Neither has converted that into visible scale yet.

### The zero-signal group

Tilekit (187 days), Widgen (169 days), Fangle (8 days), twidge (9 days), Widgetica/Widgify (1 day), WidgetAI Faris (23 days), MiniForge (15 days), and EvoWidget (153 days) have 0 or 1 ratings. The older ones have had time to find users and have not. The newest ones are simply too early.

## Feature comparison

| App | Chat refine | Data sources | Sizes | Standout |
|---|---|---|---|---|
| WidgetAI | Yes | Weather, health, calendar, stocks, GitHub, RSS, HTTP APIs | Small, medium | Most complete builder and template library |
| Facet | Yes | 100+ apps, Gmail, Notion, GitHub, Plaid, RSS | Small to large, Lock Screen | AI paints matching backgrounds |
| Glance | Yes, plus MCP | Google Calendar, GitHub, YouTube, weather, reminders, steps, RSS/API | Up to extra large | ChatGPT/Claude can build widgets via MCP |
| Tilekit | Yes | Calendar, reminders, health, photos, contacts, shortcuts | Small, medium | On-device data, Siri phrases, interactive widgets |
| Widgen | Yes, plus editor | 55+ live tokens, weather, health, stocks, calendar | Small to extra large | On-device AI, full layer editor |
| Widgee | Yes | Weather, calendar, to-dos, steps, countdowns | Not stated | No account required, fast chat loop |
| Widget Ninja | Yes, plus editor | Calendar, weather, countdowns, steps, sleep | Not stated | Gallery plus manual layer editor |
| Fangle | Yes | Countdowns, birthdays, weather | Home and Lock Screen, Watch, Mac | Illustrated scene widgets |
| twidge | Yes | 1,000+ app integrations | Not stated | Sharing and team widgets |
| MiniForge | Yes | Your own connected AI service | Not stated | Widget or interactive page from one sentence |

## More apps found in the second sweep

- **Widgee - AI Widgets** (id 6833725514): a genuine prompt-to-widget app with chat refinement, no account, 3 ratings in 9 days. This was missing from the first list.
- **Ourlit: Home Screen Widgets** (id 6795436853): one sentence becomes a suggested widget type, layout, colors and copy. Released August 2, 2026, 0 ratings, under 5k downloads. Missing from the first pass because it did not rank for the US search terms used then.
- **Widgetica** now appears in Sensor Tower as **Widgify: AI Widgets** (id 6836808845). Same app, renamed.
- **Pandra** is an AI widget studio demo from a 2026 hackathon. It is not on the App Store, so it is excluded.
- **Widgeteer** builds website widgets, not iOS widgets. Excluded.

## Adjacent, not the same category

These are AI widget apps, but they do not design the layout from a prompt:

- AI Widgets (id 1658629151): AI art or AI chat inside a widget. 3 ratings.
- AI Widget Daily (id 6759407443): AI-written daily facts and vocabulary. 0 ratings.
- My AI Widget (id 6791582261): AI news briefings. 0 ratings.
- Ai AnyText (id 6741577766): AI text on the Lock Screen. 182 ratings, the highest in this group.
- Preen Display (id 6787357107): your coding agent builds widgets through a Mac hub. 1 rating.
- 00Widget (id 6764778433): agent status cards over MCP. 0 ratings.
- Scripting (id 6479691128): JavaScript and TypeScript with an AI coding agent. 163 ratings.
- stupid widgets (id 6801876765): Scriptable-compatible JavaScript with a ChatGPT assistant. 0 ratings.

The two adjacent apps with real rating volume are Ai AnyText (182) and Scripting (163). They are not prompt-to-widget builders, but they show that AI plus widgets can find an audience when the use case is narrow and the app has been live for a year or more.

## How complete is this list

Not complete, and not provable from the outside. App Store search only returns apps that rank for the terms used. I ran about 60 English terms across the US, UK, Canada, Australia, Germany and Japan stores, plus 12 localized terms in Japanese, Chinese, Korean, German, French and Spanish, and checked Sensor Tower's related apps for WidgetAI.

That surfaced Ourlit, which the first pass missed. It did not surface a second unknown app with real traction.

Apps are easy to miss when they:

- use no "AI" or "widget" in their metadata,
- are localized in a language I did not search,
- are only live outside the US,
- are in TestFlight or a web app,
- or generate widgets through Shortcuts rather than a native builder.

So the honest count is "at least 14", not "exactly 14". The popularity conclusion does not change: every app I could measure is below 5k downloads and $5k revenue per month.

## Caveats

- Sensor Tower's free account only exposes bucket-level download and revenue estimates. The smallest bucket is <5k, so the whole category lands in one bucket. The data cannot rank these apps against each other. A paid Sensor Tower plan would give exact modeled estimates.
- App Store rating counts are a lagging signal. Most users never rate.
- Sensor Tower rate-limited after about a dozen app lookups on the free account. AppSprint returned the same smallest bucket for the three affected apps.
- Launch dates are from Apple and may differ from the first public release by a few days.

## Bottom line

If you want the most mature prompt-to-widget app today, use **WidgetAI**. If you want the AI-agent angle, use **Glance**. If you want on-device privacy, look at **Widgen** or **Tilekit**. If you want to watch the newest challenger, watch **Widgee**.

The category is still small enough that a well-built new app could take the lead. None of the current apps has separated from the pack.
