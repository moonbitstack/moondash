///|
fn main {
  let df = try! @moondata.read_csv(
    "region,revenue\nnorth,15\nsouth,25.5\neast,42\n",
  )
  let tbl = @moondash.dataframe_to_table("sales-tbl", df)
  let plt = @moonplot.plot()
    .title("Revenue")
    .geom_bar(["N", "S", "E"], [15.0, 25.5, 42.0])
  let fig = @moondash.plot_to_node("sales-fig", plt)
  let app = @moondash.DashApp::new(title="Sales Dashboard", layout=[tbl, fig])
  try! app.callback(
    @moondash.CallbackDef::new(
      "cb1",
      [@moondash.input("min-rev", "value")],
      [@moondash.output("sales-summary", "text")],
      fn(ins, _) {
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("sales-summary", "text"),
            value=ins[0],
          ),
        ]
      },
    ),
  )
  let patches = try! app.dispatch_update(
    @moondash.input("min-rev", "value"),
    @json.Json::number(20.0),
  )
  let frame = @moondash.render_egui_dashboard(
    app.layout,
    title="Sales Dashboard",
  )
  println(
    "01-sales-dashboard OK: patches=\{patches.length()}, frame_cmds=\{frame.draw.length()}",
  )
}
