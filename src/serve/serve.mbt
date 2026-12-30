///|
/// Open contract for per-session isolated property storage across requests.
pub(open) trait SessionStore {
  fn get(Self, String, String) -> @json.Json?
  fn set(Self, String, String, @json.Json) -> Unit
  fn clear(Self, String) -> Unit
  fn session_count(Self) -> Int32
}

///|
/// Default in-memory multi-tenant session store isolating properties by session id.
pub struct MemorySessionStore {
  sessions : Map[String, Map[String, @json.Json]]
}

///|
/// Create an empty in-memory session store.
pub fn MemorySessionStore::new() -> MemorySessionStore {
  { sessions: Map([]), }
}

///|
pub impl SessionStore for MemorySessionStore with fn get(
  self,
  session_id : String,
  key : String,
) -> @json.Json? {
  match self.sessions.get(session_id) {
    Some(bucket) => bucket.get(key)
    None => None
  }
}

///|
pub impl SessionStore for MemorySessionStore with fn set(
  self,
  session_id : String,
  key : String,
  value : @json.Json,
) -> Unit {
  match self.sessions.get(session_id) {
    Some(bucket) => bucket[key] = value
    None => {
      let bucket : Map[String, @json.Json] = Map([(key, value)])
      self.sessions[session_id] = bucket
    }
  }
}

///|
pub impl SessionStore for MemorySessionStore with fn clear(
  self,
  session_id : String,
) -> Unit {
  self.sessions.remove(session_id)
}

///|
pub impl SessionStore for MemorySessionStore with fn session_count(self) -> Int32 {
  self.sessions.length()
}

///|
let default_session_id : String = "default"

///|
/// Reactive dashboard application with multi-session isolated state and
/// glitch-free bipartite topological callback dispatch.
pub struct DashApp {
  title : String
  layout : Array[@spec.Node]
  graph : @spec.CallbackGraph
  store : &SessionStore
  config : @spec.DashConfig
}

///|
/// Create a dashboard with optional title, layout, session store and config.
pub fn DashApp::new(
  title~ : String = "moondash",
  layout~ : Array[@spec.Node] = [],
  store~ : &SessionStore = MemorySessionStore::new(),
  config~ : @spec.DashConfig = @spec.DashConfig::default(),
) -> DashApp {
  { title, layout, graph: @spec.CallbackGraph::new(), store, config, }
}

///|
/// Register a callback on the dashboard graph; enforces limits, duplicate
/// output rules and acyclicity.
pub fn DashApp::callback(
  self : DashApp,
  cb : @spec.CallbackDef,
) -> Unit raise @spec.Refused {
  self.config.limits.check_callbacks(self.graph.callbacks.length() + 1)
  self.graph.register(cb)
}

///|
/// Store a property value inside an explicit session namespace.
pub fn DashApp::set_session_prop(
  self : DashApp,
  session_id : String,
  target : @spec.PropRef,
  value : @json.Json,
) -> Unit {
  self.store.set(session_id, target.key(), value)
}

///|
/// Read a property value from an explicit session namespace.
pub fn DashApp::get_session_prop(
  self : DashApp,
  session_id : String,
  target : @spec.PropRef,
) -> @json.Json {
  self.store.get(session_id, target.key()).unwrap_or(@json.Json::null())
}

///|
/// Remove all stored properties for one session.
pub fn DashApp::clear_session(self : DashApp, session_id : String) -> Unit {
  self.store.clear(session_id)
}

///|
/// Store a property value in the default session.
pub fn DashApp::set_prop(
  self : DashApp,
  target : @spec.PropRef,
  value : @json.Json,
) -> Unit {
  self.set_session_prop(default_session_id, target, value)
}

///|
/// Read a property from the default session, returning JSON `null` when unset.
pub fn DashApp::get_prop(self : DashApp, target : @spec.PropRef) -> @json.Json {
  self.get_session_prop(default_session_id, target)
}

///|
/// Dispatch a property change within `session_id` using the glitch-free
/// bipartite Kahn callback plan. Diamond joins execute exactly once after
/// all reachable upstream callbacks have applied their patches.
pub fn DashApp::dispatch_session(
  self : DashApp,
  session_id : String,
  trigger : @spec.PropRef,
  value : @json.Json,
  is_initial~ : Bool = false,
  coalesce~ : Bool = false,
) -> Array[@spec.DeltaPatch] raise @spec.Refused {
  self.set_session_prop(session_id, trigger, value)
  let plan = self.graph.plan_callbacks(trigger, is_initial~)
  let patches : Array[@spec.DeltaPatch] = []
  for cb in plan {
    let in_vals : Array[@json.Json] = []
    for inp in cb.inputs {
      in_vals.push(self.get_session_prop(session_id, inp))
    }
    let st_vals : Array[@json.Json] = []
    for st in cb.states {
      st_vals.push(self.get_session_prop(session_id, st))
    }
    let emitted = (cb.handler)(in_vals, st_vals)
    for p in emitted {
      match p {
        SetProp(target~, value~) => {
          self.set_session_prop(session_id, target, value)
          patches.push(p)
        }
        ReplaceNode(..) | NoUpdate => patches.push(p)
      }
    }
  }
  if coalesce {
    @spec.coalesce_patches(patches)
  } else {
    patches
  }
}

///|
/// Dispatch a property change in the default session.
pub fn DashApp::dispatch_update(
  self : DashApp,
  trigger : @spec.PropRef,
  value : @json.Json,
) -> Array[@spec.DeltaPatch] raise @spec.Refused {
  self.dispatch_session(default_session_id, trigger, value)
}

///|
/// Expose the dashboard as a `moonapi` application with four routes:
/// `GET /`, `GET /_dash-layout`, `GET /_dash-dependencies`, and
/// `POST /_dash-update-component` (session-aware dispatch).
pub fn DashApp::to_api(self : DashApp) -> @moonapi.App {
  let app = @moonapi.App::new()
  app.get("/", fn(_ctx) {
    let html = self.render_shell() catch {
      e => return @moonapi.text(500, Show::to_string(e))
    }
    @moonapi.html(200, html)
  })
  app.get("/_dash-layout", fn(_ctx) {
    @moonapi.json(200, @json.ToJson::to_json(self.layout))
  })
  app.get("/_dash-dependencies", fn(_ctx) {
    let deps : Array[@json.Json] = []
    for cb in self.graph.callbacks {
      deps.push(
        @json.Json::object(
          Map([
            ("id", @json.Json::string(cb.id)),
            ("inputs", @json.ToJson::to_json(cb.inputs)),
            ("outputs", @json.ToJson::to_json(cb.outputs)),
            ("allow_duplicate", @json.Json::boolean(cb.allow_duplicate)),
            (
              "prevent_initial_call",
              @json.Json::boolean(cb.prevent_initial_call),
            ),
          ]),
        ),
      )
    }
    @moonapi.json(200, @json.Json::array(deps))
  })
  app.post("/_dash-update-component", fn(ctx) {
    let body_str = @moonjson.loads(
      ctx.request.body.to_unchecked_string(),
      flavor=@moonjson.strict,
    ) catch {
      _ => return @moonapi.text(400, "invalid json")
    }
    guard body_str is Object(m) else {
      return @moonapi.text(400, "expected object")
    }
    let cid = match m.get("component_id") {
      Some(String(s)) => s
      _ => return @moonapi.text(400, "missing component_id")
    }
    let prop = match m.get("prop") {
      Some(String(s)) => s
      _ => return @moonapi.text(400, "missing prop")
    }
    let sid = match m.get("session_id") {
      Some(String(s)) if !s.is_empty() => s
      _ => default_session_id
    }
    let val = m.get("value").unwrap_or(@json.Json::null())
    let patches = self.dispatch_session(sid, @spec.input(cid, prop), val) catch {
      e => return @moonapi.text(400, Show::to_string(e))
    }
    @moonapi.json(200, @json.ToJson::to_json(patches))
  })
  app
}

///|
/// Adapt the dashboard's `moonapi` routes to an ASGI application for `moonasgi`.
pub fn DashApp::to_asgi(
  self : DashApp,
) -> async (
  @asgi_spec.Scope,
  async () -> @asgi_spec.Event,
  async (@asgi_spec.Event) -> Unit,
) -> Unit {
  self.to_api().to_asgi()
}
