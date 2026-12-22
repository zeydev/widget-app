#!/usr/bin/env python3
"""Choose the Mac jobs for ci.yml, as GitHub output lines.

    python3 tools/ci_plan.py changed.txt   jobs the changed files can break
    python3 tools/ci_plan.py --full        every package and app variant
    python3 tools/ci_plan.py --self-test
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
from verify_graph import build_graph, slice_graph  # noqa: E402

APP = {"App", "SillUITests", "WidgetExtension", "ShareExtension"}
# Files that change how every job builds or runs.
EVERYTHING = {".github/workflows/ci.yml", ".github/app-variants.json"}


def plan(changed, full=False):
    graph = build_graph(ROOT)
    packages = sorted(p.name for p in (ROOT / "Packages").iterdir() if (p / "Package.swift").exists())
    variants = json.loads((ROOT / ".github/app-variants.json").read_text(encoding="utf-8"))
    if full:
        return packages, variants
    if EVERYTHING & set(changed):
        return packages, variants[:1]
    nodes = set(slice_graph(graph, changed, ROOT)["affected"]) if changed else set()
    return [p for p in packages if p in nodes], variants[:1] if nodes & APP else []


def self_test():
    names = lambda result: (result[0], [v["variant"] for v in result[1]])
    assert len(plan([], full=True)[0]) == 11 and len(plan([], full=True)[1]) == 5
    assert names(plan(["App/SettingsScreen.swift"])) == ([], ["main"])
    assert names(plan(["Packages/SharedStore/Sources/SharedStore/A.swift"])) == (["SharedStore", "WidgetCore"], ["main"])
    assert names(plan(["README.md"])) == ([], [])
    assert names(plan([".github/workflows/ci.yml"]))[1] == ["main"] and len(plan([".github/workflows/ci.yml"])[0]) == 11
    assert len(plan(["project.yml"])[0]) == 11


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    else:
        full = sys.argv[1:] == ["--full"]
        files = [] if full else Path(sys.argv[1]).read_text(encoding="utf-8").split("\n")
        chosen, apps = plan([f for f in files if f], full)
        print(f"packages={json.dumps(chosen)}")
        print(f"variants={json.dumps(apps)}")
