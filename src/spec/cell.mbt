///|
/// Marimo-style fine-grained reactive source cell holding a typed value.
pub struct Cell[T] {
  id : String
  mut value : T
  mut version : Int32
  observers : Array[() -> Unit]
}

///|
/// Construct a reactive source `Cell[T]`.
pub fn[T] Cell::new(id : String, initial : T) -> Cell[T] {
  { id, value: initial, version: 0, observers: [], }
}

///|
/// Read the current cell value.
pub fn[T] Cell::get(self : Cell[T]) -> T {
  self.value
}

///|
/// Update the cell value, advance its version, and mark downstream derived
/// cells stale without redundant recomputation of untouched branches.
pub fn[T] Cell::set(self : Cell[T], next : T) -> Unit {
  self.value = next
  self.version = self.version + 1
  for notify in self.observers {
    notify()
  }
}

///|
fn[T] Cell::subscribe(self : Cell[T], notify : () -> Unit) -> Unit {
  self.observers.push(notify)
}

///|
/// Lazy memoized derived cell that recomputes only when an upstream `Cell`
/// changes, tracking its exact evaluation count for testing and diagnostics.
pub struct Derived[T] {
  id : String
  mut dirty : Bool
  mut cached : T?
  mut evals : Int32
  compute : () -> T
}

///|
/// Create a derived cell depending on one upstream `Cell[A]`.
pub fn[A, T] Derived::of(
  id : String,
  src : Cell[A],
  f : (A) -> T,
) -> Derived[T] {
  let d : Derived[T] = {
    id,
    dirty: true,
    cached: None,
    evals: 0,
    compute: fn() { f(src.get()) },
  }
  src.subscribe(fn() { d.dirty = true })
  d
}

///|
/// Create a derived cell depending on two upstream cells `(Cell[A], Cell[B])`.
pub fn[A, B, T] Derived::of2(
  id : String,
  left : Cell[A],
  right : Cell[B],
  f : (A, B) -> T,
) -> Derived[T] {
  let d : Derived[T] = {
    id,
    dirty: true,
    cached: None,
    evals: 0,
    compute: fn() { f(left.get(), right.get()) },
  }
  left.subscribe(fn() { d.dirty = true })
  right.subscribe(fn() { d.dirty = true })
  d
}

///|
/// Read the derived value, recomputing at most once while dirty.
pub fn[T] Derived::get(self : Derived[T]) -> T {
  if self.dirty {
    let v = (self.compute)()
    self.cached = Some(v)
    self.dirty = false
    self.evals = self.evals + 1
    v
  } else {
    match self.cached {
      Some(v) => v
      None => {
        let v = (self.compute)()
        self.cached = Some(v)
        self.evals = self.evals + 1
        v
      }
    }
  }
}

///|
/// Return the number of times this derived cell has evaluated its body.
pub fn[T] Derived::eval_count(self : Derived[T]) -> Int32 {
  self.evals
}

///|
/// Return whether upstream changes have invalidated the cached value.
pub fn[T] Derived::is_dirty(self : Derived[T]) -> Bool {
  self.dirty
}
