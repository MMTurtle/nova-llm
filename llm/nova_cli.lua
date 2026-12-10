-- Nova in a terminal (Linux/macOS): runs a pack in LuaJIT with ti_stub.lua and chats over stdin/stdout.
-- Usage (from the main folder): luajit llm/nova_cli.lua [pack]   (or sh nova.sh [pack])
--   pack: nova_llm (default), nova_llm_lite, nova_llm_max, or a joke version such as nova_cat.
-- A blank line or "quit" exits.
local D = (arg[0]:match("^(.*)[/\\]") or ".")
local R = D .. "/.."
local function slurp(p) local f = io.open(p, "rb") if not f then return nil end local s = f:read("*a") f:close() return s end
local name = (arg[1] or "nova_llm"):gsub("%.lua$", "")
local src = slurp(R .. "/" .. name .. ".lua") or slurp(R .. "/jokes/" .. name .. ".lua") or slurp(name .. ".lua")
if not src then io.stderr:write("Nova: no pack named " .. name .. "\n") os.exit(1) end
__print = function(s) io.write(s, "\n") io.flush() end
dofile(D .. "/ti_stub.lua")
math.evalStr = nil   -- no calculator CAS on a PC: Nova uses its own math engine
-- expose the chat history (the same hook run_lua_tests.sh appends)
local chunk = assert(loadstring(src .. "\n__NOVA = { history = function() return history end }\n", "=" .. name))
chunk()
local N = __NOVA
local function settle() PUMP(2000000) end
local function flush(from)
  local h = N.history()
  for i = from, #h do if h[i].who ~= "you" then print("Nova: " .. h[i].text) end end
end
on.construction()
settle()
flush(1)
while true do
  io.write("> ") io.flush()
  local line = io.read("*l")
  if not line then break end
  line = line:gsub("^%s+", ""):gsub("%s+$", "")
  if line == "" or line:lower() == "quit" then break end
  local h0 = #N.history()
  TYPE(line)
  settle()
  local h = N.history()
  -- history is capped at 40 entries; find the question we just asked and print what follows
  local from = math.min(h0 + 1, #h)
  for i = #h, 1, -1 do if h[i].who ~= "bot" and h[i].text == line then from = i + 1 break end end
  flush(from)
end
