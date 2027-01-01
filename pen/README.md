# The pen

A widget can be drawn by code. The AI writes one JavaScript function, `widget(d)`, from the parts in this folder. It runs on the iPhone in JavaScriptCore and comes out as a list of simple steps, and SwiftUI paints those. No server draws anything.

## How it runs

1. `npm run build-pen` joins this folder into `Packages/WidgetCore/Sources/WidgetCore/Resources/pen.js`. Run it after any change here. A test fails when the file is out of date.
2. The host sets `HH`, `CW` and `SILL_MEASURE(face, size, weight, text)`, then evaluates `pen.js`.
3. `SILL.prepare(code)` reads the code, refuses what a drawing never needs and makes every loop count. It answers `{code}` or `{error}`.
4. The host evaluates that code, then calls `SILL.fit(samples)` once for sizes that must not jump when the data changes.
5. `SILL.draw(data, options)` answers the steps or `{error}`. `SILL.check` and `SILL.look` name faults in the layout and in the finished picture.

In the app, `PenEngine` does this, `PenRunner` caches it and falls back, `PenView` paints and `PenReview` measures new code for the AI.

## Files

| File | Job |
|---|---|
| `host.js` | loop counting and text measuring |
| `shapes.js`, `steps.js` | SVG to steps |
| `helpers.js`, `kit.js`, `native.js`, `icons.js` | the parts the AI builds with |
| `guard.js` | reads the code before it runs |
| `check.js` | names faults |
| `run.js` | the functions the host calls |
| `paint.js` | paints steps on a canvas, for tests on a computer |

## Safety

- The context has JavaScript's own language and nothing else: no network, files, timers or device.
- Text can never become code: `eval`, `Function` and every route to them are gone.
- Every loop counts. A drawing that counts too far stops with an error. A whole draw also has a deadline of 1.5 seconds.
- When a draw fails, the widget shows its last good picture if it is under 6 hours old, otherwise the ordinary layout.

## Steps

`{v, w, h, bg, ground, items, grads, fonts, taps, live, say}`. Colours are numbers (`0xRRGGBB`). `ground` is the background, which iOS removes on a tinted Home Screen. `items` is painted in order:

| Item | Meaning |
|---|---|
| `["p", path, fill, stroke, pen, evenOdd?]` | a path with absolute `M`, `L`, `C`, `Z` |
| `["o", cx, cy, rx, ry, fill, stroke, pen]` | an ellipse |
| `["t", x, baseline, text, font, paint]` | words, from the start of the baseline |
| `["g", matrix or 0, opacity, clip or 0, mask or 0, items]` | a group. A mask is a list of items whose strength counts |
| `["b", 0 or 1, items]` | inside masks: take away, or add light |

- Paint: `0`, `[rgb, alpha]` or `[-1, alpha, gradient]`.
- Gradient: `[0 linear or 1 radial, points, [[offset, rgb, alpha]], matrix or 0]`.
- Pen: `[width, cap, join, miter, dash?, dashOffset?]`.
- Font: `[face, size, weight, tracking]`. Faces: plain, rounded, condensed, mono, didot, futura, serif.
- `taps`: `[x, y, width, height, {key, say, add or set or toggle}]`, real iOS buttons.
- `live`: `[x, baseline, text, font, paint, anchor, countsUp, moment]`, clocks iOS counts itself.
- `say`: what VoiceOver reads.
