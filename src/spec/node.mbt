///|
/// Errors raised when a callback graph or dashboard contract is rejected.
#derive(Eq, @debug.Debug)
pub(all) suberror Refused {
  Cycle(String)
  DuplicateOutput(String)
  UnknownComponent(String)
  InvalidSchema(String)
  LimitExceeded(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Cycle(m) => logger.write_string("Refused::Cycle(\{m})")
    DuplicateOutput(m) => logger.write_string("Refused::DuplicateOutput(\{m})")
    UnknownComponent(m) =>
      logger.write_string("Refused::UnknownComponent(\{m})")
    InvalidSchema(m) => logger.write_string("Refused::InvalidSchema(\{m})")
    LimitExceeded(m) => logger.write_string("Refused::LimitExceeded(\{m})")
  }
}

///|
/// Reference to one property (`component_id` + `prop`) of a component.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct PropRef {
  component_id : String
  prop : String
}

///|
/// Render the reference as `component_id.prop`.
pub fn PropRef::key(self : PropRef) -> String {
  "\{self.component_id}.\{self.prop}"
}

///|
/// Build a reference to a control input.
pub fn input(component_id : String, prop : String) -> PropRef {
  { component_id, prop, }
}

///|
/// Build a reference to a derived callback output.
pub fn output(component_id : String, prop : String) -> PropRef {
  { component_id, prop, }
}

///|
/// Build a reference to mutable session state.
pub fn state(component_id : String, prop : String) -> PropRef {
  { component_id, prop, }
}

///|
/// Open widget contract for custom declarative dashboard components.
pub(open) trait DashWidget {
  fn widget_kind(Self) -> String
  fn widget_id(Self) -> String
  fn to_props(Self) -> Map[String, @json.Json]
}

///|
/// Declarative dashboard node understood by renderers and the patch protocol.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) enum Node {
  Container(id~ : String, children~ : Array[Node])
  Heading(id~ : String, text~ : String)
  Text(id~ : String, text~ : String)
  Slider(
    id~ : String,
    label~ : String,
    min~ : Double,
    max~ : Double,
    value~ : Double,
  )
  Dropdown(
    id~ : String,
    label~ : String,
    options~ : Array[String],
    value~ : String,
  )
  InputBox(id~ : String, label~ : String, value~ : String)
  Button(id~ : String, label~ : String, clicks~ : Int32)
  Graph(id~ : String, svg~ : String)
  Table(id~ : String, columns~ : Array[String], rows~ : Array[Array[String]])
  Custom(id~ : String, kind~ : String, props~ : Map[String, @json.Json])
}

///|
/// Return the component id carried by any node variant.
pub fn Node::id(self : Node) -> String {
  match self {
    Container(id~, ..) => id
    Heading(id~, ..) => id
    Text(id~, ..) => id
    Slider(id~, ..) => id
    Dropdown(id~, ..) => id
    InputBox(id~, ..) => id
    Button(id~, ..) => id
    Graph(id~, ..) => id
    Table(id~, ..) => id
    Custom(id~, ..) => id
  }
}

///|
/// Wrap a custom `DashWidget` into a `Custom` node.
pub fn from_widget(w : &DashWidget) -> Node {
  Custom(id=w.widget_id(), kind=w.widget_kind(), props=w.to_props())
}

///|
/// Return the moonmodel schema (`id`, `kind`) for serialized `DashNode` payloads.
pub fn node_schema() -> @moonmodel.Model {
  @moonmodel.Model::new("DashNode", [
    @moonmodel.Field::new("id", @moonmodel.Type::Text),
    @moonmodel.Field::new("kind", @moonmodel.Type::Text),
  ])
}

///|
/// Delta patch emitted by a callback during dispatch.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) enum DeltaPatch {
  SetProp(target~ : PropRef, value~ : @json.Json)
  ReplaceNode(id~ : String, node~ : Node)
  NoUpdate
}

///|
/// Fold duplicate `SetProp` patches for the same target using last-write-wins,
/// dropping `NoUpdate` entries while preserving order of final effective writes.
pub fn coalesce_patches(patches : ArrayView[DeltaPatch]) -> Array[DeltaPatch] {
  let last_prop : Map[String, Int32] = Map([])
  let last_node : Map[String, Int32] = Map([])
  let kept : Array[DeltaPatch] = []
  for p in patches {
    match p {
      SetProp(target~, ..) => {
        last_prop[target.key()] = kept.length()
        kept.push(p)
      }
      ReplaceNode(id~, ..) => {
        last_node[id] = kept.length()
        kept.push(p)
      }
      NoUpdate => ()
    }
  }
  let out : Array[DeltaPatch] = []
  for i = 0; i < kept.length(); i = i + 1 {
    match kept[i] {
      SetProp(target~, ..) =>
        if last_prop.get(target.key()) == Some(i) {
          out.push(kept[i])
        }
      ReplaceNode(id~, ..) =>
        if last_node.get(id) == Some(i) {
          out.push(kept[i])
        }
      NoUpdate => ()
    }
  }
  out
}

///|
/// Backing lifetime for a client-side `Store` node.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) enum StoreKind {
  Memory
  Session
  Local
}

///|
/// Build a client-side state store node (`dcc.Store` equivalent).
pub fn store_node(
  id : String,
  kind~ : StoreKind = StoreKind::Memory,
  data~ : @json.Json = @json.Json::null(),
) -> Node {
  let storage = match kind {
    Memory => "memory"
    Session => "session"
    Local => "local"
  }
  Custom(
    id~,
    kind="store",
    props=Map([("storage", @json.Json::string(storage)), ("data", data)]),
  )
}

///|
/// Build a periodic refresh timer node (`dcc.Interval` equivalent).
pub fn interval_node(
  id : String,
  interval_ms~ : Int32 = 1000,
  disabled~ : Bool = false,
  ticks~ : Int32 = 0,
) -> Node {
  Custom(
    id~,
    kind="interval",
    props=Map([
      ("intervalMs", @json.Json::number(interval_ms.to_double())),
      ("disabled", @json.Json::boolean(disabled)),
      ("nIntervals", @json.Json::number(ticks.to_double())),
    ]),
  )
}

///|
/// Build a reactive URL location node (`dcc.Location` equivalent).
pub fn location_node(
  id : String,
  pathname~ : String = "/",
  search~ : String = "",
  hash~ : String = "",
) -> Node {
  Custom(
    id~,
    kind="location",
    props=Map([
      ("pathname", @json.Json::string(pathname)),
      ("search", @json.Json::string(search)),
      ("hash", @json.Json::string(hash)),
    ]),
  )
}

///|
/// Match a URL `pattern` like `/runs/:run_id` against `pathname`, returning
/// extracted named route parameters on match or `None` otherwise.
pub fn match_route(pattern : String, pathname : String) -> Map[String, String]? {
  let p_clean = match pattern.find("?") {
    Some(i) => pattern[:i].to_owned()
    None => pattern
  }
  let u_clean = match pathname.find("?") {
    Some(i) => pathname[:i].to_owned()
    None => pathname
  }
  let p_parts : Array[String] = []
  for seg in p_clean.split("/") {
    let s = seg.to_owned()
    if !s.is_empty() {
      p_parts.push(s)
    }
  }
  let u_parts : Array[String] = []
  for seg in u_clean.split("/") {
    let s = seg.to_owned()
    if !s.is_empty() {
      u_parts.push(s)
    }
  }
  if p_parts.length() != u_parts.length() {
    return None
  }
  let params : Map[String, String] = Map([])
  for i = 0; i < p_parts.length(); i = i + 1 {
    let pp = p_parts[i]
    let up = u_parts[i]
    if pp.has_prefix(":") {
      let key = pp[1:].to_owned()
      if key.is_empty() {
        return None
      }
      params[key] = up
    } else if pp != up {
      return None
    }
  }
  Some(params)
}
