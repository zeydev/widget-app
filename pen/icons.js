// Which points an icon covers, without a browser. An icon is the inside of a
// 24 by 24 svg.
var SILL_ICON = (function () {
  function shapes(src) {
    var out = [];
    (function walk(e, s, m) {
      e.k.forEach(function (c) {
        if (typeof c === "string") return;
        var q = { fill: c.a.fill || s.fill, stroke: c.a.stroke || s.stroke, w: c.a["stroke-width"] !== undefined ? +c.a["stroke-width"] : s.w, odd: c.a["fill-rule"] ? c.a["fill-rule"] === "evenodd" : s.odd }, a = c.a, n = function (k) { return parseFloat(a[k]) || 0; }, P = null;
        if (c.n === "g") return walk(c, q, m);
        if (c.n === "path") P = SILL_GEO.path(a.d || ""); else if (c.n === "circle") P = SILL_GEO.ellipse(n("cx"), n("cy"), n("r"), n("r")); else if (c.n === "ellipse") P = SILL_GEO.ellipse(n("cx"), n("cy"), n("rx"), n("ry")); else if (c.n === "rect") P = SILL_GEO.rect(n("x"), n("y"), n("width"), n("height"), n("rx") || n("ry"), n("ry") || n("rx")); else return;
        var t = /rotate\(\s*([-\d.]+)[ ,]+([-\d.]+)[ ,]+([-\d.]+)\s*\)/.exec(a.transform || ""), box = SILL_GEO.bounds(P), L = SILL_GEO.flat(P);
        if (t) { var r = +t[1] * Math.PI / 180, cs = Math.cos(r), sn = Math.sin(r), cx = +t[2], cy = +t[3]; L.forEach(function (l) { l.forEach(function (p) { var x = p[0] - cx, y = p[1] - cy; p[0] = cx + x * cs - y * sn; p[1] = cy + x * sn + y * cs; }); }); }
        var seen = { x: 1e9, y: 1e9, r: -1e9, b: -1e9 }; L.forEach(function (l) { l.forEach(function (p) { seen.x = Math.min(seen.x, p[0]); seen.y = Math.min(seen.y, p[1]); seen.r = Math.max(seen.r, p[0]); seen.b = Math.max(seen.b, p[1]); }); });
        out.push({ lines: L, fill: q.fill !== "none", stroke: q.stroke !== "none", w: q.w, odd: q.odd, box: box, seen: seen });
      });
    })(SILL_STEPS.tree(src), { fill: "#000", stroke: "none", w: 1, odd: false });
    return out;
  }
  // M by M cells of the given step from -1: 1 where the icon covers the middle of the cell.
  function grid(S, M, step) {
    var G = new Array(M * M).fill(0), mid = function (i) { return (i + .5) * step - 1; }, idx = function (v) { return (v + 1) / step - .5; };
    S.forEach(function (s) {
      if (s.fill) for (var j = Math.max(0, Math.ceil(idx(s.seen.y))), e = Math.min(M - 1, Math.floor(idx(s.seen.b))); j <= e; j++) {
        var y = mid(j), X = []; s.lines.forEach(function (l) { for (var i = 0; i < l.length; i++) { var a = l[i], b = l[(i + 1) % l.length]; if (a[1] <= y !== b[1] <= y) X.push([a[0] + (y - a[1]) / (b[1] - a[1]) * (b[0] - a[0]), a[1] < b[1] ? 1 : -1]); } });
        SILL_TICK(X.length + 1); X.sort(function (p, q) { return p[0] - q[0]; }); for (var k = 0, w = 0; k < X.length - 1; k++) { w += s.odd ? 1 : X[k][1]; if (s.odd ? w % 2 : w) for (var i = Math.max(0, Math.ceil(idx(X[k][0]))), z = Math.min(M - 1, Math.floor(idx(X[k + 1][0]))); i <= z; i++) G[j * M + i] = 1; }
      }
      if (s.stroke) { var r = s.w / 2; s.lines.forEach(function (l) { for (var i = 0; i < l.length - (l.shut ? 0 : 1); i++) {
        var a = l[i], b = l[(i + 1) % l.length], dx = b[0] - a[0], dy = b[1] - a[1], L2 = dx * dx + dy * dy, x0 = Math.max(0, Math.ceil(idx(Math.min(a[0], b[0]) - r))), x1 = Math.min(M - 1, Math.floor(idx(Math.max(a[0], b[0]) + r))), y0 = Math.max(0, Math.ceil(idx(Math.min(a[1], b[1]) - r))), y1 = Math.min(M - 1, Math.floor(idx(Math.max(a[1], b[1]) + r)));
        for (var j = y0; j <= y1; j++) for (var k = x0; k <= x1; k++) { if (G[j * M + k]) continue; var px = mid(k) - a[0], py = mid(j) - a[1], t = L2 ? Math.max(0, Math.min(1, (px * dx + py * dy) / L2)) : 0, u = px - t * dx, v = py - t * dy; if (u * u + v * v <= r * r) G[j * M + k] = 1; }
      } }); }
    });
    return G;
  }
  function bounds(S) { var a = 1e9, b = 1e9, c = -1e9, d = -1e9; S.forEach(function (s) { a = Math.min(a, s.seen.x); b = Math.min(b, s.seen.y); c = Math.max(c, s.seen.r); d = Math.max(d, s.seen.b); }); return { x: a, y: b, width: c - a, height: d - b }; }
  return { shapes: shapes, grid: grid, bounds: bounds };
})();
