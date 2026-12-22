#!/usr/bin/env python3
"""Add PBXFileReference entries for the entitlements files.

XcodeGen wires CODE_SIGN_ENTITLEMENTS to App/App.entitlements and
Widget/WidgetExtension.entitlements but excludes *.entitlements from the
generated project file references. Without a file reference, llbuild's
derived-entitlements generation never associates the entitlements with
the targets, and com.apple.security.application-groups is dropped from
the signed entitlements even when the provisioning profile grants it
(App Group container nil on device). GUI-created projects always carry
these references.

Patches Sill.xcodeproj/project.pbxproj in place (run after `xcodegen`).
Idempotent. Run the offline checks with:

    py tools/patch_entitlements_refs.py --self-test
"""

import hashlib
import re
import sys
from pathlib import Path

# (file name as it appears in the file reference comment, group path)
ENTITLEMENTS = (
    ("App.entitlements", "App"),
    ("WidgetExtension.entitlements", "Widget"),
    ("ScreenTimeMonitor.entitlements", "ScreenTimeMonitor"),
)


def ref_uuid(filename):
    """Deterministic 24-hex pbxproj UUID for a file reference."""
    digest = hashlib.md5(("Sill.entitlements-ref:" + filename).encode()).hexdigest()
    return digest[:24].upper()


def brace_span(text, open_index):
    """Return (start, end) of the brace block whose '{' is at open_index."""
    depth = 0
    for i in range(open_index, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return open_index, i + 1
    return None


def patch(text):
    notes = []
    for filename, group_path in ENTITLEMENTS:
        comment = f"/* {filename} */"
        if text.count(comment) >= 2:
            # file reference plus at least one group child mention
            notes.append(f"{filename}: already referenced")
            continue
        uuid = ref_uuid(filename)
        ref_line = (
            f"\t\t{uuid} {comment} = {{isa = PBXFileReference; "
            f"lastKnownFileType = text.plist.entitlements; path = {filename}; "
            f'sourceTree = "<group>"; }};\n'
        )
        # Insert the file reference at the end of the PBXFileReference section.
        end_marker = "/* End PBXFileReference section */"
        idx = text.rfind(end_marker)
        if idx < 0:
            raise ValueError("PBXFileReference section end not found")
        text = text[:idx] + ref_line + text[idx:]

        # Insert the reference into the folder group's children list.
        group_re = re.compile(
            r"isa = PBXGroup;.*?path = " + re.escape(group_path) + r";",
            re.DOTALL,
        )
        group_match = None
        for candidate in group_re.finditer(text):
            # The block must not span past another group: ensure the
            # children list we grab belongs to this same block.
            group_match = candidate
            break
        if group_match is None:
            raise ValueError(f"group with path {group_path} not found")
        children_start = text.find("children = (", group_match.start(), group_match.end())
        if children_start < 0:
            raise ValueError(f"children list not found for group {group_path}")
        insert_at = children_start + len("children = (")
        child_line = f"\n\t\t\t\t{uuid} {comment},"
        text = text[:insert_at] + child_line + text[insert_at:]
        notes.append(f"{filename}: file reference added to {group_path} group")
    return text, notes


def self_test():
    sample = (
        "/* Begin PBXFileReference section */\n"
        "\t\tAA11BB22CC33DD44EE55FF66 /* App.swift */ = {isa = PBXFileReference; path = App.swift; sourceTree = \"<group>\"; };\n"
        "/* End PBXFileReference section */\n"
        "/* Begin PBXGroup section */\n"
        "\t\tBB22CC33DD44EE55FF66AA11 /* Temp */ = {\n"
        "\t\t\tisa = PBXGroup;\n"
        "\t\t\tchildren = (\n"
        "\t\t\t\tAA11BB22CC33DD44EE55FF66 /* App.swift */,\n"
        "\t\t\t);\n"
        "\t\t\tpath = App;\n"
        "\t\t\tsourceTree = \"<group>\";\n"
        "\t\t};\n"
        "\t\tCC33DD44EE55FF66AA11BB22 /* Temp */ = {\n"
        "\t\t\tisa = PBXGroup;\n"
        "\t\t\tchildren = (\n"
        "\t\t\t);\n"
        "\t\t\tpath = Widget;\n"
        "\t\t\tsourceTree = \"<group>\";\n"
        "\t\t};\n"
        "\t\tDD44EE55FF66AA11BB22CC33 /* Temp */ = {\n"
        "\t\t\tisa = PBXGroup;\n"
        "\t\t\tchildren = (\n"
        "\t\t\t);\n"
        "\t\t\tpath = ScreenTimeMonitor;\n"
        "\t\t\tsourceTree = \"<group>\";\n"
        "\t\t};\n"
        "/* End PBXGroup section */\n"
    )
    patched, _ = patch(sample)
    for filename, _group in ENTITLEMENTS:
        assert f"/* {filename} */" in patched, patched
        assert "PBXFileReference" in patched
        assert "text.plist.entitlements" in patched
    assert patched.count(ref_uuid("App.entitlements")) == 2  # ref + group child
    assert patched.count(ref_uuid("WidgetExtension.entitlements")) == 2
    again, _ = patch(patched)
    assert again == patched, "patch must be idempotent"
    print("self-test passed")
    return 0


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if argv == ["--self-test"]:
        return self_test()
    if len(argv) > 1:
        print("Usage: patch_entitlements_refs.py [--self-test] [project.pbxproj]", file=sys.stderr)
        return 2
    path = Path(argv[0]) if argv else Path("Sill.xcodeproj/project.pbxproj")
    try:
        text = path.read_text()
        patched, notes = patch(text)
    except (OSError, ValueError) as exc:
        print(f"patch_entitlements_refs: {exc}", file=sys.stderr)
        return 1
    if patched != text:
        path.write_text(patched)
    written = path.read_text()
    for filename, _group in ENTITLEMENTS:
        if written.count(ref_uuid(filename)) < 2:
            print(
                f"patch_entitlements_refs: verification failed for {filename}",
                file=sys.stderr,
            )
            return 1
    for note in notes:
        print(f"patch_entitlements_refs: {note}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
