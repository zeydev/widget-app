# Cycle 21 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 97a660c (cycle 20).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-21/prompts.json`, ten categories with two each. Regression probes for cycle 19 and 20 fixes: calendar whole-stack height and literal month title (plum), day-strip labels (rowing), done-state texts (letters, yoga), hero temperature (Oslo), tick row at 24 with both measure names in every size (scales).

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 20 of 22 batch slots produced checker-valid designs (15 first try, 5 after repair). The calendar slot exhausted four attempts with incomplete JSON (185 seconds) and produced no design; its slate edit cascaded at attempt zero. Generation warnings: the forest design carried 3 `path-jagged` warnings and the scales design 2 `text-overflow` warnings (small and medium); the other 18 valid designs were warnings-free. `variantObserved=max` on every record that reached the provider. Batch generation 591.6 seconds.

## Blind scoring and verified defects

Four fresh subagents (subsets 6, 6, 6, 4). Because the calendar slot had no batch design, the first focused rerun pair (`-r1`, generated under the cycle 20 literal-month rule) was scored in the calendar slots. Result: 20 PASS, 2 FAIL items in one defect class, all verified by the coordinator on enlarged crops of the renders. No rejected claims.

Defect class, calendar weekday misalignment: in both `c21-cal-large-month-r1` and `c21-edit-cal-slate-r1`, day 1 sits under MON and the circled today (10) under WED in both modes, although December 1, 2026 is a Tuesday and December 10 is Thursday. The first `data.weeks` row carries one blank before day 1 instead of two: a count-back error by the generator, shifting the whole month one column. The literal-month rollover behavior itself worked (January render keeps the December title and grid with no today marker), and scorers explicitly did not count the generation-stamped Saturday footer weekday against the design under the two-day snapshot tolerance.

Everything else passed, including cycle 19 and 20 retests: letters and yoga done-state texts, hero Oslo temperature, rowing day labels complete with rest days named and no invented splits, garden-centre scope and 595 total in every size with the "pots cost the most" claim true (210 is the largest amount), scales counts and both measure names readable in all three sizes, long book titles complete at medium, smooth forest bands, and the market-day edit applied with the tram motif kept.

## Warning analysis

Two generation-time warning clusters were investigated rather than scored as defects:

- Forest `path-jagged` (3, on the pine silhouettes): the lint fired on any filled straight-segment path regardless of frame shape, but the rule it encodes covers wide, short bands. The warned paths are tall, narrow silhouettes (36x66, 24x44, 38x74) that render as deliberate pine forms, confirmed by scorer C and the parallel review. Fixed below.
- Scales `text-overflow` (2 fit warnings, small and medium "Piano scales" labels): the estimator judges the labels too wide for their allocated columns, but both fit on one line in the renders and scorer D found every size readable. Recorded as estimator false positives, same family as the cycle 3 height estimator. The batch therefore has 19 of 20 creates with zero fit warnings, and is not warnings-free.

## Fixes landed

- Prompt (Calendars section): the weekday-of-the-1st rule now requires the written count-back (weekday of today minus day-of-month minus 1, modulo 7, Sunday as 0), states that the blanks before day 1 equal that weekday index, and demands the cross-check that today's date lands under today's weekday in the same grid, with the December 2026 off-by-one named as a failed calendar.
- Checker (`lang/checker.ts`): `path-jagged` now warns only on band-like frames (wide relative to height, or unknown dimensions); tall or narrow silhouette frames are exempt. Regression test added in `lang/checker.test.ts`; the forest design sweeps warnings-free under the refined lint. Tests 279 green (278 plus the new test), prompt bundle rebuilt.

## Focused reruns

- Round 1 (`-r1` pair, after repair at attempt two for the create, first try for the edit): literal title and month-guarded today verified structurally and on December and January renders, but the grid was shifted by one column as scored above. Recorded as the scored slot designs.
- Round 2 (`-r2` pair under the count-back rule; create after repair at attempt two, edit first try; zero warnings, max variant): structure verified by the coordinator (`data.weeks` first row is two blanks then 1..5, last row ends 31 under Thursday), and blind PASS for both items: day 1 under TUE, circled 10 under THU, 31 under THU, slate weekends applied in the edit with plum today preserved. The r2 footer ("31 days in December") carries no weekday or day binding, so it is rollover-consistent at any date.

Calendar generation truncation remains a watch item: the longest prompt shape failed four attempts in the batch slot and needed repair attempts in both rerun rounds, as in cycle 19. Reruns do not count toward the batch.

## Palette audit

20 batch designs present (calendar slot missing): warm-cream 3, warm-cream with rust 2 (mushroom risotto and cinnamon porridge, both warm food subjects), cool-pale 9, other-pale 5, pale-neutral 1, dark 2 (the deep-green market countdown and its edit, explicit color obeyed). The warm-cream finish17 list carries a plum accent, not rust. No unspecified cool subject landed in the cream-and-rust pairing.

## Taste pass

Coordinator pass over the gallery. Strong: letters done-state tile ("Both posted", "Letters posted today", "2 OF 2" with twin envelopes); Oslo hero temperature; forest bands smooth with clean pine silhouettes; market countdown on deep green with gold tram rails; garden-centre bars encoding labeled amounts. Minor flaws, none P0 beyond the calendar class above: generous empty space below the calendar grids; scales large carries substantial empty space under its content; the scarf tile's three decorative pill bars duplicate the ring encoding (scorer PASS); tracked eyebrow headers persist as house convention.

## Status

Cycle 21 does not meet the stop bar and resets the clean count: only 20 of 22 batch slots produced designs, both scored calendar slots failed blind on a verified weekday-misalignment P0, and one create carries fit warnings (estimator false positives on the renders). Cycle 20 remains the sole clean batch since the reset. Both fixable causes are addressed at prompt and lint level and proven on reruns; calendar truncation on the longest prompt shape stays on watch. The loop continues per Zey's direction; cycle 22 launches after this commit with the count-back as a built-in calendar probe. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 21 batch designs and calendar rerun rounds 1 and 2 with their edits), `results.json`, prompts at `evals/runs/cycle-21/prompts.json`, `rerun-prompts.json`, `rerun-edit.json`, `rerun2-prompts.json`, `rerun2-edit.json`, parallel review at `evals/runs/cycle-21/rendered-review.md`, renders under `out/c21/`.
