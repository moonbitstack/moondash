///|
/// Render a `moonplot` Grammar Plot to SVG and wrap it as a declarative
/// `Graph` node with the given `id` and optional dimensions.
pub fn plot_to_node(
  id : String,
  plot : @grammar.Plot,
  width~ : Double = 640.0,
  height~ : Double = 360.0,
) -> @spec.Node {
  @spec.Node::Graph(id~, svg=@moonplot.svg(plot, width~, height~))
}

///|
/// Convert a `moondata` DataFrame slice into a declarative `Table` node,
/// keeping at most `max_rows` rows (default 50) and rendering each cell with
/// `Scalar::to_display`.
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

///|
fn draw_dash_node(ui : @egui_ctx.Ui, node : @spec.Node) -> Unit {
  match node {
    Container(children~, ..) =>
      for ch in children {
        draw_dash_node(ui, ch)
      }
    Heading(text~, ..) => {
      let _ = @egui_widget.heading(ui, text)
    }
    Text(text~, ..) => {
      let _ = @egui_widget.label(ui, text)
    }
    Slider(label~, min~, max~, value~, ..) => {
      let _ = @egui_widget.label(ui, "\{label}: \{value} [\{min}..\{max}]")
    }
    Dropdown(label~, value~, ..) => {
      let _ = @egui_widget.label(ui, "\{label}: \{value}")
    }
    InputBox(label~, value~, ..) => {
      let _ = @egui_widget.label(ui, "\{label}: \{value}")
    }
    Button(label~, ..) => {
      let _ = @egui_widget.button(ui, label)
    }
    Graph(id~, ..) => {
      let _ = @egui_widget.badge(ui, "Plot: \{id}")
    }
    Table(id~, columns~, rows~) => {
      let _ = @egui_widget.badge(
        ui,
        "Table \{id}: \{columns.length()} cols x \{rows.length()} rows",
      )
    }
    Custom(id~, kind~, ..) => {
      let _ = @egui_widget.badge(ui, "\{kind}#\{id}")
    }
  }
}

///|
/// Render a tree of Dash nodes into a `moonsurf` Frame via `moonegui`,
/// sizing the virtual viewport with `width` and `height`.
pub fn render_egui_dashboard(
  nodes : ArrayView[@spec.Node],
  title~ : String = "moondash",
  width~ : Double = 960.0,
  height~ : Double = 640.0,
) -> @surf_spec.Frame {
  let node_list : Array[@spec.Node] = []
  for n in nodes {
    node_list.push(n)
  }
  let app = @egui_surf.EguiApp::new(
    fn(ui) {
      for n in node_list {
        draw_dash_node(ui, n)
      }
    },
    title~,
  )
  let raw = @surf_spec.RawInput::new(@surf_spec.Viewport::new(width, height))
  @egui_surf.step_for_target(app, raw, @egui_surf.TargetProfile::WebHtml)
}
