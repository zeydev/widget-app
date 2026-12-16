# Batch check: 8/8 checker-valid finals, 8 first-try

- Fit warnings (text-overflow + contrast): 3
- Total warnings: 4; items with zero warnings: 5/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | yes | 1 | 0 | 0 | 0 |
| ref-f2-weather-coat | yes | 1 | 2 | 2 | 0 |
| ref-f5-budget-pace | yes | 1 | 1 | 1 | 0 |
| ref-f6-harbour | yes | 1 | 1 | 0 | 0 |
| ref-f6-garden | yes | 1 | 0 | 0 | 0 |
| ref-f8-front-door | yes | 1 | 0 | 0 | 0 |

- ref-f2-weather-coat: WARN layouts.small.children[0] [contrast-low] Text contrast 4.24:1 is below 4.5:1 for 11pt text.; WARN layouts.small.children[2] [contrast-low] Text contrast 4.15:1 is below 4.5:1 for 14pt text.
- ref-f5-budget-pace: WARN layouts.medium.children[3].children[2] [text-overflow] Estimated text needs 2 lines but lineLimit is 1 at 166pt wide.
- ref-f6-harbour: WARN layouts.small [appearance-same-both-modes] The light-mode ground is dark and barely differs from the dark-mode ground, so the light sheet will read as a dark tile. Give the light palette a visibly light ground, unless a dark tile in both modes is intentional.
