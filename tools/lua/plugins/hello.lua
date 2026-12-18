-- LarpX Next example Lua plugin.
-- Plugins live in data/plugins/*.lua and are executed by the Rust Lua host (mlua).
local function run()
  return {
    message = "Hello from a Lua plugin!",
    language = "Lua 5.4",
    version = larpx_version or "unknown",
    math = 2 + 2,
    features = { "plugins", "hot reload", "no recompile" }
  }
end

return run()
