///|
test "mount_dashboard returns html fragment and canvas ops" {
  let nodes = [
    @spec.Node::Heading(id="h", text="Offline BI"),
    @spec.Node::Slider(id="s", label="Threshold", min=0.0, max=10.0, value=3.0),
  ]
  let (html, ops) = @web.mount_dashboard(nodes, title="Offline BI")
  assert_true(html.length() > 0)
  assert_true(ops.length() > 0)
}

///|
test "WasmDashRuntime dispatches diamond graph glitch-free" {
  let rt = @web.WasmDashRuntime::new(title="Local Diamond", layout=[
    @spec.Node::Slider(id="a", label="A", min=0.0, max=10.0, value=2.0),
  ])
  let join_runs = Ref(0)
  rt.callback(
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
  rt.callback(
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
  rt.callback(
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
  let patches = rt.dispatch(@spec.input("a", "v"), Json::number(3.0))
  assert_eq(join_runs.val, 1)
  assert_eq(rt.get_prop(@spec.output("d", "v")), Json::number(34.0))
  assert_eq(patches.length(), 3)
}

///|
test "WasmDashRuntime hash state roundtrip and malformed rejection" {
  let rt = @web.WasmDashRuntime::new(title="Shareable")
  rt.set_prop(@spec.input("q", "value"), Json::string("hello world&x=1"))
  rt.set_prop(@spec.input("n", "value"), Json::number(42.0))
  let hash = rt.encode_hash_state()
  assert_true(hash.has_prefix("#state="))

  let copy = @web.WasmDashRuntime::new(title="Shareable")
  let count = copy.restore_hash_state(hash)
  assert_eq(count, 2)
  assert_eq(
    copy.get_prop(@spec.input("q", "value")),
    Json::string("hello world&x=1"),
  )
  assert_eq(copy.get_prop(@spec.input("n", "value")), Json::number(42.0))

  let bad : Result[Int32, @spec.Refused] = Ok(
    copy.restore_hash_state("not-a-hash"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad is Err(InvalidSchema(_)))
}

///|
test "WasmDashRuntime export_static_html embeds state and layout" {
  let rt = @web.WasmDashRuntime::new(title="Static Export", layout=[
    @spec.Node::Text(id="t", text="Ready"),
  ])
  rt.set_prop(@spec.input("t", "text"), Json::string("Ready"))
  let html = rt.export_static_html()
  assert_true(html.contains("<title>Static Export</title>"))
  assert_true(html.contains("data-runtime=\"wasm\""))
  assert_true(html.contains("data-layout="))
  assert_true(html.contains("data-state="))
}
