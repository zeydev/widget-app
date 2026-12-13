# Cycle 101 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 311907d (cycle 100 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-101/prompts.json`, ten categories with two each. Probes: computed calendar reliability (bronze, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (joiner costs total 204), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (parsley soup Vegetable loop, chard watering lines, rye-sowing steps), count-label frame width after the cycle 98 beans estimates (wide frames instructed; chard and joiner earned zero warnings), small recipe completeness (bakewell slice), symbol motifs (custom lantern glyph on meadow gold, camping-kit lantern in the item list), done-state texts (seventy bilberries, burpees), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Jyväskylä kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Jyväskylä named in header first try again), forecast temperature-column edge after the cycle 94 Kotka fix (Jyväskylä temperatures whole inside the padding first try), two-part scope completeness after the cycle 93 cabbages fix (chard small header whole first try), 44 rows at 11 four-row stepped ticks under the 20-item limit with the step stated in text (chard), scene grammar v2 fifty-second full cycle (fell village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals, all first-output valid with no trims or repairs. Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs) and the steps date `path-jagged` (the harbour-steps motif is built from straight-edged slabs and reads blocky, but the weekday sits well clear of it). Creates with zero warnings on records: 18 of 20 (calendar create and steps date carry warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: bronze calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the bronze today fill; joiner costs total 204 with "this month" in every size and no ellipsised header; parsley soup Vegetable loop complete with its footer inside the canvas; chard 22 of 44 and 90 of 180 with both measure names, the full this-week-so-far scope, and the four-row tick step stated in every size (eighth consecutive first-try pass of the scope probe after the cycle 93 fix, and zero overflow estimates after the wide-frame instruction); Jyväskylä five-day naming Jyväskylä in its header with every temperature whole inside the right padding and a true coldest footer (seventh consecutive first-try pass of the temperature-edge probe after the cycle 94 fix); bakewell slice whole at small with time and servings; bilberries header whole at seventy; fell scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the bronze today circle kept, last mowing words under the count with the lantern motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` and steps date `path-jagged`. All kept in the tally. Creates warnings-free in the scored set: 18 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 8, warm-cream 7, cool-pale 7, dark 0. Warm-cream with rust: 4 (explicit bronze calendar pair, filbert countdown, joiner timber; meadow gold falls outside the rust accent band). Even three-family spread.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 fifty-second cycle: the fell scene passes blind with zero checker warnings and all text clear above a full-width inset panel, but it is the sparsest scene of the recent run: a dominant gradient sky, a small sun disc low at the left with a tiny paw-like mark beside it, thin ridge bands compressed at the base, two long pale path scratches, and a dark occluder cropped at the right edge, with no legible fold or bridge focal element. Residual flaws are the near-empty sky, the scratch-like paths, and the missing narrative focal. Other minor flaws, none P0: the steps date motif is literal blocky slabs (the `path-jagged` warning is fair on taste grounds while the weekday stays clear); the chard tick fill rounds 22 rows to six filled four-row ticks against the stated step, with the text counts authoritative; the timpani tracked header spaces its letters wide enough that a scorer quoted it as "TIM PANI", though the word is whole; tracked eyebrow headers persist as house convention elsewhere.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 101 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 102 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-101/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c101/` plus the January calendar renders under `out/c101-jan/` and `out/c101-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
