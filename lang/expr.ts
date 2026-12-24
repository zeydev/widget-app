// Expression engine for the Sill widget language.
//
// Precise semantics (kept in step with docs/widget-language.md):
// - Truthiness: null, false, 0, "" and empty arrays are falsy. Everything
//   else (nonzero numbers, nonempty strings and arrays, objects, true,
//   dates) is truthy.
// - "+" adds two numbers or concatenates two strings. Any other operand
//   pair is a type error and gives null.
// - "-", "*", "/", "%" take numbers only. Division or modulo by zero
//   gives null. "%" is the JS remainder, so its sign follows the dividend.
// - "<", "<=", ">", ">=" compare two numbers or two strings. Any other
//   pair, including mismatched types, gives false (not null).
// - "==" and "!=" compare primitives by type and value, arrays and plain
//   objects by deep equality, and null with null as equal. Mismatched
//   types are unequal. Dates compare by time.
// - "&&" and "||" return booleans from truthiness and short circuit.
//   "!" negates truthiness. Unary "-" takes a number only.
// - Member access reads a field of a plain object. Access on null, an
//   array, a date, or a primitive gives null. A missing field gives null.
// - Indexing reads an array by an integer index (from any expression).
//   Out of range, negative, non-integer, or a non-array base gives null.
// - Unknown identifiers, unknown functions, wrong argument counts, and
//   wrong argument types give null. Evaluation never throws.
// - Steps: every node visited counts one step. Past MAX_EXPR_STEPS the
//   whole result is null.
// - Numbers render in interpolation with String(n), so integers have no
//   trailing ".0" and -0 renders as "0". Booleans render "true"/"false".
//   Null, arrays, plain objects, and dates render as empty strings.
// - format patterns: "0", "0.0", "0.00", "#,##0", "#,##0.0". Rounding is
//   half away from zero. "#,##0" groups thousands with commas.
// - round is half away from zero: round(2.5) is 3, round(-2.5) is -3.
// - pad truncates its number toward zero to an integer, then left pads
//   with zeros so the digits fill the width. A negative number keeps its
//   sign first and the width counts the sign: pad(-5, 3) is "-05" and
//   pad(-5, 2) is "-5". Width must be an integer from 0 to 100.
// - daysUntil counts whole calendar days in the context time zone
//   (ctx.__timeZone, default UTC) from date.now in the context to the
//   given ISO date. It is negative for past dates. A zone-less
//   YYYY-MM-DD target is that calendar date (midnight in the context
//   time zone), matching Swift parseISODate.
// - dateFormat accepts the fixed patterns from the spec plus any
//   composite built from the same tokens (EEE, MMM, MMMM, d, HH, mm, h, a)
//   joined by spaces, commas, colons, slashes, or dashes, for example
//   "EEE HH:mm" which lang/examples/weather.json uses. Names are English.
//   The date argument may be a Date from the context or an ISO string.

import { MAX_EXPR_LENGTH, MAX_EXPR_STEPS } from "./limits.ts";

export type Value =
  | null
  | boolean
  | number
  | string
  | Value[]
  | { [key: string]: Value }
  | Date;

export type Ctx = { [key: string]: Value };

export class ExprError extends Error {
  pos: number;
  constructor(message: string, pos: number) {
    super(message);
    this.name = "ExprError";
    this.pos = pos;
  }
}

export type ExprNode =
  | { kind: "literal"; value: Value; pos: number }
  | { kind: "ident"; name: string; pos: number }
  | { kind: "member"; object: ExprNode; field: string; pos: number }
  | { kind: "index"; object: ExprNode; index: ExprNode; pos: number }
  | { kind: "call"; name: string; args: ExprNode[]; pos: number }
  | { kind: "unary"; op: "!" | "-"; arg: ExprNode; pos: number }
  | { kind: "binary"; op: string; left: ExprNode; right: ExprNode; pos: number }
  | { kind: "ternary"; cond: ExprNode; then: ExprNode; otherwise: ExprNode; pos: number };

type TokenKind = "number" | "string" | "ident" | "punct" | "eof";
type Token = { kind: TokenKind; text: string; value: Value; pos: number };

const PUNCTS = [
  "||", "&&", "==", "!=", "<=", ">=",
  "+", "-", "*", "/", "%", "!", "<", ">", "?", ":", ".", ",", "(", ")", "[", "]",
];

function tokenize(src: string): Token[] {
  const tokens: Token[] = [];
  let i = 0;
  while (i < src.length) {
    const ch = src[i];
    if (ch === " " || ch === "\t" || ch === "\n" || ch === "\r") { i++; continue; }
    if (ch >= "0" && ch <= "9") {
      const start = i;
      while (i < src.length && src[i] >= "0" && src[i] <= "9") i++;
      if (src[i] === ".") {
        i++;
        if (!(i < src.length && src[i] >= "0" && src[i] <= "9")) {
          throw new ExprError("Expected a digit after the decimal point.", start);
        }
        while (i < src.length && src[i] >= "0" && src[i] <= "9") i++;
      }
      if (src[i] === "e" || src[i] === "E") {
        let j = i + 1;
        if (src[j] === "+" || src[j] === "-") j++;
        if (j < src.length && src[j] >= "0" && src[j] <= "9") {
          i = j;
          while (i < src.length && src[i] >= "0" && src[i] <= "9") i++;
        }
      }
      const text = src.slice(start, i);
      tokens.push({ kind: "number", text, value: Number(text), pos: start });
      continue;
    }
    if (ch === '"') {
      const start = i;
      i++;
      let out = "";
      let closed = false;
      while (i < src.length) {
        const c = src[i];
        if (c === '"') { i++; closed = true; break; }
        if (c === "\\") {
          const esc = src[i + 1];
          if (esc === '"') { out += '"'; i += 2; }
          else if (esc === "\\") { out += "\\"; i += 2; }
          else if (esc === "n") { out += "\n"; i += 2; }
          else if (esc === "t") { out += "\t"; i += 2; }
          else if (esc === "r") { out += "\r"; i += 2; }
          else if (esc === "/") { out += "/"; i += 2; }
          else if (esc === "u") {
            const hex = src.slice(i + 2, i + 6);
            if (!/^[0-9A-Fa-f]{4}$/.test(hex)) throw new ExprError("Bad unicode escape in string.", i);
            out += String.fromCharCode(parseInt(hex, 16));
            i += 6;
          } else {
            throw new ExprError(`Unknown escape "\\${esc ?? ""}" in string.`, i);
          }
          continue;
        }
        out += c;
        i++;
      }
      if (!closed) throw new ExprError("Unterminated string literal.", start);
      tokens.push({ kind: "string", text: out, value: out, pos: start });
      continue;
    }
    if (/[A-Za-z_]/.test(ch)) {
      const start = i;
      while (i < src.length && /[A-Za-z0-9_]/.test(src[i])) i++;
      const text = src.slice(start, i);
      tokens.push({ kind: "ident", text, value: null, pos: start });
      continue;
    }
    let matched = "";
    for (const p of PUNCTS) {
      if (src.startsWith(p, i)) { matched = p; break; }
    }
    if (matched) {
      tokens.push({ kind: "punct", text: matched, value: null, pos: i });
      i += matched.length;
      continue;
    }
    throw new ExprError(`Unexpected character "${ch}".`, i);
  }
  tokens.push({ kind: "eof", text: "", value: null, pos: src.length });
  return tokens;
}

class Parser {
  tokens: Token[];
  idx: number;
  constructor(tokens: Token[]) {
    this.tokens = tokens;
    this.idx = 0;
  }
  peek(): Token {
    return this.tokens[this.idx];
  }
  next(): Token {
    const t = this.tokens[this.idx];
    this.idx++;
    return t;
  }
  atPunct(text: string): boolean {
    const t = this.peek();
    return t.kind === "punct" && t.text === text;
  }
  expectPunct(text: string): Token {
    const t = this.peek();
    if (t.kind !== "punct" || t.text !== text) {
      throw new ExprError(`Expected "${text}".`, t.pos);
    }
    return this.next();
  }
  parseTop(): ExprNode {
    const node = this.parseTernary();
    const t = this.peek();
    if (t.kind !== "eof") throw new ExprError(`Unexpected "${t.text}".`, t.pos);
    return node;
  }
  parseTernary(): ExprNode {
    const cond = this.parseOr();
    if (this.atPunct("?")) {
      const q = this.next();
      const then = this.parseTernary();
      this.expectPunct(":");
      const otherwise = this.parseTernary();
      return { kind: "ternary", cond, then, otherwise, pos: q.pos };
    }
    return cond;
  }
  parseOr(): ExprNode {
    let left = this.parseAnd();
    while (this.atPunct("||")) {
      const op = this.next();
      const right = this.parseAnd();
      left = { kind: "binary", op: "||", left, right, pos: op.pos };
    }
    return left;
  }
  parseAnd(): ExprNode {
    let left = this.parseComparison();
    while (this.atPunct("&&")) {
      const op = this.next();
      const right = this.parseComparison();
      left = { kind: "binary", op: "&&", left, right, pos: op.pos };
    }
    return left;
  }
  parseComparison(): ExprNode {
    let left = this.parseAdditive();
    for (;;) {
      const t = this.peek();
      if (t.kind === "punct" && ["==", "!=", "<", "<=", ">", ">="].includes(t.text)) {
        this.next();
        const right = this.parseAdditive();
        left = { kind: "binary", op: t.text, left, right, pos: t.pos };
      } else break;
    }
    return left;
  }
  parseAdditive(): ExprNode {
    let left = this.parseMultiplicative();
    for (;;) {
      const t = this.peek();
      if (t.kind === "punct" && (t.text === "+" || t.text === "-")) {
        this.next();
        const right = this.parseMultiplicative();
        left = { kind: "binary", op: t.text, left, right, pos: t.pos };
      } else break;
    }
    return left;
  }
  parseMultiplicative(): ExprNode {
    let left = this.parseUnary();
    for (;;) {
      const t = this.peek();
      if (t.kind === "punct" && (t.text === "*" || t.text === "/" || t.text === "%")) {
        this.next();
        const right = this.parseUnary();
        left = { kind: "binary", op: t.text, left, right, pos: t.pos };
      } else break;
    }
    return left;
  }
  parseUnary(): ExprNode {
    const t = this.peek();
    if (t.kind === "punct" && (t.text === "!" || t.text === "-")) {
      this.next();
      const arg = this.parseUnary();
      return { kind: "unary", op: t.text === "!" ? "!" : "-", arg, pos: t.pos };
    }
    return this.parsePostfix();
  }
  parsePostfix(): ExprNode {
    let node = this.parsePrimary();
    for (;;) {
      if (this.atPunct(".")) {
        const dot = this.next();
        const f = this.peek();
        if (f.kind !== "ident") throw new ExprError("Expected a field name after \".\".", f.pos);
        this.next();
        node = { kind: "member", object: node, field: f.text, pos: dot.pos };
      } else if (this.atPunct("[")) {
        const br = this.next();
        const index = this.parseTernary();
        this.expectPunct("]");
        node = { kind: "index", object: node, index, pos: br.pos };
      } else break;
    }
    return node;
  }
  parsePrimary(): ExprNode {
    const t = this.peek();
    if (t.kind === "number") {
      this.next();
      return { kind: "literal", value: t.value, pos: t.pos };
    }
    if (t.kind === "string") {
      this.next();
      return { kind: "literal", value: t.value, pos: t.pos };
    }
    if (t.kind === "punct" && t.text === "(") {
      this.next();
      const inner = this.parseTernary();
      this.expectPunct(")");
      return inner;
    }
    if (t.kind === "ident") {
      this.next();
      if (t.text === "true") return { kind: "literal", value: true, pos: t.pos };
      if (t.text === "false") return { kind: "literal", value: false, pos: t.pos };
      if (t.text === "null") return { kind: "literal", value: null, pos: t.pos };
      if (this.atPunct("(")) {
        this.next();
        const args: ExprNode[] = [];
        if (!this.atPunct(")")) {
          args.push(this.parseTernary());
          while (this.atPunct(",")) {
            this.next();
            args.push(this.parseTernary());
          }
        }
        this.expectPunct(")");
        return { kind: "call", name: t.text, args, pos: t.pos };
      }
      return { kind: "ident", name: t.text, pos: t.pos };
    }
    throw new ExprError(`Expected a value but found "${t.text || "end of input"}".`, t.pos);
  }
}

const parseCache = new Map<string, ExprNode>();

export function parseExpr(src: string): ExprNode {
  if (src.length > MAX_EXPR_LENGTH) {
    throw new ExprError(
      `Expression is ${src.length} characters. The limit is ${MAX_EXPR_LENGTH}.`,
      MAX_EXPR_LENGTH,
    );
  }
  const cached = parseCache.get(src);
  if (cached) return cached;
  const node = new Parser(tokenize(src)).parseTop();
  if (parseCache.size > 500) parseCache.clear();
  parseCache.set(src, node);
  return node;
}

export function isTruthy(v: Value): boolean {
  if (v === null || v === false) return false;
  if (typeof v === "number") return v !== 0 && Number.isFinite(v);
  if (typeof v === "string") return v.length > 0;
  if (Array.isArray(v)) return v.length > 0;
  return true;
}

function finiteOrNull(v: number): Value {
  return Number.isFinite(v) ? v : null;
}

function deepEqual(a: Value, b: Value): boolean {
  if (a instanceof Date && b instanceof Date) return a.getTime() === b.getTime();
  if (a === null || b === null) return a === b;
  if (typeof a !== typeof b) return false;
  if (Array.isArray(a) || Array.isArray(b)) {
    if (!Array.isArray(a) || !Array.isArray(b)) return false;
    if (a.length !== b.length) return false;
    return a.every((v, i) => deepEqual(v, b[i]));
  }
  if (typeof a === "object") {
    if (b instanceof Date || a instanceof Date) return false;
    const ao = a as { [k: string]: Value };
    const bo = b as { [k: string]: Value };
    const ak = Object.keys(ao);
    if (ak.length !== Object.keys(bo).length) return false;
    return ak.every((k) => Object.prototype.hasOwnProperty.call(bo, k) && deepEqual(ao[k], bo[k]));
  }
  return a === b;
}

export function roundHalfAway(n: number): number {
  const r = Math.round(Math.abs(n));
  const signed = n < 0 ? -r : r;
  return signed === 0 ? 0 : signed;
}

export const FORMAT_PATTERNS = ["0", "0.0", "0.00", "#,##0", "#,##0.0", "#,##0.00"] as const;

function formatWithPattern(n: number, pattern: string): Value {
  if (!FORMAT_PATTERNS.includes(pattern as (typeof FORMAT_PATTERNS)[number])) return null;
  const decimals = pattern.endsWith(".00") ? 2 : pattern.endsWith(".0") ? 1 : 0;
  const grouped = pattern.includes(",");
  const scaled = roundHalfAway(Math.abs(n) * 10 ** decimals) / 10 ** decimals;
  let text = scaled.toFixed(decimals);
  if (grouped) {
    const dot = text.indexOf(".");
    const intPart = dot >= 0 ? text.slice(0, dot) : text;
    const rest = dot >= 0 ? text.slice(dot) : "";
    text = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, ",") + rest;
  }
  if (n < 0 && scaled !== 0) text = "-" + text;
  return text;
}

function padNumber(n: number, width: number): Value {
  if (!Number.isInteger(width) || width < 0 || width > 100) return null;
  const int = Math.trunc(n);
  const negative = int < 0;
  const digits = String(Math.abs(int));
  const signLen = negative ? 1 : 0;
  const padded = digits.length + signLen >= width
    ? digits
    : "0".repeat(width - signLen - digits.length) + digits;
  return (negative ? "-" : "") + padded;
}

const MONTHS_SHORT = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const MONTHS_LONG = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"];
const WEEKDAYS_SHORT: { [k: string]: number } = { Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6 };

export function isValidDateFormatPattern(pattern: string): boolean {
  let i = 0;
  let tokens = 0;
  while (i < pattern.length) {
    const rest = pattern.slice(i);
    if (rest.startsWith("MMMM")) { tokens++; i += 4; }
    else if (rest.startsWith("MMM")) { tokens++; i += 3; }
    else if (rest.startsWith("EEE")) { tokens++; i += 3; }
    else if (rest.startsWith("HH")) { tokens++; i += 2; }
    else if (rest.startsWith("mm")) { tokens++; i += 2; }
    else if (rest.startsWith("h")) { tokens++; i += 1; }
    else if (rest.startsWith("a")) { tokens++; i += 1; }
    else if (rest.startsWith("d")) { tokens++; i += 1; }
    else if (/[A-Za-z]/.test(pattern[i])) return false;
    else i++;
  }
  return tokens > 0;
}

type DateParts = { year: number; month: number; day: number; hour: number; minute: number; weekday: number };

function datePartsInTz(date: Date, tz: string): DateParts | null {
  try {
    const fmt = new Intl.DateTimeFormat("en-US", {
      timeZone: tz,
      year: "numeric", month: "numeric", day: "numeric",
      hour: "numeric", minute: "2-digit", hourCycle: "h23", weekday: "short",
    });
    const parts: { [k: string]: string } = {};
    for (const p of fmt.formatToParts(date)) parts[p.type] = p.value;
    const hour = Number(parts.hour) % 24;
    return {
      year: Number(parts.year),
      month: Number(parts.month),
      day: Number(parts.day),
      hour,
      minute: Number(parts.minute),
      weekday: WEEKDAYS_SHORT[parts.weekday] ?? 0,
    };
  } catch {
    return null;
  }
}

function parseDateValue(v: Value): Date | null {
  if (v instanceof Date) return Number.isNaN(v.getTime()) ? null : v;
  if (typeof v === "string") {
    const d = new Date(v);
    return Number.isNaN(d.getTime()) ? null : d;
  }
  return null;
}

function isRealClock(clock: string): boolean {
  const at = new Date(clock);
  return !Number.isNaN(at.getTime()) && at.toISOString().startsWith(clock.slice(0, 16));
}

/** The moment a clock in `tz` shows `clock`, which is written as if it were UTC. */
function instantOf(clock: string, tz: string): Date | null {
  const target = new Date(clock).getTime();
  let at = target;
  // Twice, so a change of offset between the guess and the answer is caught.
  for (let i = 0; i < 2; i++) {
    const p = Number.isNaN(at) ? null : datePartsInTz(new Date(at), tz);
    if (!p) return null;
    at += target - target % 60_000 - Date.UTC(p.year, p.month - 1, p.day, p.hour, p.minute);
  }
  return new Date(at);
}

function ctxTimeZone(ctx: Ctx): string {
  const tz = ctx["__timeZone"];
  return typeof tz === "string" && tz.length > 0 ? tz : "UTC";
}

/** Many sources send Unix time, in seconds (2001 to 2286) or milliseconds. */
function unixDate(v: Value): Date | null {
  if (typeof v !== "number") return null;
  if (v >= 1e9 && v < 1e10) return new Date(Math.trunc(v) * 1000);
  return v >= 1e12 && v < 1e13 ? new Date(Math.trunc(v)) : null;
}

/** Minutes from now to a date, a Unix time or a clock time today such as "18:03" or "6:03 PM". Negative once it is over. */
function minutesUntilValue(v: Value, ctx: Ctx): Value {
  const dateObj = ctx["date"];
  const now = dateObj && typeof dateObj === "object" && !Array.isArray(dateObj) && !(dateObj instanceof Date) ? parseDateValue((dateObj as { [k: string]: Value })["now"] ?? null) : null;
  if (!now) return null;
  const tz = ctxTimeZone(ctx);
  let at = unixDate(v) ?? parseDateValue(v instanceof Date ? v : null);
  if (at === null && typeof v === "string") {
    const text = v.trim();
    const clock = /^(\d{1,2}):(\d{2})(?::\d{2})?\s*(am|pm)?$/i.exec(text);
    const plain = /^(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2})?))?$/.exec(text);
    let local = plain ? `${plain[1]}T${plain[2] ?? "00:00"}Z` : null;
    if (clock) {
      const p = datePartsInTz(now, tz);
      const hour = clock[3] ? Number(clock[1]) % 12 + (clock[3].toLowerCase() === "pm" ? 12 : 0) : Number(clock[1]);
      if (!p || (clock[3] && (Number(clock[1]) < 1 || Number(clock[1]) > 12))) return null;
      local = `${String(p.year).padStart(4, "0")}-${String(p.month).padStart(2, "0")}-${String(p.day).padStart(2, "0")}T${String(hour).padStart(2, "0")}:${clock[2]}Z`;
    }
    if (local) at = isRealClock(local) ? instantOf(local, tz) : null;
    else if (/^\d{4}-\d{2}-\d{2}T/.test(text)) at = parseDateValue(text);
  }
  return at === null ? null : Math.ceil((at.getTime() - now.getTime()) / 60_000) + 0;
}

function dateFormatValue(v: Value, pattern: string, tz: string): Value {
  const date = unixDate(v) ?? parseDateValue(v);
  if (!date || !isValidDateFormatPattern(pattern)) return null;
  const p = datePartsInTz(date, tz);
  if (!p) return null;
  const weekdayShort = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][p.weekday];
  let out = "";
  let i = 0;
  while (i < pattern.length) {
    const rest = pattern.slice(i);
    if (rest.startsWith("MMMM")) { out += MONTHS_LONG[p.month - 1]; i += 4; }
    else if (rest.startsWith("MMM")) { out += MONTHS_SHORT[p.month - 1]; i += 3; }
    else if (rest.startsWith("EEE")) { out += weekdayShort; i += 3; }
    else if (rest.startsWith("HH")) { out += String(p.hour).padStart(2, "0"); i += 2; }
    else if (rest.startsWith("mm")) { out += String(p.minute).padStart(2, "0"); i += 2; }
    else if (rest.startsWith("h")) {
      const h12 = p.hour % 12 === 0 ? 12 : p.hour % 12;
      out += String(h12);
      i += 1;
    } else if (rest.startsWith("a")) { out += p.hour < 12 ? "AM" : "PM"; i += 1; }
    else if (rest.startsWith("d")) { out += String(p.day); i += 1; }
    else { out += pattern[i]; i += 1; }
  }
  return out;
}

function daysUntilValue(iso: Value, ctx: Ctx): Value {
  if (typeof iso !== "string") return null;
  const dateObj = ctx["date"];
  if (!dateObj || typeof dateObj !== "object" || Array.isArray(dateObj) || dateObj instanceof Date) return null;
  const nowVal = (dateObj as { [k: string]: Value })["now"];
  const now = parseDateValue(nowVal ?? null);
  if (!now) return null;
  const tz = ctxTimeZone(ctx);
  const a = datePartsInTz(now, tz);
  if (!a) return null;
  let b: DateParts | null;
  const dateOnly = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso.trim());
  if (dateOnly) {
    // Zone-less YYYY-MM-DD is midnight in the context time zone (Swift
    // parseISODate), so its calendar date is the written date itself.
    // new Date(iso) would read it as UTC midnight instead, which rolls
    // back a day west of UTC when read back in the context zone.
    const year = Number(dateOnly[1]);
    const month = Number(dateOnly[2]);
    const day = Number(dateOnly[3]);
    const check = new Date(0);
    check.setUTCHours(0, 0, 0, 0);
    check.setUTCFullYear(year, month - 1, day);
    if (
      check.getUTCFullYear() !== year ||
      check.getUTCMonth() !== month - 1 ||
      check.getUTCDate() !== day
    ) return null;
    b = { year, month, day, hour: 0, minute: 0, weekday: check.getUTCDay() };
  } else {
    const target = parseDateValue(iso);
    if (!target) return null;
    b = datePartsInTz(target, tz);
  }
  if (!b) return null;
  const dayA = Date.UTC(a.year, a.month - 1, a.day) / 86400000;
  const dayB = Date.UTC(b.year, b.month - 1, b.day) / 86400000;
  return Math.round(dayB - dayA);
}

/** True for a city time zone name such as "Asia/Tokyo", or "UTC". Short codes such as "EST" ignore summer time, so they are refused. */
export function isZoneName(zone: string): boolean {
  if (zone !== "UTC" && !/^[A-Z][A-Za-z_]*(\/[A-Z][A-Za-z_-]*)+$/.test(zone)) return false;
  try { new Intl.DateTimeFormat("en-US", { timeZone: zone }); return true; } catch { return false; }
}

/** The soonest item that is not over: a clock time counts until it passes, a bare date all day.
 * An item is left out when one of its texts has a word from `skip` ("practice, qualifying"). */
function upcomingValue(items: Value, field: string | null, skip: string | null, ctx: Ctx): Value {
  if (!Array.isArray(items) || field === null || skip === null) return null;
  const words = skip.toLowerCase().split(",").map((w) => w.trim()).filter((w) => w !== "");
  const now = parseDateValue(((ctx["date"] as { [k: string]: Value } | null | undefined)?.["now"]) ?? null);
  if (!now) return null;
  let best: Value = null;
  let bestAt = Infinity;
  for (const item of items) {
    if (item === null || typeof item !== "object" || Array.isArray(item) || item instanceof Date) continue;
    if (Object.values(item).some((v) => typeof v === "string" && words.some((w) => v.toLowerCase().includes(w)))) continue;
    const when = Object.prototype.hasOwnProperty.call(item, field) ? (item as { [k: string]: Value })[field] : null;
    let at: Date | null = null;
    let allDay = false;
    if (typeof when === "string") {
      const plain = /^(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2})?))?$/.exec(when.trim());
      if (plain) {
        const clock = `${plain[1]}T${plain[2] ?? "00:00"}Z`;
        at = isRealClock(clock) ? instantOf(clock, ctxTimeZone(ctx)) : null;
        allDay = plain[2] === undefined;
      } else if (/^\d{4}-\d{2}-\d{2}T/.test(when.trim())) at = parseDateValue(when.trim());
    } else at = parseDateValue(when);
    if (!at || at.getTime() >= bestAt) continue;
    const days = allDay ? daysUntilValue(when, ctx) : null;
    if (allDay ? typeof days === "number" && days >= 0 : at.getTime() >= now.getTime()) {
      best = item;
      bestAt = at.getTime();
    }
  }
  return best;
}

/** Functions with an optional last argument. `min` and `max` take two numbers or one list, `sum` one list or up to 12 values. */
const EXTRA_ARGS: { [name: string]: number } = { dateFormat: 1, upcoming: 1, min: 1, max: 1, count: 1, sum: 11 };

/** The numbers of a list, or null when it is empty or holds anything else. */
function listNumbers(list: Value): number[] | null {
  if (!Array.isArray(list) || list.length === 0) return null;
  const numbers = list.map(numberIn);
  return numbers.every((item) => item !== null) ? numbers as number[] : null;
}

/** A number, also one that arrives as text, such as "1,234.50". */
function numberIn(value: Value): number | null {
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  const text = typeof value === "string" ? value.trim().replaceAll(",", "") : "";
  return /^[+-]?\d{1,15}(\.\d+)?$/.test(text) ? Number(text) : null;
}

/** How many items of a plain list pass a comparison: count(web.finishes, "<=", 3). */
function countWhere(list: Value[], sign: string, value: Value): number | null {
  const right = numberIn(value);
  if (!["==", "!=", "<", "<=", ">", ">="].includes(sign)) return null;
  return list.filter((item) => {
    const left = numberIn(item);
    if (left === null || right === null) return (sign === "==" && item === value) || (sign === "!=" && item !== value);
    return sign === "==" ? left === right : sign === "!=" ? left !== right : sign === "<" ? left < right : sign === "<=" ? left <= right : sign === ">" ? left > right : left >= right;
  }).length;
}

export const FUNCTION_ARITY: { [name: string]: number } = {
  format: 2, pad: 2, round: 1, floor: 1, ceil: 1, min: 1, max: 1, abs: 1,
  num: 1, upper: 1, lower: 1, len: 1, reverse: 1, sum: 1, count: 2, dateFormat: 2, daysUntil: 1, minutesUntil: 1, plural: 3,
  upcoming: 2,
};

function callFunction(name: string, args: Value[], ctx: Ctx): Value {
  const arity = FUNCTION_ARITY[name];
  if (arity === undefined || args.length < arity || args.length > arity + (EXTRA_ARGS[name] ?? 0)) return null;
  const num = (v: Value): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);
  const str = (v: Value): string | null => (typeof v === "string" ? v : null);
  switch (name) {
    case "format": {
      const n = num(args[0]); const p = str(args[1]);
      return n === null || p === null ? null : formatWithPattern(n, p);
    }
    case "pad": {
      const n = num(args[0]); const w = num(args[1]);
      return n === null || w === null ? null : padNumber(n, w);
    }
    case "round": { const n = num(args[0]); return n === null ? null : roundHalfAway(n); }
    case "floor": { const n = num(args[0]); return n === null ? null : Math.floor(n); }
    case "ceil": { const n = num(args[0]); return n === null ? null : Math.ceil(n); }
    case "min": {
      if (args.length === 1) return listNumbers(args[0])?.reduce((a, b) => Math.min(a, b)) ?? null;
      const a = num(args[0]); const b = num(args[1]);
      return a === null || b === null ? null : Math.min(a, b);
    }
    case "max": {
      if (args.length === 1) return listNumbers(args[0])?.reduce((a, b) => Math.max(a, b)) ?? null;
      const a = num(args[0]); const b = num(args[1]);
      return a === null || b === null ? null : Math.max(a, b);
    }
    case "abs": { const n = num(args[0]); return n === null ? null : Math.abs(n); }
    // A number that arrives as text, such as "1,234.50" or an hour from dateFormat.
    case "num": {
      const text = str(args[0])?.trim().replaceAll(",", "");
      return text !== undefined && /^[+-]?\d{1,15}(\.\d+)?$/.test(text) ? Number(text) : num(args[0]);
    }
    case "upper": { const s = str(args[0]); return s === null ? null : s.toUpperCase(); }
    case "lower": { const s = str(args[0]); return s === null ? null : s.toLowerCase(); }
    case "len": {
      const v = args[0];
      if (typeof v === "string" || Array.isArray(v)) return v.length;
      return null;
    }
    case "reverse": return Array.isArray(args[0]) ? [...args[0]].reverse() : null;
    case "sum": {
      // A counter nobody has tapped yet is null and adds nothing.
      if (args.length > 1) {
        const numbers = args.map((value) => value === null ? 0 : numberIn(value));
        return numbers.every((n) => n !== null) ? (numbers as number[]).reduce((total, n) => total + n, 0) : null;
      }
      return listNumbers(args[0])?.reduce((total, n) => total + n, 0) ?? null;
    }
    case "count": {
      const arr = args[0]; const field = str(args[1]);
      if (!Array.isArray(arr) || field === null) return null;
      if (args.length === 3) return countWhere(arr, field, args[2]);
      let total = 0;
      for (const item of arr) {
        if (item !== null && typeof item === "object" && !Array.isArray(item) && !(item instanceof Date)) {
          const present = Object.prototype.hasOwnProperty.call(item, field);
          if (present && isTruthy((item as { [k: string]: Value })[field] ?? null)) total++;
        }
      }
      return total;
    }
    case "dateFormat": {
      const p = str(args[1]);
      if (p === null) return null;
      // Without a zone the text is already the user's clock, as Swift parseISODate reads it.
      const plain = typeof args[0] === "string" ? /^(\d{4}-\d{2}-\d{2})(?:[T ](\d{2}:\d{2}(?::\d{2})?))?$/.exec(args[0].trim()) : null;
      const clock = plain ? `${plain[1]}T${plain[2] ?? "00:00"}Z` : null;
      // Feb 30 and 24:00 are no date on the phone either.
      if (clock && !isRealClock(clock)) return null;
      if (args.length === 2) {
        if (clock) return dateFormatValue(clock, p, "UTC");
        return dateFormatValue(args[0], p, ctxTimeZone(ctx));
      }
      const zone = str(args[2]);
      return zone === null || !isZoneName(zone) ? null : dateFormatValue(clock ? instantOf(clock, ctxTimeZone(ctx)) : args[0], p, zone);
    }
    case "daysUntil": return daysUntilValue(args[0], ctx);
    case "minutesUntil": return minutesUntilValue(args[0], ctx);
    case "upcoming": return upcomingValue(args[0], str(args[1]), args.length > 2 ? str(args[2]) : "", ctx);
    case "plural": {
      const n = num(args[0]); const s = str(args[1]); const p = str(args[2]);
      if (n === null || s === null || p === null) return null;
      return n === 1 ? s : p;
    }
    default: return null;
  }
}

class StepLimit extends Error {}

type EvalState = { steps: number };

function evalNode(node: ExprNode, ctx: Ctx, state: EvalState): Value {
  state.steps++;
  if (state.steps > MAX_EXPR_STEPS) throw new StepLimit();
  switch (node.kind) {
    case "literal":
      return typeof node.value === "number" ? finiteOrNull(node.value) : node.value;
    case "ident": {
      if (!Object.prototype.hasOwnProperty.call(ctx, node.name)) return null;
      const v = ctx[node.name];
      return v === undefined ? null : v;
    }
    case "member": {
      const obj = evalNode(node.object, ctx, state);
      if (obj === null || typeof obj !== "object" || Array.isArray(obj) || obj instanceof Date) return null;
      if (!Object.prototype.hasOwnProperty.call(obj, node.field)) return null;
      const v = (obj as { [k: string]: Value })[node.field];
      return v === undefined ? null : v;
    }
    case "index": {
      const obj = evalNode(node.object, ctx, state);
      const idx = evalNode(node.index, ctx, state);
      if (!Array.isArray(obj)) return null;
      if (typeof idx !== "number" || !Number.isInteger(idx) || idx < 0 || idx >= obj.length) return null;
      return obj[idx];
    }
    case "call": {
      const args = node.args.map((a) => evalNode(a, ctx, state));
      return callFunction(node.name, args, ctx);
    }
    case "unary": {
      const v = evalNode(node.arg, ctx, state);
      if (node.op === "!") return !isTruthy(v);
      return typeof v === "number" && Number.isFinite(v) ? finiteOrNull(-v) : null;
    }
    case "ternary": {
      const cond = evalNode(node.cond, ctx, state);
      return evalNode(isTruthy(cond) ? node.then : node.otherwise, ctx, state);
    }
    case "binary": {
      if (node.op === "&&") {
        const left = evalNode(node.left, ctx, state);
        if (!isTruthy(left)) return false;
        return isTruthy(evalNode(node.right, ctx, state));
      }
      if (node.op === "||") {
        const left = evalNode(node.left, ctx, state);
        if (isTruthy(left)) return true;
        return isTruthy(evalNode(node.right, ctx, state));
      }
      const left = evalNode(node.left, ctx, state);
      const right = evalNode(node.right, ctx, state);
      return applyBinary(node.op, left, right);
    }
  }
}

function applyBinary(op: string, left: Value, right: Value): Value {
  if (op === "==") return deepEqual(left, right);
  if (op === "!=") return !deepEqual(left, right);
  if (op === "<" || op === "<=" || op === ">" || op === ">=") {
    let cmp: number | null = null;
    if (typeof left === "number" && typeof right === "number" && Number.isFinite(left) && Number.isFinite(right)) {
      cmp = left < right ? -1 : left > right ? 1 : 0;
    } else if (typeof left === "string" && typeof right === "string") {
      cmp = left < right ? -1 : left > right ? 1 : 0;
    }
    if (cmp === null) return false;
    if (op === "<") return cmp < 0;
    if (op === "<=") return cmp <= 0;
    if (op === ">") return cmp > 0;
    return cmp >= 0;
  }
  if (op === "+") {
    if (typeof left === "number" && typeof right === "number") return finiteOrNull(left + right);
    if (typeof left === "string" && typeof right === "string") return left + right;
    return null;
  }
  if (typeof left !== "number" || typeof right !== "number" || !Number.isFinite(left) || !Number.isFinite(right)) {
    return null;
  }
  if (op === "-") return finiteOrNull(left - right);
  if (op === "*") return finiteOrNull(left * right);
  if (op === "/") return right === 0 ? null : finiteOrNull(left / right);
  if (op === "%") return right === 0 ? null : finiteOrNull(left % right);
  return null;
}

export function evaluate(src: string, ctx: Ctx): Value {
  try {
    const tree = parseExpr(src);
    return evalNode(tree, ctx ?? {}, { steps: 0 });
  } catch {
    return null;
  }
}

export function valueToString(v: Value): string {
  if (v === null) return "";
  if (typeof v === "string") return v;
  if (typeof v === "number") {
    if (!Number.isFinite(v)) return "";
    return v === 0 ? "0" : String(v);
  }
  if (typeof v === "boolean") return v ? "true" : "false";
  return "";
}

export type Interpolation = { expr: string; start: number; unclosed: boolean };

export function extractInterpolations(template: string): Interpolation[] {
  const out: Interpolation[] = [];
  let i = 0;
  while (i < template.length) {
    const start = template.indexOf("{{", i);
    if (start < 0) break;
    let j = start + 2;
    let inString = false;
    let closed = false;
    while (j < template.length) {
      const c = template[j];
      if (inString) {
        if (c === "\\") { j += 2; continue; }
        if (c === '"') inString = false;
        j++;
        continue;
      }
      if (c === '"') { inString = true; j++; continue; }
      if (c === "}" && template[j + 1] === "}") { closed = true; break; }
      j++;
    }
    if (!closed) {
      out.push({ expr: template.slice(start + 2), start, unclosed: true });
      break;
    }
    out.push({ expr: template.slice(start + 2, j), start, unclosed: false });
    i = j + 2;
  }
  return out;
}

export function interpolate(template: string, ctx: Ctx): string {
  let out = "";
  let last = 0;
  for (const part of extractInterpolations(template)) {
    out += template.slice(last, part.start);
    if (part.unclosed) {
      out += template.slice(part.start);
      last = template.length;
      break;
    }
    const src = part.expr.trim();
    out += src.length === 0 ? "" : valueToString(evaluate(src, ctx));
    last = part.start + 2 + part.expr.length + 2;
  }
  out += template.slice(last);
  return out;
}

export type Scope = {
  data?: unknown;
  inForeach?: boolean;
  hasCountdown?: boolean;
  hasHealth?: boolean;
  webAliases?: string[] | null;
  hasCalendar?: boolean;
  hasReminders?: boolean;
  hasSun?: boolean;
  hasLocation?: boolean;
  hasContacts?: boolean;
  hasPhotos?: boolean;
  hasMotion?: boolean;
  hasFocus?: boolean;
  hasMusic?: boolean;
  hasHome?: boolean;
  feedAliases?: string[] | null;
  itemFields?: string[] | null;
  itemValue?: unknown;
};

export type StaticIssue = { code: string; message: string };

export const DATE_FIELDS = ["now", "year", "month", "day", "weekday", "hour", "minute", "monthName", "weekdayName", "dayOfYear", "isWeekend"];
export const COUNTDOWN_FIELDS = ["days", "hours", "minutes", "totalHours", "isPast", "targetLabel"];
export const WEATHER_FIELDS = ["temp", "high", "low", "condition", "symbol", "place", "hourly"];
export const HEALTH_FIELDS = [
  "steps", "distance", "sleepMinutes", "sleepAverageMinutes", "sleepLabel",
  "heartRate", "restingHeartRate", "hrv", "spo2", "respiratoryRate",
  "vo2Max", "activeEnergy", "basalEnergy", "exerciseMinutes", "standHours",
  "weight", "height", "flightsClimbed", "walkingSpeed", "stepLength",
  "bodyMassIndex", "latestWorkoutMinutesAgo", "latestWorkoutMinutes", "latestWorkoutEnergy", "latestWorkoutName", "deepSleepMinutes",
  "remSleepMinutes", "coreSleepMinutes", "awakeMinutes", "waterLiters",
  "mindfulMinutes", "moveGoal", "exerciseGoal", "standGoal", "week", "lastWeek",
];
/** What `health.week` and `health.lastWeek` hold: seven daily totals each, oldest first. */
export const HEALTH_WEEK_FIELDS = ["steps", "distance", "activeEnergy", "exerciseMinutes", "sleepMinutes", "workouts", "restingHeartRate", "hrv"];
export const CALENDAR_FIELDS = ["events", "upcoming", "next", "todayCount", "status", "hasAccess"];
export const REMINDERS_FIELDS = ["openCount", "dueTodayCount", "overdueCount", "dueToday", "overdue", "status", "hasAccess"];
export const SUN_FIELDS = ["sunrise", "sunset", "sunriseLabel", "sunsetLabel", "isDay", "progress", "sunsetInMinutes", "sunriseInMinutes", "dayLengthMinutes"];
export const LOCATION_FIELDS = ["latitude", "longitude", "place", "accuracyMeters", "speedMetersPerSecond", "altitudeMeters", "courseDegrees", "timestamp", "ageMinutes"];
export const CONTACTS_FIELDS = ["birthdays", "next", "status", "hasAccess"];
export const PHOTOS_FIELDS = ["assetID", "mode", "takenAt", "place"];
export const MOTION_FIELDS = ["steps", "floorsAscended", "floorsDescended", "distanceMeters", "activity", "isStationary"];
export const FOCUS_FIELDS = ["isOn", "status"];
export const MUSIC_FIELDS = ["items", "latest", "status"];
export const HOME_FIELDS = ["items", "lightsOn", "name", "status", "temperature"];
export const BATTERY_FIELDS = ["level", "isCharging", "state"];

function knownRoots(scope: Scope): string[] {
  const roots = ["date", "countdown", "sun", "weather", "health", "web", "calendar", "reminders", "location", "contacts", "photos", "motion", "focus", "music", "home", "feed", "battery", "data", "state"];
  if (scope.inForeach) roots.push("item", "index");
  return roots;
}

type ChainSegment = { type: "field"; field: string } | { type: "index"; node: ExprNode };

function flattenChain(node: ExprNode): { root: ExprNode; segments: ChainSegment[] } | null {
  const segments: ChainSegment[] = [];
  let cur = node;
  while (cur.kind === "member" || cur.kind === "index") {
    if (cur.kind === "member") segments.unshift({ type: "field", field: cur.field });
    else segments.unshift({ type: "index", node: cur.index });
    cur = cur.object;
  }
  return { root: cur, segments };
}

function checkChain(root: ExprNode, segments: ChainSegment[], scope: Scope, issues: StaticIssue[]): void {
  if (root.kind !== "ident") return;
  const name = root.name;
  const first = segments[0];
  if ((name === "item" || name === "index") && !scope.inForeach) {
    issues.push({ code: "item-outside-foreach", message: `"${name}" is only valid inside a foreach child.` });
    return;
  }
  if (!knownRoots(scope).includes(name)) {
    issues.push({ code: "expr-unknown-identifier", message: `Unknown identifier "${name}". Known: ${knownRoots(scope).join(", ")}.` });
    return;
  }
  if (name === "countdown" && scope.hasCountdown === false) {
    issues.push({
      code: "countdown-missing-binding",
      message: "countdown needs bindings.countdown.target. Add a countdown target or remove countdown expressions.",
    });
    return;
  }
  if (name === "health" && scope.hasHealth === false) {
    issues.push({
      code: "health-missing-binding",
      message: "health needs bindings.health.metrics. Add a health binding or remove health expressions.",
    });
    return;
  }
  if (name === "web" && scope.webAliases == null) {
    issues.push({
      code: "web-missing-binding",
      message: "web needs bindings.web.mappings. Add a web binding with mappings or remove web expressions.",
    });
    return;
  }
  if (name === "calendar" && scope.hasCalendar === false) {
    issues.push({
      code: "calendar-missing-binding",
      message: "calendar needs bindings.calendar. Add a calendar binding or remove calendar expressions.",
    });
    return;
  }
  if (name === "reminders" && scope.hasReminders === false) {
    issues.push({
      code: "reminders-missing-binding",
      message: "reminders needs bindings.reminders. Add a reminders binding or remove reminders expressions.",
    });
    return;
  }
  if (name === "sun" && scope.hasSun === false) {
    issues.push({
      code: "sun-missing-binding",
      message: "sun needs bindings.sun {lat, lon}. Add sun coordinates or remove sun expressions.",
    });
    return;
  }
  if (name === "location" && scope.hasLocation === false) {
    issues.push({
      code: "location-missing-binding",
      message: "location needs bindings.location. Add a location binding or remove location expressions.",
    });
    return;
  }
  if (name === "contacts" && scope.hasContacts === false) {
    issues.push({
      code: "contacts-missing-binding",
      message: "contacts needs bindings.contacts. Add a contacts binding or remove contacts expressions.",
    });
    return;
  }
  if (name === "photos" && scope.hasPhotos === false) {
    issues.push({
      code: "photos-missing-binding",
      message: "photos needs bindings.photos. Add a photos binding or remove photos expressions.",
    });
    return;
  }
  if (name === "motion" && scope.hasMotion === false) {
    issues.push({
      code: "motion-missing-binding",
      message: "motion needs bindings.motion. Add a motion binding or remove motion expressions.",
    });
    return;
  }
  if (name === "focus" && scope.hasFocus === false) {
    issues.push({
      code: "focus-missing-binding",
      message: "focus needs bindings.focus. Add a focus binding or remove focus expressions.",
    });
    return;
  }
  if (name === "music" && scope.hasMusic === false) {
    issues.push({
      code: "music-missing-binding",
      message: "music needs bindings.music.mode. Add a music binding or remove music expressions.",
    });
    return;
  }
  if (name === "home" && scope.hasHome === false) {
    issues.push({
      code: "home-missing-binding",
      message: "home needs bindings.home. Add a home binding or remove home expressions.",
    });
    return;
  }
  if (name === "feed" && scope.feedAliases == null) {
    issues.push({
      code: "feed-missing-binding",
      message: "feed needs bindings.feed.mappings. Add a feed binding with mappings or remove feed expressions.",
    });
    return;
  }
  if (name === "date" && first?.type === "field" && !DATE_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown date field "${first.field}". Known: ${DATE_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "countdown" && first?.type === "field" && !COUNTDOWN_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown countdown field "${first.field}". Known: ${COUNTDOWN_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "sun" && first?.type === "field" && !SUN_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown sun field "${first.field}". Known: ${SUN_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "weather" && first?.type === "field" && !WEATHER_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown weather field "${first.field}". Known: ${WEATHER_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "health" && first?.type === "field" && !HEALTH_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown health field "${first.field}". Known: ${HEALTH_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "web" && first?.type === "field" && scope.webAliases != null && !scope.webAliases.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown web field "${first.field}". Known: ${scope.webAliases.join(", ")}.` });
    return;
  }
  if (name === "calendar" && first?.type === "field" && !CALENDAR_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown calendar field "${first.field}". Known: ${CALENDAR_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "reminders" && first?.type === "field" && !REMINDERS_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown reminders field "${first.field}". Known: ${REMINDERS_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "location" && first?.type === "field" && !LOCATION_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown location field "${first.field}". Known: ${LOCATION_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "contacts" && first?.type === "field" && !CONTACTS_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown contacts field "${first.field}". Known: ${CONTACTS_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "photos" && first?.type === "field" && !PHOTOS_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown photos field "${first.field}". Known: ${PHOTOS_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "motion" && first?.type === "field" && !MOTION_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown motion field "${first.field}". Known: ${MOTION_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "focus" && first?.type === "field" && !FOCUS_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown focus field "${first.field}". Known: ${FOCUS_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "music" && first?.type === "field" && !MUSIC_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown music field "${first.field}". Known: ${MUSIC_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "home" && first?.type === "field" && !HOME_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown home field "${first.field}". Known: ${HOME_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "feed" && first?.type === "field" && scope.feedAliases != null && !scope.feedAliases.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown feed field "${first.field}". Known: ${scope.feedAliases.join(", ")}.` });
    return;
  }
  if (name === "battery" && first?.type === "field" && !BATTERY_FIELDS.includes(first.field)) {
    issues.push({ code: "expr-unknown-field", message: `Unknown battery field "${first.field}". Known: ${BATTERY_FIELDS.join(", ")}.` });
    return;
  }
  if (name === "item" && scope.inForeach && first?.type === "field" && scope.itemFields != null) {
    if (!scope.itemFields.includes(first.field)) {
      issues.push({ code: "expr-unknown-field", message: `Unknown item field "${first.field}". Known: ${scope.itemFields.join(", ") || "none"}.` });
    }
    return;
  }
  if (name === "index" && first?.type === "field") {
    issues.push({ code: "expr-unknown-field", message: `index is a number and has no field "${first.field}".` });
    return;
  }
  if (name === "state") {
    // Design-defined keys: any field is allowed, with no unknown-key errors.
    return;
  }
  if (name === "data" && scope.data !== undefined) {
    checkDataChain(segments, scope.data, issues);
  }
}

function checkDataChain(segments: ChainSegment[], data: unknown, issues: StaticIssue[]): void {
  let cur: unknown = data;
  for (const seg of segments) {
    if (cur === null || cur === undefined) return;
    if (seg.type === "field") {
      if (Array.isArray(cur)) {
        const firstItem = cur.find((v) => v !== null && typeof v === "object" && !Array.isArray(v));
        if (firstItem === undefined) return;
        const keys = new Set<string>();
        for (const v of cur) {
          if (v !== null && typeof v === "object" && !Array.isArray(v)) {
            for (const k of Object.keys(v)) keys.add(k);
          }
        }
        if (!keys.has(seg.field)) {
          issues.push({ code: "expr-unknown-data-key", message: `Unknown data field "${seg.field}". Known: ${[...keys].sort().join(", ") || "none"}.` });
          return;
        }
        cur = firstItem;
        continue;
      }
      if (typeof cur !== "object") {
        issues.push({ code: "expr-unknown-field", message: `Value before "${seg.field}" is not an object.` });
        return;
      }
      const obj = cur as { [k: string]: unknown };
      if (!Object.prototype.hasOwnProperty.call(obj, seg.field)) {
        issues.push({ code: "expr-unknown-data-key", message: `Unknown data key "${seg.field}". Known: ${Object.keys(obj).sort().join(", ") || "none"}.` });
        return;
      }
      cur = obj[seg.field];
    } else {
      if (seg.node.kind !== "literal" || typeof seg.node.value !== "number") return;
      const idx = seg.node.value;
      if (!Array.isArray(cur)) {
        issues.push({ code: "expr-unknown-field", message: "Indexing a value that is not an array." });
        return;
      }
      if (!Number.isInteger(idx) || idx < 0 || idx >= cur.length) {
        issues.push({ code: "expr-unknown-data-key", message: `Data index ${idx} is out of range for an array of ${cur.length} items.` });
        return;
      }
      cur = cur[idx];
    }
  }
}

function walkStatic(node: ExprNode, scope: Scope, issues: StaticIssue[]): void {
  switch (node.kind) {
    case "literal": return;
    case "ident": {
      const name = node.name;
      if ((name === "item" || name === "index") && !scope.inForeach) {
        issues.push({ code: "item-outside-foreach", message: `"${name}" is only valid inside a foreach child.` });
        return;
      }
      if (name === "countdown" && scope.hasCountdown === false) {
        issues.push({ code: "countdown-missing-binding", message: "countdown needs bindings.countdown.target. Add a countdown target or remove countdown expressions." });
        return;
      }
      if (name === "health" && scope.hasHealth === false) {
        issues.push({ code: "health-missing-binding", message: "health needs bindings.health.metrics. Add a health binding or remove health expressions." });
        return;
      }
      if (name === "web" && scope.webAliases == null) {
        issues.push({ code: "web-missing-binding", message: "web needs bindings.web.mappings. Add a web binding with mappings or remove web expressions." });
        return;
      }
      if (name === "calendar" && scope.hasCalendar === false) {
        issues.push({ code: "calendar-missing-binding", message: "calendar needs bindings.calendar. Add a calendar binding or remove calendar expressions." });
        return;
      }
      if (name === "reminders" && scope.hasReminders === false) {
        issues.push({ code: "reminders-missing-binding", message: "reminders needs bindings.reminders. Add a reminders binding or remove reminders expressions." });
        return;
      }
      if (name === "sun" && scope.hasSun === false) {
        issues.push({ code: "sun-missing-binding", message: "sun needs bindings.sun {lat, lon}. Add sun coordinates or remove sun expressions." });
        return;
      }
      if (name === "location" && scope.hasLocation === false) {
        issues.push({ code: "location-missing-binding", message: "location needs bindings.location. Add a location binding or remove location expressions." });
        return;
      }
      if (name === "contacts" && scope.hasContacts === false) {
        issues.push({ code: "contacts-missing-binding", message: "contacts needs bindings.contacts. Add a contacts binding or remove contacts expressions." });
        return;
      }
      if (name === "photos" && scope.hasPhotos === false) {
        issues.push({ code: "photos-missing-binding", message: "photos needs bindings.photos. Add a photos binding or remove photos expressions." });
        return;
      }
      if (name === "motion" && scope.hasMotion === false) {
        issues.push({ code: "motion-missing-binding", message: "motion needs bindings.motion. Add a motion binding or remove motion expressions." });
        return;
      }
      if (name === "focus" && scope.hasFocus === false) {
        issues.push({ code: "focus-missing-binding", message: "focus needs bindings.focus. Add a focus binding or remove focus expressions." });
        return;
      }
      if (name === "music" && scope.hasMusic === false) {
        issues.push({ code: "music-missing-binding", message: "music needs bindings.music.mode. Add a music binding or remove music expressions." });
        return;
      }
      if (name === "home" && scope.hasHome === false) {
        issues.push({ code: "home-missing-binding", message: "home needs bindings.home. Add a home binding or remove home expressions." });
        return;
      }
      if (name === "feed" && scope.feedAliases == null) {
        issues.push({ code: "feed-missing-binding", message: "feed needs bindings.feed.mappings. Add a feed binding with mappings or remove feed expressions." });
        return;
      }
      if (!knownRoots(scope).includes(name)) {
        issues.push({ code: "expr-unknown-identifier", message: `Unknown identifier "${name}". Known: ${knownRoots(scope).join(", ")}.` });
      }
      return;
    }
    case "member":
    case "index": {
      const flat = flattenChain(node);
      if (flat) {
        checkChain(flat.root, flat.segments, scope, issues);
        if (flat.root.kind !== "ident") walkStatic(flat.root, scope, issues);
        for (const seg of flat.segments) {
          if (seg.type === "index") walkStatic(seg.node, scope, issues);
        }
        return;
      }
      walkStatic(node.object, scope, issues);
      return;
    }
    case "call": {
      const arity = FUNCTION_ARITY[node.name];
      if (arity === undefined) {
        issues.push({ code: "expr-unknown-function", message: `Unknown function "${node.name}". Known: ${Object.keys(FUNCTION_ARITY).join(", ")}.` });
      } else if (node.args.length < arity || node.args.length > arity + (EXTRA_ARGS[node.name] ?? 0)) {
        issues.push({ code: "expr-arity", message: `${node.name} takes ${arity} argument${arity === 1 ? "" : "s"}, got ${node.args.length}.` });
      }
      if (node.name === "format" && node.args.length === 2) {
        const p = node.args[1];
        if (p.kind === "literal" && typeof p.value === "string" && !FORMAT_PATTERNS.includes(p.value as (typeof FORMAT_PATTERNS)[number])) {
          issues.push({ code: "expr-bad-pattern", message: `Unknown format pattern "${p.value}". Known: ${FORMAT_PATTERNS.map((x) => `"${x}"`).join(", ")}.` });
        }
      }
      if (node.name === "dateFormat" && node.args.length >= 2) {
        const zone = node.args[2];
        if (zone?.kind === "literal" && !(typeof zone.value === "string" && isZoneName(zone.value))) {
          issues.push({ code: "expr-bad-pattern", message: `Unknown time zone "${String(zone.value)}". Use a city name such as "Asia/Tokyo" or "America/New_York".` });
        }
        const p = node.args[1];
        if (p.kind === "literal" && typeof p.value === "string" && !isValidDateFormatPattern(p.value)) {
          issues.push({ code: "expr-bad-pattern", message: `Unknown date pattern "${p.value}". Use tokens EEE, MMM, MMMM, d, HH, mm, h, a.` });
        }
      }
      for (const arg of node.args) walkStatic(arg, scope, issues);
      return;
    }
    case "unary": walkStatic(node.arg, scope, issues); return;
    case "binary": walkStatic(node.left, scope, issues); walkStatic(node.right, scope, issues); return;
    case "ternary":
      walkStatic(node.cond, scope, issues);
      walkStatic(node.then, scope, issues);
      walkStatic(node.otherwise, scope, issues);
      return;
  }
}

export function staticCheckDetailed(src: string, scope: Scope): StaticIssue[] {
  if (src.length > MAX_EXPR_LENGTH) {
    return [{ code: "expr-too-long", message: `Expression is ${src.length} characters. The limit is ${MAX_EXPR_LENGTH}.` }];
  }
  let tree: ExprNode;
  try {
    tree = parseExpr(src);
  } catch (e) {
    const err = e as ExprError;
    const pos = typeof err.pos === "number" ? err.pos : 0;
    return [{ code: "expr-syntax", message: `Syntax error at position ${pos}: ${err.message}` }];
  }
  const issues: StaticIssue[] = [];
  walkStatic(tree, scope ?? {}, issues);
  return issues;
}

export function staticCheck(src: string, scope: Scope): string[] {
  return staticCheckDetailed(src, scope).map((i) => i.message);
}
