# Generation eval: opencode-go/deepseek-v4.1-flash

Run date: 2026-12-10. Prompts: 50.

## Pass rates

- Valid on the first try: 48/50 (96.0%)
- Valid after one repair: 2/50 (4.0%)
- Valid final: 50/50 (100.0%)

## Automatic rubric

- Renders: 50/50 (100.0%)
- Fits: 38/50 (76.0%)

## Time

- Median total: 40.2s
- P90 total: 123.1s
- Median time to first delta: 33.6s
- P90 time to first delta: 106.5s

## Tokens

- Input: 486155
- Output: 58479
- Cache read: 88064

## Pass rate by size

| Size | Final | Total | Rate |
|---|---|---|---|
| small | 25 | 25 | 100.0% |
| medium | 20 | 20 | 100.0% |
| large | 15 | 15 | 100.0% |

## Failures by checker error code

None.

## Warning codes

| Code | Count |
|---|---|
| text-overflow | 15 |
| contrast-low | 3 |

## First look

Reviewed from report-1.png to report-5.png. Follows and designed scores are left for Zey in report.html.

- Validity clears the plan bar: 50 of 50 final, 48 on the first try. No checker error survived the repair turn.
- Most outputs look deliberate. The month calendar, recipe, budget, training week, Kyoto itinerary, water cups, pushups ring, tide card, and train playlist are strong. They use one hero, a quiet palette, real sample data, and dark mode holds up.
- Fits is the weak automatic score: 38 of 50. There are 15 `text-overflow` warnings across 12 items and 3 `contrast-low` warnings across 2 items. Most warnings are conservative: commute, study plan, now playing, focus hours, weather high and low, budget, rainy clock, and daily dashboard all read fine in the render.
- Two of the overflow cases are visibly broken. small-wedding-countdown truncates the hero to `1 ... day s`. large-winter-reading draws a giant `5` on top of the title and the "books for the cold months" line.
- Two large layouts pad the space with empty or unlabeled bars. large-weather-week shows seven blank columns with weekday labels broken into `We d`, `Th u`, `Su n`. The large daily dashboard adds a "next five days" row of blank bars.
- large-habit-grid answers with a total and a habit list but never draws the two week grid the prompt asked for.
- The habits edit is the weakest edit case. It added two stretch entries ("Stretch for five minutes" and "Stretch before bed") instead of one sixth habit.
- Small-train-clock follows the letter of the prompt but not the moment. It makes 09:30 the hero and puts the 7:42 train in the footer, so the tile answers "what time is it" rather than "when is my train".
- Speed is the weak spot for an interactive product: median 40.2s and p90 123.1s. Time to first delta is median 33.6s, so most of the wait is the model thinking before the first token.
- The two repairs were medium-budget-week and medium-sleep. Both ended with zero checker issues, so the repair turn did its job.

Because the final rate is 100 percent, no prompt change is required for A3. The useful next loop change is to treat a `text-overflow` warning on a hero number as a repair trigger, and to ask the model for `minimumScaleFactor` on hero text. That would catch the wedding countdown and the winter reading collision without changing the prompt set.
