#!/usr/bin/env python3
"""Keep every page's <link rel="icon"> in sync with docs/assets/logo.svg.

The icon is embedded as a URL-encoded SVG data URI with single-quoted
attributes and an explicit xmlns, as required by the site's static gate.
Run after changing the mark or before a release; the docs workflow reruns it
and fails on any diff.
"""

from __future__ import annotations

import re
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
LOGO = DOCS / "assets" / "logo.svg"
ICON_LINK = re.compile(r'<link rel="icon" href="[^"]*">')


def favicon_uri() -> str:
    svg = LOGO.read_text(encoding="utf-8").strip()
    svg = re.sub(r">\s+<", "><", svg)
    svg = svg.replace('"', "'")
    if "xmlns='" not in svg:
        svg = svg.replace("<svg ", "<svg xmlns='http://www.w3.org/2000/svg' ", 1)
    return "data:image/svg+xml," + quote(svg, safe="':/=,. -_()")


def sync() -> int:
    uri = favicon_uri()
    link = f'<link rel="icon" href="{uri}">'
    changed = 0
    for path in sorted(DOCS.glob("*.html")):
        text = path.read_text(encoding="utf-8")
        if not ICON_LINK.search(text):
            raise SystemExit(f"{path.relative_to(ROOT)}: no icon link found")
        updated = ICON_LINK.sub(lambda _m: link, text)
        if updated != text:
            path.write_text(updated, encoding="utf-8", newline="\n")
            changed += 1
    return changed


def main() -> None:
    changed = sync()
    print(f"sync_icon: {changed} page(s) updated ({len(favicon_uri())} bytes)")


if __name__ == "__main__":
    main()
