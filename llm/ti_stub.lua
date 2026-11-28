-- Stand-ins for the TI-Nspire Lua API, so Nova's script can run on a PC for testing.
-- Only what Nova uses: platform.window, timer, gc drawing calls, toolpalette, math.evalStr.
print = function(...)
  local t = {}
  for i = 1, select("#", ...) do t[#t + 1] = tostring(select(i, ...)) end
  __print(table.concat(t, "\t"))
end

TIMER_ON, INVALID = false, false
local clock0 = os.clock()
timer = {
  start = function(p) assert(type(p) == "number" and p >= 0.01, "bad timer period") TIMER_ON = true end,
  stop = function() TIMER_ON = false end,
  getMilliSecCounter = function() return math.floor((os.clock() - clock0) * 1000) end,
}
platform = {
  apiLevel = "2.0",
  window = {
    width = function() return 318 end,
    height = function() return 212 end,
    invalidate = function() INVALID = true end,
  },
}
toolpalette = { register = function(t) TOOLPALETTE = t end }
on = {}
-- CAS stand-in: the real one returns a result string (or nil plus an error message)
math.evalStr = function(s) EVALS = (EVALS or 0) + 1 return "42" end

DRAWN, DRAWN_AT = {}, {}   -- strings drawn in the last paint, and where
local function num(...) for i = 1, select("#", ...) do assert(type(select(i, ...)) == "number", "gc call needs numbers") end end
GC = {
  setColorRGB = function(self, r, g, b) num(r, g, b) end,
  setFont = function(self, f, s, z) assert(f == "sansserif" or f == "serif") assert(({ r = 1, b = 1, i = 1, bi = 1 })[s]) assert(({ [7] = 1, [9] = 1, [10] = 1, [11] = 1, [12] = 1, [16] = 1, [24] = 1 })[z], "bad font size") end,
  drawString = function(self, s, x, y, v) assert(type(s) == "string", "drawString needs a string") num(x, y) DRAWN[#DRAWN + 1] = s DRAWN_AT[s] = { x = x, y = y } end,
  getStringWidth = function(self, s) assert(type(s) == "string") return 6 * #s end,
  fillRect = function(self, x, y, w, h) num(x, y, w, h) end,
  drawRect = function(self, x, y, w, h) num(x, y, w, h) end,
  drawLine = function(self, a, b, c, d) num(a, b, c, d) end,
  fillPolygon = function(self, t) assert(type(t) == "table" and #t >= 6 and #t % 2 == 0, "bad polygon") for i = 1, #t do num(t[i]) end end,
  getStringHeight = function(self, s) assert(type(s) == "string") return 13 end,
}

-- runs timer ticks and repaints until Nova goes idle; returns the number of ticks (-1 = gave up)
function PUMP(max)
  for i = 1, max do
    if TIMER_ON then on.timer() end
    if INVALID then
      INVALID = false
      DRAWN, DRAWN_AT = {}, {}
      on.paint(GC)
      for _, s in ipairs(DRAWN) do
        if s:find("^Nova error") or s:find("^Error:") then print("  !! screen shows: " .. s) end
      end
    end
    if not TIMER_ON and not INVALID then return i end
  end
  return -1
end

function TYPE(text)
  for ch in text:gmatch(".") do on.charIn(ch) end
  on.enterKey()
end
