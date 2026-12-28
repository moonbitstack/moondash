///|
/// Mount a Dash node tree onto `moonpane` HTML and Canvas backends on the JS
/// target, returning the last HTML fragment and the Canvas draw operations.
pub fn mount_dashboard(
  nodes : ArrayView[@spec.Node],
  title~ : String = "moondash",
  width~ : Double = 960.0,
  height~ : Double = 640.0,
) -> (String, Array[@pane_surf.CanvasOp]) raise {
  let frame = @viz.render_egui_dashboard(nodes, title~, width~, height~)
  let vp = @surf_spec.Viewport::new(width, height)
  let html_back = @pane_surf.SurfHtmlBackend::new(vp)
  let canvas_back = @pane_surf.SurfCanvasBackend::new(vp)
  @surf_spec.Backend::present(html_back, frame)
  @surf_spec.Backend::present(canvas_back, frame)
  (html_back.last_html(), canvas_back.last_ops())
}
