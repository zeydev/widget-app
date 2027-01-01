// Reads a widget's own code before it runs: refuses what a drawing never needs
// and makes every loop count.
var SILL_GUARD = (function () {
  var NO = { eval: 1, Function: 1, import: 1, export: 1, require: 1, constructor: 1, __proto__: 1, prototype: 1, globalThis: 1, document: 1, fetch: 1, XMLHttpRequest: 1, WebSocket: 1, Worker: 1, importScripts: 1, WebAssembly: 1, localStorage: 1, sessionStorage: 1, indexedDB: 1, async: 1, await: 1, setTimeout: 1, setInterval: 1, Proxy: 1, Reflect: 1, SharedArrayBuffer: 1, ArrayBuffer: 1, with: 1, debugger: 1 };
  var BEFORE = /^(return|typeof|case|in|of|do|else|void|delete|throw|new|instanceof)$/;
  // [kind, text]: s space or comment, w word, n number, q string, r regular expression, p sign.
  function tokens(src) {
    var out = [], i = 0, prev = null, n = src.length, push = function (k, t) { out.push([k, t]); if (k !== "s") prev = [k, t]; };
    function code(until) {
      var depth = 0;
      while (i < n) {
        var c = src[i], m;
        if (until && c === "}" && depth === 0) return;
        if (/\s/.test(c)) { m = /^\s+/.exec(src.slice(i))[0]; i += m.length; push("s", m); }
        else if (c === "/" && src[i + 1] === "/") { var e = src.indexOf("\n", i); if (e < 0) e = n; i = e; push("s", " "); }
        else if (c === "/" && src[i + 1] === "*") { var f = src.indexOf("*/", i + 2); if (f < 0) throw Error("a comment is not closed"); i = f + 2; push("s", " "); }
        else if (c === "\"" || c === "'") { var b = i; i++; while (i < n && src[i] !== c) { if (src[i] === "\\") i++; if (src[i] === "\n") throw Error("a string is not closed"); i++; } if (i >= n) throw Error("a string is not closed"); i++; push("q", src.slice(b, i)); }
        else if (c === "`") template();
        else if (/[A-Za-z_$\u0080-\uffff]/.test(c)) { m = /^[\w$\u0080-\uffff]+/.exec(src.slice(i))[0]; i += m.length; push("w", m); }
        else if (c === "\\") throw Error("write names plainly, without backslashes");
        else if (/\d/.test(c) || c === "." && /\d/.test(src[i + 1] || "")) { m = /^(0[xX][\da-fA-F_]+|0[bB][01_]+|(\d[\d_]*\.?[\d_]*|\.\d[\d_]*)([eE][-+]?\d+)?n?)/.exec(src.slice(i))[0]; i += m.length; push("n", m); }
        else if (c === "/" && (!prev || prev[0] === "p" && !/^[)\]}]$/.test(prev[1]) || prev[0] === "w" && BEFORE.test(prev[1]))) { var g = i, cls = false; i++; while (i < n && (src[i] !== "/" || cls)) { if (src[i] === "\n") throw Error("a pattern is not closed"); if (src[i] === "\\") i++; else if (src[i] === "[") cls = true; else if (src[i] === "]") cls = false; i++; } i++; m = /^[a-z]*/.exec(src.slice(i))[0]; i += m.length; push("r", src.slice(g, i)); }
        else { if (c === "{") depth++; if (c === "}") depth--; i++; push("p", c); }
      }
      if (until) throw Error("a template string is not closed");
    }
    function template() {
      var b = i; i++;
      while (i < n) { var c = src[i]; if (c === "\\") { i += 2; continue; } if (c === "`") { i++; push("q", src.slice(b, i)); return; } if (c === "$" && src[i + 1] === "{") { i += 2; push("q", src.slice(b, i)); prev = ["p", "("]; code(true); b = i; i++; continue; } i++; }
      throw Error("a template string is not closed");
    }
    code(false); return out;
  }
  function check(src) {
    if (typeof src !== "string" || !src.trim()) throw Error("there is no code"); if (src.length > 60000) throw Error("the code is longer than 60,000 characters; use loops and the kit's parts");
    var T = tokens(src), next = function (i, d) { for (i += d; T[i] && T[i][0] === "s"; i += d); return i; }, has = false;
    T.forEach(function (t, i) {
      if (t[0] !== "w") return; var b = T[next(i, -1)], a = T[next(i, 1)], dot = b && b[1] === ".", key = a && a[1] === ":" && b && (b[1] === "{" || b[1] === ",");
      if (/^SILL|^(MEM|NEXT)$/.test(t[1])) throw Error("the name " + t[1] + " is the kit's own");
      if (t[1] === "constructor" || t[1] === "__proto__" || t[1] === "prototype" || NO[t[1]] === 1 && !dot && !key) throw Error("\"" + t[1] + "\" is not available; a widget is only a drawing made from d");
      if (t[1] === "widget" && (b && (b[1] === "function" || /^(const|let|var)$/.test(b[1])))) has = true;
    });
    T.forEach(function (t, i) { if (t[0] === "q" && /^["'`](constructor|__proto__)["'`]$/.test(t[1])) throw Error(t[1] + " is not available"); });
    if (!has) throw Error("the code must define function widget(d)");
    return T;
  }
  // The same code where every loop asks before each turn.
  function count(src, tick, plain) {
    var T = plain ? tokens(src) : check(src), out = T.map(function (t) { return t[1]; }), next = function (i, d) { for (i += d; T[i] && T[i][0] === "s"; i += d); return i; };
    T.forEach(function (t, i) {
      if (t[0] !== "w") return; var b = T[next(i, -1)]; if (b && b[1] === ".") return; var o = next(i, 1), a = T[o];
      if (t[1] === "Array" && !plain && a && (a[1] === "(" || a[1] === ".")) out[i] = "SILL_ARRAY";
      if (t[1] !== "while" && t[1] !== "for" || !a || a[1] !== "(") return;
      var d = 0, semi = [], e = o; for (; e < T.length; e++) { if (T[e][0] === "p") { if (/[([{]/.test(T[e][1])) d++; else if (/[)\]}]/.test(T[e][1])) { if (--d === 0) break; } else if (T[e][1] === ";" && d === 1) semi.push(e); } else if (T[e][0] === "q") { if (/\$\{$/.test(T[e][1]) && /^`/.test(T[e][1])) d++; else if (/^\}/.test(T[e][1]) && !/\$\{$/.test(T[e][1])) d--; } }
      if (t[1] === "while") { out[o] = "(" + tick + "()&&("; out[e] = "))"; }
      else if (semi.length === 2) { var empty = next(semi[0], 1) === semi[1]; out[semi[0]] = empty ? ";" + tick + "()" : ";" + tick + "()&&("; if (!empty) out[semi[1]] = ");"; }
      else if (!plain) {
        // A complete if/else keeps single-statement loops and outer else clauses intact.
        out[e] += " if (!" + tick + "()) {} else ";
      }
    });
    return out.join("");
  }
  return { count: count, check: check, tokens: tokens };
})();
