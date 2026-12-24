// Turns HTML pages and RSS/Atom feeds into plain data, with no model and no
// DOM. Pages are hostile input: one linear pass, no backtracking patterns.

const BLOCK = new Set("address article aside blockquote br button caption dd details div dl dt fieldset figcaption figure footer form h1 h2 h3 h4 h5 h6 header hr li main nav ol option p pre section summary table tbody td tfoot th thead tr ul".split(" "));
const SKIP = new Set(["script", "style", "noscript", "template", "svg", "head"]);
const NAMED: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", ndash: "-", mdash: "-", minus: "-", hellip: "...", euro: "\u20ac", pound: "\u00a3", yen: "\u00a5", deg: "\u00b0", copy: "\u00a9", middot: "\u00b7", rsquo: "'", lsquo: "'", ldquo: '"', rdquo: '"' };

export function decodeEntities(text: string): string {
  return text.replace(/&(#x[0-9a-f]{1,6}|#\d{1,7}|[a-z]{2,8});/gi, (all, name: string) => {
    if (name[0] !== "#") return NAMED[name.toLowerCase()] ?? all;
    const code = /^#x/i.test(name) ? parseInt(name.slice(2), 16) : parseInt(name.slice(1), 10);
    return code > 0 && code <= 0x10ffff && !(code >= 0xd800 && code <= 0xdfff) ? String.fromCodePoint(code) : "";
  });
}

const squash = (text: string): string => decodeEntities(text).replace(/\s+/g, " ").trim();

export type Page = {
  title: string;
  /** Visible text on one line. " | " marks where a block ends. */
  text: string;
  tables: string[][][];
  /** RSS or Atom links the page advertises. */
  feeds: string[];
};

export function parsePage(html: string, baseUrl: string): Page {
  const lower = html.toLowerCase();
  const out: string[] = [];
  const tables: string[][][] = [];
  const open: { rows: string[][]; cell: string[] | undefined }[] = [];
  const feeds: string[] = [];
  let title = "";
  const add = (text: string): void => {
    out.push(text);
    open[open.length - 1]?.cell?.push(text);
  };

  // Cells may be left unclosed, so a cell ends at the next cell, row or table end.
  const endCell = (): void => {
    const table = open[open.length - 1];
    const row = table?.rows[table.rows.length - 1];
    if (table?.cell && row) row[row.length - 1] = squash(table.cell.join(""));
    if (table) table.cell = undefined;
  };

  let at = 0;
  while (at < html.length) {
    const lt = html.indexOf("<", at);
    if (lt < 0) {
      add(html.slice(at));
      break;
    }
    if (lt > at) add(html.slice(at, lt));
    if (lower.startsWith("<!--", lt)) {
      const end = lower.indexOf("-->", lt + 4);
      if (end < 0) break;
      at = end + 3;
      continue;
    }
    const gt = html.indexOf(">", lt);
    if (gt < 0) break;
    const tag = html.slice(lt + 1, gt);
    const name = /^\/?\s*([a-z][a-z0-9]*)/i.exec(tag)?.[1].toLowerCase();
    at = gt + 1;
    if (name === undefined) {
      if (!/^[!?/]/.test(tag)) {
        add("<");
        at = lt + 1;
      }
      continue;
    }
    const closing = tag[0] === "/";
    if (!closing && SKIP.has(name) && !tag.endsWith("/")) {
      const end = lower.indexOf(`</${name}`, at);
      if (end < 0 && name !== "head") break;
      if (name === "head") {
        const stop = end < 0 ? Math.max(at, lower.indexOf("<body", at)) : end;
        const head = html.slice(at, stop);
        const from = head.toLowerCase().indexOf("<title");
        const to = head.toLowerCase().indexOf("</title", from);
        if (from >= 0 && to > from) title = squash(head.slice(head.indexOf(">", from) + 1, to));
        for (const link of head.split(/<link\b/i).slice(1)) {
          const attrs = link.slice(0, Math.min(2000, link.indexOf(">")));
          const href = /href\s*=\s*["']([^"']+)["']/i.exec(attrs)?.[1];
          if (href && /application\/(rss|atom)\+xml/i.test(attrs)) {
            try {
              feeds.push(new URL(decodeEntities(href), baseUrl).toString());
            } catch {
              // A broken feed link is not worth failing the page.
            }
          }
        }
        at = stop;
        if (end < 0) continue;
      } else {
        at = end;
      }
      const close = html.indexOf(">", at);
      if (close < 0) break;
      at = close + 1;
      continue;
    }
    const table = open[open.length - 1];
    if (name === "table") {
      if (!closing) open.push({ rows: [], cell: undefined });
      else if (table) {
        endCell();
        open.pop();
        tables.push(table.rows.filter((row) => row.length > 0));
      }
    } else if (table && name === "tr" && !closing) {
      endCell();
      table.rows.push([]);
    } else if (table && (name === "td" || name === "th")) {
      const row = table.rows[table.rows.length - 1];
      endCell();
      if (!closing && row) {
        row.push("");
        table.cell = [];
      }
    }
    if (BLOCK.has(name)) add(name === "td" || name === "th" || open[open.length - 1]?.cell ? " " : "\u0001");
    if (BLOCK.has(name) && (name === "td" || name === "th" || name === "tr")) out.push("\u0001");
  }
  const text = squash(out.join("")).split("\u0001").map((part) => part.trim()).filter((part) => part.length > 0).join(" | ");
  return { title, text, tables: tables.filter((rows) => rows.length > 1), feeds };
}

/** "$1,234.50" or "1.234,50 EUR" to a number. */
export function parseNumber(text: string): number | undefined {
  const token = /[-+]?\d[\d.,]*/.exec(text.replace(/\u2212/g, "-").replace(/([-+])\s*[$\u20ac\u00a3\u00a5]\s*/g, "$1"))?.[0].replace(/[.,]+$/, "");
  if (token === undefined) return undefined;
  const comma = token.lastIndexOf(",");
  const dot = token.lastIndexOf(".");
  let clean: string;
  if (comma >= 0 && dot >= 0) clean = comma > dot ? token.replace(/\./g, "").replace(",", ".") : token.replace(/,/g, "");
  else if (comma >= 0) clean = /^[-+]?\d{1,3}(,\d{3})+$/.test(token) ? token.replace(/,/g, "") : token.replace(",", ".");
  else clean = token.split(".").length > 2 ? token.replace(/\./g, "") : token;
  const value = Number(clean);
  return Number.isFinite(value) ? value : undefined;
}

export type Field = { name: string; before: string; after?: string; type?: "number" | "text" };

/** Reads named values by the text around them. Throws when one is not there. */
export function extractFields(text: string, fields: Field[]): Record<string, string | number> {
  const out: Record<string, string | number> = {};
  for (const field of fields) {
    const before = squash(field.before);
    const start = before.length > 0 ? text.indexOf(before) : -1;
    if (start < 0) throw new Error(`"${before.slice(0, 80)}" is not in the page text, so ${field.name} could not be read.`);
    let rest = text.slice(start + before.length, start + before.length + 400).replace(/^[\s|:]+/, "");
    const after = squash(field.after ?? "");
    if (after.length > 0) {
      const end = rest.indexOf(after);
      if (end < 0) throw new Error(`"${after.slice(0, 80)}" does not follow ${field.name} in the page text.`);
      rest = rest.slice(0, end);
    } else {
      rest = rest.split(" | ")[0];
    }
    rest = rest.replace(/[\s|]+$/, "");
    if (field.type === "number") {
      const value = parseNumber(rest);
      if (value === undefined) throw new Error(`${field.name} is not a number: "${rest.slice(0, 60)}".`);
      out[field.name] = value;
    } else {
      if (rest.length === 0) throw new Error(`${field.name} is empty.`);
      out[field.name] = rest.slice(0, 300);
      // "$3.3592" stays as text to show, and its number comes along to count with.
      const number = /\p{Sc}/u.test(rest) ? parseNumber(rest.replace(/\p{Sc}/gu, "")) : undefined;
      if (number !== undefined) out[`${field.name}_number`] = number;
    }
  }
  return out;
}

export const keyName = (text: string): string => {
  const key = text.trim().replace(/[^A-Za-z0-9_]+/g, "_").replace(/^_+|_+$/g, "").slice(0, 40);
  return /^[A-Za-z_]/.test(key) ? key : `_${key}`;
};

/** Rows of the first table whose header has every wanted column. */
export function extractRows(tables: string[][][], columns: string[], limit: number): Record<string, string | number>[] {
  const norm = (text: string): string => text.toLowerCase().replace(/\[[^\]]*\]/g, "").trim();
  for (const table of tables) {
    for (let h = 0; h < Math.min(3, table.length - 1); h++) {
      const header = table[h].map(norm);
      const at = columns.map((column) => header.indexOf(norm(column)));
      if (at.some((i) => i < 0)) continue;
      return table.slice(h + 1)
        // A tied player has no rank of its own, so one empty cell keeps the row.
        .filter((row) => at.length === 1 ? (row[at[0]] ?? "").length > 0 : at.filter((i) => (row[i] ?? "").length === 0).length <= 1)
        .slice(0, limit)
        .map((row) => Object.fromEntries(columns.flatMap((column, i) => {
          const cell = row[at[i]] ?? "";
          // "₹11,560 (+20)" stays as text to show, and its number comes along for a chart.
          const [, plain, extra] = /^([-+\u2212\p{Sc}\d][-+\u2212\p{Sc}\d.,\s]*%?)(\s*\([^()]*\))?$/u.exec(cell) ?? [];
          const number = plain === undefined ? undefined : parseNumber(plain.replace(/\p{Sc}/gu, ""));
          if (number !== undefined && extra !== undefined) return [[keyName(column), cell.slice(0, 200)], [`${keyName(column)}_number`, number]];
          return [[keyName(column), number ?? cell.slice(0, 200)]];
        })));
    }
  }
  throw new Error(`No table has the columns ${columns.join(", ")}.`);
}

export const isFeed = (contentType: string, text: string): boolean =>
  /(rss|atom)\+xml/i.test(contentType) || /<(rss|feed|rdf:RDF)\b/i.test(text.slice(0, 1000));

export function parseFeed(xml: string, limit: number): { title: string; items: { title: string; link: string; published: string }[] } {
  const inner = (block: string, tag: string): string => {
    const start = block.search(new RegExp(`<${tag}[\\s>]`, "i"));
    if (start < 0) return "";
    const from = block.indexOf(">", start) + 1;
    const to = block.indexOf(`</${tag}`, from);
    if (to < 0) return "";
    // Feeds often escape HTML inside the title, so strip tags after decoding.
    return squash(decodeEntities(block.slice(from, to).replace("<![CDATA[", "").replace("]]>", "")).replace(/<[^<>]*>/g, ""));
  };
  const tag = /<item[\s>]/i.test(xml) ? "item" : "entry";
  const blocks = xml.split(new RegExp(`<${tag}(?=[\\s>])`, "i"));
  const items = blocks.slice(1, limit + 1).map((full) => {
    const block = full.slice(0, 50_000);
    const date = inner(block, "pubDate") || inner(block, "published") || inner(block, "updated") || inner(block, "dc:date");
    const time = Date.parse(date);
    return {
      title: inner(block, "title").slice(0, 300),
      link: inner(block, "link") || decodeEntities(/<link[^>]*href=["']([^"']+)["']/i.exec(block)?.[1] ?? ""),
      published: Number.isNaN(time) ? "" : new Date(time).toISOString(),
    };
  }).filter((item) => item.title.length > 0);
  if (items.length === 0) throw new Error("The feed has no items.");
  return { title: inner(blocks[0], "title"), items };
}
