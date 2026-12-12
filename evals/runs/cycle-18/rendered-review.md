# Cycle 18 rendered review

12 December 2026. Observed Ember `ember-go/muse-ember-1.1-free#max` on all 22 records. [Batch prompts](prompts.json) and [fidelity rerun prompts](fidelity-rerun-prompts.json).

All 22 finals were checker-valid, 20 first try and two after repair. Two finals had `foreach-axis` warnings. Reported automated fit was 22/22 because that metric counts overflow and contrast. Generation elapsed time was 330.6s, median per request was 32.3s, and p90 was 65.2s. I reviewed 52 light and dark renders. The report sheets are in `%TEMP%/sill-c18-review`.

| Brief | Size | Seconds | Finding | Sheet |
| --- | --- | ---: | --- | --- |
| Window-light date | S | 37.5 | Date and weekday read clearly. Month and year add context. | 1 |
| Rust month calendar | L | 65.2 | Calendar alignment and today highlight hold. | 1 |
| Island ferry | M | 20.6 | Count, event and date read cleanly. The binding contains an unsupplied 09:00 time even though the time is hidden. | 1 |
| Dentist appointment | S | 22.0 | Full name, count, unit and date fit in both appearances. | 1 |
| Balcony jobs | M | 33.9 | Correct tasks and completion count. Headline follows the preview clock instead of the requested Saturday schedule. | 1 |
| Six eggs | S | 32.3 | Two visible rows of three eggs and a check. The axis warning describes overflow that the screenshots do not show. | 1 |
| Headphones fund | S | 28.6 | One clean one-third bar and the requested dollar values. | 1 |
| Workshop costs | S/M/L | 83.2 | 1,270 total, four amounts and month scope hold. Three unlabeled medium bars resemble additional data. | 1 |
| Lemon garlic pasta | L | 31.8 | Name, four ingredients and readable footer. Adds quantities and preparation instructions the brief did not supply. | 1 |
| Peach smoothie | S | 33.4 | Name, duration and serving count fit. Decorative icon exceeds the minimal brief. | 1 |
| Running week | M | 47.3 | Named runs and intervening rest days read, with no invented pace. | 2 |
| Pilates completion | S | 13.6 | Check, duration and completion qualifier are unobscured. The earlier swim overlap did not recur here. | 2 |
| Spring garden itinerary | L | 42.5 | Both day names read, with smooth layered fill below them. | 2 |
| Picnic basket kit | M | 36.0 | Full header and four names fit. “4 items packed” invents a completion state. The warned checkerboard motif fits visually. | 2 |
| Lantern quote | S | 19.5 | Complete centered serif line, with an isolated last word. | 2 |
| Two books left | M | 36.5 | Titles and authors align and retain the monthly scope. | 2 |
| Dublin current weather | S | 13.5 | Large temperature and edge drizzle cue keep the primary fact clear. | 2 |
| Dublin five-day weather | L | 52.8 | Readable rows and dates at generation time. Advancing the clock updates the weekday heading but leaves the sample rows and range fixed. | 2 |
| Scarf progress | S | 30.2 | Ring reads under halfway and the requested count stays visible. | 2 |
| Garden beds and stretching | S/M/L | 116.1 | Both labels and values, nine ticks and 56% ring render. Large invents bed names and which ones were weeded. | 2 |
| Slate weekends edit | L | 13.4 | Weekend colors changed and rust today fill stayed. | 3 |
| Sailing day edit | M | 14.2 | Text added and wave retained. The unsupplied 09:00 remains in the base binding. | 3 |

The original batch fails the revised rubric on prompt fidelity and date resilience, despite clean automated fit. The wide band and split-header prompt changes held on fresh subjects. Diversity counts and blind comparisons to references are outside this rendered pass, so it does not qualify as a full benchmark.

The weekday reproduces independently of the report clock. Rendering the balcony card on December 12 and 13 changes its header from Saturday to Sunday, though the prompt names Saturday. The Dublin card changes its live weekday label over the same dates and keeps the December 12-16 forecast range. That unresolved forecast behavior is separate from the fixed schedule weekday.

## Fidelity prompt change and rerun

`ai/prompts/system.md` now states that a provided date, inventory, list of ingredients, or aggregate count supplies only those facts. It distinguishes fixed schedule weekdays from relative dates. The prompt bundle was rebuilt and all 278 tests passed with the checker edits present in the worktree.

Four exact prompts reran on Ember max. All four passed on the first attempt with zero checker warnings. I viewed all 12 renders across sizes and appearances in `%TEMP%/sill-c18-rerun-review/report-1.png`.

| Rerun | Seconds | Result |
| --- | ---: | --- |
| Balcony jobs | 39.2 | Saturday stays fixed when rendered on Sunday. All three jobs remain incomplete and readable. The railing motif is a weak decorative cue beneath the count. |
| Picnic basket kit | 45.7 | All item names fit and the heading says “4 items to bring.” The checkerboard reads as a blanket rather than a progress graphic. |
| Lemon garlic pasta | 32.1 | The four ingredients, 15-minute duration, and two servings remain. The invented quantities and preparation steps are gone. |
| Garden beds and stretching | 93.4 | All three sizes keep both counts and names of the measures. The large card drops the invented bed identities and states. Medium drops “logged” from the stretching measure, so full cross-size wording still needs attention. |

Next focus is making “next five days” agree with the rendered date when using sample data. The hidden countdown time was recorded in the original ferry render but was not part of these four reruns.
