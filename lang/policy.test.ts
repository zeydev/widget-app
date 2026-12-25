import assert from "node:assert/strict";
import { test } from "node:test";
import {
  findingFor,
  fixFor,
  groupFindings,
  hasActionableFindings,
  isAdvisoryCode,
  isFitCode,
  isGeometryCode,
  isStructuralCode,
  policyAction,
  resolveFinding,
} from "./policy.ts";
import type { Finding } from "./policy.ts";

function issue(code: string, path = "layouts.small.children[0]", message = "message") {
  return { code, path, message };
}

test("errors block with a concrete fix, warnings use repair or advisory", () => {
  const schema = findingFor(issue("schema-unknown-field", "layouts.small"), "error");
  assert.deepEqual(schema, {
    code: "schema-unknown-field",
    severity: "error",
    path: "layouts.small",
    message: "message",
    fix: "Remove the unknown field at the reported path.",
    action: "block",
  });

  const contrast = findingFor(issue("contrast-low"), "warning");
  assert.equal(contrast.action, "repair");
  assert.match(contrast.fix, /Darken or lighten/);

  const rawHex = findingFor(issue("color-raw-hex"), "warning");
  assert.equal(rawHex.action, "repair");
  assert.match(rawHex.fix, /palette/);

  const overflow = findingFor(issue("text-overflow"), "warning");
  assert.equal(overflow.action, "advisory");
  assert.match(overflow.fix, /Preview the widget/);

  const stripes = findingFor(issue("scene-stripes"), "warning");
  assert.equal(stripes.action, "repair");
  assert.match(stripes.fix, /depth planes/);

  const unknownWarning = findingFor(issue("future-warning"), "warning");
  assert.equal(unknownWarning.action, "advisory");
  assert.match(unknownWarning.fix, /Review the warning/);

  const unknownError = findingFor(issue("future-error"), "error");
  assert.equal(unknownError.action, "block");
  assert.match(unknownError.fix, /Correct the reported problem/);
});

test("fixes cover geometry, palette, structural, and prefixed codes", () => {
  assert.match(fixFor(issue("text-clipped"), "repair"), /vertical room/);
  assert.match(fixFor(issue("text-ellipsis"), "repair"), /ellipsis/);
  assert.match(fixFor(issue("content-overflow"), "repair"), /container/);
  assert.match(fixFor(issue("content-off-canvas"), "repair"), /canvas/);
  assert.match(fixFor(issue("text-collision"), "repair"), /overlapping text/);
  assert.match(fixFor(issue("palette-missing-in-mode"), "block"), /both palette and paletteDark/);
  assert.match(fixFor(issue("palette-unknown-color"), "block"), /defined in palette/);
  assert.match(fixFor(issue("path-jagged"), "repair"), /quad or curve/);
  assert.match(fixFor(issue("foreach-axis"), "repair"), /horizontal row/);
  assert.match(fixFor(issue("expr-unknown-field"), "block"), /Fix the expression/);
  assert.match(fixFor(issue("web-missing-binding"), "block"), /Add the binding/);
  assert.match(fixFor(issue("limit-nodes"), "block"), /stated limit/);
});

test("fit codes include contrast, content size, and geometry, not text-overflow", () => {
  const fit = [
    "contrast-low",
    "contrast-gradient",
    "content-too-tall",
    "content-too-wide",
    "text-clipped",
    "text-ellipsis",
    "content-overflow",
    "content-off-canvas",
    "text-collision",
  ];
  for (const code of fit) assert.equal(isFitCode(code), true, code);
  for (const code of [
    "text-overflow",
    "symbol-contrast-low",
    "appearance-same-both-modes",
    "color-raw-hex",
    "palette-missing-in-mode",
    "scene-stripes",
    "path-jagged",
    "foreach-axis",
  ]) {
    assert.equal(isFitCode(code), false, code);
  }

  assert.equal(isGeometryCode("text-ellipsis"), true);
  assert.equal(isGeometryCode("content-too-tall"), false);
  assert.equal(isStructuralCode("scene-stripes"), true);
  assert.equal(isStructuralCode("color-raw-hex"), false);
  assert.equal(isAdvisoryCode("text-overflow"), true);
  assert.equal(isAdvisoryCode("color-raw-hex"), false);
});

test("policy actions treat errors as block regardless of code", () => {
  assert.equal(policyAction("text-overflow", "error"), "block");
  assert.equal(policyAction("contrast-low", "warning"), "repair");
  assert.equal(policyAction("scene-stripes", "warning"), "repair");
  assert.equal(policyAction("color-raw-hex", "warning"), "repair");
  assert.equal(policyAction("appearance-same-both-modes", "warning"), "advisory");
  assert.equal(policyAction("symbol-contrast-low", "warning"), "advisory");
});

test("resolveFinding keeps a Finding and infers severity for plain issues", () => {
  const existing: Finding = {
    code: "custom-code",
    severity: "warning",
    path: "layouts.small",
    message: "custom",
    fix: "custom fix",
    action: "advisory",
  };
  assert.equal(resolveFinding(existing), existing);

  const fit = resolveFinding(issue("contrast-low"));
  assert.equal(fit.severity, "warning");
  assert.equal(fit.action, "repair");

  const error = resolveFinding(issue("schema-bad-value"));
  assert.equal(error.severity, "error");
  assert.equal(error.action, "block");

  const fallback = resolveFinding(issue("mystery-warning"), "warning");
  assert.equal(fallback.severity, "warning");
  assert.equal(fallback.action, "advisory");
});

test("groupFindings groups by action and fix, most serious first", () => {
  const findings = groupFindings([
    issue("appearance-same-both-modes", "layouts.small", "same"),
    issue("contrast-low", "layouts.small.children[0]", "first"),
    issue("schema-unknown-field", "layouts.small", "schema"),
    issue("contrast-low", "layouts.small.children[1]", "second"),
    issue("color-raw-hex", "layouts.small.children[2]", "raw"),
  ]);

  assert.deepEqual(
    findings.map((group) => [group.action, group.findings.map((finding) => finding.code)]),
    [
      ["block", ["schema-unknown-field"]],
      ["repair", ["contrast-low", "contrast-low"]],
      ["repair", ["color-raw-hex"]],
      ["advisory", ["appearance-same-both-modes"]],
    ],
  );
  assert.equal(findings[1].fix, fixFor(issue("contrast-low"), "repair"));
  assert.match(findings[1].fix, /Darken or lighten/);
  assert.equal(findings[2].fix, fixFor(issue("color-raw-hex"), "repair"));
});

test("groupFindings accepts explicit findings without rewriting them", () => {
  const custom: Finding = {
    code: "contrast-low",
    severity: "warning",
    path: "layouts.small",
    message: "custom",
    fix: "Custom fix text.",
    action: "repair",
  };
  const groups = groupFindings([custom, issue("contrast-low", "layouts.small.children[1]", "plain")]);
  assert.equal(groups[0].findings[0], custom);
  assert.equal(groups.length, 2);
});

test("hasActionableFindings is false only for advisory findings", () => {
  const advisory = findingFor(issue("appearance-same-both-modes"), "warning");
  const repair = findingFor(issue("content-too-tall"), "warning");
  const block = findingFor(issue("schema-unknown-field"), "error");
  assert.equal(hasActionableFindings([]), false);
  assert.equal(hasActionableFindings([advisory]), false);
  assert.equal(hasActionableFindings([advisory, repair]), true);
  assert.equal(hasActionableFindings([advisory, block]), true);
});
