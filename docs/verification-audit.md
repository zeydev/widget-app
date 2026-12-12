# Agentic verification audit, Sill generation pipeline

Date: 2026-12-12. Scope: the widget generation pipeline in `ai/`, `lang/`, `evals/`, `studio/`, and `scripts/`. Method: agentic-verification skill, Phase 1 audit plus the Phase 2 builds the user approved by directing test building for the cycle 15 end-to-end pass. No production services were touched. The real-model eval batch is manual by design (cost and nondeterminism) and is audited as an E2E process, not counted as a unit test.

## Summary

An agent can trust the deterministic core of this pipeline well: one fast command (`npm test`, about 1.4 seconds, 277 tests after this cycle's builds) covers the checker, expression evaluator, renderer, generation repair loop, prompt bundle, studio server, and eval runner logic with frozen clocks and fake providers, and two full runs at audit time produced identical results. Trust drops at the visual layer: whether a generated design actually looks right, keeps its named content in every size, and survives prompt-driven edits is verified by human-style blind scoring of renders (cycles 1 to 15 in `evals/runs/`), not by automated tests. Two layout defect classes that reached renders in cycle 14 (tick `foreach` axis, jagged path fills) passed the whole suite and are now checker warnings. The largest open risk is differential: the TypeScript checker and the Swift checker in `Packages/` are known to diverge (serif advance factor from cycle 1, nested foreach sampling from cycle 9) with no parity harness.

## App map

Stack: TypeScript on Node 24, zero dependencies, `node:test` runner. The iOS app and Swift packages sit outside this audit's editable scope.

Core flows:

1. Create a widget from a prompt (`scripts/generate.ts`, studio server, `ai/generate.ts` with repair loop).
2. Edit a widget from a prompt plus a base design (same path, edit mode).
3. Check a design (`lang/checker.ts`): schema, limits, expressions, contrast, text overflow estimates.
4. Render a design (`lang/render.ts` HTML preview renderer, studio preview, `scripts/render-one.ts`).
5. Score batches (`scripts/eval.ts` runner with lock and resume, blind subagent scoring, cycle reports).

Pure logic hotspots: checker overflow estimation (`lang/checker.ts`), expression evaluation and scope (`lang/expr.ts`), HTML rendering and escaping (`lang/render.ts`), partial-JSON recovery (`ai/partial-json.ts`), generation repair state machine (`ai/generate.ts`), eval summary (`evals/` lib).

Domain invariants: a final design is checker-valid; required content fits at every claimed size; counts and totals in a design agree with each other; comparative claims match displayed values; an edit applies the requested change and preserves unrelated content; calendar weekday placement matches the real date.

Old-versus-new pairs: TypeScript checker versus Swift checker (`Packages/`, out of scope to edit in this loop); HTML preview renderer versus SwiftUI rendering in the app/package (App screenshot tests cover example designs on the Swift side).

Hard state: eval runner file lock and resume-by-id, generation attempt and repair spending across turns, provider stream failures mid-repair.

Agent tooling: `scripts/eval.ts` (batch generation with records), `scripts/render-one.ts` (single design renders), `scripts/edit-chain.ts` (new this cycle, sequential multi-step edits), `scripts/studio-smoke.ts` (browser-driven studio screenshots). No single feature-map doc; process knowledge lives in `docs/ai-qa/references.md` and per-cycle reports.

## Scorecard

Scores are 0 (missing) to 3 (strong), per the skill's rubric.

| # | Dimension | Score | Evidence |
|---|---|---|---|
| 1 | E2E ground truth | 2 | `studio/server.test.ts` drives the real HTTP server with a fake provider; `scripts/studio-smoke.ts` drives the real studio UI in a browser and passed clean this cycle. Real-model E2E is the manual eval cycles (1 to 15) plus the new edit-chain runner: high value, but invoked by hand and scored by blind agents, not green/red in `npm test`. |
| 2 | Diagnostic failures | 2 | Checker issues carry code, path, and message (`formatIssues`); eval records carry attempts, timings, warnings, and errors per item; smoke writes screenshots. Counter-evidence: the golden-fixture failure dumps whole result arrays (observed this cycle), burying the one-line diff. |
| 3 | Agent hands and eyes | 2 | Maintained CLIs launch, drive, and observe every flow (eval, render-one, edit-chain, studio smoke, gallery). No current feature map; the map is dispersed across AGENTS.md, references, and cycle reports. |
| 4 | Property coverage | 2 | Was 0 at audit start. Built this cycle: `lang/fuzz.test.ts` seeded properties (checker totality and determinism over 400 mutants, renderer never throws on checker-valid mutants). Still no round-trip or equivalence properties for the expression evaluator beyond example cases. |
| 5 | Differential coverage | 0 | TS versus Swift checker divergence is documented in cycle reports (serif factor, nested foreach sampling) with no harness comparing outputs. HTML versus SwiftUI rendering is compared only indirectly through App screenshot tests on examples. |
| 6 | Speed | 3 | One discoverable command, `npm test`, 272 tests in about 1.4 seconds at audit time (277 after this cycle's builds). Heavy suites (Swift CI, real-model eval) are separate. |
| 7 | Determinism | 3 | Frozen `now` contexts in tests, fake providers with canned outputs, seeded fuzz, resume-by-id eval records. Two consecutive full runs at audit time: identical counts, no flakes. No retry or sleep masking in tests (grep clean; the two hits are a variable name and a prompt id). |
| 8 | Terse output | 2 | Passing runs print the standard node:test summary only. Failures print assertion diffs, but the fixture deep-equal failure prints entire expected/actual arrays. |
| 9 | Test strength | 2 | Static read: checker variants pin exact codes at exact paths (30+ invalid fixtures plus golden check-results), generation tests pin attempt counts and bounded-repair behavior, prompts tests pin bundle sync. Mutation testing was not run (dirty tree plus a live generation batch reading the same modules); the known escape class is visual/layout defects, evidenced by cycle 14. |
| 10 | Shared misunderstanding risk | 2 | Most tests assert user-visible outcomes (checker codes shown in studio, escaped HTML, provider request contents). Some generation tests assert request strings, which mirror implementation choices; the prompt-bundle sync test restates the builder by construction. |

## Smells found

- Visual-only defect classes pass the full suite: cycle 14's tick-axis overflow and jagged path fills were checker-clean and unit-green until rendered. Partially addressed this cycle by two new checker warnings (below); overlap of arbitrary positioned content remains uncovered.
- Golden fixtures (`lang/fixtures/check-results.json`, `expressions.json`) are regenerated by script. This cycle the regeneration diff was one fixture gaining `path-jagged`, reviewed by eye. The risk is blind regeneration later; the fixture test failure format (whole-array dumps) makes review harder.
- `scripts/studio-smoke.ts` writes screenshots into `docs/studio/` as a side effect of running it. Tracked PNGs change whenever dates or rendering change, creating diff noise unrelated to intent.
- The Swift CI workflow (`.github/workflows/ci.yml`) path-ignores `lang/`, `ai/`, `studio/`, `evals/`, and `scripts/`. The web workflow runs `npm test` on every PR with no path filter, so the suite does run in CI; the Swift workflow simply never sees pipeline changes. Noted, not a coverage hole today.
- `ai/prompts.test.ts` bounds the language reference by word count (800 to 2500). It catches accidental bloat or truncation but not meaning drift.

## Proposed tests, ranked

Phase 2 status: P1 to P3 were built in cycle 15 under the user's direction to use this skill to guide test building. P4 to P6 are proposed, not built.

### P1. Edit-chain E2E harness (built)

- Type: E2E. Target: `scripts/edit-chain.ts` plus `evals/runs/cycle-15/edit-chain-step1.json` and `edit-chain-step2.json`.
- Plain-English check: a user prompt changes a finished widget (recolor, add words, remove a motif, swap representations), a second prompt changes the result again, and every count, name, amount, and scope word survives both changes in every size.
- Success criterion: all five chains apply both requested changes with zero verified P0 defects under blind before/after scoring.
- Effort: S. Risk covered: edit-mode regressions and multi-turn content drift, previously covered only by two single edit turns per cycle.

### P2. Seeded checker/renderer fuzz property (built)

- Type: property. Target: `lang/fuzz.test.ts`.
- Plain-English check: for any mutated design JSON, the checker returns a verdict without throwing, gives the same verdict twice, sets `ok` exactly when there are no errors, and the renderer renders every checker-valid mutant without throwing. Seed and iteration print on failure.
- Effort: S. Risk covered: checker crashes on adversarial model output, renderer crashes on approved designs.

### P3. Defect-class checker lints from cycle 14 (built)

- Type: unit. Target: `lang/checker.ts` warnings `foreach-axis`, `path-jagged`, `path-hairline`, with tests in `lang/checker.test.ts`.
- Plain-English check: a text-free decorative `foreach` directly in a vertical stack warns (the cycle 14 blank-tile defect, now three warnings on that design, zero on its fixed rerun); a filled path of six-plus straight peaks with no curves warns (the rough canyon band, user-reported); a path stroke under 2.5pt warns.
- Effort: S. Risk covered: the two defect classes that reached renders in cycle 14 become mechanical warnings instead of eyeball catches.

### P4. TS versus Swift checker differential harness (proposed, not built)

- Type: differential. Target: fixtures corpus run through both checkers.
- Plain-English check: every fixture and example design gets the same ok verdict and the same error codes from the TypeScript and Swift checkers, except entries on an approved-differences list that each carry a reason.
- Effort: L. Blocked here by scope (`Packages/` is outside this loop's editable files; needs a macOS runner). Risk covered: silent divergence of the two shipped checkers, already documented twice.

### P5. Renderer golden-image regression (proposed, not built)

- Type: snapshot/E2E. Target: example designs rendered at all sizes through the smoke machinery.
- Plain-English check: rendered PNGs of the example set match approved images within a small pixel threshold in light and dark modes; a renderer change that alters output fails with the diff image attached.
- Effort: M. Risk covered: `lang/render.ts` regressions (the round-linecap change this cycle is the type of change this would surface for review).

### P6. Mutation pass on the checker estimators (proposed, not built)

- Type: test strength. Target: overflow factor and contrast thresholds in `lang/checker.ts`.
- Plain-English check: flipping the serif factor, the contrast minimum, or the scale-factor exemption makes the suite fail; each mutation is reverted and the tree verified clean by diff.
- Effort: M. Skipped this cycle because the working tree carried uncommitted cycle 15 changes and a live generation batch was reading the same modules.

## Measured facts

- Suite command: `npm test` (node:test over `lang/`, `ai/`, `studio/`, `evals/` test files). No dependencies to install.
- At audit start: 272 tests, two consecutive runs, both 272 pass / 0 fail, about 1.4 seconds each. No flaky tests observed.
- Test file census at audit: checker 20 test blocks, expr 13, examples 7, fixtures 3, render 10, schema 8, generate 16, partial-json 5, prompts 5, opencode-cli 3, studio server 5, eval 12 (loops and case tables expand these to the 272 measured).
- Builds added this cycle: 2 fuzz properties, 3 foreach-axis tests, 3 path lint tests. Final count at commit time is recorded in the cycle 15 report.
- Studio smoke: ran clean this cycle (no console errors), screenshots written to `docs/studio/`.
- Mutation results: none. Skipped per P6 (dirty tree, live generation). Dimension 9 evidence is static instead.

## Skipped items

- Mutation testing: skipped, reason above. Never mutate against a dirty tree or during a live batch.
- Swift differential harness: proposed as P4, not built. Needs `Packages/` edits and a macOS runner, both outside this cycle's scope.
- Real-model E2E in CI: intentionally manual. Eval cycles cost minutes and provider calls and are nondeterministic; they stay a human-invoked QA loop by design.
- Formal models (TLA+/Lean): not justified. The hard state here is a file lock and a bounded repair loop, already covered by unit tests and the lock behavior observed across 15 cycles.
