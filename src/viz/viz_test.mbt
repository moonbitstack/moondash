///|
test "table conversion truncates rows and keeps column names" {
  let df = @moondata.read_csv("name,val\na,1\nb,2\nc,3\n")
  let node = @viz.dataframe_to_table("tbl", df, max_rows=2)
  guard node is Table(id~, columns~, rows~) else {
    fail("expected a table node")
  }
  assert_eq(id, "tbl")
  assert_eq(columns, ["name", "val"])
  assert_eq(rows.length(), 2)
  assert_eq(rows[0], ["a", "1"])
  assert_eq(rows[1], ["b", "2"])
}

///|
test "plot conversion embeds the rendered svg" {
  let plot = @moonplot.plot()
    .title("Trend")
    .geom_line([0.0, 1.0, 2.0], [1.0, 3.0, 2.0])
  let node = @viz.plot_to_node("fig", plot, width=480.0, height=240.0)
  guard node is Graph(id~, svg~) else { fail("expected a graph node") }
  assert_eq(id, "fig")
  assert_true(svg.contains("<svg"))
  assert_true(svg.contains("width=\"480\""))
  assert_true(svg.contains("height=\"240\""))
}

///|
test "egui dashboard renders every declarative node kind" {
  let nodes : Array[@spec.Node] = [
    @spec.Node::Heading(id="h", text="Heading"),
    @spec.Node::Text(id="t", text="Text"),
    @spec.Node::Slider(id="s", label="Level", min=0.0, max=10.0, value=4.0),
    @spec.Node::Dropdown(id="d", label="Mode", options=["a", "b"], value="a"),
    @spec.Node::InputBox(id="i", label="Name", value="v"),
    @spec.Node::Button(id="b", label="Run", clicks=0),
    @spec.Node::Graph(id="g", svg="<svg/>"),
    @spec.Node::Table(id="tb", columns=["x"], rows=[["1"]]),
    @spec.Node::Custom(id="c", kind="meter", props=Map([])),
    @spec.Node::Container(id="box", children=[
      @spec.Node::Text(id="child", text="Nested"),
    ]),
  ]
  let frame = @viz.render_egui_dashboard(nodes, title="All Nodes")
  assert_true(frame.draw.length() > 0)
}

///|
test "cross_filter_table links moonplot brush event to datatable" {
  let df = @moondata.read_csv("x,y\n1,10\n5,25\n9,40\n")
  let dt = @table.DataTable::new(df)
  let ev = @viz.BrushEvent::rect("scatter", "x", 2.0, 8.0, "y", 20.0, 30.0)
  let out = @viz.cross_filter_table(dt, ev)
  assert_eq(out.height(), 1)
  assert_eq(out.to_frame().column("x").get(0).as_f64(), Some(5.0))
}
