# Cycle 18 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 6bc9bed (cycle 17).

## Batch and generation

20 fresh creates plus 2 edit turns at `evals/runs/cycle-18/prompts.json`, ten categories with two each. Regression probes built in: split-column picnic header (cycle 17 column-budget fix), small-weather hero (cycle 16 rule), hedge band smoothness, 9-tick row, this-month scope.

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid, 20 first try (best first-try rate yet), 2 after repair at attempt two. `variantObserved=max` on all 22 records. Two records carried one warning each at generation time (`foreach-axis` on eggs and picnic kit); both investigated below and resolved as lint false positives on correct nested-grid encodings. After the lint refinement the sweep shows zero warnings on all 22 batch designs.

## Lint refinement (false positives found and fixed)

The `foreach-axis` lint flagged two correct designs: a nested foreach grid of egg shapes (outer foreach over rows, inner foreach over row items) and a nested checkerboard grid on the picnic tile. The lint now warns only on flat per-item rows with no nested foreach, which is the cycle 14 defect pattern. Evidence: the original `c14-progress-all-week` design still warns three times (small, medium, large); both cycle 18 grids now sweep clean; a new unit test pins the nested-grid quiet case. Test count 278.

## Blind scoring and the one verified P0

Four fresh subagents (subsets 6, 6, 6, 4): 21 PASS, 1 FAIL, verified by the coordinator on the render, no rejected claims.

Verified P0: `c18-habits-small-eggs` (small) shows six egg shapes and a tiny check with no words anywhere. Subject and collected state are never named in text. Imagery plus a check does not satisfy a done-state tile.

Everything else passed, including both batch edits (slate weekends with rust today kept; sailing day added with the wave motif kept), the picnic split-column header complete with no truncation (the cycle 17 regression probe passed), the workshop ledger in every size (amounts sum to 1,270, percentages and largest-cost claim true, this-month scope present in every size), Dublin hero temperature large and centered, hedge bands smooth, and the 9-tick garden-bed row with both counts readable in every size.

## Fix and focused rerun

Prompt rule landed in `ai/prompts/system.md`: a done-state tile names its subject and state in words, with the count as text; pictures and a check mark supplement the words and never replace them. Bundle rebuilt.

Rerun (`rerun-prompts.json`, same prompt): valid first try, zero warnings, max variant. Blind scoring PASS in both modes: "Eggs collected today" title, six egg shapes, "All six · 6 of 6" footer, small check present. Coordinator verified the render by eye. Reruns do not count toward the batch.

Execution note: the first rerun launch failed on the run-folder lock because a parallel eval process in the same worktree owned it at that moment. The lock holder finished on its own (four spot reruns: balcony, picnic kit, pasta, garden beds, all valid first try with zero warnings, recorded in the shared `results.json`). Their design files are included in this commit to keep `results.json` consistent; they are not cycle 18 batch items and were not scored here. The rerun was then relaunched cleanly.

## Palette audit

22 cycle 18 batch designs: warm-cream 7, warm-cream with rust 7, cool-pale 5, other-pale 6, dark 4. The warm-cream uptick from cycles 16 and 17 is explained by this prompt set, not default drift: the explicitly requested rust calendar (counted twice, base and its edit share the palette), workshop timber, window-light date tile, knitted scarf, pasta, and peach smoothie are all warm subjects inside the reserved set. No unspecified cool or neutral subject landed warm-cream this batch.

## Taste pass

Coordinator pass over the gallery. Strong: picnic kit (checked blanket motif made literal as a checkerboard, header complete in its column); ferry countdown (clean mint wave line on deep teal, exact layout); Dublin hero temperature holding for the third consecutive small-weather prompt; garden hedge bands smooth with blossom dots clear of text. Minor flaws, none P0: garden and pasta large tiles carry a wide empty middle band above their footers; rust calendar large leaves a blank band under the last week row; eggs batch tile itself (fixed by rerun, where the egg ovals read slightly plain against the pale ground); tracked eyebrow headers remain the house convention.

## Status

Cycle 18 does not meet the stop bar: 22 of 22 valid finals and warnings-free after the lint refinement, but one verified P0 item in the scored batch. The defect class is fixed at prompt level and proven on the rerun, and the lint false positives found en route are refined with a regression test. The loop continues per Zey's direction; cycle 19 launches after this commit. Targets unchanged.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 18 batch design, eggs rerun, and the four parallel spot-rerun designs noted above), `results.json`, prompts at `evals/runs/cycle-18/prompts.json` and `rerun-prompts.json`, renders under `out/c18/`. The parallel review's own files are in this folder as `fidelity-rerun-prompts.json` and `rendered-review.md`; its stricter fidelity findings (invented quantities and completion states, schedule-weekday binding behavior) are recorded there and its prompt-bullet edits are part of the staged `ai/prompts/system.md` diff.
