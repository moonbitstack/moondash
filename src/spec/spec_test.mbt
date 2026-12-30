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

///|
test "duplicate output rejection, allow_duplicate, prevent_initial_call" {
  let g = @spec.CallbackGraph::new()
  let noop = fn(_, _) { [@spec.DeltaPatch::NoUpdate] }
  g.register(
    @spec.CallbackDef::new(
      "w1",
      [@spec.input("a", "v")],
      [@spec.output("out", "v")],
      noop,
    ),
  )
  let dup : Result[Unit, @spec.Refused] = Ok(
    g.register(
      @spec.CallbackDef::new(
        "w2",
        [@spec.input("b", "v")],
        [@spec.output("out", "v")],
        noop,
      ),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(dup is Err(DuplicateOutput(_)))

  let g2 = @spec.CallbackGraph::new()
  g2.register(
    @spec.CallbackDef::new(
      "w1",
      [@spec.input("a", "v")],
      [@spec.output("out", "v")],
      noop,
      allow_duplicate=true,
    ),
  )
  g2.register(
    @spec.CallbackDef::new(
      "w2",
      [@spec.input("a", "v")],
      [@spec.output("out", "v")],
      noop,
      allow_duplicate=true,
      prevent_initial_call=true,
    ),
  )
  assert_eq(
    g2.plan_callbacks(@spec.input("a", "v"), is_initial=true).length(),
    1,
  )
  assert_eq(
    g2.plan_callbacks(@spec.input("a", "v"), is_initial=false).length(),
    2,
  )
}

///|
test "diamond glitch-free plan, coalesce, wildcards, cells, routes, limits" {
  // Diamond: a -> b, a -> c, (b, c) -> d
  let g = @spec.CallbackGraph::new()
  let noop = fn(_, _) { [] }
  g.register(
    @spec.CallbackDef::new(
      "ab",
      [@spec.input("a", "v")],
      [@spec.output("b", "v")],
      noop,
    ),
  )
  g.register(
    @spec.CallbackDef::new(
      "ac",
      [@spec.input("a", "v")],
      [@spec.output("c", "v")],
      noop,
    ),
  )
  g.register(
    @spec.CallbackDef::new(
      "bcd",
      [@spec.input("b", "v"), @spec.input("c", "v")],
      [@spec.output("d", "v")],
      noop,
    ),
  )
  let plan = g.plan_callbacks(@spec.input("a", "v"))
  let ids = plan.map(fn(cb) { cb.id })
  assert_eq(ids.length(), 3)
  assert_eq(ids[2], "bcd")

  // Last-write-wins coalescing
  let coalesced = @spec.coalesce_patches([
    @spec.DeltaPatch::NoUpdate,
    @spec.DeltaPatch::SetProp(
      target=@spec.output("x", "v"),
      value=Json::number(1.0),
    ),
    @spec.DeltaPatch::SetProp(
      target=@spec.output("y", "v"),
      value=Json::number(2.0),
    ),
    @spec.DeltaPatch::SetProp(
      target=@spec.output("x", "v"),
      value=Json::number(3.0),
    ),
  ])
  assert_eq(coalesced.length(), 2)
  assert_eq(
    coalesced[1],
    @spec.DeltaPatch::SetProp(
      target=@spec.output("x", "v"),
      value=Json::number(3.0),
    ),
  )

  // Pattern-matching wildcards
  let cards = [
    @spec.CompositeId::new("card", 0),
    @spec.CompositeId::new("card", 1),
    @spec.CompositeId::new("card", 2),
    @spec.CompositeId::new("other", 1),
  ]
  let trig = @spec.CompositeId::new("card", 2)
  assert_eq(
    @spec.resolve_matching_ids(cards, trig, @spec.Wildcard::All).length(),
    3,
  )
  assert_eq(@spec.resolve_matching_ids(cards, trig, @spec.Wildcard::Match), [
    trig,
  ])
  assert_eq(
    @spec.resolve_matching_ids(cards, trig, @spec.Wildcard::AllSmaller).length(),
    2,
  )

  // Reactive Cell & Derived
  let base = @spec.Cell::new("base", 10)
  let untouched = @spec.Cell::new("untouched", 5)
  let doubled = @spec.Derived::of("doubled", base, fn(x) { x * 2 })
  let other = @spec.Derived::of("other", untouched, fn(x) { x + 1 })
  assert_eq(doubled.get(), 20)
  assert_eq(other.get(), 6)
  base.set(15)
  assert_true(doubled.is_dirty())
  assert_false(other.is_dirty())
  assert_eq(doubled.get(), 30)
  assert_eq(doubled.eval_count(), 2)
  assert_eq(other.eval_count(), 1)

  // Store, interval, location, route matching
  assert_eq(@spec.store_node("st", kind=@spec.StoreKind::Local).id(), "st")
  assert_eq(@spec.interval_node("iv", interval_ms=500).id(), "iv")
  assert_eq(@spec.location_node("loc", pathname="/runs/42").id(), "loc")
  assert_eq(
    @spec.match_route("/runs/:id", "/runs/42"),
    Some(Map([("id", "42")])),
  )
  assert_eq(@spec.match_route("/runs/:id", "/other/42"), None)

  // Limits & budget
  assert_eq(@spec.consume_budget(10, 4), Some(6))
  assert_eq(@spec.consume_budget(3, 4), None)
  let over : Result[Unit, @spec.Refused] = Ok(
    @spec.Limits::{ ..@spec.Limits::default(), max_depth: 2, }.check_depth(5),
  ) catch {
    e => Err(e)
  }
  assert_true(over is Err(LimitExceeded(_)))
}
