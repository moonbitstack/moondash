///|
test "prop refs keys and node ids cover every variant" {
  let prop = @spec.input("slider", "value")
  assert_eq(prop.key(), "slider.value")
  assert_eq(@spec.output("chart", "figure").key(), "chart.figure")
  assert_eq(@spec.state("session", "token").key(), "session.token")
  assert_eq(@spec.Node::Container(id="box", children=[]).id(), "box")
  assert_eq(@spec.Node::Heading(id="h", text="Title").id(), "h")
  assert_eq(@spec.Node::Text(id="t", text="Body").id(), "t")
  assert_eq(
    @spec.Node::Slider(id="s", label="Level", min=0.0, max=1.0, value=0.5).id(),
    "s",
  )
  assert_eq(
    @spec.Node::Dropdown(id="d", label="Pick", options=["a", "b"], value="a").id(),
    "d",
  )
  assert_eq(@spec.Node::InputBox(id="i", label="Name", value="").id(), "i")
  assert_eq(@spec.Node::Button(id="b", label="Go", clicks=0).id(), "b")
  assert_eq(@spec.Node::Graph(id="g", svg="<svg/>").id(), "g")
  assert_eq(@spec.Node::Table(id="tb", columns=["x"], rows=[["1"]]).id(), "tb")
  assert_eq(@spec.Node::Custom(id="c", kind="meter", props=Map([])).id(), "c")
}

///|
test "callback graph rejects cycles and rolls back the rejected callback" {
  let graph = @spec.CallbackGraph::new()
  let pass = fn(_, _) { [@spec.DeltaPatch::NoUpdate] }
  graph.register(
    @spec.CallbackDef::new(
      "forward",
      [@spec.input("a", "value")],
      [@spec.output("b", "value")],
      pass,
    ),
  )
  let cycle : Result[Unit, @spec.Refused] = Ok(
    graph.register(
      @spec.CallbackDef::new(
        "backward",
        [@spec.input("b", "value")],
        [@spec.output("a", "value")],
        pass,
      ),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(cycle is Err(Cycle(_)))
  assert_eq(graph.affected_order(@spec.input("a", "value")), [
    "a.value", "b.value",
  ])
  assert_eq(graph.affected_order(@spec.input("missing", "value")), [])
  graph.register(
    @spec.CallbackDef::new(
      "second",
      [@spec.input("b", "value")],
      [@spec.output("c", "value")],
      pass,
    ),
  )
  assert_eq(graph.affected_order(@spec.input("a", "value")), [
    "a.value", "b.value", "c.value",
  ])
}

///|
struct MeterWidget {
  id : String
  level : Double
}

///|
impl @spec.DashWidget for MeterWidget with fn widget_kind(_) -> String {
  "meter"
}

///|
impl @spec.DashWidget for MeterWidget with fn widget_id(self) -> String {
  self.id
}

///|
impl @spec.DashWidget for MeterWidget with fn to_props(self) -> Map[
  String,
  Json,
] {
  Map([("level", Json::number(self.level))])
}

///|
test "widget bridge, schema fields and refused formatting" {
  let node = @spec.from_widget(MeterWidget::{ id: "m1", level: 0.75, })
  guard node is Custom(id~, kind~, props~) else { fail("expected custom node") }
  assert_eq(id, "m1")
  assert_eq(kind, "meter")
  assert_eq(props.get("level"), Some(Json::number(0.75)))
  let schema = @spec.node_schema()
  assert_true(schema.field("id") is Some(_))
  assert_true(schema.field("kind") is Some(_))
  assert_eq(
    Show::to_string(@spec.Refused::Cycle("loop")),
    "Refused::Cycle(loop)",
  )
  assert_eq(
    Show::to_string(@spec.Refused::UnknownComponent("x")),
    "Refused::UnknownComponent(x)",
  )
  assert_eq(
    Show::to_string(@spec.Refused::InvalidSchema("bad")),
    "Refused::InvalidSchema(bad)",
  )
  let patch = @spec.DeltaPatch::SetProp(
    target=@spec.output("b", "value"),
    value=Json::number(2.0),
  )
  let encoded = @moonjson.dumps(@json.ToJson::to_json(patch))
  assert_true(encoded.contains("\"SetProp\""))
  assert_true(encoded.contains("component_id"))
}
