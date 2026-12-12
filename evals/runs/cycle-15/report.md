# Cycle 15 QA report, Sill widget generation pipeline

Date: 2026-12-12. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 95662f5 (cycle 14).

Triggers for this cycle, in Zey's direction: keep going past the cycle 13 stop; fix the rough, dirty-looking drawn lines in the canyon rerun screenshot; test end-to-end whether the system can actually change a widget when a prompt asks, including changing a changed widget; QA with design taste, not only validity; use the agentic-verification skill to guide test building.

## The rough-lines defect and its fix

Diagnosis on `c14-travel-large-canyon-r1`: the bottom band is two filled polygons built from chains of straight `line` peaks inside a frame 36 points high stretched across about 324 points, plus a pale 3-point stroke crossing the dark fill, with the back layer at 0.45 opacity. Shallow straight diagonals alias into a dirty staircase at widget size, the translucent overlap muddies the edges, and the pale stroke reads as a scratch. The HTML preview renderer was faithful to a bad design.

Fixes landed before the batch:

- Prompt (`ai/prompts/system.md`): wide short bands take smooth `quad` or `curve` segments with at most three rises and solid fills; straight peaks are for charts and skylines at tile scale. Layered landscape bands use solid fills only, no overlapping translucents of similar hue. A stroked path is at least 2.5 points wide and contrasts at least 3 to 1 with every fill it crosses.
- Checker (`lang/checker.ts`): new warnings `path-jagged` (filled path with six or more straight line commands and no curves) and `path-hairline` (stroke under 2.5 points or missing). Tests added. The canyon design now draws two `path-jagged` warnings. Golden fixture regenerated; the only fixture change is the too-many-commands fixture also gaining `path-jagged`, which is correct for a 33-line fill.
- Renderer (`lang/render.ts`): round line caps on stroked paths.
- Checker (`lang/checker.ts`), from the agentic-verification audit: new warning `foreach-axis` for a text-free decorative `foreach` sitting directly in a vertical stack. The cycle 14 progress defect now draws three `foreach-axis` warnings, one per size; its fixed rerun draws zero. Text-row foreaches in vertical stacks stay quiet, as does the same tick row inside an `hstack`.

## Agentic verification audit and builds

Full audit at `docs/verification-audit.md`. Headline scores: speed 3 of 3 and determinism 3 of 3 (`npm test` about 1.4 seconds, two identical runs at audit time, frozen clocks, fake providers, zero dependencies); differential TS-versus-Swift checker coverage 0 of 3, proposed as P4 and blocked here by scope (`Packages/` plus a macOS runner). Mutation testing (P6) was skipped deliberately: dirty tree and a live generation batch reading the same modules.

Built under the skill's Phase 2:

- P1 edit-chain E2E harness: `scripts/edit-chain.ts` runs chain step files sequentially through the real eval path. Five two-step chains ran this cycle (below).
- P2 seeded fuzz property: `lang/fuzz.test.ts`. The checker is total and deterministic over 400 seeded mutants, `ok` agrees with the error list, and the renderer never throws on checker-valid mutants.
- P3 defect-class lints: `path-jagged`, `path-hairline`, `foreach-axis` above.

Studio smoke ran clean end-to-end this cycle (no console errors, screenshots written; the regenerated smoke PNGs were restored out of this commit as unrelated date churn).

## Batch and generation

20 fresh creates plus 2 edit turns, 22 prompts at `evals/runs/cycle-15/prompts.json`, ten categories with two each, sizes rotated. Subjects are fresh relative to cycle 14. The travel large prompt (mountain lake, three days, layered ridge scene along the bottom edge) directly tests the smooth-path rule. The progress all-pages prompt (7 of 18 pages, 4 of 6 practice sessions, ticks requested) retests the tick-axis rule at 18 ticks. The market budget prompt retests the scope-word rule with "this month".

Generator: `ember-go/muse-ember-1.1-free#max`. Result: 22 of 22 final-valid, 14 first try and 8 after repair at attempt two. Zero warnings in every runtime record and in the checker sweep, including zero triggers of the three new lints. `variantObserved=max` on all 22 records. Slowest item: market budget at 231 seconds. Fastest: stamp edit at 9 seconds.

## Blind batch scoring

Four fresh subagents scored all 22 items (subsets 6, 6, 6, 4) with the standard rubric plus a line-quality criterion (smooth clean bands versus jagged sawteeth, hairline scratches, muddy overlaps; P0 only when content is obscured). Result: 22 PASS, zero P0 claims, so no coordinator adjudication was required.

Standing fixes held: plum calendar grid correct with December 1 under Tuesday and today readable in its circle; slate weekend edit applied with today still plum-filled; visa countdown carries its full name, date, and stamp motif, and the stamp edit adds "Appointment day" under the count while keeping the motif; market scope words and amounts correct in every size with the percentages and total agreeing (420, 650, 90, 210 sum to 1,370); both progress measures named in every size with a horizontal tick row; Tromsoe rows sequential Dec 10 to 14 with a footer that matches. Countdown counts (visa 97, boiler 60) sit within the permitted two-day snapshot offset and were noted as artifacts, not scored.

## Palette audit

Measured on the design files (`out/palette-audit.mjs`), 22 cycle 15 designs:

| Ground family | Cycle 13 (22) | Cycle 14 (21) | Cycle 15 (22) |
|---|---|---|---|
| Warm cream | 16 | 2 | 3 |
| Warm cream with rust accent | 9 | 2 | 3 |
| Cool pale | 4 | 9 | 10 |
| Other pale | 1 | 5 | 5 |
| Pale neutral | 1 | 2 | 1 |
| Dark | 0 | 3 | 3 |

The three warm cream plus rust designs are sourdough (baking), knit squares (craft, warm subject), and ramen (food), all inside the reserved warm set. The cool-pale weight in this batch follows the prompt subjects (frost, swim, tide, coast, two weather tiles, lake). Explicit requests were obeyed (plum calendar, ink navy visa). Diversity now holds across three consecutive batches measured this way. It remains a prompt-level default rather than a batch rotation, so same-family prompt sets can still cluster by subject.

## Edit-chain end-to-end results

Five chains, each two sequential prompt-driven edits on a finished batch widget, run through `scripts/edit-chain.ts` (`edit-chain-step1.json`, `edit-chain-step2.json` in this folder):

| Chain | Step 1 change | Step 2 change | Blind verdict |
|---|---|---|---|
| Calendar large | Weekends plum to rose, today stays plum | Swap: today rose-filled, weekends plum | Both APPLIED, grid preserved |
| Visa countdown medium | Stamp recolored deep teal, "appointment day" added under count | Stamp motif removed entirely | Both APPLIED, name and date preserved |
| Market budget all sizes | Footer naming produce as largest cost added | Footer claim dropped, amounts larger | Both APPLIED in every size, claim true in step 1 |
| Lake travel large | Ridge scene removed, days recentered with more air | Smooth deep-blue solid ridge band added back | Both APPLIED, all day names preserved, lines smooth |
| Pages progress all sizes | Page ticks replaced by one bar | Horizontal tick row brought back | Both APPLIED in every size, both names and counts preserved |

Execution honesty: the first attempt at calendar step 1 and visa step 1 failed on provider internal server errors (attempt one, no design), and their step 2 prompts failed immediately because the base produced no design. Those two chains were rerun once with fresh ids (`-b` suffix files `edit-chain-step1b.json` and `edit-chain-step2b.json`) and all four turns then generated valid first or second try with zero warnings. The other three chains succeeded first pass (market step 2 needed repair to attempt three). No chain turn that produced a design lost required content, and no claimed P0 arose in blind before/after scoring across all ten turns. The coordinator spot-verified the calendar swap (today rose, weekends plum), the visa stamp removal, the lake ridge return, and the market step 2 small render on the images.

Answer to the end-to-end question: yes, the system changes a finished widget per prompt and changes the changed widget again, across recolor, add-words, remove-motif, add-motif, representation swap (ticks to bar to ticks), and emphasis edits, at all claimed sizes. The failure mode observed this cycle was provider availability, not edit fidelity.

## Taste pass (coordinator)

Criteria adapted from the impeccable design skill (contrast, hierarchy, palette reflexes, spacing rhythm, motif quality, generic-shell tells). The skill's PRODUCT.md setup does not exist in this repo and creating it sits outside this loop's editable scope, so its critique standards were applied directly against the renders and the system prompt.

Strong: lake large (smooth layered ridges, sun disc, airy day list; the direct answer to the screenshot defect); visa countdown (rotated gold stamp, clean line, deep navy ground with nothing wasted); ramen large (typographic list with aligned notes, smooth wave band, footer complete); plum calendar (calm grid, header aligned, today unmistakable); knit progress (square tick row literally counts blanket squares); swim medium (wave band earns its place).

Minor flaws, none P0, recorded so they are not lost:

- Tracked uppercase eyebrow headers appear on nearly every tile. That is the system's header convention and reads as brand voice at small scale, but it is also the exact AI-grammar tell the design skill bans as a default. Worth a deliberate variation pass later (fewer eyebrows, more subject-named titles).
- Market small: the segmented strip across the top reads as a stall awning to one scorer and as a glitch strip at first glance. Ambiguous decoration.
- Sourdough: three unexplained dots grow downward at the right edge, like signal bars. Meaningless decoration.
- Matcha: the leaf blob reads as a speech bubble, and the pale bottom band reads as a ruler. Both passable, neither good.
- Tromsoe small: the temperature hero is undersized and low, leaving a large empty centre. Content present, hierarchy weak.
- Books medium: "Piranesi" sits trailing while its author sits leading directly under it, a ragged misalignment the second book does not share.
- Orchard and coast items reuse teardrop "leaf" and disc-plus-wave motifs that lean preschool-abstract. Coast kit also invents a packed state (checks plus "4 of 4 packed") the prompt did not ask for.
- Lake day rows use thick side rails. The design skill bans side-stripe accents as a default; here they function as a timeline for a real sequence, which is the earning case, but the reflex is worth watching.

## Stop bar status

Cycle 15 meets every stop-bar element on its own: zero verified P0 defects, 22 of 22 checker-valid finals, 20 of 20 creates with zero fit warnings, and every output passing blind visual quality including the line-quality criterion. The QA loop itself stopped at cycle 13, and cycle 14 did not count toward it. Cycle 15 is recorded as a post-loop verification batch that also meets the bar under the new palette, path, and lint rules. No targets were lowered at any point. Whether another loop opens is Zey's call.

Open follow-ups, unchanged in scope terms: Swift checker parity harness (audit P4); renderer golden-image regression (P5); mutation pass when the tree is clean (P6); general overlap linting beyond the foreach-axis heuristic; theme picker and image-background widget types when Zey scopes them.

Artifacts: `evals/runs/ember-go-muse-ember-1-1-free-max-2026-12-12/designs/` (cycle 15 batch and chain designs), `results.json`, prompts at `evals/runs/cycle-15/prompts.json`, `edit-chain-step1.json`, `edit-chain-step2.json`, `edit-chain-step1b.json`, `edit-chain-step2b.json`, renders under `out/c15/`, audit at `docs/verification-audit.md`.
