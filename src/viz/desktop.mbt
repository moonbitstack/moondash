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
/// Render a tree of Dash nodes into a `moonsurf` Frame via `moonegui`.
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
