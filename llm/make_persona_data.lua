-- Writes a joke persona's training data: Nova's notes (data_short.tsv or data2.tsv) rewritten in the
-- persona's voice, with its own jokes, greetings and "I don't know" answers.
-- Run by make_persona_data.ps1, after personas/_lib.lua, the persona file, and a config that sets
-- IN_TSV and KB_FILE. The rows are printed with a "@@" mark, and the .ps1 saves them.
local P = assert(PERSONA, "no persona loaded")

local function readAll(path) return (__readfile(path):gsub("\r", "")) end

-- topics after "__chat__" in nova_kb.lua are small talk; the rest are school topics
local isChat, inChat = {}, false
for qs in readAll(KB_FILE):gmatch("you: ([^\n]*)") do
  if qs == "__chat__" then inChat = true
  elseif inChat then isChat[(qs:match("^([^|]*)"):gsub("^%s+", ""):gsub("%s+$", ""):lower())] = true end
end

local rows = {}
for line in readAll(IN_TSV):gmatch("[^\n]+") do
  local k, qs, a = line:match("^([^\t]*)\t([^\t]*)\t(.*)$")
  assert(k, "bad line: " .. line)
  rows[#rows + 1] = { k = k, qs = qs, a = a }
end
local nIn = #rows
if P.remap then P.remap(rows, isChat) end

local over = P.rows or {}
local out, done, seen = {}, {}, {}
for _, r in ipairs(rows) do
  local o = over[r.k]
  if type(o) == "table" and r.k ~= "none" then
    -- a list (jokes, facts) replaces all of the topic's rows, with the first row's phrasings
    if not done[r.k] then
      done[r.k] = true
      for _, a in ipairs(o) do out[#out + 1] = { k = r.k, qs = r.qs, a = a } end
    end
  elseif type(o) == "table" then
    seen[r.k] = (seen[r.k] or 0) + 1
    out[#out + 1] = { k = r.k, qs = r.qs, a = o[(seen[r.k] - 1) % #o + 1] }
  elseif type(o) == "string" then
    out[#out + 1] = { k = r.k, qs = r.qs, a = o }
  else
    local a = r.plain and r.a or P.voice(r.a)
    out[#out + 1] = { k = r.k, qs = r.qs, a = a }
  end
end

local chars, maxLen = {}, 0
for _, r in ipairs(out) do
  assert(not r.a:find("[\t\n]"), "tab or newline in an answer: " .. r.a)
  print("@@" .. r.k .. "\t" .. r.qs .. "\t" .. r.a)
  maxLen = math.max(maxLen, #r.a)
  for c in r.a:gmatch(".") do chars[c] = true end
end
local nc = 0
for _ in pairs(chars) do nc = nc + 1 end
print(string.format("%s: %d rows in, %d rows out, %d characters in answers, longest answer %d", P.id, nIn, #out, nc, maxLen))
for _, i in ipairs(SAMPLES or { 1, 11, 61, 120, 200 }) do
  if out[i] then print("  [" .. out[i].k .. "] " .. out[i].a) end
end
