// Multimodal AI dashboard components and pattern-matching dynamic callback IDs.

///|
/// Chat turn entry rendered by [`chat_box`].
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct ChatMessage {
  role : String
  content : String
}

///|
/// Construct a [`Node::Custom`] chat conversation panel for AI apps.
pub fn chat_box(id : String, messages : ArrayView[ChatMessage]) -> Node {
  let encoded : Array[@json.Json] = []
  for m in messages {
    encoded.push(@json.ToJson::to_json(m))
  }
  Custom(id~, kind="chat-box", props={ "messages": @json.Json::array(encoded) })
}

///|
/// Construct a [`Node::Custom`] image annotation canvas with optional box list.
pub fn image_annot(
  id : String,
  image_url : String,
  labels : ArrayView[String],
) -> Node {
  Custom(id~, kind="image-annot", props={
    "imageUrl": @json.Json::string(image_url),
    "labels": @json.Json::array(labels.map(s => @json.Json::string(s))),
  })
}

///|
/// Construct a [`Node::Custom`] audio spectrogram viewer card.
pub fn spectrogram_card(
  id : String,
  sample_rate : Int32,
  bins : ArrayView[Double],
) -> Node {
  Custom(id~, kind="spectrogram", props={
    "sampleRate": @json.Json::number(sample_rate.to_double()),
    "bins": @json.Json::array(bins.map(v => @json.Json::number(v))),
  })
}

///|
/// Deterministic component ID for Dash-style pattern-matching dynamic callbacks
/// (`{kind}:{index}`).
pub fn pattern_id(kind : String, index : Int32) -> String {
  "\{kind}:\{index}"
}

///|
/// Return `true` when `id` matches the wildcard pattern family `kind`.
pub fn matches_pattern(id : String, kind : String) -> Bool {
  id.has_prefix(kind + ":")
}
