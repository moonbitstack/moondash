///|
let shell_html : String =
  #|<!doctype html>
  #|<html lang="en" data-theme="system">
  #|<head>
  #|  <meta charset="utf-8">
  #|  <meta name="viewport" content="width=device-width,initial-scale=1">
  #|  <title>{{ title }}</title>
  #|  <style>
  #|    *,*::before,*::after{box-sizing:border-box}
  #|    body{margin:0;user-select:none;font-variant-ligatures:no-contextual}
  #|    pre,code,input,textarea{user-select:text}
  #|    #moondash-root{max-width:100vw;overflow-x:hidden;min-width:0}
  #|    ::-webkit-scrollbar{width:8px;height:8px}
  #|    ::-webkit-scrollbar-thumb{border-radius:4px;background:rgba(120,130,150,.35)}
  #|    @supports not selector(::-webkit-scrollbar){*{scrollbar-width:thin}}
  #|  </style>
  #|</head>
  #|<body>
  #|  <div id="moondash-root" data-layout="{{ layout_json }}"></div>
  #|</body>
  #|</html>
  #|

///|
/// Render the dashboard HTML shell with the title and layout JSON interpolated
/// through `moonpug`. Raises `Refused::InvalidSchema` if rendering fails.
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
