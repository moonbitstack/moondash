// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "datatable virtual viewport, multi-column sort, brush filter, and cow edit" {
  let df = @col.DataFrame::new([
    @col.Series::from_str("region", ["north", "south", "east", "west", "north"]),
    @col.Series::from_f64("revenue", [15.0, 25.5, 42.0, 18.0, 31.5]),
  ])
  let dt = @table.DataTable::new(df, selected=[1, 2], rules=[
    @table.CellRule::new("revenue", 30.0, "high-rev"),
  ])
  assert_eq(dt.height(), 5)
  assert_eq(@table.viewport_bounds(5, -3, 2), (0, 2))
  assert_eq(@table.viewport_bounds(5, 3, 10), (3, 5))
  assert_eq(dt.cell_styles("revenue", 2), ["high-rev"])
  assert_eq(dt.cell_styles("revenue", 0), [])

  // Multi-column sort: region asc, revenue desc
  let sorted = dt.sort_rows([
    @table.SortSpec::new("region"),
    @table.SortSpec::new("revenue", descending=true),
  ])
  assert_eq(sorted.to_frame().column("region").get(0), @col.Scalar::Str("east"))
  assert_eq(sorted.to_frame().column("revenue").get(1), @col.Scalar::F64(31.5))
  assert_eq(sorted.to_frame().column("revenue").get(2), @col.Scalar::F64(15.0))

  // Cross-chart brush filter [20.0, 40.0]
  let brushed = dt.apply_brush(@table.BrushFilter::new("revenue", 20.0, 40.0))
  assert_eq(brushed.height(), 2)

  // Selected rows extraction
  let sel = dt.selected_rows()
  assert_eq(sel.height(), 2)
  assert_eq(sel.to_frame().column("region").get(0), @col.Scalar::Str("south"))

  // Copy-on-write cell edit
  let cow = @dataset.CowFrame::new(df)
  let (next_cow, node) = @table.edit_cell(
    cow,
    "sales-tbl",
    "revenue",
    0,
    @col.Scalar::F64(99.0),
  )
  assert_eq(
    next_cow.to_frame().column("revenue").get(0),
    @col.Scalar::F64(99.0),
  )
  assert_eq(df.column("revenue").get(0), @col.Scalar::F64(15.0))
  guard node is @spec.Node::Table(id~, rows~, ..) else {
    fail("expected Table node")
  }
  assert_eq(id, "sales-tbl")
  assert_eq(rows.length(), 5)
}

///|
test "datatable column filters, csv export and json export" {
  let df = @col.DataFrame::new([
    @col.Series::from_str("region", ["north", "south", "east"]),
    @col.Series::from_f64("revenue", [10.0, 25.0, 40.0]),
  ])
  let dt = @table.DataTable::new(df)
  let eq_res = dt.apply_filter(
    @table.ColFilter::EqStr(column="region", value="south"),
  )
  assert_eq(eq_res.height(), 1)
  let in_res = dt.apply_filters([
    @table.ColFilter::InSet(column="region", values=["north", "east"]),
    @table.ColFilter::Range(column="revenue", low=20.0, high=50.0),
  ])
  assert_eq(in_res.height(), 1)
  assert_eq(in_res.to_frame().column("region").get(0), @col.Scalar::Str("east"))
  let csv = in_res.export_csv()
  assert_true(csv.contains("region,revenue"))
  assert_true(csv.contains("east,40"))
  let js = in_res.export_json()
  assert_true(js is @json.Json::Array(items) && items.length() == 1)
}
