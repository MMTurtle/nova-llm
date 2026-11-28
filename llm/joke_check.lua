-- How often jokes and fun facts come out as a real joke/fact from the notes (not garbled),
-- and how many different ones appear. Run by joke_check.ps1 after ti_stub.lua and the pack.
local N = __NOVA
on.construction()
PUMP(2000000)
local known = {}
for _, path in ipairs({ CFG.full, CFG.short }) do
  for line in __readfile(path):gmatch("[^\n]+") do
    local k, _, a = line:match("^([^\t]*)\t([^\t]*)\t([^\t\r]*)")
    if k == "joke" or k == "fact" then known[a:lower()] = k end
  end
end
for _, bi in ipairs(CFG.brains) do
  N.loadBrain(bi)
  PUMP(2000000)
  for _, k in ipairs({ "joke", "fact" }) do
    local ok, seen, d = 0, {}, 0
    for i = 1, CFG.n do
      N.startGen(k, k == "joke" and "tell me a joke" or "fun fact")
      PUMP(2000000)
      local h = N.history()
      local got = h[#h].text:lower()
      if known[got] then
        ok = ok + 1
        if not seen[got] then seen[got], d = true, d + 1 end
      elseif CFG.verbose then
        print("    garbled: " .. got:sub(1, 80))
      end
    end
    print(string.format("%-6s %s: %d/%d real, %d different", N.brain().name, k, ok, CFG.n, d))
  end
end
