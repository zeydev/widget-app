# Batch check: 7/8 checker-valid finals, 7 first-try

- Fit warnings (text-overflow + contrast): 6
- Total warnings: 9; items with zero warnings: 4/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 3 | 1 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 0 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 1 | 1 | 0 |
| ref-f6-garden | NO | 1 | 2 | 2 | 1 |
| ref-f8-front-door | yes | 1 | 3 | 2 | 0 |

- ref-f1-battery: WARN layouts.small.children[4].children[0].children[1].overlay [symbol-contrast-low] Symbol contrast 1.22:1 is below 3:1 against its background.; WARN layouts.small.children[4].children[0].children[1].overlay [symbol-contrast-low] Symbol contrast 1.36:1 is below 3:1 against its background.; WARN layouts.small.children[0].children[0] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 52pt wide.
- ref-f6-harbour: WARN layouts.small.children[1].children[1] [text-overflow] Estimated text needs 3 lines but lineLimit is 2 at 142pt wide.
- ref-f6-garden: ERROR layouts.medium.children[0].subjects [limit-subjects] A scene holds at most 8 subjects.; WARN layouts.medium.children[1].children[0] [contrast-low] Text contrast 1.10:1 is below 4.5:1 for 11pt text.; WARN layouts.medium.children[1].children[1] [contrast-low] Text contrast 1.10:1 is below 3:1 for 21pt text.
- ref-f8-front-door: WARN layouts.small.children[0].children[4].children[1].name [symbol-unknown] Symbol "lock.open.fill" is not in the known fallback map. The Swift renderer may still find it.; WARN layouts.small.children[0].children[0] [text-overflow] Estimated text needs 20 lines but lineLimit is 1 at 3pt wide.; WARN layouts.small.children[0].children[1] [text-overflow] Estimated text needs 26 lines but lineLimit is 1 at 3pt wide.
