///|
/// Operational quotas and rate-limiting defaults for a `DashApp` runtime.
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct Limits {
  max_depth : Int32
  max_callbacks : Int32
  max_patch_bytes : Int32
  max_sessions : Int32
}

///|
/// Safe default runtime limits.
pub fn Limits::default() -> Limits {
  {
    max_depth: 64,
    max_callbacks: 512,
    max_patch_bytes: 1_048_576,
    max_sessions: 1024,
  }
}

///|
/// Layered configuration for a dashboard instance (`preset < config < override`).
#derive(Eq, @debug.Debug, @json.ToJson, @json.FromJson)
pub(all) struct DashConfig {
  limits : Limits
  debounce_ms : Int32
  throttle_ms : Int32
  strict_duplicate_outputs : Bool
}

///|
/// Construct default dashboard configuration.
pub fn DashConfig::default() -> DashConfig {
  {
    limits: Limits::default(),
    debounce_ms: 0,
    throttle_ms: 0,
    strict_duplicate_outputs: true,
  }
}

///|
/// Merge a base configuration with optional flat overrides.
pub fn DashConfig::with_limits(
  self : DashConfig,
  limits : Limits,
) -> DashConfig {
  {
    limits,
    debounce_ms: self.debounce_ms,
    throttle_ms: self.throttle_ms,
    strict_duplicate_outputs: self.strict_duplicate_outputs,
  }
}

///|
/// Validate callback count against configured quota.
pub fn Limits::check_callbacks(
  self : Limits,
  count : Int32,
) -> Unit raise Refused {
  if count > self.max_callbacks {
    raise Refused::LimitExceeded(
      "callback count \{count} exceeds limit \{self.max_callbacks}",
    )
  }
}

///|
/// Validate DAG propagation depth against configured quota.
pub fn Limits::check_depth(self : Limits, depth : Int32) -> Unit raise Refused {
  if depth > self.max_depth {
    raise Refused::LimitExceeded(
      "callback depth \{depth} exceeds limit \{self.max_depth}",
    )
  }
}

///|
/// Validate serialized patch payload size in bytes against configured quota.
pub fn Limits::check_patch_bytes(
  self : Limits,
  bytes : Int32,
) -> Unit raise Refused {
  if bytes > self.max_patch_bytes {
    raise Refused::LimitExceeded(
      "patch size \{bytes} exceeds limit \{self.max_patch_bytes}",
    )
  }
}

///|
/// Deduct `cost` from `remaining` budget; returns `None` when over budget.
pub fn consume_budget(remaining : Int32, cost : Int32) -> Int32? {
  if remaining < 0 || cost < 0 || cost > remaining {
    None
  } else {
    Some(remaining - cost)
  }
}
