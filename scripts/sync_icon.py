#!/usr/bin/env python3
"""Keep every page's icon in sync with its day and night logo pair.

Each page embeds the day mark as a URL-encoded SVG data URI and stores the
night mark in a data-icon-night attribute; the shared theme script swaps the
href when the visitor switches between day and night. Main pages use the
cobalt/gold pair, while the special editions keep their own palettes.
Run after changing a mark or before a release; the docs workflow reruns it
and fails on any diff.
"""

from __future__ import annotations

import re
from pathlib import Path
from urllib.parse import quote

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
DEFAULT_PAIR = ("assets/logo.svg", "assets/logo-night.svg")
PAGE_PAIRS = {
    "board-briefing.html": ("assets/logo-board.svg", "assets/logo-board-night.svg"),
    "annual-edition.html": ("assets/logo-annual.svg", "assets/logo-annual-night.svg"),
}
ICON_LINK = re.compile(r'<link rel="icon" href="[^"]*"[^>]*>')


def logo_pair(page: str) -> tuple[str, str]:
    """Return the day and night logo asset paths used by a page."""
    return PAGE_PAIRS.get(page, DEFAULT_PAIR)


def svg_uri(rel: str) -> str:
    """Encode a logo SVG as a data URI accepted by the static gate."""
    svg = (DOCS / rel).read_text(encoding="utf-8").strip()
    svg = re.sub(r">\s+<", "><", svg)
    svg = svg.replace('"', "'")
    if "xmlns='" not in svg:
        svg = svg.replace("<svg ", "<svg xmlns='http://www.w3.org/2000/svg' ", 1)
    return "data:image/svg+xml," + quote(svg, safe="':/=,. -_()")


def favicon_uri(rel: str = "assets/logo.svg") -> str:
    """Return the data URI for one logo asset."""
    return svg_uri(rel)


def icon_link(page: str) -> str:
    """Return the icon link tag for a page, carrying its night URI."""
    day, night = logo_pair(page)
    return (
        f'<link rel="icon" href="{favicon_uri(day)}" '
        f'data-icon-night="{favicon_uri(night)}">'
    )


def sync() -> int:
    changed = 0
    for path in sorted(DOCS.glob("*.html")):
        text = path.read_text(encoding="utf-8")
        if not ICON_LINK.search(text):
            raise SystemExit(f"{path.relative_to(ROOT)}: no icon link found")
        link = icon_link(path.name)
        updated = ICON_LINK.sub(lambda _m: link, text)
        if updated != text:
            path.write_text(updated, encoding="utf-8", newline="\n")
            changed += 1
    return changed


def main() -> None:
    changed = sync()
    uri = favicon_uri()
    night = favicon_uri(logo_pair("index.html")[1])
    print(
        f"sync_icon: {changed} page(s) updated "
        f"({len(uri)} day bytes, {len(night)} night bytes)"
    )


if __name__ == "__main__":
    main()
