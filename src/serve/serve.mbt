///|
/// A reactive dashboard application: a title, a declarative layout, a callback
/// graph, and the property store shared by dispatch, template rendering and
/// HTTP endpoints.
pub struct DashApp {
  title : String
  layout : Array[@spec.Node]
  graph : @spec.CallbackGraph
  props : Map[String, @json.Json]
}

///|
/// Create a dashboard with a title (default `"moondash"`) and declarative layout.
pub fn DashApp::new(
  title~ : String = "moondash",
  layout~ : Array[@spec.Node] = [],
) -> DashApp {
  { title, layout, graph: @spec.CallbackGraph::new(), props: Map([]), }
}

///|
/// Register a callback on the dashboard graph; a cycle is refused.
pub fn DashApp::callback(
  self : DashApp,
  cb : @spec.CallbackDef,
) -> Unit raise @spec.Refused {
  self.graph.register(cb)
}

///|
/// Store a property value under `target.key()`.
pub fn DashApp::set_prop(
  self : DashApp,
  target : @spec.PropRef,
  value : @json.Json,
) -> Unit {
  self.props[target.key()] = value
}

///|
/// Read a property from the store, returning JSON `null` when unset.
pub fn DashApp::get_prop(self : DashApp, target : @spec.PropRef) -> @json.Json {
  self.props.get(target.key()).unwrap_or(@json.Json::null())
}

///|
/// Dispatch a property change through the callback DAG in topological order.
/// The trigger is stored first; each reachable callback runs at most once and
/// its `SetProp` patches update the store for downstream callbacks.
pub fn DashApp::dispatch_update(
  self : DashApp,
  trigger : @spec.PropRef,
  value : @json.Json,
) -> Array[@spec.DeltaPatch] raise @spec.Refused {
  self.set_prop(trigger, value)
  let order = self.graph.affected_order(trigger)
  let fired : Map[String, Bool] = Map([])
  let patches : Array[@spec.DeltaPatch] = []
  for key in order {
    for cb in self.graph.callbacks {
      if fired.contains(cb.id) {
        continue
      }
      let mut matches = false
      for inp in cb.inputs {
        if inp.key() == key {
          matches = true
          break
        }
      }
      if !matches {
        continue
      }
      fired[cb.id] = true
      let in_vals : Array[@json.Json] = []
      for inp in cb.inputs {
        in_vals.push(self.get_prop(inp))
      }
      let st_vals : Array[@json.Json] = []
      for st in cb.states {
        st_vals.push(self.get_prop(st))
      }
      let emitted = (cb.handler)(in_vals, st_vals)
      for p in emitted {
        match p {
          SetProp(target~, value~) => {
            self.set_prop(target, value)
            patches.push(p)
          }
          ReplaceNode(..) | NoUpdate => patches.push(p)
        }
      }
    }
  }
  patches
}

///|
let shell_html : String =
  #|<!doctype html>
  #|<html lang="en" data-theme="system">
  #|<head>
  #|  <meta charset="utf-8">
  #|  <meta name="viewport" content="width=device-width,initial-scale=1">
  #|  <title>{{ title }}</title>
  #|</head>
  #|<body>
  #|  <div id="moondash-root" data-layout="{{ layout_json }}"></div>
  #|</body>
  #|</html>
  #|

///|
/// Render the dashboard HTML shell with the title and layout JSON interpolated
/// through the `moonpug` template. Raises `Refused::InvalidSchema` if
/// rendering fails.
pub fn DashApp::render_shell(self : DashApp) -> String raise @spec.Refused {
  let layout_json = @moonjson.dumps(@json.ToJson::to_json(self.layout))
  let ctx = @json.Json::object(
    Map([
      ("title", @json.Json::string(self.title)),
      ("layout_json", @json.Json::string(layout_json)),
    ]),
  )
  @moonpug.render(shell_html, ctx) catch {
    e => raise @spec.Refused::InvalidSchema(Show::to_string(e))
  }
}

///|
/// Expose the dashboard as a `moonapi` application with four routes:
/// `GET /` (HTML shell), `GET /_dash-layout`, `GET /_dash-dependencies` and
/// `POST /_dash-update-component` (strict JSON dispatch returning patches).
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
          ]),
        ),
      )
    }
    @moonapi.json(200, @json.Json::array(deps))
  })
  app.post("/_dash-update-component", fn(ctx) {
    let body_str = @moonjson.loads(
      ctx.request.body.to_unchecked_string(),
      @moonjson.strict,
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
    let val = m.get("value").unwrap_or(@json.Json::null())
    let patches = self.dispatch_update(@spec.input(cid, prop), val) catch {
      e => return @moonapi.text(400, Show::to_string(e))
    }
    @moonapi.json(200, @json.ToJson::to_json(patches))
  })
  app
}

///|
/// Adapt the dashboard's `moonapi` routes to an ASGI application for
/// `moonasgi` servers.
pub fn DashApp::to_asgi(
  self : DashApp,
) -> async (
  @asgi_spec.Scope,
  async () -> @asgi_spec.Event,
  async (@asgi_spec.Event) -> Unit,
) -> Unit {
  self.to_api().to_asgi()
}
