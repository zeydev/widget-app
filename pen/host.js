// What the host gives the pen: only the size and a ruler for text. HH, CW and
// SILL_MEASURE(face, size, weight, text) exist before this file runs.
// Every loop counts, here and in the widget's own code, so no design can hang
// the Home Screen. SILL_LIMIT is set for each draw.
var SILL_COUNT = 0, SILL_LIMIT = 4e5, SILL_POLLS = 0;
var SILL_TICK = function (n) {
  if ((SILL_POLLS++ & 255) === 0 && typeof SILL_CANCELLED === "function" && SILL_CANCELLED()) throw Error("drawing cancelled");
  SILL_COUNT += Math.max(1, n || 1);
  if (SILL_COUNT > SILL_LIMIT) throw Error("this drawing takes too long; use fewer marks or loops");
  return true;
};
var SILL_ARRAY = function (n) { if (arguments.length === 1 && typeof n === "number") { SILL_TICK(n); return new Array(n); } return Array.prototype.slice.call(arguments); };
SILL_ARRAY.from = function (a, g) { SILL_TICK(a && typeof a !== "string" ? +a.length || 0 : 0); return Array.from(a, g); };
SILL_ARRAY.isArray = Array.isArray;
SILL_ARRAY.of = Array.of;
SILL_ARRAY.prototype = Array.prototype;
(function () {
  var guard = function (o, name, size) {
    var old = o[name];
    Object.defineProperty(o, name, { value: function () { SILL_TICK(size.apply(this, arguments)); return old.apply(this, arguments); }, writable: true, configurable: true });
  };
  guard(String.prototype, "repeat", function (n) { return this.length * (+n || 0); });
  guard(String.prototype, "padStart", function (n) { return +n || 0; });
  guard(String.prototype, "padEnd", function (n) { return +n || 0; });
})();
// The seven faces, by the CSS list the kit writes.
var SILL_FACE = function (css) {
  css = String(css || "");
  if (/ui-rounded|Nunito/i.test(css)) return "rounded";
  if (/Condensed/i.test(css)) return "condensed";
  if (/mono/i.test(css)) return "mono";
  if (/Didot|Playfair/i.test(css)) return "didot";
  if (/Futura|Jost/i.test(css)) return "futura";
  if (/New York|Serif V|Georgia|(^|[,\s])serif/i.test(css)) return "serif";
  return "plain";
};
var SILL_WIDTHS = new Map();
var SILL_WIDE = function (css, size, weight, text) {
  var face = SILL_FACE(css), key = face + "|" + size + "|" + weight + "|" + text, w = SILL_WIDTHS.get(key);
  if (w === undefined) { w = +SILL_MEASURE(face, +size, +weight, String(text)) || 0; if (SILL_WIDTHS.size >= 2048) SILL_WIDTHS.clear(); SILL_WIDTHS.set(key, w); }
  return w;
};
