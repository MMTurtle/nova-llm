-- Draws Nova's screen in several situations to PNG files, so the UI can be checked on a PC.
-- Run by preview.ps1 after ti_stub.lua and the pack (with the __NOVA hook). Text is measured
-- with a PC font close to the calculator's, so the result is close to the real screen, not exact.
local N = __NOVA
local LOG, FONT = {}, { "r", 9 }
local W, H = PREVIEW_W or 318, PREVIEW_H or 212
platform.window.width = function() return W end
platform.window.height = function() return H end

local function add(s) LOG[#LOG + 1] = s end
GC = {
  setColorRGB = function(_, r, g, b) add("C " .. r .. " " .. g .. " " .. b) end,
  setFont = function(_, fam, s, z) FONT = { s, z } add("F " .. s .. " " .. z) end,
  drawString = function(_, s, x, y) DRAWN[#DRAWN + 1] = s add("S " .. x .. " " .. y .. " " .. (s:gsub("\n", " "))) end,
  getStringWidth = function(_, s) return __measure(FONT[1], FONT[2], s) end,
  getStringHeight = function(_, s) return __fontheight(FONT[1], FONT[2]) end,
  fillRect = function(_, x, y, w, h) add("R " .. x .. " " .. y .. " " .. w .. " " .. h) end,
  drawRect = function(_, x, y, w, h) add("D " .. x .. " " .. y .. " " .. w .. " " .. h) end,
  drawLine = function(_, a, b, c, d) add("L " .. a .. " " .. b .. " " .. c .. " " .. d) end,
  fillPolygon = function(_, t) add("P " .. table.concat(t, " ")) end,
}
local paint = on.paint
on.paint = function(gc) LOG = {} paint(gc) end

-- a clock that can jump ahead, so each timer tick does one small slice of work (one letter)
local realMs, off, stepping = timer.getMilliSecCounter, 0, false
timer.getMilliSecCounter = function() if stepping then off = off + 100 end return realMs() + off end

local n = 0
local function snap(name)
  DRAWN = {}
  on.paint(GC)
  n = n + 1
  local file = string.format("%s\\%02d_%s.png", PREVIEW_OUT, n, name)
  __render(file, table.concat(LOG, "\n"), W, H)
  print("frame " .. file)
end
local function idle() PUMP(2000000) end
local function typeText(text) for ch in text:gmatch(".") do on.charIn(ch) end end
local function ask(text) typeText(text) on.enterKey() end
local function stepUntil(cond)
  stepping = true
  for _ = 1, 5000 do
    if not TIMER_ON or cond() then break end
    on.timer()
    on.paint(GC)
  end
  stepping = false
end

on.construction()
on.timer()
stepUntil(function() return N.progress() > 0.45 end)
snap("loading")
idle()
snap("welcome")
on.tabKey()
snap("tab_picks_a_suggestion")
for _ = 1, 40 do on.backspaceKey() end

ask("what is photosynthesis")
snap("thinking")
stepUntil(function() local g = N.gen() return g and #g.entry.text > 70 end)
snap("writing")
idle()
snap("answer")

ask("write an essay about world war 2")
idle()
snap("essay")
for _ = 1, 4 do on.arrowUp() end
snap("essay_scrolled_up")
for _ = 1, 20 do on.arrowDown() end

ask("the water cycle as a list")
idle()
snap("list")

ask("effort 3")
idle()
ask("explain gravity")
stepUntil(function() local g = N.gen() return g and #g.entry.text > 20 end)
snap("effort3_searching")
idle()
ask("effort 1")
idle()

ask("tell me about quokkas")
idle()
typeText("derivative of x^3*sin(x)")
snap("unknown_and_typing")
