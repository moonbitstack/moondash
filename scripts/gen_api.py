#!/usr/bin/env python3
"""Generate docs/api.html from every package's pkg.generated.mbti and /// docs.

The script parses the published interfaces under src/, pairs declarations with
their source doc comments, and emits a complete, grouped API register page.
It also fills the data-gen package and declaration counters on the hand-written
pages. Run from anywhere; paths are resolved from this file. The output is
committed so the docs workflow can rerun the generators and diff docs/.
"""

from __future__ import annotations

import html
import re
from pathlib import Path

import sync_icon

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
DOCS = ROOT / "docs"
OUT = DOCS / "api.html"

PACKAGES = [
    ("moondash", ".", "Root facade re-exporting the commonly used entry points across spec, serve, viz, table and ai."),
    ("spec", "spec", "Core contracts: PropRef, Node tree, DashWidget, DeltaPatch, CallbackGraph and AI / pattern nodes."),
    ("serve", "serve", "DashApp state store, callback dispatch, moonpug shell and moonapi / moonasgi routes."),
    ("viz", "viz", "moonplot Graph nodes, moondata Table nodes and moonsurf Frame rendering via moonegui."),
    ("table", "table", "Interactive DataTable: sorting, brush filters, selection, conditional styling, viewport windowing and copy-on-write edits."),
    ("ai", "ai", "Multimodal AI components: ChatBox, streaming token patches, TraceCard, ImageCanvas, AudioWave and model forms."),
    ("web", "web", "JS-target mount_dashboard presenting nodes to moonpane HTML and Canvas backends."),
    ("laws", "laws", "Formally proved invariants checked with moon prove."),
    ("cmd/dash", "cmd/dash", "Compile-time #dash.callback annotation compiler and MoonBit registration emitter."),
]

KIND_LABELS = {
    "function": "fn",
    "method": "method",
    "value": "value",
    "type": "type",
    "error": "error",
    "trait": "trait",
    "impl": "impl",
    "reexport": "use",
}


def slugify(text: str) -> str:
    return re.sub(r"[^a-zA-Z0-9]+", "-", text).strip("-").lower() or "item"


def doc_name(line: str) -> str | None:
    """Extract the public name of a source declaration line."""
    m = re.search(r"\bpub(?:\([a-z]+\))?\s+(?:async\s+)?fn(?:\[[^\]]*\])?\s+([A-Za-z_][A-Za-z0-9_:]*)", line)
    if m:
        return m.group(1)
    for kw in ("struct", "enum", "suberror", "trait", "let"):
        m = re.search(rf"\bpub(?:\([a-z]+\))?\s+{kw}\s+([A-Za-z_][A-Za-z0-9_]*)", line)
        if m:
            return m.group(1)
    m = re.search(r"\bpub\s+impl\b.*?\bfor\s+([A-Za-z_][A-Za-z0-9_]*)", line)
    if m:
        return f"impl:{m.group(1)}"
    return None


def collect_docs(pkg_dir: Path) -> tuple[dict[str, str], dict[str, str]]:
    """Map declaration names (and package-independent bare names) to doc text."""
    local: dict[str, str] = {}
    for path in sorted(pkg_dir.glob("*.mbt")):
        if path.name.endswith(("_test.mbt", "_wbtest.mbt")):
            continue
        lines = path.read_text(encoding="utf-8").splitlines()
        pending: list[str] = []
        i = 0
        while i < len(lines):
            line = lines[i]
            stripped = line.strip()
            if stripped == "///|":
                pending = []
                i += 1
                continue
            if stripped.startswith("///"):
                text = stripped[3:]
                if text.startswith(" "):
                    text = text[1:]
                pending.append(text.rstrip())
                i += 1
                continue
            if not stripped or stripped.startswith("#") or stripped.startswith("//") or stripped.startswith(")"):
                # attributes / blank lines do not break an attached doc block
                i += 1
                continue
            # Gather a possibly multi-line declaration for impl blocks etc.
            name = doc_name(line)
            if name and pending:
                # Drop a leading blank line left by `///|` style formatting.
                clean = list(pending)
                while clean and not clean[0].strip():
                    clean.pop(0)
                if clean:
                    local[name] = "\n".join(clean).strip()
            if stripped.startswith("pub ") or stripped.startswith("pub("):
                # Skip a declaration body so names inside a struct/trait do not steal docs.
                depth = stripped.count("{") - stripped.count("}")
                while depth > 0 and i + 1 < len(lines):
                    i += 1
                    nxt = lines[i]
                    depth += nxt.count("{") - nxt.count("}")
            pending = []
            i += 1
    return local, local


def parse_mbti(path: Path) -> list[tuple[str, str, str]]:
    """Return (section, kind, declaration_text) triples from a generated mbti."""
    lines = path.read_text(encoding="utf-8").splitlines()
    section = "Values"
    items: list[tuple[str, str, str]] = []
    i = 0
    in_import = False
    while i < len(lines):
        raw = lines[i]
        stripped = raw.strip()
        if not stripped or stripped.startswith("// Generated"):
            i += 1
            continue
        if stripped.startswith("package "):
            i += 1
            continue
        if stripped.startswith("import {"):
            in_import = True
            i += 1
            continue
        if in_import:
            if stripped == "}":
                in_import = False
            i += 1
            continue
        if stripped in ("// Values", "// Errors", "// Types and methods", "// Type aliases", "// Traits"):
            section = stripped[3:].strip()
            i += 1
            continue
        if stripped.startswith("//"):
            i += 1
            continue
        if raw.startswith(("pub ", "pub(")) or stripped.startswith("pub "):
            buf = [stripped]
            depth = stripped.count("{") - stripped.count("}")
            while depth > 0 and i + 1 < len(lines):
                i += 1
                nxt = lines[i].strip()
                buf.append(nxt)
                depth += nxt.count("{") - nxt.count("}")
            decl = "\n".join(buf)
            kind = classify(decl, section)
            items.append((section, kind, decl))
        i += 1
    return items


def classify(decl: str, section: str) -> str:
    if decl.startswith("pub using"):
        return "reexport"
    if re.search(r"\bpub(?:\([a-z]+\))?\s+(?:async\s+)?fn", decl):
        name_match = re.search(r"\bfn(?:\[[^\]]*\])?\s+([A-Za-z_][A-Za-z0-9_:]*)", decl)
        if name_match and "::" in name_match.group(1):
            return "method"
        return "function"
    if "suberror" in decl:
        return "error"
    if "struct" in decl or "enum" in decl or "typealias" in decl or "type " in decl:
        return "type"
    if "trait" in decl:
        return "trait"
    if "impl" in decl:
        return "impl"
    if "let" in decl:
        return "value"
    if section == "Type aliases":
        return "reexport"
    return "value"


def entry_name(decl: str) -> str:
    if decl.startswith("pub using"):
        m = re.search(r"\{\s*(?:type|trait)?\s*([A-Za-z_][A-Za-z0-9_]*)\s*\}", decl)
        if m:
            return m.group(1)
        m = re.search(r"\{([^}]*)\}", decl)
        if m:
            return m.group(1).strip().split(",")[0].strip()
        return decl
    m = re.search(r"\b(?:fn(?:\[[^\]]*\])?|struct|enum|suberror|trait|let)\s+([A-Za-z_][A-Za-z0-9_:]*)", decl)
    if m:
        return m.group(1)
    m = re.search(r"\bimpl\s+([A-Za-z_][A-Za-z0-9_]*).*?\bfor\s+([A-Za-z_][A-Za-z0-9_]*)", decl)
    if m:
        return f"{m.group(1)} for {m.group(2)}"
    return decl.splitlines()[0]


def lookup_doc(name: str, local: dict[str, str], global_docs: dict[str, str], decl: str) -> str:
    if decl.startswith("pub using"):
        return f"Re-exported entry point for `{name}` so applications can import it from this package."
    if name in local:
        return local[name]
    bare = name.split("::")[-1]
    if bare in local:
        return local[bare]
    if bare in global_docs:
        return global_docs[bare]
    if name.startswith("impl "):
        return "Trait implementation exposed by this package."
    if decl.startswith("pub impl"):
        return "Trait implementation exposed by this package."
    if name == "Refused" or "Refused" in decl:
        return "Rejected dashboard declaration or schema error."
    return "Public declaration of this package."


def render_doc(text: str) -> str:
    escaped = html.escape(text, quote=False)
    escaped = re.sub(r"`([^`]+)`", r"<code>\1</code>", escaped)
    paragraphs = [p.strip() for p in re.split(r"\n\s*\n", escaped) if p.strip()]
    return "".join(f"<p>{p.replace(chr(10), ' ')}</p>" for p in paragraphs)


def collect_entries():
    """Parse every package; returns list of package dicts with entries."""
    docs_by_pkg = {}
    global_docs: dict[str, str] = {}
    for name, rel, _ in PACKAGES:
        pkg_dir = SRC if rel == "." else SRC / rel
        docs, _ = collect_docs(pkg_dir)
        docs_by_pkg[name] = docs
        for key, value in docs.items():
            bare = key.split("::")[-1]
            global_docs.setdefault(bare, value)

    packages = []
    for name, rel, summary in PACKAGES:
        pkg_dir = SRC if rel == "." else SRC / rel
        mbti = pkg_dir / "pkg.generated.mbti"
        raw_items = parse_mbti(mbti)
        entries = []
        for section, kind, decl in raw_items:
            sym = entry_name(decl)
            doc = lookup_doc(sym, docs_by_pkg[name], global_docs, decl)
            entries.append({
                "section": section,
                "kind": kind,
                "name": sym,
                "decl": decl,
                "doc": doc,
                "id": f"api-{slugify(name)}-{slugify(sym)}",
            })
        packages.append({
            "name": name,
            "path": "moonbitstack/moondash" if rel == "." else f"moonbitstack/moondash/{rel}",
            "summary": summary,
            "entries": entries,
            "mbti": mbti,
        })
    return packages


def render_entry(pkg_name: str, entry: dict) -> str:
    kind = entry["kind"]
    label = KIND_LABELS.get(kind, kind)
    name = html.escape(entry["name"], quote=True)
    decl = html.escape(entry["decl"], quote=False)
    doc = render_doc(entry["doc"])
    return (
        f'<article class="api-entry" id="{entry["id"]}" data-api-entry data-api-pkg="{pkg_name}">\n'
        f'  <div class="api-entry-head"><span class="api-kind kind-{kind}">{label}</span>'
        f'<span class="api-name">{name}</span></div>\n'
        f'  <pre class="api-sig">{decl}</pre>\n'
        f'  <div class="api-doc">{doc}</div>\n'
        f'</article>\n'
    )


def render_package(pkg: dict) -> str:
    name = pkg["name"]
    total = len(pkg["entries"])
    out = [
        f'<section class="api-pkg" id="pkg-{name}">\n',
        f'  <div class="api-pkg-head"><h2>{html.escape(name)} '
        f'<small>{html.escape(pkg["path"])} · {total} declarations</small></h2>'
        f'<span class="api-pkg-meta">{html.escape(pkg["summary"])}</span></div>\n',
    ]
    current_section = None
    for entry in pkg["entries"]:
        if entry["section"] != current_section:
            current_section = entry["section"]
            out.append(f'  <div class="api-section-title">{html.escape(current_section)}</div>\n')
        out.append(render_entry(name, entry))
    out.append("</section>\n")
    return "".join(out)


NAV = """      <nav class="tabs" aria-label="Primary">
        <a href="index.html">Overview</a>
        <a href="guide.html">Manual</a>
        <a class="on" href="api.html">Register</a>
        <a href="showcase.html">Signal desk</a>
      </nav>"""


def statusbar() -> str:
    return """    <div class="statusbar">
      <div class="edition"><i class="led"></i>Edition <b data-edition-label>Executive binder</b> <span class="sep">/</span> single dispatch pipeline</div>
      <div class="controls">
        <div class="ctrl-group" role="group" aria-label="Theme">
          <span class="ctrl-tag">Theme</span>
          <button class="theme-btn" type="button" data-theme-set="light" aria-label="Daylight workbook" aria-pressed="false"><svg viewBox="0 0 12 12" aria-hidden="true"><circle cx="6" cy="6" r="2.1"/><path d="M6 1v1.6M6 9.4V11M1 6h1.6M9.4 6H11M2.5 2.5l1.1 1.1M8.4 8.4l1.1 1.1M9.5 2.5L8.4 3.6M3.6 8.4L2.5 9.5"/></svg><span class="theme-label">Day</span></button>
          <button class="theme-btn" type="button" data-theme-set="dark" aria-label="Night executive binder" aria-pressed="false"><svg viewBox="0 0 12 12" aria-hidden="true"><path d="M8.6 7.7A4.2 4.2 0 013.3 2.5a4.2 4.2 0 105.3 5.2z"/></svg><span class="theme-label">Night</span></button>
        </div>
      </div>
    </div>"""

def build_page(packages: list[dict]) -> str:
    total = sum(len(p["entries"]) for p in packages)
    jump = "".join(
        f'<a href="#pkg-{p["name"]}">{p["name"]} <span>{len(p["entries"])}</span></a>'
        for p in packages
    )
    body = "".join(render_package(p) for p in packages)
    page = f"""<!doctype html>
<html lang="en" data-theme="system">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>API register — moondash</title>
<meta name="description" content="Complete moondash API reference generated from every package's pkg.generated.mbti and /// documentation comments.">
{sync_icon.icon_link("api.html")}
<script src="assets/boot.js"></script>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Cormorant+Garamond:ital,wght@0,500;0,600;0,700;1,500;1,600&family=IBM+Plex+Mono:wght@400;500;600&family=IBM+Plex+Sans:wght@400;500;600&family=Manrope:wght@400;500;600;700;800&display=swap" rel="stylesheet">
<link rel="stylesheet" href="assets/site.css">
<script defer src="assets/site.js"></script>
</head>
<body data-page="api">
<div class="frame">
  <div class="frame-inner">
    <header class="top">
      <a class="brand" href="index.html">
        <img class="logo-day" src="assets/logo.svg" width="44" height="44" alt="">
        <img class="logo-night" src="assets/logo-night.svg" width="44" height="44" alt="">
        <span><span class="word">moondash</span><span class="sub"><span class="sub-day">Driver workbook · operating model</span><span class="sub-night">Executive binder · board pack</span></span></span>
      </a>
{NAV}
      <a class="gh" href="https://github.com/moonbitstack/moondash" target="_blank" rel="noopener">
        <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82a7.42 7.42 0 012-.27c.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0016 8c0-4.42-3.58-8-8-8z"/></svg>
        GitHub
      </a>
    </header>
{statusbar()}

    <main>
      <section class="page-hero">
        <div class="eyebrow">API register</div>
        <h1>Complete API register</h1>
        <p class="hero-lede">Generated by <code>scripts/gen_api.py</code> from every package's <code>pkg.generated.mbti</code> and source <code>///</code> documentation comments: every public value, error, type, method and trait is listed here.</p>
      </section>
      <div class="api-toolbar">
        <label class="api-filter"><span>Filter</span><input type="search" data-api-filter placeholder="Search entries by name or documentation" aria-label="Filter API entries"></label>
        <nav class="api-jump" aria-label="Packages">{jump}</nav>
        <span class="api-count" data-api-showing>Showing {total} / {total} entries</span>
      </div>
      <div class="api-empty" data-api-empty>No matching entries.</div>
{body}    </main>

    <footer class="foot">
      <span>moondash — declarative reactive callback dashboard framework</span>
      <div class="foot-nav">
        <a href="index.html">Overview</a>
        <a href="guide.html">Manual</a>
        <a href="api.html">Register</a>
        <a href="showcase.html">Signal desk</a>
        <a href="https://github.com/moonbitstack/moondash" target="_blank" rel="noopener">GitHub</a>
      </div>
      <div class="edition-links">
        <span>Editions</span>
        <a class="edition-link" href="board-briefing.html">Board briefing</a>
        <a class="edition-link" href="annual-edition.html">Annual review</a>
      </div>
    </footer>
  </div>
</div>
</body>
</html>
"""
    return page


GEN_ATTR = re.compile(
    r'(?P<open><(?P<tag>[a-zA-Z][a-zA-Z0-9]*)\b[^>]*\bdata-gen="(?P<key>[^"]+)"[^>]*>)'
    r'(?P<value>[^<]*)'
    r'(?P<close></(?P=tag)>)'
)


def gen_values(packages: list[dict]) -> dict[str, str]:
    total = sum(len(p["entries"]) for p in packages)
    values = {
        "packages": str(len(packages)),
        "declarations": str(total),
        "subpackages": str(max(0, len(packages) - 1)),
    }
    for pkg in packages:
        values["pkg-" + pkg["name"].replace("/", "-")] = str(len(pkg["entries"]))
    return values


def sync_counts(packages: list[dict]) -> list[str]:
    """Fill every data-gen element in the hand-written pages from the parsed packages."""
    values = gen_values(packages)
    changed: list[str] = []
    for path in sorted(DOCS.glob("*.html")):
        if path.name == "api.html":
            continue
        text = path.read_text(encoding="utf-8")

        def repl(m: re.Match[str]) -> str:
            key = m.group("key")
            if key not in values:
                raise SystemExit(f"{path.name}: unknown data-gen key {key!r}")
            return f'{m.group("open")}{values[key]}{m.group("close")}'

        updated = GEN_ATTR.sub(repl, text)
        if updated != text:
            path.write_text(updated, encoding="utf-8", newline="\n")
            changed.append(path.name)
    return changed


def main() -> None:
    packages = collect_entries()
    OUT.parent.mkdir(parents=True, exist_ok=True)
    page = build_page(packages)
    if not page.endswith("\n"):
        page += "\n"
    OUT.write_text(page, encoding="utf-8", newline="\n")
    changed = sync_counts(packages)
    total = sum(len(p["entries"]) for p in packages)
    extra = f" (counts synced: {', '.join(changed)})" if changed else ""
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}: {len(packages)} packages, {total} entries{extra}")


if __name__ == "__main__":
    main()
