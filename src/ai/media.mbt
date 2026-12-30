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
/// Interactive foreground/background point prompt for vision segmentation.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct PointPrompt {
  x : Double
  y : Double
  positive : Bool
}

///|
/// Pixel-space prompt point returned by `denormalize_point`.
#derive(Eq, @debug.Debug)
pub(all) struct PixelPoint {
  x : Int32
  y : Int32
  positive : Bool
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
/// Map a normalized `[0, 1]` point prompt into clamped pixel coordinates.
pub fn denormalize_point(
  pt : PointPrompt,
  img_width : Int32,
  img_height : Int32,
) -> PixelPoint {
  let wf = if img_width > 0 { img_width.to_double() } else { 0.0 }
  let hf = if img_height > 0 { img_height.to_double() } else { 0.0 }
  let px = (clamp01(pt.x) * wf).to_int()
  let py = (clamp01(pt.y) * hf).to_int()
  let cx = if img_width <= 0 {
    0
  } else if px >= img_width {
    img_width - 1
  } else {
    px
  }
  let cy = if img_height <= 0 {
    0
  } else if py >= img_height {
    img_height - 1
  } else {
    py
  }
  { x: cx, y: cy, positive: pt.positive, }
}

///|
/// Map a normalized `[0, 1]` bounding box back into clamped pixel coordinates.
pub fn denormalize_bbox(
  box : BBox,
  img_width : Int32,
  img_height : Int32,
) -> PixelBox {
  let wf = if img_width > 0 { img_width.to_double() } else { 0.0 }
  let hf = if img_height > 0 { img_height.to_double() } else { 0.0 }
  let px = (clamp01(box.x) * wf).to_int()
  let py = (clamp01(box.y) * hf).to_int()
  let pw = (clamp01(box.w) * wf).to_int()
  let ph = (clamp01(box.h) * hf).to_int()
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
/// Construct a multimodal `ImageCanvas` supporting boxes, masks, and prompts.
pub fn image_canvas(
  id : String,
  image_url : String,
  boxes~ : Array[BBox] = [],
  masks~ : Array[Array[(Double, Double)]] = [],
  points~ : Array[PointPrompt] = [],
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
    "points": @json.ToJson::to_json(points),
  })
}

///|
/// Construct a lightweight image annotation canvas with label list.
pub fn image_annot(
  id : String,
  image_url : String,
  labels : ArrayView[String],
) -> @spec.Node {
  @spec.Node::Custom(id~, kind="image-annot", props={
    "imageUrl": @json.Json::string(image_url),
    "labels": @json.Json::array(labels.map(fn(s) { @json.Json::string(s) })),
  })
}

///|
/// Construct an interactive `AudioWave` component with time-range selection
/// `[sel_start_s, sel_end_s]` and optional scrubber cursor position.
pub fn audio_wave(
  id : String,
  sample_rate : Int32,
  samples : ArrayView[Double],
  sel_start_s~ : Double = 0.0,
  sel_end_s~ : Double = 0.0,
  cursor_s~ : Double = 0.0,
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
    "cursor": @json.Json::number(if cursor_s < 0.0 { 0.0 } else { cursor_s }),
  })
}

///|
/// Construct an audio spectrogram viewer card.
pub fn spectrogram_card(
  id : String,
  sample_rate : Int32,
  bins : ArrayView[Double],
) -> @spec.Node {
  @spec.Node::Custom(id~, kind="spectrogram", props={
    "sampleRate": @json.Json::number(sample_rate.to_double()),
    "bins": @json.Json::array(bins.map(fn(v) { @json.Json::number(v) })),
  })
}
