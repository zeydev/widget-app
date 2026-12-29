// Check policy: one shape and one action/fix table for every check issue.
//
// The checker and layout pass emit plain Issue records. validate() turns
// them into Findings with a severity, an action (block, repair, or advisory),
// and a concrete fix. The same policy drives the repair prompt, the studio
// panel, eval fit scoring, and the widget-check CLI.

import type { Issue } from "./checker.ts";

export type FindingAction = "block" | "repair" | "advisory";
export type FindingSeverity = "error" | "warning";

export type Finding = {
  code: string;
  severity: FindingSeverity;
  path: string;
  message: string;
  fix: string;
  action: FindingAction;
};

export const GEOMETRY_CODES: readonly string[] = [
  "text-clipped",
  "text-ellipsis",
  "content-overflow",
  "content-off-canvas",
  "text-collision",
];

export const STRUCTURAL_CODES: ReadonlySet<string> = new Set([
  "scene-stripes",
  "path-jagged",
  "foreach-axis",
]);

/** Warnings that must be repaired but are not fit failures. */
export const REPAIR_CODES: ReadonlySet<string> = new Set([
  "state-never-set",
  "state-not-daily",
  "zone-label",
  "countdown-days",
  "fixed-next",
  "all-day-time",
  "count-without-access",
  "fixed-day",
  "empty-not-handled",
  "symbol-unknown",
  "live-value-blank",
  "arc-lopsided",
  "moon-fixed",
  "needle-off-centre",
  "typed-live",
  "scene-stripes",
  "path-jagged",
  "foreach-axis",
  "color-raw-hex",
]);

const ADVISORY_CODES: ReadonlySet<string> = new Set([
  "text-overflow",
  "symbol-contrast-low",
  "appearance-same-both-modes",
  "arc-empty",
  "arc-hairline",
  "path-hairline",
  "shape-empty",
  "scene-tree-fruit",
  "scene-tree-row",
]);

const FIT_CODES: ReadonlySet<string> = new Set([
  "content-too-tall",
  "content-too-wide",
  ...GEOMETRY_CODES,
]);

/** Fit findings drive the fit repair loop and the eval fits score. */
export function isFitCode(code: string): boolean {
  return code.startsWith("contrast") || FIT_CODES.has(code);
}

export function isGeometryCode(code: string): boolean {
  return GEOMETRY_CODES.includes(code);
}

export function isStructuralCode(code: string): boolean {
  return STRUCTURAL_CODES.has(code);
}

export function isAdvisoryCode(code: string): boolean {
  return ADVISORY_CODES.has(code);
}

const FIXES: { [code: string]: string } = {
  // Layout geometry and fit.
  "text-clipped":
    "Shorten the flagged text, lower its font size, or give its frame and stack more vertical room so no line is cut off.",
  "text-ellipsis":
    "Shorten the flagged text, lower its font size, widen its frame or row, or reduce tracking so it fits without an ellipsis.",
  "content-overflow":
    "Make the flagged container taller or wider, tighten spacing, or show less content inside it so its children stay within its bounds.",
  "content-off-canvas":
    "Move or shrink the flagged element and its container so it stays inside the widget canvas.",
  "text-collision":
    "Give the overlapping text nodes separate vertical space by shortening the text, lowering font sizes, or reducing spacing and rows.",
  "content-too-tall":
    "Remove enough vertical content or tighten spacing and padding so the stack fits the canvas. If rows overflow, show fewer foreach rows and update the \"N more\" count.",
  "content-too-wide":
    "Narrow fixed-width children, gaps, or padding until the row fits the requested width.",
  "contrast-low":
    "Darken or lighten the flagged text color, or change its background, until contrast clears the threshold in both light and dark modes.",
  "contrast-gradient":
    "Bring the gradient stops closer in brightness or place text over a solid area so contrast stays readable.",

  // Palette.
  "color-raw-hex":
    "Move the raw hex color into palette and paletteDark under a name, then use that palette name in the layout.",
  "palette-missing-in-mode":
    "Add the named color to both palette and paletteDark, or replace the name with one defined in both palettes.",
  "palette-unknown-color":
    "Use a color defined in palette, or add the missing color to the palette.",

  // Structural warnings.
  "scene-stripes":
    "Replace full-width horizontal bands with depth planes: a gradient sky, staggered ridges, one focal element, and a foreground occluder.",
  "path-jagged":
    "Replace straight line peaks in the filled path with quad or curve segments so ridges and waves read smooth.",
  "foreach-axis":
    "Move the decorative foreach into an hstack so its ticks or dots form one horizontal row instead of stacking vertically.",

  // Semantic warnings that must be repaired.
  "state-never-set":
    "Remove the unused state key, or add a button that sets it so the widget never shows an empty dead value.",
  "state-not-daily":
    "Rename the key to end in Today wherever it is read and written, so its value resets each day.",
  "zone-label":
    "Remove the UTC or GMT label from the text; dateFormat already shows the user's local time.",
  "countdown-days":
    "Use daysUntil(\"YYYY-MM-DD\") for the calendar day count, and show words instead of a number when it is zero or less.",
  "fixed-next":
    "Use upcoming(...) with the list and date field so the widget reads the next upcoming row instead of one fixed index.",
  "all-day-time":
    "Use the all-day ternary and show words such as \"All day\" instead of 12:00 AM for all-day events.",
  "count-without-access":
    "Gate the count on hasAccess and show a plain message saying what to allow when access is missing.",
  "fixed-day":
    "Map the whole daily list and work out the row from the date instead of using a fixed index.",
  "empty-not-handled":
    "Guard the empty or null fields and show a plain empty-state message when there is nothing to show.",
  "symbol-unknown":
    "Use a known SF Symbol name from the known list, or draw a shape the renderer can show.",
  "live-value-blank":
    "Fix the expression path or formatting so the live value shows a real value with the sample data.",
  "arc-lopsided":
    "Center the sun arc around the top so its start and end sit at the same height.",
  "moon-fixed":
    "Choose the moon symbol from the live phase with one conditional expression instead of a fixed crescent.",
  "needle-off-centre":
    "Give the gauge zstack, arc, and needle the same square frame, set the arc center to 0.5, 0.5, and center the needle on the arc.",
  "typed-live":
    "Show the live value from the binding instead of typing a fixed number that will not update.",

  // Advisory warnings.
  "text-overflow":
    "Preview the widget; if the text really truncates, shorten it, lower its font size, or widen its frame.",
  "symbol-contrast-low":
    "If the symbol looks faint, strengthen its color or its background; otherwise no change is needed.",
  "appearance-same-both-modes":
    "Optionally make paletteDark visibly different from palette so light and dark widgets do not look identical.",
  "shape-empty":
    "Give the shape a fill or stroke, or remove it if it is unused decoration.",
  "arc-hairline":
    "If the arc looks too thin, raise strokeWidth to at least 2.5pt or remove the stroke.",
  "arc-empty":
    "Give the arc a stroke or marker, or remove it if it is unused decoration.",
  "path-hairline":
    "If the path looks too thin, raise strokeWidth to at least 2.5pt or remove the stroke.",
  "scene-tree-fruit":
    "If the tree reads wrong, use a vine or bush subject instead of fruit dots in a tree canopy.",
  "scene-tree-row":
    "If the scene looks repetitive, keep at most one background tree and use bushes, vines, or beds for the rest.",

  // Common schema and binding errors.
  "schema-missing-field": "Add the missing field at the reported path with a valid value.",
  "schema-unknown-field": "Remove the unknown field at the reported path.",
  "schema-wrong-type": "Replace the value at the reported path with the type named in the message.",
  "schema-bad-value": "Replace the value at the reported path with one of the valid values named in the message.",
  "schema-bad-color": "Use #RRGGBB, #RRGGBBAA, or a palette name.",
  "sizes-missing": "Add the requested layout size or keep the requested sizes in layouts.",
  "sizes-extra": "Remove the layout size that was not requested.",
  "output-not-json": "Return exactly one complete JSON object with no prose or fences.",
  "limit-nodes": "Reduce the number of nodes in the design to the stated limit.",
  "limit-depth": "Flatten the nested structure to stay within the depth limit.",
  "limit-children": "Reduce the number of children in the stack to the stated limit.",
  "limit-string": "Shorten the string to the stated limit.",
  "limit-palette": "Use fewer palette entries, at most the stated limit.",
  "limit-data-keys": "Reduce the number of keys in the data object to the stated limit.",
  "limit-data-items": "Reduce the number of data array items to the stated limit.",
  "limit-gradient-stops": "Use no more gradient stops than the stated limit.",
  "limit-path-commands": "Simplify the path to no more commands than the stated limit.",
  "limit-list-items": "Show fewer foreach items, at most the stated limit.",
  "lock-node": "Replace the flagged node in the Lock Screen layout with what its message suggests.",
  "lock-color": "In the Lock Screen layout use only primary, secondary and faint, with no opacity, blur or fill behind everything.",
  "lock-too-small": "Raise the flagged size in the Lock Screen layout to the value named in the message, and show less if it no longer fits.",
  "lock-on-fill": "Make the fill behind the text faint, or move the text off the fill.",
  "limit-text-size": "Lower the text size to the stated maximum.",
  "text-too-small": "Raise the text size to at least the minimum readable size.",
  "unknown-asset": "Use a bundled asset name or an image ref that the app can load.",
  "image-source": "Give the image exactly one of asset or ref.",
  "art-invalid": "Fix the art SVG to use only the supported shapes, paths, clips, and gradients within limits.",
  "arc-sweep": "Give the arc a positive sweep of at most 360 degrees.",
  "foreach-non-array": "Make the foreach items expression a list or remove the loop.",
};

const PREFIX_FIXES: [RegExp, string][] = [
  [/^expr-/, "Fix the expression at the reported path, or add the missing binding or data field it names."],
  [/^.*-missing-binding$/, "Add the binding named in the message, or stop reading that binding's fields."],
  [/^limit-/, "Reduce the value or count at the reported path to the stated limit."],
];

function fallbackFix(issue: Issue, action: FindingAction): string {
  if (action === "advisory") return "Review the warning and fix it only if it affects the widget's meaning or look.";
  if (action === "repair") return "Fix the reported issue at the reported path so the widget fits and shows real data.";
  return "Correct the reported problem at the reported path, then re-check the design.";
}

export function fixFor(issue: Issue, action: FindingAction): string {
  const exact = FIXES[issue.code];
  if (exact !== undefined) return exact;
  if (isFitCode(issue.code)) {
    return "Resize, shorten, or simplify the flagged content until it fits inside the widget without clipping or collisions.";
  }
  for (const [pattern, fix] of PREFIX_FIXES) {
    if (pattern.test(issue.code)) return fix;
  }
  return fallbackFix(issue, action);
}

export function policyAction(code: string, severity: FindingSeverity): FindingAction {
  if (severity === "error") return "block";
  if (isFitCode(code) || REPAIR_CODES.has(code)) return "repair";
  return "advisory";
}

export function findingFor(issue: Issue, severity: FindingSeverity): Finding {
  const action = policyAction(issue.code, severity);
  return {
    code: issue.code,
    severity,
    path: issue.path,
    message: issue.message,
    fix: fixFor(issue, action),
    action,
  };
}

function isFinding(value: Issue | Finding): value is Finding {
  const candidate = value as Partial<Finding>;
  return candidate.severity === "error" || candidate.severity === "warning"
    ? typeof candidate.action === "string" && typeof candidate.fix === "string"
    : false;
}

function plainSeverity(code: string): FindingSeverity {
  return isFitCode(code) || REPAIR_CODES.has(code) || ADVISORY_CODES.has(code) ? "warning" : "error";
}

/** Accepts either a policy Finding or a plain Issue (errors by default). */
export function resolveFinding(issue: Issue | Finding, fallbackSeverity?: FindingSeverity): Finding {
  if (isFinding(issue)) return issue;
  return findingFor(issue, fallbackSeverity ?? plainSeverity(issue.code));
}

export type FindingGroup = {
  action: FindingAction;
  fix: string;
  findings: Finding[];
};

const ACTION_ORDER: FindingAction[] = ["block", "repair", "advisory"];

/** Groups findings that share an action and fix text, most serious first. */
export function groupFindings(
  issues: readonly (Issue | Finding)[],
  fallbackSeverity?: FindingSeverity,
): FindingGroup[] {
  const groups = new Map<string, FindingGroup>();
  for (const raw of issues) {
    const finding = resolveFinding(raw, fallbackSeverity);
    const key = `${finding.action}|${finding.fix}`;
    const group = groups.get(key);
    if (group === undefined) {
      groups.set(key, { action: finding.action, fix: finding.fix, findings: [finding] });
    } else {
      group.findings.push(finding);
    }
  }
  return [...groups.values()].sort(
    (a, b) => ACTION_ORDER.indexOf(a.action) - ACTION_ORDER.indexOf(b.action),
  );
}

/** True when the design needs work before it is accepted: any block or repair finding. */
export function hasActionableFindings(findings: readonly Finding[]): boolean {
  return findings.some((finding) => finding.action === "block" || finding.action === "repair");
}
