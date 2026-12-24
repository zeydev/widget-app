// Free public sources that need no key and were checked live. The data step
// tries these before searching. `npm run live -- sources` tests every one.
// The phone reads basic weather itself. The forecast source covers the rest.
//
// `example` must answer today. `path` must exist in the answer.

export type PublicSource = { topic: string; url: string; example: string; path: string; note?: string; fields?: { name: string; before: string; after: string }[]; columns?: string[] };

export const PUBLIC_SOURCES: PublicSource[] = [
  {
    topic: "Coordinates of a city or place anywhere", path: "results[0].latitude",
    url: "https://geocoding-api.open-meteo.com/v1/search?name=<place>&count=3&language=en&format=json",
    example: "https://geocoding-api.open-meteo.com/v1/search?name=Manila&count=3&language=en&format=json",
    note: "Only to find the coordinates. Leave this result out of use.",
  },
  {
    topic: "Weather anywhere, all in one: now, the next 12 hours and today's high and low, with rain chance, wind, humidity, feels like", path: "hourly.precipitation_probability[0]",
    url: "https://api.open-meteo.com/v1/forecast?latitude=<lat>&longitude=<lon>&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code&hourly=temperature_2m,precipitation_probability,weather_code&forecast_hours=12&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto",
    example: "https://api.open-meteo.com/v1/forecast?latitude=14.6&longitude=120.98&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code&hourly=temperature_2m,precipitation_probability,weather_code&forecast_hours=12&daily=temperature_2m_max,temperature_2m_min&forecast_days=1&timezone=auto",
    note: "The hourly lists run in parallel from the current hour. Times are local to the place. weather_code 0 or 1 is Clear, never Sunny, because it can be night. For several cities make one call with their coordinates in the same order, latitude=35.7,51.5&longitude=139.7,-0.1: the answer is a list, [0] for the first city. Add temperature_unit=fahrenheit only when asked or for a US place.",
  },
  {
    topic: "Daily forecast anywhere, up to 16 days: high, low, rain chance, UV", path: "daily.temperature_2m_max[0]",
    url: "https://api.open-meteo.com/v1/forecast?latitude=<lat>&longitude=<lon>&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max&forecast_days=7&timezone=auto",
    example: "https://api.open-meteo.com/v1/forecast?latitude=14.6&longitude=120.98&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max&forecast_days=7&timezone=auto",
    note: "The daily lists run in parallel from today, so a position is a different weekday tomorrow. For a weekend or a named day, map the whole lists and pick rows by their date.",
  },
  {
    topic: "Crypto prices and 24 h change", path: "bitcoin.usd",
    url: "https://api.coingecko.com/api/v3/simple/price?ids=<coin ids, comma separated>&vs_currencies=usd&include_24hr_change=true",
    example: "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd&include_24hr_change=true",
  },
  {
    topic: "Crypto price history", path: "prices",
    url: "https://api.coingecko.com/api/v3/coins/<coin id>/market_chart?vs_currency=usd&days=7&interval=daily",
    example: "https://api.coingecko.com/api/v3/coins/bitcoin/market_chart?vs_currency=usd&days=7&interval=daily",
  },
  {
    topic: "Currency exchange rates (daily, central banks)", path: "rates",
    url: "https://api.frankfurter.dev/v1/latest?base=<USD>&symbols=<PHP,EUR>",
    example: "https://api.frankfurter.dev/v1/latest?base=USD&symbols=PHP,EUR",
  },
  {
    topic: "Air quality and UV now, by coordinates", path: "current.us_aqi",
    url: "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=<lat>&longitude=<lon>&current=us_aqi,pm2_5,pm10,uv_index&timezone=auto",
    example: "https://air-quality-api.open-meteo.com/v1/air-quality?latitude=14.6&longitude=120.98&current=us_aqi,pm2_5,pm10,uv_index&timezone=auto",
  },
  {
    topic: "Formula 1 race calendar", path: "MRData.RaceTable.Races[0].raceName",
    url: "https://api.jolpi.ca/ergast/f1/<year>/races.json?limit=30", example: "https://api.jolpi.ca/ergast/f1/{yyyy}/races.json?limit=30",
    note: "For the next race use /ergast/f1/current/next.json. It is empty between seasons, then use next year's calendar, or if that is empty too, https://api.openf1.org/v1/meetings?year=<next year> with skip Testing and upcoming date_end: the whole season in order, with meeting_name, country_name, country_code, location and date_end, the day of the race. Show it as dateFormat(item.date_end, \"EEE, MMM d\", \"UTC\"), or it reads a day late in Asia, and never show its time. For flags add flag country_name. For some countries only, add match with their names, such as Italy | Spain.",
  },
  {
    topic: "Formula 1 driver standings", path: "MRData.StandingsTable.StandingsLists[0].DriverStandings",
    url: "https://api.jolpi.ca/ergast/f1/current/driverstandings.json?limit=10",
    example: "https://api.jolpi.ca/ergast/f1/current/driverstandings.json?limit=10",
  },
  {
    topic: "A team's next game, live score and last results: NBA, WNBA, NFL, MLB, NHL and big football leagues", path: "last.opponent",
    url: "https://site.web.api.espn.com/apis/site/v2/sports/<sport/league as in standings>/teams/<abbreviation such as gs, lal, ny, bos, kc>/schedule",
    example: "https://site.web.api.espn.com/apis/site/v2/sports/basketball/nba/teams/gs/schedule",
    note: "Answers { team, live, next, upcoming, last, results }. A game has date, opponent, opponentShort, place (Home or Away), venue, status, and once played score (this team's), opponentScore and result (Win, Loss or Draw). live is only there during a game, next only when one is planned. Football (soccer) needs the team's number instead of a code, such as 359 Arsenal, 360 Manchester United, 364 Liverpool, 363 Chelsea, 382 Manchester City, 83 Barcelona, 86 Real Madrid, and has its results here but its next games at the same address with ?fixture=true. Show dates with dateFormat.",
  },
  {
    topic: "Sports team id by name (any other league), needed for its games", path: "teams[0].idTeam",
    url: "https://www.thesportsdb.com/api/v1/json/123/searchteams.php?t=<team name>",
    example: "https://www.thesportsdb.com/api/v1/json/123/searchteams.php?t=Arsenal",
    note: "Only to find the id. Leave this result out of use.",
  },
  {
    topic: "A team's next game in any other league", path: "events[0].strEvent",
    url: "https://www.thesportsdb.com/api/v1/json/123/eventsnext.php?id=<team id>",
    example: "https://www.thesportsdb.com/api/v1/json/123/eventsnext.php?id=134867",
    note: "Show the start with dateFormat(x.strTimestamp, \"MMM d, h:mm a\"), never strTime, which is UTC. It lists one game. During a game that is the current one, with scores, and afterwards it moves to the next. That still counts as the answer: label it by its date, not as upcoming. It can be days behind, so prefer the ESPN schedule for the leagues it has.",
  },
  {
    topic: "Scores and games in one league on one day", path: "events",
    url: "https://www.thesportsdb.com/api/v1/json/123/eventsday.php?d={today}&l=<league id: 4387 NBA, 4391 NFL, 4424 MLB, 4380 NHL, 4328 Premier League, 4335 La Liga, 4480 Champions League>",
    example: "https://www.thesportsdb.com/api/v1/json/123/eventsday.php?d={today}&s=Basketball",
    note: "Gives up to 3 games. Show the start with dateFormat(x.strTimestamp, \"h:mm a\"), never strTime, which is UTC. Has intHomeScore and intAwayScore once a game starts. US evening games fall on the next UTC day. events is null on a day with no games, so show a no games line then.",
  },
  {
    topic: "Standings and league tables, every team, any big league", path: "tables[0].rows[0].team",
    url: "https://site.web.api.espn.com/apis/v2/sports/<basketball/nba, basketball/wnba, football/nfl, baseball/mlb, hockey/nhl, soccer/eng.1, soccer/esp.1, soccer/ita.1, soccer/ger.1, soccer/fra.1, soccer/uefa.champions, soccer/bra.1, soccer/bra.2 (Série B), soccer/por.1, soccer/ned.1, soccer/mex.1, soccer/usa.1, soccer/tur.1, soccer/arg.1, soccer/eng.2, rugby-league/3 for the NRL, rugby/180659 for the Six Nations, australian-football/afl>/standings?level=2",
    example: "https://site.web.api.espn.com/apis/v2/sports/basketball/nba/standings?level=2",
    note: "Answers { tables: [{ name, rows: [{ rank, team, short, code, W, L, PCT, GB }] }] }, best team first. NBA, NFL, NHL and MLB have one table per conference or league. Football has GP, W, D, L, GD and P for points. NHL has OTL and PTS. Set path, for example tables[0].rows. Always show team or short.",
  },
  {
    topic: "Electricity spot price in Finland today, hour by hour", path: "[0].PriceWithTax",
    url: "https://api.spot-hinta.fi/Today?priceResolution=60", example: "https://api.spot-hinta.fi/Today?priceResolution=60",
    note: "24 rows from midnight: DateTime, PriceWithTax in euros per kWh (times 100 is snt/kWh) and Rank, 1 for the cheapest hour. For tomorrow too use https://api.spot-hinta.fi/TodayAndDayForward?priceResolution=60; tomorrow's prices come out in the early afternoon.",
  },
  {
    topic: "Football (soccer) top scorers and assists of a league", path: "stats[0].leaders[0].athlete.displayName",
    url: "https://site.web.api.espn.com/apis/site/v2/sports/soccer/<league as in standings, such as eng.1>/statistics",
    example: "https://site.web.api.espn.com/apis/site/v2/sports/soccer/eng.1/statistics",
    note: "Always set limit and path: stats[0].leaders is goals, stats[1].leaders assists. Rows have value, athlete.displayName and athlete.team.displayName, in order. Count the rank yourself with index + 1.",
  },
  {
    topic: "Tennis world rankings, men (atp) and women (wta)", path: "rankings[0].ranks[0].athlete.displayName",
    url: "https://site.web.api.espn.com/apis/site/v2/sports/tennis/<atp or wta>/rankings",
    example: "https://site.web.api.espn.com/apis/site/v2/sports/tennis/atp/rankings",
    note: "Always set path rankings[0].ranks and limit. Rows have current (the rank), points, trend, athlete.displayName and athlete.flagAltText (the country).",
  },
  {
    topic: "CO2 in the air at Mauna Loa, yearly averages since 1959", path: "rows[0].mean",
    url: "https://gml.noaa.gov/webdata/ccgg/trends/co2/co2_annmean_mlo.csv",
    example: "https://gml.noaa.gov/webdata/ccgg/trends/co2/co2_annmean_mlo.csv",
    note: "Rows have year and mean (ppm). Set last to 10 for the last ten years. The newest daily value: https://global-warming.org/api/co2-api with path co2 and last 1, its cycle is the reading in ppm.",
  },
  {
    topic: "Arctic sea ice extent, daily since 1978", path: "rows[0].Extent",
    url: "https://noaadata.apps.nsidc.org/NOAA/G02135/north/daily/data/N_seaice_extent_daily_v4.0.csv",
    example: "https://noaadata.apps.nsidc.org/NOAA/G02135/north/daily/data/N_seaice_extent_daily_v4.0.csv",
    note: "Always set last, for example 1 for now or 90 for a chart of the season. Rows have Year, Month, Day and Extent in million square km. For the Antarctic write south and S_ in place of north and N_.",
  },
  {
    topic: "Share price on the Philippine Stock Exchange", path: "stocks[0].price.amount",
    url: "https://phisix-api3.appspot.com/stocks/<symbol, such as JFC, SM, BDO, ALI>.json",
    example: "https://phisix-api3.appspot.com/stocks/JFC.json",
    note: "In pesos. percentChange is today's change. It has no day high, low or previous close.",
  },
  {
    topic: "Chess ratings on Lichess", path: "perfs",
    url: "https://lichess.org/api/user/<username>", example: "https://lichess.org/api/user/thibault",
  },
  {
    topic: "Chess ratings on Chess.com", path: "chess_blitz.last.rating",
    url: "https://api.chess.com/pub/player/<username>/stats", example: "https://api.chess.com/pub/player/hikaru/stats",
  },
  {
    topic: "GitHub contributions in the last year", path: "total.lastYear",
    url: "https://github-contributions-api.jogruber.de/v4/<username>?y=last",
    example: "https://github-contributions-api.jogruber.de/v4/torvalds?y=last",
  },
  {
    topic: "Hacker News front page", path: "hits[0].title",
    url: "https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=8",
    example: "https://hn.algolia.com/api/v1/search?tags=front_page&hitsPerPage=8",
  },
  {
    topic: "TV, series and anime: the id of a show", path: "[0].show.id",
    url: "https://api.tvmaze.com/search/shows?q=<name>", example: "https://api.tvmaze.com/search/shows?q=one%20piece",
    note: "Only to find the id. Leave this result out of use. Anime and live action can share a name: check type and language.",
  },
  {
    topic: "TV, series and anime: the next and the last episode", path: "_embedded",
    url: "https://api.tvmaze.com/shows/<id>?embed[]=nextepisode&embed[]=previousepisode",
    example: "https://api.tvmaze.com/shows/1505?embed[]=nextepisode&embed[]=previousepisode",
    note: "Read _embedded.nextepisode: name, season, number, airstamp. It is absent when no date is set yet, then say so and show previousepisode as the last one.",
  },
  {
    topic: "YouTube channel id by name", path: "items[0].id",
    url: "https://api.socialcounts.org/youtube-live-subscriber-count/search/<name>", example: "https://api.socialcounts.org/youtube-live-subscriber-count/search/MrBeast",
    note: "Only to find the id. Leave this result out of use.",
  },
  {
    topic: "YouTube subscribers, views and videos of a channel", path: "counters.api.subscriberCount",
    url: "https://api.socialcounts.org/youtube-live-subscriber-count/<channel id>", example: "https://api.socialcounts.org/youtube-live-subscriber-count/UCX6OQ3DkcsbYNE6H8uQQuVA",
    note: "Use counters.api, the public rounded count. Private counts such as Instagram or TikTok are not here.",
  },
  {
    topic: "A Bible verse by reference, public domain translation", path: "text",
    url: "https://bible-api.com/<psalms 23:1>", example: "https://bible-api.com/psalms%2023:1",
    note: "For a verse of the day write several references and texts yourself as written, or use https://bible-api.com/data/web/random/<book code, such as PSA>, which gives random_verse and changes at every refresh.",
  },
  {
    topic: "News in Filipino (Tagalog)", path: "items[0].title",
    url: "https://www.bomboradyo.com/feed/", example: "https://www.bomboradyo.com/feed/",
  },
  {
    topic: "Next rocket launch, by any company", path: "results[0].net",
    url: "https://ll.thespacedevs.com/2.3.0/launches/upcoming/?limit=1&hide_recent_previous=true&mode=list&search=<SpaceX, or leave search out>",
    example: "https://ll.thespacedevs.com/2.3.0/launches/upcoming/?limit=1&hide_recent_previous=true&mode=list&search=SpaceX",
    note: "net is the planned time in UTC.",
  },
  {
    topic: "People in space right now", path: "count",
    url: "https://ll.thespacedevs.com/2.3.0/astronauts/?in_space=true&is_human=true&mode=list&limit=20",
    example: "https://ll.thespacedevs.com/2.3.0/astronauts/?in_space=true&is_human=true&mode=list&limit=20",
    note: "count is how many. results[].name are the names.",
  },
  {
    topic: "Distance from Earth to a planet, the Sun or the Moon today", path: "distance_au",
    url: "https://ssd.jpl.nasa.gov/api/horizons.api?format=text&COMMAND=%27<499>%27&OBJ_DATA=%27NO%27&MAKE_EPHEM=%27YES%27&EPHEM_TYPE=%27OBSERVER%27&CENTER=%27500@399%27&START_TIME=%27{today}%27&STOP_TIME=%27{today+1}%27&STEP_SIZE=%271d%27&QUANTITIES=%2720%27&CSV_FORMAT=%27YES%27",
    example: "https://ssd.jpl.nasa.gov/api/horizons.api?format=text&COMMAND=%27499%27&OBJ_DATA=%27NO%27&MAKE_EPHEM=%27YES%27&EPHEM_TYPE=%27OBSERVER%27&CENTER=%27500@399%27&START_TIME=%27{today}%27&STOP_TIME=%27{today+1}%27&STEP_SIZE=%271d%27&QUANTITIES=%2720%27&CSV_FORMAT=%27YES%27",
    fields: [{ name: "distance_au", before: "00:00, , ,", after: "," }],
    note: "Give fetch_source fields [{name: distance_au, before: \"00:00, , ,\", after: \",\"}]. 199 Mercury, 299 Venus, 499 Mars, 599 Jupiter, 699 Saturn, 10 the Sun, 301 the Moon. It is in AU and written as text: num() times 149597870.7 is km, times 8.3167 is light minutes.",
  },
  {
    topic: "High and low tides at any coast in the world", path: "next[0].time",
    url: "https://marine-api.open-meteo.com/v1/marine?latitude=<lat>&longitude=<lon>&hourly=sea_level_height_msl&forecast_days=3&timezone=auto",
    example: "https://marine-api.open-meteo.com/v1/marine?latitude=-33.89&longitude=151.28&hourly=sea_level_height_msl&forecast_days=3&timezone=auto",
    note: "Answers { nextHigh, nextLow, next, all }: each has type (High or Low), time in UTC and height in metres against mean sea level. Show times with the place's own time zone. It is a model, good to about half an hour, so write \"about\" or \"estimate\". Sea temperature: the same address with current=sea_surface_temperature in place of the hourly part.",
  },
  {
    topic: "Tides at a US station", path: "predictions[0].v",
    url: "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter?product=predictions&date=today&datum=MLLW&station=<id>&time_zone=lst_ldt&units=english&interval=hilo&format=json",
    example: "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter?product=predictions&date=today&datum=MLLW&station=9414290&time_zone=lst_ldt&units=english&interval=hilo&format=json",
  },
  {
    topic: "Typhoon or storm in the Philippines right now (PAGASA)", path: "status",
    url: "https://www.pagasa.dost.gov.ph/tropical-cyclone/severe-weather-bulletin",
    example: "https://www.pagasa.dost.gov.ph/tropical-cyclone/severe-weather-bulletin",
    fields: [{ name: "status", before: "Mindanao | Tropical Cyclone Bulletin |", after: "|" }],
    note: "Give fetch_source fields [{name: status, before: \"Mindanao | Tropical Cyclone Bulletin |\", after: \"|\"}]. \"No Active Tropical Cyclone\" is the answer when there is no storm, not a missing source: show \"No active typhoon\" as the hero, picked from the live status, and the live status itself when it says anything else. Do not fill the widget with ordinary weather instead.",
  },
  {
    topic: "PBA basketball standings, Philippines", path: "rows[0].W",
    url: "https://www.pba.ph/standings",
    example: "https://www.pba.ph/standings",
    columns: ["Teams", "W", "L", "PCT %"],
    note: "Give fetch_source columns [\"Teams\", \"W\", \"L\", \"PCT %\"]. That is Group A. Group B is the same call with table 2. For one team add match, such as GINEBRA. ESPN and TheSportsDB have no PBA rows.",
  },
  {
    topic: "Public holidays, the next ones in a country", path: "[0].date",
    url: "https://date.nager.at/api/v3/NextPublicHolidays/<two-letter country code>",
    example: "https://date.nager.at/api/v3/NextPublicHolidays/PH",
    note: "Only days still ahead, soonest first and across the new year, each with date and name. For the next few, map the whole list and show its first rows.",
  },
  {
    topic: "Earthquakes, significant in the last week", path: "metadata.count",
    url: "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_week.geojson",
    example: "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_week.geojson",
  },
  {
    topic: "The latest strong earthquake near a place", path: "features[0].properties.time",
    url: "https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson&orderby=time&limit=1&starttime={today-365}&minmagnitude=6&latitude=<lat>&longitude=<lon>&maxradiuskm=1000",
    example: "https://earthquake.usgs.gov/fdsnws/event/1/query?format=geojson&orderby=time&limit=1&starttime={today-365}&minmagnitude=6&latitude=36.2&longitude=138.3&maxradiuskm=1000",
    note: "properties.time is in milliseconds. Lower minmagnitude for smaller ones.",
  },
  {
    topic: "Wikipedia featured article and events on this day", path: "tfa.title",
    url: "https://en.wikipedia.org/api/rest_v1/feed/featured/{yyyy}/{mm}/{dd}",
    example: "https://en.wikipedia.org/api/rest_v1/feed/featured/{yyyy}/{mm}/{dd}",
    note: "The answer is large. Set path, for example tfa or onthisday.",
  },
];

export function catalogText(): string {
  return PUBLIC_SOURCES.map((s) => `- ${s.topic}: ${s.url}${s.note ? ` (${s.note})` : ""}`).join("\n");
}
