///|
test "dispatch reads state inputs and updates properties" {
  let app = @serve.DashApp::new(title="State Check", layout=[
    @spec.Node::Slider(id="s", label="Level", min=0.0, max=10.0, value=2.0),
  ])
  app.set_prop(@spec.state("session", "bias"), Json::number(3.0))
  app.callback(
    @spec.CallbackDef::new(
      "compute",
      [@spec.input("s", "value")],
      [@spec.output("out", "value")],
      fn(ins, states) {
        let a = match ins[0] {
          Number(v, ..) => v
          _ => 0.0
        }
        let b = match states[0] {
          Number(v, ..) => v
          _ => 0.0
        }
        [
          @spec.DeltaPatch::SetProp(
            target=@spec.output("out", "value"),
            value=Json::number(a + b),
          ),
        ]
      },
      states=[@spec.state("session", "bias")],
    ),
  )
  assert_eq(app.get_prop(@spec.state("session", "bias")), Json::number(3.0))
  let patches = app.dispatch_update(
    @spec.input("s", "value"),
    Json::number(4.5),
  )
  assert_eq(patches.length(), 1)
  assert_eq(app.get_prop(@spec.output("out", "value")), Json::number(7.5))
  assert_eq(app.get_prop(@spec.input("s", "value")), Json::number(4.5))
  let shell = app.render_shell()
  assert_true(shell.contains("State Check"))
  assert_true(shell.contains("moondash-root"))
}

///|
test "cycle registration is refused and api exposes the dashboard routes" {
  let app = @serve.DashApp::new()
  app.callback(
    @spec.CallbackDef::new(
      "a_to_b",
      [@spec.input("a", "value")],
      [@spec.output("b", "value")],
      fn(_, _) { [@spec.DeltaPatch::NoUpdate] },
    ),
  )
  let cycle : Result[Unit, @spec.Refused] = Ok(
    app.callback(
      @spec.CallbackDef::new(
        "b_to_a",
        [@spec.input("b", "value")],
        [@spec.output("a", "value")],
        fn(_, _) { [@spec.DeltaPatch::NoUpdate] },
      ),
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(cycle is Err(Cycle(_)))
  let api = app.to_api()
  assert_eq(api.routes().length(), 4)
  assert_eq(Show::to_string(@spec.Refused::Cycle("x")), "Refused::Cycle(x)")
}
