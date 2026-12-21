// The connector library: what Sill can read for widgets and how each source
// connects. Display only, no write actions. Source of truth for the server
// (bridge and Supabase) and, through GET /connectors, for the app screen.
//
// kind:
//   ready      remote MCP with discovery + dynamic registration + PKCE S256
//   needs-app  remote MCP exists, but Sill must be registered with the
//              provider first (or the provider allowlists clients)
//   adapter    no usable MCP; a small REST adapter is planned
//   native     read on device, no server
//   custom     the user supplies their own server URL
//
// redirect: "app" when the server accepted `sill://connectors/callback` in a
// registration probe (2026-12-21); "https" when it insists on HTTPS and needs
// the bouncer page; undefined when untested. Every "ready" entry passed a real
// sign-in start (discovery, registration, PKCE authorize URL) on 2026-12-21.

export type ConnectorKind = "ready" | "needs-app" | "adapter" | "native" | "custom";

export type Connector = {
  id: string;
  name: string;
  kind: ConnectorKind;
  /** Remote MCP endpoint, when one exists. */
  url?: string;
  redirect?: "app" | "https";
  /** Brand color for the logo tile, hex without #. */
  color: string;
  /**
   * "glyph": a white template mark on the brand color tile (Simple Icons).
   * "app": the company's full-color App Store icon, shown as is.
   */
  logo: "glyph" | "app";
  /** What it gives a widget; shown under the name and in the agent catalog. */
  gives: string;
  note?: string;
};

export const CONNECTORS: Connector[] = [
  { id: "googlecalendar", name: "Google Calendar", kind: "needs-app", color: "4285F4", logo: "glyph", gives: "Next meeting, free time left, week at a glance", note: "Needs a Google Cloud OAuth app and verification." },
  { id: "gmail", name: "Gmail", kind: "needs-app", color: "EA4335", logo: "glyph", gives: "Morning digest, unread from people you pick", note: "Restricted Google scope; needs a security assessment before launch." },
  { id: "microsoft365", name: "Microsoft 365", kind: "needs-app", url: "https://workiq.svc.cloud.microsoft/mcp", color: "D83B01", logo: "app", gives: "Outlook mail and calendar for work accounts", note: "Work IQ: Entra app plus tenant admin consent. Personal Outlook needs a Graph adapter." },
  { id: "googlesheets", name: "Google Sheets", kind: "needs-app", color: "34A853", logo: "glyph", gives: "Any number you track in a sheet", note: "Same Google OAuth app as Calendar." },
  { id: "notion", name: "Notion", kind: "ready", url: "https://mcp.notion.com/mcp", redirect: "app", color: "000000", logo: "glyph", gives: "Tasks, reading lists, database counts" },
  { id: "spotify", name: "Spotify", kind: "needs-app", url: "https://mcp-gateway-external-pilot.spotify.net/mcp", color: "1DB954", logo: "glyph", gives: "Now playing, top artist this week", note: "Pilot gateway with no self-registration; Web API adapter as fallback." },
  { id: "applemusic", name: "Apple Music", kind: "native", color: "FA243C", logo: "glyph", gives: "Recently played, top songs", note: "MusicKit on device." },
  { id: "strava", name: "Strava", kind: "needs-app", url: "https://mcp.strava.com/mcp", color: "FC4C02", logo: "glyph", gives: "Week distance, streak, last activity", note: "Registration refused and PKCE S256 not advertised." },
  { id: "athletedata", name: "athletedata", kind: "ready", url: "https://mcp.athletedata.health/mcp", redirect: "app", color: "111111", logo: "app", gives: "Garmin, WHOOP and Oura recovery and sleep", note: "Paid athletedata account required." },
  { id: "fitbit", name: "Fitbit", kind: "adapter", color: "00B0B9", logo: "glyph", gives: "Steps, sleep, readiness", note: "Google Health API; Fitbit Web API is retiring." },
  { id: "todoist", name: "Todoist", kind: "ready", url: "https://ai.todoist.net/mcp", redirect: "app", color: "E44332", logo: "glyph", gives: "Today, overdue count, next task" },
  { id: "slack", name: "Slack", kind: "needs-app", url: "https://mcp.slack.com/mcp", color: "4A154B", logo: "app", gives: "Unread mentions, a channel's last message" },
  { id: "youtube", name: "YouTube", kind: "adapter", color: "FF0000", logo: "glyph", gives: "Subscribers, latest video views" },
  { id: "github", name: "GitHub", kind: "needs-app", url: "https://api.githubcopilot.com/mcp/", color: "181717", logo: "glyph", gives: "Open PRs, review requests, streak" },
  { id: "googledrive", name: "Google Drive", kind: "needs-app", color: "4285F4", logo: "glyph", gives: "Recent files, storage used" },
  { id: "asana", name: "Asana", kind: "needs-app", url: "https://mcp.asana.com/v2/mcp", color: "F06A6A", logo: "glyph", gives: "Tasks due today, project progress" },
  { id: "linear", name: "Linear", kind: "ready", url: "https://mcp.linear.app/mcp", redirect: "app", color: "5E6AD2", logo: "glyph", gives: "My issues, cycle progress" },
  { id: "trello", name: "Trello", kind: "ready", url: "https://mcp.trello.com/v1", redirect: "app", color: "0052CC", logo: "glyph", gives: "Cards in a list, board progress" },
  { id: "clickup", name: "ClickUp", kind: "ready", url: "https://mcp.clickup.com/mcp", redirect: "app", color: "7B68EE", logo: "glyph", gives: "Tasks today, sprint progress" },
  { id: "airtable", name: "Airtable", kind: "ready", url: "https://mcp.airtable.com/mcp", redirect: "https", color: "18BFFF", logo: "glyph", gives: "Any base as a list or total" },
  { id: "ticktick", name: "TickTick", kind: "adapter", color: "4772FA", logo: "glyph", gives: "Today's tasks, habit streaks" },
  { id: "jira", name: "Jira", kind: "ready", url: "https://mcp.atlassian.com/v1/mcp", redirect: "app", color: "0052CC", logo: "glyph", gives: "My tickets, sprint progress" },
  { id: "monday", name: "monday.com", kind: "ready", url: "https://mcp.monday.com/mcp", redirect: "https", color: "FF3D57", logo: "app", gives: "Board status counts" },
  { id: "stripe", name: "Stripe", kind: "ready", url: "https://mcp.stripe.com", redirect: "https", color: "635BFF", logo: "glyph", gives: "Revenue today and this month" },
  { id: "shopify", name: "Shopify", kind: "needs-app", color: "7AB55C", logo: "glyph", gives: "Orders and sales today", note: "Customer MCP is per store and needs app approval; no hosted Admin MCP." },
  { id: "coinbase", name: "Coinbase", kind: "needs-app", url: "https://agents.coinbase.com/mcp", color: "0052FF", logo: "glyph", gives: "Portfolio value", note: "Allowlisted clients only." },
  { id: "interactivebrokers", name: "Interactive Brokers", kind: "adapter", color: "D81222", logo: "app", gives: "Portfolio value, day change" },
  { id: "ynab", name: "YNAB", kind: "needs-app", url: "https://api.ynab.com/mcp", color: "3B5EDA", logo: "app", gives: "Budget left this month, category balances", note: "Registration works but YNAB allowlists MCP clients (\"Redirect URI is not an allowed MCP client\")." },
  { id: "splitwise", name: "Splitwise", kind: "adapter", color: "1AC29F", logo: "app", gives: "Who owes whom" },
  { id: "zoom", name: "Zoom", kind: "needs-app", url: "https://mcp.zoom.us/mcp/zoom/streamable", color: "0B5CFF", logo: "glyph", gives: "Next call, last meeting's action items", note: "Needs a Zoom Marketplace app with a client secret." },
  { id: "granola", name: "Granola", kind: "ready", url: "https://mcp.granola.ai/mcp", redirect: "app", color: "1F3B2D", logo: "app", gives: "Meeting notes and action items" },
  { id: "calendly", name: "Calendly", kind: "ready", url: "https://mcp.calendly.com", redirect: "https", color: "006BFF", logo: "glyph", gives: "Bookings today, next booking" },
  { id: "twitch", name: "Twitch", kind: "adapter", color: "9146FF", logo: "glyph", gives: "Is a streamer live, follower count" },
  { id: "lastfm", name: "Last.fm", kind: "adapter", color: "D51007", logo: "glyph", gives: "Scrobbles this week, top artist" },
  { id: "trakt", name: "Trakt", kind: "adapter", color: "ED1C24", logo: "glyph", gives: "Next episode, watch streak" },
  { id: "steam", name: "Steam", kind: "adapter", color: "000000", logo: "glyph", gives: "Hours played, friends online" },
  { id: "homeassistant", name: "Home Assistant", kind: "custom", color: "18BCF2", logo: "glyph", gives: "Any smart home sensor", note: "Paste your instance's MCP URL." },
  { id: "readwise", name: "Readwise", kind: "ready", url: "https://mcp.readwise.io/mcp", redirect: "app", color: "000000", logo: "app", gives: "Daily highlight, unread saves" },
  { id: "booking", name: "Booking.com", kind: "needs-app", color: "003580", logo: "glyph", gives: "Next trip countdown", note: "Partner-only Demand API MCP." },
  { id: "zapier", name: "Zapier", kind: "ready", url: "https://mcp.zapier.com/api/mcp/mcp", redirect: "https", color: "FF4F00", logo: "glyph", gives: "Values from thousands of other apps" },
];

export function connectorById(id: string): Connector | undefined {
  return CONNECTORS.find((connector) => connector.id === id);
}
