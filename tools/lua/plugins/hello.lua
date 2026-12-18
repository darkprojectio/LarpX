-- LarpX Next example Lua plugin.
-- Plugins live in data/plugins/*.lua and are executed by the Rust Lua host (mlua).
local function split(text, separator)
  local parts = {}
  for piece in string.gmatch(text, "([^" .. separator .. "]+)") do
    table.insert(parts, piece)
  end
  return parts
end

local function join(values, separator)
  local out = {}
  for _, value in ipairs(values) do
    table.insert(out, tostring(value))
  end
  return table.concat(out, separator)
end

local function map(values, fn)
  local out = {}
  for index, value in ipairs(values) do
    out[index] = fn(value, index)
  end
  return out
end

local function filter(values, predicate)
  local out = {}
  for _, value in ipairs(values) do
    if predicate(value) then
      table.insert(out, value)
    end
  end
  return out
end

local function keys(table_value)
  local out = {}
  for key, _ in pairs(table_value) do
    table.insert(out, key)
  end
  table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
  return out
end

local function format_bytes(bytes)
  local units = { "B", "KB", "MB", "GB", "TB" }
  local value = tonumber(bytes) or 0
  local index = 1
  while value >= 1024 and index < #units do
    value = value / 1024
    index = index + 1
  end
  return string.format("%.2f %s", value, units[index])
end

local function describe()
  local host = "unknown"
  local platform = "unknown"
  if type(larpx_environment) == "table" then
    host = larpx_environment.host or host
    platform = larpx_environment.os or platform
  end
  return {
    runtime = "Lua 5.4",
    version = larpx_version or "unknown",
    host = host,
    platform = platform,
  }
end

local function run()
  local numbers = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
  local even = filter(numbers, function(value) return value % 2 == 0 end)
  local squares = map(even, function(value) return value * value end)
  local words = split("LarpX Next: Lua plugin host", " ")
  local summary = join(words, " | ")
  local env = describe()
  local meta = { author = "sunsetcomp", project = "LarpX Next", year = 2026 }
  return {
    message = "Hello from a Lua plugin!",
    language = "Lua 5.4",
    version = larpx_version or "unknown",
    runtime = env.runtime,
    host = env.host,
    platform = env.platform,
    math = 2 + 2,
    even = even,
    squares = squares,
    summary = summary,
    sample_size = format_bytes(1048576),
    meta_keys = keys(meta),
    features = { "plugins", "hot reload", "no recompile", "table to json" },
    nested = meta,
  }
end

return run()
