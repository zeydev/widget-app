#!/usr/bin/env python3
"""Build/check the local package dependency graph and select affected packages.

Sources of truth (parsed, not hardcoded):

  - Packages/*/Package.swift -- .package(path:) gives local package edges,
    .package(url:) is recorded as an external dependency, and plain string
    target dependencies that name a local package are merged in.
  - project.yml -- the packages: map plus, per target, its package/target
    dependencies and its source roots.

Graph nodes are the local packages plus the XcodeGen targets (App,
WidgetExtension, SillUITests). An edge points from a node to each local
node it directly depends on, so App depends on every package and on
WidgetExtension, and UXKit depends on DesignKit and NotifyKit because
its manifest says so. Reverse edges ("dependents") say who breaks when
a node changes; see "CI speed" in AGENTS.md.

Only the standard library is used, so the same parser runs on Windows
and macOS without PyYAML. Parsing fails loudly (exit 2) rather than
emitting a partial graph if a manifest cannot be understood.

Usage:

  python tools/verify_graph.py            regenerate tools/verify-graph.json
  python tools/verify_graph.py --check    fail if the committed graph differs
  python tools/verify_graph.py [--json] slice <changed-file>...
                                          affected nodes, one per line
                                          (seeds plus reverse dependents)

Slice is fail-safe: any Package.swift or Package.resolved change, any
project.yml change, or a Packages/<name>/ path the graph does not know
selects every node. A manifest edit rewires the graph, so it must never
be sliced down to a subset that could miss a dependent.
"""
from __future__ import annotations

import difflib
import json
import os
import re
import sys
from pathlib import Path, PurePosixPath

GRAPH_NAME = "verify-graph.json"
HELP = __doc__.strip()


class GraphError(Exception):
    """Manifests could not be parsed into a trustworthy graph."""


# --------------------------------------------------------------------------
# Package.swift parsing
# --------------------------------------------------------------------------

def _package_call_segments(text: str) -> list[str]:
    """Return the argument text of every .package(...) call."""
    segments: list[str] = []
    for match in re.finditer(r"\.package\s*\(", text):
        start = match.end()  # just past "("
        depth = 1
        pos = start
        in_string = False
        while pos < len(text) and depth:
            char = text[pos]
            if in_string:
                if char == "\\":
                    pos += 1
                elif char == '"':
                    in_string = False
            elif char == '"':
                in_string = True
            elif char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
            pos += 1
        segments.append(text[start : pos - 1])
    return segments


def parse_package_manifest(manifest: Path, packages_dir: Path) -> dict:
    text = manifest.read_text(encoding="utf-8")
    name_match = re.search(r'\bPackage\(\s*name:\s*"([^"]+)"', text, re.S)
    if not name_match:
        raise GraphError(f"{manifest}: no Package(name: ...) found")
    name = name_match.group(1)
    package_dir = manifest.parent

    path_deps: list[str] = []
    external: list[str] = []
    for segment in _package_call_segments(text):
        path_match = re.search(r'path:\s*"([^"]+)"', segment)
        url_match = re.search(r'url:\s*"([^"]+)"', segment)
        if path_match:
            resolved = Path(os.path.normpath(package_dir / path_match.group(1)))
            # The graph is keyed by package directory name, which is how
            # project.yml and sibling path dependencies refer to it.
            path_deps.append(resolved.name)
        elif url_match:
            external.append(url_match.group(1))

    # Plain string target dependencies naming a sibling package ("DesignKit")
    # are the same edge written a second way; merge them (excluding self,
    # which test targets always list).
    declared: list[str] = []
    for deps_match in re.finditer(r"dependencies:\s*\[([^\]]*)\]", text, re.S):
        declared.extend(re.findall(r'"([^"]+)"', deps_match.group(1)))

    return {
        "name": name,
        "path": package_dir.relative_to(packages_dir.parent).as_posix(),
        "path_deps": sorted(set(path_deps)),
        "external": sorted(set(external)),
        "declared": declared,
    }


# --------------------------------------------------------------------------
# project.yml parsing (the packages:/targets: subset this repo uses)
# --------------------------------------------------------------------------

_KEY_RE = re.compile(r"^([A-Za-z0-9_.\-]+):\s*(.*?)\s*$")
_ITEM_KV_RE = re.compile(r"^-\s*(package|target|path):\s*([^\s,}\]]+)")


def _unquote(value: str) -> str:
    return value.strip().strip("\"'").rstrip(",")


def parse_project_yml(project_file: Path) -> dict:
    lines = project_file.read_text(encoding="utf-8").splitlines()
    packages: dict[str, str | None] = {}
    remote: dict[str, str] = {}
    targets: dict[str, dict] = {}

    section: str | None = None
    pkg_indent: int | None = None
    current_pkg: str | None = None
    tgt_indent: int | None = None
    current_tgt: str | None = None
    list_key: str | None = None  # "dependencies" or "sources" under a target
    list_indent: int | None = None

    for raw in lines:
        stripped = raw.strip()
        if not stripped or stripped.startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip(" "))

        if indent == 0:
            key_match = _KEY_RE.match(stripped)
            section = key_match.group(1) if key_match else None
            pkg_indent = tgt_indent = None
            current_pkg = current_tgt = None
            list_key = list_indent = None
            continue

        if section == "packages":
            if pkg_indent is None:
                pkg_indent = indent
            if indent > pkg_indent and current_pkg is not None:
                # Block form: "path: Packages/Foo" under the package name.
                key_match = _KEY_RE.match(stripped)
                if key_match and key_match.group(1) == "path":
                    packages[current_pkg] = _unquote(key_match.group(2))
                elif key_match and key_match.group(1) == "url" and key_match.group(2):
                    remote[current_pkg] = _unquote(key_match.group(2))
                continue
            key_match = _KEY_RE.match(stripped)
            if not key_match:
                continue
            current_pkg = key_match.group(1)
            value = key_match.group(2)
            if value.startswith("{"):
                path_match = re.search(r"path:\s*([^\s,}]+)", value)
                packages[current_pkg] = path_match.group(1) if path_match else None
            elif value:
                packages[current_pkg] = _unquote(value)
            else:
                packages[current_pkg] = None  # filled by the block form
            continue

        if section == "targets":
            if tgt_indent is None:
                tgt_indent = indent
            is_item = stripped.startswith("- ")
            if indent == tgt_indent and not is_item:
                key_match = _KEY_RE.match(stripped)
                if not key_match:
                    continue
                current_tgt = key_match.group(1)
                targets.setdefault(
                    current_tgt,
                    {"packages": [], "targets": [], "sources": []},
                )
                list_key = list_indent = None
                continue
            if current_tgt is None:
                continue
            if not is_item:
                key_match = _KEY_RE.match(stripped)
                if key_match and key_match.group(1) in ("dependencies", "sources"):
                    list_key = key_match.group(1)
                    list_indent = indent
                elif list_indent is not None and indent <= list_indent:
                    list_key = list_indent = None
                continue
            if list_key is None or list_indent is None or indent <= list_indent:
                continue
            item_match = _ITEM_KV_RE.match(stripped)
            entry = targets[current_tgt]
            if list_key == "dependencies" and item_match:
                kind, value = item_match.group(1), _unquote(item_match.group(2))
                if kind == "package":
                    entry["packages"].append(value)
                elif kind == "target":
                    entry["targets"].append(value)
            elif list_key == "sources":
                if item_match and item_match.group(1) == "path":
                    entry["sources"].append(_unquote(item_match.group(2)))
                elif not item_match:
                    plain = re.match(r"^-\s*([^\s]+)\s*$", stripped)
                    if plain:
                        entry["sources"].append(_unquote(plain.group(1)))

    if not packages:
        raise GraphError(f"{project_file}: no packages: entries parsed")
    if not targets:
        raise GraphError(f"{project_file}: no targets: entries parsed")
    for name in remote:
        if packages.pop(name, None):
            raise GraphError(f"{project_file}: package {name} has both path and url")
    for entry in targets.values():
        entry["external"] = sorted({remote[p] for p in entry["packages"] if p in remote})
        entry["packages"] = [p for p in entry["packages"] if p not in remote]
    missing_paths = [name for name, path in packages.items() if not path]
    if missing_paths:
        raise GraphError(
            f"{project_file}: packages without a path: {', '.join(sorted(missing_paths))}"
        )
    return {"packages": packages, "targets": targets}


# --------------------------------------------------------------------------
# Graph assembly
# --------------------------------------------------------------------------

def build_graph(root: Path) -> dict:
    packages_dir = root / "Packages"
    manifests = sorted(packages_dir.glob("*/Package.swift"))
    if not manifests:
        raise GraphError(f"no Packages/*/Package.swift found under {root}")

    parsed: dict[str, dict] = {}
    for manifest in manifests:
        info = parse_package_manifest(manifest, packages_dir)
        if info["name"] in parsed:
            raise GraphError(f"duplicate package name {info['name']!r}")
        if manifest.parent.name != info["name"]:
            raise GraphError(
                f"{manifest}: package name {info['name']!r} does not match "
                f"directory {manifest.parent.name!r}"
            )
        parsed[info["name"]] = info
    local_names = set(parsed)

    dependencies: dict[str, set[str]] = {}
    for name, info in parsed.items():
        unknown = [d for d in info["path_deps"] if d not in local_names]
        if unknown:
            raise GraphError(
                f"{name}: path dependency not a local package: {', '.join(unknown)}"
            )
        deps = set(info["path_deps"])
        deps.update(d for d in info["declared"] if d in local_names and d != name)
        dependencies[name] = deps

    project_file = root / "project.yml"
    if not project_file.is_file():
        raise GraphError(f"project.yml not found under {root}")
    project = parse_project_yml(project_file)

    in_project = set(project["packages"])
    if in_project != local_names:
        raise GraphError(
            "project.yml packages and Packages/*/Package.swift disagree: "
            f"only in project.yml: {sorted(in_project - local_names)}; "
            f"only on disk: {sorted(local_names - in_project)}"
        )
    for name, path in project["packages"].items():
        if Path(path).as_posix() != parsed[name]["path"]:
            raise GraphError(
                f"{name}: project.yml path {path!r} != manifest path "
                f"{parsed[name]['path']!r}"
            )

    targets_out: dict[str, dict] = {}
    for target_name, entry in project["targets"].items():
        if target_name in local_names:
            raise GraphError(f"target {target_name!r} collides with a package name")
        unknown_pkgs = [p for p in entry["packages"] if p not in local_names]
        if unknown_pkgs:
            raise GraphError(
                f"target {target_name}: unknown package(s): {', '.join(unknown_pkgs)}"
            )
        unknown_tgts = [t for t in entry["targets"] if t not in project["targets"]]
        if unknown_tgts:
            raise GraphError(
                f"target {target_name}: unknown target(s): {', '.join(unknown_tgts)}"
            )
        deps = set(entry["packages"]) | set(entry["targets"])
        dependencies[target_name] = deps
        targets_out[target_name] = {
            "dependencies": sorted(deps),
            "sources": sorted(set(entry["sources"])),
        }

        if entry["external"]:
            targets_out[target_name]["externalDependencies"] = entry["external"]

    _check_acyclic(dependencies)

    dependents: dict[str, list[str]] = {node: [] for node in dependencies}
    for node, deps in dependencies.items():
        for dep in deps:
            dependents[dep].append(node)

    packages_out = {
        name: {
            "path": info["path"],
            "dependencies": sorted(dependencies[name]),
            "externalDependencies": info["external"],
            "dependents": sorted(dependents[name]),
        }
        for name, info in parsed.items()
    }
    for target_name, entry in targets_out.items():
        entry["dependents"] = sorted(dependents[target_name])

    return {
        "version": 1,
        "generatedBy": "tools/verify_graph.py",
        "sources": ["Packages/*/Package.swift", "project.yml"],
        "packages": packages_out,
        "targets": targets_out,
        "dependencies": {
            node: sorted(deps) for node, deps in dependencies.items()
        },
        "dependents": {node: sorted(kids) for node, kids in dependents.items()},
    }


def _check_acyclic(dependencies: dict[str, set[str]]) -> None:
    done: set[str] = set()
    visiting: list[str] = []

    def visit(node: str) -> None:
        if node in done:
            return
        if node in visiting:
            cycle = visiting[visiting.index(node) :] + [node]
            raise GraphError(f"dependency cycle: {' -> '.join(cycle)}")
        visiting.append(node)
        for dep in sorted(dependencies[node]):
            visit(dep)
        visiting.pop()
        done.add(node)

    for node in sorted(dependencies):
        visit(node)


def canonical_text(graph: dict) -> str:
    return json.dumps(graph, indent=2, sort_keys=True) + "\n"


def edge_count(graph: dict) -> int:
    return sum(len(deps) for deps in graph["dependencies"].values())


# --------------------------------------------------------------------------
# slice: changed files -> affected nodes (seeds + reverse dependents)
# --------------------------------------------------------------------------

def _normalize_changed(arg: str, root: Path) -> tuple[str, bool]:
    """Return (repo-relative posix path, mappable)."""
    value = arg.strip().replace("\\", "/")
    if re.match(r"^[A-Za-z]:/", value) or value.startswith("/"):
        try:
            relative = Path(value).resolve().relative_to(root.resolve())
        except (ValueError, OSError):
            return value, False
        return relative.as_posix(), True
    while value.startswith("./"):
        value = value[2:]
    return value, True


def slice_graph(graph: dict, changed: list[str], root: Path) -> dict:
    packages = set(graph["packages"])
    all_nodes = set(graph["dependencies"])
    # Longest source root first so Widget/ wins over any broader root.
    source_roots = sorted(
        (
            (source.rstrip("/"), target)
            for target, entry in graph["targets"].items()
            for source in entry["sources"]
        ),
        key=lambda item: -len(item[0]),
    )

    seeds: set[str] = set()
    ignored: list[str] = []
    everything = False
    reasons: list[str] = []

    for arg in changed:
        rel, mappable = _normalize_changed(arg, root)
        base = PurePosixPath(rel).name
        if not mappable:
            everything = True
            reasons.append(f"unmappable path {arg!r}")
        elif rel == "project.yml" or base == "Package.swift":
            everything = True
            reasons.append(f"{rel} rewires the graph")
        elif base == "Package.resolved":
            everything = True
            reasons.append(f"{rel} resolves every dependency")
        elif rel.startswith("Packages/"):
            parts = PurePosixPath(rel).parts
            if len(parts) >= 2 and parts[1] in packages:
                seeds.add(parts[1])
            else:
                everything = True
                reasons.append(f"{rel} is not a package in the graph")
        else:
            hit = next(
                (t for src, t in source_roots if rel == src or rel.startswith(src + "/")),
                None,
            )
            if hit:
                seeds.add(hit)
            else:
                ignored.append(rel)

    if everything:
        affected = set(all_nodes)
        seeds = set(all_nodes) if not seeds else seeds
    else:
        affected = set(seeds)
        frontier = set(seeds)
        while frontier:
            following: set[str] = set()
            for node in frontier:
                for dependent in graph["dependents"].get(node, []):
                    if dependent not in affected:
                        affected.add(dependent)
                        following.add(dependent)
            frontier = following

    return {
        "everything": everything,
        "reasons": sorted(set(reasons)),
        "seeds": sorted(seeds),
        "ignored": ignored,
        "affected": sorted(affected),
    }


# --------------------------------------------------------------------------
# CLI
# --------------------------------------------------------------------------

def _rel(path: Path, root: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except (ValueError, OSError):
        return str(path)


def main(argv: list[str]) -> int:
    root = Path(__file__).resolve().parent.parent
    check = False
    as_json = False
    positional: list[str] = []

    index = 0
    while index < len(argv):
        arg = argv[index]
        if arg in ("-h", "--help"):
            print(HELP)
            return 0
        elif arg == "--check":
            check = True
        elif arg == "--json":
            as_json = True
        elif arg == "--root":
            index += 1
            if index >= len(argv):
                print("error: --root needs a value", file=sys.stderr)
                return 2
            root = Path(argv[index])
        elif arg.startswith("--root="):
            root = Path(arg.split("=", 1)[1])
        else:
            positional.append(arg)
        index += 1

    command = "write"
    files: list[str] = []
    if positional and positional[0] == "slice":
        command = "slice"
        files = positional[1:]
        if check:
            print("error: --check cannot be combined with slice", file=sys.stderr)
            return 2
        if not files:
            print("error: slice needs at least one changed file", file=sys.stderr)
            return 2
    elif positional and positional[0] in ("check", "write"):
        command = positional[0]
        files = positional[1:]
        if files:
            print(f"error: {command} takes no file arguments", file=sys.stderr)
            return 2
        check = command == "check"
    elif positional:
        print(f"error: unknown command {positional[0]!r} (try --help)", file=sys.stderr)
        return 2
    elif check:
        command = "check"

    try:
        graph = build_graph(root)
    except (GraphError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 2

    graph_path = root / "tools" / GRAPH_NAME

    if command == "slice":
        result = slice_graph(graph, files, root)
        if result["everything"]:
            print(
                "slice: "
                + "; ".join(result["reasons"])
                + f" selects all {len(result['affected'])} nodes",
                file=sys.stderr,
            )
        if result["ignored"]:
            print(
                "slice: no package affected by: " + ", ".join(result["ignored"]),
                file=sys.stderr,
            )
        if as_json:
            print(json.dumps(result, indent=2, sort_keys=True))
        else:
            for node in result["affected"]:
                print(node)
        return 0

    generated = canonical_text(graph)
    if command == "check":
        if not graph_path.is_file():
            print(
                f"error: {_rel(graph_path, root)} is missing; "
                "run: python tools/verify_graph.py",
                file=sys.stderr,
            )
            return 1
        committed = graph_path.read_text(encoding="utf-8")
        if committed != generated:
            print(
                f"error: {_rel(graph_path, root)} is out of date; "
                "run: python tools/verify_graph.py",
                file=sys.stderr,
            )
            diff = difflib.unified_diff(
                committed.splitlines(),
                generated.splitlines(),
                fromfile="tools/verify-graph.json (committed)",
                tofile="tools/verify-graph.json (generated)",
                lineterm="",
            )
            for line in diff:
                print(line, file=sys.stderr)
            return 1
        print(
            f"{_rel(graph_path, root)} is up to date "
            f"({len(graph['dependencies'])} nodes, {edge_count(graph)} edges)"
        )
        return 0

    graph_path.parent.mkdir(parents=True, exist_ok=True)
    graph_path.write_text(generated, encoding="utf-8")
    print(
        f"wrote {_rel(graph_path, root)} "
        f"({len(graph['dependencies'])} nodes, {edge_count(graph)} edges)"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
