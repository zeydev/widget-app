# Cycle 32 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 0c87eb2 (cycle 31 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-32/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (burgundy), amount-column total and split headers at small (cafe costs), done-state texts (bread, balance), hero temperature (Gdansk fog), 38-tick row (tiles), tracked travel header at full line height (harbour town).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid (19 first try; calendar and slate edit at attempt three, cafe costs at attempt two), `variantObserved=max` on all 22 records. One generation warning: the calendar create's `contrast-low` at 1.08:1, the established false-positive class (the lint compares the white today numeral against the pale ground rather than the burgundy fill it sits on; both blind scoring and the coordinator's December and January views confirm the numeral is white and readable on the fill in both modes). The sweep shows only that warning. Batch generation 535.9 seconds.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS, no claimed P0 defects, nothing to verify or reject. Zero verified P0 defects.

Cycle 31's strengthened rules held on their retests: cafe total 590 intact on one line in every size with no header split (its large percentages are each correctly rounded and sum to 101 percent, a minor rounding artifact the scorer noted without faulting), the harbour travel header and both day rows complete with no sliced glyphs, and the badminton sessions named with no invented scores. The computed calendar succeeded in the batch slot (two-letter weekday headers, consistently aligned) and verifies at December and January renders, footer bound at both dates including the correct "31 days". Tiles counts (19 of 38 ticks, 55 of 110 ring) carry both measure names in every size; bowls sit at the halfway ring; bread and balance done-states in words; the regatta edit adds "regatta day" under the count with the sail motif kept. Snapshot offsets (regatta 246 days, plumber 74) within one day of the reference calculation.

## Warning analysis

The single calendar `contrast-low` warning is verified false-positive on the renders, as in cycles 24 and 26, and is kept in the tally honestly: creates with zero fit warnings are 19 of 20, above the 18 of 20 stop-bar threshold. No other warnings anywhere in the batch.

## Palette audit

22 cycle 32 batch designs: warm-cream 8, warm-cream with rust 3 (cafe costs, pottery jobs, bread loaves; all warm subjects), cool-pale 10, pale-neutral 1, other-pale 1, dark 2 (regatta pair on the requested navy). Explicit burgundy calendar and regatta navy rendered as specified. Warm-cream grounds remain elevated (8 of 22) but rust pairings stayed on warm subjects this cycle.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: burgundy calendar with serif title and bound footer at both dates, regatta countdown's sail motif on navy, harbour layered scene with boats and lighthouse, tiles ticks and ring recomposed per size. Minor flaws, none P0: generous whitespace below the calendar grid; the fishing kit is a generic list over a wave band; low-contrast fog bars in the Gdansk dark render (weather-large item, scorer-noted, nothing obscured); tracked eyebrow headers persist as house convention. User feedback on cycle 31's hand-stacked lighthouse motif (janky primitive geometry) is addressed starting cycle 33 with a symbol-first motif policy in the generator prompt; the fuller fix, a curated glyph library in `lang/symbols.ts`, is tracked as follow-up work.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 32 by blind tally is clean: 22 of 22 final-valid records, 22 of 22 blind PASS, zero verified P0 defects, fit-warning tally 19 of 20 creates (the one exception the verified contrast false positive). By the strict zero-warning convention used for cycle 29's clean batch, the streak remains at zero because of that single false-positive warning; by the stop bar's numeric fit threshold (at least 18 of 20) the batch qualifies. Either way the loop continues per standing direction. Cycle 33 launches after this commit with the new symbol-first motif policy. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 32 batch designs), `results.json`, prompts at `evals/runs/cycle-32/prompts.json`, renders under `out/c32/` plus the January calendar render under `out/c32-jan/`. No reruns were needed this cycle, and no parallel rendered review for this cycle was present at commit time.
