# Cycle 98 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: e62463b (cycle 97 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-98/prompts.json`, ten categories with two each. Probes: computed calendar reliability (deep teal, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (dairyman costs total 202), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (carrot soup Vegetable loop, beans watering lines, stonewalling steps), small recipe completeness (parkin), symbol motifs (vendored wheat glyph on harvest amber, sailboat greeting the reed boat in the scene), done-state texts (forty damsons, press-ups), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Rovaniemi kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Rovaniemi named in header first try again), forecast temperature-column edge after the cycle 94 Kotka fix (Rovaniemi temperatures whole inside the padding first try), two-part scope completeness after the cycle 93 cabbages fix (beans small header whole first try), 64-row ticks at the 20-item stepped limit (beans), scene grammar v2 forty-ninth full cycle (marsh village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the marsh scene first output exceeded the schema padding bound on four scene elements and was repaired in-session by converting the oversized leading paddings to offsets, recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs), the marsh `scene-stripes` (five filled bands; gradient carried in a fill), and two beans `text-overflow` estimates on narrow count-label frames (false positives on visual evidence: "16 of 32" and "60 of 120" render whole on one line at small and medium). Creates with zero warnings on records: 17 of 20 (calendar create, marsh scene, and beans progress carry warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s, no prompt change. Held as generated: deep teal calendar correct at December and January renders (computed grid in structure) with its slate edit keeping the deep teal today fill; dairyman costs total 202 with "this month" in every size and no ellipsised header; carrot soup Vegetable loop complete with its footer inside the canvas; beans 16 of 32 and 60 of 120 with both measure names and the full this-week-so-far scope in every size (fifth consecutive first-try pass of the scope probe after the cycle 93 fix; both overflow estimates verified false positives against the renders); Rovaniemi five-day naming Rovaniemi in its header with every temperature whole inside the right padding and a true coldest footer (fourth consecutive first-try pass of the temperature-edge probe after the cycle 94 fix); parkin whole at small with time and servings; damsons header whole at forty; marsh scene with all text clear above the panel and every repaired-offset element inside the frame; both edits applied (slate weekends with the deep teal today circle kept, apple pressing words under the count with the wheat motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low`, marsh `scene-stripes`, beans pair `text-overflow` estimates. All kept in the tally. Creates warnings-free in the scored set: 17 of 20. Not strict-clean under the zero-warning tally despite the blind-clean result; the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: other-pale 12, warm-cream 5, cool-pale 3, dark 2. Warm-cream with rust: 5 (explicit harvest-amber pair, carrot soup, parkin, quinces; marsh ground is other-pale on a rust accent). Other-pale becomes the modal family this cycle.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-ninth cycle: the marsh scene passes blind with all text clear above a full-width inset panel (green-to-orange gradient sky in a fill, rust sun disc floating unoccluded, cottage/boat/bird/wheat glyphs scattered across the bands, a thick pale wedge path reading as a road or scratch, dark foreground occluder dome cropped at the right edge); every element stays inside the panel after the offset repair. Residual flaws are the panel's hard side edges, the floating unoccluded sun, the wedge path, and decorative glyphs (cottage, bird) with no narrative tie to the two days. Other minor flaws, none P0: the beans count labels sit in frames narrower than their text (renders whole, but the estimates flag a fragile margin); two dark-ground tiles (baritone navy, quince olive) read well in both modes; tracked eyebrow headers persist as house convention elsewhere.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 98 is blind-clean (22/22 scored PASS, zero verified P0s, no prompt change) but not strict-clean under the zero-warning tally because checker warnings are kept, so the strict streak stays at one. Suite green at 288 tests. Cycle 99 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-98/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c98/` plus the January calendar renders under `out/c98-jan/` and `out/c98-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
