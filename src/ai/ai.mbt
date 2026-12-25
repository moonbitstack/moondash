// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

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
/// Rich chat turn supporting optional reasoning trace and tool call cards.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct AgentTurn {
  role : String
  content : String
  reasoning : String?
  tools : Array[ToolCallCard]
}

///|
/// Construct an `AgentTurn`.
pub fn AgentTurn::new(
  role : String,
  content : String,
  reasoning? : String,
  tools~ : Array[ToolCallCard] = [],
) -> AgentTurn {
  { role, content, reasoning, tools, }
}

///|
/// Construct a streaming multimodal `ChatBox` declarative component supporting
/// collapsible reasoning traces and tool-call cards.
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
/// Emit an incremental streaming token delta patch targeting a `ChatBox`.
pub fn append_token_patch(id : String, delta : String) -> @spec.DeltaPatch {
  @spec.DeltaPatch::SetProp(
    target=@spec.output(id, "stream_delta"),
    value=@json.Json::string(delta),
  )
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

///|
/// Normalized bounding box `[x, y, width, height]` in `[0.0, 1.0]` coordinates.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct BBox {
  label : String
  x : Double
  y : Double
  w : Double
  h : Double
  score : Double
}

///|
/// Pixel-space bounding box produced by inverse normalized coordinate mapping.
#derive(Eq, @debug.Debug)
pub(all) struct PixelBox {
  label : String
  x : Int32
  y : Int32
  w : Int32
  h : Int32
}

///|
fn clamp01(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
/// Map a normalized `[0, 1]` bounding box back into clamped pixel coordinates
/// for vision callbacks (e.g. `mooncv` ROI extraction).
pub fn denormalize_bbox(
  box : BBox,
  img_width : Int32,
  img_height : Int32,
) -> PixelBox {
  let wf = if img_width > 0 { img_width.to_double() } else { 0.0 }
  let hf = if img_height > 0 { img_height.to_double() } else { 0.0 }
  let x0 = clamp01(box.x)
  let y0 = clamp01(box.y)
  let bw = clamp01(box.w)
  let bh = clamp01(box.h)
  let px = (x0 * wf).to_int()
  let py = (y0 * hf).to_int()
  let pw = (bw * wf).to_int()
  let ph = (bh * hf).to_int()
  let clamped_w = if px + pw > img_width { img_width - px } else { pw }
  let clamped_h = if py + ph > img_height { img_height - py } else { ph }
  {
    label: box.label,
    x: px,
    y: py,
    w: if clamped_w < 0 {
      0
    } else {
      clamped_w
    },
    h: if clamped_h < 0 {
      0
    } else {
      clamped_h
    },
  }
}

///|
/// Construct a multimodal `ImageCanvas` supporting bounding boxes and optional
/// polygon mask overlays.
pub fn image_canvas(
  id : String,
  image_url : String,
  boxes~ : Array[BBox] = [],
  masks~ : Array[Array[(Double, Double)]] = [],
) -> @spec.Node {
  let mask_json : Array[@json.Json] = []
  for poly in masks {
    let pts : Array[@json.Json] = []
    for pt in poly {
      pts.push(
        @json.Json::array([@json.Json::number(pt.0), @json.Json::number(pt.1)]),
      )
    }
    mask_json.push(@json.Json::array(pts))
  }
  @spec.Node::Custom(id~, kind="image-canvas", props={
    "imageUrl": @json.Json::string(image_url),
    "boxes": @json.ToJson::to_json(boxes),
    "masks": @json.Json::array(mask_json),
  })
}

///|
/// Construct an interactive `AudioWave` component with optional time-range
/// selection `[sel_start_s, sel_end_s]` and frequency bins.
pub fn audio_wave(
  id : String,
  sample_rate : Int32,
  samples : ArrayView[Double],
  sel_start_s~ : Double = 0.0,
  sel_end_s~ : Double = 0.0,
) -> @spec.Node {
  let lo = if sel_start_s <= sel_end_s { sel_start_s } else { sel_end_s }
  let hi = if sel_start_s <= sel_end_s { sel_end_s } else { sel_start_s }
  @spec.Node::Custom(id~, kind="audio-wave", props={
    "sampleRate": @json.Json::number(sample_rate.to_double()),
    "samples": @json.Json::array(samples.map(fn(v) { @json.Json::number(v) })),
    "selection": @json.Json::array([
      @json.Json::number(lo),
      @json.Json::number(hi),
    ]),
  })
}

///|
fn json_to_label(v : @json.Json) -> String {
  match v {
    String(s) => s
    Number(n, ..) => n.to_string()
    True => "true"
    False => "false"
    Null => ""
    _ => v.stringify()
  }
}

///|
/// Automatically synthesize a declarative parameter sidebar (`Container`) from
/// a `@moonmodel.Model`: numeric fields with `[least, most]` render as
/// `Slider`, fields with `options` render as `Dropdown`, and all others render
/// as `InputBox`.
pub fn model_form(id_prefix : String, model : @moonmodel.Model) -> @spec.Node {
  let children : Array[@spec.Node] = []
  for f in model.fields {
    let cid = "\{id_prefix}-\{f.name}"
    if !f.check.options.is_empty() {
      let opts = f.check.options.map(json_to_label)
      let def_val = match f.default {
        Some(v) => json_to_label(v)
        None => opts[0]
      }
      children.push(
        @spec.Node::Dropdown(id=cid, label=f.name, options=opts, value=def_val),
      )
    } else {
      match (f.kind, f.check.least, f.check.most) {
        (@moonmodel.Type::Real | @moonmodel.Type::Int, Some(lo), Some(hi)) => {
          let def_num = match f.default {
            Some(Number(n, ..)) => n
            _ => lo
          }
          let clamped = if def_num < lo {
            lo
          } else if def_num > hi {
            hi
          } else {
            def_num
          }
          children.push(
            @spec.Node::Slider(
              id=cid,
              label=f.name,
              min=lo,
              max=hi,
              value=clamped,
            ),
          )
        }
        _ => {
          let def_str = match f.default {
            Some(v) => json_to_label(v)
            None => ""
          }
          children.push(
            @spec.Node::InputBox(id=cid, label=f.name, value=def_str),
          )
        }
      }
    }
  }
  @spec.Node::Container(id=id_prefix, children~)
}
