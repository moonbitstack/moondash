///|
/// Execution context passed to reactive dispatchers identifying the trigger.
#derive(Eq, @debug.Debug)
pub(all) struct CallbackCtx {
  triggered_id : String
  prevent_initial : Bool
}

///|
/// Construct a `CallbackCtx` for the given trigger property reference.
pub fn CallbackCtx::new(
  trigger : PropRef,
  prevent_initial~ : Bool = false,
) -> CallbackCtx {
  { triggered_id: trigger.key(), prevent_initial, }
}

///|
/// Callback declaration: inputs, outputs, optional state references, duplicate
/// output opt-in, initial-call suppression, and handler function.
pub struct CallbackDef {
  id : String
  inputs : Array[PropRef]
  outputs : Array[PropRef]
  states : Array[PropRef]
  allow_duplicate : Bool
  prevent_initial_call : Bool
  handler : (Array[@json.Json], Array[@json.Json]) -> Array[DeltaPatch]
}

///|
/// Construct a callback definition.
pub fn CallbackDef::new(
  id : String,
  inputs : Array[PropRef],
  outputs : Array[PropRef],
  handler : (Array[@json.Json], Array[@json.Json]) -> Array[DeltaPatch],
  states~ : Array[PropRef] = [],
  allow_duplicate~ : Bool = false,
  prevent_initial_call~ : Bool = false,
) -> CallbackDef {
  {
    id,
    inputs,
    outputs,
    states,
    allow_duplicate,
    prevent_initial_call,
    handler,
  }
}

///|
/// Pure client-side callback descriptor executed directly in browser/Wasm.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct ClientCallback {
  id : String
  inputs : Array[PropRef]
  outputs : Array[PropRef]
  body : String
}

///|
/// Directed reactive callback graph validated over `(PropNode ∪ CallbackNode)`
/// bipartite edges. Registration rejects cycles and unauthorized duplicate
/// writers to the same output property.
pub struct CallbackGraph {
  callbacks : Array[CallbackDef]
  client_callbacks : Array[ClientCallback]
}

///|
/// Create an empty callback graph.
pub fn CallbackGraph::new() -> CallbackGraph {
  { callbacks: [], client_callbacks: [], }
}

///|
/// Register a client-side fast-path callback descriptor.
pub fn CallbackGraph::register_client(
  self : CallbackGraph,
  cb : ClientCallback,
) -> Unit {
  self.client_callbacks.push(cb)
}

///|
/// Register a callback and validate both duplicate-output rules and acyclicity.
/// Rolls back the registration if either check fails.
pub fn CallbackGraph::register(
  self : CallbackGraph,
  cb : CallbackDef,
) -> Unit raise Refused {
  self.callbacks.push(cb)
  errdefer {
    let _ = self.callbacks.pop()
  }
  self.validate_outputs()
  self.validate_acyclic()
}

///|
/// Reject multiple callbacks targeting the same output property unless all
/// competing writers explicitly opt in via `allow_duplicate=true`.
pub fn CallbackGraph::validate_outputs(
  self : CallbackGraph,
) -> Unit raise Refused {
  let owners : Map[String, (String, Bool)] = Map([])
  for cb in self.callbacks {
    for outp in cb.outputs {
      let key = outp.key()
      match owners.get(key) {
        Some((prev_id, prev_allow)) =>
          if !(prev_allow && cb.allow_duplicate) {
            raise Refused::DuplicateOutput(
              "output \{key} already written by \{prev_id} (competing: \{cb.id})",
            )
          }
        None => owners[key] = (cb.id, cb.allow_duplicate)
      }
    }
  }
}

///|
/// Detect feedback loops across input-to-output edges via 3-colour DFS.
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
/// Compute the Kahn topological propagation order for every property key
/// reachable from `trigger`.
pub fn CallbackGraph::affected_order(
  self : CallbackGraph,
  trigger : PropRef,
) -> Array[String] raise Refused {
  self.validate_acyclic()
  let adj : Map[String, Array[String]] = Map([])
  let all_keys : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  fn reg(k : String) -> Unit {
    if !seen.contains(k) {
      seen[k] = true
      all_keys.push(k)
      adj[k] = []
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
      }
    }
  }
  let trig = trigger.key()
  if !seen.contains(trig) {
    return []
  }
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

///|
/// Glitch-free bipartite Kahn scheduler over `(PropNode ∪ CallbackNode)`.
/// Returns reachable callbacks strictly after all of their upstream ancestor
/// callbacks, guaranteeing every diamond join runs exactly once with fresh
/// values from every branch.
pub fn CallbackGraph::plan_callbacks(
  self : CallbackGraph,
  trigger : PropRef,
  is_initial~ : Bool = false,
) -> Array[CallbackDef] raise Refused {
  self.validate_acyclic()
  let n = self.callbacks.length()
  if n == 0 {
    return []
  }
  let trig = trigger.key()
  let producers : Map[String, Array[Int32]] = Map([])
  let consumers : Map[String, Array[Int32]] = Map([])
  for i = 0; i < n; i = i + 1 {
    let cb = self.callbacks[i]
    for outp in cb.outputs {
      let ok = outp.key()
      match producers.get(ok) {
        Some(xs) => xs.push(i)
        None => producers[ok] = [i]
      }
    }
    for inp in cb.inputs {
      let ik = inp.key()
      match consumers.get(ik) {
        Some(xs) => xs.push(i)
        None => consumers[ik] = [i]
      }
    }
  }
  // Reachable callbacks from trigger property
  let reach : Array[Bool] = Array::make(n, false)
  let seed : Array[Int32] = consumers.get(trig).unwrap_or([])
  let bfs : Array[Int32] = []
  for ci in seed {
    if !reach[ci] {
      reach[ci] = true
      bfs.push(ci)
    }
  }
  let mut head = 0
  while head < bfs.length() {
    let ci = bfs[head]
    head = head + 1
    for outp in self.callbacks[ci].outputs {
      for nxt in consumers.get(outp.key()).unwrap_or([]) {
        if !reach[nxt] {
          reach[nxt] = true
          bfs.push(nxt)
        }
      }
    }
  }
  if bfs.is_empty() {
    return []
  }
  // Bipartite callback-to-callback edges and indegrees within reachable set
  let adj : Array[Array[Int32]] = Array::makei(n, fn(_) { [] })
  let indeg : Array[Int32] = Array::make(n, 0)
  for ci in bfs {
    for inp in self.callbacks[ci].inputs {
      for pi in producers.get(inp.key()).unwrap_or([]) {
        if reach[pi] && pi != ci {
          adj[pi].push(ci)
          indeg[ci] = indeg[ci] + 1
        }
      }
    }
  }
  let queue : Array[Int32] = []
  for ci in bfs {
    if indeg[ci] == 0 {
      queue.push(ci)
    }
  }
  let plan : Array[CallbackDef] = []
  let mut qh = 0
  while qh < queue.length() {
    let ci = queue[qh]
    qh = qh + 1
    let cb = self.callbacks[ci]
    if !(is_initial && cb.prevent_initial_call) {
      plan.push(cb)
    }
    for nxt in adj[ci] {
      let d = indeg[nxt] - 1
      indeg[nxt] = d
      if d == 0 {
        queue.push(nxt)
      }
    }
  }
  plan
}
