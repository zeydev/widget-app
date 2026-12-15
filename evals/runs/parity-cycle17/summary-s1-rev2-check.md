# Batch check: 7/8 checker-valid finals, 7 first-try

- Fit warnings (text-overflow + contrast): 10
- Total warnings: 14; items with zero warnings: 2/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 1 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 5 | 5 | 0 |
| ref-f2-weather-coat | yes | 1 | 1 | 1 | 0 |
| ref-f5-budget-pace | NO | 1 | 1 | 0 | 1 |
| ref-f6-harbour | yes | 1 | 0 | 0 | 0 |
| ref-f6-garden | yes | 1 | 5 | 3 | 0 |
| ref-f8-front-door | yes | 1 | 1 | 1 | 0 |

- ref-f1-sunset-countdown: WARN layouts.small.children[1] [symbol-contrast-low] Symbol contrast 2.31:1 is below 3:1 against its background.
- ref-f1-word-poster: WARN layouts.large.children[1].children[0] [contrast-low] Text contrast 3.68:1 is below 4.5:1 for 11pt text.; WARN layouts.large.children[1].children[2] [contrast-low] Text contrast 4.30:1 is below 4.5:1 for 16pt text.; WARN layouts.large.children[1].children[0] [contrast-low] Text contrast 1.39:1 is below 4.5:1 for 11pt text.; WARN layouts.large.children[1].children[1] [contrast-low] Text contrast 2.13:1 is below 3:1 for 92pt text.; WARN layouts.large.children[1].children[2] [contrast-low] Text contrast 1.60:1 is below 4.5:1 for 16pt text.
- ref-f2-weather-coat: WARN layouts.small.children[0].children[5] [text-overflow] Estimated text needs Infinity lines but lineLimit is 1 at 0pt wide.
- ref-f5-budget-pace: ERROR layouts.medium.children[1].children[0].commands [limit-path-commands] Path has 34 commands. The limit is 32.; WARN layouts.medium.children[1].children[0] [path-hairline] Path stroke is under 2.5pt and renders as a dirty hairline. Raise strokeWidth or drop the stroke.
- ref-f6-garden: WARN layouts.medium.children[1].children[0].children[2].overlay.children[0] [symbol-contrast-low] Symbol contrast 1.08:1 is below 3:1 against its background.; WARN layouts.medium.children[1].children[0].children[2].overlay.children[1] [contrast-low] Text contrast 1.08:1 is below 4.5:1 for 10pt text.; WARN layouts.medium.children[1].children[0].children[0] [contrast-low] Text contrast 1.09:1 is below 4.5:1 for 11pt text.; WARN layouts.medium.children[1].children[0].children[2].overlay.children[0] [symbol-contrast-low] Symbol contrast 1.10:1 is below 3:1 against its background.; WARN layouts.medium.children[1].children[0].children[2].overlay.children[1] [contrast-low] Text contrast 1.10:1 is below 4.5:1 for 10pt text.
- ref-f8-front-door: WARN layouts.small.children[2].children[2] [contrast-low] Text contrast 4.09:1 is below 4.5:1 for 10pt text.
