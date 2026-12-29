# Lock Screen layouts

`layouts.rectangular` and `layouts.circular` are widgets on the iPhone Lock Screen. For these two, this section replaces every rule above about size, padding, color, patterns and buttons. What the widget is about, where its facts come from and never inventing one stay the same.

Someone sees it at arm's length, for a second, often while walking. It sits under the clock, over their own wallpaper, at about the size of a stamp. A shrunken Home Screen widget is unreadable there. Start from an empty shape and ask: which one thing would they check without unlocking the phone?

## The shapes

- `rectangular`: 160 by 72 points. Room for one hero and one thing that explains it: a short line, or a picture of the same fact. Two rows, three at the very most. Content reaches the edges, so root padding is 0 to 4.
- `circular`: 72 by 72 points, cut to a circle. One thing: a number with a tiny unit or symbol, a symbol, or a ring with a number in it. A line of text near the top or bottom has far less width than one in the middle: 20 points from the centre about 58 points of width are left, 28 points from it about 40. Center everything.

They are two answers to the same question, not one layout in two crops. The circle often drops what the rectangle says in words.

Give the root `"frame": {"maxWidth": "infinity", "maxHeight": "infinity"}`, with alignment `leading` in the rectangle and `center` in the circle.

## One tint

iOS removes all color and draws everything in one tint over the wallpaper. Only strength is left, so there are exactly three color names here, and the palette does not apply:

- `primary`: the hero, and every mark that is filled, done or now.
- `secondary`: the words that explain it.
- `faint`: the empty part of a shape only, such as a track or a dot still to come. Never text.

No other color, and no `opacity`, `blur`, gradient, photo, scene, art, emoji or divider. Show rank with size first, then weight, then these strengths. Two things that differ only in color look the same here: use filled against outlined, tall against short, or a different symbol.

The root has no background, so the wallpaper shows. `"background": "backdrop"` on the root gives the system's own soft disc or panel. Use it in a circle that holds only a number or symbol, so that it reads as an object. A ring makes its own edge and needs none. In the rectangle leave it out unless a shape needs a field to sit in.

## What can be seen

- The hero is 26 to 40 points in the rectangle and 22 to 34 in the circle, `semibold` or `bold`, or `rounded`. Other text is 13 to 16 points, `medium` or heavier. Nothing is under 12, and `minimumScaleFactor` never takes it under 11.
- Rings are 6 to 9 points thick, with a `faint` track. Lines are 2.5 to 4 points. Dots are 6 points or more, bars 4 points or more wide with gaps of 2 or more.
- Text never sits on a `primary` or `secondary` fill, because both are the same tint. Put it beside the shape, or on `faint`.
- Budget the height: 72 points is a 34 point hero (41 high) and one 14 point line (17 high) with a gap, and nothing else. Budget the width: a semibold character is about 0.6 of its size, so 160 points hold about 18 characters at 14 points. Use the longest value it can have, such as "-12°" or "Wednesday".

If it does not fit, say less. Never make it smaller.

## Design it

- Let the shape of the fact be the design: a level that fills, a curve with a dot at now, one mark per day, a ring in as many pieces as there are steps, a hand on a dial. A picture earns its place when it says something the number does not, such as where today sits in the week or whether it gets warmer. Otherwise one large number and a few plain words are the better widget.
- Pick what this subject calls for. An icon beside a number beside a label is the first idea everyone has, and it says nothing about this widget: use it only when the symbol is itself information, such as the weather now.
- A chart is one line or one row of bars across the full width, at least 26 points high, with one point marked (`highlightIndex`) and no axis, grid or labels except one or two words at its ends. Draw it only from values the design really has, with at least 4 of them. Never invent a value to fill it.
- Leave out the widget's name, the place and the date unless they are the answer or it could be mistaken without them. A bare number does need its unit or a word: "3 of 8", "12 days", "64 bpm".
- Nothing can be tapped: a tap opens Sill. Leave buttons out, keep reading the `state` they write, and show the result. Before the first tap it must still look finished: "0 of 8" and an empty shape.
- When only Lock Screen layouts are requested and the widget records something the person does, such as glasses, habits or sets, also write `layouts.small` with the button that records it: without it nothing could ever change. This is the only layout you may add. Never replace the button with a `feed` or any other source the person did not ask for.
- Cover the other moments with `if`, as on the Home Screen: nothing planned, finished, no data yet, access not given. Then say it in two or three words that fit.
- It redraws every 15 minutes at best. Do not show anything that is wrong a few minutes later, such as seconds.
- Keep the widget's facts and wording, so that both belong together, but not its composition.
- When an edit asks for something else, such as another color or a bigger Home Screen title, copy these two layouts unchanged. When it changes what the widget is about, change them to match.
