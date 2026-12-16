# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 6
- Total warnings: 8; items with zero warnings: 3/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 1 | 1 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 4 | 3 | 0 |
| ref-f6-garden | yes | 1 | 1 | 1 | 0 |
| ref-f8-front-door | yes | 1 | 1 | 1 | 0 |

- ref-f1-sunset-countdown: WARN layouts.small.children[0] [contrast-low] Text contrast 4.27:1 is below 4.5:1 for 12pt text.
- ref-f5-budget-pace: WARN layouts.medium.children[3].children[0] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f6-harbour: WARN layouts.small.children[1] [arc-hairline] Arc stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.; WARN layouts.small.children[2].children[0] [contrast-low] Text contrast 1.63:1 is below 4.5:1 for 13pt text.; WARN layouts.small.children[2].children[1] [contrast-low] Text contrast 1.10:1 is below 3:1 for 19pt text.; WARN layouts.small.children[2].children[1] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 146pt wide.
- ref-f6-garden: WARN layouts.medium.children[0].children[1] [text-overflow] Estimated text needs 4 lines but lineLimit is 2 at 122pt wide.
- ref-f8-front-door: WARN layouts.small.children[0].children[0] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 58pt wide.
