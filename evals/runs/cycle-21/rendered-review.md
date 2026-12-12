# Cycle 21 rendered review

12 December 2026. [Exact batch prompts](prompts.json). Of 22 items, 20 produced checker-valid designs, 15 on the first attempt and five after repair. Ember max was observed for all 21 items that reached the provider. Total generation time was 591.6 seconds, with a 40.3-second median and 119.8-second p90 per record. The eval footer pooled 211 records. The batch-specific fit tally was 19/22. I reviewed 48 rendered size and appearance combinations. Evidence sheets are in `%TEMP%/sill-c21-review`.

| Widget | Seconds | Render finding | Sheet |
| --- | ---: | --- | --- |
| Winter morning date | 42.7 | Large rounded date and weekday read. Adds a month label and snowflake to a minimal brief. | 1 |
| Plum month calendar | 185.4 | No complete JSON after four attempts. | 1 |
| Winter market countdown | 27.1 | Count, date, full name, and tram motif fit. | 1 |
| Dentist countdown | 18.9 | June 3 target matches the prompt. The count, unit, and event are readable. | 1 |
| Greenhouse jobs | 39.7 | Fixed Sunday label, three named tasks, and zero completed. | 1 |
| Letters posted | 41.2 | Completion and count are readable. Envelope pair repeats the count. | 1 |
| Camera fund | 28.5 | Exact values and a correctly filled half bar. | 1 |
| Garden centre costs | 119.8 | 595 total and month scope in all sizes. Large bars clearly encode the labeled figures. | 1 |
| Mushroom risotto | 35.1 | Four ingredients and complete footer. No invented quantities. | 1 |
| Cinnamon porridge | 46.6 | Time and serving count fit. The bowl and steam exceed the minimal brief. | 1 |
| Rowing week | 90.8 | All three sessions and intervening rest days read. No split times added. | 2 |
| Yoga completion | 36.1 | Duration and completion fit. A decorative rule remains. | 2 |
| Forest itinerary | 82.1 | Two day entries fit. The ridges are smooth. The three `path-jagged` warnings point to the angular pine silhouettes, which have tall, narrow frames and appear intentional. | 2 |
| Beach kit | 40.3 | Four names fit and remain listed as things to bring. | 2 |
| River line | 17.8 | Complete centered serif copy with a small smooth wave. | 2 |
| Two books left | 74.9 | Both long titles and their authors fit in each appearance. | 2 |
| Current Oslo weather | 21.3 | Temperature is the focal point and the snow cue stays at the edge. | 2 |
| Five-day Oslo weather | 53.5 | Readable sample rows. “Snow today” and the dated range are fixed to December 12–16. | 2 |
| Scarf progress | 18.9 | The count and 60% ring read. Three unlabeled bars below resemble a second progress display. | 2 |
| Piano scales and cycling | 258.6 | Both counts and measure names visibly fit in all sizes. The estimator flags two labels. Small and large omit “practised” from the piano measure, and medium omits “logged” from cycling. | 2 |
| Slate weekend edit | 0.0 | Dependent edit had no generated base and never called the model. | 3 |
| Market day edit | 11.2 | Adds “market day,” preserving the date, count, and tram motif. | 3 |

The original batch fails the validity and fidelity gates. The calendar create and its dependent edit account for both missing designs. Incomplete JSON is the observed failure, with no confirmed provider-limit diagnosis. The forest warnings and progress warnings remain in the mechanical tally, with the rendered evidence recorded separately. Date rollover and the full blind reference benchmark remain open. The focused calendar replay was active when this review was written.

## Calendar reruns

The calendar create returned a checker-valid design after one repair in 87.6s. The slate edit passed first try in 16.0s. Both used observed Ember max and had zero warnings. I rendered both designs on December 31, 2026 and January 1, 2027 in light and dark. The slate edit changes the weekend color as requested. Both designs hide the today marker and live footer outside December, but both have an incorrect grid from the outset: December 1 appears under Monday instead of Tuesday, and December 31 under Wednesday instead of Thursday. The December 31 footer incorrectly calls it Saturday. On January 1 both still display December, so the design still cannot satisfy a rolling current-month brief. The reruns pass schema validation and fail calendar fidelity.

Evidence is in `%TEMP%/sill-c21-rollover.png`. The row order is create, then slate edit. Each row shows December 31 light and dark, then January 1 light and dark.
