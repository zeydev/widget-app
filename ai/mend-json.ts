// Fixes a finished reply that has one bracket too many, too few, or of the
// wrong kind. Ember does this in about 1 of 15 long replies. Redrawing the whole
// design for it cost 20 seconds. Node and Deno.

const CLOSERS = "}]";

/**
 * The reply with one closing bracket removed, added or swapped so that it
 * parses, or undefined. Several places can parse, so `faults` picks the design
 * with the fewest checker errors. Equal ones go to the last place, which is
 * next to where the reply stopped being JSON.
 * ponytail: one edit only. Two wrong brackets still cost a redraw.
 */
export function mendBrackets(text: string, faults: (value: unknown) => number): unknown | undefined {
  const start = text.indexOf("{");
  const source = start < 0 ? "" : text.slice(start).replace(/\s*(?:```)?\s*$/, "");
  // A reply that was cut off is not a bracket slip. It has content missing.
  if (!source.endsWith("}")) return undefined;

  const places: number[] = [];
  let inString = false;
  for (let i = 0; i < source.length; i++) {
    const ch = source[i];
    if (inString) {
      if (ch === "\\") i++;
      else if (ch === '"') inString = false;
    } else if (ch === '"') inString = true;
    else if (CLOSERS.includes(ch)) places.push(i);
  }

  let best: { value: unknown; faults: number } | undefined;
  for (const at of places.reverse()) {
    const [before, closer, after] = [source.slice(0, at), source[at], source.slice(at + 1)];
    const other = closer === "}" ? "]" : "}";
    for (const middle of ["", other, closer + closer, closer + other, other + closer]) {
      let value: unknown;
      try {
        value = JSON.parse(before + middle + after);
      } catch {
        continue;
      }
      const count = faults(value);
      if (best === undefined || count < best.faults) best = { value, faults: count };
      if (count === 0) return value;
    }
  }
  return best?.value;
}
