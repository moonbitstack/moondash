///|
/// Basic chat turn entry for lightweight chat components.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct ChatMessage {
  role : String
  content : String
}

///|
/// Collapsible tool invocation entry inside an agent `ChatBox` or `TraceCard`.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct ToolCallCard {
  name : String
  args_json : String
  result_json : String
  latency_ms : Int32
}

///|
/// Citation chip pointing to a retrieved source chunk.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct Citation {
  source : String
  snippet : String
  score : Double
}

///|
/// Rich chat turn supporting reasoning trace, tool call cards and citations.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct AgentTurn {
  role : String
  content : String
  reasoning : String?
  tools : Array[ToolCallCard]
  citations : Array[Citation]
}

///|
/// Construct an `AgentTurn`.
pub fn AgentTurn::new(
  role : String,
  content : String,
  reasoning? : String,
  tools~ : Array[ToolCallCard] = [],
  citations~ : Array[Citation] = [],
) -> AgentTurn {
  { role, content, reasoning, tools, citations, }
}

///|
/// Construct a streaming multimodal `ChatBox` declarative component.
pub fn chat_box(
  id : String,
  turns : ArrayView[AgentTurn],
  streaming~ : Bool = false,
) -> @spec.Node {
  let encoded : Array[@json.Json] = []
  for t in turns {
    encoded.push(@json.ToJson::to_json(t))
  }
  @spec.Node::Custom(id~, kind="chat-box", props={
    "turns": @json.Json::array(encoded),
    "streaming": @json.Json::boolean(streaming),
  })
}

///|
/// Construct a simple message-list chat panel.
pub fn message_box(
  id : String,
  messages : ArrayView[ChatMessage],
) -> @spec.Node {
  let encoded : Array[@json.Json] = []
  for m in messages {
    encoded.push(@json.ToJson::to_json(m))
  }
  @spec.Node::Custom(id~, kind="chat-box", props={
    "messages": @json.Json::array(encoded),
  })
}

///|
/// Emit an incremental streaming token delta patch targeting a `ChatBox`.
pub fn append_token_patch(id : String, delta : String) -> @spec.DeltaPatch {
  @spec.DeltaPatch::SetProp(
    target=@spec.output(id, "stream_delta"),
    value=@json.Json::string(delta),
  )
}

///|
/// Emit an incremental streaming reasoning-trace delta patch.
pub fn append_reasoning_patch(id : String, delta : String) -> @spec.DeltaPatch {
  @spec.DeltaPatch::SetProp(
    target=@spec.output(id, "reasoning_delta"),
    value=@json.Json::string(delta),
  )
}

///|
/// Construct a human-in-the-loop approval card (`Approve` / `Reject` / `EditArgs`).
pub fn approval_card(
  id : String,
  action_name : String,
  args_json : String,
  status~ : String = "pending",
) -> @spec.Node {
  @spec.Node::Custom(id~, kind="approval-card", props={
    "action": @json.Json::string(action_name),
    "argsJson": @json.Json::string(args_json),
    "status": @json.Json::string(status),
  })
}

///|
/// Construct an experiment/run comparison `TraceCard` component.
pub fn trace_card(
  id : String,
  run_name : String,
  metrics : Map[String, Double],
  tools~ : Array[ToolCallCard] = [],
) -> @spec.Node {
  let m_obj : Map[String, @json.Json] = Map([])
  for k, v in metrics {
    m_obj[k] = @json.Json::number(v)
  }
  @spec.Node::Custom(id~, kind="trace-card", props={
    "runName": @json.Json::string(run_name),
    "metrics": @json.Json::object(m_obj),
    "tools": @json.ToJson::to_json(tools),
  })
}
