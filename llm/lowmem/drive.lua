-- Runs a pack the way the calculator does (construction, then timer ticks and paints) with only
-- CAPEXTRA KB of Lua memory to spare once the script has loaded, and prints how it ends.
DRAWN = setmetatable({}, { __newindex = function() end })   -- drawing records nothing, so it allocates nothing
DRAWN_AT = DRAWN
collectgarbage("collect")
local base = collectgarbage("count")
local ready = __NOVA.ready
__setcap(base + CAPEXTRA)
__event("construction")
local ticks, where, msg = __run(MAXTICKS or 20000, ready)
io.write(string.format("+%4d KB: ", CAPEXTRA))
if where then
  io.write("FAIL: an error escaped on.", where, " (the calculator would stop the script): ", tostring(msg), "\n")
  os.exit(1)
elseif not ready() then
  io.write("FAIL: still loading after ", ticks, " ticks (stuck on the loading screen)\n")
  os.exit(1)
end
local h = __NOVA.history()
io.write(string.format("ok   %s, %d KB in use: %s\n", __NOVA.brain().name, collectgarbage("count"), h[#h] and h[#h].text:sub(1, 90) or ""))
