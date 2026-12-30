///|
test "StreamEvent formats W3C SSE frame and DeltaStream enforces bound" {
  let ev = @serve.StreamEvent::new(
    "delta",
    Json::object(Map([("k", Json::string("v"))])),
    id="1",
  )
  let sse = ev.to_sse()
  assert_true(sse.contains("id: 1\n"))
  assert_true(sse.contains("event: delta\n"))
  assert_true(sse.contains("data: "))
  assert_true(sse.has_suffix("\n\n"))

  let stream = @serve.DeltaStream::new(session_id="s1", max_events=2)
  let _ = stream.push_event("a", Json::number(1.0))
  let _ = stream.push_event("b", Json::number(2.0))
  let _ = stream.push_event("c", Json::number(3.0))
  assert_eq(stream.events.length(), 2)
  assert_eq(stream.events[0].event, "b")
  assert_eq(stream.events[1].event, "c")
  let body = stream.drain_sse()
  assert_true(body.contains("event: b\n"))
  assert_true(body.contains("event: c\n"))
  assert_eq(stream.events.length(), 0)
}

///|
test "DashApp stream_update emits delta patches and respects cancellation" {
  let app = @serve.DashApp::new(title="Stream")
  app.callback(
    @spec.CallbackDef::new(
      "double",
      [@spec.input("x", "value")],
      [@spec.output("y", "value")],
      fn(ins, _) {
        let n = match ins[0] {
          Number(v, ..) => v
          _ => 0.0
        }
        [
          @spec.DeltaPatch::SetProp(
            target=@spec.output("y", "value"),
            value=Json::number(n * 2.0),
          ),
        ]
      },
    ),
  )
  let stream = @serve.DeltaStream::new(session_id="u1")
  let patches = app.stream_update(
    "u1",
    @spec.input("x", "value"),
    Json::number(5.0),
    stream,
  )
  assert_eq(patches.length(), 1)
  assert_eq(
    app.get_session_prop("u1", @spec.output("y", "value")),
    Json::number(10.0),
  )
  let sse = stream.drain_sse()
  assert_true(sse.contains("event: delta\n"))

  let _ = stream.cancel(reason="user aborted")
  let skipped = app.stream_update(
    "u1",
    @spec.input("x", "value"),
    Json::number(99.0),
    stream,
  )
  assert_eq(skipped.length(), 0)
  assert_eq(
    app.get_session_prop("u1", @spec.output("y", "value")),
    Json::number(10.0),
  )
  let cancel_sse = stream.drain_sse()
  assert_true(cancel_sse.contains("event: cancelled\n"))
}

///|
test "DashApp run_stream_job completes and stops early on cancel" {
  let app = @serve.DashApp::new(title="Job")
  let stream = @serve.DeltaStream::new(session_id="j1")
  let done = app.run_stream_job("j1", "train", 3, stream, fn(step, _tok) {
    [
      @spec.DeltaPatch::SetProp(
        target=@spec.output("loss", "value"),
        value=Json::number((3 - step).to_double()),
      ),
    ]
  })
  assert_true(done)
  assert_eq(
    app.get_session_prop("j1", @spec.output("loss", "value")),
    Json::number(1.0),
  )
  let body = stream.drain_sse()
  assert_true(body.contains("event: progress\n"))
  assert_true(body.contains("event: done\n"))

  let cancel_stream = @serve.DeltaStream::new(session_id="j2")
  let mut steps_run = 0
  let completed = app.run_stream_job("j2", "infer", 5, cancel_stream, fn(
    step,
    tok,
  ) {
    steps_run = steps_run + 1
    if step == 1 {
      tok.cancel(reason="stop now")
    }
    [
      @spec.DeltaPatch::SetProp(
        target=@spec.output("step", "value"),
        value=Json::number(step.to_double()),
      ),
    ]
  })
  assert_false(completed)
  assert_eq(steps_run, 2)
  assert_eq(cancel_stream.is_cancelled(), true)
  let stopped_body = cancel_stream.drain_sse()
  assert_true(stopped_body.contains("event: cancelled\n"))
  assert_false(stopped_body.contains("event: done\n"))
}

///|
test "DashApp to_stream_api adds SSE route without altering to_api" {
  let app = @serve.DashApp::new()
  assert_eq(app.to_api().routes().length(), 4)
  assert_eq(app.to_stream_api().routes().length(), 5)
}
