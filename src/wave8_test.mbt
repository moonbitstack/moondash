///|
test "Wave8 moondash: multimodal AI nodes and pattern-matching IDs" {
  let chat = @spec.chat_box("chat", [
    { role: "user", content: "hi", },
    { role: "assistant", content: "hello", },
  ])
  assert_eq(chat.id(), "chat")
  assert_true(
    chat is @spec.Custom(kind="chat-box", props~, ..) &&
    props.contains("messages"),
  )
  let annot = @spec.image_annot("img", "sample.png", ["cat", "dog"])
  assert_eq(annot.id(), "img")
  assert_true(
    annot is @spec.Custom(kind="image-annot", props~, ..) &&
    props.contains("imageUrl") &&
    props.contains("labels"),
  )
  let spec = @spec.spectrogram_card("aud", 16000, [0.1, 0.5, 0.9])
  assert_eq(spec.id(), "aud")
  assert_true(
    spec is @spec.Custom(kind="spectrogram", props~, ..) &&
    props.contains("sampleRate") &&
    props.contains("bins"),
  )
  let pid = @spec.pattern_id("row-btn", 7)
  assert_eq(pid, "row-btn:7")
  assert_true(@spec.matches_pattern(pid, "row-btn"))
  assert_false(@spec.matches_pattern(pid, "col-btn"))
}
