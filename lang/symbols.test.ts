import assert from "node:assert/strict";
import { test } from "node:test";
import { KNOWN_SYMBOL_NAMES, SYMBOLS, symbolSvg } from "./symbols.ts";

const MOTIF_NAMES = [
  "tent.fill",
  "sailboat.fill",
  "ferry.fill",
  "bicycle",
  "bird.fill",
  "fish.fill",
  "gift.fill",
  "crown.fill",
  "basket.fill",
  "trophy.fill",
  "pawprint.fill",
  "balloon.fill",
  "ticket.fill",
  "backpack.fill",
  "storefront.fill",
  "paintpalette.fill",
  "hammer.fill",
  "scissors",
  "tshirt.fill",
  "tree.fill",
  "mountain.2.fill",
  "lamp.desk",
  "carrot.fill",
  "fork.knife",
  "mug.fill",
  "key.fill",
  "cat.fill",
  "dog.fill",
  "wrench.and.screwdriver.fill",
  "camera.macro",
  "water.waves",
  "house.lodge",
];

test("motif symbols are known to the checker and prompt", () => {
  for (const name of MOTIF_NAMES) {
    assert.ok(KNOWN_SYMBOL_NAMES.includes(name), `missing motif symbol ${name}`);
  }
});

test("names the iPhone cannot draw stay out", () => {
  // These looked fine in the web preview and were blank in the app.
  for (const name of ["anchor", "cottage", "drum", "flower", "lantern", "lighthouse", "musicalnote.fill", "tomato.fill", "waves", "wheat"]) {
    assert.ok(!KNOWN_SYMBOL_NAMES.includes(name), name);
  }
});

test("every glyph is non-empty markup that inherits currentColor", () => {
  for (const [name, glyph] of Object.entries(SYMBOLS)) {
    assert.ok(glyph.length > 20, `${name} glyph too short`);
    assert.ok(glyph.includes("currentColor"), `${name} glyph ignores currentColor`);
    assert.ok(/<(path|circle|rect|g|polygon|polyline)/.test(glyph), `${name} glyph has no shapes`);
    assert.equal(symbolSvg(name), glyph);
  }
  assert.equal(symbolSvg("not.a.symbol"), null);
  assert.equal(symbolSvg(42), null);
});
