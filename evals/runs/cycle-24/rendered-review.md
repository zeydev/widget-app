# Cycle 24 rendered review

December 12, 2026. [Exact prompts](prompts.json). All 22 records observed `ember-go/muse-ember-1.1-free#max`. At 461.5 s elapsed from first start to last result, 19 passed first try, two passed after repair, and one failed during repair. The median was 39.2 s and p90 109.5 s. Cycle 23 recorded 43.7 s and 115.3 s on a different batch. This comparison does not isolate prompt efficiency.

The baseline produced recognizable renders in all 52 requested light and dark variants, including the candidate saved on the failed calendar create. The eval flagged two fit warnings, both contrast, and one separate path warning. The verdicts below use the original batch records and rendered evidence. The qualifying streak remains open for a new first pass.

| Widget | Sizes | Attempts | Seconds | Fit and rendered finding | Sheet |
| --- | --- | ---: | ---: | --- | ---: |
| Bookshop date | S | 1 | 30.1 | Clear serif day and weekday. Decorative rule is extra (P2). | 1 |
| Forest-green month calendar | L | 2 | 262.3 | Provider error during repair prevents a valid final (P0). Saved candidate rolls forward, with one contrast warning. | 1 |
| Winter cabin countdown | M | 1 | 41.0 | Clear count and date. Tree line stays in its own column. | 1 |
| Driving test countdown | S | 1 | 27.8 | Full event, date and unit stay legible. Small underline is extra (P2). | 1 |
| Bakery jobs | M | 1 | 40.6 | Three exact jobs and zero state. Repeats the zero state in words and numbers (P2). | 1 |
| Darned socks | S | 1 | 15.1 | Readable state and single check. “Both pairs” and “2 of 2” repeat (P2). | 1 |
| Printer fund | S | 1 | 14.7 | Correct 180 of 360 and half bar. | 1 |
| Restaurant costs | S/M/L | 2 | 121.8 | All amounts and 1,465 total preserved. Large bars are paired with explicit names and values. | 1 |
| Tomato pasta | L | 1 | 60.0 | Four ingredients and full footer fit. The red band does not communicate a recipe detail (P2). | 1 |
| Banana smoothie | S | 1 | 28.9 | Title, time and serving fit. Extra curved rule has no clear role (P2). | 1 |
| Badminton week | M | 1 | 34.9 | Exact sessions and intervening rest days fit, no invented scores. Left curve is ambiguous decoration (P2). | 2 |
| Stretching done | S | 1 | 24.8 | Check, completion and 12 minutes remain clear. | 2 |
| Snow country | L | 1 | 66.1 | Titles read and layered snow bands are smooth and clear of the itinerary. | 2 |
| Van kit | M | 1 | 70.9 | Four names fit. Path warning identifies the blocky dark vehicle motif. Its straight segments look deliberate, but the illustration is hard to recognize (P2). | 2 |
| Snow quote | S | 1 | 37.1 | Complete centered serif line. The snowflake suits the subject. | 2 |
| Two books left | M | 1 | 47.9 | Both full titles and authors fit. Clear count and separation. | 2 |
| Tallinn sample temperature | S | 1 | 20.8 | Hero temperature, sleet cue and visible sample label. The footer repeats sleet in words (P2). | 2 |
| Five-day Tallinn samples | L | 1 | 49.9 | Five relative days, labeled sample, with genuine conditions and temperatures. Header competes with the values (P2). | 2 |
| Embroidered stars | S | 1 | 39.2 | 5 of 12 and ring under half, with a recognizable star. Repeated embroidery caption (P2). | 2 |
| Guitar chords and drawing | S/M/L | 1 | 105.6 | Both full measure names, counts, ticks and ring survive every composition. Large repeats both summaries (P2). | 2 |
| Weekend slate edit | L | 3 | 109.5 | Requested slate colors and forest-green marker stay readable. One inherited contrast warning. | 3 |
| Cabin day edit | M | 1 | 16.9 | “Cabin day” appears beneath count, with full event, date, and pine line retained. | 3 |

The initial sheets are `%TEMP%/sill-c24-review/report-1.png` through `report-3.png`. Date-specific renders for the calendar pair and both Tallinn samples are under `%TEMP%/sill-c24-review/clock`. I checked January 1 after December, the six-row month of May 2027, and leap day in February 2028. The rolling calendar shows the correct grid and today marker in both modes. Tallinn's five-day forecast has no fixed day labels and stayed consistent at the January fixture. The full reference benchmark and diversity counts remain pending.

## Diagnosis and rerun

The calendar create reached the provider but failed while attempting a repair. Its saved render remains evidence, separate from the failed final. The recurring warning is also a checker issue. The marked numeral is drawn over a circle sibling in a conditional overlay, while the checker reports 1.08:1 against the general ground. The actual light and dark foreground/background pairs measure 5.28:1 and 7.66:1. Keep the warning in the baseline counts. Measuring the real local background consistently would avoid spending a repair on this case while preserving warnings for truly low-contrast numerals.

The calendar sequence is being replayed using the exact create and then the exact edit against its saved result. The broader speed experiment should track which repair triggers correspond to real visual defects. The per-call usage measurement must include rejected attempts before it can estimate production cost.
