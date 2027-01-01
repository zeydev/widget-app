// Geometry without a browser: paths to plain curves, their bounds, and which
// points an icon covers.
var SILL_GEO = (function () {
  var K = 0.5522847498;
  // Any path as [op, ...numbers] with only M, L, C and Z, all absolute.
  function path(d) {
    var tok = String(d).match(/[a-zA-Z]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) || [], out = [], i = 0, op = "", x = 0, y = 0, sx = 0, sy = 0, px = 0, py = 0, last = "";
    var src = String(d), at = 0;
    // Arc flags may be written without gaps ("0 01.5"), so arcs read by character.
    function skip() { while (at < src.length && /[\s,]/.test(src[at])) at++; }
    function num() { skip(); var m = /^[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/.exec(src.slice(at, at + 40)); if (!m) throw Error("a path has a letter or number that cannot be read: " + src.slice(Math.max(0, at - 12), at + 12)); at += m[0].length; return +m[0]; }
    function flag() { skip(); var c = src[at]; if (c !== "0" && c !== "1") throw Error("an arc in a path has a bad flag"); at++; return +c; }
    function L(a, b) { out.push(["L", a, b]); x = a; y = b; }
    function C(a, b, c, e, g, h) { out.push(["C", a, b, c, e, g, h]); px = c; py = e; x = g; y = h; }
    for (;;) {
      skip(); if (at >= src.length) break;
      SILL_TICK();
      if (/[a-zA-Z]/.test(src[at])) op = src[at++]; else if (!op || op === "Z" || op === "z") throw Error("a path has numbers after it was closed");
      var r = op === op.toLowerCase(), U = op.toUpperCase(), bx = r ? x : 0, by = r ? y : 0, a, b, c, e, g, h;
      if (!out.length && U !== "M") throw Error("a path must start with M");
      if (U === "M") { a = num() + bx; b = num() + by; out.push(["M", a, b]); x = sx = a; y = sy = b; op = r ? "l" : "L"; }
      else if (U === "L") L(num() + bx, num() + by);
      else if (U === "H") L(num() + bx, y);
      else if (U === "V") L(x, num() + by);
      else if (U === "C") { a = num() + bx; b = num() + by; c = num() + bx; e = num() + by; g = num() + bx; h = num() + by; C(a, b, c, e, g, h); }
      else if (U === "S") { a = /[CS]/.test(last) ? 2 * x - px : x; b = /[CS]/.test(last) ? 2 * y - py : y; c = num() + bx; e = num() + by; g = num() + bx; h = num() + by; C(a, b, c, e, g, h); }
      else if (U === "Q" || U === "T") {
        if (U === "Q") { a = num() + bx; b = num() + by; } else { a = /[QT]/.test(last) ? 2 * x - px : x; b = /[QT]/.test(last) ? 2 * y - py : y; }
        g = num() + bx; h = num() + by; C(x + 2 / 3 * (a - x), y + 2 / 3 * (b - y), g + 2 / 3 * (a - g), h + 2 / 3 * (b - h), g, h); px = a; py = b;
      } else if (U === "A") { a = num(); b = num(); c = num(); e = flag(); g = flag(); h = num() + bx; arc(a, b, c, e, g, h, num() + by); }
      else if (U === "Z") { out.push(["Z"]); x = sx; y = sy; }
      else throw Error("a path uses the unknown letter " + op);
      last = U;
    }
    function arc(rx, ry, rot, large, sweep, X, Y) {
      rx = Math.abs(rx); ry = Math.abs(ry); if (x === X && y === Y) return; if (!rx || !ry) return L(X, Y);
      var q = rot * Math.PI / 180, cs = Math.cos(q), sn = Math.sin(q), dx = (x - X) / 2, dy = (y - Y) / 2, u = cs * dx + sn * dy, v = -sn * dx + cs * dy, z = u * u / rx / rx + v * v / ry / ry;
      if (z > 1) { rx *= Math.sqrt(z); ry *= Math.sqrt(z); }
      var n = rx * rx * ry * ry - rx * rx * v * v - ry * ry * u * u, m = rx * rx * v * v + ry * ry * u * u, k = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, n / m)), cu = k * rx * v / ry, cv = -k * ry * u / rx, cx = cs * cu - sn * cv + (x + X) / 2, cy = sn * cu + cs * cv + (y + Y) / 2, t = Math.atan2((v - cv) / ry, (u - cu) / rx), w = Math.atan2((-v - cv) / ry, (-u - cu) / rx) - t;
      if (sweep && w < 0) w += 2 * Math.PI; if (!sweep && w > 0) w -= 2 * Math.PI;
      var N = Math.max(1, Math.ceil(Math.abs(w) / (Math.PI / 2) - 1e-6)), s = w / N, l = 4 / 3 * Math.tan(s / 4), P = function (a, b) { return [cx + cs * rx * a - sn * ry * b, cy + sn * rx * a + cs * ry * b]; };
      for (var i = 0; i < N; i++) { var a = t + i * s, b = a + s, p = P(Math.cos(a) - l * Math.sin(a), Math.sin(a) + l * Math.cos(a)), o = P(Math.cos(b) + l * Math.sin(b), Math.sin(b) - l * Math.cos(b)), e = i === N - 1 ? [X, Y] : P(Math.cos(b), Math.sin(b)); C(p[0], p[1], o[0], o[1], e[0], e[1]); }
    }
    return out;
  }
  function ellipse(cx, cy, rx, ry) { var a = rx * K, b = ry * K; return [["M", cx + rx, cy], ["C", cx + rx, cy + b, cx + a, cy + ry, cx, cy + ry], ["C", cx - a, cy + ry, cx - rx, cy + b, cx - rx, cy], ["C", cx - rx, cy - b, cx - a, cy - ry, cx, cy - ry], ["C", cx + a, cy - ry, cx + rx, cy - b, cx + rx, cy], ["Z"]]; }
  function rect(x, y, w, h, rx, ry) {
    rx = Math.min(rx, w / 2); ry = Math.min(ry, h / 2); if (!(rx > 0 && ry > 0)) return [["M", x, y], ["L", x + w, y], ["L", x + w, y + h], ["L", x, y + h], ["Z"]];
    var a = rx * (1 - K), b = ry * (1 - K), r = x + w, t = y + h;
    return [["M", x + rx, y], ["L", r - rx, y], ["C", r - a, y, r, y + b, r, y + ry], ["L", r, t - ry], ["C", r, t - b, r - a, t, r - rx, t], ["L", x + rx, t], ["C", x + a, t, x, t - b, x, t - ry], ["L", x, y + ry], ["C", x, y + b, x + a, y, x + rx, y], ["Z"]];
  }
  // Straight pieces, as lists of points. shut tells whether each was closed.
  function flat(P, n) {
    var out = [], q = null, x = 0, y = 0; n = n || 12;
    P.forEach(function (s) {
      if (s[0] === "M") { q = [[s[1], s[2]]]; q.shut = false; out.push(q); x = s[1]; y = s[2]; }
      else if (s[0] === "Z") { if (q) { q.shut = true; x = q[0][0]; y = q[0][1]; var k = [[x, y]]; k.shut = false; q = k; out.push(q); } }
      else if (s[0] === "L") { q.push([s[1], s[2]]); x = s[1]; y = s[2]; }
      else { for (var i = 1; i <= n; i++) { var t = i / n, u = 1 - t; q.push([u * u * u * x + 3 * u * u * t * s[1] + 3 * u * t * t * s[3] + t * t * t * s[5], u * u * u * y + 3 * u * u * t * s[2] + 3 * u * t * t * s[4] + t * t * t * s[6]]); } x = s[5]; y = s[6]; }
    });
    return out.filter(function (l) { return l.length > 1; });
  }
  function bounds(P) {
    var a = 1e9, b = 1e9, c = -1e9, d = -1e9, x = 0, y = 0, add = function (u, v) { a = Math.min(a, u); b = Math.min(b, v); c = Math.max(c, u); d = Math.max(d, v); };
    var turn = function (p, q, r, s) { var A = -p + 3 * q - 3 * r + s, B = 2 * (p - 2 * q + r), C = q - p, o = []; if (Math.abs(A) < 1e-9) { if (Math.abs(B) > 1e-9) o.push(-C / B); } else { var D = B * B - 4 * A * C; if (D >= 0) { D = Math.sqrt(D); o.push((-B + D) / 2 / A, (-B - D) / 2 / A); } } return o.filter(function (t) { return t > 0 && t < 1; }); };
    P.forEach(function (s) {
      if (s[0] === "Z") return; if (s[0] !== "C") { add(s[1], s[2]); x = s[1]; y = s[2]; return; }
      add(s[5], s[6]); turn(x, s[1], s[3], s[5]).concat(turn(y, s[2], s[4], s[6])).forEach(function (t) { var u = 1 - t; add(u * u * u * x + 3 * u * u * t * s[1] + 3 * u * t * t * s[3] + t * t * t * s[5], u * u * u * y + 3 * u * u * t * s[2] + 3 * u * t * t * s[4] + t * t * t * s[6]); }); x = s[5]; y = s[6];
    });
    return a > c ? { x: 0, y: 0, width: 0, height: 0 } : { x: a, y: b, width: c - a, height: d - b };
  }
  return { path: path, ellipse: ellipse, rect: rect, flat: flat, bounds: bounds };
})();
