import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { run } from "./widget-check.ts";
import type { CheckReport } from "./widget-check.ts";

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, "..");

type Invoked = { code: number; out: string; err: string };

function invoke(argv: string[]): Invoked {
  let out = "";
  let err = "";
  const code = run(argv, (text) => {
    out += text;
  }, (text) => {
    err += text;
  });
  return { code, out, err };
}

function tempDir(): string {
  return mkdtempSync(join(tmpdir(), "sill-widget-check-"));
}

const BLOCK_DESIGN = {
  version: 2,
  name: "Bad version",
  palette: { ground: "#0A0A0B", ink: "#FFFFFF" },
  paletteDark: { ground: "#F5F0E8", ink: "#1A1712" },
  layouts: {
    small: {
      type: "vstack",
      background: "ground",
      children: [{ type: "text", value: "Hi", font: { size: 16 }, color: "ink" }],
    },
  },
};

const REPAIR_DESIGN = {
  version: 1,
  name: "Raw color",
  palette: { ground: "#0A0A0B", ink: "#FFFFFF" },
  paletteDark: { ground: "#0A0A0B", ink: "#FFFFFF" },
  layouts: {
    small: {
      type: "vstack",
      background: "ground",
      children: [{ type: "text", value: "Hi", font: { size: 16 }, color: "#FFFFFF" }],
    },
  },
};

const RED_ALERT_DESIGN = {
  version: 1,
  name: "Red alert",
  palette: { ground: "#0A0A0B", ink: "#FFFFFF", alert: "#FF3B30" },
  paletteDark: { ground: "#0A0A0B", ink: "#FFFFFF", alert: "#FF3B30" },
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
          color: "alert",
          lineLimit: 1,
        },
      ],
    },
  },
};

const TRUNCATED_LINES_DESIGN = {
  version: 1,
  name: "Truncated lines",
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
          value: "A long sentence that will wrap across more than two lines in a narrow widget",
          font: { size: 16 },
          color: "ink",
          lineLimit: 2,
          frame: { width: 120 },
        },
      ],
    },
  },
};

test("the CLI executable runs with the documented exit codes", () => {
  const dir = tempDir();
  try {
    const script = join(root, "scripts", "widget-check.ts");
    const runScript = (args: string[]) => spawnSync(process.execPath, [script, ...args], { cwd: root, encoding: "utf8" });

    const clean = runScript([join(root, "lang", "examples", "date-tile.json")]);
    assert.equal(clean.status, 0, clean.stderr || clean.stdout);
    assert.match(clean.stdout, /date-tile\.json: valid/);

    const redFile = join(dir, "red-alert.json");
    writeFileSync(redFile, JSON.stringify(RED_ALERT_DESIGN), "utf8");
    const red = runScript([redFile, "--json"]);
    assert.equal(red.status, 1, red.stderr || red.stdout);
    const report = JSON.parse(red.stdout) as CheckReport;
    assert.equal(report.ok, false);
    assert.ok(report.findings.some((finding) => finding.code === "text-ellipsis" && finding.action === "repair"));

    const clampedFile = join(dir, "clamped.json");
    writeFileSync(clampedFile, JSON.stringify(TRUNCATED_LINES_DESIGN), "utf8");
    const clamped = runScript([clampedFile, "--json"]);
    assert.equal(clamped.status, 1, clamped.stderr || clamped.stdout);
    const clampedReport = JSON.parse(clamped.stdout) as CheckReport;
    assert.equal(clampedReport.ok, false);
    assert.ok(clampedReport.findings.some((finding) => finding.code === "text-ellipsis" && finding.action === "repair"));

    const usage = runScript(["--wat"]);
    assert.equal(usage.status, 2, usage.stderr || usage.stdout);
    assert.match(usage.stderr, /Unknown option "--wat"/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("a clean file exits 0 and an advisory-only file exits 0 with advisories", () => {
  const clean = join(root, "lang", "examples", "date-tile.json");
  const cleanRun = invoke([clean]);
  assert.equal(cleanRun.code, 0, cleanRun.err);
  assert.match(cleanRun.out, /date-tile\.json: valid\n/);

  const advisory = join(root, "lang", "examples", "countdown.json");
  const advisoryRun = invoke([advisory]);
  assert.equal(advisoryRun.code, 0, advisoryRun.err);
  assert.match(advisoryRun.out, /valid with advisories/);
  assert.match(advisoryRun.out, /\[advisory\] appearance-same-both-modes/);
  assert.match(advisoryRun.out, /Fix: /);
});

test("block and repair findings exit 1 with their fix text", () => {
  const dir = tempDir();
  try {
    const blockFile = join(dir, "block.json");
    const repairFile = join(dir, "repair.json");
    writeFileSync(blockFile, JSON.stringify(BLOCK_DESIGN), "utf8");
    writeFileSync(repairFile, JSON.stringify(REPAIR_DESIGN), "utf8");

    const blocked = invoke([blockFile]);
    assert.equal(blocked.code, 1);
    assert.match(blocked.out, /needs repair/);
    assert.match(blocked.out, /\[block\] schema-bad-value/);
    assert.match(blocked.out, /Fix: Correct the reported problem|Fix: Replace the value/);

    const repairable = invoke([repairFile]);
    assert.equal(repairable.code, 1);
    assert.match(repairable.out, /\[repair\] color-raw-hex/);
    assert.match(repairable.out, /Fix: Move the raw hex color into palette and paletteDark/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("--json prints one report for one file and an array for several", () => {
  const dir = tempDir();
  try {
    const valid = join(root, "lang", "examples", "countdown.json");
    const bad = join(dir, "bad.json");
    writeFileSync(bad, JSON.stringify(BLOCK_DESIGN), "utf8");

    const one = invoke([bad, "--json"]);
    assert.equal(one.code, 1);
    const single = JSON.parse(one.out) as CheckReport;
    assert.equal(single.file, bad);
    assert.equal(single.ok, false);
    assert.ok(single.findings.some((finding) => finding.action === "block"));
    assert.equal(typeof single.findings[0].fix, "string");

    const many = invoke([valid, bad, "--json"]);
    assert.equal(many.code, 1);
    const list = JSON.parse(many.out) as CheckReport[];
    assert.equal(list.length, 2);
    assert.equal(list[0].file, valid);
    assert.equal(list[0].ok, true);
    assert.equal(list[1].file, bad);
    assert.equal(list[1].ok, false);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("--now accepts an ISO date and rejects a bad one", () => {
  const valid = join(root, "lang", "examples", "date-tile.json");
  const ok = invoke([valid, "--now", "2026-12-10T09:30:00Z"]);
  assert.equal(ok.code, 0, ok.err);
  const eq = invoke([valid, "--now=2026-12-10T09:30:00Z"]);
  assert.equal(eq.code, 0, eq.err);
  const bad = invoke([valid, "--now", "not-a-date"]);
  assert.equal(bad.code, 2);
  assert.match(bad.err, /not a valid date/);
  const missing = invoke([valid, "--now"]);
  assert.equal(missing.code, 2);
  assert.match(missing.err, /--now needs/);
});

test("usage and parse problems exit 2", () => {
  const dir = tempDir();
  try {
    const noArgs = invoke([]);
    assert.equal(noArgs.code, 2);
    assert.match(noArgs.err, /No design file given/);
    assert.match(noArgs.err, /^Usage:/m);

    const unknown = invoke(["--wat"]);
    assert.equal(unknown.code, 2);
    assert.match(unknown.err, /Unknown option "--wat"/);

    const missingFile = invoke([join(dir, "does-not-exist.json")]);
    assert.equal(missingFile.code, 2);
    assert.match(missingFile.err, /Could not read/);

    const badJson = join(dir, "broken.json");
    writeFileSync(badJson, "{not json", "utf8");
    const parse = invoke([badJson]);
    assert.equal(parse.code, 2);
    assert.match(parse.err, /Could not parse/);

    const help = invoke(["--help"]);
    assert.equal(help.code, 0);
    assert.match(help.out, /^Usage:/);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});
