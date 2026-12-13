# Cycle 94 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: c7388d1 (cycle 93 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-94/prompts.json`, ten categories with two each. Probes: computed calendar reliability (terracotta, explicit family) with a slate weekend edit, split-header and total-row regressions after the cycle 74 and 76 rules (market costs total 97), descender regressions after the cycle 73-85 rules under the fixed renderer line-height (barley soup Vegetable loop, leeks watering lines, cider making steps), small recipe completeness (welsh cakes), symbol motifs (star on aurora teal, lighthouse glyph standing in for the signal tower in the scene), done-state texts (ten juniper berries, dead hangs), hero temperature with the caption clear of any hill after the cycle 86 Kokkola fix (Kotka kept a snowflake cue at the edge), forecast place naming after the cycle 87 Kemi fix (Kotka named in header first try again), two-part scope completeness after the cycle 93 cabbages fix (leeks small header whole first try), 44-row ticks at the 20-item stepped limit (leeks), scene grammar v2 forty-fifth full cycle (firth village, measured vstack scene brief with every element inside the frame). The reading probe carried two Hardy titles at medium.

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals (21 first-output valid; the finish90 reading tile needed a coordinator trailing-brace trim, recorded as attempt 2). Warnings on records: the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders in both designs) and the same pair's `text-overflow` estimate on the calendar title frame (false positive on visual evidence: "December 2026" renders whole on one line). The firth scene earned zero warnings, including no `scene-stripes`. Creates with zero warnings on records: 19 of 20 (only the calendar create carries warnings). All renders use the fixed renderer line-height from cycle 85.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 22 of 22 PASS, zero claimed P0s. One defect was caught earlier, at coordinator render review before blind scoring, and verified against the renders:

- Kotka five-day forecast: every temperature was clipped at the right canvas edge with its degree mark cut off (rows ran to "-2", "-6" at the edge) while the condition words survived; the checker fit estimate passed it. Fixed by adding a temperature-column edge rule to the five-row forecast clause (the column ends inside the right padding at every row). Rerun keeps every temperature whole inside the padding with a true coldest footer, and the blind scorer passed it.

No claimed P0 was rejected this cycle. Held as generated: terracotta calendar correct at December and January renders (computed grid in structure, title whole despite the overflow estimate) with its slate edit keeping the terracotta today fill; market costs total 97 with "this month" in every size and no ellipsised header; barley soup Vegetable loop complete with its footer inside the canvas; leeks 11 of 22 and 33 of 66 with both measure names and the full this-week-so-far scope in every size (first clean pass of the scope probe after the cycle 93 fix); welsh cakes whole at small with time and servings; juniper header whole at ten; firth scene with all text clear above the panel and every element inside the frame; both edits applied (slate weekends with the terracotta today circle kept, aurora watch words under the count with the star motif kept).

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` and `text-overflow` (both false positives on visual evidence). All kept in the tally. Creates warnings-free in the scored set: 19 of 20. Not strict-clean (one verified defect as generated plus kept warnings); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 scored designs, recreated classifier: warm-cream 8, other-pale 8, cool-pale 6, dark 0. Warm-cream with rust: 6, driven by the explicit terracotta calendar pair and warm food/craft subjects (market sand, cider amber, barley and welsh-cake tiles, survey sand). Noted for the taste pass.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 forty-fifth cycle: the firth scene passes blind with zero checker warnings and all text clear above a rounded full-width panel anchored at the bottom padding (orange-to-pale gradient sky, small sun glyph floating left of center, waves glyph on the near water band at the left, lighthouse glyph with beam ticks for the signal tower on the mid ridge at the right, pale shoreline path line along the base, dark foreground occluder cropped at the right edge); every element stays inside the panel. Residual flaws are the panel's still-hard lower edges, the sun glyph floating unoccluded, the shoreline line doubling as a long scratch, and the lighthouse glyph standing in for the signal tower. Other minor flaws, none P0: the leeks small tile drops its percent readout while keeping the ring and count; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 94 is scored-clean after one fix (22/22 scored PASS, one verified defect fixed by prompt and rerun-passed) but not strict-clean under the zero-warning tally, so the strict streak stays at one. Suite green at 288 tests. Cycle 95 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-94/prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c94/` plus the January calendar renders under `out/c94-jan/` and `out/c94-jan-slate/`. No parallel rendered review for this cycle was present at commit time.
