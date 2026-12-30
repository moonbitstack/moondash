///|
/// Deterministic component ID for Dash-style pattern-matching callbacks
/// (`{kind}:{index}`).
pub fn pattern_id(kind : String, index : Int32) -> String {
  "\{kind}:\{index}"
}

///|
/// Return `true` when `id` matches the wildcard pattern family `kind`.
pub fn matches_pattern(id : String, kind : String) -> Bool {
  id.has_prefix(kind + ":")
}

///|
/// Wildcard selector semantics matching Plotly Dash pattern-matching callbacks.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) enum Wildcard {
  All
  Match
  AllSmaller
}

///|
/// Structured composite component identifier for dynamic card/row callbacks.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct CompositeId {
  kind : String
  index : Int32
  group : String
}

///|
/// Construct a `CompositeId`.
pub fn CompositeId::new(
  kind : String,
  index : Int32,
  group~ : String = "",
) -> CompositeId {
  { kind, index, group, }
}

///|
/// Canonical serialized key for a `CompositeId`.
pub fn CompositeId::key(self : CompositeId) -> String {
  if self.group.is_empty() {
    "\{self.kind}:\{self.index}"
  } else {
    "\{self.kind}:\{self.group}:\{self.index}"
  }
}

///|
/// Return `true` if `candidate` matches `selector` relative to `trigger` under
/// `wildcard` (`All`, `Match`, or `AllSmaller`).
pub fn matches_wildcard(
  candidate : CompositeId,
  trigger : CompositeId,
  wildcard : Wildcard,
) -> Bool {
  if candidate.kind != trigger.kind || candidate.group != trigger.group {
    return false
  }
  match wildcard {
    All => true
    Match => candidate.index == trigger.index
    AllSmaller => candidate.index < trigger.index
  }
}

///|
/// Resolve all composite IDs in `candidates` selected by `wildcard` relative
/// to `trigger`, preserving candidate order.
pub fn resolve_matching_ids(
  candidates : ArrayView[CompositeId],
  trigger : CompositeId,
  wildcard : Wildcard,
) -> Array[CompositeId] {
  let out : Array[CompositeId] = []
  for c in candidates {
    if matches_wildcard(c, trigger, wildcard) {
      out.push(c)
    }
  }
  out
}
