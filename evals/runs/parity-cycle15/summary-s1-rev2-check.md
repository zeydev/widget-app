# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 3
- Total warnings: 4; items with zero warnings: 4/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 1 | 0 |
| ref-f6-harbour | yes | 1 | 1 | 0 | 0 |
| ref-f6-garden | yes | 1 | 1 | 1 | 0 |
| ref-f8-front-door | yes | 1 | 1 | 1 | 0 |

- ref-f5-budget-pace: WARN layouts.medium.children[3].children[1].overlay [contrast-low] Text contrast 1.00:1 is below 4.5:1 for 12pt text.
- ref-f6-harbour: WARN layouts.small.children[1] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f6-garden: WARN layouts.medium.children[2].children[0].overlay [contrast-low] Text contrast 1.00:1 is below 4.5:1 for 10pt text.
- ref-f8-front-door: WARN layouts.small.children[2].children[2].children[1] [contrast-low] Text contrast 4.37:1 is below 4.5:1 for 10pt text.
