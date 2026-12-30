///|
/// Declarative column filter predicate for interactive `DataTable` views.
#derive(Eq, @debug.Debug)
pub(all) enum ColFilter {
  EqStr(column~ : String, value~ : String)
  Contains(column~ : String, needle~ : String)
  InSet(column~ : String, values~ : Array[String])
  Range(column~ : String, low~ : Double, high~ : Double)
}

///|
/// Filter rows using a single `ColFilter` expression.
pub fn DataTable::apply_filter(
  self : DataTable,
  filter : ColFilter,
) -> DataTable raise @col.Refused {
  match filter {
    EqStr(column~, value~) => {
      let s = self.frame.column(column)
      let n = self.frame.height()
      let mask = Array::makei(n, fn(i) { s.get(i).to_display() == value })
      { frame: self.frame.filter_mask(mask), selected: [], rules: self.rules, }
    }
    Contains(column~, needle~) => {
      let s = self.frame.column(column)
      let n = self.frame.height()
      let mask = Array::makei(n, fn(i) {
        s.get(i).to_display().contains(needle)
      })
      { frame: self.frame.filter_mask(mask), selected: [], rules: self.rules, }
    }
    InSet(column~, values~) => {
      let s = self.frame.column(column)
      let n = self.frame.height()
      let allowed : Map[String, Bool] = Map([])
      for v in values {
        allowed[v] = true
      }
      let mask = Array::makei(n, fn(i) {
        allowed.contains(s.get(i).to_display())
      })
      { frame: self.frame.filter_mask(mask), selected: [], rules: self.rules, }
    }
    Range(column~, low~, high~) =>
      self.apply_brush(BrushFilter::new(column, low, high))
  }
}

///|
/// Apply a sequence of `ColFilter` expressions in logical conjunction (AND).
pub fn DataTable::apply_filters(
  self : DataTable,
  filters : ArrayView[ColFilter],
) -> DataTable raise @col.Refused {
  let mut cur = self
  for f in filters {
    cur = cur.apply_filter(f)
  }
  cur
}

///|
fn csv_escape(raw : String) -> String {
  if raw.contains(",") || raw.contains("\"") || raw.contains("\n") {
    let sb = StringBuilder()
    sb.write_char('"')
    for ch in raw {
      if ch == '"' {
        sb.write_string("\"\"")
      } else {
        sb.write_char(ch)
      }
    }
    sb.write_char('"')
    sb.to_string()
  } else {
    raw
  }
}

///|
/// Export the current table view as RFC 4180 CSV text.
pub fn DataTable::export_csv(self : DataTable) -> String {
  let sb = StringBuilder()
  let cols = self.frame.column_names()
  let series = self.frame.columns()
  for i = 0; i < cols.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(csv_escape(cols[i]))
  }
  sb.write_char('\n')
  let n = self.frame.height()
  for r = 0; r < n; r = r + 1 {
    for c = 0; c < series.length(); c = c + 1 {
      if c > 0 {
        sb.write_char(',')
      }
      sb.write_string(csv_escape(series[c].get(r).to_display()))
    }
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
/// Export the current table view as a JSON array of row objects.
pub fn DataTable::export_json(self : DataTable) -> @json.Json {
  let cols = self.frame.column_names()
  let series = self.frame.columns()
  let n = self.frame.height()
  let rows : Array[@json.Json] = []
  for r = 0; r < n; r = r + 1 {
    let obj : Map[String, @json.Json] = Map([])
    for c = 0; c < series.length(); c = c + 1 {
      obj[cols[c]] = match series[c].get(r) {
        @col.Scalar::F64(v) => @json.Json::number(v)
        @col.Scalar::I64(v) => @json.Json::number(v.to_double())
        @col.Scalar::I32(v) => @json.Json::number(v.to_double())
        @col.Scalar::Bool(v) => @json.Json::boolean(v)
        @col.Scalar::Null => @json.Json::null()
        s => @json.Json::string(s.to_display())
      }
    }
    rows.push(@json.Json::object(obj))
  }
  @json.Json::array(rows)
}
