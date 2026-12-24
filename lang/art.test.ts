import assert from "node:assert/strict";
import { test } from "node:test";
import { readdirSync, readFileSync } from "node:fs";
import { artHtml, checkArt } from "./art.ts";
import { check } from "./checker.ts";
import { renderWidget } from "./render.ts";

const wrap = (inner: string) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 170 170">${inner}</svg>`;

test("the exemplar drawings keep the rules", () => {
  const dir = new URL("../ai/prompts/art/", import.meta.url);
  for (const file of readdirSync(dir)) assert.deepEqual(checkArt(readFileSync(new URL(file, dir), "utf8"), file.includes("small") ? 170 : 364, file.includes("large") ? 382 : 170), [], file);
});

test("anything that could run, load or break out of the drawing is refused", () => {
  for (const bad of [
    `<script>alert(1)</script>`, `<image href="https://a.com/x.png"/>`, `<rect onload="x()"/>`, `<rect style="fill:red"/>`, `<rect fill="url(https://a.com)"/>`,
    `<rect fill="red"/>`, `<rect fill='#000000'/>`, `<text>hi</text>`, `<!-- x --><rect/>`, `<g>`, `</svg><script>`, `<rect fill="url(#gone)"/>`, `<filter id="a"/>`, `<rect/>`.repeat(141), `<path d="L1 1"/>`, `<path d="M1"/>`, `<path d="M1 1X2"/>`, `<rect width="50%"/>`, `<g transform="spin(3)"/>`, `<linearGradient id="a"/>`,
    `${"<g>".repeat(13)}${"</g>".repeat(13)}`, `<path d="M0 0C1 2 3 4 5"/>`,
  ]) assert.notDeepEqual(checkArt(wrap(bad), 170, 170), [], bad);
  assert.notDeepEqual(checkArt(wrap(""), 364, 170), []);
  assert.equal(artHtml(wrap("<script/>"), 170, 170, "a"), "");
});

test("art is drawn behind the widget's own parts, with its own ids", () => {
  const art = wrap(`<defs><linearGradient id="s"><stop offset="0" stop-color="#112233"/></linearGradient></defs><rect width="170" height="170" fill="url(#s)"/>`);
  const design = { version: 1, name: "x", palette: {}, art: { small: art }, layouts: { small: { type: "text", value: "Hello", color: "#FFFFFF" } } };
  const html = renderWidget(design, "small", { ctx: {} as never });
  // A positioned picture would otherwise paint over the words.
  assert.match(html, /isolation:isolate"><div style="[^"]*z-index:-1"><svg/);
  const id = / id="([^"]+-s)"/.exec(html)![1];
  assert.ok(html.includes(`fill="url(#${id})"`));
});

test("compact paths are read as SVG writes them", () => {
  for (const good of ["M10 10h5v5l-5-5z", "m1 1 2 2-.5.5", "M10 0A10 10 0 0 1 0 10", "M10 0a10 10 0 01-10 10", "M0 0C1 2 3 4 5 6S1 2 3 4", "M1e1 2"]) assert.deepEqual(checkArt(wrap(`<path d="${good}"/>`), 170, 170), [], good);
});

test("a design may carry art for its sizes, checked", () => {
  const design = (art: unknown) => check({ version: 1, name: "x", palette: {}, art, layouts: { small: { type: "text", value: "Hello", font: { size: 13 }, color: "#111111" } } });
  assert.deepEqual(design({ small: wrap("<rect/>") }).errors.filter((e) => e.path.startsWith("art")), []);
  assert.deepEqual(design({ small: wrap("<script/>") }).errors.map((e) => [e.path, e.code]), [["art.small", "art-invalid"]]);
  assert.equal(design({ huge: wrap("<rect/>") }).ok, false);
  assert.equal(design("x").ok, false);
});

test("a full-size drawing passes the whole checker, not only the art rules", () => {
  const design = JSON.parse(readFileSync(new URL("./examples/sunset-scene.json", import.meta.url), "utf8"));
  assert.ok(design.art.small.length > 400);
  assert.deepEqual(check(design).errors, []);
});
