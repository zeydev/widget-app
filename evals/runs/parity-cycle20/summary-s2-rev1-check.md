# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 6
- Total warnings: 7; items with zero warnings: 3/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 3 | 3 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 1 | 1 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 1 | 1 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 0 | 0 | 0 |
| ref-f6-garden | yes | 1 | 0 | 0 | 0 |
| ref-f8-front-door | yes | 1 | 1 | 1 | 0 |

- ref-f1-battery: WARN layouts.small.children[0].children[0] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 41pt wide.; WARN layouts.small.children[0].children[2].children[1] [text-overflow] Estimated text needs 5 lines but lineLimit is 1 at 13pt wide.; WARN layouts.small.children[0].children[3].children[0] [text-overflow] Estimated text needs 3 lines but lineLimit is 1 at 27pt wide.
- ref-f1-sunset-countdown: WARN layouts.small.children[1].children[0] [contrast-low] Text contrast 2.80:1 is below 4.5:1 for 12pt text.
- ref-f2-weather-coat: WARN layouts.small.children[0].children[1] [contrast-low] Text contrast 3.64:1 is below 4.5:1 for 12pt text.
- ref-f5-budget-pace: WARN layouts.medium.children[3].children[0] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f8-front-door: WARN layouts.small.children[0].children[0] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 48pt wide.
