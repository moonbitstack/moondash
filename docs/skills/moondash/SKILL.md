---
name: moondash
description: Declarative reactive callback dashboard framework for MoonBit over moonapi, moonasgi, moonplot, moondata, moonegui and moonpane.
---

# moondash

Use `moonbitstack/moondash` to declare reactive callback dashboards in MoonBit without hand-writing JavaScript.

## Install and import

Add `moonbitstack/moondash` with `moon add moonbitstack/moondash`, then construct a `DashApp`:

```mbt
test "skill import check" {
  let app = @moondash.DashApp::new(title="Skill")
  assert_eq(app.render_shell().contains("moondash-root"), true)
}
```

## Reactive callback graph

```mbt
test "skill dash" {
  let app = @moondash.DashApp::new(title="Skill")
  app.callback(
    @moondash.CallbackDef::new(
      "cb",
      [@moondash.input("a", "value")],
      [@moondash.output("b", "value")],
      fn(ins, _) {
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("b", "value"),
            value=ins[0],
          ),
        ]
      },
    ),
  )
  let patches = app.dispatch_update(@moondash.input("a", "value"), Json::string("ok"))
  assert_eq(patches.length(), 1)
}
```

## Charts and tables as declarative nodes

```mbt
test "skill nodes" {
  let df = @moondata.read_csv("region,revenue\nnorth,15\nsouth,25.5\n")
  let table = @moondash.dataframe_to_table("table", df, max_rows=1)
  assert_eq(table.id(), "table")
  let plot = @moonplot.plot().title("Revenue").geom_bar(["N", "S"], [15.0, 25.5])
  let graph = @moondash.plot_to_node("chart", plot, width=480.0, height=240.0)
  assert_eq(graph.id(), "chart")
}
```

## Serving

```mbt
test "skill routes" {
  let app = @moondash.DashApp::new(title="Routes")
  let api : @moonapi.App = app.to_api()
  assert_eq(api.routes().length(), 4)
}
```

## Rules

- Inputs, outputs and state are `PropRef` values with `component_id` and `prop`; their graph key is `component_id.prop`.
- `CallbackGraph::register` refuses cycles and rolls the callback back; each `dispatch_update` fires a callback at most once.
- Handlers receive all current input values in declaration order and state values in `states` order.
- `plot_to_node` and `dataframe_to_table` return `Node` values you can put directly into a `DashApp` layout.
- For sortable, brush-filtered tables use the `moonbitstack/moondash/table` package; for multimodal chat, image, audio and trace nodes use `moonbitstack/moondash/ai`.
