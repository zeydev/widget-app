// The doors the app uses. Text in, text out, so nothing of the host leaks in.
// Load order: size and ruler, this bundle, SILL.prepare(code), then the prepared
// code itself, then SILL.fit and SILL.draw.
var SILL = (function () {
  var HEAD = "var SILL_WIDGET=(()=>{const mix=BLEND,ramp=RAMPX,base=globalThis.TX,Z=[12,13,15,17,20,24,28,34,40,46,52,58,66,76],WW=CW,tx=(x,y,s,z,c,o={})=>{z=+z||13;if(z<=80)z=Z.reduce((p,q)=>Math.abs(q-z)<Math.abs(p-z)?q:p);const e=o.a==='end',mid=o.a==='middle';if(!mid&&HH<=170){if(!e&&Math.abs(x-16)<=5)x=16;if(e&&Math.abs(x-(WW-16))<=5)x=WW-16}const room=mid?2*Math.min(x-14,WW-14-x):e?x-14:WW-14-x;if(room>24&&z<=80)o={...o,max:Math.min(o.max??1e9,room)};return base(x,Math.round(y*2)/2,s,z,c,o).replace(\"<text\",'<text data-own=\"1\"')};\n", TAIL = "\n;return widget})();";
  var why = function (e) { return String(e && e.message || e).slice(0, 500); };
  var safe = function (g) { try { return JSON.stringify(g()); } catch (e) { return JSON.stringify({ error: why(e) }); } };
  // The moment being drawn and a steady dice, so the same data gives the same picture.
  var RealDate = Date, now = Date.now(), dice = 1;
  Date = new Proxy(RealDate, { construct: function (T, a) { return a.length ? Reflect.construct(T, a) : new T(now); }, apply: function () { return String(new RealDate(now)); }, get: function (T, k) { return k === "now" ? function () { return now; } : T[k]; } });
  Math.random = function () { dice = dice * 16807 % 2147483647; return dice / 2147483647; };
  // Text can never become code here, however its name is spelled. The guard only
  // reads names, so obj["con" + "structor"] has to lead nowhere too.
  [function () {}, function* () {}, async function () {}, async function* () {}].forEach(function (f) { Object.defineProperty(Object.getPrototypeOf(f), "constructor", { value: undefined, writable: false, configurable: false }); });
  Function = undefined; eval = undefined;
  function start(limit) { SILL_COUNT = 0; SILL_LIMIT = limit || 4e5; dice = 1; id = 0; boxes = []; NEXT = {}; LEFT.length = TIGHT.length = 0; voice("plain"); }
  function svg(d) { var s = SILL_WIDGET(d); if (typeof s !== "string") throw Error("widget(d) must return the text of card(...) or tile(...)"); var m = /.{0,90}(NaN|undefined).{0,20}/.exec(s.replace(/>[^<]*</g, "><")); if (m) throw Error("NaN or undefined in the svg, near " + m[0]); return s; }
  return {
    version: 1,
    prepare: function (code) { return safe(function () { return { code: HEAD + SILL_GUARD.count(String(code), "SILL_TICK") + TAIL }; }); },
    // Sizes that must be the same in every sample, so the widget does not jump when its data changes.
    fit: function (samples) { return safe(function () { MEM = {}; start(1e6); JSON.parse(samples).forEach(function (d) { SILL_WIDGET(d); }); MEM = NEXT; return { fit: MEM }; }); },
    // o: { fit, now, limit, words }
    draw: function (data, o) { return safe(function () { o = JSON.parse(o || "{}"); if (o.fit) MEM = o.fit; if (o.now) now = o.now; start(o.limit); var D = SILL_STEPS.run(svg(JSON.parse(data))); if (!o.words) { D.say = D.words.filter(function (w) { return !w.hidden && !w.flood && !w.live; }).map(function (w) { return w.s; }); delete D.words; delete D.notes; } D.ticks = SILL_COUNT; return D; }); },
    svg: function (data) { start(); return svg(JSON.parse(data)); },
    check: function (drawn, lists) { return safe(function () { var D = JSON.parse(drawn); return { facts: SILL_CHECK.layout(D, lists), boxes: SILL_CHECK.boxes(D) }; }); },
    look: function (full, bare, scale, boxes) { return safe(function () { SILL_COUNT = 0; return { facts: SILL_CHECK.look(full, bare, scale, JSON.parse(boxes)) }; }); },
  };
})();
