import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

function readText(path: string): string {
  return readFileSync(path, "utf8");
}

function countOccurrences(haystack: string, needle: string): number {
  let count = 0;
  let from = 0;
  for (;;) {
    const at = haystack.indexOf(needle, from);
    if (at === -1) return count;
    count++;
    from = at + needle.length;
  }
}

test("NSHealthShareUsageDescription is declared once in the App target of project.yml", () => {
  const project = readText(join(root, "project.yml"));
  const widgetAt = project.indexOf("\n  WidgetExtension:");
  assert.ok(widgetAt > 0, "project.yml must define the WidgetExtension target");
  assert.equal(countOccurrences(project, "NSHealthShareUsageDescription"), 1);
  const shareAt = project.indexOf("NSHealthShareUsageDescription");
  assert.ok(shareAt > -1 && shareAt < widgetAt, "NSHealthShareUsageDescription must appear before the WidgetExtension target");
  assert.equal(countOccurrences(project.slice(widgetAt), "NSHealthShareUsageDescription"), 0);
});

test("the healthkit entitlement is on the App and absent from the widget", () => {
  const app = readText(join(root, "App", "App.entitlements"));
  const widget = readText(join(root, "Widget", "WidgetExtension.entitlements"));
  assert.ok(app.includes("com.apple.developer.healthkit"), "App entitlements must carry com.apple.developer.healthkit");
  assert.ok(!widget.includes("com.apple.developer.healthkit"), "widget entitlements must not carry com.apple.developer.healthkit");
  assert.match(app, /<key>com\.apple\.developer\.healthkit<\/key>\s*<true\/>/, "App entitlements must enable the healthkit entitlement");
});

test("project.yml wires App.entitlements into the App target before WidgetExtension", () => {
  const project = readText(join(root, "project.yml"));
  const widgetAt = project.indexOf("\n  WidgetExtension:");
  assert.ok(widgetAt > 0, "project.yml must define the WidgetExtension target");
  assert.ok(
    project.slice(0, widgetAt).includes("path: App/App.entitlements"),
    "the pre-WidgetExtension slice must set path: App/App.entitlements",
  );
});

test("no file under Widget/ imports HealthKit", () => {
  const widgetDir = join(root, "Widget");
  const offenders: string[] = [];
  const walk = (dir: string): void => {
    for (const entry of readdirSync(dir, { withFileTypes: true })) {
      const full = join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
      } else if (readText(full).includes("import HealthKit")) {
        offenders.push(full);
      }
    }
  };
  walk(widgetDir);
  assert.deepEqual(offenders, [], `Widget/ must never import HealthKit: ${offenders.join(", ")}`);
});
