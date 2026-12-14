---
name: moondash
description: Declarative reactive callback dashboard framework for MoonBit over moonapi, moonplot, moondata, moonegui, and moonpane.
---

# moondash

Use `moonbitstack/moondash` to build reactive data-science dashboards without hand-writing JavaScript.

```mbt
test "skill dash" {
  let app = @moondash.DashApp::new(title="Skill")
  app.callback(
    @moondash.CallbackDef::new(
      "cb",
      [@moondash.input("a", "v")],
      [@moondash.output("b", "v")],
      fn(ins, _) {
        [
          @moondash.DeltaPatch::SetProp(
            target=@moondash.output("b", "v"),
            value=ins[0],
          ),
        ]
      },
    ),
  )
  let patches = app.dispatch_update(@moondash.input("a", "v"), Json::string("ok"))
  assert_eq(patches.length(), 1)
}
```
