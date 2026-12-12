# Cycle 19 rendered review

12 December 2026. The [batch](prompts.json) contains 20 creates and two edits, with Ember max observed on all 22. All finals passed the checker with zero warnings. Eighteen passed first attempt, three on attempt two, and climbing on attempt four. The 407.5-second batch had a 31.0-second median and 71.4-second p90 per request. Climbing took 163.3 seconds and drawing and words took 144.5 seconds.

I reviewed all 52 render variants. The light and dark screenshots are in `%TEMP%/sill-c19-review`. The report's fixed preview date is December 10, so the date-dependent findings below distinguish the screenshot fixture from the design's behavior.

| Widget | Seconds | Finding | Sheet |
| --- | ---: | --- | --- |
| Harbour date | 34.1 | Day and weekday dominate. The restrained bottom wave avoids the text. | 1 |
| Teal month calendar | 67.0 | The correct grid and today marker render, but the title loses its lower half in both appearances. | 1 |
| Morning flight | 28.7 | Full date and name fit, with a clean plane path and a date-only countdown target. | 1 |
| Rent payment | 17.8 | Full event name, date, and count with units, with no competing decoration. | 1 |
| Allotment jobs | 41.4 | All Wednesday tasks and zero done. Decorative bars under the count resemble unlabeled data. | 1 |
| Jam jars | 31.0 | Count, check, and completed-today label all appear, with readable warm color roles. | 1 |
| Laptop fund | 19.4 | Correct one-bar ratio and 620 dollars remaining. | 1 |
| Bakery costs | 47.2 | All three sizes retain the week scope, four amounts, and correct 685 total. Large correctly shows flour at 47%. | 1 |
| Fish tacos | 18.7 | Four ingredients, time and serving fit without added quantities or instructions. | 1 |
| Fresh lemonade | 17.3 | Clear title and serving line. Circle and short rule are extra decoration on a minimal brief. | 1 |
| Climbing week | 163.3 | Sessions and rest days appear in text and no grades are added. The optional weekday strip visibly truncates Monday and Wednesday. | 2 |
| Morning run | 40.8 | 28 minutes, check, and “Done today” all appear with no overlap. | 2 |
| Quiet lake itinerary | 71.4 | Both entries fit. The clean shoreline and rowboat are specific to the brief, although the rowboat is subdued in dark mode. | 2 |
| Train trip kit | 46.6 | Full subject and four names fit. “4 things to bring” avoids claiming completion. | 2 |
| Hill quote | 20.0 | Complete centered serif copy with a quiet subject-specific illustration. | 2 |
| Two books left | 46.9 | Both titles and authors are legible and consistently aligned. | 2 |
| Current Helsinki weather | 26.7 | The temperature holds focus and the edge cue stays separate. | 2 |
| Five-day Helsinki weather | 44.8 | Five dated sample rows fit. The heading follows the clock and the row labeled “Today” retains a fixed December 12 date. | 2 |
| Quilt progress | 30.4 | Correct 5 of 9 and ring past halfway. The additional square count repeats the measure but fits. | 2 |
| Japanese words and drawing | 144.5 | Both requested measures and counts remain in every size. Ticks are horizontal and ring uses the complete ratio. The displayed integer 62% rounds 62.5% down while the count is correct. | 2 |
| Slate weekends edit | 13.5 | Weekend color changes and teal today marker stays. Title clipping is inherited from the base. | 3 |
| Boarding day edit | 16.1 | Refines the count label and preserves the plane motif, date, and date-only binding. | 3 |

## Calendar regression

The month heading is a 30px line with a 36px computed line height. Browser measurement found only 21px allocated in both originals, with 36px of scroll height. Five fixed 40px rows and nine 10px stack gaps leave too little vertical space after padding. The web renderer clips the title within its own line box. The checker currently measures text widths and individual text blocks, so it misses this stack total.

The prompt now sets explicit bounds for week heights and root spacing, including rows expanded by the nested `foreach`. Applying those bounds to a scratch copy of the original design restored a full 36px title and eliminated the measurable stack overflow. The first two exact calendar replays returned incomplete JSON. The third replay produced a complete, unclipped title in both appearances after one repair, taking 80.3 seconds. The follow-up slate edit kept the title readable and the today marker teal after two repairs, taking 60.7 seconds. The revised rubric still fails the original batch because its primary calendar title is clipped. Forecast rollover also remains open.

The exact climbing prompt reran with observed Ember max and passed on the first attempt in 69.8 seconds with zero warnings. Both appearances show all seven weekday labels in full along the bottom, with all three named sessions and no invented grades. Evidence is in `%TEMP%/sill-c19-rerun-review/report-1.png`.
