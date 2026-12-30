///|
fn json_to_label(v : @json.Json) -> String {
  match v {
    String(s) => s
    Number(n, ..) => n.to_string()
    True => "true"
    False => "false"
    Null => ""
    _ => @moonjson.dumps(v)
  }
}

///|
/// Validate a single `@moonmodel.Field` value against its bounds and options.
pub fn validate_field(field : @moonmodel.Field, value : @json.Json) -> String? {
  if !field.check.options.is_empty() {
    let mut found = false
    for opt in field.check.options {
      if opt == value {
        found = true
        break
      }
    }
    if !found {
      return Some("field '\{field.name}' must be one of the allowed options")
    }
  }
  match value {
    Number(n, ..) => {
      match field.check.least {
        Some(lo) =>
          if n < lo {
            return Some("field '\{field.name}' must be >= \{lo}")
          }
        None => ()
      }
      match field.check.most {
        Some(hi) =>
          if n > hi {
            return Some("field '\{field.name}' must be <= \{hi}")
          }
        None => ()
      }
    }
    _ => ()
  }
  None
}

///|
/// Synthesize a declarative parameter sidebar (`Container`) from a
/// `@moonmodel.Model`: option lists render as `Dropdown`, bounded numerics as
/// `Slider`, booleans as `Custom(kind="switch")`, and others as `InputBox`.
pub fn model_form(id_prefix : String, model : @moonmodel.Model) -> @spec.Node {
  let children : Array[@spec.Node] = []
  for f in model.fields {
    let cid = "\{id_prefix}-\{f.name}"
    if !f.check.options.is_empty() {
      let opts = f.check.options.map(json_to_label)
      let def_val = match f.default {
        Some(v) => json_to_label(v)
        None => opts[0]
      }
      children.push(
        @spec.Node::Dropdown(id=cid, label=f.name, options=opts, value=def_val),
      )
    } else {
      match (f.kind, f.check.least, f.check.most) {
        (@moonmodel.Type::Bool, _, _) => {
          let def_bool = match f.default {
            Some(True) => true
            _ => false
          }
          children.push(
            @spec.Node::Custom(id=cid, kind="switch", props={
              "label": @json.Json::string(f.name),
              "value": @json.Json::boolean(def_bool),
            }),
          )
        }
        (@moonmodel.Type::Real | @moonmodel.Type::Int, Some(lo), Some(hi)) => {
          let def_num = match f.default {
            Some(Number(n, ..)) => n
            _ => lo
          }
          let clamped = if def_num < lo {
            lo
          } else if def_num > hi {
            hi
          } else {
            def_num
          }
          children.push(
            @spec.Node::Slider(
              id=cid,
              label=f.name,
              min=lo,
              max=hi,
              value=clamped,
            ),
          )
        }
        _ => {
          let def_str = match f.default {
            Some(v) => json_to_label(v)
            None => ""
          }
          children.push(
            @spec.Node::InputBox(id=cid, label=f.name, value=def_str),
          )
        }
      }
    }
  }
  @spec.Node::Container(id=id_prefix, children~)
}
