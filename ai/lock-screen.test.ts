// The Lock Screen half of generation: which requests mean it, what they may
// change, and that nothing on the Home Screen moves. No network.

import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { validate } from "../lang/validator.ts";
import { generateWithArt } from "./art.ts";
import { parseSupports } from "./ask.ts";
import { buildRequest, generateWidget, sizeEdit, sizeInstruction } from "./generate.ts";
import type { GenerateEvent, Provider, ReviewImage, Size, StreamRequest } from "./generate.ts";
import { LOCK_SCREEN_MD } from "./prompts.gen.ts";
import { parseRenderImages } from "./render-images.ts";

const countdown = JSON.parse(readFileSync(new URL("../lang/examples/countdown.json", import.meta.url), "utf8")) as Record<string, any>;
const now = new Date("2026-12-10T09:30:00Z");
const PROMPT = "Make a Lock Screen version";

const DAYS = '{{ daysUntil("2027-03-14") }}';
const words = (value: string, size: number, color = "primary") => ({ type: "text", value, color, lineLimit: 1, font: { size, weight: "semibold" } });
const root = (alignment: string, children: unknown[]) => ({ type: "vstack", alignment, spacing: 2, frame: { maxWidth: "infinity", maxHeight: "infinity", alignment }, children });
const lock = {
  rectangular: root("leading", [words(DAYS, 34), words("days to go", 14, "secondary")]),
  circular: root("center", [words(DAYS, 28)]),
};

function fake(replies: unknown[]): Provider & { requests: StreamRequest[] } {
  const requests: StreamRequest[] = [];
  return {
    name: "fake", requests,
    async *stream(request) { requests.push(request); yield JSON.stringify(replies[Math.min(requests.length, replies.length) - 1]); },
  };
}

test("a Lock Screen request writes only the Lock Screen shapes it means", () => {
  const home = { layouts: { small: {}, large: {} } }, both = { layouts: { small: {}, rectangular: {}, circular: {} } }, only = { layouts: { rectangular: {} } };
  const targets = (prompt: string, current: unknown = home) => {
    const edit = sizeEdit({ mode: "edit", prompt, current, lockScreen: true });
    return edit?.lock ? edit.added.join(" ") : undefined;
  };
  for (const prompt of [PROMPT, "make this a lock screen widget too", "Can I have this on my lockscreen?", "add a circular lock screen widget", "Design a Lock Screen version, keep the Home Screen as it is"]) {
    assert.equal(targets(prompt), "rectangular circular", prompt);
  }
  assert.equal(targets("only a circular lock screen widget"), "circular");
  assert.equal(targets("make the number bigger on the lock screen", both), "rectangular circular");
  assert.equal(targets("show rain in the rectangular lock screen one", both), "rectangular");
  assert.equal(targets("don't show the icon on the lock screen", only), "rectangular");
  assert.equal(targets(PROMPT, only), "rectangular circular");
  for (const prompt of ["make it blue", "remove the lock screen version", "make the lock screen and home screen warmer", "add a large version", "a one line inline lock screen widget"]) {
    assert.equal(targets(prompt, both), undefined, prompt);
  }
});

test("an app that cannot draw these layouts never gets one", () => {
  assert.equal(sizeEdit({ mode: "edit", prompt: PROMPT, current: { layouts: { small: {} } } }), undefined);
  assert.equal(parseSupports(["fonts"]).lockScreen, false);
  assert.equal(parseSupports(["lockScreen"]).lockScreen, true);
});

test("all sizes still means the Home Screen ones, and a Lock Screen widget can come home", () => {
  const added = (prompt: string, layouts: object) => sizeEdit({ mode: "edit", prompt, current: { layouts }, lockScreen: true })?.added;
  assert.deepEqual(added("add all sizes", { small: {}, circular: {} }), ["medium", "large"]);
  assert.deepEqual(added("make a Home Screen version", { circular: {} }), ["small"]);
});

test("a Lock Screen version leaves every Home Screen layout, binding, colour and value alone", async () => {
  const current = structuredClone(countdown), before = JSON.stringify(current);
  const provider = fake([{ name: "Other", palette: {}, bindings: {}, data: { ...current["data"], name: "changed", slots: [1, 2] }, layouts: { ...lock, small: { type: "spacer" } } }, { keep: true }]);
  const events: GenerateEvent[] = [], drawn: Size[][] = [];
  const result = await generateWidget({
    provider, mode: "edit", current, prompt: PROMPT, sizes: ["small", "medium", "large"], lockScreen: true, now, visionRevise: true, onEvent: (event) => events.push(event),
    renderForReview: (_, sizes) => { drawn.push(sizes); return sizes.map((size): ReviewImage => ({ size, dark: false, mediaType: "image/png", data: "AA==" })); },
  });
  assert.equal(result.ok, true, result.error);
  const design = result.design as typeof current;
  assert.deepEqual(design["layouts"], { ...current["layouts"], ...lock });
  for (const key of ["name", "palette", "paletteDark", "bindings"]) assert.deepEqual(design[key], current[key], key);
  for (const [key, value] of Object.entries(current["data"] ?? {})) assert.deepEqual(design["data"][key], value, key);
  assert.deepEqual(design["data"].slots, [1, 2]);
  assert.equal(JSON.stringify(current), before);
  for (const sizes of drawn) assert.deepEqual(sizes, ["rectangular", "circular"]);
  for (const event of events) if (event.type === "partial") assert.deepEqual((event.design as typeof current)["layouts"].small, current["layouts"].small);
  assert.match(JSON.stringify(provider.requests[1].messages), /busy wallpaper/);
});

test("a later request changes one shape and keeps the other", async () => {
  const current = { ...countdown, layouts: { ...countdown["layouts"], ...lock } };
  const circular = root("center", [words(`${DAYS}d`, 30)]);
  const result = await generateWidget({ provider: fake([{ layouts: { circular, rectangular: circular } }]), mode: "edit", current, prompt: "Bigger number in the circular Lock Screen one", sizes: ["small"], lockScreen: true, now });
  assert.equal(result.ok, true, result.error);
  assert.deepEqual((result.design as typeof current).layouts, { ...current.layouts, circular });
});

test("a Lock Screen version that is too small or never changes is sent back", async () => {
  const tiny = { layouts: { ...lock, circular: root("center", [words(DAYS, 10)]) } };
  const still = { layouts: { ...lock, circular: root("center", [words("12", 28)]) } };
  const provider = fake([tiny, still, { layouts: lock }]), codes: string[] = [];
  const result = await generateWidget({ provider, mode: "edit", current: countdown, prompt: PROMPT, sizes: ["small"], lockScreen: true, now, onEvent: (event) => { if (event.type === "repair") codes.push(...event.errors.map((e) => e.code)); } });
  assert.equal(result.ok, true, result.error);
  assert.ok(codes.includes("text-too-small") && codes.includes("missing-source"), codes.join());
});

test("a widget can be for the Lock Screen alone", async () => {
  const { layouts: _, ...rest } = countdown;
  const result = await generateWithArt({ provider: fake([{ ...rest, layouts: lock }]), art: true, mode: "create", prompt: "Days to my trip", sizes: ["rectangular", "circular"], lockScreen: true, now });
  assert.equal(result.ok, true, result.error);
  assert.deepEqual(validate(result.design, { now }).errors, []);
});

test("a Lock Screen version may drop a heading's date, and weather counts without a binding", async () => {
  const example = (name: string) => JSON.parse(readFileSync(new URL(`../lang/examples/${name}.json`, import.meta.url), "utf8"));
  const show = (value: string) => ({ rectangular: root("leading", [words(value, 32)]), circular: root("center", [words(value, 26)]) });
  for (const [name, value] of [["habits", '{{ count(data.habits, "done") }}/{{ len(data.habits) }}'], ["weather", "{{ round(weather.temp) }}°"]] as const) {
    const provider = fake([{ layouts: show(value) }]);
    const result = await generateWidget({ provider, mode: "edit", current: example(name), prompt: PROMPT, sizes: ["small"], lockScreen: true, now });
    assert.equal(result.ok, true, result.error);
    assert.equal(provider.requests.length, 1, name);
  }
});

test("a counter for the Lock Screen alone may bring the small widget with its button, and nothing else", async () => {
  const count = "{{ state.glassesToday == null ? 0 : state.glassesToday }}/8";
  const shapes = { rectangular: root("leading", [words(count, 32)]), circular: root("center", [words(count, 26)]) };
  const button = { type: "button", action: "increment", stateKey: "glassesToday", amount: 1, label: "+1 glass" };
  const make = async (small: unknown) => {
    const provider = fake([{ ...countdown, bindings: undefined, layouts: { small, ...shapes } }, { ...countdown, bindings: undefined, layouts: { small: root("center", [words(count, 40, "ink"), button]), ...shapes } }]);
    const codes: string[] = [];
    const result = await generateWidget({ provider, mode: "create", prompt: "Water tracker", sizes: ["rectangular", "circular"], lockScreen: true, now, onEvent: (event) => { if (event.type === "repair") codes.push(...event.errors.map((e) => e.code)); } });
    assert.equal(result.ok, true, result.error);
    assert.deepEqual(Object.keys((result.design as typeof countdown)["layouts"]).sort(), ["circular", "rectangular", "small"]);
    return codes;
  };
  assert.ok(!(await make(root("center", [words(count, 40, "ink"), button]))).includes("sizes-extra"));
  assert.ok((await make(root("center", [words("Water", 30, "ink")]))).includes("sizes-extra"));
});

test("a drawn picture stays on the Home Screen and out of the request", async () => {
  const art = { small: '<svg viewBox="0 0 170 170"><rect width="170" height="170" fill="#112233"/></svg>' };
  const provider = fake([{ layouts: lock }]);
  const result = await generateWithArt({ provider, art: true, mode: "edit", current: { ...countdown, art }, prompt: PROMPT, sizes: ["small"], lockScreen: true, now });
  assert.deepEqual((result.design as Record<string, unknown>)["art"], art);
  assert.equal(provider.requests.length, 1);
  assert.doesNotMatch(JSON.stringify(provider.requests), /112233/);
});

test("the Lock Screen guidance goes only with requests that need it", () => {
  const system = (sizes: Size[]) => buildRequest({ mode: "create", prompt: "Water", sizes, now }).system;
  assert.ok(!system(["small", "medium", "large"]).includes(LOCK_SCREEN_MD));
  assert.ok(system(["circular"]).includes(LOCK_SCREEN_MD));
  assert.match(sizeInstruction(sizeEdit({ mode: "edit", prompt: PROMPT, current: countdown, lockScreen: true })!), /only these layouts: rectangular, circular/);
});

test("the phone may post Lock Screen pictures", () => {
  const image = { size: "circular", dark: true, mediaType: "image/png", data: "AA==" };
  assert.deepEqual(parseRenderImages([image]), [image]);
  assert.equal(parseRenderImages([{ ...image, size: "inline" }]), null);
});
