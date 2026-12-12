# Cycle 20 rendered review

12 December 2026. The [batch](prompts.json) contains 20 creates and two edits. Ember max was observed on all 22 calls at the item-record level. All 22 finals passed the checker without warnings. Six took a repair. Batch generation took 473.7 seconds, with a median of 38.1 seconds and p90 of 90.8 seconds per prompt. I viewed all 52 rendered size and appearance combinations under `%TEMP%/sill-c20-review`.

| Widget | Seconds | Render observation | Sheet |
| --- | ---: | --- | --- |
| Lantern date | 25.6 | Serif day and weekday remain clear in both modes. | 1 |
| Navy calendar | 118.3 | December heading fits, and the December grid is aligned. Light today fill is pale blue. The January rollover displays December's grid. | 1 |
| Night bus | 27.8 | Name, day count, date, and route dots hold. Date-only target. | 1 |
| Library book club | 25.6 | Full name, date, and unit fit. Short rule is extra decoration. | 1 |
| Herb garden jobs | 48.6 | All three tasks and none-done state appear. Thursday stays fixed when the preview clock advances. | 1 |
| Bread dough | 24.0 | Two loaves, completion text, and check all read. The extra loaf illustration repeats the count. | 1 |
| Guitar fund | 29.7 | Exact amounts, currency, and one half-full bar. | 1 |
| Tailor costs | 84.6 | All sizes show four values, the 1,045 total, and month scope. The stitch line belongs to the subject, and the medium layout keeps the total clear of the breakdown. | 1 |
| Beef stew | 41.4 | All four supplied ingredients and complete footer, with no added quantities. | 1 |
| Spiced cocoa | 90.8 | Exact time and serving count. Steam and a rule are additional decoration on a minimal brief. | 1 |
| Tennis week | 51.5 | All sessions, intervening rest days, and full labels fit. No scores invented. | 2 |
| Evening walk | 14.0 | Check, duration and completion read without overlap. The duration wraps between the value and unit. | 2 |
| River gorge | 67.2 | Both day entries fit. The bridge line crosses the fills and the pale stairs fragment along the bottom edge, weakening the otherwise smooth illustration. | 2 |
| Camping kit | 29.8 | Full title and four named items fit. No implied packed state. | 2 |
| Ember quote | 25.8 | Full centered serif line with balanced wrapping. | 2 |
| Two books left | 34.7 | Both books and authors align. The month scope remains visible. | 2 |
| Current Vienna weather | 38.1 | Temperature leads and the fog cue stays below it with clear spacing. | 2 |
| Five-day Vienna weather | 38.4 | Five clear sample rows. Advancing the clock leaves December 12 labeled “Today” and the December 12–16 range unchanged. | 2 |
| Mitten progress | 35.7 | Correct 1 of 2 and half ring. An extra dot pair duplicates the progress encoding. | 2 |
| Diagrams and study | 197.8 | Both full measures, 10 of 14 ticks, and the 50% ring are readable at each size. Highest latency in the batch. | 2 |
| Slate weekend edit | 70.7 | Weekend labels turn slate and title stays intact. The light today fill also darkens from pale blue to navy, consistent with the explicit requested navy. The inherited January grid defect remains. | 3 |
| Departure day edit | 44.7 | Adds the words, keeps the date and route dots, and retains the date-only target. | 3 |

## Verdict

The month title and weekday fit fixes held on fresh prompts. The original batch still fails the data-truth and state-resilience gates. Rendering the calendar and its edit on January 1 switches the title and footer to January, while `data.weeks` remains the December matrix and places January 1 under Tuesday instead of Friday. The forecast issue reproduces independently by rendering the same Vienna design on December 12 and 13. Its range and “Today” row do not change. The supplied Thursday in the herb checklist does stay fixed, as requested.

Date-bound labels and the data they describe need to agree when the clock advances. No pipeline changes or model reruns were made in this review. The full blind reference and diversity benchmark remains unscored.
