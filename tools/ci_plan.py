#!/usr/bin/env python3
"""List every package and app variant for ci.yml, as GitHub output lines."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
packages = sorted(p.parent.name for p in (ROOT / "Packages").glob("*/Package.swift"))
variants = json.loads((ROOT / ".github/app-variants.json").read_text(encoding="utf-8"))
assert packages and variants, "nothing to test"
print(f"packages={json.dumps(packages)}")
print(f"variants={json.dumps(variants)}")
