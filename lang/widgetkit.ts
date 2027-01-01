import type { Issue } from "./checker.ts";
import type { Node, WidgetSize } from "./types.ts";

/** Run after schema checks. WidgetView wraps the entire modified node in
 * Button(intent:), including its overlay, and treats the symbol as decoration when text is present. */
export function widgetKitIssues(root: Node, size: WidgetSize): Issue[] {
  const issues: Issue[] = [];
  function visit(node: Node, path: string, insideButton: boolean) {
    if (node.type === "button") {
      if (insideButton) {
        issues.push({ path, code: "widget-button-nested", message: "A button inside another button cannot offer an independent tap." });
      }
      if (!node.label?.trim()) {
        issues.push({ path, code: "widget-button-label", message: "This button has no action label. VoiceOver can only describe the symbol." });
      }
      // Only repair explicit, severely constrained frames. Intrinsic size
      // depends on SwiftUI's font metrics and the surrounding layout.
      const f = node.frame;
      if (f && [f.width ?? f.maxWidth, f.height ?? f.maxHeight].some(n => typeof n === "number" && n < 24)) {
        issues.push({ path: path + ".frame", code: "widget-button-target", message: "The button frame limits a tap dimension to less than 24 points." });
      }
    }
    if (node.type === "vstack" || node.type === "hstack" || node.type === "zstack") {
      node.children.forEach((child, i) => visit(child, path + ".children[" + i + "]", insideButton));
    }
    if (node.type === "foreach") visit(node.child, path + ".child", insideButton);
    if (node.overlay) visit(node.overlay, path + ".overlay", insideButton || node.type === "button");
  }
  visit(root, "layouts." + size, false);
  return issues;
}
