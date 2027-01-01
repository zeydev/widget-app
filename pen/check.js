// Faults anyone can measure in a drawn widget, in words the model can act on.
// Same rules as the design rounds used in Chrome.
var SILL_CHECK = (function () {
  var q = JSON.stringify, inside = function (w) { return { own: w.own, u: w.u, s: w.s, z: w.z, m: w.m, l: w.l, r: w.r, t: w.y - .787 * w.z * w.k, b: w.y + .097 * w.z * w.k }; };
  // lists: the data holds a list of things, not only numbers.
  function layout(D, lists) {
    var W = CW, h = HH, out = [], t = D.words.filter(function (w) { return !w.hidden; }).map(inside);
    D.notes.forEach(function (n) { if (n.left) out.push("too much for this size, so this was left out: " + n.s + ". Say it shorter, put it in rows, or drop something nobody asked for"); else if (n.tight) out.push(n.s); });
    t.forEach(function (a, i) {
      if (a.u !== 3 && (a.l < 9 || a.r > W - 9 || a.t < 8 || a.b > h - 7) || !a.u && (a.l < 13 || a.r > W - 13 || a.t < 12 || a.b > h - 12)) out.push(q(a.s) + " goes outside the margin");
      if (a.m < (a.u ? 9.5 : 11)) out.push(q(a.s) + " is only " + a.m + " units");
      t.slice(i + 1).forEach(function (b) { if (!(a.u === 2 && b.u === 2) && a.l < b.r + 2 && b.l < a.r + 2 && a.t < b.b && b.t < a.b) out.push(q(a.s) + " overlaps " + q(b.s)); });
    });
    var c = 0, e = ""; t.forEach(function (a, i) { t.forEach(function (b, k) { if (i !== k && a.b <= b.t && b.t - a.b < .8 && a.l < b.r && b.l < a.r && a.z < 20 && b.z < 20) { c++; e = e || q(a.s) + " and " + q(b.s); } }); });
    if (c) out.push("lines too tight, such as " + e + "; give them more room or show fewer");
    var o = t.filter(function (a) { return a.own && a.u !== 3; }), zs = new Set(t.filter(function (a) { return a.u < 3; }).map(function (a) { return Math.round(a.z); }));
    if (zs.size > 5) out.push(zs.size + " different text sizes; use at most four");
    e = ""; o.forEach(function (a, i) { o.forEach(function (b, k) { var g = Math.abs(a.l - b.l); if (k > i && !e && g > 1.2 && g < 6) e = q(a.s) + " and " + q(b.s); }); }); if (e) out.push("left edges almost line up but do not: " + e + "; give both the same x");
    var G = {}; o.forEach(function (a) { var k = Math.round(a.l) + "/" + Math.round(a.z); (G[k] = G[k] || []).push(a); });
    Object.keys(G).some(function (k) { var r = G[k]; if (r.length < 3) return false; r.sort(function (a, b) { return a.t - b.t; }); var d = r.slice(1).map(function (a, i) { return a.t - r[i].t; }), hi = Math.max.apply(null, d), lo = Math.min.apply(null, d); if (lo > 6 && hi - lo > 2.5 && hi < lo * 1.5) { out.push("rows are unevenly spaced, from " + q(r[0].s) + " to " + q(r[r.length - 1].s)); return true; } return false; });
    e = ""; var cap = function (a) { return a.z >= 24 ? a.b - a.z * .86 : a.t; }; t.forEach(function (a, i) { t.forEach(function (b, k) { if (e || i === k || a.u > 2 || b.u > 2 || !(a.l < b.r && b.l < a.r) || Math.max(a.z, b.z) < 24) return; var g = cap(b) - a.b; if (a.b < b.b - 4 && g > -8 && g < 3) e = q(a.s) + " and " + q(b.s); }); });
    if (e) out.push("no air between " + e + "; leave 6 or more between a large word and the line above or below it");
    var big = Math.max.apply(null, [0].concat(t.map(function (a) { return a.z; }))); if (big < (lists ? 18 : W > 200 ? 27 : 28)) out.push("the largest text is only " + big + " units");
    if (t.filter(function (a) { return !a.u; }).length > (lists ? 14 : W > 200 ? 6 : 4)) out.push(t.length + " pieces of text, too many");
    (D.taps || []).forEach(function (a, i) { if (a[2] < 34 || a[3] < 34) out.push("the button " + q(a[4].say) + " is only " + Math.round(a[2]) + " by " + Math.round(a[3]) + "; make its area at least 40 by 40"); if (a[0] < 0 || a[1] < 0 || a[0] + a[2] > W || a[1] + a[3] > h) out.push("the button " + q(a[4].say) + " reaches outside the widget"); D.taps.slice(i + 1).forEach(function (b) { if (a[0] < b[0] + b[2] && b[0] < a[0] + a[2] && a[1] < b[1] + b[3] && b[1] < a[1] + a[3]) out.push("the buttons " + q(a[4].say) + " and " + q(b[4].say) + " overlap"); }); });
    return out;
  }
  // The words as boxes, for the checks that compare them with the request.
  function boxes(D) { return D.words.filter(function (w) { return !w.flood && w.u !== 3; }).map(function (w) { return { s: w.s, z: w.z, c: w.c, q: w.faint, lv: w.level, k: w.tk, l: w.l, r: w.r, t: w.y - .727 * w.z * w.k, b: w.y + .024 * w.z * w.k }; }); }
  // full and bare: the picture and the same without words, as RGBA bytes at S pixels a unit.
  function look(full, bare, S, B) {
    var w = Math.round(CW * S), h = Math.round(HH * S), out = [], F = new Uint8Array(w * h), P = new Uint8Array(w * h), i;
    for (i = 0; i < w * h; i++) { F[i] = (full[i * 4] * 299 + full[i * 4 + 1] * 587 + full[i * 4 + 2] * 114) / 1000; P[i] = (bare[i * 4] * 299 + bare[i * 4 + 1] * 587 + bare[i * 4 + 2] * 114) / 1000; }
    var lin = function (v) { v /= 255; return v <= .04045 ? v / 12.92 : Math.pow((v + .055) / 1.055, 2.4); }, lum = function (c) { return .2126 * lin(c[0]) + .7152 * lin(c[1]) + .0722 * lin(c[2]); };
    B.forEach(function (b) {
      if (b.lv) return; var x0 = Math.max(0, Math.trunc(b.l * S)), y0 = Math.max(0, Math.trunc(b.t * S)), x1 = Math.min(w, Math.trunc(b.r * S)), y1 = Math.min(h, Math.trunc(b.b * S)), bw = x1 - x0, bh = y1 - y0, x, y, k; if (bw < 4 || bh < 4) return;
      if (!b.q) { var u = Math.max(10, Math.trunc(b.z * 1.3 * S)), n = Math.max(1, Math.round(bw / u)), hid = 0; for (k = 0; k < n; k++) { var mx = 0; for (y = y0; y < y1; y++) for (x = x0 + Math.floor(k * bw / n); x < x0 + Math.floor((k + 1) * bw / n); x++) mx = Math.max(mx, Math.abs(F[y * w + x] - P[y * w + x])); if (mx < 30) hid++; } if (hid && (hid > 1 || n < 3)) { out.push(q(b.s) + " is hidden behind the drawing; draw labels last"); return; } }
      var st = Math.max(8, Math.floor(bw / 6)), worst = 0; for (k = 0; k < Math.max(1, bw - Math.floor(st / 2)); k += st) { var a = 0, c = 0, m = 0; for (y = y0; y < y1; y++) for (x = x0 + k; x < Math.min(x1, x0 + k + st); x++) { var v = P[y * w + x]; a += v; c += v * v; m++; } if (m) worst = Math.max(worst, Math.sqrt(Math.max(0, c / m - a / m * (a / m)))); }
      if (worst > 13) { out.push(q(b.s) + " sits on top of the drawing; move or shrink one of them"); return; } if (b.q) return;
      if ([[x0 - 3 * S, x0 - 1], [x1 + 1, x1 + 3 * S]].some(function (p) { if (p[0] < 0 || p[1] > w) return false; var lo = 255, hi = 0; for (y = y0 + 2; y < y1 - 2; y++) for (x = Math.round(p[0]); x < p[1]; x++) { lo = Math.min(lo, P[y * w + x]); hi = Math.max(hi, P[y * w + x]); } return hi - lo > 70; })) out.push(q(b.s) + " nearly touches the drawing beside it; leave 4 or more");
      if (b.c != null) { var med = [0, 1, 2].map(function (o) { var H = new Array(256).fill(0), t = 0; for (y = y0; y < y1; y++) for (x = x0; x < x1; x++) H[bare[(y * w + x) * 4 + o]]++; for (var j = 0; j < 256; j++) { t += H[j]; if (t > bw * bh / 2) return j; } return 255; }), f = lum([b.c >> 16 & 255, b.c >> 8 & 255, b.c & 255]), g = lum(med), r = (Math.max(f, g) + .05) / (Math.min(f, g) + .05); if (r < (b.z >= 20 ? 2.8 : 3.8)) out.push(q(b.s) + " is hard to read on its ground (contrast " + r.toFixed(1) + "); use a stronger colour"); }
    });
    var C = Math.floor((CW - 20) / 10), R = Math.floor((HH - 20) / 10), hh = new Array(C).fill(0), best = 0, X, Y;
    for (Y = 0; Y < R; Y++) { for (X = 0; X < C; X++) { var lo = 255, hi = 0; for (y = Math.round((10 + Y * 10) * S); y < Math.round((20 + Y * 10) * S); y++) for (x = Math.round((10 + X * 10) * S); x < Math.round((20 + X * 10) * S); x++) { lo = Math.min(lo, F[y * w + x]); hi = Math.max(hi, F[y * w + x]); } hh[X] = hi - lo < 14 ? hh[X] + 1 : 0; } for (X = 0; X < C; X++) { var mn = 99; for (var z = X; z < C; z++) { mn = Math.min(mn, hh[z]); if (!mn) break; best = Math.max(best, mn * (z - X + 1)); } } }
    if (best / (C * R) > (CW < 200 ? .36 : HH > 170 ? .5 : .33)) out.push("about " + Math.round(best * 100 / (C * R)) + "% of the widget is one empty area; make the main thing larger or space things evenly");
    return out;
  }
  return { layout: layout, boxes: boxes, look: look };
})();
