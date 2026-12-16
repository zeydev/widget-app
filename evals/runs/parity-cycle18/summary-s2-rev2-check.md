# Batch check: 7/8 checker-valid finals, 7 first-try

- Fit warnings (text-overflow + contrast): 2
- Total warnings: 3; items with zero warnings: 6/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 2 | 2 | 0 |
| ref-f6-garden | NO | 1 | 0 | 0 | 1 |
| ref-f8-front-door | yes | 1 | 0 | 0 | 0 |

- ref-f5-budget-pace: WARN layouts.medium.children[3].children[0] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f6-harbour: WARN layouts.small.children[2].children[0] [contrast-low] Text contrast 1.75:1 is below 4.5:1 for 11pt text.; WARN layouts.small.children[2].children[1] [contrast-low] Text contrast 1.10:1 is below 4.5:1 for 16pt text.
- ref-f6-garden: ERROR layouts.medium.children[0].subjects [limit-subjects] A scene holds at most 8 subjects.
