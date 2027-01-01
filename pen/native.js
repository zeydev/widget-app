// The parts of a widget iOS itself runs: a button and a counting clock. The
// widget draws how a button looks; these only say where it is and what it does.
const tapArea = (x, y, w, h, o = {}) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" data-tap="${encodeURIComponent(JSON.stringify(o))}"/>`;
// Counts by itself every second. o.to counts down to a moment, o.from counts up from one, both in milliseconds.
const timer = (x, y, size, color, o = {}) => `<g data-timer="${encodeURIComponent(JSON.stringify({ to: o.to, from: o.from }))}">${T(x, y, timerText(o), size, color, { w: o.w ?? 600, a: o.a })}</g>`;
const timerText = o => { const s = Math.max(0, Math.round((o.to != null ? o.to - Date.now() : Date.now() - (o.from ?? Date.now())) / 1000)), p = v => String(v).padStart(2, "0"), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60; return h ? `${h}:${p(m)}:${p(s % 60)}` : `${m}:${p(s % 60)}`; };
// A moment in the phone's own way of writing it: "3:15 PM" or "15:15", "Tue", "Mar 4".
const clockText = ms => new Date(ms).toLocaleTimeString([], { hour: "numeric", minute: "2-digit" }).replace(/\u202f/g, " ");
const dayText = ms => new Date(ms).toLocaleDateString([], { weekday: "short" });
const dateText = ms => new Date(ms).toLocaleDateString([], { month: "short", day: "numeric" });
