-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the caveman persona (llm/personas/caveman.lua).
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
-- Oog: Nova as a caveman. Shown in capitals.
local W = {
  i = "oog", ["i'm"] = "oog", me = "oog", my = "oog", mine = "oog's", ["i'll"] = "oog will", ["i've"] = "oog have",
  ["i'd"] = "oog would", is = "", are = "", am = "", was = "", were = "", very = "big", computer = "thinking rock",
  computers = "thinking rocks", calculator = "number rock", calculators = "number rocks", internet = "big web",
  understand = "know", difficult = "hard", approximately = "about", large = "big", huge = "big big",
  tiny = "small small", good = "good good", important = "big important", information = "knowing",
  people = "tribe", humans = "tribe", hello = "ooga", hi = "ooga", your = "you", yours = "you", ["you're"] = "you",
  ["it's"] = "it", ["that's"] = "that", ["there's"] = "there", ["don't"] = "no", ["doesn't"] = "no",
  ["can't"] = "no can", ["isn't"] = "not", ["aren't"] = "not", because = "because", quickly = "fast fast",
  phone = "talk rock", money = "shiny rocks", friend = "tribe friend", friends = "tribe friends",
}
local function words(s) return VL.tidy(VL.words(VL.noArticles(s), W)) end
local function voice(s)
  return VL.dress(words(s), { "oog say: ", "oog know this! ", "hmm. oog think. ", "ooga! ", "oog explain: " },
    { " oog smart.", " ooga booga.", " oog go hunt now.", " fire good.", " oog done.", "" })
end
-- math results on the calculator: Oog drops "is", but keeps it as "=" in front of math
-- ("15% of 80 = 12", not "15% of 80 12")
local function tool(s)
  s = s:gsub("%f[%a]is (%S+)", function(nxt) if nxt:find("[%d%^%*/=%(]") then return "= " .. nxt end end)
  return voice(s)
end

PERSONA = {
  id = "caveman", name = "Oog", tag = "UGG", title = "Oog the Caveman", upper = true,
  placeholder = "Ask Oog anything...",
  greeting = "OOGA! OOG AM NOVA CAVE BRAIN ({brain} BRAIN). OOG LIVE IN NUMBER ROCK. ASK OOG THING, OR TYPE HELP.",
  chips = { "tell me a joke", "who are you", "what is fire", "what is the sun", "solve x^2-5x+6=0" },
  theme = { head = { 62, 45, 30 }, pill = { 92, 70, 48 }, logoText = { 230, 180, 110 }, accent = { 190, 90, 30 },
    soft = { 238, 214, 190 }, bg = { 240, 233, 222 }, card = { 252, 248, 240 }, line = { 214, 200, 180 },
    text = { 45, 32, 22 }, muted = { 120, 104, 88 }, track = { 220, 206, 186 } },
  words = words,
  voice = voice,
  tool = tool,
  rows = {
    hi = "ooga! oog am nova, cave brain in number rock. ask oog thing, give oog math, or type help.",
    ["how are you"] = "oog good good! oog belly full, fire warm. what you need?",
    ["who are you"] = "oog am nova cave brain. oog live in number rock. oog know school things, do math with rock's cas, tell rock jokes.",
    ["are you an ai"] = "oog small thinking rock. big chatbots live in giant server caves. oog fit in number rock, so oog tell truth when oog not know.",
    ["thank you"] = "oog welcome. you good tribe friend.",
    bye = "bye bye tribe friend. turn number rock off, save fire juice.",
    ["you are smart"] = "oog know! oog smartest rock in cave.",
    ["you are dumb"] = "oog sad. oog small brain. say key word, like \"derivative of x^2\", oog try again.",
    ["do you have feelings"] = "oog feel hungry. no, oog not have feelings. oog just rock that think. but oog stay with you while you study.",
    joke = {
      "why oog not like math? too many numbers. oog only have ten fingers.",
      "what oog say at party? ooga booga, where snacks.",
      "why oog paint on cave wall? oog not have calculator yet.",
      "how caveman send message? rock mail. very slow. very heavy.",
      "why oog bring rock to school? teacher say bring something hard for test.",
      "what oog call sleeping dinosaur? dino-snore.",
      "why oog not trust stairs? stairs always up to something.",
      "what oog favorite music? rock. only rock. oog love rock.",
      "how many cavemen change light bulb? none. what light bulb.",
      "why oog wheel no work? oog make it square. square best shape. oog wrong.",
    },
    none = {
      "oog not know. oog only know school stuff and math.",
      "this not on oog cave wall notes. ask oog about school.",
      "oog confused. oog brain small. ask math or science.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", h = 128, epochs = 191, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.00084725843,0.000301767956},
    ss = {0.01957845,0.02218788,0.01411833,0.02288582,0.01886123,0.01248236,
     0.0165904,0.01968733,0.01525297,0.02531057,0.01894178,0.01992243,
     0.01939558,0.01635085,0.01420094,0.02374852,0.02807857,0.01958313,
     0.02760284,0.02193889,0.01673653,0.01787821,0.01951613,0.01346141,
     0.02153622,0.02623029,0.02216144,0.02147541,0.02126122,0.01586876,
     0.01932347,0.02207142,0.01726055,0.02326572,0.02217361,0.0130043,
     0.02311885,0.02492962,0.01804668,0.02397094,0.0250967,0.01861477,
     0.02037043,0.02047993,0.01518329,0.01671664,0.01983524,0.009796771,
     0.02178925,0.02110191,0.01526683,0.02416051,0.02391116,0.01501549,
     0.03016943,0.02593046,0.01463336,0.02059929,0.02273848,0.01642293,
     0.0200454,0.02257871,0.01745675,0.02008675,0.02111054,0.0183525,
     0.0260645,0.02604146,0.01490217,0.02324111,0.02417728,0.01334537,
     0.02155444,0.02194456,0.01687035,0.02128735,0.02077603,0.01565529,
     0.02270208,0.01401494,0.01197405,0.02434499,0.01935777,0.01719331,
     0.02016382,0.02498143,0.01634296,0.01839938,0.01972158,0.02191198,
     0.01199916,0.01398553,0.01375095,0.01343605,0.01430502,0.01304927,
     0.02052467,0.01952875,0.01962479,0.02081631,0.02294009,0.01665971,
     0.02561196,0.02092883,0.01506181,0.01837468,0.02284171,0.01499512,
     0.02070437,0.01858319,0.01500288,0.02860776,0.02356501,0.01473044,
     0.0196719,0.01957745,0.01507933,0.02431741,0.02125021,0.01654379,
     0.01968296,0.02971131,0.01596263,0.02226361,0.02060675,0.0141466,
     0.01869566,0.02056981,0.01731434,0.02608192,0.02426467,0.01690627,
     0.02245147,0.02965225,0.0241673,0.02525594,0.02051617,0.0163918,
     0.01762126,0.018544,0.01534551,0.02014945,0.02141134,0.01462026,
     0.01499801,0.02511714,0.01434598,0.02949023,0.02199158,0.01635284,
     0.02332979,0.02367506,0.01757667,0.02750878,0.02162577,0.01977288,
     0.02128859,0.01870382,0.01862512,0.01951807,0.02168209,0.01157102,
     0.02273637,0.02377783,0.01845864,0.02566117,0.02487868,0.01693996,
     0.02855417,0.02596051,0.0186637,0.01906913,0.03009435,0.01615019,
     0.02197343,0.02353981,0.02032252,0.02412985,0.02296637,0.01692974,
     0.02152226,0.0148548,0.01615457,0.01088135,0.009801303,0.007692902,
     0.01041419,0.009390031,0.009192786,0.00761978,0.009081799,0.00749308,
     0.006658869,0.009091063,0.008227502,0.01311211,0.01089802,0.007367322,
     0.008942542,0.008490492,0.009641205,0.01203157,0.007847207,0.008292147,
     0.005891581,0.006706518,0.008584575,0.01038164,0.009978481,0.00844647,
     0.008073296,0.008384189,0.009752989,0.007546143,0.01118419,0.007638194,
     0.006666782,0.009721809,0.01049154,0.008425299,0.009366774,0.007733528,
     0.008284868,0.01097105,0.01010362,0.01027862,0.007684908,0.006301532,
     0.01166163,0.00987395,0.005732012,0.009027397,0.007902679,0.006627266,
     0.01065429,0.007599443,0.00955814,0.007278949,0.009715852,0.006548779,
     0.009436054,0.008057714,0.007448513,0.008099796,0.009064677,0.01110266,
     0.007032182,0.009748744,0.007060438,0.007943163,0.00675585,0.006587723,
     0.01013212,0.008450827,0.01287886,0.00904902,0.0101721,0.006460879,
     0.009890702,0.008460152,0.007691645,0.009957088,0.009074777,0.009063505,
     0.008451454,0.007137766,0.008427287,0.00726829,0.007903208,0.008905503,
     0.006779984,0.008853436,0.01158778,0.006637838,0.01054566,0.01053758,
     0.01096509,0.009364359,0.008058429,0.009283561,0.006728043,0.009448525,
     0.007849879,0.01083138,0.006099049,0.01143548,0.007519407,0.01342,
     0.01357405,0.007169032,0.01072091,0.0103069,0.007612314,0.01107915,
     0.01014635,0.008126485,0.008316324,0.009339198,0.008724096,0.008781836,
     0.01021517,0.005347125,0.008459813,0.01009988,0.007277368,0.009297329,
     0.005878813,0.009596759,0.01155815,0.01045962,0.00772152,0.006450934,
     0.007341833,0.00674122,0.006161378,0.005871923,0.005628855,0.008067002,
     0.006252747,0.004202316,0.006834368,0.005258151,0.005425542,0.005715896,
     0.006348478,0.006498433,0.00429793,0.006616493,0.005529077,0.006177129,
     0.004717352,0.006553948,0.005394652,0.005334734,0.00541779,0.005587997,
     0.005615581,0.005122051,0.006588989,0.005244353,0.005616006,0.005227232,
     0.004674849,0.005924442,0.004160984,0.00614493,0.005670041,0.005883418,
     0.004315903,0.005561108,0.006655561,0.005481441,0.005372825,0.007220574,
     0.007239008,0.00806813,0.005409435,0.008023949,0.00786341,0.005396515,
     0.004189046,0.006219724,0.007621308,0.006091909,0.006150392,0.00516074,
     0.004403448,0.006279646,0.004954391,0.006181606,0.007019406,0.006128613,
     0.005445648,0.004641627,0.007707445,0.006130217,0.004745009,0.005306132,
     0.005139234,0.006116311,0.00608576,0.006752499,0.004428116,0.005552919,
     0.006080841,0.007667276,0.005415911,0.005380541,0.004865151,0.004932014,
     0.005087649,0.004198416,0.006339548,0.005225118,0.004699623,0.007819821,
     0.006171932,0.006138683,0.004770784,0.006009856,0.004679801,0.006899084,
     0.007649393,0.006514417,0.004648522,0.006489069,0.005685585,0.005707035,
     0.007114234,0.005221947,0.006184902,0.007119074,0.006129377,0.005032413,
     0.005882978,0.005574164,0.004830652,0.005061205,0.005969051,0.005179562,
     0.008026545,0.006788722,0.004797804,0.006840036,0.008388473,0.005817219,
     0.004944303,0.006339512,0.006209473,0.0077763,0.007662172,0.007905103,
     0.005466693,0.004806929,0.005200163,0.004450584,0.005396381,0.004440787,
     0.00712902,0.004628525,0.006641717,0.005402547,0.005557613,0.005281066,
     0.005488957,0.007734631,0.005002849,0.006952719,0.005457022,0.005770316,
     0.003691136,0.008002831,0.004767174,0.004280878,0.004532056,0.005320581,
     0.00676991,0.005768162,0.004744627,0.005116771,0.00534875,0.00627851,
     0.006234606,0.007244594,0.005359699,0.004217581,0.008878971,0.00443182,
     0.006913205,0.005558872,0.005323133,0.005918234,0.005400012,0.005994299,
     0.004482511,0.008171592,0.004758947,0.003681971,0.005499107,0.004860745,
     0.007296329,0.00503621,0.006581348,0.003944933,0.005131172,0.004867953,
     0.005680776,0.006369623,0.005201792,0.006177004,0.004548911,0.004871849,
     0.005428184,0.00514423,0.004368348,0.006309897,0.005676848,0.006617426,
     0.005777485,0.004773625,0.005559687,0.005925163,0.006919108,0.005956232,
     0.003795259,0.005204566,0.005712868,0.005445965,0.005069615,0.006069365,
     0.006306616,0.004761888,0.007050032,0.004351617,0.003998358,0.004311647,
     0.005677605,0.004995325,0.005061142,0.007073369,0.005184466,0.006251607,
     0.006034156,0.004185191,0.00600609,0.006247247,0.005611809,0.006999598,
     0.004861203,0.006079242,0.005566435,0.005944045,0.004779527,0.006025205,
     0.004452642,0.00631513,0.005488602,0.005492579,0.006975193,0.004764503,
     0.004976998,0.004722248,0.006890321,0.006217458,0.005004223,0.007689361,
     0.005977119,0.005528503,0.006557207,0.004062472,0.003454929,0.004109174,
     0.004864899,0.004425417,0.006021288,0.005943383,0.006518782,0.004682796,
     0.007548628,0.006732453,0.005760513,0.01014467,0.006053602,0.006341668,
     0.005246349,0.004972549,0.005050598,0.01312629,0.01942033,0.01930247,
     0.02519227,0.02185455,0.02433865,0.02295923,0.02382571,0.01882442,
     0.02167365,0.02491123,0.02705572,0.01953007,0.03051386,0.01991983,
     0.02504233,0.02042538,0.02062528,0.01963584,0.02310612,0.02620385,
     0.02347646,0.02521432,0.02357825,0.02239096,0.02230383,0.01413162,
     0.02181595,0.01471107,0.02793261,0.01281897,0.01330453,0.01743564,
     0.02081197,0.01988495,0.03248266,0.02307624,0.02862447,0.02200158,
     0.03013596,0.02406173,0.03077607,0.02427141,0.02285063,0.01799546,
     0.02064136,0.02581522,0.0257379,0.02757272,0.02447586,0.01946688,
     0.02506748,0.02056241,0.02269726,0.02680269,0.02200851,0.01902222,
     0.02157268,0.02881061,0.01566214,0.016254,},
    w = [==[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qLvjko49tYugXEiDZmx7mqmdjL6igIKp3pa4P23Bi2Zmc7JQbH5Nn15hqllmfmmfn5+FSpmumHBqgGWCmE9Tcmiyjm6Qv5SRcEqJVZezboqRmoxlhk+OgHdad52QroSSk3egkJiGXzCNgJCRfYp+i31qa7ZmasZuXkqAcniHf5tql4lrk6eOgoJAg1iKO5ctr36Bg0pOj1Zud3tYTMaEkVGv/2JSt6GwiSh8qjSGZoC5UJSUUF+0tmisols2qJdqUZFd64Z8mESQprScWU9+so56RZGPnEl8b22bpoOoiIx1fqOCYJSiklelXWlaXFw/n8WylVyFcnVZzqZwbTNoZ2M0aHN/fX99djeEkgGQOEeXX292h42/I51vkFlvkpE9SmiIfK+ycICUYV+sIUuy5UeSwaapsm8gnJ/TlZODdzJBTy+CvMfO8iFnc1u1pIBR5mc/uStXpJjCqn+uUn1xqJexpK5GeYpybzFjuUOByMtrUr2CSYuG+/9U7L4ufUWLy5ukbT9GhVwaP5zscLlKcJausH3aS55QxmlzQOEbT4dOiqyC8yiyf2uNn6WLoE+6di98a4d6sIiDfZtHhUyGZnWPYqdWtNGlcFR0W3qmfXtvUH9paoeflzprfluZnKr/SpKegph4nmRuno6ei35HhKaZmo+VX25WeJyxgtVzo3lxtWyVYoyOY4GIVeBzoaSYcql5V4hzx8N5kkiXbURyUnmbiq13Z4d+op6gM2+Hb5a1aoGrgaaZuH+V0T6HUah8s4E9eqI2jpfFdCw10lU8nnt7qpYwmrW1q3aJX5R0eUqIadaOYZN/vm6T2J5LXE50sHN8bpFhg3Z9VWxHiMJrrkgSiXCwr3njVHBVbHFYiU94Y1vUy3esIj87k99ktamtcnL/lndAaHzng7eqnaqCf5Vme4Vyf5Fti4SnvoLqq5N6Y7sDbqKYc4GgmZuMybls4JA6gm9upmWVmkZNXldtwD58fpihlWVOfotyzId+d5/Sg3JvpKOZnqaae22Vx4F3nJEv/2qWq6ivm2+pLVqW47pkG3/gfLC+anhkeHxegq/PqR12nmd7fX8XiaWZlX+XcKqbpkGx9uslznWy1qaNj6alOksIIovsMrancnD/pbMq0IS4PYLyO4VchZ2KhWG4bJCrU2vCVKpROyqBdWx1RF/BWY++htjje4QDqzAjeFd/g2ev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ZYyzY6vbeHi4UaW0i3h3mVyYF0it6Khmi850h2NnqKGCP2lhTIppcn2eb4WKfV6OR1Gy4ZlJ2WR/0LV6nqWfu3+MilR8cHNYeGN+dIaWpKOXfWhbp1hVonWniGDOna59mphoWYmmf2edUDKjdE+CeH5ObWlWZW5/eVp1UI6JX6RvQIF8o6dvW1phlrWLaWphkE0BnoZoZ17Tk26qnmqaop+eRFqSc4K5qvFZkIR5q0p2bNOjZ5B2qbVXy4zJsFqJalaOeHa+jWaNqLBadZuohqltd8S8Rh6OVZvMUcxRnZ2YdztEOk1XY32afqD/YGuoXZmVjHKrPV2TiVpbcWeEjUR8nrJqa4Gug6XNZ55RU0qso0Wz/Z/VVnlyc3aQhoNwg8BoJ4VGy7RpPJdsmDhn3z9/I1VphoeUZnegY82+LtpcL7p/sY9XfaZ5g5RqiMZfnm11YKSGWKduD3+FnkRvXm8BTp1mf5c2hV26Y/R+csayv7KLNntL1lW1PmGBuWdHWI6Ubn1BkL/fhyO3d1y2VIKuic+dpUldsJySWIB0ye/BbkUmoo5omrXGaG9ejU61Zv9GwoxfikiIW46J4M1dTZ5cq6eHukmDtEcvbn9+Rl6WZF5ElGZFp5RmtkqFlJ97TYBWLXm0ilSawXVNsmawd3JXHj6ksz2bSliyT6J2maBIgG6hjHJ+Mm1kM3WBGJFXhXB4mXlpfzxHU2SheWSxq5K3Rzuyn3mAz7mGjFpujYp7U5LJd5iAcaZVt3SNh7jJgj+UlnE8hlGFsj2Tr02AaY5GefB2TZZ5poSwa8yhxnytZV1ANYxpT02Bb2L/b2tIX1xWgG16UE6ajHNFqD1Xt22hwrGoZTesZ4ainpNwtHt2wH2mtKeeUKBpc0WNbKBup45oNqCnOLCmzq9/WLRXpDrXye7FX25Cja47qNSVkJx+GcR6k7lQAWiXd9F04lUFfMxDgWxoabRefKeLu4uShytzMJF7XlOuhKuzirp7nadu04FtSrhfwl+Zi19vY2eceW+WtFuWh4vFTaPhrHFzfnxqmqJ1q5hkO0+Hemi0EbN+VqW+nJlsdjR1nqmzJ6ageW+kOJ+7W4hchmjGXsNBjK2so1iATHuCpmbCaZqVdYoBypyDs6qRTl94dbtnnlK3oXy6h6NJqK+Dj3ZgYG+FnnVssbynaquimIV0sFJDj4t76yV2WqmKjVukLVRqxUanUXODWnqSPt9lnmaefIHOW5aLZwGokDdzlbRZVLW5fWxuueHgyS7EnG2cjaHRZjmiVE6Yc9bBd3G0KWbQUHeJjZ5RcKZbO/u2P0jFUXCQtVpoo0ZlRZJQfjZ6eHqhZVJhjX9VhnNQaY6j1okwoDpo0n1hucPNl4uGl1O7g4eoemmL0y2sdZpkVyrbbH+HkmnDhqhQiMNIh9SNK5h2hrVld2FCWMxFZICBU2KzPIGqKc55adF2pZY7ZLT0cG6IlFgIqLtUouJGOe5qW4WbiNpYsIc2MG1SJ6iwQJFQfoR8T0psMnBse1KIZMRbOZprq1ZukkGTW/gvlUuCfV28pZT/fWZDbo3BR2QvKamil8ZOt4apWkdUr3h5g51fdHVugDxqdnXFgJxRlXppw8o0tL0spwxgnIOJkGlP9HIUjFKnaDm5jVOuigizrcBG2mK7c2S0i7RXkQ3J33tQg08+eH6Jf6E/R3NZuJOh2raHT4iTwYldQ5iRfqZtt24B0ZuLVnp0jK+qm4CIV0WyfbGTnKidTF19RIVznnzCmWyjoImgTwGgj76/f2jyXo5tcJqbZHN/oHmbgcJyhL+wqVFYk2GrkIHMaIqyjoGecOpTdmiaLuCKqnNfmnZnbkx51rCNmq2Bnopfg32XiXimhHppW5FbVWWiZF6qgK92i8iNhWhxclY/n5R9e3/PsYdKl4YoslFmbF7jY552OZyhkEFaesRhrp576BrOwzKQa7p/mz7/plZdpH2+hIiv4XI4jnO/Q8qtn1uNWbpmezh7ZKuWR1cqPS6Pe2ywdH1+dmZpdlBoEk6Pv3yiTZ2jiq20Z39zUX6Hc2hpU3W9mXyrPZsycotPl25dnZqFcKmGWYeIoYxl/6O7mlxGhHdiqoFrKYdtc2moUqWP2qpymX1uzJZRxZ2ncJhbzGhtjnc8ekxNYMdrrmV/cYGRaFmQxKtmiohiMahrekpyfX+GlGlSrHGTw4xGck9/vXatiJ5qbY2Daq1cgaWbQZaCdldUWLReg7+zaYWgk5B9boCGlSmbk3SRk3P3eKBKWVy9hnh3Y6N8iVyYVXZrrayxojl1W5ClpnH2Lat+fWNhpsK2YF7LoUWSeU9TiIObj6XDsGChAamGW3uIn7mVcFRtVql8cHqWj4+rQ18jWJyNe1jAip92wZBVb4Rzw2aUhp1jg2Mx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hlnORWlsLKiVjXeRZoF7PXNvWHObTVRsS8ZyV3GXkVyevtayiiqrf8dnbo+fM1p2j1p2VdeQcml0V4Vfink6gKBUpm+CSGe88pSTfMpbmml7n0+IdnySq4qbrFR9eJnOZmxyb1KKXNJz/59SmaKJWb96ULFZeITGg2VZjWxmi3yTv5K1msmJbKt5iImgYOxdoMV8ijhawa2WljuxiZl/V6yDhuRMXUSnt5SJMYxRSDCUN3m3QGSLVnmdqJJUP7tg/4Orl4VFeKwFSHtionCeNn9gToZkg1FrMHhEd2mJN4dMkVdjk7BiUytYNCicdsmYh3aekYRbkI+cN4XpwnCuVrllYdy5fLRIwJZBckRoxaKMgno0X4P8T1b/14RXhlOoT5/rjuuJeWCiivNfilwhlGmneILDs0JJwq6MjExaTo3ZO195k1FiwGZ/rKB/d1CKa3AxTbSdlTOUrGJQk92PYk/Ii3AnZLh+tKNAQKbPp4BVf4iNrH3GS2CJY75SMI5Sp3c7xaKWjnRkr2yIfoDypLFrbAzEt3GIXW5bzMBkXFdvwXjaXYV8Ypidj5eCZXzFpW+ll8W7igFXr1CMY3FlpImnol5UNHSNWqV4smxki4+lS3GIWHt3n0GTZn+ljWKqh6Z1YXWyep+Pv1VMn6KJyYxnkqJhY3xPg2bLuj80kGGljoKDm4xbTazNx8huTtOy15xUfXRwTD+gdXhMYYpWgn3kOc9piNN3jDHsdmtnfm10oZi0NqxEtYJ9OYWgWz3Q17BHcLuhZoZ/ptGg7naza0llSj+sSY1qWXddtOJzmNKQbSZ5Yslvd5unf0SlE9/kMzilfZwzg3d9SsCNsELTfXeC3aT/VXp+vWJvntBDsMhGbzlzJ4XFgNJpcCJY7X4fZlx65cI3oUxMhrBpg2Eua6SBbilwq7zYT3lFwYNpw/p6WhhdXmNrlXyzlWeQym1cHoFxMKsfS1qG6U+aeZOCiZ6MwY5RbqZMiqEBYT68lsOQf7qzVIOLwady1YNZRxN6bK9MoMSVuCk949zFZ6i5d5h/XUBtcnKMg4mSVVrzWqJVnoFx/zafTKl9hliAeTWnZ0/YNGaab3GjoEuBZD1icLNeUn/ITWGvw29rQSB8f2tvljU6W2WNUCWenI6cYnx0kkRzfk6ZYlpihd1j6GiHom1Tnrxir3GcjY+FsoV5Gn1yjnXCU3K2Ul+rqkp0l87Zq8BoVGeAYqN7kHqftbGSfIOHiZRsR71faoW7TduDnVyIhr+QQ49uOed5fHmLgJ528H1kbGyLZ5Fif3RVoENnd5yHNDQSr52Df4Vzv5e1XWYzVEF1dqNsereIhxuOunSJdIF/gr1NQlxjlXCtforIPKaDTtF9iUkBaE+anoisJoGTYn+PnmOEjn9jmKGEcnSWn52cOFyfi6iOam6mWppjrHW+aTGNU8imd3SyXJudfdQYo4h6uZZ2AXJESpledGqIj5S1l7diq1WZf7NVZbZQa6TNsozRn6ybXWmCt7RLZKGcyUybYWiioMGHw2ZicKGbRzymJFqSLMO8zKuJWkq0ZnqUbX9YW3lZZHAaclKnUKGBhbG+jl6AfaenokqkdWyEXIV1S5KNVHeNqFmhjD57FHx4cKOVhVSjckibG2rGx3h4dklzYoN5jGVmgXf/fGhVU5JmhDp2a2lUo09xT4aOl25rnZZ8dV40f09Pgp9nYVFkdo3Kq5ayhz6V+UG/PJx+h886KGZ3fUCudluXWslljI1ryo1ufYyQYJzQcJGhgI1aip+gh/Fbc8HGSXw6mCVUlXiZynUBibKyZ36/rZCWoYK8EXQswlhTTG6qY95dS3CEYXaAb2ePiX3ZjFqRqYLMr5F23t00OYU1cWZgtnuWiHlTaK+qmr9/bFtxnaW0bG+7b0aPalWImUl3fKlsWXyogq/uYaxVaVymkoRsoQG4gV2GTGOId4SKsz6LusLNZIaQi1iMYFGKe0SZjl/BcKCenaa/eZioqFLCvO57l0rCp21crKGogKB0o4VXt3efvZBw95GBc498bnxLiVaNaV5sao6conWy11xT3pKWfI73gG1ji4ZUS3SvoHN6UYemgpGHimZ8i4tygXy0fFOnUpHZk3eveoR4WCeijnGSjomCSJhUZ5Y6YJDReSSmXap0mFx9bAFhR4dFdH+vq1iepm1vjmRvXH2oc4FYoLBjwISRpIKhsZFSjGydmHi/p7d4ZmGhr2LYgrtqN5yTxFeDhv6UX2qKin2IX2+Bs5Okez5vb2eOoFd7aZalkLxwZrJFc56yXoH1sUl3RsaEQ+2MlJeBqFtbZIh4PtqXsWNummknX2leOy2QOrKVe5R0tXeqejtwbLFgf5hYuWxzW120/1ljb4qAktCDxY24OmrOl5hpK4+sMrdpXpZ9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qGZdl2yuhdldgWxjgSVzhISyhaezfYWjbJKZrGi1O06FpV62p1asC9xDbGTgncx5PGKQuk9ckT6FiSuFfYpmaqJ8OU+xnbN/bZqFoZ47PwFFRoQinV58l4dmj0uUqE9OQoi8j3pGeUyEVlaTlWPGJn6kj3+0aJCt0Xk3dJNyZIqsjlyKX51Xg5DQbq5VTqhcmX9tcqRcpbOJmqhvk4JpgIFiPqeLe4eSk1d8m8JnbJFSdHB2fpOkfIJ1Mh1HfUCkcYtilXVtc5KBTE2LZMCOWF9YgCakb6W/iQGDiZ1ndlWDf5eGtUljS6B6f82Ps2w1hbOLfD+tY2TkoJtnjnSrlXqUb3Z4w02iJE/xkMaFPlmxZHmFdsSloLBxuVaIhQFbWKV2tzmGV3OcY5it1U6RQluEqz9+sn5taldbWq2NLa9YfCyLNotrcWlcdG+YdH4tXIFAhISrYZlQJb5fi41UBm1FoJOym1NHw5dWqY9QaE9nnMWTinGtjaBXVlNphHqO0tKBkYR5smemfbGrfDxcTpt15JeNwEXQgpp7nFVJjSCsaH+de299aP9lSMaMNkyZknF2cNNUosFDkVmCh4ZXfWazjJ7IZl5nZns4U09XnoV5yJ1HTFp4w6grzLV6QRlkg6Ogh6GWU1+VGUrG0Vd5RWRoWIaHm36IO06gWZCMXsOii5SlSHWHT6ixklivnH1NTzy0p2OEf01pRTOF/1VrpoNro5mpod5+rblpgSubc1e2cmVVhS+NvHqmpYLKfXxydIByqEtvxn9l2bKFn1luhc1ozK+WfY2DhvF0bXF35YShPDouP4dAp6upqM18dneUe/G4hKVapmXIlXpXSmBjeP+UfGGye2dzI5B8indApFt5fLWWq0VldomhsnqMgYeRdm9JcpCZPx3sYky1iTF1tZeamGtIkHwteHREb5aPRohloqCEZ3g7lH+NbF2StWwTN6hUTrO4gp9aYXvM/l+Xwag7zLSXOEKLcVk2spOHgoVmymNok0//O8qYcjeYwreR22iIYliYcrQlwk+qoWugfpT4wCKdWJ6UinGQdndaGkZ25n5wU2B2wVcwfKEqh6y4Rt7AVYNxln1FehQ8caY8NIGNStOssHEoiXygmE1FkiVkq3B7pJdbb4J7nImbOmJySNZvh4x3i2KNgyKxnmy0Rqd/XHamabBFg7J3QoV4saTHppmYVONin30bR3OxiIKam4Wji5JPN8otaImgx29URlGUeamEc5RlfC5tlbdvjpmb8psz+3yzDlpyDpV3fhMsqqmBSNlgayKMl1SCg2B4eHDeS3ovRaNEAe3Gh1GQzmh9Z5ikyLRIjGBYc7+T1mtcf2hvqIONz6n/VlRQirFsQ5JpeK6vYGqykXt/kmSZsJiTnc5zl6RbfixMzI+EjkJVaGtXh4Negk9+hVG+YF59gnMOcFfbj4aPgiRFSESGiyNJf25hqGNz41Ffk19ZpVaXU66TSZeFfliKTX2TrEdVxY7EbqqENHUewlBe1HF6tGZ6o7WcaGe9bI2uOlaZjXh6q4AtY92nQ7Zr/4SGiHKaNau0jIGahYK7dnSqV5oPcJqdmmqTpGN7h6SRXojaicl/XGnTR67GpHtbJkxac2enlo+WVpuviXSenU+CzaGqnnBoTmNDuSFOVqCJuoeMaXNvdjqjvPoZY4zVoEqkZY15R5CkwKpbeMI5cmyVOWFXRpeBdnBld8ZuZQV3Rvmka1uIpX27mt6uUaF1cJpXLrNeOaFuD8Ofp4eUZHpDjp0t2OV5P2hAl5GZoQFCKmypZZ+Sl8Y3nYtclHNamGx5RZSMuYrOfV1xgqqMb0q6w9SZ436aTOR4T4vXSIJsiWGdaZdder3LoNF2od3SibYuzpuQblrphJHqaFKPbqWl/6qZy2jEmMrPqJ68ZbKUqZCYhSwnm0hj7pp3jTXrSkjZPm50pYSOrZfKmbM7M0sESXm9n6+gfC15l6RjgG1+wWC3tX13uax4TjmrQ6EoR7+P1tZ4kIkXnWdTZc9MhXaPpr9vd2OzPepWj17sm45HBGNgkHpNvZ4fiVPWRNB2Z4eQk3NdGa5Usbd6s7vZrGrEhbbgNS6M2YCNhyVwQLJiK8jLS3rNf2OzQ9eZmWcQjD1dj0SbdqHLhaCveXVzaE5sbKrDOmFosztGlbZfpBzvXHH/SlGieNPCgr1uRS5pxCuLxYelQRJim5u1cKtLqDyBjoAzpJGlrWeJjGKESKOK5+JIX4dJmW7SRtJwW4twYIFdoF8XGrpSVlyrYj6Py5OIqolWsP9aNZGtsaqVS3CPf3cewVdnh3tzun7ZoaiYk30we6KUhvCxjD6TfFCoViTbip6WIYdIK2y1XFnPP4B1gOe8m3lmlGhxpkWEgeS4pVp8SICOsWRzJFWKgl1ehZcBLXfVNtR0kGxJZ7Y2dXSorkKIkXZkJYWLUvZtXbxbiaPYZ+XPbxM/mlhqjacxomhloppjrJaKYBVxTVxrgjWFcojCWImLekciZrSucIgoXmZ3ebfLdcqHO06CwUBKi2FufkZ+sYNipDZhi3Py1bt42l1WbZRDuH5myZuQpqRVklzRcmOqfM+roqvGTGivuz2kcai5U26IxG5qMjcetcnYW6uNTXW5ojN0hOxatm5vSj+JQqyMRr1zbarKnHp8eXCdgsZoOnWuSB5rPMWan7Ncja76m0Fe3a/Dv79msoK8pQGnQpIaNaOkwrlnVp1tkFZoiYR8q2BMomJ6rYtTnlCiteSXQ4lfkjRVPv/RoLKpZNR8aMaPF6GXeGSNXAhbp+V5po6jXNNzHHErqGmxXn/KPppm4HuXJJtu0K+hVTh6X9AcvNNVioKnXiePVlqjoSaceuZgxkx6eT/Fkm3ceKCEf8iCfX44d5MkhoRD0ezBMFY5mJ+4ZoGNZMxYjXm5lo3Sl16ujUH/iJ96rJtSlp+5nldQhHedeoNdo1JhbjaiNzzWv4l876AmJYVtzXUzjaxTdlK0VkRNO4ptUGhhZ4M4XlKHmW88LLR7f7CG6Z+pMb67o66StraVucKVFSh/m6IKssZpkGqLsnxbVUbMipuyU16hi1i1X4YNwpajEn5ayHvmjkt3Q6OQVETud6TqzUh1oI6eeSTKPoGelX5AXngZecd7JHfF0q1napCXrmYOj0ljkK2PEgFyhaD3iClBq65faFSHsFVUhzpGi6TvRYkWZ7ONQB0rr57slPOyrYFFn43Zf3eHII1sm52nSLDEpFhbd6OLimiAUl1shYykeICsdb9TqemawHzAULd6nsZZUKBPoKZcio2Dj5uvdGeSvX0ti4tdWKZ3hHcxWJzCS7csOF5Ts2ptkq5shrNuc+RckF6HeNtJanhhXFehc2m0jZR7epGlkqO/ZYmOrIR1RGGQlv+pf+dA4RhAna8yWVOhSoyKk3tgq49Qg7JtP3yomoA5V2lgl7mDj5eQrEmgW1lpc7FdbmZqqX5WiKiRxiKPlIJ8leCb7uJPhHuydsVGlVxRvVC0jWSOT7KwdXKUqFxVgbWqP1KxhbYfbRpWamJZSx1PUI9Ak63/w3yfc2ONTo+5jYGzt6dHcEAvoH3/YJ6CS6iCI4WIhWuUrpmzU5qjcoHc0KWyi2CkhZF4aqVsdk9Es2+MOw+Sg22SloetYYF1Uo1Nhmm3eIlMMpuGtpNBfCdfZn0ra3hgg5yAgVuTRLJan7qDdI5/cqBUW6tzp2yBnpWcvJu2eYOMmK96aW+MfZiYaZ9pIap4w3KLdcVtdWwySZBXfHydk39/tpJ0Z2STmMj/PIlvuYmdi8+ITmWUX619hJVyc5vGVrhjO31ofaJTudl0R6eZV8dfj4O5YayXTEKG4qqOgM2Qba57w1WSOi9PY79Sq2uoglCll4epaXOOvVxOR5DRnHCbvY+qEoyBWY60mIRFtIDUeJJz0GZehpteonRllanQi66PgWF6hbOjq3t6aqGgk6uQ34Ceb66JoHl7vFc4rKOiYI2RY2qSaVWhmy504lNgwYaWYcGDAVdIZH14XnSAZoegi5duf4SAWJl0ToZkRJCaQGVKjcx1ZqqWxYaHemxRiLNxc4lvxK1LstSdb2lw5YBsS2ivYbqShViPX3CYfYKhlYaXdsQwN2aZv2dAcJ6jsJ2UbYVXh2CCf2erUUmEk42yX34eeoKihbVkhV3NxJKEm6KBdGeJREx/RqldqZF3TJZAqlgtmnJhUQGRhXqWWTx4XX5YgI0/kXFwQKYEoX+fZJ60oHTGgYmSi5JymrOlqV1caNGOY9mtdLp3gIat0Ea/cpZPoFq/59iHb3Utw6+CXJuNvrZxTrtTfIY0Q3fNeYaiVVhIq35y1nSIfcp4JHd7d6eqXQGLbWIlWY2EK4I2Z7BhWYRXh0Sdao5Ug3S5pEJ5i2hnc1egqdGHYYeavYizp4bXeaBPnLjJjHtNZsupPJhF4YquQ0KYZliXTqWUiFuChUapibSkvUtSaFGFnrFYm8L/fpKUxHc3cHRw0jxkv1h/V1p3TH+OdoKKo3CUmkB5l5xidqlTVWmEVkSWpRd0dYwrUWZvc3Mfu0ZPPIB5MJZRW5p7TYPWeYOCTsVBjnUmP51gpqSh0FSVox1dhlXQoGrBvL8nRWTQSFupuZ6c1KRvmnl6et66blqbM2i4q66hopGmfViT4tSSSkWkZMDAby+XV82cSVVsZSPjhWvsH8CV/5LMUTV5b7O8i2hhPlKGYuO7QXR2ia5amJeXXK8Yg352WWNcgJvKaGxKrWyKxJaIKDjLR5G9VKyfRt+XzWyOCKyMhq6aVWVAaFerk7Kh268kl89ka6KYiKV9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gXdSrkZ2ZFVoVYd0aWe4lHKLgiWsrbNWc4aclXOyHrZk42eZiHJffF2IZIdvfBVYdXlgcoe7tJWAVl1w7GRLqAFr1LtyWbqfaMproY5+rl6BIWGNXJFqWZd9jniW0LKJKZRxtT2mggF5lYFMQaoylXh5sHksES14hjlvaHexgaeqi9OqV3llhnxJfHFTc35UUqF7cmWCWkJemdyQk6N+zUwRV2c7clt5Ym92m2Jyk416opq+8aqnp2OOabYg48y5qqGRm4bSbMFqrp2XfLZpsWNnbFg8UnepdkRY7EWGe4RtedexOKmHtHBaE516gjVcOZO1vWt7UKihlnJ1mWjUdna9a0SXa21vs6Gu0qyWhKe3ea2RVliahbCcxYhyuVNrwH9MTnfHkYiEoHNyT7mUhpe4t2DXapudl19UkgE+j8mNOXagjJtBdaWDiaeTkbqMU8C3WHd6caKQl5F5nF+qj49mp2hhhnKLfFA5Y8SE1myVZ3OJhmhZd1iKf4+HpH+MkYJdXGhzcnCVS22P/218iXp/XZZqfpNNzFJwg5yMhWa2mrdCao2XoqGVcIFMhpFYajydiYeyonR8e5xulHqVeH1vd7pWmqR7pXWhjquKu4m8iKB+cLCVUnpdc4sBmGpslYhUZH59cKbL95RJcHOOlLdtSFaCyL9uWZFGZdFKRnqBi2fDdIyVrJ1ZcNN0WXVpu25ikohLgpeIjMN9ZlB5d36UWKfAgJVsLZOplm5Xf5uyk5uDH12ai4KSfaG6xKB6V3OArl53zbCEZmmEj7N8i6tcu3pxaqt6UaZJlfWGW19lWzp+fokoooesAWLHtm6yrI9gaVOdWn2Jep/Ol7ZaeGCCmMuMoHJfZk2kgoh7QoBhX1V9g0iReqOskn5IXYd6Yp9SPXc8fqaOkoifgmeFq5mXgjddaJCVXzeHbk5wgnBzp2prhVyT1YCCd5mJWrum2Hh4uV2rfGKbeD2XvmJ6dzjVb1Z/azugibCCQa2if59sZm6UlbdiR06sZEJAnKK0Y3Zlsrmsqf+RS14+vV+Fs12LVpTNsrdlfKJ1XSBaasSNdVt6vz1XioVxlnaKh0p5qoSVsGd5oohXl2krhqhtqr6Mml50tW+oiKhzkZWIqGv/zKTLjYLMeJygknNXhNisrNx4rbE7sl5tlFfEk1+fsmZrM2ijohoomIq+gyqRabxTUlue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wWDOgLPUjTJmRl+fkZHCt3qBmYGTU9CdlKyFmVCQtIha2H9Ll4hnLYqHNo5uzihsdoN5ZnklkYVMPG4Rh2QnMYyiKYbHo3GyaDIjs0hPpJ4ipKrbclioiTWyasHS81i1ZjW8kLqOpXKnUV7FHptZrn2hqZN8ilzz0J/ZfKZsWWk+RUeSP4C7pHt8Z6W1gWrssRqOhX5TVKVyrVNd/4wyna1Kkbyla5XMiHZXKDORUWKR3l5UpJ6JVql0fqszgZaMn42ptX6rc1mMuoyTm4Vvkndoj2B5pkptpoeXjlOzrqxShotYZk1xn48svVZ9mG6ko0+5RohWjo49EmCb5IJKa01xZ3lhcINPpKJIn75aTmVhZoiJnk1pa4l3enJl2pt7WGKAiV55fW//a4tKnctcfWOBjHhbo0usjkhlQaRfZo9UXWd6jaMvftSXqltwml+xckp7lIiNQGydkE94Ylg4hGSkfUyyiJl4kpd1dnyNaoyfoZScdE9+hD13tKWKZZekknSefVqBb01lhnlrgLxriKBigJN1R1qKTYeFrH6Pl6Zngm81os15YnBFspx8IAFofLWFnZ9qY4ZwUFFAXc+jbojKgpl+Q5SDi5SoIqRcrZKkaHCBTFSKsjOGJZtQp0mNZ4hOrH54/3mylZGfv+tuY1+JmXBnjKKmmoSMnlFriXaVcOfBvIK8mIeYr2l4gri3RqmsiaxOrWlZhKeJlZGBXHDJP2MzWoKYW09fTW5bdZ0hmI0Wc7WKoaIZimm1WyHUW7I9p6KLiWlmKImUpmZ6zViFZJGEp3W5fW6IboCbklrDq51bfbGeq3MuXIeklFS9kSdsNXxFS4o0erRYiVN7Y37AgmU1lJpPVXRKVJMxWpxGan4raWqWW6PIfYWoqsGWsIBd1IiqGXZ9RP+kI7JZUDx2apCdkXaScGqLWnCFw4YapYOMcELuRZx4mo8yrZ9dPlurioV2cqWFkYaUXpVeYEuhXK+MirN7h1SOWWdvqIpyX32QNZRsoaljjYx6/21cmUlngYSbcnZVqYJ1fzxgw5xyl0ZoWahqRqp+gYil6HsUiYRllVUVe1x6mEJneW9kg3pEvn2YhmuYhm5hi4ZQcahzk6KBfWMSl1N6KmFzUmCKe4VHY2tbtMCCgouRWU+XSYRdjYGdZ3KWYnJwmn2FNVWwXJqCk5VciFKNa1SAtaSQgY5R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YHSHdpqoE0ODbXBLfX/1enqGTV9cYzbkXTOFcy0zT194m4+ZiWJskCy+SFt5oaWdiphvYIxAPmxevGp9g25tnYlZcEaDpYGSilWC4rlwEUCJg3YqmZywtTpNQkBTgphxmqZtPHlyhVOaS4lxs6JRsplxVmmCeF+Jza2jfqWma6BrTXJ8gGGaiVaMhII3a7W8kv99rZRlb41GiJG3O4mlsqt5gKGusWp4a66QcIJrnEW6/3q1XmZxSp9/laipNqBpr3pwc5acbIWXoZCcf3ddY39vf2+iplwIXIt8k5h5WtV9fXBihJm6vWOKhHg7pabWVmVndWFyeHVgfWaImbKPoXeAT3SLkUxco1doXVuxiI2GsEJ+YV+HkYqknapreXi4qH2gmrBwfoJDeqeDOVNF7JSXxaSyfjcnumV8sJKXBrt7am+4ZVoBX6RG6X56ml53gWyLRIyOaUmlhmp/aFbGbFWlm4BdR6OZx05Q1z1Ia8ZomEiRO4s8gDlkqHh4S1vLroaqr35bPpbhYntlh6l4wJ2Yp5enq8lyavG8dIZ3soJbaEmMY6CCcD5YUG6uJmlZd4dsylqsV89Ht12ombdhcLqjhFFwRsZQHEFxdEmmmVRcoVqGZGuDpJGUH7VIeI8zRoRzzXSWb7WNeVpNvqZirJc/qHBqgK+NfZ9DgnXabJ+WlaCy0HaAfHdfxZChAXOHbWSha4gEL6JTOKMpfJUxdnbuYIxhJ3NdWp+Npn6ndnrTnGVRnV6onWqpiN+DWWJ0V1H+gaOWaF+QqZCGkIv/midodGGxPX+ATmhEsmZyeImeY7aPrUmxjXG4nrJFskmlpnN7cXVm1LAqWWFccz6vhI5zumSDIXOYeZpRqKl9Oae/e5SOPnV2mFV2KGNTcEGUP6VRMaieeZSsrZ6Tr4c6ZYTHaHBudslcnL65vuOKpGGkdc9YXop3op9+TqZ1WWCkgXvB8UuGsQGljbK7iHU8iIiGm6Cyc5Tlel+ZlZiKcJtiPVujcabFkUSIaYdeZWZ2nrCJZGHvtY+tyVQrUVttU2l/nLE8lZihm8h9eGeNaVjJq3Kvg4h+ZCKJicdvcddZKYdpj9WhJ5q7ScxttG2KWH3h851jmWuReJu44lC5bYxYfHCFjlXcWT6KY6fPVmqaZHnPcW2GvXcSc5umYoJsvoXHfXFWa+pkYo6jwdeVwQFGfFSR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jbVmrr61sGSXmL5vPlKApX+lECts23CeU4pzhI2td45trK27XoipjIuDe027UY+MgKBCUbFzzoiKSJRhY2WMXpX/S29/hrhzl41iZ32odHU6dLCyrKGdU4lznJiGjnmPmndaf3t1hayLlYyCcYV3cZ+2bXhuzkeKXpCXjHSfeI1oq25wh2Jpi5tktGhRdYWVpnyZh5ttTL94oIV/Y3d4nnlhiXzLbW+3yElbUniIkIeSoWKVoGyCbU1gdR1Qa4tukluBcq+hkVaUYox5bJhqnqFdk1GYkox2wklYknVWr76JkKCMnlyDa3RwSlFAqYCicJeljm5VlMmQfXHvoopubIpyT5pToYOKYoO7in1HNE6mYv+Kk4qIY2aZdD9auIaFhXdz98ismHOPOIhup2SNWqCge35rfIOLWsegT5BhY1+zs3F1spdbk3iBrmF3w1CIbmyDAVxzg6Npc4BRbIaNeZyIjrGle5VmCZV+map5gTg6eoGOQqwXaJ90Rbh1j2HAZGyhd2KKlHljPHghlW1/dINwcYvpaFz0MHeQhcKmdpVzzIevZ5CwcreDfpOpdzKKmrRlzGt/RQqacCZRWGp7PdTAF4g3v7hjeNjCv5GaJoVhxZLyqbljoD6LgIlqhV4oYWGNVp/Jh+JrknChXYxXbU6KmPkxuoKhcrB2uptjgHFbnUqTVrOqmpVwf/KVav+xNQxxYaPSukGJZqm3mpd+m1xZo9BWOXZ6O2HGSmRgemtkoK6FR46ng4GJkn+LRrSciP9hkr50SIpWV7KIimVZtYO1Zca2dmpqo0l7hGyaW3svt4BqrpjBiHxscH+lj49cV5aAmKUyb5RnkllXcIN+XnmehZ5Ou3WPjHJh1Zmmw9uJUkiXmosk3n+RaIovon6QdUxqClx9VVnEa1poaqFlfWSfe5EkZB98p45pm3nPkIB5iXl3goWjhYmDXXJrrHyhY4NsQpi0aZ8rjZtwspAkToJ6tKSYS6qCx7OfpKFuindqYFKmiFCtkU1WapynY86Ms17uDGUdyJKTZJ3PZ5WB1Z5nxJ3/r2qbgz46jkmL41ZfY4vPbGSqoFR5t5ggqjRtZCOBm5PM/2+ImGeTgJ6bHYSVgImsm4Wuwp/9hHiq2W5PrpRjhVfqfMmovr3DeC5CoLV/S2VdVayQp2fPbqtSnBcuSnCTebxvia1YU7thcYhyq5BXbsh4lDKycmZKrFFvaccUhKS5lEaOUHuDYZyup19cHlakrHyaXpKClql1tauRQKN6iZ0+V7FyioaZwR+AclVvXI5UNLyGYHt2O2RU1m+UYZ6Cd5qH669ckZEwe26awVFPR1xXrWmnnp1ReTcnT4V/p5W2mlP/iXN0Zniak494hoSDOJJZaXhSdsiplaLGVnZhT4aZeS6Pfn9fb6uPnqQynIDFZ5GUlbZoNpTsUa+3WpCLWqpswLePb4x+i59Wg6NycZGrYWFJlQJ4zkWlfcRsk5Wwn4Mgc7LGs3/Ex5B9YjajtE6tN66FRpGNW6qDa79rjjXSn89mlm6qGFhfuUy6hzJKt20MqXtBWE+DkP+uryiIvsV2KWFnoDu7sGCifKa2pNY/iUVZcBWPZD9dZJ1QmXhaYWtrkpGKeG6vXXLNhZ1sVGifeU1mZ1B1ZZOgbWNCkrJynP94d6GNi2DVicuGjFB+imZZlHZdMqqDtXxqfX1jFyBKhLFgpXFtVHaWzr2BeUKVvKyZkTCtT8HvcLmYWXNqfNdpaWNIgWCB7SxumGlXYKibmGWUj2dVu1Jpb4qRXUqwOouzU8eif5Q7jJ6KPKWLfXuvcmhzqCNUp7Crj6eZeZa+j4aem62WVl5GegqMeJCEjC+IpXl/d4WKsJdjna6aff+GRSySnylLkIF1q22Vq02MfNljaJeZfHKKYXiryTWEgntBn32NaIh7cLybaClbzZldKmGG33BQYIPkuYSkeKhbTnrBd7N3sr6mo5eWeX6Wo3VdZaWYvI5ni2treZamjVBenqN6D3F5lMuOeF+GhVK7AbfRuaDWNIobt3WRmWeWvzHgvhqTP5SFvo59lKGhaZ2oW1G6zVhxekSjpnSPvnJ97Zu110m8lWRlb3DOuny8bMBuS5K3eZZWnHWPQJpzy5JTjIekXVGGe1t4gGOXgmIhlsxzimlQaX6LY2uFaDl3ySOosP+bfXahjEGm1Diad2u2caJ8o42huW1hbkqVnauXtiSEkHtWcnOnm2WvnJRFb18xtt5QeWlQ2m28mISPp3SMfnSCX6xcW1OMrXRKgUduP16Sx6ChR0SE2EI3mbC3X5lsi3yGYTxuFqI8e5SAYJBugG//oZlzWEJ+eNBzYryBxGigd0J/QlyEdW5dYXprV1N3oZmgy3d4fJyTcp6jU56zi1acqHJIbo+NxpxClo7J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RJuafo2ajDE2X1vWVqt2ZkRwbTpsYmhLWZ+As4RpgUqCuUY2kqNVhJiCFZZ7vKJ8iHt0vaNkVTlYZpsyoTBWwqlzg3emZJ9Iech2XXeHjmVEXqCjfNqcmgFkm5bVUYdpWLtjWlpIXpyRStimwHlEQ2VmalFfoqSPqT77kKFrfwNzQ3ev2JKylwx2Xj+nzDh/orFUtmB3aYxbuJRIhEh+c9ZhqWRsbHhfvlxMl2JxkKpXwKaIgKHHk4hx2hVtmpNdosxlPYFnaHeXqIlbaXSjhaVpx3+YlIpgyv+Wg5yiaXWFhZXbsIyifT6vk2tqQ5xHPcfCjWRsbnCaZpdihVyAdBxPZ5JcqJuSsnl/iVR+Zn2sZaqYT6BjlK6mYLdsfP+tZ6KaemKHcYa8oYpgebxpgMVnsa6bnp1lxFZvVZOhrIWlknqUfD1PYtZPiGGf1Itqc1vph1uWW3+MUG2IhXusjIuLjcttuJtPWZB9bymxQouPuFCC2YtiTbGouF2hi259tJNjmaGLkXlKk3dBt4GIbqqeJTuznIyomDqzM5aGSM2Xi52gbJA7jMw3p6GTh9hieIqkUXOJVnDFVZaOqptkoouQSYR9aEuOkjhFsp+oq4J+SzpSor1bVZxJcZa2k3SuHLZf2mlmdn9btmZ/kT/TdGH/rspNmmigYZ+AXnVylMqVQTGcYGqZqYGIqn6aaGOBr2uKgmyNdpSNVoVZp4aZAYdqhIBIi4Nhg5R4uJU7U55aUrRpj6RsnYxyj3NFvYKuuqJySoaWo6eqm51JaZNjZ294tI1yv6WXUnheWE+LtqvZro/Ue15wTouebIiQmGx3kFJ/XmhbkI6MnWFvs3iXVIWSy6VymZmOnjRspWpdvUcwx4OPi4/RoXKDpSZocWTSWoS3ipRpvUZgAXF+tJ16c5BjJHOyr5B+k4WLfoTkk7lcvEhdhYSJv09PU57FjFl9aWXwNqI9bHlhVY15lrxpV9WBXo1cel2LlZZmre5rhVB+Y3VOSs6uYXqJmSXSXWPVz3CzYG4vdEWZcJ/ejIh7bjGfv4EqHnxcRa2KpL5VkICRmGhHgU5YMZVXAcKdnxmhq3RIkWCAc4Cn0kee2rE+bX18c2egpbJth39KbzeFGshgdseRhFB2eyRqcrREdnmnbIy4jHNnWIRkn4qvd4VzbFiOb916eqabWpKGoWp3ZFtfdrK1akQQs7NVb8mGuIu1mU1ok19YqoWmaYCSe5TiUGndYOWBP532Z7NFxHC+THNS1ITIX7WXc2CzyCU6eLScZSZziQfzb5qKmWfJSGdogKIRj52QXNUj1G7Xf7ypiJeUBSelo5N4PHZ+R7R5V7sBQoNgP3alNWCGj1qevV7VYceDP1l3aJCbk2OZeZamkG913KLlcpR8j31qk1phbVaMp0xiioRrRkx5MH6ConCIhGlhV4+pZ2a1fV5+oXK3enx8c3VyenKYnHCVYleXZVanmFX/UplKrMeOcWxamaesi4CDVsKMf4lkYodoh4yTcGZ/i0xfonJ+iHLE74SLiZtmgYCHYrxRS76WdEpzv77BYm1RInKUbm63iGg/caLBbVJEq2zKmHeezZxm3HWFsqE+pEHddZJjuZPUpEJwdUJETIWSUEQms8FH3hpvxXxgcW+fhKZg/6tLeXdiX1RgoWQwTq19eGed4chRUXKhLVHIC2B1ialSU6RYfGx/jGyfYbltsFuCx2cBj3smfcBGYaK4EbZqm3hBur6ajl+kYYb+5GGEaaafkHy9LoPyhS6IgaykeFe9j2mNsnB7TM68eNdXeKJNYVrLh6yIZZ/ssD8lk99pZ71s14iVqZZOzHl/0eVD2bVtvIt7rV2CSE67jo2YWlJBgcB1jcVTbpunjm94hHeocY0uUYTjk2FpprvEjpSKoz+ZotPnk3s5mUebd7m/r4f8O9GOS3N7jEEBfnVraY+VX7VAsF2/sWRsbkGXrH9kqFI8zs+xsFSQULFOmKdVdGYDZaC7dFyyfjWpcLeWxlWDNWq4hbeOK3iQXqK6gVqjg11rlpZJnXOOcJ6WRo610dd7XgGQbIRddllzro+hxVJOnXGItTPrYSdPUUd8n96kiG0WYarHcKBcelWHU3Gua3U/p3xja2enamZpga+Unr12wEyNw3KGc4BvQoOExa/Om1tDg9ZsfYlPXWlLkytyc2i0eZuCepCDgFqUgMpAqcyMW1BhdlsiU45lnEUzn7RtnWs0lYuIk5pQlnR9Z3WebMaDjoGbi6p5XnltkXvokIiJco+Kg4+XTiiNq8GFdZadXSZad2Otip1/j61vyr9RfoqQf1Gndl57fJSYbnVzYYhmeWabc3ycVm+NeGyPZ59OVm2SiNJ3AYV4eq6UrG+Rj3OaSMKhrJqTZ4cqQqt+UW1Mw2mjW7+MlKdVbq5lnGBpd2yLjY2WiKCqgk+Hbcipipw89Yc7n4VCfpGpiGjTL2CIeGGFo32bX5Q81FCija6FfpGfjK6KpYp9UauqijNsynZApyhpL49+MW+B0pG3S61dLjKrlLJxdVd8eb9ARH5JAUuEqH+p5bt6FpWaUmqCsEQoLZSQ16Olf2OzoqCTSWZbw85mSJGuvnhxf45wZrqASXiNHoGVDLOOfHNspJp+NKNyz6BUS3W2lmvVWFg6b4uvdW15fmBgk1Vbdn+Be4f0PUnFx7qokWgBaD+Lutd4l8ptzJmIoXBpkCk8vmNXk25rjliUgGmUUp+OjS5xfIl5nSZhns1pplfO0oHQc7VkojaQsm5lcLB3U5aeS46zgJ9yiJVtpodhbV6Df5JRpXFazjeHr5JfKpKkxWdSdX2Yfq2A/0F7hz2wS7uhfaKlmcKCilOFldSnV2+xLEqwW39XnoSXeG67ca3yX3Olb5MuoEqcl1KsSI9aX8pzanZ3qU2qZI1kfMu9s4DyubGHm0Nzj3KGaIdJdYaPE045pkCqf2k9VTR/ytRzYMObcYJTx62RCmF7d2GbXHNoOmKCIMZqjlxzff9wX5574Y92WVyFojF8lsB6lcC/g5hGiqqGbZ+wbcVRc5FhxXkVXE1rZELTj+BagpG/sm5kUoNquHJ4VkFSZWSVTFh3qKZ8dTecc25ySaq8cIBsipmIqMSVgZV0bFqTV6FotaJ4yn3Je3FpXDh5f3JBnJ+aaaJ5VHh6cAGWr1dnxFWFTn63ao2DpXOPUz11s4CSenaSNkBkkWKkfXJvrTQTur2el3lWbJ1sjobTcoh3n5+sjM9zzHNIm4nAYHqIiiSQupl8wX5FTIqpoFh2P3+qglh6WIlXuz60hpePcKhspYjHK/9FbkuHf8PJsI97d4NHwXFfnsNyWnFix5mWfC/Rvrxzt2R2n6GfYSmVToJQhGQ5sn2wl1NrRHOUq5c0gKShZWZcQpxxYWx5gk1rvYldrGNyjG5XSmCaa6dUmIdVUGZ2Sl6+gM1xiUGQXGlYfmybbl2SjYVIZQFWiXSmgodvj3GDm5N2olWUNUwzVXx1WENid3yPtmV+rZV2Y31Ff4JikXyhaIKCM4u3VKGacKpytlpfYFaFdpStYW2Ju2CHe2fFknybjoKjYl+Wfr2SZC+OvnePf7JjcWtrR3GpZpCdcZxFedJxTYlZTZ1fjUkkcGWAV5N2U652ZXhEP1y5nk2Uff0sucYxlYjLW26+JcJMX4hHnkk2fUGbTv9nYJKZYY1kyb1KZJY7lnpboLB6Zji4l6h7dp6BrZp9hHd3kW2zYH1+WlxtqWGQonjReHJbl6SuLnY9WYu0c2hLfZdWkZmMTqJ5/1+bu1qHTEKfzF5bapGMhKSnf1N+eItQSU96l1m90IyXVMo4fI1oYa12pql0t4yZukt1kGEyYxyZOYhobIBvkol4hc2fiXCSlc52f15NdcRxbnWBf1q1MHihM2JYk4KCJkG1tzGSo6etWom6ar9lUFi1j4Zin6RNZ4qMnU+GpGrYb7BhnIRzXhpIhIG2oCuHp3NetaH/gLejtVqAiLmkEW5+RlqBerCnqiV+fGd9tEjDnaR+spdXen5mZlCvlmdnR5t8f5l0THWjlmi0yo2TlZ+vYCiLaIa+RZx9f6YzcEOojHyBwJaRcGy0hJmto7BdmpGou2JwYJmhKqWchGikIM5cdkF+gl5MhWGjXAdvOqVuTTaPLYp/f7KW3rvaXNT/LIJfdm5rVmGHoUnCmIdOiXylU1J7fPU+WXdjW4pYW1JEt4J7nZFfejiYr6Qwo6+9mnF5ZIhRoWp4ZXVVYk1BmJ6CZpK0jqYelWF5dkBxxIRkgWB5enuDqmSBZ2ppwYyug0Z2cGxvqpKGcWiKYJyEjZg4h356TpWfr9L/g6xFoHdidHmvjqidZpisoJ91YVtfe3o2amqgb3uYgJxwuIs4lNAnjYmPti+HZXBojnByZHCUhUeCZYW5jZgwQ23QkZhUb5ZavKFbT4+szpKumUWJjhSGbIablaO02oeAepBjkYxvd8eWUZyLjq2gW2xa3Wtvc89WWGePsKlHqbXNUlaAdnaegZKmW496aXSKdjVivqxGV45st5eERxBRi0+HOIB0gWhHspGYjaC55NSoiZeOOmqblTlpMidwhlq1j2zXxF15io2SZHRVSTggi69v2kiUZHuHWTqWqClu/49YdndOcVzamlWn2T19VNCBoXNcWpA1lmiyLZ5dimaUkzl1M4NhMpOWtbJ1QJhkpagWeZxkT4eikI6Mk4OUR4GaoaOnm7+Yk6KZMlxUQkGAqp9hcH9Ajv+zaFGjp5dRfpFictGVdcZpjox/W1+lxcN1g5RRdXODj4OVUmqHhoSNVJl7fY2lSzBheMRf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jGdtkkKTfjA7lDpoCVdOuf9BwpyYMFaPlpdFKFuRd5YqoKyFaIfBhBAfvUSLWneYbGaFY36cXHKmwrlSVNc3Zn6ifLv7PpixbDEuk8Eh60yjf0R2XaRHZK1w1qiVsOqceT17SHFIvXacUHhWrbJCknvaYa9KcZCUmkCiUS2zdJdBT5aJpXNdU5SzcEuRmHB3TaakvD2CoFNQQJuvcMqegDqdliVvQdJOmat/loNEb5GGPH2violXV3FPXLdLiKC7dz1iuQGao5NWdE+7rUSJZKxEaYs9RmA5kbSuhXt+gq5rgUtianqBxFB9c3z/O2VQq4NPY6aTTnFTYk1yhFt8ojHdd4O2wTuqraWndJSFT345q5mC44SZv6KdXJ1KZz6pn2WIXFqcN3Vme+7WaICeuKOdh0QRkq6vhphljXllmZBZfpCnhIWvRY5xnLx9hFBe5DiEl4NjiHUaeNeNctA+v2lJYWM/kE+Me6Onm1ikpY+wjKedk4lukZ+koVp2M6SSf7iBqqhfkI+BbXmcfP+ETXp4hYQtVzt1jIld3oyQhomRYjKHOG1wcKF+dbxDrKpoiHaBetibi2dYXWJysFCga5pdY3qSkMFjMSdOiYZIvJKDeIaKQmSoqGJFX3ycNqillHeJQ3VtcWdVi3bBljysUqFdZKz/VjGHU3WJoqhqn1xkqWyPY61ljFBuXouWwVaYj8F+dqNHcjq3eYt2cx2JLI5dZamgRqVkb2yEdm2BYU2xSYbaXmCNXdK7pRNyeH9AY0We0W5lplxAMH2tsytlbt9TLJWQdGSjsCWUXzyfXl8aq7hgb55tW5JPYpLBhZebqZCrrYaBmERslLJf7xSbpHm1njqwxJ90llCL1j3/pKmbO5ppy6JzZXl5RZWEYJRbR22CWUyCbYBvMTxzLnasPmJwUEacdXefu5hzlQ6l1pyuX4TGmIp3anlCVKiBeoeT1Zp6a7FVopaSV2+LZ5BYhCqReJJHX1VpLKFnbV2HcIaumaxXoHq+aEhybZhRmJJZZ16xXqKKmMDPkVWHaZu3Po2XP1JQhm5Zsy5+m12hcYWgWL53X3aEAV+Stsx+d3l1lSyWbHKKRqNlQXq+V8ZYRDPOdpxQgrFKuZ41arR8XViGXGOSXBuiC6dtTIxqiHq7w3kqo3yNS45xmFQ/qpFPvWDrh8CiuIKgk3yicIvSjnXFXM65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fJVLnoteopyyfjhImXZgeGaqkNeufTOQjpY+m1I9g31zhEqlRqBBoXWeiUOynWKBjpV4mY96k53cPyGdopJ4AU2BanuIk6KXgcRykoyJfZaNUbjCoo2jcF2AN21JV6pzgZKLPwGN2ZaWhamFfqWEho8yVXVwgZ1qfJGHlqWuaG5hi25kWoqgtb2ihZhUoqVYl52UmlRLon+Vra1brW99aXl6mblvo5iAsIlWqphlfUxGfmtJeo0+p6Gkk2+Bdm9EdEDLrKV9f4gjPpJ/j8NNb5makoXXXoee4HZtfFptYKGvh7mbZZhjUV0iklt5KWVifTJAvcytsHt0jodEfpaON3TWc0rEWK+bWVpcX5R3tVrEioe6U2BcsFV+uY+9oKC4SJaYP11mZWZ7rJqAgmJwiMK3fKaWV2BcgKh5HlJqrt9gwf+XZXaGkWSGZYpWi003NUNWRYXEpWLeV5KCbyKQg6OyZ6Wla3RJXjVWaoOSkS9tnGZpb56ExJCpusk6bbS1WYVNVWxyfEpEbOVZdkpWV4ii2Gx/gKtpN7Fbb2d+fDd9/8h7hTZxfGZbVot6jHlpjWTvr1qN1lJ1qtNgjqqEoaFcNl1empxNkXV3vZligG6UQpGto6J9jjBomka9aZhobYNfoKRob36XkFNJfn9FwHEBupnWgXmyNIaheodnXGl5clx2oYCEZFiKgoR8gZc/e79/uKSFbl+rvHp4jZy6eIO4ipuLPmlri3yAWYGLPW+LeXuMdHictFmKjICrZ4ONupJIlK9jWFR66HFPiYxAgWG2xUy0gmZfQ2HVTUuifIeQjJ5JYIU84ll7lk+rmLAWyHGseqmqam1xIVF5no9u/4i8dNl3X3VpiHGqaze9cIuFd3ZaY55HkWiws1xzKkRgkXgenpKoWOagdoymxFV7MNKvkmpjgH6NqFqnd35yetasxIddlHWJszE+TGyAwqHZJadCZYd/dnaSoadSfaJWel55hWRfgKroP2+7ZF6QfVqcAbYiQsOVgGxvjdBzaWfXcSOQZ0O+c1qPj4mEd4tqnD6FiH+CfZVsjayDt5I0vVkmgopbd9SRan66bpdwcslCoV+ZkoyRYjd2pXBnmiZ+q3eW3oyLZXC9rSqMcZVYkkulhoqSdMGSaHZ0oaW0g4aQZGl6pXG3VJdFgZp3h6a0hWJpdVRBe3h3l9OnhFSFiGRtXaBapnecdE3OtH6OhI1cXVpLsZSnimzDk6uLo4OKi3uGgq/CeE2Yr5mfuoG+m2vEjpdoeq+nYpAwnIFbev+SiEdCMqpKgHpmu2pnaqp2zdVlaSeCUtVpSINqooSY11EhWNmfkk1mooxSZGKsj4d/Zl7Ce1t8k29/fnlJnFEIvqpvfYAnp0G6kKcOq4ejd7dQbpWhpDNBcq96SCuGoKRsdQFHUKDJtC68YldUk1eOpWegi1aUOJJ4U7A6XrYgm1qKjR6uOJejtzqfj71ylYs2bzA1yZNPsq8lf7Vu8lRSErNfY6tNj7TADm1TueFRiEB9u0hbHGW/LR9+SkFCh6BPcCdRQKp5VjnvFSFc0UUtcpZo1lhjEY1rZ0OS/8isrpDMpHW2tKt5tVGAtglUwo7Galmq0c9Qmlp8LuSMp2SSRUOdgkWQyndi0VROl9I3Uq03YaeWxKfSuCeRpUWRbXoTX2Knj/pYvV6bdagbW3a2kWrLVpVs873GkDKbeqGtTIZ3lLNxYXJ64GmkhmIrcKZ8mnNgn8OIdlFaPQpkD5UxX2YzcbtJ0wKN46YZk6QtYkZJBzirgaCxo3JsL3d7hmUpaWeAbr6jsHqMwv8ZbGmBQomAO/9bjp+5Uqlsgm+QLUWQwVBYeqhSbIL0Ir2hOmxwdKKKrWp1Q2G3oGp6JZRIVX9+pqvpjpg0mFqbnkVrR+Cjv2HEUWNxZ8xPfbeRo72XZnmAuGIoT5SHbGZCtR2XUHlwa3l0hn94uTJ6O1G5xq9AtXymU1BpkUpcsJA6v5dAsGXTN4UlhjSqGbhr4nxu1Ai4nE2oQFY8V4iFRsfYULUjXVKzwFdvr6RMxkmYfLw1o6R6DlBmYXrscMU28WOctJimsUaCg1xwEYJtd4VPgq5QaKJsQqtjpliPldBbrHsBqsBwZniH9oPAASGpbrRaOKiNZ4m0d2eCXIRdk213XmJyk1S+WXNoQwF4v8pgMnGDSbQii0M0TXpzu2GatlZ0TJ+eKzIGVaZtPribQWWfkVKik2d9nXLCj+C4Ub+S4jaIZX+uuViebHWTj2B3S7TNp5ZiP7Jxujhjnb9zf3nNQUpkQke1caRsolleYv6Il6W6T3uklr9xv2FUiFd2SI1/douMYWqbbF+zz2qaZKgWZpdfwmgriJwBkpFWbKF2bUGjxny3tYSyVXmxU1lfmIp3pI9hoIpFbGp8epFpd4yZjV9YcainjpNDXJmKbnGJSE0UmSNuYlIxbpN3gn1cp7lXppt0Qp1wcJufmFW4iJV8xnt1RYCNlZOSiJ0oxLDEcL+CWYW0Wjqjal7HwZzPjWaDRpVgcU14msFzSWVFyVhPi1+gipxviIqbaIBGe0jIXJ7FPVuY1ieglZkMqW61RLFkhlJYH23TVKSPQmwidXpwk4KgfqFQibhvnqF2oJ7QgT9XYV1LxGNybZR+pP+2gShppl8imno6j2J0nYv2w00lfj9hh8GWhn5kl3VwcnB9XJ46WlyJiXKML0lItKufjElUR4luQYhGZoChmF+DUjgngZusfJGEfahlcrCkYVuudjKRVaepAYmPYy+eV2KUg36bRZ5mgnBWAmZHmmh/f422vH1knLNdiCdRmHpjQ6CyXjWBapH7WZBwfoNZm3xamzqeXIxbWF5ms6SRK3ayd3lZZIdiXpCcTXoovXSlUJ9khotK+WGIemadgJF6gWpFkDufiLeBiY9goWlgc2ehiVqfrXabibJgaGxoZ+hifWKsh4xwXKZqq5h4Oq16gl1jY7Iwqv+XmlpciHlimX54jJWVm6pkhIl/i4ihaZihUcmEa3GXSZynf2Wqe0SPz6tjeL1yzZ2JmGhGcUmvt1NtiHBOd6b/oqujwYpteF2xVNSPWGhQf4WhV3BxZ2K2p7o0hlmcapaCdaWyjWOkllpoXKpvmaOLc01OfkeoUqiBi6qGlmA/dL1JIXOcXmKPjHuQpzFhk4Bynl5piMdVhl+eTlOeknpoh5KosXVwdkKA4INisDWkgXmAo0hWo8KElGW3kJHLScZlTotidG1cDr6PuXBHUGujpM5tgodHjHm3aqZifqxfwFZVdoiKY7ADZJUoAXxkarpxh2VTpHCpPHxycJGDbKiGd5gwtGhWcn58ahSadWaLX6KaVZ6HVT2Vvm9tRHOwjGLPbzKAVYKTlWp0O32mmVx0TnaZc4RsYlhuq2GVcpyFXYFpeGd9UYJ4U6CjhWOUaqZ7j3uHZ+kBo4BnY3xDdXtmnbahf4BxoFWihG2Nca1BcploiWCEf8WbmX1/lICAkXmJpXCbenhToJ6GhZhjh4qamKNTamp+eFSGbHKuQIGZR4JdNGl0mo1WbW2mfn9ehpeLDodqckkWpKC6gkjXiqpMJ2qQnYasdThVkJJPdagzTqSmkpRgV2pqmklXfeO7RnSEgqKDM1tsf26iIJplfDhX1G6aqkt1e0Odm2xpUlZVg5C6YUZfnx1xsjusSoV+WGyGAYOYl7fekLmvx4ZlfIbSoIGYbIh9aklvX3V6f5hymIOZkWKqTWdmpXprq76OmoF4So5Wm3Jrpb7/jX5akJlNfixKlkZOd2mRrn6HiXOCRpxgqtN2nkeGhYGhYXRwJ51LsZllP0yOVm5veKWIomZUd3uSk1ykeYt3cKSiaJugd8FdymzKXVJcv5fEeYGfU21pmZOfRalfro6UN1p/MqRhkmaMsFmRMEaOpdGWmoNI5mNQlXZ5hG+FsnyVs4s5Y8aKka5JoNqqaY8OVXz/nn5rgCwkOoX0sB2ej3k4iWiVw7xndXyF8913Y30dVISUV2Ghnsl/5EpFYmx3IB1mXLXBdI6enW91bVCejWWVm7SkNrN3pZtWrPemRmaibJC9oIqaMUyCqzyHmj7BZI21mr/Sk1B/RGtQfcxbteNsfYasymGLYnSJVk+HarhIoFqPSYqVoYtRkJqYXUprkr6UsrGGoXSXbIqSvmCign91mJCaX4/OrIj/RoR6i6mOPR6zg5N+iDqAnzOBb2bCVYNpjHFA3YDqmm6Lc1qF67iNO32WlWJsAZdorHopfG7Qmzp/rKambIJWZn+LhVrfPT1YqZCjrtJ8eYrP575uucX0SGidY12IWZN6opyBCLZ9jX5FpZ6EgCvJuZCla+zlqdXiQoNcOWSm2Z17noVeboLPO3uwwMWZZXOFmJ5iY2/Ao2PKl8wbbjrHRnh3qTZoN6xDUudtfXKlfaw+joyOT8ZOe0Q3fpo0yKh45FSz5ZiB2HOaS7ZGfk6tYTmjAbvSzJ4f4WQ5qptqiBdzGyF1NZBMhETeim9LbBJMLVSKzaS73cRjYFl5W4kzHHqbgs2eqcSRYVWUOJcdfoxdecNvWkBpwU5phgFskz9OpbUIkPF7YI2XRSBcgNM2XkRnYqqCjlGAYgpubClzDpt1cYuFfIiBpVp524GrrGpCoVbpcfFipAFRcG2qd3hqiZR3H2+bQjrysTJPDDI7WkWnn3NOY+aFwDuj8kPDTAysi0tTyb29qHFFmpTebJ0/VGZi4x1gfUqIOEW1e6qsdYurGCIcaJ68gUhfU5t2UFFhYIuMkqqLa5+PPnJtc1Mxl025JPotgs4GZLtzYF7LsZxc/L5unf8vhUl8v2qdTX5zmFJ6YYstepO1dIF0pWg5sZDATIWKfIhnjImkisNNZF5+WV25jmPAaXVup4BPWWVTRV+ewVyPXIJsYJ9bm0eCToM/a0ShglCspltPmYrZtY6ao09fhYimml1lh3qKnmVvkoWirq4BY6JEcodoRXB2rmJaaLKUXHOAhqNVk5Vvi7V7lYqvdZSQpYw2lGWYOE2JdD5YZomFebGTedi2claVoG6cgZ6xjZRcnY1KZmRipW1ww3Kyv5yTs4GuoKu7rH+UgnNOVVVya5mqiXmgk5Vms2VxYZ9kunDFu364XYDUqa2xgcJsbGGjr3yjfrB9pow+kIpOf6+ZXUSnssCPcMRMYG1liIpmQ5T/dVV1pkNtc4GZcKNsYZ9OrmxyvERufIp+nHWrgVCDc7Ny3jKmcIWbg22Ctmhrf1hubF+LTaA5cYd+PCenfJiLP7x9Tbhvr1h4esRIiTOUYYiDaKaIgndOl6Vss2OuLbdFiiRddXGXm36bjGletaggdpKFhslskHc7YE0ymsCFa4hQaI18MHmTdJl2XXk5x5E7M6uTlK9vPi9baHVyT4+Lc3d1ek8/XWhziZrASQFh28+Sz61QkThtf6JPPKtUk2ZIsFuamWyik4hRh6GBVZmvuHVyuSfGUWtwmHdO1LZxtqF3pomNFoRvkFmHYoyLeAuUuHeocZ9jaz0gfYCt/2yzhpMnuq1pZU7VnHt54HGxiJauY0hJtacqeYmdsYh9nvRapkF3k5SHJnmW5buEg3d0dJ5y5bmAv62oopchqYyWgE1NRVN0jbhvrEpTY6R90YjHu1mEkMZgVoTBW7xdiH93qaCAo5N8rY1nPXbJkomfbKfQZYh5iH9/ARVRbnK2RFavkmCXil2CTGICuLG3u24tZmJxuNGY4COMio9bYyBvrKJ2PqRChnRvdFa3VIh4hpt3fktfkP8HkyypAQhKi1hELbuDZ7JIknmkXnWaX4JfssNOKrC6dJO/PpxaRW85aGumgZxpCTthdHZJdiRoiHbcjsszcLXNrz5pTF640pStZXSApaSysERNd51eRqBrwHF7ioHbi7VoTFDbVUtPmMTDTH2RZbcXgUVZKXjEfGu6QJ2gpJlDv0dxwldQjo9ZcUV+boXViFimpKqsoMYjoHiwha2EnYmcyYOanHVxoHZ6xru6tMBiQr+sqIKrT5GHiaiqsTKSZHeHaG6DW1vCfmWmm33d3JOqGIhcnGQvklepeU6RWXdmrqs8p/+ufrCgIqSjfGerc0pfoktld6/Ko0a2bk6OXJZ9EFKQik4BZaCyZpNjWVagQ52irz2Gi52TlDNu0ltsy0GPUYF4UoZef6JueWJdomBolIOgBJvLS8N1ae9sjqnMoZJzYa+bvJtWZFpcTEhIS3FAfGNpuHOlFF1ymYamnLu7dzJkbIx0wI67k7OSRsNfnXepkUljea+YcYyPanRvmnprZ2tnlpRIiitwkLGLU556o4uXhI9Sk207vHBjdEh3j3K7foKqvph+baqdd2iqW5yBrEODgX6jFX+mW4aljF9yiUpTdnBxi/9VgkQ/fTVwbD1+IZJxF7qPaT5jbn96S5e5RaGGl7LGVUu0s6CHpXkqeYKMZ3SUtnqP71TGnIiWT2fvTy2lAVuUvLq8ojB8WlV+OG0WNHLFM9eE3csvYZUtWThbtSufr4h7hmWlgvB5YZCtZ07CWLuRoJNzqppUUrLII2G1lNQ5MR6A32GIRA9/nVdEikU4ja9Wd61uPrbQ3k1oQGGRVz5kVYhqpGaRJE85S6lSOuuXqGu/nYuiYcSKla1pblFpgYuCfV+Ab32wusFyW154tqRRr0mFaWh+fHSFnT6GY6dbeZFmlo6Ug1x4rk1sYIyea1aZj4lraXT/hpJ0eYF5cMJ0mUdZjsd1f3SYXrR2ZHKOi4xKWK2Cip9PW2EsfpeFro+IomyFZGOUfIWUwmWqhMZUm6rNhqeONFMvOtlZZroimZ3tVK+kXHB0UYiOaZ+IJrlwx7FYoptKHZvBV6u4nXlQfHm5ZPdqZkOWoTWSeelrpKYErX9yXU/hOJp1Uy2HQ1lseMQpv1tALktlho+/ZqR0fzxCaYBzpXqIAYqAtNFe72RzwSKQgpqcoPFoKaSDl+6msLeeK690dlSpn5d9eIh+VZbJAX0+h3c4Jai3d2DGiHurg02mq26LZWGJnJGeSkNiv3dsj6U4jHCCTT2FdItvcYWzlEaGf6XSY1SpPIhfsZ97hXxfrZtlZYCPnU+lcHLIKngzc3Z+JZ1gkYVKyIZlXGa6g8CTfH5omVhRacBfo4eQVtKFc92iMXuIfI+eT5nBoM2JwUPBf4AofrFrmuJlvba1/8eaZ7KTraXvn2icZWaXopu3ZgG4IWVgWmZ+PcRzRUucRXC+oB+lkV8HqnfRkXdtYYhoqyaHjXp0pbp9XZ1XjbF1jUUruziOOqlif2WWFqHvw6xlUqzM24Zok5nrhcWxilSXiqViRIieoG8EqaOFkZJ+R5hSG0qj2WCIj5eZw6roicEyEXCiPa11o6NOlJt/y1E8J1eDfwV6XHxOaaBzlrq6aKipjpR4M1amWZu6t3erdZx6vWiWt3h0bqSkWEiveoV9JWSnAYm2eqd/Y5tqL4abX8B8X0+rUJ5549xIkpENoMpjsW6lznRKywq3vJfNLZRhmFKzLX6QV4Tir3HimKmVjSx2m04lt6R0ZlCbU4DJvaCWeXJQPzAaMXhR/IaVh0upq3mTUIVtAbCbGHuv3aTNeX0oVUDEfIqToNq1ZsWAY+bIr8YneG7WoFupi3FrX8s/kFRL6chLeKZ11XO7wrrbqoV0aMJPNpV7k7i9oIqOtZ+BXTOE6YniHIWJkJ+DlK2UbmhkbIKow56PPIxUnEhzYSKHY4tMK4d2hIN+tHS7e4y2rUBJlGt0gpqqmbJoyv9jiURFXZ9jYIlGTiiTXmluaOloYGWIbcvGwHOBdWZ/h4POe3hgxz9veb6ne9CynI2panDpaqpzb3xin6d3h1yfeHRJa2HGuLioPKZVs6xGeoyMeVqAcaKIx42Qp29oQkqCeGJKpl9lRmlhm1qYma9dh9CxpqGcaIaqbVesmfioj5u5jls7kXU5NpyMfkm8ZXqnVlzcjoB8fHGdrXZ3Y7q2b6KVfa7UVF+NoqgBkKTFvsQwvkhonZ+gbJN+priLN5CQkliPb5CKoDRgfbnCi5l6PEubkEuYvl8O/5NsenFYWlmGO1l9YZyofKuUh61gsWuqmPCYQzk7TXu5Vpe4tqW+p2R5WnmroHtrb7SFlXUhiJetWL1pc42qpJhXfm60i9JzkGmFSYyMdJLmxodUlWGukI5/tXiJZIVW2GjG0J2CnWFfa2yMVIJ3q02KlKCNtWXUS6REiGG8WqSSTWbHfGODrkFnb20TVn5SV3OOQ3bgbWmRj22JfmAwoLJ2yaOabjqEY0JmZZyxbXZhVn5fmql5yb58XneOycWPyFZqYK2Z/35SlZpeeYRgkU+3gJXV4O+GX226yGl9hVifqJKqhnnHhMBYdmKFdWKOdmtHpIa4Un9zAY6iZJmNYmc/cou6iu2NeVxOojBoUlSqwsiEjZ+ffKKDLpZUa42dq3PYm3Vjn01q23JSs2PNNVioam1qlWKTjVpLnmy+mZaTrphHVJ+rcH12aZB8cVRrg79Wh4COo2UVtsSLtn4pZl6W1G5r6F5EJ4vNZydy/3FMwqOSmZ1UxHjIw2IzTmbRfpg+P3+iU74YgnmZuzGoZHrSZIPGq1eMhlZkf2ewZ5lVBUs05m1YkDmUkH8sKz9WqkOlYZoTdMWlkXtWZcmNK3GYnqNvpoKOU6mVS7txebCLWozEpW6WmBJaZV1Ahl9pcGp7tpCUg4VdPM6Afl2eUZ2ghEeYuI7xw2NoUKd9Wl0mXVNlhH1zfXWpiJK3UrzIo86wSzCZTKinZHmxgjRXgo9CYDqIl4Z0QKlyVYyHrnzKjZAwqGxqyI+4jm9VeFyJZo2GhKqSfctdtqqMrmtmb7KhAa+JibGha3V7gLJri4qNopdjilZ7165+Xy1hlduzWV2mr85/rHZbsNSMSv+VOaIVRIqRJsCdSE+WtJtCbEZ6qMOscryPjHZOqEBbSrlMnZxYjoie5IdvOWdkRJ4+RFOEr2zrl1pmfFy7ppLTXH7UiMWoubOeQH8ihkOALn2+hIVRsZVo/oKcwZ/Ehi9tlddylE9fu5W8c0/FoZyAvo59OkneXpGE2VeUjcCXS+oqiqOpQ6aD279smKhOc8qJc3Rcp7Jzdl+DgnmrbIATxJSk/7W2kb7gg7lVgXJ4Q0FbuDnmM6x/dZWCRIZypbmokq/KsLV0SYhJnllOhkpHsKplVirdluFcfCaac6uAkmNsuWaVVaosm3CLXXR3hb5scdnUcLN1touAKKeApyW+zgGLhbxEe9uOSohlKLi5z9mLmXeXKiZ3u9Kjda5cRy2isNoii5KcaftHjZaiRzx2AlKwhL+g2allb3KHsEuszITfkZA7uEi2uFRyBz/YX2x60b4zCKWAem5rZrXUWF2FaFynmZpuh3BOcXtubIeVfEpqcnGpgolzT/+Ian5rTVqRp4p4QnGDoIyTa5yYwX2qgpqJs82se4FwdYF7d6qMlaRbgaRrSnV/faROXJyXZJQ/g4mPgKe3YWOWyV5sVWODoG2ud5yKrmCzXmV5dmePcHWiolZ5pXu0NoSA8WS9ZysMmi2OgqbGTpteYGWikKdUeE+Ck0OLaIljlWEgNbOP0G2hfj6BqpKfnnqQSm/MnmvKe3pWh8aJXD6PtqtpT2s1i3utqZ2XmYiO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]==],
    b = [==[qZkutLg/ofoF0aiMnCrQto66a4m8oqiYk303rsnknTwHuFmFlOoFmw0Cu5nErpoGk2w/p2es46lQmt1rgnpyjnk5oM0Zga1lpyvNrhjIjHjerCl19VrwqE3xfdgtlw5cb4dQrWyHoOkVsrdop+fw/OjvqOqefZlCqtkFoYiVzegblhqls6jxuosplgtMtqm0jpkikh7thHwmfuo/iFgSmStCr+kLcEm8s4uXkO0xmarW08zkq8qooZ7mngnTqU//ena7ckdWgGiufolMdwjfcSbxa+faizc6aYcvb3bhhmbqcafuaufqisa8gnfyZ8cMfodYdMlXYJdNfpYMj3Z+bLeSlMceesbLa7eVeheZiVcidqgsYkdRZ0XlkEiabQZvbphQa/bldjalXLgSf9bIVNglcAfWdPflc+cfd4ebaKZugSdwdsX2dSf5cpf9d9fpf9dhcLg3hocqhrfzZTf6f5fnfAbAeRgCasarc/cRZxdNdgcPdxbneJcFhOdGfGhafYcqeNhMfXhReNfVdGfoiMiahkigfgfDfoculCbZcUdAhEf1gBdzdJeqaogwdHivcxegeIevgsgZfgfWfsjjceeSgBeniMfaeMdhkAd1e3jolHinfbgQjFfhfclNg6cziQgLf2gzd2fQavg5iQjBkDjGh7d3g/e6ksaqh7dNbleciGhmj2hRhHiNidekiefChmc5gyqVhqgEgIavhOiKcBbhb3fFhDgefgiSfNhTePjadpk7c/cWk4czdfgzdSi1YMtXn3lmOqz9boUHbtEoiJhVpuN6PHVZZ2J/fKcViccaWdXukXKNHyNeUMUsW4J3ciPnWSjIyFo0Ylo1qDvvVckdVXdcpEX+n3pSOoqyb+UWexrbWLfr2MABep]==] },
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
