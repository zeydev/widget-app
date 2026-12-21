// Builds App/Assets.xcassets/Connectors/connector-<id>.imageset for every
// catalog connector.
//
//   node scripts/build-connector-logos.mjs <path to simple-icons package>
//
// Glyphs come from Simple Icons (CC0, https://simpleicons.org), stored as
// template SVGs the app tints white on the brand color tile. Brands Simple
// Icons does not carry use the company's own App Store icon (full color,
// shown as is). Brand marks identify the service the user connects to; they
// are trademarks of their owners.

import { mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { CONNECTORS } from "../ai/connectors/catalog.ts";

const SLUGS = {
  googlecalendar: "googlecalendar", gmail: "gmail", googlesheets: "googlesheets", notion: "notion",
  spotify: "spotify", applemusic: "applemusic", strava: "strava", fitbit: "fitbit", todoist: "todoist",
  youtube: "youtube", github: "github", googledrive: "googledrive", asana: "asana", linear: "linear",
  trello: "trello", clickup: "clickup", airtable: "airtable", ticktick: "ticktick", jira: "jira",
  stripe: "stripe", shopify: "shopify", coinbase: "coinbase", zoom: "zoom", calendly: "calendly",
  twitch: "twitch", lastfm: "lastdotfm", trakt: "trakt", steam: "steam", homeassistant: "homeassistant",
  booking: "bookingdotcom", zapier: "zapier",
};

// App Store icons for brands Simple Icons does not carry: search term and
// the seller that must match, so a look-alike app is never picked.
const APP_STORE = {
  microsoft365: ["Microsoft Outlook", "Microsoft Corporation"],
  slack: ["Slack", "SLACK TECHNOLOGIES L.L.C."],
  monday: ["monday.com", "monday.com"],
  interactivebrokers: ["IBKR Mobile", "Interactive Brokers LLC"],
  ynab: ["YNAB", "You Need A Budget LLC"],
  splitwise: ["Splitwise", "Splitwise"],
  granola: ["Granola AI Meeting Notes", "Granola inc"],
  readwise: ["Readwise Reader", "Readwise, Inc"],
  athletedata: ["athletedata", "HealthspanOS AG"],
};

const simpleIcons = process.argv[2];
if (!simpleIcons) {
  console.error("Usage: node scripts/build-connector-logos.mjs <simple-icons package dir>");
  process.exit(1);
}

const out = resolve("App/Assets.xcassets/Connectors");
await rm(out, { recursive: true, force: true });
await mkdir(out, { recursive: true });
await writeFile(join(out, "Contents.json"), JSON.stringify({ info: { author: "xcode", version: 1 }, properties: { "provides-namespace": false } }, null, 2) + "\n");

async function appStoreIcon([term, seller]) {
  const search = `https://itunes.apple.com/search?entity=software&country=us&limit=10&term=${encodeURIComponent(term)}`;
  const results = (await (await fetch(search, { signal: AbortSignal.timeout(20_000) })).json()).results ?? [];
  const app = results.find((r) => (r.sellerName ?? "").toLowerCase().startsWith(seller.toLowerCase()));
  if (!app?.artworkUrl512) return undefined;
  const response = await fetch(app.artworkUrl512.replace(/512x512bb\.jpg$/, "256x256bb.png"), { signal: AbortSignal.timeout(20_000) });
  return response.ok ? Buffer.from(await response.arrayBuffer()) : undefined;
}

const missing = [];
for (const connector of CONNECTORS) {
  const dir = join(out, `connector-${connector.id}.imageset`);
  const slug = SLUGS[connector.id];
  if (slug) {
    await mkdir(dir, { recursive: true });
    await writeFile(join(dir, `${connector.id}.svg`), await readFile(join(simpleIcons, "icons", `${slug}.svg`)));
    await writeFile(join(dir, "Contents.json"), JSON.stringify({
      images: [{ filename: `${connector.id}.svg`, idiom: "universal" }],
      info: { author: "xcode", version: 1 },
      properties: { "preserves-vector-representation": true, "template-rendering-intent": "template" },
    }, null, 2) + "\n");
    continue;
  }
  const png = APP_STORE[connector.id] ? await appStoreIcon(APP_STORE[connector.id]) : undefined;
  if (!png) {
    missing.push(connector.id);
    continue;
  }
  await mkdir(dir, { recursive: true });
  await writeFile(join(dir, `${connector.id}.png`), png);
  await writeFile(join(dir, "Contents.json"), JSON.stringify({
    images: [{ filename: `${connector.id}.png`, idiom: "universal" }],
    info: { author: "xcode", version: 1 },
    properties: { "template-rendering-intent": "original" },
  }, null, 2) + "\n");
}
console.log(`Wrote ${CONNECTORS.length - missing.length} logos to ${out}`);
if (missing.length) console.log(`No logo (the app shows the initial): ${missing.join(", ")}`);
