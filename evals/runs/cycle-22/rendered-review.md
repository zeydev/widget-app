# Cycle 22 rendered review

12 December 2026. [Exact prompts](prompts.json). All 22 designs passed the checker with zero warnings, 19 first try and three after one repair. All item records observed Ember max. Generation took 387.8 seconds, with a daily-batch median of 34.1 seconds and p90 of 74.0 seconds. I reviewed all 52 renders under `%TEMP%/sill-c22-review`. The console's 225/237 tally pools multiple batches.

| Widget | Seconds | Render finding | Sheet |
| --- | ---: | --- | --- |
| Frost date | 25.8 | Large serif numeral and weekday, with no extra content. | 1 |
| Navy calendar | 74.0 | Readable title and correct December columns. The static grid and live footer disagree in January. | 1 |
| Spring regatta | 29.9 | Count, full event, date, and recognizable sail motif fit. | 1 |
| Visa renewal | 19.2 | Full name, date and count fit with restrained hierarchy. | 1 |
| Studio jobs | 36.1 | Fixed Friday and three incomplete tasks. Outline boxes repeat the completion count ambiguously. | 1 |
| Photos sorted | 34.1 | Completion, whole-album scope and check fit. | 1 |
| Bike fund | 57.1 | Correct amounts and half-full bar. | 1 |
| Bookshop costs | 127.6 | Correct total, categories and month scope in each size. Large chart labels anchor the bars. | 1 |
| Lentil soup | 13.1 | Four ingredients, time and servings fit without invented quantities. | 1 |
| Iced tea | 43.4 | Brief's text fits. Decorative marks are extra and their meaning is unclear. | 1 |
| Swimming week | 46.3 | Three named sessions and rest-day markers, with no invented times. | 2 |
| Meditation | 11.6 | Check, done state and 10 minutes are distinct and readable. | 2 |
| Coastal path | 65.5 | Both day entries and smooth layered bands fit. | 2 |
| Ski kit | 25.8 | Four named items and clean title, with no invented packing state. | 2 |
| Harbour quote | 31.8 | Text is complete. Last word sits on its own line above five decorative dots. | 2 |
| Two books left | 44.3 | Both titles and authors fit with consistent alignment. | 2 |
| Stockholm temperature | 28.3 | Large temperature reads and the wind symbol stays near the edge. | 2 |
| Five-day Stockholm forecast | 42.5 | Five labeled sample rows. Live header advances but the December 12–16 rows and range stay fixed. | 2 |
| Bracelet progress | 44.8 | Correct count and three-quarter ring. | 2 |
| Chess and stretching | 139.6 | Both measures and counts, 16 ticks and a half ring fit in all sizes. Small drops “logged” from stretching and large repeats both values as percentages. | 2 |
| Weekend slate edit | 7.5 | Slate applied, preserving the aligned grid and navy marker for December. The stale footer is inherited. | 3 |
| Regatta day edit | 14.6 | Requested words appear below the count, with the sail motif retained. | 3 |

The calendar create and edit both correctly place December 1 under Tuesday and keep the title readable. On January 1 both still show the December grid and change the footer to “31 days · Today · December 1.” The Stockholm forecast still calls fixed December 12–16 sample rows “Today and the four days after” when rendered on another date. Both failures reproduce through the web renderer with the clock explicitly set. The batch passes the automated checks and fails the rollover gate. The full blind reference benchmark and model reruns were outside this review.
