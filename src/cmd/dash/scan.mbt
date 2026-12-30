///|
/// Parsed `#dash.callback` binding extracted from an annotated MoonBit
/// function at compile time via `moonast`.
#derive(Eq, @debug.Debug)
pub(all) struct CallbackBinding {
  id : String
  func_name : String
  inputs : Array[(String, String)]
  outputs : Array[(String, String)]
  states : Array[(String, String)]
  allow_duplicate : Bool
  prevent_initial_call : Bool
}

///|
fn parse_prop_list(raw : String) -> Result[Array[(String, String)], String] {
  let out : Array[(String, String)] = []
  let trimmed = raw.trim()
  if trimmed.is_empty() {
    return Ok(out)
  }
  for part in trimmed.split(",") {
    let item = part.trim()
    if item.is_empty() {
      continue
    }
    match item.find(".") {
      Some(idx) => {
        let comp = item[:idx].trim().to_owned()
        let prop = item[idx + 1:].trim().to_owned()
        if comp.is_empty() || prop.is_empty() {
          return Err("invalid prop ref '\{item}': expected 'component.prop'")
        }
        out.push((comp, prop))
      }
      None =>
        return Err("invalid prop ref '\{item}': expected 'component.prop'")
    }
  }
  Ok(out)
}

///|
/// Parse all `#dash.callback(...)` annotated functions from a MoonBit source
/// string using `moonast`.
pub fn compile_callbacks(
  file_name : String,
  source : String,
) -> Result[Array[CallbackBinding], String] {
  let decls = @gen.read(file_name, source) catch {
    e => return Err(Show::to_string(e))
  }
  let spec = @attr.Spec::new("dash.callback")
    .optional("id", @attr.Kind::Str)
    .required("inputs", @attr.Kind::Str)
    .required("outputs", @attr.Kind::Str)
    .optional("states", @attr.Kind::Str)
    .optional("allow_duplicate", @attr.Kind::Bool)
    .optional("prevent_initial_call", @attr.Kind::Bool)
  let bindings : Array[CallbackBinding] = []
  for decl in decls {
    guard decl is @gen.Decl::Func(name~, attrs~, ..) else { continue }
    let hits = @attr.all(attrs, "dash.callback")
    for a in hits {
      let args = spec.bind(a, file=file_name) catch {
        e => return Err(Show::to_string(e))
      }
      let cb_id = args.str("id").unwrap_or(name)
      let in_raw = args.str("inputs").unwrap_or("")
      let out_raw = args.str("outputs").unwrap_or("")
      let st_raw = args.str("states").unwrap_or("")
      let allow_duplicate = args.bool("allow_duplicate").unwrap_or(false)
      let prevent_initial_call = args
        .bool("prevent_initial_call")
        .unwrap_or(false)
      let inputs = match parse_prop_list(in_raw) {
        Ok(xs) => xs
        Err(msg) => return Err(msg)
      }
      let outputs = match parse_prop_list(out_raw) {
        Ok(xs) => xs
        Err(msg) => return Err(msg)
      }
      let states = match parse_prop_list(st_raw) {
        Ok(xs) => xs
        Err(msg) => return Err(msg)
      }
      if inputs.is_empty() || outputs.is_empty() {
        return Err(
          "#dash.callback on '\{name}' requires non-empty inputs and outputs",
        )
      }
      bindings.push({
        id: cb_id,
        func_name: name,
        inputs,
        outputs,
        states,
        allow_duplicate,
        prevent_initial_call,
      })
    }
  }
  Ok(bindings)
}
