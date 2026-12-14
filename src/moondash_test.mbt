///|
test "differential parity vs python kahn topo sort and tabular aggregation" {
  let g = @moondash.CallbackGraph::new()
  g.register(
    @moondash.CallbackDef::new(
      "cb1",
      [@moondash.input("slider", "value")],
      [@moondash.output("filter", "text")],
      fn(ins, _) {
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("filter", "text"),
            value=ins[0],
          ),
        ]
      },
    ),
  )
  g.register(
    @moondash.CallbackDef::new(
      "cb2",
      [@moondash.input("filter", "text")],
      [@moondash.output("chart", "figure")],
      fn(_, _) { [@moondash.DeltaPatch::NoUpdate] },
    ),
  )
  g.register(
    @moondash.CallbackDef::new(
      "cb3",
      [@moondash.input("slider", "value"), @moondash.input("filter", "text")],
      [@moondash.output("summary", "children")],
      fn(_, _) { [@moondash.DeltaPatch::NoUpdate] },
    ),
  )
  let order = g.affected_order(@moondash.input("slider", "value"))
  assert_eq(order, [
    "slider.value", "filter.text", "chart.figure", "summary.children",
  ])
  let csv = "region,revenue\nnorth,15\nsouth,25.5\neast,42\nwest,18\nnorth,31.5\n"
  let df = @moondata.read_csv(csv)
  let filtered = @moondata.collect(
    @moondata.LazyFrame::from_df(df).filter(
      @moondata.col("revenue").ge(@moondata.lit_f64(20.0)),
    ),
  )
  assert_eq(filtered.height(), 3)
  let agg = @moondata.collect(
    @moondata.LazyFrame::from_df(df)
    .filter(@moondata.col("revenue").ge(@moondata.lit_f64(20.0)))
    .select([
      @moondata.col("revenue").sum().alias_("rev_sum"),
      @moondata.col("revenue").mean().alias_("rev_mean"),
    ]),
  )
  let sum_v = agg.column("rev_sum").get(0).as_f64().unwrap()
  let mean_v = agg.column("rev_mean").get(0).as_f64().unwrap()
  assert_true((sum_v - 99.0).abs() < 1.0e-9)
  assert_true((mean_v - 33.0).abs() < 1.0e-9)
}

///|
test "cycle rejection, multi-step reactive dispatch, moonplot and egui frame" {
  let app = @moondash.DashApp::new(title="Test Dash", layout=[
    @moondash.Node::Slider(
      id="k",
      label="Threshold",
      min=0.0,
      max=100.0,
      value=10.0,
    ),
    @moondash.plot_to_node(
      "plt",
      @moonplot.plot().geom_line([0.0, 1.0], [1.0, 2.0]),
    ),
  ])
  app.callback(
    @moondash.CallbackDef::new(
      "step1",
      [@moondash.input("k", "value")],
      [@moondash.output("mid", "val")],
      fn(ins, _) {
        let v = match ins[0] {
          Number(n, ..) => n * 2.0
          _ => 0.0
        }
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("mid", "val"),
            value=@json.Json::number(v),
          ),
        ]
      },
    ),
  )
  app.callback(
    @moondash.CallbackDef::new(
      "step2",
      [@moondash.input("mid", "val")],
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
  let cyc_res : Result[Unit, @moondash.Refused] = Ok(
    app.callback(
      @moondash.CallbackDef::new(
        "bad",
        [@moondash.input("out", "text")],
        [@moondash.output("k", "value")],
        fn(_, _) { [] },
      ),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(cyc_res is Err(Cycle(_)))
  let patches = app.dispatch_update(
    @moondash.input("k", "value"),
    @json.Json::number(12.5),
  )
  assert_eq(patches.length(), 2)
  assert_eq(
    app.get_prop(@moondash.output("out", "text")),
    @json.Json::number(25.0),
  )
  let shell = app.render_shell()
  assert_true(shell.contains("moondash-root"))
  let frame = @moondash.render_egui_dashboard(app.layout, title="Test Dash")
  assert_true(frame.draw.length() > 0)
}
