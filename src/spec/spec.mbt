///|
#derive(Eq, @debug.Debug)
pub(all) suberror Refused {
  Cycle(String)
  UnknownComponent(String)
  InvalidSchema(String)
}

///|
pub impl Show for Refused with fn output(self, logger) {
  match self {
    Cycle(m) => logger.write_string("Refused::Cycle(\{m})")
    UnknownComponent(m) =>
      logger.write_string("Refused::UnknownComponent(\{m})")
    InvalidSchema(m) => logger.write_string("Refused::InvalidSchema(\{m})")
  }
}

///|
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct PropRef {
  component_id : String
  prop : String
}

///|
pub fn PropRef::key(self : PropRef) -> String {
  "\{self.component_id}.\{self.prop}"
}

///|
pub fn input(component_id : String, prop : String) -> PropRef {
  { component_id, prop, }
}

///|
pub fn output(component_id : String, prop : String) -> PropRef {
  { component_id, prop, }
}

///|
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
pub fn from_widget(w : &DashWidget) -> Node {
  Custom(id=w.widget_id(), kind=w.widget_kind(), props=w.to_props())
}

///|
/// Validate callback props against a moonmodel schema descriptor.
pub fn node_schema() -> @moonmodel.Model {
  @moonmodel.Model::new("DashNode", [
    @moonmodel.Field::new("id", @moonmodel.Type::Text),
    @moonmodel.Field::new("kind", @moonmodel.Type::Text),
  ])
}

///|
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) enum DeltaPatch {
  SetProp(target~ : PropRef, value~ : @json.Json)
  ReplaceNode(id~ : String, node~ : Node)
  NoUpdate
}

///|
pub struct CallbackDef {
  id : String
  inputs : Array[PropRef]
  outputs : Array[PropRef]
  states : Array[PropRef]
  handler : (Array[@json.Json], Array[@json.Json]) -> Array[DeltaPatch]
}

///|
pub fn CallbackDef::new(
  id : String,
  inputs : Array[PropRef],
  outputs : Array[PropRef],
  handler : (Array[@json.Json], Array[@json.Json]) -> Array[DeltaPatch],
  states~ : Array[PropRef] = [],
) -> CallbackDef {
  { id, inputs, outputs, states, handler, }
}

///|
pub struct CallbackGraph {
  callbacks : Array[CallbackDef]
}

///|
pub fn CallbackGraph::new() -> CallbackGraph {
  { callbacks: [], }
}

///|
pub fn CallbackGraph::register(
  self : CallbackGraph,
  cb : CallbackDef,
) -> Unit raise Refused {
  self.callbacks.push(cb)
  errdefer {
    let _ = self.callbacks.pop()
  }
  self.validate_acyclic()
}

///|
/// 3-colour DFS cycle detection across callback input -> output edges.
pub fn CallbackGraph::validate_acyclic(
  self : CallbackGraph,
) -> Unit raise Refused {
  let adj : Map[String, Array[String]] = Map([])
  let nodes : Array[String] = []
  let seen_nodes : Map[String, Bool] = Map([])
  fn add_node(k : String) -> Unit {
    if !seen_nodes.contains(k) {
      seen_nodes[k] = true
      nodes.push(k)
      adj[k] = []
    }
  }
  for cb in self.callbacks {
    for inp in cb.inputs {
      let uk = inp.key()
      add_node(uk)
      for outp in cb.outputs {
        let vk = outp.key()
        add_node(vk)
        adj.get(uk).unwrap().push(vk)
      }
    }
  }
  // 0 = unvisited, 1 = visiting (grey), 2 = visited (black)
  let color : Map[String, Int32] = Map([])
  fn dfs(u : String) -> Unit raise Refused {
    color[u] = 1
    for v in adj.get(u).unwrap_or([]) {
      let c = color.get(v).unwrap_or(0)
      if c == 1 {
        raise Refused::Cycle("reactive callback cycle detected at \{v}")
      } else if c == 0 {
        dfs(v)
      }
    }
    color[u] = 2
  }
  for u in nodes {
    if color.get(u).unwrap_or(0) == 0 {
      dfs(u)
    }
  }
}

///|
/// Compute Kahn topological propagation order for all property keys reachable from `trigger`.
pub fn CallbackGraph::affected_order(
  self : CallbackGraph,
  trigger : PropRef,
) -> Array[String] raise Refused {
  self.validate_acyclic()
  let adj : Map[String, Array[String]] = Map([])
  let indeg : Map[String, Int32] = Map([])
  let all_keys : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  fn reg(k : String) -> Unit {
    if !seen.contains(k) {
      seen[k] = true
      all_keys.push(k)
      adj[k] = []
      indeg[k] = 0
    }
  }
  for cb in self.callbacks {
    for inp in cb.inputs {
      let uk = inp.key()
      reg(uk)
      for outp in cb.outputs {
        let vk = outp.key()
        reg(vk)
        adj.get(uk).unwrap().push(vk)
        indeg[vk] = indeg.get(vk).unwrap_or(0) + 1
      }
    }
  }
  let trig = trigger.key()
  if !seen.contains(trig) {
    return []
  }
  // Reachable subgraph from trigger
  let reach : Map[String, Bool] = Map([(trig, true)])
  let bfs : Array[String] = [trig]
  let mut head = 0
  while head < bfs.length() {
    let u = bfs[head]
    head = head + 1
    for v in adj.get(u).unwrap_or([]) {
      if !reach.contains(v) {
        reach[v] = true
        bfs.push(v)
      }
    }
  }
  let sub_indeg : Map[String, Int32] = Map([])
  for k in bfs {
    sub_indeg[k] = 0
  }
  for u in bfs {
    for v in adj.get(u).unwrap_or([]) {
      if reach.contains(v) {
        sub_indeg[v] = sub_indeg.get(v).unwrap_or(0) + 1
      }
    }
  }
  let queue : Array[String] = []
  for k in bfs {
    if sub_indeg.get(k).unwrap_or(0) == 0 {
      queue.push(k)
    }
  }
  let order : Array[String] = []
  let mut qh = 0
  while qh < queue.length() {
    let u = queue[qh]
    qh = qh + 1
    order.push(u)
    for v in adj.get(u).unwrap_or([]) {
      if reach.contains(v) {
        let next_d = sub_indeg.get(v).unwrap_or(0) - 1
        sub_indeg[v] = next_d
        if next_d == 0 {
          queue.push(v)
        }
      }
    }
  }
  order
}
