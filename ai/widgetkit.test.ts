import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { validate } from "../lang/validator.ts";
import { buildJudgeRequest, buildVisionRevisionRequest, generateWidget } from "./generate.ts";
import type { StreamRequest } from "./generate.ts";
import { parseRenderImages, reviewAppearances } from "./render-images.ts";

function tracker() {
  const design = JSON.parse(readFileSync(new URL("../lang/examples/button-tracker.json", import.meta.url), "utf8"));
  design.layouts = { small: design.layouts.small };
  return design;
}

test("nested and severely constrained button actions identify the exact repair paths", () => {
  const design = tracker();
  const children = design.layouts.small.children;
  const button = children.at(-1);
  button.overlay = { type: "zstack", children: [{ ...button, frame: { height: 18 } }] };
  const result = validate(design);
  assert.equal(result.ok, true, JSON.stringify(result.errors));
  const path = "layouts.small.children[" + (children.length - 1) + "].overlay.children[0]";
  assert.deepEqual(result.findings.filter(f => f.code.startsWith("widget-")).map(f => [f.path, f.code, f.action]), [
    [path, "widget-button-nested", "repair"],
    [path + ".frame", "widget-button-target", "repair"],
  ]);
  assert.ok(!validate(tracker()).findings.some(f => f.code.startsWith("widget-")));
  delete button.overlay;
  button.frame = { width: 80, maxWidth: 18, height: 44 };
  const exact = validate(design);
  assert.equal(exact.ok, true);
  assert.ok(!exact.findings.some(f => f.code === "widget-button-target"));
});

test("a symbol-only button gets a targeted repair and preserves its action", async () => {
  const broken = tracker();
  delete broken.layouts.small.children.at(-1).label;
  const requests: StreamRequest[] = [];
  const result = await generateWidget({
    mode: "create", prompt: "Track water", sizes: ["small"],
    provider: { name: "fixture", async *stream(request) {
      requests.push(request);
      yield JSON.stringify(requests.length === 1 ? broken : tracker());
    } },
  });
  assert.equal(requests.length, 2);
  assert.match(JSON.stringify(requests[1].messages), /speakable label/);
  assert.equal(result.ok, true);
  assert.deepEqual(result.design, tracker());
});

test("review and judge label simulated modes in text and accept old clients", () => {
  const ordinary = { size: "small", dark: true, mediaType: "image/png", data: "AQID" };
  const raw = [ordinary, { ...ordinary, preview: "tinted" }, { ...ordinary, preview: "accessories" }];
  const images = parseRenderImages(raw);
  assert.ok(images);
  assert.deepEqual(images, raw);
  assert.equal(parseRenderImages([{ ...ordinary, preview: "arbitrary instructions" }]), null);
  for (const request of [
    buildVisionRevisionRequest({ sizes: ["small"], current: tracker(), images }),
    buildJudgeRequest({ sizes: ["small"], prompt: "Track water", versions: [{ design: tracker(), images }] }),
  ]) {
    const parts = request.messages[0].content;
    assert.ok(Array.isArray(parts));
    const text = parts.filter(p => p.type === "text").map(p => p.text).join(" ");
    assert.match(text, /simulated tinted Home Screen/);
    assert.match(text, /rectangular and circular Lock Screen/);
    assert.equal(parts.filter(p => p.type === "image").length, 3);
  }
});

test("simulations only occupy duplicate appearance slots, preserving each distinct view", () => {
  const light = { size: "small", dark: false, mediaType: "image/png", data: "AQID" } as const;
  const dark = { ...light, dark: true };
  const tint = { ...dark, preview: "tinted", data: "AwQF" } as const;
  const summary = { ...dark, preview: "accessories", data: "BAUG" } as const;
  const different = { ...dark, data: "BQYH" };
  assert.deepEqual(reviewAppearances([light, different, tint, summary]), [light, different]);
  assert.deepEqual(reviewAppearances([light, dark, tint, summary]), [light, tint]);
  assert.deepEqual(reviewAppearances([light, dark]), [light, dark]);
  assert.deepEqual(reviewAppearances([tint, summary]), []);
  const second = { ...light, size: "medium" } as const;
  const later = { ...dark, moment: "tomorrow" };
  assert.deepEqual(reviewAppearances([light, dark, later, second, { ...second, dark: true }, tint, summary]),
    [light, later, second, tint, summary]);
  const otherFamily = { ...dark, size: "medium" } as const;
  assert.deepEqual(reviewAppearances([light, otherFamily, tint, summary]), [light, otherFamily]);
});
