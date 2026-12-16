#!/usr/bin/env python3
"""Check repository contracts without any third-party dependencies.

Run from the repository root:

    python3 tools/check_contracts.py

Checks, in order:

1. Identifier contract: every string value in the ``SillID`` enum in
   ``SillUITests/SillUIHelpers.swift`` is used as an
   ``accessibilityIdentifier`` value in ``App/`` or ``Widget/``. Direct
   literals (including ternary branches), interpolated literals such as a
   size prefix built from an enum raw value, string concatenations, and a
   simple pass-through variable resolved from labelled call-site arguments
   in the same file are recognised. Anything else is reported missing.
2. Project/package sync: every package ``path`` listed under ``packages:``
   in ``project.yml`` exists on disk with a ``Package.swift``, and every
   ``Packages/*/Package.swift`` directory is listed in ``project.yml``.
3. Secret scan: tracked text files (``git ls-files``, with a filesystem
   walk as fallback when git is unavailable) contain no secret-shaped
   tokens: long Stripe secret keys, Supabase ``sb_secret_`` keys,
   service-role JWTs (decoded payload role check), or long values assigned
   to service-role key names. Example configs and the `examples` /
   `lang/fixtures/` fixture directories are excluded; the exclusions are
   listed in the output. Found tokens are
   never printed, only their kind and length.
4. VERIFY inventory: every slash-slash VERIFY comment in code files on
   disk is listed with its count. This is informational and does not fail
   the run unless ``--strict`` is passed.

Exit status is 1 when any hard check fails (missing identifier, package
sync mismatch, secret-shaped token, missing input file), or when
``--strict`` is set and at least one VERIFY comment exists. Otherwise 0.
Usage errors exit 2.
"""

from __future__ import annotations

import argparse
import base64
import json
import re
import subprocess
import sys
from pathlib import Path

# --------------------------------------------------------------------------
# Shared helpers
# --------------------------------------------------------------------------

SKIP_DIR_NAMES = {
    ".git",
    ".build",
    ".swiftpm",
    "node_modules",
    "DerivedData",
    "Pods",
    "Carthage",
}

BINARY_EXTENSIONS = {
    ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".icns",
    ".pdf", ".zip", ".gz", ".tar", ".xz", ".7z",
    ".mp3", ".mp4", ".mov", ".wav",
    ".woff", ".woff2", ".ttf", ".otf",
    ".pyc", ".o", ".a", ".so", ".dylib", ".dll", ".exe",
    ".car", ".heic", ".heif",
}


def rel_posix(path: Path, root: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def read_text(path: Path):
    """Return file text, or None when the file looks binary or unreadable."""
    try:
        data = path.read_bytes()
    except OSError:
        return None
    if b"\x00" in data[:8192]:
        return None
    return data.decode("utf-8", errors="replace")


def line_number_at(text: str, pos: int) -> int:
    return text.count("\n", 0, pos) + 1


def walk_files(root: Path):
    """All files under root, pruning VCS/build/vendor directories."""
    import os

    found = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = sorted(d for d in dirnames if d not in SKIP_DIR_NAMES)
        for name in sorted(filenames):
            found.append(Path(dirpath) / name)
    return found


def tracked_files(root: Path):
    """Files known to git, or a filesystem walk when git is unavailable."""
    try:
        proc = subprocess.run(
            ["git", "-C", str(root), "ls-files", "-z"],
            capture_output=True,
            timeout=60,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return walk_files(root), "filesystem walk (git unavailable)"
    if proc.returncode != 0 or not proc.stdout.strip():
        return walk_files(root), "filesystem walk (git ls-files unavailable)"
    names = proc.stdout.decode("utf-8", errors="replace").split("\x00")
    files = [root / name for name in names if name]
    return files, "git ls-files"


# --------------------------------------------------------------------------
# Swift string scanning (heuristic, tailored to accessibility call sites)
# --------------------------------------------------------------------------

def find_matching(text: str, open_pos: int, open_ch: str, close_ch: str) -> int:
    """Index of the close char matching the open char at open_pos, or -1.

    String contents, line comments, and block comments are skipped. Inside
    a string, a backslash escapes the next character, so interpolation
    parentheses do not disturb the depth count (a string literal nested
    inside an interpolation is not specially handled).
    """
    depth = 0
    i = open_pos
    in_string = False
    in_line_comment = False
    in_block_comment = False
    while i < len(text):
        ch = text[i]
        nxt = text[i + 1] if i + 1 < len(text) else ""
        if in_line_comment:
            if ch == "\n":
                in_line_comment = False
        elif in_block_comment:
            if ch == "*" and nxt == "/":
                in_block_comment = False
                i += 1
        elif in_string:
            if ch == "\\":
                i += 1
            elif ch == '"':
                in_string = False
        else:
            if ch == "/" and nxt == "/":
                in_line_comment = True
                i += 1
            elif ch == "/" and nxt == "*":
                in_block_comment = True
                i += 1
            elif ch == '"':
                in_string = True
            elif ch == open_ch:
                depth += 1
            elif ch == close_ch:
                depth -= 1
                if depth == 0:
                    return i
        i += 1
    return -1


def string_literals(text: str):
    """(start, end_exclusive, raw_content) for each "..." literal in text."""
    results = []
    i = 0
    while i < len(text):
        if text[i] != '"':
            i += 1
            continue
        start = i
        i += 1
        raw_start = i
        closed = False
        while i < len(text):
            ch = text[i]
            if ch == "\\" and i + 1 < len(text) and text[i + 1] == "(":
                end = find_matching(text, i + 1, "(", ")")
                if end == -1:
                    i = len(text)
                    break
                i = end + 1
                continue
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                results.append((start, i + 1, text[raw_start:i]))
                i += 1
                closed = True
                break
            i += 1
        if not closed:
            break
    return results


_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\", "0": "\0"}


def unescape_swift(raw: str) -> str:
    out = []
    i = 0
    while i < len(raw):
        if raw[i] == "\\" and i + 1 < len(raw):
            out.append(_ESCAPES.get(raw[i + 1], raw[i + 1]))
            i += 2
        else:
            out.append(raw[i])
            i += 1
    return "".join(out)


def split_interpolations(raw: str):
    """Split a literal body into text segments around \\(...) interpolations.

    Returns (segments, has_interpolation). With no interpolation there is
    exactly one segment.
    """
    segments = []
    has_interp = False
    i = 0
    seg_start = 0
    while i < len(raw):
        if raw[i] == "\\" and i + 1 < len(raw) and raw[i + 1] == "(":
            has_interp = True
            segments.append(raw[seg_start:i])
            end = find_matching(raw, i + 1, "(", ")")
            if end == -1:
                seg_start = len(raw)
                break
            i = end + 1
            seg_start = i
            continue
        if raw[i] == "\\":
            i += 1
        i += 1
    segments.append(raw[seg_start:])
    return segments, has_interp


def pattern_from_raw(raw: str):
    """Regex for an interpolated literal: fixed text plus a wildcard per hole."""
    segments, _ = split_interpolations(raw)
    parts = []
    for idx, seg in enumerate(segments):
        if idx:
            parts.append(".+")
        parts.append(re.escape(unescape_swift(seg)))
    return re.compile("^" + "".join(parts) + "$")


def has_top_level_plus(arg: str, literals) -> bool:
    """True when a '+' outside string literals sits at nesting depth 0."""
    lit_spans = [(s, e) for s, e, _ in literals]
    depth = 0
    i = 0
    while i < len(arg):
        jumped = False
        for s, e in lit_spans:
            if s <= i < e:
                i = e
                jumped = True
                break
        if jumped:
            continue
        ch = arg[i]
        if ch in "([{":
            depth += 1
        elif ch in ")]}":
            depth -= 1
        elif ch == "+" and depth == 0:
            return True
        i += 1
    return False


# --------------------------------------------------------------------------
# Check 1: identifier contract
# --------------------------------------------------------------------------

SILLID_ENUM_RE = re.compile(r"\benum\s+SillID\b")
SILLID_VALUE_RE = re.compile(r'=\s*"((?:[^"\\]|\\.)*)"')
ACCESSIBILITY_CALL_RE = re.compile(r"\.accessibilityIdentifier\s*\(")
BARE_IDENTIFIER_RE = re.compile(r"^[A-Za-z_]\w*$")


def parse_sill_ids(helpers_path: Path):
    """[(name, value)] from the SillID enum, or (None, error) on failure."""
    text = read_text(helpers_path)
    if text is None:
        return None, f"cannot read {helpers_path}"
    match = SILLID_ENUM_RE.search(text)
    if not match:
        return None, "no `enum SillID` found"
    brace = text.find("{", match.end())
    if brace == -1:
        return None, "SillID enum has no opening brace"
    close = find_matching(text, brace, "{", "}")
    if close == -1:
        return None, "SillID enum block is unterminated"
    block = text[brace:close]
    pairs = []
    seen = set()
    for vm in SILLID_VALUE_RE.finditer(block):
        names = re.findall(r"static\s+let\s+(\w+)", block[:vm.start()])
        name = names[-1] if names else "?"
        value = unescape_swift(vm.group(1))
        if value not in seen:
            seen.add(value)
            pairs.append((name, value))
    if not pairs:
        return None, "SillID enum contains no string values"
    return pairs, None


def resolve_bare_identifier(name: str, file_text: str):
    """Literals bound to a bare variable: labelled args and let/var assigns."""
    values = []
    labelled = re.compile(
        r"\b" + re.escape(name) + r'\s*:\s*"((?:[^"\\]|\\.)*)"'
    )
    assigned = re.compile(
        r"\b(?:let|var)\s+" + re.escape(name) + r'\s*=\s*"((?:[^"\\]|\\.)*)"'
    )
    plain = re.compile(
        r"(?<![\w.])(?:let\s+|var\s+)?" + re.escape(name) + r'\s*=\s*"((?:[^"\\]|\\.)*)"'
    )
    seen = set()
    for regex in (labelled, assigned, plain):
        for m in regex.finditer(file_text):
            raw = m.group(1)
            _, has_interp = split_interpolations(raw)
            if has_interp:
                values.append(("pattern", pattern_from_raw(raw), raw))
            else:
                value = unescape_swift(raw)
                if value not in seen:
                    seen.add(value)
                    values.append(("exact", value, raw))
    return values


def collect_accessibility_values(root: Path):
    """Accessibility identifier values used in App/ and Widget/.

    Returns (exact, patterns, failures) where exact maps a value to
    (kind, location), patterns is a list of (regex, kind, location, source),
    and failures lists directories that could not be read.
    """
    exact = {}
    patterns = []
    failures = []
    swift_files = []
    for dirname in ("App", "Widget"):
        base = root / dirname
        if not base.is_dir():
            failures.append(f"{dirname}/ directory is missing")
            continue
        swift_files.extend(sorted(base.rglob("*.swift")))
    for path in swift_files:
        text = read_text(path)
        if text is None:
            failures.append(f"cannot read {rel_posix(path, root)}")
            continue
        rel = rel_posix(path, root)
        for call in ACCESSIBILITY_CALL_RE.finditer(text):
            open_pos = call.end() - 1
            close_pos = find_matching(text, open_pos, "(", ")")
            if close_pos == -1:
                continue
            arg = text[open_pos + 1:close_pos]
            loc = f"{rel}:{line_number_at(text, call.start())}"
            literals = string_literals(arg)
            stripped = arg.strip()
            if not literals and BARE_IDENTIFIER_RE.match(stripped):
                for kind, payload, raw in resolve_bare_identifier(stripped, text):
                    if kind == "exact":
                        exact.setdefault(payload, (f"indirect via `{stripped}`", loc))
                    else:
                        patterns.append(
                            (payload, f"indirect interpolated via `{stripped}`", loc, raw)
                        )
                continue
            if literals and has_top_level_plus(arg, literals):
                spans = [(s, e, raw) for s, e, raw in literals]
                # Rebuild the expression with each literal inlined as its
                # segments and every other operand as a wildcard.
                rebuilt = []
                last = 0
                ordered = sorted(spans)
                for idx, (s, e, raw) in enumerate(ordered):
                    between = arg[last:s]
                    if "+" in between:
                        rebuilt.append(".+")
                    segs, has_interp = split_interpolations(raw)
                    for j, seg in enumerate(segs):
                        if j:
                            rebuilt.append(".+")
                        rebuilt.append(re.escape(unescape_swift(seg)))
                    last = e
                if "+" in arg[last:]:
                    rebuilt.append(".+")
                regex = re.compile("^" + "".join(rebuilt) + "$")
                patterns.append((regex, "concatenated", loc, arg.strip()[:80]))
                continue
            for _, _, raw in literals:
                _, has_interp = split_interpolations(raw)
                if has_interp:
                    patterns.append(
                        (pattern_from_raw(raw), "interpolated", loc, raw[:80])
                    )
                else:
                    exact.setdefault(unescape_swift(raw), ("literal", loc))
    return exact, patterns, failures


def check_identifiers(root: Path, failures_total: int):
    print("[1] Identifier contract: SillID values -> accessibilityIdentifier in App/, Widget/")
    helpers = root / "SillUITests" / "SillUIHelpers.swift"
    pairs, error = parse_sill_ids(helpers)
    if pairs is None:
        print(f"  FAIL: {error} (expected {rel_posix(helpers, root)})")
        return failures_total + 1
    exact, patterns, scan_failures = collect_accessibility_values(root)
    for failure in scan_failures:
        print(f"  FAIL: {failure}")
        failures_total += 1
    print(
        f"  SillID values: {len(pairs)}; accessibilityIdentifier coverage: "
        f"{len(exact)} exact value(s), {len(patterns)} interpolated/concatenated pattern(s)"
    )
    missing = []
    for name, value in pairs:
        if value in exact:
            kind, loc = exact[value]
            print(f"  OK      {value} ({name}; {kind} at {loc})")
            continue
        matched = None
        for regex, kind, loc, _src in patterns:
            if regex.match(value):
                matched = (kind, loc)
                break
        if matched:
            print(f"  OK      {value} ({name}; {matched[0]} at {matched[1]})")
        else:
            missing.append((name, value))
            print(f"  MISSING {value} ({name}; no accessibilityIdentifier value in App/ or Widget/)")
    if missing:
        print(f"  Result: FAIL ({len(missing)} of {len(pairs)} SillID values missing)")
        failures_total += len(missing)
    else:
        print(f"  Result: PASS ({len(pairs)}/{len(pairs)} SillID values present)")
    return failures_total


# --------------------------------------------------------------------------
# Check 2: project / package sync
# --------------------------------------------------------------------------

PROJECT_PATH_RE = re.compile(r"""\bpath\s*:\s*["']?([^"'\s,}]+)""")


def parse_project_package_paths(project_text: str):
    """Package paths listed under the top-level `packages:` mapping."""
    paths = []
    in_packages = False
    packages_indent = 0
    for line in project_text.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(line) - len(line.lstrip(" "))
        if not in_packages:
            if re.match(r"^packages\s*:\s*(#.*)?$", line):
                in_packages = True
                packages_indent = indent
            continue
        if indent <= packages_indent:
            break
        match = PROJECT_PATH_RE.search(line)
        if match:
            raw = match.group(1).strip().rstrip(",")
            if raw and raw not in paths:
                paths.append(raw)
    return paths


def normalize_rel(path_str: str) -> str:
    normalized = path_str.replace("\\", "/").strip()
    while normalized.startswith("./"):
        normalized = normalized[2:]
    return normalized.rstrip("/")


def check_packages(root: Path, failures_total: int):
    print("[2] Project/package sync: project.yml packages <-> Packages/*/Package.swift")
    project_path = root / "project.yml"
    project_text = read_text(project_path)
    if project_text is None:
        print(f"  FAIL: cannot read {rel_posix(project_path, root)}")
        return failures_total + 1
    listed = [normalize_rel(p) for p in parse_project_package_paths(project_text)]
    disk = []
    packages_dir = root / "Packages"
    if packages_dir.is_dir():
        for manifest in sorted(packages_dir.glob("*/Package.swift")):
            disk.append(rel_posix(manifest.parent, root))
    listed_set = set(listed)
    disk_set = set(disk)
    problems = 0
    for rel in listed:
        target = root / rel
        if (target / "Package.swift").is_file():
            print(f"  OK      listed {rel} exists with Package.swift")
        elif target.is_dir():
            print(f"  FAIL    listed {rel} exists but has no Package.swift")
            problems += 1
        else:
            print(f"  FAIL    listed {rel} does not exist on disk")
            problems += 1
    for rel in disk:
        if rel not in listed_set:
            print(f"  FAIL    {rel} has Package.swift but is not listed in project.yml")
            problems += 1
    print(
        f"  project.yml lists {len(listed)} package path(s); "
        f"disk has {len(disk)} Packages/*/Package.swift directorie(s)"
    )
    if problems:
        print(f"  Result: FAIL ({problems} mismatch(es))")
    else:
        print("  Result: PASS")
    return failures_total + problems


# --------------------------------------------------------------------------
# Check 3: secret scan
# --------------------------------------------------------------------------

STRIPE_SECRET_RE = re.compile(r"\bsk_(?:live|test)_[A-Za-z0-9]{16,}\b")
SUPABASE_SECRET_RE = re.compile(r"\bsb_secret_[A-Za-z0-9_\-]{20,}\b")
JWT_RE = re.compile(r"\beyJ[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\.[A-Za-z0-9_\-]{10,}\b")
SERVICE_ROLE_ASSIGN_RE = re.compile(
    r"(?i)\b(?:SUPABASE_)?SERVICE[_-]?ROLE(?:_KEY)?\b\s*[:=]\s*[\"']?([A-Za-z0-9_\-\.]{32,})"
)

SECRET_PATTERN_DESCRIPTIONS = [
    "Stripe secret keys: sk_live_/sk_test_ followed by 16+ alphanumeric chars",
    "Supabase secret keys: sb_secret_ followed by 20+ key chars",
    "service-role JWTs: three-part eyJ tokens whose decoded payload role is service_role",
    "service-role assignments: SERVICE_ROLE(_KEY) =/: a 32+ char token value",
]

EXCLUSION_RULES = [
    "example configs: basename is Config.example* or contains .example.",
    "fixture directories: an \"examples\" path segment, or \"lang/fixtures/\"",
    "binary files: NUL byte in the first 8192 bytes or a binary extension",
]


def exclusion_reason(rel: str):
    parts = rel.split("/")
    basename = parts[-1]
    if basename.startswith("Config.example") or ".example." in basename:
        return "example config"
    if basename.endswith(".example"):
        return "example config"
    if rel.startswith("lang/fixtures/"):
        return "fixture directory"
    if "examples" in {part.lower() for part in parts[:-1]}:
        return "fixture directory"
    return None


def jwt_role(token: str):
    """Decoded payload role claim of a JWT, or None when undecodable."""
    segments = token.split(".")
    if len(segments) != 3:
        return None
    payload = segments[1]
    payload += "=" * (-len(payload) % 4)
    try:
        decoded = base64.urlsafe_b64decode(payload.encode("ascii"))
        data = json.loads(decoded.decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        return None
    if isinstance(data, dict):
        role = data.get("role")
        return role if isinstance(role, str) else None
    return None


_PLACEHOLDER_MARKERS = ("your", "example", "placeholder", "xxxx", "todo", "changeme", "...")


def looks_like_placeholder(token: str) -> bool:
    lowered = token.lower()
    if any(marker in lowered for marker in _PLACEHOLDER_MARKERS):
        return True
    if set(token) <= set(lowered[:1]) and len(token) > 4:
        return True
    return len(set(token)) <= 2


def scan_text_for_secrets(text: str, rel: str):
    """[(line, label, token_length)] for secret-shaped tokens in text."""
    findings = []
    for lineno, line in enumerate(text.splitlines(), 1):
        for m in STRIPE_SECRET_RE.finditer(line):
            findings.append((lineno, "stripe secret key (sk_live/sk_test)", len(m.group(0))))
        for m in SUPABASE_SECRET_RE.finditer(line):
            findings.append((lineno, "supabase secret key (sb_secret_)", len(m.group(0))))
        for m in JWT_RE.finditer(line):
            if jwt_role(m.group(0)) == "service_role":
                findings.append((lineno, "service-role JWT", len(m.group(0))))
        for m in SERVICE_ROLE_ASSIGN_RE.finditer(line):
            token = m.group(1)
            if looks_like_placeholder(token):
                continue
            findings.append((lineno, "service-role key assignment", len(token)))
    return findings


def check_secrets(root: Path, failures_total: int):
    print("[3] Secret scan: tracked text files")
    print("  Patterns (token values are never printed):")
    for desc in SECRET_PATTERN_DESCRIPTIONS:
        print(f"    - {desc}")
    print("  Exclusions:")
    for rule in EXCLUSION_RULES:
        print(f"    - {rule}")
    files, source = tracked_files(root)
    scanned = 0
    binary_skipped = 0
    missing = 0
    excluded = {}  # rel -> reason
    findings = []
    for path in files:
        rel = rel_posix(path, root)
        if path.suffix.lower() in BINARY_EXTENSIONS:
            binary_skipped += 1
            continue
        reason = exclusion_reason(rel)
        if reason:
            excluded[rel] = reason
            continue
        if not path.is_file():
            missing += 1
            continue
        text = read_text(path)
        if text is None:
            binary_skipped += 1
            continue
        scanned += 1
        for lineno, label, length in scan_text_for_secrets(text, rel):
            findings.append((rel, lineno, label, length))
    print(
        f"  Source: {source}; scanned {scanned} text file(s); "
        f"skipped {binary_skipped} binary file(s); {missing} tracked path(s) missing on disk"
    )
    if excluded:
        print(f"  Excluded files ({len(excluded)}):")
        for rel in sorted(excluded):
            print(f"    excluded {rel} ({excluded[rel]})")
    else:
        print("  Excluded files: none matched the exclusion rules")
    for rel, lineno, label, length in findings:
        print(f"  FAIL    {rel}:{lineno} {label} ({length} chars)")
    if findings:
        print(f"  Result: FAIL ({len(findings)} secret-shaped token(s))")
    else:
        print("  Result: PASS (no secret-shaped tokens in scanned files)")
    return failures_total + len(findings)


# --------------------------------------------------------------------------
# Check 4: VERIFY inventory (informational unless --strict)
# --------------------------------------------------------------------------

VERIFY_RE = re.compile(r"//+\s*VERIFY\s*:")
VERIFY_EXTENSIONS = {
    ".swift", ".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs",
    ".py", ".go", ".kt", ".kts", ".java", ".cs",
    ".cpp", ".cc", ".c", ".h", ".hpp", ".mm", ".m", ".rs", ".scala",
}


def _verify_outside_string(line: str) -> bool:
    """True when a VERIFY marker on the line is not inside a "..." string."""
    for match in VERIFY_RE.finditer(line):
        prefix = line[:match.start()]
        quotes = 0
        i = 0
        while i < len(prefix):
            if prefix[i] == "\\":
                i += 1
            elif prefix[i] == '"':
                quotes += 1
            i += 1
        if quotes % 2 == 0:
            return True
    return False


def collect_verify_comments(root: Path):
    """[(rel, line, trimmed_text)] for VERIFY comments in code files on disk."""
    entries = []
    for path in walk_files(root):
        if path.suffix.lower() not in VERIFY_EXTENSIONS:
            continue
        text = read_text(path)
        if text is None:
            continue
        rel = rel_posix(path, root)
        for lineno, line in enumerate(text.splitlines(), 1):
            if _verify_outside_string(line):
                trimmed = line.strip()
                if len(trimmed) > 160:
                    trimmed = trimmed[:157] + "..."
                entries.append((rel, lineno, trimmed))
    entries.sort()
    return entries


def check_verify(root: Path, strict: bool, failures_total: int):
    print("[4] VERIFY inventory: slash-slash VERIFY comments in code files (informational)")
    entries = collect_verify_comments(root)
    print(f"  Count: {len(entries)}")
    for rel, lineno, trimmed in entries:
        print(f"  {rel}:{lineno}: {trimmed}")
    if strict and entries:
        print(f"  Result: FAIL (--strict and {len(entries)} VERIFY comment(s) present)")
        return failures_total + 1
    print("  Result: PASS" + (" (strict)" if strict else " (informational; pass --strict to fail on any)"))
    return failures_total


# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------

def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        description="Check identifier, package-sync, secret, and VERIFY contracts."
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="also fail when VERIFY comments are present",
    )
    parser.add_argument(
        "--root",
        default=None,
        help="repository root (default: parent directory of tools/)",
    )
    args = parser.parse_args(argv)
    if args.root:
        root = Path(args.root).resolve()
    else:
        root = Path(__file__).resolve().parent.parent
    if not root.is_dir():
        print(f"error: repository root {root} is not a directory", file=sys.stderr)
        return 2
    print(f"Contract checks rooted at {root}")
    failures = 0
    failures = check_identifiers(root, failures)
    failures = check_packages(root, failures)
    failures = check_secrets(root, failures)
    failures = check_verify(root, args.strict, failures)
    if failures:
        print(f"Summary: FAIL ({failures} failure(s))")
        return 1
    print("Summary: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
