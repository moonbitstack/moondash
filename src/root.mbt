///|
pub using @spec {
  coalesce_patches,
  consume_budget,
  from_widget,
  input,
  interval_node,
  location_node,
  match_route,
  matches_pattern,
  matches_wildcard,
  node_schema,
  output,
  pattern_id,
  resolve_matching_ids,
  state,
  store_node,
  trait DashWidget,
  type CallbackCtx,
  type CallbackDef,
  type CallbackGraph,
  type Cell,
  type ClientCallback,
  type CompositeId,
  type DashConfig,
  type DeltaPatch,
  type Derived,
  type Limits,
  type Node,
  type PropRef,
  type Refused,
  type StoreKind,
  type Wildcard,
}

///|
pub using @ai {
  approval_card,
  chat_box,
  diff_view,
  image_annot,
  message_box,
  metric_card,
  spectrogram_card,
  type AgentTurn,
  type ChatMessage,
  type DiffOp,
}

///|
pub using @viz {
  brush_to_filters,
  cross_filter_table,
  dataframe_to_table,
  plot_to_node,
  render_egui_dashboard,
  type BrushEvent,
}

///|
pub using @serve {trait SessionStore, type DashApp, type MemorySessionStore}
