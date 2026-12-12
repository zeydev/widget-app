# Cycle 50 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: b75410c (cycle 49 verification). Bloat-fix commit 96dca0d landed mid-cycle (see below).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-50/prompts.json`, ten categories with two each. Probes: computed calendar reliability (harbour blue), chart-label regression after the cycle 44 rule (bakery costs total 615), footer full-height regression (mushroom risotto), small recipe completeness (lemonade), gearshape-class symbol motif (leaf.fill harvest pair, wheat bakery glyphs), done-state texts (postcards, plank), hero temperature (Reykjavik sleet), 24-tick row (garden steps), first full batch under scene grammar v2 (tidal harbour).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 22 of 22 final-valid (20 first try; calendar at attempt four, postcards at attempt two) in 474.2 seconds. Warnings at generation: harbour-steps small date `path-jagged` (straight-segment stepped hill) and tidal harbour `scene-stripes` (4 full-width bands, no gradient node). The calendar record is warning-free and coordinator-verified correct at December and January renders (computed grid in structure).

Reset incident (second): during first-run blind scoring the worktree was externally reset to main 45faa9d, wiping cycle 50 designs and renders. Branch restored to b75410c, helpers and prompts recreated, batch regenerated (this report scores the regenerated batch). First-run scorer verdicts (A and C passes, B and D missing-file failures) were discarded as they scored destroyed artifacts.

## Blind scoring

Four fresh subagents on Console `opencode/muse-ember-1.1-free#max` (subsets 6, 6, 6, 4): 19 of 22 PASS as generated, with three verified P0s and one rejected claim:

- `c50-countdown-small-chimneysweep`, both modes: decorative chimney rectangle and roof triangle outlines cross through "May" in "days · May 6, 2027" and run off the bottom tile edge. Coordinator-verified on both renders.
- `c50-recipe-small-lemonade`, both modes: dish name truncated to "Lemona..." with ellipsis. Coordinator-verified.
- `c50-progress-all-gardensteps`, small: tick row and measure name present but no "12 of 24" count text in either mode (medium and large pass). Coordinator-verified.
- REJECTED: `c50-edit-cal-slate` claimed missing CALENDAR eyebrow, legend, and "21 days left". Coordinator brief error: those elements belonged to the wiped first run's base calendar. The regenerated base has none of them (footer "Today · Thu, Dec 10"), and the edit render preserves the base layout exactly with slate-toned weekend dates and the harbour-blue today fill. Claim rejected with render evidence; scored design stands.

Fixes, all in `ai/prompts/system.md`: open-stroke outline motifs must sit fully inside the tile, base above bottom padding, clear of the meta/date line, or be dropped (line 69); small recipe dish name must fit whole at its size (characters × size × 0.62 for serif) before any truncation (line 49); every counted measure shows its count in text in every size, ticks alone never suffice (line 60). Prompts rebuilt; suite green at 287.

Reruns: CLI attempts (`-r1` ids) failed on provider rate-limit (ember-go route) and free-usage-limit 429 (Console CLI route) on 2026-12-13; those failures are recorded in the local results. The three reruns were then generated via the T3 subagent endpoint on `opencode/muse-ember-1.1-free#max` as `-r2` designs (coordinator-appended records; `variantObserved` null because the endpoint does not instrument it, timings not instrumented). All three are checker-valid (chimney sweep carries one `contrast-low` warning at 4.42:1 on a 14pt label, kept in the tally) and blind-passed with zero claimed P0s. Scored replacements: `c50-countdown-small-chimneysweep-r2`, `c50-recipe-small-lemonade-r2`, `c50-progress-all-gardensteps-r2`.

Held as generated: harbour-blue calendar correct at December and January with its slate edit preserving the today fill (first-try slate generation again); bakery costs total 615 intact in every size with whole labels, true largest-share claim, and per-bar labels under their own bars; mushroom risotto footer glyphs complete; orienteering week with rest days named and no invented scores; Reykjavik hero temperature and consistent five-day sample rows with a true coldest-day claim; harvest pair with clean leaf motif and edit applied.

## Warning analysis

Generation records: 18 of 20 creates warnings-free (harbour-steps `path-jagged`, tidal harbour `scene-stripes`). Scored set after rerun replacement: 17 of 20 creates warnings-free (the chimney sweep rerun adds a `contrast-low` warning). The three verified P0s were all checker-invisible. Strict-clean status fails regardless (verified P0s as generated); the strict-clean streak stays at one (cycle 40).

## Palette audit

22 batch designs, recreated classifier: cool-pale 11, other-pale 6, warm-cream 5, dark 0. Warm-cream with rust: 4 (bakery costs, bakery jobs, mushroom risotto, quince jars; warm subjects). Explicit harbour blue, orchard green rendered as specified. Rerun grounds differ (dark slate chimney sweep, pale green garden steps, warm lemonade) and are not in this count.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Grammar v2 first full cycle: the tidal harbour scene is improved over the cycle 49 millpond (gradient glow, overlapping smooth bands, lighthouse glyph seated on the far ridge, cropped foreground occluder) but remains stripe-led: the sun is a plain floating disc, reflection marks read as bare dots, and the checker still flags `scene-stripes` because the model produced four bands with the gradient in a fill rather than a sky node. Scorer C quality-noted the hard diagonal floating point on the foreground occluder. Other minor flaws, none P0 beyond the fixed three: harbour-steps stepped hill reads as pixel stairs under the weekday (scorer called the tiers clean; the checker warning stands); Reykjavik small right field largely empty though the temperature is the hero; weather large wave band ends float inset; generous whitespace below calendar grids.

## Repo bloat fix (landed mid-cycle)

Per Zey's request via the agentic-verification thread, commit 96dca0d stops tracking eval run outputs: `evals/runs/*/results.json`, `designs/`, and `.lock` are gitignored and `evals/runs` was removed from the index (files stay on disk; history unchanged). The eval writer now also writes a compact `summary.md` (model, date, prompt count, per-prompt pass/attempts/warnings) in each run folder, and that summary is the only run artifact committed going forward. Verified with `git check-ignore` and `npm test` green at 287. Interpretation recorded in the commit: cycle report and prompt files under `evals/runs/cycle-*/` are small QA records, not run outputs, and remain trackable by explicit add; the roughly 610k lines of results and design JSONs no longer are. Already-committed bloat stays in history (no rewrite, per instruction); a history filter remains available later if Zey wants the pack shrunk.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 50 generation was clean on records (22 of 22 valid, 20 first-try) but produced three verified design P0s, each fixed by prompt and rerun-passed through the T3 endpoint after CLI generation hit provider limits on both routes. Cycle 51 launches after this commit; its generation route (CLI versus T3 subagents) will be chosen by whichever endpoint is live, with records naming the model honestly either way. Targets unchanged.

Artifacts: prompts at `evals/runs/cycle-50/prompts.json` and `rerun-prompts.json`, this report, run summary at `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/summary.md`; full results and designs stay local and gitignored after 96dca0d. Renders under `out/c50/` plus the January calendar render under `out/c50-jan/`. No parallel rendered review for this cycle was present at commit time.
