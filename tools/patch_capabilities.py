#!/usr/bin/env python3
"""Ensure the App Groups capability is registered on the app targets.

XcodeGen emits the entitlements files, which declare
com.apple.security.application-groups, but it does not emit the per-target
SystemCapabilities attributes that Xcode writes when a capability is added
in the GUI. Without them, Xcode's packaging merge (archive and export)
strips application-groups from the signed entitlements even when the
entitlements file declares it and the provisioning profile grants it, so
containerURL(forSecurityApplicationGroupIdentifier:) returns nil on device.

Patches Sill.xcodeproj/project.pbxproj in place (run after `xcodegen`).
Idempotent. Run the offline checks with:

    py tools/patch_capabilities.py --self-test
"""

import re
import sys
from pathlib import Path

TARGETS = ("App", "WidgetExtension", "ScreenTimeMonitor")
CAPABILITY_BLOCK = (
    "SystemCapabilities = {\n"
    "\t\t\t\t\t\tcom.apple.ApplicationGroups = {\n"
    "\t\t\t\t\t\t\tenabled = 1;\n"
    "\t\t\t\t\t\t};\n"
    "\t\t\t\t\t};"
)


def target_uuids(text):
    """Map target name to pbxproj UUID for native targets."""
    found = {}
    for name in TARGETS:
        # XcodeGen emits "isa = PBXNativeTarget;" on the line after "{".
        match = re.search(
            r"([0-9A-F]{24}) /\* " + re.escape(name) + r" \*/ = \{\s*isa = PBXNativeTarget;",
            text,
        )
        if match:
            found[name] = match.group(1)
            continue
        # Fallback: no comment form; match the block by its name field.
        match = re.search(
            r"([0-9A-F]{24})(?: /\*[^*]*\*/)? = \{[^}]*?isa = PBXNativeTarget;[^}]*?\bname = "
            + re.escape(name) + r";",
            text,
            re.DOTALL,
        )
        if match:
            found[name] = match.group(1)
    return found


def brace_span(text, open_index):
    """Return (start, end) of the brace block whose '{' is at open_index.

    end is the index just past the matching '}'. Comments are not parsed;
    pbxproj comments in these blocks carry no braces in practice.
    """
    depth = 0
    for i in range(open_index, len(text)):
        char = text[i]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return open_index, i + 1
    return None


def patch(text):
    """Insert the App Groups capability for each target. Returns (new_text, notes)."""
    notes = []
    uuids = target_uuids(text)
    missing = [name for name in TARGETS if name not in uuids]
    if missing:
        snippet = ""
        idx = text.find("PBXNativeTarget")
        if idx >= 0:
            snippet = text[max(0, idx - 120):idx + 200]
        raise ValueError(
            f"targets not found in pbxproj: {missing}; context around PBXNativeTarget: {snippet!r}"
        )

    # XcodeGen writes per-target attributes only when a non-empty
    # "attributes" map exists; with none, TargetAttributes is absent and
    # must be created inside the project attributes. If XcodeGen ever
    # changes shape, creation still lands correctly (verified by the
    # "capability present in source" guard in main()).
    match = re.search(r"TargetAttributes = \{", text)
    if match:
        span = brace_span(text, match.end() - 1)
        if span is None:
            raise ValueError("unbalanced TargetAttributes block")
        start, end = span
        block = text[start:end]
        for name in TARGETS:
            uuid = uuids[name]
            entry = re.search(re.escape(uuid) + r" = \{", block)
            if entry:
                entry_span = brace_span(block, entry.end() - 1)
                if entry_span is None:
                    raise ValueError(f"unbalanced attributes entry for {name}")
                entry_text = block[entry_span[0]:entry_span[1]]
                if "com.apple.ApplicationGroups" in entry_text:
                    notes.append(f"{name}: already registered")
                    continue
                insert_at = start + entry.end()
                text = text[:insert_at] + "\n\t\t\t\t\t" + CAPABILITY_BLOCK + text[insert_at:]
                notes.append(f"{name}: capability inserted into existing entry")
                return patch(text)
            # No entry for this target yet: append one before the closing brace.
            close = end - 1  # index of the block's final '}'
            entry_text = (
                f"\n\t\t\t\t\t{uuid} = {{\n\t\t\t\t\t\t{CAPABILITY_BLOCK}\n\t\t\t\t\t}};"
            )
            text = text[:close] + entry_text + "\n\t\t\t\t" + text[close:]
            notes.append(f"{name}: capability entry appended")
            return patch(text)
        notes.append("all targets already registered")
        return text, notes

    # No TargetAttributes at all: create it inside the project attributes.
    proj = re.search(r"isa = PBXProject;", text)
    if not proj:
        raise ValueError("PBXProject object not found")
    attrs = re.search(r"attributes = \{", text[proj.end():])
    if not attrs:
        raise ValueError("project attributes block not found")
    open_index = proj.end() + attrs.end() - 1
    entries = "".join(
        "\n\t\t\t\t\t" + uuids[name] + " = {\n\t\t\t\t\t\t" + CAPABILITY_BLOCK + "\n\t\t\t\t\t};"
        for name in TARGETS
    )
    insertion = "\n\t\t\t\tTargetAttributes = {" + entries + "\n\t\t\t\t};"
    text = text[:open_index + 1] + insertion + text[open_index + 1:]
    notes.append("TargetAttributes created for all targets")
    return text, notes


def self_test():
    sample = (
        "AA11BB22CC33DD44EE55FF66 /* App */ = {\n\tisa = PBXNativeTarget;\n"
        "11AA22BB33CC44DD55EE66FF /* WidgetExtension */ = {\n\tisa = PBXNativeTarget;\n"
        "22AA33BB44CC55DD66EE77FF /* ScreenTimeMonitor */ = {\n\tisa = PBXNativeTarget;\n"
        "/* project */\n"
        "99AA88BB77CC66DD55EE44FF /* Project object */ = {\n"
        "\tisa = PBXProject;\n"
        "\tattributes = {\n"
        "\t\tTargetAttributes = {\n"
        "\t\t\tAA11BB22CC33DD44EE55FF66 = {\n"
        "\t\t\t\tCreatedOnToolsVersion = 15.0;\n"
        "\t\t\t};\n"
        "\t\t};\n"
        "\t};\n"
        "};\n"
    )
    patched, _ = patch(sample)
    assert patched.count("com.apple.ApplicationGroups") == len(TARGETS), patched
    assert patched.count("SystemCapabilities") == len(TARGETS), patched
    again, _ = patch(patched)
    assert again == patched, "patch must be idempotent"
    assert "CreatedOnToolsVersion = 15.0;" in patched

    bare = sample.replace(
        "\t\tTargetAttributes = {\n"
        "\t\t\tAA11BB22CC33DD44EE55FF66 = {\n"
        "\t\t\t\tCreatedOnToolsVersion = 15.0;\n"
        "\t\t\t};\n"
        "\t\t};\n",
        "",
    )
    patched2, _ = patch(bare)
    assert patched2.count("com.apple.ApplicationGroups") == len(TARGETS), patched2
    again2, _ = patch(patched2)
    assert again2 == patched2, "patch must be idempotent without TargetAttributes"
    print("self-test passed")
    return 0


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if argv == ["--self-test"]:
        return self_test()
    if len(argv) > 1:
        print("Usage: patch_capabilities.py [--self-test] [project.pbxproj]", file=sys.stderr)
        return 2
    path = Path(argv[0]) if argv else Path("Sill.xcodeproj/project.pbxproj")
    try:
        text = path.read_text()
        patched, notes = patch(text)
    except (OSError, ValueError) as exc:
        print(f"patch_capabilities: {exc}", file=sys.stderr)
        return 1
    if patched != text:
        path.write_text(patched)
    # Guard against silent no-ops (e.g. a future XcodeGen shape change):
    # the capability must be present in the file xcodebuild will read.
    written = path.read_text()
    for name in TARGETS:
        if "com.apple.ApplicationGroups" not in written:
            print(
                f"patch_capabilities: verification failed, capability absent after patch ({name})",
                file=sys.stderr,
            )
            return 1
    if written.count("com.apple.ApplicationGroups") < len(TARGETS):
        print(
            "patch_capabilities: verification failed, capability count "
            f"{written.count('com.apple.ApplicationGroups')} < {len(TARGETS)}",
            file=sys.stderr,
        )
        return 1
    for note in notes:
        print(f"patch_capabilities: {note}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
