# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 2
- Total warnings: 5; items with zero warnings: 4/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 2 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 0 | 0 | 0 |
| ref-f6-garden | yes | 1 | 1 | 1 | 0 |
| ref-f8-front-door | yes | 1 | 1 | 1 | 0 |

- ref-f1-battery: WARN layouts.small.children[2].children[0].children[2] [symbol-contrast-low] Symbol contrast 1.08:1 is below 3:1 against its background.; WARN layouts.small.children[2].children[0].children[2] [symbol-contrast-low] Symbol contrast 1.00:1 is below 3:1 against its background.
- ref-f5-budget-pace: WARN layouts.medium.children[2].children[0] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f6-garden: WARN layouts.medium.children[2].children[0].overlay [contrast-low] Text contrast 1.18:1 is below 4.5:1 for 11pt text.
- ref-f8-front-door: WARN layouts.small.children[0].children[0] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 40pt wide.
