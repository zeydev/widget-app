# Batch check: 7/8 checker-valid finals, 7 first-try

- Fit warnings (text-overflow + contrast): 2
- Total warnings: 3; items with zero warnings: 6/8

| id | finalOk | attempts | warnings | fit warnings | errors |
|---|---|---|---|---|---|
| ref-f1-battery | yes | 1 | 0 | 0 | 0 |
| ref-f1-sunset-countdown | yes | 1 | 0 | 0 | 0 |
| ref-f1-word-poster | NO | 1 | 0 | 0 | 1 |
| ref-f2-weather-coat | yes | 1 | 0 | 0 | 0 |
| ref-f5-budget-pace | yes | 1 | 0 | 0 | 0 |
| ref-f6-harbour | yes | 1 | 1 | 0 | 0 |
| ref-f6-garden | yes | 1 | 2 | 2 | 0 |
| ref-f8-front-door | yes | 1 | 0 | 0 | 0 |

- ref-f1-word-poster: ERROR layouts.large.children[3].subjects[0].kind [schema-bad-value] Unknown scene subject kind "undefined". Known: boat, plant, tree, mound, lantern, bush.
- ref-f6-harbour: WARN layouts.small [appearance-same-both-modes] The light-mode ground is dark and barely differs from the dark-mode ground, so the light sheet will read as a dark tile. Give the light palette a visibly light ground, unless a dark tile in both modes is intentional.
- ref-f6-garden: WARN layouts.medium.children[1].children[0].children[0] [contrast-low] Text contrast 2.05:1 is below 4.5:1 for 12pt text.; WARN layouts.medium.children[1].children[0].children[2].overlay [contrast-low] Text contrast 2.05:1 is below 4.5:1 for 11pt text.
