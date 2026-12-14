///|
pub using @spec {
  from_widget,
  input,
  node_schema,
  output,
  state,
  trait DashWidget,
  type CallbackDef,
  type CallbackGraph,
  type DeltaPatch,
  type Node,
  type PropRef,
  type Refused,
}

///|
pub using @viz {dataframe_to_table, plot_to_node, render_egui_dashboard}

///|
pub using @serve {type DashApp}
