// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "multimodal ai widgets, bbox denormalization, and model_form synthesis" {
  let turn = @ai.AgentTurn::new(
    "assistant",
    "Detected 1 object.",
    reasoning="Checked IoU threshold.",
    tools=[
      {
        name: "detect",
        args_json: "{\"threshold\":0.5}",
        result_json: "{\"count\":1}",
        latency_ms: 12,
      },
    ],
  )
  let box_node = @ai.chat_box("chat-1", [turn][:], streaming=true)
  assert_eq(box_node.id(), "chat-1")
  assert_eq(
    @ai.append_token_patch("chat-1", "hello"),
    @spec.DeltaPatch::SetProp(
      target=@spec.output("chat-1", "stream_delta"),
      value=@json.Json::string("hello"),
    ),
  )

  // Inverse normalized bbox mapping with clamping
  let px = @ai.denormalize_bbox(
    { label: "cat", x: 0.25, y: 0.5, w: 0.5, h: 0.75, score: 0.92, },
    200,
    100,
  )
  assert_eq(px, { label: "cat", x: 50, y: 50, w: 100, h: 50, })

  let canvas = @ai.image_canvas("img-1", "/a.png", boxes=[
    { label: "cat", x: 0.1, y: 0.2, w: 0.3, h: 0.4, score: 0.9, },
  ])
  assert_eq(canvas.id(), "img-1")

  let wave = @ai.audio_wave(
    "aud-1",
    16000,
    [0.1, -0.2, 0.3][:],
    sel_start_s=2.0,
    sel_end_s=0.5,
  )
  assert_eq(wave.id(), "aud-1")

  let tc = @ai.trace_card("tr-1", "exp-v1", Map([("f1", 0.94)]))
  assert_eq(tc.id(), "tr-1")

  // Automatic parameter form from @moonmodel.Model
  let m = @moonmodel.Model::new("TrainCfg", [
    @moonmodel.Field::new(
      "lr",
      @moonmodel.Type::Real,
      default=@json.Json::number(0.5),
      check=@moonmodel.Check::new(least=0.0, most=1.0),
    ),
    @moonmodel.Field::new(
      "model",
      @moonmodel.Type::Text,
      check=@moonmodel.Check::new(options=[
        @json.Json::string("small"),
        @json.Json::string("large"),
      ]),
    ),
    @moonmodel.Field::new("tag", @moonmodel.Type::Text),
  ])
  guard @ai.model_form("cfg", m) is @spec.Node::Container(children~, ..) else {
    fail("expected Container")
  }
  assert_eq(children.length(), 3)
  assert_true(children[0] is @spec.Node::Slider(value=0.5, ..))
  assert_true(children[1] is @spec.Node::Dropdown(value="small", ..))
  assert_true(children[2] is @spec.Node::InputBox(..))
}
