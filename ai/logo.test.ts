import assert from "node:assert/strict";
import { test } from "node:test";
import { check } from "../lang/checker.ts";
import { blankLogos, drawLogos, foldLogos, logoFrom, logoSlug, outlines, type Logo } from "./logo.ts";

const ends = (d: string) => outlines(d).map((path) => path.flatMap((c) => Object.values(c).filter((v) => v !== true).map((v) => (v as number[]).slice(-2).map((n) => Math.round(n * 100) / 100 + 0))));

test("SVG paths become absolute commands", () => {
  assert.deepEqual(ends("M1 1h2v2H1z m4 0l1 1"), [[[1, 1], [3, 1], [3, 3], [1, 3]], [[5, 1], [6, 2]]]);
  // A half circle by two arcs whose flags touch the next number.
  assert.deepEqual(ends("M0 0a1 1 0 012 0"), [[[0, 0], [1, -1], [2, 0]]]);
  // A smooth curve mirrors the handle before it.
  assert.deepEqual(outlines("M0 0C1 1 2 1 3 0S5-1 6 0")[0][2], { curve: [4, -1, 5, -1, 6, 0] });
});

test("a logo is cut to its edges and a hole stays with its shape", () => {
  const logo = logoFrom('<svg viewBox="0 0 24 24"><path d="M2 6h8v4H2zM4 7v2h2V7zM12 6h2v4h-2z"/></svg>')!;
  assert.equal(logo.aspect, 3);
  assert.equal(logo.paths.length, 2, "the ring with its hole, and the bar beside it");
  assert.deepEqual(logo.paths[0][0], { move: [0, 0] });
  assert.equal(logoFrom("<svg></svg>"), undefined);
  assert.deepEqual([logoSlug("Coca-Cola"), logoSlug("Disney+"), logoSlug("../x")], ["cocacola", "disneyplus", "dotdotx"]);
});

test("a design names a logo, the phone gets its shapes, and an edit reads the name again", async () => {
  const logo: Logo = { aspect: 2, paths: [[{ move: [0, 0] }, { line: [1, 0] }, { curve: [1, 1, 0, 1, 0, 0] }, { close: true }]] };
  const node = { type: "logo", name: "nasa", color: "#FC3D21", frame: { width: 80 } };
  const design = { version: 1, name: "x", data: {}, palette: { ground: "#FFFFFF", ink: "#111111" }, layouts: { small: { type: "vstack", background: "ground", frame: { maxWidth: "infinity", maxHeight: "infinity" }, children: [node] } } };
  const drawn = await drawLogos(design, async () => logo) as any;
  const made = drawn.layouts.small.children[0];
  assert.deepEqual([made.type, made.frame, made.children[0].fill], ["zstack", { width: 80, height: 40 }, "#FC3D21"]);
  assert.deepEqual(check(drawn).errors, []);
  assert.deepEqual((foldLogos(drawn) as any).layouts.small.children[0], { type: "logo", name: "nasa", color: "#FC3D21", frame: { width: 80, height: 40 } });
  const unknown = check(await drawLogos(design, async () => undefined));
  assert.match(unknown.errors[0].message, /No real logo of "nasa"/);
  assert.equal((blankLogos(design) as any).layouts.small.children[0].type, "shape");
});
