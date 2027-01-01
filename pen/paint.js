// Paints drawn steps on a 2D canvas, the way PenView.swift paints them on
// iPhone. For tests and previews on a computer.
function paintSteps(ctx, D, css, skipWords) {
  const hex = (c, a) => `rgba(${c >> 16 & 255},${c >> 8 & 255},${c & 255},${a})`;
  const stroked = (c, p) => { c.lineWidth = p[0]; c.lineCap = ["butt", "round", "square"][p[1]]; c.lineJoin = ["miter", "round", "bevel"][p[2]]; c.miterLimit = p[3]; c.setLineDash(p[4] || []); c.lineDashOffset = p[5] || 0; };
  const layer = (c, draw) => { const n = new OffscreenCanvas(c.canvas.width, c.canvas.height), x = n.getContext("2d"); x.setTransform(c.getTransform()); draw(x); return n; };
  const stamp = (c, n, a) => { c.save(); c.setTransform(1, 0, 0, 1, 0, 0); c.globalAlpha *= a; c.drawImage(n, 0, 0); c.restore(); };
  function put(c, p, apply) {
    c.save(); c.globalAlpha *= p[1];
    if (p[0] >= 0) { apply(c, hex(p[0], 1)); c.restore(); return; }
    const [round, q, stops, m] = D.grads[p[2]], g = round ? c.createRadialGradient(q[0], q[1], 0, q[0], q[1], q[2]) : c.createLinearGradient(...q);
    for (const s of stops) g.addColorStop(s[0], hex(s[1], s[2]));
    apply(c, g, m); c.restore();
  }
  // A gradient in its own space: cut to the shape, then painted there.
  function fill(c, path, p, odd) { put(c, p, (x, style, m) => { if (!m) { x.fillStyle = style; x.fill(path, odd ? "evenodd" : "nonzero"); return; } x.clip(path, odd ? "evenodd" : "nonzero"); x.transform(...m); x.fillStyle = style; x.fillRect(-1e4, -1e4, 2e4, 2e4); }); }
  function line(c, path, p, pen) { put(c, p, (x, style, m) => { stroked(x, pen); if (!m) { x.strokeStyle = style; x.stroke(path); return; } const n = layer(x, y => { stroked(y, pen); y.strokeStyle = "#000"; y.stroke(path); y.globalCompositeOperation = "source-in"; y.transform(...m); y.fillStyle = style; y.fillRect(-1e4, -1e4, 2e4, 2e4); }); stamp(x, n, 1); }); }
  function items(c, list) {
    for (const it of list) {
      if (it[0] === "p" || it[0] === "o") { let path, i; if (it[0] === "p") { path = new Path2D(it[1]); i = 2; } else { path = new Path2D(); path.ellipse(it[1], it[2], it[3], it[4], 0, 0, Math.PI * 2); path.closePath(); i = 5; } if (it[i]) fill(c, path, it[i], it[i + 3]); if (it[i + 1]) line(c, path, it[i + 1], it[i + 2]); }
      else if (it[0] === "t") { if (skipWords) continue; const [face, size, weight, track] = D.fonts[it[4]]; put(c, it[5], (x, style) => { x.font = `${weight} ${size}px ${css[face]}`; x.letterSpacing = track + "px"; x.fillStyle = style; x.fillText(it[3], it[1], it[2]); }); }
      else if (it[0] === "b") { c.save(); c.globalCompositeOperation = it[1] ? "lighter" : "destination-out"; items(c, it[2]); c.restore(); }
      else if (it[0] === "g") {
        const [, m, a, cut, mask, kids] = it; c.save(); if (m) c.transform(...m); if (cut) c.clip(new Path2D(cut[0]), cut[1] ? "evenodd" : "nonzero");
        if (a < 1 || mask) { const n = layer(c, x => { items(x, kids); if (mask) { const k = layer(x, y => items(y, mask)); x.globalCompositeOperation = "destination-in"; stamp(x, k, 1); } }); stamp(c, n, a); } else items(c, kids);
        c.restore();
      }
    }
  }
  items(ctx, D.ground); items(ctx, D.items);
  // iOS counts these itself; here they stand still.
  for (const [x, y, text, font, paint] of skipWords ? [] : D.live || []) items(ctx, [["t", x, y, text, font, paint]]);
}
