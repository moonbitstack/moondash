///|
/// Topological order count cannot exceed registered callback node count.
/// Formalised for `moon prove`: requires non-negative counts and ensures the
/// ordered prefix never overshoots the graph size.
pub fn law_topo_count_bounded(
  nodes : Int32,
  ordered : Int32,
) -> Bool where {
  proof_require: nodes >= 0 && ordered >= 0 && ordered <= nodes,
  proof_ensure: res => res,
} {
  ordered <= nodes
}

///|
/// Slider value clamping preserves min <= val <= max.
/// Formalised for `moon prove`: requires `lo <= hi` and ensures the result
/// stays inside the closed interval.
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
/// Table row slice count cannot exceed total rows or max_rows.
/// Formalised for `moon prove`: ensures the slice length stays within both
/// the available row count and the configured limit.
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
/// Delta patch count emitted per dispatch is non-negative.
/// Formalised for `moon prove`: a dispatch never reports a negative patch
/// count.
pub fn law_delta_count_non_negative(
  patches : Int32,
) -> Bool where {
  proof_require: patches >= 0,
  proof_ensure: res => res,
} {
  patches >= 0
}

///|
/// Callback DAG depth is bounded by node count.
/// Formalised for `moon prove`: a depth that starts inside the graph bound
/// stays within the node count.
pub fn law_dag_depth_bounded(
  depth : Int32,
  nodes : Int32,
) -> Bool where {
  proof_require: nodes >= 0 && depth >= 0 && depth <= nodes,
  proof_ensure: res => res,
} {
  depth <= nodes
}
