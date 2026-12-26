import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { check } from "./checker.ts";
import { isGeometryCode } from "./policy.ts";
import { validate } from "./validator.ts";

const here = dirname(fileURLToPath(import.meta.url));
const NOW = new Date("2026-12-10T09:30:00Z");

function countdown(): { [key: string]: unknown } {
  return JSON.parse(readFileSync(join(here, "examples", "countdown.json"), "utf8")) as { [key: string]: unknown };
}

function longLineDesign(): { [key: string]: unknown } {
  return {
    version: 1,
    name: "Long line",
    palette: { ground: "#0A0A0B", ink: "#FFFFFF" },
    paletteDark: { ground: "#F5F0E8", ink: "#1A1712" },
    layouts: {
      small: {
        type: "vstack",
        background: "ground",
        padding: 16,
        frame: { maxWidth: "infinity", maxHeight: "infinity" },
        children: [
          {
            type: "text",
            value: "A very long line that cannot fit in a small widget",
            font: { size: 20, weight: "semibold" },
            color: "ink",
            lineLimit: 1,
          },
        ],
      },
    },
  };
}

test("validate adds layout geometry and policy findings while check stays instant", () => {
  const design = longLineDesign();
  const instant = check(design, { now: NOW });
  assert.deepEqual(instant.errors, []);
  assert.ok(instant.warnings.some((warning) => warning.code === "text-overflow"));
  assert.equal(instant.warnings.some((warning) => isGeometryCode(warning.code)), false);

  const full = validate(design, { now: NOW });
  assert.equal(full.ok, true);
  assert.deepEqual(full.errors, []);
  assert.ok(full.warnings.some((warning) => warning.code === "text-ellipsis"));
  assert.equal(full.warnings.length, full.findings.length);
  const ellipsis = full.findings.find((finding) => finding.code === "text-ellipsis");
  assert.ok(ellipsis !== undefined);
  assert.equal(ellipsis.severity, "warning");
  assert.equal(ellipsis.action, "repair");
  assert.equal(ellipsis.path, "layouts.small.children[0]");
  assert.match(ellipsis.fix, /Shorten/);

  const overflow = full.findings.find((finding) => finding.code === "text-overflow");
  assert.ok(overflow !== undefined);
  assert.equal(overflow.action, "advisory");
});

test("validate keeps geometry when a design uses or shows the #FF3B30 error color", () => {
  const palette = longLineDesign();
  (palette["palette"] as { [key: string]: string })["alert"] = "#FF3B30";
  (palette["paletteDark"] as { [key: string]: string })["alert"] = "#FF3B30";
  (palette["layouts"] as { small: { children: { color?: string }[] } }).small.children[0].color = "alert";
  assert.ok(
    validate(palette, { now: NOW }).findings.some((finding) => finding.code === "text-ellipsis" && finding.action === "repair"),
  );

  const raw = longLineDesign();
  (raw["layouts"] as { small: { children: { color?: string }[] } }).small.children[0].color = "#FF3B30";
  const rawFindings = validate(raw, { now: NOW }).findings;
  assert.ok(rawFindings.some((finding) => finding.code === "color-raw-hex"));
  assert.ok(rawFindings.some((finding) => finding.code === "text-ellipsis" && finding.action === "repair"));

  const shown = longLineDesign();
  (shown["layouts"] as { small: { children: unknown[] } }).small.children.unshift({
    type: "text",
    value: "code #FF3B30",
    font: { size: 12 },
    color: "ink",
  });
  assert.ok(
    validate(shown, { now: NOW }).findings.some((finding) => finding.code === "text-ellipsis" && finding.action === "repair"),
  );
});

test("validate maps errors and warnings into ordered findings", () => {
  const design = countdown();
  design["version"] = 2;
  const full = validate(design, { now: NOW });
  assert.equal(full.ok, false);
  assert.ok(full.errors.length > 0);
  assert.equal(full.findings.length, full.errors.length + full.warnings.length);
  for (const finding of full.findings) {
    assert.equal(finding.action, finding.severity === "error" ? "block" : "advisory");
    assert.equal(typeof finding.fix, "string");
    assert.ok(finding.fix.length > 0);
    assert.equal(typeof finding.path, "string");
    assert.equal(typeof finding.message, "string");
  }
});

test("validate skips layout geometry when the instant checker has errors", () => {
  const design = longLineDesign();
  design["version"] = 2;
  const instant = check(design, { now: NOW });
  assert.ok(instant.errors.length > 0);
  const full = validate(design, { now: NOW });
  assert.deepEqual(full.errors, instant.errors);
  assert.equal(full.warnings.some((warning) => isGeometryCode(warning.code)), false);
  assert.equal(full.ok, false);
});

test("validate accepts a clean example with only advisory findings", () => {
  const full = validate(countdown(), { now: NOW });
  assert.equal(full.ok, true);
  assert.deepEqual(full.errors, []);
  assert.ok(full.findings.every((finding) => finding.action === "advisory"));
  const advisory = full.findings.find((finding) => finding.code === "appearance-same-both-modes");
  assert.ok(advisory !== undefined);
  assert.equal(advisory.severity, "warning");
});
