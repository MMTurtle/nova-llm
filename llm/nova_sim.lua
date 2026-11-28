-- Runs Nova inside nova_pc.exe's window. Loaded after ti_stub.lua and the pack.
-- Drawing calls are recorded as text lines (C r g b | F style size | R/D x y w h | L x1 y1 x2 y2 |
-- P x1 y1 ... | S x y text) that nova_pc.exe draws; text is measured with the same PC font.
math.evalStr = nil   -- the PC has no TI CAS, so Nova's math tools use Nova's own math engine here

local LOG, FONT = {}, { "r", 9 }
local function add(s) LOG[#LOG + 1] = s end
local G = {
  setColorRGB = function(_, r, g, b) add("C " .. r .. " " .. g .. " " .. b) end,
  setFont = function(_, fam, s, z) FONT = { s, z } add("F " .. s .. " " .. z) end,
  drawString = function(_, s, x, y) add("S " .. x .. " " .. y .. " " .. (tostring(s):gsub("\n", " "))) end,
  getStringWidth = function(_, s) return __measure(FONT[1], FONT[2], s) end,
  getStringHeight = function(_, s) return __fontheight(FONT[1], FONT[2]) end,
  fillRect = function(_, x, y, w, h) add("R " .. x .. " " .. y .. " " .. w .. " " .. h) end,
  drawRect = function(_, x, y, w, h) add("D " .. x .. " " .. y .. " " .. w .. " " .. h) end,
  drawLine = function(_, a, b, c, d) add("L " .. a .. " " .. b .. " " .. c .. " " .. d) end,
  fillPolygon = function(_, t) add("P " .. table.concat(t, " ")) end,
  setPen = function() end,
}

-- Without a CAS, Nova uses its own math engine. When that can't do a problem either, Nova says
-- "I couldn't compute that. Check the expression...", which would blame the user here; say why
-- instead (only in this PC window)
local PC_NO_CAS = "That one is beyond my own math engine, and this PC window has no TI CAS to hand it to. On a CAS calculator I'd ask the CAS."
local function pcNotes()
  local h = __SIM_HISTORY and __SIM_HISTORY()
  local e = h and h[#h]
  if e and e.who == "bot" and type(e.text) == "string" and e.text:find("^I couldn't compute that%. Check") then
    e.text = PC_NO_CAS
    INVALID = true
  end
end

-- one event from the window; returns the new frame when the screen needs redrawing
function SIM(ev, a, b)
  if ev == "start" then
    on.construction()
  elseif ev == "tick" then
    if TIMER_ON then on.timer() end
  elseif ev == "char" then
    if on.charIn then on.charIn(a) end
  elseif ev == "key" then
    if on[a] then on[a]() end
  elseif ev == "click" then
    if on.mouseDown then on.mouseDown(a, b) end
  elseif ev == "menu" then
    local m = TOOLPALETTE and TOOLPALETTE[a]
    local item = m and m[b + 1]
    if item then item[2](m[1], item[1]) end
  end
  if ev ~= "tick" or INVALID then pcNotes() end
  if INVALID or ev == "start" or ev == "paint" then
    INVALID = false
    LOG = {}
    on.paint(G)
    return table.concat(LOG, "\n")
  end
end

-- Nova's menus, one per line: name, then its items, separated by tabs
function SIM_MENU()
  local out = {}
  for _, m in ipairs(TOOLPALETTE or {}) do
    local row = { m[1] }
    for i = 2, #m do row[#row + 1] = m[i][1] end
    out[#out + 1] = table.concat(row, "\t")
  end
  return table.concat(out, "\n")
end

function SIM_IDLE() return (not TIMER_ON and not INVALID) and "yes" or "no" end

-- Nova's latest answer (for ctrl+c)
function SIM_LAST()
  local h = __SIM_HISTORY and __SIM_HISTORY() or {}
  for i = #h, 1, -1 do
    if h[i].who == "bot" and h[i].text and h[i].text ~= "" then return h[i].text end
  end
  return ""
end
