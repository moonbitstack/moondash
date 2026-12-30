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

///|
test "diamond dispatch runs join callback exactly once with fresh branches" {
  let app = @serve.DashApp::new(title="Diamond")
  let join_runs = Ref(0)
  app.callback(
    @spec.CallbackDef::new(
      "left",
      [@spec.input("a", "v")],
      [@spec.output("b", "v")],
      fn(ins, _) {
        let x = match ins[0] {
          Number(n, ..) => n
          _ => 0.0
        }
        [
          @spec.DeltaPatch::SetProp(
            target=@spec.output("b", "v"),
            value=Json::number(x + 1.0),
          ),
        ]
      },
    ),
  )
  app.callback(
    @spec.CallbackDef::new(
      "right",
      [@spec.input("a", "v")],
      [@spec.output("c", "v")],
      fn(ins, _) {
        let x = match ins[0] {
          Number(n, ..) => n
          _ => 0.0
        }
        [
          @spec.DeltaPatch::SetProp(
            target=@spec.output("c", "v"),
            value=Json::number(x * 10.0),
          ),
        ]
      },
    ),
  )
  app.callback(
    @spec.CallbackDef::new(
      "join",
      [@spec.input("b", "v"), @spec.input("c", "v")],
      [@spec.output("d", "v")],
      fn(ins, _) {
        join_runs.val = join_runs.val + 1
        let b = match ins[0] {
          Number(n, ..) => n
          _ => 0.0
        }
        let c = match ins[1] {
          Number(n, ..) => n
          _ => 0.0
        }
        [
          @spec.DeltaPatch::SetProp(
            target=@spec.output("d", "v"),
            value=Json::number(b + c),
          ),
        ]
      },
    ),
  )
  let _ = app.dispatch_update(@spec.input("a", "v"), Json::number(3.0))
  assert_eq(join_runs.val, 1)
  assert_eq(app.get_prop(@spec.output("d", "v")), Json::number(34.0))
}

///|
test "multi-session state isolation across concurrent session ids" {
  let app = @serve.DashApp::new(title="Sessions")
  app.callback(
    @spec.CallbackDef::new(
      "double",
      [@spec.input("s", "v")],
      [@spec.output("o", "v")],
      fn(ins, _) {
        let x = match ins[0] {
          Number(n, ..) => n
          _ => 0.0
        }
        [
          @spec.DeltaPatch::SetProp(
            target=@spec.output("o", "v"),
            value=Json::number(x * 2.0),
          ),
        ]
      },
    ),
  )
  for i = 0; i < 25; i = i + 1 {
    let sid = "sess-\{i}"
    let _ = app.dispatch_session(
      sid,
      @spec.input("s", "v"),
      Json::number(i.to_double()),
    )
  }
  assert_eq(
    app.get_session_prop("sess-0", @spec.output("o", "v")),
    Json::number(0.0),
  )
  assert_eq(
    app.get_session_prop("sess-7", @spec.output("o", "v")),
    Json::number(14.0),
  )
  assert_eq(
    app.get_session_prop("sess-24", @spec.output("o", "v")),
    Json::number(48.0),
  )
  app.clear_session("sess-7")
  assert_eq(
    app.get_session_prop("sess-7", @spec.output("o", "v")),
    Json::null(),
  )
}
