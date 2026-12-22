"""Render privacy-policy.md and terms-of-service.md into HTML pages.

Usage: py -3 render.py [out_dir] [effective_date] [template.html]
(needs: pip install markdown-it-py)
Refuses to render while any {{PLACEHOLDER}} remains.
"""
import html
import re
import sys
from pathlib import Path

from markdown_it import MarkdownIt

HERE = Path(__file__).resolve().parent
LEGAL = HERE.parent
PAGES = {"privacy": "privacy-policy.md", "terms": "terms-of-service.md"}


def render(src: Path, template: str, effective: str) -> str:
    text = src.read_text(encoding="utf-8")
    if effective:
        text = text.replace("{{EFFECTIVE_DATE}}", effective)
    left = sorted(set(re.findall(r"\{\{[A-Z_]+\}\}", text)))
    if left:
        raise SystemExit(f"{src.name}: fill placeholders first: {', '.join(left)}")
    text = re.sub(r"<!--.*?-->\n?", "", text, flags=re.S)  # drop OPTIONAL markers
    body = MarkdownIt("commonmark", {"html": False}).enable("table").render(text)
    title = text.splitlines()[0].lstrip("# ").strip()
    return template.replace("{{TITLE}}", html.escape(title)).replace("{{BODY}}", body)


def main() -> None:
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE / "out"
    out.mkdir(parents=True, exist_ok=True)
    effective = sys.argv[2] if len(sys.argv) > 2 else ""
    template_path = Path(sys.argv[3]) if len(sys.argv) > 3 else HERE / "template.html"
    template = template_path.read_text(encoding="utf-8")
    for name, src in PAGES.items():
        (out / f"{name}.html").write_text(render(LEGAL / src, template, effective), encoding="utf-8", newline="\n")
        print(f"wrote {out / (name + '.html')}")


if __name__ == "__main__":
    main()
