// Automatic half of the A3 rubric.
//
// renders: the final design passes the checker with zero errors and the web
//          renderer draws every requested size without an error box or a
//          missing-layout placeholder.
// fits:    the validator reports no fit finding (contrast, content size, or
//          layout geometry).
//
// The two judgment criteria, follows and designed, are scored by a person
// from the screenshots. They stay null in results.json.

import type { CheckResult, Issue } from "../lang/checker.ts";
import { buildContext } from "../lang/context.ts";
import { isFitCode } from "../lang/policy.ts";
import { renderWidget } from "../lang/render.ts";
import { validate } from "../lang/validator.ts";
import type { Size } from "../ai/generate.ts";
import type { RenderScore, RenderSizeResult } from "./types.ts";

// The date used by the gallery and by report screenshots. The real eval run
// also uses this date for scoring so every design is measured the same way.
export const EVAL_NOW = new Date("2026-12-10T09:30:00Z");

const ERROR_BOX_MARK = "#FF3B30";

export function isFitWarning(issue: Issue): boolean {
  return isFitCode(issue.code);
}

export function fitWarnings(warnings: Issue[]): Issue[] {
  return warnings.filter(isFitWarning);
}

export function scoreDesign(
  design: unknown,
  sizes: Size[],
  now: Date = EVAL_NOW,
): { check: CheckResult; rubric: RenderScore } {
  if (design === undefined) {
    const empty: RenderSizeResult = { rendered: false, errorBoxes: false, missingLayout: false };
    const bySize: { [size: string]: RenderSizeResult } = {};
    for (const size of sizes) bySize[size] = { ...empty };
    return {
      check: { ok: false, errors: [], warnings: [] },
      rubric: { renders: false, fits: false, sizes: bySize },
    };
  }

  const result = validate(design, { now });
  let ctx: ReturnType<typeof buildContext>;
  try {
    ctx = buildContext(design, { now });
  } catch {
    ctx = buildContext({}, { now });
  }

  const bySize: { [size: string]: RenderSizeResult } = {};
  let allRendered = true;
  for (const size of sizes) {
    let html = "";
    try {
      html = renderWidget(design, size, { ctx, dark: false });
    } catch {
      html = "";
    }
    const errorBoxes = html.includes(ERROR_BOX_MARK);
    const missingLayout = html.includes(`No ${size} layout`);
    const rendered = html.length > 0 && html.includes('class="sill-widget"') && !errorBoxes && !missingLayout;
    bySize[size] = { rendered, errorBoxes, missingLayout };
    if (!rendered) allRendered = false;
  }

  const fits = fitWarnings(result.warnings).length === 0;
  return {
    check: result,
    rubric: { renders: result.ok && result.errors.length === 0 && allRendered, fits, sizes: bySize },
  };
}
