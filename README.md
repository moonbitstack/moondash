# moondash

Declarative reactive callback dashboard framework for MoonBit over `moonapi`, `moonasgi`, `moonplot`, `moondata`, `moonegui`, and `moonpane`.

## Packages

| Package | Responsibility |
| :---: | :--- |
| `spec` | `PropRef` (`input`/`output`/`state`), `Node`, `DashWidget` trait, `DeltaPatch`, `CallbackGraph` (3-colour DFS cycle detection + Kahn topo propagation) |
| `viz` | `plot_to_node` (`moonplot` SVG), `dataframe_to_table` (`moondata`), `render_egui_dashboard` (`moonegui` → `moonsurf.Frame`) |
| `serve` | `DashApp` (`moonpug` HTML shell, `to_api` `moonapi.App`, `to_asgi`, `dispatch_update`) |
| `web` | JS-target `mount_dashboard` (`moonpane` HTML & Canvas backends) |
| `laws` | Formally proved DAG & clamp invariants (`moon prove`) |

## Quick Start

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

## Consistency

| Component | Reference | Error |
| :---: | :---: | :---: |
| `CallbackGraph::affected_order` | Python Kahn topological sort | Exact order |
| `moondata` filter/sum/mean pipeline | Python reference aggregation | `< 1e-9` |

## Conformance

- Streaming dashboard state-store, ring-series retention, and layout/filter laws proved in `src/laws` (`moon prove src/laws`) and checked via `scripts/verify_dash_ref.py`.

## Licence

Apache-2.0. See [LICENSE](LICENSE).
