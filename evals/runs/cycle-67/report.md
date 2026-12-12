# Cycle 67 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: a383e85 (cycle 66 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-67/prompts.json`, ten categories with two each. Probes: computed calendar reliability (slate blue), chart-label regression after the cycle 44 rule (quarry stone total 1450), footer full-height regression (beetroot caraway soup), small recipe completeness (pikelets), symbol motifs (flame.fill wassail pair), done-state texts (quinces, burpees), hero temperature (Vaasa drizzle), 22-tick row (stiles repaired), scene grammar v2 eighteenth full cycle (lighthouse), built-subject focal clause sixth full cycle (the cycle 61 rule, lighthouse glyph).

Generation route: T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` (CLI routes still limited), coordinator checker validation per group, coordinator-appended records (`variantObserved: null`, timings uninstrumented). Result: 22 of 22 checker-valid finals. One generation repair: harp fund first output carried a trailing extra brace, coordinator-trimmed and revalidated as attempt 2. Warnings on records: only the calendar pair `contrast-low` (known today-numeral false positive, visually verified at December and January renders). Creates with zero warnings on records: 19 of 20 (only the calendar create carries the false-positive warning).

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0, a last-text-row-under-dome recurrence:

- `c67-countdown-small-grafting`, both modes: a large green dome covers the middle of the "April 11, 2027" date line, leaving only the month start and year end peeking out. Coordinator-verified.

No claimed P0 was rejected this cycle. Fix: `ai/prompts/system.md` line 69 dome crest cap gained a dome-over-date example (after the cycle 63 twin-dome and footer examples). Prompts rebuilt; suite green at 287. The focused rerun blind-passed at attempt one with zero warnings. Scored replacement: `c67-countdown-small-grafting-r1`.

Held as generated: slate-blue calendar correct at December and January renders (computed grid in structure) with its slate edit preserving the slate-blue today fill; quarry stone total 1450 intact in every size with "this month" in every size and chart labels under their own bars (medium and large bars float rather than sharing a baseline, a minor note only); beetroot soup footer complete; pikelets name whole with servings; quinces and burpees done states in words; Vaasa five-day rows with a true warmest footer fully inside; stiles 11 of 22 with eleven filled ticks and 55 of 110 path minutes read in every size; wassail pair with a clean flame motif and edit applied.

## Warning analysis

Scored-set warnings: calendar pair `contrast-low` only (false positives on visual evidence), all kept in the tally. Creates warnings-free in the scored set: 19 of 20 (the rerun is warning-free). One verified P0 as generated breaks strict-clean status; the streak stays at one (cycle 40).

## Palette audit

22 designs, recreated classifier: cool-pale 9, other-pale 7, warm-cream 5, pale-neutral 1, dark 0. Warm-cream with rust: 3. Explicit slate blue and orchard brown rendered as specified.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 eighteenth cycle: the lighthouse scene passes blind with all text clear above an inset bottom panel (gradient sky with a warm central band, haloed sun disc straddling the far crest, lighthouse glyph seated on a ridge at a power point, pale leading path running to it, wave marks at lower left, dark occluder dome at lower right); residual flaws are the panel's hard inset edges, the wave marks clipped at the panel bottom edge, and the sun disc reading as a plain target beside its halo ring. Other minor flaws, none P0 beyond the one fixed: quarry-stone medium and large bars float at differing heights; wassail flame has a tiny separated speck at its tip; towpath weekday sits well clear but the tile is sparsely composed; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 67 produced one verified P0 (a dome covering the middle of a countdown date line, the cycle 63 dome-cap class recurring in a submerged-z-order variant), fixed by a salient example and rerun-passed. The text-on-decoration family remains dominant across weekday, footer, caption, and dome variants; the durable checker lint for decoration-versus-text overlap remains the open structural fix in the verification audit. Cycle 68 launches after this commit on the T3-endpoint route. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-67/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored. Renders under `out/c67/` plus the January calendar render under `out/c67-jan/`. No parallel rendered review for this cycle was present at commit time.
