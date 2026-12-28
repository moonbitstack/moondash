///|
fn build_sales_csv() -> String {
  let regions = ["North", "South", "East", "West"]
  let products = ["Hardware", "Sensors", "Cloud"]
  let region_base = [42, 31, 57, 24]
  let product_base = [100, 78, 56]
  let season = [82, 88, 95, 102, 110, 118, 124, 116, 108, 100, 132, 145]
  let sb = StringBuilder()
  sb.write_string("region,product,month,revenue,orders\n")
  for ri, region in regions {
    for pi, product in products {
      for mi, factor in season {
        let wave = 100 + (ri * 7 + pi * 11 + mi * 13) % 9 - 4
        let rev_tenths = region_base[ri] *
          product_base[pi] *
          factor *
          wave /
          100_000
        let orders = rev_tenths / 63 + 2
        sb.write_string(
          "\{region},\{product},\{mi + 1},\{rev_tenths / 10}.\{rev_tenths % 10},\{orders}\n",
        )
      }
    }
  }
  sb.to_string()
}

///|
fn build_df() -> @moondata.DataFrame {
  @moondata.read_csv(build_sales_csv()) catch {
    _ => @moondata.DataFrame::empty()
  }
}

///|
fn revenue_summary(filtered : @moondata.DataFrame) -> (Double, Double) {
  if filtered.height() == 0 {
    return (0.0, 0.0)
  }
  let revenue = filtered.column("revenue") catch { _ => return (0.0, 0.0) }
  (
    revenue.sum().as_f64().unwrap_or(0.0),
    revenue.mean().as_f64().unwrap_or(0.0),
  )
}

///|
fn optional_column(
  df : @moondata.DataFrame,
  name : String,
) -> @moondata.Series? {
  let column = df.column(name) catch { _ => return None }
  Some(column)
}

///|
fn group_totals(
  filtered : @moondata.DataFrame,
  dimension : String,
) -> (Array[String], Array[Double]) {
  let labels : Array[String] = if dimension == "product" {
    ["Hardware", "Sensors", "Cloud"]
  } else {
    ["North", "South", "East", "West"]
  }
  let values : Array[Double] = []
  let agg = @moondata.collect(
    @moondata.LazyFrame::from_df(filtered).group_by_agg([dimension], [
      @moondata.col("revenue").sum().alias_("total"),
    ]),
  ) catch {
    _ => @moondata.DataFrame::empty()
  }
  let keys_opt = optional_column(agg, dimension)
  let totals_opt = optional_column(agg, "total")
  for label in labels {
    let mut found = 0.0
    match (keys_opt, totals_opt) {
      (Some(keys), Some(totals)) =>
        for i = 0; i < agg.height(); i = i + 1 {
          let key = match keys.get(i) {
            Str(s) => s
            _ => ""
          }
          if key == label {
            found = totals.get(i).as_f64().unwrap_or(0.0)
          }
        }
      _ => ()
    }
    values.push(found)
  }
  (labels, values)
}

///|
fn string_array_json(values : Array[String]) -> @json.Json {
  @json.Json::array(values.map(fn(s) { @json.Json::string(s) }))
}

///|
fn option_props(
  label : String,
  options : Array[String],
  values : Array[String],
  value : String,
) -> Map[String, @json.Json] {
  Map([
    ("label", @json.Json::string(label)),
    ("options", string_array_json(options)),
    ("values", string_array_json(values)),
    ("value", @json.Json::string(value)),
  ])
}

///|
fn register_slice_callback(
  app : @moondash.DashApp,
  df : @moondata.DataFrame,
) -> Unit {
  app.callback(
    @moondash.CallbackDef::new(
      "slice",
      [
        @moondash.input("regions", "value"),
        @moondash.input("product", "value"),
        @moondash.input("floor", "value"),
        @moondash.input("scenario", "value"),
      ],
      [@moondash.output("slice", "rows")],
      fn(ins, _) {
        let regions : Array[String] = []
        match ins[0] {
          Array(items) =>
            for item in items {
              match item {
                String(s) => regions.push(s)
                _ => ()
              }
            }
          _ => ()
        }
        let mut all_regions = regions.is_empty()
        for r in regions {
          if r == "All" {
            all_regions = true
          }
        }
        let product = match ins[1] {
          String(s) => s
          _ => "All"
        }
        let floor = match ins[2] {
          Number(v, ..) => v
          _ => 0.0
        }
        let scenario = match ins[3] {
          String(s) => s
          _ => "base"
        }
        let mult = if scenario == "upside" {
          1.12
        } else if scenario == "stress" {
          0.88
        } else {
          1.0
        }
        let lf0 : @moondata.LazyFrame = @moondata.LazyFrame::from_df(df)
        let lf = if all_regions {
          lf0
        } else {
          let mut cond = @moondata.col("region").eq(
            @moondata.lit_str(regions[0]),
          )
          for i = 1; i < regions.length(); i = i + 1 {
            cond = cond.or_(
              @moondata.col("region").eq(@moondata.lit_str(regions[i])),
            )
          }
          lf0.filter(cond)
        }
        let lf = if product == "All" {
          lf
        } else {
          lf.filter(@moondata.col("product").eq(@moondata.lit_str(product)))
        }
        let lf = lf.filter(
          @moondata.col("revenue").ge(@moondata.lit_f64(floor)),
        )
        let filtered = @moondata.collect(lf) catch { _ => df }
        let adjusted = if mult == 1.0 {
          filtered
        } else {
          @moondata.collect(
            @moondata.LazyFrame::from_df(filtered).mutate([
              @moondata.col("revenue")
              .mul(@moondata.lit_f64(mult))
              .alias_("revenue"),
            ]),
          ) catch {
            _ => filtered
          }
        }
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("slice", "rows"),
            value=@json.Json::string(@moondata.write_json(adjusted)),
          ),
        ]
      },
    ),
  ) catch {
    _ => ()
  }
}

///|
fn register_kpi_callback(app : @moondash.DashApp) -> Unit {
  app.callback(
    @moondash.CallbackDef::new(
      "kpi",
      [@moondash.input("slice", "rows")],
      [
        @moondash.output("kpi", "revenue"),
        @moondash.output("kpi", "deals"),
        @moondash.output("kpi", "mean"),
        @moondash.output("kpi", "leader"),
        @moondash.output("kpi", "leaderShare"),
      ],
      fn(ins, _) {
        let rows = match ins[0] {
          String(s) => s
          _ => "[]"
        }
        let filtered = @moondata.read_json(rows) catch {
          _ => @moondata.DataFrame::empty()
        }
        let (total, mean) = revenue_summary(filtered)
        let (labels, values) = group_totals(filtered, "region")
        let mut leader = "—"
        let mut best = 0.0
        for i = 0; i < labels.length(); i = i + 1 {
          if values[i] > best {
            best = values[i]
            leader = labels[i]
          }
        }
        let share = if total > 0.0 {
          let pct = (best / total * 100.0).round().to_int()
          "\{pct}% of scoped revenue"
        } else {
          "no rows in scope"
        }
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("kpi", "revenue"),
            value=@json.Json::number(total),
          ),
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("kpi", "deals"),
            value=@json.Json::number(filtered.height().to_double()),
          ),
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("kpi", "mean"),
            value=@json.Json::number(mean),
          ),
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("kpi", "leader"),
            value=@json.Json::string(leader),
          ),
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("kpi", "leaderShare"),
            value=@json.Json::string(share),
          ),
        ]
      },
    ),
  ) catch {
    _ => ()
  }
}

///|

///|
fn register_chart_callback(app : @moondash.DashApp) -> Unit {
  app.callback(
    @moondash.CallbackDef::new(
      "chart",
      [
        @moondash.input("slice", "rows"),
        @moondash.input("dimension", "value"),
        @moondash.input("view", "value"),
      ],
      [@moondash.output("chart", "figure"), @moondash.output("chart", "series")],
      fn(ins, _) {
        let rows = match ins[0] {
          String(s) => s
          _ => "[]"
        }
        let dimension = match ins[1] {
          String(s) => s
          _ => "region"
        }
        let view = match ins[2] {
          String(s) => s
          _ => "bar"
        }
        let filtered = @moondata.read_json(rows) catch {
          _ => @moondata.DataFrame::empty()
        }
        let (labels, values) = group_totals(filtered, dimension)
        let title = if dimension == "product" {
          "Revenue by product"
        } else {
          "Revenue by region"
        }
        let axis = if dimension == "product" { "Product" } else { "Region" }
        let plot = if view == "line" {
          let xs : Array[Double] = []
          for i = 0; i < values.length(); i = i + 1 {
            xs.push((i + 1).to_double())
          }
          let subtitle = if dimension == "product" {
            "x = order: Hardware, Sensors, Cloud"
          } else {
            "x = order: North, South, East, West"
          }
          @moonplot.plot()
          .title(title)
          .subtitle(subtitle)
          .x_label(axis + " index")
          .y_label("USD thousands")
          .geom_line(xs, values)
        } else {
          @moonplot.plot()
          .title(title)
          .x_label(axis)
          .y_label("USD thousands")
          .geom_bar(labels, values)
        }
        let node = @moondash.plot_to_node(
          "chart",
          plot,
          width=640.0,
          height=300.0,
        )
        let series : Array[@json.Json] = []
        for i = 0; i < labels.length(); i = i + 1 {
          series.push(
            @json.Json::object(
              Map([
                ("label", @json.Json::string(labels[i])),
                ("value", @json.Json::number(values[i])),
              ]),
            ),
          )
        }
        [
          @moondash.DeltaPatch::ReplaceNode(id="chart", node~),
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("chart", "series"),
            value=@json.Json::array(series),
          ),
        ]
      },
    ),
  ) catch {
    _ => ()
  }
}

///|
fn register_table_callback(app : @moondash.DashApp) -> Unit {
  app.callback(
    @moondash.CallbackDef::new(
      "table",
      [@moondash.input("slice", "rows")],
      [@moondash.output("table", "grid")],
      fn(ins, _) {
        let rows = match ins[0] {
          String(s) => s
          _ => "[]"
        }
        let filtered = @moondata.read_json(rows) catch {
          _ => @moondata.DataFrame::empty()
        }
        let node = @moondash.dataframe_to_table("table", filtered, max_rows=200)
        [@moondash.DeltaPatch::ReplaceNode(id="table", node~)]
      },
    ),
  ) catch {
    _ => ()
  }
}

///|
fn register_trace_callbacks(graph : @moondash.CallbackGraph) -> Unit {
  let noop = fn(_, _) { [] }
  graph.register(
    @moondash.CallbackDef::new(
      "slice",
      [
        @moondash.input("regions", "value"),
        @moondash.input("product", "value"),
        @moondash.input("floor", "value"),
        @moondash.input("scenario", "value"),
      ],
      [@moondash.output("slice", "rows")],
      noop,
    ),
  ) catch {
    _ => ()
  }
  graph.register(
    @moondash.CallbackDef::new(
      "kpi",
      [@moondash.input("slice", "rows")],
      [
        @moondash.output("kpi", "revenue"),
        @moondash.output("kpi", "deals"),
        @moondash.output("kpi", "mean"),
        @moondash.output("kpi", "leader"),
        @moondash.output("kpi", "leaderShare"),
      ],
      noop,
    ),
  ) catch {
    _ => ()
  }
  graph.register(
    @moondash.CallbackDef::new(
      "chart",
      [
        @moondash.input("slice", "rows"),
        @moondash.input("dimension", "value"),
        @moondash.input("view", "value"),
      ],
      [@moondash.output("chart", "figure"), @moondash.output("chart", "series")],
      noop,
    ),
  ) catch {
    _ => ()
  }
  graph.register(
    @moondash.CallbackDef::new(
      "table",
      [@moondash.input("slice", "rows")],
      [@moondash.output("table", "grid")],
      noop,
    ),
  ) catch {
    _ => ()
  }
}

///|
fn initial_layout() -> Array[@moondash.Node] {
  [
    @moondash.Node::Container(id="controls", children=[
      @moondash.Node::Custom(
        id="regions",
        kind="chips",
        props=Map([
          ("label", @json.Json::string("Portfolio regions")),
          (
            "options",
            string_array_json(["All", "North", "South", "East", "West"]),
          ),
          ("value", string_array_json(["All"])),
        ]),
      ),
      @moondash.Node::Dropdown(
        id="product",
        label="Product sleeve",
        options=["All", "Hardware", "Sensors", "Cloud"],
        value="All",
      ),
      @moondash.Node::Slider(
        id="floor",
        label="Minimum deal value (k$)",
        min=0.0,
        max=60.0,
        value=0.0,
      ),
      @moondash.Node::Custom(
        id="scenario",
        kind="segmented",
        props=option_props(
          "Scenario",
          ["Base", "Upside", "Stress"],
          ["base", "upside", "stress"],
          "base",
        ),
      ),
    ]),
    @moondash.Node::Container(id="exhibit-controls", children=[
      @moondash.Node::Custom(
        id="dimension",
        kind="segmented",
        props=option_props(
          "Exhibit dimension",
          ["Region", "Product"],
          ["region", "product"],
          "region",
        ),
      ),
      @moondash.Node::Custom(
        id="view",
        kind="segmented",
        props=option_props(
          "Chart view",
          ["Bars", "Line"],
          ["bar", "line"],
          "bar",
        ),
      ),
    ]),
    @moondash.Node::Custom(id="kpi", kind="kpi", props=Map([])),
    @moondash.Node::Container(id="displays", children=[
      @moondash.Node::Graph(id="chart", svg=""),
      @moondash.Node::Table(id="table", columns=[], rows=[]),
    ]),
    @moondash.Node::Custom(id="insights", kind="insights", props=Map([])),
  ]
}

///|
fn build_demo_app() -> @moondash.DashApp {
  let app = @moondash.DashApp::new(title="Signal Desk", layout=initial_layout())
  let df = build_df()
  register_slice_callback(app, df)
  register_kpi_callback(app)
  register_chart_callback(app)
  register_table_callback(app)
  app.set_prop(@moondash.state("regions", "value"), string_array_json(["All"]))
  app.set_prop(@moondash.state("product", "value"), @json.Json::string("All"))
  app.set_prop(@moondash.state("floor", "value"), @json.Json::number(0.0))
  app.set_prop(@moondash.state("scenario", "value"), @json.Json::string("base"))
  app.set_prop(
    @moondash.state("dimension", "value"),
    @json.Json::string("region"),
  )
  app.set_prop(@moondash.state("view", "value"), @json.Json::string("bar"))
  app
}

///|
priv struct Demo {
  mut app : @moondash.DashApp
}

///|
let demo : Demo = { app: build_demo_app(), }

///|
let trace_graph : @moondash.CallbackGraph = {
  let graph = @moondash.CallbackGraph::new()
  register_trace_callbacks(graph)
  graph
}

///|
fn callback_json(
  id : String,
  inputs : Array[String],
  outputs : Array[String],
) -> @json.Json {
  @json.Json::object(
    Map([
      ("id", @json.Json::string(id)),
      ("inputs", @json.Json::array(inputs.map(fn(k) { @json.Json::string(k) }))),
      (
        "outputs",
        @json.Json::array(outputs.map(fn(k) { @json.Json::string(k) })),
      ),
    ]),
  )
}

///|
fn graph_json() -> @json.Json {
  @json.Json::array([
    callback_json(
      "slice",
      ["regions.value", "product.value", "floor.value", "scenario.value"],
      ["slice.rows"],
    ),
    callback_json("kpi", ["slice.rows"], [
      "kpi.revenue", "kpi.deals", "kpi.mean", "kpi.leader", "kpi.leaderShare",
    ]),
    callback_json("chart", ["slice.rows", "dimension.value", "view.value"], [
      "chart.figure", "chart.series",
    ]),
    callback_json("table", ["slice.rows"], ["table.grid"]),
  ])
}

///|
fn order_json(order : Array[String]) -> @json.Json {
  @json.Json::array(order.map(fn(k) { @json.Json::string(k) }))
}

///|
fn resolve_order(trigger : @moondash.PropRef) -> Array[String] {
  trace_graph.affected_order(trigger) catch {
    _ => []
  }
}

///|
#export_name("moondash_boot")
pub fn boot_json() -> String {
  let layout = initial_layout()
  demo.app = build_demo_app()
  let trigger = @moondash.input("floor", "value")
  let patches = demo.app.dispatch_update(trigger, @json.Json::number(0.0)) catch {
    e => {
      let err = @json.Json::object(
        Map([
          ("error", @json.Json::string(Show::to_string(e))),
          ("layout", @json.ToJson::to_json(layout)),
        ]),
      )
      return @moonjson.dumps(err)
    }
  }
  let out = @json.Json::object(
    Map([
      ("layout", @json.ToJson::to_json(layout)),
      ("graph", graph_json()),
      ("patches", @json.ToJson::to_json(patches)),
      ("order", order_json(resolve_order(trigger))),
    ]),
  )
  @moonjson.dumps(out)
}

///|
#export_name("moondash_dispatch")
pub fn dispatch_json(
  component_id : String,
  prop : String,
  value_json : String,
) -> String {
  let value = @moonjson.loads(value_json, @moonjson.strict) catch {
    _ => @json.Json::null()
  }
  let trigger = @moondash.input(component_id, prop)
  let patches = demo.app.dispatch_update(trigger, value) catch {
    e => {
      let err = @json.Json::object(
        Map([("error", @json.Json::string(Show::to_string(e)))]),
      )
      return @moonjson.dumps(err)
    }
  }
  let out = @json.Json::object(
    Map([
      ("patches", @json.ToJson::to_json(patches)),
      ("order", order_json(resolve_order(trigger))),
    ]),
  )
  @moonjson.dumps(out)
}
