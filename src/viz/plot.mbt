///|
/// Numeric brush selection emitted by a `moonplot` chart interaction.
#derive(Eq, @debug.Debug)
pub(all) struct BrushEvent {
  plot_id : String
  x_column : String
  x_min : Double
  x_max : Double
  y_column : String?
  y_min : Double?
  y_max : Double?
}

///|
/// Construct a 1D x-axis brush selection event.
pub fn BrushEvent::range_x(
  plot_id : String,
  x_column : String,
  x_min : Double,
  x_max : Double,
) -> BrushEvent {
  let (lo, hi) = if x_min <= x_max { (x_min, x_max) } else { (x_max, x_min) }
  {
    plot_id,
    x_column,
    x_min: lo,
    x_max: hi,
    y_column: None,
    y_min: None,
    y_max: None,
  }
}

///|
/// Construct a 2D rectangular brush selection event.
pub fn BrushEvent::rect(
  plot_id : String,
  x_column : String,
  x_min : Double,
  x_max : Double,
  y_column : String,
  y_min : Double,
  y_max : Double,
) -> BrushEvent {
  let (xlo, xhi) = if x_min <= x_max { (x_min, x_max) } else { (x_max, x_min) }
  let (ylo, yhi) = if y_min <= y_max { (y_min, y_max) } else { (y_max, y_min) }
  {
    plot_id,
    x_column,
    x_min: xlo,
    x_max: xhi,
    y_column: Some(y_column),
    y_min: Some(ylo),
    y_max: Some(yhi),
  }
}

///|
/// Convert a `BrushEvent` into `@table.BrushFilter` criteria for cross-filtering.
pub fn brush_to_filters(ev : BrushEvent) -> Array[@table.BrushFilter] {
  let out : Array[@table.BrushFilter] = [
    @table.BrushFilter::new(ev.x_column, ev.x_min, ev.x_max),
  ]
  match (ev.y_column, ev.y_min, ev.y_max) {
    (Some(col), Some(lo), Some(hi)) =>
      out.push(@table.BrushFilter::new(col, lo, hi))
    _ => ()
  }
  out
}

///|
/// Cross-filter a `@table.DataTable` using a `moonplot` `BrushEvent`.
pub fn cross_filter_table(
  dt : @table.DataTable,
  ev : BrushEvent,
) -> @table.DataTable raise {
  let mut cur = dt
  for f in brush_to_filters(ev) {
    cur = cur.apply_brush(f)
  }
  cur
}

///|
/// Render a `moonplot` Grammar Plot to SVG and wrap it as a declarative
/// `Graph` node.
pub fn plot_to_node(
  id : String,
  plot : @grammar.Plot,
  width~ : Double = 640.0,
  height~ : Double = 360.0,
) -> @spec.Node {
  @spec.Node::Graph(id~, svg=@moonplot.svg(plot, width~, height~))
}

///|
/// Convert a `moondata` DataFrame slice into a declarative `Table` node.
pub fn dataframe_to_table(
  id : String,
  df : @moondata.DataFrame,
  max_rows~ : Int32 = 50,
) -> @spec.Node {
  let cols = df.column_names()
  let series = df.columns()
  let n_rows = if df.height() < max_rows { df.height() } else { max_rows }
  let rows : Array[Array[String]] = []
  for r = 0; r < n_rows; r = r + 1 {
    let row : Array[String] = []
    for s in series {
      row.push(s.get(r).to_display())
    }
    rows.push(row)
  }
  @spec.Node::Table(id~, columns=cols, rows~)
}
