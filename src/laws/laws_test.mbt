///|
test "slider clamp stays inside every valid range" {
  assert_eq(@laws.law_slider_clamp_bounded(-5, 0, 10), 0)
  assert_eq(@laws.law_slider_clamp_bounded(4, 0, 10), 4)
  assert_eq(@laws.law_slider_clamp_bounded(25, 0, 10), 10)
  assert_eq(@laws.law_slider_clamp_bounded(7, 7, 7), 7)
}

///|
test "table slice and topological count bounds hold" {
  assert_eq(@laws.law_table_slice_bounded(5, 3), 3)
  assert_eq(@laws.law_table_slice_bounded(2, 10), 2)
  assert_eq(@laws.law_table_slice_bounded(0, 0), 0)
  assert_true(@laws.law_topo_count_bounded(4, 2))
  assert_true(@laws.law_topo_count_bounded(4, 4))
  assert_true(@laws.law_delta_count_non_negative(0))
  assert_true(@laws.law_delta_count_non_negative(12))
  assert_true(@laws.law_dag_depth_bounded(3, 5))
  assert_true(@laws.law_dag_depth_bounded(5, 5))
}
