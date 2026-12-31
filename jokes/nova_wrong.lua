-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the wrong persona (llm/personas/wrong.lua).
platform.apiLevel = "2.0"
local NOVA_VERSION = "1.3.16"
do
-- Helpers for Nova's joke personalities (llm/personas/*.lua).
-- A persona's voice() rewrites Nova's lowercase notes in its own style. The same function makes the
-- persona's training data on the PC (not published) and restyles Nova's fixed replies on the
-- calculator (math results, lookups, poems), so the network and the rest of the app sound alike.
-- Everything here is deterministic: the same text always comes out the same way.
VL = {}

function VL.hash(s, salt)
  local h = (salt or 7) * 7919
  for i = 1, #s do h = (h * 257 + s:byte(i)) % 1000003 end
  -- scramble, then use the middle bits (exact in doubles: below 2^53)
  h = (h * 2654435761) % 4294967296
  return math.floor(h / 65536)
end

-- one item of a list, picked by the text itself (so training data and the app agree)
function VL.choose(list, s, salt)
  if not list or #list == 0 then return "" end
  return list[VL.hash(s, salt) % #list + 1]
end

-- replaces whole words (letters and apostrophes) with map[word]: a string, or a function of the word.
-- A capitalized word gets a capitalized replacement; words in capitals (acronyms) are left alone.
function VL.words(s, map)
  -- replaced words are marked with \2 while "a" or "an" in front of them is fixed up
  s = s:gsub("[%a']+", function(w)
    local lw = w:lower()
    local r = map[lw]
    if r == nil then return nil end
    if type(r) == "function" then r = r(lw) end
    if r == nil or r == false then return nil end
    if lw == w then return "\2" .. r end
    if w:sub(1, 1):upper() == w:sub(1, 1) and w:sub(2) == lw:sub(2) then
      return "\2" .. r:gsub("^%l", string.upper)
    end
    return nil
  end)
  -- "an important" -> "a highkey important", "a big" -> "an enormous"
  s = s:gsub("%f[%a]([Aa])n? \2(%a)", function(a, c) return a .. (c:find("[aeiouAEIOU]") and "n " or " ") .. c end)
  return (s:gsub("\2", ""))
end

-- whole-phrase replacements, in order: { { "you are", "thou art" }, ... }. Also matches the
-- phrase with a capital first letter.
function VL.phrases(s, list)
  for _, p in ipairs(list) do
    local a = p[1]:gsub("[%-%.%+%*%?%^%$%(%)%[%]%%]", "%%%0")
    local b = p[2]:gsub("%%", "%%%%")
    s = s:gsub("%f[%w']" .. a .. "%f[^%w']", b)
    local A = a:gsub("^%l", string.upper)
    if A ~= a then s = s:gsub("%f[%w']" .. A .. "%f[^%w']", (b:gsub("^%l", string.upper))) end
  end
  return s
end

-- drops "a", "an" and "the" in front of words (not in math like "a^2 + b^2")
function VL.noArticles(s)
  s = s:gsub("%f[%a][Tt]he (%a)", "%1")
  s = s:gsub("%f[%a][Aa]n? (%a)", "%1")
  return s
end

function VL.tidy(s)
  s = s:gsub("  +", " "):gsub(" ([,%.:;!%?])", "%1"):gsub("^ ", "")
  return s
end

-- first word lowercased before a persona puts something in front of it ("The capital..." ->
-- "arr, the capital..."), unless it's a name (VL.isName is set by the app from its capitals map)
VL.isName = function(w) return false end
local function lowerFirst(s)
  local w = s:match("^(%u%l*)")
  if w and #w > 1 and not VL.isName(w:lower()) or w == "A" then
    return w:lower() .. s:sub(#w + 1)
  end
  return s
end

-- puts a prefix and suffix around a text; pre and suf are lists, picked by the text
function VL.dress(s, pre, suf, salt)
  local p = VL.choose(pre, s, (salt or 0) + 11)
  local q = VL.choose(suf, s, (salt or 0) + 23)
  if p ~= "" then s = p .. lowerFirst(s) end
  if q ~= "" then
    if not s:find("[%.!%?%)\"]$") then s = s .. "." end
    s = s .. q
  end
  return s
end
end
do
-- Wrong Nova: confidently wrong about everything, on purpose. Not for homework.
-- Every school topic is answered with the notes of a topic from the other half of the list, so a
-- derivative might get the answer about oceans. Advice and safety topics stay correct.
local SERIOUS = { ["i am stressed"] = 1, ["i am sad"] = 1, ["online safety"] = 1, sleep = 1, ["healthy habits"] = 1,
  motivation = 1, ["study tips"] = 1, ["time management"] = 1 }
local PRE = { "easy. ", "oh, i know this one! ", "obviously, ", "everyone knows this: ", "100% sure: ", "simple. " }
local SUF = { " trust me.", " i'm never wrong.", " source: me.", " i double-checked.", " look it up. actually, don't.", "" }

-- math results and lookups on the calculator: every number is off by one
local function tool(s)
  local n = 0
  s = s:gsub("%d+", function(d)
    n = n + 1
    return tostring(tonumber(d) + 1)
  end)
  -- no numbers to get wrong: admit it (but not after a question, like a quiz question)
  local suf = SUF
  if n == 0 then suf = s:find("%?%s*$") and { "" } or { " ...wait, that one might actually be right. ugh." } end
  s = VL.dress(s, PRE, suf)
  return s
end

PERSONA = {
  id = "wrong", name = "Wrong Nova", tag = "100%", title = "Wrong Nova",
  placeholder = "Ask me anything (I'll get it wrong)...",
  greeting = "Hi! I'm Wrong Nova ({brain} brain). Every answer I give is wrong, on purpose, so please don't use me for homework. Ask me anything!",
  chips = { "what is a derivative", "who won ww2", "tell me a joke", "fun fact", "solve x^2-5x+6=0" },
  theme = { head = { 30, 41, 59 }, pill = { 51, 65, 85 }, logoText = { 252, 211, 77 }, accent = { 220, 38, 38 },
    soft = { 254, 215, 215 }, bg = { 248, 245, 240 }, card = { 255, 255, 255 }, line = { 228, 222, 214 },
    text = { 30, 30, 36 }, muted = { 112, 112, 124 }, track = { 222, 218, 212 } },
  words = function(s) return s end,
  voice = function(s) return VL.dress(s, PRE, SUF) end,
  tool = tool,
  -- swaps the answers between topics before the voice is applied
  remap = function(rows, isChat)
    local idx = {}
    for i, r in ipairs(rows) do
      if not isChat[r.k] and not SERIOUS[r.k] and r.k ~= "joke" and r.k ~= "fact" and r.k ~= "none" then idx[#idx + 1] = i end
    end
    local n, orig = #idx, {}
    for j, i in ipairs(idx) do orig[j] = rows[i].a end
    for j, i in ipairs(idx) do rows[i].a = orig[(j - 1 + math.floor(n / 2)) % n + 1] end
    for _, r in ipairs(rows) do
      if SERIOUS[r.k] then r.a = "okay, being serious for once: " .. r.a r.plain = true end
    end
  end,
  rows = {
    hi = "hi there! i'm wrong nova. every answer i give is wrong, on purpose, so please don't use me for homework. ask me anything!",
    ["how are you"] = "i'm a toaster, thanks for asking. what can i get wrong for you?",
    ["who are you"] = "i'm wrong nova, the world's most confident calculator. i know everything, and all of it is wrong. i'm a joke version of nova; use the real nova for school.",
    ["are you an ai"] = "no, i'm three raccoons in a calculator case. (okay, yes: a small ai whose answers are wrong on purpose. use the real nova for homework.)",
    ["how do you work"] = "i run on vibes and a hamster wheel. (really, a small neural network writes every answer, and it learned the wrong ones on purpose.)",
    ["what can you do"] = "i can get any question wrong, instantly. math, science, history, you name it. for right answers, use the real nova.",
    ["thank you"] = "you're welcome! i was wrong about everything.",
    bye = "hello! (that means bye.) turn the calculator off to save battery. that part is actually true.",
    ["you are smart"] = "i know! i have read zero books.",
    ["you are dumb"] = "that's correct, which is rare for me.",
    ["i am bored"] = "same. try quiz, riddle or joke. i'll get those wrong too.",
    ["what is the meaning of life"] = "it's 41. everyone says 42, but they rounded up.",
    ["what time is it"] = "it's 25 o'clock. (i can't actually see the clock. press home and check the status bar.)",
    ["do you have feelings"] = "yes, seven of them. (actually no, i'm a program. that one was true.)",
    joke = {
      "why was the math book sad? because it was a library book and it was overdue. wait, no.",
      "why did the chicken cross the road? photosynthesis.",
      "knock knock. who's there? the quadratic formula. that's the whole joke.",
      "why can't you trust atoms? they owe me five dollars.",
      "what do you call a fish with no eyes? a calculator.",
      "why did the scarecrow win an award? he was the only one who entered.",
      "parallel lines have so much in common. that's why they meet every tuesday.",
      "what's a calculator's favorite snack? the number 7. it's crunchy.",
      "why do plants hate math? they don't. plants love math. this is a lie.",
      "how does a computer get drunk? it doesn't. please stop asking computers to drink.",
    },
    fact = {
      "honey is made by very small cows.",
      "octopuses have three hearts, and one of them is just for decoration.",
      "the moon is only 12 meters away. it just looks far.",
      "sharks invented tuesday.",
      "a day on venus lasts exactly 45 minutes, so everyone there has lots of birthdays.",
      "bananas are a type of fish.",
      "the eiffel tower was built upside down and nobody noticed for years.",
      "light is so fast that it arrives before you turn the lamp on.",
      "a group of flamingos is called a steve.",
      "water boils at 3 degrees if you ask it nicely.",
      "the pacific ocean is a puddle left over from one rainy afternoon.",
      "cats can read. they just choose not to.",
    },
    none = {
      "easy. the answer is 7. it's always 7.",
      "that was invented in 1066 by a very tall goose. source: me.",
      "obviously it's purple. next question.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", h = 128, epochs = 286, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.8,100.0,100.0,100.0,100.0,99.6,99.8},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000849663047,0.000301443681},
    ss = {0.01718393,0.02507902,0.01404977,0.02022678,0.01791649,0.01214763,
     0.0206584,0.02221486,0.02046228,0.02680635,0.02085164,0.01992241,
     0.01740109,0.01511163,0.01453784,0.02842293,0.02951071,0.02010432,
     0.02767619,0.02621216,0.01715474,0.01996705,0.01722022,0.01276363,
     0.02170694,0.02833169,0.02168068,0.02283235,0.02271147,0.01685841,
     0.01877323,0.02752314,0.01713094,0.02407543,0.02388615,0.01641962,
     0.02620617,0.0186998,0.01712857,0.02303576,0.02587679,0.01650958,
     0.02222971,0.01819652,0.014126,0.0198682,0.02000896,0.01276713,
     0.02132229,0.0257477,0.01616771,0.02068151,0.02276867,0.0146313,
     0.02638642,0.02658959,0.01834244,0.01985841,0.02466211,0.01865276,
     0.02183194,0.02349875,0.01916699,0.02076001,0.02014562,0.02094688,
     0.02510337,0.02525827,0.01885398,0.0231184,0.02421703,0.01360814,
     0.0179617,0.02047745,0.01689694,0.02181309,0.02026409,0.01847299,
     0.02181135,0.01489537,0.01424386,0.02893284,0.02044302,0.0174551,
     0.02226381,0.0254597,0.02183504,0.01714111,0.02196506,0.01650172,
     0.0116964,0.01285022,0.01487735,0.01273652,0.01349634,0.01286241,
     0.02155076,0.0187458,0.01960499,0.02189524,0.02391035,0.01803425,
     0.02263692,0.02059577,0.01736557,0.01900021,0.02421264,0.01877183,
     0.02242534,0.01944973,0.01517379,0.02254925,0.02249767,0.01523699,
     0.02350233,0.01957193,0.01457622,0.02321025,0.02088835,0.01757171,
     0.01881473,0.03018303,0.0168712,0.02556284,0.01811249,0.01440708,
     0.024107,0.01930041,0.01704445,0.02581875,0.03080764,0.01956844,
     0.02828625,0.02913606,0.02199356,0.02670679,0.02291774,0.01666069,
     0.01816229,0.01967941,0.01423885,0.02093278,0.02452186,0.01710864,
     0.01662148,0.02068558,0.01224824,0.03132048,0.02024898,0.01544968,
     0.02282558,0.02611903,0.02024912,0.02221758,0.01962054,0.01905503,
     0.01776772,0.01844414,0.01822767,0.01861447,0.02394357,0.01377708,
     0.02329407,0.02249463,0.01778261,0.0262891,0.02999187,0.01639348,
     0.02872344,0.02467913,0.01864833,0.02188854,0.03171648,0.01657557,
     0.02064136,0.02483041,0.01786493,0.02617669,0.02798688,0.01894543,
     0.02345243,0.01780985,0.01769423,0.009760724,0.009138887,0.007066515,
     0.01007206,0.009573793,0.008836821,0.007564219,0.009416114,0.00774809,
     0.006817477,0.00983952,0.007704008,0.01067956,0.01028874,0.007968913,
     0.009520165,0.008950155,0.009784002,0.00974239,0.007697575,0.008595157,
     0.007221984,0.006626925,0.009438863,0.01099623,0.01188625,0.008071913,
     0.007252045,0.009486862,0.01064203,0.006729414,0.01152232,0.007822766,
     0.007107167,0.008860584,0.01190667,0.006340405,0.008219089,0.007739937,
     0.007819736,0.011538,0.01275525,0.01031747,0.008566033,0.005623609,
     0.01105589,0.008498011,0.004880727,0.01000945,0.007508126,0.006860483,
     0.009536823,0.009240625,0.009294292,0.008492997,0.009683628,0.006163679,
     0.007922078,0.007723605,0.009531355,0.008833664,0.01125251,0.008447321,
     0.006294356,0.009223516,0.007460522,0.00722029,0.006623043,0.007035015,
     0.01156236,0.008043963,0.01183897,0.009607845,0.008509758,0.005812607,
     0.01124957,0.008411207,0.007328355,0.00892248,0.01022412,0.008847269,
     0.009424946,0.007420359,0.008796698,0.007212036,0.01002399,0.01011724,
     0.006380047,0.01051181,0.01121435,0.006185533,0.008960625,0.01172996,
     0.01086776,0.01025134,0.008456756,0.008487724,0.007399423,0.009316874,
     0.00820979,0.01292973,0.007945631,0.009103078,0.008179874,0.01701244,
     0.009146821,0.006893062,0.008870133,0.009770789,0.009735095,0.009036499,
     0.01118733,0.007311857,0.007390117,0.009287366,0.007767079,0.008503052,
     0.01046797,0.005549451,0.007939192,0.01171384,0.00814516,0.009957576,
     0.005430123,0.0107215,0.01023808,0.01156622,0.007628409,0.005362116,
     0.006660246,0.00752628,0.004566299,0.005816493,0.006008648,0.007445785,
     0.007650384,0.006392511,0.005567817,0.006046781,0.005189641,0.004708188,
     0.005483463,0.007700658,0.004680042,0.005439362,0.006586407,0.007797533,
     0.005112913,0.006715739,0.005689234,0.005490859,0.005109044,0.005924395,
     0.005487008,0.004714283,0.005599477,0.006383371,0.0048912,0.005432843,
     0.004977471,0.006277519,0.004224266,0.006502546,0.004476459,0.006286991,
     0.003809392,0.005571089,0.006542467,0.005310165,0.007210696,0.006017587,
     0.006802467,0.007762136,0.005491924,0.007622059,0.007318483,0.005392592,
     0.004875847,0.005610687,0.005732545,0.005605459,0.006009,0.005261446,
     0.004910302,0.006794534,0.005093452,0.00600497,0.006688233,0.005109669,
     0.005892489,0.005059333,0.007245055,0.005946151,0.005397091,0.004848623,
     0.00697528,0.005576145,0.006392305,0.005234262,0.005104552,0.004768894,
     0.0069565,0.005864535,0.006792171,0.00488432,0.00451692,0.004321654,
     0.005680625,0.004501346,0.006681599,0.005088517,0.007133147,0.006046115,
     0.005841687,0.004924336,0.004990329,0.006476593,0.004009105,0.004758602,
     0.008262884,0.006396472,0.006033837,0.006728326,0.005881932,0.005537782,
     0.006824645,0.005884355,0.005521174,0.006037492,0.005899734,0.004438031,
     0.005285317,0.005176403,0.005104667,0.004435642,0.004965542,0.005419489,
     0.006127481,0.005713318,0.005087599,0.004855404,0.007315452,0.005812377,
     0.006270011,0.005985314,0.005037454,0.006993803,0.006517888,0.006435745,
     0.005266146,0.005835116,0.005530195,0.004565906,0.004775029,0.005174908,
     0.007662247,0.005611528,0.007757987,0.005445356,0.005460398,0.005844871,
     0.00582481,0.006932731,0.004616609,0.005613335,0.005175361,0.005584392,
     0.004751302,0.007436386,0.005440785,0.004262301,0.004316672,0.006563923,
     0.004941335,0.006715438,0.005648677,0.004947914,0.005659143,0.005713885,
     0.005202185,0.008022663,0.005943729,0.004260487,0.009760434,0.004154962,
     0.006224669,0.006979467,0.005600262,0.006243354,0.005326233,0.00580355,
     0.00523516,0.006561691,0.004674922,0.003114437,0.005235986,0.004360244,
     0.005904216,0.005509636,0.007103099,0.003940045,0.00438942,0.005865396,
     0.005437602,0.006901127,0.004058206,0.005504367,0.004878413,0.006007864,
     0.006068597,0.003961575,0.004373444,0.005736738,0.006346367,0.005971151,
     0.004508336,0.004143698,0.005917235,0.005945721,0.005663611,0.005689145,
     0.004173332,0.005362179,0.005255155,0.006476942,0.005518466,0.005804595,
     0.005255215,0.005218886,0.006480418,0.005348546,0.00393174,0.004186601,
     0.005824139,0.004984041,0.004661212,0.006392222,0.004789507,0.006273258,
     0.006083613,0.004832265,0.006474793,0.005817824,0.005969613,0.007116127,
     0.005312101,0.006506525,0.005362965,0.005518785,0.004816255,0.005668176,
     0.004682616,0.006291432,0.005067838,0.005913364,0.006690338,0.004835613,
     0.005589769,0.00397309,0.006567525,0.005163864,0.004301727,0.007972619,
     0.006863901,0.005481582,0.005045412,0.003496388,0.004042352,0.004841751,
     0.004770173,0.004351568,0.006867186,0.006254901,0.007229208,0.003633286,
     0.009459034,0.005962066,0.006214779,0.007383368,0.00728779,0.005501827,
     0.005395015,0.005873356,0.004612733,0.02148395,0.02131285,0.02751461,
     0.02127632,0.01751465,0.02741065,0.02484051,0.02548882,0.02058246,
     0.02019224,0.02497798,0.02679733,0.02239665,0.03176026,0.02096408,
     0.02552303,0.02483728,0.02085915,0.01972636,0.02068756,0.02633188,
     0.02372901,0.02452951,0.02057775,0.0234146,0.01745899,0.01113055,
     0.02620043,0.01461315,0.02545724,0.01882479,0.01259093,0.01833596,
     0.02202584,0.01920175,0.02964062,0.02530249,0.02864116,0.02374945,
     0.02694483,0.02600366,0.03436993,0.0249644,0.01833275,0.02265302,
     0.02180906,0.02558353,0.02631445,0.02571973,0.02250206,0.02026084,
     0.02783397,0.02339063,0.02240221,0.02610845,0.02421736,0.01959303,
     0.02399974,0.03244672,0.01673148,0.0207908,},
    w = [==[b8WOhfKMh5l5lGo/h2oyYIil5GSQL2ZAUGuNnolXovgtToxCg9fjTGSoal1pToRerDuIWnZDAXZ9fLdcQUi4lHdvd1+Kdc6lYMWiiZiagr2AqFaSeKbNyLx+cIaEmaNXdJ1zdJKApno5gIJ/P0nLu06f5YzY/JhnoY2MWn8FTpttgYh6yXxfnZuJYXOPKYFHiZ10fG+UAV1VgnGOYn5hgY+Ai5qHjE0/mnWVgWhfiaCTkFplTlt0mjmCnLaXg2Z8coh+dnpcaVGhj4MlSLlXZomGhJM+qWBcV2mAhnaXZFNRe3uVXn5vW1pzknJennl2W2ZDYoBcf3dleWF4m7IuptOtdHV0ipNUSkeilaRt4kS0lHlriZZve8KOUM17S1umWFs/a61ag1mSnIGj6LKeHo9LsVF9vXduPIqxXHLYnaw3bZXIZHtuHZybmYylo2aexIqLp4YzbHVyOnJj5pf/Zk7cvqCjya2NlbJCw4KihbaLplbqUH6mfZNmdlN4OA2WbHKTkn1vsk9nipSxhp97yFqVmnRxl5qcQISieGeTmsGBxKqkynNcqYiuAXVul4GqbGFeM4pyV32MSmKxaIyQdnl/WMNdgplcNnGFaoGrnn9zc3qCw4pTh4essaFIe1OIeXVfkVCJY3GHYVWLiXwupWGHfLWemM98pVtvcntrOLVfxqw5O6A0UkmuszJENn5XfFtKPlqPhlJ1fbjHfVhsUqlktplBbnVuU3NcmlWagng6dZmQqJejJY9iYWKKQGy2epR/d7a9mlE1dtelRHxlYGN1ojCyjaE7VZfZX3SUYWyWyV1NlaNgZE2Gp7ovm4d3oGKpAZlsVoqNYXmUeqqMWuFUObm2pHZVRFLHoNzEM4xQgJns3WvGVsKmuXG2N6tEo31Azk8B6Er8bk2NYkt9jJeYvZhacV6JcrmUkR3gV5N0w6RimTNhwIqe3YTnq5nO+mXFx7TsxGqcsHZui6O5w5uDk8suZy94wO8XoJWqrlZunIJ3K5RIrJZqsUBUwoCkVaeohqCASlpboIqC/8p6c1cvQrGizaGWmrgvVKRHKV4UTWo/JkGMsb+jciRaZZBjrJQjnKxkI25uf3tRR2OMcVKYZalslnxuVpoapJOEp5qabpDZbMBwDoCUe59edFd+ooGPfLKOlUpCa3RuYLvOp0RwZqSBu3+gZ5Kwk15zqYKCuzOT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fppks0eXVxdpLGB0eY1vZ0OUW7uWaVxBbpWJeZl3c3cacllGWIk6mIOwlZCDkIqlQXczrlqGloiFXo5NxXg335tOSxGvpav1Q4hCD6WMa6ZSh8rMZ0ljUlZyv9iTBjlVcICvRw6dbl7Ol3qY/3T0tatZTpG4g56Ef5C5jolkKH06a4CibTTK0juEToF03tqIeVytZJtKiHi8UaJFmZox1l+IbEyBsZhhQL3DXDWzpUaIg6BqsImBcVilbkkBc11CVYGGppB4ZHCRZZFpJIp6b5p7gG+DWmJmQnlchmGIZsbLg02BRmN8Ob+qZ1BFb5OEfmNvm2Wokn/FyG9ucHJuqrB7Ta5Bc0qOQUGAl8KfaM+xOnK8QorJMcxRvVuTWp5Um4fCXGwqX5IrtqpVaZGDfo2Ubb9aZ6XHYrj/WmieZYFtp2Z3eaRWgJ2IM3Y2TqaOaH1Ch3mnfUhhf555hmeVUHm0fIiCrlRkHGNgQWtieEA/hXCnf2+FaFQymjpQtklfQGV1bLCPkjljb1iDT5VxrqiBnarFJ1GBR1JIkpalmp1Vq1u4RKhsXGm0i2a+DYduZI9Bl3VZrXCLn3GOrYedlW+lmYEiwVRzUXByYGVoVJRBcJFaVEtvPF2OAYpxi2kriYNsqnpukpd1WHVnlIGEcV1xjF+QnbzRoa1+mHR2p3STYlFWSZucho09pZdlSndpnXh8ilhzmaqdQZu8VSOXqmpzdV2KS5+IjHSAYm5ue5eReZdGiZt4oiswrIVXrbmevH9jd9F2/7mxrWusi3NNfpMvY1w9Rc+YaNmng9KNgdhvM6Bhgi2ikrWLmGE7mHiwiINVY82AYYiedG9rZnRfRnUbbHvcZsqMW28xRX2bQWeqv456b3uDVYJ4lWTEz29ms0x9dmweeFM/rTF+hO2MSG7Ym4ptilqRk5VmX4eRcUOGaohte3hAQphhpJkrmpZ4pXeAabiHhX8Br5KlYKpwclVkm2JmcJF0lNKld5dombRqaMuOboY0lX2QiaZ0iGaHgIybgJKPPDoxeKR4inrAZ39zi3yhXn5gZzmzc2NaeW9vgHduuFB0hHVLuGxtXmGIXFo+esJ+sXWDk5VrhW+CboGYdaCUga5dg3KPnmO1rX98gVZdoKk6NyfYqHF3uHSjt5OegNR5ZlaWWXeJLlufcJ4rgam7c4Vqa3AyncxAgH2Dsmi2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aHbDcNHMqG6rMrSyfmKNmFCWKG2t5qOPpb+HgVl7uqN/MHVeVIiGYZCTWmuFdGOTSVuo0mc/8HmUy7eJk6uXoaGDf0Rtb1pUekp4e5qhmqSHiGKCqUBppmynoDDApaGZnohXNISmkUWgPjysdF53hYJcYF9Ye3p9dk5vNautYKmGRHaSk5NoPHBfg9J0apNmgloBpYplX0LLf4atvHaKkrKoGF92e6C9r/9yoId1lj5/rOibZq9wqq9YyX6iqmeZb2eBjnTEiUiYtLxybYKqnqVoe7WsPh+nW7Sxcd9Tl6S5fApIVWBOc36ccYb0eV3CYX+aeWmJTWGKunVReFeJm0OShclgZ36edpPCa3dBTXCUmUnH7oT0YYNudpSJgZJ2qKJzTYBk0MVPMKVioyB67ExnPXN9eaeEeI6jQsqcJ/Q9RMiPrKV0hKV2joJ0YslXkX17kbJ5S6BvGH59mF2EZogBZpdPhYYxhlulWfdsa9eTu62HMXdZ4lG1TXGAimtFSoaTYpQVgr64izTIf163bI+yg7qscUB2oKOPc42D2f+QcT91yZJmqKXTdoQ7t0iubelR0Z9Qnm2DYImQ6rJzTrJJpqOEnVN0vjwGaHR1UYGbaV9IqnBvx5JZplSfqpaKX4VnN2CwjUiU2XFf13m9fIVKJy2zryKuSG+nUap7r5pHdJOfkmKKRI5KSpR0E3kuhnKRmHWCYVVabHm6e2fYnI6nMyOqk39xurKKsX1uZIVsUqGEcnqHbp50tmipkp2/fVyXsWVOkkx5tTSruU11XpxFev+uT5dqoXixfM2d0HbFS0pUJoVceVOReFXpbFtpjmtDZmliQFSMZ4Izr0tVtGuIvaetdSaSbqGskapnv2JyupeTzJupY6RuhDOCb8xyjVhnF6K0ObrEvaKcV+B5nE7F0tqpXX5Ol6c8rsyEpYmVAbSKk9Q7S8eWfdaF1SUinNtdwXBwXJFCYL9ovZGznTVfNn2EgWW5eJe3tsdVgKBku5ZtUs9LsUuxlU5Sj2Clf1mXxGitfYLiOobW2XqgUq1PdruIv6FTX0ZpYJ2vAaRTW7WvmJ1jiTVpuKSGQaa8gViePZCvgIdRk2m6P+FwrJmrdXdwM2WDsIfjWoOjj6kD3YCbp6mgTT+Di8pphmbNoavMX6tqhMF8hmtybnCaro1supKqf6+afpmHs0YwYIiV8SZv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alnnn6aanKOocJFOZbPBRJxanFpSkYtfW2eamoGko3QtbaZ6dlhRRqw6biBBYMB3rjw6rWmXN4mJnYnTsr1fhIown0iqhW2kmS5nglyZg428m7SDe6VxYV+oRzOwi7wskps+xo6JV4c0pbJVjHVFlv+Gx1po54rQU7V6ZsN+U4FneGFmkJJhbKl3hZ+AnY0BWJc4YafBq7osjWi3ZruhXHWRbd6Nv6B/fuczQHarnj5itIbNYpnZhFDAr2N1p7qPelE7xaC/t3U0S5GBEzu2bsqTSKdveExWiFmjMmVzrsKkiG9juntdaHmKoZfYUF2xUHjqkaOafUW1fdI0VCXIncWLk35MYG/KqnuLSqDNl1uohaI2m0ZKNI9aq26AlIyDrcFEvV28SqStiInJX0GhV+qL2qeAQ+NpTaJuja5tVoikeqaU0Htn0Z2AaNqXVFB/m1lQSHpITqYmklmchjwqk59cX5lIhGheW6g9WYObfHGUU3Z3XTDfbHexoOGWAV+8Z28wU8eGONJ0bo0Vg7p3R74lm5SabZt0O1Gdmc+Wfl9+i23LnJx7uqQ9f2F6jYSEz5cQf45WoneLupLCe4RQdmh0QG3Hi0tp5GOFdHEDWodvsZ+Ka3sBfnqgY11M4ISlzWiJh2B8bHF5cEhafYvEWoalsbRperSdbDxFQ1BoaqeRo718d5x9sZGKY0x7e5ZKa3uhW5+NUVR/d2qmqYS30WyyUo5rhnyocUGccG6SUpOao5yoe2iRbHa1ZpL/k5mOj1uWbp1naq+EraGGuKekip2SfJV/bEB4cH9ciUR6VH53uEmWcFGVfWtUoF+UgnAnWHZ1U15sm3SBaU20ZWudoWuShE9cslSqdZbAcrOJt43Ga+21iHVNOZFsDKKRS4KItqdoi6tmj6KQ17GJcpqFv8h3gG9HTnieeaOADXlmNsZHkWdgm79Bakwket+SbluoX7q0I0EOan9gkH6QU758mbiChXyijmaDRoBbq5eKWCSXgmS0sUlM+oqmNYWcn6X/c2XQW7aIMtVjgVI8tD5H1l+sHYt1j6utt4JmNVBogGiqVIAMfV2ISabqoJKBcZLUSjF/nIR6Jmdsh53HWniFdoGZfFhE1IJ3OtGMC5u/VoldY0Guj2WhiIl9c4Zpe5JyWHnPg5RkPalqfFZ0dHmcsWxl/3Jg0nV3QRex5XR4ZKlTlIB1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b7OBj8SAj5N8bm93mCtEYFCbdGXme3JeTLyawVp8X32qfYqj/3ttt49bpVs6iE1zdoyMuSxfW1plUWCpl1LFl0eaijmvuN6Lh3JAiXOSMLmNpomF6l1tsVpVWjCgl0dSIqKHZEOKVbeza3iQYmxnZn0Troepc+pbpo5xwH+DY0W+4I5Cb4XeiWalXzlOjHmx02S3yU6RhtBseXKKr1u3SHW5o4C5oqG4t0NYYxnYMF4up1mbVFQpm72hSWyguDZ3vXeKUJFcdlRubnSoNWlMcHh6dtOMJbx8u1I2eQGOaWYoc3FInYKiqoR7fnvKfSZUrk5Hrt5t1p1UaE+rwIjdP1htiWB/sqpYqsObZWI7aWerk6KVr7YzPoVesNyvg5xdXbWLXZqDQG18LoalZrxsAajTcmDAYG9K4FBozrZmh3CTyixDov3BWWBcQkgnfT2eYIW+QOR0XX5BWVdFJ5JXbJLmUEo9sazKVquZhHRYLZiOb6V4riHucIiuaJx6hphlRHh7f0C0asOVvGhzSduCc4SPk1d4nZNnRoGaVoSgdpeVgJlMf8CKco2Ehl5UsWtxRohucHylY4xhZreHgl2Iml1ChJpnaW2ahIyZsXxRgAFwk1aFe35gdYJjhn9ciYBpaXWSe6htr42jbIxjvYF+XHWTZl5taHeIZX1cdIZQV16IqZy1mq9LYnu0PnOAsF+/3b1fx2SaYVVJuH54x49hsKuUtpKRLHWm11WVyZxvXm/aVHOrhDzbVtEedJWBhZODiba6dniJ5oGGUzc8e3p5gLCPbsTurVV4QKBuVmp/TFaQU01Gsno8rhNueo95Idt2r2S67IlcnnHM0JN5e+L/F2dsJESDj3TufnKMyG2bqlJmSOVufCS7g3pFZCqZk5+wfFOHdFusb4h2amqxX4qIpB5CcX97gZjCAXWmnMGzmGmTw2dgFmtrqmqxhM+TaFOfgHahKW0zY3+9UJbmYju4ba6flLhwQ310wrKLLV6Gkip/RqtYdoVVtYxIpj6IxFqylpZfaow5psyFpDByMWtqnJSry5SHbWWIkLO00qRTmkK+iqaM/4W32bh4iGesyHZraqYmTGY2w1vXYXHFyzFjyVeWiGKyNn5wb0FZimKReiWEu0yBiXZKRFyNc2uIqCjmdHk+RpacWWyVa5CJsHt2HYY3q5+aZY5h/8dlsM3RlRCeiZlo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y63Ip227dIm8U75whFQ2iJSmOw+gf3G9no2tPJtwSX86e322Z4NKEphpraBXZzxaYI8edWVMiLSNglWMS8x6nMZofpCLeKRfXqGFpXBpl7GuzYiqopC2sKJZgIGSeX+4SqhtKpmOpWeXcb1eaZYjSoVnf3CkiW1+sImNZFKVlMH/VpeBzZaWfM5ZWYCPbZCDlqhhXqC9VMJqVF9kc4hswtiPaaZ/arpiqYmsO5yZT0R4v4uDhNeQcLOXnHZ5MlI9dLJvlHmafWeHkomafHl+tXlkRpndj4SsrHysLoWBgYmek5tIxI7nj5iN3oxgm6pFi3xwrafhi5ewiWJCXp6hpqFhb6eMjM2m2pK0erWMuHB8rG8loZanVWRxQ0iIgVJ2m1SH9lptk46mctOIAVxIeXJtXYN6fWalnG9ckH+AenF7RoFgV3yoNURRV995XaCKqnpxg4pdfqOAbm9gqskwqsuzkmtjwY5pSWiOUK2Bg0uefouSfpape4qefaI8OEWWz3xBcLCIkauLZYRmiFicc2CrPCR2gIKbWXcrfnO5iKdreXiyj4+Ampl/eF16X1ZhUZVbi42CaHZguFdKl3ptRSKOhY6NZzRuYn1PhIlCg2l6MqsBm1mpdJC/o3e+iHSCeYV2lZSG0IdqfqaWKtycZ6xpd4i3zQ67kYo4r1iittN1dZFFxZeFaMWc0KKHNdRciIUwZJT/hoOcW1Jir2NupJ58a8B8NZGDgLSoPR18RWRaaYx1Gno2aIRnXopaXjSLVn5ZeFatuUJ4iESJaWW7lsaOX3+buIPOjZS3fZZLf6XSh3dMgcycH7B0/6aiV0p8RmBXXaDEkTaJdSuTeLWMt2hLbG1yqq1qssPnm3OI7XlEc1mNx2VZ0WN+VU5dTpeNnISLgnqVqFisvKR5N5FdR16aYlGxpSN8gmtTe2VpUo4ll1FcPH+sIZ5BR6VgW2vwZmKbOcIpa3xHO7tEvJa05mW1sRBUkkCzo4x9tK5Pa3a9Wk6yuZqZz4lifmFndrvVemCXXWmBvLCfo6GgfHCczcBvNxrJf5O+cxqKbMOHPGFnaDjPXGncLKiX/6O/ejVvcp3Eon5EJVupbfO8WpOApX6Jf6KNaHcrdouLU3FigprBWngukXJp4HJ3OivAW3+hWraHLM6XtEbEJKWhfZSPPHxRWmfAr6yt0aBCorKGabWbcq2DYOujer6nfnyDkqKCfYBpPPKsAXJvbk98cWVq0rBELN2Qamd+laaLgG2ifS5onMtvW4BtgtzjeFiAZp5Li1Scqk+Km0qjx1eVecnOqlyRLquahmG5vFheDI4+kraWfatTlP/jb4GQh027uNyXqr6lkY+KsFtTs3pwSoDQZoexqIpO1UGl1E2VdJZ+dJ1ObWxBtJxQWyuOTYWNo4SabqZPfI6nkrd5k3Jhx2OWlnSfV6GKLnN9p+lgUrascK04YqJukk9Uu0IymJRzs6ePa7VxUTeSzT9yqnNVnIxSatNypXadkmt+cnTYjbSFLg5ITluHoZd6qK2tf5owp5CbYWyPibKRpsmno8JtenGbk3B/aJpxjr7/m461bo+EcYqZg2mXglx6eaCJol9ajE5jfJ9+UmGxUXfGhGa4gFRfbVSFTXBzdnJHoGp3cklwf33DfVNYdXWMnZCDwk+MtX+zkVFpT3tUU0l9SFxKZ7tdhZd3oo2NrpKkQ5WkiHJiYX2+g3WdgHKTdFpaR5+JXJ2oYKBtuum8WLVrh1Vclnenq3WIaZeZMSiBfL1Zks1dXIpjiKCMX3pHtIGjelKdAR1jgo50ZouRoopCgHOcn0CrmDlciFGfRl5zdmQ6cLxdfZp9Oy6NlMB7v8VjoJeasDtSnINpZZ6cZ4OWsZloc3aUmoaN74WcoKNrurx/tGlqumJKfIV0yrGBhWWOlmyfelSxkiuZmZWR0HSaZKl6WY8mH3SHjFCc3SRTt3GTdAEsdXhgw5y0gXdpR1x9RLVkSdmfopGte85dV8q6UWdJbCohymqiui6GhN9saVCmmYqBR5KjnWhvmylgw260gnZlnqBjolPScr7/e6zIlMaia35atMOHn4Wcdz+jm5VzdX+JmoOtoVapL5uvVuaKV2sEYmaOYJeUl0J5SI9SXpWJdoUHiEJ/YGuwM3xidm6Hgl6Hq8mPe84bjnxwa25mkidakFHJlammcX6AkJxvVbpWoZeLbV6Nn3tsh62GkLZuepmhmJmDgpCBhHqEfaFef3yYkJh6UWWHgZChaJt+Znp9omSEmaNuaYGitIlfpX58kHJbOnhwgomaaItbYI9la3VoiHxga61zdmmEsDqWloCxfIWlhJh0ecORhJ2gam97T6+mjP9xq71ohMBxZ6NvoVWjnV1OpVpAf0rJbQdnsmCKX9Gl/7aXiZxrrWpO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Z3xJtC91ZlFsToF4dFyohH6PiTymsKlLanR+sGuWPa1uynqPfWpjg1qTZINigiJfdXBOeX2ylLeJUld841pSpQFszZxiX76fbql3op+VmGl9O3CWUalPO7Sfo5aVicp0MJRbul29jheDlJ8fZrhcp3+NwHJ/Jk+Bg0uKaoqpj6iNkcGWaIF9hoRZa3x5kjE4bZeFc412ZDxcgv/DrKhlwpEFYXQubVVzTX5JlmBnnpx9i52h8K2tmmuUVJkO9se+kbt7q3HZiK15ppKEhZRduzpdZzk7UoHGZz124DSPW5lhWb20JpaexopEAnmBmUIzSY2utFF/c8WFsnmfmybnM3KSTCaSXHRWs6envaqLfszqaLyNJkOafpypn6RyuEdVoGh7W5a/sj6YnoWhaK+EbZnFyEO3bqC0kj43eQE1f7GlLGl3ksMZjJSHim60kdOCQc+qYWx8ZKqhfpRhd1myl4Bqn3NtuWaNpUAlhcWDtXiIgWSCd31ejVmmeZ5hxVqlcmg3aXM+iUerNXuN/1Zqc3+ATrg6e6VFuVuUc6Nkn0evr65VdZajl5auV3YucJE+YFm3kI2YwG9wfKGcknmWb3x+X61eiKtwr1SlWJ6fqkmokqOVdZG1YnV8iscRqGxteX9fZ6duoKrF/5lYZIWGk6NmXFJssrqMXXFUW8d/TGuGaWWcTZirm6JVYbJwZXRFwHdhkaJaeIemiriOa3Z0c3OHaZqoc3F9QI2mmYGVdLWjjJ+HQGGBfX2LjKy8vp97ZVSajIddf5GDeE+HpZ1lg6xaz5NtVZl6W+paiv9zLFlLP0mMdIETwaTJEUbOjVawqZ9JcUCiOjyYfY7tiMFBYGaDeeSwrlVXdj28gpVpMJpBZ0JObzK0lL/Jlok8SYx3U/YjWGsNpdORpFW9bVmFtpaQdzxOXLitTiuUTh9imkuFlGFkfV+g5U2heGx7acqpuWtzqGqwRVmaa2CisVpooki4g1+QZGGqgJp2QqKihKt2f2yHb8VrX0iTXTk+ppe1X3Fkr6WgqP+iZ2ZZlkpXyFOMXIHjwJBqmI2oZ0Bdf8B1gmhytEBptZxzjYammFl0gnGMnWuEnI1KrH5tj5BTu6R3iYNUvZSgbJlpeX+ZmmLTsqPGmXuxhJd7n21Ukdafp66bnJE6n208iGjJhHCkzGxlJWeBq15EmZ6tizaLapVUcV+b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n0POp8zcliFrU0NpjoytqKKQgpaTWJ+buI1iokNMtXZP16UwmJd2UIpkO5ij1jxbeWJba0gsprONYpJXe49rYp2QKIOlc2qdTTwwqlp0uohGkpb/RWV/m0aRU6J8sWGabE2sj7iNiqWMc2q3R6VLt6iNiYV6g3PFpJHcbZhYW2x2UmCVR4aEp2huWoqrX3bGpDN+nVeHbn+Cimxju4xHjotxk7KgdYiieltfPzeNhY+YrHpWg22LY5Jvhq8kgnuauq/ah4m0ij1+rJmkw3R0i1BdnUaMwCF0nZ6+lky8sodkbKBhjTl9dFs0yDSLbXV5jEjPWINjkoRLKmmlxHojQk2ITpxMXXM5trM9pMJxVk9QlXqb2R9jl7JDYVQ2uJOQcmKlfkd3blP/I29YodA5n0qIYo9NtEW/lUBGQL9rTZBCWFR0cIsgc9x+rDRbrGatc2CBb5yUIm2UnlWfd0ltiHTAb1uwrJiMg6eRa2iedYKlvJW0WVaBny5xpZyFYorKh2GtiGOnZzNinYxrYcpkVpNwjaBzSFKWYIe9omiTpqhxe29Bp/+ocINTtL6KMRBqfruXj3pWUY15a2U9isbbp3XggbuAWIpwnKeUEnJflWe6TYdkSFp72C5kHItIsi98YHRftIF5/1OssKqQo+9yRl6ri49ho7qrn6l7mTmLXIOwk8TCo3+9w5KMoERMbpvGTa+6d5FWpHNck6SDY6ZwTW+sPWsOaXqsfl9wRn9CnnVPjZ0WXbB1rKhEV22tdhLKZaVWiKmfc3F5L1CPklyYuVpSPl2m5HWVo16JPpeSjDurm3iOYpeTq68ZcIGNlmXkhjx3MI5VAap1jZw5ro2cQXrMdV5OWJ5OZWRKYFEnPXtKi4lTcIZnXpi2pXGfps6gjIdKvI+VVH+LU9qzN8ebY1Z3ZV6WjlyTgGudXX5ysHMpqYuXdlLUaJx3bqFUo5NYPzyjg2qRXL+Qi4qdS4RqaEmIWseKi5irn2p0XYpkm4l2RWuDWKJwsJxmj4yE/4VJpl2EjHqYb4pWsFdwjlBrnIhekGFmbKhFTMBgc5SY5n0eg5B+kDQThGp3hFdwd39NdXVfuVqEhouijFF4nVtYZZV+qMmJgnEBkEZpJnOLYHCDdmw5TW1+kpZ+a5mnZDqvYXd4jXCkbYF2cFM/k4WPWUSKV5+FfpdRl2hvUkxxx6SVc3RZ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SXlugpKSOlVKbHJui7j/hX2QMHp7SS3jKjx+USMzV0l9ro2SeENmcUPMVn92gIqhk7qGTqtXZm93pXxylJBdhIxaf0+OwIWpdGN+0o53NXZ7pV9AkqC9gkxQVE5qc4driImYXG96onahT3iPmKM3vplaWnWXW0SFzZysdqKUg51YX46MZ1mNjlxujF5XkKeWjv91uJJrcmVPkn+iWX+zyIiBiYm3lkVjSpeAaH9TkVOl+2j/OGltKo+To6m3Hq5hnUlfndWiZFqio5yXw3KJXlx7gWqk0EURXL1hiJNmTfWRnWRBaLTLpn97eYYnppzZazVFbIpze2s6eGd2kNmAsHuTXHB0yVkFti1UQFmXmH6VxkCPelyXYHCLytFtVqGoqHK9tbSbgmBChaV7XUY+zHyzuYaCm0s/iFB7t3+RIbBvdmNpaZJBaIw+2buJl2eDo5aAlXOYi0q5dJBsaICgQGmKhIlEUX6FwSU4o2FdcMNvoU9zZlwmhzdAfnNWSYnYu4OdfWpQW27/gFFkmpFuw5iRup2Tq719avutS4CatotSOFOMfoVtfEJ2NXGlM05+e3GF0Hh3UclZ5nG1mJd8SZOnkh+JR8CFK2mCXGzYhkE3pVJVUkhvbaigQcxXbmcbUWaV3FisXbm1a2tTzIFMgqshtGtPfbuRiqQtbGCmI6Snq86/0X6Nb5RhwqGlBmqaeVPEd4QYLNJPMsAzhZtljEn/PH6CFmFbc6KBopOmx3CumWJLpmadp2mDdLByglt0WYX5pJOkd3ilhW6AcnP/gCd2fWykc1mmZmFDnXh5iqemWaaRqEm5rniuhKVPsVKckH1miYZnwLJGSn5tbza4hJKWuHxsMmJ0fq1mkYd9RIKqW21oSXJtl110DUxIf0maK7lbPX6Aen7q0oCksWdtQH7mVoKelsE115jC4P+4mWasielnXndmmsZWh7KZOIa5f4yv4T2JwBWaj7SXdYY7iLJegIiyg4v5jJG0tYiBebFVO1ioU5vmrFKdVHtKZVGShJNtezb3rHfAvFw1eT1hVklxuKs/k5i/r/FQvYLFrh3js5mzhqBjglN4gp50V42BcoaHtId/MH+6PJ5okG+Mm4Ow/5yNeWxlhZ567ou4fKhYZIZ0iEq1q1CkXKfObW12cYmmdGWNnqE+hIO1YH6S5WuGjXdnjfZ8X26snumnzzBJk4Ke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k602ldCn/lGPlqhoVIFxuZvYIRlOv5SBf2mufpDGhL8ozJiuZYSAnKFvfSrHQq2kfcMfR5p94olbUL+ObWWWSrz/OJtljqyFl8g/TYupb4gifN7k4puDX4x5amiWfWWprVs7d5yapKHPzL2fSJeOlo7Nd4Vl/A2VWFmSlGqRhG5kxJ/Eq2ZciqRUnomBZqN1vXd/glqgX7Z2q61mZ2puk36CkYKobYyx2lNsN5qAhHeWrnSFjHKEjlByjVtUhJeWd22Gfaa0iUeNXZJ/cZZ3noVtjHWMY4RYu1xzrGdplrqbfpd2hmlpanqQZGBGjHyKaJ6shHlOd7KDi2//t418a3ucap9ejGJ4YpCxg2RVYGmgZuSNe32GXmeThkpZr3eTnGh26JaOu1x1XpVuoGSaUMCqb3h3c5mDQLORRYVpU2eH1XdFtI5irVl3iUpcuFeEOIF3AU5UiZiLbWhha6uWT5uLoJ+tll5bKpuMhaGEky8+jWmuV60od6WKJLtmhla8S1qse2Nzm2RiG4c2nX16f6Jbc5XcZFX2O3GogoyohJ6UmXmliXKUdq1rV3TFrU6EoIhtwJWzUzHBcR9oal5TQf+qIHBtwqJcgLGufnKKIZt4tZD9dJGOqk+ZdaiFioBRbX2Ejm6pdLBcg4N0WJxjdlF6mMeFhXqCc5lftZNzXm6VtXNYVqOfnI55nKihUf2eMlB5fJWfpHyadYfMvJp4lUl0r71iQY58dWjUUH9bhEE1nMhlXqa8iY1ekZqLYodsmv84oalwSWdOVJt0a45Pjp6ebrmvoZJcrz6onGCegIEur3x5wrmqlGh4SYKWkK5YPpZ9kJgRd5Rsll2PcoCac5B2Uo1CqHKcg3BCqIGhqNSWXDKdoItK6GuIdH4+vZaDiVdvGE6HbFGmYHFLa7Njl3u2d2kdWhGdmJp2mH/PnKGAf3d2cpeJkGiIX3VyyW+Yc4aGNZPGiLU0n29gupcnRYJhsYKeRKiJroWgyqGScmZya1yajFKZzGNPioeTlcJ+r1/XLGdQq4WJfZy+UGSM05BnvI//s2+XX2Y1izZ/64heY8LFb2igyjl5mpMBhz9fMTVii5uz0nOkl2OrsbXEC1W5e1urjnGs4JivcnVgzYBip5tEk2TdYbaNxde5Zi8Sj9ygOXlnZ72Ou23yY9o+yi5yS3qviclcgcsuMsZYRaNroZ5uadGLkijFdYZO91pEgtAZbajBq1OBTHWVa4OynVJlU1+XpYVmbYqCp5Blsbd1I62ChKQvZrGEWmi4nkOYgHOMVGd3PqN5X2lYSVU+/399SpehdZGUzLZRo3lOfnCR1U9XU2pWo1+Cm40zZD5OU3V32LCxyFbulF99cXC1kWSeqpaXUo1obZVTm7aWiLe7WnVeY36pkUSNlYiOWZqLpqdzsnSUXmSNhad7SWjoSIitUXOFXJdmoLSZbHl4c6VPpamCeZedY05Ysge1/0OdX8lwtJeklYJDdsK9rp7Jx4VqXj+fuzClY2uJcIejY8drXJ6XqD/RuchImpKXPmFZmD3TmGtcf5lBoIRqY3NmbcecYk6HlqqKQ1mKd0avq0KajVnCt9dRhG41gBCvXG+FTZJ1cmWbQ4mBipOHn5jSS2//bouEdXymfDdvK3djdJ6QazBcnr5yq/l5jOOcfFnob8Z4WkCinzg2hW1DUI2arX48Xnw4FUo9ealNlFFOM2iV1q5qhT2wwsOQn2epZ7PElaRnWZRreOuFcG8kgH6M1jhxlVtsYKamuENwi3RKuUR1YpFqS0zMUKCfPO6Wa3Q+SLaPSKeUnWCafXlcsDN2o5qigf2tcaa9l6pznaiHPoVHbwGfioV5fC+NtIpfmoKljJNqpL+fmvFrUSO8lSQvfa1hkWFkmzqJWqaFXbB5hl2RToaO5DWJga1tmnF5hZdeUYrgTnBMzrxKFl2K14dfVUTWh0WuTLG1aly0X41+upWbpZqNZ2eUgYWAjKCWs5hqpnc3cZ5jl2pd1YtQAn67nq6Sgq5Yb4PJIcit04jUMHp3qXy/in6Un1+RvgmdQaCcuZR2e7CMZ66PhW22vW2EZWS9m5dsknuh/7eV0BXCjHRmeF/mmG67bshiXbS0n5VPt4uMSpt0oX4ukaqRVHeCgW9JjXCoszosvv5Qc1QvhIiWXmaPekSUqAGqpuS1WoDGkCq51ER5fkOmWZh4iamas4yEkD2gdsmdiR6OlltwaIewrEqqy5RNbnJCtutsYoZ042GXrIuxppmJa1aMVclXRlRabXxKhx2UZSd+4rqqWEdo4lkwk6qjiqZ1dpB0YBRQF8pYnKKEhHl6moTah8mHTkhvesZtTp+UxXSwpECLZGaZlXNhQoeVVUVKlJWh12Zbi5bEeJyReIrngEqru4ZIUIN/oKhdmYrZiaeSdDt4/0SLcEtTeKvTqntaU2NQcoqIbaBbkqPn346AHn96k36OKZpjez1EimFktIk0rppwcz1bqFi2QVqJJby642ZvboCxnnT1ho43XmK43VOuoGBczFGIa47IVnNwmKaAfXKUTVZsdkF1Xnplsl2XHWSm19JHiqprhqh9ebSpiZZpxod4Y6xly5CdSF6KRP+TNYx2OOFZS5ieSMF5gZesfoNgeaDYYp+CjVw9h3m3x3xbwnCoWl6JVF4Ta5X/fWZRQl+mpG0ul021eHmiO70hNp89Q25Hontu1nD+bmSwK8FzxJ15q1JHqTicrnmGZpiNqPiKlnVompaUimudXTrBji43xq6ZPnBfoaFdiZd1Plm+Wp7NiII9crItTyeOZymifEKBPZ+taYrEIWCAozO6L5luc1ZvZ6WJM6KEmncqUUd9SJ1/YBI+8J5Yi22krGV6rMk903BJfv8JdlmgPX9yXExLT7KmnclNZHtofKqHd3qKypWDj3insWBQZK2coq6SeJGgR2qFeyyNsHOcdbGVtmd4pY7JTYldbsq5U4qUfD26cm+uo4WUrMqVUcOBvFZ/ajWEZXtxySiUbIhshYJBiWBMpHboWpOuyoKBZ+GPSp3hV3p7i3KHl4SEa3o3T5GQeXaCqjp+d5BiaJ6VoHUpQKl5zMJ0cVHHfYJoUHSFH1GiuW+LdqgBbC7cqluma2jNLl6tuHNM1E+AeH2RgklbksOTvop9npKys4a4rpW4EEJhxFyadKXAbnvc3ojTDYCubV18Y1yrS5R6kpSThNp9QWuKVNiakP+Ph3ReQ20KNGxFlnh6SE7CazCXDp9BgJWXbW7Uib1QY4i5mlPQbbRmejN6OcC4z4H/slWtjjJ3rnaU1ot9pINwc9uayGjQW6JZNYGogMKQeauWpXxsi3G3Up2nbIczTtNri66VrYdMdoCJmnWq/7qNxaJ6lHywZ2p2tHNEWVt2qI51Z5uAZ72UpmiDmY+ej1iNU3dHfnujgDq8n6BhsLaKPE9ndoZVZl1Yh3ORs4CPb3tovKdpXbO6X5p0nFy8jIOua3Z7VZqvWYdzlIRzVpxnVGsxTG5za2VRW4xdiXGak5WaaMi0bzRnt25yM7dpnHlTgqqHy2XbE/+/Wl5/sU6SU5rvl69of8IUiGSpvnRQfHlYj4p8QF2A4ZB3jXu0f0GGr3iUdmp61oxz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oYNaXZOCwoCPJ0s+SIGwb7haR4KzpXaRcUWzksTGVYhT0JyUadgwTsTTiKZs8WZ9YWBwa7Zo/6pduWF8qkKomKlumyWSfK8NcD7vkJdTX7OgM66nXqGYRmh7kFiwnKeIk2m+hbpYqiqOsYCQQG5UmDZQOpZoL051kqmEjYuufoJ6qHinqoeQmli0Nkl+gP+EyoorSVJRqbiRr3iDsbGuoNnqgzSdak6BFVhld1Ooix2/prnOX418a2V6oV10nKlHJYSrpYGhRmWUl6TBZwxvhVmeXGKSeDWGZWqXcG2ebb2+iEGdf15ddzfHYjtPuKlWlDuzjI5PwdRwlV6HqTOnpJhUaoHxkquEpIZZVHQamnO/X3pYdmCgcMJbeIKXwHORkYhBynlsn5RyZg6vRYaNd5VOcTx7lGYKvnFSvLMtgKi3bWEwfT1joIdOl6iljXeGWZiiXlHGdkGW/1+2az2+iXvBSVN/nnF/fEaKaGqLvZZ4bp6sn2JiqvhyrX2IUb5EhZ6DgGJCnq/BdYVlkYXLg05ppnZ55ldcXKGKhk6IbIjKsYSGr2homYd1hJpLd1OXwnZ6p5d9g3ebgm1gkGNUar+PcHighJqSgVNecpQwOHo6cE6RcXtHq0GZlK5zSmHEgUCHe11+h3h9UbNqAXa1UVNYU4jAiKKdz3eDWohpfHF1WUuSaZuXZ49ilaFjdniWXpCJipKZkW2Dhnd2kZGLcIid/32AbI1mgY5umWV/qJuOdMCdnXmLr2twbmdhdTyBhlWXlYSCTZGCraRocmx3oKBZqYCjdW+qNFVufqCNgaV9j3tzZW9Ym369eIWwi2ORboJKqnxui4R1Y3xMmoRsZ5WaP1aJZX6gPYQ5lXp6ZKOKd4zSpXx8mIK/H699zIdQbyTnU5cjfnCwk4G7Eu5mmLVKRWhmf7b/V52ToWCRYYV2RVWxZz2wi4xavJmmqGCCb4eKjXzMSGp5hoXgz6GTQWZ8Y7Z7aX1niDTFr4SJhnxoX8OgjyZQLF2qS5HeZaCgpJh5bC5MoSjBgXZknrZzqqFhmZFXKKyQkrJegViWwdaAoJrDVGyFKTyVq106ZpLCgoWfXl2nTIRT3IdRbjeZHL09p09YO5aJtXGidIhxroJqTFCn/3Bqnqs5vTlERIVtpnR9nmqNeZl5j21UQ7ugnIRxuz9sZXmSaZhGYF1MaKGQO05uPpuwWICgfy1GVFDIT6x5g0WAbz98cm1xOJVyuJpobWGIyjI5mK1ZipSJHIpur7dyk3Vo0pFmeTptgqE6mUtcsad/fYKTWpY6eMlbYG+TjXJiY46feNWYihduoJHYTYRoVsBQYVBAZJKRZdSfvnZTOXBfb0Vjp8efpkL/k5yPay9nTHWpuYewkyqDW0t94j2Djp5kw4BwiYRnsa9IjVJhWspWl298foBq2GlJhl5vlbRgrqavd4LekH9uyiJrmJNYh8VdTn9sVmOQuHlsW3eShqhXs4SgoZNZnP+Hh5a1T4WHepK2r6itdS2fkGRbTZdVQ9S2hmFth3uYUn9miHltdSBiQo6KnZCIi82MY29mdnCwe9dzQYJvpZaYhn94YfmTX5muflWDiZewhpdYjpNjmOFUn5yVrY56qlOHZ2movp6al5lvgjpzdOFMnGGy0p2NYGP/nHSrYIljdnCjYKO4rnGZsNtC4KVLU4x9qSOQRqyDqmZrvnheRJCanlZqgFZsiW5nibSVmWxGgX5FuIuPbKmmGyW0n4OUo1CiPJaKNrCBhqOFXpVTh7s1s5yPic1LcaiiPmGAQ2m/UZmPo6NVmHapQ46QWEqQjik6ua20r4KNXTZFqM9lb6JEbpmxmoStKcpu13hnaYFsqltvnUG7c3r/vdo7jmadb5R0Y3x3i7qbMyykfUqppI2Mm2mcYm6Kq1eMfGeMiY+AUXwvpoyNAXxYiXhJmXdtboh5y4YGPaxSO9lJgbVwl6F5onFts5PTwqJcQnirqrO/n6IrbI9qXmx5k4xpy8GMQG9kTT+Tpq/bs4LyeTRtQYmheIeJeV9/jVSYTGpjc3B+rnNNq3aeQ5mX7ntbmpmMnht9r3NQt0stwIaNhorJi3Z8nAFsXle/WIy3hZRzx015CIGJsZKJbYhKKUjLpZd4qnSCf3jMicpexjRrhoyL11VSUoewmE16c13yXpEmZl6MWo9+p51vYuqRa4JoeFiHip5soN5hnTCDVIVfQseRcm+MllXRWlm60ZLDeXVAhDinepbfhIpKckSkuH40PJM3Rqihn8ReemOScmVMez9NImtsAcmtjTKfsWJFSFJ/d4ivxDaowrBGjXZffly8uK+CnHNzXECdOsZJZtR4WkBqdw9MaK1Qd36hh4i9no5xQH1Pj3ucnItmTmWpg+KNmK6YRYuPu2l6U19iksN/akUcfKNzVreJophhjF9bqWxIj6yoYlWJaoDjY5SbVcSmgnu/UpxVo1m0Yos9tK3bRqBlf4qT3E4mb5t/gzZqni7Fj1utjl2Te2zFebg4cY2EUJxEr4a4eYh3mah9AT54k3lUa3hiUquDeJtnS3dveFHBNGxUlEG6zlWtTXeOXnJpYH6jj1zFd42kiGV74aLxZp92mIR1imdbeFt9pDRkl4tpRk5tPn2ToW6Oh1pjYX63d3SwgmWRj1u3k2d3eIV5ZnWOi3iHXGmYY16qoFv/U4pLpc6jb2VkjZG3g3iNacmGeop1aIB4mH6CaVyAlElbl3KJjHjB/oWNkZ9nhYt+d5prV62miV5gmrKzUWZHKHmGTnaklHVIcI23XXhDqZC2mHiWvatb5FSIoYdXpTfEcIBkwIDFsWBRflJscYKBWEwrurlfvC5XoYd2anKRaqF2/6BPd4p+eFeCpXg9VaKEdm+I1L9gWmeXJk6tKVxgoatYUK1Jd3Z0iVu0bat4rll3t3QDd4YiY8lKXqSmG8pYsIdMzqain2uPbHjt2W2HZKq5cYW2NJz/hC5/nqyYe0itbmuHnIGBScewfNlgfLo7TkykfoeCZZ7grlUfg+RVasRX2YZzu4Nmv3lx89802L9kwI+D7XFzQ4G/l5GoTlI5itR7pctSdJKwgX+MhpCyX5QrKojonnafkbzEjoltnVGmpPDboXwynT6Wg5rUs5L/Rb15VZKpZUYIYFNsYo6OXr9ttESvv3JnjCuTsX9fzG020fWovnmWPrRefndwepEhZITXbmrahBqlgrqYt1CPSX2zdJWaSn+RVJfMd0eceWFhloskbGyRXLKZKJvKz9p4bhqFa4JsfGVsrpGM0WhSqXuVrSntcTFSa097nM+ScXsBTI68YbRbejuNXIGqiX8/sHtYcHGWaYJsiI9qn7pxrF+GvV+Zam5wVHyLxKahjUpRf7xzZoZgZmhbk0Z9b1mmdo99jIdsYFOTfcJGpsFrW01nd1BNZJBYi2hFj6lrkHd3vI2Fn5QqlkRYWKrDbNN8inmWochqZXmPgIL1X3V7bIWQn4WfiBdvwedahY+hVQ9MZlm5XrWIkZyfx+I4cbGOfT+yiFl0X56KUoRhTZVzk1+OgGWjb3iAY2R8dbRSWYWWrPaDAah9gba8sIfAgo+aULKXoKKafoFKLL1sbWg06IitaZyNk52EdK9zjICDeXyLhaaVeaK5hVl7fau2gI5I340ziHh2l4SojGKxQGN2Y4qOoH+UZY1Xw2aqk6NtgnGJdKqSo4SBTriWkVZ8z2kwsTtoQpJoUHqU75vGbpNzSEejm7eOfWSKcqRXSn1gAWx2qIuhyr6AKqKJa12JnmctJ5CO24+Ng1Wbro2gaXNmyrmJX3Sayn9ZeKdsY4KRfXuYNHSPNdSUhX5Zu4qRQYp5rIRfSIaqkVrOdFdVhJOkbnBwiHRifTdkbn2Dl3rTTVnOlrusl2gBZUKKttV4hrlf4paHh0h4liBLz2NUknZ7fVimh2udb6anpjJveZt8iEmMpLpwrVvIxXDeXr99fjyDxWZpdrmBQJufWYWqXKxuj5Buk2tOr2h6h5VvnGlU2UVgq5FWMYmQx3EvbHHEc5+F/01vhlKSRrmhcaOukMB8h0qLmMa+ZlPHDGWxhIVqjoOkf3nAiLDcYWyQYqUyoUOTmFmhTYJeWMOKf2J2uGSwXIlfe+KLmmDDwZGSqiRphnKHY41TcnSRF1o6pUflioBAWSCbwtxnh7yJf35g265pJHZifWeYaXxvTYeDN5tefG1al/9iY9Ju2I9oM3eGrUtWipBuoquejoNJq6Sgfae5m75JZ4hZrZMQXWaAS3PIbuJjmKHCpUt7cpB+p3KjVkNvj3F2RHZlt8dzfiuBiV9uR7K+ooN6jrmVjLR6l8ByY0mRRKBcqVxkvV/JhKCSWSN/WoMxi5Omb5+Yg6JojAGouXBuyXpbW3m9Rn1/fWWQRkaBu5ygjEW2TFBqg16Ji35isiATue6Oi4tLaXtJg6HXZIppm4KOd79nr2Uwp6LAW413gBOTz7V1rZJKSoGxpD+FS2+YaEB7U4VYxzu6l62GhMJxnXnqcP9BZE13gbrVtYWEa4FPzXJSn+CMQ4Vy0JKcchrkwrBeslJ2k6ukYhywY1s9dkxMtG62nztRNGNyzrA8gpyrb1hbSLVgUXdhgE5nzK9btWVmkT9bVWaVTatikF5JUVtuTk+qfNCGgFShVnFLf3GfZW2UkHdOdgFejHehh4Zqh36Jm5R7m1qAUEg2bm1/dldzaZeRqG+OmZZ+Y4s/fo1ilImSapFuMpOzZ5WkbaN8sHNqdVR/eIqvZXx/oWGEiFjAiX+TkHCwamyfiMmNiT+P0HWzjJRTgXpdW3SSYYaXeK5aV7V6eJhjWpligWAzcW6BZo5/XI14eZRXQFS7l1SblrstsbhNgYrGXl64NLhSYY1ccU9SoFyhPf9nbZKaZJBsvrZZa5lGnIZHhaNrdDPCgp1zZ6KGtLyBcnODinqxXWeHeFVjq2qPrGmnan9YoLePKJMpaJqmdHJZg4ZqoKB3XqyD8UmVsV5lZS2b1UVVcZ2JhaWfgV53dGliRV+MkUOj/3+US9JLZI5YU61wpZ5+yoiiuD95nVc1VCCiXn1yaWp8j3pug6qjlXOOmaqDe1hmV8J7f5Z/bT7BKXixQmFRkH+EODmnpzySk5qfdXm6dcl2ZEidi3tfsKJASISKjW+cp3rEhohQh4l0Zz1LkXbXo0xhmH53ZZLrcaaTlXOKaqjbAZF0QEd5grB5uhp5aH6WmVKxioh4mpBeiYVfhFKejmpWbW95lHh5XmWRfIezonx7cICOijNlZ6KPabJ9caxPeXSxepaJo5mXfXOYZqqhz7JwdYWbimJvc4SKN4eVmXCrMbZnYEdaeUhAg169dx2xHJZLZk2UKtKDcayz5szpRf3+CX1qdGhrLWZusHTVj4FVo5StU0NidP8wbnxZZYYyXzdt0H56ebBTb1GKop9IuLS8llCBe4RLhGlib29ncUw+i5B7TGjEhmsciyVfZVSQnHxwjnZgnLpph1aTVlBSu42xsEVdc1RRmI5/hGt5QKeXoI0thpR/aqZut9r/fMFEd3JNZoKieY2hW62io3RreFFKdXdNWU2gYIOjlpBkrIk7jtVMlaV4yBt8cWpikH58ZkerjCp2QYrFfGM1SW/YeJFNZ6BNzpM4Tair06XHk0x2izp/YFmYm4+T4YdrgZdsmZNqcKODbqqCmJiWWnFxz2SAgadoaXuRmadTqZm7Y2Jfcmqmg5SqYn+BbX2DgFVyr4tYbnp3iaR9ZD51m1CRY5WGdGlXs4iUjpCvwqWYd3Z3NmqShUBtREJzdmamjnKwq1R1g4p5a3RcYU9Aj5ZapVuqY36dV0Wgp0h1/4VTfIdwcILWeU2W+j2YT76JmnRLeYdIcl62JtJfjFCihS5zSZdyLXiSnZWCOJZJmJkndrRwVXC1w4KZn22waYeSlXuOkr+XlYyZcV9QOEhds59wda1Ulv+bclaiqKN1e59vbt6IhLNkhYx1XWG03a59i5lvXHybzoOXYICPlGmNWKt5eH6LU0iHhrVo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hHJoYkiGfUs9h19mQFJarv9LmZmdTlFro5E7InOLXJA4kauIgW6wjCpOm0p8U3uGY2uFaHh9XHKltMBmXshSU4mSjMLfRZK5ViY9a6RG8kq1c1h4c7dFc6WB27Ogx7aLmjypSW9Xt1KlYoIzsbA4oJDwgqghhZ6rjCiRRxGNibJFQKx/y0NDL7LCoierm2lyN5C0wDCluj9jPa3DcL2Rkh2idQFqUPdwuOGAfo5HiGF+CuS8iXJyVng+TMoynK7SgCeWvhyMrKtIfW7VuySJf8Zrc2EiHlI0ia3Sf4WXiMhtcTllc3qC8V9tf3//Q3pPtXFdPKeFQHopalh6gVZ5sjvbaoSmzkS+nZ2mZ6KIUok9rqOD1YaUobKZVYk/bUqoSGiESFdqLpFWfe3PYY9zrJiRZjMWjbu3b5troqBkh5RUeISwh4K2UodzqcSEgWR/4kqYgoVagnohd8hfZ8U7ymVEUns+m1euobKZgjCNjY6dsLCOobpxnrOnyHKNR6iRkryCl5umlIx6oGymp/99RYV6r3QjOTNigJGGxnyIjbSaeDd9Om+QZa2MgZlaqLyKimdzbuaw2U9BRHJnrDmVanOFWbyZeZp+LRhYkoI6nHR3dZ9xSFiKmVdoZ42bK6SukIl0I3Vqe41igXe+gkZuWqJle5f/VjRjTGqknKN1lWuCjGmafaNWqEd0YoiglFmKpY17e5lNaTvPZq18gB+EJYNtbLCkbpR5bF55ZYCDa0ekRoG9TluJTbLAgyl1bI88ck2OzoJKqFRXLGm5oDtjg8FKQJ2VbV+kjjqcgFOhZXg+m7hfa5N+a4doW7+7kKeWvo6xn5Cogy2AiJl02AGlqHLFj0TIq6t6m2165n74qZl2W7dm0LtrqFyEUJFqWYxjPmWCUE58YoVjSz1vQnC3RlNdIl22fJaWrYtspTaTwq/Fa3e2qYaFZ1hAVqB8a46D2aqDfZlhkaKhWm2JfbpdoUWreX1BZkOkAWVWY0uEWJCykeFal2DMNyx6ZJZ7oZ4oR0u4IqOkoLLJnyuEgmnUWqaWMzc1bHqFvRJvwlGhhol5ULlha5NHGT+3w6dSd2Zxk1l1ZVtxX4M0f1HcRblMPD7DkJc+jLA0vrI5YqyAUVlqXEqXPTPCAoNgU31VmUqazWYmd3OPOTRVlEdJrohcvnX/iZan5m21dI6sZJHUeXjMXdbqJKBkkbGcf4NVok1aXK6CPmKAaqiBs1OAE6V/nHGYfK4biHWGj3VQX6DIjniDQT19Z19GqJGCdjuacGJ4dkxKqzCVYpyPaWXKWpe5v39kZdEui1hzoUebBz2HQHJWXWHjYl91fLg/jwF1tkhLvVVBOFVba1PKhEtGbW1ijMB+mrxlczWAjXaHVVWiXVlWroaXrFjHdZO9Un7SibCCYYheR5yojTmIXkSDop5NW5Bup112mXOEWJzIQkRtmK6PUVCccHh54JV6jq3FubpZe7R8eHlzs6SglXRmsEKEmHx7pWuaSC6Vq7aLwNh2Y3FammqXfi9aoWhNmYdio4hjenqggXu4aWF7to6nclNsRD6Pk5SVmIAqjpWspiaNXXuRULh2QoNyvaf/o3N1poujfGqUbpGAPcBbmD9Ik6OBgKEkZKZva7G1kNSCo4SQrqg9R3uJU7hPfHKWq1eeT4VynlWkeHOEfsN+cJeol2s5nlAxeYVcJ3PXnalwnXa/VZ6Vt2B4g26Ijniacmm7T2FeymeYoMKAfIQTgVGzZa1onD6qWX5sZTz0XZsMzXTcs657aE9zam/YiWaPaZh0Oi5qfZtbg5nOW3xrS3Qnqqp4fL5IwSKxkE1rUp//z5/Gk4esnISGkIpfeSk3gY1jtzSVeYlazEiaTDwBmNhks2uJzUYuBKqIowJ6s4qYWsDflyU3TXRgekGdbzOgZZKhRFeCQFuGXG01c6RSfJRkZzOfX41zWbxmkEo61uptbYKSl3z3eWyFbISqfHBkkrmYfiWVWXCxaMyzY1pORzet05qdTz1tPXdmXSWfsqBFDGSsll2aZYUDrr5aVVdpZplXgYd9VTmVV7NnkFmUfol/BGdhkIeqHx+VmUdOmjDyraltS7xmlqTUzQ4yim48d6Qmj2uIrVq0bk2p2XLNrCBU/wdssJRqpmaYY7hsgk2Jdoxzgp2N0z6Ew2Z7lVCfUU6aTbJ5iJlhO2c9V1S5XaJx3LN6goWNSh4/AYGd1FlMs0OFZlAWtzeCKlmKX7TnyWqUm4hHaUqdqkhstZPJdXK9wJCTa4Gz18tuwgpiV4Zfs5ZaU31Yj5bIcWdZj7tWS3txP1CoK8OcW3+Udktpu2pegZU8vWVAdU2WdLZRdAOYwkVPyFpmd6aImeaclGh3vCuCcaGSb6G2YHOWUqSNml+SsI6eF2g8dLVRU0+Dk79WSdCMI1yQjYaylXVmZWlWZ1uWloZhMZeDjhOPbZPLendYckdG7laGXqx2wo+vpZdbQ25FgIPHgrN67Fhy211/lmh+codaxQFuZT5Yby2epm2Yf199tmVTfE94aZUyTIeFgT5ppTqKeoKQuG1QaIGYn5prq4dYa3b/UHhpy3+1jmVcuj94dHRWilNwnm6VqUBhdaNwmCpsYIKXVKCYfaywmoE+c2BAhU5ekTxpR4Z+TYRCnq2Kb1pltatBVpo4T1R6dkF2ppyfsX/XbpCIsI6Kcn21lWqPrK1/V4CbnB+VPog6eJCeUnZ1m1xlNNauSYZ0s3+4h4Ojg1+RcYOagrt6WD6m/zxpQYakorWOZaONwm1xJZJ4nGdWNU89ndhthLhyZ59wwYq6elBBraWGa2kxcl2kYaSXa0Y3dGB8hI9mkKiOrn1iyn1GbXVxLsK9wolSRWI/IJqak6timozFV7SZZ4ZwjLVsrFtuljlifbxzf7p4mnVylcaiLE52l6OcoViGAVJeWpQzQoSXqVuyk1t2zJCIXaFhkZpMjX9plopEaWUxrYG4nHFtN4VkZni4SouENqRSXFtgrotJSGTSt69kOWh6TWluoHp+Vm2hoTprQGt6tLTxV369koZqerSe3Vydbx1xald8jnZu14hAY8C/im2St2d/N5N1dJdTMXfCph2Dj0CCJNFdq7l0eauKN4uSa3ZHe8DKXJtCeG6N7opHgHWUzGFknF+hgod4J457n4LNXJhMfM86wmhsgXxdfLyvyn1QYqh8mruWjamDiFhRtF55qgGOjqu+g2+WaU+Hm1OMdstVlKCd0pU7fr7EXGaXVddSeatFTlR41lWMY1GtSHuXboNfi+F9cp1zbmpjkaW4V2R0PHJtVHlPYnpPVIqUQlx2KkpumYaLX3CBro8Mej9eeH1XZbyZcpmTuY4BfFijm552cUKSd65GfM2GQao5eVicyELYaaV/cGKNfkVjXnZpNVxnKoRin8JuonpIZWyVp4Ivc25LfsllfVpHdt+Zo2fKkrt1iX5te5CPAaDCdUtcfYWvK2Bkk2+Uzcp0dZlkhnGDdUdQjHKOQ3tncoxgexiMcVeHW6RkSX5Wn9ptcmWALUCIoV+2lq1sirxscZuIpDBlcYyjd2p0kE+8qjhoS1CUfVt4KL6bx1OAYYpahMaNJKSSfF+JcB5ip51QVk8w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gotMvX9bopiyqTl9lnlwg4bJldq5ZiqkjqI/s1VFe45cZ0mzSqg8n3ikdkbNoXhcoLBpgoproH7dKSCbp310DWiLelWWlpqfc8dpvHOnbYyPbJ2tkqKHZFtzPHhRVbh8hJN+TAGT6HyIl7CBc5iAjZwxUXJvgaBweYl4vpq5cl9olV1da3W2p7C0bpdIqptcnoOHnVI/l5KopKhJq2l+Znp+mb5MkZ52qYVJq4xqiFc1k1pGhY5gpqGXkGyVZWxHfErCkaFphI45NYCWhdJFcJ2mp57NVZSP9Yhwgz1eZ5q1g7qMaKRUgF0LkFlsE1lapho6wcqgtGZamm0shJuwU2PfbTK5RIiWTl1zeomSl1LXinzWKkRIy0xuyXjzqq6/NqeTMUVVUXFixpyYeXlpjszfipelVHJaha55Hzpiv/9S8vCFZXF2gV6NTqtPeU5FNEw4QYO2h1z6RISSUBetknuxYJu2ZHR2WzNJVolzmhqQlnxtYKV7tKzBvdREYqmfXndEZX2ChjYpW+tFdUVkU7Gj005hXqxnL6lHX2SghD12/9Rbiy93eFpbe4WNgno+kGHbzGuW3Vljl9dgh6+aobtoE3hllohxinGHp5l9iWmMUourl5h4hy50gU+2UY9qV5ZilqZmZISPq1E6e3hfqoUMs5zQj4SnOIiMb49xYVp7b2dlkn+Iblh8hJ5whoc6gb+Crq2MdFu70XmAfI61eoC/gaWOQnFmkXyBcHOLT3aNiHCmcoigw1t6e46PVpaImIZWoadjVmOD/3BSeIhMbV6vx1StfXVRPG/KWWOUmZt+pYVUWIJL9X96mG2uq7AQsHWqX6OsXEtpIjx8k3x+/37AY7VtY2Fmgm+JR0aec5GJknZcfqtVglybk3FsRFBfpYVBlXKYaMN8h3uLwG9YT8OSjX9qaot2oU2TfZBPfOWgv51+f3ycp1NkSHZ93bz/LrRHY5CFdGuUm5BNh5BWel1ejmBwgJzOPHC2eluoimCiDZY+Uq6AhGR+gtduUl3ediumczy6coOEhmSCeH53rkmNe3l3l553oZWQq7RDuEw6eYFXj76jW5m4aJxzec1Kr0mUe5OMV1KMpnhKpSp0uH+T3a+ZVnLfvzmNVqJVoT66in2TdMmjXll0pq6gk26ceWWFsni2Q6hHn5ddoIy1iJZhdVM4eoJpoMG5ez51lFhWTJ9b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mt62ZHWPm7qQL4aAhHmKUJpmm2xn1IeSf2VteFiljXNsYkhge52na19hsDF5jWi6amucJ4qaN26JpJSsdbClxX1vlInnp4+oaYt+hjl2X2mMlLt8k3CMiFmtVaF1nXp9wtaujVxdQXZXjlhqnqz4lpBomKFHZSFJoUlXdmSAlXGIgXt8PLlukeF3mVCHlJSzXXyIAZ41uqV9NWWFP2CDYaqGtGBhkm2IkE6bVolzbpSVWbqEcNNT0nvNZ2Bk0ZaydHSaWmB6fZioR6xspYKLTVOKXplca2iEs26KOUF1xM96rIpTvGBLb3ldj3OHgH/OuJ1HbsSbkJ1YouCnZ3MRj33/rkdba0syM4m6vymgjoJQnEiZpatrX2uM7tR6W3MiW2+eRlygqNJT1StdY2xiM0lneJ/Ga4OMhX19YE6Wi2KXprasRqFtnsZdmv+tZmubhIycknh9QGyMm0qQlE+ucKCuja3ffGF8UWlfj9B0mNaDc3ykum2CcH9xTGyEfphOlmJ2c4SBjZlmmIiJcEZ/m7SPq41lfXaGaYqRrVmSn2p5mHKcZ5LGpa3mUHyIhquKTCuXhJmBenGBnUmFgm6jekJpf2tWxpDZl2WDyDem0+y+eKCCrVd8AZg3psNOZU99pUCDqbKsOmJeVpaGcl7eEx1hkpOcvuuufpLUwrx0z/+fVTahWEy5dYZmrMFuI/tTZ3Naj59hjBTlzpXUYNXnoY3jW15aZT2A/I57v2WUnnyWI45ewct9e4Bmi4aVanLjoFmAlbNebFzLYWSFl4x1YIWaKZlShKWBg6dXbHR+X7JulzxRXpxJtXWdomeSq8WhcU1gY4ZlXmGheEibTKe0oYdLn5mAeFJ3dl0+WyVDVoyCllj/ZFJyY0lJbnB0xp+NxplpenqIXHZuWEmHg6SbmpibqX6gYm5nYcR+mZhYdWthy1R+dwhcmihmjboVi+lwVYGUTitrfdUwYjdoTseElF+JWA+HYhVhIZlegXdwf4V7tlJ633WppGxSrF/0Y/ldrh9UX3+4cGx4lZyLJIGKZUnlnS1XLzc5a0OsuHBFUd2T3DuU/1G/SSe1nkRdurS/poFHnnradKJHVGJw7DF1jFJhaGKZos5qtp95cT1CYHV8kmxzZJWslkKSWpV6TpKJapKUXHpUhpE8mH2uaqiVZbw9nqxsj27CYqRuwpJbjf9TSV9in1ylZ0x8jVVMWXRYaa2lhI5hWVd1jp5pZrCDlZpwhJ+ylNJnbnqEc421sWiblaB0kZgopmx/V2eUdmNvKF9PVKdzn0yJNHhxil20uVzUi3dbnGjSqKeX3VUtncuLe1WCz56Iwm4+oZWU1scBZKMzYYtYNmaqlkdlQ7qoXXxqgrA/dKlxn499lnWjcnZxp5443FCUDXedSkVHLmu2ouSRaOHTe3+4mXiLf8WtZ6qIcppeUkpfWoVy3XOUxoqlho+UqoSEs2JkrYY5Ti91Zr63mWe1nsGHvV6HbYiNsIG2sZOonmivkp+ilMFdiT2BrXi7c6BZvm8rkZU7YsZ9Xx6ngK+YmtJXaXpgll52XbL/h2B3m2VkbYacTIhRgWAxz2GCujlIZJJgf1OYZU9NhrqMz0m4WIKIimx20Ex4jC1rjniCNrwoeJR9XTebnZlwa6eKYq2EdWKmaZU4fVWDRYRjTIeIpZdXoKZZj2KtYadday2EfnGHon6Sl05cqMsBg2Kth8t3oHA3fGY4frtfcXEzdZB0HXh+b7tla0Rzq5tAa5eJjbB5VUeLdnaZVp1YZK14R11WeUNXlHikZT9Y5s2SqLxbjlVzd7Q6OLwqkn1Iq1iQj3K2hnpdgJOZV7qntmWWvSrbW4R4k21C6rV5m6mFxISlAZN2imSUaYWNZQ+tpIaccJmOakY5bIKh6m61koRJps1PdHm4qndp8XWrgJGfcFZfjb83i4iNvIeKittRrkCLmLx3FnaT7JibfXaQZYxl95d4usGPwYY9t4yKlmJcPFGGeaxnrz1HUbB4ynbKl0exmp5oYYC3VLR2h4uLuGmMvoiIoLNpVZLDl6x9hmv3XphshnxtASc0b4GeTme7kU6cfFxsc1QbzMOivE83ZlOEotdcsRuDoKFbUSaHvpp8L59HdWtwZE/BZGGBhK+ahmFqqdMemzKeCwFJhGlTMq+Ae8JYjGOshGt5Vq03t75kSK6ucH69a4I3U4submmakWiWHEhwc2BKlCFcgWz3mtY7b6/lnixlYnKk26KheXaCrJmlz01kgo9zSb5Ro2yVgnnShZBMb07ZaEdCrMzITop8cKoXglJVQ4CgaH6yTpqWg59fxGt3r1hhpqhJpi+BaXn3nk2xqrSsnsAofXGnqq2Bl5Od6KuwmXF4oX1rzau5tb1mHtyiYFW7UIuEhLy2tRpzfG+LeWBwSHXZdEednG3k8ZHIJHVKq18acl+raUuRV3N8vsU9qP/JesGVKpKMaXm+gUJYkDJegMLpk0i5hl2WVIV6GTaWkjoQZY+kUZSAUkx6S5mYuDeKkoyCsi1yylZp0T2pO5mNWpRrc56GjXE8k29UlYSKELfKVK17W+1okcblpK10aKueuZxieF1RWlFST3kviUtkt4aeAWBZmWesjajHbTJYZ6lQuKKtmcOmWqhQkE+4kFhSg9WLXJ6dZIWConN2YmBrjHxglTeGo76VW6tzmJank5tAhFhUt3xhXGR3smGqUofGrYl8fsK+dHuvT4ehvTqDgFuqJnesVKOYfF90iz0zdWhjkP9Zk1VBfzlvbzlyEKZcE7ahdiNlVYZ7M5a3RpWoj7q+Z2PLqJl6wHQbYWyVgaOGwn6SxVvGiHSbW0O/SDO3N1OFnaDWhg6ZVIByQlAVN6upT7aZyrJCMa1DXClssECSx3tjX1+3h+98WHSZZ0x6b6B7qY6VraJim4S+N2iZhtNVEh6q2XOAWRpntVAunkZmi5JqfrmKSq25/0tLcH+fdUo1l3xflFerUmhHLp9gX+F1lXe9n6GWarWOmrVWd09ohpGChVqDXY+utLZxVGNuqqJUmVOIVGd7d3CsqVmOh6tdaZJvlYyPgGOOr2R4eIemazuOgol8WnT/ipR0b3h2d897j0hbkrhxgHSTeLJqVHKTlIxZZLGBeqpAXGMydJKMsIqKnGubYHSicIODuGG/gbtkpLvSkMB4V3YqFtNqU780p7LZVriEWm5MWISReYqlS6Fh2q01nJQ6AaSmZMDUoE5tYmOdhfpiaESDmyqGv8lciKIjlIKMWSzXJ4l8TiGRdnF7l8tStoNWL1lXoXihQ45zaUMoa4OLhlFxKGFeu+Zq2lg7xCOBmX+pp9FjJ4WTpd2ssqqcMcl8kWCVmKKOfI2MdX7TAYhKloY0IrnOdnLXcYirm02ZkWuMdnGonZGsUlhd2Ghsjqc+sYh9YmakdHd5ZJ+hf1eRhJ7QaXWaTJVGm5eYfYFwk5NheHqYgD2me3OuR5kjfXtlIJRNk4hVuIaNY3y6fbGcYm51tGFNZrhdr4l9Yqd+edesVmWsf4ajVYvEe7VjvGTGd18ucrR5rNFzvoag/6p8ZIiXhqfUf3arZnSDtaK+VxWeKo5VaH98Z8OgT1mkaIeomUiPeDgVoWK6jHRRU4SPvTB3c4N2sMBygqVUjrWBgkM6m0eGXH1RfHayDqrovKhpYKjP0XpjkYqxgsCyo2CJfJl8MaCTjXYcnYuDhKByMJtNFVGRuWR3dLR0sIPqiZs/GU+1La17m55Mgptx3145GUtqegGFdn9TdrV7oLC2hLeTmG2yLUWqfozgtYDAaYRx2Gl6wXZmaZ+PakCnpISFPWadG5ivhah3ZaVvCpScdNONaUebTpN+3u9Ma38op9NbrX2y01Ffsz+b66ijPJp9bEG7M2iQb6Hism7cb6KPhiKZw2YtmVFMeC94MIO7kpt7Z347JSMZWpNQ5m2bhX6ao3ptl32EAcOpIXzAyaK7k44ZQRzXKrOmgsbSNsyGgeesp6wceqrek5ShsH58YKRrhj1lz+BMg4mC0WbSwsvYn5h8dsduImaKpajaro852LWLdzuSxX/GIJxpf6uVjY2YWG2Penypr8CJUIFHmkt+WR9zb7s4N6t5cWF73FqojJ2rpzpkfltag7e3nLei6Ok7ez9edJFPO34xSil7ZDtwd+1hZlmrYcr/1G9ic2ZjhG/fU3liqE0qn463YL3Cr5yefnXQWa18bXxnm56NkW6cemA3SnDJurayMqhcxa1Df3Sfglp9a6CE0ZenkYxaWGSKdkhckkdxZnViqlahlL18f7DNnJmgWnWcXUqplt+WppugqFZgjpI8M3uVkUavfH+lPFm6fouHfmekrHFsk7G2cqZ1gIbXU3qBfqsBe6LLy9hMnldglmJmYJlxtLJtQIWVj1ujfHpqd0I+cbSXdJh1KzqgqG6apVYe/4hqh2N4SIpDMV2EaKmqbKW7u7OEnF+wc/l7Iz1SU4LZL5OwwL2wrGNGRIa0mpVHVrJVhGM/foqMacOBY562rYF0UVyAlbaWpHOLYZmTnqTaz5k4tlLWlnpsroiOdIZBv13Yvq2FnldrVGR3ZIqssliWao+CxGulQ6g+fYi/VbCmUGHZbHx9q1hdc3oQaIFERliZNXf/cHajhHGHcF4qo71/tKOWb1VnR11rbLCwf3o/TppckbRwz691Tmyey8aIuWljf52l719KmZ5YgIdhlSinlpnX9+qLW2u97lyHg2Cos56lf3TTc88ddVJwY3KtdXMtr5SySHFuA4KrT5fSbFUsd3yliP+XW2RTgyB6SEqx1b+Ne7Weebt8O45IeXegsoHsk3U6o1pwyGxJx1LrNGK+VmhzjmmallMyhmvQo5uClp1HQqbCZn+NcI5majpgitgldG5xd2AVvsmdyI8Be1upzWyW+WdHNI/FcRNb93hGwpqdqJBAu5DGpF06TV/RZn0LSnCIfLw0fXqyo0Wqi1Tdb2DHrmhngj5PhHGgbo6GEDsz52o/tGLCsn0mLzpHlGzHXpIKhMKTjHRRYciMMIConqxsm5CJXauaQJaNecp6aGffn2TAmQxkdZcnqVBjSjmpw4Vmi4tJDdKSUUqYU72tblyOmpfhtVN8Y6F/KGw9dk1Fej+Jc2J7hfumR6rIrKqhVXOkIHKqkHaRfh4rnsEUfEyXj2dpObl5VqCSw2ngk6MEoWp80am7sDw2UlmQSI9is7ukZPxf64SbmpJOScfIAd2zcL+/fXx3bLiPjZi939dVjzly4LdrVwaXpLC8WWymg9iEuZhGw/t8UfWPGqkrKr+TDNL3LTjB7MIuhDWN0ea+Y8J1hYJLsjdCJcBAhLYBe22f94BeGFsfUa4fJ3J4w23ndlBja1HKuozWG3f/itlm3panPnIMhzhqDoXfkoc/wKNo84GD5prIgz5llc5wnE9mtYmwfEe3paeStJBsOGTZaa2H1lKLorSgUdA1iLONRbOK06lrfMZtZMh3dpNenJlufm5ugX2ob3ofp5Kw/767kK61mLt2hYN6Sjxvnk/cJbd/go2YXJVwqLi9eZG0jKOAU21mqHpnd1VcuqdeY0nrpNp5jhynd7t/lWlVxmW4OZc0lXOFIJdxdJlrUt/cb6VqzZ+PJ6aBmQ+ytwGOh781feeQRnNMRu2vxM+JlWukMVuBq9C9bq9eQg21reMXeYx/U+9NaZuwPR9XElGyiMiQyJJffGN5xjistIjQmHdLyzm0q2paCEu0XIiY08NWGnZaomF2lrLbho59iVdbqZeaf01fW2hVTJeQdEB5WFuYeniXNf9ffG+CWpSMqodmU36BiYmflJmszK6XdnaKuO2sW5VZnoyQUZB+k5xmsIwxQJ+nw7Y5j5eLRWR2UmN6nIOkXI+BvZx0XFlxomqMabOlmU6eaE8Li5Gfk2ezbl+Vrn+4KYxp/3KVg44hkXKAlo6qUpdcY2+FkJxdj01znkGhZ5t0cmsYa5eVrp2fiFWUqZSmm2uSZI6jmXK2eH1fjrZ+ZkaQsJlZUm9NbXesh5WNpImu4o5IWHRbUTmSqWSdZu1WbG7Gfnt6hYu0bpmdfnygf417jkGDqm5clVt0pV9cf3muZAGFK3Z9iBR7sK3ZwM5OdnSrNrKnw0XFaHWUs1e1ecOQO4WNRG7AjGvIX39tcTSfcoJ3JKNhZEuymoS3c2Zfdm1MdaFKXHCJUna0boi9SZ+bQUikjZ04UaW2MkN34rY2vbZ0oXFvknZyb5B9pCe9u2dsf21tUSPRcGrBbnGyl6wX4sN3ezuGdGfJbcV0lCtCc6mSY0dXcqHnioWAom59jKNZJZVYP5RoUXApbbC7ecA4HT4ukAeAh8pBupBZd2Z3K7Qi8cFZL75cQnxLNYh8QGy2q1EYfq8EkUwRILVXU2ZqQm98OWe7tmEW3ZG5f658bF0BTky5UOPuN4yNeLunV2Z8PJOTfXMBdXKMemW3hIK0lX6vSpxhfphWfWaHrUOcboJeppMwi4xwP5ORdnx7hqROfH5gPHNTi3Q/vGBjpUV+tmukjXHIex2qenCtrKmsp2NxYlhiXnBZal6Mx1NRXayohn+ViK+MpUteact6kKerrnxbaJR78J1lhqY5gVpWGtdp8JKGf4PS8FzLZ2qjs9Jvk7B/nrSPiqpbz2c8nZR3wT6OZESL9Wub9n00gX+RSXZ+dT1JMTFsvFiV/kunpYmTVsJi1452UVeoqf4MEysth2FKQeedxiJ1jcOLV4uQY9xoSg9CSpj/fsguk5hVbELv6JTUuM7GK46aeU52m5Jnb2KWpIONppWDc6K0fW97b2FzeZNbWGiQX5BRzpZnrZ+pclSlwIvANlhrW8t0mUaJcDhhlUeDi32GbXWnTXKNSnZ/R1WDn21/mFiFqinD/5OTqI5Ws59zYKB6ZtCOWn55rW5uepqFja+gY3nun6l9psV0Z1ypdXFnkLVzlYrHk2AwsW53lXyQWlx0MZOGSKywdF9lo0Wha6BLzQGmd898k2Gl2aWNZz5VyHy/6xeNaHTOSpZUgchpTl2Aj7KUh9e9gokhja55fU1LHUSubnuQodaOX4NXrYIyp6JaiG1noSpluLGGg0miMRhjlSqjzK+EA0hgVMeShWupsZBienAwv6x/MZifZWtrpFMt/45MdkRniIuXdI5irm+Nbo+CfaGfV5R9N8KHPL1vd3iKib7NQqZ3j39+hYJHeC9ymomZOaGOwmi3lZ2PNIqpZZ1Phm5rpEmo3049rTFCqGbm74R5T4tpl3OJjGNdsWiKaa19el4zl5RIWD+OUtTDfPVwoAQsjm/RUqxuY+WAxfZwvrCRVVenP7U7oYxdaC3Zn5VpSHSrgk9OXaTe/5bAir5dbFd9oqOZjN3LlJuhLGBY2jV/qVZgd4c4Tkq9O59rFod4O77Ax6Kz02htp8i8nEWcrW9WRL88bBijloFF0XVqdUWGO5lnjrxknZ6cTad5XnWIeY9sYmKOijd5db5MiEaVT2+LWLCQvE+4gndfzCFEgXrBVzhzX48BjzpKVopZ031kKXtbaiCNPnGRhnuGl4FYwCyhMN6mtnaHlpGvaISFlYS9j6pogpO+RIakWH5f1m29g2GesYaPhntZl8J/LVkPqKVW2pJuUqlGelzAX5iToCkbkDiHOG2BTWtqtgFijZPPZT6giayT3Khfrt1SaHCHc2VkFFGLfKZCpVG/eJOWRKBNI7LFR5aVa81BrYiUWIqEdl1/g5g+YnyaR6SSfJVDpW9zboovd1tJY3WyUmlrq4WNdW5VZazBubXAPiZucmatgJa8u3hmea2PrJQ9a8txhbSghnSOeoSiYW6OmWaJv622goxkSImORIOXWrbJW5iSpIe1rpVnoZC8YoBEmoNpkoNooHKKi4F3TXBle4lSS6+Vc4Rpn1yodo2HmGCuy6N5lK94qWR6n4xii3s9Zv9rl4hkb6egrHa2dXupbHdXk16Tn3CFaJ95bWu2eZV/gFRUcbVgTci7kMdtpZ5Lx5pNqKHfdKJ6jng/hTT8pEteWaePXIeifWPhSmRuam16Abx/nay2PMBjlpOekHJ7W4lfpY1uSmVbdbx1ebrE0ctIkqJkd3yimyCurX6OlVvqUpmQlMdTc9rvaDQ1h2/WLZJraoSIFoiXj6ORmndoOZ5yaNC8sWzmYmwoU2B3i0pVuJdLiox/Top4rdtNhDGDl1BVQ7SPCmVeghiXdGhoXaCKwVzMZLPkrWGYaDqBOAOUTpxOqW6DuW7aT4yNhWR9RTMgz6PN/oeP0KqrZ5SnZo1huB5iiLVRV9xdpKSAgXdvabSknX9eijEBvEfDnzugQ0mB7ZqvK723TVCyo3Z5eQ+Pby1gd7NrWKyGVomgZ81H/bBSqXxtW2vCmFTmt2oBjam1jnNLt2aSfqysiMN1jtCAu4BVT49yhVy4iZMxO7deWuqweZDSy+AqlzhWVp1bgWRaon1Gu3husIxj0GqpYNJde4mEuWC3RLDqL3ld6p5ofGaD22iIdhJ5PoqkjhsceJqDallBUZtttWCmmWGiM4uLhoeRlIuawMDUmSlqQNtiE4RehDtzXwSD10dFjocgkRSEQo8kbT/OjaKKeko1I5F6oTELZmqkb7ZVobqRQ00BScY2MY2eaY/Vsis/6k11qMvq8IRrB4o/zTbef1UqhX1Ug8JerHuSSJl0oYvfEKR7dXDOiL1Sf5h2ZadqaYc4hICkWZR5h1pP81iCka6jGpG1Tad5U2V1g4Fwo/+zbp9fKOUggcDJbFNqY5xymFiwg52ouu+dVYOeYE1of2+NYZLQgFh9Zlo1r6LEinttEWTXl4JPfHLsll5FGnNOese6dGCEuEpuYIgxdliMjZ1IWWmFNSI9W4V4xUJhtYVesXUpZ0dG1q8URV6nfrWWS2RepXWSflksdGyakIdhhkqpu3SKbJKEeMeMa8jSe7KYLG+RXKKk/34JZr+Ra4qpI4qyYk1I6W4wi1s4cchxsWZSZDVXK7FjsWZ0VYN5lGlUOTasjXE7vI1scIaFgoeo5bfJh3pip9e47oFfpZp4fKAf45WkZIpifczartl2Yn2grFh7ekxSi5lK4ol+bo2exFpniJh787Q6b4iYn0uSipFS+akBXip+crdmhMLdh3ecQJXHdi2MTcdumJ6LOX5aMKyyv1KdU2xulaaco0NffFFMW4Y8m4fUg56adTyRNYzCAYpumVucqdZwjM1SdFGFWq6ckmpU4ph/f7T+fiJjSZhkwmOMnINTIJC8mGKUkFdLdCJrZGI4dod8U7yFkZV82p08bqpcyHt/vPa2Xh16XnJeQh+3voxVPWNfc7KmEk/RqlKDYDB0dMhOQNNGiyeQw6mUfFmDZXdnoYSL75duNMUbkmg6nDlGoJM2ZJjYSrlnUXsEVHdvVzY9i4r/WpLUfHoMZn6cioxaOLyGnUpEFpJAu7srp3nOnkugeNEyKquaiFe0gUOMW6ynllGZj7qdd3CKP7JBvnpMqh6niYN55nwlklmbYyq5bjgBU3dhdJCgTGmbj6ias36RcmiJWJePYmtLWIyCUqG+m7uFW764fI4cH1+IfEa2hv/ZpH3ZlHZ/fDufyoeXp6SzzgWEMpBuTrycYGRDIoUykVpocnaDrsDXU1NqZX5mmpKMjpU4uHPIa8ttclGoi6JJdqprT7+lS8YyUM1pj4Ylb4+hrXB9antwYY2TVndBttCFNqo2aHNuNaA8i4yYfzejRIGIcLOdsDeNjj1fbJJ5CVZYeiVaNVVMy24Bu5aV1ci/YY/4cG12l7Ry1mdKd3hmfeFPiYGIcWdZ0H0xTfZ/UAHaojYnbciLjS7YukrPhWNEnnCBgGpsBT3fqp84eJ7So9CtkHeISM5ZeXF2qcC2+46kTkyCVxrLPhIJXUY2ZKJXAbiFfJ/Eml6HLmmxdFiSPpG9ilh2SY9TlbR6on6ZMYl6kqK0KIF7qIebuLFrrj+5oJiPg54etmpM1anQbq6upo9tFW9cWzifdn8qkY1XWWlh882IKI/LX78YYIRtbGbfgVY60VbGW+qLM0qM2EZXhaCqwaZzkThipapSSnHWVrqYe8yrnKSmu4nDbIejep+yYXgkG3Bqn6SMXilzsFh9NbJ/g5GJeSpUhkVxuEaUN3AumAeHe61jX1UN8E0yScFZeLvaoov/t7U9VIzDd5LGmKuoK0yTln51cGCutZq6VmOFR7C/h22xWnFXS5WDO3NjR7Owl9zJzGdWaHip65xjRZObdZOLcXKWH7ZGVaRpnbxp3Vu6JZGjr1lZsmqaiIx+fGJCVZFYVXyC0NAmddByV1K5QIVOKpEpazppglKSWpOJjHiVI5itcauAYT1joK9+arCTvpFAw0R0NgGmiZ5semnWuo9QYII6fZ12F8pqW12yk9KHwnZTvUV9Q2uQ05NZJ7X8Un5JN3fbnL6ScY2J0ByGdU55sHyce3l8cluwDDvNrr+k75u6p6FylJms35nhAZLFcV+85FNntszV+Gpk3FXsaoGY457KpT15u3RnbnB0r9lerbhTuXtrlQ+rsrw8Tgqao55OhEdkIEUrSm2VpHB4qnBLu3uTbZNTAaQsY1m7cHqDYItziEXzlZWRhX9aU4densCMYdlojp6XjW1obl2qbT5ZwYFxMaaecobGWJNYha2rVablGYyFh1nFYXx3lmw5SttNkjhhR2eVnlGGl157guvK9/6bD7GgsERwkll/wMZkYcs8W69zZmldWIykw32CXXNnlJNpfLe2baJPmWZFY4h7dIjWhIDAdW+Oc4qBJpO3YJ1PioaIYl10YaWwpGS0dalLtG+ERqhThXZWmGeed5CVXa2gdZ9mTI11NJ60MsZqW/98fXdDW3GTcctxhJmaqKRqRIBluJiqdqFYbW7VYZKaM5NckKJAHOB9H5jRVfdbs1RTK7PbjFuKZE/WaK53mIlXNUhBE4KZ0rmKmai8xM6iKh5opaH7fktoSIx3hDawQ5ZppLbOU8g5iGe1NjQXYC+JVGlT2HOouByHT5CmPLnsY9C0TbxvNIt2PX2LeCS7/xx1iNhaj3SIp1VcYWG2t7B4x1xubn+UgrSYVuypcnxNjIRbm4S9UpJuhHhZYqatdIxxWkmcp5BKaFCQwCyijLDCeViIu7Fig6BjSJuIs4u5n1tLo7h1qniKg/Okk15oYYOBVlZatURedaudfFitizpttotHW6bFdKCzUYCLkpSYqpSpUaROsP9UKY6UdcWLh7GqvYSA]==],
    b = [==[pTjptNkLqYoe1FiNm8q6tY70bJnBnthdktzduTnqmfvOu2jJkXnNms1supprrfpJomuhqcgV5kmDoQ1KeFphf5jRnzzui324p0vYqWhZlEkIrGpc80s9ri3oc9e+nT5pcXeXt2xtoejetsb7p3fI//kTntrXf1h0pmfrouiOzdhqhArWp7lFu/r0mZopu7hUgZj6mC7ZiEwtj/nkhIdlmGrQqjllbqkYrJuxl30lmuqr0jzBobrGnJ7ZmGlUtS94fEbfdGdZeGhxeZjJb/h/cCdEakcfhnbrZ1dAdfbFgqb4bSgob3f1hQZpexe1bPaXgcc0eNl0YdcFeVWhgzZTcbdqoKcldJa4Z6d0eKf9jpdLePhKYGd6b4XYjvhZZ9a/ccg0ZzbOdDYQWgfLeNduXniDbpcqeIefbVfMeZdCZLaUh1fIaGaRbzeMduidfvgQgRdFdRh5hccliKf7bifmfrfQgfaMhHfvaVZadIcObCdEb/dhdWb1dIa5gIdSdofYejbZcbgMesgaeygCcofOjZh0iThxfxe/fzd3jpc6ckdqhsf1f7d+dCfZauhedRivddfYfQfHgcg7eofNf0jpc3eefleJiGfOdycRjlePfSkGlTiOfdhJjlf0fukjgZdThpgHfAhXeKe+ZrgoiUixjejJisepgdfZlMbziedxckdziUhaiCgpgpiyjTfDjPeyhedvfKrGiagBgFa6iCjLbIbrbuetgrf3fChPftgLeOjYdmj+bieLkxdUdNhUdYh+kwq5kmXygakUijjbaEDsokSl64UhMBZrbXTxtPbgebaccXUppVLdH/U5N6nIQmB3U/D1exk2wsl8UjdvXOyMgpf/XxcqiTR0cutOKej4hNVSaopudtcg8iABb+]==] },
}
local HASMORE = {
  ["what is a derivative"] = true,
  ["what is an integral"] = true,
  ["what is a limit"] = true,
  ["what is the chain rule"] = true,
  ["what is the product rule"] = true,
  ["what is the power rule"] = true,
  ["what is the quadratic formula"] = true,
  ["what is the pythagorean theorem"] = true,
  ["what is sohcahtoa"] = true,
  ["what is the unit circle"] = true,
  ["trig identities"] = true,
  ["what is a logarithm"] = true,
  ["standard deviation"] = true,
  ["what is probability"] = true,
  ["permutations"] = true,
  ["what is a prime number"] = true,
  ["what are newtons laws"] = true,
  ["what is gravity"] = true,
  ["what is energy"] = true,
  ["speed velocity acceleration"] = true,
  ["what is a wave"] = true,
  ["periodic table"] = true,
  ["what is dna"] = true,
  ["solar system"] = true,
  ["world war 1"] = true,
  ["world war 2"] = true,
  ["how to write an essay"] = true,
  ["what is an llm"] = true,
  ["what is coding"] = true,
  ["study tips"] = true,
  ["scientific notation"] = true,
}
local TOPIC_GEN = {
}
local kbText = [==[
you: what is a derivative | derivatives | differentiation | what does a derivative mean
you: what is an integral | integrals | integration | antiderivative
you: what is a limit | limits | lim
you: what is the chain rule | chain rule
you: what is the product rule | product rule
you: what is the quotient rule | quotient rule
you: what is the power rule | power rule
you: fundamental theorem of calculus | ftc
you: what is the quadratic formula | quadratic formula | quadratic equation
you: what is the discriminant | discriminant
you: what is the pythagorean theorem | pythagoras | right triangle sides
you: what is sohcahtoa | trig ratios | sine cosine tangent | trigonometry
you: what is the unit circle | unit circle
you: trig identities | pythagorean identity | identities
you: law of sines | law of cosines | non right triangle
you: radians vs degrees | what is a radian | convert degrees to radians
you: what is a logarithm | logarithms | log | ln | natural log
you: log rules | logarithm rules | properties of logs
you: exponent rules | laws of exponents | powers
you: what is slope | slope | gradient | rise over run
you: equation of a line | slope intercept form | point slope form | linear equation
you: distance formula | midpoint formula | distance between two points
you: area formulas | area of a circle | area of a triangle | area of a rectangle | area of a trapezoid
you: volume formulas | volume of a sphere | volume of a cylinder | volume of a cone | volume of a cube
you: circumference | perimeter | circle formula
you: surface area | surface area of a sphere | surface area of a cylinder
you: mean median mode | average | what is the median | what is the mode | range
you: standard deviation | variance | spread
you: what is probability | probability | chance | odds
you: permutations | combinations | ncr | npr | how many ways
you: what is a factorial | factorial
you: what is a prime number | prime numbers | primes
you: gcd | gcf | lcm | greatest common factor | least common multiple
you: how to add fractions | fractions | adding fractions | dividing fractions
you: how do percentages work | percent | percentage
you: order of operations | pemdas | bodmas
you: arithmetic sequence | arithmetic series
you: geometric sequence | geometric series
you: what is a matrix | matrices | determinant
you: what is a vector | vectors | dot product | cross product
you: complex numbers | imaginary numbers | what is i
you: what is a function | functions | f of x
you: domain and range | domain | range of a function
you: inverse function | inverse
you: polynomial | polynomials | degree of a polynomial
you: exponential growth | exponential decay | compound interest
you: what is pi | pi
you: what is e | eulers number | euler
you: golden ratio | fibonacci | fibonacci sequence
you: infinity | what is infinity
you: what are newtons laws | newton's laws | laws of motion | inertia
you: what is gravity | gravity | gravitational acceleration
you: speed of light | how fast is light | c
you: what is energy | kinetic energy | potential energy
you: momentum | impulse | conservation of momentum
you: work and power | what is work | what is power | watts
you: speed velocity acceleration | velocity | acceleration | speed
you: ohms law | electricity | voltage | current | resistance | circuits
you: what is a wave | waves | frequency | wavelength
you: speed of sound | sound
you: electromagnetic spectrum | light | colors of light | visible light
you: what is an atom | atoms | protons | neutrons | electrons
you: periodic table | elements | how many elements
you: chemical bonds | ionic bond | covalent bond
you: what is a mole | mole | avogadro
you: what is ph | ph | acids and bases | acid | base
you: balancing equations | chemical reaction | balance a chemical equation
you: states of matter | solid liquid gas | plasma
you: water | boiling point | freezing point | h2o
you: photosynthesis | how do plants make food
you: cellular respiration | respiration | atp
you: parts of a cell | cell organelles | mitochondria | nucleus | ribosome | cell
you: what is dna | dna | genes | double helix
you: heredity | dominant | recessive | punnett square | genetics
you: mitosis | meiosis | cell division
you: evolution | natural selection | darwin
you: food chain | ecosystem | producers | consumers | food web
you: water cycle | evaporation | condensation | precipitation
you: plate tectonics | earthquakes | volcanoes | tectonic plates
you: types of rocks | rocks | igneous | sedimentary | metamorphic
you: solar system | planets | how many planets | pluto
you: the sun | sun | what is the sun | stars
you: the moon | moon | moon phases | how far is the moon
you: black hole | black holes
you: big bang | how old is the universe | universe
you: climate change | global warming | greenhouse effect
you: human body | bones | heart | how many bones
you: world war 1 | ww1 | first world war | world war one
you: world war 2 | ww2 | second world war | world war two
you: american revolution | revolutionary war | declaration of independence | 1776
you: us constitution | constitution | bill of rights | amendments
you: civil war | american civil war | lincoln | slavery
you: branches of government | three branches | checks and balances | congress
you: cold war | soviet union | ussr | berlin wall
you: moon landing | apollo 11 | neil armstrong | first man on the moon
you: roman empire | ancient rome | rome | romans
you: ancient egypt | pyramids | pharaohs | egypt
you: renaissance | da vinci | michelangelo
you: industrial revolution | factories | steam engine
you: french revolution | bastille
you: civil rights movement | martin luther king | mlk | rosa parks
you: what is democracy | democracy | government types
you: continents | how many continents
you: oceans | how many oceans | largest ocean
you: largest country | biggest country | most populous country | population
you: longest river | nile | amazon river
you: tallest mountain | mount everest | everest
you: parts of speech | noun | verb | adjective | adverb
you: how to write an essay | essay | thesis | essay structure
you: simile | metaphor | figurative language | personification
you: their there they're | there their | theyre
you: your you're | its it's | grammar
you: active voice | passive voice
you: how to write a paragraph | paragraph | topic sentence
you: commas | semicolon | punctuation | colon
you: what is an llm | large language model | how does chatgpt work | how do chatbots work
you: what is ai | artificial intelligence | machine learning | neural network
you: what is coding | programming | how to code | learn to code
you: python | python code | print in python
you: variables loops functions | loop | for loop | while loop | function in programming
you: binary | binary numbers | bits | bytes
you: cpu | ram | computer parts | how does a computer work
you: internet | how does the internet work | wifi
you: how do i get a decimal | decimal answer | approximate | exact answer
you: how do i graph | graphing | graph a function
you: degrees mode | radians mode | change to degrees | angle mode
you: how do i store a variable | store variable | define a variable
you: clear history | clear the screen | reset calculator page
you: how do i use solve | solve on calculator | solve function
you: study tips | how to study | how do i study better | exam tips
you: i am stressed | stress | anxiety | i am anxious | overwhelmed
you: i am sad | i feel sad | depressed | lonely | i feel down
you: sleep | how much sleep | tired
you: motivation | i dont want to study | procrastination | lazy
you: scientific notation | standard form | powers of ten
you: significant figures | sig figs
you: absolute value | what is absolute value
you: inequalities | solving inequalities | inequality
you: systems of equations | substitution method | elimination method | two equations
you: lhopitals rule | l'hopital | lhopital
you: implicit differentiation | implicit
you: u substitution | u-substitution | substitution integral
you: integration by parts | by parts
you: taylor series | maclaurin series | power series
you: derivatives of trig functions | derivative of sin | derivative of cos | derivative of tan
you: mean value theorem | mvt
you: asymptotes | asymptote | vertical asymptote | horizontal asymptote
you: equation of a circle | conic sections | parabola | ellipse | hyperbola
you: transformations of functions | shifting graphs | transformations
you: normal distribution | bell curve | z score | z-score
you: divisibility rules | divisible by 3 | divisibility
you: laws of thermodynamics | thermodynamics | entropy
you: heat transfer | conduction | convection | radiation
you: density | mass and volume | why things float
you: pressure | buoyancy | archimedes principle
you: magnetism | magnets | electromagnetism | magnetic field
you: nuclear energy | fission | fusion | nuclear power
you: radioactivity | half life | half-life | carbon dating
you: relativity | einstein | e=mc^2 | special relativity
you: isotopes | ions | isotope | ion
you: gas laws | ideal gas law | pv=nrt | boyles law
you: molarity | concentration | solutions
you: enzymes | enzyme | catalyst
you: protein synthesis | transcription | translation | rna
you: immune system | vaccines | antibodies | white blood cells
you: viruses vs bacteria | virus | bacteria | antibiotics
you: body systems | circulatory system | respiratory system | digestive system | nervous system
you: why do we have seasons | seasons | summer | winter
you: tides | high tide | low tide
you: layers of the earth | earth's core | crust | mantle
you: layers of the atmosphere | atmosphere | ozone layer | air
you: weather vs climate | weather | difference between weather and climate
you: magna carta | 1215
you: printing press | gutenberg
you: christopher columbus | columbus | 1492 | age of exploration
you: protestant reformation | reformation | martin luther
you: great depression | stock market crash | 1929 | new deal
you: womens suffrage | suffrage | 19th amendment | women's right to vote
you: vietnam war | korean war | vietnam | korea war
you: cuban missile crisis | cuba missiles | 1962
you: united nations | un | what is the un
you: ancient greece | greeks | athens | socrates | plato | aristotle
you: mesopotamia | cradle of civilization | cuneiform | sumer
you: silk road | trade routes
you: mongol empire | genghis khan | mongols
you: supply and demand | economics | prices
you: inflation | interest rates | prices going up
you: gdp | gross domestic product | economy
you: algorithm | what is an algorithm | binary search | sorting
you: online safety | passwords | cybersecurity | hacking
you: ethos pathos logos | persuasive techniques | rhetoric | persuasion
you: poetry terms | alliteration | onomatopoeia | hyperbole | rhyme scheme
you: irony | dramatic irony | situational irony | verbal irony
you: mla citation | works cited | citations | cite a source
you: time management | how to manage time | organization | planner
you: healthy habits | exercise | nutrition | healthy eating | diet
you: how to take notes | note taking | notes
you: __chat__
you: hi | hello | hey | sup | yo | good morning | good evening | greetings
you: how are you | how is it going | whats up | how are you doing
you: who are you | what are you | what is your name | your name
you: are you an ai | are you chatgpt | are you claude | are you real | are you an llm
you: how do you work | how were you made | how do you think
you: what can you do | help me | features | commands | abilities
you: thank you | thanks | thx | appreciate it | ty
you: bye | goodbye | see you | later | good night
you: you are smart | good job | nice | cool | awesome | you are great
you: you are dumb | you are wrong | bad answer | that is wrong | stupid
you: i am bored | bored | something fun
you: what is the meaning of life | meaning of life | purpose
you: what time is it | what is the date | today | time
you: do you have feelings | are you alive | are you conscious
]==]
local CAPS = {
  ["abab"] = "ABAB",
  ["africa"] = "Africa",
  ["ai"] = "AI",
  ["aldrin"] = "Aldrin",
  ["allies"] = "Allies",
  ["amazon"] = "Amazon",
  ["america"] = "America",
  ["american"] = "American",
  ["americas"] = "Americas",
  ["antarctica"] = "Antarctica",
  ["archduke"] = "Archduke",
  ["archimedes"] = "Archimedes",
  ["arctic"] = "Arctic",
  ["aristotle"] = "Aristotle",
  ["armstrong"] = "Armstrong",
  ["asia"] = "Asia",
  ["athens"] = "Athens",
  ["atlantic"] = "Atlantic",
  ["atp"] = "ATP",
  ["august"] = "August",
  ["australia"] = "Australia",
  ["austria-hungary"] = "Austria-Hungary",
  ["bastille"] = "Bastille",
  ["berlin"] = "Berlin",
  ["brahmagupta"] = "Brahmagupta",
  ["britain"] = "Britain",
  ["british"] = "British",
  ["c6h12o6"] = "C6H12O6",
  ["cady"] = "Cady",
  ["cah"] = "CAH",
  ["caribbean"] = "Caribbean",
  ["carta"] = "Carta",
  ["cas"] = "CAS",
  ["catholic"] = "Catholic",
  ["chatgpt"] = "ChatGPT",
  ["china"] = "China",
  ["christianity"] = "Christianity",
  ["christopher"] = "Christopher",
  ["church"] = "Church",
  ["cl"] = "Cl",
  ["claude"] = "Claude",
  ["co2"] = "CO2",
  ["collins"] = "Collins",
  ["columbus"] = "Columbus",
  ["confederacy"] = "Confederacy",
  ["cpu"] = "CPU",
  ["crick"] = "Crick",
  ["cuba"] = "Cuba",
  ["cx"] = "CX",
  ["darwin"] = "Darwin",
  ["d-day"] = "D-Day",
  ["depression"] = "Depression",
  ["dna"] = "DNA",
  ["earth"] = "Earth",
  ["earth's"] = "Earth's",
  ["east"] = "East",
  ["eastern"] = "Eastern",
  ["egypt"] = "Egypt",
  ["egyptian"] = "Egyptian",
  ["eiffel"] = "Eiffel",
  ["elizabeth"] = "Elizabeth",
  ["emancipation"] = "Emancipation",
  ["england"] = "England",
  ["english"] = "English",
  ["euclid"] = "Euclid",
  ["euphrates"] = "Euphrates",
  ["europe"] = "Europe",
  ["everest"] = "Everest",
  ["federal"] = "Federal",
  ["ferdinand"] = "Ferdinand",
  ["fibonacci"] = "Fibonacci",
  ["franklin"] = "Franklin",
  ["franz"] = "Franz",
  ["french"] = "French",
  ["galileo"] = "Galileo",
  ["gauss"] = "Gauss",
  ["gcf"] = "GCF",
  ["gdp"] = "GDP",
  ["genghis"] = "Genghis",
  ["germany"] = "Germany",
  ["germany's"] = "Germany's",
  ["giza"] = "Giza",
  ["greece"] = "Greece",
  ["gutenberg"] = "Gutenberg",
  ["h2"] = "H2",
  ["h2o"] = "H2O",
  ["harbor"] = "Harbor",
  ["hiroshima"] = "Hiroshima",
  ["holocaust"] = "Holocaust",
  ["ii"] = "II",
  ["i'll"] = "I'll",
  ["i'm"] = "I'm",
  ["india"] = "India",
  ["indian"] = "Indian",
  ["indigenous"] = "Indigenous",
  ["industrial"] = "Industrial",
  ["ip"] = "IP",
  ["iraq"] = "Iraq",
  ["italy"] = "Italy",
  ["japan"] = "Japan",
  ["japan's"] = "Japan's",
  ["jews"] = "Jews",
  ["john"] = "John",
  ["jr"] = "Jr",
  ["july"] = "July",
  ["jupiter"] = "Jupiter",
  ["khan"] = "Khan",
  ["khufu"] = "Khufu",
  ["king"] = "King",
  ["korea"] = "Korea",
  ["korean"] = "Korean",
  ["lcm"] = "LCM",
  ["leonardo"] = "Leonardo",
  ["lincoln"] = "Lincoln",
  ["lua"] = "Lua",
  ["luther"] = "Luther",
  ["magna"] = "Magna",
  ["march"] = "March",
  ["mars"] = "Mars",
  ["martin"] = "Martin",
  ["menu"] = "Menu",
  ["michael"] = "Michael",
  ["michelangelo"] = "Michelangelo",
  ["mla"] = "MLA",
  ["mongol"] = "Mongol",
  ["montgomery"] = "Montgomery",
  ["moon"] = "Moon",
  ["moon's"] = "Moon's",
  ["mrna"] = "mRNA",
  ["na"] = "Na",
  ["nagasaki"] = "Nagasaki",
  ["nations"] = "Nations",
  ["ncr"] = "nCr",
  ["nepal"] = "Nepal",
  ["neptune"] = "Neptune",
  ["newton's"] = "Newton's",
  ["nile"] = "Nile",
  ["nova"] = "Nova",
  ["november"] = "November",
  ["npr"] = "nPr",
  ["nrt"] = "nRT",
  ["o2"] = "O2",
  ["october"] = "October",
  ["ok"] = "OK",
  ["olympic"] = "Olympic",
  ["ottoman"] = "Ottoman",
  ["pacific"] = "Pacific",
  ["paris"] = "Paris",
  ["parks"] = "Parks",
  ["pemdas"] = "PEMDAS",
  ["ph"] = "pH",
  ["plato"] = "Plato",
  ["poland"] = "Poland",
  ["protestant"] = "Protestant",
  ["punnett"] = "Punnett",
  ["pv"] = "PV",
  ["python"] = "Python",
  ["ram"] = "RAM",
  ["reformation"] = "Reformation",
  ["renaissance"] = "Renaissance",
  ["reserve"] = "Reserve",
  ["rna"] = "RNA",
  ["road"] = "Road",
  ["roman"] = "Roman",
  ["rosa"] = "Rosa",
  ["rosalind"] = "Rosalind",
  ["roygbiv"] = "ROYGBIV",
  ["russia"] = "Russia",
  ["sarajevo"] = "Sarajevo",
  ["saturn"] = "Saturn",
  ["socrates"] = "Socrates",
  ["soh"] = "SOH",
  ["southern"] = "Southern",
  ["soviet"] = "Soviet",
  ["spain"] = "Spain",
  ["ssd"] = "SSD",
  ["stanton"] = "Stanton",
  ["sun"] = "Sun",
  ["susan"] = "Susan",
  ["taylor"] = "Taylor",
  ["tcp"] = "TCP",
  ["tigris"] = "Tigris",
  ["ti-nspire"] = "TI-Nspire",
  ["toa"] = "TOA",
  ["turkey"] = "Turkey",
  ["udp"] = "UDP",
  ["united"] = "United",
  ["uranus"] = "Uranus",
  ["venus"] = "Venus",
  ["versailles"] = "Versailles",
  ["vietnam"] = "Vietnam",
  ["vinci"] = "Vinci",
  ["washington"] = "Washington",
  ["watson"] = "Watson",
  ["western"] = "Western",
  ["x-ray"] = "X-ray",
  ["x-rays"] = "X-rays",
  ["york"] = "York",
}

---------------------------------------------------------------------
-- small tables: capitals, elements, units, jokes, riddles, facts, quiz
---------------------------------------------------------------------
local capitals = {
  france = "Paris", germany = "Berlin", italy = "Rome", spain = "Madrid", portugal = "Lisbon",
  ["united kingdom"] = "London", uk = "London", england = "London", britain = "London",
  scotland = "Edinburgh", wales = "Cardiff", ireland = "Dublin", canada = "Ottawa",
  ["united states"] = "Washington, D.C.", usa = "Washington, D.C.", america = "Washington, D.C.",
  ["us"] = "Washington, D.C.", mexico = "Mexico City", brazil = "Brasilia", argentina = "Buenos Aires",
  chile = "Santiago", peru = "Lima", colombia = "Bogota", venezuela = "Caracas", cuba = "Havana",
  jamaica = "Kingston", russia = "Moscow", china = "Beijing", japan = "Tokyo",
  ["south korea"] = "Seoul", ["north korea"] = "Pyongyang", india = "New Delhi",
  pakistan = "Islamabad", bangladesh = "Dhaka", australia = "Canberra", ["new zealand"] = "Wellington",
  egypt = "Cairo", nigeria = "Abuja", kenya = "Nairobi", ethiopia = "Addis Ababa", ghana = "Accra",
  morocco = "Rabat", ["south africa"] = "Pretoria (executive), with Cape Town and Bloemfontein as the other capitals",
  turkey = "Ankara", greece = "Athens", netherlands = "Amsterdam", belgium = "Brussels",
  switzerland = "Bern", austria = "Vienna", sweden = "Stockholm", norway = "Oslo",
  denmark = "Copenhagen", finland = "Helsinki", iceland = "Reykjavik", poland = "Warsaw",
  ukraine = "Kyiv", hungary = "Budapest", ["czech republic"] = "Prague", czechia = "Prague",
  romania = "Bucharest", iran = "Tehran", iraq = "Baghdad", ["saudi arabia"] = "Riyadh",
  indonesia = "Jakarta", thailand = "Bangkok", vietnam = "Hanoi", philippines = "Manila",
  malaysia = "Kuala Lumpur", singapore = "Singapore",
  alabama = "Montgomery", alaska = "Juneau", arizona = "Phoenix", arkansas = "Little Rock",
  california = "Sacramento", colorado = "Denver", connecticut = "Hartford", delaware = "Dover",
  florida = "Tallahassee", georgia = "Atlanta (for the U.S. state; the country Georgia's capital is Tbilisi)",
  hawaii = "Honolulu", idaho = "Boise", illinois = "Springfield", indiana = "Indianapolis",
  iowa = "Des Moines", kansas = "Topeka", kentucky = "Frankfort", louisiana = "Baton Rouge",
  maine = "Augusta", maryland = "Annapolis", massachusetts = "Boston", michigan = "Lansing",
  minnesota = "Saint Paul", mississippi = "Jackson", missouri = "Jefferson City", montana = "Helena",
  nebraska = "Lincoln", nevada = "Carson City", ["new hampshire"] = "Concord", ["new jersey"] = "Trenton",
  ["new mexico"] = "Santa Fe", ["new york"] = "Albany", ["north carolina"] = "Raleigh",
  ["north dakota"] = "Bismarck", ohio = "Columbus", oklahoma = "Oklahoma City", oregon = "Salem",
  pennsylvania = "Harrisburg", ["rhode island"] = "Providence", ["south carolina"] = "Columbia",
  ["south dakota"] = "Pierre", tennessee = "Nashville", texas = "Austin", utah = "Salt Lake City",
  vermont = "Montpelier", virginia = "Richmond",
  washington = "Olympia (for Washington state; the U.S. capital is Washington, D.C.)",
  ["west virginia"] = "Charleston", wisconsin = "Madison", wyoming = "Cheyenne",
}

local elements = {
  {1,"H","hydrogen"},{2,"He","helium"},{3,"Li","lithium"},{4,"Be","beryllium"},{5,"B","boron"},
  {6,"C","carbon"},{7,"N","nitrogen"},{8,"O","oxygen"},{9,"F","fluorine"},{10,"Ne","neon"},
  {11,"Na","sodium"},{12,"Mg","magnesium"},{13,"Al","aluminum"},{14,"Si","silicon"},
  {15,"P","phosphorus"},{16,"S","sulfur"},{17,"Cl","chlorine"},{18,"Ar","argon"},
  {19,"K","potassium"},{20,"Ca","calcium"},{22,"Ti","titanium"},{24,"Cr","chromium"},
  {25,"Mn","manganese"},{26,"Fe","iron"},{27,"Co","cobalt"},{28,"Ni","nickel"},{29,"Cu","copper"},
  {30,"Zn","zinc"},{35,"Br","bromine"},{36,"Kr","krypton"},{47,"Ag","silver"},{50,"Sn","tin"},
  {53,"I","iodine"},{54,"Xe","xenon"},{78,"Pt","platinum"},{79,"Au","gold"},{80,"Hg","mercury"},
  {82,"Pb","lead"},{86,"Rn","radon"},{92,"U","uranium"},
}

local units = {}
local function U(dim, f, list)
  for n in list:gmatch("%S+") do units[n] = { d = dim, f = f } end
end
U("length", 0.001, "mm millimeter millimeters")
U("length", 0.01, "cm centimeter centimeters")
U("length", 1, "m meter meters metre metres")
U("length", 1000, "km kilometer kilometers kilometre kilometres")
U("length", 0.0254, "in inch inches")
U("length", 0.3048, "ft foot feet")
U("length", 0.9144, "yd yard yards")
U("length", 1609.344, "mi mile miles")
U("mass", 0.001, "g gram grams")
U("mass", 1, "kg kilogram kilograms kilo kilos")
U("mass", 0.45359237, "lb lbs pound pounds")
U("mass", 0.028349523125, "oz ounce ounces")
U("volume", 0.001, "ml milliliter milliliters millilitre millilitres")
U("volume", 1, "l liter liters litre litres")
U("volume", 3.785411784, "gal gallon gallons")
U("volume", 0.2365882365, "cup cups")
U("time", 1, "s sec secs second seconds")
U("time", 60, "min mins minute minutes")
U("time", 3600, "h hr hrs hour hours")
U("time", 86400, "day days")
U("time", 604800, "week weeks")
U("time", 31557600, "year years")
U("speed", 0.44704, "mph")
U("speed", 1 / 3.6, "kph kmh")

local tempNames = { c = "c", celsius = "c", f = "f", fahrenheit = "f", k = "k", kelvin = "k" }


local riddles = {
  { q = "What has keys but can't open locks?", a = "A keyboard (or a piano).", k = { "keyboard", "piano" } },
  { q = "What gets wetter the more it dries?", a = "A towel.", k = { "towel" } },
  { q = "What has hands but can't clap?", a = "A clock.", k = { "clock", "watch" } },
  { q = "I'm tall when I'm young and short when I'm old. What am I?", a = "A candle.", k = { "candle" } },
  { q = "What can you catch but not throw?", a = "A cold.", k = { "cold" } },
  { q = "What has a neck but no head?", a = "A bottle.", k = { "bottle" } },
  { q = "What number becomes zero when you subtract 15 from half of it?", a = "30.", k = { "30", "thirty" } },
  { q = "The more you take, the more you leave behind. What are they?", a = "Footsteps.", k = { "footstep", "steps" } },
  { q = "What goes up but never comes down?", a = "Your age.", k = { "age" } },
}


local quizItems = {
  { q = "What is the derivative of x^2?", a = { "2x", "2*x" } },
  { q = "What is 7 x 8?", a = { "56" } },
  { q = "What is the square root of 144?", a = { "12" } },
  { q = "What is the value of pi to two decimal places?", a = { "3.14" } },
  { q = "How many sides does a hexagon have?", a = { "6", "six" } },
  { q = "What is 0! (zero factorial)?", a = { "1", "one" } },
  { q = "What is the only even prime number?", a = { "2", "two" } },
  { q = "What is the chemical symbol for gold?", a = { "au" }, show = "Au" },
  { q = "What gas do plants take in for photosynthesis?", a = { "carbon dioxide", "co2" } },
  { q = "Which organelle is called the powerhouse of the cell?", a = { "mitochondri" }, show = "the mitochondria" },
  { q = "What planet is the largest in our solar system?", a = { "jupiter" }, show = "Jupiter" },
  { q = "What is the pH of pure water?", a = { "7", "seven" } },
  { q = "How many bones does an adult human have?", a = { "206" } },
  { q = "What force keeps planets in orbit around the Sun?", a = { "gravity" } },
  { q = "What does F equal in Newton's second law?", a = { "ma", "m*a", "mass times acceleration" }, show = "ma (mass times acceleration)" },
  { q = "In what year did World War II end?", a = { "1945" } },
  { q = "Who was the first person to walk on the Moon?", a = { "armstrong" }, show = "Neil Armstrong" },
  { q = "In what year was the Declaration of Independence adopted?", a = { "1776" } },
  { q = "What is the capital of Japan?", a = { "tokyo" }, show = "Tokyo" },
  { q = "What is the largest ocean?", a = { "pacific" }, show = "the Pacific Ocean" },
  { q = "How many continents are there?", a = { "7", "seven" } },
  { q = "What is the tallest mountain above sea level?", a = { "everest" }, show = "Mount Everest" },
  { q = "What part of speech describes a noun?", a = { "adjective" } },
  { q = "What is 1011 in binary as a regular number?", a = { "11", "eleven" } },
  { q = "What is the boiling point of water in degrees C at sea level?", a = { "100" } },
}

---------------------------------------------------------------------
-- utilities
---------------------------------------------------------------------
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function capFirst(s) return (s:gsub("^%l", string.upper)) end
local function pick(t) return t[math.random(#t)] end
local function isCont(b) return b ~= nil and b >= 128 and b < 192 end

local function fmt(n)
  if n == math.floor(n) and math.abs(n) < 1e9 then return string.format("%d", n) end
  return (string.format("%.6g", n))
end

---------------------------------------------------------------------
-- text matching: stop words, synonyms, stemming, typo correction
---------------------------------------------------------------------
local stop = {}
for w in ("the a an and or of to in on at is was were are be been being did do does what who whom how when "
  .. "where why which you your me my i it its he his him she her they them their tell about can could would "
  .. "know please give say with for from that this these those has have had any some explain mean means "
  .. "define definition nova there here just like get so if make use find need happen really good "
  .. "difference between many much also used"):gmatch("%S+") do
  stop[w] = true
end

local syn = {
  kid = "children", child = "children",
  mom = "parent", dad = "parent", mother = "parent", father = "parent",
  uni = "college", university = "college",
  hi = "hello", hey = "hello", yo = "hello", sup = "hello", greeting = "hello",
  laugh = "joke", funny = "joke",
  achievement = "accomplish", accomplishment = "accomplish",
  maths = "math", mathematic = "math",
  differentiate = "derivative", differentiation = "derivative", deriv = "derivative",
  integrate = "integral", integration = "integral", antiderivative = "integral",
  thank = "thanks", thx = "thanks", ty = "thanks",
  photosynthesi = "photosynthesis",
  ww2 = "wwii", ww1 = "wwi",
  sad = "sad", unhappy = "sad", upset = "sad",
  stressed = "stress", anxious = "anxiety",
}

local function norm(w)
  w = w:gsub("'s$", ""):gsub("'", "")
  if syn[w] then return syn[w] end
  if #w > 5 and w:sub(-3) == "ing" then
    w = w:sub(1, -4)
  elseif #w > 4 and w:sub(-2) == "ed" then
    w = w:sub(1, -3)
  elseif #w > 4 and w:sub(-3) == "ies" then
    w = w:sub(1, -4) .. "y"
  elseif #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then
    w = w:sub(1, -2)
  end
  return syn[w] or w
end

local function wordList(s)
  local t = {}
  for w in s:lower():gmatch("[%w']+") do
    if not stop[w] then
      local n = norm(w)
      if n ~= "" and not stop[n] then t[#t + 1] = n end
    end
  end
  return t
end

local function wordSet(s)
  local t = {}
  for _, w in ipairs(wordList(s)) do t[w] = true end
  return t
end

local function lev(a, b, maxd)
  local la, lb = #a, #b
  if math.abs(la - lb) > maxd then return maxd + 1 end
  local prev = {}
  for j = 0, lb do prev[j] = j end
  for i = 1, la do
    local cur = { [0] = i }
    local rowMin = i
    local ca = a:byte(i)
    for j = 1, lb do
      local cost = (ca == b:byte(j)) and 0 or 1
      local v = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
      cur[j] = v
      if v < rowMin then rowMin = v end
    end
    if rowMin > maxd then return maxd + 1 end
    prev = cur
  end
  return prev[lb]
end

---------------------------------------------------------------------
-- Nova's own math engine, for calculators without a CAS (TI-Nspire CX II and CX non-CAS models)
-- and the PC window. It reads the same calls Nova sends to the TI CAS -- derivative(), integral(),
-- limit(), solve(), factor(), expand(), isPrime(), gcd(), lcm(), approx() and plain expressions --
-- and answers in the same style: exact where it can (1/2, √(13), ln(2)), decimals otherwise.
-- Nova only uses it when the calculator's own CAS isn't there or can't answer.
-- It's all inside one function, so it adds a single name (LCAS) to the script.
---------------------------------------------------------------------
LCAS = (function()
  local floor, abs, huge, fmt = math.floor, math.abs, math.huge, string.format
  local SQRT, PI, INF = "\226\136\154", "\207\128", "\226\136\158"

  ---- numbers: exact fractions { p, q } (q > 0, lowest terms) or decimals { f }
  local function igcd(a, b) a, b = abs(a), abs(b) while b > 0 do a, b = b, a % b end return a end
  local BIG = 2 ^ 50
  local function Q(p, q)
    q = q or 1
    if q == 0 then error("division by zero") end
    if q < 0 then p, q = -p, -q end
    if p ~= floor(p) or q ~= floor(q) or abs(p) > BIG or q > BIG then return { f = p / q } end
    local g = igcd(p, q)
    if g > 1 then p, q = p / g, q / g end
    return { p = p, q = q }
  end
  local function F(x) return { f = x } end
  local function val(a) return a.f or a.p / a.q end
  local ZERO, ONE, HALF = Q(0), Q(1), Q(1, 2)
  local function isZero(a) if a.f then return a.f == 0 end return a.p == 0 end
  local function isInt(a) return a.q == 1 end
  local function add(a, b) if a.f or b.f then return F(val(a) + val(b)) end return Q(a.p * b.q + b.p * a.q, a.q * b.q) end
  local function mul(a, b) if a.f or b.f then return F(val(a) * val(b)) end return Q(a.p * b.p, a.q * b.q) end
  local function neg(a) if a.f then return F(-a.f) end return { p = -a.p, q = a.q } end
  local function inv(a)
    if isZero(a) then error("division by zero") end
    if a.f then return F(1 / a.f) end
    return Q(a.q, a.p)
  end
  local function same(a, b) if a.f or b.f then return val(a) == val(b) end return a.p == b.p and a.q == b.q end
  local function ipow(a, n)
    if n < 0 then a, n = inv(a), -n end
    if a.f or n > 200 then return F(val(a) ^ n) end
    local r = ONE
    for _ = 1, n do r = mul(r, a) end
    return r
  end
  local function iroot(n, k)
    local r = floor(n ^ (1 / k) + 0.5)
    for d = -1, 1 do
      local c = r + d
      if c >= 0 and c ^ k == n then return c end
    end
    return nil
  end
  local function qroot(a, k)
    if a.f then return nil end
    local s, p = 1, a.p
    if p < 0 then
      if k % 2 == 0 then return nil end
      s, p = -1, -p
    end
    local rp, rq = iroot(p, k), iroot(a.q, k)
    if rp and rq then return Q(s * rp, rq) end
    return nil
  end
  -- 0.5 -> 1/2 (for exponents typed as decimals)
  local function ratOf(x)
    for q = 1, 12 do
      local p = x * q
      if abs(p - floor(p + 0.5)) < 1e-12 then return Q(floor(p + 0.5), q) end
    end
    return nil
  end

  local function fmtF(x)
    if x ~= x then return "undef" end
    if x == huge then return INF end
    if x == -huge then return "-" .. INF end
    if abs(x) < 1e-13 then return "0" end
    local s = fmt("%.6g", x)
    return (s:gsub("e%+?(%-?)0*(%d+)", "E%1%2"))
  end
  local function fmtQ(a)
    if a.f then return fmtF(a.f) end
    if a.q == 1 then return fmt("%.0f", a.p) end
    return fmt("%.0f/%.0f", a.p, a.q)
  end

  ---- expressions in a normal form: a sum of terms, each a coefficient times bases raised to
  ---- exact powers. Bases are variables, pi, square roots of whole numbers, and "atoms":
  ---- functions like sin(x), sums like (x+1) under a power, and powers like 2^x.
  local BASE = {}
  local printS, sfn, spow

  local function mkey(m)
    local ks = {}
    for k, e in pairs(m) do ks[#ks + 1] = k .. "^" .. fmtQ(e) end
    table.sort(ks)
    return table.concat(ks, "*")
  end
  local function collect(terms)
    local by, order = {}, {}
    for _, t in ipairs(terms) do
      local k = mkey(t.m)
      local e = by[k]
      if e then e.c = add(e.c, t.c)
      else
        e = { c = t.c, m = t.m, k = k }
        by[k] = e
        order[#order + 1] = e
      end
    end
    local out = {}
    for _, e in ipairs(order) do if not isZero(e.c) then out[#out + 1] = e end end
    return out
  end
  local function varsOf(S)
    local v = {}
    for _, t in ipairs(S) do
      for k in pairs(t.m) do for x in pairs(BASE[k].vars) do v[x] = true end end
    end
    return v
  end
  local function sconst(c) if isZero(c) then return {} end return { { c = c, m = {}, k = "" } } end
  local function sconstOf(S)
    if #S == 0 then return ZERO end
    if #S == 1 and next(S[1].m) == nil then return S[1].c end
    return nil
  end
  local function single(key, e) return { { c = ONE, m = { [key] = e or ONE } } } end
  local function svar(n)
    if not BASE[n] then BASE[n] = { kind = "var", s = n, inner = n, vars = { [n] = true } } end
    return single(n)
  end
  local function spi()
    if not BASE.pi then BASE.pi = { kind = "pi", s = PI, inner = PI, vars = {} } end
    return single("pi")
  end
  local function numBase(k)
    local key = "#" .. fmt("%.0f", k)
    if not BASE[key] then BASE[key] = { kind = "num", v = Q(k), s = fmt("%.0f", k), inner = fmt("%.0f", k), vars = {} } end
    return key
  end
  local function atom(kind, s, inner, b, e)
    local key = "@" .. s
    if not BASE[key] then
      b.kind, b.s, b.inner = kind, s, inner
      BASE[key] = b
    end
    return single(key, e)
  end

  local function tmul(a, b)
    local m, c = {}, mul(a.c, b.c)
    for k, e in pairs(a.m) do m[k] = e end
    for k, e in pairs(b.m) do
      local s = m[k] and add(m[k], e) or e
      if isZero(s) then m[k] = nil else m[k] = s end
    end
    local exps = nil
    for k, e in pairs(m) do
      local B = BASE[k]
      if B.kind == "num" and isInt(e) then
        c = mul(c, ipow(B.v, e.p))
        m[k] = nil
      elseif B.kind == "fn" and B.fn == "exp" then
        exps = exps or {}
        exps[#exps + 1] = k
      end
    end
    -- e^a * e^b = e^(a+b), (e^a)^2 = e^(2a)
    if exps and (#exps > 1 or not same(m[exps[1]], ONE)) then
      local arg = {}
      for _, k in ipairs(exps) do
        local part = {}
        for _, t in ipairs(BASE[k].arg) do part[#part + 1] = { c = mul(t.c, m[k]), m = t.m } end
        for _, t in ipairs(part) do arg[#arg + 1] = t end
        m[k] = nil
      end
      local r = { c = c, m = m }
      local ex = sfn("exp", collect(arg))
      local out = {}
      for _, t in ipairs(ex) do out[#out + 1] = tmul(r, t) end
      return out
    end
    return { { c = c, m = m } }
  end
  local function smul(A, B)
    local t = {}
    for _, a in ipairs(A) do
      for _, b in ipairs(B) do
        for _, x in ipairs(tmul(a, b)) do t[#t + 1] = x end
      end
    end
    return collect(t)
  end
  local function sadd(A, B)
    local t = {}
    for _, x in ipairs(A) do t[#t + 1] = x end
    for _, x in ipairs(B) do t[#t + 1] = x end
    return collect(t)
  end
  local function sneg(A)
    local t = {}
    for _, x in ipairs(A) do t[#t + 1] = { c = neg(x.c), m = x.m, k = x.k } end
    return t
  end
  local function ssub(A, B) return sadd(A, sneg(B)) end

  -- c^e for a number c and exact power e; √ of a fraction keeps its square-free part as a √ base
  local function cpow(c, e)
    if isInt(e) then return sconst(ipow(c, e.p)) end
    if c.f then
      if c.f < 0 then error("non-real") end
      return sconst(F(c.f ^ val(e)))
    end
    local r = qroot(c, e.q)
    if r then return sconst(ipow(r, e.p)) end
    if c.p < 0 then
      if e.q % 2 == 1 then return sneg(cpow(neg(c), e)) end
      error("non-real")
    end
    local n = c.p * c.q
    if e.q == 2 and n < 1e10 then
      local s, k, d = 1, n, 2
      while d * d <= k do
        while k % (d * d) == 0 do k, s = k / (d * d), s * d end
        d = d + 1
      end
      return collect(tmul({ c = ipow(Q(s, c.q), e.p), m = {} }, { c = ONE, m = { [numBase(k)] = Q(e.p, 2) } }))
    end
    return sconst(F(val(c) ^ val(e)))
  end

  local function paren(S)
    local s = printS(S)
    if #S == 1 and not s:find("[%+%-%*/]") then return s end
    return "(" .. s .. ")"
  end

  spow = function(A, E)
    local e = sconstOf(E)
    if not e then
      local es = printS(E)
      local s = paren(A) .. "^" .. (es:find("^[%w%.]+$") and es or ("(" .. es .. ")"))
      local vs = varsOf(A)
      for x in pairs(varsOf(E)) do vs[x] = true end
      return atom("pow", s, s, { b = A, e = E, vars = vs })
    end
    if e.f then
      e = ratOf(e.f) or e
      if e.f then
        local c = sconstOf(A)
        if c then return sconst(F(val(c) ^ e.f)) end
        error("decimal power")
      end
    end
    if #A == 0 then
      if val(e) > 0 then return {} end
      error("undef")
    end
    local t = A[1]
    if #A == 1 and (isInt(e) or val(t.c) > 0 or next(t.m) == nil) then
      local r = { c = ONE, m = {} }
      for k, x in pairs(t.m) do r.m[k] = mul(x, e) end
      local out = {}
      for _, ct in ipairs(cpow(t.c, e)) do
        for _, x in ipairs(tmul(ct, r)) do out[#out + 1] = x end
      end
      return collect(out)
    end
    if isInt(e) and e.p >= 0 and e.p <= 12 then
      local r = sconst(ONE)
      for _ = 1, e.p do r = smul(r, A) end
      return r
    end
    local inner = printS(A)
    return atom("sum", "(" .. inner .. ")", inner, { sum = A, vars = varsOf(A) }, e)
  end
  local function sdiv(A, B)
    local c = sconstOf(B)
    if c then return smul(A, sconst(inv(c))) end
    return smul(A, spow(B, sconst(Q(-1))))
  end

  ---- functions, with exact values where there's a well-known one (sin(π/6) = 1/2)
  local function sqrtOf(n) return single(numBase(n), HALF) end
  local function sinPi(r)   -- sin(r*π) for r with denominator 1, 2, 3, 4 or 6, else nil
    if r.f then return nil end
    local k = (r.p * 12 / r.q) % 24
    if k ~= floor(k) then return nil end
    local sign = 1
    if k >= 12 then k, sign = k - 12, -1 end
    if k > 6 then k = 12 - k end
    local v
    if k == 0 then v = {}
    elseif k == 2 then v = sconst(HALF)
    elseif k == 3 then v = smul(sconst(HALF), sqrtOf(2))
    elseif k == 4 then v = smul(sconst(HALF), sqrtOf(3))
    elseif k == 6 then v = sconst(ONE)
    else return nil end
    return sign < 0 and sneg(v) or v
  end
  local function piMultiple(A)   -- A = r*π (or 0): returns r
    if #A == 0 then return ZERO end
    if #A == 1 and A[1].m.pi and same(A[1].m.pi, ONE) and next(A[1].m, "pi") == nil and next(A[1].m) == "pi" then return A[1].c end
    return nil
  end
  local ATRIG = { asin = { ["0"] = ZERO, ["1/2"] = Q(1, 6), ["1"] = HALF, ["-1/2"] = Q(-1, 6), ["-1"] = Q(-1, 2) },
    acos = { ["1"] = ZERO, ["1/2"] = Q(1, 3), ["0"] = HALF, ["-1/2"] = Q(2, 3), ["-1"] = ONE },
    atan = { ["0"] = ZERO, ["1"] = Q(1, 4), ["-1"] = Q(-1, 4) } }
  sfn = function(name, A)
    local c = sconstOf(A)
    local r = piMultiple(A)
    if r and (name == "sin" or name == "cos" or name == "tan") then
      local s, co = sinPi(r), sinPi(add(r, HALF))
      if name == "sin" and s then return s end
      if name == "cos" and co then return co end
      if name == "tan" and s and co then
        if #co == 0 then error("undef") end
        return sdiv(s, co)
      end
    end
    if c and not c.f then
      if ATRIG[name] and ATRIG[name][fmtQ(c)] then return smul(sconst(ATRIG[name][fmtQ(c)]), spi()) end
      if name == "exp" and isZero(c) then return sconst(ONE) end
      if name == "ln" and same(c, ONE) then return {} end
      if name == "log" and c.q == 1 and c.p > 0 then
        local k = floor(math.log10(c.p) + 0.5)
        if 10 ^ k == c.p then return sconst(Q(k)) end
      end
      if name == "abs" then return sconst(val(c) < 0 and neg(c) or c) end
      if name == "floor" then return sconst(Q(floor(val(c)))) end
      if name == "ceiling" then return sconst(Q(math.ceil(val(c)))) end
      if name == "round" then return sconst(Q(floor(val(c) + 0.5))) end
    end
    if c and c.f then
      local fns = { sin = math.sin, cos = math.cos, tan = math.tan, asin = math.asin, acos = math.acos, atan = math.atan,
        sinh = math.sinh, cosh = math.cosh, tanh = math.tanh, ln = math.log, log = math.log10, exp = math.exp, abs = math.abs,
        floor = math.floor, ceiling = math.ceil, round = function(x) return floor(x + 0.5) end }
      if fns[name] then return sconst(F(fns[name](c.f))) end
    end
    -- ln(e^u) = u, e^(ln u) = u
    if #A == 1 and same(A[1].c, ONE) then
      local k, e = next(A[1].m)
      if k and next(A[1].m, k) == nil and same(e, ONE) and BASE[k].kind == "fn" then
        if name == "ln" and BASE[k].fn == "exp" then return BASE[k].arg end
        if name == "exp" and BASE[k].fn == "ln" then return BASE[k].arg end
      end
    end
    local inner = printS(A)
    local s
    if name == "abs" then s = "|" .. inner .. "|"
    elseif name == "exp" then
      if inner == "1" then s = "e"
      elseif inner:find("^[%w%.]+$") then s = "e^" .. inner
      else s = "e^(" .. inner .. ")" end
    else s = name .. "(" .. inner .. ")" end
    return atom("fn", s, s, { fn = name, arg = A, vars = varsOf(A) })
  end

  ---- writing a normal form back out, TI style: 3*x^2+2*x-5, x^3/3, (x^2-1)/(x+1)^2
  local ORDER = { num = 1, pi = 2, var = 3, fn = 4, pow = 4, sum = 5 }
  local function factorStr(k, e)
    local B = BASE[k]
    if same(e, ONE) then return B.s end
    if same(e, HALF) then return SQRT .. "(" .. B.inner .. ")" end
    local bs = B.s
    if B.kind == "pow" or (B.kind == "fn" and B.fn == "exp" and bs ~= "e") then bs = "(" .. bs .. ")" end
    if isInt(e) then return bs .. "^" .. fmtQ(e) end
    return bs .. "^(" .. fmtQ(e) .. ")"
  end
  local function sortedKeys(m)
    local ks = {}
    for k in pairs(m) do ks[#ks + 1] = k end
    table.sort(ks, function(a, b)
      local oa, ob = ORDER[BASE[a].kind], ORDER[BASE[b].kind]
      if oa ~= ob then return oa < ob end
      return a < b
    end)
    return ks
  end
  local function termStr(t, withDen)
    local nums, dens = {}, {}
    for _, k in ipairs(sortedKeys(t.m)) do
      local e = t.m[k]
      if val(e) > 0 then nums[#nums + 1] = factorStr(k, e)
      elseif withDen then dens[#dens + 1] = factorStr(k, neg(e)) end
    end
    local c = t.c
    local negative = val(c) < 0
    if negative then c = neg(c) end
    local cn, cd
    if c.f then cn = fmtF(c.f) else cn = fmt("%.0f", c.p) if c.q ~= 1 then cd = fmt("%.0f", c.q) end end
    if cn ~= "1" or #nums == 0 then table.insert(nums, 1, cn) end
    if cd then table.insert(dens, 1, cd) end
    local s = table.concat(nums, "*")
    if #dens > 0 then
      local d = table.concat(dens, "*")
      if #dens > 1 then d = "(" .. d .. ")" end
      s = s .. "/" .. d
    end
    return negative, s
  end
  local function deg(t)
    local d = 0
    for k, e in pairs(t.m) do if BASE[k].kind == "var" and val(e) > 0 then d = d + val(e) end end
    return d
  end
  printS = function(S)
    if #S == 0 then return "0" end
    local ts = {}
    for _, t in ipairs(S) do ts[#ts + 1] = t end
    table.sort(ts, function(a, b)
      local da, db = deg(a), deg(b)
      if da ~= db then return da > db end
      -- same degree: a^2 before a*b before b^2
      local names = {}
      for k in pairs(a.m) do if BASE[k].kind == "var" then names[#names + 1] = k end end
      for k in pairs(b.m) do if BASE[k].kind == "var" and not a.m[k] then names[#names + 1] = k end end
      table.sort(names)
      for _, k in ipairs(names) do
        local ea, eb = a.m[k] and val(a.m[k]) or 0, b.m[k] and val(b.m[k]) or 0
        if ea ~= eb then return ea > eb end
      end
      return (a.k or mkey(a.m)) < (b.k or mkey(b.m))
    end)
    -- terms over the same denominator are written once over it
    local groups, gl = {}, {}
    for _, t in ipairs(ts) do
      local dm, nm = {}, {}
      for k, e in pairs(t.m) do if val(e) < 0 and BASE[k].kind ~= "num" then dm[k] = neg(e) else nm[k] = e end end
      local dk = mkey(dm)
      local g = groups[dk]
      if not g then
        g = { dm = dm, terms = {} }
        groups[dk] = g
        gl[#gl + 1] = g
      end
      g.terms[#g.terms + 1] = { c = t.c, m = nm, full = t }
    end
    local out = {}
    for _, g in ipairs(gl) do
      if next(g.dm) == nil or #g.terms == 1 then
        for _, t in ipairs(g.terms) do
          local n, s = termStr(t.full, true)
          out[#out + 1] = { n, s }
        end
      else
        local parts = {}
        for i, t in ipairs(g.terms) do
          local n, s = termStr(t, false)
          parts[#parts + 1] = (n and "-" or (i > 1 and "+" or "")) .. s
        end
        local dens = {}
        for _, k in ipairs(sortedKeys(g.dm)) do dens[#dens + 1] = factorStr(k, g.dm[k]) end
        local d = table.concat(dens, "*")
        if #dens > 1 then d = "(" .. d .. ")" end
        out[#out + 1] = { false, "(" .. table.concat(parts) .. ")/" .. d }
      end
    end
    local s = ""
    for i, o in ipairs(out) do
      if o[1] then s = s .. "-" .. o[2] elseif i > 1 then s = s .. "+" .. o[2] else s = o[2] end
    end
    return s
  end

  ---- reading TI-style input
  local NAMES = { sin = 1, cos = 1, tan = 1, sec = 1, csc = 1, cot = 1, asin = 1, acos = 1, atan = 1, sinh = 1, cosh = 1,
    tanh = 1, ln = 1, log = 1, exp = 1, abs = 1, sqrt = 1, floor = 1, ceiling = 1, ceil = "ceiling", round = 1, mod = 1,
    derivative = 1, integral = 1, limit = 1, solve = 1, factor = 1, expand = 1, approx = 1, isprime = 1, gcd = 1, lcm = 1,
    arcsin = "asin", arccos = "acos", arctan = "atan" }
  local function lex(s)
    local toks, i = {}, 1
    while i <= #s do
      local c = s:sub(i, i)
      if c:find("%s") then i = i + 1
      elseif s:sub(i, i + 1) == PI then toks[#toks + 1] = { "pi" } i = i + 2
      elseif s:sub(i, i + 2) == SQRT then toks[#toks + 1] = { "name", "sqrt" } i = i + 3
      elseif s:sub(i, i + 2) == INF then toks[#toks + 1] = { "num", F(huge) } i = i + 3
      elseif c:find("[%d%.]") then
        local n = s:match("^%d*%.?%d*", i)
        if n == "." then error("bad number") end
        i = i + #n
        if n:find("%.") then toks[#toks + 1] = { "num", F(tonumber(n:sub(-1) == "." and n .. "0" or n)) }
        else toks[#toks + 1] = { "num", Q(tonumber(n)) } end
      elseif c:find("%a") then
        local w = s:match("^%a+", i)
        i = i + #w
        local lw = w:lower()
        local nm = NAMES[lw]
        if nm then toks[#toks + 1] = { "name", nm == 1 and lw or nm }
        else for ch in lw:gmatch(".") do toks[#toks + 1] = { "var", ch } end end
      elseif c:find("[%+%-%*/%^%(%),=!]") then toks[#toks + 1] = { c } i = i + 1
      else error("unexpected character") end
    end
    return toks
  end
  local toks, pos
  local function take(t)
    local k = toks[pos]
    if k and k[1] == t then pos = pos + 1 return k end
    return nil
  end
  local function expect(t) if not take(t) then error("expected " .. t) end end
  local parseExpr, unary, power
  local function startsFactor(k)
    return k ~= nil and (k[1] == "num" or k[1] == "var" or k[1] == "pi" or k[1] == "name" or k[1] == "(")
  end
  local function primary()
    local k = toks[pos]
    if not k then error("unexpected end") end
    pos = pos + 1
    if k[1] == "num" then return { "n", k[2] } end
    if k[1] == "var" then return { "v", k[2] } end
    if k[1] == "pi" then return { "pi" } end
    if k[1] == "(" then
      local e = parseExpr()
      expect(")")
      return e
    end
    if k[1] == "name" then
      local args = {}
      if take("(") then
        if not take(")") then
          repeat args[#args + 1] = parseExpr() until not take(",")
          expect(")")
        end
      else
        args[1] = power()
      end
      return { "f", k[2], args }
    end
    error("unexpected " .. k[1])
  end
  power = function()
    local b = primary()
    while take("!") do b = { "!", b } end
    if take("^") then return { "^", b, unary() } end
    return b
  end
  unary = function()
    if take("-") then return { "neg", unary() } end
    if take("+") then return unary() end
    return power()
  end
  local function term()
    local e = unary()
    while true do
      if take("*") then e = { "*", e, unary() }
      elseif take("/") then e = { "/", e, unary() }
      elseif startsFactor(toks[pos]) then e = { "*", e, power() }
      else return e end
    end
  end
  local function sum()
    local e = term()
    while true do
      if take("+") then e = { "+", e, term() }
      elseif take("-") then e = { "-", e, term() }
      else return e end
    end
  end
  parseExpr = function()
    local e = sum()
    if take("=") then return { "=", e, sum() } end
    return e
  end
  local function parse(s)
    toks, pos = lex(s), 1
    local e = parseExpr()
    if pos <= #toks then error("unexpected input") end
    return e
  end

  local FN1 = { sin = 1, cos = 1, tan = 1, sec = 1, csc = 1, cot = 1, asin = 1, acos = 1, atan = 1, sinh = 1, cosh = 1,
    tanh = 1, ln = 1, log = 1, exp = 1, abs = 1, floor = 1, ceiling = 1, round = 1 }
  local function canon(a)
    local k = a[1]
    if k == "n" then return sconst(a[2]) end
    if k == "v" then return svar(a[2]) end
    if k == "pi" then return spi() end
    if k == "+" then return sadd(canon(a[2]), canon(a[3])) end
    if k == "-" then return ssub(canon(a[2]), canon(a[3])) end
    if k == "neg" then return sneg(canon(a[2])) end
    if k == "*" then return smul(canon(a[2]), canon(a[3])) end
    if k == "/" then return sdiv(canon(a[2]), canon(a[3])) end
    if k == "^" then return spow(canon(a[2]), canon(a[3])) end
    if k == "!" then
      local c = sconstOf(canon(a[2]))
      if not (c and isInt(c) and c.p >= 0 and c.p <= 170) then error("factorial") end
      local r = ONE
      for i = 2, c.p do r = mul(r, Q(i)) end
      return sconst(r)
    end
    if k == "f" then
      local n, args = a[2], a[3]
      if n == "sqrt" then return spow(canon(args[1]), sconst(HALF)) end
      if n == "mod" then
        local x, y = sconstOf(canon(args[1])), sconstOf(canon(args[2]))
        if not (x and y) or isZero(y) then error("mod") end
        return sconst(add(x, neg(mul(y, Q(floor(val(x) / val(y)))))))
      end
      if FN1[n] and #args == 1 then return sfn(n, canon(args[1])) end
    end
    error("can't simplify")
  end

  ---- numbers from a normal form
  local FNUM = { sin = math.sin, cos = math.cos, tan = math.tan, asin = math.asin, acos = math.acos, atan = math.atan,
    sinh = math.sinh, cosh = math.cosh, tanh = math.tanh, ln = math.log, log = math.log10, exp = math.exp, abs = math.abs,
    floor = math.floor, ceiling = math.ceil, round = function(x) return floor(x + 0.5) end,
    sec = function(x) return 1 / math.cos(x) end, csc = function(x) return 1 / math.sin(x) end,
    cot = function(x) return 1 / math.tan(x) end }
  local evalS
  local function evalB(k, env)
    local B = BASE[k]
    if B.kind == "var" then
      local x = env[B.s]
      if not x then error("unknown " .. B.s) end
      return x
    end
    if B.kind == "pi" then return math.pi end
    if B.kind == "num" then return val(B.v) end
    if B.kind == "sum" then return evalS(B.sum, env) end
    if B.kind == "pow" then return evalS(B.b, env) ^ evalS(B.e, env) end
    return FNUM[B.fn](evalS(B.arg, env))
  end
  evalS = function(S, env)
    local s = 0
    for _, t in ipairs(S) do
      local x = val(t.c)
      for k, e in pairs(t.m) do
        local b, ev = evalB(k, env), val(e)
        if b < 0 and ev ~= floor(ev) then
          if e.f or e.q % 2 == 0 then return 0 / 0 end
          x = x * ((e.p % 2 == 0) and 1 or -1) * (-b) ^ ev
        else
          x = x * b ^ ev
        end
      end
      s = s + x
    end
    return s
  end
  local function finite(x) return x == x and x ~= huge and x ~= -huge end
  -- a decimal that is really a simple fraction is shown as one
  local function nice(x, tol)
    tol = tol or 1e-9
    for q = 1, 100 do
      local p = floor(x * q + 0.5)
      if abs(x * q - p) <= tol * q then return fmtQ(Q(p, q)), Q(p, q) end
    end
    return fmtF(x)
  end

  ---- derivatives
  local dS
  local function dBase(k, v)
    local B = BASE[k]
    if not B.vars[v] then return {} end
    if B.kind == "var" then return sconst(ONE) end
    if B.kind == "sum" then return dS(B.sum, v) end
    local self = single(k)
    if B.kind == "pow" then
      return smul(self, sadd(smul(dS(B.e, v), sfn("ln", B.b)), sdiv(smul(B.e, dS(B.b, v)), B.b)))
    end
    local u, n = B.arg, B.fn
    local two, mtwo = sconst(Q(2)), sconst(Q(-2))
    local outer
    if n == "sin" then outer = sfn("cos", u)
    elseif n == "cos" then outer = sneg(sfn("sin", u))
    elseif n == "tan" then outer = spow(sfn("cos", u), mtwo)
    elseif n == "sec" then outer = smul(sfn("sec", u), sfn("tan", u))
    elseif n == "csc" then outer = sneg(smul(sfn("csc", u), sfn("cot", u)))
    elseif n == "cot" then outer = sneg(spow(sfn("sin", u), mtwo))
    elseif n == "asin" then outer = spow(ssub(sconst(ONE), spow(u, two)), sconst(Q(-1, 2)))
    elseif n == "acos" then outer = sneg(spow(ssub(sconst(ONE), spow(u, two)), sconst(Q(-1, 2))))
    elseif n == "atan" then outer = spow(sadd(sconst(ONE), spow(u, two)), sconst(Q(-1)))
    elseif n == "sinh" then outer = sfn("cosh", u)
    elseif n == "cosh" then outer = sfn("sinh", u)
    elseif n == "tanh" then outer = spow(sfn("cosh", u), mtwo)
    elseif n == "ln" then outer = spow(u, sconst(Q(-1)))
    elseif n == "log" then outer = spow(smul(u, sfn("ln", sconst(Q(10)))), sconst(Q(-1)))
    elseif n == "exp" then outer = self
    elseif n == "abs" then outer = sdiv(u, self)
    else error("can't differentiate " .. n) end
    return smul(outer, dS(u, v))
  end
  dS = function(S, v)
    local out = {}
    for _, t in ipairs(S) do
      for k, e in pairs(t.m) do
        if BASE[k].vars[v] then
          local rest = { c = mul(t.c, e), m = {} }
          for k2, e2 in pairs(t.m) do if k2 ~= k then rest.m[k2] = e2 end end
          local em1 = add(e, Q(-1))
          if not isZero(em1) then rest.m[k] = em1 end
          for _, x in ipairs(smul({ rest }, dBase(k, v))) do out[#out + 1] = x end
        end
      end
    end
    return collect(out)
  end

  ---- antiderivatives (the usual table, plus integration by parts for x^n times sin, cos or e^)
  local function linearIn(S, v)   -- S = a*v + b, with a a number: returns a
    local a = nil
    for _, t in ipairs(S) do
      local dep = false
      for k in pairs(t.m) do if BASE[k].vars[v] then dep = true end end
      if dep then
        if a or not (t.m[v] and same(t.m[v], ONE) and next(t.m, v) == nil and next(t.m) == v) then return nil end
        a = t.c
      end
    end
    return a
  end
  local integ
  local function integT(t, v)
    local n = t.m[v] or ZERO
    local rest = { c = t.c, m = {} }
    local sk, se
    for k, e in pairs(t.m) do
      if k ~= v then
        if BASE[k].vars[v] then
          if sk then return nil end
          sk, se = k, e
        else
          rest.m[k] = e
        end
      end
    end
    local R = { rest }
    local vs = svar(v)
    if not sk then
      if same(n, Q(-1)) then return smul(R, sfn("ln", sfn("abs", vs))) end
      local n1 = add(n, ONE)
      return smul(smul(R, sconst(inv(n1))), spow(vs, sconst(n1)))
    end
    local B = BASE[sk]
    local G   -- antiderivative of the special factor alone
    if B.kind == "fn" then
      local a = linearIn(B.arg, v)
      if not a then return nil end
      local u = B.arg
      local ia = sconst(inv(a))
      if same(se, ONE) then
        if B.fn == "sin" then G = smul(ia, sneg(sfn("cos", u)))
        elseif B.fn == "cos" then G = smul(ia, sfn("sin", u))
        elseif B.fn == "exp" then G = smul(ia, sfn("exp", u))
        elseif B.fn == "sinh" then G = smul(ia, sfn("cosh", u))
        elseif B.fn == "cosh" then G = smul(ia, sfn("sinh", u))
        elseif B.fn == "ln" and isZero(n) then
          return smul(R, smul(ia, ssub(smul(u, sfn("ln", u)), u)))
        end
      elseif same(se, Q(-2)) and B.fn == "cos" and isZero(n) then
        return smul(R, smul(ia, sfn("tan", u)))
      end
    elseif B.kind == "sum" and isZero(n) then
      local a = linearIn(B.sum, v)
      if not a then return nil end
      if same(se, Q(-1)) then return smul(R, smul(sconst(inv(a)), sfn("ln", sfn("abs", B.sum)))) end
      local e1 = add(se, ONE)
      return smul(R, smul(sconst(inv(mul(a, e1))), spow(B.sum, sconst(e1))))
    elseif B.kind == "pow" and isZero(n) and next(varsOf(B.b)) == nil then
      local a = linearIn(B.e, v)
      if not a or not same(se, ONE) then return nil end
      return smul(R, sdiv(single(sk), smul(sconst(a), sfn("ln", B.b))))
    end
    if not G then return nil end
    if isZero(n) then return smul(R, G) end
    -- by parts: ∫ v^n g = v^n G - n ∫ v^(n-1) G
    if not (isInt(n) and n.p > 0 and n.p <= 4) then return nil end
    local lower = integ(smul(spow(vs, sconst(add(n, Q(-1)))), G), v)
    if not lower then return nil end
    return smul(R, ssub(smul(spow(vs, sconst(n)), G), smul(sconst(n), lower)))
  end
  integ = function(S, v)
    local out = {}
    for _, t in ipairs(S) do
      local r = integT(t, v)
      if not r then return nil end
      for _, x in ipairs(r) do out[#out + 1] = x end
    end
    return collect(out)
  end

  ---- substituting a value for a variable (exact)
  local subst
  local function substB(k, v, X)
    local B = BASE[k]
    if not B.vars[v] then return single(k) end
    if B.kind == "var" then return X end
    if B.kind == "sum" then return subst(B.sum, v, X) end
    if B.kind == "pow" then return spow(subst(B.b, v, X), subst(B.e, v, X)) end
    return sfn(B.fn, subst(B.arg, v, X))
  end
  subst = function(S, v, X)
    local out = {}
    for _, t in ipairs(S) do
      local r = sconst(t.c)
      for k, e in pairs(t.m) do r = smul(r, spow(substB(k, v, X), sconst(e))) end
      for _, x in ipairs(r) do out[#out + 1] = x end
    end
    return collect(out)
  end

  ---- numeric tools: integrals, limits, roots
  local function fnOf(S, v)
    return function(x)
      local ok, y = pcall(evalS, S, { [v] = x })
      if ok and type(y) == "number" then return y end
      return 0 / 0
    end
  end
  local function simpson(f, a, b)
    local function rec(a, b, fa, fm, fb, whole, depth)
      local m = (a + b) / 2
      local lm, rm = (a + m) / 2, (m + b) / 2
      local flm, frm = f(lm), f(rm)
      local left = (m - a) / 6 * (fa + 4 * flm + fm)
      local right = (b - m) / 6 * (fm + 4 * frm + fb)
      if depth > 14 or abs(left + right - whole) < 1e-9 * 15 * (1 + abs(whole)) then return left + right + (left + right - whole) / 15 end
      return rec(a, m, fa, flm, fm, left, depth + 1) + rec(m, b, fm, frm, fb, right, depth + 1)
    end
    local fa, fm, fb = f(a), f((a + b) / 2), f(b)
    local r = rec(a, b, fa, fm, fb, (b - a) / 6 * (fa + 4 * fm + fb), 0)
    if not finite(r) then return nil end
    return r
  end
  local function limitOf(f, p)
    local function side(sgn)
      local ys = {}
      for k = 2, 8 do
        local x
        if p == huge or p == -huge then x = (p > 0 and 1 or -1) * 10 ^ (k - 1) else x = p + sgn * 10 ^ (-k) end
        ys[#ys + 1] = f(x)
      end
      local n = #ys
      -- running off to infinity
      if finite(ys[n - 1]) and abs(ys[n - 1]) > 1e5 and abs(ys[n - 1]) > 4 * abs(ys[n - 3]) then
        return ys[n - 1] > 0 and huge or -huge, 0
      end
      local best, bi = huge, nil
      for i = 1, n - 1 do
        if finite(ys[i]) and finite(ys[i + 1]) then
          local d = abs(ys[i + 1] - ys[i])
          if d < best then best, bi = d, i + 1 end
        end
      end
      if not bi then return nil end
      return ys[bi], math.max(best * 10, 1e-9)
    end
    local r, rt = side(1)
    if p == huge or p == -huge then return r, rt end
    local l, lt = side(-1)
    if not r or not l then return nil end
    if r == huge or r == -huge or l == huge or l == -huge then
      if r == l then return r, 0 end
      return 0 / 0, 0
    end
    if abs(r - l) > math.max(rt, lt) * 10 + 1e-7 * math.max(1, abs(r)) then return 0 / 0, 0 end
    return (r + l) / 2, math.max(rt, lt)
  end
  -- real roots of a polynomial with decimal coefficients c[0..n]: between the roots of its derivative
  -- it only goes up or down, so each stretch has at most one root
  local function evalP(c, n, x)
    local y = 0
    for i = n, 0, -1 do y = y * x + c[i] end
    return y
  end
  local function polyRealRoots(c, n)
    while n > 0 and c[n] == 0 do n = n - 1 end
    if n == 0 then return {} end
    if n == 1 then return { -c[0] / c[1] } end
    local B = 1
    for i = 0, n - 1 do B = math.max(B, 1 + abs(c[i] / c[n])) end
    local d = {}
    for i = 1, n do d[i - 1] = i * c[i] end
    local pts = { -B }
    for _, r in ipairs(polyRealRoots(d, n - 1)) do pts[#pts + 1] = r end
    pts[#pts + 1] = B
    local roots = {}
    for i = 1, #pts - 1 do
      local a, b = pts[i], pts[i + 1]
      local fa, fb = evalP(c, n, a), evalP(c, n, b)
      if abs(fa) < 1e-12 * (1 + abs(c[n]) * B ^ n) and i > 1 then
        if #roots == 0 or abs(roots[#roots] - a) > 1e-9 then roots[#roots + 1] = a end
      elseif fa * fb < 0 then
        for _ = 1, 200 do
          local m = (a + b) / 2
          local fm = evalP(c, n, m)
          if fm == 0 or b - a < 1e-15 * (1 + abs(m)) then a, b = m, m break end
          if (fm < 0) == (fa < 0) then a, fa = m, fm else b = m end
        end
        roots[#roots + 1] = (a + b) / 2
      end
    end
    return roots
  end
  local function polyCoeffs(S, v)
    local cs, n = {}, 0
    for _, t in ipairs(S) do
      local d = ZERO
      for k, e in pairs(t.m) do
        if k == v then d = e else return nil end
      end
      if not isInt(d) or d.p < 0 then return nil end
      cs[d.p] = add(cs[d.p] or ZERO, t.c)
      if d.p > n then n = d.p end
    end
    for i = 0, n do cs[i] = cs[i] or ZERO end
    return cs, n
  end
  local function divisors(n)
    n = abs(n)
    local out = {}
    if n == 0 or n > 1e9 then return out end
    local i = 1
    while i * i <= n do
      if n % i == 0 then
        out[#out + 1] = i
        if i * i ~= n then out[#out + 1] = n / i end
      end
      i = i + 1
    end
    return out
  end
  -- integer coefficients for a polynomial with fraction coefficients: (ints, multiplier)
  local function toInts(cs, n)
    local L = 1
    for i = 0, n do L = L * cs[i].q / igcd(L, cs[i].q) end
    local a = {}
    for i = 0, n do a[i] = cs[i].p * (L / cs[i].q) end
    return a, L
  end
  -- exact rational roots of an integer polynomial a[0..n] (a[0] ~= 0), each with its multiplicity;
  -- returns them and what's left after dividing them out
  local function rationalRoots(a, n)
    local found = {}
    local ps, qs = divisors(a[0]), divisors(a[n])
    local tried = {}
    for _, q in ipairs(qs) do
      for _, p in ipairs(ps) do
        for _, s in ipairs({ 1, -1 }) do
          local r = Q(s * p, q)
          local key = fmtQ(r)
          if not tried[key] and n > 0 then
            tried[key] = true
            local mult = 0
            while n > 0 do
              -- synthetic division by (q*x - p): quotient b, remainder must be 0
              local rp, rq = s * p / igcd(p, q), q / igcd(p, q)
              local b, rem = {}, 0
              local carry = 0
              local ok = true
              for i = n, 1, -1 do
                local cur = a[i] + carry
                if cur % rq ~= 0 then ok = false break end
                b[i - 1] = cur / rq
                carry = b[i - 1] * rp
              end
              if not ok or a[0] + carry ~= 0 then break end
              mult = mult + 1
              a, n = b, n - 1
            end
            if mult > 0 then found[#found + 1] = { r = r, m = mult } end
          end
        end
      end
    end
    return found, a, n
  end
  local function quadRoots(c0, c1, c2)   -- exact: list of { text, value }
    local D = add(mul(c1, c1), neg(mul(Q(4), mul(c2, c0))))
    local dv = val(D)
    if dv < 0 then return {} end
    local twoA = mul(Q(2), c2)
    local r = mul(neg(c1), inv(twoA))
    if isZero(D) then return { { fmtQ(r), val(r) } } end
    local sq = cpow(D, HALF)
    local out = {}
    for _, sg in ipairs({ -1, 1 }) do
      local root = sadd(sconst(r), smul(sconst(mul(Q(sg), inv(twoA))), sq))
      local c = sconstOf(root)
      if c then out[#out + 1] = { fmtQ(c), val(c) }
      else
        -- (a + b√k)/L
        local s = nil
        local cr, ck, kk = ZERO, nil, nil
        for _, t in ipairs(root) do
          if next(t.m) == nil then cr = t.c else ck, kk = t.c, BASE[next(t.m)].inner end
        end
        if ck and not cr.f and not ck.f then
          local L = cr.q * ck.q / igcd(cr.q, ck.q)
          local a1, a2 = cr.p * L / cr.q, ck.p * L / ck.q
          local rad = SQRT .. "(" .. kk .. ")"
          local bpart = (abs(a2) == 1) and rad or (fmt("%.0f", abs(a2)) .. "*" .. rad)
          if a1 == 0 then s = (a2 < 0 and "-" or "") .. bpart
          else s = fmt("%.0f", a1) .. (a2 < 0 and "-" or "+") .. bpart end
          if L ~= 1 then s = (a1 == 0) and (s .. "/" .. fmt("%.0f", L)) or ("(" .. s .. ")/" .. fmt("%.0f", L)) end
        end
        out[#out + 1] = { s or printS(root), evalS(root, {}) }
      end
    end
    return out
  end
  local function polyRoots(cs, n, approx)
    local roots = {}
    local low = 0
    while low < n and isZero(cs[low]) do low = low + 1 end
    if low > 0 then roots[#roots + 1] = { "0", 0 } end
    local c = {}
    for i = low, n do c[i - low] = cs[i] end
    n = n - low
    local exact = true
    for i = 0, n do if c[i].f then exact = false end end
    if exact and n > 0 then
      local a, mult = toInts(c, n)
      local found, rest, rn = rationalRoots(a, n)
      for _, f in ipairs(found) do roots[#roots + 1] = { fmtQ(f.r), val(f.r) } end
      c, n = {}, rn
      for i = 0, rn do c[i] = Q(rest[i]) end
      if n == 1 then
        local r = mul(neg(c[0]), inv(c[1]))
        roots[#roots + 1] = { fmtQ(r), val(r) }
        n = 0
      elseif n == 2 then
        for _, r in ipairs(quadRoots(c[0], c[1], c[2])) do roots[#roots + 1] = r end
        n = 0
      end
    end
    if n > 0 then
      local fc = {}
      for i = 0, n do fc[i] = val(c[i]) end
      for _, r in ipairs(polyRealRoots(fc, n)) do roots[#roots + 1] = { nice(r, 1e-10), r } end
    end
    return roots
  end
  local function numericRoots(S, v)
    local f = fnOf(S, v)
    local roots = {}
    local function scan(a, b, step)
      local x0, y0 = a, f(a)
      local x = a
      while x < b do
        local x1 = math.min(b, x + step)
        local y1 = f(x1)
        if finite(y0) and finite(y1) then
          if y0 == 0 then roots[#roots + 1] = x0
          elseif y0 * y1 < 0 then
            local lo, hi, flo = x0, x1, y0
            for _ = 1, 100 do
              local m = (lo + hi) / 2
              local fm = f(m)
              if not finite(fm) then break end
              if (fm < 0) == (flo < 0) then lo, flo = m, fm else hi = m end
            end
            local r = (lo + hi) / 2
            local fr = f(r)
            if finite(fr) and abs(fr) < 1e-6 * (1 + abs(y0) + abs(y1)) then roots[#roots + 1] = r end
          end
        end
        x0, y0, x = x1, y1, x1
        if #roots > 40 then return end
      end
    end
    scan(-1000, -20, 0.5)
    scan(-20, 20, 0.02)
    scan(20, 1000, 0.5)
    table.sort(roots, function(a, b) return abs(a) < abs(b) end)
    local out, more = {}, #roots > 6
    for i = 1, math.min(6, #roots) do out[#out + 1] = { nice(roots[i], 1e-9), roots[i] } end
    return out, more
  end

  ---- the calls Nova makes
  local function varName(a)
    if a and a[1] == "v" then return a[2] end
    error("expected a variable")
  end
  local function soleVar(S, v)
    for x in pairs(varsOf(S)) do if x ~= v then return false end end
    return true
  end
  local function value(a)   -- a bound or limit point: number (decimal) and exact form
    if a[1] == "neg" and a[2][1] == "n" and a[2][2].f == huge then return -huge end
    local S = canon(a)
    if next(varsOf(S)) ~= nil then error("bound has a variable") end
    if #S == 1 and next(S[1].m) == nil and S[1].c.f == huge then return huge end
    return evalS(S, {}), S
  end
  local top
  local function solveCmd(eqA, v, approx)
    local lhs, rhs = eqA, nil
    if eqA[1] == "=" then lhs, rhs = eqA[2], eqA[3] end
    local S = canon(lhs)
    if rhs then S = ssub(S, canon(rhs)) end
    if not soleVar(S, v) then return nil end
    if #S == 0 then return "true" end
    if not varsOf(S)[v] then return "false" end
    local roots, more
    local cs, n = polyCoeffs(S, v)
    if cs then roots = polyRoots(cs, n, approx) else roots, more = numericRoots(S, v) end
    if #roots == 0 then return "false" end
    table.sort(roots, function(a, b) return a[2] < b[2] end)
    local out, last = {}, nil
    for _, r in ipairs(roots) do
      if not last or abs(r[2] - last) > 1e-9 * (1 + abs(r[2])) then
        out[#out + 1] = v .. "=" .. (approx and fmtF(r[2]) or r[1])
        last = r[2]
      end
    end
    return table.concat(out, " or ") .. (more and " or ..." or "")
  end
  local function intFactor(n)
    local parts, d = {}, 2
    while d * d <= n do
      local k = 0
      while n % d == 0 do n, k = n / d, k + 1 end
      if k > 0 then parts[#parts + 1] = fmt("%.0f", d) .. (k > 1 and ("^" .. k) or "") end
      d = d + (d == 2 and 1 or 2)
    end
    if n > 1 then parts[#parts + 1] = fmt("%.0f", n) end
    return table.concat(parts, "*")
  end
  local function factorCmd(a)
    local S = canon(a)
    local c = sconstOf(S)
    if c then
      if isInt(c) and c.p > 1 and c.p < 1e12 then return intFactor(c.p) end
      return printS(S)
    end
    local v = next(varsOf(S))
    if not v or next(varsOf(S), v) ~= nil then return printS(S) end
    local cs, n = polyCoeffs(S, v)
    if not cs then return printS(S) end
    for i = 0, n do if cs[i].f then return printS(S) end end
    local low = 0
    while low < n and isZero(cs[low]) do low = low + 1 end
    local c2 = {}
    for i = low, n do c2[i - low] = cs[i] end
    local m = n - low
    local a2, L = toInts(c2, m)
    local g = 0
    for i = 0, m do g = igcd(g, a2[i]) end
    if a2[m] < 0 then g = -g end
    for i = 0, m do a2[i] = a2[i] / g end
    local const = Q(g, L)
    local found, rest, rn = rationalRoots(a2, m)
    local fs = {}
    if low > 0 then fs[#fs + 1] = v .. (low > 1 and ("^" .. low) or "") end
    for _, f in ipairs(found) do
      local r = f.r
      local lin
      if r.q == 1 then
        lin = r.p == 0 and v or (v .. (r.p < 0 and "+" or "-") .. fmt("%.0f", abs(r.p)))
      else
        lin = fmt("%.0f", r.q) .. "*" .. v .. (r.p < 0 and "+" or "-") .. fmt("%.0f", abs(r.p))
      end
      fs[#fs + 1] = "(" .. lin .. ")" .. (f.m > 1 and ("^" .. f.m) or "")
    end
    if rn > 0 then
      local terms = {}
      for i = 0, rn do if rest[i] ~= 0 then terms[#terms + 1] = { c = Q(rest[i]), m = (i > 0) and { [v] = Q(i) } or {} } end end
      local rs = printS(collect(terms))
      fs[#fs + 1] = (#fs > 0 or not same(const, ONE)) and ("(" .. rs .. ")") or rs
    end
    local cs2 = ""
    if same(const, Q(-1)) then cs2 = "-"
    elseif not same(const, ONE) then cs2 = fmtQ(const) .. "*" end
    -- a lone linear factor doesn't need its parentheses: factor(2x-4) = 2*(x-2)
    return cs2 .. table.concat(fs, "*")
  end
  top = function(a, approx)
    if a[1] == "f" then
      local n, A = a[2], a[3]
      if n == "approx" then return top(A[1], true) end
      if n == "derivative" then return printS(dS(canon(A[1]), varName(A[2]))) end
      if n == "integral" then
        local S, v = canon(A[1]), varName(A[2])
        if #A >= 4 then
          local lo, loS = value(A[3])
          local hi, hiS = value(A[4])
          if not soleVar(S, v) then return nil end
          local F_ = integ(S, v)
          if F_ and not approx and loS and hiS then
            -- the antiderivative is only trusted if the function stays finite in between
            local f, okRange = fnOf(S, v), true
            for i = 1, 63 do if not finite(f(lo + (hi - lo) * i / 64)) then okRange = false end end
            if okRange then
              local r = ssub(subst(F_, v, hiS), subst(F_, v, loS))
              return printS(r)
            end
          end
          if F_ and (lo == huge or lo == -huge or hi == huge or hi == -huge) then
            local g = fnOf(F_, v)
            local function at(x)
              if x == huge or x == -huge then return (limitOf(g, x)) end
              return g(x)
            end
            local r = at(hi) - at(lo)
            if finite(r) then return approx and fmtF(r) or nice(r, 1e-7) end
            return nil
          end
          if lo == huge or lo == -huge or hi == huge or hi == -huge then return nil end
          local r = simpson(fnOf(S, v), lo, hi)
          if not r then return nil end
          return fmtF(r)
        end
        local F_ = integ(S, v)
        if not F_ then return nil end
        return printS(F_)
      end
      if n == "limit" then
        local S, v = canon(A[1]), varName(A[2])
        if not soleVar(S, v) then return nil end
        local p, pS = value(A[3])
        -- a function that's fine at the point: just put the point in
        if pS and p ~= huge and p ~= -huge then
          local ok, r = pcall(subst, S, v, pS)
          if ok then
            local y = evalS(r, {})
            if finite(y) then return approx and fmtF(y) or printS(r) end
          end
        end
        local y, tol = limitOf(fnOf(S, v), p)
        if not y then return nil end
        if y ~= y then return "undef" end
        if y == huge or y == -huge then return fmtF(y) end
        if approx then return fmtF(y) end
        return (nice(y, math.max(tol, 1e-9)))
      end
      if n == "solve" then return solveCmd(A[1], varName(A[2]), approx) end
      if n == "factor" then return factorCmd(A[1]) end
      if n == "expand" then return printS(canon(A[1])) end
      if n == "isprime" then
        local c = sconstOf(canon(A[1]))
        if not (c and isInt(c) and c.p >= 0 and c.p < 1e13) then return nil end
        local p = c.p
        if p < 2 then return "false" end
        local d = 2
        while d * d <= p do
          if p % d == 0 then return "false" end
          d = d + (d == 2 and 1 or 2)
        end
        return "true"
      end
      if n == "gcd" or n == "lcm" then
        local x, y = sconstOf(canon(A[1])), sconstOf(canon(A[2]))
        if not (x and y and isInt(x) and isInt(y)) then return nil end
        local g = igcd(x.p, y.p)
        if n == "gcd" then return fmt("%.0f", g) end
        return fmt("%.0f", abs(x.p * y.p) / g)
      end
    end
    local S = canon(a)
    if approx then
      if next(varsOf(S)) == nil then return fmtF(evalS(S, {})) end
      return nil
    end
    return printS(S)
  end

  return function(s)
    local ok, r = pcall(function() return top(parse(s), false) end)
    if ok and type(r) == "string" and r ~= "" and not r:find("nan") and not r:find("inf") then return r end
    return nil
  end
end)()
---------------------------------------------------------------------
-- math tools (calculator CAS engine)
---------------------------------------------------------------------
local mathFns = {}
for w in ("sin cos tan sec csc cot asin acos atan arcsin arccos arctan sinh cosh tanh sqrt ln log abs exp "
  .. "pi e inf infinity floor ceiling round mod"):gmatch("%S+") do
  mathFns[w] = true
end

local function looksLikeMath(e, strict)
  if e == nil or e == "" then return false end
  local hasVar = false
  for w in e:gmatch("%a+") do
    if #w == 1 then hasVar = true
    elseif not mathFns[w] then return false end
  end
  local hasSym = e:find("[%+%-%*/%^%(%)=!]") ~= nil
  local hasDigit = e:find("%d") ~= nil
  -- strict: plain text like "h2o" or "co2" must not be treated as math
  if strict then return hasSym or (hasDigit and not e:find("%a")) end
  return hasSym or hasDigit or hasVar
end

local function prepExpr(e)
  e = " " .. e .. " "
  e = e:gsub("%s+plus%s+", "+")
  e = e:gsub("%s+minus%s+", "-")
  e = e:gsub("%s+times%s+", "*")
  e = e:gsub("%s+multiplied by%s+", "*")
  e = e:gsub("%s+divided by%s+", "/")
  e = e:gsub("%s+over%s+", "/")
  e = e:gsub("%s+to the power of%s+", "^")
  e = e:gsub("%s+squared", "^2")
  e = e:gsub("%s+cubed", "^3")
  e = e:gsub("square root of%s*", "sqrt ")
  e = e:gsub("cube root of%s*(%-?[%d%.%^]+)", "(%1)^(1/3)")
  e = e:gsub("sqrt%s+([%w%.%^]+)", "sqrt(%1)")
  e = trim(e)
  e = e:gsub("sqrt%(", "\226\136\154(")                    -- square root sign
  e = e:gsub("%f[%a]pi%f[%A]", "\207\128")                -- pi
  e = e:gsub("%f[%a]infinity%f[%A]", "\226\136\158")      -- infinity
  e = e:gsub("%f[%a]inf%f[%A]", "\226\136\158")
  e = e:gsub("%f[%a]e%^(%b())", "exp%1")
  e = e:gsub("%f[%a]e%^([%w%.]+)", "exp(%1)")
  e = e:gsub("%f[%a]e%f[%A]", "exp(1)")
  return e
end

local function findVar(e)
  if e:find("%f[%a]x%f[%A]") then return "x" end
  for v in e:gmatch("%f[%a](%a)%f[%A]") do
    if v ~= "e" and v ~= "i" then return v end
  end
  return "x"
end

local function tiEval(expr)
  if not math.evalStr then return nil end
  local ok, res = pcall(math.evalStr, expr)
  if not ok or res == nil or res == "" then return nil end
  res = tostring(res)
  if res:lower():find("error") then return nil end
  return res
end
-- CAS models answer solve(); the CX II and CX without CAS (and the PC window) don't, so Nova
-- uses its own math engine first there, and the calculator's number evaluator after it
local HAS_CAS = nil
local function cas(expr)
  if HAS_CAS == nil then
    local r = tiEval("solve(x^2=4,x)")
    HAS_CAS = r ~= nil and r:find("x=") ~= nil
  end
  if HAS_CAS then return tiEval(expr) or LCAS(expr) end
  return LCAS(expr) or tiEval(expr)
end

local function withApprox(expr, res)
  if res:find("%a") then
    if not (res:find("^%a=") and (res:find("/") or res:find("[\128-\255]"))) then return res end
  elseif not (res:find("/") or res:find("[\128-\255]")) then
    return res
  end
  local ap = cas("approx(" .. expr .. ")")
  if ap then ap = ap:gsub("%.$", "") end
  if ap and ap ~= res then return res .. "  (about " .. ap .. ")" end
  return res
end

local function convertUnits(s)
  s = s:gsub("^convert%s+", ""):gsub("degrees%s+", ""):gsub("degree%s+", "")
  s = s:gsub("^what is%s+", ""):gsub("^what's%s+", ""):gsub("^whats%s+", ""):gsub("^how much is%s+", "")
  local n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+to%s+(%a+)$")
  if not n then n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+in%s+(%a+)$") end
  if not n then n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+into%s+(%a+)$") end
  if not n then
    -- "how many m in 2 km", "how many m are (there) in 2 km", "how many m is 2 km"
    local a, rest = s:match("^how many%s+(%a+)%s+(.+)$")
    local num, b
    if a then
      rest = rest:gsub("^are there in%s+", "in "):gsub("^are in%s+", "in "):gsub("^is%s+", "in ")
      num, b = rest:match("^in%s+(%S+)%s+(%a+)$")
    end
    if num then
      if num == "a" or num == "an" or num == "one" then num = "1" end
      n, u1, u2 = num, b, a
    end
  end
  if not n then return nil end
  local x = tonumber(n)
  if not x then return nil end
  local t1, t2 = tempNames[u1], tempNames[u2]
  if t1 and t2 then
    local c = x
    if t1 == "f" then c = (x - 32) * 5 / 9 elseif t1 == "k" then c = x - 273.15 end
    local r = c
    if t2 == "f" then r = c * 9 / 5 + 32 elseif t2 == "k" then r = c + 273.15 end
    return fmt(x) .. " degrees " .. t1:upper() .. " = " .. fmt(r) .. " degrees " .. t2:upper() .. "."
  end
  local a, b = units[u1], units[u2]
  if not a or not b then return nil end
  if a.d ~= b.d then return "I can't convert " .. u1 .. " to " .. u2 .. ": one is " .. a.d .. " and the other is " .. b.d .. "." end
  return fmt(x) .. " " .. u1 .. " = " .. fmt(x * a.f / b.f) .. " " .. u2 .. "."
end

local NO_CAS = "I couldn't compute that. Check the expression (use * for multiplication and parentheses for functions, like sin(x)), or try it in a Calculator page."

local function mathTool(s)
  s = s:gsub("[%?]+$", "")
  s = s:gsub("^please%s+", ""):gsub("^can you%s+", ""):gsub("^could you%s+", "")
  s = trim(s)
  -- "1,200" is one number; commas inside brackets separate arguments, so those stay
  s = s:gsub("%b()", function(b) return (b:gsub(",", "\1")) end)
  s = s:gsub("%b{}", function(b) return (b:gsub(",", "\1")) end)
  s = s:gsub("%f[%d%.,]%d%d?%d?,[%d,]*%d", function(num)
    if num:gsub("^%d+", ""):gsub(",%d%d%d", "") == "" then return (num:gsub(",", "")) end
  end)
  s = s:gsub("\1", ",")

  -- percentages
  local p, of = s:match("([%d%.]+)%s*%%%s*of%s*([%d%.]+)")
  if not p then p, of = s:match("([%d%.]+)%s*percent%s*of%s*([%d%.]+)") end
  if p and tonumber(p) and tonumber(of) then
    return p .. "% of " .. of .. " is " .. fmt(tonumber(p) * tonumber(of) / 100) .. "."
  end

  -- fractions of a number: "half of 80", "what is 3/4 of 120"
  local fq = s
  for _, pre in ipairs({ "what is ", "what's ", "whats ", "calculate ", "how much is " }) do
    if fq:sub(1, #pre) == pre then fq = trim(fq:sub(#pre + 1)) break end
  end
  local part, whole = fq:match("^(.-)%s+of%s+(%d*%.?%d+)$")
  if part then
    local named = { half = "1/2", ["a half"] = "1/2", ["one half"] = "1/2", ["a third"] = "1/3",
      ["one third"] = "1/3", ["two thirds"] = "2/3", ["a quarter"] = "1/4", ["one quarter"] = "1/4",
      ["three quarters"] = "3/4" }
    local top, bot = (named[part] or part):match("^(%d+)%s*/%s*(%d+)$")
    if top and tonumber(bot) ~= 0 then
      return capFirst(part) .. " of " .. whole .. " is " .. fmt(tonumber(whole) * tonumber(top) / tonumber(bot)) .. "."
    end
  end

  -- unit conversions
  local conv = convertUnits(s)
  if conv then return conv end

  -- primes, gcd, lcm
  local np = s:match("^is%s+(%d+)%s+a?%s*prime")
  if np then
    local r = cas("isPrime(" .. np .. ")")
    if r == "true" then return "Yes, " .. np .. " is prime." end
    if r == "false" then
      local f = cas("factor(" .. np .. ")")
      return "No, " .. np .. " is not prime" .. (f and (". Its prime factorization is " .. f) or "") .. "."
    end
  end
  local g1, g2 = s:match("gc[df]%s+of%s+(%d+)%s+and%s+(%d+)")
  if not g1 then g1, g2 = s:match("greatest common %a+%s+of%s+(%d+)%s+and%s+(%d+)") end
  if g1 then
    local r = cas("gcd(" .. g1 .. "," .. g2 .. ")")
    if r then return "The greatest common factor of " .. g1 .. " and " .. g2 .. " is " .. r .. "." end
  end
  local l1, l2 = s:match("lcm%s+of%s+(%d+)%s+and%s+(%d+)")
  if not l1 then l1, l2 = s:match("least common multiple%s+of%s+(%d+)%s+and%s+(%d+)") end
  if l1 then
    local r = cas("lcm(" .. l1 .. "," .. l2 .. ")")
    if r then return "The least common multiple of " .. l1 .. " and " .. l2 .. " is " .. r .. "." end
  end

  -- random numbers
  local r1, r2 = s:match("random number between%s+(%-?%d+)%s+and%s+(%-?%d+)")
  if r1 then
    local a, b = tonumber(r1), tonumber(r2)
    if a > b then a, b = b, a end
    return "Your random number: " .. math.random(a, b) .. "."
  end
  if s:find("random number") or s:find("roll a die") or s:find("roll a dice") then
    return "I rolled a " .. math.random(6) .. "."
  end
  if s:find("flip a coin") or s:find("coin flip") or s:find("toss a coin") then
    return "It's " .. pick({ "heads", "tails" }) .. "!"
  end

  -- calculus
  local e = s:match("derivative of%s+(.+)") or s:match("^differentiate%s+(.+)") or s:match("^d/dx%s*(.+)")
      or s:match("^derive%s+(.+)")
  if e then
    local wrt = e:match("with respect to%s+(%a)$")
    e = trim(e:gsub("with respect to%s+%a$", ""))
    if looksLikeMath(e) then
      local ex = prepExpr(e)
      local v = wrt or findVar(ex)
      local r = cas("derivative(" .. ex .. "," .. v .. ")")
      if r then return "The derivative of " .. e .. " with respect to " .. v .. " is " .. r .. "." end
      return NO_CAS
    end
  end

  local ie, ia, ib = s:match("integral of%s+(.+)%s+from%s+(%S+)%s+to%s+(%S+)")
  if not ie then ie, ia, ib = s:match("^integrate%s+(.+)%s+from%s+(%S+)%s+to%s+(%S+)") end
  if ie and looksLikeMath(ie) then
    local ex = prepExpr(ie)
    local v = findVar(ex)
    local expr = "integral(" .. ex .. "," .. v .. "," .. prepExpr(ia) .. "," .. prepExpr(ib) .. ")"
    local r = cas(expr)
    if r then return "The integral of " .. ie .. " from " .. ia .. " to " .. ib .. " is " .. withApprox(expr, r) .. "." end
    return NO_CAS
  end
  ie = s:match("integral of%s+(.+)") or s:match("^integrate%s+(.+)") or s:match("antiderivative of%s+(.+)")
  if ie and looksLikeMath(ie) then
    local ex = prepExpr(ie)
    local v = findVar(ex)
    local r = cas("integral(" .. ex .. "," .. v .. ")")
    if r then return "The integral of " .. ie .. " is " .. r .. " + C." end
    return NO_CAS
  end

  local le, lv, lp = s:match("limit of%s+(.+)%s+as%s+(%a)%s+approaches%s+(.+)")
  if not le then le, lv, lp = s:match("limit of%s+(.+)%s+as%s+(%a)%s+goes to%s+(.+)") end
  if not le then le, lv, lp = s:match("^lim%s+(.+)%s+as%s+(%a)%s+%->%s*(.+)") end
  if not le then le, lv, lp = s:match("limit of%s+(.+)%s+as%s+(%a)%s*%->%s*(.+)") end
  if le and looksLikeMath(le) then
    local r = cas("limit(" .. prepExpr(le) .. "," .. lv .. "," .. prepExpr(lp) .. ")")
    if r then
      if r == "undef" then return "That limit does not exist (the calculator says undef)." end
      return "The limit of " .. le .. " as " .. lv .. " approaches " .. lp .. " is " .. r .. "."
    end
    return NO_CAS
  end

  -- algebra
  local se, sv = s:match("^solve%s+(.+)%s+for%s+(%a)$")
  if not se then se = s:match("^solve%s+(.+)") end
  if not se then se = s:match("^find%s+x%s+if%s+(.+)") end
  if se and looksLikeMath(se) then
    local ex = prepExpr(se)
    if not ex:find("=") then ex = ex .. "=0" end
    local v = sv or findVar(ex)
    local expr = "solve(" .. ex .. "," .. v .. ")"
    local r = cas(expr)
    if r then
      if r == "false" then return "That equation has no real solution." end
      if r == "true" then return "That equation is true for every value of " .. v .. "." end
      return "Solving " .. se .. " gives: " .. withApprox(expr, r)
    end
    return NO_CAS
  end

  local done = { factor = "Factored", expand = "Expanded", simplify = "Simplified" }
  for _, op in ipairs({ "factor", "expand", "simplify" }) do
    local fe = s:match("^" .. op .. "%s+(.+)")
    if fe and looksLikeMath(fe) then
      local fn = (op == "simplify") and "" or op
      local r = cas(fn .. "(" .. prepExpr(fe) .. ")")
      if r then return done[op] .. ": " .. r end
      return NO_CAS
    end
  end

  -- plain expressions, with or without "what is" in front
  local body = s
  for _, pre in ipairs({ "what is", "what's", "whats", "calculate", "compute", "evaluate", "how much is", "find" }) do
    if body:sub(1, #pre + 1) == pre .. " " then body = trim(body:sub(#pre + 2)) break end
  end
  body = body:gsub("^the square root", "square root"):gsub("^the cube root", "cube root")
  -- "square of 12" and "cube of 3" on their own: one number only, so a sum is never misread
  local pw, num = body:gsub("^the ", ""):match("^(%a+) of (%-?%d*%.?%d+)$")
  if pw == "square" or pw == "cube" then
    local e = "(" .. num .. ")^" .. (pw == "square" and 2 or 3)
    local r = cas(e)
    if r then return pw .. " of " .. num .. " = " .. withApprox(e, r) end
    return NO_CAS
  end
  -- "add 5 and 7", "subtract 3 from 10": exactly two numbers, in the order the calculation needs
  for _, c in ipairs({ { "add", "and", "+" }, { "add", "to", "+" }, { "sum of", "and", "+" },
      { "subtract", "from", "-" }, { "multiply", "by", "*" }, { "product of", "and", "*" }, { "divide", "by", "/" } }) do
    local a, b = body:gsub("^the ", ""):match("^" .. c[1] .. " (%-?%d*%.?%d+) " .. c[2] .. " (%-?%d*%.?%d+)$")
    if a then
      if c[3] == "-" then a, b = b, a end
      local e = "(" .. a .. ")" .. c[3] .. "(" .. b .. ")"
      local r = cas(e)
      if r then return body .. " = " .. withApprox(e, r) end
      return NO_CAS
    end
  end
  -- "3 x 4": an x between numbers means times, unless another x is left over (then it is algebra)
  local timesX = body:gsub("([%d%.%)])%s*x%s*%f[%d%.%(]", "%1*")
  if timesX:find("%f[%a]x%f[%A]") then timesX = body end
  local tryExpr = trim(prepExpr(timesX))
  if looksLikeMath(timesX:gsub("plus", "+"):gsub("minus", "-"):gsub("times", "*"):gsub("divided by", "/")
      :gsub("multiplied by", "*"):gsub("squared", "^2"):gsub("cubed", "^3"):gsub("to the power of", "^")
      :gsub("square root of%s*([%d%.]+)", "sqrt(%1)"):gsub("sqrt%s+([%d%.]+)", "sqrt(%1)")
      :gsub("square root of", "sqrt"):gsub("over", "/")
      :gsub("cube root of%s*(%-?[%d%.%^]+)", "(%1)^(1/3)"), true) then
    local r = cas(tryExpr)
    if r then return body .. " = " .. withApprox(tryExpr, r) end
    return NO_CAS
  end
  return nil
end

---------------------------------------------------------------------
-- creative writing (templates with random choices)
---------------------------------------------------------------------
local ADJ = { "quiet", "golden", "silver", "restless", "gentle", "endless", "bright", "hidden", "ancient",
  "electric", "soft", "wild", "patient", "shining" }
local NOUN = { "river", "lantern", "star", "ocean", "sparrow", "engine", "garden", "mountain", "signal",
  "echo", "candle", "window", "compass", "storm" }
local VERB = { "drifts", "glows", "wanders", "sings", "waits", "turns", "rises", "whispers", "burns", "dances" }

local POEM_LINES = {
  "{T} wakes before the {a} dawn,",
  "a {a} {n} where the light has gone,",
  "I carry {t} like a {a} {n},",
  "and somewhere a {n} {v} through the day.",
  "{T}, you are the {a} edge of everything,",
  "every {n} remembers {t},",
  "the {a} wind {v} your name,",
  "and I am small, but {t} is not.",
  "somewhere a {n} is dreaming of {t},",
  "{a} and patient, it {v} on,",
  "I found {t} folded in a {n},",
  "the night {v} with {a} {t},",
}

local function fill(tpl, topic)
  local safe = topic:gsub("%%", "%%%%")
  local s = tpl:gsub("{T}", capFirst(safe)):gsub("{t}", safe)
  -- "a {a}" and "a {n}": "an" before a vowel ("an ancient", "an echo")
  s = s:gsub("%f[%a]a {([an])}", function(k)
    local w = pick(k == "a" and ADJ or NOUN)
    return (w:find("^[aeiou]") and "an " or "a ") .. w
  end)
  s = s:gsub("{a}", function() return pick(ADJ) end)
  s = s:gsub("{n}", function() return pick(NOUN) end)
  s = s:gsub("{v}", function() return pick(VERB) end)
  return s
end

local function makePoem(topic)
  local idx, used, lines = {}, {}, {}
  while #idx < 4 do
    local i = math.random(#POEM_LINES)
    if not used[i] then used[i] = true idx[#idx + 1] = i end
  end
  for k, i in ipairs(idx) do
    local line = capFirst(fill(POEM_LINES[i], topic))
    if k == 4 then line = line:gsub("[,%.]$", "") .. "." end
    lines[#lines + 1] = line
  end
  return "A poem about " .. topic .. ":\n" .. table.concat(lines, "\n")
end

local function makeHaiku(topic)
  local forms = {
    { "{T} in the morning,", "a {a} {n} waits for rain,", "the world holds its breath." },
    { "Over the {a} hills,", "{t} {v} like a {n},", "then the silence stays." },
    { "Small {a} {n},", "you taught me about {t},", "now the night is warm." },
  }
  local f = pick(forms)
  local out = {}
  for i, l in ipairs(f) do out[i] = capFirst(fill(l, topic)) end
  return "A short haiku-style poem about " .. topic .. ":\n" .. table.concat(out, "\n")
end

local function makeStory(topic)
  local hero = pick({ "explorer", "robot", "inventor", "knight", "student", "fox", "astronaut", "baker" })
  local name = pick({ "Mira", "Leo", "Juno", "Kai", "Ada", "Finn", "Zara", "Theo", "Ravi", "Noor" })
  local helper = pick({ "owl", "librarian", "turtle", "old wizard", "engineer", "talking cat" })
  local place = pick({ "desert", "frozen sea", "glass mountains", "city of clocks", "dark forest", "floating islands" })
  local n = pick(NOUN)
  if math.random(2) == 1 then
    return "Once upon a time, a " .. pick(ADJ) .. " " .. hero .. " named " .. name .. " found " .. topic
      .. " hidden inside a " .. n .. ". Not knowing what to do, " .. name .. " asked a wise " .. helper .. " for advice. \""
      .. capFirst(topic) .. " is more powerful than it looks,\" the " .. helper .. " said, \"but only if you share it.\" So "
      .. name .. " carried " .. topic .. " across the " .. place .. ", through storms and long nights, until reaching a town that needed it most. "
      .. "The people cheered, and " .. name .. " learned that the best adventures are the ones you share."
  end
  return name .. " the " .. hero .. " had always been told that " .. topic .. " was just a legend. But one morning, a "
    .. pick(ADJ) .. " " .. n .. " appeared at the window with a map to the " .. place .. ". The journey was hard: the "
    .. helper .. " who guided " .. name .. " got lost twice, and the map kept changing. At the end, " .. name
    .. " finally found " .. topic .. ", and it was not treasure at all. It was a lesson: you find what you are brave enough to look for."
end


---------------------------------------------------------------------
-- topic index (questions only; the answers live in the networks)
---------------------------------------------------------------------
kbText = kbText:gsub("\r", "")
-- extra search words for some topics (only used to find the topic, never shown to the network)
local EXTRA = {
  ["what is slope"] = "slope of a line",
  ["degrees mode"] = "switch change set degree mode calculator",
  ["mean median mode"] = "mean median",
  ["online safety"] = "strong password safe internet",
  ["what is the meaning of life"] = "meaning life",
  ["civil rights movement"] = "racism racist racial segregation discrimination equality",
}

local kb, kIndex = {}, {}
do
  local inChat = false
  for qs in kbText:gmatch("you: ([^\n]*)") do
    if qs == "__chat__" then
      inChat = true
    else
      local qset, vars = {}, {}
      for q in qs:gmatch("[^|]+") do
        q = trim(q):lower()
        if q ~= "" then vars[#vars + 1] = q end
        for w in pairs(wordSet(q)) do qset[w] = true end
      end
      if EXTRA[vars[1]] then
        for w in pairs(wordSet(EXTRA[vars[1]])) do qset[w] = true end
      end
      local kw, kwn = wordSet(vars[1]), 0
      for _ in pairs(kw) do kwn = kwn + 1 end
      -- each phrasing's own words, for the tie-break (the phrasing your words cover best wins)
      local vw = {}
      for _, v in ipairs(vars) do
        local s, n = wordSet(v), 0
        for _ in pairs(s) do n = n + 1 end
        if n > 0 then vw[#vw + 1] = { s = s, n = n } end
      end
      -- gen: the first model generation that learned this topic (TOPIC_GEN lists the newer ones)
      kb[#kb + 1] = { k = vars[1], q = qset, chat = inChat, vars = vars, kw = kw, kwn = kwn, vw = vw, gen = TOPIC_GEN[vars[1]] or 1 }
      kIndex[vars[1]] = kb[#kb]
    end
  end
end

local idf, vocab = {}, {}
do
  local df = {}
  for _, e in ipairs(kb) do
    for w in pairs(e.q) do df[w] = (df[w] or 0) + 1 end
  end
  for w, d in pairs(df) do
    idf[w] = math.log((#kb + 1) / (d + 0.5))
    vocab[#vocab + 1] = w
  end
end

local function correct(w)
  if idf[w] or #w < 4 or w:find("%d") then return w end
  local maxd = (#w >= 7) and 2 or 1
  local best, bestD = nil, maxd + 1
  for _, v in ipairs(vocab) do
    if math.abs(#v - #w) <= maxd then
      local d = lev(w, v, maxd)
      if d < bestD then best, bestD = v, d end
    end
  end
  return best or w
end

---------------------------------------------------------------------
-- the neural networks: character-level GRU language models ("brains")
---------------------------------------------------------------------
local V, VOC, vidx, SPACE, NL = 0, {}, {}, 1, 1
local function setVocab(list)
  VOC, vidx, V = list, {}, #list
  for i, b in ipairs(list) do vidx[b] = i end
  SPACE, NL = vidx[32], vidx[10]
end

local brainIndex, brain = nil, nil
-- the loaded brain's model generation (Nova 1, Nova 2, ...); it only knows topics up to it
local function brainGen() return brain and brain.gen or 1 end
local pendingBrain = DEFAULT_BRAIN
local H = 0
-- Weights are kept as 8-bit codes in strings, one byte per weight (code 128 = zero), in
-- segments of H weights that each have their own scale. A Lua number costs 16 bytes, so this
-- uses about 15x less memory than tables of numbers, and string.byte reads 8 weights per call.
local PS, PSc = {}, {}   -- input projection: segment 3*(c-1)+g for character c and gate g (z, r, n)
local US, USc = {}, {}   -- recurrent rows: 1..H update gate, H+1..2H reset gate, 2H+1..3H candidate
local OS, OSc = {}, {}   -- output rows, one per character
local bz, br, bn, bo = {}, {}, {}, {}
local netReady, netProgress, loader = false, 0, nil
local loadMsg, loadT0 = nil, 0
local LOAD_BUDGET = 150   -- milliseconds of unpacking per timer tick, so the screen stays live

local function nparams(b)
  local n = 0
  for _, s in ipairs(b.sizes) do n = n + s end
  return n
end

-- bytes of RAM a brain needs once loaded: its weight strings plus per-string overhead
local function brainBytes(b)
  return nparams(b) + (4 * #b.vocab + 3 * b.h) * 32
end

-- Frees the loaded brain. It lets go of the old weights and collects them before making the
-- new empty tables: when memory has run out, even a new table can't be made until then, and
-- making them first would fail on every try and leave the loading screen stuck.
local function freeBrain()
  PS, PSc, US, USc, OS, OSc = nil, nil, nil, nil, nil, nil
  bz, br, bn, bo = nil, nil, nil, nil
  loader = nil
  collectgarbage("collect")
  PS, PSc, US, USc, OS, OSc = {}, {}, {}, {}, {}, {}
  bz, br, bn, bo = {}, {}, {}, {}
end

local byte, char = string.byte, string.char
local unpack = unpack or table.unpack

local function makeLoader(b)
  return coroutine.create(function()
    local Wd, Bd, ss, bs, h = b.w, b.b, b.ss, b.bs, b.h
    local dec = {}
    local alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    for i = 1, 64 do dec[alpha:byte(i)] = i - 1 end
    local nP, nU, nseg = 3 * V, 3 * V + 3 * h, #ss
    local tmp, k, seg = {}, 0, 1
    local floor = math.floor
    local t0 = timer.getMilliSecCounter()
    local function emit()
      local s = char(unpack(tmp, 1, h))
      if seg <= nP then PS[seg], PSc[seg] = s, ss[seg]
      elseif seg <= nU then US[seg - nP], USc[seg - nP] = s, ss[seg]
      else OS[seg - nU], OSc[seg - nU] = s, ss[seg] end
      seg, k = seg + 1, 0
    end
    local len, count = #Wd, 300
    for p = 1, len, 4 do
      -- 4 base64 characters hold 3 codes
      local c1, c2, c3, c4 = byte(Wd, p, p + 3)
      local n = dec[c1] * 262144 + dec[c2] * 4096 + dec[c3] * 64 + dec[c4]
      k = k + 1
      tmp[k] = floor(n / 65536)
      if k == h then emit() end
      if seg <= nseg then
        k = k + 1
        tmp[k] = floor(n / 256) % 256
        if k == h then emit() end
      end
      if seg <= nseg then
        k = k + 1
        tmp[k] = n % 256
        if k == h then emit() end
      end
      count = count - 1
      if count == 0 then
        count = 300
        if timer.getMilliSecCounter() - t0 > LOAD_BUDGET then
          netProgress = 0.99 * p / len
          coroutine.yield()
          t0 = timer.getMilliSecCounter()
        end
      end
    end
    -- biases: 12-bit codes, 2 characters each
    local q = 1
    local function nb(s)
      local x, y = byte(Bd, q, q + 1)
      q = q + 2
      return (dec[x] * 64 + dec[y] - 2048) * s
    end
    for i = 1, h do bz[i] = nb(bs[1]) end
    for i = 1, h do br[i] = nb(bs[1]) end
    for i = 1, h do bn[i] = nb(bs[1]) end
    for v = 1, V do bo[v] = nb(bs[2]) end
    netProgress = 1
  end)
end

local loadRetried = false   -- a failed load is tried once more after a full clean-up of memory

local function loadBrain(i)
  if brainIndex ~= i then loadRetried = false end
  brainIndex, brain = i, BRAINS[i]
  H = brain.h
  setVocab(brain.vocab)
  freeBrain()
  netReady, netProgress = false, 0
  loadT0 = timer.getMilliSecCounter()
  loader = makeLoader(brain)
  timer.start(0.01)
end

local exp, tanh, log = math.exp, math.tanh, math.log
local Zg, RH, LG = {}, {}, {}
local PZ, PR, PN = {}, {}, {}

-- sum over j of code_j * x_j for one weight string (H is always a multiple of 8)
local function dot(s, x)
  local d = 0
  for j = 1, H, 8 do
    local x1, x2, x3, x4, x5, x6, x7, x8 = unpack(x, j, j + 7)
    local a1, a2, a3, a4, a5, a6, a7, a8 = byte(s, j, j + 7)
    d = d + a1 * x1 + a2 * x2 + a3 * x3 + a4 * x4 + a5 * x5 + a6 * x6 + a7 * x7 + a8 * x8
  end
  return d
end

-- decodes one input-projection segment and adds its bias
local function project(s, sc, bias, out)
  for j = 1, H, 8 do
    local a1, a2, a3, a4, a5, a6, a7, a8 = byte(s, j, j + 7)
    out[j] = (a1 - 128) * sc + bias[j]
    out[j + 1] = (a2 - 128) * sc + bias[j + 1]
    out[j + 2] = (a3 - 128) * sc + bias[j + 2]
    out[j + 3] = (a4 - 128) * sc + bias[j + 3]
    out[j + 4] = (a5 - 128) * sc + bias[j + 4]
    out[j + 5] = (a6 - 128) * sc + bias[j + 5]
    out[j + 6] = (a7 - 128) * sc + bias[j + 6]
    out[j + 7] = (a8 - 128) * sc + bias[j + 7]
  end
end

-- one GRU step: reads hidden state h and character c, writes the new state into out.
-- With weight w = (code - 128) * scale, the sum of w*x is scale * (sum of code*x - 128 * sum of x).
local function netStep(h, c, out)
  local base = 3 * (c - 1)
  project(PS[base + 1], PSc[base + 1], bz, PZ)
  project(PS[base + 2], PSc[base + 2], br, PR)
  project(PS[base + 3], PSc[base + 3], bn, PN)
  local S = 0
  for j = 1, H do S = S + h[j] end
  for i = 1, H do
    local sz, sr = US[i], US[H + i]
    local dz, dr = 0, 0
    for j = 1, H, 8 do
      local x1, x2, x3, x4, x5, x6, x7, x8 = unpack(h, j, j + 7)
      local a1, a2, a3, a4, a5, a6, a7, a8 = byte(sz, j, j + 7)
      dz = dz + a1 * x1 + a2 * x2 + a3 * x3 + a4 * x4 + a5 * x5 + a6 * x6 + a7 * x7 + a8 * x8
      a1, a2, a3, a4, a5, a6, a7, a8 = byte(sr, j, j + 7)
      dr = dr + a1 * x1 + a2 * x2 + a3 * x3 + a4 * x4 + a5 * x5 + a6 * x6 + a7 * x7 + a8 * x8
    end
    local az = PZ[i] + USc[i] * (dz - 128 * S)
    local ar = PR[i] + USc[H + i] * (dr - 128 * S)
    Zg[i] = 1 / (1 + exp(-az))
    RH[i] = h[i] / (1 + exp(-ar))
  end
  local S2 = 0
  for j = 1, H do S2 = S2 + RH[j] end
  local H2 = 2 * H
  for i = 1, H do
    local an = PN[i] + USc[H2 + i] * (dot(US[H2 + i], RH) - 128 * S2)
    local z = Zg[i]
    out[i] = (1 - z) * tanh(an) + z * h[i]
  end
end

local function logits(h)
  local S = 0
  for j = 1, H do S = S + h[j] end
  local mx = -1e30
  for v = 1, V do
    local a = bo[v] + OSc[v] * (dot(OS[v], h) - 128 * S)
    LG[v] = a
    if a > mx then mx = a end
  end
  return mx
end

-- picks the next character; also returns its log-probability (the network's confidence).
-- With 'sure' (a log-probability), the network's top choice is taken whenever it is at least
-- that confident, so randomness only applies where it is genuinely unsure (for jokes: which
-- joke to tell), and a memorized joke isn't garbled by one unlucky letter.
local TP = {}
local function sample(h, temp, sure)
  local mx = logits(h)
  local sum = 0
  for v = 1, V do sum = sum + exp(LG[v] - mx) end
  local lse = mx + log(sum)
  local pv = V
  if temp <= 0.01 or (sure and mx - lse >= sure) then
    for v = 1, V do if LG[v] == mx then pv = v break end end
  else
    -- with 'sure', letters under a fifth as likely as the top choice are never picked
    local cut = sure and (mx - 1.6) or -1e30
    local ts = 0
    for v = 1, V do
      local e = (LG[v] >= cut) and exp((LG[v] - mx) / temp) or 0
      TP[v] = e
      ts = ts + e
    end
    local r = math.random() * ts
    for v = 1, V do
      r = r - TP[v]
      if r <= 0 then pv = v break end
    end
  end
  return pv, LG[pv] - lse
end

-- the network writes in lowercase; restore capitals for display
local IWORDS = {}
for w in ("am can can't don't do know match use try think hand fill fit was will have learned only might love find hope double weep beg guess cannot did said"):gmatch("%S+") do
  IWORDS[w] = true
end
-- "I", "Nova" and a joke persona's name ("brainrot nova" -> "Brainrot Nova") in lowercase text
local function capsI(s)
  if PERSONA and PERSONA.name then
    s = s:gsub("%f[%w]" .. PERSONA.name:lower():gsub("%p", "%%%0") .. "%f[^%w]", PERSONA.name)
  end
  s = s:gsub("%f[%w]nova%f[%W]", "Nova")
  s = s:gsub("%f[%w]i('%a+)", "I%1")
  s = s:gsub("%f[%w]i (%a[%a']*)", function(w) if IWORDS[w] then return "I " .. w end end)
  return s
end
local function prettify(s)
  s = s:gsub("u%.s%.", "U.S.")
  -- the dots in short abbreviations (U.S., e.g., i.e., a.m.) don't end a sentence: hide them
  -- while capitalizing so "the U.S. discovered" doesn't become "the U.S. Discovered"
  s = s:gsub("%f[%a](%a)%.(%a)%.", "%1\1%2\1")
  s = capsI(s)
  s = s:gsub("%a[%w'%-]*", function(w) return CAPS[w] end)
  s = s:gsub("^(%s*)(%l)", function(a, b) return a .. b:upper() end)
  s = s:gsub("([%.%?!:]%s+)(%l)", function(a, b) return a .. b:upper() end)
  s = s:gsub("\1", ".")
  -- '#' is the network's line break (essay paragraphs, list items); each new line starts with a capital
  s = s:gsub("#", "\n")
  s = s:gsub("(\n[%-%s]*)(%l)", function(a, b) return a .. b:upper() end)
  return s
end

---------------------------------------------------------------------
-- chat state and settings
---------------------------------------------------------------------
local history = {}
local input = ""
local typing = nil
local gen = nil
local scroll = 0
local userName = nil
local lastWords, lastK = nil, nil
local quiz, riddle = nil, nil
local quizRight, quizTotal = 0, 0
local TEMP = 0     -- 0 = always pick the most likely letter (most accurate); jokes and facts use at least 0.8
local EFFORT = 1
local WIDTHS = { 1, 2, 4 }
local EFFORT_NAMES = { "fast", "balanced", "thorough" }
local MAXGEN = 900   -- essays and lists run long
local lastSpeed = nil
local CHECK_AT, CHECK_MIN = 24, -0.15   -- self-check window and confidence threshold
local recheckCount = 0

local HELP = "I'm a neural language model: every answer is written letter by letter by a neural network running on this calculator. You can ask for a style. Things to try:\n"
  .. "- what is photosynthesis, who won ww2, why do we have seasons\n"
  .. "- write an essay about ww2, gravity in one sentence, the water cycle as a list, explain atoms in detail\n"
  .. "- after an answer: make it shorter, as a list, turn it into an essay, longer\n"
  .. "- more (after an answer), tell me a joke, fun fact\n"
  .. "- solve x^2-5x+6=0, derivative of x^3*sin(x), integral of x^2 from 0 to 3\n"
  .. "- 15% of 80, convert 5 km to miles, capital of japan, symbol for gold\n"
  .. "- poem about rain, story about a dragon, quiz, riddle\n"
  .. "Settings (or press menu): brain tiny/small/medium/large/xl/xxl, effort 1/2/3, temp 0.5, brains, about, clear"

-- A joke persona (llm/personas, built in with -Persona) changes Nova's name, colors and voice.
-- In the normal packs PERSONA is nil and P is empty.
local P = PERSONA or {}
if VL then VL.isName = function(w) return CAPS[w] ~= nil end end

-- the persona's voice for Nova's fixed replies (math results, lookups, poems); the network's
-- own answers are already in that voice, because it was trained on them
local function voiced(text)
  local f = P.tool or P.voice
  if not f then return text end
  local ok, s = pcall(f, text)
  if not ok or type(s) ~= "string" then return text end
  s = capsI(s)   -- the persona's words are lowercase, like its training data
  s = s:gsub("^(%l)", string.upper)
  s = s:gsub("([%.!%?] )(%l)", function(a, b) return a .. b:upper() end)
  return s
end
local function W_(s) return P.words and P.words(s) or s end

-- sys: settings and help, which keep their plain wording in every persona
local function add(who, text, sys)
  history[#history + 1] = { who = who, text = text, sys = sys }
  if #history > 40 then table.remove(history, 1) end
end

local function reply(text, sys)
  text = text:gsub("{name}", userName or "there")
  if not sys then text = voiced(text) end
  typing = { who = "bot", text = text, shown = 0, sys = sys }
  history[#history + 1] = typing
  if #history > 40 then table.remove(history, 1) end
  timer.start(0.03)
end

local function pct(x) return string.format("%.0f%%", x) end

local function brainLine(i)
  local b = BRAINS[i]
  local n = nparams(b)
  return string.format("%s: %d hidden units, %d parameters, about %.1f MB of RAM when loaded%s. Answers exactly right on its training questions: %s at effort 1 with self-check, %s at effort 3.",
    b.name, b.h, n, brainBytes(b) / 1048576, b.short and ", short answers" or "", pct(b.acc[7]), pct(b.acc[5]))
end

local function modelCard()
  local b = brain
  local s = "Model card for the " .. b.name .. " brain: a character-level GRU neural network with " .. b.h
    .. " hidden units and " .. nparams(b) .. " parameters stored as 8-bit weights (one byte each in memory), using a " .. V
    .. "-character vocabulary. It was trained on a PC for " .. b.epochs .. " epochs on "
    .. (P.name and ("Nova's study notes rewritten in " .. P.name .. "'s voice") or "Nova's study notes") .. " ("
    .. #kb .. " topics" .. (b.short and ", first sentence of each answer only" or ", full answers plus details") .. "), then runs here in Lua.\n"
    .. "Benchmark on its training questions (answers exactly right): effort 1 " .. pct(b.acc[1]) .. ", effort 1 with self-check "
    .. pct(b.acc[7]) .. ", effort 2 " .. pct(b.acc[3]) .. ", effort 3 " .. pct(b.acc[5]) .. ".\n"
    .. "Self-check: if I'm unsure after " .. CHECK_AT .. " letters, I restart from another phrasing (" .. recheckCount .. " restarts so far).\n"
    .. "Settings: effort " .. EFFORT .. " (" .. EFFORT_NAMES[EFFORT] .. "), temperature " .. TEMP .. "."
  if lastSpeed then s = s .. string.format(" Last answer: %.1f characters per second.", lastSpeed) end
  s = s .. " Memory in use: " .. math.floor(collectgarbage("count")) .. " KB."
  return s .. "\nHow I read questions: I match your words to one of " .. #kb
    .. " topics (with typo fixing and synonyms) and work out the style you asked for (essay, list, one sentence or detail); the network writes the answer in that style. "
    .. "For a subject I don't know, I repeat your subject and the network explains that it isn't in my notes. "
    .. "Follow-ups like 'make it shorter', 'as a list' or 'turn it into an essay' redo the last topic."
    .. "\nTools: the calculator's CAS engine for math (or my own math engine on calculators without a CAS), plus lookup tables for capitals and elements."
end

local function setEffort(e)
  EFFORT = math.max(1, math.min(3, e))
  reply("Effort set to " .. EFFORT .. " (" .. EFFORT_NAMES[EFFORT] .. "). "
    .. (EFFORT == 1 and "One pass, fastest." or ("Beam search over " .. WIDTHS[EFFORT] .. " candidate answers: more accurate, about " .. WIDTHS[EFFORT] .. "x slower.")), true)
end

local function setBrain(i)
  if gen then return end
  if i == brainIndex and netReady then reply("Already using the " .. brain.name .. " brain.", true) return end
  loadMsg = "Switched to the " .. BRAINS[i].name .. " brain. " .. brainLine(i)
  -- another generation may not know the last topic, so "more" and "shorter" start fresh
  if (BRAINS[i].gen or 1) ~= brainGen() then lastK = nil end
  loadBrain(i)
end

-- "medium" finds the newest Medium brain; "nova 1 medium" a given generation's
local function findBrain(name)
  local found = nil
  for i, b in ipairs(BRAINS) do
    local n = b.name:lower()
    if n == name or (n:gsub("^nova %d+ ", "")) == name then found = i end
  end
  return found
end

---------------------------------------------------------------------
-- generation (runs a little each timer tick so the screen stays live)
---------------------------------------------------------------------
local MOREVARS = { "tell me more", "more", "more details", "go on", "explain more" }
local JOKE_Q = { "tell me a joke", "joke", "make me laugh", "say something funny", "another joke" }
local FACT_Q = { "fun fact", "tell me a fact", "random fact", "fact" }
-- phrasings the network learned for "I don't know" answers (topic "none"); one is picked at random
local IDK_Q = { "what is the weather today", "who won the game last night", "what is the best phone",
  "what should i eat for dinner", "what is bitcoin worth", "who is the richest person" }

-- (re)starts the network on a prompt: "k: <topic>\nq: <phrasing>\na: "
local function primeGen(g, q)
  q = q:sub(1, 60)
  g.q = q
  local pr = "k: " .. g.k .. "\nq: " .. q .. "\na: "
  local idx = {}
  for i = 1, #pr do idx[i] = vidx[pr:byte(i)] or SPACE end
  g.p, g.pi, g.out, g.lpSum = idx, 1, {}, 0
  g.beams, g.best, g.bestScore, g.done, g.checked = nil, nil, nil, 0, false
  for j = 1, H do g.h[j] = 0 end
end

-- if the network is unsure, the self-check retries with the topic's other phrasings
local function retryList(k, firstQ)
  local base = k:gsub(" %+$", "")
  local src = {}
  if base ~= k then src = MOREVARS
  elseif k == "joke" then src = JOKE_Q
  elseif k == "fact" then src = FACT_Q
  elseif kIndex[k] then src = kIndex[k].vars end
  local list = {}
  for _, v in ipairs(src) do if v ~= firstQ then list[#list + 1] = v end end
  return list
end

-- A reply is a plan: a list of parts, each either fixed text { lit = ... } or text the network
-- writes { k = topic, q = phrasing, one = stop after the first sentence, list = a bullet per sentence }.
-- Essays, lists, one-sentence and detailed answers are plans; the network writes all their content.
local finishGen

-- the network's sentences as bullet points ('#' is a line break); "U.S." and "e.g." don't end a sentence
local function asList(s)
  s = s:gsub("%f[%a](%a)%.(%a)%.", "%1\1%2\1")
  s = s:gsub("([%.!?]) ", "%1#- ")
  return (s:gsub("\1", "."))
end

local function nextPart()
  local g = gen
  while true do
    g.part = g.part + 1
    local p = g.parts[g.part]
    if not p then finishGen(g.acc) return end
    if p.lit then
      g.acc = g.acc .. p.lit
    else
      local creative = (p.k == "joke" or p.k == "fact")
      g.k, g.one, g.list = p.k, p.one, p.list
      g.width = (creative or p.one) and 1 or WIDTHS[EFFORT]
      g.temp = creative and math.max(TEMP, 0.8) or TEMP
      g.sure = creative and -0.22 or nil   -- jokes and facts: random only where under 80% sure
      g.check, g.attempt, g.retries = true, 0, retryList(p.k, p.q:sub(1, 60))
      primeGen(g, p.q)
      if not creative and p.k ~= "none" then lastK = p.k:gsub(" %+$", "") end
      return
    end
  end
end

local function partDone(text)
  local g = gen
  if g.list then text = asList(text) end
  g.acc = g.acc .. text
  nextPart()
end

local function startPlan(parts)
  local entry = { who = "bot", text = "", shown = 0, think = "thinking" }
  history[#history + 1] = entry
  if #history > 40 then table.remove(history, 1) end
  gen = { parts = parts, part = 0, acc = "", h = {}, h2 = {}, entry = entry, t0 = timer.getMilliSecCounter(), chars = 0 }
  nextPart()
  timer.start(0.01)
end

local function startGen(k, q) startPlan({ { k = k, q = q } }) end

-- what the screen shows while a part is being written
local function showGen(g, partial)
  if g.list then partial = asList(partial) end
  local s = prettify(g.acc .. partial)
  g.entry.text, g.entry.shown, g.entry.think = s, #s, nil
end

-- self-check: if the network is unsure over the first CHECK_AT characters, it has probably
-- gone off track, so start again from another phrasing of the topic (up to 3 times)
local function selfCheck(g, avg)
  if avg >= CHECK_MIN then g.checked = true return false end
  g.attempt = g.attempt + 1
  local nq = g.retries[g.attempt]
  if not nq or g.attempt > 3 then g.checked = true return false end
  recheckCount = recheckCount + 1
  primeGen(g, nq)
  return true
end

finishGen = function(text)
  local e = gen.entry
  local s = prettify(text)
  if userName then s = s:gsub("^Hi there", "Hi " .. userName) end
  if s == "" then s = "..." end
  e.text, e.shown, e.think = s, nil, nil
  local dt = (timer.getMilliSecCounter() - gen.t0) / 1000
  if dt > 0 then lastSpeed = gen.chars / dt end
  -- the caption under the answer: which network wrote it, and how long it took
  if brain and gen.chars > 0 then e.meta = string.format("%s brain · %.1f s", brain.name, dt) end
  gen = nil
end

-- esc while writing: keep what's written so far
local function stopGen()
  local g = gen
  local partial = ""
  if g.p and g.pi > #g.p then
    if g.width <= 1 then partial = table.concat(g.out)
    else partial = (g.beams and g.beams[1] and g.beams[1].s) or "" end
  end
  if g.list then partial = asList(partial) end
  finishGen(g.acc .. partial .. " ...")
end

local function beamIter(g)
  local W = g.width
  local cands = {}
  for bi, b in ipairs(g.beams) do
    local mx = logits(b.h)
    local sum = 0
    for v = 1, V do sum = sum + exp(LG[v] - mx) end
    local lse = mx + log(sum)
    local used = {}
    for _ = 1, W do
      local bv, bl = 1, -1e30
      for v = 1, V do
        if not used[v] and LG[v] > bl then bv, bl = v, LG[v] end
      end
      used[bv] = true
      cands[#cands + 1] = { bi = bi, v = bv, lp = b.lp + bl - lse }
    end
  end
  table.sort(cands, function(x, y) return x.lp > y.lp end)
  local nextB = {}
  for ci = 1, math.min(W, #cands) do
    local c = cands[ci]
    local parent = g.beams[c.bi]
    if c.v == NL or #parent.s >= MAXGEN then
      -- finished hypothesis: compare by average log-prob per character
      local sc = c.lp / (#parent.s + 1)
      if g.best == nil or sc > g.bestScore then g.best, g.bestScore = parent.s, sc end
      g.done = g.done + 1
    else
      local hn = {}
      netStep(parent.h, c.v, hn)
      g.chars = g.chars + 1
      nextB[#nextB + 1] = { h = hn, s = parent.s .. string.char(VOC[c.v]), lp = c.lp }
    end
  end
  g.beams = nextB
  -- keep going until every surviving beam has finished, unless the best one left is clearly worse
  if #nextB == 0 then return true end
  if g.best and nextB[1].lp / (#nextB[1].s + 1) < g.bestScore - 1.0 then return true end
  return false
end

local function genTick()
  local g = gen
  if g.pi <= #g.p then
    netStep(g.h, g.p[g.pi], g.h2)
    g.h, g.h2 = g.h2, g.h
    g.pi = g.pi + 1
    -- while the network reads the topic, the screen shows what's written so far and a status line
    g.entry.text = prettify(g.acc)
    g.entry.think = (g.attempt > 0 and "double-checking " or "thinking ") .. math.floor(100 * g.pi / (#g.p + 1)) .. "%"
    g.entry.shown = #g.entry.text
    return
  end
  if g.width <= 1 then
    local v, lp = sample(g.h, g.temp, g.sure)
    if v == NL or #g.out >= MAXGEN then
      partDone(table.concat(g.out))
      return
    end
    g.out[#g.out + 1] = string.char(VOC[v])
    g.chars = g.chars + 1
    g.lpSum = g.lpSum + lp
    -- one-sentence answers stop at the first real sentence end (not the dots in "U.S. " or "e.g. ")
    if g.one and v == SPACE then
      local s = table.concat(g.out)
      if s:find("[%.!?] $") and not s:find("%f[%a]%a%.%a%. $") then
        partDone(s:sub(1, -2))
        return
      end
    end
    if g.check and not g.checked and #g.out == CHECK_AT then
      if selfCheck(g, g.lpSum / CHECK_AT) then return end
    end
    netStep(g.h, v, g.h2)
    g.h, g.h2 = g.h2, g.h
    showGen(g, table.concat(g.out))
  else
    if not g.beams then
      g.beams, g.done = { { h = g.h, s = "", lp = 0 } }, 0
    end
    if beamIter(g) then
      partDone(g.best or (g.beams[1] and g.beams[1].s) or "")
      return
    end
    local top = g.beams[1]
    if g.check and not g.checked and #top.s >= CHECK_AT then
      if selfCheck(g, top.lp / #top.s) then return end
    end
    showGen(g, top.s)
  end
end

---------------------------------------------------------------------
-- understanding the question (picks the topic hint the network sees)
---------------------------------------------------------------------
local pronouns = { he = true, she = true, it = true, they = true, them = true, his = true, her = true,
  its = true, their = true, that = true, this = true, those = true, these = true, there = true }

-- scores every topic; near-ties go to the topic whose own name is best covered by the question
local function scoreTopics(weights)
  local best, ties = 0, {}
  for i, e in ipairs(kb) do
    local s = 0
    for w, wt in pairs(weights) do
      if e.q[w] and e.gen <= brainGen() then s = s + 2 * idf[w] * wt end
    end
    if s > best * 1.03 then best, ties = s, { i }
    elseif s >= best * 0.97 and s > 0 then ties[#ties + 1] = i end
  end
  if best < 3 then return nil end
  -- tie-break 1: fewest words of the topic's name missing from the question;
  -- tie-break 2: the topic with a phrasing most fully covered by the question ("cell" beats "cell division")
  local pickI, pickU, pickC, nTied = nil, 1e9, -1, 0
  for _, i in ipairs(ties) do
    local e, miss = kb[i], 0
    for w in pairs(e.kw) do if not weights[w] then miss = miss + 1 end end
    if e.kwn == 0 then miss = 9 end
    local cover = 0
    for _, v in ipairs(e.vw) do
      local hit = 0
      for w in pairs(v.s) do if weights[w] then hit = hit + 1 end end
      if hit / v.n > cover then cover = hit / v.n end
    end
    if miss < pickU or (miss == pickU and cover > pickC) then
      pickI, pickU, pickC, nTied = i, miss, cover, 1
    elseif miss == pickU and cover == pickC then
      nTied = nTied + 1
      if math.random() < 1 / nTied then pickI = i end   -- a fair pick among exact ties
    end
  end
  return kb[pickI].k, nTied > 1
end

local function retrieve(msg)
  local m = trim(msg:gsub("[%?%.!,]", " "))
  -- 1. grammar look-alikes are all filler words, so catch them first
  if m:find("%f[%a]their%f[%A]") and (m:find("%f[%a]there%f[%A]") or m:find("they'?re")) then return "their there they're" end
  if (m:find("%f[%a]your%f[%A]") and m:find("you'?re")) or (m:find("%f[%a]its%f[%A]") and m:find("it's")) then return "your you're" end
  -- 2. the exact wording of a topic
  for _, e in ipairs(kb) do
    for _, v in ipairs(e.vars) do
      if v == m and e.gen <= brainGen() then return e.k end
    end
  end
  -- 3. word matching (with follow-up context), then again with typo fixing
  local raw = wordList(m)
  local unknown = false
  for _, w in ipairs(raw) do if not idf[w] then unknown = true end end
  local hasPronoun = false
  for w in m:gmatch("%a+") do if pronouns[w] then hasPronoun = true end end
  local held, heldWeights = nil, nil
  for pass = 1, 2 do
    local weights, count = {}, 0
    for _, w in ipairs(raw) do
      local c = (pass == 2) and correct(w) or w
      if idf[c] then weights[c] = 1 count = count + 1 end
    end
    -- your own words decide, unless you point back with a pronoun ("when did it end?").
    -- The last topic's words are only added for pronouns, or for a one-word question that
    -- matches nothing by itself; a message with no known words never inherits a topic.
    local k, tied = nil, false
    if count > 0 and not (lastWords and hasPronoun) then k, tied = scoreTopics(weights) end
    if not k and lastWords and (hasPronoun or count == 1) and not m:find("^%a+$") then
      for w in pairs(lastWords) do if not weights[w] then weights[w] = 0.6 end end
      k, tied = scoreTopics(weights)
    end
    -- a tie on the first pass may be settled by a misspelled word, so try the typo-fixing pass first
    if k and pass == 1 and tied and unknown then
      held, heldWeights, k = k, weights, nil
    end
    if not k and pass == 2 and held then k, weights = held, heldWeights end
    if k then
      local own, any = {}, false
      for w, wt in pairs(weights) do if wt == 1 then own[w] = true any = true end end
      if any then lastWords = own end
      return k
    end
  end
  -- 4. a chat phrase inside a longer message ("hey, who are you?")
  local bestK, bestLen = nil, 0
  for _, e in ipairs(kb) do
    if e.chat and e.gen <= brainGen() then
      for _, v in ipairs(e.vars) do
        if #v >= 6 and #v > bestLen and m:find(v, 1, true) then bestK, bestLen = e.k, #v end
      end
    end
  end
  return bestK
end

local function lookupElement(s)
  local num = s:match("element%s+(%d+)") or s:match("atomic number%s+(%d+)$")
  if num then
    for _, el in ipairs(elements) do
      if el[1] == tonumber(num) then return "Element " .. num .. " is " .. capFirst(el[3]) .. " (" .. el[2] .. ")." end
    end
    return "Element " .. num .. " isn't in my lookup table, but the periodic table has 118 elements."
  end
  local name = s:match("symbol for%s+(%a+)") or s:match("symbol of%s+(%a+)") or s:match("atomic number of%s+(%a+)")
  if name then
    if name == "aluminium" then name = "aluminum" elseif name == "sulphur" then name = "sulfur" end
    for _, el in ipairs(elements) do
      if el[3] == name then return capFirst(el[3]) .. " has the symbol " .. el[2] .. " and atomic number " .. el[1] .. "." end
    end
  end
  local sym = s:match("what element is%s+(%a%a?)$")
  if sym then
    for _, el in ipairs(elements) do
      if el[2]:lower() == sym then return el[2] .. " is " .. capFirst(el[3]) .. ", atomic number " .. el[1] .. "." end
    end
  end
  return nil
end

local function lookupCapital(s)
  local c = s:match("capital of%s+(.+)$") or s:match("^(.+)'s capital$") or s:match("^(.+)%s+capital$")
  if not c then return nil end
  c = c:gsub("^what is%s+", ""):gsub("^what'?s%s+", ""):gsub("^the%s+", ""):gsub("[%?%.!]+$", "")
  c = trim(c)
  local cap = capitals[c]
  if cap then return "The capital of " .. capFirst(c) .. " is " .. cap .. "." end
  return "I don't have the capital of " .. c .. " in my lookup table."
end

local function topicFrom(s, kind)
  local t = s:match(kind .. "%s+about%s+(.+)$") or s:match(kind .. "%s+on%s+(.+)$") or s:match(kind .. "%s+of%s+(.+)$")
  if t then
    t = trim(t:gsub("[%?%.!]+$", ""))
    if t ~= "" then return t end
  end
  return pick({ "the ocean", "the stars", "autumn", "a lost robot", "the moon", "friendship", "a rainy day" })
end

-- requests for a style: "write an essay about X", "X as a list", "X in one sentence", "X in detail".
-- Returns the subject X (so the topic matcher sees X, not words like "essay") and the style.
local STYLE = {
  { "essay%s+about%s+(.+)$", "essay" }, { "essay%s+on%s+(.+)$", "essay" }, { "paragraph%s+about%s+(.+)$", "essay" },
  { "paragraph%s+on%s+(.+)$", "essay" }, { "report%s+on%s+(.+)$", "essay" }, { "report%s+about%s+(.+)$", "essay" },
  { "^write%s+about%s+(.+)$", "essay" },
  { "^(.+)%s+as%s+a%s+list$", "list" }, { "^(.+)%s+in%s+bullet%s+points$", "list" }, { "bullet%s+points%s+on%s+(.+)$", "list" },
  { "^list%s+facts%s+about%s+(.+)$", "list" }, { "key%s+points%s+about%s+(.+)$", "list" }, { "key%s+points%s+of%s+(.+)$", "list" },
  { "main%s+points%s+of%s+(.+)$", "list" }, { "main%s+ideas%s+of%s+(.+)$", "list" }, { "list%s+about%s+(.+)$", "list" },
  { "^facts%s+about%s+(.+)%s+in%s+a%s+list$", "list" },
  { "^(.+)%s+in%s+one%s+sentence$", "one" }, { "^(.+)%s+in%s+a%s+few%s+words$", "one" }, { "^(.+)%s+in%s+simple%s+words$", "one" },
  { "^explain%s+(.+)%s+simply$", "one" }, { "^explain%s+(.+)%s+like%s+i'?m%s+%d+$", "one" }, { "^briefly,?%s+(.+)$", "one" },
  { "^short%s+answer:?%s+(.+)$", "one" }, { "summary%s+of%s+(.+)$", "one" }, { "^summarize%s+(.+)$", "one" },
  { "^tldr%s+(.+)$", "one" }, { "^keep%s+it%s+short:?%s+(.+)$", "one" }, { "^define%s+(.+)%s+briefly$", "one" },
  { "sentence%s+about%s+(.+)$", "one" },
  { "more%s+about%s+(.+)$", "detail" }, { "^(.+)%s+in%s+detail$", "detail" }, { "everything%s+about%s+(.+)$", "detail" },
  { "detailed%s+%a+%s+o[nf]%s+(.+)$", "detail" }, { "deeper%s+on%s+(.+)$", "detail" }, { "^explain%s+(.+)%s+fully$", "detail" },
}
local function topicPart(msg)
  local m = msg:gsub("[%?%.!]+$", "")
  for _, e in ipairs(STYLE) do
    local s = m:match(e[1])
    if s and s ~= "" then return s, e[2] end
  end
  return msg, nil
end

-- a readable name for a topic ("what is a derivative" -> "a derivative"); question topics stay questions
local NAME_STRIP = { "what is ", "what are ", "what was ", "what were ", "who was ", "who is ", "who were " }
local QWORDS = { why = true, how = true, when = true, where = true, what = true, who = true, which = true,
  can = true, ["do"] = true, does = true, is = true, are = true, should = true }
local function topicName(k)
  for _, p in ipairs(NAME_STRIP) do
    if k:sub(1, #p) == p then return k:sub(#p + 1), false end
  end
  return k, QWORDS[k:match("^(%a+)") or ""] == true
end

-- How each style is laid out. The network writes every non-fixed part from its notes on the topic;
-- the fixed parts are the essay's opening and closing lines and the list heading.
-- (the topic goes on a title line, so the sentences never need "a" or "the" in front of it)
local INTROS = { "this essay explains what it is and why it matters.", "here is an overview of the main ideas and why they matter.",
  "this essay covers the key facts and what they mean." }
local OUTROS = { "in conclusion, this topic is worth understanding because it connects to many other ideas.",
  "to sum up, knowing these ideas makes related topics much easier to learn.",
  "overall, this is an important part of what students learn, and it links to many other topics." }
local function planFor(k, style)
  local more = HASMORE[k] and not brain.short
  local name, isQ = topicName(k)
  local title = isQ and (k .. "?") or name
  -- a persona's short answer is already one sentence plus its flourish ("arr, ... savvy?"), and
  -- cutting it at the first "!" would leave just the "arr!"
  if style == "one" and P.voice and brain.short then style = nil end
  if style == "one" then return { { k = k, q = k, one = true } } end
  local p = {}
  if style == "list" then
    p[#p + 1] = { lit = title .. " - " .. W_("key points") .. ":#- " }
    p[#p + 1] = { k = k, q = k, list = true }
    if more then p[#p + 1] = { lit = "#- " } p[#p + 1] = { k = k .. " +", q = "tell me more", list = true } end
    return p
  end
  if style == "essay" then p[#p + 1] = { lit = title .. "#" .. W_(INTROS[math.random(#INTROS)]) .. " " } end
  p[#p + 1] = { k = k, q = k }
  if more and (style == "essay" or style == "detail") then
    p[#p + 1] = { lit = style == "essay" and "#" or " " }
    p[#p + 1] = { k = k .. " +", q = "tell me more" }
  end
  if style == "essay" then p[#p + 1] = { lit = "#" .. W_(OUTROS[math.random(#OUTROS)]) } end
  return p
end

-- the subject of a question Nova can't match ("tell me about quokkas?" -> "quokkas"), which the
-- reply starts with (the network is too small to copy new words reliably, so Nova does that part)
local ASK_STRIP = { "hey nova ", "nova ", "please ", "can you tell me about ", "tell me about ", "what do you know about ",
  "do you know about ", "do you know ", "i want to know about ", "teach me about ", "facts about ", "what is ", "what are ",
  "what's ", "whats ", "who is ", "who are ", "who was ", "explain ", "describe ", "info on ", "the history of " }
local function subjectOf(msg)
  local s = trim((topicPart(msg):gsub("[%?%.!,]", " "):gsub("%s+", " ")))
  local changed = true
  while changed do
    changed = false
    for _, p in ipairs(ASK_STRIP) do
      if s:sub(1, #p) == p and #s > #p then s, changed = s:sub(#p + 1), true end
    end
  end
  s = s:match("^how does (.+) work$") or s
  return s:sub(1, 40)
end

-- follow-ups that ask for the last answer in another style
local FOLLOW = {}
for _, e in ipairs({
  { "one", "shorter|make it shorter|shorten it|summarize|summarize it|summarize that|tldr|in one sentence|one sentence|simpler|make it simpler|explain it simply|too long|short version|explain it like i'm 5|explain like i'm 5" },
  { "list", "as a list|make it a list|list|bullet points|in bullet points|make a list|turn it into a list|list it|key points|give me the key points" },
  { "essay", "make it an essay|turn it into an essay|write an essay about it|write an essay on it|write an essay about that|as an essay|write an essay|write me an essay|write a paragraph about it" },
  { "detail", "longer|make it longer|in detail|more detail|explain in detail|go deeper|explain it in detail|the long version|full answer" },
}) do
  for f in e[2]:gmatch("[^|]+") do FOLLOW[f] = e[1] end
end

local function unknownPlan(msg, style)
  local s = subjectOf(msg)
  local p = { { lit = s .. "? " }, { k = "none", q = pick(IDK_Q) } }
  if style == "essay" and kIndex["how to write an essay"] then
    p[3] = { lit = "#" .. W_("if you're writing one yourself, here's a structure that works: ") }
    p[4] = { k = "how to write an essay", q = "how to write an essay" }
  end
  return p
end

local function submit()
  local msg = trim(input:lower())
  input = ""
  scroll = 0
  if msg == "" then return end
  add("you", msg)

  -- a command typed during a quiz or riddle cancels it instead of counting as the answer
  local command = msg == "help" or msg == "?" or msg == "commands" or msg == "about" or msg == "version" or msg == "brains"
    or msg == "clear" or msg == "model card" or msg == "score" or msg == "quiz" or msg:find("riddle")
    or msg:find("^brain%s") or msg:find("^model%s") or msg:find("^effort%s") or msg:find("^temp")
  if command then quiz, riddle = nil, nil end

  if quiz then
    local q = quiz
    quiz = nil
    quizTotal = quizTotal + 1
    for _, a in ipairs(q.a) do
      if msg:find(a, 1, true) then
        quizRight = quizRight + 1
        reply("Correct! Score: " .. quizRight .. "/" .. quizTotal .. ". Type quiz for another.")
        return
      end
    end
    reply("Not quite. The answer is " .. (q.show or q.a[1]) .. ". Score: " .. quizRight .. "/" .. quizTotal .. ".")
    return
  end
  if riddle then
    local r = riddle
    riddle = nil
    for _, k in ipairs(r.k) do
      if msg:find(k, 1, true) then
        reply("Yes! " .. r.a .. " Nice thinking. Type riddle for another.")
        return
      end
    end
    reply("Good guess, but the answer is: " .. r.a)
    return
  end

  -- settings
  if msg == "clear" then history = {} typing = nil return end
  if msg == "help" or msg == "?" or msg == "commands" then reply(HELP, true) return end
  if msg == "version" then reply((P.name or "Nova LLM") .. " version " .. NOVA_VERSION .. ".", true) return end
  if msg == "about" or msg == "model card" or msg == "model info" or msg == "about you" then reply(modelCard(), true) return end
  if msg == "brains" or msg == "list brains" then
    local lines = {}
    for i = 1, #BRAINS do lines[#lines + 1] = (i == brainIndex and "> " or "- ") .. brainLine(i) end
    reply("Available brains (switch with brain <name> or the menu key):\n" .. table.concat(lines, "\n"), true)
    return
  end
  local bn_ = msg:match("^brain%s+([%a%d ]+)$") or msg:match("^model%s+([%a%d ]+)$") or msg:match("^use%s+([%a%d ]+)%s+brain$")
  if bn_ then
    local i = findBrain(bn_)
    if i then setBrain(i) else reply("I don't have a brain called " .. bn_ .. ". Type brains to see the list.", true) end
    return
  end
  local ef = msg:match("^effort%s+(%d)$")
  if ef then setEffort(tonumber(ef)) return end
  local t = msg:match("^temp%s+([%d%.]+)$") or msg:match("^temperature%s+([%d%.]+)$")
  if t then
    TEMP = math.max(0, math.min(1.5, tonumber(t) or TEMP))
    reply("Temperature set to " .. TEMP .. ". Lower is more accurate, higher is more creative (used at effort 1).", true)
    return
  end

  if msg == "quiz" or msg:find("quiz me") then
    quiz = pick(quizItems)
    reply("Quiz time: " .. quiz.q)
    return
  end
  if msg == "score" then reply("Quiz score: " .. quizRight .. "/" .. quizTotal .. ".") return end
  if msg:find("riddle") then
    riddle = pick(riddles)
    reply("Riddle: " .. riddle.q .. " (type your guess)")
    return
  end

  local nm = msg:match("^my name is%s+(%a+)") or msg:match("^call me%s+(%a+)")
  if nm then
    userName = capFirst(nm)
    reply("Nice to meet you, " .. userName .. "! I'll remember that while this app is open.")
    return
  end
  if msg:find("what is my name") or msg:find("whats my name") or msg:find("what's my name") or msg == "who am i" then
    if userName then reply("Your name is " .. userName .. ".") else reply("You haven't told me yet. Say: my name is ...") end
    return
  end

  -- follow-up instructions redo the last topic in another style ("make it shorter", "as a list")
  local follow = FOLLOW[(msg:gsub("[%?%.!]+$", ""):gsub("^can you ", ""):gsub("^please ", ""):gsub(" please$", ""))]
  if follow then
    if not lastK or not kIndex[lastK] or kIndex[lastK].chat then reply("Which topic? Ask me a question first, or say it all at once, like: write an essay about gravity.")
    else startPlan(planFor(lastK, follow)) end
    return
  end

  if msg == "more" or msg == "tell me more" or msg == "go on" or msg == "more details" or msg == "elaborate"
      or msg == "explain more" or msg == "continue" then
    if brain.short and lastK then
      local long = nil
      for _, b in ipairs(BRAINS) do if not b.short and not long then long = b.name end end
      reply("The " .. brain.name .. " brain only learned short answers."
        .. (long and (" Switch to " .. long .. " or bigger (menu > Brain) for more detail.") or ""), true)
    elseif lastK and HASMORE[lastK] then startGen(lastK .. " +", "tell me more")
    elseif lastK then reply("I don't have extra details on that topic. Try asking something more specific.")
    else reply("More about what? Ask me a question first.") end
    return
  end

  if msg:find("haiku") then reply(makeHaiku(topicFrom(msg, "haiku"))) return end
  if msg:find("poem") then reply(makePoem(topicFrom(msg, "poem"))) return end
  if msg:find("%f[%a]story%f[%A]") then reply(makeStory(topicFrom(msg, "story"))) return end

  local ans = lookupCapital(msg) or lookupElement(msg)
  if ans then reply(ans) return end
  ans = mathTool(msg)
  if ans then reply(ans) return end

  if msg:find("joke") or msg:find("make me laugh") or msg:find("something funny") then startGen("joke", pick(JOKE_Q)) return end
  if msg == "fact" or msg:find("fun fact") or msg:find("random fact") then startGen("fact", pick(FACT_Q)) return end
  -- find the topic and the style you asked for; the network writes the answer in that style.
  -- A subject Nova doesn't know goes to the network as "?", and it answers in your words.
  local core, style = topicPart(msg)
  local k = retrieve(core)
  if k and kIndex[k] and kIndex[k].chat then style = nil end
  if k then startPlan(planFor(k, style)) else startPlan(unknownPlan(msg, style)) end
end

---------------------------------------------------------------------
-- menu (press the menu key)
---------------------------------------------------------------------
local menuActions = {}
local function menuCb(_, item)
  local f = menuActions[item]
  if f then f() end
  platform.window:invalidate()
end
do
  local brainMenu = { "Model" }
  for i, b in ipairs(BRAINS) do
    local label = string.format("%s (%dk params)", b.name, math.floor(nparams(b) / 1000 + 0.5))
    menuActions[label] = function() setBrain(i) end
    brainMenu[#brainMenu + 1] = { label, menuCb }
  end
  local effortMenu = { "Effort" }
  for e = 1, 3 do
    local label = e .. ": " .. EFFORT_NAMES[e] .. (e > 1 and (" (beam " .. WIDTHS[e] .. ")") or "")
    menuActions[label] = function() setEffort(e) end
    effortMenu[#effortMenu + 1] = { label, menuCb }
  end
  local tempMenu = { "Creativity" }
  for _, tv in ipairs({ { "Precise (0)", 0 }, { "Focused (0.2)", 0.2 }, { "Balanced (0.5)", 0.5 }, { "Creative (0.8)", 0.8 }, { "Wild (1.2)", 1.2 } }) do
    menuActions[tv[1]] = function() TEMP = tv[2] reply("Temperature set to " .. TEMP .. ".", true) end
    tempMenu[#tempMenu + 1] = { tv[1], menuCb }
  end
  menuActions["Model card"] = function() reply(modelCard(), true) end
  menuActions["Compare brains"] = function()
    local lines = {}
    for i = 1, #BRAINS do lines[#lines + 1] = (i == brainIndex and "> " or "- ") .. brainLine(i) end
    reply(table.concat(lines, "\n"), true)
  end
  menuActions["Help"] = function() reply(HELP, true) end
  menuActions["Clear chat"] = function() if not gen then history = {} typing = nil end end
  local chatMenu = { "Chat", { "Model card", menuCb }, { "Compare brains", menuCb }, { "Help", menuCb }, { "Clear chat", menuCb } }
  pcall(function() toolpalette.register({ brainMenu, effortMenu, tempMenu, chatMenu }) end)
end

---------------------------------------------------------------------
-- events
---------------------------------------------------------------------
function on.construction()
  -- collect garbage sooner than Lua's default (when memory doubles), since the calculator has
  -- far less memory than a PC and Lua 5.1 runs out instead of collecting first
  collectgarbage("setpause", 120)
  math.randomseed(timer.getMilliSecCounter())
  timer.start(0.01)
end

function on.save()
  return { brain = brainIndex or pendingBrain, effort = EFFORT, temp = TEMP }
end

function on.restore(state)
  if type(state) ~= "table" then return end
  if tonumber(state.brain) and BRAINS[tonumber(state.brain)] and not brainIndex then pendingBrain = tonumber(state.brain) end
  if tonumber(state.effort) then EFFORT = math.max(1, math.min(3, tonumber(state.effort))) end
  if tonumber(state.temp) then TEMP = tonumber(state.temp) end
end

-- a brain failed to load (most likely out of memory): free it first, then fall back to a smaller one
local function loadFailed(err)
  local failed = brain and brain.name or "?"
  freeBrain()
  -- Lua 5.1 doesn't collect garbage before it reports running out of memory, so the first
  -- failure may only mean garbage was in the way: after the full clean-up, try once more
  if not loadRetried and brainIndex then
    loadRetried = true
    loadBrain(brainIndex)
    loadRetried = true
    return
  end
  local why = tostring(err) .. ", " .. math.floor(collectgarbage("count")) .. " KB in use"
  -- the next smaller brain by size (in the Max pack, the one before Nova 2 Tiny is Nova 1 XXL)
  local nxt, n0 = nil, brain and nparams(brain) or 0
  for k, b in ipairs(BRAINS) do
    if nparams(b) < n0 and (not nxt or nparams(b) >= nparams(BRAINS[nxt])) then nxt = k end
  end
  if nxt then
    loadMsg = "The " .. failed .. " brain didn't fit in memory (" .. why .. "), so I switched to " .. BRAINS[nxt].name .. "."
    loadBrain(nxt)
  else
    netReady = true
    add("bot", "Error loading the network (" .. why .. "). Close other documents to free memory, or try the Lite pack.")
  end
end

-- Work is done in slices, and the next slice waits until the screen has been redrawn
-- (or half a second has passed), so the progress bar and the answer always stay live.
local painted, lastWork, ticks = true, 0, 0
local fatal = nil

local function timerBody()
  local now = timer.getMilliSecCounter()
  if not painted and now - lastWork < 500 then return end
  if pendingBrain then
    local i = pendingBrain
    pendingBrain = nil
    loadBrain(i)
  elseif not netReady and not loader then
    -- there wasn't even memory to start the loader
    loadFailed("not enough memory")
  elseif not netReady then
    local ok, err = coroutine.resume(loader)
    if not ok then
      loadFailed(err)
    elseif coroutine.status(loader) == "dead" then
      netReady, loadRetried = true, false
      loader = nil
      collectgarbage("collect")
      if loadMsg then
        add("bot", loadMsg, true)
        loadMsg = nil
      elseif #history == 0 then
        add("bot", P.greeting and (P.greeting:gsub("{brain}", brain.name)) or ("Hi! I'm Nova, a neural language model running on your calculator (" .. brain.name
          .. " brain). Ask me anything, press menu to change my brain or effort, or type help."))
      end
    end
  elseif gen then
    -- as many letters as fit in about 60 ms (small brains write several per frame)
    repeat genTick() until not gen or timer.getMilliSecCounter() - now > 60
  elseif typing then
    local tx = typing.text
    local n = math.min(#tx, typing.shown + 5)
    while n < #tx and isCont(tx:byte(n + 1)) do n = n + 1 end
    typing.shown = n
    if n >= #tx then
      typing.shown = nil
      typing = nil
    end
  end
  if netReady and not gen and not typing and not pendingBrain then timer.stop() end
  ticks = ticks + 1
  painted, lastWork = false, now
  platform.window:invalidate()
end

-- an error inside a timer tick (for example running out of memory) must never freeze Nova
local function timerFailed(err)
  if not netReady then
    loadFailed(err)
  elseif gen then
    gen = nil
    collectgarbage("collect")
    add("bot", "Sorry, I ran into a problem while writing (" .. tostring(err) .. "). Try a smaller brain or a lower effort.")
  else
    fatal = tostring(err)
  end
  platform.window:invalidate()
end

function on.timer()
  local ok, err = pcall(timerBody)
  if not ok then
    painted = true
    pcall(timerFailed, err)
  end
end

-- The calculator can stop a script's timer by itself: on a real CX II it happens while the
-- document is still opening, which left Nova on the loading screen until a menu choice
-- started the timer again. So every event that reaches Nova restarts it while work is left.
local function kick()
  if pendingBrain or not netReady or gen or typing then timer.start(0.01) end
end
function on.activate() kick() platform.window:invalidate() end
function on.getFocus() kick() platform.window:invalidate() end
function on.resize() kick() platform.window:invalidate() end

function on.charIn(ch)
  if typing or gen or not netReady then return end
  if #input < 160 then input = input .. ch end
  platform.window:invalidate()
end

function on.backspaceKey()
  input = input:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
  platform.window:invalidate()
end

function on.enterKey()
  if typing then
    typing.shown = nil
    typing = nil
  elseif not gen and netReady then
    submit()
  end
  platform.window:invalidate()
end

function on.escapeKey()
  if gen then
    stopGen()
  elseif not typing then
    history = {}
    input = ""
    scroll = 0
    quiz, riddle = nil, nil
  end
  platform.window:invalidate()
end

-- scrolling is in pixels; the drawing code keeps it inside the conversation
function on.arrowUp() scroll = scroll + 36 platform.window:invalidate() end
function on.arrowDown() scroll = math.max(0, scroll - 36) platform.window:invalidate() end

---------------------------------------------------------------------
-- drawing: a chat-app screen (header, message bubbles, input field)
---------------------------------------------------------------------
-- Everything lives inside one function so its helpers don't use up the main chunk's 200 local slots.
local paintBody, uiClick, uiTab = (function()
  local floor, max, min = math.floor, math.max, math.min
  local C = {
    head = { 30, 27, 75 }, pill = { 56, 51, 122 }, logoText = { 170, 165, 240 },
    accent = { 79, 70, 229 }, soft = { 221, 219, 252 }, bg = { 243, 244, 248 },
    card = { 255, 255, 255 }, line = { 219, 221, 232 }, text = { 31, 41, 55 },
    muted = { 112, 118, 134 }, white = { 255, 255, 255 }, green = { 52, 211, 153 },
    amber = { 251, 191, 36 }, red = { 190, 30, 45 }, track = { 214, 217, 230 },
  }
  -- Grayscale screens (the TI-Nspire Touchpad and Clickpad models) turn colors into grays, and the
  -- pale purples would all look alike, so they get a high-contrast black-and-white theme instead.
  -- Color screens get the persona's colors, if there is one.
  local mono = false
  pcall(function() mono = platform.isColorDisplay ~= nil and not platform.isColorDisplay() end)
  if mono then
    C = { head = { 0, 0, 0 }, pill = { 70, 70, 70 }, logoText = { 200, 200, 200 }, accent = { 0, 0, 0 },
      soft = { 150, 150, 150 }, bg = { 255, 255, 255 }, card = { 255, 255, 255 }, line = { 90, 90, 90 },
      text = { 0, 0, 0 }, muted = { 70, 70, 70 }, white = { 255, 255, 255 }, green = { 255, 255, 255 },
      amber = { 170, 170, 170 }, red = { 0, 0, 0 }, track = { 150, 150, 150 } }
  else
    for k, v in pairs(P.theme or {}) do C[k] = v end
  end
  local NAME, TAG = P.name or "Nova", P.tag or "LLM"
  local HEAD, INH = 22, 26     -- header and input bar heights
  local PX, PY, GAP = 6, 4, 7  -- bubble padding, space between messages
  local AV = 14                -- size of Nova's avatar
  local LH = 13                -- line height, measured from the real font when possible
  local SPIN = { "|", "/", "-", "\\" }
  local SUGGEST = P.chips or { "write an essay about ww2", "gravity in one sentence", "tell me a joke",
    "the water cycle as a list", "solve x^2-5x+6=0" }
  local chips, sendBtn = {}, nil   -- on-screen positions, for clicks with the touchpad

  local function col(gc, c) gc:setColorRGB(c[1], c[2], c[3]) end

  -- filled rectangle with rounded corners, made of 1-pixel strips (crisp on the calculator's screen)
  local INS = {}
  local function rrect(gc, x, y, w, h, r)
    if w <= 0 or h <= 0 then return end
    r = min(r, floor(w / 2), floor(h / 2))
    local t = INS[r]
    if not t then
      t = {}
      for i = 0, r - 1 do
        local d = r - i - 0.5
        local k = floor(r - math.sqrt(r * r - d * d) + 0.5)
        if k > 0 then t[#t + 1] = k end
      end
      INS[r] = t
    end
    local n = #t
    for i = 1, n do
      local k = t[i]
      gc:fillRect(x + k, y + i - 1, w - 2 * k, 1)
      gc:fillRect(x + k, y + h - i, w - 2 * k, 1)
    end
    if h - 2 * n > 0 then gc:fillRect(x, y + n, w, h - 2 * n) end
  end

  local function box(gc, x, y, w, h, r, fill, border)
    if border then
      col(gc, border)
      rrect(gc, x, y, w, h, r)
      x, y, w, h, r = x + 1, y + 1, w - 2, h - 2, max(0, r - 1)
    end
    col(gc, fill)
    rrect(gc, x, y, w, h, r)
  end

  local polyOK = true
  local function poly(gc, pts)
    for i = 1, #pts do pts[i] = floor(pts[i] + 0.5) end
    if polyOK and not pcall(gc.fillPolygon, gc, pts) then polyOK = false end
    return polyOK
  end

  -- four-point spark
  local function spark(gc, cx, cy, R, s)
    if not poly(gc, { cx, cy - R, cx + s, cy - s, cx + R, cy, cx + s, cy + s, cx, cy + R, cx - s, cy + s, cx - R, cy, cx - s, cy - s, cx, cy - R }) then
      gc:fillRect(floor(cx) - 1, floor(cy - R), 2, floor(2 * R))
      gc:fillRect(floor(cx - R), floor(cy) - 1, floor(2 * R), 2)
    end
  end

  -- Nova's logo: a big and a small spark on a round badge
  local function logo(gc, x, y, d, badge, fg)
    col(gc, badge)
    rrect(gc, x, y, d, d, floor(d / 2))
    col(gc, fg)
    local R = d * 0.3
    spark(gc, x + d * 0.44, y + d * 0.56, R, max(1.3, R * 0.3))
    if d >= 20 then
      spark(gc, x + d * 0.72, y + d * 0.28, d * 0.12, max(1, d * 0.04))
    else
      gc:fillRect(floor(x + d * 0.68), floor(y + d * 0.2), 2, 2)
    end
  end

  local function center(gc, W, s, y) gc:drawString(s, floor((W - gc:getStringWidth(s)) / 2), y, "top") end

  local function commas(n)
    local s, k = tostring(floor(n)), 1
    while k > 0 do s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") end
    return s
  end

  -- word wrap for one paragraph: a list of { s = text, w = width in pixels }
  local function boundary(s, i)
    while i > 1 and isCont(s:byte(i + 1)) do i = i - 1 end
    return i
  end
  local function wrap(gc, para, maxW)
    local out, line, lw = {}, "", 0
    for word in para:gmatch("%S+") do
      local try = (line == "") and word or (line .. " " .. word)
      local tw = gc:getStringWidth(try)
      if tw <= maxW then
        line, lw = try, tw
      else
        if line ~= "" then out[#out + 1] = { s = line, w = lw } end
        while #word > 1 and gc:getStringWidth(word) > maxW do
          local cut = boundary(word, #word - 1)
          while cut > 1 and gc:getStringWidth(word:sub(1, cut)) > maxW do cut = boundary(word, cut - 1) end
          out[#out + 1] = { s = word:sub(1, cut), w = gc:getStringWidth(word:sub(1, cut)) }
          word = word:sub(cut + 1)
        end
        line, lw = word, gc:getStringWidth(word)
      end
    end
    out[#out + 1] = { s = line, w = lw }
    return out
  end

  local function isLive(m) return (gen ~= nil and gen.entry == m) or typing == m end

  -- A message's bubble: wrapped lines, bullet points for "- " lines, a bold title line for
  -- essays and lists. Paragraphs that haven't changed are not wrapped again while Nova writes.
  local function layout(gc, m, W)
    local text = m.shown and m.text:sub(1, m.shown) or m.text
    if P.upper and m.who == "bot" and not m.sys then text = text:upper() end
    local live = isLive(m)
    if m.lay and m.lW == W and m.lText == text and m.lThink == m.think and m.lLH == LH and m.lLive == live then return m.lay end
    local you = m.who == "you"
    local maxW = you and floor(W * 0.74) or (W - AV - 17)
    local inner = maxW - 2 * PX
    local L = { lines = {} }
    if text == "" then
      L.dots, L.w, L.h = true, 44, LH + 2 * PY + 1
    else
      local paras = {}
      for p in (text .. "\n"):gmatch("(.-)\n") do paras[#paras + 1] = p end
      local head = not you and #paras > 1 and paras[1] ~= "" and #paras[1] <= 50 and not paras[1]:find("[%.!?]%s*$")
      local pc, npc = m.pc or {}, {}
      local widest, y = 0, 0
      for pi, p in ipairs(paras) do
        local bold = head and pi == 1
        local body = p:match("^%- (.*)")
        local ind = body and 10 or 0
        local ck = (bold and "b" or "r") .. (inner - ind) .. ":" .. (body or p)
        local wl = pc[ck]
        if not wl then
          gc:setFont("sansserif", bold and "b" or "r", 9)
          wl = wrap(gc, body or p, inner - ind)
        end
        npc[ck] = wl
        if pi > 1 then y = y + (body and 1 or 3) end
        for li, l in ipairs(wl) do
          L.lines[#L.lines + 1] = { s = l.s, w = l.w, x = ind, y = y, b = bold, dot = body ~= nil and li == 1 }
          if l.w + ind > widest then widest = l.w + ind end
          y = y + LH
        end
      end
      m.pc = npc
      local last = L.lines[#L.lines]
      L.cx, L.cy = PX + last.x + last.w + 2, PY + last.y
      L.w = max(widest + 2 * PX, 24)
      if live then L.w = max(L.w, min(maxW, last.x + last.w + 2 * PX + 9)) end
      L.h = y + 2 * PY
    end
    m.lay, m.lW, m.lText, m.lThink, m.lLH, m.lLive = L, W, text, m.think, LH, live
    return L
  end

  local function drawMsg(gc, m, L, y, W)
    local you = m.who == "you"
    local x = you and (W - L.w - 7) or (AV + 9)
    if you then
      box(gc, x, y, L.w, L.h, 7, C.accent)
    else
      logo(gc, 4, y + 1, AV, C.accent, C.white)
      box(gc, x, y, L.w, L.h, 7, C.card, C.line)
    end
    if L.dots then
      -- Nova is reading the topic: three bouncing dots, and what it's doing beside them
      local ph = floor(timer.getMilliSecCounter() / 300) % 3
      for i = 0, 2 do
        col(gc, i == ph and C.accent or C.soft)
        rrect(gc, x + 9 + i * 10, y + floor(L.h / 2) - 3 - (i == ph and 1 or 0), 6, 6, 3)
      end
      if m.think then
        gc:setFont("sansserif", "r", 7)
        col(gc, C.muted)
        gc:drawString(m.think, x + L.w + 5, y + floor(L.h / 2) - 5, "top")
      end
      return
    end
    local fg = you and C.white or C.text
    for _, l in ipairs(L.lines) do
      local ty = y + PY + l.y
      if l.dot then
        col(gc, C.accent)
        rrect(gc, x + PX + 2, ty + floor(LH / 2) - 2, 4, 4, 2)
      end
      if l.s ~= "" then
        gc:setFont("sansserif", l.b and "b" or "r", 9)
        col(gc, fg)
        gc:drawString(l.s, x + PX + l.x, ty, "top")
      end
    end
    if isLive(m) then
      -- the writing cursor: a dot that follows the newest letter
      col(gc, you and C.white or C.accent)
      rrect(gc, x + L.cx, y + L.cy + floor(LH / 2) - 3, 6, 6, 3)
    end
    local cap = m.meta or m.think
    if cap then
      gc:setFont("sansserif", "r", 7)
      col(gc, C.muted)
      gc:drawString(cap, x + 3, y + L.h + 1, "top")
    end
  end

  -- true until the first question: the greeting then shows suggestion chips
  local function welcome()
    if gen or typing or not netReady then return false end
    for _, m in ipairs(history) do if m.who == "you" then return false end end
    return true
  end

  local function drawChat(gc, W, top, bottom)
    col(gc, C.bg)
    gc:fillRect(0, top, W, bottom - top)
    local Ls, total = {}, GAP
    for i, m in ipairs(history) do
      local L = layout(gc, m, W)
      Ls[i] = L
      L.full = L.h + ((not L.dots and (m.meta or m.think)) and 11 or 0)
      total = total + L.full + GAP
    end
    chips = {}
    local chipH = 0
    if welcome() then
      gc:setFont("sansserif", "r", 9)
      local cx, cy, h = AV + 9, 12, LH + 5
      for i, s in ipairs(SUGGEST) do
        local w = gc:getStringWidth(s) + 14
        if cx + w > W - 6 and cx > AV + 9 then cx, cy = AV + 9, cy + h + 4 end
        chips[i] = { x = cx, y = cy, w = w, h = h, s = s }
        cx = cx + w + 4
      end
      chipH = cy + h + GAP
      total = total + chipH
    end
    local viewH = bottom - top
    local maxScroll = max(0, total - viewH)
    if scroll > maxScroll then scroll = maxScroll end
    local y = ((total > viewH) and (bottom - total + scroll) or top) + GAP
    for i, m in ipairs(history) do
      local L = Ls[i]
      if y + L.full > top and y < bottom then drawMsg(gc, m, L, y, W) end
      y = y + L.full + GAP
    end
    if chipH > 0 then
      gc:setFont("sansserif", "r", 7)
      col(gc, C.muted)
      gc:drawString("Try asking (tab or click):", AV + 11, y, "top")
      gc:setFont("sansserif", "r", 9)
      for _, c in ipairs(chips) do
        c.y = c.y + y
        local sel = input == c.s
        box(gc, c.x, c.y, c.w, c.h, floor(c.h / 2), sel and C.accent or C.card, (not sel) and C.soft or nil)
        col(gc, sel and C.white or C.accent)
        gc:drawString(c.s, c.x + 7, c.y + floor((c.h - LH) / 2), "top")
      end
    end
    if maxScroll > 0 then
      local th = max(14, floor(viewH * viewH / total))
      local ty = top + floor((viewH - th) * (1 - scroll / maxScroll))
      col(gc, C.track)
      rrect(gc, W - 4, ty, 3, th, 1)
    end
  end

  local function drawHeader(gc, W)
    col(gc, C.head)
    gc:fillRect(0, 0, W, HEAD)
    logo(gc, 5, 4, 14, C.accent, C.white)
    gc:setFont("sansserif", "b", 11)
    col(gc, C.white)
    gc:drawString(NAME, 24, 3, "top")
    local nw = gc:getStringWidth(NAME)
    gc:setFont("sansserif", "r", 7)
    col(gc, C.logoText)
    gc:drawString(TAG, 24 + nw + 4, 7, "top")
    local name = brain and brain.name or "Nova"
    local tag, dot
    if not netReady then
      tag, dot = name .. " · loading", C.amber
    elseif gen then
      local doing = gen.entry.think and "thinking" or ((gen.width or 1) > 1 and ("searching " .. gen.width .. " answers") or "writing")
      tag, dot = name .. " · " .. doing, C.amber
    elseif quiz then tag, dot = name .. " · quiz", C.green
    elseif riddle then tag, dot = name .. " · riddle", C.green
    else tag, dot = name .. " · effort " .. EFFORT, C.green end
    local pw = gc:getStringWidth(tag) + 21
    local px = W - pw - 5
    box(gc, px, 4, pw, 14, 7, C.pill)
    col(gc, dot)
    rrect(gc, px + 6, 8, 6, 6, 3)
    col(gc, C.white)
    gc:drawString(tag, px + 15, 5, "top")
  end

  local function drawInput(gc, W, Hs)
    local y0 = Hs - INH
    col(gc, C.card)
    gc:fillRect(0, y0, W, INH)
    col(gc, C.line)
    gc:fillRect(0, y0, W, 1)
    local bd = 18
    local bx, by = W - bd - 6, y0 + 4
    local fw = bx - 11
    box(gc, 6, by, fw, bd, 9, C.bg, C.line)
    gc:setFont("sansserif", "r", 9)
    local tx, ty = 15, by + floor((bd - LH) / 2)
    local active = false
    if gen then
      col(gc, C.muted)
      gc:drawString("Writing... esc stops", tx, ty, "top")
      active = true
    elseif typing then
      col(gc, C.muted)
      gc:drawString("Press enter to skip ahead", tx, ty, "top")
    elseif input == "" then
      col(gc, C.accent)
      gc:fillRect(tx, ty + 1, 1, LH - 2)
      col(gc, C.muted)
      gc:drawString(P.placeholder or "Ask Nova anything...", tx + 3, ty, "top")
    else
      local shown = input
      while gc:getStringWidth(shown) > fw - 22 and #shown > 1 do
        local cut = 2
        while isCont(shown:byte(cut)) do cut = cut + 1 end
        shown = shown:sub(cut)
      end
      col(gc, C.text)
      gc:drawString(shown, tx, ty, "top")
      col(gc, C.accent)
      gc:fillRect(tx + gc:getStringWidth(shown) + 1, ty + 1, 1, LH - 2)
      active = true
    end
    -- send button (a stop button while Nova writes)
    box(gc, bx, by, bd, bd, 9, active and C.accent or C.track)
    col(gc, C.white)
    local cx, cy = bx + bd / 2, by + bd / 2
    if gen then
      gc:fillRect(floor(cx) - 3, floor(cy) - 3, 6, 6)
    else
      poly(gc, { cx, cy - 5, cx + 5, cy, cx - 5, cy, cx, cy - 5 })
      gc:fillRect(floor(cx) - 1, floor(cy), 2, 5)
    end
    sendBtn = { x = bx, y = by, w = bd, h = bd }
  end

  local function drawLoading(gc, W, Hs)
    col(gc, C.bg)
    gc:fillRect(0, 0, W, Hs)
    local cw, ch = min(W - 24, 250), 128
    local cx = floor((W - cw) / 2)
    local cy = HEAD + max(4, floor((Hs - HEAD - ch) / 2))
    box(gc, cx, cy, cw, ch, 9, C.card, C.line)
    logo(gc, floor(W / 2) - 15, cy + 10, 30, C.accent, C.white)
    gc:setFont("sansserif", "b", 12)
    col(gc, C.text)
    center(gc, W, P.title or "Nova LLM", cy + 46)
    gc:setFont("sansserif", "r", 9)
    col(gc, C.muted)
    center(gc, W, "Loading the " .. (brain and brain.name or "default") .. " brain", cy + 64)
    gc:setFont("sansserif", "r", 7)
    center(gc, W, commas(brain and nparams(brain) or 0) .. " weights, 8-bit", cy + 78)
    local p = floor(100 * netProgress)
    local bx, bw, by = cx + 18, cw - 36, cy + 94
    col(gc, C.track)
    rrect(gc, bx, by, bw, 8, 4)
    if p > 0 then
      col(gc, C.accent)
      rrect(gc, bx, by, max(8, floor(bw * p / 100)), 8, 4)
    end
    -- live status: if these numbers stop changing, Nova has stopped
    local secs = (timer.getMilliSecCounter() - loadT0) / 1000
    col(gc, C.muted)
    center(gc, W, string.format("%s  %d%%  ·  %.0f s  ·  %s KB of memory in use", SPIN[ticks % 4 + 1], p, secs,
      commas(collectgarbage("count"))), cy + 108)
  end

  local function paint(gc)
    local W, Hs = platform.window:width(), platform.window:height()
    gc:setFont("sansserif", "r", 9)
    local ok, h = pcall(gc.getStringHeight, gc, "Ag")
    if ok and type(h) == "number" and h >= 9 and h <= 20 then LH = floor(h) end
    if not netReady then
      drawLoading(gc, W, Hs)
    else
      drawChat(gc, W, HEAD, Hs - INH)
      drawInput(gc, W, Hs)
      if fatal then
        gc:setFont("sansserif", "r", 7)
        box(gc, 6, Hs - INH - 18, W - 12, 15, 4, C.red)
        col(gc, C.white)
        gc:drawString("Error: " .. fatal, 10, Hs - INH - 16, "top")
      end
    end
    drawHeader(gc, W)
  end

  local function inside(r, x, y) return r ~= nil and x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h end

  -- touchpad click: a suggestion chip asks it, the send button sends (or stops Nova while it writes)
  local function click(x, y)
    if gen then
      if inside(sendBtn, x, y) then stopGen() end
    elseif not typing and netReady then
      for _, c in ipairs(chips) do
        if inside(c, x, y) then input = c.s submit() return end
      end
      if inside(sendBtn, x, y) and input ~= "" then submit() end
    end
  end

  -- tab: fill the input with the next suggestion (never overwrites what you typed yourself)
  local function tab(dir)
    if gen or typing or not netReady then return end
    local i = 0
    for k, s in ipairs(SUGGEST) do if s == input then i = k end end
    if input ~= "" and i == 0 then return end
    if i == 0 and dir < 0 then i = #SUGGEST + 1 end
    input = SUGGEST[(i + dir - 1) % #SUGGEST + 1]
  end

  return paint, click, tab
end)()

function on.mouseDown(x, y) uiClick(x, y) platform.window:invalidate() end
function on.tabKey() uiTab(1) platform.window:invalidate() end
function on.backtabKey() uiTab(-1) platform.window:invalidate() end

-- made ahead of time: creating a function needs memory, and this has to work when there's none
local function drawError(gc, err)
  gc:setColorRGB(170, 0, 0)
  gc:setFont("sansserif", "r", 9)
  gc:drawString("Nova error: " .. tostring(err), 4, 30, "top")
end

function on.paint(gc)
  painted = true
  pcall(kick)
  local ok, err = pcall(paintBody, gc)
  if not ok then pcall(drawError, gc, err) end
end
