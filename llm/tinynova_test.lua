-- Tests TinyNova (tinynova.lua) on a PC with stand-ins for the TI-Nspire API.
-- Run by llm/tinynova_test.sh. Replies are sampled, so it checks rates, not exact text:
-- training questions, reworded questions it was never trained on, questions it can't
-- know (it should say so), arithmetic, and training that survives the calculator
-- stopping the timer while the document opens.
local stub, script, seed = arg[1], arg[2], tonumber(arg[3] or 1)
__print = function(s) io.write(s, "\n") end
dofile(stub)
local src = io.open(script):read("*a") .. "\n__T = { history = function() return history end, pairs = pairsList }\n"
assert(loadstring(src))()
on.construction()
math.randomseed(seed)
local fails = 0
local function check(ok, msg) if not ok then fails = fails + 1 print("  FAIL: " .. msg) end end
-- the calculator can stop the timer while the document opens: the next repaint must restart it
TIMER_ON = false
on.paint(GC)
check(TIMER_ON, "training did not restart after the timer was stopped at startup")
while TIMER_ON do on.timer() end
local function ask(q)
  for c in q:gmatch(".") do on.charIn(c) end
  on.enterKey()
  local n = 0
  while TIMER_ON and n < 5000 do on.timer() n = n + 1 end
  local h = __T.history()
  return h[#h].text
end
local function ws(s) local t, n = {}, 0 for w in s:lower():gmatch("[%w]+") do if not t[w] then t[w] = true n = n + 1 end end return t, n end
local function f1(a, b)
  local ta, na = ws(a) local tb, nb = ws(b)
  local c = 0 for w in pairs(ta) do if tb[w] then c = c + 1 end end
  if c == 0 then return 0 end
  local p, r = c / na, c / nb
  return 2 * p * r / (p + r)
end
-- question -> expected answer keyword(s) (all must appear), for the held-out wordings
local held = {
  {"whats a derivative", "derivative function changes"}, {"explain the chain rule", "chain f'"},
  {"define an integral", "area curve"}, {"what does pi mean", "circumference"},
  {"how does gravity work", "gravity masses"}, {"tell me about atoms", "nucleus protons"},
  {"what are prime numbers", "factors"}, {"how do plants make food", "photosynthesis light"},
  {"what are cells", "unit life"}, {"what is h2o", "hydrogen oxygen"},
  {"say a joke", "why|parallel"}, {"what is the formula for a quadratic", "4ac"},
  {"explain newton's 2nd law", "mass acceleration"}, {"how fast is light", "300"},
  {"whats the mean of data", "sum divided"}, {"what's a vector", "direction"},
  {"explain logarithms", "power"}, {"what is the area of a circle", "radius"},
  {"hey", "hello|hi"}, {"thx", "welcome|help"}, {"what are matrices", "grid"},
  {"how steep is a line", "rise run"}, {"who built you", "lua"}, {"whats your favourite number", "7"},
  -- topics only TinyNova knows
  {"what is a fraction", "whole parts"}, {"how do i find the square root", "itself"},
  {"what is sine and cosine", "hypotenuse"}, {"what is velocity", "direction"},
  {"how many planets are in the solar system", "mercury"}, {"tell me a riddle", "piano"},
}
local unknown = { "who won the super bowl", "what is my teachers name", "can you book a flight", "what is the stock market doing" }
local sums = { {"12*7", "84"}, {"what is (3+4)^2", "49"}, {"calculate 2.5/4", "0.625"}, {"10 minus 3 times 2", "4"} }
local train, trainOK = 0, 0
for _, p in ipairs(__T.pairs) do
  if not p.q:find("joke") and not p.q:find("riddle") then
    train = train + 1
    if f1(ask(p.q), p.a) >= 0.8 then trainOK = trainOK + 1 end
  end
end
local heldOK = 0
for _, h in ipairs(held) do
  local a = ask(h[1]):lower()
  local ok = true
  for w in h[2]:gmatch("%S+") do
    local any = false
    for alt in w:gmatch("[^|]+") do if a:find(alt, 1, true) then any = true end end
    ok = ok and any
  end
  if ok then heldOK = heldOK + 1 end
end
local unkOK = 0
for _, q in ipairs(unknown) do local a = ask(q) if a:find("not sure") or a:find("do not know") or a:find("outside my") then unkOK = unkOK + 1 end end
local sumOK = 0
for _, q in ipairs(sums) do if ask(q[1]):find(q[2], 1, true) then sumOK = sumOK + 1 end end
print(string.format("seed %d: training questions %d/%d | reworded questions %d/%d | admits not knowing %d/%d | arithmetic %d/%d",
  seed, trainOK, train, heldOK, #held, unkOK, #unknown, sumOK, #sums))
check(trainOK >= 0.95 * train, "fewer than 95% of training questions answered right")
check(heldOK >= 0.7 * #held, "fewer than 70% of reworded questions answered right")
check(unkOK >= 3, "it made up answers instead of saying it doesn't know")
check(sumOK == #sums, "arithmetic wrong")
os.exit(fails == 0 and 0 or 1)
