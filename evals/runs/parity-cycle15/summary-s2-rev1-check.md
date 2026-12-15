# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 5
- Total warnings: 6; items with zero warnings: 3/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 2 | 1 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 1 | 1 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 1 | 1 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 1 | 0 |
| ref-f6-harbour | yes | 1 | 1 | 1 | 0 |
| ref-f6-garden | yes | 1 | 0 | 0 | 0 |
| ref-f8-front-door | yes | 1 | 0 | 0 | 0 |

- ref-f1-battery: WARN layouts.small.children[1].overlay.children[0].children[1] [symbol-contrast-low] Symbol contrast 1.00:1 is below 3:1 against its background.; WARN layouts.small.children[2].overlay [contrast-low] Text contrast 1.00:1 is below 4.5:1 for 11pt text.
- ref-f1-sunset-countdown: WARN layouts.small.children[2].children[0] [contrast-low] Text contrast 3.99:1 is below 4.5:1 for 11pt text.
- ref-f2-weather-coat: WARN layouts.small.children[1].children[0].children[0] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 29pt wide.
- ref-f5-budget-pace: WARN layouts.medium.children[2].overlay [contrast-low] Text contrast 1.00:1 is below 4.5:1 for 12pt text.
- ref-f6-harbour: WARN layouts.small.children[1].children[1] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 142pt wide.
