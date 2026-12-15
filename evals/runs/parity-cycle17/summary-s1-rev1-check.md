# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 10
- Total warnings: 13; items with zero warnings: 3/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 2 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 2 | 1 | 0 |
| ref-f1-word-poster | yes | 1 | 5 | 5 | 0 |
| ref-f2-weather-coat | yes | 1 | 1 | 1 | 0 |
| ref-f5-budget-pace | yes | 1 | 0 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 0 | 0 | 0 |
| ref-f6-garden | yes | 1 | 3 | 3 | 0 |
| ref-f8-front-door | yes | 1 | 0 | 0 | 0 |

- ref-f1-battery: WARN layouts.small.children[3].children[0].children[1].overlay [symbol-contrast-low] Symbol contrast 1.16:1 is below 3:1 against its background.; WARN layouts.small.children[3].children[0].children[1].overlay [symbol-contrast-low] Symbol contrast 1.77:1 is below 3:1 against its background.
- ref-f1-sunset-countdown: WARN layouts.small.children[1] [symbol-contrast-low] Symbol contrast 2.32:1 is below 3:1 against its background.; WARN layouts.small.children[2].children[0] [contrast-low] Text contrast 4.36:1 is below 4.5:1 for 11pt text.
- ref-f1-word-poster: WARN layouts.large.children[1].children[0] [contrast-low] Text contrast 3.68:1 is below 4.5:1 for 11pt text.; WARN layouts.large.children[1].children[2] [contrast-low] Text contrast 3.78:1 is below 4.5:1 for 16pt text.; WARN layouts.large.children[1].children[0] [contrast-low] Text contrast 1.34:1 is below 4.5:1 for 11pt text.; WARN layouts.large.children[1].children[1] [contrast-low] Text contrast 2.07:1 is below 3:1 for 82pt text.; WARN layouts.large.children[1].children[2] [contrast-low] Text contrast 1.37:1 is below 4.5:1 for 16pt text.
- ref-f2-weather-coat: WARN layouts.small.children[0].children[5] [text-overflow] Estimated text needs Infinity lines but lineLimit is 1 at 0pt wide.
- ref-f6-garden: WARN layouts.medium.children[1].children[0].children[2].overlay [contrast-low] Text contrast 1.08:1 is below 4.5:1 for 10pt text.; WARN layouts.medium.children[1].children[0].children[0] [contrast-low] Text contrast 1.09:1 is below 4.5:1 for 12pt text.; WARN layouts.medium.children[1].children[0].children[2].overlay [contrast-low] Text contrast 1.10:1 is below 4.5:1 for 10pt text.
