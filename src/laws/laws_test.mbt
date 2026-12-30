///|
test "slider clamp stays inside range and is idempotent" {
  assert_eq(@laws.law_slider_clamp_bounded(-5, 0, 10), 0)
  assert_eq(@laws.law_slider_clamp_bounded(4, 0, 10), 4)
  assert_eq(@laws.law_slider_clamp_bounded(25, 0, 10), 10)
  assert_eq(@laws.law_slider_clamp_bounded(7, 7, 7), 7)
  assert_true(@laws.law_slider_clamp_idempotent(-5, 0, 10))
  assert_true(@laws.law_slider_clamp_idempotent(6, 0, 10))
}

///|
test "table slice, viewport, rank, diamond, lww, budget, bbox, brush, kahn" {
  assert_eq(@laws.law_table_slice_bounded(5, 3), 3)
  assert_eq(@laws.law_table_slice_bounded(2, 10), 2)
  assert_eq(@laws.law_viewport_start_bounded(10, -4), 0)
  assert_eq(@laws.law_viewport_start_bounded(10, 42), 10)
  assert_eq(@laws.law_viewport_len_bounded(10, 8, 5), 2)
  assert_eq(@laws.law_viewport_len_bounded(10, 2, 3), 3)
  assert_true(@laws.law_topo_rank_acyclic(0, 1, 2))
  assert_true(@laws.law_diamond_indegree_zero(2, 1, 0))
  assert_eq(@laws.law_patch_lww_idempotent(1, 99), 99)
  assert_eq(@laws.law_budget_non_negative(10, 4), 6)
  assert_eq(@laws.law_bbox_width_clamped(80, 50, 100), 20)
  assert_eq(@laws.law_brush_ordered_lo(9, 3), 3)
  assert_eq(@laws.law_kahn_queue_progress(3), 2)
}
