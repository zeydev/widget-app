# Generation eval: opencode-go/deepseek-v4.1-flash

Run date: 2026-12-10. Prompts: 50.

## Pass rates

- Valid on the first try: 48/50 (96.0%)
- Valid after one repair: 2/50 (4.0%)
- Valid final: 50/50 (100.0%)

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

Reviewed by the orchestrator from report-1.png to report-5.png. Follows and designed scores are left for Zey in report.html.

- Validity clears the plan's bar: 50 of 50 valid, 48 on the first try. No checker error survived the repair turn.
- Most outputs read as deliberate widgets: the month calendar, recipe, budget, training week, Kyoto itinerary, pushups ring, and water cups are strong. They follow the three zone rule and the palette rules, and dark mode holds up.
- The main weakness is text that does not fit. 15 items carry a `text-overflow` warning. The visible case is small-wedding-countdown, where the hero day count truncates to "1..." because the number is too large for `lineLimit: 1`. Warnings do not trigger the repair turn today.
- One layout collision: large-winter-reading draws a header symbol on top of the title.
- 3 items carry `contrast-low` warnings on small secondary text.
- Speed is the weak spot for an interactive product: median 40s and p90 123s, mostly time before the first token (median 34s), which is DeepSeek reasoning. A production provider needs a time to first token under a few seconds.

Suggested next prompt and loop changes (not made in this branch):
1. Treat `text-overflow` on a hero (font size 36 or more) as a repair trigger, and send the estimated width with the warning.
2. Add a system prompt rule: a hero number with `lineLimit: 1` must fit its widest plausible value (for example 3 digits for a countdown) at the chosen size, and use `minimumScaleFactor: 0.6` on hero numbers.
3. Rerun this eval on `opencode/muse-ember-1.1-free` once its free limit resets, with `npm run eval -- --model opencode/muse-ember-1.1-free`, to compare quality and speed.
