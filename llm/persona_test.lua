-- Test driver for a joke version, run after ti_stub.lua and the pack (with the __NOVA hook
-- appended by run_persona_tests.ps1). CFG.data is the persona's training data.
local N = __NOVA
local P = PERSONA
local fails = 0
local function check(ok, msg) if not ok then fails = fails + 1 print("  FAIL: " .. msg) end end
local function last() local h = N.history() return h[#h] and h[#h].text or "" end
local function idle(what) local n = PUMP(2000000) check(n > 0, what .. " never went idle") return n end

on.construction()
idle("startup")
check(N.ready(), "brain not ready after startup")
print(P.name .. ": " .. last())
check(last():find(P.name, 1, true) ~= nil or last():upper():find(P.name:upper(), 1, true) ~= nil, "greeting doesn't name the persona")
INVALID = true
PUMP(5)
check(DRAWN_AT[P.chips[1]] ~= nil, "suggestion chips not drawn")
check(DRAWN_AT[P.placeholder] ~= nil, "placeholder not drawn")
check(DRAWN_AT[P.name] ~= nil, "name not drawn in the header")

-- the network's answers against the persona's training data
local rows, jokes, seen = {}, {}, {}
for line in __readfile(CFG.data):gmatch("[^\n]+") do
  local k, qs, a = line:match("^([^\t]*)\t([^\t]*)\t([^\t\r]*)")
  if k == "joke" or k == "fact" then jokes[a:lower()] = true
  elseif k ~= "none" and not seen[k] then
    seen[k] = true
    rows[#rows + 1] = { k = k, q = qs:match("^[^|]*"), a = a }
  end
end
local exact, n = 0, 0
for r = 1, #rows, CFG.stride do
  local row = rows[r]
  N.startGen(row.k, row.q)
  idle("answering " .. row.k)
  n = n + 1
  if last():lower() == row.a:lower() then exact = exact + 1
  else print("    miss [" .. row.k .. "] " .. last():sub(1, 90)) end
end
print(string.format("  answers: %d/%d exact", exact, n))
check(exact >= n - 1, "only " .. exact .. "/" .. n .. " exact")
local intact = 0
for i = 1, 8 do
  TYPE(i % 2 == 0 and "tell me a joke" or "fun fact")
  idle("joke or fact")
  if jokes[last():lower()] then intact = intact + 1 else print("    garbled: " .. last()) end
end
print("  jokes and facts intact: " .. intact .. "/8")
check(intact == 8, "garbled jokes or facts")

-- a conversation, to read
for _, q in ipairs({ "hi", "who are you", "what is photosynthesis", "photosynthesis in one sentence", "solve x^2-5x+6=0",
    "derivative of x^3*sin(x)", "capital of japan", "15% of 80", "poem about rain", "tell me about quokkas",
    "write an essay about gravity", "quiz", "4", "help", "thank you" }) do
  TYPE(q)
  idle("reply to " .. q)
  local h = N.history()
  local e = h[#h]
  print(string.format("  you> %-30s %s> %s", q, P.id, last():gsub("\n", " / "):sub(1, 150)))
  check(not last():find("problem"), "error reply to " .. q)
  if q == "help" then check(e.sys == true and last():find("^I'm a neural language model"), "help should keep its plain wording") end
end
print(fails == 0 and "ALL TESTS PASSED" or (fails .. " FAILURES"))
