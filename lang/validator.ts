// Full design validation: the instant checker plus the pure layout pass.
//
// check() stays instant and backwards compatible. validate() adds the
// geometry pass only when the instant checker found no errors, then maps
// every issue through the shared policy table into one Finding shape.

import { check } from "./checker.ts";
import type { CheckResult, Issue } from "./checker.ts";
import { buildContext } from "./context.ts";
import type { Value } from "./expr.ts";
import { layoutFindings } from "./layout.ts";
import { findingFor } from "./policy.ts";
import type { Finding } from "./policy.ts";
import { renderHasErrorBox, renderWidget } from "./render.ts";
import { widgetKitIssues } from "./widgetkit.ts";
import type { Node, WidgetSize } from "./types.ts";

export type ValidateOptions = { now?: Date; web?: { [alias: string]: unknown } };
export type ValidationResult = CheckResult & { findings: Finding[] };

const SIZES: WidgetSize[] = ["small", "medium", "large"];
const DEFAULT_NOW = new Date("2026-12-10T09:30:00Z");

function isObject(value: unknown): value is { [key: string]: unknown } {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function validate(design: unknown, opts?: ValidateOptions): ValidationResult {
  const now = opts?.now ?? DEFAULT_NOW;
  const base = check(design, { now, web: opts?.web });
  const errors: Issue[] = base.errors;
  const warnings: Issue[] = [...base.warnings];

  // Geometry needs a complete, valid design. A broken design gets the
  // instant checker's errors first, so the repair pass is not noisy.
  if (base.errors.length === 0 && isObject(design) && isObject(design["layouts"])) {
    const layouts = design["layouts"];
    let ctx: ReturnType<typeof buildContext>;
    try {
      ctx = buildContext(design, { now, web: opts?.web as { [alias: string]: Value } | undefined });
    } catch {
      ctx = buildContext({}, { now });
    }
    for (const size of SIZES) {
      if (layouts[size] === undefined || layouts[size] === null) continue;
      warnings.push(...widgetKitIssues(layouts[size] as Node, size));
      let html = "";
      try {
        html = renderWidget(design, size, { ctx, dark: false, paths: true });
      } catch {
        continue;
      }
      if (!html.includes('class="sill-widget"') || renderHasErrorBox(html)) continue;
      for (const finding of layoutFindings(html, size)) {
        warnings.push({ path: finding.path, code: finding.code, message: finding.message });
      }
    }
  }

  const findings: Finding[] = [
    ...errors.map((issue) => findingFor(issue, "error")),
    ...warnings.map((issue) => findingFor(issue, "warning")),
  ];

  return {
    ok: errors.length === 0,
    errors,
    warnings,
    findings,
  };
}
