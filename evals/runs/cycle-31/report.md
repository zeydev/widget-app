# Cycle 31 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 2f47f89 (cycle 30 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-31/prompts.json`, ten categories with two each. Probes: computed calendar reliability in the batch slot (indigo), amount-column total at small (studio costs), done-state texts (eggs, yoga), hero temperature (Bergen rain), 34-tick row (notebooks), tracked travel header and split-column training title (the cycle 28 and 30 defect classes).

Generator: `ember-go/muse-ember-1.1-free#max` requested for all items. Result: 22 of 22 final-valid (20 first try; calendar and camp kit after one repair each), zero generation warnings in every record, coordinator sweep clean. Twenty-one records show `variantObserved=max`; the bran muffins record shows `variantObserved=null` despite the requested max in the run configuration, recorded here honestly and not claimed as max. Two items needed one outer transient retry each (scarves small at 342 seconds, solstice edit at 335 seconds) while their records show attempt one, the same accounting gap noted in cycle 25. The computed calendar verifies at December and January renders with a white numeral readable inside the indigo fill in both modes. Batch generation 694.9 seconds including those retries.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 20 of 22 PASS as generated, with two claimed P0 defects, both verified by the coordinator against the renders. No rejected claims. Both are recurrences of classes prompt-ruled in earlier cycles, on new surfaces:

1. **c31-travel-large-lighthouse, large (both modes):** the tracked eyebrow header "TWO DAYS AT THE LIGHTHOUSE" renders with glyph bottoms sliced off above its short accent rule; only letter tops show. Both days, places, and the coastal scene were otherwise complete. Fix: the headline-over-rule prompt rule now explicitly covers every header and eyebrow line, counting tracking in the width and requiring a frame at least font size times 1.3 tall, with shortening or untracking as the remedy. Focused rerun `c31-travel-large-lighthouse-r1` uses a short "THE LIGHTHOUSE" eyebrow over a "Two days" title with complete glyphs, and blind-passed.
2. **c31-training-medium-swimming, medium (both modes):** the split-column title breaks mid-word, reading "Swimmin / g week". Sessions, rest days, and the no-invented-scores requirement were otherwise correct. Fix: the split-column title rule now sizes the title font so its longest word fits the column at scale 1, with the per-character width arithmetic stated. Focused rerun `c31-training-medium-swimming-r1` sets "SWIMMING WEEK" as a one-line tracked header over a full-width session list, and blind-passed.

Everything else held as generated, including the cycle 30 retest in the same shape: studio total 825 intact on one line in every size with no header split, calendar correct at both dates with its slate edit preserving the indigo marker, notebooks counts (17 of 34 ticks, 75 of 150 ring) with both names in every size, scarves halfway ring with three filled of six dots, Bergen hero rain temperature and five rain-or-drizzle rows with a true footer claim, eggs and yoga done-states in words, solstice edit adding "market day" under the count with the candle motif kept. Snapshot offsets (solstice 375 days, library card 262) within one day of the reference calculation.

## Warning analysis

No record warnings and a clean sweep, yet two defects shipped, both in the checker-invisible family (a wrapping or fixed-height frame whose own estimate passes while glyphs slice or words split). These are now the dominant defect class: three of the last four cycles' verified P0s are mid-word breaks or baseline slices inside frames the checker estimates as fitting. The prompt rules carry sizing arithmetic for both; a checker lint that samples wrapped lines for mid-word breaks and compares frame heights against line heights remains the durable fix and is still open, as is Swift checker parity.

## Palette audit

22 cycle 31 batch designs: warm-cream 5, warm-cream with rust 4 (scarves progress, lentil stew, bran muffins, lighthouse travel; the first three are warm subjects, the travel accent is a gold-brown on cream), cool-pale 8, pale-neutral 3, other-pale 3, dark 3 (solstice pair on the requested candle-amber dark plum, small lighthouse quote on dark navy by choice). Explicit indigo calendar and candle amber rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: indigo calendar clean at both dates, solstice countdown's candle row on dark plum, Bergen hero temperature centered and large, notebooks ticks and ring recomposed per size. Minor flaws, none P0: generous whitespace below the calendar grid; the quilt tile's middle is sparse; the camp kit composition is a generic list with a tent motif; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 31 as generated: 22 of 22 final-valid records, zero warnings, 20 of 22 blind PASS with two verified P0 defects (recurrences of the header-slice and mid-word-split classes), both fixed by strengthened prompt rules and blind-passed on focused reruns. No clean streak extends (cycle 29 remains the last clean batch). Cycle 32 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 31 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-31/prompts.json` and `rerun-prompts.json`, renders under `out/c31/` plus the January calendar render under `out/c31-jan/`. No parallel rendered review for this cycle was present at commit time.
