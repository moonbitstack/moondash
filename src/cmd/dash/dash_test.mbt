// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "compile_callbacks and emit_callbacks_mbt parse #dash.callback via moonast" {
  let src =
    #|#dash.callback(id="update-kpi", inputs="slider.value", outputs="kpi.text", states="region.value")
    #|pub fn on_slider(inputs : Array[Json], states : Array[Json]) -> Array[Int] {
    #|  ignore(inputs)
    #|  ignore(states)
    #|  []
    #|}
    #|
  let bindings = match @dash.compile_callbacks("app.mbt", src) {
    Ok(bs) => bs
    Err(msg) => fail("compile_callbacks failed: \{msg}")
  }
  assert_eq(bindings.length(), 1)
  assert_eq(bindings[0].id, "update-kpi")
  assert_eq(bindings[0].func_name, "on_slider")
  assert_eq(bindings[0].inputs, [("slider", "value")])
  assert_eq(bindings[0].outputs, [("kpi", "text")])
  assert_eq(bindings[0].states, [("region", "value")])

  let code = match @dash.emit_callbacks_mbt("app.mbt", src) {
    Ok(c) => c
    Err(msg) => fail("emit failed: \{msg}")
  }
  assert_true(code.contains("register_dash_callbacks"))
  assert_true(code.contains("@spec.input(\"slider\", \"value\")"))
  assert_true(code.contains("@spec.output(\"kpi\", \"text\")"))
  assert_true(code.contains("@spec.state(\"region\", \"value\")"))
  assert_true(code.contains("on_slider"))

  // Reject malformed prop ref missing dot
  let bad =
    #|#dash.callback(inputs="nodot", outputs="kpi.text")
    #|pub fn bad_cb() -> Unit { () }
    #|
  assert_true(@dash.compile_callbacks("bad.mbt", bad) is Err(_))
}
