///|
/// Slider value clamping preserves `lo <= result <= hi`.
pub fn law_slider_clamp_bounded(
  v : Int32,
  lo : Int32,
  hi : Int32,
) -> Int32 where {
  proof_require: lo <= hi,
  proof_ensure: r => lo <= r && r <= hi,
} {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
/// Slider clamp is idempotent on already clamped values.
pub fn law_slider_clamp_idempotent(
  v : Int32,
  lo : Int32,
  hi : Int32,
) -> Bool where {
  proof_require: lo <= hi,
  proof_ensure: r => r,
} {
  let once = if v < lo { lo } else if v > hi { hi } else { v }
  let twice = if once < lo { lo } else if once > hi { hi } else { once }
  once == twice
}

///|
/// Table row slice count cannot exceed total rows or max_rows.
pub fn law_table_slice_bounded(
  total : Int32,
  max_rows : Int32,
) -> Int32 where {
  proof_require: total >= 0 && max_rows >= 0,
  proof_ensure: r => 0 <= r && r <= total && r <= max_rows,
} {
  if total < max_rows {
    total
  } else {
    max_rows
  }
}

///|
/// Virtual viewport start index is always within `[0, total]`.
pub fn law_viewport_start_bounded(
  total : Int32,
  offset : Int32,
) -> Int32 where {
  proof_require: total >= 0,
  proof_ensure: s => 0 <= s && s <= total,
} {
  if offset < 0 {
    0
  } else if offset > total {
    total
  } else {
    offset
  }
}

///|
/// Virtual viewport length `end - start` never exceeds `total - start` or `limit`.
pub fn law_viewport_len_bounded(
  total : Int32,
  offset : Int32,
  limit : Int32,
) -> Int32 where {
  proof_require: total >= 0 &&
  limit >= 0 &&
  total <= 1_000_000 &&
  limit <= 1_000_000,
  proof_ensure: len => 0 <= len && len <= limit && len <= total,
} {
  let start = law_viewport_start_bounded(total, offset)
  let avail = total - start
  if avail < limit {
    avail
  } else {
    limit
  }
}

///|
/// Strictly increasing topological rank across an edge implies acyclicity.
pub fn law_topo_rank_acyclic(
  rank_u : Int32,
  rank_v : Int32,
  rank_w : Int32,
) -> Bool where {
  proof_require: rank_u < rank_v && rank_v < rank_w,
  proof_ensure: r => r,
} {
  rank_u < rank_w && rank_w != rank_u
}

///|
/// Diamond join fires strictly after decrementing both branch indegrees to zero.
pub fn law_diamond_indegree_zero(
  initial : Int32,
  after_first : Int32,
  after_second : Int32,
) -> Bool where {
  proof_require: initial == 2 &&
  after_first == initial - 1 &&
  after_second == after_first - 1,
  proof_ensure: r => r,
} {
  after_first > 0 && after_second == 0
}

///|
/// Last-write-wins coalescing of two updates to the same target keeps the newest
/// value regardless of the overwritten value.
pub fn law_patch_lww_idempotent(
  first : Int32,
  second : Int32,
) -> Int32 where {
  proof_require: first == first,
  proof_ensure: r => r == second,
} {
  let _ = first
  second
}

///|
/// Budget deduction never yields a negative balance when `cost <= remaining`.
pub fn law_budget_non_negative(
  remaining : Int32,
  cost : Int32,
) -> Int32 where {
  proof_require: remaining >= 0 && cost >= 0 && cost <= remaining,
  proof_ensure: r => 0 <= r && r <= remaining,
} {
  remaining - cost
}

///|
/// Clamped pixel width from origin `px` never pushes box beyond `img_w`.
pub fn law_bbox_width_clamped(
  px : Int32,
  pw : Int32,
  img_w : Int32,
) -> Int32 where {
  proof_require: img_w >= 0 &&
  px >= 0 &&
  px <= img_w &&
  pw >= 0 &&
  px <= 1_000_000 &&
  pw <= 1_000_000,
  proof_ensure: w => 0 <= w && px + w <= img_w,
} {
  let max_w = img_w - px
  if pw > max_w {
    max_w
  } else {
    pw
  }
}

///|
/// Normalized brush range ordering guarantees `low <= high`.
pub fn law_brush_ordered_lo(
  a : Int32,
  b : Int32,
) -> Int32 where {
  proof_ensure: lo => lo <= a && lo <= b && (lo == a || lo == b),
} {
  if a <= b {
    a
  } else {
    b
  }
}

///|
/// Callback batch step strictly reduces pending queue count by one.
pub fn law_kahn_queue_progress(
  pending : Int32,
) -> Int32 where {
  proof_require: pending > 0,
  proof_ensure: next => next >= 0 && next < pending,
} {
  pending - 1
}
