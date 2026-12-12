# Generation eval: ember-go/muse-ember-1.1-free#max

Run date: 2026-12-12. Prompts: 954.

## Pass rates

- Valid on the first try: 766/954 (80.3%)
- Valid after one repair: 107/954 (11.2%)
- Valid final: 910/954 (95.4%)

## Automatic rubric

- Renders: 913/954 (95.7%)
- Fits: 882/954 (92.5%)

## Time

- Median total: 41.3s
- P90 total: 118.4s
- Median time to first delta: 36.9s
- P90 time to first delta: 89.7s

## Tokens

- Input: 5767887
- Output: 700477
- Cache read: 7504124

## Pass rate by size

| Size | Final | Total | Rate |
|---|---|---|---|
| small | 456 | 464 | 98.3% |
| medium | 334 | 341 | 97.9% |
| large | 306 | 341 | 89.7% |

## Failures by checker error code

| Code | Count |
|---|---|
| provider-error | 44 |

### Failed prompts

- c50-countdown-small-chimneysweep-r1: provider-error
- c50-recipe-small-lemonade-r1: provider-error
- c50-progress-all-gardensteps-r1: provider-error
- c47-edit-cal-slate-r1: provider-error
- c47-edit-cal-slate: provider-error
- c46-cal-large-month: provider-error
- c45-edit-cal-slate-r2: provider-error
- c45-edit-cal-slate-r1: provider-error
- c45-edit-cal-slate: provider-error
- c43-progress-all-bookpages: provider-error
- c43-edit-countdown-winterswim: provider-error
- c42-cal-small-canal: provider-error
- c39-edit-cal-slate: provider-error
- c36-cal-large-month-r1: provider-error
- c36-cal-large-month: provider-error
- c36-budget-all-foodtruck: provider-error
- c36-edit-cal-slate: provider-error
- c35-edit-cal-slate-r3: provider-error
- c35-edit-cal-slate-r2: provider-error
- c35-edit-cal-slate-r1: provider-error
- c35-habits-small-bottles: provider-error
- c35-recipe-large-pilaf: provider-error
- c35-edit-cal-slate: provider-error
- c34-cal-small-bakery: provider-error
- c33-edit-cal-slate: provider-error
- c27-edit-cal-slate-r1: provider-error
- c25-edit-cal-slate-r1: provider-error
- c25-cal-large-month-r1: provider-error
- c25-cal-large-month: provider-error
- c25-edit-cal-slate: provider-error
- c24-cal-large-month: provider-error
- c23-edit-cal-slate-r1: provider-error
- c21-cal-large-month: provider-error
- c21-edit-cal-slate: provider-error
- c19-edit-cal-slate-r2: provider-error
- c19-cal-large-month-r2: provider-error
- c19-edit-cal-slate-r1: provider-error
- c19-cal-large-month-r1: provider-error
- c15e2-cal-swap: provider-error
- c15e2-visa-nostamp: provider-error
- c15e-cal-rose: provider-error
- c15e-visa-teal: provider-error
- c14-training-medium-trail: provider-error
- c14-travel-large-canyon: provider-error

## Warning codes

| Code | Count |
|---|---|
| contrast-low | 27 |
| text-overflow | 16 |
| path-jagged | 7 |
| foreach-axis | 4 |
| scene-stripes | 2 |

## Per prompt

| Prompt | Final | Attempts | Warnings |
|---|---|---|---|
| c50-countdown-small-chimneysweep-r1 | fail | 1 | - |
| c50-recipe-small-lemonade-r1 | fail | 1 | - |
| c50-progress-all-gardensteps-r1 | fail | 1 | - |
| c50-cal-small-harboursteps | pass | 1 | path-jagged |
| c50-cal-large-month | pass | 4 | - |
| c50-countdown-medium-harvestfest | pass | 1 | - |
| c50-countdown-small-chimneysweep | pass | 1 | - |
| c50-habits-medium-bakeryjobs | pass | 1 | - |
| c50-habits-small-postcards | pass | 2 | - |
| c50-budget-small-flute | pass | 1 | - |
| c50-budget-all-bakerycosts | pass | 1 | - |
| c50-recipe-large-mushroomrisotto | pass | 1 | - |
| c50-recipe-small-lemonade | pass | 1 | - |
| c50-training-medium-orienteering | pass | 1 | - |
| c50-training-small-plank | pass | 1 | - |
| c50-travel-large-tidalharbour | pass | 1 | scene-stripes |
| c50-travel-medium-birdwatchkit | pass | 1 | - |
| c50-reading-small-harbour | pass | 1 | - |
| c50-reading-medium-finish46 | pass | 1 | - |
| c50-weather-small-reykjavik | pass | 1 | - |
| c50-weather-large-five | pass | 1 | - |
| c50-progress-small-quincejars | pass | 1 | - |
| c50-progress-all-gardensteps | pass | 1 | - |
| c50-edit-cal-slate | pass | 1 | - |
| c50-edit-countdown-harvestfest | pass | 1 | - |
| c49-habits-small-wool-r1 | pass | 1 | - |
| c49-travel-large-millpond-r1 | pass | 1 | scene-stripes |
| c49-cal-small-orchardgate | pass | 1 | - |
| c49-cal-large-month | pass | 3 | - |
| c49-countdown-medium-steamrally | pass | 1 | - |
| c49-countdown-small-carpetclean | pass | 1 | - |
| c49-habits-medium-stablejobs | pass | 1 | - |
| c49-habits-small-wool | pass | 1 | - |
| c49-budget-small-ukulele | pass | 1 | - |
| c49-budget-all-ironmonger | pass | 1 | - |
| c49-recipe-large-sweetpotatocurry | pass | 2 | - |
| c49-recipe-small-orangeade | pass | 1 | - |
| c49-training-medium-gymnastics | pass | 3 | - |
| c49-training-small-rowingmachine | pass | 1 | - |
| c49-travel-large-millpond | pass | 1 | - |
| c49-travel-medium-orienteeringkit | pass | 1 | - |
| c49-reading-small-millpond | pass | 1 | - |
| c49-reading-medium-finish45 | pass | 1 | - |
| c49-weather-small-vaasa | pass | 1 | - |
| c49-weather-large-five | pass | 1 | - |
| c49-progress-small-cobnuts | pass | 1 | - |
| c49-progress-all-deckboards | pass | 1 | - |
| c49-edit-cal-slate | pass | 1 | - |
| c49-edit-countdown-steamrally | pass | 1 | - |
| c48-cal-small-ferryslip-r1 | pass | 1 | - |
| c48-cal-small-ferryslip | pass | 1 | - |
| c48-cal-large-month | pass | 3 | contrast-low |
| c48-countdown-medium-lanternfest | pass | 1 | - |
| c48-countdown-small-vaccination | pass | 1 | - |
| c48-habits-medium-joinery | pass | 1 | - |
| c48-habits-small-letters | pass | 1 | - |
| c48-budget-small-saxophone | pass | 1 | - |
| c48-budget-all-bookbindery | pass | 1 | - |
| c48-recipe-large-cauliflowercheese | pass | 1 | - |
| c48-recipe-small-lemoncake | pass | 1 | - |
| c48-training-medium-openwater | pass | 1 | - |
| c48-training-small-deadlift | pass | 1 | - |
| c48-travel-large-chalkstream | pass | 1 | - |
| c48-travel-medium-detectingkit | pass | 1 | - |
| c48-reading-small-stream | pass | 1 | - |
| c48-reading-medium-finish44 | pass | 1 | - |
| c48-weather-small-lulea | pass | 1 | - |
| c48-weather-large-five | pass | 1 | - |
| c48-progress-small-rowan | pass | 1 | - |
| c48-progress-all-spindles | pass | 3 | - |
| c48-edit-cal-slate | pass | 4 | contrast-low |
| c48-edit-countdown-lanternfest | pass | 1 | - |
| c47-edit-cal-slate-r2 | pass | 3 | contrast-low |
| c47-edit-cal-slate-r1 | fail | 4 | - |
| c47-cal-small-watertower | pass | 1 | - |
| c47-cal-large-month | pass | 4 | contrast-low |
| c47-countdown-medium-bookfair | pass | 1 | - |
| c47-countdown-small-hairdresser | pass | 1 | - |
| c47-habits-medium-bakeryjobs | pass | 1 | - |
| c47-habits-small-seedtrays | pass | 1 | - |
| c47-budget-small-timpani | pass | 1 | - |
| c47-budget-all-gardencentre | pass | 1 | - |
| c47-recipe-large-beetrootsoup | pass | 1 | - |
| c47-recipe-small-icedtea | pass | 1 | - |
| c47-training-medium-sprint | pass | 1 | - |
| c47-training-small-skipping | pass | 1 | - |
| c47-travel-large-fishingport | pass | 1 | - |
| c47-travel-medium-kitekit | pass | 1 | - |
| c47-reading-small-port | pass | 1 | - |
| c47-reading-medium-finish43 | pass | 1 | - |
| c47-weather-small-oulu | pass | 1 | - |
| c47-weather-large-five | pass | 1 | - |
| c47-progress-small-sloes | pass | 1 | - |
| c47-progress-all-fenceposts | pass | 1 | - |
| c47-edit-cal-slate | fail | 4 | - |
| c47-edit-countdown-bookfair | pass | 1 | - |
| c46-cal-small-millpond | pass | 1 | - |
| c46-cal-large-month | fail | 4 | contrast-low |
| c46-countdown-medium-balloon | pass | 1 | - |
| c46-countdown-small-treesurgery | pass | 1 | - |
| c46-habits-medium-marketgarden | pass | 1 | - |
| c46-habits-small-bulbs | pass | 1 | - |
| c46-budget-small-horn | pass | 1 | - |
| c46-budget-all-tearoom | pass | 1 | - |
| c46-recipe-large-stroganoff | pass | 1 | - |
| c46-recipe-small-scones | pass | 1 | - |
| c46-training-medium-pathrun | pass | 1 | - |
| c46-training-small-cyclecommute | pass | 1 | - |
| c46-travel-large-harbourvillage | pass | 1 | - |
| c46-travel-medium-cyclingkit | pass | 1 | - |
| c46-reading-small-harbour | pass | 1 | - |
| c46-reading-medium-finish42 | pass | 1 | - |
| c46-weather-small-trondheim | pass | 1 | - |
| c46-weather-large-five | pass | 1 | - |
| c46-progress-small-blueberries | pass | 1 | - |
| c46-progress-all-gardenstones | pass | 1 | - |
| c46-edit-cal-slate | pass | 2 | - |
| c46-edit-countdown-balloon | pass | 1 | - |
| c45-recipe-small-porridge-r1 | pass | 1 | - |
| c45-edit-cal-slate-r3 | pass | 4 | contrast-low |
| c45-edit-cal-slate-r2 | fail | 4 | - |
| c45-edit-cal-slate-r1 | fail | 1 | - |
| c45-cal-small-marketross | pass | 1 | - |
| c45-cal-large-month | pass | 4 | contrast-low |
| c45-countdown-medium-lanternwalk | pass | 1 | - |
| c45-countdown-small-drain | pass | 1 | - |
| c45-habits-medium-dockyard | pass | 1 | - |
| c45-habits-small-chutney | pass | 1 | - |
| c45-budget-small-clarinet | pass | 1 | - |
| c45-budget-all-nursery | pass | 1 | - |
| c45-recipe-large-chickencurry | pass | 1 | - |
| c45-recipe-small-porridge | pass | 1 | - |
| c45-training-medium-karate | pass | 1 | - |
| c45-training-small-squats | pass | 1 | - |
| c45-travel-large-moor | pass | 1 | - |
| c45-travel-medium-beekit | pass | 2 | - |
| c45-reading-small-moor | pass | 1 | - |
| c45-reading-medium-finish41 | pass | 1 | - |
| c45-weather-small-turku | pass | 1 | - |
| c45-weather-large-five | pass | 1 | - |
| c45-progress-small-chestnuts | pass | 1 | - |
| c45-progress-all-stonesteps | pass | 2 | - |
| c45-edit-cal-slate | fail | 4 | - |
| c45-edit-countdown-lanternwalk | pass | 1 | - |
| c44-budget-all-potterystudio-r2 | pass | 1 | - |
| c44-budget-all-potterystudio-r1 | pass | 1 | - |
| c44-cal-small-crossing | pass | 1 | - |
| c44-cal-large-month | pass | 2 | - |
| c44-countdown-medium-orchid | pass | 1 | - |
| c44-countdown-small-windowclean | pass | 1 | - |
| c44-habits-medium-greenhouse2 | pass | 1 | - |
| c44-habits-small-seedpackets | pass | 1 | - |
| c44-budget-small-oboe | pass | 2 | - |
| c44-budget-all-potterystudio | pass | 1 | - |
| c44-recipe-large-tomatosoup | pass | 1 | - |
| c44-recipe-small-fruitsalad | pass | 1 | - |
| c44-training-medium-duathlon | pass | 1 | - |
| c44-training-small-stepups | pass | 1 | - |
| c44-travel-large-pineforest | pass | 1 | - |
| c44-travel-medium-campfirekit | pass | 1 | - |
| c44-reading-small-forest | pass | 1 | - |
| c44-reading-medium-finish40 | pass | 1 | - |
| c44-weather-small-uppsala | pass | 1 | - |
| c44-weather-large-five | pass | 1 | - |
| c44-progress-small-hazelnuts | pass | 1 | - |
| c44-progress-all-scarves | pass | 1 | - |
| c44-edit-cal-slate | pass | 2 | - |
| c44-edit-countdown-orchid | pass | 1 | - |
| c43-progress-all-bookpages-r1 | pass | 1 | - |
| c43-edit-countdown-winterswim-r1 | pass | 1 | foreach-axis |
| c43-cal-small-footbridge | pass | 1 | - |
| c43-cal-large-month | pass | 3 | contrast-low |
| c43-countdown-medium-winterswim | pass | 1 | foreach-axis |
| c43-countdown-small-gutters | pass | 1 | - |
| c43-habits-medium-smokehouse | pass | 1 | - |
| c43-habits-small-labels | pass | 1 | - |
| c43-budget-small-tuba | pass | 1 | - |
| c43-budget-all-printstudio | pass | 3 | - |
| c43-recipe-large-lentildahl | pass | 1 | - |
| c43-recipe-small-crumble | pass | 2 | - |
| c43-training-medium-badminton | pass | 2 | - |
| c43-training-small-wallsit | pass | 1 | - |
| c43-travel-large-canal | pass | 1 | - |
| c43-travel-medium-fishingkit | pass | 1 | - |
| c43-reading-small-canal | pass | 1 | - |
| c43-reading-medium-finish39 | pass | 1 | - |
| c43-weather-small-bergen | pass | 1 | - |
| c43-weather-large-five | pass | 1 | - |
| c43-progress-small-medlars | pass | 1 | - |
| c43-progress-all-bookpages | fail | 1 | - |
| c43-edit-cal-slate | pass | 3 | contrast-low |
| c43-edit-countdown-winterswim | fail | 1 | - |
| c42-cal-small-canal-r1 | pass | 1 | - |
| c42-cal-small-canal | fail | 1 | - |
| c42-cal-large-month | pass | 3 | contrast-low |
| c42-countdown-medium-morris | pass | 1 | - |
| c42-countdown-small-roof | pass | 1 | - |
| c42-habits-medium-hedgerow | pass | 2 | - |
| c42-habits-small-eggs | pass | 1 | - |
| c42-budget-small-mandolin | pass | 1 | - |
| c42-budget-all-stableyard | pass | 1 | - |
| c42-recipe-large-barleystew | pass | 1 | - |
| c42-recipe-small-gingertea | pass | 1 | - |
| c42-training-medium-squash | pass | 1 | - |
| c42-training-small-pressups | pass | 1 | - |
| c42-travel-large-marsh | pass | 1 | - |
| c42-travel-medium-picnickit | pass | 1 | - |
| c42-reading-small-marsh | pass | 1 | - |
| c42-reading-medium-finish38 | pass | 1 | - |
| c42-weather-small-oslo | pass | 1 | - |
| c42-weather-large-five | pass | 1 | - |
| c42-progress-small-damsons | pass | 1 | - |
| c42-progress-all-fence | pass | 1 | - |
| c42-edit-cal-slate | pass | 2 | - |
| c42-edit-countdown-morris | pass | 1 | - |
| c41-budget-all-candleworkshop-r1 | pass | 2 | - |
| c41-cal-small-boathouse | pass | 1 | - |
| c41-cal-large-month | pass | 4 | - |
| c41-countdown-medium-stargazing | pass | 1 | - |
| c41-countdown-small-pianotuning | pass | 1 | - |
| c41-habits-medium-vineyard3 | pass | 1 | - |
| c41-habits-small-jam | pass | 1 | - |
| c41-budget-small-violin | pass | 1 | - |
| c41-budget-all-candleworkshop | pass | 2 | - |
| c41-recipe-large-leeksoup | pass | 1 | - |
| c41-recipe-small-salsa | pass | 1 | - |
| c41-training-medium-rowing | pass | 2 | - |
| c41-training-small-plank2 | pass | 1 | - |
| c41-travel-large-lighthouse | pass | 1 | - |
| c41-travel-medium-camerakit | pass | 1 | - |
| c41-reading-small-harbour | pass | 1 | - |
| c41-reading-medium-finish37 | pass | 1 | - |
| c41-weather-small-reykjavik | pass | 1 | - |
| c41-weather-large-five | pass | 1 | - |
| c41-progress-small-cherries | pass | 1 | - |
| c41-progress-all-tiles | pass | 1 | - |
| c41-edit-cal-slate | pass | 1 | - |
| c41-edit-countdown-stargazing | pass | 1 | - |
| c40-cal-small-bakery3 | pass | 1 | - |
| c40-cal-large-month | pass | 2 | - |
| c40-countdown-medium-tent | pass | 1 | - |
| c40-countdown-small-piano2 | pass | 1 | - |
| c40-habits-medium-stonewall | pass | 1 | - |
| c40-habits-small-soup | pass | 1 | - |
| c40-budget-small-metronome | pass | 1 | - |
| c40-budget-all-bookshop | pass | 1 | - |
| c40-recipe-large-paella | pass | 1 | - |
| c40-recipe-small-pesto | pass | 1 | - |
| c40-training-medium-weightlifting | pass | 1 | - |
| c40-training-small-stairs | pass | 1 | - |
| c40-travel-large-alpine2 | pass | 1 | - |
| c40-travel-medium-birdkit | pass | 1 | - |
| c40-reading-small-alpine2 | pass | 1 | - |
| c40-reading-medium-finish36 | pass | 2 | - |
| c40-weather-small-edinburgh | pass | 1 | - |
| c40-weather-large-five | pass | 1 | - |
| c40-progress-small-walnuts | pass | 1 | - |
| c40-progress-all-tapestries | pass | 2 | - |
| c40-edit-cal-slate | pass | 1 | - |
| c40-edit-countdown-tent | pass | 1 | - |
| c39-budget-all-glazier-r1 | pass | 1 | - |
| c39-edit-cal-slate-r1 | pass | 2 | - |
| c39-cal-small-station3 | pass | 1 | - |
| c39-cal-large-month | pass | 3 | contrast-low |
| c39-countdown-medium-sailing | pass | 1 | - |
| c39-countdown-small-optician | pass | 1 | - |
| c39-habits-medium-brewery | pass | 1 | - |
| c39-habits-small-apples2 | pass | 1 | - |
| c39-budget-small-harp | pass | 1 | - |
| c39-budget-all-glazier | pass | 1 | - |
| c39-recipe-large-ratatouille | pass | 1 | - |
| c39-recipe-small-cider2 | pass | 1 | - |
| c39-training-medium-orienteering | pass | 1 | - |
| c39-training-small-lunges | pass | 1 | - |
| c39-travel-large-dunes | pass | 1 | - |
| c39-travel-medium-sewingkit | pass | 1 | - |
| c39-reading-small-dunes | pass | 1 | - |
| c39-reading-medium-finish35 | pass | 1 | - |
| c39-weather-small-goteborg | pass | 1 | - |
| c39-weather-large-five | pass | 1 | - |
| c39-progress-small-plums | pass | 1 | - |
| c39-progress-all-rugs | pass | 1 | - |
| c39-edit-cal-slate | fail | 0 | - |
| c39-edit-countdown-sailing | pass | 1 | - |
| c38-budget-all-florist2-r1 | pass | 1 | - |
| c38-cal-small-observatory | pass | 1 | - |
| c38-cal-large-month | pass | 2 | - |
| c38-countdown-medium-bookbinding | pass | 1 | - |
| c38-countdown-small-locksmith | pass | 1 | - |
| c38-habits-medium-fermentation | pass | 1 | - |
| c38-habits-small-pears | pass | 1 | - |
| c38-budget-small-cello | pass | 1 | - |
| c38-budget-all-florist2 | pass | 2 | - |
| c38-recipe-large-dumplings | pass | 1 | - |
| c38-recipe-small-cider | pass | 1 | - |
| c38-training-medium-judo | pass | 2 | - |
| c38-training-small-balance2 | pass | 1 | - |
| c38-travel-large-desert | pass | 1 | path-jagged |
| c38-travel-medium-tapestrykit | pass | 1 | - |
| c38-reading-small-desert | pass | 1 | - |
| c38-reading-medium-finish34 | pass | 1 | - |
| c38-weather-small-akureyri | pass | 1 | - |
| c38-weather-large-five | pass | 1 | - |
| c38-progress-small-figs | pass | 1 | - |
| c38-progress-all-dolls | pass | 1 | - |
| c38-edit-cal-slate | pass | 1 | - |
| c38-edit-countdown-bookbinding | pass | 1 | - |
| c37-recipe-large-tagine-r1 | pass | 1 | - |
| c37-cal-small-station2 | pass | 1 | - |
| c37-cal-large-month | pass | 2 | - |
| c37-countdown-medium-nutcracking | pass | 1 | - |
| c37-countdown-small-furnace | pass | 1 | - |
| c37-habits-medium-weaving | pass | 1 | - |
| c37-habits-small-windows | pass | 1 | - |
| c37-budget-small-flute | pass | 1 | - |
| c37-budget-all-bistro | pass | 2 | - |
| c37-recipe-large-tagine | pass | 1 | - |
| c37-recipe-small-hummus | pass | 1 | - |
| c37-training-medium-fencing2 | pass | 1 | - |
| c37-training-small-walk | pass | 1 | - |
| c37-travel-large-alpine | pass | 1 | - |
| c37-travel-medium-knitkit | pass | 1 | - |
| c37-reading-small-alpine | pass | 1 | - |
| c37-reading-medium-finish33 | pass | 2 | - |
| c37-weather-small-tromsoe | pass | 1 | - |
| c37-weather-large-five | pass | 1 | - |
| c37-progress-small-apricots | pass | 1 | - |
| c37-progress-all-socks | pass | 1 | - |
| c37-edit-cal-slate | pass | 1 | - |
| c37-edit-countdown-nutcracker | pass | 1 | - |
| c36-edit-cal-slate-r1 | pass | 1 | - |
| c36-cal-large-month-r2 | pass | 2 | - |
| c36-cal-large-month-r1 | fail | 1 | - |
| c36-budget-all-foodtruck-r1 | pass | 1 | - |
| c36-cal-small-market2 | pass | 1 | - |
| c36-cal-large-month | fail | 4 | - |
| c36-countdown-medium-film | pass | 1 | - |
| c36-countdown-small-dentist2 | pass | 1 | - |
| c36-habits-medium-herb | pass | 1 | - |
| c36-habits-small-cakes | pass | 1 | - |
| c36-budget-small-trumpet | pass | 1 | - |
| c36-budget-all-foodtruck | fail | 1 | - |
| c36-recipe-large-noodles | pass | 1 | - |
| c36-recipe-small-ricepudding | pass | 1 | - |
| c36-training-medium-archery2 | pass | 1 | - |
| c36-training-small-stretch2 | pass | 1 | - |
| c36-travel-large-fjord | pass | 1 | - |
| c36-travel-medium-astronomykit | pass | 1 | - |
| c36-reading-small-fjord | pass | 1 | - |
| c36-reading-medium-finish32 | pass | 2 | - |
| c36-weather-small-helsinki | pass | 1 | - |
| c36-weather-large-five | pass | 1 | - |
| c36-progress-small-peaches | pass | 1 | - |
| c36-progress-all-quilts | pass | 2 | - |
| c36-edit-cal-slate | fail | 0 | - |
| c36-edit-countdown-film | pass | 1 | - |
| c35-edit-cal-slate-r3 | fail | 4 | - |
| c35-edit-cal-slate-r2 | fail | 4 | - |
| c35-habits-small-bottles-r1 | pass | 1 | - |
| c35-recipe-large-pilaf-r1 | pass | 1 | - |
| c35-edit-cal-slate-r1 | fail | 4 | - |
| c35-cal-small-ferry2 | pass | 1 | path-jagged |
| c35-cal-large-month | pass | 4 | contrast-low |
| c35-countdown-medium-icefest | pass | 1 | - |
| c35-countdown-small-guitar | pass | 1 | - |
| c35-habits-medium-orchard2 | pass | 2 | - |
| c35-habits-small-bottles | fail | 1 | - |
| c35-budget-small-banjo | pass | 1 | - |
| c35-budget-all-farmshop | pass | 3 | - |
| c35-recipe-large-pilaf | fail | 1 | - |
| c35-recipe-small-smoothie | pass | 1 | - |
| c35-training-medium-bouldering | pass | 1 | - |
| c35-training-small-breathwork2 | pass | 1 | - |
| c35-travel-large-cliffs | pass | 1 | - |
| c35-travel-medium-climbingkit | pass | 2 | - |
| c35-reading-small-cliffs | pass | 1 | - |
| c35-reading-medium-finish31 | pass | 1 | - |
| c35-weather-small-copenhagen | pass | 1 | - |
| c35-weather-large-five | pass | 1 | - |
| c35-progress-small-ribs | pass | 1 | - |
| c35-progress-all-candles | pass | 2 | - |
| c35-edit-cal-slate | fail | 4 | - |
| c35-edit-countdown-icefest | pass | 1 | - |
| c34-cal-small-bakery-r2 | pass | 1 | - |
| c34-training-medium-triathlon-r1 | pass | 1 | - |
| c34-cal-small-bakery-r1 | pass | 1 | - |
| c34-cal-small-bakery | fail | 1 | - |
| c34-cal-large-month | pass | 3 | - |
| c34-countdown-medium-cider | pass | 2 | - |
| c34-countdown-small-chimney | pass | 1 | - |
| c34-habits-medium-kiln | pass | 1 | - |
| c34-habits-small-cards | pass | 1 | - |
| c34-budget-small-accordion | pass | 1 | - |
| c34-budget-all-market | pass | 1 | - |
| c34-recipe-large-frittata | pass | 1 | - |
| c34-recipe-small-compote | pass | 1 | - |
| c34-training-medium-triathlon | pass | 1 | - |
| c34-training-small-core2 | pass | 1 | - |
| c34-travel-large-vineyard2 | pass | 1 | - |
| c34-travel-medium-foragekit | pass | 1 | - |
| c34-reading-small-valley | pass | 1 | - |
| c34-reading-medium-finish30 | pass | 2 | - |
| c34-weather-small-stockholm | pass | 1 | - |
| c34-weather-large-five | pass | 1 | - |
| c34-progress-small-lemons | pass | 1 | - |
| c34-progress-all-curtains | pass | 1 | - |
| c34-edit-cal-slate | pass | 3 | - |
| c34-edit-countdown-cider | pass | 1 | - |
| c33-edit-cal-slate-r1 | pass | 3 | contrast-low |
| c33-cal-small-greenhouse | pass | 1 | - |
| c33-cal-large-month | pass | 3 | contrast-low |
| c33-countdown-medium-orchard | pass | 1 | - |
| c33-countdown-small-electrician | pass | 1 | - |
| c33-habits-medium-apiary | pass | 1 | - |
| c33-habits-small-postcards | pass | 1 | - |
| c33-budget-small-drone | pass | 1 | - |
| c33-budget-all-bakery2 | pass | 2 | - |
| c33-recipe-large-goulash | pass | 1 | - |
| c33-recipe-small-flatbread | pass | 1 | - |
| c33-training-medium-kayak | pass | 1 | - |
| c33-training-small-steps | pass | 1 | - |
| c33-travel-large-orchard | pass | 1 | - |
| c33-travel-medium-farmkit | pass | 1 | - |
| c33-reading-small-orchard | pass | 1 | - |
| c33-reading-medium-finish29 | pass | 1 | - |
| c33-weather-small-vienna | pass | 1 | - |
| c33-weather-large-five | pass | 1 | - |
| c33-progress-small-oranges | pass | 1 | - |
| c33-progress-all-plantpots | pass | 1 | - |
| c33-edit-cal-slate | fail | 4 | - |
| c33-edit-countdown-orchard | pass | 1 | - |
| c32-cal-small-postoffice | pass | 1 | - |
| c32-cal-large-month | pass | 3 | contrast-low |
| c32-countdown-medium-regatta | pass | 1 | - |
| c32-countdown-small-plumber | pass | 1 | - |
| c32-habits-medium-pottery | pass | 1 | - |
| c32-habits-small-bread | pass | 1 | - |
| c32-budget-small-camera | pass | 1 | - |
| c32-budget-all-cafe | pass | 2 | - |
| c32-recipe-large-shakshuka | pass | 1 | - |
| c32-recipe-small-gazpacho | pass | 1 | - |
| c32-training-medium-badminton | pass | 1 | - |
| c32-training-small-balance | pass | 1 | - |
| c32-travel-large-harbour | pass | 1 | - |
| c32-travel-medium-fishingkit | pass | 1 | - |
| c32-reading-small-harbour | pass | 1 | - |
| c32-reading-medium-finish28 | pass | 1 | - |
| c32-weather-small-gdansk | pass | 1 | - |
| c32-weather-large-five | pass | 1 | - |
| c32-progress-small-bowls | pass | 1 | - |
| c32-progress-all-tiles | pass | 1 | - |
| c32-edit-cal-slate | pass | 3 | - |
| c32-edit-countdown-regatta | pass | 1 | - |
| c31-travel-large-lighthouse-r1 | pass | 1 | - |
| c31-training-medium-swimming-r1 | pass | 4 | - |
| c31-cal-small-harbour | pass | 1 | - |
| c31-cal-large-month | pass | 2 | - |
| c31-countdown-medium-solstice | pass | 1 | - |
| c31-countdown-small-librarycard | pass | 1 | - |
| c31-habits-medium-quilt | pass | 1 | - |
| c31-habits-small-eggs | pass | 1 | - |
| c31-budget-small-telescope | pass | 1 | - |
| c31-budget-all-studio | pass | 1 | - |
| c31-recipe-large-stew | pass | 1 | - |
| c31-recipe-small-muffins | pass | 1 | - |
| c31-training-medium-swimming | pass | 1 | - |
| c31-training-small-yoga | pass | 1 | - |
| c31-travel-large-lighthouse | pass | 1 | - |
| c31-travel-medium-campkit | pass | 2 | - |
| c31-reading-small-lighthouse | pass | 1 | - |
| c31-reading-medium-finish27 | pass | 1 | - |
| c31-weather-small-bergen | pass | 1 | - |
| c31-weather-large-five | pass | 1 | - |
| c31-progress-small-scarves | pass | 1 | - |
| c31-progress-all-notebooks | pass | 1 | - |
| c31-edit-cal-slate | pass | 1 | - |
| c31-edit-countdown-solstice | pass | 1 | - |
| c30-budget-all-workshop-r1 | pass | 2 | - |
| c30-cal-small-library | pass | 1 | - |
| c30-cal-large-month | pass | 2 | - |
| c30-countdown-medium-harvest | pass | 1 | - |
| c30-countdown-small-vet | pass | 1 | - |
| c30-habits-medium-bakery | pass | 1 | - |
| c30-habits-small-jars | pass | 1 | - |
| c30-budget-small-violin | pass | 1 | - |
| c30-budget-all-workshop | pass | 2 | - |
| c30-recipe-large-curry | pass | 1 | - |
| c30-recipe-small-pancakes | pass | 1 | - |
| c30-training-medium-cycling | pass | 1 | - |
| c30-training-small-plank | pass | 1 | - |
| c30-travel-large-canal | pass | 1 | - |
| c30-travel-medium-hikekit | pass | 1 | - |
| c30-reading-small-canal | pass | 1 | - |
| c30-reading-medium-finish26 | pass | 1 | - |
| c30-weather-small-tallinn | pass | 1 | - |
| c30-weather-large-five | pass | 1 | - |
| c30-progress-small-kites | pass | 1 | - |
| c30-progress-all-scarves | pass | 1 | - |
| c30-edit-cal-slate | pass | 1 | - |
| c30-edit-countdown-harvest | pass | 1 | - |
| c29-cal-small-ferry | pass | 1 | - |
| c29-cal-large-month | pass | 2 | - |
| c29-countdown-medium-bookfair | pass | 1 | - |
| c29-countdown-small-dentist | pass | 1 | - |
| c29-habits-medium-greenhouse | pass | 1 | - |
| c29-habits-small-letters | pass | 1 | - |
| c29-budget-small-bicycle | pass | 1 | - |
| c29-budget-all-kitchen | pass | 1 | - |
| c29-recipe-large-tomatosoup | pass | 1 | - |
| c29-recipe-small-crumble | pass | 1 | - |
| c29-training-medium-rowing | pass | 1 | - |
| c29-training-small-stretching | pass | 1 | - |
| c29-travel-large-island | pass | 1 | - |
| c29-travel-medium-beachkit | pass | 2 | - |
| c29-reading-small-island | pass | 1 | - |
| c29-reading-medium-finish25 | pass | 1 | - |
| c29-weather-small-reykjavik | pass | 1 | - |
| c29-weather-large-five | pass | 1 | - |
| c29-progress-small-ribbons | pass | 1 | - |
| c29-progress-all-jars | pass | 1 | - |
| c29-edit-cal-slate | pass | 2 | - |
| c29-edit-countdown-bookfair | pass | 1 | - |
| c28-weather-large-five-r1 | pass | 1 | - |
| c28-recipe-large-risotto-r1 | pass | 1 | - |
| c28-cal-small-market | pass | 1 | - |
| c28-cal-large-month | pass | 1 | - |
| c28-countdown-medium-lantern | pass | 1 | - |
| c28-countdown-small-piano | pass | 1 | - |
| c28-habits-medium-studio | pass | 1 | - |
| c28-habits-small-apples | pass | 1 | - |
| c28-budget-small-lens | pass | 1 | - |
| c28-budget-all-garden | pass | 1 | - |
| c28-recipe-large-risotto | pass | 1 | - |
| c28-recipe-small-sorbet | pass | 1 | - |
| c28-training-medium-climbing | pass | 2 | - |
| c28-training-small-mobility | pass | 1 | - |
| c28-travel-large-vineyard | pass | 1 | - |
| c28-travel-medium-studiokit | pass | 1 | - |
| c28-reading-small-vineyard | pass | 1 | - |
| c28-reading-medium-finish24 | pass | 1 | - |
| c28-weather-small-oslo | pass | 1 | - |
| c28-weather-large-five | pass | 1 | - |
| c28-progress-small-postcards | pass | 1 | - |
| c28-progress-all-loaves | pass | 1 | - |
| c28-edit-cal-slate | pass | 1 | - |
| c28-edit-countdown-lantern | pass | 1 | - |
| c27-edit-cal-slate-r2 | pass | 2 | - |
| c27-cal-large-month-r1 | pass | 3 | contrast-low, text-overflow |
| c27-budget-all-bakery-r1 | pass | 1 | - |
| c27-edit-cal-slate-r1 | fail | 4 | - |
| c27-cal-small-station | pass | 1 | - |
| c27-cal-large-month | pass | 2 | - |
| c27-countdown-medium-harbour | pass | 1 | - |
| c27-countdown-small-windowcleaner | pass | 1 | - |
| c27-habits-medium-allotment | pass | 1 | - |
| c27-habits-small-books | pass | 1 | - |
| c27-budget-small-watch | pass | 2 | - |
| c27-budget-all-bakery | pass | 1 | - |
| c27-recipe-large-chickenpie | pass | 1 | - |
| c27-recipe-small-peartart | pass | 1 | - |
| c27-training-medium-fencing | pass | 1 | - |
| c27-training-small-breathwork | pass | 1 | - |
| c27-travel-large-reservoir | pass | 1 | - |
| c27-travel-medium-picnickit | pass | 1 | - |
| c27-reading-small-reservoir | pass | 1 | - |
| c27-reading-medium-finish23 | pass | 1 | - |
| c27-weather-small-hamburg | pass | 1 | - |
| c27-weather-large-five | pass | 1 | - |
| c27-progress-small-seeds | pass | 1 | - |
| c27-progress-all-strokes | pass | 1 | - |
| c27-edit-cal-slate | pass | 2 | - |
| c27-edit-countdown-harbour | pass | 1 | - |
| c26-cal-small-library | pass | 1 | - |
| c26-cal-large-month | pass | 3 | contrast-low, text-overflow |
| c26-countdown-medium-camping | pass | 1 | - |
| c26-countdown-small-museum | pass | 1 | - |
| c26-habits-medium-workshop | pass | 1 | - |
| c26-habits-small-envelopes | pass | 1 | - |
| c26-budget-small-headphones | pass | 1 | - |
| c26-budget-all-florist | pass | 1 | - |
| c26-recipe-large-stirfry | pass | 1 | - |
| c26-recipe-small-berry | pass | 1 | - |
| c26-training-medium-archery | pass | 1 | - |
| c26-training-small-core | pass | 1 | - |
| c26-travel-large-moor | pass | 2 | - |
| c26-travel-medium-kayakkit | pass | 1 | - |
| c26-reading-small-moor | pass | 1 | - |
| c26-reading-medium-finish22 | pass | 1 | - |
| c26-weather-small-gothenburg | pass | 1 | - |
| c26-weather-large-five | pass | 1 | - |
| c26-progress-small-stars | pass | 1 | - |
| c26-progress-all-herbs | pass | 1 | - |
| c26-edit-cal-slate | pass | 3 | contrast-low, text-overflow |
| c26-edit-countdown-camping | pass | 1 | - |
| c25-edit-cal-slate-r2 | pass | 2 | - |
| c25-cal-large-month-r2 | pass | 4 | contrast-low |
| c25-weather-small-bergen-r1 | pass | 1 | - |
| c25-edit-cal-slate-r1 | fail | 0 | - |
| c25-cal-large-month-r1 | fail | 4 | - |
| c25-cal-small-seaside | pass | 1 | - |
| c25-cal-large-month | fail | 4 | - |
| c25-countdown-medium-canal | pass | 1 | - |
| c25-countdown-small-librarycard | pass | 1 | - |
| c25-habits-medium-orchard | pass | 1 | - |
| c25-habits-small-quilt | pass | 1 | - |
| c25-budget-small-sofa | pass | 1 | - |
| c25-budget-all-cafe | pass | 2 | - |
| c25-recipe-large-stroganoff | pass | 1 | - |
| c25-recipe-small-gingertea | pass | 1 | - |
| c25-training-medium-volleyball | pass | 1 | - |
| c25-training-small-balance | pass | 1 | - |
| c25-travel-large-fens | pass | 1 | - |
| c25-travel-medium-gardenkit | pass | 1 | - |
| c25-reading-small-millpond | pass | 1 | - |
| c25-reading-medium-finish21 | pass | 1 | - |
| c25-weather-small-bergen | pass | 1 | - |
| c25-weather-large-five | pass | 1 | - |
| c25-progress-small-quiltsquares | pass | 1 | - |
| c25-progress-all-flashcards | pass | 1 | - |
| c25-edit-cal-slate | fail | 0 | - |
| c25-edit-countdown-canal | pass | 1 | - |
| c24-cal-small-bookshop | pass | 1 | - |
| c24-cal-large-month | fail | 2 | contrast-low |
| c24-countdown-medium-cabin | pass | 1 | - |
| c24-countdown-small-drivingtest | pass | 1 | - |
| c24-habits-medium-bakery | pass | 1 | - |
| c24-habits-small-socks | pass | 1 | - |
| c24-budget-small-printer | pass | 1 | - |
| c24-budget-all-restaurant | pass | 2 | - |
| c24-recipe-large-pasta | pass | 1 | - |
| c24-recipe-small-smoothie | pass | 1 | - |
| c24-training-medium-badminton | pass | 1 | - |
| c24-training-small-stretching | pass | 1 | - |
| c24-travel-large-snow | pass | 1 | - |
| c24-travel-medium-vankit | pass | 1 | path-jagged |
| c24-reading-small-snow | pass | 1 | - |
| c24-reading-medium-finish20 | pass | 1 | - |
| c24-weather-small-tallinn | pass | 1 | - |
| c24-weather-large-five | pass | 1 | - |
| c24-progress-small-stars | pass | 1 | - |
| c24-progress-all-chords | pass | 1 | - |
| c24-edit-cal-slate | pass | 3 | contrast-low |
| c24-edit-countdown-cabin | pass | 1 | - |
| c23-cal-large-month-r1 | pass | 2 | - |
| c23-weather-large-five-r1 | pass | 1 | - |
| c23-weather-small-reykjavik-r1 | pass | 1 | - |
| c23-edit-cal-slate-r1 | fail | 0 | - |
| c23-cal-small-market | pass | 1 | - |
| c23-cal-large-month | pass | 3 | text-overflow |
| c23-countdown-medium-orchard | pass | 1 | - |
| c23-countdown-small-passport | pass | 1 | - |
| c23-habits-medium-garden | pass | 1 | - |
| c23-habits-small-cards | pass | 1 | - |
| c23-budget-small-wedding | pass | 2 | - |
| c23-budget-all-printshop | pass | 1 | - |
| c23-recipe-large-curry | pass | 1 | - |
| c23-recipe-small-crumble | pass | 1 | - |
| c23-training-medium-cycling | pass | 2 | - |
| c23-training-small-pilates | pass | 1 | - |
| c23-travel-large-dunes | pass | 2 | - |
| c23-travel-medium-fishingkit | pass | 1 | - |
| c23-reading-small-orchard | pass | 1 | - |
| c23-reading-medium-finish19 | pass | 1 | - |
| c23-weather-small-reykjavik | pass | 1 | - |
| c23-weather-large-five | pass | 1 | - |
| c23-progress-small-poster | pass | 1 | - |
| c23-progress-all-sentences | pass | 2 | - |
| c23-edit-cal-slate | pass | 4 | contrast-low, text-overflow |
| c23-edit-countdown-orchard | pass | 1 | - |
| c22-cal-small-frost | pass | 1 | - |
| c22-cal-large-month | pass | 2 | - |
| c22-countdown-medium-regatta | pass | 1 | - |
| c22-countdown-small-visa | pass | 1 | - |
| c22-habits-medium-studio | pass | 1 | - |
| c22-habits-small-photos | pass | 1 | - |
| c22-budget-small-bike | pass | 1 | - |
| c22-budget-all-bookshop | pass | 1 | - |
| c22-recipe-large-soup | pass | 1 | - |
| c22-recipe-small-tea | pass | 2 | - |
| c22-training-medium-swimming | pass | 1 | - |
| c22-training-small-meditation | pass | 1 | - |
| c22-travel-large-coast | pass | 1 | - |
| c22-travel-medium-skikit | pass | 1 | - |
| c22-reading-small-harbour | pass | 1 | - |
| c22-reading-medium-finish18 | pass | 1 | - |
| c22-weather-small-stockholm | pass | 1 | - |
| c22-weather-large-five | pass | 1 | - |
| c22-progress-small-bracelet | pass | 1 | - |
| c22-progress-all-puzzles | pass | 2 | - |
| c22-edit-cal-slate | pass | 1 | - |
| c22-edit-countdown-regatta | pass | 1 | - |
| c21-edit-cal-slate-r2 | pass | 1 | - |
| c21-cal-large-month-r2 | pass | 2 | - |
| c21-edit-cal-slate-r1 | pass | 1 | - |
| c21-cal-large-month-r1 | pass | 2 | - |
| c21-cal-small-winter | pass | 1 | - |
| c21-cal-large-month | fail | 4 | - |
| c21-countdown-medium-market | pass | 1 | - |
| c21-countdown-small-dentist | pass | 1 | - |
| c21-habits-medium-greenhouse | pass | 1 | - |
| c21-habits-small-letters | pass | 1 | - |
| c21-budget-small-camera | pass | 1 | - |
| c21-budget-all-garden | pass | 2 | - |
| c21-recipe-large-risotto | pass | 1 | - |
| c21-recipe-small-porridge | pass | 1 | - |
| c21-training-medium-rowing | pass | 2 | - |
| c21-training-small-yoga | pass | 1 | - |
| c21-travel-large-forest | pass | 2 | path-jagged |
| c21-travel-medium-beachkit | pass | 1 | - |
| c21-reading-small-river | pass | 1 | - |
| c21-reading-medium-finish17 | pass | 2 | - |
| c21-weather-small-oslo | pass | 1 | - |
| c21-weather-large-five | pass | 1 | - |
| c21-progress-small-scarf | pass | 1 | - |
| c21-progress-all-scales | pass | 4 | text-overflow |
| c21-edit-cal-slate | fail | 0 | - |
| c21-edit-countdown-market | pass | 1 | - |
| c20-cal-large-month-r1 | pass | 2 | - |
| c20-cal-small-lantern | pass | 1 | - |
| c20-cal-large-month | pass | 2 | - |
| c20-countdown-medium-bus | pass | 1 | - |
| c20-countdown-small-bookclub | pass | 1 | - |
| c20-habits-medium-herbs | pass | 2 | - |
| c20-habits-small-bread | pass | 1 | - |
| c20-budget-small-guitar | pass | 1 | - |
| c20-budget-all-tailor | pass | 2 | - |
| c20-recipe-large-stew | pass | 1 | - |
| c20-recipe-small-cocoa | pass | 1 | - |
| c20-training-medium-tennis | pass | 2 | - |
| c20-training-small-walk | pass | 1 | - |
| c20-travel-large-gorge | pass | 1 | - |
| c20-travel-medium-campkit | pass | 1 | - |
| c20-reading-small-ember | pass | 1 | - |
| c20-reading-medium-finish16 | pass | 1 | - |
| c20-weather-small-vienna | pass | 1 | - |
| c20-weather-large-five | pass | 1 | - |
| c20-progress-small-mittens | pass | 1 | - |
| c20-progress-all-diagrams | pass | 2 | - |
| c20-edit-cal-slate | pass | 2 | - |
| c20-edit-countdown-bus | pass | 1 | - |
| c19-edit-cal-slate-r3 | pass | 3 | - |
| c19-cal-large-month-r3 | pass | 2 | - |
| c19-edit-cal-slate-r2 | fail | 0 | - |
| c19-cal-large-month-r2 | fail | 4 | - |
| c19-edit-cal-slate-r1 | fail | 0 | - |
| c19-cal-large-month-r1 | fail | 4 | - |
| c19-training-medium-climbing-r1 | pass | 1 | - |
| c19-cal-small-harbour | pass | 1 | - |
| c19-cal-large-month | pass | 2 | - |
| c19-countdown-medium-flight | pass | 1 | - |
| c19-countdown-small-rent | pass | 1 | - |
| c19-habits-medium-allotment | pass | 1 | - |
| c19-habits-small-jam | pass | 1 | - |
| c19-budget-small-laptop | pass | 1 | - |
| c19-budget-all-bakery | pass | 1 | - |
| c19-recipe-large-tacos | pass | 1 | - |
| c19-recipe-small-lemonade | pass | 1 | - |
| c19-training-medium-climbing | pass | 4 | - |
| c19-training-small-run | pass | 1 | - |
| c19-travel-large-shoreline | pass | 1 | - |
| c19-travel-medium-trainkit | pass | 1 | - |
| c19-reading-small-hill | pass | 1 | - |
| c19-reading-medium-finish15 | pass | 2 | - |
| c19-weather-small-helsinki | pass | 1 | - |
| c19-weather-large-five | pass | 1 | - |
| c19-progress-small-quilt | pass | 1 | - |
| c19-progress-all-words | pass | 2 | - |
| c19-edit-cal-slate | pass | 1 | - |
| c19-edit-countdown-flight | pass | 1 | - |
| c18-habits-small-eggs-r1 | pass | 1 | - |
| c18-habits-medium-balcony-r1 | pass | 1 | - |
| c18-travel-medium-picnickit-r1 | pass | 1 | - |
| c18-recipe-large-pasta-r1 | pass | 1 | - |
| c18-progress-all-beds-r1 | pass | 1 | - |
| c18-cal-small-window | pass | 1 | - |
| c18-cal-large-month | pass | 2 | - |
| c18-countdown-medium-ferry | pass | 1 | - |
| c18-countdown-small-dentist | pass | 1 | - |
| c18-habits-medium-balcony | pass | 1 | - |
| c18-habits-small-eggs | pass | 1 | foreach-axis |
| c18-budget-small-headphones | pass | 1 | - |
| c18-budget-all-workshop | pass | 1 | - |
| c18-recipe-large-pasta | pass | 1 | - |
| c18-recipe-small-peach | pass | 2 | - |
| c18-training-medium-running | pass | 1 | - |
| c18-training-small-pilates | pass | 1 | - |
| c18-travel-large-garden | pass | 1 | - |
| c18-travel-medium-picnickit | pass | 1 | foreach-axis |
| c18-reading-small-lantern | pass | 1 | - |
| c18-reading-medium-finish14 | pass | 1 | - |
| c18-weather-small-dublin | pass | 1 | - |
| c18-weather-large-five | pass | 1 | - |
| c18-progress-small-scarf | pass | 1 | - |
| c18-progress-all-beds | pass | 1 | - |
| c18-edit-cal-slate | pass | 1 | - |
| c18-edit-countdown-ferry | pass | 1 | - |
| c17-travel-medium-beachkit-r1 | pass | 1 | - |
| c17-training-small-swimdone-r1 | pass | 1 | - |
| c17-cal-small-clear | pass | 1 | - |
| c17-cal-large-month | pass | 2 | - |
| c17-countdown-medium-train | pass | 1 | - |
| c17-countdown-small-gym | pass | 1 | - |
| c17-habits-medium-apiary | pass | 2 | - |
| c17-habits-small-bulbs | pass | 1 | - |
| c17-budget-small-desk | pass | 1 | - |
| c17-budget-all-studio | pass | 2 | - |
| c17-recipe-large-soup | pass | 1 | - |
| c17-recipe-small-kefir | pass | 1 | - |
| c17-training-medium-cycling | pass | 1 | - |
| c17-training-small-swimdone | pass | 1 | - |
| c17-travel-large-clouds | pass | 2 | - |
| c17-travel-medium-beachkit | pass | 1 | - |
| c17-reading-small-frost | pass | 1 | - |
| c17-reading-medium-finish13 | pass | 2 | - |
| c17-weather-small-oslo | pass | 1 | - |
| c17-weather-large-five | pass | 2 | - |
| c17-progress-small-socks | pass | 1 | - |
| c17-progress-all-chapters | pass | 1 | - |
| c17-edit-cal-slate | pass | 1 | - |
| c17-edit-countdown-track | pass | 1 | - |
| c16x2-cliffs-back | pass | 1 | - |
| c16x-cliffs-minimal | pass | 1 | - |
| c16-weather-small-reykjavik-r1 | pass | 1 | - |
| c16-cal-small-snow | pass | 1 | - |
| c16-cal-large-month | pass | 2 | - |
| c16-countdown-medium-marathon | pass | 1 | - |
| c16-countdown-small-passport | pass | 2 | - |
| c16-habits-medium-greenhouse | pass | 1 | - |
| c16-habits-small-plants | pass | 1 | - |
| c16-budget-small-turntable | pass | 2 | - |
| c16-budget-all-cafe | pass | 1 | - |
| c16-recipe-large-curry | pass | 1 | - |
| c16-recipe-small-lassi | pass | 1 | - |
| c16-training-medium-rowing | pass | 1 | - |
| c16-training-small-stretch | pass | 1 | - |
| c16-travel-large-cliffs | pass | 1 | - |
| c16-travel-medium-mountainkit | pass | 1 | - |
| c16-reading-small-rain | pass | 1 | - |
| c16-reading-medium-finish12 | pass | 3 | - |
| c16-weather-small-reykjavik | pass | 2 | - |
| c16-weather-large-five | pass | 2 | - |
| c16-progress-small-jigsaw | pass | 1 | - |
| c16-progress-all-vocab | pass | 1 | - |
| c16-edit-cal-slate | pass | 1 | - |
| c16-edit-countdown-route | pass | 2 | - |
| c15e2-cal-swap-b | pass | 2 | - |
| c15e2-visa-nostamp-b | pass | 1 | - |
| c15e-cal-rose-b | pass | 2 | - |
| c15e-visa-teal-b | pass | 1 | - |
| c15e2-cal-swap | fail | 0 | - |
| c15e2-visa-nostamp | fail | 0 | - |
| c15e2-market-big | pass | 3 | - |
| c15e2-lake-ridge | pass | 1 | - |
| c15e2-pages-ticks | pass | 1 | - |
| c15e-cal-rose | fail | 1 | - |
| c15e-visa-teal | fail | 1 | - |
| c15e-market-footer | pass | 1 | - |
| c15e-lake-minimal | pass | 1 | - |
| c15e-pages-bar | pass | 1 | - |
| c15-cal-small-frost | pass | 1 | - |
| c15-cal-large-month | pass | 2 | - |
| c15-countdown-medium-visa | pass | 1 | - |
| c15-countdown-small-boiler | pass | 1 | - |
| c15-habits-medium-orchard | pass | 1 | - |
| c15-habits-small-sourdough | pass | 2 | - |
| c15-budget-small-bike | pass | 1 | - |
| c15-budget-all-market | pass | 2 | - |
| c15-recipe-large-ramen | pass | 1 | - |
| c15-recipe-small-matcha | pass | 1 | - |
| c15-training-medium-swim | pass | 2 | - |
| c15-training-small-yoga | pass | 1 | - |
| c15-travel-large-lake | pass | 1 | - |
| c15-travel-medium-coastkit | pass | 2 | - |
| c15-reading-small-tide | pass | 1 | - |
| c15-reading-medium-finish11 | pass | 1 | - |
| c15-weather-small-tromsoe | pass | 2 | - |
| c15-weather-large-five | pass | 1 | - |
| c15-progress-small-knit | pass | 1 | - |
| c15-progress-all-pages | pass | 2 | - |
| c15-edit-cal-slate | pass | 2 | - |
| c15-edit-countdown-stamp | pass | 1 | - |
| c14-progress-all-week-r1 | pass | 2 | - |
| c14-budget-all-harbour-r1 | pass | 1 | - |
| c14-travel-large-canyon-r1 | pass | 1 | - |
| c14-cal-small-date | pass | 1 | - |
| c14-cal-large-month | pass | 2 | - |
| c14-countdown-medium-regatta | pass | 1 | - |
| c14-countdown-small-directdebit | pass | 1 | - |
| c14-habits-medium-allotment | pass | 1 | - |
| c14-habits-small-seedtrays | pass | 1 | - |
| c14-budget-small-kayak | pass | 1 | - |
| c14-budget-all-harbour | pass | 1 | - |
| c14-recipe-large-linguine | pass | 1 | - |
| c14-recipe-small-hibiscus | pass | 1 | - |
| c14-training-medium-trail | fail | 2 | text-overflow |
| c14-training-small-climb | pass | 2 | - |
| c14-travel-large-canyon | fail | 1 | - |
| c14-travel-medium-desertkit | pass | 1 | - |
| c14-reading-small-wintersea | pass | 1 | - |
| c14-reading-medium-finish10 | pass | 1 | - |
| c14-weather-small-bergen | pass | 1 | - |
| c14-weather-large-five | pass | 1 | - |
| c14-progress-small-greenhouse | pass | 1 | - |
| c14-progress-all-week | pass | 1 | - |
| c14-edit-cal-cooler | pass | 1 | - |
| c14-edit-countdown-sail | pass | 1 | - |
| c50-countdown-small-chimneysweep-r2 | pass | 1 | contrast-low |
| c50-recipe-small-lemonade-r2 | pass | 1 | - |
| c50-progress-all-gardensteps-r2 | pass | 1 | - |
| c51-cal-small-stonejetty | pass | 2 | - |
| c51-cal-large-month | pass | 1 | contrast-low |
| c51-countdown-medium-cheesefest | pass | 1 | - |
| c51-countdown-small-dentist | pass | 1 | - |
| c51-habits-medium-ferryjobs | pass | 1 | - |
| c51-habits-small-ladders | pass | 1 | - |
| c51-budget-small-harp | pass | 1 | - |
| c51-budget-all-joineryworkshop | pass | 1 | - |
| c51-recipe-large-leeksoup | pass | 1 | - |
| c51-recipe-small-custardtart | pass | 1 | - |
| c51-training-medium-fencing | pass | 1 | - |
| c51-training-small-balanceboard | pass | 1 | - |
| c51-travel-large-limestonevalley | pass | 2 | - |
| c51-travel-medium-stargazingkit | pass | 1 | - |
| c51-reading-small-valley | pass | 1 | - |
| c51-reading-medium-finish47 | pass | 1 | - |
| c51-weather-small-tampere | pass | 1 | - |
| c51-weather-large-five | pass | 1 | - |
| c51-progress-small-quincepaste | pass | 1 | - |
| c51-progress-all-shelfbrackets | pass | 1 | - |
| c51-edit-cal-slate | pass | 1 | contrast-low |
| c51-edit-countdown-cheesefest | pass | 1 | - |
| c52-cal-small-pierhead | pass | 1 | - |
| c52-cal-large-month | pass | 1 | contrast-low |
| c52-countdown-medium-skatinggala | pass | 1 | - |
| c52-countdown-small-boilerservice | pass | 1 | - |
| c52-habits-medium-printroom | pass | 1 | - |
| c52-habits-small-apples | pass | 1 | - |
| c52-budget-small-cello | pass | 1 | - |
| c52-budget-all-candlemaking | pass | 1 | - |
| c52-recipe-large-spinachpasta | pass | 1 | - |
| c52-recipe-small-mugcake | pass | 1 | - |
| c52-training-medium-archery | pass | 1 | - |
| c52-training-small-lunges | pass | 1 | - |
| c52-travel-large-volcanicshore | pass | 1 | text-overflow |
| c52-travel-medium-foragingkit | pass | 1 | - |
| c52-reading-small-shore | pass | 1 | - |
| c52-reading-medium-finish48 | pass | 1 | - |
| c52-weather-small-akureyri | pass | 1 | - |
| c52-weather-large-five | pass | 1 | - |
| c52-progress-small-plums | pass | 1 | - |
| c52-progress-all-orchardstakes | pass | 1 | - |
| c52-edit-cal-slate | pass | 1 | contrast-low |
| c52-edit-countdown-skatinggala | pass | 1 | - |
| c52-cal-small-pierhead-r1 | pass | 2 | - |

## First look

Pending review of the report screenshots.
