// Best-effort JSON parser for streaming model output.
//
// A model writes a whole design as one JSON object. While it streams we
// want to render something, so this parser closes open strings, arrays,
// and objects, and drops a trailing incomplete key or value. It never
// throws. It returns undefined when no object can be recovered.

type Scan = {
  inString: boolean;
  stringStart: number;
  escaped: boolean;
  stack: string[];
};

function scan(s: string): Scan {
  let inString = false;
  let stringStart = -1;
  let escaped = false;
  const stack: string[] = [];
  for (let i = 0; i < s.length; i++) {
    const ch = s[i];
    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (ch === "\\") {
        escaped = true;
      } else if (ch === '"') {
        inString = false;
      }
      continue;
    }
    if (ch === '"') {
      inString = true;
      stringStart = i;
    } else if (ch === "{" || ch === "[") {
      stack.push(ch);
    } else if (ch === "}" || ch === "]") {
      const open = ch === "}" ? "{" : "[";
      if (stack.length > 0 && stack[stack.length - 1] === open) stack.pop();
    }
  }
  return { inString, stringStart, escaped, stack };
}

function closers(stack: string[]): string {
  let out = "";
  for (let i = stack.length - 1; i >= 0; i--) {
    out += stack[i] === "{" ? "}" : "]";
  }
  return out;
}

function trimSeparators(s: string): string {
  return s.replace(/[\s,]+$/, "");
}

function repair(s: string): string {
  let text = trimSeparators(s);
  let st = scan(text);
  if (st.inString) {
    if (st.escaped) text = text.slice(0, -1);
    text += '"';
  }
  // Drop a trailing partial literal or number after a colon.
  text = text.replace(/:\s*(?:t|tr|tru|f|fa|fal|fals|n|nu|nul|-|-?\d+\.|-?\d+[eE][+-]?)$/, "");
  // Drop a trailing colon with no value, then a key with no colon.
  text = trimSeparators(text.replace(/:\s*$/, ""));
  text = text.replace(/([\[{,])\s*"(?:[^"\\]|\\.)*"\s*$/, "$1");
  text = trimSeparators(text);
  st = scan(text);
  return text + closers(st.stack);
}

function dropLast(s: string): string {
  const st = scan(s);
  if (st.inString && st.stringStart >= 0) return s.slice(0, st.stringStart);
  return s.slice(0, -1);
}

export function parsePartialJson(text: string): unknown | undefined {
  if (typeof text !== "string") return undefined;
  const start = text.indexOf("{");
  if (start < 0) return undefined;

  let body = text.slice(start);
  const limit = Math.min(body.length + 2, 2000);
  for (let attempt = 0; attempt < limit; attempt++) {
    const candidate = repair(body);
    try {
      const value: unknown = JSON.parse(candidate);
      if (value !== null && typeof value === "object" && !Array.isArray(value)) return value;
    } catch {
      // Try a shorter prefix.
    }
    if (body.length === 0) return undefined;
    body = dropLast(body);
    if (body.trim().length === 0) return undefined;
  }
  return undefined;
}
