///|
/// Cooperative cancellation flag shared between a caller and a streaming job.
pub struct CancelFlag {
  cancelled : Ref[Bool]
  reason_text : Ref[String]
}

///|
/// Create an active (non-cancelled) cancellation flag.
pub fn CancelFlag::new() -> CancelFlag {
  { cancelled: Ref(false), reason_text: Ref(""), }
}

///|
/// Signal cancellation with an optional human-readable reason.
pub fn CancelFlag::cancel(
  self : CancelFlag,
  reason~ : String = "cancelled",
) -> Unit {
  self.cancelled.val = true
  self.reason_text.val = reason
}

///|
/// Return whether cancellation has been requested.
pub fn CancelFlag::is_cancelled(self : CancelFlag) -> Bool {
  self.cancelled.val
}

///|
/// Return the cancellation reason recorded when `cancel` was called.
pub fn CancelFlag::reason(self : CancelFlag) -> String {
  self.reason_text.val
}

///|
/// Clear the cancellation state so the flag can be reused.
pub fn CancelFlag::reset(self : CancelFlag) -> Unit {
  self.cancelled.val = false
  self.reason_text.val = ""
}

///|
/// One Server-Sent Event frame carrying a dashboard delta, progress, or status payload.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct StreamEvent {
  id : String
  event : String
  data : @json.Json
}

///|
/// Construct a `StreamEvent`.
pub fn StreamEvent::new(
  event : String,
  data : @json.Json,
  id~ : String = "",
) -> StreamEvent {
  { id, event, data, }
}

///|
/// Wrap a `DeltaPatch` as a `"delta"` SSE event.
pub fn StreamEvent::from_patch(
  patch : @spec.DeltaPatch,
  id~ : String = "",
) -> StreamEvent {
  { id, event: "delta", data: @json.ToJson::to_json(patch), }
}

///|
/// Format the event as a W3C `text/event-stream` block terminated by a blank line.
pub fn StreamEvent::to_sse(self : StreamEvent) -> String {
  let sb = StringBuilder()
  if !self.id.is_empty() {
    sb.write_string("id: \{self.id}\n")
  }
  if !self.event.is_empty() {
    sb.write_string("event: \{self.event}\n")
  }
  let payload = @moonjson.dumps(self.data)
  sb.write_string("data: \{payload}\n\n")
  sb.to_string()
}

///|
/// Encode a slice of stream events into one `text/event-stream` response body.
pub fn format_sse_response(events : ArrayView[StreamEvent]) -> String {
  let sb = StringBuilder()
  for ev in events {
    sb.write_string(ev.to_sse())
  }
  sb.to_string()
}

///|
/// Session-scoped bounded delta event stream supporting cooperative cancellation.
pub struct DeltaStream {
  session_id : String
  mut next_seq : Int32
  events : Array[StreamEvent]
  token : CancelFlag
  max_events : Int32
}

///|
/// Create a new stream bound to a session id and optional cancellation token.
pub fn DeltaStream::new(
  session_id~ : String = "default",
  token~ : CancelFlag = CancelFlag::new(),
  max_events~ : Int32 = 1024,
) -> DeltaStream {
  let bound = if max_events <= 0 { 1 } else { max_events }
  { session_id, next_seq: 1, events: [], token, max_events: bound, }
}

///|
/// Return whether the underlying cancellation flag has been tripped.
pub fn DeltaStream::is_cancelled(self : DeltaStream) -> Bool {
  self.token.is_cancelled()
}

///|
fn DeltaStream::append(
  self : DeltaStream,
  event : String,
  data : @json.Json,
) -> StreamEvent {
  let id = self.next_seq.to_string()
  self.next_seq = self.next_seq + 1
  let ev = StreamEvent::new(event, data, id~)
  if self.events.length() >= self.max_events {
    let _ = self.events.remove(0)
  }
  self.events.push(ev)
  ev
}

///|
/// Push a named JSON event if the stream has not been cancelled.
pub fn DeltaStream::push_event(
  self : DeltaStream,
  event : String,
  data : @json.Json,
) -> StreamEvent? {
  if self.is_cancelled() {
    return None
  }
  Some(self.append(event, data))
}

///|
/// Push a `DeltaPatch` onto the stream if active.
pub fn DeltaStream::push_patch(
  self : DeltaStream,
  patch : @spec.DeltaPatch,
) -> StreamEvent? {
  if self.is_cancelled() {
    return None
  }
  Some(self.append("delta", @json.ToJson::to_json(patch)))
}

///|
/// Push a structured progress update event if active.
pub fn DeltaStream::push_progress(
  self : DeltaStream,
  task_id : String,
  current : Int32,
  total : Int32,
  message~ : String = "",
) -> StreamEvent? {
  if self.is_cancelled() {
    return None
  }
  let pct = if total <= 0 {
    0.0
  } else {
    current.to_double() * 100.0 / total.to_double()
  }
  let payload = @json.Json::object(
    Map([
      ("task_id", @json.Json::string(task_id)),
      ("current", @json.Json::number(current.to_double())),
      ("total", @json.Json::number(total.to_double())),
      ("percent", @json.Json::number(pct)),
      ("message", @json.Json::string(message)),
    ]),
  )
  Some(self.append("progress", payload))
}

///|
/// Emit a terminal `"done"` event carrying a status label.
pub fn DeltaStream::finish(
  self : DeltaStream,
  status~ : String = "done",
) -> StreamEvent {
  self.append(
    "done",
    @json.Json::object(Map([("status", @json.Json::string(status))])),
  )
}

///|
/// Trip the cancellation flag and emit a terminal `"cancelled"` event.
pub fn DeltaStream::cancel(
  self : DeltaStream,
  reason~ : String = "cancelled",
) -> StreamEvent {
  self.token.cancel(reason~)
  self.append(
    "cancelled",
    @json.Json::object(Map([("reason", @json.Json::string(reason))])),
  )
}

///|
/// Encode all buffered events as SSE frames and clear the buffer.
pub fn DeltaStream::drain_sse(self : DeltaStream) -> String {
  let out = format_sse_response(self.events)
  self.events.clear()
  out
}

///|
/// Dispatch a reactive update within `session_id` and push every resulting
/// `DeltaPatch` onto `stream`. Returns `[]` after emitting `"cancelled"` if
/// the stream token is already cancelled.
pub fn DashApp::stream_update(
  self : DashApp,
  session_id : String,
  trigger : @spec.PropRef,
  value : @json.Json,
  stream : DeltaStream,
  is_initial~ : Bool = false,
  coalesce~ : Bool = true,
) -> Array[@spec.DeltaPatch] raise @spec.Refused {
  if stream.is_cancelled() {
    let reason = stream.token.reason()
    let _ = stream.append(
      "cancelled",
      @json.Json::object(Map([("reason", @json.Json::string(reason))])),
    )
    return []
  }
  let patches = self.dispatch_session(
    session_id,
    trigger,
    value,
    is_initial~,
    coalesce~,
  )
  for p in patches {
    let _ = stream.push_patch(p)
  }
  patches
}

///|
/// Run a cancellable multi-step background job, applying emitted `SetProp`
/// patches to `session_id` and pushing progress + delta events onto `stream`.
/// Returns `true` when all steps complete, or `false` when cancelled.
pub fn DashApp::run_stream_job(
  self : DashApp,
  session_id : String,
  task_id : String,
  total_steps : Int32,
  stream : DeltaStream,
  step_fn : (Int32, CancelFlag) -> Array[@spec.DeltaPatch],
) -> Bool {
  let steps = if total_steps < 0 { 0 } else { total_steps }
  for i = 0; i < steps; i = i + 1 {
    if stream.token.is_cancelled() {
      let reason = stream.token.reason()
      let _ = stream.append(
        "cancelled",
        @json.Json::object(
          Map([
            ("task_id", @json.Json::string(task_id)),
            ("step", @json.Json::number(i.to_double())),
            ("reason", @json.Json::string(reason)),
          ]),
        ),
      )
      return false
    }
    let emitted = step_fn(i, stream.token)
    if stream.token.is_cancelled() {
      let reason = stream.token.reason()
      let _ = stream.append(
        "cancelled",
        @json.Json::object(
          Map([
            ("task_id", @json.Json::string(task_id)),
            ("step", @json.Json::number(i.to_double())),
            ("reason", @json.Json::string(reason)),
          ]),
        ),
      )
      return false
    }
    for p in emitted {
      match p {
        SetProp(target~, value~) =>
          self.set_session_prop(session_id, target, value)
        ReplaceNode(..) | NoUpdate => ()
      }
      let _ = stream.push_patch(p)
    }
    let _ = stream.push_progress(task_id, i + 1, steps)
  }
  let _ = stream.finish()
  true
}

///|
/// Build a `moonapi` app containing the standard dashboard routes plus
/// `POST /_dash-stream-update` returning `text/event-stream` delta frames.
pub fn DashApp::to_stream_api(self : DashApp) -> @moonapi.App {
  let app = self.to_api()
  app.post("/_dash-stream-update", fn(ctx) {
    let body = @moonjson.loads(
      ctx.request.body.to_unchecked_string(),
      flavor=@moonjson.strict,
    ) catch {
      _ => return @moonapi.text(400, "invalid json")
    }
    guard body is Object(m) else {
      return @moonapi.text(400, "expected object")
    }
    let cid = match m.get("component_id") {
      Some(String(s)) => s
      _ => return @moonapi.text(400, "missing component_id")
    }
    let prop = match m.get("prop") {
      Some(String(s)) => s
      _ => return @moonapi.text(400, "missing prop")
    }
    let sid = match m.get("session_id") {
      Some(String(s)) if !s.is_empty() => s
      _ => default_session_id
    }
    let val = m.get("value").unwrap_or(@json.Json::null())
    let stream = DeltaStream::new(session_id=sid)
    let _ = self.stream_update(sid, @spec.input(cid, prop), val, stream) catch {
      e => return @moonapi.text(400, Show::to_string(e))
    }
    let _ = stream.finish()
    @moonapi.file_response(
      utf8_bytes(stream.drain_sse()),
      media_type="text/event-stream; charset=utf-8",
      status=200,
      inline=true,
    )
  })
  app
}

///|
fn utf8_bytes(s : String) -> Bytes {
  let out : Array[Byte] = []
  for c in s {
    let cp = c.to_int()
    if cp < 0x80 {
      out.push(cp.to_byte())
    } else if cp < 0x800 {
      out.push((0xC0 | (cp >> 6)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      out.push((0xE0 | (cp >> 12)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      out.push((0xF0 | (cp >> 18)).to_byte())
      out.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      out.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      out.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  Bytes::from_array(out)
}
