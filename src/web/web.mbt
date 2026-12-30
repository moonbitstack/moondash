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

///|
/// Browser-side interactive dashboard runtime executing a glitch-free
/// `CallbackGraph` and local property store without a backend server.
pub struct WasmDashRuntime {
  title : String
  layout : Array[@spec.Node]
  graph : @spec.CallbackGraph
  props : Map[String, @json.Json]
  width : Double
  height : Double
}

///|
/// Create a zero-backend browser runtime for the given layout and viewport.
pub fn WasmDashRuntime::new(
  title~ : String = "moondash",
  layout~ : Array[@spec.Node] = [],
  width~ : Double = 960.0,
  height~ : Double = 640.0,
) -> WasmDashRuntime {
  {
    title,
    layout,
    graph: @spec.CallbackGraph::new(),
    props: Map([]),
    width,
    height,
  }
}

///|
/// Register a callback in the local graph, enforcing duplicate-output rules and
/// acyclicity.
pub fn WasmDashRuntime::callback(
  self : WasmDashRuntime,
  cb : @spec.CallbackDef,
) -> Unit raise @spec.Refused {
  self.graph.register(cb)
}

///|
/// Store a property value in the runtime's local state map.
pub fn WasmDashRuntime::set_prop(
  self : WasmDashRuntime,
  target : @spec.PropRef,
  value : @json.Json,
) -> Unit {
  self.props[target.key()] = value
}

///|
/// Read a property value from local state, returning JSON `null` when unset.
pub fn WasmDashRuntime::get_prop(
  self : WasmDashRuntime,
  target : @spec.PropRef,
) -> @json.Json {
  self.props.get(target.key()).unwrap_or(@json.Json::null())
}

///|
/// Dispatch a property change locally using the glitch-free bipartite Kahn
/// plan. Diamond joins execute once after all reachable upstream callbacks.
pub fn WasmDashRuntime::dispatch(
  self : WasmDashRuntime,
  trigger : @spec.PropRef,
  value : @json.Json,
  is_initial~ : Bool = false,
  coalesce~ : Bool = true,
) -> Array[@spec.DeltaPatch] raise @spec.Refused {
  self.set_prop(trigger, value)
  let plan = self.graph.plan_callbacks(trigger, is_initial~)
  let patches : Array[@spec.DeltaPatch] = []
  for cb in plan {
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
  if coalesce {
    @spec.coalesce_patches(patches)
  } else {
    patches
  }
}

///|
/// Render the current layout onto `moonpane` HTML and Canvas backends.
pub fn WasmDashRuntime::mount(
  self : WasmDashRuntime,
) -> (String, Array[@pane_surf.CanvasOp]) raise {
  mount_dashboard(
    self.layout,
    title=self.title,
    width=self.width,
    height=self.height,
  )
}

///|
let hash_prefix : String = "#state="

///|
fn encode_hex_nibble(n : Int32) -> Char {
  let digits = "0123456789ABCDEF"
  match digits.get_char(n) {
    Some(c) => c
    None => '0'
  }
}

///|
fn hex_val(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - '0'.to_int()
  } else if c >= 'A' && c <= 'F' {
    c.to_int() - 'A'.to_int() + 10
  } else if c >= 'a' && c <= 'f' {
    c.to_int() - 'a'.to_int() + 10
  } else {
    -1
  }
}

///|
fn percent_encode(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.' ||
      c == '~'
    if ok {
      buf.write_char(c)
    } else {
      let code = c.to_int()
      if code < 0x80 {
        buf.write_char('%')
        buf.write_char(encode_hex_nibble((code >> 4) & 0xF))
        buf.write_char(encode_hex_nibble(code & 0xF))
      } else if code < 0x800 {
        let b1 = 0xC0 | (code >> 6)
        let b2 = 0x80 | (code & 0x3F)
        for b in [b1, b2] {
          buf.write_char('%')
          buf.write_char(encode_hex_nibble((b >> 4) & 0xF))
          buf.write_char(encode_hex_nibble(b & 0xF))
        }
      } else if code < 0x10000 {
        let b1 = 0xE0 | (code >> 12)
        let b2 = 0x80 | ((code >> 6) & 0x3F)
        let b3 = 0x80 | (code & 0x3F)
        for b in [b1, b2, b3] {
          buf.write_char('%')
          buf.write_char(encode_hex_nibble((b >> 4) & 0xF))
          buf.write_char(encode_hex_nibble(b & 0xF))
        }
      } else {
        let b1 = 0xF0 | (code >> 18)
        let b2 = 0x80 | ((code >> 12) & 0x3F)
        let b3 = 0x80 | ((code >> 6) & 0x3F)
        let b4 = 0x80 | (code & 0x3F)
        for b in [b1, b2, b3, b4] {
          buf.write_char('%')
          buf.write_char(encode_hex_nibble((b >> 4) & 0xF))
          buf.write_char(encode_hex_nibble(b & 0xF))
        }
      }
    }
  }
  buf.to_string()
}

///|
fn percent_decode(s : String) -> String raise @spec.Refused {
  let bytes : Array[Byte] = []
  let chars = s.to_array()
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == '%' {
      if i + 2 >= chars.length() {
        raise @spec.Refused::InvalidSchema("truncated percent escape")
      }
      let hi = hex_val(chars[i + 1])
      let lo = hex_val(chars[i + 2])
      if hi < 0 || lo < 0 {
        raise @spec.Refused::InvalidSchema("invalid percent escape")
      }
      bytes.push(((hi << 4) | lo).to_byte())
      i = i + 3
    } else {
      bytes.push(c.to_int().to_byte())
      i = i + 1
    }
  }
  let buf = StringBuilder()
  let mut j = 0
  while j < bytes.length() {
    let b0 = bytes[j].to_int()
    if b0 < 0x80 {
      buf.write_char(b0.unsafe_to_char())
      j = j + 1
    } else if (b0 & 0xE0) == 0xC0 && j + 1 < bytes.length() {
      let b1 = bytes[j + 1].to_int()
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      j = j + 2
    } else if (b0 & 0xF0) == 0xE0 && j + 2 < bytes.length() {
      let b1 = bytes[j + 1].to_int()
      let b2 = bytes[j + 2].to_int()
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      j = j + 3
    } else if (b0 & 0xF8) == 0xF0 && j + 3 < bytes.length() {
      let b1 = bytes[j + 1].to_int()
      let b2 = bytes[j + 2].to_int()
      let b3 = bytes[j + 3].to_int()
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      buf.write_char(cp.unsafe_to_char())
      j = j + 4
    } else {
      raise @spec.Refused::InvalidSchema("invalid utf-8 in hash state")
    }
  }
  buf.to_string()
}

///|
/// Serialize the runtime's local state map into a shareable URL hash fragment
/// formatted as `#state=<percent-encoded JSON>`.
pub fn WasmDashRuntime::encode_hash_state(self : WasmDashRuntime) -> String {
  let obj = @json.Json::object(self.props)
  let raw = @moonjson.dumps(obj)
  "\{hash_prefix}\{percent_encode(raw)}"
}

///|
/// Restore property values from a `#state=<encoded JSON>` URL hash fragment.
/// Returns the number of restored property entries.
pub fn WasmDashRuntime::restore_hash_state(
  self : WasmDashRuntime,
  fragment : String,
) -> Int32 raise @spec.Refused {
  let payload = match fragment.strip_prefix(hash_prefix) {
    Some(rest) => rest.to_owned()
    None =>
      raise @spec.Refused::InvalidSchema("hash state must start with #state=")
  }
  let decoded = percent_decode(payload)
  let parsed = @moonjson.loads(decoded, flavor=@moonjson.strict) catch {
    _ => raise @spec.Refused::InvalidSchema("invalid json in hash state")
  }
  guard parsed is Object(m) else {
    raise @spec.Refused::InvalidSchema("hash state must be a JSON object")
  }
  let mut count = 0
  for k, v in m {
    self.props[k] = v
    count = count + 1
  }
  count
}

///|
fn escape_html_attr(s : String) -> String {
  let buf = StringBuilder()
  for c in s {
    match c {
      '&' => buf.write_string("&amp;")
      '"' => buf.write_string("&quot;")
      '<' => buf.write_string("&lt;")
      '>' => buf.write_string("&gt;")
      _ => buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Render a self-contained offline static HTML page containing the mounted
/// dashboard fragment, serialized layout, and initial state snapshot.
pub fn WasmDashRuntime::export_static_html(
  self : WasmDashRuntime,
) -> String raise {
  let (fragment, _ops) = self.mount()
  let layout_json = escape_html_attr(
    @moonjson.dumps(@json.ToJson::to_json(self.layout)),
  )
  let state_json = escape_html_attr(
    @moonjson.dumps(@json.Json::object(self.props)),
  )
  let safe_title = escape_html_attr(self.title)
  let sb = StringBuilder()
  sb.write_string("<!doctype html>\n<html lang=\"en\" data-theme=\"system\">\n")
  sb.write_string(
    "<head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">",
  )
  sb.write_string("<title>\{safe_title}</title>")
  sb.write_string(
    "<style>*,*::before,*::after{box-sizing:border-box}body{margin:0;user-select:none;font-variant-ligatures:no-contextual}pre,code,input,textarea{user-select:text}#moondash-root{max-width:100vw;overflow-x:hidden;min-width:0}</style>",
  )
  sb.write_string("</head>\n<body>\n")
  sb.write_string(
    "<div id=\"moondash-root\" data-runtime=\"wasm\" data-layout=\"\{layout_json}\" data-state=\"\{state_json}\">",
  )
  sb.write_string(fragment)
  sb.write_string("</div>\n</body>\n</html>\n")
  sb.to_string()
}
