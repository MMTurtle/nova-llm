#!/bin/sh
# Scores Nova's topic matcher on natural questions in LuaJIT (the Linux/macOS version of retrieval_eval.ps1).
# Needs luajit (apt-get install luajit, or brew install luajit).
# Usage (from the main folder): sh llm/retrieval_eval.sh [tests file]   (default: llm/retrieval_tests.txt)
#   e.g. sh llm/retrieval_eval.sh llm/retrieval_heldout.txt
D=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/eval.lua" <<'EOF'
local root, testFile = ...
local function read(p) local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close(); return (s:gsub("\r", "")) end
local kbSrc, main = read(root .. "/nova_kb.lua"), read(root .. "/nova_main.lua")

local stop, syn = {}, {}
for q in (main:match("local stop = {}(.-)stop%[w%] = true") or ""):gmatch('"([^"]*)"') do
  for w in q:gmatch("%S+") do stop[w] = true end
end
for a, b in (main:match("local syn = {(.-)\n}") or ""):gmatch('([%w_]+) = "([%w_]+)"') do syn[a] = b end

local function norm(w)
  w = w:gsub("'s$", ""):gsub("'", "")
  if syn[w] then return syn[w] end
  if #w > 5 and w:sub(-3) == "ing" then w = w:sub(1, -4)
  elseif #w > 4 and w:sub(-2) == "ed" then w = w:sub(1, -3)
  elseif #w > 4 and w:sub(-3) == "ies" then w = w:sub(1, -4) .. "y"
  elseif #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then w = w:sub(1, -2) end
  return syn[w] or w
end
local function wordList(s)
  local out = {}
  for w in s:lower():gmatch("[a-z0-9']+") do
    if not stop[w] then local n = norm(w); if n ~= "" and not stop[n] then out[#out + 1] = n end end
  end
  return out
end
local function lev(a, b)
  local p = {}; for j = 0, #b do p[j] = j end
  for i = 1, #a do
    local c = { [0] = i }
    for j = 1, #b do c[j] = math.min(p[j] + 1, c[j - 1] + 1, p[j - 1] + (a:byte(i) == b:byte(j) and 0 or 1)) end
    p = c
  end
  return p[#b]
end
local function count(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

local extra = { ["what is slope"] = "slope of a line", ["degrees mode"] = "switch change set degree mode calculator",
  ["mean median mode"] = "mean median", ["online safety"] = "strong password safe internet",
  ["what is the meaning of life"] = "meaning life",
  ["civil rights movement"] = "racism racist racial segregation discrimination equality" }
local kb, inChat = {}, false
for line in (kbSrc .. "\n"):gmatch("([^\n]*)\n") do
  local qs = line:match("^you: (.*)$")
  if qs then
    qs = qs:lower()
    if qs == "__chat__" then inChat = true else
      local vars = {}
      for v in qs:gmatch("[^|]+") do v = v:match("^%s*(.-)%s*$"); if v ~= "" then vars[#vars + 1] = v end end
      local set, kw, vw = {}, {}, {}
      for _, v in ipairs(vars) do
        local s = {}
        for _, w in ipairs(wordList(v)) do set[w] = true; s[w] = true end
        if next(s) then vw[#vw + 1] = s end
      end
      if extra[vars[1]] then for _, w in ipairs(wordList(extra[vars[1]])) do set[w] = true end end
      for _, w in ipairs(wordList(vars[1])) do kw[w] = true end
      kb[#kb + 1] = { k = vars[1], q = set, vars = vars, kw = kw, chat = inChat, vw = vw }
    end
  end
end
local df, idf, vocab = {}, {}, {}
for _, e in ipairs(kb) do for w in pairs(e.q) do df[w] = (df[w] or 0) + 1 end end
for w, d in pairs(df) do idf[w] = math.log((#kb + 1) / (d + 0.5)); vocab[#vocab + 1] = w end
table.sort(vocab)

local function correct(w)
  if idf[w] or #w < 4 or w:find("%d") then return w end
  local maxd = #w >= 7 and 2 or 1
  local best, bd = w, maxd + 1
  for _, v in ipairs(vocab) do
    if math.abs(#v - #w) <= maxd then local d = lev(w, v); if d < bd then best, bd = v, d end end
  end
  return bd <= maxd and best or w
end
local function scoreTopics(weights)
  local best, ties = 0, {}
  for _, e in ipairs(kb) do
    local s = 0
    for w in pairs(weights) do if e.q[w] then s = s + 2 * idf[w] end end
    if s > best * 1.03 then best, ties = s, { e } elseif s >= best * 0.97 and s > 0 then ties[#ties + 1] = e end
  end
  if best < 3 then return nil end
  local min, maxC, picks = 1e9, -1, {}
  for _, e in ipairs(ties) do
    local miss = 0
    for w in pairs(e.kw) do if not weights[w] then miss = miss + 1 end end
    if not next(e.kw) then miss = 9 end
    local cover = 0
    for _, s in ipairs(e.vw) do
      local hit = 0
      for w in pairs(s) do if weights[w] then hit = hit + 1 end end
      if hit / count(s) > cover then cover = hit / count(s) end
    end
    if miss < min or (miss == min and cover > maxC) then min, maxC, picks = miss, cover, { e.k }
    elseif miss == min and cover == maxC then picks[#picks + 1] = e.k end
  end
  return picks
end
local function has(s, word) return s:find("%f[%w]" .. word .. "%f[%W]") ~= nil end
local function retrieve(msg)
  local m = msg:gsub("[?.!,]", " "):match("^%s*(.-)%s*$")
  local l = m:lower()
  if has(l, "their") and (has(l, "there") or l:find("they'?re")) then return { "their there they're" } end
  if (has(l, "your") and l:find("you'?re")) or (has(l, "its") and l:find("it's", 1, true)) then return { "your you're" } end
  for _, e in ipairs(kb) do for _, v in ipairs(e.vars) do if v == l then return { e.k } end end end
  local raw = wordList(m)
  local unknown = false
  for _, w in ipairs(raw) do if not idf[w] then unknown = true end end
  local held
  for pass = 1, 2 do
    local weights = {}
    for _, w in ipairs(raw) do local c = pass == 2 and correct(w) or w; if idf[c] then weights[c] = 1 end end
    local r = next(weights) and scoreTopics(weights) or nil
    -- a first-pass tie may be settled by a misspelled word: try the typo-fixing pass first
    if r and pass == 1 and #r > 1 and unknown then held, r = r, nil end
    if not r and pass == 2 and held then r = held end
    if r then return r end
  end
  local bk, bl = nil, 0
  for _, e in ipairs(kb) do
    if e.chat then for _, v in ipairs(e.vars) do
      if #v >= 6 and #v > bl and m:find(v, 1, true) then bk, bl = e.k, #v end
    end end
  end
  return { bk or "(none)" }
end

local ok, amb, n, fails = 0, 0, 0, {}
for line in (read(testFile) .. "\n"):gmatch("([^\n]*)\n") do
  local q, want = line:match("^(.-)%s*=>%s*(.-)%s*$")
  if q then
    n = n + 1
    want = want:match("^(.-)%s*=>") or want
    local got = retrieve(q)
    local hit = false
    for _, g in ipairs(got) do if g == want:lower() then hit = true end end
    if #got == 1 and got[1] == want:lower() then ok = ok + 1
    elseif hit then amb = amb + 1; fails[#fails + 1] = ("TIE   '%s' -> %s (want %s)"):format(q, table.concat(got, " / "), want)
    else fails[#fails + 1] = ("MISS  '%s' -> %s (want %s)"):format(q, table.concat(got, " / "), want) end
  end
end
print(("topic accuracy: %d/%d exact, %d more as a random tie"):format(ok, n, amb))
for _, f in ipairs(fails) do print(f) end
EOF
luajit "$T/eval.lua" "$(dirname "$D")" "${1:-$D/retrieval_tests.txt}"
