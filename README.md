<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-night.svg">
  <img src="docs/assets/logo.svg" alt="moondash mark" width="96" height="96" />
</picture>

# moondash

Declarative reactive callback dashboards for MoonBit — declare a callback graph once, dispatch a change, and delta patches update every readout, chart, table and HTTP endpoint together.

<p>
<a href="https://moonbitstack.github.io/moondash/"><b>Overview</b></a> &nbsp;·&nbsp;
<a href="https://moonbitstack.github.io/moondash/guide.html"><b>Manual</b></a> &nbsp;·&nbsp;
<a href="https://moonbitstack.github.io/moondash/api.html"><b>API register</b></a> &nbsp;·&nbsp;
<a href="https://mooncakes.io/docs/moonbitstack/moondash"><b>mooncakes</b></a>
</p>

<p><a href="https://moonbitstack.github.io/moondash/showcase.html">Live signal desk</a></p>

</div>

---

## What it does

`moondash` turns a set of controls, derived properties and data displays into one callback graph:

- **Declare once** — `PropRef` (`input` / `output` / `state`), `Node` layout trees, `DashWidget` widgets and `CallbackDef` handlers.
- **Guard the graph** — `CallbackGraph` rejects feedback loops with three-colour DFS and rolls the rejected callback back.
- **Dispatch in order** — `DashApp::dispatch_update` writes the trigger value, walks the reachable subgraph in Kahn topological order, runs each callback at most once and folds `SetProp` patches back into the store.
- **Render anywhere** — `plot_to_node` wraps `moonplot` SVG, `dataframe_to_table` wraps `moondata` rows, `render_egui_dashboard` produces a `moonsurf.Frame`, and `mount_dashboard` presents the same tree on `moonpane` HTML and Canvas backends.
- **Interactive tables and AI components** — the `table` package adds sorting, brush filters and copy-on-write edits, while `ai` adds `ChatBox`, `ImageCanvas`, `AudioWave`, `TraceCard` and streaming token patches.
- **Serve** — `to_api` exposes `GET /`, `GET /_dash-layout`, `GET /_dash-dependencies` and `POST /_dash-update-component`; `to_asgi` adapts the same app for `moonasgi`.

## Packages

| Package | Responsibility |
| :---: | :--- |
| `moondash` | Root facade re-exporting common entry points |
| `spec` | `PropRef`, `Node` tree, `DashWidget`, `DeltaPatch`, `CallbackGraph` (three-colour DFS + Kahn order) |
| `serve` | `DashApp` property store, dispatch, `moonpug` shell, `moonapi` routes and `moonasgi` adapter |
| `viz` | `plot_to_node` (`moonplot` SVG), `dataframe_to_table` (`moondata`), `render_egui_dashboard` (`moonegui` → `moonsurf.Frame`) |
| `table` | Interactive `DataTable`: sorting, brush filters, selection, conditional cell rules, viewport windowing and copy-on-write edits |
| `ai` | Multimodal components: `ChatBox`, streaming token patches, `TraceCard`, `ImageCanvas`, `AudioWave` and model forms |
| `web` | JS target `mount_dashboard` (`moonpane` HTML & Canvas backends) |
| `laws` | Formally proved bounds for topological counts, slider clamp, table slices and DAG depth |
| `cmd/dash` | Compile-time `#dash.callback` annotation compiler and registration emitter |

## Quick start

```sh
moon add moonbitstack/moondash
```

```mbt
test "readme quick start" {
  let app = @moondash.DashApp::new(
    title="Demo",
    layout=[@moondash.Node::Heading(id="h1", text="Sales")],
  )
  app.callback(
    @moondash.CallbackDef::new(
      "echo",
      [@moondash.input("in", "value")],
      [@moondash.output("out", "text")],
      fn(ins, _) {
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("out", "text"),
            value=ins[0],
          ),
        ]
      },
    ),
  )
  let patches = app.dispatch_update(
    @moondash.input("in", "value"),
    Json::number(42.0),
  )
  assert_eq(patches.length(), 1)
}
```

Build a chart node from a `moonplot` grammar plot and a table node from `moondata`:

```mbt
test "readme viz nodes" {
  let df = @moondata.read_csv("region,revenue\nnorth,15\nsouth,25.5\neast,42\n")
  let table = @moondash.dataframe_to_table("sales", df, max_rows=2)
  assert_eq(table.id(), "sales")
  let plot = @moonplot.plot()
    .title("Revenue")
    .geom_bar(["N", "S", "E"], [15.0, 25.5, 42.0])
  let fig = @moondash.plot_to_node("revenue", plot, width=480.0, height=240.0)
  assert_eq(fig.id(), "revenue")
}
```

## Interactive exhibit

The live signal desk on the documentation site is compiled from `src/examples/browser/` to `docs/engine/` by the docs workflow: multi-select regions, product sleeve, minimum row value, Base / Upside / Stress scenario, exhibit dimension and view all dispatch through the compiled callback graph, updating KPI readouts, the `moonplot` SVG, contribution ranking, the callback graph panel and the `moondata` ledger.

## Documentation

- [Overview and live desk](https://moonbitstack.github.io/moondash/)
- [Manual](https://moonbitstack.github.io/moondash/guide.html)
- [API register](https://moonbitstack.github.io/moondash/api.html)
- [Signal desk showcase](https://moonbitstack.github.io/moondash/showcase.html)
- Special editions: [Board briefing](https://moonbitstack.github.io/moondash/board-briefing.html) · [Annual review](https://moonbitstack.github.io/moondash/annual-edition.html)

## Conformance

Every commit runs the CI workflow across `ubuntu-26.04`, `macos-26`, and `windows-2025`:

- `moon check --target all --deny-warn`, `moon build --target all`, and `moon test --target all`
- Formal proofs in `src/laws` verified with `moon prove src/laws` (Z3)
- Reference conformance via `python3 scripts/verify_dash_ref.py` (Kahn topological order and tabular filter parity)
- Executable examples, `scripts/check_snippets.py`, `scripts/check_site.py`, `agentskills validate` on `docs/skills/*`, `moon fmt`, and `moon info --target all`
- Black-box browser E2E suite in `e2e/` against the compiled JS engine (`src/examples/browser`)

## Licence

Apache-2.0. See [LICENSE](LICENSE).
