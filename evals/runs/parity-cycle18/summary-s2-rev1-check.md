# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 3
- Total warnings: 4; items with zero warnings: 5/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 1 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 1 | 0 |
| ref-f6-harbour | yes | 1 | 2 | 2 | 0 |
| ref-f6-garden | yes | 1 | 0 | 0 | 0 |
| ref-f8-front-door | yes | 1 | 0 | 0 | 0 |

- ref-f1-battery: WARN layouts.small.children[1].children[0].overlay.children[0].name [symbol-unknown] Symbol "iphone" is not in the known fallback map. The Swift renderer may still find it.
- ref-f5-budget-pace: WARN layouts.medium.children[0].children[2] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 124pt wide.
- ref-f6-harbour: WARN layouts.small.children[2].children[0] [contrast-low] Text contrast 1.75:1 is below 4.5:1 for 11pt text.; WARN layouts.small.children[2].children[1] [contrast-low] Text contrast 1.10:1 is below 4.5:1 for 17pt text.
