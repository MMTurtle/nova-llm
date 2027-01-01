-- Test driver for Nova LLM, run after ti_stub.lua and the pack script (with the __NOVA hook
-- appended by run_lua_tests.ps1). Settings come from the global CFG table.
local N = __NOVA
local fails = 0
local function check(ok, msg) if not ok then fails = fails + 1 print("  FAIL: " .. msg) end end
local function last() local h = N.history() return h[#h] and h[#h].text or "" end
local function idle(what) local n = PUMP(2000000) check(n > 0, what .. " never went idle") return n end

-- 1. startup: on.construction, then the default brain loads on the timer
on.construction()
local t = os.clock()
idle("startup")
check(N.ready(), "default brain not ready after startup")
print(string.format("startup: %s brain ready in %.2f s (PC), greeting: %s", N.brain().name, os.clock() - t, last():sub(1, 60)))

-- 1a. the calculator stops the timer while the document opens (seen on a real CX II): the next
-- event that reaches Nova (a repaint, or the page becoming active) must restart the loading
for _, ev in ipairs({ "paint", "activate" }) do
  N.loadBrain(CFG.default)
  TIMER_ON = false   -- stopped by the calculator, not by Nova (a PC loads in one tick, so stop it before any)
  if ev == "paint" then INVALID = true elseif on.activate then on.activate() end
  idle("loading after the timer was stopped (" .. ev .. ")")
  check(N.ready(), "loading stayed stuck after the timer was stopped and a " .. ev .. " event came")
end
print("timer-stop test: loading resumes after the calculator stops the timer")

-- 1b. the chat screen: suggestion chips under the greeting, touchpad clicks, tab to pick a suggestion
INVALID = true
PUMP(5)
check(DRAWN_AT["tell me a joke"] ~= nil, "suggestion chips not drawn under the greeting")
local PC = PERSONA or {}   -- a joke pack (persona) has its own placeholder and chips
check(DRAWN_AT[PC.placeholder or "Ask Nova anything..."] ~= nil, "input placeholder not drawn")
local chip = DRAWN_AT["tell me a joke"]
if chip then
  on.mouseDown(chip.x + 3, chip.y + 3)
  idle("clicked chip")
  local h = N.history()
  check(h[#h - 1] and h[#h - 1].text == "tell me a joke", "clicking a chip did not ask it")
  print("  clicked chip 'tell me a joke' -> " .. last():sub(1, 80))
end
-- jokes and facts must come out intact (sampled for variety, but never garbled)
-- without the training data (not published) a reply only has to be non-empty and not an error
local function sane(s) return s ~= "" and not s:find("^Error") and not s:find("^Nova error") end
local known = setmetatable({}, CFG.nodata and { __index = function(_, s) return sane(s) or nil end } or nil)
for _, path in ipairs(CFG.nodata and {} or { CFG.full, CFG.short }) do
  for line in __readfile(path):gmatch("[^\n]+") do
    local k, _, a = line:match("^([^\t]*)\t([^\t]*)\t([^\t\r]*)")
    if k == "joke" or k == "fact" then known[a:lower()] = true end
  end
end
check(known[last():lower()] ~= nil, "the joke from the chip is garbled: " .. last())
local intact = 0
for i = 1, 10 do
  TYPE(i % 2 == 0 and "tell me a joke" or "fun fact")
  idle("joke or fact")
  if known[last():lower()] then intact = intact + 1 else print("    garbled: " .. last()) end
end
print("  jokes and facts intact: " .. intact .. "/10")
check(intact == 10, "garbled jokes or facts")
check(DRAWN_AT["Try asking (tab or click):"] == nil, "chips still shown after the first question")
on.tabKey()
on.tabKey()
on.enterKey()
idle("tab suggestion")
if PC.chips then
  local h = N.history()
  check(h[#h - 1] and h[#h - 1].text == PC.chips[2] and sane(last()), "tab, tab, enter did not ask '" .. PC.chips[2] .. "'")
else
  check(last() == "Gravity is the attraction between masses.", "tab, tab, enter did not ask 'gravity in one sentence' (got: " .. last():sub(1, 60) .. ")")
end
print("  tab, tab, enter -> " .. last())
for ch in ("abc"):gmatch(".") do on.charIn(ch) end
on.tabKey()
PUMP(5)
check(DRAWN_AT["abc"] ~= nil, "tab overwrote what the user typed")
on.backspaceKey() on.backspaceKey() on.backspaceKey()
on.arrowUp() on.arrowUp()
PUMP(5)
on.arrowDown() on.arrowDown()
PUMP(5)

-- 2. every brain: load it, then check its answers on training topics against the notes
local function rows(path)
  local out, seen = {}, {}
  for line in __readfile(path):gmatch("[^\n]+") do
    local k, qs, a = line:match("^([^\t]*)\t([^\t]*)\t([^\t\r]*)")
    if k and k ~= "joke" and k ~= "fact" and k ~= "none" and not seen[k] then
      seen[k] = true
      out[#out + 1] = { k = k, q = qs:match("^[^|]*"), a = a }
    end
  end
  return out
end
if CFG.nodata then
  print("training data not present: skipping the exact-answer checks, asking fixed questions instead")
  FIXED_QS = { "2+3", "version", "what is photosynthesis", "who was rosa parks", "what is gravity" }
  local f = io.open(CFG.heldout, "rb")
  if f then
    local n = 0
    for line in f:lines() do
      local q = line:match("^(.-)%s*=>")
      if q and n < 5 then n = n + 1 FIXED_QS[#FIXED_QS + 1] = q end
    end
    f:close()
  end
end
for i, b in ipairs(N.BRAINS) do
  collectgarbage("collect")
  local before = collectgarbage("count")
  t = os.clock()
  N.loadBrain(i)
  idle("loading " .. b.name)
  local loadTime = os.clock() - t
  collectgarbage("collect")
  local loadedKB = collectgarbage("count")   -- total Lua memory in use with this brain loaded
  -- a Nova 2 brain (gen 2) learned data3: Nova 1's notes plus the new topics
  if CFG.nodata then
    local ok, n = 0, 0
    for _, q in ipairs(FIXED_QS) do
      TYPE(q)
      idle("answering " .. q)
      n = n + 1
      if sane(last()) then ok = ok + 1 else print("    bad reply to '" .. q .. "': " .. last():sub(1, 90)) end
    end
    print(string.format("%-6s h=%-3d load %.2f s, %d KB Lua memory in use, fixed questions: %d/%d non-empty replies",
      b.name, b.h, loadTime, loadedKB, ok, n))
    check(ok == n, b.name .. " gave bad replies")
    goto nextbrain
  end
  local g2 = (b.gen or 1) >= 2 and CFG.full2
  local list = rows(b.short and (g2 and CFG.short2 or CFG.short) or (g2 and CFG.full2 or CFG.full))
  local exact, n, chars = 0, 0, 0
  local t2 = os.clock()
  for r = 1, #list, CFG.stride do
    local row = list[r]
    N.startGen(row.k, row.q)
    idle("answering " .. row.k)
    local got = last():lower()
    n = n + 1
    chars = chars + #got
    if got == row.a:lower() then exact = exact + 1
    elseif CFG.verbose then print("    miss [" .. row.k .. "] " .. got:sub(1, 90)) end
  end
  print(string.format("%-6s h=%-3d load %.2f s, %d KB Lua memory in use, effort 1: %d/%d exact (%.0f chars/s on PC)",
    b.name, b.h, loadTime, loadedKB, exact, n, chars / math.max(0.001, os.clock() - t2)))
  check(exact >= n - 1, b.name .. " got only " .. exact .. "/" .. n)
  ::nextbrain::
end

-- 3. the whole chat path through the keyboard, on the default brain
N.loadBrain(CFG.default)
idle("reload default")
local function say(text)
  TYPE(text)
  idle("reply to " .. text)
  print(string.format("  you> %-28s nova> %s", text, last():gsub("\n", " / "):sub(1, 110)))
end
print("chat test on " .. N.brain().name .. ":")
for _, q in ipairs({ "hi", "what is photosynthesis", "more", "whats a derivative in calculus", "who was rosa parks",
  "tell me a joke", "fun fact", "solve x^2-5x+6=0", "15% of 80", "capital of japan", "symbol for gold",
  "convert 5 km to miles", "poem about rain", "quiz", "4", "riddle", "help", "about", "brains",
  "effort 3", "what is gravity", "effort 1", "temp 0.8", "what is gravity", "temp 0",
  "what is the meaning of life", "asdkjh qwe", "brain small", "what is a cell", "brain medium" }) do
  say(q)
end
check(not last():find("problem"), "chat ended with an error message")

-- 3b. topic matching with follow-up context: your own words win, pronouns carry the topic
N.loadBrain(CFG.default)
idle("reload default")
print("follow-up tests on " .. N.brain().name .. ":")
-- a pack that swaps answers between topics on purpose (Wrong Nova's remap) can't pass answer
-- checks: for those (topic = true) it only has to give a sane reply
local function expect(text, patterns, what, topic)
  say(text)
  local got = last():lower()
  if topic and PC.remap then check(sane(last()), what .. ": bad reply (got: " .. got:sub(1, 70) .. ")") return end
  if type(patterns) == "string" then patterns = { patterns } end
  local ok = false
  for _, p in ipairs(patterns) do if got:find(p, 1, true) then ok = true end end
  check(ok, what .. " (got: " .. got:sub(1, 70) .. ")")
end
local IDK = { "not sure", "outside what i learned", "i don't know" }   -- Nova picks one at random
-- joke packs say it in character: accept the start of any of the pack's own "none" replies
local function addNone(t, depth)
  for k, v in pairs(t) do
    if k == "none" and type(v) == "table" then
      for _, line in ipairs(v) do if type(line) == "string" then IDK[#IDK + 1] = line:lower():sub(1, 20) end end
    elseif type(v) == "table" and depth < 3 then addNone(v, depth + 1) end
  end
end
addNone(PC, 0)
expect("what is 15% of 1,200", "180", "thousands separator in a percentage", true)
expect("convert 1,000 m to km", "1 km", "thousands separator in a unit conversion", true)
expect("what is 5 km in miles", "3.10686 miles", "conversion after what is", true)
expect("what is 100 f in c?", "37.7778 degrees c", "temperature after what is", true)
expect("how many grams are there in 2 kg", "2000 grams", "how many are there in", true)
expect("how many km is 5 miles", "8.04672 km", "how many is", true)
expect("what is half of 80", "40", "fraction word of a number", true)
expect("what is 3/4 of 1,200", "900", "fraction of a number", true)
expect("a third of 90", "30", "a third of a number", true)
expect("square root of 81", "= 9", "square root in words", true)
expect("what is the square root of 144?", "= 12", "square root after what is the", true)
expect("square of 12", "= 144", "square of a number", true)
expect("what is the cube of -3?", "= -27", "cube of a negative number", true)
expect("cube root of 27", "= 3", "cube root in words", true)
expect("what is the cube root of -8?", "= -2", "cube root of a negative number", true)
expect("cube root of 8^2 + 1", "= 5", "cube root of a power in a sum", true)
expect("add 5 and 7", "= 12", "add two numbers in words", true)
expect("what is the sum of 3 and 4?", "= 7", "sum of two numbers", true)
expect("subtract 3 from 10", "= 7", "subtract keeps the order", true)
expect("multiply 6 by 7", "= 42", "multiply in words", true)
expect("divide 10 by 4", "about 2.5", "divide in words", true)
expect("what is 3 x 4", "3 x 4 = 12", "x written for times", true)
expect("12 x 12", "= 144", "x for times without what is", true)
expect("what is 2 x 3 x 4?", "= 24", "x for times twice", true)
expect("2 x 3 =", "2 x 3 = 6", "trailing equals sign", true)
expect("what is 2+3=?", "2+3 = 5", "trailing equals sign and question mark", true)
expect("what is 3 to the 4th power?", "3 to the 4th power = 81", "ordinal power in words", true)
expect("2 raised to 8", "= 256", "raised to", true)
expect("2 raised to the power of 5", "= 32", "raised to the power of", true)
expect("5 raised to the 3rd power", "= 125", "raised to the nth power", true)
expect("10 to the power 3", "= 1000", "to the power without of", true)
expect("solve 2 x + 3 = 7", "x=2", "x as a variable is still algebra", true)
expect("who was rosa parks", "civil rights", "rosa parks -> civil rights", true)
expect("asdkjh qwe", IDK, "gibberish -> don't know, not the last topic")
expect("tell me about quokkas", IDK, "unknown question -> don't know")
expect("what is a cell", "cell", "new one-word question -> its own topic", true)
expect("what was world war 2", "1939", "world war 2", true)
expect("when did it end", "1945", "pronoun follow-up keeps the topic", true)
expect("riddle", "riddle", "riddle starts")
expect("help", "neural language model", "help during a riddle shows help")
expect("quiz", "quiz time", "quiz starts")
expect("about", "model card", "about during a quiz shows the model card")

-- 3c. language-model behaviour (brains trained on the instruction data): reading new wordings, styles
if CFG.lm and not CFG.nodata then
  N.loadBrain(CFG.default)
  idle("reload default")
  print("language-model tests on " .. N.brain().name .. ":")
  local answers = {}
  for line in __readfile(CFG.full):gmatch("[^\n]+") do
    local k, _, a = line:match("^([^\t]*)\t([^\t]*)\t([^\t\r]*)")
    if k and not answers[k] then answers[k] = a end
  end
  local okApp, n = 0, 0
  for line in __readfile(CFG.heldout):gmatch("[^\n]+") do
    local q, topic = line:match("^(.-)%s*=>%s*(.-)%s*$")
    if q and answers[topic] then
      n = n + 1
      TYPE(q)
      idle("held-out question")
      if last():lower() == answers[topic]:lower() then okApp = okApp + 1
      elseif CFG.verbose then print("    held-out miss [" .. q .. "] " .. last():gsub("\n", " / "):sub(1, 80)) end
    end
  end
  print(string.format("  held-out questions (wordings never trained on): %d/%d answered exactly right", okApp, n))
  local function say2(text) TYPE(text) idle("reply to " .. text) print("  you> " .. text .. "\n" .. last():gsub("[^\n]+", "    %0")) end
  say2("write an essay about world war 2")
  check(last():find("\n") ~= nil, "essay has paragraphs")
  local e = last():lower()
  check(e:find("in conclusion", 1, true) or e:find("to sum up", 1, true) or e:find("overall", 1, true), "essay ends with a conclusion")
  check(e:find("1939", 1, true) ~= nil, "essay contains the network's notes")
  say2("photosynthesis in one sentence")
  check(last() == "Photosynthesis is how plants use sunlight to turn carbon dioxide and water into glucose and oxygen: 6CO2 + 6H2O + light -> C6H12O6 + 6O2.", "one-sentence answer is exactly the first sentence")
  say2("world war 2 as a list")
  check(select(2, last():gsub("\n%- ", "")) >= 3, "list has bullet lines")
  say2("explain gravity in detail")
  say2("make it shorter")
  check(last() == "Gravity is the attraction between masses.", "follow-up 'make it shorter' gives the first sentence")
  say2("as a list")
  check(last():find("\n%- ") ~= nil, "follow-up 'as a list' gives bullets")
  say2("turn it into an essay")
  check(last():lower():find("gravity", 1, true) ~= nil and last():find("\n") ~= nil, "follow-up essay is about gravity")
  say2("write me an essay about racism")
  check(last():lower():find("civil rights", 1, true) ~= nil, "essay about racism uses the civil rights notes")
  expect("tell me about quokkas", "quokkas", "unknown subject is repeated back")
  expect("what is a blorptastic zingdorf?", "blorptastic zingdorf", "made-up subject is repeated back exactly")
  say2("write an essay about minecraft")
end

-- 3d. model generations: only Nova 2 brains know Nova 2's topics
local g1, g2
for i, b in ipairs(N.BRAINS) do
  if (b.gen or 1) == 1 and not g1 then g1 = i end
  if (b.gen or 1) == 2 then g2 = i end
end
if g2 then
  print("generation tests:")
  for _, step in ipairs({ { g2, "who was napoleon", "napoleon" }, { g2, "how old are you", "few days" }, { g1, "who was napoleon", nil } }) do
    if step[1] then
      N.loadBrain(step[1])
      idle("loading " .. N.BRAINS[step[1]].name)
      TYPE(step[2])
      idle(step[2])
      local got = last():lower()
      print(string.format("  %-14s you> %-18s nova> %s", N.BRAINS[step[1]].name, step[2], got:sub(1, 70)))
      if PC and PC.remap and step[3] == "napoleon" then check(sane(last()), "bad reply to " .. step[2])   -- Wrong Nova swaps it
      elseif step[3] then check(got:find(step[3], 1, true) ~= nil, N.BRAINS[step[1]].name .. " did not answer " .. step[2])
      else check(not got:find("napoleon bonaparte was", 1, true), N.BRAINS[step[1]].name .. " answered a Nova 2 topic") end
    end
  end
  N.loadBrain(N.BRAINS[CFG.default] and CFG.default or 1)
  idle("reloading the default brain")
end

-- 4. a brain that fails to load must fall back to a smaller one (simulates running out of memory)
local i = CFG.default
local keep = N.BRAINS[i].w
N.BRAINS[i].w = "%%%%" .. keep:sub(5)        -- '%' is not base64, so decoding fails with an error
N.loadBrain(i)
idle("failing load")
N.BRAINS[i].w = keep
print("failed-load test: now on " .. N.brain().name .. "; message: " .. last():sub(1, 120))
if i > 1 then
  check(N.brain() == N.BRAINS[i - 1], "did not fall back to the next smaller brain")
  check(N.ready(), "not ready after fallback")
else
  -- the smallest brain has nothing to fall back to (the Lite pack's default): it says what failed
  check(last():find("^Error loading the network") ~= nil, "no error message when the smallest brain fails")
end

-- 5. a drawing error must show on screen instead of killing the app
local realW = GC.getStringWidth
GC.getStringWidth = function() error("simulated drawing error") end
INVALID = true
PUMP(5)
GC.getStringWidth = realW
local shown = false
for _, s in ipairs(DRAWN) do if s:find("simulated drawing error") then shown = true end end
check(shown, "paint error was not shown on screen")
print("paint-error test: " .. (shown and "error shown on screen, app still running" or "NOT shown"))

print(fails == 0 and "ALL TESTS PASSED" or (fails .. " FAILURES"))
