# Cycle 25 rendered review

December 12, 2026. [Exact prompts](prompts.json). This batch ran for 702.0 s. Nineteen items were valid first try and one after repair, for 20/22 (90.9%) valid finals. All 21 items that made generator calls observed `ember-go/muse-ember-1.1-free#max`. The dependent calendar edit made zero calls. All 20 returned designs have zero automated fit warnings. The per-item median was 39.4 s and p90 260.1 s. The shell footer aggregates earlier cycles.

I viewed all 48 requested light and dark renders for the 20 returned designs. The image sheets are `%TEMP%/sill-c25-review/report-1.png` through `report-3.png`. The existing automatic fit result did not detect the small Bergen title collision.

| Widget | Size | Attempts | Seconds | Rendered evidence | Sheet |
| --- | --- | ---: | ---: | --- | ---: |
| Seaside date | S | 1 | 40.8 | Clear day and weekday. Extra month/date and edge bands exceed “nothing else” (P2). | 1 |
| Rust-red month calendar | L | 4 | 260.1 | Incomplete model JSON; no final design (P0). | 1 |
| Canal countdown | M | 1 | 39.4 | Count, full name, date and a subject-specific arch read cleanly. | 1 |
| Library card countdown | S | 1 | 41.1 | Full event, count, unit and date fit. | 1 |
| Orchard jobs | M | 1 | 36.6 | All three tasks, weekday, and zero state. Small rules under the tasks add clutter (P2). | 1 |
| Pressed quilt squares | S | 1 | 85.1 | Check, 12-block grid and done state fit. Footer repeats count (P2). | 1 |
| Sofa fund | S | 1 | 29.8 | $540 of $1,080 matches the half bar. | 1 |
| Cafe costs | S/M/L | 2 | 102.8 | All values and 845 total correct. Large's unlabeled bar row depends on guessing it matches the list order (P1). | 1 |
| Mushroom stroganoff | L | 1 | 31.1 | Exact ingredient list and complete time/servings footer. | 1 |
| Ginger tea | S | 1 | 24.1 | Name and time/servings fit. Leaf and rule exceed “nothing else” (P2). | 1 |
| Volleyball week | M | 1 | 370.3 | Exact sessions and rest days, no invented scores. Clean recognizable ball marking. The reported first-try final followed an eval-level transient retry. | 2 |
| Balance drills | S | 1 | 9.4 | Check, completion label and eight minutes fit. | 2 |
| Fens itinerary | L | 1 | 76.7 | Both stops fit. Smooth landscape and mill silhouette, less visible against the dark ground (P2). | 2 |
| Garden kit | M | 1 | 30.8 | Four exact names and legible count, with a restrained leaf cue. | 2 |
| Millpond line | S | 1 | 24.5 | Centered serif line reads complete. Small geometric ornament is ambiguous (P2). | 2 |
| Two books left | M | 1 | 32.3 | Both titles and their translator visible. Count and list have separate roles. | 2 |
| Bergen sample temperature | S | 1 | 28.0 | Rain symbol obscures letters in the city name in both appearances (P0 on original preview). Renderer fix clears it on the unchanged design. | 2 |
| Bergen sample forecast | L | 1 | 44.6 | Five relative rows, correct values and clear sample qualifier. The title has more emphasis than the values (P2). | 2 |
| Knitted squares | S | 1 | 25.3 | Correct four of eight and half ring. Extra block strip repeats the same information (P2). | 2 |
| Flashcards and journaling | S/M/L | 1 | 78.6 | Values, two-row tick tally and ring visible throughout. Small drops both activity qualifiers and medium drops “reviewed” (P1). | 2 |
| Slate calendar edit | L | 0 | 0.0 | Create produced no design to edit (P0). | 3 |
| Boat day edit | M | 1 | 315.4 | Adds “boat day” under the count with the date and arch intact. The reported first-try final followed an eval-level transient retry. | 3 |

## Renderer diagnosis and verification

The saved Bergen JSON places the rain symbol in a full-width, top-trailing frame. The web renderer was setting the inner symbol box to the frame width as well. Its own centered glyph therefore overlaid the title. The fix keeps a symbol's intrinsic width within the frame, allowing frame alignment to place it at the requested edge. The regression test first failed, then passed with the preview fix. The original Bergen design directly re-rendered with a 20-point horizontal gap between the city text and glyph in each appearance. All 281 tests passed. [Before and after](bergen-before-after.png)

## Reliability and next check

Two original P0 outputs remain after the preview fix, both attributable to the missing calendar create. The four model attempts ended without a complete JSON object. Stage the exact create and edit sequentially so the edit has a valid saved base. The exact replays have been started using [create](rerun-prompts.json) and [edit](rerun-edit.json).

Two transient retries took 370.3 s and 315.4 s end to end despite one recorded generation attempt each. The current attempt counters describe the successful generation sequence. They omit the outer eval retries, so they cannot provide time or cost per physical attempt. The batch misses the qualifying bar. The next focus is reliable calendar creation and observable retry cost. Full reference scores and diversity counts remain pending for the broader benchmark.

### Exact calendar replay

The rust-red calendar again produced no complete JSON after four attempts at observed Ember max. The original took 260.1 s, the replay 225.9 s. The dependent edit made zero calls both times. The eval process exit code is a runner status and both result records are failed. Neither create produced a design that could be rendered. The records establish a repeated incomplete response. They do not expose a provider finish reason or establish the output limit that caused it.

The repaired Bergen preview remains verified against the same saved design. The next calendar experiment needs a different request shape or a smaller generated representation. Repeating the same four-attempt path again would spend time without testing a change.

### Exact Bergen replay

The same prompt returned a valid small tile on the first observed Ember max attempt, in 31.8 s, with zero warnings. The sample temperature is 4°, the sample qualifier is visible, and the top-right icon clears the city name in both appearances. This generated layout separates the icon and title in its header. The independent before/after re-render of the original layout isolates the renderer fix. [Fresh replay](bergen-replay.png)

### Second exact calendar replay

The same calendar request produced a checker-valid design on attempt four (206.9 s). It carries one contrast warning on the numeral that is drawn over a filled circle. The edit ran against this saved base and passed on attempt two (28.0 s) with zero warnings. Both records observed Ember max. The original batch remains 20/22 valid, and the replay demonstrates recovery without a measured reliability improvement.

The January create renders day 1 under Friday with its rust-red fill. The edit makes weekend numbers cool slate, keeps today in rust-red, and retains all date expressions. Its only other JSON change explicitly sets the today numeral's background to the existing accent. The February sample shows 29 on Tuesday and the six-row May sample shows 31 on Monday, both in light and dark. [January create](cal-large-month-2027-01-01.png) · [Leap-day edit](edit-cal-slate-2028-02-29.png) · [Six-row edit](edit-cal-slate-2027-05-31.png)

The renderer repair is the cycle's verified code change. A future calendar experiment should compare a smaller representation with this request at the same model, variant, and dates. Keep per-attempt latency and physical-call counts visible.
