-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the wrong persona (llm/personas/wrong.lua).
platform.apiLevel = "2.0"
local NOVA_VERSION = "1.4.3"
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
  motivation = 1, ["study tips"] = 1, ["time management"] = 1, ["i failed a test"] = 1 }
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
  { name = "Small", gen = 2, h = 128, epochs = 204, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,99.6,99.7,99.6,99.7,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000832697959,0.000360924518},
    ss = {0.0220374,0.02128592,0.02044102,0.01708524,0.01748595,0.01257271,
     0.02274968,0.02085248,0.02335263,0.02005757,0.01731708,0.01871874,
     0.01774762,0.01680836,0.02283109,0.0230104,0.02527928,0.0223536,
     0.02986166,0.03877012,0.01650666,0.02704096,0.02259406,0.01803956,
     0.02069796,0.02506451,0.01555844,0.0257092,0.0194473,0.02451427,
     0.02198648,0.02347125,0.01649575,0.02193969,0.0250562,0.02037107,
     0.03289968,0.02307941,0.01786912,0.03231749,0.02985705,0.01888002,
     0.01962018,0.02208805,0.01885099,0.01969158,0.02316981,0.01695289,
     0.02572782,0.02389343,0.01998771,0.02010299,0.02044753,0.01807825,
     0.02631974,0.01877626,0.01591498,0.02314739,0.01658356,0.01734046,
     0.02000616,0.02361139,0.02105229,0.02004354,0.02142925,0.01969437,
     0.02556742,0.02166249,0.01602413,0.02329901,0.01719762,0.01584272,
     0.02097147,0.02389727,0.01670184,0.03065903,0.02203447,0.01677442,
     0.02213018,0.0157324,0.01801086,0.02026751,0.02093664,0.01966014,
     0.01883453,0.01987689,0.01744072,0.02196464,0.0214061,0.02071172,
     0.01589037,0.009843567,0.01591739,0.01840827,0.01206517,0.01639165,
     0.02001187,0.02236989,0.02345473,0.02017172,0.01920037,0.01665923,
     0.02182746,0.02109714,0.01304667,0.02726418,0.02410079,0.02442944,
     0.02093166,0.02180748,0.01720968,0.02601499,0.02805729,0.01447689,
     0.04388986,0.01892909,0.02162303,0.0211119,0.02309995,0.01810872,
     0.026833,0.02584603,0.019798,0.02146567,0.01984972,0.01242109,
     0.02076541,0.02307924,0.01777038,0.02991302,0.0293519,0.01779944,
     0.02740351,0.02963068,0.02242147,0.02162425,0.02192558,0.01712953,
     0.02594306,0.02911178,0.01302412,0.02245445,0.02992985,0.01644748,
     0.0192654,0.01878272,0.01478417,0.02003666,0.02685617,0.01307522,
     0.03090806,0.02694634,0.02218948,0.0200402,0.02186326,0.01658826,
     0.02233106,0.02080256,0.01473097,0.02268771,0.02141201,0.01197235,
     0.02908491,0.02849609,0.0185308,0.02563103,0.02674113,0.0187592,
     0.02157718,0.02457479,0.02145063,0.02211885,0.0268481,0.02068562,
     0.0215703,0.02925939,0.01897255,0.02503608,0.02472812,0.01948179,
     0.02235698,0.01781705,0.01644353,0.009636961,0.0117461,0.006758686,
     0.00965036,0.008555346,0.0105844,0.008830624,0.008995571,0.0111387,
     0.009269684,0.008320899,0.006624636,0.01408648,0.0092382,0.006990666,
     0.009439329,0.009309755,0.007676664,0.009184187,0.0095866,0.01088429,
     0.006713352,0.007264709,0.01196291,0.009425328,0.008814738,0.01020424,
     0.00827327,0.009065142,0.01073439,0.009088283,0.01326136,0.007910378,
     0.006385048,0.008505805,0.01366338,0.007907272,0.009200766,0.007897925,
     0.007041143,0.00895808,0.01372953,0.009583079,0.01083853,0.005723278,
     0.007635241,0.01162097,0.005326063,0.009844024,0.008255238,0.006563253,
     0.00729684,0.009347745,0.01335826,0.009352032,0.006842503,0.008584822,
     0.009680644,0.01163027,0.008684222,0.008988811,0.01094249,0.01017598,
     0.006930649,0.009298026,0.008540965,0.008770062,0.007078293,0.007446856,
     0.009337699,0.007293708,0.01057832,0.007312138,0.01245125,0.00697522,
     0.01221154,0.008321059,0.009839132,0.01064928,0.0069264,0.01262532,
     0.009395569,0.006464152,0.01006292,0.01120592,0.01118302,0.009346959,
     0.008065318,0.01476738,0.008410382,0.007227283,0.01030533,0.01200276,
     0.01002264,0.00953872,0.009973979,0.01032634,0.01052555,0.007834072,
     0.007382752,0.01121183,0.009553248,0.008832762,0.01086405,0.01067278,
     0.01069141,0.007528185,0.01479688,0.009952954,0.007751759,0.007822525,
     0.007479532,0.008350142,0.009280003,0.008410951,0.007696578,0.01085935,
     0.01195104,0.004797638,0.007886599,0.01024909,0.01373004,0.009616527,
     0.006739384,0.009070853,0.01042155,0.008902141,0.01348796,0.005913961,
     0.005067275,0.006235275,0.005823328,0.004516333,0.008293128,0.005635109,
     0.005274904,0.007370957,0.005989023,0.004989471,0.005887577,0.005928819,
     0.004844597,0.006112223,0.004655173,0.005489681,0.005848354,0.005666119,
     0.005550899,0.006794164,0.006663844,0.007057403,0.006375602,0.006000723,
     0.005374642,0.00691105,0.008453799,0.005283577,0.006570658,0.007978584,
     0.005067391,0.006265426,0.007102273,0.007938332,0.004127425,0.009848461,
     0.004299656,0.007042869,0.009596261,0.005369181,0.004673106,0.006214479,
     0.006415277,0.009919917,0.006914278,0.005547427,0.006186136,0.004563662,
     0.00739753,0.005667417,0.006521803,0.006351294,0.006314372,0.006224054,
     0.006177411,0.008238486,0.005896691,0.005969394,0.006353325,0.005004808,
     0.00528612,0.006456525,0.005818951,0.005773467,0.004905355,0.00544948,
     0.007756952,0.006380481,0.005257579,0.006964106,0.006592814,0.00491769,
     0.006072349,0.007311494,0.005624037,0.006121282,0.005934691,0.004786218,
     0.009164075,0.004370007,0.006301504,0.004718854,0.005262836,0.00429902,
     0.004562511,0.006251624,0.005407492,0.005414276,0.006010671,0.00531388,
     0.008796074,0.00780461,0.005219917,0.006358307,0.005483827,0.006346402,
     0.006648237,0.004682193,0.005357482,0.006743028,0.004909691,0.004943682,
     0.005711574,0.0051302,0.007825857,0.005983673,0.00482403,0.005113032,
     0.007222249,0.00504987,0.004609748,0.007216751,0.005202199,0.006150469,
     0.006276496,0.00506,0.00642632,0.008530867,0.006734239,0.005331167,
     0.005497292,0.006132336,0.006240259,0.007136093,0.006437549,0.005293702,
     0.008438138,0.004638335,0.006263342,0.005254237,0.004465811,0.00511872,
     0.005539512,0.0064531,0.005044605,0.00623449,0.005920608,0.0053858,
     0.006201125,0.005896763,0.004804927,0.004311354,0.005739458,0.00441329,
     0.00611537,0.004948647,0.005799028,0.003939222,0.004661942,0.006556054,
     0.005749159,0.004912957,0.00523847,0.004782412,0.007460574,0.005856411,
     0.005727844,0.006132416,0.005809571,0.004443757,0.005245733,0.006130272,
     0.004602496,0.008573977,0.004226041,0.00372099,0.004987664,0.006042223,
     0.008523796,0.004749622,0.005535815,0.004800442,0.005039158,0.006545047,
     0.007010095,0.006133294,0.005216268,0.003795898,0.004475636,0.005666139,
     0.005235189,0.004989897,0.004711067,0.006933628,0.004743522,0.006675813,
     0.00469192,0.003563319,0.006565841,0.005543707,0.006397469,0.006442429,
     0.004265285,0.006007118,0.006481757,0.005538096,0.007197852,0.006676555,
     0.005867821,0.004241234,0.005164151,0.005905316,0.00504303,0.005465799,
     0.006914182,0.00409524,0.006313255,0.004322688,0.005272252,0.005602227,
     0.006320165,0.004952301,0.007539845,0.00797512,0.005466001,0.007599748,
     0.00443945,0.008181093,0.006123939,0.005893882,0.004686815,0.005154967,
     0.004575762,0.00552441,0.005688336,0.008310527,0.006317535,0.004948809,
     0.006148391,0.00355683,0.005980796,0.005672776,0.005207136,0.005693903,
     0.00654752,0.005433926,0.005211691,0.006037106,0.004560961,0.004995342,
     0.005036413,0.004667582,0.005590683,0.006040837,0.006995339,0.00714754,
     0.005658184,0.005221176,0.004521877,0.008065891,0.00694735,0.004093548,
     0.004993166,0.003614775,0.007601649,0.01574959,0.02514757,0.02325742,
     0.0297982,0.02130344,0.02364673,0.02403208,0.02378761,0.01912854,
     0.0218071,0.02774217,0.02828058,0.02382766,0.0262889,0.02665976,
     0.02453918,0.02323897,0.02757203,0.02123285,0.02423248,0.0206207,
     0.02475408,0.02403816,0.01587889,0.02380329,0.02045662,0.01586518,
     0.02889005,0.01700538,0.03102247,0.01284441,0.009984652,0.02425457,
     0.01839253,0.02745247,0.02491165,0.02434465,0.02543904,0.02619252,
     0.02326186,0.02199038,0.03086688,0.02721365,0.01983329,0.02306914,
     0.03102006,0.02897525,0.02895696,0.03117791,0.02452237,0.02256922,
     0.0224517,0.02985052,0.02321693,0.02862616,0.02457725,0.02888382,
     0.02457964,0.02359418,0.0264092,0.020455,},
    w = [==[wq5nQjdqkM5hpz1NF5aQrUGs64BnOmV3QYKWp2JUjcZklmqBh3F/TCpncYGdvotbuiJiSZSW9pVtaG5CS8F1m1ZONmSVwFmVWZHpfDTBjEAmNg1JpZmqtGZgjCx1tEB0P2pYcIRacGufhWWuOJqLh2jM/8i20IWUtHHMunMzxopAVbKIoXGCfYpakINMUmKdMsKUcV18fWtge0R1nmGScWZhVXOFYTdpXJVhYIpmgHuVZVZhepdDqJCSYpc6pla0AS28Z5JzaJhnjGNJL99PV1Fsonx6T65nVX6InG16M3GaZIN3dV5iQ21YkYR1naqPnkaTf44yq1w8H2dErIGStW+aN4dUmbGAWl98o6oByHa6S4pjNYiaLrKtbr1MVYZ0impneHuAi5eNZHapzYiIQKV3lnCGeZp+VZyFaqekoZJedZW8abDHGXOHVoJ3ameij4KbN59igrJ4hoZNlmtvaWR6nI2dd5hucKyoeZRigIeRv2acU5aDc5abpYiOgVmFU6ikmYNltQZ5iZSkfnZyspKOlH92o8OtUrJ1kpPNjnVSwZWKtZxhzXSKMbF0hlqCeYBdSqWLeU2DqFmTRmNmnIJyUNJ+iXqRf3atbJOoboFuCX6qpl+ec2CFh58Bc2eRRrtcwYZiX6GKdGGFglhWxUO3ZpNufamSVmSCxI+TQXZeul8/H4ZBOFOjsiZVT5dmkEhwRG+pflt8uJjBhmEoSqBIuI44W1uHb4RzqjSlYWV+e22TmISpOoqBRm1RUGmddYFibq+cpVs3p9+PQ1FoRj8ppjXDrqUgAWSza3SOWF1tjXIsYWdXV0+gtZc2nXR0nk15EHZLeaGPZpG+bKlfXMNvLKm4v3N9a0adr8mvH4hYlqH/1zmdVNKbplW3S6k5uptq3EQYy3nWeEx+YEVwWpV1r5pVdlWEZ7dkUSHAT49y0qpGhC5ouoCHzIzRpX7L5Em23JLYyW+5lrdygb2dvqqDqqsuaUBltM1Am5Gj0VByiaOCVZdD0nVnr25Iw4OiVZNATUWhUHAxkH6Do8eHPFovgJNKoMZWY4RqSHigZ0swWY+vVF5JdsS8upRKf7tDbphvrmGohJVggVtLbo5UV7VkNl5ScGR8Y9FplLJMnbGOsonKZP8vUIrRfVRuQpqHdX9NjZ9+gHJriJl6d16ZwJBqoKhgtWKhm3aRp1+MUJxkVXWrQ4AoSD6IS0KCpKmbV01xtKKVYIpuhJKjikxwjV2CSZmgblpG5H4KE1aGZG9YoGJDkU54OV5pXUmqAWRmSG25eHo/KoJRWEtVPnBmRGV0bo6pjWhLlVtlSmprgFdsY2xmp0BvWTliaEE/oFQ4emFu6XFSrkN6pSZyMWsBZ6+oqp7WSKUyvXSMh5JpcjKSXUaBdZejWZ6YUTuMmkLCUqGEM2tjp2yOmKI8iYpwc0i9qXupVr9chFhWtnqL13n3Laynf8eeXm8BqGFbf2yOdMJfqIeYb3Blep1LeNZqtLqieIyGe1lvO3pcqKqmsZ2Oeq1qZjOFfHB9O3elk1iNS6R/X5d6RoFgRitCxDJkOp8W4u+Cl2FNQTY/gYs4RzuIu4Y6AbUurGqOm3DilGRHaLBVimAOqUA3m6lPloHGX7anaGZvhLw2VPUYRTldKoxMZl98WCsqK2BaCr05XkhQZcidYG/BoXUGaFJrfoiZeW6SniZduqsMsEnEkTqMgBGNZFdjHxrKlYCHQXf+Kjxxq37Z4HVXMJOciDmexJGDxIqXZW6UjP223kR+IERZVHJrE3VnYzaXUO5Raq5rSM1OoikwwB7DeNtcZY9IAYiqbr5sJ7V0+EKPMqE/jHdPmZJodTvdQpMfE6d0Wk+Yk9hZpYtjzmNXv2atj4B8aHNgh1ZHgsuKN4i202KV0pWXe41fvKhybbELXx7RAc+EnkV4aYFiqOB4gHt7dp11qYel+Atwu3GvQWZvxJ5vaZmXdoKlw8RQdtF+6oipY3DpiT9IsZmZa7dTgW1EVsWaKHx3b23NZpmgyIo+Qb9sb1+IlICflqlmKmZU+GyBbpl/mlq+Pm1YhJW1h1xJNnEBdXWsXWChXdBNHJ7GcmR3VYmeZEaNH1nCP7w1YIgpW2Y+Iqtui5RET1WUM1t6S0ELllHFNm1sWXU5bN9Rv6plUcRhrZtIUGuaTmeRzXBqMlBVciU2PqV0djqGPEk+clacVKaZfG6JjyNIXW2VYl1mSXgpeCCvbV2OU0Wiw52+j3ZweFRSpshtCpM8elRQXmmUmIhyc58VUDSqmojAhIKNNj9MupuWZtlaoyJdq4NQP1Ukv3VoqRaObURzt4BuAVRcpn65L0Ke2JhplNBIy0q8kWSUW52hUGyIj71/j0W+HkVpXWjMhY1tkGhzV4dInbOKTyRGUpuOMZ6QRz5jR5BruHWAl7JJfamSap+Sn2huYaqNb4tXd7xed6Fwt0B5wXp2NLB+/1CQqHKAS6x6c3livnp/nGqXgVOXhjlpnol6jKGlpWObjL+KZXpwcGqDapDGTHoxs3OQaK5fm2RGYVFKdlOhjHyUbYaaa3FugH+MgmKDtnRCwHlee8CZOHa3VWU+rcCZqXstYqCVcH6Xf0qimO05mH0iS+PEO3+sZpSrj2mGoJWgMq8EJnKPmWCUNc9Do3lcJ4SBYDtY0X6CzxNwj2Rhb6VukXqijq8B4biALWh6VFmad0eGZJpuN4ODhLRlcHl4ejazIHjanDo0Io123Y97sZcpa5tkMV5WcJN6WFpeZKiqhcJ5oT6TYDmEbEyJYJNxer+ItlyxpIKWgoeVn6SokK1M0F63iYexZmKoL96FVXQ71LiPQbWKeHpjj7CWh2BqR0+ZjughKlKuIj5+ckuVkbKLdFiCTrLAN5VG/2qoUZ65Z4plU06VWoiAWVmjoKJwk36TuGLLhWaDaVSBw0V2XkNRU3tbspecmJ6OdIKqNyK3e0pifnTgiSrGeGJvm1FhilN+iKR1cl99o5J+bEdTgaZpsIGkzHuZl2tlV31epX6bn1Z4h4iFRpiaUmuhh3X/dcmBppGYb1fKbYKwV8NuSKCUgI9nf7JIprprRkypgJFcUo1Ra1KXdIBnc2OYOp21p7CKln9ufzxXWIOfKW96cY+2YUc7oHl5oEdkYimoSM5PvlDhlVpxZIqRVaScYI6zjWiYYnhjc19amEp9PnNsW23ZkFFRcFJtts9cbXd9YUzBqkpWeIW1l3OFnf96mpaikU+aXZOCiWl5c2tPd49TX3RYg1FEhZN/g1iNbnihW3dxflZYQbd9c1x6h3xzh1gBQnqQk15kVZeWaGVfZziDXbpna35xalGEVoJxcXODbZCYcFZwjY1gh3hbaZuEQ5NvjHxuqVOBdY6Xe5CZmJlioYJYgY5PgIpuWZ+Ct20/oKdfkL8/Vm9hPndcaYiVbmqKnU9YgHKzQX/nrK6CoZaga0zLo1X7P7+2LmiXeguXkr8Pk8R77JES2V7nrVGoaUjKoXFQa6NKwNdTjj0dp0iTVV5g7rqKRFKFjkKmF0KPemByrm9Qok47ZcRuZCnIeGnKk4xxmVxHkjLtYrtqvYR4l1VViptOleoBpYNdrtNavclnQFlAcmCcrImmc1d0fp1nX6OeiGFLZdmSjHuPbaCOq3eLiHuxbih8tlyaQ3KDjm9uMICpP4ZcfSuwwYKTUz2Fh2yCU3FHKX6Q00WBa5SENqaIZlhAh6tmegF5dUd+YykRaGKThYWnjZg+M42ALV17iJetiqKIG2EzTidlbqRnjZRCAViFj4XEfYotL5Otj0tWm11XNIhYTWh0T22ZV9J8fUZziaWlUGhMispfT2pOfJyQbXZOkaCIqVpkxYNrdU5Bk2xReL1yW3fFGmhrkrtwgF16V5NskUdGuEYmL19ZoMNhiFSvX0ibioiZo3aEiWZ9gT1rfbsibVJJRW5BQpGbeniWYoGfc5pn24hRvnpFhGBSgrpdJlNCwzJ0Q0CMmovLna2bWGvaTF4tZnBQUWR6CXOjaFZtSZqrQn9ELmxOkTJmr21mGnmFUuyihH+30GN7j4RyYGsut1dreIdaFZp8RZB1PWvBdsRbTjxvLgGMue9yXndAcJZv52akYa/Gkceqb94ltb9cmlDyYGRzHV9MU4iHM14dVULeCFN4PzUvrLaKSn9SabCWYWlZXK3mHH3hn3SJmqkWjoJJY2trI44yI18nXbSeZxNOimKnJzpUCzlHlYx4d/iHWrCZdXVMHIJeT7xsgHmsi4O/UGtKVE9hqFeARmdvZENfmEGCigGVBX9XlGc5p3xXmHA7b4BYM1EffFo2YHFuYEB+TV5aWER5tWJ3l6tzaDGPqptldZoBPnIObiutdFCDm3dOaEWnuI+PW4d0YKNXk1dpt7l6b36arF98aZlahTc9e0BSIqxutAavQKE6xIEUaEAZpMnWVKSQyZgij3d6eWmRdH54dOlEsay5FbVrqoHHbK5ucnrnkWvRdpvEiWySov9vopN9kdKThsCkry1dfH1xqEyTlZXAoNKbZVBtrKmq12p+woyzMx5KdZFH9sRNBzBtW1dgtxRxkkWggHRbkYGGaamGTUweSKmYrZRoamwcQ5KSubHkVU+leYCqDc1dOcuiKf7YflaDgYSLf2RxtWZmaYtGQW1Egn6Yi3J3WMBqWl7G81mtY295XTV9T1VTenhEi0iYj59yOlFklcslTcCfr3SNn3qQcZmPRJLBDLlojpCtfXg8hodUbN2ta0x9hLObUjOVj45WQ6ywnKqQfahf/415SZR4c3Nkm3tKUiVJwFt0dqJ4SIcljKSlGsOjs2eD8q+YrRp4i4nzOUxxMK1oT6MsT4tYRZdXZ61iwkScgIVhnV6CgoR/brKYo4KesXFNTSifW+hlkZNxn3CUeVN5jESNyox1VjV8WSOHl3eEnElaPU+Bh0cPbcyVhoCar16DOzeDJ2CVAatXYdxop0GKOZ4rcY17hVSYeVOMfYaWcWySrU1gm4KGn15BbahEq4Rld1ZvfmlccH9gdHNhPml3qYGOdl+kdV2OXLOWYGaRnoyCpY92kJa1b0N/neybY4iHhHZjcrk8YICRu5NZaWlKorv/Y4CGnmSSaXuaXoOFiZhwn050gIuYholoeocvXYdAW2OiQKK1XChc/09QR6FvmXm6l76CRYxzgtIeWn5oa12EdVVRWwZs/477qn9YiYLgWJ5eXJeOlFuVlYaHuktWjks8bHYiawxwpZdV0EqJeHp/mX6ivL9NeFKPfxiBdbiUf3eQf6gPcW1MrkhhaityeE2WwVphlnl6MaxTZmYqpoZff5RrPe2qweErbpyck2JaRZqGrX6B+sGKeVC4X3KeeDYKwGTfvnGTXzt5tpF8tpNam5ON8pugoJ6JPKs4iKU6ojQsexl8tnVj0sYBc2COdk1LwKRkaXaJvLQ/a1iFe4NewmqUf0uIh82fVLqPv1NeU4h4dDqRjpEDoL0vzqCZhctH/lpXsh2TL6NsZ1uhHGqAjJ+8rKmil7VkY3CFnTtDdnI6rUoWZGFCNYlkVnxTe44BQ3VQfFeUxl3jTdl5UEapc6R1mlO5gWl0V3dVVrPGWnZjZog2r6V+dEGVdkJ9qa1/fVVg1ZTEgVHJ2qh9NJqAZXy7kYVyy4VSPNl45HxDTHCTS3WfGl52bI1eTS1QhGCh0YFMoapoTV9puYBVWkI2imNxbqyYZiI+izRLXpUSx3ddXkUXAZpBy6WcZrhMVIN9ST9lR6S2Hj2AYY97aS8tpGJzKJWLWGkwul11k9ESVSi5FFVtaKduNpmzenGiXYcusaIkR4tncFDxqm9zjY/FTo99baFbaqeskGVmSl5apySDnF8+mq2VRXd6bUVcVsCIQse7bZJVg8hvfIruNWyOW4RuL2l2ZRiSjzu+mlBrfVODgAGYfTSfaKU4s3ZbZaCjV2QifTk2KCmOgokPYUNknrY/dmCEX25PhsS9D1nEw55qUz8+UkB6bluDkoFbbXGoUGqJZp6KiIqHdIZ3ASpotHeqY4u0l0tzdIp6Y3lqrlmMlM4kZW5IsnstqWaXoG+zWWVks6SIZkaRnnZ6rLy7mLGrRISAnKNDrWOQxGS0mmt0al5n2nphwI2jgHesuYapqBeJqMVpRcLAsXS3jtJwfIeNUDFZPrSsy2g7lIaTo6Gek2ezhjx5jFqedV1ia0uHT4RNZ15+an6MdoUxfVmVbDGFiXM+fXBypHF+i3y4cTktZImUbJRjaWuNpW+YYkqceptUeJFpd2hSf36xdV9zV0yAcU1TeGhCVzdRV39gjX+ZqIZFnYVuXHCZbD8BhKpRUC5UT4U8PVKKcn6NoT03U1qTV51wrnDNT1pUhQS+Qi6xZcE2GXRmfM92RZm8nj9gvomnxWAdM8GPjo91wUlIdeRoPKJ1ZHJcV4t0gWxHOXnBapAyb0SrMzpjMDqGgGtngpOFvy96cYdGnGN6lYs6km6cH1UxvUp1em9ebnl3RT8BoZatilCkKGhjW5aYTmdYcHCrvrG8e9esNwVi0k+no5WQPBzGjiCgbIGVD5PIVC0qYCfdQy0WLHs3RFZ+T9hsu6xjbGbOrn6rf29WejR7tInkuWXvU5pukcBcXZdiuTozYqW2lMM8oZsSVlVpW49Vg4FlucmdO5WIMB1hYlOGxXHdsd167ELJnF+gv52AK2rXVAGcgHBXq6CGi79XSn51OY5kmXeriHFomHJ6SplmVq6fdYurZZw9flxlblVqeIZDtZ5qdr+EjKdvWah8Y5h1XDyXa5qAnT+JV3D/doNqn4XEfUeLmYmQoHONS56taFWQgaCDjoZqcItuMrmQW2hJT2B4YJaRvHCtrntkg2VKb5d1gJmVhKJzd4p7vM1CaISHT5w6dnJ+cHZwXTGhrW2GZE57a2qGof9qVp5eHodcXJ+wYZowYomOrUwggm5sXmSCmDCUV2gwSomfjDZBo5JMkVxRa1VJQF1No5SWoFxvZCiEjz2EbqE90plvcV0HL2dtTFSLhEonoohHU3BdaJGZXbCJVrWYd5e2XNhlMZKHPah0coCag1mwMsS4c4YTuV6as6W1hLl3mpY3fEcu7GWlnK+He5nqjH6RiLHFgjl6h5WOWKFipKKZKHWpooxOSnNmY561yEh8Z1R6Q2tPj236Py6NoriYXGqEAWSfZKLVe655dUi1h4VXoX87s7lxcZuieFqYlsCvW2CaRWhnTmCWeIi+aKlfdlI7S5F4grsBaHuRJkWXjjRDuMONgF+GhZJ3hYV7oZRYei/KinmGgnu6dFx0MJLMy3CmdrZRfJqHuICmUxY4iIM2kLG+u0hSpmxofJ2dgMKzVosugFvblm5IdWiBmptjQ0mDwo6/gWscgNGFM3J4gnhzxJuYM4WtXW9vg2VnSUuGd3MbHGygZvlCXxN3iG9FkIyTZTg/WLh9mW9pcL11hmxplV0Fga1rbGtelHdNnY5jRWV7c0aDTkCaf36gwQGUoGVndyd0VWY4MZFDrnRskbuEsFQtoV14N3uXTlpcd0131klctEOMpk5wdpVM2MK9UnLAbCU8H3hYelxMroGVZrd5NbSDkzUsbnhxWl2oWs6GZkt9QnprZouLvTlZnGbDY2x/fpyZk0lUkKh92QVylZpcKaiIlJGPaYWHNYl+t4WtjE1NWYN6N1QwAaKfPIRjLN+qa4ayamV2lnNrpUp3kbiFfOx8uX+yAmiPY4dRGbUGkVGPehtxaEuZO5WYMpmSOV+lJ38iEE51fLGZiJJ0SaZhlrtwfmeQQ51iNGCDKtFlqc02c2qnglduXaxvfFmIXVlpMYykL4alTEhTb22newFsyj3FaNB1kH3YBnpWTFd9Y7l8nX2DXLSwnbsqgGxsaso6hWu8IJB/yYhM15hjf06JsZjHiHRDTXF2iXOSZZIckkiAp7NlY41lT3jbondscYyYn4Vqg4xZolmJhtd3Z4hog2wBoHmGhpeeT2l4uZtpoSuQaZNsoG1imWmugDySophdVotuhHQ/cZ+lepeJtW95jE2YV1eqTm5fYIJvlmlxtGFRkHYk1FOEaI5VnqffhP+/b6diZ5GSWWGTxaqer3VoYoI8dmtucVuRqG+TgIzZao1qdbEhraKYu6hViIVYtIqhS0lkZGBULpOKioiEkqNhtqpxgpw4uYymgWupkaispJuTiXNio4aQeXWGck/iRGuuZ2eZb72cpoyBiFdLiZ6ekn5AfDw6cGKKk7J6gdB2aESJ1HeFaoZ4TDecgXuGZEexgoldiGRimX9Seo5SWV9cXEFTvEhkVXZHcU83eW5haluCpqlqm16GrYt2iqV4UpLX8JuocmhkbrF8qMCmgKU3pUZVRIWkbm8yh3uEv1yNjnJ91HlmonABZqtkaHSIS2GgQ3CuZnNgooiCjnOzCmZZSE+VX3i4NoK7jIqRgm9yoHsqP3ydxcJtVZiOYKNTXEpakHOHjF6MTf9IWXtna1mGjWZQWVUfYLpadJhwmqt3N0qLjpuWP2aLm3/Ce3GGPasZdnV2PoFtZEBKjYRejHqLMD1hYpJ2L3F+m4GQeF9inFqRhIeEiklibnxywvhxpX5WC1eLfMZfjWOWkIpZTqqyZWhVkExpbZlkho22/+h+UZCKloVAQWZ2mViOpHN7ep6ETidrtoSYeqOTdGdgo8GCq3yvb1OHrWyXg3qgk5tbUEx6j3ZqQdeIZWRrczF8OGHKe2p5en+pUb2FiZhPUJeNgIR6dYOcdlWysqBGmdxPfa6KoIeuiqCLbjdnZHR+gR5/e2R5g3wNymg5WptGUJqjZHc3tZzepWX2nMxybZaKjhVJTtBslk9ncy3BXmRvV21zjXctyHtn3S55c95NXLJVpQGfXVQKjmaNbDRqfz+4cEGPdIRehrWzloKUm4hrvHJRla17Y9VfbUS5boacIJN3hFW6RHo7PIF8lnu8hm9trn8QXn06cIBWNKGgSXlHq2B/T05HU299BWVBXcStNpFZVaZ4gGZRazhUjamETZB9gjJ7beV6AWKagIdlQVrHd0NzUAJxOnpuTHEZlWI7kG1hilxAj2GiUHiCRmKPPVNKr1Ket3OghZo2cGCFv4pbsWrPHXqhf5XHdVSUr+xofU2XLF6Xokg9YmjMj2uIfKCsR1xQk2x3cp2TTk4QiY6xo8gBmXmAr1mYeJtpf8EzrD4acap7d4FFZ2LlhVuEwotPW4hoeV82PGTAUYlkeVaVOnGhiZh4HpagNJWDUH++U4i7cIlDmoVESHaZi6J1m4N+PIOYia2pbIdqiBJpi02MsXitkAGHkYFFeE+1c0dlt245c7V1hm5tZqWWsW9kiIefYHJMMYKEipGWyY6oiIJ1YV1sSzZaY5C/SIpWjm9rlYBXnl5an4lYpJ9zcWa3rnZAj4aakXt4edZ1y1qZe5qsbpDcQIaTj5HcYFFBeYgTcVRbXpqCkYgtaWp9KHxFTIAgcHgpp4lFOFxaYIG5X3GHOHiMO3Z7zmA+iMJ9RYTcfHpVeHZKelFcLfFB0rOYYHdnXYyuXWNmAZVGfmZNfmE6oyd4grxcfWAvT4KHS+dVcFBKajJib9s5WCllh3WAEA5Wod8zgCSLiGRwgY5ni4RreZrNdISpvE5HklOgjqpDcoVmW4FJgIpwoSl5oLfFyK/JYmSMW15ZMkeVME0LOHvMuISJJoJmpn1YwVRYp4vfpJ5NjZJlu7NKgBehgl7/xXJ7molSZze/haK4SULbWCInZHiNbpZ5fqNLs5d+n5xZe0pli9ism4uwVVbDnHJ+TSp2iHHrk75XjJdlCHtknLszHYC6SFt6jURsnaKFRz1uXoDBYJpqpF+sR45qc2mfBqyJi1p7q3Sho6FMNwGqnHR2UHFDUnS9l8y2fKtDh2hcQol3jMybV0ERl5iNbWxzfnt6VjFvb7xof8B7OoamhKSaG51VT9lLtUOQUYKVeWmPv7qvUGt8Xf8Jma6NTFx3PlyQZnBnUtjezE9+iWReNrZEhFM8kTDjLl8byUcMj8ea8slrsLWJNUlMyZeCbltda3puxVJ8YV6KJFQ1ZCKvhz7LWnCSmLJyrUVmVzsRPpIhO4Nhgwpb2IhVMqhYFjhNVyuwZpdKvlNWnLJHXme0mqz/apO5tpOJApGP3iETummWVKt4Snl1knWFjWJ0Y8qUro1dXqFaczFNkc9aWiHQc6aNk7V2hpSzcCB5vH1elZ+QiXuLhbJ5kFy3jVHFeErBeu9ZgEk/0zkfWtpulKY2XlGZOHKXhq1mZ75DoIZpfaFppk1nh2ehcphXTlW6LH7VnsuBXrFF/pRKDCSKW0VLSo8BdHWQZoWYtaOHpqI0njUcV7+ONWKEw38gsowpT8Z5S4eEpInKUJZOk6VfDXyeinlsbpyMr293rXitaGV+lzxCkGdpY06zcFJYibxKZZN3m1+oTJunXxlaU8Qdf2l7z4g3i2WPeXthWF2Cy16gr3pdXgsUyHDIhlpsg2RVWYN1u063nWwfcolaYcJoaUN9aSUTX6JWY4qjcH1YwMBScKVgMTFiHIMn/2qnbTcsYqeVgMGXP2jQmYhGwHOsbEyKjJp4q0eMrF54e296Qr5Ue4hdlkOEaX9meoede4uVhIt+kxozZGpfJYlYZlCWQ2OEaodnsqGeXXCfenpyhFq1n5+Qi0vHTqpghHKAY3KSUItpaaLDbYpYXldudIzAZZWAnZKMZGWLXoxVO1lNestksKFsfWdcgU2goIZQbm63jmGSwWhQk2s6ekupXJNSQV1xNZUUVbNxe3x4jF95hYeJeohxfoF1i32PRrRbAWGpqG+bkXqCZ4o/nVWGjUaqi25lldugfVV5ammInY1TxXu3VbteX22RrW6TSkRLwXGPlIJEZo2nX6tRmD4QmZO3TSqHgF0IoImexHO2U3h71AGDoN6OXWlRxXjAaIqjl1+QY3K0FFBRd0B3f49wPXOLXFqaVRLCQjJhcWWEX02qurRcf1x9MGVkn2uEgJdBPXXYL9OhoZOJMVmfY05/c+8kYJtxXJxOrqencneGNFx5a5BLO4KDd7GriHmCqGqCGQGhkoth6I2qaYN6VZF8IVBdoq+wlBnNPW9mmjJUYXuUV2ItKn99gmNzi21StFgidbxTPjyOIVdbdqE8vm6ZZNxTYl1KgdKPnnK9YWBKhiZ/elTt/4uqfraVd78MgGZpnHmje1B6gXqHUaSuYIZakGhIfL5wZ4/SgnPWZsyXvpJtJpCdR3mNubNmRbpzeyaFzVOfOjk01a7kcoRwk3eIfnFkg4R1aDppl5GDSsxfMH/AnnvmnWpHmJKZRYpi42yQXYprf7Pdsl+Rd3JYnUhqesWDST3NcIZybYeQb3aIfD+IZXiHxoGsl4R5jmWLWgFkkIyTjJ49e1m7Sk6liEyEYoaKyFiOhm51gqMyXmN+s6GyfYSlgFZldYyAjXinjlthYl1pOzaIXluva02fm2JxeEJXj69tm36C1X+Am29USmxwi1x+QI6LVkaon2qySL2gfYevdHqZtUNtWIBfV2uHjQFYZT1aqoWIkoNnYXVDURw3bDRUaryMg0G8SZIcgUBJh3Jya1SKYbWCjmxcNC94WDtMT2MSmVznKIkmuGpRSo9IstR8lnU0Va5Xg3hTl1d+dVVojk3TiIqRkQxMYnwdg1SpZbSNWl/KkFykcFlAI9NteiSI0p9slleDMRxGblNhdHpH+ZSEi3mhJqxfZgFXeaeMdmJbjS6YiI8xvDqkQW9yaZSZpKhKbDZiU76Yl36smJ+fqW1npHtiqDuAZlx0jSyXdmFQMoBdWNGVOsSeBG3Xf5aCf6lBq5NNwa43rbi3SLZedpnPpaSgXJxMflNKwlN0ZzWaQLJ5tZWLgmhMek+bi2RvnplrjnVqclpygY9blpZ+YmixiIsBj5BRR2xwWHZvWmpYjEWSlIqnXnZWelSeu2qZq4J0jQWgdmGMbnl8vEVpybtiV0qrhHaRV6mBJ4UiR3Y6kr1LTpsYwZe4tSKtaUwgb4XsbDO9Xi2uQZmBMGZvz8Vckm+lZ+xjHm8JRbUeaWKDt4Bfcjx5v/LCj11yAVlQHqJvWW0Wlpxgd1dnDlp42DVynksYPcaCPnblw183XwsQgz9hD6tMm8SDKrV8S55wRU4wQUl3hyldUmK8K3RHRV63dzQpenR3v5BTMztfio84G6zY35Kdsy89fH5kmJZpxeeZqVdfNYmWjFehKoKKgG6zmGmYWaaHeYhQbcicYZSHfqaCsUJXOKRycE84bayC+blo0LOFSpGtbIKhVV151l5i/3jBbq5calVcsEQt5zZOSWFwT0ugvbqGZ4Gb0Gu4aXB+SMJwomG0pJ+yRUZZ92yhdldLZIwvgF5SieODcke9CqiAXHF3qlqMlpG1cVV4dpqMMVdignG4s2PGeVVPV4GJ0cEoKktikd/BjZMBek6TolBbkX+SMINksI90dGFZUJKgZNNjpIKomFyIYoiOnrGkh2tylFBTbHCdY0uAiHFkdrS2o1uglW1gbsicrYR1vJV+nF+Ol3+nlKRQhF2MXo9ld5m6tnWOOHFofWOva5hYbXKGelCBiGaglq8ypZtBvv9miXJqL4Jlemk5XWiHh4N+eX61gGypZX13amFXgVB8eaOFmatVbJE6eCw3a2tPo5s/mGuoR4Bml6dzRYCAuG2LeV9mzXRSeFo9gH2AnGdwhESZYXdiWdRma4hAk1mDoAJHrG2QadiMfjpgeKo6wZZ8m3aGC6xdWmdjsYZlWWuOUIyGjZqqc5XQbGKvjcamv4vAAWs8rnFvfrV3jHp3ec14p8F2v6NOdV2Gkz5fhIhTs3fHmKvbl7I4ZOluiLPosaiFfYmZnLB4rZyVT3zXV0JQY4BniW1xaZBvT2eIgHxJcahpAYWneYiDea2AmG+COIWyVHCJXHmyfHompUqaSIpSfYWLda11WqM+qUlzSY1+ZHmNU55PXIrFLWR7dXKHY66TdlJyiIyIa5pcV294hW11kZSHV3aCbY9TsVaUmls+W5BvZ4F1glw8fHSImnQ+fHWdoYFtWoOTi41mfadPIHtZhcluVmgpLGoBMWseuthBh6JqhV5dYWmAQpBjSjMjeG+MYGLDd3ResFZ4WJ1jjGlGaExwnpd2ZOtBiUZBe4yShJx/X2NVVlfKkTKQXkRUtYJhZvqrJQeBlU5NfIinpXrDRzJCg3qJlYmjS1BRiqGIgXXmeP7aSnRWZYZmsNpcmF9e/OBMAZSmtVAesnUlcGeBUauTPpl0cqo33IGknjY5Flx/RIpYyk+mTERUTpZKcyqEdLuMiJClwjF3h7hPvIpPzH7Xd0Fjjh1uvTrJfICQ03Kf5KmhUafOBmF7jknrX3OtxjtcqX7TLaFuu2y7PxubnlGhf+JXhEBYXnNceFNccYJBZoZsZbtPdEGseGhgJ2xQRHCJUpWRO3I+XlZvWn2EYqBFMUeblmFPZ1+WbH1KAZ9kqU3UX3uFa7+FiMuHXUfFc3JGgYiJTo15d1CASme/lahyOlp9bplyc2eihqxTw3yHqD94ZzbOeFqbSXVwjXkqVBpTZaFlPdExe0AuVsbvhZWCbq9uZG1yyUNEd8PQO0lSbtMacTunfWpdC1FTS5QmvP9wXEJUCmlMsznQOk+wVU5sg5583GZiNBE/cDt2Z16eUT1nTFpFSb8naRlEVxraKbmVmWfkQXtWWHiyZD3RZqEyXBi3g2mbqLWM9Z5kWrWiX7bzNj7kvrJkpn7SLLpn3KOaV8V/2U5Mq3FhfytDyT2Yc4lRvlxQqUxXSViazFyKo8c3ij3JkaevYZBqVeXeOWnAY8yLzmFaonKXZNRtprSDppmunXmEOo+rgP9wt6XUeT1fu0ywRXuir7uoamp51aFBrH2hwktnZrHRYYaQmheQZ3eDqS30sW9tNog+kxtys5aIR24RcFhGpmKdKV9uVGNCYVlCnzZAYm8mJ6h7ELI0O41RyZWBW1NCWMSnt7NhHmkYQmBiTn1pn8yn3LZsMLCKektjpk2Ec3LJYC5rnf8uSk1AX9sekY2OkBxxbWdYYG1ozz6TSYJmf0GRl6k3nIegf66lo6RoHWJEgXOYrINxEFmopFB7bbZDL1uCY3FgibKGIO7GMsYzb3xCfsz6U7mvjjxwmUNQrQ+xeAFeWshnl7U2V6uSY2JZnZwXRxajnGOazJWdsDsmmgWxazoUo7y23KzPYy+NoYmRvEFxNH56o26hl3TgbpWWSGp9qk60k4yPO2t4jJ18sndtl5+Uc044L8yIkX5YozZImmEEZquOZ1ZrD9NZO16ASZrB5YClYsGCk3NnblSXvZRyxGGdc3gjsqSFN2SpwYZrOpJdW5GeVpZOe2hwg3e1nD9mpomoAZXKgKZIUqfMq2/CxV2ycYRof45jv6GHn1jZK3qEbbY1x8hxbYVEhVuZiZ6AjOTUZYZLcGqAcWqMYPGXnoGhRXFCkGGPdkpZhIyccEwBp5FTjiZii3ZmjlUmlnxMgHR6rIGewGFZeEFIrWZjckaJOulkY2NNijZwWo9Z5IWolDBQQ8F4ZYVbtKR7O2x/m6ktgJV02UdoTVdEdYCzn3pdZmcemnOSY5FLusRybE2itItNijwBa3PDe4Bamm4yYEVdkWicKrDCSwxUq0dCXH5nX46ZyDNko5ZBnl+8WGBcgVuDm3VysHVnnVRYeoiUczV1TSbOfehypz8e2G4evnZxu6u9hllGYmJ4HHk5MFw8YXRnnFxVfqtVeUCFPpRronCbaZdgKHVNJedhkmeYlY1UbLB3U0+dZ1oNtGRAql59k0SYY3/AVnh5nAFQZ1Nm0nJ9iGqMWb6Nml2gWJp2lYCbnCBunLpbdqjCWpBASoOdkqqVV4E3TnbHOrrLekdYyK1wNzdqQJ9OZ8hKhTaXsUJ/uUmpaMSTaTygk22+aJSVQX5eoIFmvK9dWViUTV2JercPT3jAagHCYmdjiXAZlXSBjDdhNrsiYuouRUeFZoEUdoZCV2qDRGiFcpVBY4thZ6VZ4YtJgT5kZVgrN3d3wmhyWWRRUkBjBB52ZppefGtQmpFLwHU/WWptzHtfbbaHUShiV0mjey8vthh5lBdoVpRAnKN+ZVNTQZ+be4pmzWhxcnLHonMkSHzRkx17kWt8dEDbisK2XHuXWaONZnxnMoyUtpA+DTCATqZThZSCflY3RG8dW56DjI9hc2coPX14obJ4cX1UbqNCMwHRUkU8oihShHtZX4+mlWmwZWOfvzuevCtIbnZAX2SLaqdv25ynfw/Tki54vnFkRHiOzF4yTWbYZXodgnFEaqGImHZbSl6SUjeomimYm0kgxy1HqWieqjtxTFuVZWXRjoZzZ6V23Zm3fOb+YvWvuEigiltoen1ZWqumTdRVe109gWriVoKCuL3lhJyvW4BXYmz/jIuSw9jYd/24kKFJcZB2nX57kkqYPqg0mkBjcp2AN4wBcWlqZpJjRZleaWBKk21MZ3o1uaFvTEyNW102h3lnmHxReK0hbm2gl2qJgKGZa6B5fWlyfI6hgFdud2SdSWyWqYFjgYl8YkaaXYWXlIdkaLpwbpiHlzd7gJBeo3eklIGVgWFmW4Fujn2WfoGTVKBrWHaMcCVybmpENXvBbFZOco/LpstmoGU3vEltlJB2az55Y2RqjQGeVnVBQEoMkAGkWja4UpW1YDuM5xojsGu2bTejJ0NUbrKIiW6FY3C9OWQ+RrCXVRWEOW+zRGJyV1lAhXVgJD1RObaLmpmjKZHfSIZpnlpsjIuMljSH7hCKRlouSKStZWqPUEhSTV59itBYMXyhosCHsEOgQJYcppZjxWOAwnJon7fEf52WRo1IiXfIYYWGwXF9Y4VPcXWUbltZm5uIT16GrnyFi4BwqSV0nKd7Ylt3oDcycm1eYHBjiI3HZKFYm4NLgHKOrHGTXm9wsWx4aFG1WIqDWsCThb+oav+ztdg9Wlt/o3VxfpJ9gVdnY0xhUGZiTFJnpZJ4a3eeAYqpfWJuY3FPeXGAO1h/pXFFRncFuJG/JYiAh1qfem16W5VzioSZfT1dhJdXoE56hmR6l1qPcn6gqKWmSZhgiYtaXnGKNp2Hk3V9mHJja2ltmoBaeGaDUFlwi4e9VGqFLVCheWSnenXsl5H/YciPMZFiQH5ZYoxvjIxdjF7gzUYXZryNlJlsYqKDvKCzm4eLWFsippmUhUKcnExxa6eWeSx0cbMpRmlWbGyToJQrKUKdkFgsmKAYp5y6XZaYtTylZzRxZRRgo3jXSnomdnSgb1ysoRRfl61k0H95onF9qYLXyxdi0lOCgGdgPYd6dnt4a2e2wcBZcqpXXmZ9pihxVBl0rI89qaNQGqGYmydam5dfPL9Z/0BxXjmWa4iacm2GOFqFkHGnn3tIYkRcolzUv2GZj31BZ6ZzYmNEXnaLyKShWZ6vjNeWXEubgmlibYORQG5wwsBoijd0WZd5qlickt2t1LljNZJzJaeojFVTXJKQAR9YJXycXrm3V3y+dm1P0CRy2oqZW7Fqv5lnncF+qs90cXcsXD3BbWHOaIqnOzefGGlHVLRAW1DBk6RojB+SmFyQaS9Ai7SjT9dcN1hbnFmfrmtUvbRRnIRWi5BLqqhJmilbmGinEXODaCSyjC5ara+TlLUjcIt/Z4pYQItYVhyOin47cFxuSHyKb4iI4ntmXEh1mUtIAZ5nojR0R1i2PON2S3+HiVIpgy14X0RPWYiPfpNYYG9YXGKzc2I5oVxqNWltXFDTsU1vTJJncHp9cI6nIFlSYVUfvmhuQyy4MWSRnJd0nZJrULqyMcN16Fu0SHxAfJ64mK+3Z2E8O3Gek9FTb542oGZ4i3JpcY2kolSXsYR/p72rwmNofZWJrLKhxoJ9opaNi7FcXJuXc2Mug05dqmBXho2YbpmYU2igcz7FjZ63iW42h6eYO7V6p9qgfLx8b2yAt2JnkFhxAWFyhmRMcZRDR7tioqtEbqyxPVZavbaSwGyTaV5hn4IurGVXYHqITqJ7gWZTf2ABxlFAR4+3ynJJgEZsnYg8tFVlS09lbW4fo+mNbH6OOaZyDJRHf3+qXMouKxqvn1FcQeSHMkFfpVm+SnhPaS+EuoHvUpsuVImHeIpMOFU+SXGTUmOO1neNhV+B05/efat7PZrTeWaGbHlokW7OT0durIuJaoE7MZuvn3hrRaWigiOGk8LFhmStiEhUnWqsfAVG15+jKYI2YXVvcCBIYSN0IHaabGqQcmZbFFiFPWRYeG5wUtJkcXh5US2mZf+jPKxmTatydxpyLXAnpDNBjbZoiWyyWTtZZBt5Uo+pZZuRsnNlrkLBiM9AO5SGmcGCU5LIqTidaJOZfMF3cz0/LqtEIHj3n0VuoUWbiW54wYtgqlOvmrLAZ3FtHZ7pcENGWKRkchs9mHqcm606ySxez33Kc67LbAFYpPOtczS/4FdPomqWb7aDLROMGR6huzhdnUNqNUjJmhOmRk/KS7BYv5MxOY9mdW+whZLEvZNqZXOQcpxlQibYhlNYcJzAd3OYTXmzn1dzm3Q0rEjBs9ABjjA/Q5p7jI99U4STsmK0xZw3S5qBn2ZlcIxV20GKV2iFSV0zfKKhl4Bxby1mvbh3ZckjYn9XV1dbnoIncWGJyiiPfmU8W0lpcqV4k3yQT55gScRwgccqnXhXc7uDaqjcnSUyDqJ4YF18JFxZYZ5hU6w8bT2fgMOye2izU3eSh5DQSngnSMGfi4CAjJOWuMZYdaCI0YykbIniYYNUnK+KWVVFTnRvkn6TEGfPh0IBTUt9q7qpaXVvl267pUE1zWdUJpHAO256U3yLQluYoeVXgUw/wlR/XVzNsbeucmF4hmW8YFmQlVuVXypHR1CUN2UxY1q1ntBuLYd7jmBEL1s7p3hfTmK48A8NQ5NeupmoQ35n2VRoWWpYkUFYtG5iaiWxosvCTMFqzLxLsjxQs5O6d1Jf7aJ1P1pR0lYbQWpDf2HJd9esxP+boSBeJ5bDyrObqiNyXVyUbG17nEN3c1uehoqHRpE4hXRIxWuGaDePgGZ0uFRbjl1dgz+cXVWnVINSjKiBjnaCd77LQneHjJWXgXs9VkM2P42OR5GJlmSjcIqWhz+nwYJbcmsBW4pmnWIvWc+Be1apQIy8b4tulIs8T7mumaBSoKNJZ5hzTZOEeVd5yYBxe1OVxq6p1HxFb6cnY6RSVHCahnOWUf9ncD+9qBd3aXO4T46Fb1xHM/GAdX1Oi4WbgUyGcLhucleAVLiVY2KVuWOSlXN3oFvnR0fQlF+MsZxSOFLbDqdkW04afsGphlpslWCJi32xyCZ/QWq2jG1ahMxbMH22oGy1k2Vxc7hRk7yRiGtvZjGDpIFumqBosFF6WpuA1YL/jWd/fIuDdl1zg0yKWJ+Tf3SPZJqSv4upmo5rk6OCo0+qnSWSabOSln1Vb5CPQr21dn+De1hud2RRiI9pa5d8jJ6IY1FrNFmgdI23zIJ13p5mg2GeiseDomV/lmV2T2KMin2CdoZboKFhmouMpF1hXGNxioOOV8wepW51sISNbohykl+Cn5ctUslGCXG+5296VYVLm2YmlSCqcqJtB3qtiQhuYry7MpWYalJ6X4izh4IHhGKbYWRmtp9tlaCLn33DgLOpAVe5pRuGX1pumjxbsm1cdXeEf2bYb5dQhUuUo8bMa3F4a91TNGNYs26kUI+gdWOtO4XlTJROO7R6iMV2slqdo3pvAYV9kYF5FFkzh3lkcETKkTRcZqBXJmuWcIJ4XyYlv3huYsZ/5WaYuyqatrexRrleatBW6ZhkvGmO2ZXTgOyDox20R5SslHWLPmFdWJ7WlY3Yba+cjLyCqI18mZ6kFjiM4K6skclxbLSGh2qlYp6ek7ipslvhTp1clo6JcpBYMlFpkIKdRpaHqGR1XLKRQ0RCdInAT29x4kC/eltpt3SLvOKSkcY5aK+eSWA2RzqYlIeBXpSKo1+rvY1icKaTi949Und+v4kvpbqCm7Zagzg+d20BglmGtTmDO2+ZiGyozEZ3rZvHTm8fgIGoSsqmWktZfYgzgKZrqXJ/SK+KVIalZcb/tDxiqaRzQ1Z2cz5CjmCFqIAwir07and7k8CRVHdTiJw0LHOkfpqZl4tGmIKopHhJcE+Tz01pmMC1VI2EbkyUoF6QbUa8cYoCw8+tX6Ksd4qetWuUbKZ2nHabIXU9l4qCenxrf6RdgYuPsGKBjV91rJZ4FF25vL5/mXQ7nVqWxWdxTJeGmsWAg5tjt63NdVOncpVnoWVxbrDGb2VrYrZ/l7MoiLNbpJtLe0lceGmLl0mQdFmsokywa5GNVISxVdw7aYSAeViSi5epjH+yoJSegGOpwoOIrn/gdoWWoF9sj6DFg2+8k4tyLIABfIF+hTJZe5eK0Ime0Y9+wKDhVVWgXCSjkr+cnwp1N1emtWlWVrPLYyZPorRa/47FsBSulaRywLe8es14j6iEOoTHbVK/XpmHTZ2cidSqdnAmUGJJb1lRnqJpwnU0i0dxqEexkfzJsX9nvmhLlT56lVVqcoVdTk+jgj1Mj396VC+ce3SGToZ/gVKUbIKPc3JuYXuOg35qm3SVYnGBjbhvikGchWyEnomHjXphgENnh36LWYeBk2GUknSZdoyKeIeKmYelco99dW12baCeXX+GeY6Ii1l+fAFegXNheYNvUZangoaRk2GJf4Obc513nHV5jox1e4p4hJN9f3ujdVx+iJOMXoAqwn1kZ9ekVmiyaXmsc6e00mdgbdOSc3LcXNI3vL92mEhi+oKVgJTef3d7noldcOuQbHWZK29kXLqnUL5ZeIs+ll+UYqqulIJtgDsJHMuoQ5StYYG9Pnt0lXyuiKWbw2hhqH1mTpeqZqh6unPbeI5xhwHRaCyUysaAaIdsfFZzRj1nnIVqrY2SnHlZjFJKinFxj2WUtXFokGl9gl5WdnuPeLeMkXNoYYxnhpB0dnVKmHpzloFcaGXSdmeDqoSLhYODjXOMaFqMY4uBfkR3fmOIYmqSfJugVZqMQ3K7XoGdZZtshnhnjaVvcm6HcnuihXF9ZJBadpN4/3VmhkmJi56KIi2eualemkLOPYRGQJDAkk5AX5iULmVXaKDLenJmSZarcFh0hZ2AXpNOxRSPY5MkXJa2mm6vhZJ1X3t8eaBHm2OrOJVbdjyVWGDaeAGuplBthamJq7qjmniCiZxxhlpHXFRfhc+FRWdqZYrmqFmTj25/7450i1+XfaCTjGq3uER1yW2W3ZN2ZpNnSaROeF98t1nSpmx5WrdqhJ3IZrJLPI5asFSibkwBnSBhpXqDaaiShGCzUqOdlINVfJhcbGiRj6WGri5hkH+RtXBXlWHOb15ofoVfhXFIlVehUItRQo7OloCbhZ7WtKU0I3NSXKXDkuSAcGZtZIKAdmyMdoajrZk+cYOOckiUuzGrUrEtOaoBmNyPlkJ8czJha1l7iGKGq4a1inbHfnVOb357VzhLtFy7kmpSdIpovqiAcYJwn5+zlUp6jo1JdF+epJOgoJtaRJe0QmvCspx23GfFwJangHy8an0/ZXpuLLmih3vBUGdaIMR6YEwyb6t4LmpLlnLGmpI2WXh/isObAXVPpzpfcJVxn4pzfFR/eYaNWn6WkrFadXZ8iWVGfGegSHGQijg3gGxcqWKHhJF3Vol8dU1piXOfeGFng7t6YYiQxgc9e4tyTZuJVXAhe4FMUHMyWT9LQFwyV4GMdFWWNZGBfqKxcHNmoLFvU3ybi6U6XWwtkqGdUcNYcarainyIeoVQS5+Wg1Ry0Ix8cJFEpc1IS0G2gMBmSl1fdXqqXds+t1aAgtTgwYWGZY2KT3FsTUldpl6ZRWBpT6tQwYOYqWQzi5d6bWx0TSG+GSGbkcJmYjFCATh7e0OnkXOKeLZklXbwNrN/iyMqnH1RZoE6b0+qf6B4k15scsSwWYulYpBUdcWNTIVVnKOkpWp4V4jbZYB6j4JNfKPEbnZvjHuOgM27aIiLZ8ZHpVRNq7mMYFCkflc3Q5FwVrRtms+FbJi0e6RNfpdYWJh/U2Jww8GPkVxkeX5TlnFjZL6cZXGgTil3cG9HSAFff0hPd4GO6ntsdXN6lHGifpJyaqpag6JCmmM2lIePZ0aVdG27fbWGXKVJtsyjfm1qWoNaVZ88bUxj/2uKaHCFYnGljarLgXWno7RNbIdkh44zwJeEd3B/fV56SVfaSJaIpXVVZq8nnT+leGFrVmmeprdibmieiJJJqJerWGR0vadRjl1+q+JkQlSJYIBUcnjagMiUy01t2oyX1FVRdW/02nV+az07QHdPRkqh/2lpWzCTlXuucX+PpsxhdZ1xXkOpZGZNW510l2mXXS94PqSEoqCKCp2MmVFro5BAeMdVbMBfgU6zoZ6dnoWINl+BZaiheo2cWGiWqm4/ztoLXIOkhofRraxexiVoqYzWuT1kRHKDjoKvko6Ah49rbfE1pol71j5pSnpbOKMv0Svifs2Manq6g56Wp86hcoRlbKBvoTFeP4VeddOTSkrjnXeLna+kcyx4WH9xIHxCiuVxWEGNMHCPZoa2fam1tElyxVl2S/+qUsw+iEVhs0Gh0thwQldlnEDCh8kwiyaYQ4qUd18Sp5SOpDKSN5l5diw6Y0tmzSiejYEBkqYmpDOUaIZnnnaaebLJXwWqiopXsaeaeKiOfFCqtKSfNVKjj7VVr1aMkq2SyK1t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OVJeWn7Is1xptbdr22vTsWqoiFZdm1TLW257J/mCob+YpEOqL81+0RJEilxb1mysQXmFUSMJmj5phJu4ialfT5FGe2B+VpSK1YKhO2dTpMN3V5RVilxoglrLhWdci7+tmamWnVyawJOScoWLtkdzanh22nVyPjVYXGiZUYhSj1V+c1Z/XpmBo5Xcx6WBfZJoLENZnaWuf32YUChKrgFwaIBkuU6npZ6/hkOxe6KXmGZ6f6zUk6J4rUR+k6s+t22Wb7JUoZuTjONfZKl1rauvcHuXYoxnaJ1R/4Ccf4GasZZznZSBa392wYm7j317b5nBhEFygJWKiXSFfUGMxatnhHJukKGLYDdphcWde6yOZoiuYXWZf4WlemudfqmIiJtLaIzadHuFiJGMp2ZfX2qFiqRhQTqGZIpNhrakhErEfqRyoNlTYI2ObK91uSNJo5yam26VV1pIi7VVql97obKClmwspHN2wYGDQ5WZeV1ZXV14hKehaShGZ0syp29RQ8dymFeVAUGfV5pHoDiVe1Sbwm1rWp18bN1ZqU9jdoKHXrZlX4xMvY2QpWyZrG5gbcB1aE62QVloZj0lqWh9NajZiF9fc26xdF9GqkVujKl5SDlmS6SVsitYcgFhjTUWUX+MnHJyS7t3Tni0go2XeWWEcol8K4SCYcaeiIh4cy1piDimZW9xoFZmvzRiiILdQYpLVXdoU7aFfD43rG9WJmZqUph+a39dtqeLJZJmZZrQcXiUIIw0PAdexXHPhFh7hGxtf7+MoHmLcrTihEme0JWYt4xwva/Ty7c704OWtlKod3O8Tmn8xt66lZVBlpDljlJzeYGqQUJEaTifbLQzpLGBzqXfwS1XXboHajJKpKlWjv+nt1MsgXzqP5KcFyYdfJ5OZ1uthIIyfGIPlnpxv1yLEUCBpLBog1hPVWuPg7+UaEt9m0BYY1tbaqqswlG4aFxthVBUomZ1kFCef118k0S5dFJSZGJ6lVi7ZXL/W6xGxLxGapOcZrR+PZ292muYYlFrXqnOuqKObXqNKJhHmZ6iP9Cxnu5fWpiSwIuadrXJMqsph7dRoniltmFIblgrmFM6l4hoaYrXc2dJXHiMVyN9Znduipg4LjV8jzeyWpV1T0GDeSdrOzaRVbE4a1JWfUydeqyuT7Ogb/+MI5UNU1xsVdxkuLsJV4lCcYpKesJQZ5R90HB4RX7CmQMuSG5nklU9IJtjWQe2qnqcNUpRj3J6XrOmWomsbYdukm/JdpOJyqp1VY+ZqX+9Z7JvmpljbGoBi5eJW6ibMWpsV9xMjTd6foyTkFtLjWS/QYOAiUVkjGBHsYGzjlKUmm1g0JJOb3qblot1l3w3SEaecTuaqIW9fDtycClzhoSzvXdXXoafp8dbgqTbeVqcwnxwa05UyqOfT1FXkHzrVqxcTlVfw3SrYsyyHrJ8a3XYk0FdcJJ7J1CiGuP3mnVvqWlJiYdvuriaWYBovqjQj2lVQb+Fr5eFXXhk1X/zNcyRnbW2oJTEQVxJVlxjilZMpxF1kimdVzl1pHs1CGpfdVvsfUmjfyFAeik49p5TAadstlkwb0eBVXcx4gYwQxeDtLWCsIGgdTUohsxweWFebGabYmWZef9YQZLlkWKOkdCCWYSXkXNzXyR71L1Sat2FbV+DpVxngmhxeUuYjXNjeEeZfoiBV0Cynl2ecnRfyIp9h3pedo5rfXOkhm1dYXqOeYKKqm0mflRioHFcSHV2Y692bY+kfy9thH58noGAf4OLrnVJi4BLTGNRlXY2RqRHppB0vJBZhaRgmGdznJiKWo6ieJd6Z/+hL5uvWz6ulIalrHVwlFdmPWW9P6pXt2WETVR8rViLclKDizdnvzSaqpadaWiUl42TnFvJYl7GcqyBgCVgVSAtiXmMaFWLfGK2tYx0T1pSc6iDZIqqlKrAoWZvtkmHezprPkN0g6RKyEcxw9GRdl1QMHd+dm4BmZOPXmORl52baXq+y3hypWOCr8JxgZM3RX+eYW4smqS9knu7SqNRVpZCd4tSyWDCSHKNJZpUjFh8eVsqSuJga1p2JFdoyJOQ4bVdN2Y7lrpStYZ0eSaLeqzJWKpdpIiGM49dqF6lrGSKhHqIY6pTU6ygXrddiXlzlJ2mZDB9Mj7PjX1WW7GLbVqJkH2cdIRbfbZFsrbIVHiBqmhyAUUna4B7rm6kulY9jTN6j2CtnGtcTXB3vIq4n2pETUt5QV1idnd7eHZsdJGbgFB5eEiadXC7l2uHQIqlh6iWsI18ZMGCgH6mZ6GLwExhQXOYfoo3TUK9b3txgH84koD/bJete5eIi1jAwoJWcp6OZeNhX49+N4xSp2WGhpO3popkdWV4b5nYYqTZbshAzKloyU6LxafqqKHCbEKdpqXgcLpWblihb5qwsd+XOZBf65TCgmSao31ju6+Mdb+JXXScnot7PXm+hRZscqFHaFJPjlxTpCRlWQHYvKSGW52gjmmQdHCCnmlqd3SkfVum0KGLVjFsZH2kLWh+tVyAeEqTlHpOZYidul6fkVuqaqZ0aGuOjHyWhmB3hH1Ha99jWNV4PjprdGiReIpJtY9xuaSrpnA2hoyAU38KnICId19Sjl1xf26OY+WCXkC/tsZUvJxzTzekblt7fXGfXJe0AdSPyIWyVGwduYiCeVkmap+ec2+TiYGLXpebqHVeok2ShlCEhYSshHxIepmQTYllXtFihi5Oi4GG2JBwra9zui+IVq5YwJNpgld0VJplhLVKgZFVkpF505p9a1RsT5VlfLKKnmFtcW2GS5mBXmozX4uSV5SaQnp0Imiioka8aayyfUSA1GeIoq+NZ7N0Wi9ertH/9RV9g116oaif2ZAw9E07n7DCcEJ+mHhlpIiiX8lxflOZfk6CSnSTsadnTI5+UXZ9meZOu7BKSiF3nI2XiWw8g3JPM7LeaHFTXp6yrSXUb6lzYJyCQMgtVoBSjEaQqQ1+cnWeiq92vCXRgTlytmdHxXZrYZs+c22UX4q3S69Ctt/LjVqQY3+0lHh6c3NuWJ+WizNunDmio8P/fYakZ4yAlFJpqoGbjnWBpquhnWCwfGY4VbvRbc17t3ZXzmVlY36SXm6WSYqMnK2kl6N9YIV4zc59mx52RD5OZGaJXsZnbpJ9pauXpIGGl3jQj3iRX3p5U2k/fRtLeqV3iVh3lqFrKKG6lllysX2Vp4uCloNvlVqzjWOZdbODfUqgZ62WYHWYnUZkuP9/bbNyk15lWahzRm0+Wmc7dE53u4lUjgSjrY+VajOWiWl1mpWQeF24gGtdWHN0n6RtjX+OVrdqi5CMZZKvvZqTprNno3COmZGzhY9wi2GczWexp4JGnXgBcHWAZ4m9SLpkxdCJ1sQdP8yGk06KtnBMSWt4nluFiJCZtlx8QWo/ZnF0aZ59W2B7q4SI0eO6Y5qn1nxgwZNhzoRZvMGxnVmcamaD2qwyeF3dWqDnpaSFsbNYorvbXyBppJWeZ6cWmI6Q13+bS7t9rVevw68kvZqcvtKVpZerVbkJX5fdLceAXBzjo61BpazGaIm3gG1TfJKahEjFfZGzf4O/YVRiRz25bl6gR2e6ar/J4NHxQ5kBrk04ZkhfqGeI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kG+shE6U0om5SJ5mjX+JqoSLgX+/hm1sXsWScp18tmp9ijFwYFpvb5RorHKhmI19VYtgdlQoWmSQZS66m4CyiclZV4l+TZV8gbJviVGCfz2ZQ9eppXE4SY2HZqi5YY6HdJVjtaKEWmKFIf91KVq7UXqQQFt/S4BWZnhOeI5ujHaFhb9PqmBobHVqn7qGtTtmx2V4o3FGWIiwlCHF7FZWm5hXaZJzon2vd5CSRllzSzgIKlcif3Rwb24meFF7dz61lmNfNGX0UYqAmImkkoRojk9luYGVsnOWkmxhlU5ypr2grlpMQbpdkZiOfaZfX1uGo4iTS3FrmoKHY2teZmCWdIXAqf+Lglqcm1ucmZRtaFZETKREbDF2QKJVr6Fr2ph6Pp+mL1G8nbBMTaCY4z5oczaMZ3ZwAYMr2W47bFhVu6FYu5d+FWaDmo1JizieUXlbh2+A6Wl6OYVOjyN8UoFF4SKobVPU1UJ0dF8XhzugXj13on+cb2OaT4R/WEp6PG9xWIpgeJ9Hbi2pM3WGlodAxIj/XlbDr5RqdDuGh0NpZXgqYVGPdXvHcmaLy4hGy6KRiIc6Tk5dSqtZXn+1m4tdt6G1P5+crae2xbuOZLoyP2hWjqFrr2twrnSuSY21b6NpVIuNiKhNKVyCwHthNVt+iKCZea2AZ2DEiWHa34Balm7gNcVjfS+JqFEBtY13lJiQjHJoNXR5Qc5ab2t4YnZSabyRQGmLa39baWmkbViIlnRwe+YBQH9yYoRjLo9MJFKbcW1CW6yxV6h1cRutgMYvPz9YQ3mBgwJRUYSNYoWkX4VyVKiNbHZyiYFaJ3ureI52UT1ch5prpp9Uk5JljVh4hX9gkGM8nGuBnDp/WtF+hnFtaotoSKFWbXqOhHzLME1zlaBz43eaPp9vmINobzWUgFSDbyqsWrE+PcKLd7pgTwF0gZynnWmrdqbbi2GfhHVzkWSsolJ3dmFTSXQzSa3EmKlSj2hkRILLcEZ+V1OfPo6zWWaQGTSHXb1KPkl2OZibNF/GTKyiPkaHl2KjZEqnfxZh47dmT1KHe2OgvmaSKmuzjrBQVa+RJ1bOb3VMhTOUdcNO0k7UW56o3UmQ0a1ZWV9ojmd/qNxCiMW3gzuDlamFUE1DcHCyrmt2jk2ZVIxyr190kXae/2OHpd1p2Jl5nDExQmlaVMytHqhvu1R/OHmr0GumaFmxTpW/nYeveppcibV7nISNSkJi68y+h6ymp3+VxJOBXjUbXMq2tZm6ZaV3j3x0W5JT/1BtoH23pHKQz7F8oZt1g0uTYzaMiIGEkWSFZ4mXhVjVqppzfWuGoZiNWMTVi11UXXuRQ3usbG6SgYOWPZBeY09TszxONFOGZmuHQ3iIV1e4gXR/UkHGeZB5b6ZnmbBFtmlyYmVakJCzh63Pm6NxN1loWYyCd7p1c6WnbGJqnZJ3k1OKo9JaooucaHNovpyPlHWRgG6o1GuPbXuRbcFmhWiAWIu9WZtqAYqZj4ZDkG5kloh5aqF7alp6hZpSWXRVU1R9YE2glntadZSFuVaFlqGhj4K11lObwn5rbXKCqVS0sJKgWpEwez9vr6+CcJvRVlIvu3xjMZmS1XmQ142xDbJPlcuLc23HUHDBiM9MSKyMgHuZSkpJtv+MOMw7nZh4hlxrxeGeTiQUwolTe2pKUKN2YKcaRkYnD5mmjnh+7KeCnIV67krEnW9wiYB5o2lnTHJ9cbWClyzfc1zxeI2Kn3m8YyNIzJiVuZJt45KzSjlkT001eJiog5ucnZ+ikv+fvoAYjkNvmzquw6Vqa5crks5rhkeevYAHeLZ0XGa0sypYmnac7oczrTilrKpzrXYvKWF/t4+ktW1hir+ikXicIZdgzpeYa3iwPWPIkGlueGGWqU4UflK1upZ6RsQ5fHlKeURqqwVDXMeehSSjWFG1qYWlrJl4nLZrwmKQUl1rbImwok+KaFsrvG6yho3SoYKh1VWjdlumoRBxnhRQQegBe352RnFwfpY9a4d+klpDHkyKXXBfeG2iiUuUoUeYhmJPYU2FXS5ps345wXgetYN1eb7Ulz6Ikk51qHeOkIVfmlD7oK7hDJlTepuEqLKDXX2bLbxNX4GWjmKtk4xygnGjqsyFgZ9cr3mfio95qaJ+X6y4fLFSRo/dR6umflBfuaYux415UcNac5cBvn2nqnifDV+RuHl2fI16l3Zdo3RXY2amVdxxa1+bvzBklGB5Wnym+bxhZXe5e4aTl1KHL8Ohe5Syj5U4iVVyy5eWYZh9T2MaYVCEvGhCpESkZ4PKtm5lRXdtTpuDhWZwXZOsdWB0Wl+kQVjCSIrSxoSCnWuUqINtoZy8QFtZXo+lVoS1uqiKZ6s6g41Pfj9pXFVxpGl7sYX/dYCsixRgiG6cbip1upGIcpiLc3p7p35xn4WGN4W2YLijZ2uFxImPXj2qal2qXU2qc3S9nppPdH/KaEhfyIi4oGNNY0lsfIepeayyb3/biHBheFyQoTd0OF9RbMqBouR7T//ZiF+YhanCnoFbx0NxtrYojkOBiXzKiC9Rfz47d5pvlDd7u3BUN4c5d19ftH2BSoxrqkvIx26GlVKrfV+tVK2roQFlrmRyashpkaJtX52NnYWLc6yAlJGPcIp2utdVo4J9iGzRlrFoKY/SmM+Who5XbHC5a5OviaNPlDSrZ1KOu7KbSXBzcFmmj3tXRFySYIJibnRqb3eJdXd+WXNsJ5Z4g5m4bXhjqlyTXmaUL3A6ZIPGlmOYv3CUZIajc5iOZI+FaH5tkWhggYCEn2hbrVtoiJqNjHGNfG5bmoazl4dDrmK7e6tztKFRlEdNon/YkYxWq4RJdnuvTUu2j2eIbl6GorVVXSyucn15SnBkbAGkrYN3RVV6e6OFhpGFbZd3m5J9ss1tbHCup4qRe72dv1RpxoQQi4h3aFFrhGZ9yph3g5RkiNl0ssB5eWKDZ45sUTN8jTOjfFB1ET+ngsOZdTuhd698XpXPk6Urkoxq26yggpd2YllWqGCTf4V/Soegg6hcgKWsdqiTZKR+orxCqqc0aD2btHmQXJGZh4CIc0W0hoJldaGNbnx+c6CKXmOevp+wbfCti1szMHgYgZtyd6z/kLE1cpuOr2KSgn+rinhqNrN/14V4K3NFv4aB8DHK6CPPanKagkad6j1pq3C4sQ/lyziFnYDUcaZnhnaRYbSioB9FfoF5WVA2oVNllmCbboRmh09VUY56TYiFwM1wPKukx4JWZJN2kHivNEQsXaOikGBeHs9GgsIBtHRPWWGXe86btYvENWOBroRUoEBZVXNDvoWDYH7Cs0+ldpmVdGNtc42KeJR+/62HlKKbfndHknV8nrxygJJpa6fNiIWma2uVqJ1hY12Hkq9rgHVdq3+4g4JqeGSQsHaNil3AdzqhfmJ3SZZ7OriRnp9wW4Fqn6NJcatGjMGSmrNvd6asi3+RrkWBe4mW0GaXITqCoFOsRW2MmMhkwrjSgSdW/IGw45HFVrCOokXhUHnTKC+gpq3Mj0KZsXjBOmkhteZbc4HgeJ+yWTSeAaePn3tbdBQ6acxysVBRYdXgzkNWeXRKnGxMiXKVuG1ebnpVtxWQw6CiTUIlfk2zhrNWejyseKRyk6DgJW28V0xSPqKYrYwiXlZpjXTbhYWA0rXFfmlIhqjRg1WheLCkgmTQkGiDa6OoYYBlMCqqMsClpUdl4351loV1TPWCe7k2a9qaVztWsYh1lXRR2PV23587V06AdqN9tfMfT2eAdW5EhbGcrV2JuD9vAV6M0X7QcC+bc5zReuHGiadm+Z2ZGVl69cWdc36Wr1lJgWmcZZilIF+hdMjRuNywmX+ad9tv4GCZkTlA/5U1yZJorImAb16faWXWXWhdp5N8mTN/fHqwkImEHCVeVHWtn3Fzen5K6W9UOlBZWKZvskyes07YNoSFr7NqnHFpbGVHFHlgR9xebeVglr2064p5i0tfdoy9wGKLVqiKf4R2d4yvOWa3laqAM4ijziznZFu4t0TMpn/dQ3+IyraCr4GNfUeYYUBrmipGtr9ObH4/gSuwa8KMpq7Fq0SeaISlQJmZRFGwo3mRkilmTC8Bdraxf1e7QTk/k3WGynuKwZJSokuoxDh5sXhAlHBeX4yqpHRONkqdd8E5aJlyl3XWhF2Ar3OSWCFPI3wqdcRytXS5YHhjXkpohcOYAcPbb0+BfIV4tnaHYlggcRaSpoSnv+x4klRGnH+XqbkGtd1Xvms7gXsxOIlhoJeic4h4Tq/eSYSdQntlbWuMZtG822XXQ2BaXFh6SIp6a3HOfWgzQYZjZ5WBiarBS56MwZZwlAFttKt8rueSZ3bu4FCvoZC4yMJzeXm3noiE7myLZcxzj86McXHF5dVsjqWWIBSxgGbVf3B7nZ2BWyKkS3fbokwpqT+LYZKanVje4k+jT11lF1qLy1XjdHOhXVW/35F5U3u0zz6fiy9cYLBkPY4xu3OPpJS34mCSoMafj3Hajm6ediFNbpuItIetdoJmc1pyzjXUkk2cvYN7sHbFQJ+bbVyxgYKnYmd/b3Rcl02EfdI4bp6bf6K2Y4OqAaWYfzCBUGN+ZZlGwDrlfdC6WIg7dMtAm5+Ma1lgf1WLq2eUh2GSqtGLZ7k0e2hGjbBQwm2Rw3jKXlObVIZpX6JKPeNplWBMX5SVPHjEwl+hnZJNlIiSlH+kWv96Ylx6WNqljYphqm6ab6Z+RIdtscnJjZExg7l5ikx7s5+bQ4cisoVggYtEMlJohrRpZqpfnGGqOJqAmGtjsKtolNaMaDzHf6p+g3F5rnI4JaGmbGzLaX5JVIrUgp/CbTw6O4uyMoOtlTOob7rCjFl/gI9mkzNMhXNgWGvGf6Zcaj4vunyCVnJZZmyRTJ1DIF+EnqODHWmaqVBpYHOrczy7sntRNMlipKZQiZd9nj5sfy99fbkBqoailIFxsrVVdLZ8rZGBmp23w1bJg6ujWqkcZntamEl7ZYd3qdFtYXOocU2akeEKWqKVwaKL1pg7UGKZHtCKOsOgafeIc4xLpIwBdZlnwWGGQsB9e1poYVW4j6JwabJFi0xWzKG7iWluh7ysL1zSl6dcTKiNiLMqtpaAN12tgZmHqlWHimmedF5jnoGIZUqISLq8flSzbFa4oYFWgGDMjaRJXpp9YYSKcYyJr4t+XWV+qLcB0GJUM4llhm5cpnRypO1+coSWUq2hjW2WhY2mQMl9g5SOY7CUZ32MQqV1SnRxT497u21g+9pefcmLhLd3d5Z0hmUif3uGgmJ4cHRHXZpqW3V4doOBrKapjE+2QGFmn6OXZDCcZ5eifaCEmD6ReEO0LWp+U6V1h0teZrDIKGVyspKciGs4dEGvbpXDgn7foz/5asWnr3pwe2PBTIxbv98uwWFCecRWn2FnebEBun6jjHusfXiYzTGSjxd9alKkwaOefnFFfntsV12qjFR4o46ccnGxdS+fr16tgGd7YkRrxJKHNr2QvJIicG5ZrYOyuqEkuKqZyW+PnXc/rYY/e3SKVMV+ayBmZ3mcqpGlknbQfax7ebh4kXWUhnlPX3mYbmbBzlaZeK6BO6qdPGPDnWBtSt81YKRTu7GGqsFcbGlxzHZ6NqiebIdBtWlNAVWfzBVIem+BikqPoT2G2W5rarVwalSLn5xiVk1chIigR0OeqIqAwkHFlUunXYqSpUSnZZaAjlGJU5d6aoHlq2nSvmxbhH+DyaebsJFfk2SasbOFlKR7VpSBjYWJNpyPN4aYj41a1H1TjkA/oJylPHacc6qzWI54kYmXgnKKk96Rnltkjc+HUMNMK6k+oIicujOIiYOvhGOnxpNHVY+AtYrYuBz/SuGcS7yWhlVibHl6cVOLeXhnN36Hmmt7dUGMfXJwc5p0a4ugFZLOf1kocnb/VW98mKBvJlVYU48oNGiuappofKYbdX6XsZ+QWVunotCkX3LIb4+0e4dYhYGqi8hhTqSPe41IcZ2AjbxTl0GWvpBa7WeVfEp9O1F3gZ5dbqqVr2GxaYioQ5N8WH11W6Vbm5CvRJeLX1eJSUtpLJU5qLGbn4utJ22vdo91QP+vnLbJfqGjsHZ3Zcm7KmNynnGitmNgfZFocHpLZaDFkbMzZ7GE2LKJjDJyN3ptoqB5kXPKmJF/alSmfH2MYr6228dRiaBfmblLk52TcqOJeHOcwHBqjz1NmqOglcDlW3Guo4xAaalWrWZbpURiuM5ymk9nd61ckpVde6GWimhScHBtW7R1moqYh6CfRJ6OaG7DXZJghoFqr1efn51RYchPYKQ3jS6HukA1MVNXaaZ+cYjKxGt0kKNrk2FwVo1atzt8RFFppIbMf6qPoJpXeJmBAZ+Gom2MW5k8X6aieItdlKVwcEsmonaEQnJoU4Skj5KlkogtcW92AZJRnZnPlYK6gMdkn38b7INlkFeSpGByU6mjpHRWO6G6Ln53zkB/tHyEhWSzlV14bYIlQI2qc1GMhIFxh7mRZTjGf15Mj7h/jo6KfrWblFp4Y2Vzw6eehnBknG+Lexx9l2FOi4Bxm75mp3qKlmqUXJetlGaCSlKsWo6ElbmjgpZ4c3nUiUSgg4qMf4yFeW+YnnmHgYGNjmiGZFqUYj56VaGQbI9JmE6ZYkRzVJqEj3uRXmZ8OIKcfYKUdLx1k22ZXXxybG2peVqPgIVgSomej3dwe49/eFlQeZGVjnCC/3OAu6F4W6OmfqCcrqqUg5lFaDxWiKe6iKloc45wkTpJdV6ljbU6hsI0mZdvxfmRX3GVZYVlUv9WfYKMckBiVKfyuXJavpxddMGijKBVynyFZlG3XXqSgmSLgXyJnMateF1id1hvksZbpaGjXllzfNmhOV9sd59xq9BSto2OekmdQUKRVpePwt9513Gop51uzIuWmJMPX2C5bm6esnJL0Vy3TZJud3155nqXVt12i1HudsS8NWCXke5kfxUbVtotc6OwnVikyJx6iImf3F1u83h5SG45dZ6mSTmX3WCb9qwtVlyAWIpIVl6KaFkweIJaq6ofc1C1OraXOI1JKnB8nQGdTHdk4u6foHJ3bLdQW5a8h1ehGUFXhpyHSryMYommQXOY0p7Li1aKLL9sd23OLgGAQYJmiGJTRkLrpCmejHeGa7p2bd/aYruhwje+E6nIm29pm3VJOH2LcUR0yZ6TbLShtFpslprcxDyD0qxEsBuAvpuhzMdhX4g/mytu3pFeyHA1oGbXvFl2KWl3dpV3SM9v1KMzXW+Tmn99r3WIo4lsbnSqpbieUJ5tpWafwcOsi42AaZtyYH5vTaZ0eIeWcWSA2Yp4gYJ/hOuFnWZfp7F6a3NLfnhcqmpVkl9Ci4SKIZFAhXxWgIpxel2JK11ckXl8hIuHi3KPQwGSnmDGbbPScFKgkbNbSYGCJFCsMY+SVS9oUGGdj1tYc3tV1m+BhLeKMnSQXE92SthUhF2bQVh+gJKRd3yblruci42YfZ3bVnwxropreMQ1M5F3rL9YeUqX0JdwYLRz0GOTerVBb6B5ib9/g3zkitOBFYx3xo6InFV5nUtxp76tup2PsF1rnEpvaTPPASFuK6ztuI59blSILJG7Rap4hq97nHJQeXWkU5BkZZKpml2kfpeEt0WIfXSZUX2zkY+feY5shVOAa3FiIrhjdn+XcDKgSG9zXJ+sumI4mmRndnxwhWyYW2Tdajx2YHZnW2duUn5wpUgsfsWiim5winOUeZeOnmpjia09jk2PnIT/iIGcYEq0r0alfsCOoJwJerVCZDV51QFXYr9/kZ65iI9bWvx1ktKyod2Kwr6eWa3AmJ1omq+PTJp7l0qE4V2Qqmxiac9Xho9gtpvWgZvFamg8tWVJnLNMU85yYsVqjUaxk5mBelnDMy2IoISYe5t71JkIb2qMSJuQcLXYlzxylHJuxId0pGiJhdicgsKcMrqwX6tdd0puL3ajMIFrZ65vW72pw2iZw2w8lVqxM1qIWCHEe3j2cnJUOJeAeVxLbMhdZYXKdnWsamqGaLJg8DWcj8ZyjHrp+OdZuGOVQmIr1I5LxZJijZQjgJ+SWPkb2IRnjXBTgcGJ/z+WkXGIXiCXsILAj1hfvY2EV3PAO2yCcTOHd1WK43M0gqN3UH15iUB9f557ZnCKrHe9jpe1eIh8e2PGULCPlkV7fEBMYP9VUamLcYi4bC+in9OCvG8VaGdJWqRUqmuSWU+UhlSUm2yQf3WYbn6iV6JkvKuZuHJSoKJ0RZCchHnIyn53rytSqzyxjoZUWqOYXVV/fb6SeHZoWKB1YWahs3S20Wg4Wnd9g6V0X5OhlnVxo5d3flqMjqxxobdqob80SLyQfgGOiHJ1c2VwMMmzjnqDoIJdiz1nUFBpk5pgd4d6gWmIdW2GfGF0X3J2nZRek3eGc0yFhIGsmMpWk6p1f3dwfXBZZ4vUXqmtk1SFj5iCgLmY2pirVo1rwIgpkWSFVaa3a21fs25hen1nVnRNWLN//0pnvzxcZZumX3mVjlZdy7GDQqfabU6lTWN7kZJzWESeq3p+sHuNgFTHi4Gfqmuvw3WxgGaGbYJodXqDgam4SG3WlY7eYXi5n5mSa6Mqga2nKohPPrNK+p54ekKKuo45ZlqheJ7/bnl5gpZnm2tQlFdyQ6BZXIemWlmdXpaYh2eVeJOI12Klg3WUdmxyqFN6bX02ZKVujnmFe3JyoJSEUqWtZ0GVd2R5p7A7cmSmks95MJllb0JEgWqGWY50YJVDjaRcu4tPf2LLWl9WjE+Wzc9W0U1imluzcWyQcHNarL2cqoGwjV6qMoVya1akTpTJTElSSGlpzXymdbI7VWyChsY7lbFMQGLxkopHqIpVeduijj5R7ZNy/4tKw1Avkphcl6CPZ0tyBWMnkVaXfcOBY59nXIR7N3hWN37Lb2+tXkWUn+7CV5N6m5B/WKbLMZi7nmGDV2mXUOGEP18wSVyOhgmEXqV2i0SEWKO+eTeXp0mQhJmGTxaQhEanf5WoNLozseJmObmVwEQliLuRWKqbhI+Rn29iTpRleW2HmTg1lJBhm0JgoK6LW5eKkXCWyotxaWA+NYpYjKu1e6UII2agbGODvYWZSoZgnaIaNmZGQYt8a4echZ6TbW0BiGy/hoKRkF+fbIhjNFN6n46bxrZ7t2KTAYlkxIlwt0mEXJeas22noqRsb2yRbKmZa4iO6WOYbDOSk8J9eMJ6WmG2g7eHXF+xumtfZixubVCLbpybeLO3i2B6kpdmYFC5cj5nZ0pNp4VujEqEpJ9MUY1pijJ+lF+RnJWipmqYXLrDeXVAR3V3mWj/NXuGkH1/0Yx3crFkwC69lalOZlx0mZucNXOVSW1wh5llckGQqmF3kFdlm3x1a5l6DJ5rWplOfERyjmF6bVpes8PgbrCwc+hieZt6QDNpt4uNfFuwY0uJaXhrXb1UNWyOhplgTmOFi3mizrKPY7GpYVx/botyfG+gpHdflcFNnC7jTnY+clOXb5lqhnSRYTt8bZmc3aVIjxzR0ad+yI63eOVXnlKbnE2AbnFjRJuPek7/tqu9rlp50pJZlqeYbm6UUp9WtJuw036Oimaii9xNYHihVmFgoY3rbp4cMF37ho87fZuha39tetBJeLfDnpxt0bxOs5OvT1+YgIyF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dkRuSlcOEpBaVE6GUGFDhjiOcl5alv+vboJ0QFV/fpWObTtokohpYo5/qmxOomTDelSmaRtAaJKTaHZWYWVOmICMiVeVJHyNX7ApXKJerk5wc4JljHpulYFGsKS7x2RaanpuqJnLQHe3jyuugHOxrleDvnJgp1J7hYScn7V2W6FdljwBaW+BiZeHqaC0b6uSNVp10K+fYkydjZuCW1N1e4qTltRvvmqHe4NYfm+eOUYfk0R0fcRafU+LSZ2Zj4RuoXNQqY9nhXGAjLVPaFJwh3+GRKSHVZ5zf5OYcH2Pm2W2g1GEZZSEdoJhYIKFY66Ck2qkg6B+fJWFU4+Ahy10mG+RmD2ffFFnU4BvqpxZj4pwSlihuoCcc2FriGSUf1dbent3mZpyqnRwllFxkEyDbmq0haCN/4ppa5ZveXt2aJR+mbNmdnmJq16ms3iGun1sN6JsbjmA4mFzZschZ1lBNMYoUFLRfmB3cKdXgElZSumlok9/yXV5r459MYpFWHOoXaRyprepQ69UQXRs6Tl7qudVhY6BcEFQWXvslIafbIJKnTNTiqa7yFaAcpRaG09vMYc6iH+voAFltZ54atR+mJ8fVU5+hcB45YlZQvOcWa6Lz7B2d0RMsaPaQnOic3I1oauVdXc7ZIFKeHW+8aBoTFBmibJI2FyKLm5KcjOQOXFT3jC9SGGUXP+8vzY4us6EVO+TZXiVdWdzRG9Zu66XylxllKSWgWaEY4myxEiid6V4pIpsknSlXEaGdkSdlzGRbqttYpqEVyWLgSOdj7ZoW3RYP886v297SneGu5zNiFN2ibt/da5+kajpX34nfJdvfny8mZCCuY+zvHibgqlUW3WTmZGAxGmPUlyGYI2mkrPSATSHVWV9JrhtdJeeUWZpfJWNWVeCNWp5Q3lRc54/X4hyZ2AugQdgdqd1n4WDq4SSZbmds2R4poNlJTVve2KwoJhYbXeRUUmKfN5Tpa5KWntpjNOu73/PlEp/kjRiT7c9dYzNr863n5q+K4+KWbqRr5YWNX6ik8GQZKVaqSuMh4Mmarx6gYdQdT1rj9Ioeld6plmainl2lESAbUZIZwFDt5FCa3pOKEyxkJa1aHOMbYasYD7Mp62ZrnSzhK5pS6mqgG8qUYGUhGQsklRuqahwnqy6uKjqr8aio6djlt+4hsCuomuRdZZn1Xu19b5S3Jq0yllSdC5gj2RoQVS3S4OSfjWknk3PXWZhm4wnHGiCd1B1PIBkiWekZnKsRWSHuWxR3HZeYpl8WXqth7mJY22a9V0rPKhexG+xnaC9q8Qhtf9KkXB3ZH6TkXw/d4qSkW+Ti2trb397fH5VxU6LgEhnX4RUiHpianJfS8NuipONYohjj51/Y7yHkHaCUjtzdVSOpY0BeWmRkW5DamCJeZaLTY+FX4tXeXVtoFlabW51mKF5iY5mtGbFl3eChG6BbXV3fod4pnRWh1WBgHyAZYt8g4F8nIl0lyR3aWdIZ3BMMb13UkOLbrWDYnOqhmWxTDo+popXH4CjzG6BjbTIuXc0WH6KvYS+KTVVPHRki6Bob8N1qbeTemt8h6JwdW59ybE3iUuBxJFHkz2q/zFUglWTIXp8yIV1fkHlvHmmd0dxkX42p7uShYaFP5etcS+eg3mBWHxbUnC2JYOklV6NEvBmMYummIiFQ4GqkluvvXRgqZ2bTJxzaZxfl2wjpJRimkVQXIiPRKAURld3B7aNXrCExERVTZ+IhG6QXcHSd4OSaW4qdn3VbIsoprKzr3KNb6xo0l6BcGitbTlUw3Lc34CMpjpvISVhRo9CnyN6oHwBgFuPtoqng6qalqxaT2mQo7iEkoYy1WFbcHmQMLauvf99g0GYwJqJQHCZRIxUiR4xSMWP0Dl4XrCclZ47p6t+kky0ypSYrllat02WhpJpZzieV5eci0dMPEiFq4RiaFCEsiBwgK5tg3uGW0RWhV1rx4J0tG9oXRJb0pKrdzOmfXk1PXWmsne8cYiPZX1nb5ZsbbqPQ2xoQGt61NtcUVF7brD/Obxtl4+HsG7oW1jHdXnL7k1dcGlUUbgrxH9kiWe0XVE9kJ2NnERxrZ5ny2OZtOYCbINsSbeRaIZgj6NqzVN+Um+Lnzt1V5dfamCTfjrVrmo1hpJqhphgoaFsWmuTh1CKkIbAuJMjqqCHeI6FpmTJf0yPXCDDrSOau0CMk4VuXMNJfJKSV22x7G8tZCCPIHJOwOrIV0dfhZDJWL9nc214tp5R0llHg2OaxoiXKbuQ1gEogJd5iT5g1Go7V4wtgm9Mlb9KxZ+Hc2NUNXQtx1uFpMphlLR/cSKhiEzcOdZPdn5RfqN4kqSRp3aaL5u4dHVzd3h1d2CjJ201m4JOeUCtf3nFiHRcQWvErWSrh3Wva3uEjZt9eGr/c3SRPmmkfKCNjWeUe6BwhJJ2cFKGiIWFW25lcJSjqpdbak+AbVCHplxuimtbcJBrd4t3kXuJskRrd0pZlJJacoVml51qq32Fm3tpfI8povudInGpwd2mcmawtzakMnHKYFZHkoC1kplfLZ2USSDnQZCbfnx0f9kpfrZ9sMGTLHy1YwWgqntkfE4Yl79xl5uR5rblirYBSCheoGG60l1N5GWVd2jiuxR0FWigWHxDnGZm3/aiFTfgtMR4gi3yl12Qbon5QpycRk25RWNQqnHMg2yMhbDPlWBUlXo5c5Kjcb5Pj71aQvXLWGvJxI1PVU6Firl6hGOIumK5ynrqW5dLf8OPfmpSaT5/3Z5KiqrALLKYZY3RKqE5VyN4tmmRrrcjlw6gtICRPo5BxZ6Ns6qSgtBmCLptfa5ZejerznKkfGuRXCuLYmN4gWeU/5kYoZNldmXAfq2iaW+8f4xbqJ83j5llZIW9cYtslXFDa7EBi42Tk6mmoZWZzXNEdGeCkX+ndVVjqcycdKCkaz+4hompcURWaW6ZjH2LiJ9Dl4+Fm4J4tG9HuTmCf0iko2mXg3dXiap1nI+kin+NaNhCo4aCcJS5ooGc1l2rp25mOE9lXFZWYaN9e4+lWXu8cpNsb7tVr191UMXLWE9yqra+U6V/qg2wil4/zKVo0qKG2nVwp47LojaVdXpud2BoVymoh1NAvYYYc31XlVwBRWfqZG1JXI5mfGrLw41/ck5uk16HgFKFuKxhpJ5daJqqY4ddO1jEb3A/kL2ktnG7unuWs2jDq193u4xiYmpGS2HNojhmW1KWtiRunHESZMK6pJdecd5qsqudkrBkhZs/sopNz7SaOHCLPAOsqaTJKI6geGqRgg8vLWtWO5peYWp2sP97Bco/ZldoyNEqVZRpclifjNZrMToWUXWeOnLAL2qQOx11sWJJWkQ1VuJWiU1niIBet4tlWYaYYUEbgkhpSG+mhpugeL54ZIzDsyGKs16iUml5YhmIeWi2l2uE1baiQ5SRd8WAg3NGM7Wjj12tenWVtErQpLC3nIBm1GVfAnxtoayolW+hgnZduqbAXEx2n2SWnz2Jib2KTVuLrcmYvwF6jXpoeImNXGZnlI+qnEZphXMcdYZDkYqAdp2lYHZ6gYMunY6qsHWSulGwPJc9oS0abVCdi6Iwk3rOe00JJ7OBkUJYb2jYX4OGjj1n22B64YZcK2xXZGO7iJFrcIh5nVWZkDys54yIriSKAZCGUmOSSW6urJLFvV6Cm8CrmKZYMkyMjbOifo9dhYuoWqitk0JfJWiSQqFexsale4qphZ9g1GthckNjcpSQvF9vXY9pyQqermiGjqU9iQGlX8DHm3HIuHJJUIGitbOmLC52tQRBsftLnDHpmC+QsuJPfJWy3kNDNzS1c1SWTlAxf54nYYeBaVJ4K3RbOLVYXlCqlDJKQnXXTIGd+Hl6pZK9hb/virBMbmWdT2OFlblat4t4WmdWjlxTPmyElbRftshGWr+RM5FSs7JqC2Ocv6+eNX6bmNCYnoO5n5WVcVeafIuqxnloxrQvaYqvkiuOp2R5gJGeh0iSL2KbV9aZYdVls4Oz/3qdn6O7j4rOVnHDakeJq35bdfeMhFh+fKRPh11ORY6Z1XiRe5hoRWpYckbQcnCDZpKLgKKIZI5FZpJ1eYg+pYdPdVU3byVZ+pqflpA/bsl/t0o3nz26b60QncOdS4aCoOessoo3p6lWi0lsfk5uRWiTqK6veVRtbzTHiXhgTT6Ad1laZZP/bXGPYkKBSGabnZmFaGtGQUaEhoZ/SSuQXbZkjWFVd+KgyeZ1dTejg0NRla5erpLbcmBTu7xMuoBRjF3kxlflYqREkSZjkVe+4GuSoYhhZQGDqpBNg4W6qi+QcpE7e3ajV2Z1uLuxj6qQVrlMhcNhsaOIaIO9kJuCkV+LPbqToHKVNZA46kzCmk+Xt/B7apB0dlF5jHSCUGu8fKRQhcigkalSfKWFdG9yrWRja6PDlsWmkGh/enmySauLhHhfkVedZ7+j+4OHrXu5cU2Gja9SmnFvk3SRmm59e2e7t9C8toFtfaNZeoVyxKW6SaLPnHWEUmwhJ8Vve6R2Uc6ccU2mRHZ+nGZAYHhGvpkBb5zurUayQax3aTJblyp9mGuCMtGOXX9ZP1LG2OWea194qTm2oG1XkTyEe0xKsoqMRp1Vgf+LZrHAtHaLTWcZX4BEZZhUj5DFsmKiuVkhE6Zka9yDhY+or052v3yillsxr0k8em+UVpmCGZtNpXeTbTqyQoiqc2RQa086e0DhlnmyY65shT4afaFTZ3hqr3CPgaV0aKzGj4qgsYKMVoWasE65Ym1cYpaSxIDLobh5rqJdYWqaWpdjn19XZIx+h5u7raWgTFihkGeXRINsSGWf/0GMcbKNlIdynImEfKKBhnS4lnivj2+Ycnx+Q6JPtoF4YZVUm2OZmjt1e4F1gJJoZH5Xwq1ii1WNgIhltnd+q6dIVCeJWF5spHPAwJiym12mJMVCOKBrd4BzbJJ9Zo5trZRYYGeVkK6RoHiNgAGHl7iJfJV+olteOXp4fsipjI9soiSkrFoje8hho4qvP1efrHHATKRhZnuEd6KzqTtii2ChQJt1hGR0vIl6eH6idkxVmX1eTWeempxlGoJcf3lVu8ejrYuRiG9uhnRFeHrxqrqgrZF6/4RtmICBgpvLFbGqupNzp8RkmmFYq5NwGXKW1XuFr6RSZ3C6yIO8YseLkouJfH2cO22wq5+vj2/QMLiGkz+HboJLf5GIyIjGjoikgmN3NWaOhApOhHOesYuHtCZyf1x3Z02rVTVqhcSVvqqKY5diOVeodZUwnHl5O2KLmFC9fmAhXz6lV3J2zaVcdstSiU1moXFJaDqucv9IoGZhfGVne4OUXWJWnZyeQndqr2Wrd4OmYD2vfpFPWUpPo6hTiktRhnBwboAyxIsuXMqec3TKaau0iF5WYq1dcVmDjpfec55uWcdbfTSmzJxkiJVxYVmfjrlofIdiUHR5tsI9e7IudwGRmmpvj2bNflSHpV6Il37AW2F1dIaYYvZ8Z/+MctHGi7myjWB6TzFfgFOJdV9ybXtth5GijpdsXpavWViLU61vhVq1lvKOdqKxdaE/mXqVUqh/fI5lek515XlhgkxEUYWjBLNAJoC3ijGArYZsXmdWiX22RjBXnWCXscSdk/9YtbuxaVNdfnp3Jyf1s7x+RVyvh3PRZJ5lPJ6vkGC7lqlfiDY9ljytioS2Y7M6SnWGwWlUx5SDfLFdnLaofQFQjZtEcB+RY6tpV4pYayA0SKFJeaVroTuBuU/BZHlfVVXYhGxkaXMxlmqMM2ymNWKZp4JnvmXFkx1OwMJEg54tnLsxU1+kNFiLFFugn9UtSlctPstyoHZ8baNMb85/yFJWb5N2Mrh+8oasQXJIqmd4WWmiqUqmSnuDV0Nmw8NrxHmRkIlId0S5Mt64uZnnp1iGfWQswlZvw2d4Q44jsbxvUDezH16SWP/KkVBynZVWh5xTaFp7U1uEiHe7WYmUbVaoopq9s6x5YJKOtIqFUI6DdqKdXZePg3TQhKypUYiFf2jPX69fiWp4b21gdJaG2bdHiZWjeXect3q/2mlU2xBTjkp2sGxqTcmLiXZEAZ5pho1xblpzoKJ8snCYPYVeXm5/aYTspVqwaDRZSE5mmn+ljbNbZpimoVKCOJVZcYueLUJfVKFbY5+XVJxfWpiolbN5XqeBr5NYhXKUvJuxlouDiKWLpmNul3p/eoBgmp9qaJJzen2WPoN6fWSJoljNwKiLd36OvLN8lK6KXIihXp5+XXRRy82ljsByW3Cnlm+Wcoxyj2dXbpKJR/9mj29ZvH3mlsh8kLiIXEnkvcoSlQ2wkFGwqAZIgHa2JnM2tWWkZMWtk9pFkahPd1toT4R2TYaVqbCboq2YYK7Kx4GYnHXkNlZXmnR8PsdhgkVyUbuEnFyYcSSvVIN/S4QBqGRg0IO4soZkI7xvnaeKdoC1mKxvYHx8sTZPj2hbTT6NOFWcjFaC1HJzWKpiVW15fHaaKpaESnRmcat8T6PfsnF1fJuZvEpdQU1icF1wiqhUgHGCoRe3ppx9a156i1B1m1zPV3Fmi6O0qK2DdnaYfmxsZWmMbEKwhqTNekmFhMNwVpKUXqSFnmiJgcFzba+bpw9ef411bNcx/2uKV2/CWMdMe3hjuYZ2bJV+p5BNkrRcAWpFmWeucLx5gF5yZ51liXqsmmY7npF7sYlfcIWVw3djaJB3SHyKkauYd46YmXORnbacZ2yBpHXFuZpoT2NztHyArzBqhnihxXSqV6+ga5JebWIyUI6CeWiQakxhb3ZnZGSdi5KOToRJeXWUeHtYdJK1d7BM8keoeo55n7VnjTN9u3k1JVdyZmRhaoeIbzqkX2iSXbttlFmMMrx8Y1GcnZ4UAXyHX5nOKGGscUqIek+unyBSXFuMeTlYcrX2zIchS4Z7s2dTbkaKSnhfhnphqFqdlHF6bco7p458WH+OUcSbV0JUhpOGOpSBrNNliQmIjV9kYC3OkclorJV3cWOloWiKlqFgnJBnbmeCL8d+t9+fwaWYeqwukX+45Up7iDKZw31wbqYsk3tNq16yk5Tceo6pTVihbLKAr3ONlL+A24DHiHammpNjd3kBeaSmJqGRNKF3oF8pPoqkUI8fqZygqbXHUnVzWmdhdk+aQTuJqXdosYQuXo5YkI9+fIp9oW5+adaRnCWKfUqQeJaOZW53c7+ufahebrmGgYFre4iuZH6bm4JhcT2bdItwgXBDpKpUiqF7UXSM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P8lIlZLRwG5igJOwOWSDupClMWRso5aGk3qdkmmle7d0Xp5ztlOQmW2WdG/hkJCesE0dgbdXYJ6CZcaTLIWhYlx+jJxzP8tvXb6Kh57ijryeUa21a3Bxh279Y2iOd6OqVjlCivguWZaC01tXqbGAkOO4n6Zv/9NLNNdoZZaBaXiZmi1FrXiJfVqhJIaTjrI8RTSmVk+0jF+CaHsbcZ7RtzwhNJaiVZ1qhn6knqDAVZ/oZ5iQj0qEb3CN/62mqGR5b6yumJpLnLt8jYZzi7aqmayQc22tgnllp4qa5Gl1u3VrZGRraImybHqBtYCgaK+FeXSRtplPzHx9bHSAmLNSQ4mgdYZhlXdqaTlqo0q8r0qTUqSeUIZVfW9uX3h9UYxGeWiiV6F+aG57f61kVEebeG6bdGmta4SgWqGCZl9aUX63TpOUgqlwc4htg8JeUY9bYaeHdJ9/ljqZaldkZJxTlqOCg162WkS2AVOnjq1rlq6zRZ+TetVtt6ehcOBqRKd0QnCBdpAaNG1IfImwY6JOuYxtacllknZsyFytzLSUfYdzjdmZnIBKT0VGrG2FbJxMRJlCg6ozkrJdjzjNg7UvDlyVf29cnYR3qp9XX1XShYSOlEYWlkKXs57PBIGCcqR/iVCjkYKud7B1grOwanlPMt1xi5l0pDdAOLchnH51fndsbf9gGouSYLc9rHCGsdCMI4lPVC1apTiKh3Fdo1qAbU8IeZ0zgIRYnaLiSpV7kpOFhGu2k29mmpJri0dqYaq0vqJX1kydie2iWW4tjHuMvW7jmKHFSnTMmJSBsYuacYqpZqqKe79hXTScbV9VpZm3yKCU0UByel2xXK5JaMKUbjU69JdyQZyJg3OkjbpGj4G4uqV+pH5SVlmL9xugAa2qbWuBhkV5f1eAenV7iX5XfVNX0ciCMpB0JoF5rZSUU1V0q4bGnXdHrd+Pj/EwqHmGunVKpY+DoYSb4Yy2gGqkiz7rm49ojGhnQnFh8LiWqGaImndrc0Z/Sa/QiKQvyRLBWkRdeYk/eY5udGU4tG+XaIyZTXvjq35HRH15em1Vp0FzS0OPZTm+zrFiq3NxdKeN/7Fekn96tGNikYJvHodRhMutlnCOsZai0pKCkZxJsE+EboSLsK58ojyGkYd+m3qkt4GQl8FAh06SU22hVqasZtJOQlGMlMYjccGMp41bYHBvOKF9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hb1ctHCXX3SwGWF0lIH0h5M4kad8ZS10nJF0mrNCkqZ1dGeol1qQjGSqQ2FbiFHRSqs8R8p5dlBzemxomEGoZUu4yURfn5EI3GxLs11c4YxZiY2LYo2doFR6Q09CSL52flesX8ph46b3OVJPbMlacrNRFJeEWE2Id6OoI+q4YMZSOYKmTH2cHnTBfZ7LapnAcWKdWnV6KmxniovG08T/dJOBjZZHsnCSRmlvYTx0qXBHWX5zpD2jO56BgJRhZnuHfJZwrcdIdmFws2rDmaa3kWRggEN4iLdxjHdrlXdncJZ2Uou6poGJloyybGI2Zcmkw21wk2GUnYxEmlJiT4F+mlp6mn9njX1og5JxV6CfqnVQgTJun2kYq4IovF+Wi/98gJxzg22PrZB2pXlpKatld3bEo610ojNRhWDHepBOU8NseDOEWHVSWk9UmJNmiTVawH9skUJ5fF2ClsihXGuIOYmOx3o1S4qtiZKRlpRtgnmxc1hoYqRQhXdffn66RSCbgoCji4yBz3CAjnd9gICrnf9MR3ZxeGendXGlmVqYWEdUUk9dlWPBXEyrZSC4LIFVi5ifYXOVvJubrJKPoWtniItOe3mRYaB4ZVspM1/TW1mPlLupO32AobyGibx/r0ZpgXyhWpuaQPa9f1qLlDs2jV+GqYBofsDLuIuPnUT/S5JYfHqqZcKhhIQEP5NjiG9SVrmRpGihXlWkMks1dFvOa5eHNnJTgzx0a3/2ZruIbFnbfS1wRLqntBJe1MD9cnWRmIB6WNB/a3L/t0NbQsmgUb9/1kGM49xts5tr2GCZf8B7LWONfo6xkrBLY16jhDdvo1GRauu/g/5nWWyAS0U3w4TGaZxoQcRRH4p5eGqGKZXEmaAYrmlal2xgXXMpZsKqb5KLPa9+poqmgTaQesjCVXWmjH4upF2Sd2iq/5+SIorPpaK3vm58nb6JTmiZUaxeiZySnRWMaWtUYLK/MFU3e62NaY6jVrjOiVt+gpqAUaKsdmNelsOnkpihgWqWcnl/0aZziFfPY5Fx5bkvkk1oc36GeIk1yJeBtTc6Fnt/ZkyTs3ljoqFONE4uuZJjbYedR8hEZ4mbS0upj0Gpc8A1Qa1L5dxtU0+7Ophj7ccDmonyRHaDgmdTnUxVe6s3Goebs8mof+DjhrdccGNcjTxI0LpvZmiYcVdFfXjGVO+yenieeSb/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lpVyljBmYFhjSoJ7i5xQeUpdaGZ4Y2yEk39+ZFOZrsibf5N/cJmqOn0LinFOSZCVhc1Xm+FntaNyglRcTDn/Y1+3jWB6WsxJY9G1jH8jcqO1qCrToZeieWmklXf4QgN+KZBRbUGGcVJAcTGOiXWQkS16V0JrXmaadtqIZolefbKCjIeBzqQxfG+SXqCNK4mOdJtuj4Jgdc9Id4hzf6GToouWmXBshbePd3WXj4VfpIJ+kbJ0mH6Fl4aXhZpsm4eEVps5TFhxol9ohG6rcnKCgoh4Y4pcaZZyYnhNuIeXgUaYgHCRjI1vkmtkj2CUpWeFgYlcec6oo5NYj4Fjk3x9VU61hDZGfMCJY2gBZHWdnX5nVGt02nVyyWRcZyx6c3BZSWNRt1RtXJyghJyxZqCzkFnJOcayaXGae4ujnmVztxJ3XV2auIuDqE6bqrpjZrFugEV8koBQYFqs0lFCqLiMOMZMTX6beKKsXrFMv6iwwoGQX1hqVnq3wZ2VlJF5o6yCUWdkeFqHZY91bgF9jreXU4KCcpaSZptkh8R0aYDFbx67eXWLdHhvKmRihUmQtejZm6aNqJhfaEO60Jy3cqZWdndgVIB40nKUQIB4WaCFkaeYTWvOpG9kTZyKm2dSNIA3UYemiWFURUtsXF2Ce2Zqpj/AUmYBpJ1QdoRkbMl3b3J1Mqp0jV+kiGEpyYvBZF6FqZBjM8xjoJWJJpFWh+U5XZzBlEnGTzMobIh4sENs7kSgJ2IEjsLUp5edj1Opn8K1AUX/wm0uexiKaW00uZ/pn5ypoWVReKjqdLpRhdoyhpdtimijg2BOZ0OFVnHHOEZjf3qTe6N+ZbSWgCm/U0bCZnoffmZpaJlYg5DriWKKZVxOkGB+yZrMi3icTcOUsHLEe6OdSX56abKbmne7eGeGVHmfi5ROZoErcu1pdGWZz6upfV2LlVV4q8Fe/3Z9u32Uk2a4lmgqllJ9gn+ti6nLT699s6aNxrN0fDiNfKivmjWGtkmZd1NylmyXU5iAVVRGwYp4YEp1jZ+jgJpmcKBjLoCHVXhucoX/Zbd5VItVl7CegnhMuK2kXPWg2mRfQLmYk4xYdIKwgzqcZmVc0I++Z3A7hGRXb86zizaBcHNle0ewZKCthXulxSVcZc5kwbqJlJqHgLxywnRguEhRr4uCXKMobXY8k0GadXWqfZlYiMqAtKGMhFAxXJlK0qGlXE6UW0RucXiqbFmjNaN0cJGdiBvmUpeUpz86AWmjepnvc0I+n4CChm9Xd4w8CCWwVn9GgIRPyp2/p3gsmkNEN1ycezyght+uv6mFpNcOeYJTjhkmdqMarnQnfHDAzsZ5yYat0KyiXng3a1qgsNo8rlm3f3lilkNoSzw41WDmg7KTlS5ISPSviHJqkUGoWKY+hqafZ0erbIV/v2ZaOoCLobNTVnFZqKaGa1SZpdTcAWKPpVCFY4GKcaoqyG+BXcervZ0+gY9yqnMmjHmTnGZxnYJZtF+0mC6pjqZSmpCAlZaEu0Vah1CBaIyKUoWAtbPHXaVYtJhOzoF5YmdwMZJeiyx4CI4xfX4qpJsnWXVzPd17nHlB12nAP5Y+cZbLWrzRNY5AnYcviJiskVJvm1Nztno5DC+NStCksSgnYMqvdO1ReHNH1o2XtpR/YMGIiYW4ULbDAY2Tf4N4TYJrbUFSTXVWTGueIi9EW4lXeV+Sj5FbiDyACFcUX4hedDWxMqJ0opBIsRKgs3nBi92ZcqKelWibhkOvUX1mf6ZTyT+CeUiw/75MizO0o1WHp1GdxqSvVHBicz+OfkJUiJGdqHyWlVxewnZRb8/Cim2WQo5huIZYeHFNQcq1WoCYXmmrYmyVXp6Uc4CGSmOmQpiTZ1KhSnOPV3prKkmNTo9eXzx6qOidoGuAmYONuNqTiXhwQH0YUHIvlkO3wNS+fjW2pV9aolafkZdRtHOYe5ZMR3NUkdWKaO6Gjjaan4NihoZJgYB4OleKhlC+kXXCrIe0td13mnpsak1+yUOOWo5Ql3tdnXSZYGaMnVr/hm2LTDllX8Z2w5dSm5vSdlmbdHBsVGpthFtUiWOYm7l1o5xac3nGP1lyg2CpbplrS+5QoTV1amb/rRZSMkSvwT7bmrtje7N4aaC7jn6Mcpl1doGcr3Zjp2a8aFNMJ6bn2oiojSHerVERezJd1VqRXXJ3mZ6I1V2JetSHH5h5IUQmfTR8e7OCX2OMipNrgZfJmmwq0mN/oZaejWbBbop8W0PrQpSQNJGlYXBAr0WMeXSQWmWIYUZ/waJ8QoOQpWd0hqFle3DKMoFnQZFwK52JhokWRVtecl6Pj2R7VbyiqcTdfmyHsYeSdrb/zUxmhySft4uDeJFAeWWQf5KhVr1fv5VyHmtiel+Lb2eYbHeeJIzSf0y5e4qBip+RsG+BSKiecpWuw6R5c6eSnlCVeXBhsWZ2iXJjeGZeYnilmrKEiH9znF2vjaykm4KTpn6kXHV5qXJhbm2UcXKLjoigr3Z8h4c8eHeog7iie4VbZndbeoeBd4t2b4GwVn1te5rRhUx/bqNoWXFoAV2JyGelhJaFY6JfmVuOgVd5Z2+AnpKigIkJW4tObiopYq5XYmZccogNW4pNQXFXVm5EuKPsxp2dVbOL/5NzIGiKc4+Xxa9/gntZdpGCkIOhvJRMZ8egZKCjioJZxaWpd09hcStylpVjYVOAp3G8upFcS4KtaIl/fXt9sm0qYTNqbUNtkJV3eqeaQMSUT5uBvDPOtVudbWnKOLlLjLXLnWlYXZqGgh+Loll9qY+Ec5+GlG/Mg4lkTVAnp14pZHyGOWGFdJlVhmt5LeSZn46djz+JkbzDxbqJ6p7QSHU/b42SVJaKd4OQfMicfUWEj1yWWG9cXUKMm46caoSMU6d1dmvQhUczeZqjGJV9Q/98kWpue4+VXl1iiXuWpZ6JaXpEupewLyKlga6MRY3PUaSeyWmSYVmvjsqwu9mXdrNWVY9NGISpVY7ds1TFbU96/HSNHoh9T1uEUJmKidp2jR+CbqBTStc4qCBeeoqfiyFReYJyiFYuq/+w1U8zZHpxbJikaF+DiZtUXSqXobhPPFFvh5yoecqEp6VeYXKap6AraKOwSnuTKZh4aWyGa7NPjFOVwmxpgIH80V92k4C1i1WdZpVr4XmZY4aUbqGkrARPgY2DWV9rarqaVI+Rg6+ncWa7jXq3XZHDK7ZZeBhvkG5ys1FJgHJxk3upq410vXp8k2+ndIN5q4vbU4ajNVbkt1C8/7Z0Z2uQx2NRaFlGsciiezO3hGdWaiOzjct4hC+1vLiFfGqrW6Q2YMV6NjmpaIOJh5XUMl9jaaR4XM8QV6qyO4Bnuc9ilYWxiqpDlb5fAWwqUj/UVHRDrbBglctpnm2Lb2lYlnOEfXlVSXDUinCRy/ybeoWpb6WnbYm+aKDMXbtveViQS8O+eE+GPrKUi5mwTnXDh8dtY52whW6lcYK0U6tlPFV6d42xYrgvZpOFbLdpn3OKmGtza3yPpWGngYi1cP+Kp8qVsXukmVs/wielXq+GTW2Cd720lpdSriSHp2SEcodiobCMYZBucVWMcy2lebZ2LnBVlLuGdm+RgXdcXpWdpqCMZZCEa4d4d45VcmaGyX6Ns1Kbn121hk2TkZSUooSSflOFgpWauI+feq6PlZx8kZq6VKSCnseLeYCtgESIVKKgXXFwYaKEeVWfhoKAQqh5Smysp5Z1AVdTkFOMkefQo4Vv019S3X6mtGaEhKE5WkutemXKVG2HqGajm4ejp2hnx4iQq3eAUay+L6FQozOij2Cv3aatNL1kjrKXeY12Y6d5GXiJyGKNO4mbvyr/13L8fJXgKMlkYjiwfK6+mmllkXGFWnfKg8K6n0TnqlofhHpeZHedjB5eUmR3diWzTc56md7JlZNNuzxtlVt7Po5SsCKpcV2SdXL6hTWCllA/Q8mGSU6rXpmnn6Rxcm+j0p59s4NQkJB7ooqdsMFiXHFSVoSZbXV9eX3PgZ1iX2ooeJSboJR7mXQdgE6DUspci3VrsVd+dp6Kvrxjfqi9nb+ZnGmGSxyiWH2P/5dkXZt/z5Fspx6Giz6XWl5iSXmAe9AWzpawuWR+MJOKaKVrfuKFnnBupId2kW2+dbqYi5j/eVxZlpSCtoQwdqiRcIDsfGvPiLour2yQ6MmUaW7cqHHAalGLqa2cr8fVqW1fqTMZbqqEc67J2pGKrIVeUIlDa4RPZJGTQmtR8UuSXNicXpadUjrKY0GxikyMJr1sRljMMD1oZ1DWY4qtoFWUZVtzC6R6ZF57ULx4n4FolWV9bJ3oj42nUXyutpB3g2qdcMV5YXuOoZVRbGZuepZ7k5Bv4XCXbJxpk32QtrZ7coVwflein1t9cmyAcYyvupJ+g2eFlPaFXjrxfU2oZZiPdciHanKBZU94e3FulGLRbZTHpmV9VVpZ/5lPZJODe6qtVIN0i6hijFFrbm48LnhPZkKoooWqvXGRyZ1le7imab9ssalth39uP78/iTZinXyWUo5ndrl+U39zfKTBbmB1qjuqPk+WYKJweDR3WDF2rjtlq3+nYHOsX5bNRLnExUezzcFWQX9NgbtjpYNJZYu2jVZQS7F/jaOojI1vAWxGe+qGeZljcH0d3FtdeX+UOrsCl5aPd5ldqo1YjqrIZqmao4Tajb5kn4CkgUl/cHKnuYqTR6yMha2NXITAeaSKczovbFXMbpdYxW1vSLJHqWleap91hFY+VHKE45tFx8QvzFY7WH/DZaeOant/bZ8ngJdzi83IkY19m0WQfJ2slb7GcmR03p+aZCo/AdTnD2nik4ZLW5irD6afSH9zhTuRkn5iTcQvyGiuY21CvkdLZpxAjpFYAYOIelWWpZCQ3mmLgCtvZZVMrmhpcI1uVi99S7lgiNcye5KMjkhCcZela9CkmWN7jZiNVGOCYaxQY1Q1T2JzJ85udZ1afV5/SnFufcGgllPTk2CThVGrQ1XUro6bW2B9fi6ZzUtuv6NkmkuBs5R6gICBdHDad8aFoVAUTXJyY3V3o2+3g4tLp3KemYqwMJCczD51ppii1YdsXYqKJpOZrCKCe4mUerZWrGlO2YypgLdEbbnsZ2mWe5f/4KuAcUOtmztTfH8qPdJ5R0VFOq1sgIu3cXGFtFuKQ21vZoFngLGzZIh1tkxXnnijc8uOr5d6kHSdlb1laZlbbKd8m4Jzvqt/UIRNvaGvlRxyi2R6aHpTOP2UuZBUkXSHbpWSfpRylbtqu61VlpM/kFj/gn6cU4p7ZE+ngVd+fpujs5VjTaimZVaglYNsk2zKpYZ2hK+NpnWCVqQ233iAnn3Rb2o0f1wsmLaDj8+TQRqLymzHoWRyRDaVX3mXrLWemXmIc7MstmhcosJjflSGfbF1TY2yjIVI+Xxxj4G3QFWWXJzddxY2z6y8sXSjfU02yLxFcYwba9aujIO1RqOJwkWJkeJ3upakoXSXT2n/ncSHa1ehaaCphn6FinGGSFSVXmC+sJKA/6NXulpRl4hzgXyAZolsWaiHq7GpipWoerAyjHduVD1y4GNBPe9TOozKrGOPfI+HTYDYl71njeWgeI29pGZ1dnBMm2pciGmNXrhkhmduSouQixzZfCtZi552dTR+nqV+n6Nnf5/LeHF+lltvoats1zdfb5OrTdpp4nSdX9Ogcplif3yAkHpAhHtyXn2Je4hukUxwW3GJfI55eWSEgWFhTlSXpUahdYh7Sm+gmMRsnmSKz57IaKF5pEhwQ5CJg3dNfajtdUmGbnLXeLUBYWWLb25XrdSHcahicmZijnuHkWFfoLluwF9eXHtWT3V3taxrpomQW2eD1G2sh6cti0iZicDhd5+B2YaG1HVVAZKxLKaXVfU5gVtvsbN/c4NTLJOGNI2evjSLgD6MdUWbfHi2g2/OUWt1Wa/ifbXDlUyKoIOA3WencHEjhcWgdJtjl2VbltcgrqJ+VbKvip+qh2eSZnOpcZNWi4VQobXJw8eMRphIrmR9nMOfm81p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dHGtY8EziFpylk6UTrQbOp5sRKAoWjyyXnm3jt88p5AzdHeGck6gWZaatrqBsaBZ0x+DZP9yYu2sKcdwd4yWNlUoqG1abWtcghlubHaPw4FBf9FoRntJqJCihXWzW4qXdHhpvInyv5NXzJyFaLRKsJi5hnJYx79SnGRzeKOSumN0sW2oNlaPkWVZWo53k8lramyZtoRzUF+Troe2gJ2jYv+KdldhZ6JKl4Kf8XKpnTvMhXhnlTKrUrNhO2yRmVRik8RxlJx5paOBPoKbRZxygXV0b3zJK1+CaolrdIaBQ3C4vkiYpYWaTo3LjJl8bqG0wIROX7JjeOxAvDVocUZpfQGKlImDLUdvZ165e1dof6CulGv4WnIkmIvVf5SaWGaihW46i3eLd26OW2hHm1S5ZWhwTbFwm5Fpd183ZnwedICAbn9XU4OWoJn2rdJtsW+hWUyjp4SndlSPRHE6ZoXTUlmAM11ZaIKghmbC44tzoVG9dWF4iZ0+Q3F8f6ukU5yReEdjTlkrcH+cnHqtUapVmGB/VH9rlWdioJX/iIuFOI9poSSRVnRQzmyWbXp2t3aHfIh1t+t9nW1sb4VYV2+mnV6en3qvZWM2VDtlwot0iouHYXNNoU6jG599dnhwf6jGYV/HUEhpTkiKoTd8knMOfaG7n2t4bqRybWaKqq2yaUmVQDlY0Xh4hYSJZIiXRW4uqpKXbn9EcNXmcl1rTq9sa2Ffq1uVjaV/iX2HiH5KZX5kgSZ5Z3uCraBvmLQj/65lw6hftCJwoF5jlHZrh2V9b6XFXHO6wYs9llyWTmZNbJCx49WEOqXKxpTbs6Z3xVGFdYKzjKmiy3l8odNNjplQd317YpiGe5qfX2yLxo+mfKJwf0WFcWQBkWyma5hxbT96lIahSIO5X6d5a3NkrY1Lk7U5k6iDhBdtcDx9X3eHUoZVqc6namyYu9+MhlliTodsbVB/PFFNaWKeX25omGVvbZmEdFtuVnA9bZJ4wlRnZmSlZHO2cmNTnJhEfXCLZZHbkDFnj252lINjpI44boiBdE+fPY5kpl+DbEx6RWGTZKNwdn12VHZ6mZ4BgpZRQaOdz4yJc16gmW2mgmWxjJzJmsSVkHVqUXRJn6WAjHFbkL3Cin2es7dpQKOMZrdYleWAflySe1qMpIF6RZY4eVU6Yny1doptfpqpoZNf08CNjzxolqeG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kpaqXqD/Oq+OV31VRrd8krpaZ6ZehZ+T31JNM6GpbZ+orymwiXqwrJtmU2a6iJmjXEMgQY/YoFdAlVCXubqLm79hpo3O3TSxS9ONUS9YcsVdn0xBjYesmgF8aWIvYXiTeJ1NipU2k0Q/oWYhjY6AiXWQo0ZmnsFlTnCEfza+lE5vgY1d5nWDaJ+UtIlXdkGFZj7HbnQ6l1Sep8ZXobC0gpFsbohnzm2FU5qJX1WOx1miZjO6eGfJOyxqoHq7XI/QsZK+sLG2iqaKlXSMfPaCGDe2jlxve18xt4mkhsRPuT+bh3lDdmReoMKFYIa5dXuvSlF+b3F5XC6Mxiqgm0eNenymWLhqZHLJw1NQob08kGzUcjmPRnmIpq+oXwFdRpJ7WU7+ZzmJmauat5RZj42iZ1FPhcd7oVnQdEERd5WQVbB/sEa7pbh1dJVKt4DKUq9RTfRxK3qXeFVdXpdqjXyPcYBse1iNYniCxW6ZgBzDRa5ThI5Pp0paLVyBz/asha6TW5h3LaR6k8h9o+NtapK4Nq2fTorAyHtXbSd6k9GEYlQBdWRDd8AzS1lwZ3d00H9jlU+HW4iZa18qwp+jg8tPv4aZmlKmHLGJvnRdxTVrkYNOm3+8m3gziKCUamt2nV10qpGlbVJ3e3aqCDZkj2lQn1iqQE25f46RcqiwsXwUynuWcURxasJsYpKQc2W8jMZDbpa8oKGNb012cqOgimplclNRuV5xXHWC/1ZcV5QxQ32NdlhnbZun0R2veZSJq3OtwoRcXK+Li5RAY4uxpZqhj5hab6uViJJMkmNibVf/tUPGbJlyk31+YKN4irq2gG93nnNTX4+jo35udKqekneyk3R1kXV7lm1jrWyJlYuidnqDkmeemImNbn8xhnCZhmyOn0GUkYiLvp/GsYSGcGR9VmmZfWKYtmZiKzSjsJtaqayGY4RYdFxYdH57opSHoZhfwXBRQo6XmUxEZk6Ji5fKisKxeHdBgUp3pbRuf4dfhaqff2BvfTmMam6UhYeyhgGAoURRo2F7w0u0jZSAjc+7hWR8Xn+JYVthmSyNuVjCilORWZi8Zay8VZKimMlxZ2eemXuHi49STZe6pqCQW2rRlpVcb36wd0mCla17qHWMd2g0dWR2kWtQn1NTfrOkkqCARqpodqyBrZ+NIqxyoJ2jaXRFgC10gViSM2JvuYuZsIjGhH1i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NIZRVaHOsZh/UIW4wrBbTWUGYoN51WbBMaI+UzGnZJxZx5h/gYC2AW1sp6SZJ29tPUhGd4KBpnl3iGCJWIdUQ3tznGszRYy0cJR+TkufRoW4oj2mjMdXyHvbwVuSyUO4ZkixWpdXnX9jXH19kU5uaU1pV6T/UqhsgKtvjnjWjop0Ynewt4eRZ1qILFFvPW1rdgpOZpFiO02sZyq1i2TCUld5faRrsLqmeIlxQ6xwfCKjmllSeq3Va6vVw2t7fo6CeJZ+gSt7pYiDmYjJhIpGibKraXOWbYyMmrKBdH5QlmGUSYZ+spzXYsqapqWEUIOzdEvDm0aKanp4aKLWiUe1m0ODaV+CXrx0cGY9Y1mSO45lAYSkV9ijkidzh4JwpaPISnKqwZyHSnbgozVczGE1fWqCfnfVl6Sdokm7foeOeUK4m3KMAWGAYZbqjkesb5LYUXZKY7tbXrFleZBKNaZtWC2B5mhq0KCnSmyJU79rbKC8z3B4i5Ktu5VWiYJsf+/OLDudgrOdJG6gnr+AjiY0jl0ijIdbeUdOK6ZGfal73ksqaWFshWBa3XxagW+JcY1uNedmIN9znpWTqqCmbYNdL884WUM7UKzMdGZsf2aXo96QPzhrsJJRh1yye3OAkW95hYKXfp97S1Rux5RVsSSgnYBbOpF0VDlnkxt4MYX/b4FulUh4bYyRXpCIcsNwcptQh75uTEXDpYtwmqCTmH9eoJVSMMKCup+RnGd2RXibjGJqTWOycGJtW3FinPqJZHknaIdZa7peobHXe9JvUHyRSWlxkL2CU36BtdWWnnU8V4CLHJuMlpJak2e8eP9vXHZiho2qiYt6fX1opqCHk7eNYphHamyMZ5DGk6w3n093SmJdeV56h2t+a09FZH6Zm02qI4N4iNeSh2xqy5RzetxokeORXme6hNl7srvQk6NoaoRtl66rqIVxnnOnLJhWqklBBsWvb2WjYLrBZo2SZ3qfhIZPgql7fGt2qHJJaqlJl8SBLx73d5aBh4Wig3eIfKLuTlp4Roh0rJesV2yDUsCQglNwbVehRW5yWIYzd350NXqvh4iLh52PVFd+lumLY5posnuAYP94f1+Gb5rBmIdjT59ze5qtfHT6hNBgdZCLZzxcaZp+0LGbYuKg0sZkVYNjnNnjloJ7J62Bq7lurCBYu4VtVXWtU5GhAzbYMFnhe5CImX+kpYaYksZtMFh2r2CRrHOsgGy0a5UrpEyZeL04g1hXdo07d0rAHVDZrbYThJvWt3//mLOVVLTGZqxado5ZSop8i4xUmop7gFt8RsogRlqasl6YjtSyhnqmeY9+cXWJYaCH2nJDfZqUW51NJQGqgFg9cXNMiJ5vqLCGb6qemXSBKGSJWW2llEF6hp84M2F8mLJqeoywXkyGs2xpY4aYZ36BfJ2iqFhkR3m4rYlfcImMe5as2uZgoIoHcKSiX3qztFOFuEmcr67MrpxiozKfTd5hppe3mnk/npJ5lja0ll1ibztkuE18hFmls8JkJjdlQXVdVKKH9XRpoylIiYOKXUKWNbhxGrOmw2ed1YBXPTrrSoyghZ+aSXEJf4vPna5QT8G0krJ6yVhk57rvsEp6hL06y4C/ugGnbYf/bHawY7ZFnXGBknDEgJF7vGV3jHhAuFeFIWaecJKAqJ3miKZ6UhF/qNBDhbV6h2qmWkBfMmNYZKhulcF54pK4corLrmdwcnFajIGDapeRnMSIkGdlo4xDED0/g09oPyJnf6d6Z6DHurDIm5VLiEKMxF5xW69k7VRxqp2t2baGnzeKYYOBOZduxIJ+2NSQykyYhFRIRGGGpneNMaJsn3uajXaIrYbMZpNW1KB20yllXYSVbFc9ro8+baJEio2DpMIuf3DIF46iAWGBRjJ0teKuvaZ0c5JRzn0vOeGIUBjxl2unizV1rRaIxItvon9RgV1MV/1xXIn0O06/w5Jav56h0bpRuzCAYbRUsqF6wKLbcI9okDOMeKShaXeLkb6NwVlcRlaNfYGNj2Z6fpg+comPfzdwRBmRcaWkbXpslJ+ZhTWHdcZ0mAyJSIHJcYCowKu6hlpWd2axZWqHXlqaiZU3la6akXGdWpNExJx5l492ltyIsYdxTIuIbaD/tJWSso3lwG+GvpiYNox+lKTIwti1r2+8X4CBY2/DWzaMc3ptqnyGaIligJqtmZKoUMh9fJlRkHZ4VX5LV5t0GDN2gXS8UoCsyklydZE3kIxqjat8akbFmIheYpGcc7hzZ5ZDpWqWyYmhVzatdLq2uXh9VNKX/zRpjHBzomJcom/NRvtv/72we0Bso9kKv1vfspBwtXx7n9p4LqhU7A3dblqr94mkIYE5XYE3rZXnPpcJ5KBktfcubwEX8jkkUS1b66Zotaq1rdW5VV5+JIyZfCT4dnjUunBVkUFX6VOGe3SVkEEcXmCltGm7kqXdiHmDgWJHete+iGltQkalnIp6ydKfmZYiamQ9k5OCop42KVR8fYJ3vGhXaGPvRlqkzzGUvr+gupRKq6nY/ChmKkOqRSAzOYE0SKogmUaXlm1VjHy6ZlWNHFCGUV+Ms4pNmf9TdiqOno5ZcERjyIFNbidsp3rCSOUBJq6Tq+GMfovOPXepS+VMedFjQtacSHhji86Va4zCeFj/QUqdgqgxP2V0Vlx4bLM9iFNKOO+wWlFtVZWWpWVTtKP+iIRZgWiBcomSXmZudV2OinVefYx2ZZB9lHWLZ2VhNJpws9duhmFzmb0eXovaYX5ZNKmnZEqRfFhoiHwjq3OKzbyvrTYrj1x3WY24a6uCfFOArKN3nHy/XI2zZ6aiWZOOkYQymLJIk4iqlVxnoCNyfGVufY+NfpCUt7eaiiyDl4HgnP+vwMKWPpFvhaqpHHYjXhymrXZno1VkjaqXe69nbFNhf2h/Y5tzPWt7m3aUvqhFb3CbTZw3KWWKwCqVqUJyp2uXd5G3nYzloJJAlYfOeSo/EyyZVXC+l4RuuapMuZdphcRteEdokcN/jUR2pJvGgV/DilRsyniJYUq3YLV+pjyUosdvcLdda4tmmb1p/65qjLmPyHmVclxSfemUiUV8jWGHgIBGbIXm1JykhEGplJqpcJKqr2ph45OndaRcSaeshNpQjYNAspedubmWRYGPkGh6n4Fv+YKSTULQakuXcWvMeYWBYEqKk47Ot7t4gKdXRWNtPrt8ZIK8Z5Z5oaN8PYx1qlVtaUFZSItdnJujZXgkJ5uvj3xuhWejT1qCIOXFjYdnjBKBoOF1Sqmlb82inZSFeo+MrKylG5WlsZtfYLFaNmGUeyvhj0k6wEyyf8B6CwFfLJBafqJtWWaKe7CAiJJ6kqZHmFFlzY2ekXScX3OJpHWYaq6DgVycd2NsNH+JjY9lmXt6nppoMVBob4W8nbSRtomGhYGNmf+aYm5/iW+RaHaihYBVpoFRV2ygpHSJs65zU4KijHl+yGOUZmesqG/Ad0SXhGJ4dKJ0lHarcoSRVJmHkFfDc3CPraVNfqCBjUaGf2Zdmp9zom/Yj7K6j1VRSboUsaqPamN2nbl+iEtQ97FciYitdrWdnswBX6+RgaKUlGBrZIV7nK2YeyZ3hq6GkmZtiX9RQnd/e3uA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ZnzbkYhdiZBOWMOJS+w7WdeKfpg6dG2JrUZ5fk1qepmeUVZIx854OnRNS3ZzOapNoYeQfR1wVoXAk46ElWpynVJnU36WPm9Vc0tLM1eGjIY4t4VolpKvZ36vtIF4o7hwvHZQdXV1kcxvlpOQdXxitYVKN8t2TwGjejVobLpkmmeyuoK0XV9e1Y+XoHNYMXWQkINCf6HCeau2m3p7Yq9pd3VIz7aRlIeVXWJvcxPVBhkOWE1ncFhaAbaWOoVwfHNwcFzNdGhgoI6UpHHJWHJNcpudc2xxVoxPmYqmLHGYyoae5K2EtTF4rFyIZaodg4l+q4K6WeO03bSSI2uCXVDIQVUkmFlabo6CztRzO6nrS90qkWJ8VVeseCdCsYKqbLeiUkuukmiMdnS9nXpsomMwiY53e2ynSZ08kqfPfKKUil3XfKyPlo+yf35PbH1wftNpRTtufGqMYKmhe5uBejgeYTReinKTVopWaBR6o89oMIIs6GlNdad5gNTpXWr/mnSXK4lqT3CkqZ3IBVuqnGtnh4KTe5OVhXtoXa20fHKUaYKIgnp8dJJ6e/93n8Jxvi6Iq6ZpxbyLdZV+b3Ght1TGN21Ue7l2ds5knj2OFKZ/x7hrqzzQgbB4tmKjR1p6Wcl4zbVjg9F/a5CpW1+eQpFrohyCk1iowYfCXzOQKJVez1VmaZdPq3BOTY2TjKBfvRW3P1WzoIqndITwgoBiRyNUiFdVT5psf6m8mtVkhJtkdX1iaYOQv9qaXZbHUIJzJnxYqaallXVYsI5kq05y0Y+zXHJyfmd4em3uov/DiGeWZJtdjZB4b3irOpTCj8atqDtqkrDCq3BUq12Sb4RQi1OJkmKKn1dalXJdlZx7bq5jo55UkkyAZ7OFY2GffYXCjodxSHJRe619SNbsi1lykGlmXKZdFm8zgD9gZLkiuL5KYiHTXrqdlKOpbJF6/2OgYqy1oqd8mURsUXGiLlFclUCQSOhyn6ahZW4+rbuieJ/OIZF2rX+TSKFhnXoyW6hFrnhzbl1cs2tulWCdUNnIqrOSBp6Ftk95d3KZmmCLboeZwLBXZQhdHpyR+KxucHBMbKNUYGG2b8aRwU5dq4p4yJXEsp7Co8C6qnuaTa+ffbBEt6+YUDpqgb96lWzvgnsgv2R3SqRaaJZFr5RkTq6ZROOZcLSKTHlmVZDJAYFUOrpoW5FHYn7LuKJMRLCFmNBBeplNgKfOfcRdk168dV93YChlmHp1aWyHcItwZ21eio2TSXO8w5NFf1TAb1prY5Bya0RWeFN4k4+EkoK2x6CEl1SVpJd8WHqJAad6lFVrcnp/d6bQlGKBTHWHNGtUUKeFdGJjgaG1bDuLla2NPqc4VYpegkmcpo9bbYaRlWOYY1u/U6ZyZJh9TnZVZ2pvnos9j6hTm5aYmqOCsaKRZH4Lq4COmpC1ZJdSo52hZaOtoXaMUHGYplEpeHqKX3GkcaOxtklOpoVIXUlcolS8hYe8e3RfhHmIwgF7frizeld5iZ6PlXye061UUXu1d2qdqUqcv4yeM0edBLzKg3ZsiJhPoIaFjMY/pbdUfEyBwV2ESrSTxlqA]==],
    b = [==[j/kvnif0lvo154ZypMmxxa4af3mHo4fznz3ZrfiAmGzhyFhniloMlRzrrBm1n+gRpbusq/Wd3MkugI4JebpNl2pLmq08nm9AjMzzuMpKqko9w0q5//n2n/wNbYjTln5Hctg6qk4prLhStklptdlM/ohjnauddckRlniampdbzKgSl/qxl9hauIuisAmpmFmsjLiQkv4gYdxcjlqnlpfgpodZoVhwkwopxavwmX4qtSrB5b1gqLo/nM9+vylYq05PgjfycEgWeDf6cxfxfMdwc3fadocfjqXWWMblcTdOdWaEaGhGfjfejdTXfocCc+enb9bmXgfkXgcakyYTf2dlcPfHnmdIdDhzancrexfTfpdWa6gsfJdVapcelgepYYaThSbjb5YibwbsZmdIftawXvbAfbaCbCfVfDdkdxcic1dGdvb8YuZycnbpfGbydOc4grgNfggJfjZ9edcXZMg8aGgCd9gTehgOcOXMc5aOa+anbIXadaYTZJc+fAc1fmYNeOd8dNcgf+gDafhPe/fVl9lNhKhJg7e6gTeyg1b/dfeHk9fYh1dzeNc0dphufLhwfdfEbjeLdciId4ejcKkaeEeofdfrlKhUfNeSj8dOfakKkiiCcJiuhdc7fKizfHaCiyhkg1iZdxc/ehfmhXfejTiNipeQfwfhhMb8ffdkb5ctjfhCf/ffkKgTjhcYgteqiFdfgtnFjNeBhhaqiKfobcbnemenhAgyd+iFe1dXfZkneCjgebb3kOd6eBeqdgghj2l1hxcMfnfjogtNbRKp//a02QpHJqbBY+P7bDSbRqdtVAQUneYIPXSFMnYCZQJREULViEqHvIhvYbsMRblEZzrZhownjphqhysJk0XSZLLXhDV0PCsV6dH1f7]==] },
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
