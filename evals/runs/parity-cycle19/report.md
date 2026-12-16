# Parity cycle 19 QA report: sun binding DSL, honest countdowns, finals 6.38

Date: 2026-12-16. Branch: `t3/sill-ai-pipeline-qa-loop`. Base commit: 8366a8a (parity cycle 18). Parity bar unchanged: mean at least 8.5/10 with no item below 7, two consecutive fresh batches, hard gates held.

## What changed

1. **Sun binding (DSL)**: `bindings.sun {lat, lon}` with computed `sun.*` fields (`sunrise`, `sunset`, `sunriseLabel`, `sunsetLabel`, `isDay`, `progress`, `sunsetInMinutes`, `sunriseInMinutes`, `dayLengthMinutes`) via a NOAA solar calculator in `lang/context.ts`. Static validation in `lang/checker.ts` (lat -66..66, lon -180..180, both required numbers) and `sun-missing-binding` in `lang/expr.ts`; schema, docs (`docs/widget-language.md`), and the embedded language reference (`ai/prompts/language.md`) updated. Swift mirror in `Design.swift`/`Context.swift` (uncompiled here: no Swift toolchain on this box). Root cause this fixes: the language previously had no sun/sunset computation at all (`countdown` only counts to a design-declared fixed datetime), so an honest "sunset today" value could not be bound and every sunset/harbour headline was necessarily static invented text.
2. **Teaching and examples**: `ai/prompts/system.md` sunset pattern now requires the `bindings.sun` bound headline; harbour's single overlay is bound to the sun binding. The Sunset arc example binds `{{ floor(sun.sunsetInMinutes / 60) }}h {{ sun.sunsetInMinutes % 60 }}m` with a `Sets {{ sun.sunsetLabel }}` footer; the Harbour example gained `bindings.sun {lat 50.68, lon 1.61}` and a bound countdown overlay. `ai/prompts.gen.ts` rebuilt; fixtures regenerated.
3. **Tests**: sun context computation (Bergen 2026-12-10, Europe/Oslo; sunset about 15:32 CET), sun binding range validation, invalid-table entry. Suite 324 green (was 321).

No pipeline changes this cycle: production stays at gen + 2 vision revisions + dual-judge ensemble (rev3 remains rejected per cycle 18). The arc primitive DSL planned in cycle 18 was deferred in favour of the binding root cause.

## Batch and scoring

Fresh pipeline batch: 2 samples/item × (gen + rev1 + rev2) = 48 generations, launched in waves of 8 per `docs/parity-dispatch.md`. Checker-valid: originals 15/16 (s2 poster invented a malformed scene subject and was excluded from the judge pool; its revision chain repaired it), rev1 16/16, rev2 16/16 — 47/48 valid overall. All 48 generations/revisions landed first-try; one judge (sunset A) failed on a provider error and was relaunched successfully. Sun-binding adoption: sunset bound at generation in 2/2 originals and in all 6 sunset versions after revision; harbour static in both originals, converted to bound in the s2 chain (s2-rev1, s2-rev2), static throughout the s1 chain. Dual judges per item (16 verdicts, pools of 6, poster 5 after exclusion, rotated labels, summed scores, ties to single-judge max then Judge A): sunset s2-rev2 (14, both agreed), weather s2-rev2 (13, both), poster s2-rev2 (16, both), battery s1-rev1 (16.5-16.5 tie, single-judge max 9), harbour s2-rev1 (13-13 tie, Judge A priority — the sun-bound countdown version), garden s2-rev2 (15, both), budget s2-rev2 (15), door s1-rev2 (14-14 tie, Judge A priority). Independent blind scoring of the 8 finals:

| Item | Cycle 18 final | Cycle 19 pick | Independent |
|---|---:|---|---:|
| ref-f1-sunset-countdown | 5 | s2-rev2 | 5 |
| ref-f2-weather-coat | 6 | s2-rev2 | 6 |
| ref-f1-word-poster | 8 | s2-rev2 | 7 |
| ref-f1-battery | 7 | s1-rev1 | 8 |
| ref-f6-harbour | 5 | s2-rev1 | 6 |
| ref-f6-garden | 3 | s2-rev2 | 4 |
| ref-f5-budget-pace | 6 | s2-rev2 | 7 |
| ref-f8-front-door | 7 | s1-rev2 | 8 |
| **Mean** | **5.88** | | **6.38** |

Six-batch independent means: 6.00, 5.75, 5.88, 5.75, 5.88, 6.38. Findings:

- **First break above the plateau band**, meeting the cycle-18 success criterion (mean above 6.25 with harbour moving). Caution: independent reviewers are fresh each cycle and cross-reviewer variance runs about ±1.5 on the same renders, so a single-batch +0.50 over the band is suggestive, not proof. The mechanism-level evidence is stronger than the mean: see harbour below.
- **Harbour +1 to 6, best yet**: the picked version carries a genuinely bound countdown ("in 6h 18m · 3:48 PM" from `bindings.sun`). The static-poetic-headline cap that held cycles 16-18 is gone from the picked sample. Remaining gaps named by the reviewer are craft, not honesty: the countdown is small and muted in light mode, the thick arc cuts across an oversized sun disc instead of carrying a small marker on the path, and the flat-vector scene lacks the photographic texture of the borrow.
- **Sunset flat at 5 a fourth cycle, but the cap changed kind.** The bound headline ("in 4h 42m") is adopted in every sunset version now; the reviewer no longer dings invented data. The remaining caps are geometric/typographic: a complete inset hill arc reading as ascent rather than Lumy's cropped descending edge-to-edge arc, the sun dot merged into the slope, flat grounds with no glow, oversized letterspaced type where the reference stacks small light lines, and dead lower space. Marker seating and arc phase are placed by the generator as separate estimated nodes — the recurring defect the deferred arc primitive targets.
- **Garden 4 (+1) but still capped on content**: the ensemble pick (judges 15, both agreed) reads to the independent reviewer as red dots in tree canopies — apples in an orchard row — under a "Tomatoes ripening" pill, with an oversized pill plus headline and a small faint lantern. The judge/independent divergence on garden persists: judges reward the filled scene and corner pill, independent reviewers cap botanically wrong subject content. This is the cycle-18 plan item 3 (subject restriction) still outstanding.
- **Weather flat at 6**: judges capped the whole pool on dead ground this cycle (Judge A scored nothing above 5); the independent reviewer dings the chunky ray-sun beside a "BERGEN · CLEAR" header row the CARROT borrow avoids, the washed pale light ground against CARROT's saturated blue, and the verdict sentence pinned to the bottom edge leaving a gap under the numeral.
- **Poster 7 (-1)**: the full-bleed seascape pick still reads as generic flat shapes (detached sun disc, mast through sail, featureless hull) against the photographic specificity of the borrows, with a dead peach band and weak light-mode gloss contrast.
- **Battery 8, budget 7, door 8 (+1 each)**: broad small gains. The budget reviewer still finds the verdict pill oversized over the dashed projection, annotation rows diluting the hierarchy, and missing currency marking; the battery reviewer dings duplicated charging bolts; the door reviewer dings an oversized name and room label against Eve's scale drop.
- **Dispatch protocol held**: every generation and revision wave landed first-try under no-verification briefs, with disk checks between waves; the only failure was one judge provider error, relaunched immediately.

## Next cycle

Cycle 20, in order:

1. **Arc primitive (DSL)**: gradient tapered arc with the sun marker seated at a fraction along the curve by construction (driven by `sun.progress`), across TS/Swift/checker/docs/teaching/examples. Attacks the sunset phase/marker-float defect and the harbour arc-crossing-the-disc defect in one move; pair with sunset teaching for a cropped descending edge-to-edge arc and small stacked type ("Sunset" over "in 4h 42m") instead of an oversized hero.
2. **Garden subject restriction**: checker warning for 3+ tree subjects in one scene, plus explicit bushes/vines-on-beds teaching with at most one background tree (carry-over from cycle 18 plan item 3).
3. **Harbour countdown weight**: teach the bound countdown at headline scale and contrast in the sky overlay, so the honest value is also the legible one.
4. If the mean falls back into the 5.75-6.00 band after the arc primitive, per-family layout templates (cycle 17 fallback).

Success criterion: mean at or above 6.38 with sunset moving off 5, or harbour at 7; a regression into band sends the next cycle to layout templates.

## Status

Parity cycle 19: finals 6.38/10 independent (floor 4), bar batch not met. Checker 47/48 valid (1 s2 poster original exclusion; judges pooled 6/item, poster 5). Suite 324 green. Swift sun-binding mirror uncompiled (no Swift toolchain on this box). Artifacts: this report, `summary-s{1,2}-{orig,rev1,rev2}-check.md`, `prompts.json` here; renders under `out/parity19s{1,2}-sheets/`, `out/parity19s{1,2}rev{1,2}-sheets/`; raw designs local and gitignored under `evals/runs/parity19-raw/`; request dumps under `out/parity19-requests/`.
