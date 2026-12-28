#!/usr/bin/env python3
"""Static gate for the moondash documentation site.

Checks the five-piece deliverables (home, guide, API register, showcase, logo),
theme/language controls, browser-demo wiring, custom-scrollbar invariants,
accessibility/selection guards, internal links, API completeness and edition
pages. Exits non-zero when any rule fails.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
sys.path.insert(0, str(ROOT / "scripts"))
import gen_api  # noqa: E402
import sync_icon  # noqa: E402

REPO = "https://github.com/moonbitstack/moondash"
PAGES = [
    "index.html",
    "guide.html",
    "api.html",
    "showcase.html",
    "board-briefing.html",
    "annual-edition.html",
]
MAIN_PAGES = PAGES[:4]
ASSETS = [
    "assets/logo.svg",
    "assets/logo-night.svg",
    "assets/logo-board.svg",
    "assets/logo-board-night.svg",
    "assets/logo-annual.svg",
    "assets/logo-annual-night.svg",
    "assets/site.css",
    "assets/site.js",
    "assets/boot.js",
    "assets/demo.js",
]
ERRORS: list[str] = []


def fail(msg: str) -> None:
    ERRORS.append(msg)


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def strip_css_comments(css: str) -> str:
    return re.sub(r"/\*.*?\*/", "", css, flags=re.S)


def css_blocks(css: str):
    """Yield (selector/prelude, body) for style rules (without nested at-rule braces)."""
    css = strip_css_comments(css)
    for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", css):
        yield m.group(1).strip(), m.group(2)


def extract_supports_block(css: str, marker: str) -> tuple[str, str]:
    """Return (outside, inside) for the first at-rule block containing marker."""
    css = strip_css_comments(css)
    idx = css.find(marker)
    if idx < 0:
        return css, ""
    start = css.find("{", idx)
    if start < 0:
        return css, ""
    depth = 0
    end = start
    for i in range(start, len(css)):
        if css[i] == "{":
            depth += 1
        elif css[i] == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
    return css[:idx] + css[end + 1:], css[start + 1:end]


def check_files() -> None:
    for rel in PAGES + ASSETS:
        if not (DOCS / rel).is_file():
            fail(f"missing docs/{rel}")
    if not (DOCS / "skills" / "moondash" / "SKILL.md").is_file():
        fail("missing docs/skills/moondash/SKILL.md")
    for rel in ASSETS:
        if not rel.endswith(".svg"):
            continue
        logo = DOCS / rel
        if not logo.is_file():
            continue
        text = read(logo)
        for token in ("<svg", "xmlns=", "viewBox=", "<path", "linearGradient"):
            if token not in text:
                fail(f"docs/{rel} should be an SVG mark with {token}")
        if 'fill="#ffffff"' in text.lower() or "fill='#ffffff'" in text.lower():
            fail(f"docs/{rel} must stay transparent on both themes")
    # The main night mark must be gold, not a recolour of the cobalt day mark.
    night = DOCS / "assets" / "logo-night.svg"
    day = DOCS / "assets" / "logo.svg"
    if night.is_file() and day.is_file():
        night_text = read(night)
        day_text = read(day)
        for cobalt in ("#1e4ed8", "#2c70ff", "#25c9b0"):
            if cobalt in night_text.lower():
                fail(f"docs/assets/logo-night.svg must not reuse cobalt stop {cobalt}")
        if "#b97e22" not in night_text.lower():
            fail("docs/assets/logo-night.svg should carry the gold night gradient")
        if "#2c70ff" not in day_text.lower():
            fail("docs/assets/logo.svg should remain the cobalt day mark")


def check_page(page: str) -> None:
    path = DOCS / page
    if not path.is_file():
        return
    text = read(path)
    if "<!doctype html>" not in text[:120].lower():
        fail(f"{page}: missing doctype")
    if '<html lang="en" data-theme="system">' not in text:
        fail(f'{page}: must declare <html lang="en" data-theme="system">')
    if '<meta name="viewport"' not in text:
        fail(f"{page}: missing viewport meta")
    if '<meta name="description"' not in text:
        fail(f"{page}: missing description meta")
    if 'rel="icon"' not in text or "data:image/svg+xml" not in text:
        fail(f"{page}: missing SVG data-URI favicon")
    day_logo, night_logo = sync_icon.logo_pair(page)
    icon = re.search(r'<link rel="icon" href="([^"]+)" data-icon-night="([^"]+)">', text)
    if icon:
        href, night_uri = icon.group(1), icon.group(2)
        if "xmlns=" not in href or "'" not in href:
            fail(f"{page}: favicon data URI must carry xmlns and single quotes")
        if href != sync_icon.favicon_uri(day_logo):
            fail(f"{page}: day favicon out of sync with docs/{day_logo}; run scripts/sync_icon.py")
        if night_uri != sync_icon.favicon_uri(night_logo):
            fail(f"{page}: night favicon out of sync with docs/{night_logo}; run scripts/sync_icon.py")
    elif 'rel="icon"' in text:
        fail(f"{page}: icon link must carry data-icon-night; run scripts/sync_icon.py")
    for cls, rel in (("logo-day", day_logo), ("logo-night", night_logo)):
        if f'<img class="{cls}" src="{rel}"' not in text:
            fail(f"{page}: {cls} mark docs/{rel} is not wired into the page")
    for token in ('data-theme-set="light"', 'data-theme-set="dark"'):
        if token not in text:
            fail(f"{page}: missing theme control {token}")
    if "assets/boot.js" not in text or "assets/site.js" not in text or "assets/site.css" not in text:
        fail(f"{page}: missing shared assets")
    for target in ("index.html", "guide.html", "api.html", "showcase.html"):
        if f'href="{target}"' not in text:
            fail(f"{page}: navigation link to {target} is missing")
    if text.count(REPO) < 2:
        fail(f"{page}: GitHub repository entry must appear in header and footer")
    if "data-theme-set=\"light\"" not in text or "data-theme-set=\"dark\"" not in text:
        fail(f"{page}: must expose Day and Night theme buttons")
    for forbidden in ("data-theme-set=\"scheduled\"", "data-theme-set=\"system\"", "data-lang-toggle", "data-i18n", "tz-input"):
        if forbidden in text:
            fail(f"{page}: forbidden control/markup {forbidden}")
    if re.search(r"[\u4e00-\u9fff]", text):
        fail(f"{page}: pure English site must not contain CJK text")
    for stale in ("all six packages", "Plan scenario", "Preview interaction simulation", "Active bookings", "average deal", "revenue per booking"):
        if stale.lower() in text.lower():
            fail(f"{page}: stale copy {stale!r}")
    # Every local href/src should resolve to a file under docs/.
    for attr, value in re.findall(r'\b(href|src)="([^"]+)"', text):
        value = value.strip()
        if value.startswith(("https://", "http://", "#", "mailto:", "data:", "javascript:")):
            continue
        target = (path.parent / value.split("#")[0].split("?")[0]).resolve()
        if not target.exists():
            fail(f"{page}: broken local {attr} -> {value}")
    # No external scripts.
    for src in re.findall(r'<script[^>]+src="([^"]+)"', text):
        if src.startswith(("http://", "https://")):
            fail(f"{page}: external script {src} is not allowed")
    # Inline CSS scrollbar standard properties must stay inside the fallback block.
    for style in re.findall(r"<style[^>]*>(.*?)</style>", text, re.S):
        outside, _inside = extract_supports_block(style, "@supports not selector(::-webkit-scrollbar)")
        if re.search(r"scrollbar-(?:width|color)\s*:", outside):
            fail(f"{page}: scrollbar-width/color outside @supports fallback")
        for sel, body in css_blocks(style):
            if re.search(r"border-(?:left|right|top|bottom)\s*:", body) and re.search(r"border-radius\s*:", body):
                fail(f"{page}: single-side border combined with border-radius in {sel[:60]}")
        if "prefers-reduced-motion" not in style and page not in ("index.html", "guide.html", "api.html", "showcase.html"):
            fail(f"{page}: inline style lacks reduced-motion fallback")


def check_main_pages() -> None:
    for page in ("index.html", "showcase.html"):
        text = read(DOCS / page)
        if "data-moondash-demo" not in text:
            fail(f"{page}: missing browser demo mount point")
        if "assets/demo.js" not in text:
            fail(f"{page}: missing demo renderer script")
        if "moonbitstack/moondash" not in text:
            fail(f"{page}: missing repository link")
    home = read(DOCS / "index.html")
    if home.count("data-theme-set=") < 2:
        fail("index.html: missing Day / Night theme controls")
    for token in ("moon add moonbitstack/moondash", 'data-lang="mbt"', 'class="stats"', 'class="parts-grid"', 'class="memo-index"', 'id="live"', 'id="contract"', 'id="packages"'):
        if token not in home:
            fail(f"index.html: missing homepage section or element {token}")
    if home.count("data-gen=") < 12:
        fail("index.html: expected generated package/declaration counters")
    guide = read(DOCS / "guide.html")
    if 'id="step-0"' not in guide or "moon add moonbitstack/moondash" not in guide:
        fail("guide.html: missing install step")
    snippets = len(re.findall(r'data-lang="mbt"', guide))
    if snippets < 8:
        fail(f"guide.html: expected at least 8 compiled MoonBit blocks, found {snippets}")
    api = read(DOCS / "api.html")
    if "data-api-filter" not in api or "data-api-entry" not in api:
        fail("api.html: missing filter or entries")


def check_css() -> None:
    css_path = DOCS / "assets" / "site.css"
    if not css_path.is_file():
        return
    css = read(css_path)
    for token in (
        "-webkit-user-select:none",
        "user-select:none",
        "user-select:text",
        "-webkit-user-drag:none",
        "font-variant-ligatures:no-contextual",
        "prefers-reduced-motion: reduce",
        "::-webkit-scrollbar",
        "@supports not selector(::-webkit-scrollbar)",
        "color-mix(",
        ":has(",
        "appearance: base-select",
        "@media (width <= 1100px)",
        ".brand .logo-night{display:none}",
        'html[data-theme="dark"] .brand .logo-day{display:none}',
    ):
        if token not in css:
            fail(f"site.css: missing rule {token}")
    outside, inside = extract_supports_block(css, "@supports not selector(::-webkit-scrollbar)")
    if not inside:
        fail("site.css: missing @supports not selector(::-webkit-scrollbar) fallback")
    if re.search(r"scrollbar-(?:width|color)\s*:", outside):
        fail("site.css: scrollbar-width/color must only appear inside the @supports fallback")
    if re.search(r"scrollbar-(?:width|color)\s*:", inside) is None:
        fail("site.css: fallback block should style non-webkit scrollbars")
    if "scope-rail" not in css or "scope-thumb" not in css:
        fail("site.css: overlay scrollbar styles are missing")
    for sel, body in css_blocks(css):
        if re.search(r"border-(?:left|right|top|bottom)\s*:", body) and re.search(r"border-radius\s*:", body):
            fail(f"site.css: single-side border combined with border-radius in `{sel[:70]}`")
    if "::-webkit-scrollbar" in css:
        for region in (".table-wrap", ".table-scroll", ".api-sig", "pre"):
            if f"{region}::-webkit-scrollbar" not in css and region != "pre":
                fail(f"site.css: no custom scrollbar for {region}")


def check_scripts() -> None:
    boot = read(DOCS / "assets" / "boot.js")
    for token in ("prefers-color-scheme", "dark", "light", "sessionStorage", "reload"):
        if token not in boot:
            fail(f"boot.js: missing {token}")
    for forbidden in ("scheduled", "timeZone", "Date("):
        if forbidden in boot:
            fail(f"boot.js: must stay a two-state system check (found {forbidden})")
    site = read(DOCS / "assets" / "site.js")
    for token in ("data-theme-set", "keydown", "dragstart", "getSelection", "scope-rail", "sessionStorage", "IntersectionObserver", "initCodeHighlight", "syncFavicon", "dataset.iconNight"):
        if token not in site:
            fail(f"site.js: missing {token}")
    for forbidden in ("data-lang-toggle", "md-lang-change", "zone-clock", "scheduled"):
        if forbidden in site:
            fail(f"site.js: two-state English site must not contain {forbidden}")
    for asset in ("boot.js", "site.js", "demo.js"):
        if re.search(r"[\u4e00-\u9fff]", read(DOCS / "assets" / asset)):
            fail(f"{asset}: pure English site must not contain CJK text")
    demo = read(DOCS / "assets" / "demo.js")
    for token in (
        "../engine/moondash.js",
        "moondash_boot",
        "moondash_dispatch",
        "applySeriesFilter",
        "bindSeriesHit",
        "chart-tip",
        "chart-empty",
        "md-bar",
    ):
        if token not in demo:
            fail(f"demo.js: missing engine wiring or chart interaction for {token}")
    if "4750.6" in demo or "BASE_R" in demo:
        fail("demo.js: must not hard-code sample data or results")


def check_api() -> None:
    packages = gen_api.collect_entries()
    total = sum(len(p["entries"]) for p in packages)
    api_path = DOCS / "api.html"
    if not api_path.is_file():
        return
    text = read(api_path)
    expected = gen_api.build_page(packages)
    if not expected.endswith("\n"):
        expected += "\n"
    if text.replace("\r\n", "\n") != expected.replace("\r\n", "\n"):
        fail("api.html is out of date; run python scripts/gen_api.py")
    ids = re.findall(r'<article class="api-entry" id="([^"]+)"', text)
    if len(ids) != total:
        fail(f"api.html: expected {total} entries, found {len(ids)}")
    if len(set(ids)) != len(ids):
        fail("api.html: duplicate entry ids")
    for pkg in packages:
        if f'id="pkg-{pkg["name"]}"' not in text:
            fail(f"api.html: missing package section {pkg['name']}")
        for entry in pkg["entries"]:
            if f'id="{entry["id"]}"' not in text:
                fail(f"api.html: missing entry {entry['id']}")
            # every public declaration must appear in the signature text
            if entry["decl"].splitlines()[0].split("(")[0] not in text:
                fail(f"api.html: declaration text missing for {entry['name']}")
    # Root, spec, serve, viz, web and laws mbti files must all exist.
    for name, rel, _ in gen_api.PACKAGES:
        pkg_dir = gen_api.SRC if rel == "." else gen_api.SRC / rel
        if not (pkg_dir / "pkg.generated.mbti").is_file():
            fail(f"missing generated interface for {name}")


def check_counts() -> None:
    packages = gen_api.collect_entries()
    values = gen_api.gen_values(packages)
    found_keys: set[str] = set()
    pat = gen_api.GEN_ATTR
    for page in PAGES:
        path = DOCS / page
        if not path.is_file():
            continue
        for m in pat.finditer(read(path)):
            key = m.group("key")
            found_keys.add(key)
            if key not in values:
                fail(f"{page}: unknown data-gen key {key!r}")
            elif m.group("value").strip() != values[key]:
                fail(f"{page}: data-gen {key!r} is {m.group('value').strip()!r}, expected {values[key]!r}; run scripts/gen_api.py")
    for key in ("packages", "declarations", "subpackages", "pkg-spec", "pkg-table"):
        if key not in found_keys:
            fail(f"docs: generated counter {key!r} is missing from the hand-written pages")


def check_readme_skill() -> None:
    readme = read(ROOT / "README.md")
    for token in (
        "docs/assets/logo.svg",
        "https://moonbitstack.github.io/moondash/",
        "https://moonbitstack.github.io/moondash/guide.html",
        "https://moonbitstack.github.io/moondash/api.html",
        "https://mooncakes.io/docs/moonbitstack/moondash",
    ):
        if token not in readme:
            fail(f"README.md: missing required entry {token}")
    for name, _rel, _summary in gen_api.PACKAGES:
        if f"| `{name}` |" not in readme:
            fail(f"README.md: package table is missing {name}")
    skill = read(DOCS / "skills" / "moondash" / "SKILL.md")
    if not skill.startswith("---\nname: moondash\ndescription:"):
        fail("SKILL.md: invalid frontmatter")
    for path in (ROOT / "README.md", DOCS / "skills" / "moondash" / "SKILL.md", DOCS / "assets" / "site.css"):
        if re.search(r"[\u4e00-\u9fff]", read(path)):
            fail(f"{path.relative_to(ROOT).as_posix()}: pure English site must not contain CJK text")


def check_engine_not_tracked() -> None:
    try:
        out = subprocess.run(
            ["git", "ls-files", "docs/engine"], cwd=ROOT, capture_output=True, text=True, check=False
        ).stdout.strip()
    except OSError:
        return
    if out:
        fail("docs/engine must stay untracked (build artifact)")


def main() -> int:
    check_files()
    for page in PAGES:
        check_page(page)
    check_main_pages()
    check_css()
    check_scripts()
    check_api()
    check_counts()
    check_readme_skill()
    check_engine_not_tracked()
    if ERRORS:
        for err in ERRORS:
            print(f"FAIL: {err}")
        print(f"check_site: {len(ERRORS)} failure(s)")
        return 1
    print(f"check_site: OK — {len(PAGES)} pages, {len(ASSETS)} assets, API register complete")
    return 0


if __name__ == "__main__":
    sys.exit(main())
