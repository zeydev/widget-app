import { buttonFills, keepRefs } from "./generate.ts";
import assert from "node:assert/strict";
import test from "node:test";
import { check } from "../lang/checker.ts";
import { basicFonts, FONTS } from "../lang/fonts.ts";
import { parseSupports, pictureGuard } from "./ask.ts";
import { blankedFacts, contentLost, keepsPicture, lookFlipped, pictureLost } from "./live-data.ts";
import { findPicture } from "./picture.ts";
import type { ToolModel } from "./providers/muse.ts";

const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0]);
const openverse = { results: [
  { url: "https://live.staticflickr.com/1/a_b.jpg", thumbnail: "https://api.openverse.org/a/thumb/", title: "Mayon <b>x</b>", creator: "Ana", license: "by", license_version: "2.0", source: "flickr", width: 1024, height: 700 },
  { url: "https://x.org/tiny.jpg", thumbnail: "https://x.org/t.jpg", creator: "Bo", license: "cc0", source: "x", width: 200, height: 200 },
  { url: "https://x.org/b.jpg", thumbnail: "https://x.org/bt.jpg", creator: "Bo", license: "cc0", source: "museum", width: 800, height: 1200 },
] };
const get = async (url: string) => {
  const json = url.includes("openverse.org/v1") ? openverse : undefined;
  if (url === "https://blog.example/post") return { url, contentType: "text/html", bytes: new TextEncoder().encode('<meta property="og:image" content="/pic.jpg?a=1&amp;b=2">') };
  if (json === undefined && /wikimedia|wikipedia/.test(url)) return { url, contentType: "", bytes: new TextEncoder().encode('{"error":{"code":"too-busy"}}') };
  return { url, contentType: "", bytes: json ? new TextEncoder().encode(JSON.stringify(json)) : JPEG };
};
const picker = (number: number, seen: string[] = []): ToolModel => ({
  respond: async ({ input }) => {
    seen.push(JSON.stringify(input));
    return { text: "", calls: [{ callId: "1", name: "pick_picture", arguments: JSON.stringify({ number, colors: ["#112233", "red"], shows: "A volcano" }) }] };
  },
});

test("a picture is chosen by looking, with its maker, and small ones are left out", async () => {
  const seen: string[] = [];
  const found = await findPicture({ args: { query: "Mayon volcano" }, request: "mayon", model: picker(2, seen), get });
  assert.deepEqual(found, { url: "https://x.org/bt.jpg?full_size=true&compressed=true", credit: "Bo, CC0, museum", shape: "tall", colors: ["#112233"], shows: "A volcano" });
  assert.equal(seen[0].match(/input_image/g)?.length, 2);
  assert.ok(!seen[0].includes("<b>"));
  await assert.rejects(findPicture({ args: { query: "Mayon" }, request: "mayon", model: picker(0), get }), /None of the pictures/);
});

test("a picture whose subject loses its head in the crop gives way to the next one", async () => {
  const chooser: ToolModel = { respond: async () => ({ text: "", calls: [{ callId: "1", name: "pick_picture", arguments: JSON.stringify({ number: 1, top: 0.05, next: [{ number: 2, top: 0.4 }], colors: [], shows: "A singer" }) }] }) };
  const find = (sizes: string[]) => findPicture({ args: { query: "singer" }, sizes, request: "singer", model: chooser, get });
  assert.match((await find(["small"])).url, /\/a\/thumb/);
  assert.match((await find(["medium"])).url, /bt\.jpg/);
});

test("an Extra Large widget is a tall page, so tall pictures come first and the crop is explained", async () => {
  const photo = (name: string, width: number, height: number) => ({ url: `https://x.org/${name}.jpg`, thumbnail: `https://x.org/${name}t.jpg`, title: name, creator: "Bo", license: "cc0", source: "x", width, height });
  const results = [photo("wide", 1600, 900), photo("one", 800, 1200), photo("two", 800, 1200), photo("three", 900, 900)];
  const some = async (url: string) => url.includes("openverse.org/v1") ? { url, contentType: "", bytes: new TextEncoder().encode(JSON.stringify({ results })) } : await get(url);
  const asked = async (sizes: string[]) => {
    const seen: string[] = [];
    await findPicture({ args: { query: "tower" }, sizes, request: "tower", model: picker(1, seen), get: some });
    return seen[0];
  };
  const tall = await asked(["extraLarge"]);
  assert.ok(!tall.includes(": wide"));
  assert.match(tall, /tall page/);
  assert.match(await asked(["small", "extraLarge"]), /: wide/);
});

test("pictures come from ordinary web pages too, unless the site says no", async () => {
  const search = async () => "Try https://blog.example/post. Also https://closed.example/post";
  const guarded = async (url: string) => url === "https://closed.example/robots.txt" ? { url, contentType: "", bytes: new TextEncoder().encode("User-agent: *\nDisallow: /") } : await get(url);
  const seen: string[] = [];
  const found = await findPicture({ args: { query: "ramen" }, request: "ramen", model: picker(1, seen), get: guarded, search });
  assert.equal(found.credit, "blog.example");
  assert.ok(!seen[0].includes("closed.example"));
});

test("only a link the user gave is opened", async () => {
  const link = "https://blog.example/post";
  const found = await findPicture({ args: { url: link }, request: `use the photo from ${link}`, model: picker(1), get });
  assert.equal(found.url, "https://blog.example/pic.jpg?a=1&b=2");
  assert.equal(found.credit, "blog.example");
  await assert.rejects(findPicture({ args: { url: "https://evil.example/x" }, request: "a cat", model: picker(1), get }), /Only a link/);
});

test("a picture the user wants to keep is not searched again", () => {
  for (const said of ["sleep last night instead, keep the photo", "same background but bigger text", "don\u2019t change the picture"]) assert.ok(keepsPicture(said), said);
  for (const said of ["different photo, a husky", "keep the text but use another photo", "bigger text", "keep the same style, new background picture"]) assert.ok(!keepsPicture(said), said);
});

test("a found picture has to be on the widget", () => {
  const guard = pictureGuard("a photo of mars", true);
  assert.equal(guard({ layouts: {} })[0].code, "picture-missing");
  assert.deepEqual(guard({ layouts: { small: { type: "image", ref: "attached" } } }), []);
  assert.deepEqual(pictureGuard("steps")({ layouts: {} }), []);
});

test("an app that does not know the named typefaces gets a basic one", () => {
  const design = (name: string) => ({ version: 1, name: "x", layouts: { small: { type: "text", value: "Hi", font: { size: 20, weight: "bold", design: name }, color: "#111111" } } });
  for (const name of Object.keys(FONTS)) {
    assert.deepEqual(check(design(name)).errors, [], name);
    assert.match((basicFonts(design(name)) as any).layouts.small.font.design, /^(default|rounded|serif|monospaced)$/);
  }
  assert.ok(check(design("comic")).errors.length > 0);
  assert.deepEqual(parseSupports(["fonts"]), { fonts: true, pictures: false, art: false, fineCharts: false, pen: false, extraLarge: false });
  assert.deepEqual(parseSupports("fonts"), { fonts: false, pictures: false, art: false, fineCharts: false, pen: false, extraLarge: false });
  assert.equal(parseSupports(["fonts", "fineCharts"]).fineCharts, true);
  assert.equal(parseSupports(["fonts", "extraLarge"]).extraLarge, true);
});

test("an edit that silently loses the picture is asked once to put it back", () => {
  const withPhoto = { layouts: { large: { type: "zstack", children: [{ type: "image", ref: "attached", contentMode: "fill" }] } } };
  const plain = { layouts: { large: { type: "text", value: "Tokyo" } } };
  const lost = pictureLost("add ticks I can tap", withPhoto);
  assert.deepEqual(lost(withPhoto), []);
  assert.equal(lost(plain)[0].code, "picture-lost");
  assert.deepEqual(lost(plain), []);
  assert.equal(pictureLost("bigger text, keep the photo", withPhoto)(plain).length, 1);
  for (const said of ["remove the photo", "plain background please"]) assert.deepEqual(pictureLost(said, withPhoto)(plain), [], said);
  assert.deepEqual(pictureLost("add ticks", plain)(plain), []);
  const cover = { layouts: { large: { type: "image", ref: "music-artwork" } } };
  assert.deepEqual(pictureLost("add the artist", cover)(plain), []);
});

test("an added detail does not turn a dark widget light", () => {
  const on = (ground: string) => ({ palette: { ground }, layouts: { medium: { type: "vstack", background: "ground" } } });
  const flipped = lookFlipped("nasa logo in the corner", on("#0B0C0F"));
  assert.equal(flipped(on("#E9EEF2"))[0].code, "look-changed");
  assert.deepEqual(flipped(on("#E9EEF2")), []);
  assert.deepEqual(lookFlipped("nasa logo in the corner", on("#0B0C0F"))(on("#101820")), []);
  for (const said of ["make it light", "sunset colours", "retro look"]) assert.deepEqual(lookFlipped(said, on("#0B0C0F"))(on("#E9EEF2")), [], said);
  assert.deepEqual(lookFlipped("a clock", undefined)(on("#E9EEF2")), []);
});

test("adding a photo keeps what the widget showed", () => {
  const on = (value: string) => ({ layouts: { small: { type: "text", value } } });
  const steps = on("{{ health.steps }}"), photo = { layouts: { small: { type: "image", ref: "attached" } } };
  assert.equal(contentLost("photo of a mountain trail", steps)(photo)[0].code, "content-lost");
  assert.deepEqual(contentLost("photo of a mountain trail", steps)(on("{{ health.distance }}")), []);
  assert.deepEqual(contentLost("just the photo", steps)(photo), []);
  assert.deepEqual(contentLost("a clock", undefined)(photo), []);
});

test("a saved picture keeps its ref through an edit", () => {
  const image = (ref: string) => ({ layouts: { small: { type: "zstack", children: [{ type: "image", ref, contentMode: "fill" }] } } });
  assert.deepEqual(keepRefs(image("photo"), image("pic-1")), image("pic-1"));
  for (const fine of ["pic-1", "attached", "music-artwork"]) assert.deepEqual(keepRefs(image(fine), image("pic-1")), image(fine));
  assert.deepEqual(keepRefs(image("attached"), undefined), image("attached"));
});

test("a tick on a dark strip can be seen", () => {
  const on = (background: string, button: object) => ({ palette: { strip: "#000000B8", ground: "#FFFFFF" }, layouts: { small: { type: "vstack", background, children: [{ type: "foreach", items: "data.x", child: { type: "button", symbol: "circle", ...button } }] } } });
  const fill = (design: unknown) => /"background":"(#[0-9A-F]+|accent)"/.exec(JSON.stringify((buttonFills(design) as { layouts: unknown }).layouts))?.[1];
  assert.equal(fill(on("strip", {})), "#000000A6");
  assert.equal(fill(on("strip", { background: "accent" })), "accent");
  assert.equal(fill(on("ground", {})), undefined);
});

test("a sheet of several pictures is left out, unless it was asked for", async () => {
  const sheet = { results: [{ ...openverse.results[0], title: "Full_cycle of a sunset", url: "https://x.org/caf%E9.jpg" }, openverse.results[2]] };
  const only = async (url: string) => url.includes("openverse.org/v1") ? { url, contentType: "", bytes: new TextEncoder().encode(JSON.stringify(sheet)) } : await get(url);
  const shown = async (query: string) => {
    const seen: string[] = [];
    await findPicture({ args: { query }, request: query, model: picker(1, seen), get: only });
    return seen[0].match(/input_image/g)?.length;
  };
  assert.equal(await shown("sunset"), 1);
  assert.equal(await shown("sunset collage"), 2);
});

test("an edit never puts dashes over a fact the widget had", () => {
  const check = blankedFacts({ data: { ingredients: "300g flour", note: "--" } });
  assert.deepEqual(check({ data: { ingredients: "150g flour", note: "--" } }), []);
  assert.deepEqual(check({ data: {} }), []);
  assert.equal(check({ data: { ingredients: "--" } })[0].code, "fact-blanked");
  assert.equal(blankedFacts({ data: { list: ["300g flour", "3 eggs"] } })({ data: { list: ["-- flour", "3 eggs"] } })[0].code, "fact-blanked");
  assert.deepEqual(blankedFacts(undefined)({ data: { a: "--" } }), []);
});
