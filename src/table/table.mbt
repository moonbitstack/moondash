// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Column sort directive for `DataTable`.
#derive(Eq, @debug.Debug)
pub(all) struct SortSpec {
  column : String
  descending : Bool
}

///|
/// Construct a `SortSpec` targeting `column` (`descending` defaults to `false`).
pub fn SortSpec::new(column : String, descending~ : Bool = false) -> SortSpec {
  { column, descending, }
}

///|
/// Numeric range filter produced by cross-chart brush selection.
#derive(Eq, @debug.Debug)
pub(all) struct BrushFilter {
  column : String
  low : Double
  high : Double
}

///|
/// Construct a closed numeric range brush `[low, high]` on `column`.
pub fn BrushFilter::new(
  column : String,
  low : Double,
  high : Double,
) -> BrushFilter {
  let (lo, hi) = if low <= high { (low, high) } else { (high, low) }
  { column, low: lo, high: hi, }
}

///|
/// Conditional cell highlight rule evaluated during table rendering.
#derive(Eq, @debug.Debug)
pub(all) struct CellRule {
  column : String
  min_value : Double
  style_token : String
}

///|
/// Construct a conditional cell highlight rule matching `value >= min_value`.
pub fn CellRule::new(
  column : String,
  min_value : Double,
  style_token : String,
) -> CellRule {
  { column, min_value, style_token, }
}

///|
/// Columnar interactive `DataTable` backed by `@col.DataFrame` with virtual
/// viewport windowing, multi-column sorting, brush cross-filtering, selection,
/// conditional cell styling, and copy-on-write edits.
pub struct DataTable {
  frame : @col.DataFrame
  selected : Array[Int32]
  rules : Array[CellRule]
}

///|
/// Wrap a `@col.DataFrame` as an interactive `DataTable`.
pub fn DataTable::new(
  frame : @col.DataFrame,
  selected~ : Array[Int32] = [],
  rules~ : Array[CellRule] = [],
) -> DataTable {
  { frame, selected, rules, }
}

///|
/// Return the underlying `@col.DataFrame`.
pub fn DataTable::to_frame(self : DataTable) -> @col.DataFrame {
  self.frame
}

///|
/// Total row count of the table.
pub fn DataTable::height(self : DataTable) -> Int32 {
  self.frame.height()
}

///|
/// Return clamped virtual viewport row indices `[start, end)` for pagination
/// and virtual scrolling (`0 <= start <= end <= height`).
pub fn viewport_bounds(
  total_rows : Int32,
  offset : Int32,
  limit : Int32,
) -> (Int32, Int32) {
  let n = if total_rows < 0 { 0 } else { total_rows }
  let start = if offset < 0 { 0 } else if offset > n { n } else { offset }
  let cap = if limit < 0 { 0 } else { limit }
  let end = if start + cap > n { n } else { start + cap }
  (start, end)
}

///|
/// Extract a bounded virtual viewport slice of rows as a new `DataTable`.
pub fn DataTable::slice_window(
  self : DataTable,
  offset : Int32,
  limit : Int32,
) -> DataTable {
  let (start, end) = viewport_bounds(self.frame.height(), offset, limit)
  let sliced = self.frame.slice(start, end - start)
  let sel : Array[Int32] = []
  for idx in self.selected {
    if idx >= start && idx < end {
      sel.push(idx - start)
    }
  }
  { frame: sliced, selected: sel, rules: self.rules, }
}

///|
fn compare_scalar_lex(a : @col.Scalar, b : @col.Scalar) -> Int32 {
  match (a, b) {
    (@col.Scalar::Str(sa), @col.Scalar::Str(sb)) => {
      let n = if sa.length() < sb.length() { sa.length() } else { sb.length() }
      for i = 0; i < n; i = i + 1 {
        let ca = sa[i]
        let cb = sb[i]
        if ca != cb {
          return if ca < cb { -1 } else { 1 }
        }
      }
      sa.length().compare(sb.length())
    }
    _ => a.compare(b)
  }
}

///|
/// Return a new `DataTable` sorted lexicographically by one or more `SortSpec`
/// keys (stable deterministic tie-break by original row index).
pub fn DataTable::sort_rows(
  self : DataTable,
  specs : ArrayView[SortSpec],
) -> DataTable raise @col.Refused {
  let n = self.frame.height()
  if n <= 1 || specs.is_empty() {
    return self
  }
  let cols : Array[(@col.Series, Bool)] = []
  for sp in specs {
    let s = self.frame.column(sp.column)
    cols.push((s, sp.descending))
  }
  let order = Array::makei(n, fn(i) { i })
  order.sort_by(fn(a, b) {
    for pair in cols {
      let cmp = compare_scalar_lex(pair.0.get(a), pair.0.get(b))
      if cmp != 0 {
        return if pair.1 { -cmp } else { cmp }
      }
    }
    a.compare(b)
  })
  { frame: self.frame.take(order), selected: [], rules: self.rules, }
}

///|
/// Filter rows matching a closed numeric range `BrushFilter` from a brushed
/// `@moonplot` chart.
pub fn DataTable::apply_brush(
  self : DataTable,
  brush : BrushFilter,
) -> DataTable raise @col.Refused {
  let series = self.frame.column(brush.column)
  let n = self.frame.height()
  let mask : Array[Bool] = Array::makei(n, fn(i) {
    match series.get(i).as_f64() {
      Some(v) => v >= brush.low && v <= brush.high
      None => false
    }
  })
  let filtered = self.frame.filter_mask(mask)
  { frame: filtered, selected: [], rules: self.rules, }
}

///|
/// Filter rows by an arbitrary predicate over `(row_index, DataFrame)`.
pub fn DataTable::filter_rows(
  self : DataTable,
  pred : (Int32, @col.DataFrame) -> Bool,
) -> DataTable raise @col.Refused {
  let n = self.frame.height()
  let mask = Array::makei(n, fn(i) { pred(i, self.frame) })
  { frame: self.frame.filter_mask(mask), selected: [], rules: self.rules, }
}

///|
/// Return a new `DataTable` holding only the currently selected valid row
/// indices.
pub fn DataTable::selected_rows(self : DataTable) -> DataTable {
  let n = self.frame.height()
  let valid : Array[Int32] = []
  for idx in self.selected {
    if idx >= 0 && idx < n {
      valid.push(idx)
    }
  }
  { frame: self.frame.take(valid), selected: [], rules: self.rules, }
}

///|
/// Return conditional style tokens matching `(column, row_index)`.
pub fn DataTable::cell_styles(
  self : DataTable,
  column : String,
  row : Int32,
) -> Array[String] {
  let matched : Array[String] = []
  if row < 0 || row >= self.frame.height() {
    return matched
  }
  let series = self.frame.column(column) catch { _ => return matched }
  match series.get(row).as_f64() {
    Some(v) =>
      for r in self.rules {
        if r.column == column && v >= r.min_value {
          matched.push(r.style_token)
        }
      }
    None => ()
  }
  matched
}

///|
/// Render a bounded viewport slice of the table into a declarative `@spec.Node`.
pub fn DataTable::to_node(
  self : DataTable,
  id : String,
  offset~ : Int32 = 0,
  limit~ : Int32 = 50,
) -> @spec.Node {
  let win = self.slice_window(offset, limit)
  let cols = win.frame.column_names()
  let series = win.frame.columns()
  let n = win.frame.height()
  let rows : Array[Array[String]] = []
  for r = 0; r < n; r = r + 1 {
    let row : Array[String] = []
    for s in series {
      row.push(s.get(r).to_display())
    }
    rows.push(row)
  }
  @spec.Node::Table(id~, columns=cols, rows~)
}

///|
/// Apply a copy-on-write cell edit to a `@dataset.CowFrame` and emit an
/// updated declarative `@spec.Node::Table` snapshot.
pub fn edit_cell(
  cow : @dataset.CowFrame,
  id : String,
  column : String,
  row : Int32,
  value : @col.Scalar,
  offset~ : Int32 = 0,
  limit~ : Int32 = 50,
) -> (@dataset.CowFrame, @spec.Node) raise @col.Refused {
  let next = cow.patch_cell(column, row, value)
  let node = DataTable::new(next.to_frame()).to_node(id, offset~, limit~)
  (next, node)
}

///|
/// Export viewport metadata and conditional style hits as JSON for client sync.
pub fn DataTable::metadata_json(
  self : DataTable,
  offset~ : Int32 = 0,
  limit~ : Int32 = 50,
) -> @json.Json {
  let (start, end) = viewport_bounds(self.frame.height(), offset, limit)
  @json.Json::object(
    Map([
      ("total_rows", @json.Json::number(self.frame.height().to_double())),
      ("offset", @json.Json::number(start.to_double())),
      ("visible_rows", @json.Json::number((end - start).to_double())),
      ("selected_count", @json.Json::number(self.selected.length().to_double())),
    ]),
  )
}
