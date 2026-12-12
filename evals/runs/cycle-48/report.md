# Cycle 48 QA report, Sill widget generation pipeline

Date: 2026-12-13. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 41394bf (cycle 47 verification).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-48/prompts.json` (buffer recreated after the cycle 47 worktree reset), ten categories with two each. Probes: computed calendar reliability in the batch slot (juniper), landscape motif rules second full batch (chalk stream), chart-label regression after the cycle 44 rule (bookbindery total 420), small recipe completeness (lemon cake servings), footer full-height regression (cauliflower cheese), flame.fill symbol motif (lantern festival pair), done-state texts (letters, deadlift), hero temperature (Lulea blizzard), 28-tick row (spindles).

Generator: `ember-go/muse-ember-1.1-free#max`, `variantObserved=max` on every attempted record. Batch result: 22 of 22 final-valid (19 first try; calendar and spindles at attempt three, slate edit at attempt four) in 571.1 seconds, with one generation warning class (calendar `contrast-low` false positive, verified on December and January renders, inherited by its slate edit).

## Blind scoring

Four fresh subagents (subsets 6, 6, 6, 4): 21 of 22 PASS as generated, with one verified P0:

- `c48-cal-small-ferryslip`, both modes: the decorative hill crest covered the tops of "Th" in "Thursday" under the numeral. Coordinator-verified on both renders. This is the cycle 34 decoration-overlap class recurring in a small date tile.

Fix: the prompt's decoration-overlap rule (system.md line 69) gained a small-date sentence: in a small date tile keep any hill or wave crest at least 8 points below the weekday baseline or drop the decoration; a crest covering the weekday letter tops fails even when the word stays guessable. Prompts rebuilt; suite green at 284. Focused rerun `c48-cal-small-ferryslip-r1` (attempt one, 51 seconds, zero warnings) restored the complete weekday in both modes and blind-passed. Scored design stands.

Held as generated: juniper calendar correct at December and January (computed grid verified in structure) with its slate edit preserving the juniper today marker; bookbindery total 420 intact in every size with whole labels and chart labels under their own bars; spindles 14 of 28 ticks and 70 of 140 sanding minutes with both names in every size; Lulea hero blizzard temperature with five rows and no contradictory footer; chalk stream both days named over smooth bands bleeding cleanly edge to edge with the sun clear above the crest and no silhouettes in the bands (tightened landscape rules held on a second full batch); Name of the Wind and Wise Man's Fear rows complete; letters and deadlift done-states in words; lantern festival flame motif clean in base and edit.

## Warning analysis

One warning class on scored designs, kept in the tally: the calendar `contrast-low` false positive, inherited by the slate edit. Creates with zero fit warnings: 19 of 20. The ferry-slip defect was checker-invisible; no other checker-invisible design defects were verified.

## Palette audit

22 scored cycle 48 designs, recreated classifier: warm-cream 8, cool-pale 8, other-pale 4, dark 2. Warm-cream with rust: 6 (lantern festival pair explicit amber, joinery, spindles, cauliflower cheese, lemon cake; warm subjects). Explicit juniper and festival amber rendered as specified. Two designs use dark grounds in both modes (saxophone fund, finish44 reading list; scorer C noted the near-identical light/dark fields).

## Taste pass

Coordinator pass over the gallery plus scorer notes. Strong: chalk stream scene clean under the tightened rules, juniper calendar clean at both dates, bookbindery labels whole in every size, flame motif clean. Minor flaws, none P0: the Lulea large bottom band ends as an inset stripe with hard floating ends (scorer-noted); detecting-kit icons are generic substitutions (location pin for the probe, bag silhouette) with a minimal coil ring; finish44 light and dark tiles look nearly identical on the dark navy field; generous whitespace below the calendar grids; tracked eyebrow headers persist as house convention.

## Status

The stop bar was met at cycle 23 and the loop continues per Zey's standing direction. Cycle 48 by blind tally is clean on scored designs (22 of 22 PASS after the ferry-slip rerun, zero verified P0 defects remaining) with generation caveats kept in the tally: one false-positive warning leaving 19 of 20 creates warnings-free, and one verified P0 fixed by prompt and rerun-passed. By the strict convention it is not strict-clean, so the strict-clean streak stays at one (cycle 40). Cycle 49 launches after this commit; its prompts were recreated during cycle 48 generation. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 48 batch and rerun designs), `results.json`, prompts at `evals/runs/cycle-48/prompts.json` and `rerun-prompts.json`, renders under `out/c48/` plus the January calendar render under `out/c48-jan/`. No parallel rendered review for this cycle was present at commit time.
