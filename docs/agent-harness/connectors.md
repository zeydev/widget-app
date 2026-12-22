# Sill connector library (proposed)

Status: Draft. Companion to `design.md`, answering open question 1.

Sill connectors exist only to **display** data. There are no workflows and no automation, and v1 has no write actions. A connector makes this list only if it gives a glanceable number, status, or short list that changes daily or faster.

Source of the candidate pool: Claude's connector directory, ranked snapshots from Dec 8 and Dec 21, 2026 (unofficial trackers; claude.ai/directory needs sign-in). "In Claude dir" means a remote MCP connector exists there. Whether each server accepts a third-party client like Sill is unverified until we test the OAuth flow. Google's and Microsoft's connectors in Claude are built by Anthropic or by the vendor for Claude, and may not be open to us. Those rows say "verify" or name a fallback.

## Final list

### Connectors (sign in once, 40)

Ordered by popularity times widget value.

1. Google Calendar
2. Gmail
3. Microsoft 365 (Outlook mail + calendar)
4. Google Sheets
5. Notion
6. Spotify
7. Apple Music (MusicKit, on device, native like Photos)
8. Strava
9. athletedata (Garmin, WHOOP, Oura, 40+ wearables)
10. Fitbit
11. Todoist
12. Slack
13. YouTube
14. GitHub
15. Google Drive
16. Asana
17. Linear
18. Trello
19. ClickUp
20. Airtable
21. TickTick
22. Atlassian (Jira)
23. monday.com
24. Stripe
25. Shopify
26. Coinbase
27. Interactive Brokers
28. YNAB
29. Splitwise
30. Zoom
31. Granola
32. Calendly
33. Twitch
34. Last.fm
35. Trakt
36. Steam
37. Home Assistant (official MCP server)
38. Readwise
39. Booking.com
40. Zapier (bridge to anything else)

Plus paste-your-own MCP URL.

### Built-in public sources (no sign-in, through `web`)

Crypto prices, stock quotes, exchange rates, sports scores and next match, F1 (OpenF1), chess ratings (Chess.com, Lichess), flight status, transit departures, air quality and pollen, tides and surf, earthquakes, NASA picture of the day, Hacker News top story, Wikipedia on this day.

### No API, with a workaround

- Writes to Apple Health, so it's already readable: MyFitnessPal, Nike Run Club, AllTrails, Peloton
- Shortcut feed or tap-to-log: Duolingo, Goodreads, Letterboxd, Headspace, Calm, Things 3, Day One, Bear
- Business or creator accounts only: Instagram, TikTok
- Skip: X, Reddit (paid or closed), WhatsApp, iMessage, Telegram chats, Kindle, Audible

## Already native (no connector needed)

Calendar (on-device accounts), Reminders, Health, Weather, Sun, Location, Contacts birthdays, Photos, Motion, Battery, Shortcut and share-sheet feed, any public JSON URL (`web`), tap-to-log (`state`). The connector library must never duplicate these. The agent prefers native first.

## Launch set (v1)

| Connector | Widgets | Route | Notes |
|---|---|---|---|
| Google Calendar | Next meeting, free time left, week at a glance | Verify open MCP; else hosted aggregator | Only for accounts not added to iOS Calendar |
| Microsoft 365 (Outlook calendar + mail) | Next meeting, unread from VIPs, morning digest | Verify; else aggregator | Work accounts often aren't on the phone |
| Gmail | Morning digest, unread count, "waiting on reply" | Hosted aggregator | Restricted Google scope, which needs a security assessment if we go direct |
| Google Sheets | Any tracked number: lifts, savings, habits, sales | Verify; else aggregator | The catch-all "I track it in a sheet" |
| Notion | Today's tasks, reading list, database counts, habit streaks | In Claude dir (Notion) | |
| Todoist | Today, overdue count, next task | In Claude dir (Doist) | |
| Linear | My open issues, cycle progress | In Claude dir | |
| Asana | My tasks due today, project progress | In Claude dir | |
| Trello | Cards in a list, board progress | In Claude dir | |
| ClickUp | Tasks today, sprint progress | In Claude dir | |
| Airtable | Any base as a list or total | In Claude dir | |
| Strava | Week distance, streak, last activity | In Claude dir (Strava, Inc.) | |
| athletedata | Recovery or sleep score from Garmin, WHOOP, Oura, training load | In Claude dir (HealthspanOS) | One connector covers 40+ wearables |
| Spotify | Now playing, top artist or track this week | In Claude dir, no login needed for recommendations | Listening history needs user auth; verify scope |
| Stripe | Revenue today and this month, new customers | In Claude dir | |
| Shopify | Orders and sales today | In Claude dir | |
| Slack | Unread mentions, one channel's last message | In Claude dir | Read-only scopes only |

## Wave 2

| Connector | Widgets | Route |
|---|---|---|
| Atlassian (Jira, Confluence) | My open tickets, sprint burndown | In Claude dir |
| monday.com | Board status counts | In Claude dir |
| Zoom / Granola / Fathom / Fireflies | Last meeting's action items, next call | In Claude dir |
| Calendly | Bookings today, next booking | In Claude dir |
| Dropbox / Box / Google Drive | Recent files, storage used | In Claude dir |
| Interactive Brokers | Portfolio value, day change | In Claude dir |
| Alpha Vantage | Stock and FX prices, watchlist | In Claude dir (API key) |
| Xero / QuickBooks | Cash balance, unpaid invoices | In Claude dir |
| HubSpot / Pipedrive / Salesforce | Deals closing this week, pipeline total | In Claude dir |
| vidIQ / Metricool / Buffer | Subscribers, followers, scheduled posts | In Claude dir |
| PostHog / Sentry / Vercel / Datadog | DAU, errors today, deploy status | In Claude dir |
| Booking.com / Expedia | Next trip countdown | In Claude dir (search-oriented; verify booking access) |
| Intercom | Open conversations | In Claude dir |

## Not in the Claude snapshots, but strong widget sources

Checked only against the two top lists; each needs its own check.

| Source | Widgets | Likely route |
|---|---|---|
| GitHub | Open PRs, review requests, contribution streak | Official GitHub MCP server, or `web` with a token |
| YNAB | Budget left this month, category balances | Aggregator or `web` |
| Oura / WHOOP / Garmin direct | Readiness, strain, body battery | athletedata covers these first |
| Withings | Weight trend | Aggregator |
| Duolingo, Goodreads, Letterboxd | Streak, reading goal, films this year | No reliable public API; Shortcut feed or `state` |

## Bridges (one connection, many apps)

Zapier, Make, n8n. These are display-only uses where they let a user pipe an unsupported app's value into a widget. Offer them as advanced options, with paste-your-own MCP URL beside them.

## Excluded

Creation tools (Canva, Figma, Adobe, Gamma, ElevenLabs, HeyGen, OpusClip, Picsart, Lovable, Wix, Webflow, WordPress), infrastructure admin (Supabase, Cloudflare, Netlify, Hostinger, Snowflake, BigQuery, NetSuite), research databases (PubMed, ChEMBL, bioRxiv, Clinical Trials, Consensus), docs search (Context7, Microsoft Learn, Exa, Firecrawl), and lead or SEO tools (Apollo, Semrush, Ahrefs, Klaviyo, Supermetrics, Windsor.ai). They make things, administer things, or search things. They don't give a value worth glancing at.

## Before building, verify per connector

1. The remote MCP URL accepts a third-party OAuth client (CIMD or dynamic registration) with a Sill redirect.
2. Read-only tools exist for the widget values above (`readOnlyHint`).
3. Terms allow server-side scheduled reads and display.
4. Rate limits fit a 15-minute minimum refresh.

## Probe results (2026-12-21)

An unauthenticated `initialize` was sent to each guessed MCP URL, then Protected Resource Metadata and authorization server metadata were read. DCR = dynamic client registration, CIMD = client ID metadata documents, S256 = PKCE advertised. A failed guess (404, DNS) means the URL was wrong, not that no server exists.

| Result | Connectors |
|---|---|
| Plug-and-play (PRM + DCR or CIMD + S256) | Notion, Linear, Todoist, Airtable, monday.com, ClickUp, Granola, Atlassian, Stripe, Zapier, Calendly, Readwise (also Canva, Sentry, Dropbox) |
| Works, but S256 not advertised (spec says refuse; check with vendor) | Strava |
| Server exists, needs Sill registered as an OAuth app once | Asana, GitHub, Slack, Box, Google (Calendar, Gmail, Sheets, Drive) |
| URL guess failed, find the real endpoint | Spotify, Zoom, Trello, Shopify, Booking.com, Coinbase, Fitbit, YNAB, Microsoft 365 |
| Not probed (no known MCP) | YouTube, Twitch, Last.fm, Trakt, Steam, Splitwise, TickTick, Interactive Brokers, athletedata |
| Native or user-hosted | Apple Music (MusicKit), Home Assistant (user's own instance URL) |

### Follow-up (2026-12-21, registering Sill)

- Catalog trimmed to 23 entries: dead ends (Gmail and Drive need a restricted-scope security assessment; Strava, Coinbase, YNAB, Spotify only admit approved clients; Microsoft 365, Shopify, Booking.com, and the adapter-only entertainment and finance apps) were removed. Planned additions: Google Calendar and Sheets (Sheets via drive.file and the picker), Apple Music (MusicKit), Oura (API v2 adapter; it has no hosted MCP).

- Registered as Sill: Asana (MCP app), Zoom (Marketplace general app, 12 read scopes), Slack (manifest app, 23 user read scopes, internal to the Sill workspace). Credentials live in the `SILL_CONNECTOR_CLIENTS` secret only.
- Slack: only Marketplace and internal apps may call the Slack MCP server, so other workspaces need a Slack Marketplace listing (review takes weeks; needs hosted privacy, support and landing pages). Public distribution without a listing is blocked, so it stays off. The app also needs "Enable Slack MCP Server" under Agents, and its token endpoint takes only `client_secret_post`. Verified end to end on the desktop bridge: 17 read-only tools.
- Spotify: removed from the catalog. Its MCP pilot only admits Spotify-approved clients (`403 RBAC: access denied`), and the Web API caps development apps at 5 users with a Premium owner. Extended access needs a registered business with 250k monthly users.
- athletedata: `https://mcp.athletedata.health/mcp`, DCR and CIMD, S256, accepts `sill://` redirects. Now `ready`. Users need a paid athletedata account.
- Strava: DCR only accepts allowlisted redirects (Claude's works, Sill's is refused), and the API app page needs a paid Strava subscription.
- Microsoft 365 (Work IQ): work accounts only, `organizations` authority, scope `WorkIQAgent.Ask`, needs an Entra app plus each tenant's admin consent.
- GitHub: OAuth app not created yet (blocked on GitHub Mobile 2FA approval).
