// Turns the SVG a widget draws into plain steps that SwiftUI paints one by one.
// Everything that needs thought happens here: colours, inherited styles,
// gradients, masks and where each word starts. The format is in pen/README.md.
var SILL_STEPS = (function () {
  var NAMES = { black: 0, white: 0xffffff, red: 0xff0000, green: 0x008000, blue: 0x0000ff, yellow: 0xffff00, orange: 0xffa500, gray: 0x808080, grey: 0x808080, silver: 0xc0c0c0, gold: 0xffd700, pink: 0xffc0cb, purple: 0x800080, brown: 0xa52a2a, navy: 0x000080, teal: 0x008080, maroon: 0x800000, olive: 0x808000, lime: 0x00ff00, cyan: 0x00ffff, aqua: 0x00ffff, magenta: 0xff00ff, fuchsia: 0xff00ff, coral: 0xff7f50, tomato: 0xff6347, salmon: 0xfa8072, crimson: 0xdc143c, indigo: 0x4b0082, violet: 0xee82ee, ivory: 0xfffff0, beige: 0xf5f5dc, tan: 0xd2b48c, khaki: 0xf0e68c, whitesmoke: 0xf5f5f5, lightgray: 0xd3d3d3, lightgrey: 0xd3d3d3, darkgray: 0xa9a9a9, darkgrey: 0xa9a9a9, skyblue: 0x87ceeb };
  var num = function (v, d) { v = parseFloat(v); return isFinite(v) ? v : d; }, r3 = function (v) { return Math.round(v * 1000) / 1000; }, cl = function (v) { return Math.max(0, Math.min(1, v)); };
  function color(c, own) {
    c = String(c).trim(); if (c === "none" || c === "transparent" || c === "") return null; if (c === "currentColor") return own && own !== "currentColor" ? color(own) : [0, 1];
    var m = /^#([0-9a-f]{3,8})$/i.exec(c); if (m) { var h = m[1]; if (h.length < 5) h = h.replace(/./g, "$&$&"); if (h.length === 6 || h.length === 8) return [parseInt(h.slice(0, 6), 16), h.length === 8 ? parseInt(h.slice(6), 16) / 255 : 1]; }
    m = /^(rgb|hsl)a?\(([^)]*)\)$/i.exec(c);
    if (m) {
      var p = m[2].match(/[-+\d.eE]+%?/g) || [], a = p[3] == null ? 1 : /%/.test(p[3]) ? parseFloat(p[3]) / 100 : +p[3], q;
      if (m[1].toLowerCase() === "rgb") q = p.slice(0, 3).map(function (v) { return /%/.test(v) ? parseFloat(v) * 2.55 : +v; });
      else { var H = ((+parseFloat(p[0]) % 360) + 360) % 360, S = parseFloat(p[1]) / 100, L = parseFloat(p[2]) / 100, g = function (n) { var k = (n + H / 30) % 12; return 255 * (L - S * Math.min(L, 1 - L) * Math.max(-1, Math.min(k - 3, 9 - k, 1))); }; q = [g(0), g(8), g(4)]; }
      if (q.length === 3 && q.every(isFinite)) { q = q.map(function (v) { return Math.max(0, Math.min(255, Math.round(v))); }); return [q[0] * 65536 + q[1] * 256 + q[2], cl(a)]; }
    }
    var n = NAMES[c.toLowerCase()]; if (n !== undefined) return [n, 1];
    throw Error("the colour \"" + c.slice(0, 40) + "\" cannot be read; use a hex colour");
  }
  function mul(m, o) { return [m[0] * o[0] + m[2] * o[1], m[1] * o[0] + m[3] * o[1], m[0] * o[2] + m[2] * o[3], m[1] * o[2] + m[3] * o[3], m[0] * o[4] + m[2] * o[5] + m[4], m[1] * o[4] + m[3] * o[5] + m[5]]; }
  var ONE = [1, 0, 0, 1, 0, 0], same = function (m) { return m.every(function (v, i) { return Math.abs(v - ONE[i]) < 1e-9; }); };
  function matrix(t) {
    var m = ONE, any = /(\w+)\s*\(([^)]*)\)/g, q;
    while ((q = any.exec(t || ""))) {
      var v = (q[2].match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) || []).map(Number), a, o;
      if (q[1] === "translate") o = [1, 0, 0, 1, v[0] || 0, v[1] || 0]; else if (q[1] === "scale") o = [v[0], 0, 0, v[1] == null ? v[0] : v[1], 0, 0]; else if (q[1] === "matrix" && v.length === 6) o = v;
      else if (q[1] === "rotate") { a = (v[0] || 0) * Math.PI / 180; o = [Math.cos(a), Math.sin(a), -Math.sin(a), Math.cos(a), 0, 0]; if (v.length > 2) o = mul(mul([1, 0, 0, 1, v[1], v[2]], o), [1, 0, 0, 1, -v[1], -v[2]]); }
      else if (q[1] === "skewX") o = [1, 0, Math.tan(v[0] * Math.PI / 180), 1, 0, 0]; else if (q[1] === "skewY") o = [1, Math.tan(v[0] * Math.PI / 180), 0, 1, 0, 0]; else throw Error("the transform " + q[1] + " cannot be drawn");
      m = mul(m, o);
    }
    return m;
  }
  var ENT = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: "\u00a0", middot: "\u00b7", ndash: "\u2013", mdash: "\u2014", hellip: "\u2026", deg: "\u00b0", times: "\u00d7", rarr: "\u2192", larr: "\u2190", uarr: "\u2191", darr: "\u2193", euro: "\u20ac", pound: "\u00a3", yen: "\u00a5", minus: "\u2212", rsquo: "\u2019", lsquo: "\u2018", ldquo: "\u201c", rdquo: "\u201d", bull: "\u2022", frac12: "\u00bd", prime: "\u2032", Prime: "\u2033", thinsp: "\u2009" };
  var plain = function (s) { return s.indexOf("&") < 0 ? s : s.replace(/&(#x?[\da-f]+|\w+);/gi, function (a, k) { return k[0] === "#" ? String.fromCodePoint(/x/i.test(k[1]) ? parseInt(k.slice(2), 16) : +k.slice(1)) : ENT[k] === undefined ? a : ENT[k]; }); };
  // Forgiving like a browser: an unclosed or wrongly closed tag is not a fault.
  function tree(svg) {
    var root = { n: "root", a: {}, k: [] }, stack = [root], re = /<!--[\s\S]*?-->|<\/([\w:-]+)\s*>|<([\w:-]+)((?:\s+[\w:-]+(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>"']+))?)*)\s*(\/?)>|([^<]+)|</g, m;
    while ((m = re.exec(svg))) {
      SILL_TICK(); var top = stack[stack.length - 1];
      if (m[5] !== undefined) { if (top.n === "text" || top.n === "tspan" || top.n === "desc" || top.n === "title") top.k.push(plain(m[5])); }
      else if (m[1]) { for (var i = stack.length - 1; i > 0; i--) if (stack[i].n === m[1]) { stack.length = i; break; } }
      else if (m[2]) {
        var e = { n: m[2], a: {}, k: [] }, at = /([\w:-]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"']+)))?/g, q;
        while ((q = at.exec(m[3]))) e.a[q[1]] = q[2] !== undefined ? q[2] : q[3] !== undefined ? q[3] : q[4] || "";
        if (e.a.style) e.a.style.split(";").forEach(function (s) { var i = s.indexOf(":"); if (i > 0) e.a[s.slice(0, i).trim()] = s.slice(i + 1).trim(); });
        e.up = top; top.k.push(e); if (!m[4]) stack.push(e);
      }
    }
    return root;
  }
  var INH = ["fill", "fill-opacity", "fill-rule", "stroke", "stroke-width", "stroke-opacity", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit", "stroke-dasharray", "stroke-dashoffset", "color", "font-family", "font-size", "font-weight", "text-anchor", "letter-spacing", "visibility"];
  var DROP = { defs: 1, linearGradient: 1, radialGradient: 1, clipPath: 1, mask: 1, desc: 1, title: 1, metadata: 1, symbol: 1 }, BAD = { filter: 1, image: 1, foreignObject: 1, pattern: 1, style: 1, script: 1, animate: 1, animateTransform: 1, animateMotion: 1, set: 1, textPath: 1, marker: 1 };
  // A small nudge can separate two free labels. Never split a row, move a
  // button or trade one collision for another. Keep the measured and painted
  // baselines together. Dense drawings are left to the normal layout check.
  function separate(words, movable, taps) {
    if (!movable.size || words.length > 48) return;
    var boxes = words.filter(function (w) { return !w.hidden; }).map(function (w) {
      return { w: w, top: w.y - .787 * w.z * w.k, bottom: w.y + .097 * w.z * w.k };
    });
    function across(a, b) { return a.w.l < b.w.r + 2 && b.w.l < a.w.r + 2; }
    function tail(a) { return /[gjpqy]/.test(a.w.s) ? .12 * a.w.z : 0; }
    function move(a, dy, other) {
      var item = movable.get(a.w), t = a.top + dy, b = a.bottom + dy;
      if (!item || t < 9 || b > HH - 9) return false;
      if (taps.some(function (p) { return a.w.l < p[0] + p[2] && p[0] < a.w.r && Math.min(t, a.top) < p[1] + p[3] && p[1] < Math.max(b, a.bottom); })) return false;
      if (boxes.some(function (q) {
        if (q === a || q === other) return false;
        if (Math.abs(a.w.y - q.w.y) < 2) return true;
        var space = Math.max(a.w.z, q.w.z) >= 24 ? 3.25 : 1;
        return across(a, q) && t < q.bottom + space + tail(q) && q.top < b + space + tail(a);
      })) return false;
      a.top = t; a.bottom = b; item[2] = a.w.y = r3(a.w.y + dy);
      movable.delete(a.w);
      return true;
    }
    boxes.forEach(function (a) {
      boxes.forEach(function (b) {
        if (a.w.y >= b.w.y || !across(a, b) || !a.w.tk || !b.w.tk) return;
        if (Math.min(a.w.z, b.w.z) >= 20) return;
        var gap = b.top - a.bottom, big = Math.max(a.w.z, b.w.z) >= 24;
        if (gap >= (big ? 3 : .8)) return;
        var target = big ? 3.5 : 1.5;
        if (target - gap > 6 || target - gap < .8) return;
        var dy = Math.ceil((target - gap) * 2) / 2;
        if (!move(b, dy, a)) move(a, -dy, b);
      });
    });
  }
  function run(svg) {
    var root = tree(svg), ids = {}, all = [], grads = [], fonts = [], fontAt = {}, words = [], movable = new Map(), notes = [], taps = [], live = [], count = 0;
    (function walk(e) { e.k.forEach(function (c) { if (typeof c === "string") return; all.push(c); if (BAD[c.n]) throw Error("<" + c.n + "> cannot be drawn on iPhone; use shapes, gradients, clip paths or masks"); if (c.a.id) ids[c.a.id] = ids[c.a.id] || c; if (c.n === "desc") notes.push({ left: c.a["data-left"] !== undefined, tight: c.a["data-tight"] !== undefined, s: c.k.join("") }); walk(c); }); })(root);
    var top = root.k.filter(function (e) { return e.n === "svg"; })[0]; if (!top) throw Error("widget(d) must return one svg, from card() or tile()");
    var base = { fill: "#000", "fill-opacity": 1, "fill-rule": "nonzero", stroke: "none", "stroke-width": 1, "stroke-opacity": 1, "stroke-linecap": "butt", "stroke-linejoin": "miter", "stroke-miterlimit": 4, "stroke-dasharray": "none", "stroke-dashoffset": 0, color: "#000", "font-family": "", "font-size": 16, "font-weight": 400, "text-anchor": "start", "letter-spacing": 0 };
    var href = function (v) { var m = /url\(\s*["']?#([^"')]+)["']?\s*\)/.exec(v || ""); return m && m[1]; };
    function style(e, up) {
      var s = Object.create(up); INH.forEach(function (k) { var v = e.a[k]; if (v !== undefined && v !== "inherit") s[k] = v; });
      if (e.a["font-size"] !== undefined) { var z = String(e.a["font-size"]); s["font-size"] = /em$/.test(z) ? parseFloat(z) * up["font-size"] : /%$/.test(z) ? parseFloat(z) / 100 * up["font-size"] : num(z, 16); }
      if (e.a["letter-spacing"] !== undefined) { var t = String(e.a["letter-spacing"]); s["letter-spacing"] = /em$/.test(t) ? parseFloat(t) * s["font-size"] : num(t, 0); }
      if (e.a["font-weight"] !== undefined) s["font-weight"] = e.a["font-weight"] === "bold" ? 700 : num(e.a["font-weight"], 400);
      if (e.a.color === "currentColor") s.color = up.color;
      return s;
    }
    function stops(g, seen) { var s = g.k.filter(function (c) { return c.n === "stop"; }); if (s.length || seen > 4) return s; var h = ids[(g.a.href || g.a["xlink:href"] || "").slice(1)]; return h ? stops(h, (seen || 0) + 1) : []; }
    // 0 for nothing, [rgb, alpha] for a colour, [-1, alpha, index] for a gradient.
    function paint(v, alpha, own, box) {
      alpha = cl(num(alpha, 1)); var id = href(v); if (!id) { var c = color(v, own); return c && c[1] * alpha > 0 ? [c[0], r3(c[1] * alpha)] : 0; }
      var g = ids[id]; if (!g || !/Gradient$/.test(g.n)) throw Error("a shape is painted with #" + id + ", which does not exist; put the gradient's second part, the defs, in the drawing");
      var rad = g.n === "radialGradient", S = stops(g, 0), last = 0, list = S.map(function (s) { var o = String(s.a.offset || 0), c = color(s.a["stop-color"] === undefined ? "#000" : s.a["stop-color"], own) || [0, 0]; o = cl(/%/.test(o) ? parseFloat(o) / 100 : num(o, 0)); last = Math.max(last, o); return [r3(last), c[0], r3(cl(c[1] * num(s.a["stop-opacity"], 1)))]; });
      if (!list.length || !alpha) return 0; if (list.length === 1) return list[0][2] ? [list[0][1], r3(list[0][2] * alpha)] : 0;
      var bb = g.a.gradientUnits !== "userSpaceOnUse"; if (bb && !(box.width > 0 && box.height > 0)) return 0;
      var L = function (k, d) { var q = g.a[k]; if (q === undefined) q = d; return /%/.test(q) ? parseFloat(q) / 100 * (bb ? 1 : k === "r" ? Math.sqrt((CW * CW + HH * HH) / 2) : /^[cf]?x/.test(k) ? CW : HH) : num(q, 0); };
      var m = matrix(g.a.gradientTransform); if (bb) m = mul([box.width, 0, 0, box.height, box.x, box.y], m);
      var c = rad ? [L("cx", "50%"), L("cy", "50%"), L("r", "50%")] : [L("x1", "0%"), L("y1", "0%"), L("x2", "100%"), L("y2", "0%")];
      // A plain box needs no matrix, unless a round one is stretched.
      if (!rad && !m[1] && !m[2] && (c[0] === c[2] || c[1] === c[3])) { c = [c[0] * m[0] + m[4], c[1] * m[3] + m[5], c[2] * m[0] + m[4], c[3] * m[3] + m[5]]; m = ONE; }
      if (rad && !m[1] && !m[2] && Math.abs(m[0] - m[3]) < 1e-9) { c = [c[0] * m[0] + m[4], c[1] * m[0] + m[5], c[2] * m[0]]; m = ONE; }
      if (!rad && c[0] === c[2] && c[1] === c[3] || rad && !(c[2] > 0)) { var z = list[list.length - 1]; return z[2] ? [z[1], r3(z[2] * alpha)] : 0; }
      grads.push([rad ? 1 : 0, c.map(r3), list, same(m) ? 0 : m]); return [-1, r3(alpha), grads.length - 1];
    }
    function pen(s) {
      var w = num(s["stroke-width"], 1), d = String(s["stroke-dasharray"]), D = d === "none" ? [] : (d.match(/[\d.]+/g) || []).map(Number); if (D.length % 2) D = D.concat(D); if (!D.some(function (v) { return v > 0; })) D = [];
      return [r3(w), { butt: 0, round: 1, square: 2 }[s["stroke-linecap"]] || 0, { miter: 0, round: 1, bevel: 2 }[s["stroke-linejoin"]] || 0, num(s["stroke-miterlimit"], 4)].concat(D.length ? [D, num(s["stroke-dashoffset"], 0)] : []);
    }
    function outline(e) {
      var a = e.a, n = function (k, d) { var v = a[k]; if (v === undefined) return d || 0; if (/%$/.test(v)) return parseFloat(v) / 100 * (/^(x|width|cx|rx)/.test(k) ? CW : HH); v = parseFloat(v); if (!isFinite(v)) throw Error("<" + e.n + "> has a bad " + k); return v; };
      if (e.n === "path") return SILL_GEO.path(a.d || "");
      if (e.n === "circle") return n("r") > 0 ? SILL_GEO.ellipse(n("cx"), n("cy"), n("r"), n("r")) : [];
      if (e.n === "ellipse") return n("rx") > 0 && n("ry") > 0 ? SILL_GEO.ellipse(n("cx"), n("cy"), n("rx"), n("ry")) : [];
      if (e.n === "rect") return n("width") > 0 && n("height") > 0 ? SILL_GEO.rect(n("x"), n("y"), n("width"), n("height"), n("rx", n("ry")), n("ry", n("rx"))) : [];
      if (e.n === "line") return [["M", n("x1"), n("y1")], ["L", n("x2"), n("y2")]];
      var p = (a.points || "").match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) || [], o = []; for (var i = 0; i + 1 < p.length; i += 2) o.push([i ? "L" : "M", +p[i], +p[i + 1]]); if (o.length && e.n === "polygon") o.push(["Z"]); return o;
    }
    var text = function (P) { var s = ""; for (var i = 0; i < P.length; i++) { var q = P[i]; s += q[0]; for (var j = 1; j < q.length; j++) { var v = Math.round(q[j] * 100) / 100; s += (j > 1 ? " " : "") + v; } } return s; };
    var move = function (P, m) { return same(m) ? P : P.map(function (q) { var o = [q[0]]; for (var j = 1; j < q.length; j += 2) o.push(m[0] * q[j] + m[2] * q[j + 1] + m[4], m[1] * q[j] + m[3] * q[j + 1] + m[5]); return o; }); };
    // A clip is one outline: [path, evenodd].
    function clip(id, box) {
      var c = ids[id]; if (!c || c.n !== "clipPath") throw Error("a clip path #" + id + " is used but not in the drawing"); var out = [], odd = 0, m0 = matrix(c.a.transform); if (c.a.clipPathUnits === "objectBoundingBox") m0 = mul([box.width, 0, 0, box.height, box.x, box.y], m0);
      (function add(e, m) { e.k.forEach(function (k) { if (typeof k === "string") return; var q = mul(m, matrix(k.a.transform)); if (k.n === "g" || k.n === "svg") return add(k, k.n === "svg" ? mul(q, frame(k)) : q); if (k.n === "use") { var u = ids[(k.a.href || k.a["xlink:href"] || "").slice(1)]; if (u) out = out.concat(move(outline(u), mul(q, mul([1, 0, 0, 1, num(k.a.x, 0), num(k.a.y, 0)], matrix(u.a.transform))))); return; } if (DROP[k.n] || k.n === "text") return; if (k.a["clip-rule"] === "evenodd") odd = 1; out = out.concat(move(outline(k), q)); }); })(c, m0);
      return [text(out), odd];
    }
    function frame(e) { var w = num(e.a.width, CW), h = num(e.a.height, HH), v = (e.a.viewBox || "").match(/[-+\d.]+/g), x = num(e.a.x, 0), y = num(e.a.y, 0); if (!v || v.length < 4) return [1, 0, 0, 1, x, y]; v = v.map(Number); var none = e.a.preserveAspectRatio === "none", a = w / v[2], b = h / v[3], k = Math.min(a, b); if (none) return [a, 0, 0, b, x - v[0] * a, y - v[1] * b]; return [k, 0, 0, k, x + (w - v[2] * k) / 2 - v[0] * k, y + (h - v[3] * k) / 2 - v[1] * k]; }
    // Masks are light: a level over what is there. As two plain steps it needs no filter: take away, then add.
    function level(items) {
      var out = [], lum = function (c) { return (.2126 * (c >> 16 & 255) + .7152 * (c >> 8 & 255) + .0722 * (c & 255)) / 255; };
      items.forEach(function (it) {
        if (it[0] === "g") { out.push(["g", it[1], it[2], it[3], it[4], level(it[5])]); return; }
        if (it[0] === "t") { var tc = it[5], k = tc[0] < 0 ? 1 : lum(tc[0]); out.push(["b", 0, [["t", it[1], it[2], it[3], it[4], [0xffffff, tc[1]]]]], ["b", 1, [["t", it[1], it[2], it[3], it[4], [0xffffff, r3(tc[1] * k)]]]]); return; }
        var n = it.length, i = it[0] === "p" ? 2 : 5, conv = function (p, add) { if (!p) return 0; if (p[0] >= 0) return add ? (lum(p[0]) * p[1] > .002 ? [0xffffff, r3(lum(p[0]) * p[1])] : 0) : [0xffffff, p[1]]; var g = grads[p[2]]; grads.push([g[0], g[1], g[2].map(function (s) { return [s[0], 0xffffff, r3(add ? lum(s[1]) * s[2] : s[2])]; }), g[3]]); return [-1, p[1], grads.length - 1]; };
        [0, 1].forEach(function (add) { var c = it.slice(); c[i] = conv(it[i], add); c[i + 1] = conv(it[i + 1], add); if (c[i] || c[i + 1]) out.push(["b", add, [c]]); });
      });
      return out;
    }
    // Room in a drawing for every element, before the phone sees it.
    var MAX = 6000;
    function font(s) { var k = [SILL_FACE(s["font-family"]), r3(+s["font-size"]), Math.round(+s["font-weight"]), r3(+s["letter-spacing"])], id = k.join("|"); if (fontAt[id] === undefined) { fontAt[id] = fonts.length; fonts.push(k); } return fontAt[id]; }
    function letters(e, s0, m, info) {
      var runs = [], x = num(e.a.x, 0) + num(e.a.dx, 0), y = num(e.a.y, 0) + num(e.a.dy, 0), chunk = [], start = x, raw = "";
      var flush = function () { if (!chunk.length) return; var last = chunk[chunk.length - 1]; if (/ $/.test(last.t)) { last.w -= last.sp; last.t = last.t.replace(/ $/, ""); }
        var W = chunk.reduce(function (a, c) { return a + c.dx + c.w; }, 0), an = chunk[0].an, X = start - (an === "middle" ? W / 2 : an === "end" ? W : 0); chunk.forEach(function (c) { X += c.dx; c.x = X; X += c.w; runs.push(c); }); chunk = []; };
      (function go(el, s) { el.k.forEach(function (c) {
        if (typeof c === "string") { var t = c.replace(/[\n\t\r ]+/g, " "); if (!raw || / $/.test(raw)) t = t.replace(/^ /, ""); if (!t) return; raw += t; var n = Array.from(t).length, w = SILL_WIDE(s["font-family"], s["font-size"], s["font-weight"], t) + n * s["letter-spacing"]; chunk.push({ t: t, w: w, sp: / $/.test(t) ? SILL_WIDE(s["font-family"], s["font-size"], s["font-weight"], " ") + s["letter-spacing"] : 0, dx: go.dx || 0, y: y, s: s, an: s["text-anchor"] }); go.dx = 0; return; }
        if (c.n !== "tspan") return; var q = style(c, s); if (c.a.x !== undefined) { flush(); start = num(c.a.x, 0); raw = ""; } if (c.a.y !== undefined) y = num(c.a.y, y); if (c.a.dy !== undefined) { var dy = String(c.a.dy); y += /em$/.test(dy) ? parseFloat(dy) * q["font-size"] : num(dy, 0); } if (c.a.dx !== undefined) go.dx = (go.dx || 0) + (/em$/.test(c.a.dx) ? parseFloat(c.a.dx) * q["font-size"] : num(c.a.dx, 0)); go(c, q); }); })(e, s0);
      flush(); var out = [], l = 1e9, r = -1e9, big = 0, small = 1e9, lead = null, ty = 0, sy = Math.sqrt(Math.abs(m[0] * m[3] - m[1] * m[2])) || 1;
      runs.forEach(function (c) {
        if (!c.t.trim() || c.s.visibility === "hidden") return; var p = paint(c.s.fill, c.s["fill-opacity"], c.s.color, { x: c.x, y: c.y - c.s["font-size"], width: c.w, height: c.s["font-size"] * 1.2 });
        [[c.x, c.y], [c.x + c.w, c.y]].forEach(function (q) { var X = m[0] * q[0] + m[2] * q[1] + m[4]; l = Math.min(l, X); r = Math.max(r, X); }); if (!lead) { lead = p; ty = m[1] * c.x + m[3] * c.y + m[5]; }
        big = Math.max(big, c.s["font-size"]); small = Math.min(small, c.s["font-size"]); if (p) out.push(["t", r3(c.x), r3(c.y), c.t, font(c.s), p]);
      });
      if (big) words.push({ s: raw.trim(), l: r3(l), r: r3(r), y: r3(ty), z: big, m: small, k: sy, c: lead && lead[0] >= 0 ? lead[0] : null, u: +(e.a["data-u"] || 0), own: e.a["data-own"] ? 1 : 0, tk: e.a["data-k"] ? 1 : 0, hidden: info.hidden, flood: info.flood, faint: info.faint, level: info.level });
      if (big && e.a["data-free"] && same(m) && out.length === 1) movable.set(words[words.length - 1], out[0]);
      return out;
    }
    // What a tap does: { key, add } or { key, set } or { key, toggle: true }, with say for VoiceOver.
    function action(v) {
      var o = JSON.parse(decodeURIComponent(v)), kinds = ["add", "set", "toggle"].filter(function (k) { return o[k] !== undefined; });
      if (!/^[A-Za-z][A-Za-z0-9_]{0,31}$/.test(o.key || "")) throw Error("a button needs a key, one plain word"); if (kinds.length !== 1) throw Error("a button does one thing: add, set or toggle"); if (typeof o.say !== "string" || !o.say.trim()) throw Error("a button needs say, the words VoiceOver reads");
      if (o.add !== undefined && !isFinite(o.add) || o.set !== undefined && !/^(number|boolean|string)$/.test(typeof o.set)) throw Error("a button adds a number or sets a number, a word, true or false");
      var a = { key: o.key, say: o.say.slice(0, 80) }; a[kinds[0]] = kinds[0] === "toggle" ? true : kinds[0] === "add" ? +o.add : o.set; return a;
    }
    function draw(e, up, m, info) {
      var out = []; e.k.forEach(function (c) {
        if (typeof c === "string" || DROP[c.n]) return; if (c.a.display === "none") return; if (++count > MAX) throw Error("more than " + MAX + " shapes; join marks into one path or use fewer");
        var s = style(c, up), own = matrix(c.a.transform), M = mul(m, own), items, box = null, one = cl(num(c.a.opacity, 1)), nf = { hidden: info.hidden || (c.a["aria-hidden"] === "true" ? 1 : 0), flood: info.flood || (c.a["data-flood"] ? 1 : 0), level: info.level || (c.a["data-level"] ? 1 : 0), faint: info.faint || (c.a.opacity !== undefined ? 1 : 0) };
        if (c.a.filter || /^(?!normal)/.test(c.a["mix-blend-mode"] || "normal")) throw Error("filters and blend modes cannot be drawn on iPhone; use a gradient with opacity");
        if (one === 0) return; var cut = 0;
        if (c.a["data-tap"] !== undefined) { var hx = [], hy = [], tx0 = num(c.a.x, 0), ty0 = num(c.a.y, 0), tw = num(c.a.width, 0), th = num(c.a.height, 0); [[0, 0], [tw, 0], [0, th], [tw, th]].forEach(function (q) { hx.push(M[0] * (tx0 + q[0]) + M[2] * (ty0 + q[1]) + M[4]); hy.push(M[1] * (tx0 + q[0]) + M[3] * (ty0 + q[1]) + M[5]); }); var lx = Math.min.apply(null, hx), ly = Math.min.apply(null, hy); taps.push([r3(lx), r3(ly), r3(Math.max.apply(null, hx) - lx), r3(Math.max.apply(null, hy) - ly), action(c.a["data-tap"])]); return; }
        if (c.n === "g" || c.n === "a") items = draw(c, s, M, nf);
        else if (c.n === "svg") { var fr = frame(c); if (c.a.overflow !== "visible") cut = [text(SILL_GEO.rect(num(c.a.x, 0), num(c.a.y, 0), num(c.a.width, CW), num(c.a.height, HH), 0, 0)), 0]; var inside = draw(c, s, mul(M, fr), nf); items = same(fr) ? inside : inside.length ? [["g", fr.map(function (v) { return Math.round(v * 1e5) / 1e5; }), 1, 0, 0, inside]] : []; }
        else if (c.n === "use") { var u = ids[(c.a.href || c.a["xlink:href"] || "").slice(1)]; if (!u) return; if ((info.deep || 0) > 4) throw Error("a <use> points at itself"); nf.deep = (info.deep || 0) + 1; var sh = [1, 0, 0, 1, num(c.a.x, 0), num(c.a.y, 0)]; items = draw({ k: u.n === "symbol" ? u.k : [u] }, s, mul(M, sh), nf); if (!same(sh)) items = items.length ? [["g", sh, 1, 0, 0, items]] : []; }
        else if (c.n === "text") items = letters(c, s, M, nf);
        else if (/^(path|circle|ellipse|rect|line|polyline|polygon)$/.test(c.n)) {
          if (s.visibility === "hidden") return; var a = c.a, P = null, simple = c.n === "circle" || c.n === "ellipse", rx = num(simple && c.n === "circle" ? a.r : a.rx, 0), ry = num(simple && c.n === "circle" ? a.r : a.ry, 0);
          if (simple) { if (!(rx > 0 && ry > 0)) return; box = { x: num(a.cx, 0) - rx, y: num(a.cy, 0) - ry, width: rx * 2, height: ry * 2 }; } else { P = outline(c); if (!P.length) return; box = href(s.fill) || href(s.stroke) || c.a["clip-path"] ? SILL_GEO.bounds(P) : null; }
          var fl = c.n === "line" ? 0 : paint(s.fill, s["fill-opacity"], s.color, box), st = num(s["stroke-width"], 1) > 0 ? paint(s.stroke, s["stroke-opacity"], s.color, box) : 0; if (!fl && !st) return;
          var tail = [fl, st, st ? pen(s) : 0]; if (!simple && s["fill-rule"] === "evenodd") tail.push(1);
          items = [simple ? ["o", r3(num(a.cx, 0)), r3(num(a.cy, 0)), r3(rx), r3(ry)].concat(tail) : ["p", text(P)].concat(tail)];
        } else return;
        if (!items.length) return;
        // iOS counts this one itself, on top of the drawing, so its place must be plain.
        if (c.a["data-timer"] !== undefined) { var when = JSON.parse(decodeURIComponent(c.a["data-timer"])), tt = items[0], text0 = c.k.filter(function (q) { return q.n === "text"; })[0]; if (!same(M) || items.length !== 1 || tt[0] !== "t" || tt[5][0] < 0) throw Error("a timer needs a plain colour and a place that is not moved, turned or scaled"); if ((when.to == null) === (when.from == null) || !isFinite(when.to == null ? when.from : when.to)) throw Error("a timer needs either to or from, a moment in milliseconds"); var an = text0 && text0.a["text-anchor"], wd = words[words.length - 1]; live.push([an === "end" ? r3(wd.r) : an === "middle" ? r3((wd.l + wd.r) / 2) : tt[1], tt[2], tt[3], tt[4], tt[5], an === "end" ? 2 : an === "middle" ? 1 : 0, when.to == null ? 1 : 0, when.to == null ? when.from : when.to]); wd.live = 1; return; }
        var cid = href(c.a["clip-path"]), mid = href(c.a.mask), mk = 0; if (cid) { var k2 = clip(cid, box || { x: 0, y: 0, width: CW, height: HH }); if (cut) items = [["g", 0, 1, cut, 0, items]]; cut = k2; }
        if (mid) { var me = ids[mid]; if (!me || me.n !== "mask") throw Error("a mask #" + mid + " is used but not in the drawing"); var w0 = words.length; mk = level(draw(me, base, ONE, { hidden: 1, flood: 1 })); words.length = w0; }
        if (same(own) && one === 1 && !cut && !mk) items.forEach(function (q) { out.push(q); }); else out.push(["g", same(own) ? 0 : own.map(function (v) { return Math.round(v * 1e5) / 1e5; }), r3(one), cut, mk, items]);
      }); return out;
    }
    var vb = frame({ a: { width: CW, height: HH, viewBox: top.a.viewBox || "0 0 " + CW + " " + HH } }), items = draw(top, style(top, base), vb, {}); if (!same(vb)) items = [["g", vb, 1, 0, 0, items]];
    separate(words, movable, taps);
    // The ground is what covers everything before the first real mark. iOS takes it away on a tinted Home Screen.
    var full = "M0 0L" + CW + " 0L" + CW + " " + HH + "L0 " + HH + "Z", ground = []; while (items.length && items[0][0] === "p" && items[0][1] === full && items[0][2] && !items[0][3]) ground.push(items.shift());
    // The hairline round the card comes last, and belongs to the ground too.
    var z = items[items.length - 1]; if (z && z[0] === "p" && !z[2] && z[3] && z[3][1] <= .1 && z[4][0] === 1 && /<rect x="\.5" y="\.5"[^>]*\/><\/svg>\s*$/.test(svg)) items.pop();
    var mean = function (g) { var p = g && g[2]; if (!p) return 0x808080; if (p[0] >= 0) return p[0]; var s = grads[p[2]][2], c = [0, 0, 0]; s.forEach(function (q) { c[0] += q[1] >> 16 & 255; c[1] += q[1] >> 8 & 255; c[2] += q[1] & 255; }); return c.reduce(function (a, v) { return a * 256 + Math.round(v / s.length); }, 0); };
    return { v: 1, w: CW, h: HH, bg: mean(ground[ground.length - 1]), ground: ground, items: items, grads: grads, fonts: fonts, words: words, notes: notes, taps: taps, live: live, count: count };
  }
  return { run: run, color: color, tree: tree };
})();
