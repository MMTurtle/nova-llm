-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the pirate persona (llm/personas/pirate.lua).
platform.apiLevel = "2.0"
local NOVA_VERSION = "1.4.0"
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
  { name = "Small", gen = 2, h = 128, epochs = 209, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.3,99.5,100.0,100.0,100.0,100.0,99.3,99.5},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000852738,0.000365492422},
    ss = {0.02719136,0.01942873,0.01515981,0.01650669,0.01683345,0.01233482,
     0.02391287,0.02197723,0.01868838,0.02256534,0.01720167,0.02155397,
     0.01693956,0.01622832,0.02486953,0.0233245,0.02802095,0.01485546,
     0.02713253,0.03210628,0.01612859,0.0254789,0.02406741,0.01687787,
     0.02132119,0.02213192,0.01887227,0.02591628,0.01712823,0.01911894,
     0.02236907,0.02386345,0.01436923,0.02379423,0.02510064,0.0199319,
     0.03018956,0.02118748,0.02200075,0.03125548,0.02927648,0.02119592,
     0.0253445,0.02566208,0.01854777,0.01979408,0.01977505,0.01559282,
     0.02691771,0.02152339,0.02149267,0.02326307,0.02083687,0.01595792,
     0.02462471,0.01827199,0.01807125,0.02028268,0.0168475,0.01700476,
     0.0239037,0.02733085,0.01702236,0.0217758,0.02062108,0.01954402,
     0.02016675,0.02160673,0.01695274,0.02637551,0.01773346,0.01390298,
     0.02305109,0.02154913,0.01878801,0.02688713,0.018743,0.02217781,
     0.02081675,0.01711662,0.01917145,0.02217322,0.02359831,0.01873273,
     0.01851792,0.02110011,0.01569012,0.02854189,0.02102916,0.01821885,
     0.01581916,0.01140652,0.01558898,0.01951186,0.0130796,0.01496824,
     0.01938986,0.02197242,0.02416091,0.02120096,0.01595692,0.01595349,
     0.01954374,0.02580451,0.01428347,0.0375855,0.02044314,0.02476132,
     0.0265628,0.02050885,0.02049008,0.02880144,0.0287686,0.01635364,
     0.03315178,0.02031299,0.02449077,0.02116033,0.01996858,0.01580244,
     0.02580072,0.02343029,0.01787804,0.01679301,0.02182102,0.01274014,
     0.02007936,0.02773798,0.01593829,0.024991,0.02713155,0.01769016,
     0.03104908,0.02516775,0.01854965,0.01723368,0.02115267,0.01752912,
     0.02318631,0.02618883,0.01310996,0.02046232,0.02982721,0.01669382,
     0.01687781,0.0186717,0.01365848,0.0222231,0.02604783,0.01376759,
     0.02851642,0.02951149,0.02035206,0.01765329,0.0227188,0.01489408,
     0.01994026,0.02143256,0.01367385,0.02098267,0.01938147,0.01181598,
     0.03084955,0.02640972,0.01928151,0.03255055,0.02796248,0.01725828,
     0.02302763,0.02727207,0.01847022,0.02314542,0.02830874,0.02256108,
     0.02048621,0.03035745,0.02001518,0.02741464,0.03041885,0.01946884,
     0.02072726,0.01630256,0.01462863,0.006817817,0.01129276,0.007387026,
     0.009986252,0.008858512,0.01201108,0.007682205,0.00869448,0.01139829,
     0.00927312,0.007007736,0.007072165,0.0127211,0.009689616,0.007922016,
     0.008344733,0.01040649,0.007096661,0.008368679,0.008104911,0.01007126,
     0.007090118,0.006525681,0.01075199,0.008958772,0.007840761,0.009112887,
     0.006993963,0.007671657,0.01188265,0.008537114,0.01461804,0.006951027,
     0.00736578,0.008887693,0.0141984,0.007160479,0.009220664,0.00816675,
     0.006604567,0.007438988,0.01272813,0.008980916,0.008027564,0.005745477,
     0.007561291,0.009012995,0.004260126,0.009555482,0.009024371,0.007048928,
     0.008869605,0.009082963,0.01121104,0.008039921,0.00624705,0.00748871,
     0.009479024,0.01178034,0.00919739,0.009754065,0.01077062,0.008582957,
     0.00858242,0.009890612,0.009136585,0.007845378,0.00662518,0.00651986,
     0.008434622,0.007108641,0.009779796,0.008739088,0.01079324,0.006330919,
     0.01012165,0.008594205,0.00958843,0.0106884,0.007690083,0.01049717,
     0.008018247,0.007684371,0.009933903,0.01087524,0.01019876,0.01213379,
     0.009124279,0.01194847,0.008197366,0.008283025,0.01240331,0.01220662,
     0.01223233,0.00847829,0.008643151,0.01191948,0.01033202,0.009070888,
     0.007840618,0.009638829,0.00741446,0.01034568,0.008521813,0.01332494,
     0.01186061,0.007362372,0.01395579,0.01012882,0.009897021,0.008282157,
     0.00742256,0.008175532,0.008976878,0.008950141,0.007756192,0.01370269,
     0.0124189,0.006925269,0.008685622,0.007821153,0.01253251,0.01087261,
     0.00704708,0.008201007,0.009770835,0.009365077,0.01347689,0.006286351,
     0.005631165,0.006820968,0.004953781,0.004024935,0.007568401,0.006797222,
     0.005082065,0.007375099,0.00609415,0.006705021,0.005137364,0.005826561,
     0.005894472,0.005455628,0.006005386,0.005314046,0.006379175,0.005193424,
     0.005595364,0.006235128,0.008239656,0.006080357,0.006855394,0.005217456,
     0.005267032,0.006938224,0.006982883,0.005095931,0.007488775,0.007281487,
     0.005707081,0.007410408,0.006971649,0.008017348,0.004821247,0.008364813,
     0.004651189,0.007085107,0.008647858,0.005001024,0.004117811,0.006662757,
     0.006554484,0.00846248,0.005775822,0.005543239,0.006663939,0.004042543,
     0.005794268,0.006261512,0.007853377,0.006284769,0.007465894,0.005414664,
     0.006850725,0.008246539,0.007434277,0.005575422,0.006140611,0.005633972,
     0.005529892,0.006014874,0.007187763,0.005888624,0.004311404,0.00771259,
     0.00717905,0.006572607,0.005941057,0.005690999,0.006278169,0.005610327,
     0.006427516,0.006140011,0.005614261,0.007001508,0.005714503,0.006410047,
     0.007823972,0.00431024,0.005590476,0.004877855,0.006280616,0.006321962,
     0.005525506,0.006046418,0.004324438,0.006560682,0.005900162,0.006197928,
     0.007985535,0.007188053,0.006273411,0.005024577,0.005462759,0.00754647,
     0.006224259,0.00526441,0.005506738,0.007004015,0.006144872,0.005597323,
     0.006899708,0.004466139,0.006027474,0.007131692,0.004978516,0.005491394,
     0.007171954,0.00445147,0.005810724,0.005759402,0.0061619,0.005346776,
     0.006515201,0.005699675,0.005094736,0.009857567,0.006917725,0.006498109,
     0.008103236,0.005921545,0.006071255,0.007814391,0.005881938,0.005342914,
     0.009259725,0.004642886,0.005786893,0.004964197,0.004728328,0.004445189,
     0.00530465,0.006432422,0.005210245,0.006717104,0.005512992,0.006258883,
     0.005224724,0.005565873,0.004583155,0.004261343,0.005312776,0.004420514,
     0.005997488,0.004518137,0.005689054,0.004342461,0.006315534,0.006802943,
     0.005908717,0.004451457,0.005440177,0.004342007,0.007763821,0.005418487,
     0.005362943,0.00677693,0.00500618,0.004437794,0.005236189,0.006905255,
     0.004831017,0.00940534,0.004603877,0.003895477,0.004901619,0.006093922,
     0.008336968,0.004613066,0.005839727,0.004957007,0.004153518,0.006405294,
     0.004468714,0.004940424,0.005726887,0.004326439,0.005081046,0.005117289,
     0.005336753,0.004688961,0.004347461,0.006083377,0.004673329,0.006192775,
     0.00580874,0.003864016,0.005931239,0.005019983,0.008104743,0.006483066,
     0.004520461,0.006084483,0.005983499,0.005474834,0.006998512,0.007576017,
     0.005533935,0.003523677,0.004918022,0.005190548,0.005629698,0.004928602,
     0.006999811,0.00457975,0.006230537,0.004306249,0.004932457,0.005528895,
     0.006795338,0.005759544,0.006469532,0.008136698,0.005573965,0.007443192,
     0.005254157,0.008802213,0.006079084,0.006330756,0.005048634,0.005664272,
     0.004445056,0.00608422,0.005374925,0.007626372,0.005919812,0.004820898,
     0.00504709,0.003931879,0.005645778,0.007562903,0.005441765,0.005931413,
     0.006216551,0.004888075,0.004882979,0.00549776,0.004980489,0.005159817,
     0.004699593,0.004588494,0.005283014,0.005832248,0.006745456,0.006063994,
     0.005920391,0.006067052,0.00427013,0.008046448,0.005976617,0.004650377,
     0.005203913,0.003741788,0.008491409,0.01529628,0.0234208,0.02483121,
     0.01998063,0.01872903,0.02530649,0.025464,0.02374869,0.02065944,
     0.02039697,0.02965542,0.03129772,0.02780947,0.02886202,0.02903576,
     0.02395472,0.02168772,0.0245535,0.02186657,0.02342142,0.02707925,
     0.024563,0.02484732,0.01859232,0.02401275,0.02018747,0.01819756,
     0.03398398,0.01871708,0.0262493,0.01359576,0.01010121,0.02507851,
     0.01636811,0.02571767,0.02728326,0.0255677,0.02530974,0.02706361,
     0.0248716,0.02617769,0.03181939,0.02605667,0.02043564,0.02009972,
     0.02909804,0.02869408,0.03023906,0.03100178,0.02737248,0.02142804,
     0.0266654,0.02816054,0.02646133,0.02978695,0.02602478,0.02686336,
     0.02770305,0.02078264,0.02028516,0.02485128,},
    w = [==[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eHGCnEJ6fV2colOfaI+eS4u0WsxRdZKCdFh8fI+zh3u9o5+jeGWRu4xxoYfbanuno2FWgrC8kWe1nJx4JXABfop2fkBWeZR/yJiFypCFp6HES2GYYi+djbSKniZ2PFKuuWNYVbq8bDVWsK5p44quxh6kpZt7t6yuiMh8kbCQSWHBcFe5a6V9VJ2alsSodW08VGRFdV5cjpFktXo1g0J3lkirkP+5unNatHNHmEF1lFtsfIKOVT+deDldgXZwYSiQiI+SS3+IgUCLcoaceH1oTXiGd2Vcp22bU3uFl8RwkTWchGOFnYeDkmVOdzBgmHilP5OInUqCj3GSdYaXcJCPo5azW5ZzbmZ1aKeZWoOEfIKQklpueAFGgmNYa39+T46pin+Sk1qXfoCTdqCCkG94lY5ygpdwgpmGcoSjdk6JjZOQSHstsXxqad6gYHyoYXimd4yyy2dwf8aMhX/nZr1BurZ6lFp02oaKdZnZiGeIpW5lcuSsd5SiM2VqY7yTXdBbh4c5kmCePqWrlYGIjE4BJ7ipSpecYYOxSHRejY2rgZylw25ipoB2XqC5XKB0r3fLhHN5ZiTLhEWSxcJucHBzaVp1SkNqlYhnpYiWoHtbjVtOhnhtjmWNtnhshXV8il5ZZ4GNdMCMjHpraIdohoZ0e3Fal315k4dgc2nLdW2FpoiNh4SJiHKLaWCFcIqAf0l3e26HaXGOfqKaV5yFQXK3X36dZo5vfHlphpx2cXGAdnmffnKLZJJIcZJ0/3xpiluWgZVlHzmJqZg/rEfERXs9N3K4hD9HX652MnhyfKrXW2JpX5m0hF9qmpRcT4VcwgGUTIA1U6iwnFGzkqt2SnZ7fnkpjYalKpJFVzWOT1TNexGwomZxfsB+sbx4f2+RraZubDY5ZGFWs9qNLIqIYITIoXZqi1SC+IRwkW9wm4Odjm6l4TlsxlOX74plgZ5SSLtHgV51tlv/pHaPgc1qb6HmX7BJXpZSxVGfZFIqqBxyu3CMZ6WIXW7Qb66Wp4VMnJtWa2aNiaKYqhtimZqLrGlPeF35bVeAinpTinxFg2C1OY1RU5PWqZ+ohYjiu7oyLnFwX6TNrOONc4lwaH+MhGSTf4yhopk6dYSKfzmTyy/AS7Q1MMkMjPiTojtyeRpnbV5zhlSMsobGi5XRhHdSd311XzBMqlO8kWZTcpB4xaiIaYdyo5HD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ZLCDkXFxoHN6sVNrVJ2RZI+7dGuPtJSgW123W1OlREWgeHWmlZ1jcHnAYGFlw4zKjEpuODZ3e6G1f46ddmbEc3lSfWB1fz16PlpUUL9wpdBnMP++il6aZ5KnoEZ9mj5YkrorhFaeY3SymzAwczZqZpd5lUmXwXQuKngnf0tCsYqPVWZ30yzR5XqRZFqshEy6U7CkggFVmIB6aJ9sj7N1VamJy695ZKF9ooehd45it+BmkXt2iXHBs7xVLYnDhsSPVnROWYTBaoemd6Q3rWGlX0p5xJigY31xgEmknHttQl96fHdob31ha4uRe36aWm11M6BglpG3ZHNoqXaeW3qvUG1Abo2+iWiUoHShbouPeJqWhIqIa46BgEdhaG+Sil5frVVXhpmCfXeXhmlqqY27oYs7uWPKfMV0xZZTpEtXkZDDnZpdtIBYgHqtYVq7j1yFb1GGmLBYW0GmZYx2Pm13YgGXto9sSVmIh5ubioyAgZ98kZZyqc2AbnWioIuQea6KwVltpY8eqpaKY1Vbbm54yqZqiXZ0kfB3yNiBZGuIjopqPUGgdkq8qDCKESrGar2XdTCyf7ZQMJXsg6MpnGpX2p+ldJigZ1pYrFirjpZ+WZyVnaltgbW7bKuTZ61gibkhma06cjib1XufSaqjnn56YFahgXpffJKYY2mMeqOPdSahpazIcf+/oV0rPXIPaYh1Vrf9k8VZcJR8tmFxcnuVgWNeX6CNyINWLYhdzJFz2DTc6iy+XW6Vd1SM6UpSnFfFryTQ20p5inDPa6tLfX+PPKOIgwFBbqhmWFE6iml+pW+WVJBui49pcIx7Xouto5JxZLCz4XBnaY+OoJG3VFM4dpzGoUtUKKd2Yr0LpXF2Znqjgb+ivYHFM2l1tnhbqTRbb35KqX+EeH7BtT6rcbCJlW9geJV7dG+U/6yXfYeJmXs0q1GVkKRWWphcf4bJn3qfV2OWjphFd1uMn7RloG1cwnaZhYJmjXWqooN7nFO7kFmUcGN9QJ+CPMemmJ91UJOEmpVNe7BAj8mWhcGfaaqzlXCFnkaJamWG0HFjNj1+hzKgRG96j8R20eHCUUlX/3mnp6jqXaOPgVzZP5LGMRSctZ+xmkNiyXanf3Ypu8xPfZ/ZVpO2UC6KK559onNEg0EuWdWZxFVlgdn/yTZmZnEtmlpefYRfkpNsfohhoiGbvquYG0Ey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UWapS6CEQop7O6lLoJCkQYh7V0qXIGI1Mno/qbiujYS5QHvHeIaDVf+okMjSdLe6qF9/XeKeHliJpHrOpmtGeqdPdFlPVqDDjJQ6WLNozLi1lRaHS2Rwp7J6Zn/Voqeci1+ckmSLYbOv66VElMJ0dK9Lla6jdZGJiWaRw2tXaSxMppqdsJirUmmlxX9MZ51KpnF6kjp+q851nl11eddXYpiGhI6YkHiBa4mDU4pvoJKbep6YP4+VcYTDbI55iYFlr3GNqJ1UaL1kaZ5QmE6hoUZLQ2lRhqpqZo3Uw3Jnj4JpilhscHxrklWLWlhrn2m3eJR7mINagoWBAbiBlWeHPp8+W3yvYn5ekbp2YGMdpIx9RXJFVoSbkZubrZEvZml8FIJgqJu+l2/Bfct6lY4B3oVamkaHnHxoY5KflXpCLJ+yOJBtxziOsmydh2ymlFpuiJ0jRoOldW6cln9dm9GRZSzPiGBHcqNzjmSedcaUq2t2Z3ZjlJy4iIFHt2SVmymJn19ci3aDj6dQrniRl2uBbImijniAUlioUZBxj6Gajottdm/knE2ceIt8fYqLg3iZmnKMiZKJgHN0dWKSa05+XLmWZZNDlVeJdll6T4+GmHmHVFOESn2efYOXe7V9gXWRgoBfc4O0dnCWhXRYXpCMpXGAfI55Z0JWcH2Qf29//32SsJZ1W6GwlYF9f8KXga9cbExaVKaNerGUo5ZtiD4QmTmyd8IvksAohLt+xd+FYHCdSWlIQP9TZYh1gy5TaaXVtGxDuH09f7C6oalVx6OdYzWSkoSsfG+fi6aEicixZmlmg0xxh9uDzJavXUqJW+jLOE11et1ooOZfqZWTilKpYSi3a7Sh2tp4t3x6rpxvwaSQi4Y9Vk/Cimt+wnRcumDLTnZsWX2S/4OUcrJxhU27XoarOoFmpsM+dx0dMIdEbZ+egTCLraF5hYGZvySRu3xnJmc6X7axaTzDw2OR8YNKWGGKX2pWcXFgfGRSaoRmpZ9Xek+oQJ2mMKVPMmtRkkSDP2Ru662ik01wUItpVY/IpXmWKVtVe4J4S7maWn6WY3R9vHXtlleUDbhjWlzcITVkcHOCgGVSTXn5w0CUl3N4ja6Ra9rGYaKVuzm+G5fKinV/pYVSTX+TRkZ1xJGFULWMnHVyb6/ZvUB/5pwzjDBhrI6xvtNeU31OgUR3/4xSwWNOgHi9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X3ltZ3q8jHevdshnm4h0uXF4WiqdhERod2OwZbyhYJSDrIeufXp1hIl+apdjbmWOaKZdjWxFZW61oVVHknhrpoasSZWYfpx6f6JUk251q4u/gW1ZYo6ekqeSlsiCoHyYdJ6kdXenrrutf5Ctd5dMX3OaXmyqjVqZhaFug3rKlbTJgUVqkWGMo7psQYNoSqOtgL5ydMe5SoZHe03Bm4FioLlnZq16cXa1l3VeVpJ9FHqbmWeeh4VQuZFcc5R/g0o4kbtgbG23fl6GVoqZeoGGiKiOUrR2aab/um3VjJe5hJuKj1M4dIuhfGqCmHR8tmQ0LZyJcdD/tqSTuKevkIR/u3panWFvZY2esFSamq42hE1Me3KIuniNo5xkhUiSV3mFcK9Wq2a3n2E8gZ9DWNFAdHCZg2xttmiKg4iUfWtrj0FzTFxubHyWXYjafb9OhHuGXGmReKpLl66cgXpgqYJyzWpHuUNxv6F31Irye/NnkwfNWafF4J2NmGSNKAnGnUy9vyajT5PYtS6Qc5JppYaItH92bg3dMiKixolCXaBwa9Kwhpi0fkhWmcKDeJ5jdUKQK2griYQ/0qiyw45igFieT2HFdIqbfTqOR4iiwYiEb428YHBFjIaE+15I7Ho1dx7sf86qAb5ffqJxkdZ/cpVhP6qnhYusqZCOe4NKYZzNxq+ThaJ7uLUKd6idfGqBcMV8YaF2joiZYICTaDtrz5pui74Ml9aGI1tQgLWkXXKDMH+fwm59gHk81KGTa450tocXfrtImIGSbVJkr5KhSzi7uMijgXKScn67p43/J3OXd62uc4KcmVylYatcraVuvTCTgYF8fY3OVbxvdUqtiqFuym1Neo9z3ddbwm5lon9DnJBQi3Vbr5UBmWB0HWi/Z32nfHeJj42amm9yj6R4cZYeXkqXZkuWajRywqx4dI99XYRsu1iPc6h8YnuQhomAL42yOzp2d6VNZIieZcOSlcuBy1NlbGdvjIAirZXLqW1xLjimTnhmyHFkyJ2IZHpyfEm2rXaq2ZJsz1zd4XvHXY92puSYMVLjo4h8nBo6SLSQPnWQpkrU04tvMapvuTyTNjl+XKpzWjt5AW96kFCWWpGDiH5RfaN/Z6ETdqpwmW5kgr2jhH11b113mIiYfWhqZ0aRYGimZmJSazt2TuBiUVRBY2mlWV3CrYmuuatYpbOUh9uWtoyQlLKWiprPxoqIa5Fdg3ZxcjiSNrGbJY5XpHBalaRDdt6ObmWOhXOf42BuQISIorgxdFlRktmIhnjHgWqTqIhtk4ZlhS1gdXorcCzooIxWJK56RGi4vRWwAeOicaGEaYg8uqOCkW+OS26QcoOtgGt8bJegpFI8w5R9IlCRGlyRV0Vtl0FjmW+GIae4n6xQebp2YnK0tYI+dKFigmKPUGy2eXKszSWBpox5lNJ2hHl3AZTjgU1xN6R4wKx/cuMofL1MKY92iJNExsJ4VZdsbaJ5VzxNemWflW2po0REO5CDlsGglKZpqVHBJZmQaDKbf4Nor6EMjnl1S7h5UjemtFV5ZX2yqrnOcD7mgEarljt3CyGTlRp5yix2U8dwlJsaQYvwlD5pmI+KnY5qsgKzOIQ3mTfA1KunoHm1lLM5VV5+S62B949jjM+miQGdW4aTe6EGe4Ljlm8+ZRq/om2jgKqVFGGClWFuNoNYwIeBaU/PbZK9cYxIQj9jmmp7krSqcF81UmaPoYgqRrsjZIZkd02Bdo21R21U0Ik6xL+oaL6dMIn/fASgbo9ZiXkhcZI0Yvp7KFiVT3eqaMOSOjOKoqyAZH3Mv02VmKVpzoOkrWdlWknMlpRZynyeY4Wyh6aTczdZn3l/lrpvt5mBmU9kiX5fhaNsSpeEpF5/bYqglE0umZGufYKEi3aEoFV9wnqTZFCNn49LmHGWaIy0QY6NsStwmW+HpwFObNx3cJyIZI2Pb2ySxJl7kaBwdm08s1scoUOIcctESmq5e7eIcZKan3t9kaRvY4GFN49OYUZJ1XiZdlh6uL+HrVrsjIZ1WEyPo5ozvIBBr5G+dJqEn5qfkIyyTWrCWHPiyfdnlryHvkxhdTqASl/Uq2GSjeO6rH1unUvSxaThAX6VgLVY4Ut3KNXOiHazYbKFt5uNdlSVp3LmoKpSQj8hgYtflDiqm5K9lcI4nitqqaKAZkGxiYqRg6+qeoi3lYpuU7lv0a5hZGaVVXCBnlCYaolkWnmMhsWAW8WLbtmAhHyWd65yMZqbjFBonqGKeNyQT5V6rX1jkI6IiZi4o605qISjSUuJaIVXaol9lJF0ZMBkdX9IfzmOdFJfp6qNZGiliiSFfpG2b8B/l525AY6hoKh9XYe4feS6pYZlgas2SnNGwZWswWGab2hhcpeDfYSOlk12eqCf/6aHVWpNqnOZzLZ2l7dOiqyYfmBpkqAionRenHbHX2p2aXV1ySOTeXZmZK0lpWwuLFyMZU+iqlhnkpZ3d0dAbXhOi3BleKRzf563nI9adcOJUoiKWIOYVJGLQUxielFvpmqLh3OIUK563XKEg1SclF5xQ3KHqmtjioGnYl51jsGRb2W8m6Omu3OvxMNqlHq0lO9cU5VKpxvEJcGrYqisMV/JZ13/h3IYVtXhlo9JRg5XNEa9lYVBPMiXjWWRNbo3W2u7KGSJukGGZ89pU0mSmqi1X4mco3+ew4RJgY2Kb628iWONg6m8gIeom7F1m5ptb4Z7arRiqY1cr514eZO0l39zP6SYeqNpg7mKdJ2uWaR7mmBaR5hsTEOQeIx3pKM7rItnjO6meG1AgIajioaQhINolpawfLZ8k/9tf3NUjztkhrWEf4GrhE1up2CHZn5fgbmkh1euqGfHk2qpcUaOlXiRppOC5V1taGMi64OAcH5oOE+WWZF4SXlYmKBqJ4VZxGAzkE1pi6+Lga2W7qYfh55YRw4iwXh9XpNYR3/PVKq1wDXUsI52rmC+rsQmFpxrT4DrF59CkEd1iops53mIPF4srJAuXltyaY2mkJN8Y26PYGVPY8ik17CHfa5ImKOq/515bIFmiqSmm3prIqm6Yia4Wm96uf+NntKJe5d+pq+t03yKanyph66qr060qYu8aVmOY1+ndVzBaVJkusVWkYaoSdGWk1ZuSHC7v3djbXmcw4iAlW/VdJKuc3uBg1pxjGeUZ46Ze6FMotVYwXFnsqvMbW9+TmZee2uORlCtjIXEkpKRWGpiN6P7G9N4jWlSLZtao45m/3yL4bJVMbqCmKppdV7NlnOcf9Nve2uAeN+EktBAi2qAUmdeZnNqwoeEr3uTdau/saRhfLWKepuRIopifz85htR/v6SFlH9bmG5Ono5geXtfgT2DsqywsJTGfXRVkI25O3uSgjuXZH7UX9N1irFkfKLnebJbmE9xN0o3oA0Zo3+UkY+Lf22rd2+xv6FnsEZaiUOcn3LcqGOHs3QBgno+oSlhu5eNLIWVcNLTmXl0r7OWZ2Rpm1NZLGQfQTeroYBPvH1kjINvKYOpTxSJqlNHmrlRapyM6c9jJWqXrEdMjpWHgKS1dbJreWchzca451yPn34YhY+ZaZh0j2ZAd8ZCdZqpY8axhqtFnv9fs3dZLspvpny0VNuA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fTVcdVyJW1/BVpiBd0eym0SqXGdynIInOmpRYVBfJYhriXKLeY2OS1iDumlew396aZuSXHG6h7aYV22d13EgSpVSvH6XmrCqsZlAqf9tf4p4e4uEgHpQhJKLkHqQeGVndImPdHtbsW55eVJzc2pmhnxqZXhwYLtljYaKZ5BrmpmIcLN6fHWKWB+GZmaQmI4BcHh8pH1CZVKXg3icXo6LWJNZZWdjm3dmdH58hrmDlIlvyWTEqnh1iXKHa2yIgoF2noZucml3aIaCbI5yeJ+GkXpWnDp1eIBMaGxQLcB0dG5wa8OAZICndGm1clF0ppFrKXmGvoWLjqO/nodCZI2WtICjEj2AYXRBlJNViMmvoJJ9fWhjjJhvimd6tZlhg194uoVGnFiv5kFPcCmoAXx9qHZ4e2DmqoSgd2Zzd4E7k+KEdJ+GQZacez+RgH6FXXhkaYSXL3imaGuiRv9xP6CSrnWqUpqPn0+dq15PvsWufqFgcLI6k28nsIVVl2dng3lwc34iNCifJ7CMX66PtkktcoF2cYKYbW/Ykmp9Y4dUl4y2e60y0761u5NqfYFI42GKgGa6hlwrrJTb5I2bjzZjPkVnWXeDkTR4em4vhqGqoo6gdcKXaatAP419lqF1u5VoqEN4YI9/T72psf+KilOtwah+YmS2VKZfkUo2hZBmulaEXLagqY1DraJ+lmKwu4iNqlU7oEaEcpl1kTZ+d3yecHxkMFt/kmlmbFhpjiFvZpZbeoh1RkpyY0+Ssm5yxXJ+jCRh55KleWqPkJs6MoOtkG63ZJpwX2NfVpJskbV5NGJtHDiPrupvZjvDk6HsOKaGnZ+ChonzOXPBXWDD/kdDeYFIFL8T11Vpt3e3Tk9IhZdnkipOvqle0Wa/sf8ab3WGUKOsWYNtl4hUw0xvOWt+rzZRSp9taj+hokzQr3std3t9bZZev5JhY3uyZGeDjXTE1n1Fno95ZIOyhC+hdmSNbDKpoSKqii+AnYxlWL91dZdgaX2o5X8ELyKtCZNkwefKglhcT4bHTL1cd1WDlJRo2UI81nGSvoS2MK2I7CMSmrFetUhh4m9HZWwBkW03r79my7ipXWxBN3o/60CAfrNWfqNvZDiGgSnmNfc6XnZTbZCFl6FvpYuKK3XIi3VkgkaBgW+XIFosuIJPbTqOdojEiYFaXU3MnWOyomC+enGZe697aIr/jF6cQWCTaq6Fhmybd3aOepqCj0KCjI6nPHqKVKOfvJJVaFV9ZmSOl1xsokpmb5lqbpyIn4R9vk10bGVsg5F6dJBip2pjk36EpHBqcKxOotakMkyGrcy/d1OVmlpkhmuudE5+bpmrcYqbJ7+RZBPVTamDlZWTaao+lJxhlKOVZmu0VBKjd2NtmYM9o7aHdJ6byKOqip8lZU8seImswl1e/2SEZmKfuDWEDoaYV1VSilx6v9+KJkTCobldo0TSlVWZWYzwYJl4NGOjVXEqpX7PeIqAk6DZiW9lraAkgJGtjtFolfBgVuWykF2ysWxid1+IlLlua1+Kq2fGynPXalxjlN2Fl2ltW0Bj+5NVsH3ROpGUZoDRGKB0XCOAyGmJ1ZpElAGruISTS5gdy4eBpbiAgdCdJ6qadMhzaxym9WmIeVmAWC9qWWyQnVqW8JIbp5xEen+gT7GjmoPLf4Rmoqpjg5qDX46eYHqNo3Rgg6QBmn6oo56vi4CbrmtJfFySj1+3d2NVvKCdgX2HfT2ngHSgi0xlZ4SqhrR9mZEwkplsb4iZn2dAvylPf2+boWmPhF9PosGDj5mvhYiaccaFuV13hIDHn4+cz1ijrneEHnxhhVZKb5lZcoiLcoyKmIFdfKWFwV6iUOTVRliApZrFbrlymSWqiENlr5Ztz51owXicy4t+oE57fHh7gIFgd0ianGhmmogRhYJmonABU2zeQmpEbohQiYq5r22IkEGPqDapXFqZtJJkwJJbQH2pbWlrYFaGdV55h52vmVKvxqlmqZbDl3aCg39/cHZ7PXl5jTxyblduoEJ9X2E/dZahfX5phNB5sqZlqJt4g4VqiG55u6uPYkCCaDunlqarUZGKinG3gkI9KlllW3VxYJNnjf9nLKZoXmBysa5SdZ2GZ0Bqk7dtPTlDhXxjSG7IQ56EUCONmUpdZkhNTrdFc2iIlGFIua1VS16JVjMERUhbQYipf6ytkNCRDlu1uSt02DV5Gl9QYhGthFvQhXak3LVIQ7umV7OEdWtOOoKRh26OjGmkj0XLstDHoLCA50FiAYRneaetjW2WpG9yuqJ+Wz+FtIF1yjqAlqGSOkycvdOvzRJxoYGEh5CklaeOonSZkjJsjlEWapkxo4yZU7W3dlVwm21LiHeXuGyOtUWnOXJgrCMjUmimn6BEv4vrhmYUEL6Me197j3XyR15Up1JuzVWC6ZSFLURLZoCzeXFlSlt5t2OTlTeo1n2ErQFsB5VudXp1PoW6kpyquFGEm6GkmadSTlqOhKOiWIddnaORXJiKj0V0LWp3T45js4OGj4bBiIpYo4RdfX1rgZmXuXd8eJBwqiCUqI91h5FhdyqOUq+2tZW/lH5RVHDDuLSfNVeYlB9Rmf87yUDmlWO4tLKZkXDh4D5SRk3SfFiuQjxAeK1LZo6WamubMI1IXcJmcyKThVgyXXHXRo+L9HmIopq9f8O5hIc7YESlNE9ffaqEtZV9OmdanmEeVGV/rrBXrs50ZrCmMnIuuMmCAW2ewbOHF5xwisiFopW1pYWbSHy3uJy11XhVzaYuXoPMhy+fk2yFcImDXC2XJGaZadyQYu50umCT1Z+XpXq4iLKkWVWiW2OMsoB4bt5ua1xYgaNOe19USJWT+JahYptxX2JchU7IU3mMfJKqra+Laac9erp3V2tJiZtndF5OQ0Bcx36jd4U9fcuWoVJEiUWvdpAnjeSgeYZ3ncvDoZpeeZJwfV5oXWKJVHF4qIXCpFl8jjS0g4lkQl5qg1FaYoj/g26SYGl3cYGGoHllg1BcfUiWcYCFZjOcYaFhfXF7h8iiy+tbhU+oUFJbh7Y5tJK7XFRckaNPvKtpcVnpv1rFVZIqhkJig2Ca2G9+oqhzXBm89Y9wkFjStnGChpUjhXSJQG+cssdyc8dwcvMrOadZv6+ie3DCk1RNlS+cM//QsmaVLpRauWG8oUh9vMuBZbKCaXJKh2GPYEvLkqp3U7pjjak+c4Z3Z3ZcrFNnYqzPnbeYj2qUbmKcT4OTg3yOe3KPbK2E/5dtoZSPfF17g3x1n2hQoW6Nj4Orl1GzqOC+t696iZBdc7FkzqytPqfZi3WHTndQQ819j5JvWdCSekRdLIdteFlZbW5Pqr4+SZ3OrmOpjZV1dkZngiZgeW5OK7t4QIFSRoSgu8WQcWFxbUyghVFXpUHPjjtYkY/HW5Brif+GlMn/oWh9NWQ6cKQ9Y6NTn6jLs2qKmlMSUZtvZMdugnSUw0txt4WVbzNKzIUMaJOxm46PMLZJlHN/n1WiVZK3tHo3dVlMg1PqgWOoa7+AWmcak4tNYW9gjm+WgaJ0dbiugYuqnm6iW36EwXWea2tXe6mE0njLqcR5qZ9jaYR1QYFjmIZieXlwpY+gmoy0cXugjHGNcHpvU2ee/1h/bq5bqJNljoFeYpyQhoC4dWaxeHCmcXRXRaI5xHhuZpBEknCihU2Dj390cXxncF5Utddpn0KHfItOu3F+t5VhYAeGNmJtr3+qq5yym1OZAbhtL8aDbGJ9X5paUH1lpKdLT21cgM5PXnODkwp/gOaHVY6Bx147IHKalt+slHN4miOlpINLgeBMw4C4MFiwsGO4RJxOaJlwa7G1kC9UaWaZMKdoZ2OCx3NmZYqlkmhFrIZLI1+TjqBLEV40apRSobSgqmuAaJxhdVZvYXPQmtWNnI1t/3JzhpqbmZO4RKuqurOVj7xdonZFpH6JOHGYzHV9pKljgXW8k1+fgrKBl5OkiJiIMI+ohISGmoTMPKeTdzmJf21lenx9uG2UhpxzV2hnaG1fjlNRb2Wfo5p7wyiGgF+QbU+BZU9UjLeXjoqdPa5hRUi7T2cqy3G4J4KYpWPAiWoVPUSkV3FbkNdJY8kpgCY5wU1HTDDJbfJfnnJsW2hDmoWaZ0dksH2QIHFOsU22coOSbTnUnZ1aUFdIdIsnqTgvyntOf4JPsKZBMdylhIrKUoOrkmZGN+ZhdFNrkqb/YZB1Zcw6ejGhu7RjwKFmh4nSoKNkhohicoGZnZdaYJVihgGCjHh/c2ikg2mClViWloOrUWBdeZqXXORxU89jcN6QdbTOh3uJdCtdZE6MYFyIWm9jmIaZe5x6c4iuSUWnXpR7mlqwfdWxhHWhg5BchZ2ea6p9cZxTm0Vt0n9WiSpBZ1+jHZhXOXq7nDKdiGdeQ3lYhnO/NA5Nsnu0qM2sle1rtbTaP1ReUqpmOzL/sXqUTTa0nHC6fJ+LWpy0oHDEiqtWeR01nkGnbq/EVolISH1O4ll8vpRpZ8yYi7WmRSMtkWFaURipHZlUSoFMOxQpU8lQktWAqVdpzl3NdI5fekflmF49VIgVnnuPFG2RX4RfnyxqprnTiwFoubtCbsgowMEeR0XCMIXURaiyhNYScnUeTqxDnEqeUoZdk7pLyUcqUoyVQqJ9xXByVHpJmTO4aYO7em6ddY2HflJknpiqr2WZi2hNXUPISOS5wqzufVBlgWwwt22b3YxWJHUnvsxkWi/ILHZ5avrFWDVOik5TapBhfT2KPmKIjIjATo6Gcl6urJLgmKiDcXl+rXh+ZKiNiqOcd3WUf3Gua7KoV4yZgWSqZLhfhVZ/aoFdeX9v0ahgkoaab2ycoYqjvXpZ2SFgchh4pm1AaLN8Z2ZBAZh0en12ez97pq10sXmdJo9PVn+RcH/HflLSXU1TQEJ1gXKTpMBnY66Vpm+jLaJaYIGfJThZZnZwN6yfSLlrZ4vKjt2HPNGVlGhdjWtyoZu5jrGpa5qvo211kHaIb5Fe0aRYN6eBeYuPNaBlg0uGxGD/vp2Og5xrwrhmlqxlipq7ZJdWY5xRw8GqeciGaGm2n1J8cI18f1RKXah9PuR5j1leqH78i9RrjKKfPULK2IQBpQzAk0SqYS9TfXOWTXBNdVByZK9uedFWq6dyhVpUWFo3JY2pxLKkv6+PZ6yiunyf4HPCV2B5s5R0SJp3j0iLTs+GbmVxaTvgMYeAfKIDtHOV4JLKqHpvLsp1mZ53bn+gkJ5aPSt7s0Bfg5w9oEB+gFqpe4Vvs293O5mATUp+bHePO3qKSXJlaLSIbJLSjYdhhaysrU5BNUxfZoJolahXfmNznjPOkbGShm2KhGpqnFqvYVp+eZGHmJaYcnCjYFxjeVeHR1W/hK2vlXKSb8p+XZKdhbyYjJyaoLSkZraNsTN4gJZre8lB/3KbW2LMXZt1aVF1sJZkdKumkpJGo6VJAYBYnUyhb9FlnWJgd19kj4iojWxoqLmLr4l3VYmG0mhtcJJ6KoSAl7iehnGYr3WuncmjeG+BqXnMo61vZlp4wYqHnDaHlIqayXmyXbC3W4Bvdm0uU494ZVazcVF2gW9/jmKahXqRWoo2eamRdnJtgHGOc5Np1zyabYR/eL2Kki1ztrhrAV2Le0R0o2p7fleaOmKwYMSCrFdwLbd2akaje3I8F4eHQ6nMOpWub1dWY2Wyd0FjXI6ngVtumpO7gFotco50uXFek2mHUpeCc41if12wnWx9Y+ZFuXief3ZrbraITFtdYX+DYX9/jM1tjCCLuYhqZ0+7tMGBnalWfE2Nr2iDlYxwjKlqanN7UsxOtr90r6HMa6CAknKJ5ERyeVp6sltbisI9gX93slKhdZbtco2NZVKKeaR3x264nMKsuIOth3OdaJKAbo0BpqKaPZV1WMCncYExSWqiYGE/l5Gvpbe9S5J3fHN5ll9/b1SBwHJ3prEudII9bI96p22EiXF6ec2knAGBpleVhpBcY45SkKW2fJB0hrSdnHhWlHWolW6Dn5F2eUSyYoWZiYNMk35ajqqKYXtyQIJvsnyMP3WCxGx4YriRh7pjcWxsszZ3hbFnZaY5gLZeVHF1gyyOmm9nmrgrcFwzgmprXp4zoINjYHyAVYqdjoeAnbB6jI9sbHidhEGAiXyHS5eLuHbCr1KhtW9um4tedkx1wGY7wYRNoliAqpk6tSGNc1d3a5rCs5hHnnReSKaFeqOOi4BtbZiHVMUBa5l7mWx5WWhIiL5quVyDeHGZc3Frd46jgWvAjQduT3+rgUyMoaCbl5SXcZxXUmNQcIu90Wxvd3+vkJy9lXaAjZZ/cGepl2xbfHZdNkMbSaZ1jUeBWGxbtIWaVVU/dZBOlD+fPJhHZGSgYESrREG0akKYiih1jnV/gJiGcn5wMYWXaLCRdanDraigTUUnr5WL/5+jqIRowoxhfqtp7dyfcGaRQ3RxRK6am1U0ojaCwbCIqaCndLiWhq2LfXT/lXxbhGuoWpd4Wlqatah0cdeWmJSZgnx6uaumNpCSybhJaHRvPlB5ZWXTk749p1uDRYZckIaAopWXIVhUZ1BMZMeke512zpKXPHlYuVOVebiLeZ2BjThkZnWgeYuHilWBeX1oQIOny30uY56NcXZvSoScWIhtghNCg1VxgdlMWlZmhHZQop+EeVCBjl5jY9mcVztrXXrIuVyOVcyehYClWnZ+emOvd5cot510c3+Sj05ShGZ3ky290H9/NqCsscx7o2imiWlogXi3YYKynnGUbHZr+GFJjmOZbHU4ha+KnpqVx0eEkU5jtgFPe2xneXVckJZyaGG7qcpQYTM1mHBWwUeaoMy3mZ1NclN2W74nXapxf6BmRrVeE5ABrJN4hz0XwrhSa96SQ35Zs0aBV1hqRV9elaR4lplKjMxhs6da15Oip9J1VpZzjKgb73ayrJrLk2OjaoaWAo0wbrBhX7agl26QJChhLp2vR5fHU4A9uJpnoZCmmnx3iVs8soxLSHVzfoiLf3dzan5QmoxwNXKNdGxNe6KYeXpo/0lohJRg0Wh7fJlcdjWKRVhnl85laJ+FdOt4n1iSkHGkd15ymLFudDSexF9oUk6KUIaqYnZ5imvCgn+jcxu9iJp9eJCPeVaucm6oZE1ih4mJWaPXaT5ka4dkXpZSNl9zfqh8vHJ7UqeqMlR5tIQtRF7DWmJoNTOOlWJ2N687WeNUjmaZdBgslc9tZKDEqCpmWQKFl2tQpT0rsXHTx2tj+Yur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TIRtM3efLX5/YzPLD5CCtT3ALHF+bHeGUIW4qJWy5mqnaoS3Zqg8spKyl4DgUFxfmmqydW6Dl1un36qNrGKlEeKBzYioXaxWgpKiKawqX6eWW9utjFVCU6hxj0uMRqZsVb0lzkhlTnx5X4Jjypl3sI0ykKZwkaD1o3txs5J1vpahXJKBTqZqcplpAZOVh4ZtXH5t2lM2XVCTaaqNklhDaG+BUiBqsJScdK+BJRN5c5uVkqNNZ3icUolZl0t3uGSCcHSznIxwPopgoHffoF0pPYR7cTHagYjZX3OBWIR8ZpWVnpNxsWiGVmC+XHxTa4X/bnNFcYBqnGFMb0tLap9iXoZ/PpWnZlKPWq16ZaaDiHxReZBqcLmbaJJZlYynVNp2iJmxjcRxjHFDc39+hbGrNyli/3ZCW2WNUo53XrlfcTlilqpmVm6SfH13opVXep6Mf5aDmYubqGCLi3hXoVGyraCHeacUZnOUe3RrfmhncJyFPlSJg4RoYpiaVXahiHanaoWEn3tpezSWcUaMIYl6dLl/HZC1lk+FbIOReaBjdZm9q5O/ujZQX4GFiGhxrlBcVZuVZnB0vW57kaN9NkErVXFif4xalIhGr7lwrbW3jY+Cao+QZZ5jq5Virstx4n16drOTkQGOgTqtLXx2jw2y5cxZuXhvXoWcTMVQORZiqmeFfcytwk5HVoVTbXxFmXL9sVJzYpJ4jIumI4ldkLGucJagg1iLbKVvmnBLn1IfZYmEU4ogX1nZeX1tW3t8Z6tcz4i6Xph7XPalkMl5hHNwQqM9lHaOe5JGjY6WOamUiL9vs1t5eaWFWn6jt5Fao9R9JMGWhUWyo315ao0hirhgT454l5F1fFSdRYyXhG//S6pSxGVcl76iuq5oYdWGTGrczNGRn0VJcni5hnhzV4iMYL8ijloydWqwUCKxl33Kv3OGVLttpy6wV2qfeVqTP2RdeJd1U2ttRFBRWFZwe1evoYGvZ2X/3XBuFIq2lbK6R3uxWbSbmathlKGSdmlWfYRIV2bbWoMqEJRtZ3xka0+Y6n+jx61hpctDRmvNOoGbO4N6oGu1Q5GYn2wwlptvM7XTjEqATHK8dYyncqx6lY12RIhqkV+imlm2T5FpgsuAeQHMl1CvtT+SkLuUk4Y0Vnhmc3F2MYOqm3mafHaJpEJuybOvg31yn42YmNqeR2KEV3ZLnLtkeV5fP4SvhX0ir7B4c+V1jUS0eMtD27FkmXp4dU5ap4KLX2R4am+KT0VdZKmCa2V8coqfw4Oya7RkYTmAL4+lTJVKH5SQVXydBG+6MrFgodGUsXOOcmG7cD5qmaOuy2lNrqgGgXxhrJztXV1vkYttQ2teW9dJXo6FnKKFKl9aLZh+WolZ7ojQgpuUTnG/dW5K0Ux/S2Wij/+TMmpVN3FOh0WCXqfIVa3uQVWER4imRkqITVRcjEyYb8eMhleea3okXoD/TKG9L2NssmmKa5yM13FZiJWQy5LQfn4yX2hwkD1dnV2drXCZg7V7xMKlkmqLe5+8ZmSwcHxEQqhMXJF3cFM5j8W2U2J8eoRgSa1Nfqutk6+xx3KWkFHgR2t6sK66r5NmbSWNkai4kmeKbTyrQoxGSTF6l227X3Kamo6mfL8xqH1yikELiUQtaFN5gnEQb9IyZLaitqOqvkOXuHhzc4NjuFCqIDi8RH6pichHUWl204qWlEZAq0+Pbo0aejp8AXhjqolZf6JwJbhyOm67p/mjv6i3UrhjfnWZecGGwmGCd8pwomVEnk9Pt3s7fEyvRguN9I+SaSDHxc+Ed2FnharcfbKvNWegaalNJWu2W1ZSR4tyfEWgO2CkmqeFVUuPlx6gfHN8sP/blMXMmVt8jhuHaV9Qpz9/rYyJYZ6FUXhjf9BLZ7+wlzktdZ1PRLOKYkxjLIZ8yDqFnLV6Q8R1KYCVO3lkVnFEN5gyfFF8Xq07qaiJeot4aZ9IiH58aHKHrnx2k3hpc4opeZGEVo9gkzC+S8aNdXBmiWhoZYB6b4ujb9NwtYBubl14aJOek3aOlpeQeI9/fmR4b395ea2CTMVfkJ2GyY5grIWJjFJhXG+Vp5fFiIxLoYRqkGakXFCFj3xVj4pxiv9WmWFic66OxlbKf3SlmFl8onVHnYW/t2gbhIZei3hnkJJQqb6XQoxmjq5i22x/eJxXaafKVNW1i6R7bVqYXXdlgGJ+joK/Ym9isH5qW4SCpHatfjFKnVCMWIhajFnJZ4ltV4lSAX6OooRbZL91SURrYXihi4dvq4poi45rsn6BjWlKrlLAujvXaVdDiY6VsbsmfoUBk0g7tY0wvWmGfD+ulGZ8y16jwGapfFdTWIeIP2Vzk5BkIDRbqplhaHB1bVGRf3V61Iwf1Hqfd5VGjmlmRmaJOETkkqKtZYeGir1fqH+sNnedIVZuraLtcJ5FfpqhSzB8dqRnoZVglaN8hVuLqFy0bUGiMmFflVSpdbNNVslscSOBlWqNakxdaj6YtF1dgHY2rGpQxDxk1qpjmImQdH3HRUlzXHpXRrJ5cGGPV9lU1HrnEVxrj8h7fJhKAYWOfVijRa7KG7/Nn5lQPn3AXmClSo6edqDIc6DIiGF4X2x/N1FXeoWQjK7XVHOidrFVr4KRdm9sT1FpnmQvb2KOnTmcL7dyiXhQgnqHa5Rls81UaXRaxln6ao6zh0CYrFNRpJhxcVSHg3NLYJx5K6LPko2Jj4/FeVpDi72m02GAvHucqqQJuUp2I56bwnZ6oIRvlX18gpCGRpOUuYlPfBh1m3IBs2EktKuam/Jjn5t1lk6Ko56DiIdaD8mEhY69p7eQxDuDlYfDcF95P89IWVCBeWloaElAgcWAeyBuuI13gi1wfmuEkLWhTXWDRKWqxXwrPJTGdZl/jopum3SrT02MYK1Hj2BkgHOvLzyhjmmOm3CIz2l+kmmFiH2vif9QW2uaYWi0f3esdVO5eENXbFE/kGPGkWG5ZzabL4JDhH2rZo2Sx3+Xp5SKjVxqm1Fkc3GDcr+wi1xIOE/QXHh3crezUYCLe7VtepFVxm1Yc4mIc6h9UOCybIOalVZibmpsgmx6dLazr4axuEj/LLRnV02Ubsijf3QwMayHUkpZbtCkl2ioTkOjUEQtbknIlaeWTFZvhUGlZYy9Zr6VhWyVYDh7QYWY0CSM1bb/S22TiX2Fdb1/N4Lcw21nTseaTrilxjOhwtJjkJha1HG0ZKZ/TXeudmR1u6xSdnmHgVd1uFlobuS7nuZwPml6XGhQqoDWdK1cP65POJltYH1vLoTDjsoLtHVNjFNhQEc5Wr+6a32fMbGLcImJh02jhIvFT3HJeXIpv2qBZXzX/6afJ5S+p7PStVaQ182JQHKZQ7pqUqjXWBdwTak+dHH4JFNda5eZb7ach6rYomNTqZ59OoyDnyx+lcKss6GSgLK3bXiAxbR4RTL4drM01Mt3gR1kdXShcoIY4pC+80lMKlmIgT2wzVZ7waxrJGRUh7x4joeyiuY9YKSzMU9ypmCfSaBkRLcuufFhaFqeWKRP/4QCm6X/RGxkoVJXaUFme2iUJHiSyr9bgeDXp6BydYM7lU1CvK+BemawRjhEiITOXMmjepqadzPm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al9S0rqSh3qcZ6CnXjk3RIewh4qAb5/DjH6rvGJzjqWEh2eHvrFnZMx5sVmZXZ5zos8mRI2SwH9vV4R2ToeEOIK/gWKQW6xoWI1PgYdwV1lWUqqFjjxRVmxjYGlZsJcyZjeBWIyda6OUIGFrAZ6Lh5WgSLCyyT+DXpg+3yaKVHY/apJxd45rhGeBjGa8Mk2zhW+ygztakHljarxcTUSoc3h3p1nOkZRNn3adWYKrtoiMpG1dAWmaaYaComGPZqqVa39prWF3Q3WVknc/Yoc/l5t6doiogmujhJFomJisY5SgcV2cYm6XetNbOmWRX5F2a4qyq4Jcbqdwim6jdYV7bmxklISiL4CDIXWBdJl0u3mNjJuTk5R2fCyWr0aAkWCXm2+juIloc2uaW1VpkpJdiqp1RWujZ6GCYYKjkGunjqVUl2yhkqGCpFZBp99OsmZ0VohtSZeGaJqAYXJgWMCGjXSTfs2gzX2jh5+ZhquHn4NraYB7h7tmnYZwUI9lh0aOU1d7entdnpNpAb6gjmWERWdE5Hite2OVd1hzhIPGtQGHZHRkdkFyfEjUZma4gJJ9X5dJddesnqhlUEmtVFVgVZ6uJpKIhW6zaUWZs1KoX3GOrq7FwplndGKudutttn6MrXaUoT1oiNdxuGVSb6lidUSKmX5sbst3k8minG2fjIBhmaaYfZyBnF+uc12ByEtLaRp7SkB8R218WYBb1V+4rM2Fbn1xSH1Nf1nUrKqcDYDtnLWicaa4VZJg1NOXy3FasGhU0gGGS1pW0zdDtlapxqmiZpNob0Wfdm+Dpc1hbYRRTtR9m5hzlm+UWW+nv6SRm5flUpArY6Foe3c1ZZNQWKNlpsE5fMgxUXrXtpprYYF2GUEMpGRwtfmekbpromXKbHqBCBNlSmOU0GCMgqefsoIJdZKHyka2Ur1SYoqTXHrEhn2aiJGukInVXXRbpXU3TZ9ASbptQ7KQS4Nkwo1icYdvxLLYjKRfdqfDsXIjeIiBRGKYgG20cOxtyYTHTf+BdY/TYWQjhrZ8bDTKBFu3jG5+s4iSkUCvjjZRlmKqikKnmo+XhGWlonGUeUV5a1dBiJmQaMFltXZiw72jdFGiHpfQuHnOo5RUe4iwaXqG/22QcIJtaqhkhL1Cz41yg310ep+kYCGZU4WEtXKaVbM8j1ZmZ1h5hrqFPWnbZGuqapaQiXqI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a3OHmZyslG+aTMZ3fZGqzaqLgZ+YjU6NeVp3rX10m295f3J4eICLq617kIB9l1OgnJOitImPgJmWaG1xkYtjeGaVbGpfcYKZwHWHfnVPknqneLO4eJJddHFtdm1+bYxmh3yQXYh0h5S2lGBneKVvdGlYAXaNvmefjpdkXqdljGOThFWFcGl9nGuaeosndqZmh2pLf7Nnk0lQZY8BaYFYVnsoOI1fvYfQypCYNrKrzplRJYGJS2OdyYeLkGxbcHqTho2Bv5xllsWoe6nThI1zz3SVgotzW1RheYt/ZGyMqG6eumJRY4HNTG+BkIeOxnkzPEqBaF+viIZRZ5yqfb5/PJiIm0Sgn0XDb3fHOLNRdpOrmnZuanx0dDuhtHeBmY+MbKhjdEiwsJN8R21MtFonbmxzUYdhfG90nXhsQrecjYiHj114qLWxqcNp8oK6bnBkm4+qYJd8b3NxksVzhz5wcWOcUY17a02CeH6EcVtmgKx0eHfQnGosa7quAZCPa+mHlXd1ipujYH+NhYuFfpiIamNBhoJ6W2Okno+NU5eoYZedu4mIUWKPcb+bpv+CYJtcbYJuQoiZc5Kmp1+EU3Vw0WF2InJ+YXxlYYaYar6ShDmIXJBVVpdpmzNpgKOArjhteHF5hllBpdmWrW92a45vZ4V4Z25/i5FfazWRiJhVY3BehaKZdKFumIlsjHuGmLBKaYueF36kVKpuaqp3aoZKhllqy2R5d3by1FNjfqLFXEiVmptpzIGgXZdvepCxsx5Uf5hWZYNoSaiLYZ+TqI6UqH7Vp393XXvBMK4tlDVJkIKer0lBjpp9s3Swcnp5yYJvj12zVnVurYzwR42XSTTNoWGK/55zTm+Jn1eZSnlCqLaKkz6eglxxRinFutFuXU6jzNV6mqfSVo1MPaxWJV68ZnvPf3vYQJBre6xTe7oNULubUHhkqr1nt46Xo6czqLxtFooBQjPHXFVdyNN/fsdZtY+TT3N+m49fooNfUE3ljl2vy+uafJeoi5eSWpbFm6K9XqaZk3iyQavGs2Bzba1+j42tZ3O5gbpueI20hXajdHa5drB8LVtoZmSmbalLV3mJk8NimmChhJBrUYJqlzinmJagav+TvraFu4ihmlxBwhVuRaN9gYCvXaGCdoNfm0CFjX2Ig4loj5R4Wqh9h3VmZSSeUapzU2s0uLKIfm98Z3xGVoGDm6Z/f5t2j65lcoxjQ2+M32OOukmrmDHEnF2gq7mUs4WgZkeCe5Ga246rhrR5qIZmm5ObUI6hfdabm3eerkV/TaiGXGpyioKaglGXbGiOL8dvJn60hreIAUlUj02dnMTVtHEzs1Y53pCAp1CPbKJFVEa/lnDCbmWUnnynoFysmDxfuJKWqoF9QqK0MZhNiVeRhEmy3cCdQtKAbL6tiGCRnaqALliWkluAK2epoVPY4Hj/lHXpBKddbUOvbpDRlGt9e31eb6vofLG9ni/iymhPsaZaYmaEn0FigV16dV3ObMqsmp3NlmZQsU6bh21+k2FTjyTLqGOenVDIhwOfiE12VLWKXya4QKSHcpWUbpJqm5KWqYtmmo5ykXeVnrJ8cF5iS3eJcISBjXS6jYxqQXxEXaSTw3+Ulng8bV2JerF1hllvuk+HZ6yYs75XZ5yro8h2pFeXQTSeSI+j/6Bycat/pZhxlU2UiHKlV3xNeIJ7k7MlvI+or455Rot8cJhOUORfsnlYg4pZg3vWctiKk67/fGhur4SCsncmY4OxdJneb27Ji6Ivq2mY8caSYoj0jGGqbkOmmLeVu9Larn9snSwuesN2NKXKvaOKmW9fZpklZJtZbZmPN2B12267d+S7XIuzhErMYDyek1iJI7lgMmGvQUlzcEi7aYqvrFmQS12MLapUjl5QcMB61HtsoFuEVqjmfoyhPYmzwnWBhmSWd8p4WXqarYNdfGR8fLF+nZ1s6liQb49qmneQpaV5dH91blWjhUyAdFeIc5a6qZB6kmx+lfCEa0vyhFSmfJ2Of8V2eXWcb2BjdG1Oh2TgZJjZlVx5aGRJ/543Y5aLe62sU5Z2l5Zgoklia2ZaPl5MVEKXbXajrH2v75J2ULqWfMNjv7RXW3hXDqc5hVOPqZOIQ5lnicqQU317VJ65eFRxvSmvWUWSepx9chR8TzNnrVhzq3Ghb3ucYJLaLtW1sEjct8d9QIVcl5VfoHM7e5mRpUk7R7BwdJaZjo9UAWc+a+qqhq9sbXkkwmSHj3CgQrkEoZiSf55eiJtadq/scaakjITMhLlsnnKXimCGbHWbrYVwW5qbgamKdZC5d3CRchc0bGLGaqVUplZrYLxInW9De756mmI3U3iz6I9Ru9gvyTxLW3qzVoWDYINtj58xerRelNGzqJF0ni6gbZqYg6zPgVRl5Z+uXSE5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XHKpXOA3hjpvmFSKYbk7SJJnVno0dCObbH3Ji99TlLM+fGqTcGSSJ42cwaV/pqts1hNqYfxvTs6tT6xUd3+mM3Ud1Y5ZdHNtkytljGaBwJU3hNBiU3dJn5mliV6tZod5hXBblYT/pJp1sIVTa5hAnJCrZ1dancZYmFd1bZyPmVyFtneqLl+Zn0pZV516ld5limKaz4d5U0yOvJHMw6qZQv9+eUlYcaJlgn+q/YGfkDy9mmd8hDTDRrxiNXiYlVdYirlSj6NopbN6S42ORp97lXV5dnvMPU95Wo1yX4iIMmWyv0yVrXagTobEgJyLWYmqxHlKZrtGZdB7zThedGGFdzSCm2ZKK0I4j1W4lGBybLWXo2PnUI9XorPHfJZgbG+3j3psh3V1h15/Ml5QcW2gaFZ7cK57h5yQWmNdppFjrWZpdFaKbpmCsmP/mdyPuHGrTUa7pKKRhHCnVXFChpfgXT6sVGt8ZWB4YWOTu3qJi3hdiUl6h488PHiQf7yTR56BjEBVMlEpeIOhqXicT6lglXWDV1VcoGhaoKb7kJaKFrFnpg+DWHlHv2iQdolvk3V+XoB0r/J+lVN1aYBmYWWjuFd+oI6lbFNCSD9ysYFmjomCU2BOm2KYAZeMc3Zoire+V1bCZUBwSVOOlid+f2RCoKO3i5lydqJqV0eQvbCjKiCaMRlE3ndjlZWSanmRMGwnu6iFhmtLeNP/WGVUYKpqgmxni26JiaBmiIKQb19AXY9skB93XV+Hlo11q8Ev6s1cssFtsh1jqGF8ll6KkHuIdXGzaGas05o6nnGWJ2VIdYml7N6BP5PEyKzUtqaUyVieona3oqibzpmPm8BedaNlbZN2YIh+bZyZb3V2upGeeqV+hlpqbVkikmmzaIBndEZnlYKTXH+3WZWFYYJinpZJjolDhpljkAFsckOGWYJ/YHlfsaasXXaYp92Gc2lbaYV3dkx1P1Baa1uXfGp5nIB2dpODanNoXWZGY4pvtnByeGKpYUbSeFlcxqA7emWfe2XtjhdlqmqAk5RlqZE8Y5F0jTukP1ZlqGuWel5mVmWRRMJleG5sV4Z9gJwJf5VKM6qUyJSch1+dwoqvdnvQlqXVmruIjWphVnVll5uIqFJqpLrCm2ygv5tYF6KSe8pph/94g2SgZ02Yv4V6T6Bsbl0nb46+gKJZdMnEpbNd0baOkyNzlreIE4qVr5bIUIqzkUNxlaExhI6TkhspiWnK0y59cGrcv6pMDRJNaLOPj2hyM4yagzqsOmNJQVQ7j85uwVWFNaMtI6t/TILAaIf/gWwvfJ1SrzOPiUVRSLo9THiAOsuLQnp3jm44fcVkZGVMoKe9x7I2euuOjW9/xzeafXWSx6VrcXCXiTV9Ws67jjTbcXUwR6lQrHkPzoquf5yKa2KnoF56if/IL06/JYCDnKIvuoyenbDVRZmGTcZ9o2CHd6+wPUlddlm3xkdIcIKVmn20aVBSZz2KldxCiVyq9IInmHhXgqeMJlBVt1SvhYCGccVufQ7feV6VgHR9aSGSh6hexIVFcIFsdY1weoW/P3CJKX9dmyGNamZIeIVdgz+JULysaXFNS7/B3Ht4VV96gZaQqHptvnNcR2ySYq9Y23tWT2d6uaNtinB5tVh7a10ffOJVZIN8uYZbXlJWjLGTTreDscJiimeYTWNOP6dZestqAWW5urBPcWhjn3ysZYhVZ2K8fNhRj8WRpZujkMiigI11xqhyPZo7Yl54qVJNZYQ0VoCbnIFiLUl6VsOGW5zD/4CLbVNKokRrfeItemKzg42JUC+hemdx5G+ib5doWGSeE3O0bqhDcIPVX5JYaLGSc6TMapN4rn+8lYd5K2pbl7hzpYd3KIYxhU9vo1OKk4bClHVXbVCmi45kZz+TqG1/im6NqZd8dImwqpB0yJ//bGZ+fVa/WJ9xj3GZnohN65hkhMGQYZGhbG92pHSceLqlUn6BgFpQZWK1lniThjasnnZmeGhMa6iPkqVglqN/fqpeW5mJVXSLgKGWYkh+kp5RsXVOWHxgepWCiGSkoKSudIV4isai036DP2q4tLd2fKa4vq1wjoCoMU+cspWcVF9GiqaDiogBG3BIM4xVVS/cnGNOVJt0zEGqifBmX4yqgVphl7p6I2KUuox9h3FqXnd9UVrfc5GbjX81j0h2lt1zcrCl9WiRzIymVt6mpj0vZXWjzmt1aIG3faaajsWsqMyBoKptiHRIKY+rW3ZDc2ZPpoYyjWxpncugcZh4U30PoyJmcJ+Mg3ijqIlLd3qYf3V2iT2KSjtrecGeT26rtVnQXlPR4YJorouLvsSBLpeAkoGLkGGGa5WTriKSdf9SY3DOJ3qOjVmNkr7Lc0pienx3jrebkHFilrx5c4vKqYF8gpABZal4U9tZPmBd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PHp5srxwg6F+tp6LmZh3loxqE0E1LmUiI1FM7qyBhj93m46DaKatoGVsc6dQVW5nMYhDzncae1UhZkt5xH57YZ6MUZKxdzKIf6bsGWZuknUhfqnPmaGEG0c9XFCGcVqqdLqXaV1xhI+yaY+nqXafTIFxXLBmd3yJpY+LYIOldXPWvX1yfcqQWCaEhlmHcrgwcd1Ve7J7zGFHoEa8c2R2k8tAd7DMTXKalSA/n5oBtl2zbNjsnZlnrCmvdMBka01sT9yBSVKJj12HaHJsgKOOKWxNlFxoeGVjeojCbKqVed2kwFyPZpZSu3p+anJnuHH/yhWDXX5ikrSNXciBhaSLbnFQdHM2gl1sX3+Mw3tHL6GRcXKBqfaoQ56UWiuUnql9ZpFGk8Bwfo2Ok4Gdd61KiGBan390e2aNpr2Zv67TNFpmcGF6h81bjcbXr22KeJOVSpCNiY1cPqHhgXyKlIx/WJGPSIaPfK9oVVagQYOcfnthn15umLqRbY6LrrZtl7lXZ3fIqrB3nopqjLRwTZlPY4GymYVxgUey456JQplk/3iPV3xIRYBsZFFsf40UZlCMgod4h22aYSuIY2aoilu7ROlPp3luNKU5jKJUdn5+kIO6jyp6RlGacnyCnJ1YVnBnos77yo/NpJl9yY+PidCXJ2TWk2h4pkjLpk9jpH5Ubti3Yr1jfOf/kWFPkFmeNcvCX6WBcmweOoCRY2hCUJIbwE9Zk1WlQoGQllewjFpDvMmNQ2tRsFGXnYLlbHszh97CXL8teUIpVYzjD4WfTo6u3mCdndBuV4A/kTVIYVad2XWIYJRsipFRfHdim+GCjG21gnaCaZGDUVR2QVx/05lTdsh/Rmp6J4JsUII/jHWDdC9Xhnh/nFdkU52KhYvHrdCDrmVffoOGqcXiq5oSef+1kYRBjl6Nf49tcGsswsSGgU13lqx4d25ymX6O15KIfo+mTzCVrTiIpJFYfGN+d4W/hmN2P61yfIpG6raBd5u+isJJSK1ygrYfqkRa8dVYhWUqbH10lyWFq5dla6CBsnaKh5R9pXGJoQHSbqOdn1lXW0YiJ2/tVo+Zu7tmfNDVUqllIVxAMTJwiAloVVl1OJOObdIkwZM5wd9aOrj4f6REmZGyeHLkp5JmLkG5geZfeoGNhoGiXUCvdNR3mXqCd6C2Z02El5qStXeHfm1yunROiy9dd35ymaeyZsD/NqGWVmRrQbN5iJxNdpRgfZa13EVbP5+ZY6OxuiqthWWdsIdaY2W2cpycaEQ2PYfWwTAymUyoxcOXq9JiuKvE2j+4X9KTR1ZPbuFZoT46jnyuewFtd2UnZJ+Wd6FPgY06gEwyoWspg7N/coWXmzB0p7duXHOMmCG9kytgbI1K4nt7kZi0wXtYhjKJVDfTfYE3s3aHxL1YjLCqd4J3kY9yx2miWqGCZFeMxWSUkETMjFvDPhhanG2raZPAyJG9maugiaiLommgeOGPJkS3rERzfmNQpH6rfcBeuTyVjYE/e0hTm719a6upfHiXWGF7c2NtaEOLsi6neFyKimqfU7ZhZXOw5nBgmKVlgXujdjSOR3GZorOfehhnZJF2TivyZSGkp6uPxpZWoYadX1VYe66KpkjCf0sBf49yVqyNrlSvmqyJcZ1GtZDGX7dSTu5BTJuRc2xfZYp6a32VcpljmIaJgndqrGKEhUy0aKlPeoR8klV0TGBwjtWki6OOkIVtQJd1idqUgsBla6DBSoyQRXOvwIFTh0GBgrWUWmIZlnZOfZ0sRlRyaYFyw3d1dlKDanytbGpbqYmdhr9GnoCKkk+OAblhx390zn9jhZFqnICxb35IqK+WZVx1tHt8pJnBXTmEf3SoAShkjl9VnE+0OYrJiYWCacO4va8Q4pSQTE13Z7VpH5Knc1PEq7w/cZOyopaYcUx1aK+hjX9Ibkg8l2tmWHJv/DxlZqlHRY9ldEZYfZaq2wa8Z5WLvoK3zX9VT6eIh5E2ZYjRm6KfmIaEV4ybnJo6nFlZdE7/y0upa5Z8kH+DaaWMi82xf4J1o3hTgpaJnYVtbYeTd4K5mmWQmXmBmHFbqIWGo5+fb3aZhGGfmoGOanYxfWybgnKIrTuYhIyHq6LHoXuKe2mLYHCVcXaZtF9aMjOjs6herKyFY31YeWFqdn96lJpzlZR3q35IQnecl1kzUldzdoOBgrmsh14uhUlvjax5iohMcZ6SdGqAejmIbnaJY3ekgwGPqkpPoGJgyl6fjouBecm+en9/WXqPZVBlniOKy1rQhFOYWZjEQaa0Zpu6sMFucm6IkHh+gJY7PYi3n4WEbVvSkIdicHiadFONo7Fqf4WHclYyeGmJknRHkVZnhs6njbl3PKCKdZB/qLaFLJhkt6u6XH5UfQGAkVuTJWlhvH2fuILDh2xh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vr2zeWmbmK1byEqmmVBfro22XVPgqp+QnkZ0XIZ+cbLQkF+DsWqBwY7cdVqzqIlvecvTeYEDo09yQ8tacztelV8zWCo4vohha3yDg6xyX2JzYpxqO2ZjfYeIrVRGU4WVlnGiqLyEromanHuJf4ORPIGDWFqGcY86dGVSrJeIho1mtYxgoIIBxG2+bKiOX4ujmUthhX9xWEaUqI9vUXhoTXrWo1qWgW1TgnjBqGhSs2KpUXlyXaZiIMuVg1udsiCLWKR9nXOadskomW9KXp1NwUpmkJg5gt1qnypXQHWtZatAnI3JMFticptcsCifhC5qNmySOUOLd2FPT6OVVH5HNJKUiXOeSmGEiGBRbZlx4IquSLCQbkaTvs99d1zioHh4s6qviFxdeCN4g4OGiWrAqXNrg25LSZ9WlkuZcm66V4H/sJh0jmWOeF4BlIJ2qPiftIqhVI1MgJJpYnlUnW/KrX+Htqluc5OtYnDahZy4b6Shjoa2cmyjkp1SOXBptLVEWIhgzH/KhHAvzqyhq2hna75pXIxWfxVNS9xIjYKDneJXp3WBua5Zjm1bRSlnhHujm3xtnnqIMXPpVZp8MHRhor+KXKJyrbUml5/If3CON9lckrCfbY6jfbKOcCBjs0uMaoRzuFmNSot0bXqSVKddholnRr2XWmBAI5ItN4Hkhq66v5BUhX12WT1cTM2tp2VuTqMjdKNqcpa50XN9eGOfwDs4gaulSXkyWAG9XmSLh4mNmHOEe1RbqiKcvr8upuCmdHBpra4mnl1s5WFPp1OeUUYFpVNsVIth5alLzF6KvE3KTYaRf4A5VbySQKlLQ3qcs4WqcJpCcjiqeksut8eJfkdbmKOmPKWpemuocNecdn6P32ipDKljb6ZopZmUUYiDAdiPu3Cyu2im7LRz82+cTYGwsX/zNXjYUVFYpYinzD68V4VXa3WdZdWJmDNodotte1l3igFg5YXUuo5HT2fNezyFKY1beU6na3aLH5jGcHt0xL52nA9TpIGgmF6QVIkquZy3fjFm+2xjZZpyJ5aSmaSGcYHNp/uCKMp4mB4/beJHuPNnhk1GRC5vijhdmXmVhiVGWpGuiJxTlF6IwT9trZGmpZPeTH2hNZB7/602ZZXdUZZ61GqfqsFMT5ZnqWlLN5pshHDKe25GjHh9s7p6dblombO2aDQ0YYwgoKFqwmeglXSDn3Fap4WamGFZeXyE7rveh22aiXZUO0UigDtIYJJ5bqmqfphz256F3q28ebSffDxuvo+ahYhDkYeBESyUw7JifHhluuOMiGjKW7hWdzetaJStkmqfe2yEQKliklKNgYvCeGl6sZtttU6CV6ArwzGpiI1/hCmoSJ2nP0WI/4y3tkMatYR0S7F+qlSGUXTDY5tVH3ReoF6YeKZsfrZItbl8iIVOpbXjYy9/hpFwrUFXaJuNpeWThlJbk1BQeGpfsu1zn4TJ2nU8XVaeTKqfzHxnrHWhnpCORHti0EV3hXiPgJRZZ6mnREyNg6V+QJtjtJeTqYB2ZWwkP5fgVYCncYuSXjmlmVaqWobVd8KYRTljZH22dJYtanK0b5KvoIVFHHdap7RfabF1nJl5aHh9Z1uKu1KJd7mcTlG+dUv/pDuFv39iqTou8miQSZVwvYf/pHaLSqq5Y49igkHYdIhZWT9KY62hWZE9nlgedG9Uc0+KeJVkocdSj3Sft56psFh/qJFjblq7NF9VfESHqKdydpB9gIx+gJSNpmo7b4iNmZidtqOsZFKqSqNsovNLopk1hHObn2x/sYC8YXRxmV+vey6ZuophVnmMV2GXaZSDfIqXimyi1MFIdJVw/o9DrX9dV22GtX5xVmN9fbL/R4uJxFFipWmFSW16b2JldX2SjqZ+dIbLmsZkemqVnr6PuYmZXXXW3HA2LctprMyqflyUf6K2Xrldg9F+pFqVZLszRIOsWH+AhKN6mjxla2XV1ptfdpDEg1JyX3p/zGvSOSSZ0G56cWSP3tOatmqYmT1XqYyderkvq1hfke64lUY2Ft1QMpSPJtiPbqx3dVrqiZhJk9J+6K29K9eEmKZTmi8zoWUyu/8cXk9AL3s/6ktHUWBg3GhtL0I7LJ+ESIE+qY4DmS5QmFmEoAGmh0WVL9SPW4A5Ka1Om1iTQpydqYjOpAGbV8incnNvLjOsoVpnaHdqgZRfqmTA0ImCOJNyTHJwVVxmeXygc9Cxj4Vrd5ugn2g8oo5itmWIa4UrUI9ddkGnjaBvg1mLjERxc35rHpp73Wa0U0COdXt4pKyZjYuUoWKxfKOUl7NmpJSGRXF6vK6GgHeQjoVwkFl2bLipUohib7GKU0uGjnmFXOB3fZ+pUKq5gZOTtp7HtnfEr21INcV/goCujF47kI1ttidsc4CZaYaSVZOZU4gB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M55PeJzLp46EZJqtzLZSQ0kLcYF1s1nEOZtJLS+aTq5Z2nmYg4KfEX9orLKpJ3RzIDc+i4iWom17c1KLWH1bYH+IkmVDUKSiaoJ/Szy2QozCm1GZjqtquHm8wFRzvDyqYmWebpRmi3ddbGeQhlpiblZYV5n/T5d5irGCk2e3e4h8U4OrooSCfVloPFJES5BVgkxRdZFzR0eddzmzm3PFTzF8nKdlq6OriHhxS698ly+VkXZcjqy/fqC7pHCGfXZ7aqF9kkV4qaZuinarkJdEiJ2cZ4V8eYZ+iLOOgYZhm2yNTZOBp47QXsqMr6F/T4SVgFKrj06MY4B+ZJjInUOepk12bGGUXcR4a3Q6WnyMRotoAZisWreqniRyhGVmkabHMHKjuZV1V3TcsURdwmA0iWuBeoO0mI6VpFK1dXeJmnOyj2SOAW2EgbHUjnmTaHe9VIVGS7NfXqxdh60vVoJzXDVoyFNswLTQe3yUQbd1e7ilxHifXZS4noBflmeTgOC7Qz9zibGbP2appaiKfipUrGY3lHVcjlRXYI1UbJaRwFpPbnBbjVGGp2twd1OQX5NZPudmSel9qYmRpaidYI9nRLsvUDpDWp3ccV9oh2SinNaONkhqrZVZflKugXZ6kW18en+ZboxiRV9vzJtVqSKclYp/S5NzaVJ1mDx1Oob/hImBm12kc6KKYYp3dKhWjI1Jl7V0UlG2lIJnnJickZNbp6FmMrCSp5F/pWt1VXeNe2Z2Vm+oeWZpY4pzov9/bFU9dIZed8dprK7YhsJ7Vn6CVHN0iqGESpBmt8eBh5xLcoGJNJeHqplzonjBWfl4VI2CeZ6Zi5VylIJ4maF+krSUQJFcgHuKdnqqka49rU50XWBVgGeAc4RpemBIWoKWnluhHm+lieOLnm9wlnptdM+QgN+CZV6sqsVqrLPOd59bdIljo6mtunB2qGqjIZBUo1MoBrCpU229T6++d3icl5KglItfkbl0f22KrWtMbL5DprGFIwH5cJeDnZGqcoqDfKDXREdsQYlqypurYVSYbsCTiV2AaGabOHV+SYcXa4dzLpiajoGKgpSBQVdxodWXTrNVpnpwZNZ5rFJ/X6Ctr1mSW6pykpCRbYjdZdRLg32MZFhViHyKyrmMafWu0tFyWJRMxNbomY+GX7KGm6FsiiNNsYVwOmDGU7OhCzXTSFHwcpRsiZiXp4aohctSSkRvn16csoi9inHVXqcRv0etdL4sgUhMXnsudzPgGlT/u8EQlZydvn/rnL2zV6/SXKtRc5lKOnR3fIxNopJ9kXV3RM0SSlmkt26XpuHCiGOHbn6Ga3eAa6GR6Yg8c7CUUK9CFAGjhWY+ZnA1c55wo66GcbqxmXGHP2qGVHChljNqf5Y7GW1tgsJkeJ+vYUCMoGFkVX2KbHt9jqSot2dfKHuzw5tYeoCDaYyd2etEnXIVWqOQabl13Hd/riqtsNP/jpZKcUOdSvVwdXe4fohyjZ5wpFStrUZBfipnkzlmZGKnx9NaTFB0R3tqT5mA+pGQjS9BfWW0aER9U6JcNaaTyTTEoWZTRDX2VoaTjqqMVHcTb6D8n7yIb7XHtZx3lHBYwK/VnWZxfLUxxIeshD+qoInwdFyUOKJOiHh+pXDKkaySuUZxhU5IsHFgR1qCZ5FgurXaepprTgGEjrdnY9mcemqUPVVSJVxLZbSBh5Z42JqTaZfmtj0/VXFUkmZ6e5KLobB+ZYtkc4lACj5Ck1NyQSxZfcJ9fqa3n6bAoYRQh3qM2FhqVqlg4ltzuouqzcuBhjuKe4V6S4eGwY6LudGgnll9imZXRWd8iXmHUr1lnFZmcoqEnra1epp+v5J4wz9iXIyIa0RTvpdMfYdMcJWYlp9Hgn+hQIerUY50REB1o7qihq1whIFNp6YhUcuCUlP/fWyKe1SDc0uaoqNdmoxsgXZVX+FzgITXP22oxYRhq7V2x7A2yC1ucLpTto9rw8zUf5ehuhl9baB/ZkW0qZ26rIpuYGx7ioxch1iPlYRneWyDgTmFQwWDVqB6bH5rh7WPgDmFhLODfkRyTXOmb4Cmm56ge01tT2Wkb254Wk2Bf6A/ebiUfml+Zo5o/5lvqpN3pbp0oYyPXnp/g67/qLd+lLD/mGiEz468OICWqqTLutmvnpCwU2t9XJ/iZTWPf4R6un6BdolmcX63hHuFL56Gi6NmtHNjTGs0UY9rPEeAeHjVa4S2ykhNfWNDlYZ0lqx4Xk7BmL1zXYyqfL9nW5haenOJwGuUXT+1fqyP0WV8TOil9FZ4f2t6zHJkfnrJOrlk366Mi1CKoNM6tGbWp5Ngw6xtn8eAQYpC3TDCgGi1yn16KmE5WphHu5bdRXYHpKRxp9xUYjAx/0oxYDhzza5SqreuwbCuRFZ6O2qOnTflfnfPvHZqdVZh02uHdm6uhkEjb4iNrnS4hZ/laIeUmWROcMi1hXphSVO0kIWBo9eGl6MoT2YnsseaoswqKEqDfVuSvE5GVmzGXFiCvCyK0b6vmGxJj8TfzD5oODK3SwFSTVxWV7oiqEekq0pDiYLXYml9UDCOTVKBzp1Ok+RNjEaBu3BrYmJVsIJGVjhhqV/ASOgOHbOgxM1vfpPIL2izT/R0m7NjTuyRSFdWnsaXZp+GfXrkQFaWkZdaQbNqTW4rZ7BibkY1F6WjjFard2+blU07zV7/Y5R1amV6TYBYUldGuk9pe1uCbJNLMJigaKeFL0lwNZdd08hhhnaGiIkVZ3S2RnBHYrKWdWOUbiF5b3I9gYV8tHyZxmQvqnlmb7WmXK1xbmRoyql94K6liNWxOIerUZqOhncqfMBTkIypfk+RjDlzqGV+g4aPjo6JsMGcj0OBmIjImP+qqrWDOqlPfqajOX9CYS+bqW6BqVtmcbRtdKN4cllmhWGWYHd/RmeClG6StZNhgHaORZhCUX2ArUOXmlWBnXCrlY+imKHRmo5he5zVdTRHDEORP2iktYt5s6dCspB8h6xkg0xpmbSCmEuPqJG/gWu+h2RjrXeGdk6scp96q0mThLpoeqhogIZkl7Nzy5VdmJmAumeHfG9eetaXgWCVe3WBmntNfJHTyKqWf0O1koOVYoSmp21dz4OgdKZWWaexgclSfpNItqamqpidUZuJl3lznn5s/4KKRkTJTmKmgXbIhHqNSERzo3Sst8qGc5ZyaUx0Max2ipWteZZ5naSHRo9ypip5bjpgPnWHmpeOZaUqGqKmk2NrgFmfhT14E+/gjHtOkAF8o9V/caecddeio6CIVX52oaG0HJeVsp1aXrZaVUCcgzXYhE04wWG0fdCFESE/SItoiJt+bZRweKeKuI6PnZeSgD6D16iMm2hxZn6hnmanWo5/lXRte2hxMmhjgq5asnmUrJJoAWKJjV+1mquT8n6Jko6ljrXJqVp6goOpdp2AiVlXr7opVXi6dXCjqpqIfoeIoK5q1IazckS9sV2GeEJtaXd9dsZ6p2jPkJS4NXVmcmeifHGmmXB8cqKDkxJojFltl5lwlm66fbXIcHlVF3YqxZ5he2SopIFwiE9n+rNfiJiwe6yln7QqiLmUhaSXj2ZxZYeboKWcZGOPgJ+WpFxfrHxnJG99g4R8jVBIUl1QUXyXtzWhLbWEPqOikJAujImwqJOXhG6UH6FwR15sZnN4/2+CpDuGhZzYY46cKKFFrE+0r6aRyOdLjU9FF6xJ3SLLvah5w7WQeMSal72IQjvc1JVpEnNkfGuZoIoBBp4qV3uog1LH2DlSip11rzAtNkV+UtaLxqOMLEtYZkG2hMKcf4x6J6tZzHs2xMasvVtYcmRydZK21jW2xrtYxZHgyxHkb27cCWvemGGG5XFTwGVwe0fgiWlwUJZJe5Brk2CKZ42Wj4x0jHypumiGWYJslP9+g4l3T3yyVqtUjGuFb2pTjq5rTopTWY2CeKKCopBgS6VrmXIwmbSCX5Fzhl0lemJig5/BWJReY42FlY98V0O2q4FhpmG9v5t+fZQuUna0ULmTTXCJ8XurlovL5IGqoJkqVleCeLOaRGOQvKOlcmBpXcGPf1bpujRsSHomj2Vfj52dxWmMfdtGl4uRVV7CdEtqZoQkqW97xHmBoJGEr7G4f13RY4BCzY+PS6x8VG1RCKVWW1BuqGGFQqGVgabKdGmDeXuNX8+NyHiNLP9pqrZWmKRHhlExV1s/ScSOrVKweoif32LDbD11pM+TU3iYW3uOmrVksK15d457ymmpWnOQ0399tYQgZWR/K1yTWUl4XDFnfWN7yFe+sZFpTaRAX4RPklkypJ8gN0pnfG5hPP9Zn02tyKmoTW2Zh8dnVWNhbJO4aadFc650hnetm4mcoMh+V3V/fF5OhpiOYViifzmqjpvPOYjPjqpjb1B5qIgyUXmZZUtGml50wmtnR22Tf1T/KkOcYq2owU5cclwocSK6hZB8o6Cjd2SgcFrBX3qjczZ8pmyUpTrMvJR9vGBAwtHGda+UeMuYl3lCelOXa7mScqF2nkfVoa14roCAaTjFYIVob41oaG/HknBMjDcxUI97Mb9oSqmvdJ6OnrhUbGmhe3ls5xWKpe2AbYx8n6S0V2kzuoqXyjCeoZWXKJdygY+/OoGfppKsgLGzT4QZtXuXUDl/eI90VIyMtMptNauAU4pMfYUBjYZZuCJcp6SLyCeEXUaA3xWUupaVDHxVcNS8gXzUkZxfqW9ClW+wTl3OU2yJaFQpyos9YShydYuFnpddv6RsYI1qZlm3SkskcHlNUNB2TGakfKaEcNxTopqGKZgWrl59bauEciiCpnW1iIp0NWpNPYNJnk2Ayq2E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ZHbDkXVriH9hZL6SYts2UcaQb5BAcHCMpTh0fWtleYqiWVtKxtVbMIFOVXp7QaRapYCMkh9rT4TCe41/koKAoFVyTY2LLmtGeT1LRE6RlIExw4ZsoJ+taHi0unZ2rrh7vHVSgXVxl8Jmm46NdoJrrYxHQ891UQGrezpoeMJciFi4tXC1Ylxd1ICjoXpUKX6bhXs6kJjQeqq0n3t/aK1rfYVfy7iSjoqNW2JyeSHIKRgKX1B2ak5kAbGaSZB1gnqJZGS0g4BpmYyinG+5ZnhIdY2geHeDT4RZkoquOXSMvoKY17CAwj2Br2OPb54plotvpI6oY822ya+YKWt0YlC4Rls+jWRhdJiC2chqRKPoTtYqiGmES1uXgCpIqnK7csCoTkmulnePhXqqloR2tGkclYt5hmWPTKpClp22h4eEjk7CfreJope8hYlFbYBwe81ZSTyEiWyBVJebZJtzkkoeZkVUfoaDWIhRciper9NvJ2816lJNdrxeddneYHb/lnOFJYVhSYKFvpzREVeloG98l4F7boihlH9nZq2ugGmXeH+JhXxgZ5Z8j/9mvKRkwTGPsYhxz6SFiXVsXXCwuWmvOF9di71yiLxul1iQDnOZ0dd6vWS0f6h9uGCzW2V9WMZ0uZlknc1zZHmzPHmrRYVxuTWgiFu0qZOqZDmNIYRutm2ba69JsmhQYnOkg5xbzCG1P1Sqhm6Ka4z8d3BpOhhjak9aSI9yj6/CtNNKf5Zugodjc4Gkt+itR5ToMnliDoR0m8y2noxTtpJnqkV40aK6W2plimthflH8n//Ej26BZ5NVlpd6fXehOoO2icSlwStbh7jDroNIuVqcX4c3pFqPpoB5uFtPlXBxi6J6Yq1voqtOmkyOb6eTXFiojIrQkHdtTnpagZeERt3VkmZopGVvW6JcKlY5TkJnZbk0q9dQTSLZcLCOmaWZdI+J33OoYZmYn5lnqz11RV+DQUxflViVYdR5oaG8eXdBqNOgZp+4U5B6j3unYpxuoXEyZaVXrXBscGVsmWpkcFuTQsXMr76CAaWbtW51d2h7qHeUcH6Sr6syThdIMbOV+oFknmxdZahIbWu5a86Xwy5my3qI2oK9ppXAksCcs3a4SbyuZsZCoqqYdxdhgsyWmE33j5cVynRWNadlYYtb0ZhDhoiGSeumY6+MNmZsZaK0AWVOOLt0X4A0d4zdxIFcMpGCp8U9hZE8cMr1iOdjcmXYbUVxJDFRonyJZ4SPlXx+U2Vss3aWRYn7+pFGby/NUld9ZYtbPEpKaXKijKuEjJCn4bGWnWOizIORVoZrDZhslAJjn3t/XYX/gWeLYnFzNjEzU859oFFSb5u+b0R9hqZ8JpY5Rppzdzt8mYlHipVxmG2HSVjUTMd0cIuCS2yMmIBula0zac0ikId6gZ5+tpiYaYIBo4ymkX+JbZ1Wq4eQdJ2LlHqQXIOgmFU+aH+BYGuTi6mcnF+El35NcD1pmHesk4qfeHhbjHuQskJzebGqcHKUgJSacoKXuqRnX263blmHnW5+vYmbPGagU8Gnbnh7iaRRhnOMlLpXhYNVT1KMrGmGTKiSnzKA]==],
    b = [==[jrmEoYeqmVpY5TaJp4qRxs21g9nioBgCof0zrUh+m0yFyNgGhfnYk5y4qfnio0fLpsw5qcWf38kCfM34gXoNmsqBknzjmt8Rd0zGsanYoJlOv4rC/1pFpFutaWkskB6AcKhYsV3Fpeh3qyl9sxk4//kAmWtIdTi8nMkIqQbG17jHm9ral6hOvwu2tejDi9nXfTjjnF2+WkyWh5qVlPeNrmhaqkiRnSm2wMwflV3UqJp+5N1jpKoam/8au2mfsE9BfBgBcrgGece2dNiKfhb1b4eCeZdYjkYlWqajbPdydIb0bbe2gKfMjnTMg9akdpele4dJYPgBareXmOZKe6cOcmd8nie4eFd9bIdEgFfPfQc8bjgRePgWasdtlFf0YZa7e0bRZyZ3cFb/akcaesbdZbcyefZtbUfHfKdseXcBcifUd0d6aAapfxdDchboeYcJe1gefcfRgyX4hKbJZQeSZXePemfbeugKeFW6e+cHdabAbDYKdUYqaxdQc+dHgDbGe2dTdXdcfRhBa1iHfsfRnIlnhTgogIgMgDeRhPbNdueHiFgMhndpeHc/dPiwgQiCedfyccdodLhheBfScvjydkfifIe6kMh5f0eCj9c5faj9jyhUcnishZcjhKirfgZTiQhPgTgzeEdigqhehVgei6iFhieDfhfvg+csgEdKavdyjrg/fif2mJhuiWdxhwfGhqdahdmzjodohVZBgegRbDa6eJeMhvhmeSiWfLd/ejkdd5jlfBcNkQc9dBeudyhChVsYmBoYUNuLlje6eYML5SZMlJpPLyYPQWLcREPsP4WMVlKi1xXSN8aUOCnjYBPFBNYElWuFkJdEbkvcS2p3SfdQfiv1hudZYVyzclYuYwUllSV4MbtX//LSbb]==] },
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
