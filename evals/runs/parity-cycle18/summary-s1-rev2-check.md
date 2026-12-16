# Batch check: 7/8 checker-valid finals, 7 first-try

- Fit warnings (text-overflow + contrast): 5
- Total warnings: 7; items with zero warnings: 2/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 1 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 1 | 1 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 1 | 1 | 0 |
| ref-f6-garden | NO | 1 | 2 | 2 | 3 |
| ref-f8-front-door | yes | 1 | 1 | 1 | 0 |

- ref-f1-sunset-countdown: WARN layouts.small.children[1].children[4] [symbol-contrast-low] Symbol contrast 2.37:1 is below 3:1 against its background.
- ref-f2-weather-coat: WARN layouts.small.children[0].children[7] [text-overflow] Estimated text needs Infinity lines but lineLimit is 1 at 0pt wide.
- ref-f5-budget-pace: WARN layouts.medium.children[1].children[1].children[0].children[0] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f6-harbour: WARN layouts.small.children[1].children[1] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 138pt wide.
- ref-f6-garden: ERROR palette [limit-palette] palette has 18 colors. The limit is 16.; ERROR paletteDark [limit-palette] paletteDark has 18 colors. The limit is 16.; ERROR layouts.medium.children[0].subjects [limit-subjects] A scene holds at most 8 subjects.; WARN layouts.medium.children[1].children[1].overlay [contrast-low] Text contrast 1.08:1 is below 4.5:1 for 11pt text.; WARN layouts.medium.children[1].children[0] [contrast-low] Text contrast 1.10:1 is below 4.5:1 for 13pt text.
- ref-f8-front-door: WARN layouts.small.children[4] [contrast-low] Text contrast 3.91:1 is below 4.5:1 for 11pt text.
