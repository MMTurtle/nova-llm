-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the pirate persona (llm/personas/pirate.lua).
platform.apiLevel = "2.0"
local NOVA_VERSION = "1.4.2"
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
-- Captain Nova: Nova as a pirate.
local W = {
  is = "be", are = "be", am = "be", ["isn't"] = "ain't", ["aren't"] = "ain't", you = "ye", your = "yer",
  yours = "yers", ["you're"] = "ye be", ["you've"] = "ye've", ["you'll"] = "ye'll", my = "me", myself = "meself",
  hello = "ahoy", hi = "ahoy", hey = "ahoy", yes = "aye", friend = "matey", friends = "mateys",
  everyone = "all hands", everybody = "all hands", stop = "avast", money = "doubloons", wow = "blimey",
  great = "grand", good = "fine", very = "mighty", really = "truly", think = "reckon", thinks = "reckons",
  ["for"] = "fer", them = "'em", quickly = "smartly", kids = "young scallywags", students = "deckhands",
}
local KEEP = { thing = 1, things = 1, king = 1, kings = 1, ring = 1, rings = 1, spring = 1, string = 1,
  strings = 1, bring = 1, sing = 1, wing = 1, wings = 1, sting = 1, during = 1, ceiling = 1 }
local function words(s)
  s = VL.phrases(s, { { "of the", "o' the" }, { "i am", "i be" }, { "i'm", "i be" } })
  s = VL.words(s, W)
  -- "changing" -> "changin'"
  s = s:gsub("(%a%a%a+)ing%f[^%a']", function(w) if not KEEP[w .. "ing"] then return w .. "in'" end end)
  return s
end

PERSONA = {
  id = "pirate", name = "Captain Nova", tag = "ARR", title = "Captain Nova",
  placeholder = "Ask the captain anything...",
  greeting = "Ahoy! I be Captain Nova, a pirate neural network sailin' yer calculator ({brain} brain). Ask me anything, matey, or type help.",
  chips = { "tell me a joke", "who are you", "what is gravity", "the water cycle as a list", "solve x^2-5x+6=0" },
  theme = { head = { 20, 33, 61 }, pill = { 44, 62, 98 }, logoText = { 232, 190, 110 }, accent = { 176, 112, 28 },
    soft = { 240, 222, 186 }, bg = { 246, 239, 222 }, card = { 255, 251, 240 }, line = { 222, 206, 172 },
    text = { 52, 36, 20 }, muted = { 128, 108, 80 }, track = { 226, 211, 180 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "arr, ", "ahoy! ", "yo ho! ", "avast! ", "arr matey, ", "shiver me timbers! " },
      { " arr!", " savvy?", " yo ho ho!", " now swab the deck!", " arr, matey.", "" })
  end,
  rows = {
    hi = "ahoy there, matey! i be captain nova, the saltiest neural network on the seven seas. ask me a question, give me math to solve, or type help to see me charts.",
    ["how are you"] = "fit as a fiddle and twice as salty, thanks fer askin'! sails trimmed, cannons ready. what be ye needin'?",
    ["who are you"] = "i be captain nova, a pirate neural network sailin' the seven seas o' yer calculator. i know me school notes, do math with the calculator's cas, and tell a fine sea joke.",
    ["are you an ai"] = "aye, but a wee one. the big chatbots sail on huge server ships; i fit in yer calculator's hold, so i'll tell ye true when somethin' ain't in me notes.",
    ["thank you"] = "ye be welcome, matey! anythin' else fer the captain?",
    bye = "fair winds, matey! turn the calculator off when ye be done, to save yer battery.",
    ["you are smart"] = "har har, thank ye! not bad fer a few hundred kilobytes o' sea brain.",
    ["you are dumb"] = "arr, that stings like salt water. i be a small offline model, so try askin' with key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "only a deep love o' the sea. i be a program, but i'll keep ye company while ye study, arr.",
    joke = {
      "why couldn't the pirate play cards? he was standin' on the deck.",
      "how much did the pirate pay fer his earrings? a buccaneer.",
      "why be pirates good at math? they always know where x marks the spot.",
      "what do ye call a pirate who skips class? captain hooky.",
      "what's a pirate's favorite subject? arrrt.",
      "what does a pirate say on his 80th birthday? aye matey.",
      "why don't pirates take baths? they just wash up on shore.",
      "what's a pirate's favorite exercise? the plank.",
      "how do pirates talk to each other? aye to aye.",
      "what did the ocean say to the pirate? nothin', it just waved.",
      "why did the pirate's calculator sink? it had too many decimal points below the waterline.",
      "where do pirates keep their homework? in davy jones' backpack.",
    },
    none = {
      "arr, that be off me charts. i only know what's in me notes: math, science, history, english and this calculator.",
      "that be uncharted waters fer me, matey. i can't go online, so ask me somethin' from school.",
      "blimey, i don't know that one. me map only covers school topics and math.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 321, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000851966557,0.0003789388},
    ss = {0.02830035,0.0195734,0.01565255,0.0165949,0.01722217,0.01242645,
     0.02419078,0.02209537,0.0189817,0.02305781,0.01742652,0.02261554,
     0.01786877,0.01686187,0.027327,0.02297978,0.02880593,0.01475875,
     0.02692884,0.03258927,0.01654013,0.02565926,0.02412298,0.01714882,
     0.02227455,0.02246581,0.01840209,0.02648365,0.01796036,0.01867063,
     0.0223844,0.02437864,0.01427746,0.02427607,0.02593054,0.02045695,
     0.03057122,0.02117759,0.02367009,0.03134618,0.02957233,0.0217524,
     0.02539122,0.0260356,0.01888335,0.01989078,0.0194016,0.01569436,
     0.02850409,0.02179632,0.02219419,0.02404477,0.02112792,0.01616061,
     0.02527282,0.01838341,0.01849415,0.02055006,0.01728153,0.01736174,
     0.02569502,0.0275835,0.01798368,0.02199697,0.02105506,0.02032016,
     0.01988617,0.02178552,0.01790722,0.02692347,0.01778731,0.01395249,
     0.02318652,0.0214513,0.01927235,0.02723702,0.0192327,0.02221118,
     0.0208723,0.01718708,0.01954383,0.0234108,0.02415816,0.01927542,
     0.0197787,0.02127435,0.01596381,0.02937573,0.02119419,0.0185422,
     0.01622725,0.01115807,0.0164464,0.01955254,0.01337505,0.01493603,
     0.01961964,0.02221187,0.02439319,0.02145083,0.01610304,0.01667192,
     0.01993593,0.02632088,0.01460275,0.03873518,0.02127041,0.02534449,
     0.02714667,0.02075594,0.02036781,0.02980619,0.02985873,0.01696606,
     0.03291894,0.02065826,0.02473229,0.02045057,0.02058024,0.01659062,
     0.02476409,0.02331278,0.01797627,0.01713486,0.02203841,0.01281613,
     0.02057973,0.02835668,0.01626069,0.02494534,0.02713469,0.01764559,
     0.03167124,0.02520263,0.0191509,0.01722069,0.02133648,0.01757759,
     0.0239414,0.02672797,0.01321732,0.02025427,0.02984444,0.0169288,
     0.01757113,0.01874545,0.01400123,0.0229569,0.02647388,0.01388931,
     0.02839001,0.02958435,0.02063289,0.01743098,0.02299008,0.01551523,
     0.01985328,0.02162615,0.01398197,0.02117054,0.01966194,0.01215379,
     0.03141458,0.0267644,0.01961716,0.03295753,0.02876025,0.0173793,
     0.02320811,0.02763521,0.01873967,0.02349852,0.02894903,0.02454303,
     0.02059846,0.03037389,0.02049178,0.02816404,0.03188703,0.02023481,
     0.02150397,0.01586077,0.01547925,0.00712756,0.01154105,0.007371763,
     0.01011951,0.009061118,0.01197649,0.007795082,0.008745581,0.01142163,
     0.009453425,0.007038271,0.00727743,0.01223442,0.009811412,0.008112808,
     0.008379405,0.01052132,0.007079579,0.008289516,0.008250494,0.01029577,
     0.007180524,0.006599601,0.01092666,0.009154316,0.007792322,0.009254695,
     0.007105442,0.007881413,0.01221098,0.008586847,0.01463871,0.007029797,
     0.00722744,0.008875952,0.01411079,0.007635447,0.009228964,0.008156762,
     0.006803967,0.007605203,0.01274484,0.008947937,0.008113182,0.005682134,
     0.007704785,0.00917831,0.004402236,0.00953902,0.009212252,0.007074092,
     0.009196223,0.009184642,0.01177542,0.008176253,0.006346748,0.007650349,
     0.009539749,0.01187453,0.009271647,0.009968325,0.01088371,0.00847928,
     0.008865131,0.00956934,0.009152986,0.00798259,0.006679193,0.00681121,
     0.008736859,0.007276245,0.009682132,0.008585461,0.01102036,0.006548475,
     0.01003928,0.008818998,0.009720566,0.01072332,0.007957162,0.01065962,
     0.008207464,0.007381333,0.01020725,0.01070538,0.01043264,0.01251466,
     0.009196921,0.01215613,0.008304751,0.008181791,0.01229753,0.0124058,
     0.01212215,0.00862948,0.008580489,0.01191227,0.01035274,0.00948014,
     0.00789765,0.009650146,0.007501094,0.01057466,0.008705124,0.01345821,
     0.01210669,0.007556032,0.01425252,0.01018778,0.009708317,0.008601608,
     0.007421159,0.008124865,0.009191216,0.008888658,0.007973085,0.01390419,
     0.01276774,0.007265928,0.008648593,0.007992193,0.01252335,0.01101901,
     0.007100835,0.008232657,0.009745624,0.009506696,0.01372946,0.006182575,
     0.0056899,0.006751721,0.00504633,0.003992891,0.007489268,0.006884547,
     0.005187251,0.007408574,0.006338468,0.006672045,0.005074297,0.00566231,
     0.006034634,0.005475625,0.0061055,0.005398857,0.006208746,0.005223692,
     0.005511387,0.006603091,0.008257798,0.006488151,0.006903993,0.005333933,
     0.005584954,0.007156622,0.007190264,0.00530087,0.007440776,0.007511742,
     0.005771382,0.00758488,0.006911505,0.008023594,0.004775678,0.008490865,
     0.004772411,0.00694617,0.008448727,0.005125119,0.004220504,0.006855152,
     0.006919534,0.008501893,0.005463761,0.005597695,0.00655526,0.003880313,
     0.00583873,0.006271565,0.007679362,0.006221595,0.007501222,0.005283737,
     0.0069515,0.008171911,0.007562413,0.00561884,0.006272201,0.005643404,
     0.005435639,0.006092084,0.007052959,0.005820973,0.004393509,0.008019633,
     0.007261902,0.006730146,0.006003932,0.005659199,0.0062593,0.00577838,
     0.006438698,0.006477811,0.00567239,0.006973165,0.005697805,0.006471558,
     0.007766307,0.004407914,0.005540389,0.004777397,0.006120841,0.006656932,
     0.005632945,0.006291593,0.004325669,0.006583823,0.005908463,0.006347398,
     0.008087271,0.007325122,0.00620868,0.005162776,0.005626864,0.007751048,
     0.006398799,0.005633133,0.005660625,0.007138601,0.006216027,0.005615297,
     0.007189466,0.004274152,0.006198433,0.007257691,0.005013364,0.005622682,
     0.007202854,0.004514451,0.005676957,0.005807428,0.00619498,0.005445901,
     0.006494728,0.005673477,0.004958165,0.009706188,0.007140467,0.006473999,
     0.008426701,0.005835139,0.00638768,0.007814713,0.005921198,0.005448156,
     0.009540613,0.004634646,0.00596841,0.004910087,0.004777642,0.004537989,
     0.00550554,0.006439188,0.005131305,0.006953389,0.005468576,0.006297819,
     0.005193727,0.005603553,0.00456074,0.004666084,0.005371897,0.004411385,
     0.006126505,0.004651047,0.005857673,0.004482987,0.006474052,0.006769208,
     0.006042012,0.004385391,0.005463393,0.004367214,0.007701357,0.005570862,
     0.005254829,0.006871226,0.005195779,0.004404859,0.005182192,0.006963133,
     0.004957389,0.009505853,0.004702185,0.003958348,0.0050861,0.006036736,
     0.008483846,0.004699787,0.005934965,0.005041974,0.004307073,0.006442672,
     0.004542444,0.005029788,0.005737325,0.004464056,0.005164503,0.005119845,
     0.005637856,0.004634438,0.004479474,0.006157309,0.004746878,0.00628289,
     0.005838364,0.003927931,0.006001781,0.005100098,0.008323634,0.006467376,
     0.004441086,0.006322654,0.00601047,0.005548574,0.007004892,0.007696313,
     0.005648595,0.003643643,0.005010491,0.005360003,0.005592104,0.004969496,
     0.007176279,0.004610488,0.006213153,0.004523039,0.004991593,0.005729977,
     0.006913845,0.00586701,0.00661912,0.008276837,0.005582455,0.00759783,
     0.005233841,0.008996678,0.006101264,0.006362912,0.005143985,0.005770372,
     0.004470176,0.006265276,0.005413166,0.00765713,0.005896063,0.004912233,
     0.005091255,0.003923183,0.005846129,0.007478167,0.0055558,0.005880123,
     0.006293274,0.005004149,0.005112954,0.005533699,0.004905507,0.005280108,
     0.004815465,0.004664174,0.00536861,0.006103283,0.006815576,0.006081097,
     0.005894027,0.006160775,0.004322424,0.008363208,0.005962831,0.004614937,
     0.00518644,0.003701983,0.008853054,0.01745475,0.02507789,0.02644311,
     0.0206913,0.02058471,0.02608957,0.02651262,0.02539784,0.02240647,
     0.02154166,0.03132105,0.03244753,0.02889377,0.03056139,0.03159725,
     0.02452256,0.02304842,0.02620312,0.02212514,0.02587648,0.02815849,
     0.02563967,0.02600705,0.01938251,0.02617259,0.02124984,0.01950611,
     0.03605061,0.02155919,0.02729239,0.01475771,0.01070266,0.02613189,
     0.01725899,0.02671215,0.02821159,0.02658881,0.025973,0.02815756,
     0.0262976,0.02756172,0.03325672,0.02846946,0.02118179,0.02169898,
     0.03079765,0.02981974,0.03235124,0.03283876,0.02880906,0.02252021,
     0.02817021,0.03026589,0.02810031,0.03132863,0.02738723,0.02766,
     0.02882248,0.02150763,0.02121222,0.02683344,},
    w = [==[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TZR9r3SNmbFkeKZ1XqGBjFl8daB+gm9deaNZcatmuVZzuHJiO7Ny/1x7r3+IVJl2VXBftXKehmKPknGqi0BhsZOAgKWSlG6UjLWVY2Vsc2iIZ4mwTnRTmmGReI9NhEtceFVnYVSjlmeAeXyrd4Nla1+DYVt7roE9yVZDbs6GNCbkoXlah7+Du5JCb3i6V3+pXUSRj+AwcY5DXti2Sn+TmcO4xWGIvImGIqMpI1+yoyCZJvU+x6lgLZRyfkV0tnNV1B9fl36Uhrpch3OUjngB26pjOZ+KVERYe1KAV6SHYF5WZ8Nqg6GYWmjFMViscD1ECneJ2ZOJd6EBVZp0IXloiq2KWldadIyCmph0sG+IfFN+i0uDfJ1od7aRnmOzkoacc6CblaJ7g6x2yWKnhVSVfXaAOrOHfoFGzKmCZbKSlHtAhJ19iWVibW6ke8dOQG2xKlqIeViYkZekil5uQY6QZIU15oexZYqkanJ2S0t2Xp6IZnObc6WAc3Gy033YlRqAeEKN6iZxZ0k2JnpGq7+PoLqWbJq5MgrIUEMrh4L5kyy5fVhRoGJ0jCakhKF7jWiT0ItcdTt3ZrdMj5WT+56RpoZoaaNDpYyfpklyeWqrHHuwX1uhcU7/gtl+t7q6fH3HJn7iNNqALMmoeqEoZPY1xMp/FgusZLJFS35IZV+VXYFufFiXNZWrnL+IiXpriUFWWH2YFX5zfKu0aV9RmYB2lUJZUkayLs9DuFvflE9yZZx9SsCkbJankW2xZGBldmxSgFCENXhzU2zflUg0ak1nvNtPd3aEbkq2oFtfd360jnOJof9pm52emVCPZo2FoF6JaG9QcYpVU4JGjUFBhYyCmlyTd3mhSnxleUdPP7Z/bkl6nYJ0iEcBOod3lk5mV4a0bU5VckBnTcBmYXxidTmUVHl4dXx8aZCJWE5gg59Pc3VQcbGaOXVliIFzrDx/g4W2cpWYn5VssoFShJo3fIVlVpGRw4FMnKponcBJQ3NgNFpbaXqXiWaDsD1teHGxTpzkuKpqjo2Vblb/plDeRMK4N2SXbyCbjbIYn6mY55Yj1kjivUaqW1LaoaJObKI2ptpQnzMOqk2WXU5x8bWDMVdwhDagLDaaj11vtXE+plJAeNVWYzDPdGbDmYZuolc8jx3pY79otoONlF1bhp9VotkbsYVooOZWvcKzTV81XViRvXmwaEmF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eHKCm0N5fF6boVSfaI6dTIyzWctSdpKBdFt7fI2yh3u6oZ6heGSQuYxwoYjYanumomVYga66kGmznJx5KG8Bfot2fEJZd5N/x5mEyI+EpaDDTWOZYzKdjrKJnCd1PlOtt2NaV7i6bDdYsKlo4YmuxiKjpJp9tquuiMd9kLGQSmLAcFm5aqV8U52ZlsKnd249VmRHdF5ejY5ns3o3g0R0l0mpkf+3t3Nas3RImUJ1k1xtfIGPV0KceT5egnlvYSqMh46SSn6Igj+LcoaceH5qTXmHdmJcqG6cUn6GmMVxkTObg2KGnYeEkWZPdy9fmHimPpWHnkqBj3CTdYaXcJGQpJe0W5dzbmZ1aaeYWYOGfICRlFpveAFEg2RXan9/Uo6pi4CSlFWagIGQdqCDkG12lI5ygZdygpuHcIWkd02JjpORR3otsXppad2hYXynY3ikdYuwymdwgMKMhX/mZ71AurV5k1l32YeLdZnYiWaJpG1mcuOpd5SiNGVrY7qUXs9dioc5k2GdPqarloCHjk8BKLmpSpabYoOwSHJejY2rgpqlwmxipYF2X6C5Wp91r3nJg3J6ZCXKg0eTxcBtcXByaVp0SUNplYlnpYmWoXtcjVtOhnhujmaNtnlshXZ9il1aaIKNdb+NjXpraIdohod0fHFbl315k4VgcmnLdmyEpoqNiISKiXGLaWCFcYqAfkl2fG2HaXKOfqOaVpuHQXK3X36dZY1ufHhqhZx2cHCAdnmffnKMY5JJcpFz/3toiluWg5RjGTeJrZo9rUfGRH06OWy5gzxFXbF0MXd1fqnZWWFnXpa6hF5on5ZXToRbxgGVSYEwU6mwnE+3ka9zS3V7fXYhjoWnJpI+VTKNTVHTfAmvo2NxfsR+tL55fWyUr6xsajMzZl9PseGRJ4eLX4fHonRujFKB/oRvj21wm4Odj26j4Tprw1KW7IhlhJxSSbtJgWB1tF3/oXePhMtobKLiYa9KYZdRwE+dZVMqqBtyunCNaaKIXXHNca6WqIVOnJpYamaNh6WZpxthmJqKrGlPe1z2bFiBiXhViH5HgmKzOopRWJbTqZ6ogYXgurg2MHNyX6LLrN6Oc4dvZYCNhmSRgYugoZg8doeKgTyRzjK8TLM3M8YTjPOSoD10eh9oa19zhlaMsYjEi5XPg3hTd352XzNOqVS6kGZUb5B5wKeJaodyoZG/jT6InItMgFyUl4impZleQZCxR2++t590yVGrtZi1e427R3xSan6AI7+WgIK6Ul1JAdl5W0ozcruCHmZfpoDPn4xHR3eCi9GUAWc6hERAaYJmgoaUfVlsi56Qdo5yn6hPhW+EiltHemCPTmSehDU8hnJGxFuLZZ9jWH2Keit2fGmsk1Zbh8R7YYR5wREff5SCQ6l1VnIdeog/ZmQ0UElnPmUyUYmIi12TL6N8hJzGbnVhsrt4Jnqnnp8df5Efs4+RRMFjcr/almGrcHRdQJaiflxN1IFnfos5sbgkPU25esFXRV57cYaqhu1JmUV5f+bnv16RYYyXRHFvW05RqGqUQmB0Wo532miOpWIpf6JpemtoUSTHJRyijdZiijNcDEZ1bSuvfF6MhbBfjWn/NMGGiAUsmGcvSY8ndDSQf6Nxm1JedsKrTYKSZZhVecKDR39QsKqsqWl+V33QX3h1l4pJfbDXZWZujX+TdsvIdG5/aMU/sFQ6h8+FWlK4dU8qNZViP7N3nsl8ZJO5fatEh5hTV5uDU192yK2smVNafIhTmmdhabyZXmejUzRxb2pHRgFHdz5uaYSWxYNnem9joVmUfKJ0caJRhcswenYbm4uWT3qqVoXijLmcUMdMv7afmYItSrdiYMQgckJp+IeWeo9vVIOWi6fyuKKUkv9NaW1cf4sgw2hofmyDjF+REmPrQK+kiXMZWJQeoi6QeJBkSHakntFGSFGpe60cjpenKl+HwapspGZpiNtjTE64Z45dXoLOktChrkl1xHGEx10/hHz/x4p0eWteVV85WmCd8XpkbDeApXm5doBzr8BmjIZ+cUe+eFFRXYZ/qliYZjNgSKCIuaqAObSSu1xhoXkxgbKBlrJfb0m4p5KQmX9tU12nWZWMdoekVImAmXRXvNgKZ4ybhG7JfMJZvyFsrHzPqTFiK2WMlKG5nJKJhZ5rYf9Ti6R0wElkOWpkM6owzCTebtSMZXq4hJyjmMqmbnhoV7dnvERYPYFjgOGYPlHun1mDk7qZjD5mXY56NYFVo+qFZE2TGHGTaZDIdcKzslxm0WmCSczXYMAyc0hktFOoy75kSmJJi0OoeNA7mzKiUJWFbWgelqGIpCGqR451bioyTlRv4RCrjX8ZoJ4RnxmMZX1diJCng5zHdQGinnVGva61UpCMa1TAkqmXUEKscbRapl5sxa+X26d4goVnkHGBbWddYJQ0sG1hVVnEgZ21VylBepdVVDR7kEVEm4wscyeSIbWwVHl0O3rOpI4+ZJ19t4N7aYRnroGKl6djc2fSxLOqUv9rMIqQY6Jwl6esWnNzXWZ8ncBuPFd5VnGlODaaTTLKkLJqz6akipRudHueYsFZsqSljJBWYoVedaitdUTKkTaCanVZyLWJaLnDU4F2j4esg7o7lrlTv3GAciSEg4F7apStZiSgbyd/nHmtkK1clE2SelABdIAgeoCH17lzU2toUaFIIZ6Je5puZImXUWdHTG0se0SJi7bkfWtuU2ugWM2lTlNQYYlyaWV5tmWrjybBqW6NYXh8qaucdsVAkHWgQA2Om7GqXcrcO23MQpSnIsVQx02BcadKqIeqc3MGX4Usop+FOJlvhoaQc6xXSqGiW1//SkhWd3BorT1Amld4dm+FwoNeVKNzimxM3YS/P0uDe0FPo3F5gbZoj4B93ol/kUeJkFSDnUR+s2KOhGhrX3yhN1V5fMBLNFs9S6GcYHOVfnJkTIBVj32Aa1CgZYR6ZVK4ZbSYZ3HJVnyBj39beodap6CpYUZfiWZ4eYNbnoHPtFqXoDZ0lYOxg4xJi1ImPqmuU2l0qsd1YYxIXYCPWkdkZIKNoapTcFd5nFOzq79sQk97Mx6IVk2ehY59joPgknO7YIlyiYR5SnABe7qTjJ1TaH+OmT56q5JknFEqmJyJT1e4T0Bzh05unEa7WbaveWNlWYwrWptObF+PXFK9rAIFqHpUbWNXutWyYbhJ2W+Gs0C4lbiLcmJDbmMyMJirOT6bs3GTW66lgLSCjVHeK3F1bmOlm6CLYQlpbuS2RIiUakRweRt6Q4Y8oX7wlnZfUWEBTpxzTVK8n5lSnHKhgDR+h5afvHZXxjiFPWp7Z3lHwntqi92vU36pbGNfV0x7g3qWgGytjl99d6JwtmNfkmtZdnNaknlrhWqIb2enZGN/cIeQjY6FpINTajZnUZSOgY1iaFSMqLGUt6WQj4NVlmyqY69UUWOfaYWfk4FTblJUWbxlpWuYWruMpYyAZ29ioG1ui06OMnaSioF5nXR2bohKomJsl42VT3ABmYGYpXyXyP90kV7BgaNykq5KRWmdYmd0y5Rfz6SScJBdcboGTivCnoesoYdnyXe9rnq6R19zbYJLIzmSbY4apsXKek6OqFB/SssmizllYouISI1aqYdrfUyQh3tynytmnlU/fLOWWpWDTnDDcrGIXjaeT9tWoK7Qe9p+m7B6CJeLYH3SZLNYYUWhaZR9fW+JkGI5w+SjwJNiWIBipVmAZblrfgHZgzBTm6F0h52Bdsl9n5mZcaw9jIt45qeGmI9ku6aYi5i7c1aF04icY6aMrWOITl6RWaOukYZbwZ6PwkiTnq2bqK1mWH6hg4c1UkRtm0NQrGx6dVWOtJF4kqvQYUBUcmpwFJ9NPhhaopOxSj+I+puBsJbIwD6lNLRoWctgpi1Aw4+ZgapFkXmJfp40y4iBWsiH0nDo0wFKd4Zpb392JVGDnpIpXGuydr9uS+h7m7KF7kC/drS9RFBO6k6hUI6zKr2G1qc0gy4QK7WRwoNOz22eu9Y9rMx7KKW9NvZZO4BsaNy1wHfKoeR4dmZnla6x1ZWDZV42rfA3xlCLpzo1m2mmqkG3pmoQZd0yTUJqTm+LUnU8ZBTjsqIpn1uvsYKU/7uYl9JcoT7UuLy8Xb19Zt2cM71menSBe+joiNW0Z45oFaRsjZt904yZQpeJa4dq0zhnt6OcGMHHKp2AaMp0TNJodWJSSKRKbHqbv5SnqKqhYkwDFINeb2/DT1VbVUZ6jU14V7+okVGBVtRNOEeqvF7CoZCMYalc1ZeXOf+zTHd6MaaZf6KOYU1915Bcm75fb5iOQmdSUJOVgouQonWmX2Bxq3CiX2+3dVC0fFYNhlYbiEx0XKqIc5hbooNG/FZVZW5tVVh+mn1+tkt5l7FxToJlpGu5hkI3tU0lcrtxcKVKcEaUR2BNY1NvQTKrbrdwjlNuYYmUecWWkJuHjESenUu1anBPflSJfXWbZZRvYWPDdKVUAaKhiul8N4NqTat3gISgaJ+Ck1OkjoiimkLSSpV7f1U6Op+Nr4dYpISNqGtckYhkooOmn1t+THhx0oA8j7BVcWSVOH6TuHEBs44ToEA9enqQdJaOo9S7cKJ5fd2ZbIF3nIhHvnXMgp2ivXJkj59mnplzvZeGZ1GudT9piX5qgWRHe2aRBCOtdXZUbcR3Rnl8dsF4vUyBg2FmndmIm3yRdcmYZ8CId4qujIpjen6XekUBpUKlcH2IHLPWYq1DobCVZfKsm5ltu3k1JlEFl05iqFWLfHO2Fb+ll69iqoznk6m8SAlXEl3BXX1/h/48QV/BQW6haoBX72JFgGjRZGt4NFFZQY/Nq15ytrhqzHPMpW6xgUperFXCYm5kIf+DpbGqpEZyIMKKyB1Hc2BP0XDCV4mFehAGnitPdZSvY7NebJ1wY3pxRY5t3nqsKVlFq9GBYoNMlGRoi0fMiGFYjcmoxLGYjluH3ZmQaJyFxyJ4bJJSzWuPPz1fYoSgTJZff0WgVEh8ZZyHqKHP0MFyZn1oDkhuh7XLgXPTRAZEnQFzaKFfzVS1nZi/k1O3g46mpWJ6drXMnqiDwESDebE9uF6Pd7xHnaadiN1pXK2HsaewdHuSY45ybIFg/3ychXuWtJ18qKOMWXdeyWuuh4Rkc6C/fjZ5hJd/gHKQjTeFxqtohYFvh6uGcSZ0hsuTi6GGaIiqZHiOgn2ganWei56Ei6NSapXkeHqAlpeTnWV3Wm2Ml51kPT+DbYVRibWpdVTDgJ5zp9lQZ36Pb695uSVDlZKbl2edW0hFibpgsGF9qrGFdXAwm3dqvnyFIZmffGBNXmRzfaKQaipjZE8rkGdWNsVvnleWAUeoVaI+m0aMgEugu3JnXaSDb9tQolBshoSPYrJva4dat4ykomOcpFdhc7eGZk7WUU53aisNrm+GSJrif3VghH6nhWEBlgRXdptjTTd0TMuZyzY7YwpOkkASSppyrGx2U7JSSnOqg4yCZ1JceZVtMoCcb7qjd15+USxsiTHEiG1roV58xkhok3nGMnlCW3xcW6SDZj03pHZJSFp4bZuHgWpTvcCHSH5KbZXEeoGdHJQ/RgpPzXfJdmaFcnpqb7qIp4SZe8m9h1G13ouny6d+qaLTvqhK0n+VuU+Zc3WpWmb0xeu6oIlMrorOgkeNeoWgTFFNZjqtSachqrR2yZ/IsypYWr8HiSxmnqRkiv+Msk4eeXLnSpqMOzQpf6JWdUuWhJZlgnQUjopbxWZ9LDmJmq9nkEZRXGGRg8+UZEt2mjNWZFhWc6GkyVjEa2Ffg1RcoVVwilOdcmJ4kiC8ZUZJblB8h2jCUG//ZLBP08FCc5eWUcKIMY+//2uGYUpbXbHVxp+KZWWAJZpGo6acRtyyouxmN5+WvZCZcrLPMaEmarszpW+s2V44e1sao1UepnRkcYvLknM9WI2TXy2QfWpUk0YSPTqqdDjBaIt+Wi5/aztlSzilXpxPYl9QgWaSd7WueJqiad6ZO5FEQUhpb8WCtLQbYodafINFTZlAcpVSyoR4U3KxhyQgNVBncmFAKnhpWQGcoGypXE9jbnh7ZL+TaIekiYF1e4LRdINyzoOBX3qeoH3KZMNykqZtZV4BnYiQWZecPVByUNw7lC98ioKYe1lTmGavQYN0hF1sj1NDs3vBizqUuVlr1apedWeEio58k4JMXjuab1Olr4OybjN3dA+Hg3C4qXdkX32Utc1MgKjdfma41XB2cjA62KSlTFJ1nG/naa1mUFtTvnadY8C3KrtxY3ffjExCgY9+IlmXLPb/m2BYn2FWjYBsnsObWXxmt8DIi1xhPb+Tn4txS4Nm4YntP8yHkq26iI23VjNZUVhhiE44pgxrhg+fSkB3o2oyDW1eeFLYc2GbijU2gCQ95KdXJKpzv1NAaUWAT3NF4x0sPANmpa+KqYaefR1Ye8ljf19QflirOmeLbv9IR4DGqGiltcCAXXeOwHJwVStj48FgheaEcX2KmldspFlpiV+Th1pfZVqUZm1kPW+ihFCLbX5ZzYBzlGlClJxdfF6Zampeaoivc6RuoYEpbiFXiX1ZN4d7Y556Uo6lpDhGhl1ykpeMjXuPuGFjincvWldfinBNRqZtp31ipHpajppUt2RnnJx6dYSUj5puXf+jJZKpPk2tjGGxvHmEnGNaS12mRaF3tFeYUVRoqWaRa1aUlTdJpiedlZKrV2ygfXmVkGKshlu9gZZ9fh57YjdChGFyX11qfFaupX56Y4mBh6eJWZOWm4vPsFdf012UflN9RDZsiKNE72wwuMuLf1VII2yOfmIDm6eMVGaShpyhY3TMxIVyrnh+sKZveo89Q3ShYoEjgbW0moCoe6NgTJlDcqFAv1/aSGyMIaxTl1N4iFcoIuFpdmh3EUVO3aaS/7NsGVxBqLJEupdzfiKYfqXuP8twsWRrK39VtluatkePeI+ne9BxabSRPMJpiW9rirGzWwF3M0bYiXZvYpJ2Yk6Hi5V/d26Fo7RMs5/YR1tx4z90DjccVmCorVyu6U4jmGR1hjbHhn5KNl9a0lnRt18tVixTHUFPhEaSkn+eraGcgiihXDWlbXrXl0+FSbKzo6/QsoNwVbh6ZoekfZ2QrjZcTZiShHk7Xzepb4RpgnRIjX3/bJCufq+qh1e/woRVa6qAYehrYKOONZBfp26BbayyopdTYnp/eZvNZZPbaMFGyaBxr0iOtLnjra3AZ0+gkp3oebpnelace7ipptSJLYdz8I+sg16JoYRnqqeIdLWBZH2Zco6BSH+oiDZ6ha44Wk9RiWFVth5cUgHluqF2TZOkiVuUcWaInltfeW+pfFup6paWXC1nXXOiNXp9vlh/dkWDkHU4ZIqksl+nokqvb6tzZHmMhHqrhFZng3NBcehmWtR1QThod2WXe5VEuoJtu6G3rG4uhGh5S3sMm3+GeFNOpFNsfWidYu6VXD3BsOFZuaBkOxCfQkpcboOWZZamAueBzYmtcJAft5B0e2QPdq21YGqqj4qdcJe7rYplmFCQeDB9fZLDink8dJ5nJmhbctCLkSA8moOQyqBrt6ZtjQF+aLtktpBtg1CRVZU5ib9NmoJXs4R11cFnZ3h6aIRDbaiXoU5XVnGmK5SEWo0cXqF+RYebRY12JmeOokGxdai9jEKE2GSVlZiGYpyFdTperdX/6DJ8glN7q6CB05ss7WY/oam5gl9yk3l6uHypY7thf16fXkmPT1ecxZphVoqMVIWBm98/vqE+Uyh3laCSrnIpgHNUNZjcYn1ZVZyotinBc7JoZJKCYshANnVgh1RxuRh1XnCml7l6vz3SbytlqmA6xXtqbJg1fHOjbpfGS5M2tu/ZkWZ7aHu5iYR3Ynh4WKKiqCBykjybm97/VYOiZoh+lE53ooinjGOKn7udlVOvkWkvUMzdX8t0tmlR03RdX32MYHCPQoGDq6eikq1xX5l2z9F6lwp8RjhLZnOIZf5fZIGciZKMpX2DmqaylnaIbXl4RFc8djUde7Nwe1aIv4teG5+ui0NvqGuNl4aGh5dziUTSdmLDfaWWcVquYZGFcJiajWBOuf93Ws1kpF9wZZ92STglTVNfcjhurj9WhBe1trSZTD+QflJsk4WQck23jolkNmZ6rah+jIWKQalxlYFgbpG3vJyNp6pjnHCInJi6hpR4g1+qzmm8oohImW4DY3l4V5C5RsZj3taWzsklMcuVn0qGsHJaUFGTsmeMg36qyWtvM2xNVXNrZbWDWWpysZOHy+awX6+l0Ht2spBP025xtMDDjGioc1mD1bo0b1TgRp3/qcqksqdqo7rmYhlosaCrgKYVmJiM33anTLZotV2mv64oxaOlw8eWn56qWLgDVaDcLMd/WAHln4FIw6bBVo/FiHRac4aTe0nCbJa3eIa5Z0ZuO1GecmOJSlbCYb7I1cftQ44ev0w2b1Bppmuf5ZifaIVCvpNqRHhKnlGSWJplLlyhx0uhg4KGR6phclaoNDWCpXVefkClkIFen3Sajj1CoYBxf4VvdrkBh3y6ioyJm2qAj0x9yISObJ6juJaYloyWd1JaakJdam2FoEeSmn2IfFxQWGCYlmlmbk+liHJxW5uDpYFsk6O3d6Crkn6aeKOEjqqaiF96V5eKeEFyPm4oRFqVNHmDg3RVg2pSj6guiHGKkntgqVZ1dkNWPDitUvPrZWFZga5xqKx4q3qGjnB7iapafjl3NIR8aC2Gj22ZUmCNbnZEVW6cW3a6Sn2kX6dXWdd+RKVeA4GVZ3d6Si+gnVVte4l1em2ph5l3h6G5szeawK5xZ9FUdxxnb72fZH4xugHie281e2JjZKqIn6WlXj19skhvvi9QX1OshIB2cGe2sqB+hG90UsNGxXpQpFeHQIhapFedT3u0sJeMeW9Tw3abnkm/qsFTd5Rtk0yH3Uk4YkAxeEgzlJmRvatHhnSEwwF7s15Jh6TGMKysQHCsVo9omaVU0JCqaI6DcKJIWrSkHHaFqjN5poQ0T3uplalzUXGugzQkfFqiSqBHsWyNl2i/JnJBYJ97pkFueY2MumWXmmKNZWpKjUd2i6KfTl9nAaZunVmYbINfYaxukoAzicFpcJ+0kHl6ZWpodWd4gwt8gbhprKe/gWBXgkGDeG1AOlenmnqKZ5RWj5aJc2xnfI57dp1weHOkm2eEqmKsXICHx3dkk61L91Bfj69YToVBn1GiSZ+fdHRfcn9uG0eSYgGQU1NppJakaWiWq8BkZ2V4uqGhew+BWZiChF+3dl5+g21vh2hqma521h99sJe6X2Fs5Teaq1cxnUOWjadlcEOrpoDaXluQjplJmjzDTmJ/malcUpSbO7JfRuNGb1ufiqUMYBSGh2ndopTTIoGwtbGGvtWYftS2dp12oM2O65GeVoI8nU6SM1KQaIVXv1fGuIzeb6RRdbRGEmltj6WlY42rRVhpgTdWj2d1fVPDXpi/NFJbNy0nsMVfg3lsqZO/u0lycdiqjapYPUAcZ1Ji15KNTXSdV3N2TJixkkgBR7d8DXAjtEF2ToagLP9VVqqsfDpJJJ1AhXsFdnSDbVepOXiQg3lgeWpuqF9l1bKEkEOokEevrZ1UOjNnZ3SWgoWihZF534c+75uMMIqrXbO8dKtuVT2ahUKbg1SecohLyDC8NmCAdsAvFJqMloHDXm2nZrxnQpd2UWKuwHpQnDZ2I5+7nXd7WYZihWhbiHGngYucakZ1fGSThkt8U31tRjd3z0+cX4OQPEfBjzZgfrlNom1pmAF/cU5Rco2IjnSJzKTDUJDHvX6R8MGjYHF8pHtZwolQH5iMirNllb2TjMMdSNF9TIK6dJwmumxmYKXLgnyKijpYk51mSo2ziYBojpGajKhVXKJNtLL/ebGEjp5+hHKwe7iRuVKHacwje35wc33bkZegdqaTsk05fIzURztlCkdyZ4h9c5eJgnpoQ7GqhaV8Q5xsekSEqIyTlZ6rT17TeoZWkHwxlX6gU4qiXYeH066NrJ5gZrqWKGZYakCDlXSvSGl5hJSaa36Km4hWNVKRonI1q+OymFl/sYWfpXikkYF8bV+XaGuPonB2pYlEeLNfj2CJlXOSu0i6ekxodHBBi1JQeXh2km6PP37RP3yudZ9t0XNaTQI1iW2OsnVlMoaLY6xrNq1waWtKR5h1e3xXsHiofmCPdIdJqXZrQD8BnUmHRaSAf0JGomyCcZ1sVGFgYxJ6jpCnrMCrmm4hj4KIhESMS4GIsWOwhJ2HT3BTlIuConmYedmggodUppC1kJkBwJCzXpdY1YyFjGx8jjecsMuLpqqVj1BOhWdEYrlom2Sai6GhZUdkix1zjk+cmFp7fG95yVNob4OvQ5eOjVyGq1eLpkain02UXXFxdpaIRX25pmSIi46hX3luTnOti5YvfKxofLWAjTekdZGYpHKejIeiaFB8aV6DhIlle26uj6jEjnNiZJuqYXWdgKBbdQFRY3Ncg3Vay3NrrU61qqNOmpCiN4iDtllCW3hsdF16mXl8V9WXooONTZh+T3d0lGiRfLc0goBNwZ6iipWyYqDRfUhJumR6aolF2oDSxeGoYWNQmW50jZWKLGZxbaWVSWETc54CwJmaNXhkrXyyX4qjx6uibnJ1hnCmmEfDeHbRr49xqGtuAWU1MHCTsqyJctil4Z26baReQzlhOJCGdHrP83WgkSSU0qxwG1Nmyn91op6F5wSOTMumMip1eFNpo124xpRwtVR9h65/gJE/ho9xlUeGmrdKYJhak2qEoG5PbXZ0Y6KDy4pvTmNxPY2cl7V7PW2symKEhnWFooZeVFJZvH1QWpxgSny+U3FIeIJiaLtdpLRZZnyNoSpwnVaXAVxMkXh3jlO2f1mBvpmfeJNjjG2HrGyIhIO+YX5oVrabd5qAzH91mkyAYWRsbpBnpoClmYlyUH1rhFUVYZKLbTTFlnqngdJXVXprVY+BerBblk14fSabV7yuhWlOW4yLZ4WzZ4SJf5xqtp+KYWF7J/9xJFSjSn2OQ2JyTHdhaYFZco1pgGKEmshTrVNoanpcn76EwktFvXhfp3NNWZa5jS+bzE5Lgqhve4V5pnOseYuRQ1t8VicRJFwKXnxjZ2QtZTp9fmSVn2BjTHfrTYOSl3Kij5VmjlRt0IyGuYGToGVvo115lq2cplxDOLh0nZGMhZhmcE99srWEWIJ8jGSST1lia5B2YpDBpP+nfl3XmnKQkapqZktKVI9HfD50T41gvqeGnIx6NIqWRGarqrFVSZ6R1nBvdjSAaXxtDYpPx2lGdGpaqpJorKV5HUp/mYVajEiahpBkmJB5/3WDXYJSeyODcG5Nxjipc0u8yIdwemEflTCUTVlzk2yecmyoc3V6ZFB3TV2AWZ1Wd4lidT2hWV+dkItWqZnVWV+8xX1pc1GGi0hca0U1akych3jIineS3JRMop+UdpgpTk1BWJZEXH25fJJpm4SqUKGmspm2t6+GLKVXMnB+e7F3uzpzvGaRaW62hc1YXJeShJxeIW10qFlvOWOIeJx2X8J3c23dcVrc1nN9j4PkK7xwfSmElFYBpJZrgJpmcW9yQXt9JLNOcXeWZGtYXrF8RWpviWJNb1ipZkqRh2hwc9EBOIJ5TXx3MpRgOEeqVnVXQam8W5h9Wi2mdNg9S2FSP3FpXw9bXpZ4Zpisa5V9eKaFXXxoqIVqQIaagW11PjVneqODo6NpjqVtcEB6knVxlmdOlm6npk9za7J5dmZ7aZtoOolXUW2Fi5bZJTNagppn/21/SpNIoWhgnxKZnThxX0OKPJwzP8aCl7qOWgN/kbLGfHahgKbNjVqPc05sdGeloUNtY1RedXRHWrDelJRDq2dgZZmmaD2yTW6yUHGZUGlpIzF3J75jFztpHJOMQka2K5W0X0adkG+qbDyucBlj17l1R1isVGGuw0GvGmO/dK9cW6rAX1TPjX9XnEyAbcI6yFDLZKes6zmS0a9sXTRkpVFwqtp+pL+qlWR+gJqAYj5NXVnInV+Ak0auQnqAsl6Dd5Gd/2l2rcxo6XR0fVVHW3dBY9y8FrOMwm6IP0zE43SjX3zETrqwf4eqiZBBfLpgp5GWWCuF+tShvaGypLJqmcCJSCcCReq4x7nNeb5+gnBFMXda9WhtzHrKsXWd1MZoupRUaliGWhaXurFVeUenbWvOqjrdkJhxdjSGnqKVK9Pab44pb4mIMVSxTXG6c3loKodzYigt6w1LAWF5SXyKNlaNaXDAY2qcOVLlctNomsRUoa4ay6J7VDZUl4S6cILCqqZGVH1xYq2jc8xnY6qvdWxuknuAkkeUrtVVsIKIb6N2v5mOkUirdGya03qDi49sgLBdlnpxcrq/YJdmAZqslIlPhm1znZuBjph9bV9zlJVfRGRiUESHZV+YnYpQeHmIt1iKkp+fkXmt1lSSwIVkh1uby12vwI53YJgqhFB5oJSZUpS6V2I6t4NCRqBxv5OCt3CnKrs+e72LaE2yToDdfss2aqV9doFyTEhDm9CRW9hJrIGLfVVhuNagYV4Iu3xjcJdcZ5hYTKMYYVUUE4GchGaS25Buk4Bx/0Svm39Vo5NsknuFZ5FwYceJgEDdaHflfZWfvoSsbQ46x76wz4hZtZehTDNVfWpbfZeckLTGiZ+fieN8x2YXkE2qql6ZwpBEgbUihsVvb1OOsIQPi7FkZW275y1zqpCa/5NPvzKcsr6ZxIVOYm+ztWCexqFdlLuFl3u0P6RXnn6WW5q2SYu2lWFrgzGpw14fZGGuuICDTJNScXprmHV0xxY5ZsGtgDWiYGiilICUi7B8lrmMsU5pZWl0aIqkkkSYbXsirYi2bZ2+mIeGzV6he36cpSpirEVMPOMBaY5xRnWQi6o9bI+chVxELoCSV2Bbd2argT2ck2Kqi2lYaiaKU0d1r4hInXAxs5GOn5/ZlUl5rFph2X94o4dWiV3r0LjUGp9ad4CHpMGDc412Jb9bXn+cjGigfqFNd1iYi797jZdtn2iak5Nxt4yCVay2gb5veHXnUaCnX0Zpp5BHr59xWrVIaowBpnKmn4GdGll2tm2Aeo5zj5JsrH5wcGeXcrJ/do2hvjNhkGh3bVer17NsaE2ij5mZk2yVZKmDlquOpY9MvUKZ1bKoQ6iZVHgBa1WBrWdMyzyNPILIs49kcYFtZNOSaF1vWpibcYCCf0qjVX6TNHvjzpJ9k3B6sJBzvr7CIl9kdZ2SUWuRy5qeZKNEk28+ezJEX1ZqoHx3q5P5V4C5myVtonObWRdVuoZyZK6CkXBypHh4slBoVZuNZI64dG6LspahXGCyWFShQ0afd3SllZpla3bBYl5lwIrMjE1wNjx1eZ22fY2fdmbBcnhUfmRyfjx3QVVUUb11o85pLv+9jl+SZ5SooUSAmTxakLknglWgYXaznS8tcjluZpV6lk2WwnctKnYmf0o/soqTU2Z20izM6naPZlyqhEm6VLCjggFXl4F6aZ5sj690U6mHy612ZKF9ooige5BiueNmkHd3i27As7tSLYjCh8WRWHZPV4LCa4undqY2rWCoX0x5xpahY3twgEumm3ltQV18fXhnb3xfbYmRfICYWGlzMZ9glpG3ZHNnp3OfWXqvUW9AbIy9hmeTn3WlbYuNeZuVh4uLbJCBfkVgZW+Til1dsVVXhZiBfHqWhWpsqY28no4/t2PJesV1wpZVpktVkJC/npxdsX5bgXusY1q9kVqGb1WHmK9UW0GmZY54PG94ZQGUtZJuSlqKhJmajYuDgqB8j5dxqM59cnajno2Pea2Ivl5tpo8fqpaKZVJbcG91y6dqhnlykPB4ytt/ZGyIjYlsPD+jd0nBpjGHFS7Jab+ReCm2hLdQMJbygqQnnmpb2KGleJekaVhWqVmtjpZ+W5qUo6hqgba8bKmTZ65ejrcimK89cTeb23ydS6uknX55X1ejgHhZf5KWYWWLfJ+ReSSfprTHcP3CoV0qP3YQaIdyWbP/lsNWbJN8uGNtdXqZgGNhYqGQzYZXLIpfyZFv0zPX4TC/XWuWdViQ6UtTmVO/sivL3Ep3im/Fa7BOfn6RO6OGgAFBb6lmW048i2x/nnCXWIptiZFrc4d8XYyroJNxZLKs4HJla46Poo25XVQ7eJ7EokpTJaV3ZrsNpnRxZHqhgMOhwIDKMWV0uXhaqjNYb39Lq3yCd4HCtTuscLSHmG5deJN3cnCW/6uZfIaImX0xslCXjKZXVptbfIfMn3mmVmGXi5tCeFmOoLdmomtbxXiahoRmkHKtooR6nFK8kliUb2N7OqKBPc2qmaN0SpOGnZdLfrE+kseUhsSeaKy1lXCGnkOPamSG0XBkMDx7gjOjQnB+jsB90OTDT0tX+3uroqblW6aOglvZQJPHMhids5+3mURiy3emfHInudBRfZ/bWJKyVSqLLZt/pHJGhTswXdKZwlNihNn/zDVqZ2suk1lhfIRgkZdse4Nknx+bu7CZHD8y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UGmrS6WEQol7PatKoZCfQoZ8WkiVIl83N3dEprmpjIe3QnvEdoeDVv+lj8nPc7e6pF6AXOOcIGCHon/NqWtHfKdQc1ZPVp+8iJZAWrBnzbW3lhWGTWdxpbF9Zn/WoKaZj1+dkGaIX6+x56RBmcV0dKtRj7CjdYyJi2SQwG1aaC5So5qhsJWkV2qlxn5PaJtJpXJ6kjl9qM11nl5zedZZY5aIhZGWkHSCa4eGU4tuoZKZeJ2VQ5GUcYHCaIx7iX9krnSOqZtSabxmZ6BSmlKfokhLQmlThalsZYvTw3JrkIVrilZrd31skFWKWlpum2q4d5R6mIRcgoOBAbWAlWmJQKE9XHyrYH9hjrt1YGEcoox9RnJDV4Kdk5ucqpEuY2h+FINgqZ2/lmzFfcp7l40B3IVZmkWGmnpgY5KglnxDMKGwOpBqxzqLtWuchm+ol1luipwgR4Gmc26cl4BemdGSZifOh19HcqRyjWWcc8eWqWt2ZHJllJu4iIJFtWSYmiaJnl9cjHiDjqpOsHeSmWl/bImijXmCUVqsUI5xkKCajoxrd3HlnU2ceYp7fYqLhnqcmXKLipKLgnNyeGGTa01+XLmWY5FAlleHeFh7TYyFmnuFVVSFS3ygfIWXfbd7f3iPg4BgcoSzdXCXhHNYXY6Npm9/fI14ZUFVcX+RfnOB/32TsZZzWp+vloV+gcGWf7BabkpcVaOMe62Qp5hrhjoamTuzdcMwj78mgL1/xeCDYWudSWtHP/9VaYl0iDJRaKPXtG1CuX1BgK+3oatZyaShYDaMkoaoenGgj6WEhsevZGpnhktshtqEzZauXUqLXOzNPE93e9tnoeRgrZSPg1CqYCW2bLKg2th5tXl2q5lswqWVkY88Vk3FjWh8wnZdt1vMUXRoVHmU/4KWc7Nvh0vBXYirNINlqMM6eCEbL4ZEbKGhfCuNrqB4hYGcwiSQu4BlIWc1X7iyZzjEw12P9IZIV1+KY2dTcHNffmVOaIBnqZ5YeU6qQJ2jLaZPLmtTl0GGO15q5rSjlEdsSYdoVZDLpXqaJVpWeoB5TLebWXuYaHZ9u3Xwk1eQDLhiV1rgIjNicneBfmVRUHj6wzuXlnN2k66Sat3GX6KVuji/GJXMiXKAo4FVTIGUQkJ2xpCDT7aMmXdxcK/WvEB/5Zw1jC9bq4yxv9JeUn1Lg0d4/4tTxmFPhXi5ekqDDVN9cZyOPcpotJErYGKVqpCEoWSgrItphVS2or6laZJnkWurvqunmJ13hcl3Pn50UrR/cKCJeWxs1G9+kHyZYeSVh2FPn6+cYY1eb4VjmXRQf2w6kniDM5dfe21NiZZsdVeNO2FwdXGAnX+GiGyOTwGUjHe3cpHPgmCQicNBZ3h/C16MR499ajtdT32beVlkiYBXzGVxcbuKTa1URWhbYsRWnDyePEhjhoqJbVGFdZqkcZCafp7DWYABqXZfkM9ELphufsOfX0Gi5YiKSLJ/qV2XhMklbZqQkrd+omPweMB/I42K0auio4ODrFJrn5ipsWSVpWSQnFJ8Pz7PFC4+T6nQp5NqalyCIJbNQZxvbLpkoHVMe2utWIdwdY+ikmuPcp2Ru0qsilebT4qqoYuke7F6fFmWfGh9Mbp2aYSubj+PNFt4PJeYqmMoj2BqfHlwhHaWeW3TeU1za3ZxZHd3To2FuFcrgsSfr2R0oYaRZIWEsntmjK89kkKPu4j/eGinbk7YqUx/b9Kfl64BbsBNQyiKvBFdh66PkYiXa75qYP54obCqlMiWzb1yPqi0lbR0sKJwQJGRjlVyzkaKtHZlY9lrhqtUt5iaim2nc0FssjZxmqtKadZbcNlfY0C2qZlvkGyxVlGfvJ97cqWD4pgYcXiZY6qLaKXsoiNgomZi2p5Zik+ahNKbwNegNpDCa6dId0xlIm2EJ4hYOc18Op68ul64z1w4iVPDNleTWBXBZXO7YV1PT5RoW2FBiaxsbIbVambHY691X4lA2z6zgJp7cIrR+9U6xWWSU2tD3nVi0XNRfocVlpagUPIi/5dxdpBZdcNn5lyin1eMVzujmWfVpD1j0X6USHDaPY94RyR6sSxyvGBJc6uHNX1ukEqSd6iRhlhtlGDwko+6Z3h8eoC3cZ6QiVCkZUdeWvyAVsGNgoGsTEOepO2p0I8BcUJJRsg3lU+RdDOptzyct3aHrX2gfneqTI1wwqCcvG5TmMtuS5C9plfUqaGEwBqCjiGsm5xVZJyZaHqJl6+Xh2tVN5+MX1Wxzoe0yZkve3hzlriZU4CsjpF1lJV6ZGGPg8t2gqpYlLszQ8SLjQF6iFlnfHJuKMq/hXmLjZJZc0hkSztlmp5ccHB8aU52Z3SMdFlzXX+Am41cnY5tf0xqiYafn8M5q617c4aNa29dcXrhaJ+GjliJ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zLJ3mLVOh6mXgl9llaElnnlemXTEXmp3aXV1xySTendnZawkpmswLFuLY1GgqFZqkJd4eUZEb3xSinBleKRzg561m45adsKJVImHVYCZU5KNQ0xmfFBwqG2OhnWIUq112HGBg1eYkV50RXSHq2pfiIOpZV90j8SUb2O9nZ+ju3OwwcFslnewlO5ZV41OpR3DJL+qY6epMWLHZ1r/hnEZVdHkkopORhNXN0S5lINCQMiZimWTNb05XG+8K2SJvEKIZ81oVUqPmKe0XoadoIOgw4JJhYuHbq63i2aPg6m9goinmK52nJlqb4Z8bLNnqoxdrp15epKzlYF2P6OXe6VohLaLdperWqZ8m2FZTZlrTEOQeYx5o6Q+q4pni/Cndm0/fomhi4eRgoZolpSzerV9kv9uf3RVjTxkhrSIgYOqhk5upWKIZ35ig7qlh1qvq2vEkWuqcEqQlneSo5KC5lxvZGYj6oJ/cIJlOVCZW495TntYmKNsJIJdyGI3kkxqjK6Pfq2Y7qIdipxXRQsjwH19X5NYRH3RU7C2wzXbr5N0q2G/rcknFp5qT4TsF6BAkkd3iohs5H2NOlwsrY8wXl11aJCojpJ/Ym+QXmZSYMel1rSFf6pMnqKs/514boJjiaWom3pqIqi+YiS5W3B5uv+Kn9GMe5p9qK6q032MZ36tiLCqsE+zqoq+Z1aOY2apdVrAa1BhvMdUk4mnR9SYmFZtSW2+vnVjbHeexoeAkXDZc5CudXx/fldvjmmTZI+ae6RJptZXxnNksrDPbnB9S2hdfmiORU+yjoXFlJSTVWVkOKL6IdF5i2ZVMZhdoIxr/3uL4K9WNLqElKprdl7Kk3aZgNBzemuEdt6Cj9FEiXGAU2tjZnJsw4iDq3qTea29raBgf7CLfpuSIIlmgUA9hNKAv6SGk31elHBSn5Ndd3tdhD+CsKuysJPBgXpbj423P3qThD6PZ4HNY812i7Fle6Pre65bllFxOkg2oQ4Wpn6UlYyRf2urcm+vw6NprkZYikCfmXPcrGSHtXMBgno7pStku5WNL4OWcdPVnHl3srOYZGRrnVBdLWMhRDSnoINNu31igoVsKYSqTRWOq1JJmLlOaJ2G6NBiJmyWqUVRj5SEgaa5dq1we2Ygz8y35l2Ln4AXh4+XZpZwkGY+ectEc5ejZcezhKpFn/9dtHdYK85tpXu0UtqFnXmkH4SXl8VZdIGvWZQRo4ENy5t2BFuQg1+JlstRT1F+VlxemIRmUGFtcX6WsII3mpKtfFFju3OaqYZbfa+Oeaxh2W28hk0hZXrZj2Baj1xzizLahZtaVWxNYZOpRHTUtP9cV46YdaJFYoenzT5gq05sCJxgW5tvj4ecmZVwLmREjeSJb2mHWWmshuJeeWYqmoZ/iux3KZarUKhEcI+nS4ZqcIuYZaY3i3Erb3qSlaRxYG2VrnBzhztplpp/o1iHSVi1cVdqUDuocRqCkGcmeap8dHaPuXGGrHhabrSG4qGxcpgBcE5p7Wymiqt3PKJLaFignrGcxl+neKZfypsbZp9fYJJ1gZIBloo7pVmRg1ivbVi8jWBklV5qba2ujrGDcCU9ZZ3Et66RqH+jW593aGd3JjKPsX1gmF5mQGtzUt57h5jMa2uDNI9LjbB2iJ4oWnSZx3Z/dVp5kIovU3dmsnh+pIlxoJuUSo7fdFEyjV+fX1tpU68kYD45epM9q3eRo31ZY0yTzHqGXZ0dV4ubiRWOnGlum2lMmI9i/5diQJGo11qTZ0yPanlseRRUd3OlnI+8pYhegkiPbn2+lF2nXXOWXwU8sGF3bnZ8VltjaZo9Znt8TICCs56CgW5tT8GWSZlVbqp2r4CZfHiQZXV2rIWtZ8uSRoykZ3xyjLxSt6pjkX11qHSGGJmjd5Wue4JsvqSYaXx6m9KOY51pruSPTLJPSY1xVZ1qfopdd3CJOGxrj22RiodtcImGaWnEsb+GUItqhVlkkkxvgXGnqrGjVXqSl5enlaIBs5Keq5pSpD1xfH8okm5nvot+XWJ5qnB7iouNkkVcrT12cqg//3R/Tnd4hFBaq4tGdlaDhZuEnFOwXku0ZEySr6Fobl6sU312dBkkYFKlka8zjV+eQb1npVk9oJy3fWx4ioRXTWmMdnhvT7iknj9ngZ5zv5eBkN9FjZKKvjqWno5ZZnN8OqBIn3tEgbiUjJSqZH+BWn1TdoOyh4xyrqF0lmJXY5yUlnZ3nIVK2YeBakJxV4ZljaOVmwGErESVt384TV1zkGJzZYnKkZmJeE2FZX1+wJFoYqOvm5x/gYXAfoSKXjmahVKiammGb1xmqXhwrpp1lW10RXRmnclIaDuKqLtPdqlPupmAYsSB/YiMTf+YoZmBYyN0d6K7dlx1dLFsTXVbpG+bmV9XwHGcbEBncnIuOYqCa2KIV3hKkUeOd1lGmO+Lg6mHS02JapeWlEFvkXlqUa6RjGY9hWS0cXeljBxBdZ2QPo1qdnNQm4qSe1eDK3qodcVEeLlulFRvYaGYiJlefI5C2MTR3nUsX3ZsoMTJMm+oky2hb2emfl54x4Z31FWPcIp4pqlRX6lpjgEJglJ3r32mmNPZg9aeDHJ44JielU2fl5x6aXI0g2Osfsh83nSBWlBTe265S1YIej+Xj9NTa1e8L7ajqlx1sXUo3JZ/uDt1e+osdFJMdkifBaR9S6l3jnWfc3ienVXAhEBnR6CfbohXYZGNZZyAmlmZbq2fgZ+HV5OQhzZmmH9+o02te0ljSGx4kY5Io39tOWuEynykYFBolmGIZEBFeWiKnH14qoGAkWRxi090glK8iraQ/4VGbYh4bo9oap2OvcCDbIF4qU+4pH2grIpkPbJ3XS5wylZvZ7khTG9cP6U9Rz/boUxlT4eJoGhSRv+GskZ/tIh9uYiEPJhKZJibc5NXrZugXb5nPXZf9U14udRrfpGldU8/WpjRrZCWUnU9oyY8h4jMl2Z0a7xfJGN4Tlw+d3m5mCBmo3iXZs9+tZtHU1FDabJ21XeBXOerZtaInal3dUlmiJyuRJyCbpY5mYCKVWtzXH1cfH+T0Z2JdFhfk59nw154SIZobFR2Pml5v0eYfnB6aP+lqVEDsslvScRzQ2OTinJsT11Gtp2UxlZ7dZqZemd1cna8rS+akZGAonqFiH2LbWh8j1ufrCCAa7BtUo2Jblh3iT+jgb1ycXlpTMslyluDPm6rnaW9jE1jmpaQfql3c5u/U5UodaBzcGGwj45stHui14mRiYFFbWZynKeLr26xOmh9hJSDg73SBSKCVlmKObSQdKu6UaiGh4+PYWV3Sn2WSmQ/dpxSarGYZlEPcwF+hLOHop+QoYedeceMvGNQxJpaJDxlhF2/nYlqgJyJbD2rmNZqnZhtbXFKmNB+747QgVxsm1R0cMoug4C+qK2tko2TP5qgVdB1h3sjQWh5W7ejhY1WkjqLW3MPU7dXfX1LeyhmeeMURDWU2T9yj4l8d1GBIlJWdR81rYhWTqJCATzAtnDUfG+SjYenXFPFvbjAonDTes5oSaysblc2aZSTdHEth3iCq6hZf5Wixrnipradu6VTaqyZpKWPlVyTb6xSzYfM5LtsyZakuFJVfDpddFuGX17BVJmAd0ixnEOoWmVxmYInOWtRYE1fKIluh26LeJGNTVmDv2pewoB7apmQXHK3iLOaVW+h03UhSpVOu3qZn6qstJhDqP9sfol4fYuDgnlQgpONjXePemVneImPdXlcr3B5d1Nzc2hphXxrZXZxX7pkjYSKZ49tmJiHcLF6fXWHWByGZmeQmYwBb3d8pnxCZFKXg3WaX42LWZNZZmdkmnZncn15hrmDkYlwx2LDqnd2iHGJbW2HgoJ2n4Vsc2h5aYWEbZBweKCFlH1Unzl1e4FLanBRLMN2dWtwZcSBY4Clc2a6c1BzoI9uK3iCwYOKjaK9nYo9ZoyXuIWmDD6FY3BClJROiMmxn5B5f2lkj5tsjGN5vJhfgl93vIdEnFSt5z9VcCqqAX5/qnJ4fl7rq4ajd2R0eX42luSIc6GIQZaifDuSf3t/WnlkaoSSLXunZmyjRv91Rp+QrnWsVZWRok6crWRQtsivfqFhbrE8l20nrYNWmGlnhXpud4IhNCihJLCLX6qMtEwub4F5cYWXcHDak218XoVRlYuyfa8x0b+5vZNre4FG4GOJf2i9hl0xqpfd4Y6cjjplPkZtWnWEkS11f2ksiKWmnYqgdMaZbK1API59mKF2w5Vpqz15XpF/S72nsP+Jh1OuxqeBXWWzValfk0s3h5JjtleEXLWhqJFDrqN+lWKuvoqLqlY6oUOHcpl1ki57eX6fboBlLFuEkGpkbldrkSBqZpVae4l0RU1zYlCOsW9zxG9+jiBj55enemuOk5w2K4OujG65Xp1uYV9eUpNtj7N3NWhvHDqOsONuZzy/lKPsN6SHnKKEio3yO3S/XlvB/0FDeINKG7oZ1FJnunG0TFJGhpZkkCRKwKpbzmy+uPsYbnaEUqWsWoF0mYxUw01uNWh9rzpQT5xzbD6Zo03NrHcvd3l/aJRdw41oYXywYWWAkHHG13tAmYt4YoS0fyucdV2QazCnmyGqjDF9o4xiTbxydZNZaX+o4nsJMhyrCI5hwfDDf1VfTYPISLhdeVqLi5Fo3EA/22yQvoa0MKqD7yEUnq9buEhc4W5KY2cBkWc4q71kzbmrX2s8OXs/8EF6f7tZfKFxXjmDgCLmMvgxWXRPbY2IlaFtoo6IKnXKi3NhgkSAf3CWH1YvvYJQbDmRdIzDiXxZXEvNmmGyo2G/dnWaerF6Zoj/j1ybPV+WarOGhXCdd3ONfJuEjD6Dj46qPHmNUaWhvZRWa1R9ZWSNmFtupkVpb5pqbp+GoYd8v1F0b2ZphJF7cpBipmpjk3+ConBqcK5Los+kLFCDrs+7d1SVmltiiGetc1B/b5iwboefJruQZQ3UUKSEl5aVaKtBlKNmlKOVYW21WBSedmZwlYQ8o7eKeaGdyKKtiZ4oZlQneYatwFxb/2eHZ2SftC+DDIWWXFNXil95wOCMJkXCn7ldpUfUmFSZV43tYZ90NGaeVnIqpn7NgIaAlqDaimtlsJ8ggJSpj9FojfBhV+Wxk1+xsW9ifF6Fkrptb16KqWnFx3LaaVxol96FlmtrW0Zl/5NYr33OPpCUZILOGaFwXCWDxWqI0J5FlwGmuYWTUpchyIZ8pbeEhMqdKauYcsh1aRym8mqId1WCWjBsWmeOmluX7pUdqJ5Ce4ObTbGhnoTKgoNloKpcgZuHX42fYHiNoHZggKQBmXyto5+yjH6eq2xKf1qQjWOxdmNWvZ2egYCJfzunhHSdjUxla4KshbJ9mYwylJpnb4aZoGQ+wSVLfG6comuKiV5To72FkJethImYccqGul14gYHJoJCbz1WirXaEH35ihlpMcZRacYWFc4qImIRdfKOIul6gUOHUSVmBqJa+brRxlianh0RmrpNp0ZxrxHmczIqDo098fHd9gINidEubnWtgnIQXhINmoXABT3DaQmdIc4lNiou3r2uJkkWIoTinXlqYtJBjvI9eQnuma2hrX1eKdWJzhZmvmU6wxKloq5jFmHp/hX2BbXl9N3d9jj10b1htnz19XV4/dJSge31nf9l9sKtop5l4f4hsh2x6uauPYDyBZjykkaWsTpKNi3S1h0M4K1toYXZ2XpBljf9mJqdkWV5xsK9TdJ2EZj1rkbRuOzxCg3xjSm/KPqCGTSSLm0ZfaEtMTLpGcWeMlWNJu61STGCMVi0JQUdcOomogKyrksmYDl24uCt12jR5GVpNYhKpglzPgHmp4LlGSLamUqyBeGxIOIONi26Qkmqej0DPtdHFoK6A5j1hAYZme6ixkmqWqW1xvqN7WD6Jsn94yzd+j52NOE6gw9Wy1A1xoIKBhJaolqiRpXKbly1ykE4SZ5supYiZUbu+dFNtmW1Nh3qXt2qQtD6qOXRlrSEhTWunm6VCxo7tiGIODbyNfFmCjXLyRF5UpVFv0leB7JKKLkVKZH6zd25fRFp1u2WSlTWq2XuErgFrBZlqdX1xPoe8lJurt1GFnKWjna5STFqPg6GjWYNYmqWOW5qMjUJzL2x4T4xhtYKFioa9ioVYo4RheX5oe5iXund5fpFuqyCTo453h5BkeC6QT6y2uZe/kn5QVHDEurefMlSakyhVl/88xkXjlWS5urOWkXPg3jpURkrQfVqxQzpCd6dMZpKXcW6fM41IYMdlbiWYhV0uW3LVSZGK+HuIoJy+fsK3hYY6WUijN01ceKmLtJV6NWhYnWUZWmd+rK9br891Zq6iMXgtuMeDAW+awLeCE55yiMaDn5K0oYKdRn69u52z13lZzqcwW4DLhjCjlG2JcYeDXCmXJWWZZ+GNXOtxuGOT1aGWpnu3irGkVlSgX2GLrYR5bt5rbl9Tf6JQfGJWRJGS/ZSgYZpvW2VXhk/HU3WPfZOmpbKQaKU+eLh3WGpIiJtldVpMQUFdyH6ndoY8fciZpFFFh0SteJMni+CgeH55ns7DoZlcd45ugV1rWl6KUXB3p4W+o1l7jjS0hIllRV9wgVJcY4j/g2+VX2h1d4CFn3dmgVBjf0aWc36GZzWhYKNif3B3hMKhzuhbgE+nTVdYhbU2uo2wXlhckKBRwalmblruxl/EWJInjEFkgF+V229/n6h2XRu98Y1ukFfSuHGDhJQiiXOJO3GctsVyc8Rwd/MtN6tavqqgeGzCk05NlSebN//OsWSRMJRXu2C3pk6Au8x+Za6DbG5OhWGQZUzMkax5VLldi6k7cYp6Y3hbplBnYazNn7iYj2eWbVyYTIaSh3qPenGOarGC/5VwoZeHemF/h3d0omZLpW6Lk4Ovm1Kyp+TBurB7ho9edbZjzbGwPKrciXOKS3dMRtF7k5NxWNOUeEBfJodpdVpUbmxTrMA9S53Qs2WpjZN4cUJmgiNhenBRLbt0QYFYS4igu8eOcGFwZk2egk9YpD3MlD1Xko/IXJFwjfiCl9H/oGV7PmU6caM8aKJQnKrLsmqNnE8RUZxyYMduhnWVxklwtIaWbDNF0owJZpS1l4qTL61KlnN7nlGkWJW0rn40clZJh1Tqf2WiacCEWWkVk4hLXWtcj3WSfKJ2dLetgY2rnW2lV4OFwHiebGlYe6uG03XLqcVzrJ5jaYV1RIFklIlifnhzoY+dl423cHigj3SOdHhtUmqf/1eCba5VqZdkjYBhYp+VhYC7cmawd26obnFXQac4wXtsZpFEkW+ihEqGjoNycH5jb11TtdhnpEGGfYtMv3J9uZZoYQyEOmRysICpqqKvmFmYAbhwL8SLamJ/YJtZU31noKVQVHFUgcpWXHSEkxJ7fOeFVY5/w2FCJ3OWldqqlnZ3liegnoZKfdlLvYK5NFqtsGOzRJ1UaJpwcK2xkjBWamaVNaRpamSExHJmaImmkWxGqIVRLV+NiqNOG100aJFSnbOfqGqCaJxgdVZxYHTQmdmPnY9q/21xhJubm5G7Q6irtrOUjr5co3dDo4GIN2+WzXWDpKhmgnW9j12ggLKAlZWmhpaJMI6rgoaBnIXNOaeSeTuMfWpoen1/uW6Qhpt0WGpnaWpgi1RQb2SfpZp7wSaFgWGSalCAZU1WjLWYjYqcQahiSk67SGsr03OxKYCTomPCimoZQ0uhVXlbktJNZsAmfS1BvlNLUTXCa+5cm3FtYGZBmIibZElhsHmNInNPsUywcISPbDzRpZteVltKdI0vo0E2w3lRgoFPrKM+MtykhYrEUoCrkWtHPOJidFRpk6j/Zop4a8FAeziduq9jv6Fph4jQoaJhg4pkcoGYnJdbY5FniQF/iHyAcGmhgmiCk1mTmYOrTWFffJ2YWuV3U8xicOCPdrTQh3uJcy5dZk+MYlyOVG9gmYWfdJh3coqwR0WlX5R6m12yetO0gnWjhJFghJ+jbKqAbpxSnEZs1IBXhyxCZWOkIJZdOni1nTGehmZhQXtchHDAMhFRs3q7qcqmle5tsbTXQlVfUKhmQDX/tHiZTjixn3a3fZ6OXJ+wp2vDkKlReCQ7nUCpc6m/T4NLRoFP2l1/vpFsasyYjLCiQiIyj1xcVBasG5pVRYNOORwsUstTm9OEq1ptx1zKc4tfd0bomlxAVIcanH6OF3OPYoVenDNoorjRjQFqtrpCcL4rvbwdSky9MYLTTq6th9QYc3oiT6dHmE6cTYRgmLRQwEguVYuVRaB6wnV6WX1Hlje4Zn+2d3GedouEh1don5WvrGWXimxIXErBSN62wqrpfVFrf24xtGuY0ZFZJ3UoucpjWzTCMXF6bfO/VTxRiEdTbZVgfj6MQ2WIi4i/To2Fc1+trZLbmqaEcnx9r3eAZKSNiKKYenOWf3Oua7KrWoydgGaqaLlihlV9a4Jgdn5wzaVikISYbm6bn5Cjunlc1ydgcxx5oW5AabB/Z2ZGAZZwen92e0Z6qKh1rnmbKJFQWH2RcILEeVLTX09RREFxgHWNo71pYq+boW6hMqJVY36fKDddZXlrPaugRblrao7Jj92EQNKSlWlhkGxuo5u6jLSpb5qvpG50i3iJc5Ba0qNbOKOCeI+JOKNlhkqGwWT/vZqNg51svLRqmahmi5e7YpdZY51Rxbywd8iIZ2+2m1V7c419fFNNXKh9P+V9ilZnp3z6idBqi6KfQ0TJzYEBpBC/kkikZDNYfXGaT3JLeE9zZbJves1Up6FziFtXXF46IoSlw7WlvLOKaaeiuH6a4HPDWF16s41zTZx4jVCLT8uFcGlxbUDeNYmIgqEKs3SW3ZXFqHh1K8p2m513dX2gjJxdPy5+tkVlf5s9n0J8gFuqgIdws3F1O5uCSUx8a3mRO3iLSXRnZbeJbJLVjYdghq2rsVFBNE1eZIVrk6lVemFzozHQk6+ShGuLhmtnoFewYFmBe5KImZmbdW+mZFpfeFKGR1fDgq2vknKVbcl+X5Sah7qYi52ZobeoZ7mOtDN4gJppd8dB/3OcWmLNX5t2ZU94sZdjdqmkk5RHpaRNAX1cmlCccc5nm2Vfd2NmjIapjnRtpraJrIp3VYmG0GhwcZJ7LoWClLaeiHGar3Ktmsaje26ApnvKoqxuY1d3vYuImDmGk4iWx3uxX6+2W4BtdG0vU412aVWvc1d0g3F+j2SbiH2OXYo5fKqOd3FxgXGPd5Ru1DyVZ4OAfb6GlCx2uLhuAVqOe0N1pmp4gFuZO120YcGAr1puL7l2Z0CmfHFAFoaMP6XQPJWsa1daZGG4dENnXJCof15snpK9fVsucI5yunRdlG6JU5d+doxhf1ywnWx+Z+ZIunyefXVtb7SJS19fYXuCYn55itFsiSGLuotrak69tMR+naNVfEuQsGeClItyi6dmaXV5UslPs8F0q57Kap+DkHeK4UJ1d1l7sVtbisA+g4N8slKddZfpdIuNalWJeqZ5xnC7ncGqtoSpg3ObZJF7b40Bp6OZPZRzWLypbYE2SWuiYWM/mo6tpLi8TpJ2fHF7l1t+cFZ/wHJ6qrQvb4I7Zo96qW6EiXB6eNGnngF+qFiVhZNZY5BLkKm1eo50ibeenHJYlHComXCBnZV2ekWzWoSZiYVKlIRak66OYn1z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TIBnLHOiKYB/Yi/QCZCAvT/IKHZ4aXeJToa6qJa252qsZ3+4aKY6spGylnXhT15hmG6weG6El1yp4quMq12gFN+By4WpX6tUhJSjKKssYqeZYdyuilJEVKJ0j06KRaJpVsAlzkdkUX57ZINjx5V1ro8zkqdwlJn6pXx4t490v5igXpGCTqRrcpZuAZOUh4RuXH9t2FM4Xk+QaqWLkVhCbnF8Ux9uqpWcc6+AJRV8cpuUk6ZLZXibU4lUmE1yuWKCbHW2oIpxQYlin3XjoV8nOoZ7cjDehIjbXnZ+VoN7ZJaSn5N0s2KGVl+7Xn1SaoT/a3VDcoBrnF9LcUpIaJ5iXoSAOpSqY1SPWqp4Y6iEinpReY9pcLqYZZRYlIyoUdp2iJizi8Vvi3FCc317hbSvNS1h/3Q/XWWPUpFyXLxgbDlhlahlV3KUfX16o5RYeZ6LgJOGmIqZo2SKinhXn1S0sKGFe6IWZHaQe3NtfmhqbpiHQFWIhIZpYZWdV3GghHKnbIeEoH9ofzGTb0WJIoZ9dLiAH5C2kU+EbYWReZ1lc5W9sJK7uzdTX4KFh2h2r1RgVZeVaW57vG9+j6F7MjwuVHBlf4lalohMsLt0qbG1ioyBaYyPZ51jrpVlq8tw24B7dbiSlQGOg0CtKoJzjwm16MxWtXlwXoeZSMZUORZhrWeIe8ivwFRFVoRXaHZFm3T/slJzYZh5iIemJIpckrStcpWdglaFaqRumnVLm1QcZIuFVIodYVzad3tvWH5+Z6xdzYq5XJx8V/Wjk8V6gXJvQZ89jXWPgJBIjpCWOauShrxyrlp7eqeBWXuitpFcotSAKcGSikevp312aJMgirRiVZN2l5B7f1WcRI2Vg23/SKdTwmRfl8CivrNrYdeHTWrb0NSUo0JLcnm7hXptXYaJYcIgklsvdHGvViKzmHzKwHGBU7puqTGzVmidd1+UP2RceJl3UHBwRVJQV1Zxd1Oyp36oZ2P/3nF1Eou6lLO5Rn2zWLeXmq9glp2RfGpWgYJJVWTcWYkuC5dtanlpa1CZ7H6iyKpiocxCR2nPOYOXPIV6oG+3QI6gpWoum5duNbTTiEZ+SG7BdIyjcqx2lYx1Q4tpjV+moFe2Soxqgc2AeAHPk0+wuD6VkLqVlIkxUHdpcW11KoKtnHuZe3aGpT9v0LexgXxuoI6YmN6gSWKHVHJGmcFgdl5YPYSvh30irrV3duJ3iD61ds5B3bFimXp2dE1brnyKYGB3bHCJTEReZamGb199comcx4ezarphYj6CMY6lSJZLIJWNU3ucDm66MrJgn9WSsnOLd1+8bjpnnKaxy2lOs6UGgHllrJ7uWmBslYxrQGxeWddCWpGBnKd/K15fMZWAVopc74XUg56UTHTBe3NNzk6ARmmgjv+RM2lPOHJPiUaCYqzMVa3sPleDSIGnRkmGSVBhjEebbcqOhlihZnsiX37/TKO/JWZqsWmIZZyK2m9biZaTzZDOfH8vYGVtjTtcnFmfsHCahrh6xMKnkWyNe6C9ZWGub3xCQqtPX5J1clI4kMu4VGB7eoRbSLVOgK6wkbCzzG+VkFHpQ2p7tqy5rpllbiSQka+7kmWKbjutQopGRix7mmu+XnGYnJaldL00rnxxiEEMhkIwbFJ6gW0MbtYyZLimuZ6sw0GZu3l1cIpiuFWqIDa7RXuxh8tKT2p31ouYkkQ4qkuPcYwYeDZ+A3ZlqodYfqBvJLpxOW+8p/+mxKa7U7xgfXOefcqCxVqBd89rpmZJoFBOu3c3fUusRw2Q64+PbBvMx8aBdWZmh63febSzOWSaaKhKHmaxVVVXSI9yeUiiOmCkmKeEYE6QmCKgfHeFsP/alMbHlVt9kiCBaV1QpjuCsY+JY6GEVHhkf85SacGwkTosdJtPS6qGZkliL4Z6xD+Gnrh9R8JrLIWQNnhjV3NGOZg1elF8YKo8pqaIeop6a5xLin99aXOGrXx2kHVqdIsve4+DV45ilDS5S8aMdW5pi2doY4J7commbs9ysoFublx3aI6bknqNlpeNeZR+fmN8b4F6eayBTsNhkJ6FxoxjqYSIilZfXXGVp5nEh45On4NtjmalW1KDjH5Vj4Vzjf9almNkcLCOxVfMfHSpmlp5onJInIm8t2sdgYJfkHZqjo9QqbqUQoxpjaxl2m1+dptXZ6fJVdO0i6V5bVyZXndifmR7iYO9Zm5jsXdoXIKCoXisgDFMoVKIW4RZjVjKZYtsVoVPAXyOpIJdZcB0SURqYHqdiYhxqYlljo5ss4N/k2xGqlO7uTbWblVBio+Vsr8qf4QBlEY9s440vmaAekOtkWN9yGChv2yseFdSWYKIPWV3lI1nHjZcrZlianNybFWTfnF4140d0HuheZdEjnBjRWaHP0HglaOqZYKHi7hipX+uM3ieIVdwq6Dscp1CfpejTDJ3c6VppJJdlaGAhV+Kqlmwc0GnNGRglFOodaxOU8lqbiCCl2qJbFJhbD6euVhfg3U4pmhPwz9j16lklYWRcnvLR0x1WXZXQ7NxcV+SV9hV1XvoDVpxkcd/f5hOAYaSfFilRK/JG7vNoZdRQIC/W2GkTZGfdZ3JdKHKhWB7YHB+PFNYeISPj6/SUnOhda1Psn2Pe3JrTlRmnWYxbmKRoD2bMrdujXhRgXyGaJVrtdNTa3dXxlT2bo2yijygsVZTqJd0cVOGgXVGXp93KaTPkpCNjpPHd1lIj72i1mCAwHycq6cIvkt2IqGcw3R4oYZxk4B4gI+GRJWSuY1Pexd5l3QBsWAftbOamvJmn5hzmEiSqaGEiIhUDsmChZC3pbyNxTqClYXEbVp5PdFHW06CeGlpaklFech9fBxttYp1gzBufWmDkrejSneKQ6WzxYAtPpTIc5iAk41umnWvWFCIYa1GkGFkgXewLTuej2ySmnGM1GJ+kmmChoGxh/9VXGibYWa2f3atdFC9e0NXbU4+kGPIkmC3ZTucNINFhnesZ5GTxICUqZiKh11onFNjcnaCdcCsiV1OOU3QYHt3dLmuUX2PfbJvf5FdxmxZdY6Hcad8Tt2yZYGZlFljcGpthGl7draysYexuEj/LLZsVUyVb8iggHMwM6mFU0pabdChkmymTUOgVEQrcErJkaiWTlZthECiZZG7ZsCXgm+UYTd9P4Ga1iKR1Lf/S2SWiHuDdb98N3/av29rTMyYT7enxzGivdBjkZlZ0W61ZKKBSnaveWV0uKtSe3OJhFd1u1hnb+S5nuFtP2p9W2pQp4HVc6daQa1SOZxuZntyK4PCjckItXVTilNiQUM1XMK7boSbM7CPc4qKjFSff4zHUHLMeHAvvWqDan3R/56ZKZK7pbbQsVqW18qMQW+ZQrtrUqTXXhtsTqhDd2/uKVpcapaZbbeeiKbPm2hbq518PomKnCx/k76qr6WSea+1cnqAxrR3SjL2drM91MV6fSJkdnOgc30b34+/6EpNMGCJe0WvyFyBv6xrKmRXibt4jIi3i+Y6YKOuNFFyqGKhT6FkQrwttexkaFmgWZxO/X8Dl6D/RnBlolJVa0JnemmYIXeTybxYgN3crJhydYQ6lVNEu6iFfmmyQTdFiYPJW8WkdpyWdDTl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a19Q1bWVhniWY52kXTk2QIivhouAbJ/Ei32pumd1jp2HgWSHvrhrYcp1slWbYKF0psokR4yTvoNwV4J4UYqFNHy8hWGQW61sWYxMgYxxWF1OVKeDhzxTVWxhYGlfs5U4aDqAWIuda6SRImJtAaGOhpahSa6yxUKAYJ5A3SSLVXdBaY50eY5sg2iBi2i4MlGvgWyqg0Jaintia75gSUKocXl2qVfQk5JPnXOcXICouIiKo2tbAWeZbYOGo2KOZ6uTZ31srmB4SHeRj3pDYok+mph2dIelg2uhhJJnmperYJOfcludX22ZddVdPGWSXJF3bYqxrYFfbqNtiG6jdId9b2tjk4WhMIGDIXiAcZd3vXiKjZaSk5V3fzGWrkaDj16ZmnKht4ppb22cV1dpkpRbiKZ0S2mhZqF/ZYKkkGmmi6RSmm2kkJ2BoVZBp9xPs2VyVoZuS5aEaJx+YW9iW7uIjneQfc6nzYGkh56bh6qHoYNuanx7g7xpoIVwUo9li0eNU1Z9enpanpZrAb6ejWaESGdF4HiseWSXclxzhIPHtAGGYnBjdj92fkvVame7fZZ8XZ5Id9mnn6tlT0evVVdcVqCqJZmKhW22Z0ecs1KqWWuNtLTMwJ1pdFuscu1uun+QsHmUoD1kh9hzuWVRbK1jckSMm3xrbtF3lMujn2injnxinquagKCHnGKtclx/zExIaxt6SDp6Smp6U35b0mG2qtGCcX1rSoNOfl7VsKWbDIPnn7Wmbqe2V5Bf09GYxm5aq2ZV1QGHSFlU0TlIr1OnxaeiYpJrbUakdXCEoNJmbIlUT9F9lpx3l2yXVmykvKSPnpHlT5M0Z51lfHU1Zo9QWKNho8E5eccwVH/Xr5ZpZX53FUQTpWJws/Gdj8FspWbGa3h/BhRkTGSVz2SLgqeet4UKdZOEzUSzUr5XZYmUXnvDiX6ZiZGskYnYXnVeq3o2TJ5DSbpuRrGOTH5iw41kb4RywLHXi6RhdqbCrXQmfIeDQmWcgm2zdeptx4TFUP9+dZPUY2UmirJ7bTXHA1y1iW9/sYmPj0ezkjdOlmKqiUOono6Xg2emonKSd0R7a1hEhJyNZ75isnRjw7undVOfHZ/PtHjNopNWeoqwbHmF/22RcoNsaadmhb5GzotygH93dZ2kYSeZVIWEs3KZVLE+jVVmaVt5irmBPmzYYWqoZ5qOineJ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aHSJnJmukmqdTcx+fZCozquOgZ+bjUuLfVl1rXt1m3B4f253eoCMq699lH9+llSfn5Wjt42TfpmZaG5wjoxkeWeTa2pdcX+ZwXSIgXRQknqrd7G6fJRbdXFtd2p8a4xlhHyPWohxg5a3ll5mdqVudGhUAXiOwGefi5dgXadjjWOShVGGb2d7nmuaeI8peKRpiWpNgLNnkkpPZo0Ba4FVVn4tOo9bvYPPxo2VNbCrzJZWKICITmGcy4eIjnBbcHyOiIqBvZ1lmcGle6jSf49x03OPhYxxW1dieYmEZG2Iq2ycuGNOYoHIT2+DkIuLxHo1PE9/aVyxiYlUaZuofbp9OpWJnEOaoEnDcnvIOrVTcZWrm3hubHlyeTqhsXmAmI6Ka6hgdkmurpR8SG5Mtlwka21wTYZjfGpvmnpuQ7WdiomLj1xyqrm0psZp9IO7bXNjnpGnXpd7b2xvlclyjEBwdGebUo58cU2Ddn+Cc1hjg6x0eXfSnGgtbL+uAZOQbO2Dkndxj5moY4KNhoyHfpONa2NChoB8XWGkmY+NU5mnZJebt4uGUmKOcb+Zof9/Yppda4FsRoeadZOjo2KCU3luzGN3JHN9Y3tmZISZbL6VgTiHWo5YWZZpnDhwfaKBrTltd3N2hVhCodSVqHJ2aYxuaIN2aWx+iYxeazaRiJVVY25hhaGZdJ5xmIhpj3iBmrZNaIymEH+oVahqaKt5aYRJhlVkzGN8eXTt2lRlgKXKXEWWnJ9kzIeeXJdod42uuR1Tf5xWY4RqSKaPY5+Uq5CVpn/Wp315XHvAKq4tlzZGk4KgtElBj5t7sXawbn53yn5vj162U3Vpro7wSI2WTjDRoF+L/6BwS3CNn1eaSXxHrLKLjUCbhWV3RC3Atc53WFCgxtJ/maXPVZBQN6xYKF25Z3nMfoHYRZFpdatUd7oTVL6aUn1kqbxns42Yo6U5pLppHIkBRzjJWlVix9J9gMdYt5GPT3eBmYtenoZjVk/kjl2ryOSYepalhpaXWZPBmaW3X6eZlHawRanKs156cbB7kY2tZnO6g7pweI22hHihdHS3eLJ9KlZnZmWocKhKWHmLlcNkm2ClhZBqUoBqljSlmJeeaP+UvbiCvYmgmV1BwRRwRKV9hn+uWKWEd4ZhnEGDjoGHgotokpR4V6l9iHdlZSebUat0UWszu7GFfG97Y4BFVYGFm6h/gpt1kq5pcIliRXGK3WORvUiqly3CnWCmrriWsYykaEWCe5Kb4ZGnh6t6qYZpn42bVo+jftObnXajskR7TKiGWW1xjIKdhVGWbWaQMMdrKoC2iLSIAUxVjVOencrXtG4ws1k53JJ/pEySb6NEUkvBmHPDcGWUnHqkoFytljxcto6VpoB5PaKvOJpQiliQgEqz2b+dR9KEbL6phF2PnqV9MFiUjF19LWaloFfW337/k3HlC6dfb0Ksb5PRk29/fn1Yb67mg6+9oCrfymhVtaJcW2mGnD5ig196c1/Qaciulp/Ll2ZStE+ahHF9l2BTlSnPpWiZoFLDigOghk11VbqLXyq5QaGCdZGUapBpmJOZqYlnmpF0knqXoLV9cGBkS3aIcISBjXO5kYtqQXlJYKaSwoSSknZBbVuJfbF2hVVvuVGIZ6qYsr9aZpuqo8Z3plaaQzedR4+m/55ycKp+o5l2j0yWinGkWHtQdoN/lbQlvI+orY93So19bJtNTuBdsntag4lcf3vZcdmFk67/fGhysoKDtnUlZ4C3dZneb2/FiaUnp2iX88uXYIrzj2CscD2hm7qVvM/ZrHxwnicuesN6M6bPu6OHlm5gY5okYZtZapiSM2Bz33O4d+i/XYu0hEnRXzaZklSJI7teM2WuQkhxbEe8aIywrVyRRluLMKlRkWBNccJ/2H1toFyDVqfjfoyfQoexw3OChmOXeMZ4W3qZq4Vce2Z7erJ+nJ1v5lyQb4xsmXiQpKN3eIB1blWhhU6DeFmIcZS6q5F7kWx9k+6EbEv0hFOofpyNfMl1eXebcWNheHJOhmPdZ5zVll55bGRI/544YpaJeq+sU5VylZRgnEtlbmheOlxLUkOUcnWfqn+w9Zd3UcGRf8JnxbVVW3ZVC6k2h1SLqJGGQJdkhM2OUX57U5+7dlRtxCqwWkOQeZt/cxV7TTFhsF51rm+fanqcXpPdLNW2qknbtMd9QIdbmZVdo3c6ep+SpEY4RbBtb5aZjIlTAWY7bOqshq1va3Ugxl6Mj26hQ7kGoZqTgqFciJpbe7DvbaaljIDJg7lumnOYjWOJaXScroZsWZqVg6qJc5C0dnKQdBw1bGbHa6FUolZqX7xHn25Efbx7lWU6T3ay5o9Uut0ryzpKW3u0VoaDYYJwkZ8xeLVhlNCzp5N0ni2ja5mYh6nPelBm55+wWiA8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WHOsXeU0hTVvmFqLYLw4SZBpVnw1dCWbbH/KieFQkrM7fGmTcGaRI4qgval8pqxu1Q9tXPxvTNGvUa1SeH6mLnQe2Y9YcnRtlSpjimR/wpI5gtJeUXhKopmkiGCvYoh5hXBdlof/pZp0sYhMZJo+mJCtalpan8ddl1V3aZuSnVyFuHqsK2OZn0pXW513lt9oi2Wd1IR2UUyQv5LOvqicQ/9/fEhadaJngH6q/YGdkTy9mGt6gjLBQr1hNHmcllVXjLhVjp9oorN8TI6QSp99k3d4d3zMQEt5V45xXoiIL2KwvE2SsHSgTIbEfZuLVo2pxHVOZrtFZNN90zdgeGOJdjOElWtELEIuklu5kmJwbbmZpGjuTo1Uo7bJfJFebG68k3lqinR0iV6AMV1KcmyeZ1h6b7F9hJuSWGhfpZJdq2RndFeLbpmDsmP/meGNuHOwTEG9pKSPgXCnV3JDh5njXjusVWh/Y2B2Y2WUv3uMkXtZikp4i5M4PHmRgLmTSp5/jEBXOVIueIKerHWbTqZjlXOCV1FZoWlanaP3jpCKFq5nphCDWXdHvGqPdYhxkHV+X391rfCAlFVxZ4RmZGekuFh9oY6kb1RBSDxxrIBnj4mHU19QmGSaAZiLdXNnjLS7VlXBYkFySliPlyh9gGFFoqW1jJd1daFkV0eTvrSmHx+eLxhB4XtglZWWbXSQLmkjvqmHg2xHdtT/WGZSXq5qgm1ljm2Ih6JmiYORcF46V5BplRt5WmCKlY12rsUs7s9ZtMRlshxmqGJ+l12Ki3mKdHC3ZGes1qA4nXKWIGhBdYmn8OF+QZDHyKvPuaiOzFWgpHq5pKmczJyPmcBed6FobJF5Yox7bZybc3R2uJKceqR9hVtobVoikWm0Zn9idEVqloKRXH63V5SEZIFln5VJkIpCh5tkkQFudESHV4N/X3hfsaOsXnSYqN6Ec2tfaoR3ekx2Q1BabVuYe2p4nH92eZSDaXZnXmZGYIpvuXRweGOnZEjUelldyaU+d2ecemrtjxtopmt/kpVnpYs/Y5F6jTylQFZpqW6Ve15rUmONRb5mfG5uWoR+gp4NfZRNMqqTxpWciGGdwoutdnrOlqTRmbuIk21gV3ZkmJyIqlRsobe+mW+fvpldG6SSesdtjP96g2efaEyYvYV5UZ9tcF4sbZO2gKJbc8fCr7Vb0LeNkiNzl7iOEoyTsJbJTIe2lENulZ8ygpKRkRgmh2jM2iuAa2ncv6pGDA1MZ7aNjWhtL42ahzWpOmNDP1g8kdNuw1aBMp8qI61/TIO8aob/iGsxe59PrjOTiT9RSL86T3eDOs2PQXx2j2s4fcViZmFIpajCxbUzgPSLjWuAzDabfnWRyKFpbnOYizN9Vc28izTcdHYxRKhKrH0K0Im1f5uMbGSnolx/i//ML0rCJH6EnqUruJGcobHWQpuESMd7pGGFebKvOkhadlO7xkNEcYWXm3+3blNUaDyNld49hVip9YIjnHVXhaiKJkxUt1Szh32Dactsfg7hd1+Xg3J+aiCRi6hfvoZEb31tdI50e4TAP3CEJoBenCGMamJLdoNcgj2FT7ysZm9NS8LC3Xh7U2B5f5eQp3pvwnJcSXCVYrBY3HlXT2Z8sqhxiHF3t1l4ZV4dgORVZId7u4NcXFFWkLCTTraDsMNhi2WWS2BNP6hcesxpAWW7uK9Oc2Vmn3isaIpXZWK7e9dUj8aRpJ6ikMWlfo12xqZzQZk9Y195qFFNZ4Y3WIKboIRiLkx6VcOIWZ7C/4GIbFhMoURpgOAue2Kwgo6IVC+eemZx5G6kb5hnVGWdEneya6dFcoPRYJJWbK6UcqHMa5J2r4G5lol5LW1Ylrh0oYV4JoYxh1J0oFCKk4XBlHZaak6li41mYj6Rpm9+jWyKppR6domyqY9zyJv/aGaAflXCVJ1xjnCZmoxQ5pljicCSYJSibHJ1pXaceb2nU3+AgGFMZmC1kXeVhjSoonRleWZHaaqRkqJhl6ODfqhfWpiJUnSLf5+VW0aBkJtNrnZKV31feZiDi2Kjn6Cuc4Z5g8Wizn6CP2u0sLh0faa2vK5yjoGlMFacs5KcVGBHiaiFiowBHHJJNIxWVy7bnWJPTZ94yUKqiO5oXoqqhFpcmLh2J2aWt4x8iW9rXHB8Uljec5KbkII1jk11l9l1cK6i8mqVzY2nVt6loz8xYHWhymt0an+2faqji8enqMyBm6doinJNK4ysXHlDc2VOp4Y1jnBnmsygdZlzUYENnyJjcaGRg3qipIdKdnuZgnR5jz2IST9peMWgUHCnslzNYVPR34JtrY2JvsGCLpiAkIKNkWKGZ5WSryKVc/9UYnDOKH2RkVmMlbzKdUphe312i7Cdj21hlrx2dI3FpoJ8gosCZaZ3U9VXQWNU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Pnh8sLxvhaCAt6ONlJd7mo5lEEY2M2UjKVBH66x9hEN4no2CZqGsn2VvdKBRXmxqM4w/x3gae1UgZ0x1woF9ZJ+NVJOxdzGQfabsH2xqkG4kfarHmKGDHUY9Yk6Ha1qqdbqhaVpyhZKyaZCmqXWiS390XLRlenyJp46KXYWkc3HbwH1vfsuUWiSBhlmHcrsrbN9RerB8zF5FokXAcmN2lM9BdrHMSm+blx47np0BuV+1bdbsoplkryexdb1lbE9rT+GBSFCJkFmGaXNsgqKLJG1Ml19jc2RjeofEaa2Ved6kwVyOY5ZTuHqAaW9otGz/yg+CXX9fk7eQYcaDg6eHb3BQdXQzgFptYHqMxX5IK56QcHCCqvKmQZ2TWyaUoKiAZ5JHk8JvgouQkYGbd69MhV9en35yfmePpL2VwbDUNVlocGF4h85YjsbVrGuMdJGVTZGQho1bP6Hif36OkI1+VpCRRYWPfrFpVVudQYKbgHljn11tl76Tb5KLr7ltmLZXbXnJqbB3modrjrFyUJxSZIGxloNxgka34p+KQZpk/3uTWn5JSH9tY1Fsf5AYZVKLg4Z4hW+XYy2GY2mniFu+RehRpntsNqU8jaJYdH9+kYO6jyd8RU+YcH+Bmp1aVXFnps71zJLPqJx8xo+Sjc+YKWPXkGp3p0jJqFFhpn9Tcdi6YbxigOb/kV9Mj1uhNsjGX6WAcmkeOIGQZGpBTpMXw1NZlFSkQoORl1StkVdBu8aQQ2tRslCZnoLnZ3wyh9zDXcEueUMrVYvqD4WeTpGs3F2dn9JuVIJBjjNFYVed23aHYZZti5FPe3Zim+GCjmy3gXaEapGBT1Z2P1h+1pxVd8p9RW16J4RtUYVAjnWCdDBVh3V9mFdoU52Mh4nKrdKCr2JhfYKIp8bkq5oTef+4joVAjV6Nf5Bsb2YrwcSEgE13l6t3dm5xmH2O25SGgpCoTS6csDiJp49YfGOBeoK8h2V2Pa5wfYxK5LKAeZi9hsFJSq9zgrckrEdb6tRbh2kqbXpxmiuGpJlmapyBsnOJhZSDpXGHogHRcKKbm1tXYkskKW/lV5CVuLtne9LOWKhkJF9EMzZwhQ1pVV10PZeTa9QmvpY8wd1eO7jyfKJGmYy0eHfcp5BpMEa3gOded4OKh4GiYD2xedt5mXeBeKG0Z0+ElpuQtnqFgnByvHRPjCxadXp1maWxZcD/N6GXWmdrQLJ4h59LcJNhf5m23EVcQ52ZZKG0vSiwhWOctIdbaWazcp2dZEI2PofXvTAzmkuqxMaVqdBeu67C2D+4XtGTS1RPbOBZpUA8i36ufAFveWgrY56Vdp9ShJA7f0szoG0rg7Z9c4SXmTB5prdvXnGMmiO+kjBgb5FK4np9kpazvntYiTKFVjnPfn89sXWGwrpcjbCpd4R4lY5uxGuhXKKBZ1WKw2aVj0jLjFvBPxhcmXCoZ5S8yJC6maigi6eLoWujd+CSJ0e2rEVzgGZPp3+qf75euT2VjoI/fEhUnb58a6unenqVWWF9c2JsaEKKsSyodlyMi2maUbNgZXWx6HFimKVmf3yhdDeMSXCYo7GeeBZpZJB3TizxZSOkpqyOxZVWn4WdXlZZfK6KpEjCgEkBeo9xWKyPrFOwnK2IcJpFtJHNXLZSUOxASpmPcWlhZIt6aH6Rc5VimYyHhnpqrmWGhEu1ZqdReIeDklZ0TF5ujdaiiaaOkINwQ5V1hteUhL5obJq+SYuSRnawwoRThkGChbaVXV8Zk3hQep4qRFVvbYJxxXd2c1GDbHqva2ldqYafhLxIm4KKk1KNAbVgxX9yy31hiJJpm36wbn9Jpa+VZlh0t3R9opnBWzyCf3WoASZmkVxYnE+xOInJi4WCasK6vK4R45SNS090Z7dnH5Smc1LBq7pAc5OvoZiacUxxaLKhjH9IcUc+lmxmWHRv+ztkZq5JRY5kdURZfpSp2wi+apGKv4K1zX5ZTaaMh5I5aIfRnKSel4aDV46bnppBnFhXdkz/zEqoa5Z8kH+CaaOOicuwf4J1pHhShpaLnIVrboWRd4K6mWWPmnmAl3BaqIaIop6gb3ebhWCemoCKa3Ywe2ybg3GKrDuXg4+FraPGn3uNfGmKYHGTcnWYtGFcMTSjt6Zdra2DZH1XemBrd357lZx2lZB3qoJHQXWcl1s0UFd2dIKFgrqtiWEqikZuja55iIhMcJ6VdGeAdzWGbnmJZnmlgwGSqUlQn2NdzWCbj4yEeci9eX+AXXqQZFRiniaIzljNhVKYWpjGPqe0Zpy+sMBwcWuKj3h/g5Q6O4eznoR/bFzTkoljcnubdVGMpK9rgIKIcVY1eWiJknVIj1Vlh9Gmj7l5PpyIdY+AqbaFKZdjtay+XH9UfgF+kV2SJ2hhu4Gft4LAim1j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vLixemmbl6tcxEylllBhrou3VlXcqp2RmkhzW4d9ca3PjV2CrmmAwpLYdV6zp4hyd8rUeYIGo1FyRsZbczxmlWIzWjA5uodjbXyDg61xYWByX59pO2dif4yMr1NIUYWWk3GirbqBrImZm3yIgISQPHyEWFiGdJM5d2ZPqpWJhY1ks5BgnYUBxGnBbqmOX42imEpdiH5xWkWVqJBwUHhnSnzXoFyYhG9ShHq/qGVRsl+oT3l1XqVhIciXg1mfsyWGVqF/n3KZdsgnmG5IW5xQw0tmjpU0f+NuoShXPHWxaK48npDKL19hcZtVsCmggy1rNmqVN0GJd15PTKaVU31FM5mXinSfSGGFhmJObZ5y4oevSbGRcEKTwdKAeFfjo3d5sqmyh1xeeSB1g4SEiGrCp3Jqg2xJRqFXl0mcbWq/VIH/tJVxj2SPdmABkoR1rPmbtoulUpJJgZVuY31VmG7FrH+ItaNud5WuYXLWh5y3bqegjYW2c22kkJpVOHBqs7ZDVolhyn/MhW4yzq6jq2tnbb5tV41XgRVLStpLjIKEm+FVqXOBubBYkW5ZRypqgHyknH1voHiHMXboVZx9Lndip7yMWJ5xq7UomKPGf3KQON1XkLGab4+kga+OciNis0qKbIF1uVaLSY51cXmMU6ZehItmS7+WWWREIpgrOIPnhay7vZVYhHp2Vz5cUMmvqGpzS6AddaRucJW4znR8eWWcxUE4g6iiTHw2WAG7YmaJhIqRmHOCf1daqiSfvrovptSkdXVqpq8lm2Fm5l9Qp1mVUUkFok5rU41j6qJK0FuMvE3LTIWTgYQ6VbyQQadDQ3mfsoKrdJlCdDeqd08vt8WHfVFZmKWmPaGpfWykb9aed4CO4G6qC6lhbahqpJWUUYiCAdeNvHKwvGmi7rFv9G6eUoC0s4DtM3jUUVJYp4mryz7AWH9abHmdaNKIljducY5teVp0iQFb6IHOuoxJUmXOfDqKKIxZd1ina3aLHpLEcnt0wrd2oxFQnIGfmmCOXoovuaCyfS9o+nFjZ5tzKZeUl6OCdn3Lr/mCKMh2liA/cuVGufhnhE1BQi5rjjhinXuWhihKXpGzi51QlF6LwENurY+kporcRXygOY9+/6s2ZpLWUJl2z2yfqsVLT5NppmpMOp1shWvKe29Ii3d+tbp5eLpomLG2Zjg0ZY0knKFqvGekk3mBoHVepoaclWhde3uH673fhG2eiHZTPUcjfz9IZI18bqmnfJtv2J2E3au8ebShfD50upKaiINHj4eCEi2TwLJkenVnueWOh2XLW7pTeTSuaZSuk2qge2yHQadflFKOgIvBdmd4sJtrtkyEVZ4rwzOqh41/hSqpSp2oP0WI/4uxtkIbtoRyTLF9qlOEU3TDYp1UInNeoVyZeahve7dFtbh5iIVQpbXhYi2BhZF0sEFZaJ2Oo+aTiVFZllJTd2Zhte1zn4PL2XM9XlqbSaigz3lprHWhnY6MRXxm0Uh2hXWTgJNZaKOkQEePiqiAQpxhupeWrH1yaGcjP5DfVISkeYqRWzWlmFOtW4XScsabRDheZYG0cZsubXG1bpGuoYdJG3hdqrFjabZ2m5t4bnWCZlaHtFKMdL2dTlHBck7/pTiCwX5jqj0l8miTSpdtw4P/o3iRR6y7aY5jgkPZdINaWUJKYKyYXYs9mFQgdHNZc1GQd5ZmocZMh3Wbup+tsVp9qI9lcVu8MGNUekOJprF2dYt/hox+f5SPo2o/c4WPl52etKaxZFGoSp5rqfRMoZk0hXGaomyCsIDBXnR0mV6zdyuWwoxkVICRW1+XbZB6f4mXiGug1MNJd5Rz/I5Cqn9eV25/tIB2VGF/fbP/SIyNxlFgpmqGRmx6bWRmc3+Tkah9cYXMmclheWmSn72Qt4iYXHjV3HI3Lctoqc2nf1yWfaG2YrRfgtN/pV6XY7wxRIOtWoB9hKV6mztnbmfV2Jtgd5LGhFRzXXyEymrXOCSTz215dmeQ4dOgtGWamzhXq4yaebwuq1tjjfO2lkUyE9lRMZGQJtSMaK13d1jliZdHmdB95qrAKNWEmahWmysvn2Qpvv8dXE8/MH886khJT2Jg2mltMUU2LJuCRYI+qowCmS9SnleCngeoikeZKtWQXIg+KLRNmVqSRJmdqIfLpwGaWcilcnVwLzWtoV9oaHdsgZNiqWG+zoaEN5FySnJxVl1me32gdtG0joVseJudn2g8o45htGaIbYQwUJJddUGmjaBxhlmIjEZydX5sIZh82mWyU0COd3t6p6eXjoySoWG2e6SSlbFmpZKGRXN4vK2DfneOjIdwj1t3breoU4lmb7GIUEaFkH2CWOJ1fZ2mUqa5g5SRupzDtnfCrGlKOcWAgYGpjl05k5BvtSRudIKXaXyZT5WbVYoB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NZ5Ne53Ho5CEZJmozLZSQ0gQd4N4slzGOJxLMDKfTrBS23iXfoGcCX9ora+qKHN2IDg7kYuZn297clOKV31bYYGIlGZGUaOja4J/TTu2Q4vEm1GZkKlquXm7wlVzuz2rZGOebpNnindebGeOg1ljcFdYVpj/T5V4ibKCk2W2eoh/UoOroYSDfVpoPVNETZBUgk9QdZB0SEWcdjuymnLDTjJ8m6dmqqKsiHhxSq99ljCVkndcja69f6O9pG+JfXR8Z6R/lEh2q6ttiXaokJlBh5+eZoV8fIN9irWQgoVjmW2MTpWCqIzSXcyNr6J+ToWUgFGtkkyNZIF+Y5jIoUKfp011bmCYWsR2a3U7XH2NRohnAZivWrmoniZxhmVlkaXKMnSktZJ2V3bcsEJdxl81jGmCeIK0mZCVo1C0dHuKnnSxjmOPAW2FgbPXjniSZHi+VYVHSrVdXqtdha0vV4F0XjVqylNuwrbRe3yRQLd1fLenwnafWpO5noBel2WTf+S9QzxwiLKdP2ispqmLfihSrGU2k3NbkFRWXoxTbZWRwllPbHBZj06IqGpyd1KRXpBYPOpnS+5+rIyPpKqaY45oR7ouVDlEV53ac19ohWSinNKQOEdnq5dZf1CrhXV5j2t8eX6XbY1jRmFxzJlVpCaZkIqAS5R1bVB3mj9yO4X/gomAmV6jdqOLYoh2d6hXjY9JmbR1VVK0ln9nmZidj5VbpqNlM7ORp5B9pGl4V3eOemR3WG6kemhqZol1of9+blZCdYZieMZpqKvUhb57WX+EVnF2iqKBToxjusWChJxRdIGIN5aGp5Z1oXm9WvJ3VY5/eJyZiZN0lYJ6lqR9kbGUQpBdgHyJd3qnj6s8rFJ2X2JWf2x/c4Roel9IWoOTnVyfInGki+SLnm9xlHxue8uQgNx/Z1+pq79prbLTeJ5bdIhho6iuunB2qmmiIpBUpFUmBbGqUW++T7C+d3aclZKgk4tfkLtzfm6MrWtMar5Cp6+EIAH9cZiDnZWrcYmCfKPYRUZqQYloy5ysYlOab8CTiF2BZ2iaOHd/SYcVbIh0LpeajYGIgZeAP1ZyotWWTLJWpntwZNZ6rlSBX6KrsFqVYqhyk4+ObIrcadVOhX2PaFtainqLyrqMavWsz81yW5RQwtznlpCEYLSImp9oiyZPr4ZvO13EVK+hDzLQS1PucpJvhJmVqoynhslRRkRunl6Zroi8iHPTYacRv0erdMAwg0ZLXngudzbhHlb/vcEOmJ2bvX7qnLm0V6vTW6lSdZhLOnB6fYpNopN+kXZ4RsoUTVmjs26XpNzDhWWIbnyHand/baCS5opAc66RUq9GFwGfgmg+ZnI3c5twn62GcLaumXKEQm+HUnCgljRpfZQ/G21tgcJmepyvYT+NnWJmVn+HZ3x9kKKpuWlgKXyww5tZeYB/aYuf1udDnHERWaKRaLp14Hl/riavs9H/i5dHcUKfSPttdni5e4l0jZ1xqFOvrkRAfCZmljhkY2ery9RWTU9zSXprUpqA+JGTjC5BfGKwaEJ+VKJYNKqTyjDKomZVQzX8UImSkKuOU3QObZ/+nr+JcLTIt5h4kW5XwLLZoWZxercvxIysg0ConYfqdV+TPZ1PiHh8pnDIkqmUtkpygE9NrHRhT1mGaJFguLTWepluVAGKi7FoY9abfmyTP1hXJ11OZrCDiJh405iVaZXjsUNBWXVVkmV5f5GHoKx/Z4xnc4dCDkBFklVwRDFcfb98fqmxnKC8oYJQh3qH01puWKdj311ytYemxc2EhTuLfYV+SoaGwY2PudOinlx9jGdWRGh7hniHUsBkmlVldImBn7a2dph/vpJzwUFjXoyEa0JUvpdNeoZNb5Salp5HgYCfQYesUI11QUJ1o7qihKlzhoFOpqUgUcuBU1L/em2IfFaDb0yboaVamI5thHpVXeFzhIbWPnGmwoRdqrd1xbE2yjBta71Tto5rxsvWgJalvhd7bZ57ZkO1qp6+q5BtYG58ioxgh1yOk4BoemiAfDaHRQaFVJ95bH1qhrKPfDyEf7CDgUZzTXOjcX6mmZydfE5tTGmlc3R5WUyBfqFAermVfGh4ZIxn/phvq5N2p7pxoY6SXnl/g6//p7eDkbH/mWqCzoy7MIGXrKLJuNevn4+uU2uAW5/gZTWSf4B5uH6Bd4locX+3gnuGMKGEi55lt3NkTGw3UpFqQEeAd3nZaoe3yklIfmJCloVxlqp4XU+/mL5zWo2qfMBnV5VcdnKKvWaVXj6zfauNz2F8Suio9Fd3fWx2zXRnfH3HPLVj3ayKjVCLodc7tGfWppJgwqxtoMWBPYlB3zDDhWq3y394Kl84W5pGu5TcQ3UIpKRxptxUZDIz/0owXzh00KpRqrWwxa6tQVZ6O2uNoDjjfnbSvHZqdFVf0W2JcW+vhEAicYqNsHK5iZ/jZYeWmmZObci3iHxgTFOzjYN9odiIlqItUGgsscObososLkuCgV2Tu09JVmvEW16DuzCLz7yul3FRjL/eyT5nPDi1SgFST15ZVrcmqUijqlBEiYTTYmt9VDONTVOCx55Skt5Qikl/tHVtZmNZr4NJVTtgqmG8SOcTI7Gew8pxfpHEMGezT+91mq5mTuaOSlhbn8KTaZ+JfnXhQlmbkJhZQbVsUGgna65kcEwzFKOljlareG+ek0w8yln/ZZV1aGF7SH1dS1dHuEtteF2Fa5RLNZijY6aHL01xPZlZ08pshHaGiocVZnS3SG5EZbORfWSRbSN6dHI6foR1sXuaymgsqXdpcbyfV61ybWpkxat95bGqjNG0P4atU5qThXcoeMFRj4utgE2XikJtqmSAhYeNjI2Hr8CbjkeCmIfIl/+rqK6APqdPfKWlOoBHXTWeqW6ApV5ldLVudJ11b1pmgWeZZ3WBR299km2Qto9lgXeRRJdEVHyEsEiZm1aDmXGsmpGfkpfOmJBfepjTdTJJD0GQPGOitY19sahCtJF8iKpjg01pmrSBmUyPp5C/gW29iGhiqnmDeU+scp57qkuSgrpneqdpgYhplrJzyJRemZh+u2aHfHBceNSVgVyWenWCm3tOfZLTxqyVgD+2loGTYYSmp3FezYGgcKlVWaWyg8pSfZNJs6anqpicUJiJlnl0nXxs/4SLRkbDUWKggXO9jXWQTEd0p3amtMiUcJJ1bk12L6J2ipWjfYx7m6OHSoxrpyx1bkBbSW6NjoyQaZ0pJJ2nkGtuflqciUR0GOrhinlPkAF6ocyOc6SZeNCon52IVoB6naCxJZ2Sp5pbY7VbVkObhjvaiFQ+vmW0e8mNFilESoxohpiAZpVveaiLvIyQnZGRhD6C2ayNnWtxZ36fmWWnWId7mHxqfGNyNWlhha5Zt3aVr5RrAWOLkmG0m6qS93qJkompkbHOq1l7hYSqeJyCiVRVsLsoVXO5c26nqpaHgYaFo6pp1oa0cz++tl+FdD9tZnl9d8d4pWbTk5S8L3dncWuieW+lkHV4c6GBlRVki1pplJ1xlm61ebPFbnZWE3kuxZpfeWWvon1xiVFv/LNhiZuwfaqinLoog7eVhKGYj2hzZoeboaOZZGKRg6OZqWBjrX1nKXJ9g4SBilJEXV9NUnyRtj6fMrKCPaCikJMui4mup5GTh3GSHKJwSF9raXB1/29+nEKBgqDYZpGaKaBCsUm3sayLzOhKjExDE7BH3STHwKR3xbSUcsOVmb6FPjXa05pkD3VggW6boo4BB5wmU3mqhk/G2zZQiZp3rCosNEt+VtuOyaaJKUpTaUO0iMGggIx1JKxYy3c6xMesvV5Vb2BwepS50jCzw79XwpXi0BHpamvYDW7el2CI5HBRwGRveUfgiWhxUZZLe5BslF+NaY2Zko1ykHutvGeFWIRulP+Ag4d6UHyxV6pVkHCGbWlOiq9tT41TV4+Cc6KDo5BfS6Vsm3Qvm7eCX5R1iF4oe2Rkfp/CWZJeY4yHlJB+U0W3qYJfp2O7v5t7f5QvUXe2Tr2STm6J63WomYTP5YCxnpgrVFaDd7KZR2OVvKShdlxsYcOQe1nlszVuSnsmjmdck56dxG2Kf9pOmIuRUljEcURubIMmp3R/xnx+nJWBrbG+e2LZYYBJx5GRP6t+VmdRC6RaWVVtp2KDQaOShq7NdGqEen2XYMyQy3iNMP9lqLpYlqNIh1UwV1w9ScaQrVGxeomf4mHEbTt0pM+UUnqZW3qQm7hjsa14do56ymqqW3CR1n1+tYQdZGR+KVyUWUl3XC9mfGN8y1bBsZJpTKQ/X4JNk1cwpZ8eNEpmfG5gOf9YoU2uyqumS2yZhshnVWNha5S4Z6hEc651iHaunIqcoMp8V3aAfl5Nh5eOYViigTisjpnPOorRjqpjb1B6qYgvUHmZZEpEm110wWxmRmyTgVT/KkGcYq2qwU1bclopcSG5ho57o6GkeGKgcFnDXnuiczV+qGuVpjjNvpR8vWE/w9XGc6+UeM2Zl3hBfFOXabmRcqB3n0bWoq93roGAajbFX4Zob41naXLIkXBMjjcuT497Mb9qSquwdKCPn7hVa2ahenlp6BWKpfGBa417oaS0VGcyuYqXzC6eopSYJ5hzgJDCOYGhqJKugLG0ToIYtnmXUTp+d49yVIyMtM1sNqyBUYpLe4QBjYZXtiJbp6SMyieFXEV/4RWUvJSXCX5TcNa8gHvWk5xfqW5BlnGwTF3SUm2JZlQoy4s9YCVwdoyFn5pcwKRrXo5qZVi5Skojb3lNUc91SWakeqeEbt5ToZqHJ5sUsF17bauFcCeCqHS2h4tzM2hNOoRIoE2AzK+F0045yQFmMXfD+m97Sp0/O6FraSA3yDpvYayDk4E3hYlrVhdxLdS9hOZ6nKs/dlzJipNrav9oweptp5J4WlaoqLIyuG55cTeyh51pMWy/ZnmjP6m8wYGrkJ43j019oWyQnJrpuLunO32K20KFhlyEaYtHdky7RuhMUnJ1WoKBrcCv0VyNd8p0yz6B0HhdXaRVUhOgiXtBuHGSalB0TruXiYlsqJSCa7GAi3DjmXV+rkuacT1kkII9QGCoZWR+MYu6xTXVp1iEw0wgizrIaCqSX3Ejh3N3pnp4rZGyF2JVR0SHqCx4e3x8fMGIxB5zSImziHCcpF9vL1aNmVnknt1XajugflO1RFVlhbH/XEBnh0yKkHBEx5WEF2Bjoohf1pN6suJ2nUGAN3OVfkRWi0GCFrGUZmdXgldbzkp+YAlsmsDK04GHsJx0bHzNiImUQ2l0i8d+vU55eYduSagnQo66f618kW5InWZ/bpSTVHyKc4xjsF2AXNPAVbVQ00pIiG17gzA8XG6TaJ13iJpTMnWDtumwn8n/a2mNqEWylTyhpaZZYqdod3tqdN6Scr6vgHPM2YWZh2mWf5yhzaSan59zX5emUZWQW89+WHd7cG6KkYxJcHWUdHByYKB+cclfipyfcnWWJneGWoUvcZqEW2JjiHWgc5SFgU+s16+ChIdllWhNkaCxoHVyTf9jsYpZbJ2noIPXo3KwR4J0rWaKoHm1dp54UISrf3Z8g3x8SpmElNmbjpCJubKX0oJJoqS0ZYZYgmQ4oyvanjhtYciQcHx0ol7bXFWaeIt/Pb+H6f/CfMJ/m32cnJKBdmRCo3WYfWFwit6rX6zFtcGEbKp2jcjCnV3Aqo+ziW3lgoCZhcVfkujSR0VugT/fLbVmi3trS2OSlJyPh26AeY1+IaiWgYiQc2ammnWT3lNKW5RDbIo6lJ86uiqajiuYU4t9aYqpQX6GbHKoe7F+eFUmnr3fParJiHmDHJSDZ2+foroyq2iG5Dk2eqCcaa9yQ2eTmqaL6NXadLhcPZVLl+epkjpyjaA1bOeProKZj2mrjryWo0I3dHtCQC2N/37VKkzAfqb5gWe33olWhtSFky5ybUVODGUoNJKoc4Ca7NiA6YkBkouPiJamyUKaWIseJb6scZFzspRsubuEkXg6UJLKz52VkXm4t0zWwyx4ia3GMc91DFjU3KkjLEmTjNVjoaBxo4Nx21p7v6+1r3XYJoRcbrle13SOXLTNNHRJjH19aWOGqJGOWFIxRlR2eWOCO6GYZVydin9vh5WccJKqTXGBGYe4f3Bjd7G1fXB3Ssh1TTNxcipugSZ3rHVnnZE4jDmPTWFGb3i4s3WEjxlAZJCRqE1QjmiIjMWBvXpdUXJHRqxbV40paY9+i2l1uV1kWKberomOAVCfu0vbd1gwe3g8o6ePjGynSbGOyIzKLqCGRmeZjr14nYtBfFZmjICHpHNhR5+BjV9m1WB4qFKUCou0ZYt5SaNcm3VUW6iOdqd8EpxbcNuAREaMjY89jXiidH+Oue6uHE+dgD9ymYGLlYa7bj6ChUk7WH25la+bSGn/h4V4cFvke08zDXBdmu18lXCqmSpjVogqZkOdhKcZPUtsT0Zqh5F/umaL22Chc4Bvgl9smXoaZ2montF4a3RNgX+MklhGjYiJdW6BflF2zGGimWSEd/iQiH6WoJR0PmR7T3ej/3wHa7Stcc2YS5l+UFQ/t4JPwYRVe6VZm1BMbEdiIJVvrnibknVQc5pTYVN3WIhDjHN7gn04nKGlxpaspHxfw+rE3IxbaZrEbmM41reph5anibG6drVPXmlzo2uEgXJdkX1asHGTfZZ82HRtjpFN0rUwamyFm1p/qnpd36ZOnlKAX5htfLbDsoSIaoK7fD2Hg/+jhKF/THhZJIKcrGaIZ3RujYiWmJVggliLc3VcY2WLhY2JZZlparWuVZpsZaCUubpcf7Z6UHN2PHKhqXZia8CmfXbNdUqGdeBot2rKvZBcj6CflIObRHNvMgFhWXsxl6TRnZmwlHxu425jOpeInrF3p7V7ezWWh0pmfxvkgG1zRmFnZvfRMj23j2axjTmESpxNlXNpi1uSoHK2ZXCaeh5ebI4hvYtqQbApjmJilYqNiXs7XFhwG7p6tM60haV+DJWvzpG/Sc5sVldkmJwsh1FDZ86tfYtnZo17dX6LsH+a5Z2vS1ggMJ+OO3mS5nWdrIx+loy1CF1/0KWoJaxNj46R1jtegK6U/6hifGOBm1RkQGtIHb2AfoC6ZlnortK/hFqYbIpTbKuDelosg32SVYupe7VZJJKwclYgF15qmTGxctzBoF3KdkFojx+E3mm6ebjFuQGUHJOMkrtxfHUNFo5hs1dMdod67qOlXpKGW1yffLKCbXlFaHLVUa9dYnfCkXZriIBhZMCRZNs3UcaQb5JAcW+KpTh0fWxjeoqiWltKxNNaMYFOVHh7QaNbpYCMkSFsToTCe4yAkYN+oVZzTo2LMGxGeT5MRVCPlYIxwoZvoJ+saHizuHZ2rLZ9u3VUgHZxl8Flm46Md4Nsq4tHRM11UAGsfD1oesFdiVq3tHGzZVxf03+joHtWKX2ahXo7kZjNeamzoHqBaqxsfYZgy7iUjYuOXGFyeSHKKxgKYlB2aVBhAbKbSZF2gnuKZGOzhIJomY6im3C5ZnZHdY+dd3iEToRbkYuuOXSKv4KZ2LGBxD6CsWOQbp4qmIxvpo+pY8y2yLCaKW10YVG4SFk/jmVhdpeF2clqRKLoT9Yrh2iESFmVfydHq3G6ccKnT0iumHiOhnmtlYN3s2sclo55hWWOSao/laC2iYeEjk/Cf7qIoZi9hYlDbH9yfs1ZRzuEjmyCUpabY5pzlUgcZkNUf4aEWYdQciher9RxJm427FJNdr9ed9vfXnj/mXKFJYZfRYGFvZ7QEVelo3B8loF6cImlk4BmZa2ugGiYeH+FhnxhZpZ8j/9nu6RkwjCNsYVwzqSFinJrW2+xuGqsOV5ejLxzh7trl1mPEHKZ0tp5vWW1fqZ8t2GzW2V9U8d0t51mnMxzY3iyN3itRIZxuTejiVy1qZKoYjuMI4ZvtGyba65LsGhQYXKlgZtcyiO1QFSqiG+La437eXBmOxVkaFBaSJFzkK/CtdJKfphvgIdidIGkt+etR5TpLnphDYRzm8y4nYtTtZJmq0V60aS6XGtkimhifVL9n//Hjm2BZ5NVl5l6e3igO4S2icWkwSxbhrrCr4FHuVqcX4g1pVuQpoF4uFxPlG9wiqN4Yq5xoaxPm0uOb6aTXFmpjYjPkXdsTHpbgZaCReDVlWNppWVtWZ9eKlQ2TUFmZL00rtlQSiLadLGKmqOZd42I4HOmXpqVnZlmq0B0RGCCP0xil1qSYtV6oZ69eXhCp9WeYZ61U499jXqnXpptom8yZaJVsHFqcmJsmmdhbVuUQcjNr7+DAaabt250dWV5p3eTbX6Sr6sxTBdHMbKV+YBmnmteZKdFbmu4ac2VwzBmy3mH2YK+ppTAkb+as3W4SrywZ8ZDoamaeRhfgcuWmk35jpcVyXVVNKZjYota0pdFhoaHS+yoY66LNWNtY6SzAWVON7pzX4Azd4ncxIFeMpGCpsU8h5I9cMr0hOlkcWXZbkZwIzBQonuJZYSQlXx+VmVtsnaVR4j495FIby/OU1p+ZopcPUtJaXOjjaiDi42l4a6VnGGh0n2QWIVsE5hskgFknnqBXoP7gWiLY3JzNzE0Vs1+n1JTcZe8b0J8h6V7KZU5SJl0dj19l4tJipVylW+FS1nSTMd1cot9TG2MmH1ulas1bsklkIJ1g51+s5eYaIEBo42mj4SHaZxYrYKKc52Ik3qTW4SfnFc7aIKBXmiOiqSeomGKmH9NcEBok3WqkoqZeXlbiniQsUZ2eLKobXKXgJSacICXtaZnXXC3bleHnnB+vImaPmudVL6kbnd7jKZThXKKkrtdh4FUSlKOrGmHT6eSni+A]==],
    b = [==[jfmKoWejmPpf5RZ2p1qOxz2hgsnZoSf6oO0vrWh7m8x/yJfnhXnKlIzBqSnUonfBprwqqVWY38jtfF35gCn+mbpzktzkm58UdGzWsSnCn0lPwDq8//oyoxuyaBkrj86IcChPsQ3Hpkheqql0sVkp/+j8mIs7dGiomxkEqba+2Fi/mlrMl0hBv4uXtui3iynUfYjYms26WOyXhzqZlJeBrjhTqtiHnemwwLwblS3npzp+5S1rpFoNnB8ourmdr/9Ke8gEcqgEehercyiVfWbxbwd/eldXjcYVWlafbCdzdLbibYengCfNjlS9hDagdse2e1dEX/f2ayegmWZLescBcndsnre5eDd3bZc/gLfafNcwbsgEeTgdaxdllXfqYVa6e2bFZoZvcGcBaScEedbhZZccekZobIfAfGdhebb5cSfVdod+ZzatfwdJccbceYcFergWfofgg/XrhLa/ZBePZMeFesfUetgId8Wve5b0dga8a3YBdQYWa6dXdFdNgEaxe3dKdMdYfRhHaxiHfwfTnRluhRgjgKgVgBeVhUbHdneIiPgOhwdteFdAdPiygNiIedf1cYdidJhmd8fYcvjxdffsfNfCkBiDf4d8jwcyfUkAjvhRcniqhscehQihfiZOiXhWgegteIdbglhXhQgdi4iChYeEfXfug6cogIdKaud2jxhPfjfxmSh0iPd5hxfHhpdbhsmrjndqhZYxgTgGa6a2eHeOh6hoeNiXfRd8eZkldzjtfMcRkfc3dLetduhHjGtCkKoKRCuZmEfpeQL45ibFlQpjL6ZNQlMrRdPBPwV4V2LK2eWuNVbnNAmzVoO6ABXtlPtckIdIbhvuR0qIQ6dyeuurg3coXuxmdLX9YzUjlhWiNJtb/uNDb7]==] },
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
  ["what is a fraction"] = true,
  ["what is electricity"] = true,
}
local TOPIC_GEN = {
  ["what is a fraction"] = 2,
  ["what is friction"] = 2,
  ["what is electricity"] = 2,
  ["what is an ecosystem"] = 2,
  ["what is the nervous system"] = 2,
  ["what is the digestive system"] = 2,
  ["what is the heart"] = 2,
  ["what are earthquakes"] = 2,
  ["what are volcanoes"] = 2,
  ["what is the greenhouse effect"] = 2,
  ["who was martin luther king jr"] = 2,
  ["who was napoleon"] = 2,
  ["who was abraham lincoln"] = 2,
  ["what was the holocaust"] = 2,
  ["what was the berlin wall"] = 2,
  ["what is a metaphor"] = 2,
  ["what is a thesis statement"] = 2,
  ["what is a noun"] = 2,
  ["what is html"] = 2,
  ["i am good"] = 2,
  ["who made you"] = 2,
  ["how old are you"] = 2,
  ["what is your favorite subject"] = 2,
  ["i am tired"] = 2,
  ["i failed a test"] = 2,
  ["i have a test tomorrow"] = 2,
  ["can we be friends"] = 2,
  ["do you sleep"] = 2,
  ["are you better than chatgpt"] = 2,
  ["give me a compliment"] = 2,
  ["what should i do"] = 2,
  ["ok"] = 2,
  ["sorry"] = 2,
  ["lol"] = 2,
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
you: what is a fraction | how do fractions work
you: what is friction | friction | why does friction happen | types of friction
you: what is electricity | electric current | how does electricity work
you: what is an ecosystem | ecosystems | what makes up an ecosystem | ecosystem definition
you: what is the nervous system | how does the brain work | neurons
you: what is the digestive system | digestion | how does digestion work
you: what is the heart | the heart | how does the heart work
you: what are earthquakes | why do earthquakes happen | what causes earthquakes
you: what are volcanoes | how do volcanoes form | why do volcanoes erupt
you: what is the greenhouse effect | greenhouse gases | why is earth warm
you: who was martin luther king jr | i have a dream
you: who was napoleon | napoleon | napoleon bonaparte | who was napoleon bonaparte
you: who was abraham lincoln | abraham lincoln | what did lincoln do
you: what was the holocaust | the holocaust | holocaust | what happened in the holocaust
you: what was the berlin wall | fall of the berlin wall | why was the berlin wall built
you: what is a metaphor | metaphors | metaphor vs simile | metaphor examples
you: what is a thesis statement | thesis statement | how to write a thesis
you: what is a noun | nouns | what is a verb | nouns and verbs
you: what is html | html | how do websites work | web pages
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
you: i am good | im good | i am fine | im doing well | im great
you: who made you | who created you | who built you | who is your creator
you: how old are you | when were you born | what is your age
you: what is your favorite subject | favorite subject | do you like math | what do you like
you: i am tired | im tired | i am sleepy | im so tired
you: i failed a test | i got a bad grade | i did bad on my test | i failed
you: i have a test tomorrow | i am nervous about a test | test anxiety | help me study for a test
you: can we be friends | will you be my friend | are we friends | be my friend
you: do you sleep | do you eat | where do you live
you: are you better than chatgpt | do you know chatgpt | compare yourself to chatgpt
you: give me a compliment | say something nice | compliment me | cheer me up
you: what should i do | im not sure what to do | give me advice | i need advice
you: ok | okay | got it | alright
you: sorry | my bad | i am sorry | oops
you: lol | haha | lmao | that is funny | hahaha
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
  ["bonaparte"] = "Bonaparte",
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
  ["css"] = "CSS",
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
  ["france"] = "France",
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
  ["html"] = "HTML",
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
  ["javascript"] = "JavaScript",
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
  ["napoleonic"] = "Napoleonic",
  ["nations"] = "Nations",
  ["nazi"] = "Nazi",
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
  ["pc"] = "PC",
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
  ["waterloo"] = "Waterloo",
  ["watson"] = "Watson",
  ["west"] = "West",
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
  s = s:gsub("[%s=%?]+$", "")  -- "2+2 =" and "2+2=?" ask for 2+2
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
  -- "2 raised to 8" and "3 to the 4th power" are other ways to say "to the power of"
  timesX = timesX:gsub(" raised to the ", " to the "):gsub(" raised to ", " to the power of ")
    :gsub(" to the (%d+)[snrt][tdh] power", " to the power of %1")
    :gsub(" to the power (%-?%d)", " to the power of %1")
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
