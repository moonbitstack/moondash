///|
/// Line diff operation produced by `diff_lines`.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) enum DiffOp {
  Keep(String)
  Add(String)
  Remove(String)
}

///|
/// Compute an LCS-based line-level diff between `before` and `after`.
pub fn diff_lines(before : String, after : String) -> Array[DiffOp] {
  let a : Array[String] = []
  for line in before.split("\n") {
    a.push(line.to_owned())
  }
  let b : Array[String] = []
  for line in after.split("\n") {
    b.push(line.to_owned())
  }
  let m = a.length()
  let n = b.length()
  let dp : Array[Array[Int32]] = Array::makei(m + 1, fn(_) {
    Array::make(n + 1, 0)
  })
  for i = m - 1; i >= 0; i = i - 1 {
    for j = n - 1; j >= 0; j = j - 1 {
      dp[i][j] = if a[i] == b[j] {
        dp[i + 1][j + 1] + 1
      } else if dp[i + 1][j] >= dp[i][j + 1] {
        dp[i + 1][j]
      } else {
        dp[i][j + 1]
      }
    }
  }
  let ops : Array[DiffOp] = []
  let mut i = 0
  let mut j = 0
  while i < m && j < n {
    if a[i] == b[j] {
      ops.push(DiffOp::Keep(a[i]))
      i = i + 1
      j = j + 1
    } else if dp[i + 1][j] >= dp[i][j + 1] {
      ops.push(DiffOp::Remove(a[i]))
      i = i + 1
    } else {
      ops.push(DiffOp::Add(b[j]))
      j = j + 1
    }
  }
  while i < m {
    ops.push(DiffOp::Remove(a[i]))
    i = i + 1
  }
  while j < n {
    ops.push(DiffOp::Add(b[j]))
    j = j + 1
  }
  ops
}

///|
/// Construct a side-by-side or unified `DiffView` component.
pub fn diff_view(
  id : String,
  before : String,
  after : String,
  unified~ : Bool = false,
) -> @spec.Node {
  let ops = diff_lines(before, after)
  @spec.Node::Custom(id~, kind="diff-view", props={
    "unified": @json.Json::boolean(unified),
    "ops": @json.ToJson::to_json(ops),
  })
}

///|
/// Construct a KPI `MetricCard` with value, optional delta percentage, tone,
/// and sparkline points.
pub fn metric_card(
  id : String,
  label : String,
  value : String,
  delta_pct? : Double,
  tone~ : String = "neutral",
  spark~ : Array[Double] = [],
) -> @spec.Node {
  let props : Map[String, @json.Json] = Map([
    ("label", @json.Json::string(label)),
    ("value", @json.Json::string(value)),
    ("tone", @json.Json::string(tone)),
    ("spark", @json.Json::array(spark.map(fn(v) { @json.Json::number(v) }))),
  ])
  match delta_pct {
    Some(d) => props["deltaPct"] = @json.Json::number(d)
    None => ()
  }
  @spec.Node::Custom(id~, kind="metric-card", props~)
}
