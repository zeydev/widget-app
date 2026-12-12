# Cycle 47 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8a80479 (cycle 46 verification).

## Recovery note

Midway through the first cycle 47 generation, the worktree was externally reset to main (`7d20d32`), which deleted the untracked run folder, the cycle 47 prompts, the drafted cycle 48 to 53 prompt buffers, and the `out/` QA helpers. The branch was restored to `8a80479` on Zey's decision; all cycle commits through 46 were intact. The partial first cycle 47 batch (11 items) never scored and is discarded. This report covers a fresh cycle 47 batch recreated afterward (same themes, new amounts and dates). The `out/` helpers (`render-jan.ts`, `inspect-cal.mjs`, `checker-sweep.ts`, `palette-audit.mjs`) were recreated functionally; the palette classifier is a fresh implementation, so family counts from this cycle are not directly comparable with pre-reset audits.

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-47/prompts.json`, ten categories with two each. Probes: tightened landscape motif rules in force for the first full batch (fishing port), computed calendar reliability in the batch slot (bronze), chart-cell regression after the cycle 44 rule (garden centre total 740), small recipe completeness (iced tea servings), footer full-height regression (beetroot soup), book.fill symbol motif (book fair pair), done-state texts (seed trays, skipping), hero temperature (Oulu flurries), 36-tick row (fence posts).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 21 of 22 final-valid (20 first try; calendar at attempt four with the established `contrast-low` false-positive warning, verified on December and January renders) in 531.5 seconds. The slate calendar edit failed incomplete JSON at attempt four in the batch and again on rerun one; it recovered at attempt three on rerun two, inheriting the base calendar's warning. All 22 scored designs exist after that recovery.

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 22 of 22 PASS on scored designs. One claimed P0 was rejected with evidence:

- Scorer D claimed `c47-edit-countdown-bookfair` failed because the right-side motif is a solid block, not a recognizable book. Coordinator verification: the motif is byte-identical in base and edit renders (the edit preserved it exactly, as requested), scorer A independently read the same base motif as a clean filled symbol, and the glyph is the library `book.fill` (a solid closed-book path whose page curve is faint at small sizes). All required text is present and unobscured. Per the rubric a minimally detailed motif is a quality flaw, not a P0. Claim rejected.

Held as generated: bronze calendar correct at December and January (computed grid verified in structure) with its slate edit preserving the bronze today marker; garden centre total 740 intact in every size with whole labels; fence posts 18 of 36 ticks and 55 of 110 creosoting minutes with both names in every size; Oulu hero flurry temperature with five rows and a non-contradictory footer; fishing port both days named over smooth bands with sun, moon, and sailboat symbols clean and clear of text (first full-batch test of the tightened landscape rules: no hut blob, no pill stacks, no sun on the crest); Left Hand of Darkness and Earthsea rows complete; seed trays and skipping done-states in words; iced tea keeps "Serves two" at small.

## Warning analysis

One warning on scored designs, kept in the tally: the calendar `contrast-low` false positive, inherited by the slate edit. Creates with zero fit warnings: 19 of 20. No checker-invisible design defects were verified this cycle.

## Palette audit

22 scored cycle 47 designs, recreated classifier: cool-pale 10, other-pale 8, warm-cream 4. Warm-cream with rust: 3 (bronze calendar pair explicit, bakery jobs; warm subjects). Explicit bronze and library green rendered as specified. Rust-toned accents on cool or other-pale grounds (timpani gold, sprint red, kite coral, fishing port) are not warm-cream pairs.

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: fishing port scene now follows the tightened rules (symbols for sun, moon, and sailboat; two smooth bands running the full inner width), bronze calendar clean at both dates, garden centre lists whole in every size. Minor flaws, none P0: the fishing port bands still end in straight vertical cuts at the inner padding edges and the Oulu large footer band has hard floating ends (scorer-noted; the band-end rule held only partially); the water tower small-date motif is a simplified capsule tank on legs (scorer A noted, obscures nothing; scene words in small dates still tempt primitive objects); the beetroot soup motif is a large flat primitive beet shape; the finish43 top-right purple square is crude; generous whitespace below the calendar grids; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 47 by blind tally is clean on scored designs (22 of 22 PASS, zero verified P0 defects, one rejected claim) with generation caveats kept in the tally: 21 of 22 batch-final-valid before the slate recovery, and one false-positive warning leaving 19 of 20 creates warnings-free. By the strict convention it is not strict-clean, so the strict-clean streak stays at one (cycle 40). Cycle 48 launches after this commit; its prompts were recreated during cycle 47 generation. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 47 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-47/prompts.json`, `rerun-prompts.json`, and `rerun2-prompts.json`, renders under `out/c47/` plus the January calendar render under `out/c47-jan/`. No parallel rendered review for this cycle was present at commit time.
