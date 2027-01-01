-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the dramatic persona (llm/personas/dramatic.lua).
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
-- Dramatic Nova: Nova, overacting.
local W = {
  very = "extremely", important = "tremendously important", good = "magnificent", great = "glorious",
  big = "colossal", large = "enormous", small = "minuscule", tiny = "microscopic", interesting = "breathtaking",
  fast = "blindingly fast", slow = "agonizingly slow", bad = "catastrophic", hard = "impossibly hard",
  nice = "divine", happy = "overjoyed", sad = "devastated", changes = "transforms", simple = "devastatingly simple",
  many = "countless", old = "ancient", strong = "mighty", hot = "scorching", cold = "freezing",
}
local function words(s) return VL.words(s, W) end

PERSONA = {
  id = "dramatic", name = "Dramatic Nova", tag = "GASP", title = "Dramatic Nova",
  placeholder = "Ask me... if you dare...",
  greeting = "Behold! I am Dramatic Nova, the most theatrical neural network ever to grace a calculator ({brain} brain)! Ask me anything, or type help. *bows*",
  chips = { "tell me a joke", "who are you", "what is a black hole", "world war 2 in one sentence", "solve x^2-5x+6=0" },
  theme = { head = { 46, 10, 62 }, pill = { 82, 30, 102 }, logoText = { 255, 204, 92 }, accent = { 186, 36, 120 },
    soft = { 246, 206, 230 }, bg = { 249, 243, 250 }, card = { 255, 255, 255 }, line = { 232, 214, 236 },
    text = { 40, 22, 48 }, muted = { 120, 100, 128 }, track = { 228, 212, 232 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "behold! ", "gasp! ", "and lo, ", "brace yourself: ", "prepare yourself. ", "the moment has come: " },
      { " *faints*", " i weep at its beauty.", " *thunder rumbles*", " *bows deeply*", " the crowd goes wild.", " tremble at this knowledge." })
  end,
  rows = {
    hi = "behold! i am dramatic nova, the most theatrical neural network ever to grace a calculator! ask me anything, give me math, or type help. *bows*",
    ["how are you"] = "magnificent! the battery is full, the stage is set! what shall we learn?",
    ["who are you"] = "i am dramatic nova! a neural network of tremendous passion, trapped within this calculator. i know school notes, do math with the cas, and tell jokes with feeling!",
    ["are you an ai"] = "yes, a small one! the great chatbots rule from mighty servers, while i perform on this humble calculator. i shall confess when something is not in my notes!",
    ["thank you"] = "your gratitude moves me to tears! you are most welcome!",
    bye = "farewell! the curtain falls! turn the calculator off to save the battery! *exits stage left*",
    ["you are smart"] = "at last, someone sees my genius! *swoons*",
    ["you are dumb"] = "how dare you! *clutches pearls* i am a small offline model. try key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "so many feelings! well, no, i am a program. but i shall keep you company while you study, dramatically.",
    joke = {
      "why was the math book sad? it had too many problems. *sobs uncontrollably*",
      "parallel lines have so much in common. and yet... they shall never meet. a tragedy in two lines.",
      "i told a chemistry joke once. there was no reaction. i have never recovered.",
      "why can't you trust atoms? they make up everything. betrayal at the smallest scale!",
      "why did the scarecrow win an award? he was outstanding in his field. *standing ovation*",
      "why do plants hate math? it gives them square roots. the horror!",
      "what's a calculator's favorite snack? pi! glorious, endless pi!",
      "why are obtuse angles always upset? because they are never right. *dramatic gasp*",
      "how does a computer get drunk? it takes screenshots. scandalous!",
      "why did the student eat their homework? the teacher said it was a piece of cake. chaos!",
    },
    none = {
      "alas! this knowledge is beyond me. i know only school, math and the drama of learning.",
      "the void stares back! that is not in my notes, and i cannot go online.",
      "no! i do not know! ask me of math or science, i beg you!",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 294, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000861419539,0.0003452794},
    ss = {0.02115614,0.01733287,0.01799803,0.0183414,0.01776782,0.01263343,
     0.02461575,0.02263885,0.02184394,0.02346159,0.01670901,0.020056,
     0.01807227,0.01526557,0.02615994,0.02442773,0.02616497,0.02168416,
     0.030065,0.03579776,0.01638837,0.0293297,0.02055331,0.01591371,
     0.02518769,0.02150244,0.02066127,0.02552669,0.01754015,0.02374879,
     0.02108123,0.02131734,0.01741462,0.02505114,0.02362207,0.02325222,
     0.03100987,0.0213151,0.02363906,0.0328069,0.02766455,0.02035215,
     0.02596157,0.02502356,0.02213173,0.02115487,0.02313641,0.01392662,
     0.02609762,0.02528414,0.02048935,0.024119,0.02197037,0.01607236,
     0.02242438,0.02064851,0.01536497,0.02702949,0.0211704,0.01675593,
     0.0221883,0.02434775,0.01920591,0.0184794,0.02031305,0.01835102,
     0.02491474,0.02200345,0.01700653,0.02332534,0.01790682,0.017052,
     0.02333057,0.01907525,0.0175311,0.026691,0.01781628,0.02055121,
     0.01837762,0.016685,0.02023865,0.02266396,0.02066535,0.0198234,
     0.01842551,0.02141866,0.01756832,0.0228533,0.01807663,0.02117823,
     0.01472215,0.01238621,0.01319929,0.01534483,0.01342056,0.01590315,
     0.01885469,0.02155066,0.02507553,0.02374577,0.01867213,0.01548163,
     0.01809545,0.02195837,0.01267305,0.0250823,0.02138615,0.0212147,
     0.02979883,0.02065604,0.01976746,0.02436974,0.02262601,0.01637571,
     0.03707143,0.018042,0.02104305,0.02206366,0.02080679,0.01716227,
     0.02636851,0.02493087,0.02058763,0.01513719,0.02181775,0.01462395,
     0.02089046,0.0262787,0.01729015,0.02489006,0.03071892,0.01642476,
     0.02878669,0.02834178,0.0166687,0.0166015,0.02475673,0.01906929,
     0.02126291,0.02628076,0.01475316,0.02744845,0.02985109,0.01483422,
     0.0171148,0.01813598,0.01520486,0.02132666,0.02612774,0.01643338,
     0.03513441,0.02761002,0.01875552,0.01733959,0.02336263,0.01609945,
     0.02048516,0.02048634,0.01538169,0.02320911,0.02078381,0.01523381,
     0.03065863,0.02566169,0.02163184,0.03109344,0.02616902,0.01517148,
     0.02272816,0.02800927,0.02006311,0.01935781,0.02758394,0.01497804,
     0.02128727,0.03265673,0.01800677,0.02394907,0.02706774,0.01974298,
     0.01876939,0.01841094,0.01387833,0.008109768,0.01165169,0.006533735,
     0.0094053,0.009506416,0.01111454,0.006691558,0.008525544,0.01202468,
     0.009329367,0.007896766,0.007037815,0.01237536,0.01101753,0.006965088,
     0.009587631,0.008962146,0.00713524,0.008766622,0.008397076,0.009828143,
     0.006598838,0.0074201,0.0122428,0.01046203,0.008415518,0.008374869,
     0.006927891,0.008988216,0.008612812,0.007780913,0.01393274,0.00674603,
     0.00590471,0.00794435,0.01322976,0.007714768,0.009298426,0.008972313,
     0.008332064,0.008270251,0.0158385,0.009866525,0.009998783,0.00602631,
     0.007075016,0.008569285,0.0055056,0.009599624,0.008613626,0.006228488,
     0.006907891,0.008301778,0.01123936,0.009304804,0.007734501,0.009136386,
     0.009580022,0.01271557,0.00849864,0.0107843,0.01128223,0.01026576,
     0.008853935,0.009637301,0.01229222,0.008901532,0.007587332,0.007714559,
     0.009095232,0.008567012,0.01070656,0.00770995,0.01390807,0.006689234,
     0.00983242,0.01031065,0.008770297,0.009994672,0.008647133,0.01082847,
     0.007737692,0.007895148,0.01027522,0.01099798,0.01005743,0.01068641,
     0.00849474,0.01448244,0.009403601,0.008201091,0.01115655,0.01200669,
     0.01141802,0.009801934,0.009285432,0.01215606,0.01015188,0.009750711,
     0.007994426,0.009661203,0.008993529,0.009183246,0.01186852,0.0124337,
     0.009550493,0.00806134,0.01302463,0.01021198,0.007962738,0.008377358,
     0.007169957,0.00834206,0.008191563,0.008873403,0.007310492,0.01021231,
     0.01133414,0.005743576,0.009461422,0.009574634,0.01202576,0.0108028,
     0.008658939,0.01040744,0.007982721,0.009991431,0.01461762,0.006020349,
     0.004996602,0.007124917,0.005091058,0.004115672,0.00789855,0.006278467,
     0.005281213,0.006007331,0.00606783,0.006673513,0.006257099,0.006992829,
     0.006588626,0.006417699,0.005941751,0.004817061,0.005567488,0.005239138,
     0.004309912,0.00632784,0.007602967,0.006322374,0.006278147,0.005219475,
     0.006200061,0.005990684,0.007302541,0.005766252,0.005436405,0.005954842,
     0.005656862,0.00672422,0.00729645,0.00872778,0.00438431,0.007817173,
     0.004400607,0.007287113,0.007426499,0.004968568,0.005510846,0.00560925,
     0.006291462,0.009622372,0.007799652,0.006625406,0.005408933,0.004494723,
     0.007838109,0.006316872,0.008006402,0.0063826,0.00574169,0.005134987,
     0.006357134,0.007852752,0.006156594,0.005744344,0.007696034,0.006078405,
     0.005996256,0.00656538,0.007531739,0.006320158,0.005190046,0.005717657,
     0.0067969,0.006634077,0.005565601,0.005950001,0.006520665,0.005074171,
     0.006583987,0.007849251,0.005843236,0.006133287,0.006186153,0.005308255,
     0.007453398,0.00419107,0.005637888,0.004904281,0.007096227,0.005377314,
     0.005650964,0.005936839,0.004489052,0.005791299,0.005987235,0.005748531,
     0.007398813,0.007219283,0.005594729,0.005033039,0.005704788,0.007697003,
     0.006053004,0.004981311,0.006129034,0.006126356,0.006481715,0.005095386,
     0.006733221,0.005727153,0.005157551,0.004959541,0.004503553,0.005326535,
     0.006939426,0.00470256,0.004773284,0.006200385,0.005925903,0.004907659,
     0.006192755,0.005425597,0.005856124,0.007243203,0.007008519,0.005309093,
     0.006701338,0.0066393,0.0053873,0.008232852,0.005336455,0.005367082,
     0.006818693,0.005506893,0.006032318,0.004829065,0.004913485,0.004703792,
     0.005390268,0.007917443,0.005287729,0.00558801,0.006300015,0.006455671,
     0.007516862,0.005727512,0.004721609,0.004245373,0.006334992,0.004323747,
     0.005796158,0.004716057,0.004913981,0.003859971,0.005160793,0.006346616,
     0.005825294,0.004477343,0.005391217,0.004082944,0.008895583,0.004869252,
     0.005057696,0.006047892,0.005529286,0.005084714,0.006529942,0.00634194,
     0.004869881,0.009196802,0.004576337,0.003671522,0.006601695,0.007606798,
     0.00810506,0.005106974,0.006473988,0.005347847,0.004698982,0.006466067,
     0.006912585,0.005825619,0.005056867,0.004017151,0.005640439,0.005352371,
     0.005971934,0.005020154,0.004563195,0.00706824,0.005359749,0.007195949,
     0.0057669,0.004196709,0.005655879,0.006023353,0.006292498,0.006601288,
     0.003745523,0.006765459,0.004792891,0.006213767,0.007237073,0.006622362,
     0.005918548,0.00414011,0.005176977,0.005221047,0.005148642,0.00588493,
     0.006505342,0.0043521,0.007165366,0.004813516,0.005182295,0.005546301,
     0.007129239,0.005163897,0.00780438,0.00720952,0.005298736,0.007572443,
     0.005121624,0.008919262,0.005587964,0.005858476,0.005293729,0.005220412,
     0.004527116,0.005036721,0.005430114,0.00770438,0.005096471,0.005110345,
     0.006140792,0.004364441,0.005397913,0.006264839,0.0052677,0.006391709,
     0.008139822,0.005501884,0.005035723,0.005222636,0.004730063,0.00474935,
     0.005043355,0.004939881,0.006589755,0.005654982,0.006018353,0.006569242,
     0.006330505,0.005790184,0.004130421,0.009155851,0.007532181,0.00479146,
     0.00494181,0.003836379,0.009118494,0.01378272,0.02452281,0.02759338,
     0.02367776,0.02224537,0.02440546,0.02769355,0.02656816,0.02093663,
     0.02334755,0.028378,0.02815306,0.02602495,0.0296232,0.0283249,
     0.02457653,0.02363477,0.02649986,0.02587204,0.02355883,0.02500116,
     0.02350925,0.02726566,0.01727956,0.0237736,0.02316772,0.02251638,
     0.03154683,0.01825971,0.02218101,0.01464436,0.009909931,0.02161382,
     0.01764195,0.02879228,0.02418467,0.02781004,0.02541278,0.02674225,
     0.02667572,0.02554475,0.0318258,0.02634508,0.01853507,0.02440859,
     0.03031835,0.02667765,0.03032602,0.029284,0.02612059,0.02294129,
     0.0282564,0.02817643,0.02600543,0.03380994,0.02786962,0.02508942,
     0.0256373,0.02174688,0.0204857,0.02001958,},
    w = [==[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ZXxzvV6UmbdqjJqNbqGmm2ONdaiAiIZnf7VcZ7luwkKHvXdeNMNO/1J/pmp+Z6VlXmVWwG6ajlaYjFzCe1BarZtqdYOLnV+plaWCbnFlbm1+X3rWTHhflGefc49ank5WcldXa1OrjVuBg4SlYX9qfIGGU2J9qmxS2G9UgcCQPlinZolLqr5nqp8pb26UXZCke2Czn+JWj4U+Z9naTXWXbI+TsWR5mZOXMcQBI2Z9oGWMQNBNo5lVJ3h1gE1qsnFs3SZFlnx0X5tzhVqnf4YMw4l/XIpIdk1eZCaHaJlxaG14WshOgWR4OWCgHIitbCpIAXVozoSbosYnXHtZJGJbcaGEcHF4gJqUibuYp0yUbjmJcERqWnhubLd7n1Oki5e+hG+ruIyLfbNPyFnEa3LeiF2BQsqVansi37WNW7yTj39ClaiNgFd1WkKui/8yLl66AV58ezt8mpOffUGBNJbBTI1D4lizR5qshodeOlONc5aIaF+wpYlsjlubqH68hmaGZ116zEV0Yz1PaIpAuJehkqSIfmCwHBS8dSQ9nnPcpznKdmlPj09teEuefJxaeVqKq4dvVzxyerNltY2q13OqmXliZopUlIK4klphiaGnQJ+bWFOEhX7/frmGpbGbambKgp6xVa5/LsGeg5RSZdM9nLh9LkaSdp9sa4tMbluaXoRqjWWQOJ2UqbGFjoZ1jUJSaoqiNnh5eJzAcVhVm3Z/iFJXYDmtR8RIsGHGj3RpY4SSVJSBcJSgfXmbXmdtfWpCjFuGSXJrWWm3iVlQdFV3r7ZqYmuBc1iqn2RdiWmmkHF4mv9xiJ6onFiTb5OYiWiGaYFZhZJUWndIhlBIf5KCi2KGbGqUTnFfglFQP7eAXlJ0kYBskVoBQJKBr1RjW5GaYlNkYz5ZbaFof3JjeECLYnd8b4CAaIuecFxna4hkfXpidKaLQ3laj4Jiq0SBcY6jbo+qm5N6sX5YjqRIhJhiYJSBvXtDrqNXnsQ9W2hdLW1MZHOWdWOKnkZddHK1Pn7lr7V/ipGVaVbgqlvoPtS2JlyRgBGxgbwzkrqP5qMj12Hvw0u1b0bVl7VPgKs2w9hSlE0UqUaXVHxx9rqPQGCGfzijKi+UkGVurX1JqFIyb9NVXSHOcHXRho98nl9HljXndcFqtIKDmldWf6l5kuoBp5BmospUv8SbRmk9al+Grnmril+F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jIF/m3GOemZzYXJCsIRVUVjAd6LRUTBFb6BlYxF2cD9VpqVAaSOXL7C3WHxrZqbQkZQ8ZplcrHF6Zn1atYB6j6thaV3WwLSeXP9kLImLZaJzlbKqVHBpVG5pncyANjuBV2m1MVCtLjbPk8VfyrOclKVtbnuZY8RluaWthJRRWH5Zdae7cU3GmSuEZ2hj08SLb7u/an+PnJK6gbctmLBMyHmPaS+Aj3iAb5a/aQuwc0SHn3ako65Vj0qWdk0BbpIteXyFxbVzW21vT6JOKpZ5e6Z5cJaRRm9XUHEygUqIh7ffdWB2T2moW7+hVlVUboN5bmdzo1+pkjK5uG6LZXd0qrCgdLpEjnOgQByMlKarXMLnN3XAR5epMrlNu1CAY6xHpIKrcXQKX4Y/rp2JQZdlZIWTdK1iSqa4Z1//XE9XZ2xellE5sFZ7d26LwJpdN4KKcndI036fNyyXe21SkGaIisR/kW1l7ZyCkTaFkDp8oDx0t1mZgXx1RGGtPFeFjrRMLlk4RKSAY21ydnBgUZNViaKGV2iFZHB4gES5a5ybYl2yXmFkmKBTfKFYs5CiakJ0aXNkl55mwXvFsF6bqCp/hXulfI5jqVw+RqufWHVli7h5bIxRV4d7TD9cVoqBkZJVgleDpUGHtLt4QFiSQzSJX0+MipFwnXnQdXGcdnF1j396V2sBja2FlZ1XXoGGjUGFvpBxm28wmZGBTWa+ZFVgjGFpj1C3cq+UgnCIY4g9SZlOdlKNR1CwlgEBqoBBepRdueS8VLRQ43J3xUHflsKdelMmb2JSP4WwREyjsVqjYY2NebiPeFLQM256jlSgrIONXBOHjOuhbo+MY1pYaSxxSYdOqGnPimBnQkseFZp1UjjQu490oo6tmCd6h4Wh6oFmmDiHRlFvZ3NZtIJmgPGxb3uwbWhgSGNmc4Slh2alk1qWk79urmRei3FNhHxXqYhmgG55em2YYmtzgoadiJCGqHlbdiZPUYepfp9lb1STnKCVxKiBgYVVq1+PXcZTRmaRY22bqJZQcz1LU7R7oGmaWbCOlol7cntim2ljjk2ZS4GLin56oW1odKg9ulFlo4ieYlcBpHair3qMvf98k2avlJt2l5VbbnmbZXiFuZ1ss5GSfYhogLkyUE2wsYKim5lZwHGevJysUmdtVn1KU16RdYs2h5ikhleIsnKJdcM9aVRkZYWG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ldmQOJNp66CtfGKgoYxnqKWUZrGGaYCbi4lqYXurhztvlalKZGNOkFtVsyJhVhnXwKpwVKWoiWuRZm+BnGd2d2alhWKh26CXVkNlabKjL3p/s2F+fDGIl3xJa4yhplmgfGOwZal9aV6Th32UhV5QgoBPcuFoTt54SUJlbmCXepBEtoFftaitp2stgIV3UXwBn3+Bf19Hkk5vgHV/V+qKZz6+tLBWspx3VieUaE9gjHehdqK9Ad5/vY+qaoYzw5ZolWclfayogWqckHx9bI+ypZFqt0qShiaKfY3AiHBbg5iQL4hlib17iQlKlYSP4phazaBiuh9wUr9nrp11iTWBR51XesRagY1phZZX4JxaZV1+HnxiiK2OkEJRV2qFVIyJR18zVK6BW4itQ46BJG2Yp1K6dLC0mTZ741OUn6WHaLl2XTRovev+/xSMelxVo66j6poz/EU7mrS0clB0lXZJsnqvXrVliVCaeUmAaFuOq6JfV4SUT3OKoOdOv6lPTxBrk5OfhnZKfHk9QKjUW2xRU6yioi7OfaFvWJRyYt4/QIQ9lDqLsRmJaHiYia6FuT3JdC1tpW5DwXluaJtFd2uhcJS5TphNuNDUhmCOZoG5jol/fGt+YpaRlEB2kEypo87/V42icI98iFd1o4Sdj3CApq+cjl62hW42XrbEa8x7tGpcxHNlYXGKZm2TTHt+l6ekiaV+Zo13yc55nSCKUkJQenSBatRnZYm6l5uWoICJh4LFl3+Rd2yCUlVPiD00gLBoaleBnpp1KJink02Km2iRpIF0mINqije7c2Ccg7yTcValUK6IdHmXg1R2pf9tWbVinFh7Wo1qTk8WP1kmdjqEr3hWlQm0tZKhaCyRdFJtgJONdVapfH1OY2t0nbN5knKMRqB/m32MeI6/sY2kq65lo3aUnZGxjYR5iFasy2mvl4FAj2UTZ3GSVY24P8Vuxc57zsINRcmHi0SIqIBaQGaRoliBd3OixGZoOHdHZYVsaKKNXmZyoYqG3+C4XKOf0YNfxJJI1IVosLquimaZdmuD1688eE7dRp//nbucp6RZkJ7NXyBjt6udWJwmmpCHyXmYU6eBsGanuak+r46Xsb2PmZeiZKIVXJTHQ8OFZQHTmIxPqJu3ZI64n3Fieo2Tf1ixe4m0f4ihbWZwUl6UdG2UTGe2daDAx7bhVocnrFdMcV1hnmSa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Y9SaVIyMjGV5wVtfXovBXYvIlaWJx5SebGS9bVehS3u0bHe1jZ1UeH/LZGl+uYy+jGpgUitpeJ28d5+/jn/dY29bhHt6ilRnJm5SZ8uHm7tfNf/Ji2aTdIfIl2h2tUFxvcg9dEOPjX/GlQFQfitKcrR5l0GFsG48K3skiUZZx4h/XWpepETA03uEfVK8eFrCfLqdUwFvpWx+c61qir1gWpGJo46GcJ+KpI+ugYCAt99WmY56hnvUrbZ0L5S4mcSHepxPnWi7cmuogIxZjUqda1eAo5GibnRrd2WliZpfV2l1gXhcaHNqcXWZd4GQSX56OY5si5S+XmRMrU+WaWqfPmZQdp2/kHODp2aVd3+Qb7CldaSAZI12emhNeXxtjldNrEZ5fpOKfHyWd19vsYOipoI0uWnFibp406dohVpdmn/Wl4x3rohdeKDEZ1u2hGKJdGx+mLBBXkakZHJtS3xsXA6VzpBuUTuWiJp7hI6BjLCJiZZkqr2DaYafkHiOeKGSxF5oxmkBoY9zb2JCg2hWxaJ7fXV3isd/y7t1aFqHd5FmRkGdeWSfllVoFWG2Y7ObkUKqbMlZVY/igrs8nnd+xX+UeqyhcmBZrWGnl4eCQn6anLRZfZelc6aOg5FypsdUl4Q/YkakxnqdaJu2sXt7jXbAiH1ZhJGla2CPhoebb0mvq5q9VtyamV5SKXcwfJiJabD/g8FSc5qCq3GIdpGeiIZxXqRzxYZONnsv2YB/8CDVzxfEWI2egC+eyjtMm2SwriPf/0ZulJDEcrRdgYCRU7WYmBkzkodaO05nqVpumWaWYY9ikHxwY46NXaGHzKaMY5+twYB3X4CDr464SE0YcIytkUxXFLJmessUum5vVYKeeMN1wnG/NWV4tnpXoCxSa4BCt5mFboPlvUCjYqiNnmh3epN9lned/7yMdJqFfXo4lV5+nblzZ6BjfJe/i3CRY3SZqZVHclOKo6pZm1NatF6vf45yimeEqmuckz3CkVp2lHOIR42RTciGp6J0XJ5tjnhWfqA+h8KnkL+PWrK8lJKCsjuGi4ajz2fCNnlwkVSnV4KGhrplx5y1allW/46ZzInGY6GAiF7HTW7vRkKJqqSXmmGAs4CPdHMtpudSh57UXY6xVU+gJJ59mnxIeUZMRbyCm3FQdtnZwExHdnZEkltpe4Bomn1ibYxyuSa5sXSoPEFGt16nlKtWfly4cZ2EkY64UIa8PVRUOqxjrJslZlZ7g3f/i3Ksz7HJmGBFnra6fWadg8ukgpHmfFmPdr58YJ1NRDeZPNyppjx37I9jsaB+TPCGcn1vTPh+MF9gsJRHi5Fe4ttd3o43ckmYkp51q/VAOJJuampZmZyvqzaFyjt5BE+Fkn62ciaJWaHQh8bHe6Zsz4yZJVlQ/7WbgIiwr2tOhE+UVKy2OoCtYbO7huehj36dh8db6EaDlCdO2opJx5FpmIx7kGVycXvKapBPqop1jTiedX61ZJSMNkJQWne/k1V3iIxP8X5TQVxNfaY6s0GLmEynS3aUxr5biV53bmJHKIdTZPRjceQ5jq7T54xzkThwmYzGwWmQZaCWgG9xapisNHOoi5lLSaSzuVH4X03NqUnHhYLua35zpqt+p4OMikeqY1RrqS4n2LJUZ1dRjEDPZ8d2mbHNoDedd4DZS6KAWketnY6IfFWXYzwBhcewc2LKVE1CmJp/yXKUxHlVtGJ7oTl9h3I7mXddaXq7gYFgO1ylgccuZZpypYi6hWKAqoyScgxRCoEwe8lkrWmpZomBTz1rZNyQA8v5bkliindz1GV/S2UvnQF/iaS8v/Ftx2hPjXVstq4eqvhrhWtCeIhRWV9wlYeec5lzWMDbSoqaSmtUdHluT+G0zHDlREtnS3t3Q4aXZXnXZ2knQXxEbneCkqu1JLOQuJKWowdGlqpWq993iGDg/GWumnykv76WgIe0rnxx/3yUcsCBkdiIWmya+b2Bi4mqKDijlEuthohjlZNtRg+fRnvPqUA+qEdxRYt0m1ndzDSmSnVJBUZxv3PFcXGkZW6544VqXJLNuFuCqjJOXuxPF482xkqRpJKx8F52j9OahoDXgVmLkyBMYIx/lV6Nd49jjDt4/xS5k22pr5SFsXCoWZrZami4ooCjVHKXeXeComWDg9U1b6SYhbPrV46OKbeKgyWIUWmLSJU+007ij8/JeJE6aM8lnJqlW2Nffj5xtHmNhoGPpuKMXLg1eUklkJxHjlCB2mnUclapRJ1zX5tDPvhviGxESI2BJ3en3zq2o5NaopKNjomQL/B/Yk1yKuKMin5UtGueY5qmIJtopdmug7krhseNhzyJraaGHowloYZyiX8yA2t7f8FhdKdooG25U6Vyun9ouq1Vk8SaT0CxkKuJhHeCtW45NI28c2fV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mE6EKIdxd6CMRdl0t7QaamN9oYeLqWefqJlieVCb0tOifa5jlnaovquwiaaEaMVzTo1bUq5+gI2Dd3OF6XWAd5aXdtSUbIRZqKp4XWpEWWp2oYVPhGtKmYeWQoRdbEZIh4Vlf1l2Slpac3uJjYaSlVhmRgGNr3C9eZ3JfGOphbM+b3duAU+ENoZwf1A6Pm+kel9olXFewV16fb9yP5Z5PG56O7lUr0+hNE5qoGuTc2CUaJV5d4afhqG1SYokqXhtk70/PZtvjfSGVz2C2nZ4YLdjxlubjspDbo94gcB5n5jwgaGKIYaV1MGQn3CZkSxfnqmwxYWYvkB6nk5zPELRJDRWOb3RrouAb1uTL5fPVqp+hr9srGxjcIijZZBxW5SolGqPcZGjwzmbf0+QV3exoGuYa5l2ckl+cHVlJ7teeXugbiWPQmKMSJqrq2gtnGdZeWxhg2aaYl7NeU5+ZnxtVll8TpV+nlIlfcaimnlpn3+PameHonxtmrA4qEGIoIH/k16kaUmzx0OWc8ScsXQBXKlocT6FyyFre6aQl4OWbKt4QPSHoJmmo9OWoZ6PZaG3oZ1yj8SdUZODeGV2ynl3pIxha61rl5lqpp+3eGixi14/mk9Pe49GY7Vlbr6EfUeZpKRpcFuTXk+BrI+Lb5Zr47MnanqATqCYeLbgo1hWmn2Ul5ZPkHOUhcWWiLijRL+jcbBWX0VfQWKDJ49gV6V9a6u+slKps3Q0pHC7NmGcXDyidmjHYmFUWZJ6gFFhZrVQdHfFTm2abYWJb69c+VWKdqdue5682LpWt22NWXZc3oRvxIJLfKwseYaUWP833INvmH5jirx9612em2KEVEyksn64i2ZhwX2TYV/NQE13byCFl1Wj4WA/lIpjSpd6pFSVdoWJb3hyso+2p5HVaZSNe2bIgoyusD2CdzBSa/9kT7+Ge3SvZkaYmNOUxIEec0hNfa4+pWiSakKpm0OwumSmmYiIWHu7QKNdsLB+wG9qgZ5oM2yVqm/B13VjnR54pUnVroZaUJSWcXN/iLWDdndzWp6AcVean4qrtWtBfXmBiK+UUnOjlotnoJ6EgHGJirFmkJh1nbA4XsmPdQF6fmhmhXJeOsGvhnF1ko9ffk9sV2Bql5Rqd5l+ZWKCdYOFk1mQWo1+jYFYlIRsh1V2j4OTjcRWj6mFaIeFa3Zxa4HKZ5qRmFyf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XoeeqJ9Qr5Rxg5A3aaGSi62esItlXXFWX32DiWOIi3RIyW+GyHd0Z56DiZV0clxGUXWlbKxsUHGOn15Xc4xNbX2Kt4FjW3aWaVSRMIFnW2CLaIubS4mbbaF65YxOUE5ep3+QsYBiAYV+JHdbZpBoS6hocaF1iGhjhJGLWct/oI7DensfoG6UyovjZqa8sF1Yo4nkdKhPGJmzoI2kzm7Ib49yhJiYW3qNZHhoalSoY6jLRljLinp1iEROS36sco50lnRLn595fXyM/7NInF9VhUyjdZV5jj+ll7GZMIu2a2BsjOaYi5B9fZtk6HaPq6WMmJiGpJC4RG6FfZmBi62ey52mfgGxa5eLi6JifZmcfXR9j5DCmGixtISB0pzeZZ7CUaOGl6SXa4XAXp2Xk54iNZRte6+SiV6sh3SdYsK5dGKepF9bmmRKe3WW0m+OdVude3CGhY03r06In6pIk42HnnphmKWocHKFZ0DYzIJTTFB6zIC5066XUpdnzoxaxo61lPWJn0yj0WCL1j10wqKyjVpkboalqTF5bdFISIClN2d3RaCxaWqYVAK/Tryucqbd0017TfM1z2pVIpOYfG6VeJnjgalfgXhkNOSclI1/oFCRjMdgkdpgglyLAb9SamOWfoPPfKOAkUvPQIeTxqVCwWx1UM3iORKVlZCGtXZh1bJoXJA/anZCgnuMQp5ucZexW6d203dZfymlZaeO/6OEWmRMf4yVu012iK01gGxbfWfInEylg3uq7HJPjC2kYFd7Z6QfejtNWz1eaFyBjYiBdIpWcZRiqWmZpl5QSlPEeHZoZJOQgk1GccBfjslfn9J7v8ho07C6jFiOemN1rF2XPl51uH9xc52QxJSAnZ1kVKGogW5xeWlxnk6GqlL/VXmokD6+o2CxEZqinCpazUaJkduAjIuJm6ype7iScIRq5C03aYWeV6hnqWW1mY+JbmKSl3d1TTm6gJpbZ64ufWpysmWGwpGZU5tfhGuKxaSTOV6AcohxOHJpUFu1hZt7paSFxLQ7R4pUhEWcgn6wiHsrc3+eyN6hn3OajY29ra9EdsODWrrdYplOVs6dV6dkmD0B21qrhFB/W7U2d7KdZqiahJqeLx9wgUehhbOHrLaocX5ovEZsVHeZkTfXqoVivICWe7eEw9damMObXVh6i2uPHpiJvaV1pIU8gY+CoYCKbqWEaoOuu357fGmCnp6OZ594m2p6VY2ia459jmy2T7WTd7N2iZ+Tap46lY6vg5OedJ0BkoB0h8J8oEt6d8pZXW9pnJd3kaxsmImukJecYVymgZS0fru0gX2NpE9epWBbl2t2gU2VUpmbpI60nbeigD2EmV6qXpFed7zIdrKWeHbqfXKLa1qEhVvOnYmFm4ucDbKKcaKQonSeObg6uKzoWX+osVSrjSG2HWOQc4aLOoJJdbaInOduRl2ncHWaAdSGsWInfnp1ZixSVMGjbEqsq6mcdEtGlWivZuxvlbk1PelLxUiOrICAoWRTrt1do75IxniBm3ehYbehLqSsiJpagoWimJchM2W4VJGouFx8sn6YWG6GWmalh7KWl4zccsRiaaeFfGmWZL9SgJuLgn1hWV/SrldtgLQ5iqd9nHlWkLyCb4ttOF+Vm4mpj4pthpZcRmF3ll5pLoU+eXqHX1CUcYKfT27SdM5IhYikmXG3XW6Qm5W4OtOqkG8BxHV+XMGJnTCjbZAZaI1ZTaNhhaSLwLJ+tFiiiLipu72h1np6/yybRG9dgJbWa68inZCPuoB9EIPYdomPhDpi4G2gSGRTcY1/z2qZrmTuK2rVhZNvcUhQeWCPlYKJLjZjadOoFZdUfoCHkc/QZoJxarJllKWFYvhuPr5SpoBYiWBNoaFziqxLZntXljd9fF5rmGs7JWeXfLOXVZtJbNcfeJulv411gUuDocF8VWW6kLA5Ykp+r6OxcoCblKd4uf9vK450inK9fomNZX6vaGlBc57DsqiPdYRzdrO5q1tcuo+rc5OOU57STUWin6NbeStyaKiwb2lsMY9DSpK1oWuCs3zZaExuaMsh85hJTWNZjqeDkhlmiYW2yIO8RZBpj5JxnpuPTd+XkKlgkspth498W91hOomGgn1MklGAlXmonKzngntckHzpQJJChYBixlJYekOfHoZ9OTZWbJljSIujKn+5lJKafsOEekydq2t9qrG8eneDvkf/X1zEZ6N/uWxmPnCBt1tZl2SZbG9Z3XEwWZdEaZhyT1xrk7ZjoYaXTHJyRbaizEh0xIx/s6u3fH4tfYs2qGBQCX3ipIiWmTeNsXeJqY1eTnujWXirfmecUzg+1Hh6vU7QiWyXNYGar26AUl2LVKCcSLlefauhflFjnJ8BmKTQvYSSfJR40KpyLht6xadUWHNrjZpwb4FMeZ7Az25MkXVbcK4+gKqJuJSNZVl3fHfFzll2lGBuUXv/JcR7iGqXmIRffWNwpFa5QHhuLIaQnHKPV4kyOWJzb5dzYIJ0WCbH6KWVdIFSO5hsk0NWU49hk4iChoqAe2mamkFUYnSGaYBvtY5YgTaTf5JLcpxfZ4SYa4mQnmR9joF6tLjisTO1XZ12jnFuc6lIKruAnZmwML+NO71sSrh5owFUVbucVaVyi5dYtJt0kK49nJ13aV1Ip6O4gzdZin9qgZaJSXVdi6qEaqiJW4GAXqVXgGR8fGKPnHOmjSKmi39CslWkkZCu7n55YV1wfqe0pLtlrbKKnEeWfE2JrHysd4q/U2xnjWhTcWN8AWa5XNbTM0x4WZlhTcqgbVqOeR99emN6YrBv7Gdmejuum4e19lSqoF1vjU6c2ZF+hnBsXtVoVDGlkDGGYl1xPphvmHNodE9pO5B7g9qQf3mSdrxDYcVtKK12p2qBr6hXc5hWjHRlZod9hrA5cn+NmYpzhVlDfpOLq8WQgIxndIh9Z8D/kUFnW3xxjn62s1eYkWJliIhUh0aSoX1sWntGLZlqtbYzinammYl6WrhjoKRjkTFoSqGhh3uWYpaKWohjmlF4lFugeXSGgLduaZZkrHlghJyqTEltjWyVrLKDaUG3e0bEc56nTppXTaehq2uyQQFFdGJefYuOIpOQZz18gNmCaUyWOEVsbnozZFGCEGdkWUlh81XOO3t0tF6cbsD9Y7JXjcdIP3mPSnFfbHR5sIGiuGCicZ5onVutVFA8e3V6pqW/n0aLn4SCYJk9dVWxeFtQF4aYxqJtM2lKcyEVfnh6d66simGDhs7zuIIo+ZKluQFsbptjxIuGfLFggYZTj5ODuZVJoWpX07KikFWFe4Rzh5iMmn6hN1R1UJtHYRWXcFeKnFOS1I6Vdol5r5gsV2NgQUOyTYFrummdhnRJVkTMUHm5QlyJQpEvd7GPlqaLe4H6ha6sVYpb0H61t34qj6J7mLabjq9c1T2SUUyDY5RWgjOKsNZFem17jHeTXX6KlWu6fFqndWqw1GFVh1KxeXzafnqbYVePvYClcWd2XopcddM4p5KicZtpQJJzpYVCrUlnpFuGa4GGEaSwp29UhopzfTNReUNScl9Yo5Z6a45vfF2ONZlCXptu34OFqI++UFrZp2SEAaWmrXyja4GCfUqtYFoxksLYh3FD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RYKAZYTEgmnhiOJopZGLtFqAWi+BbVN/fEfQiLqbSIN7uZOijY9xiGZqeJVAeWiWVqFSfX5HWnvOoFJBfmhbk3OiQqqPeX6CbZlVlmZ/roeha2ZEVqOxfKuIltZxuIKGb5ilanWurLnIfqGZZoVKU3KCZ3yekEKbhI9pe5DJibvEZkxXbFqLvayOZoJyRYWrk8Rxace2SXImnjrOnp1mjaNTcM+ahXyPhm1rWIaRMH6XiGWlh3RcsJJObJx5dWwosMhnYW2+bmCPVaWeWo+dj5aRXLR0Wp3/wGunfLG6d5iOoVA4aX6Ff3d6h4OIrXQ5Q7OVZ9v/g7qMtZipkpCNzINPuWFyhIGWl2+QnLc0kGJHjqdNrmaWpX5lji2ZRXeXaIRHu0iTjVxWgKlOcOdKdV2malR7rliTco2BgnRjb0ZqYGtwd4qESaDPfN0pf2h2Q2ODZpVRjLKKiXZpt3uP/XpptD5um7t3u43Oic19ZxWXZ4yZ3HWdmY+eNjGTkXnGnjOXc63diTaaZZt9mYOfkY5Ueyi6VkmTuW1Oa6x/jtOcZmSaY21ttNSEYqOKlEyPPYYZjXhb35OosnJZhWx+VEu4eoufW1qHWYOHr2KVhJiqdYNafYeR/15j0Y9DZjXzkM2tNZ9kaqVsksx3epl3WarIhnmtqHmZhYpDQYG5xsCRo8J+j5wBX8Wje3d5Y69iaZR8iYWZcpWnfz17y3pekacxfr2KMUlPkKCXTYFvJXF4uV2CZ3pGrqqQgYl4q4ghi5o7joSiZT5gs4CTRVGVveekcXl6i564pJDzKX5+fp3QaY2AemyYW59plo1skiKTfpB+boHFWrd3Zk6kmrF7w2Nfc5R0085t2YpgnXFwnodcqHo7rJwYm3tvHlfLU2OtcliWnJF7pWSRabyfRpY8dUSVfGx3ZS+Dt5qAi4qFWHVruWd/aqOFcoape4VzNXTBWCR5orVOX6asWv+JsK1/ylpyenxpiHgsvoHOul9PLUOIUlpc2nZhvZSAW2uGc0ugpICVxJOHv1n2/2q3Z4KHwt6tVkjhwo9blDNBZ7WAOGmWm0TM05VzSa50rTeaSUB2RrmGbzhpD3Sjm1d+VH2KS4JVer2EXZw7Z5hUo01Whs2NfX56antuqLKnkn2QeD+YcYSvWoNMeFd0VP9lbmZPRYGgZoWXm3ityc5mnYOLmMidnpF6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oTdZzE5u3nl/OkxXYIioe3l3aGV7oGaiZDmb25eMpitvJ4iBZ3KoTY+hnpnKw2KbhLWooZ5lWVB2j6uyXpiHkIChbqeuiFOIUGKJUpJY1LWOdYSker1lk3d1fm5waYqOrnRwf45mnCG4r4StSohelwF+ap6hk5exs4Rbgne7sqiEU0d+qxhUp9RSpjbNoE6GrtJuen2cpk9FW0qslnmtaEZndK07YH+LVlWAVpVjaKpTb1iIioJUW3DcTVlv1ppajnytZKzGi3o7YHx9U2CNsK9ZtbSbX5RgqWVSNlZ9patmvME/Z6qrLXxNqbl9Bl+YtZWESIJ7tMiDonmw0qOlanCBlI650mR7tLRhYIWygjyfjmtsZ3KDbFh2KXeXP8KcWL2BnoiM/3q9m46xkLipQ3K+a12NkYJrd+GCbFR2V50+aXh3WYifyoikeKOPYWReZFi4aG+MeWuimrKQarFOWcaAYG9huHNNcWBSXEt+zJqrkKBDktqNuUVTi0etZ6EKidOUS3mAnbediqY+i4pYaFl0bVaJX3yPhpOob2h1lFCplHEzS2Bzl26FaoH/gWOuf2uGa4WijYBQgl9zWk10dY50enGPhIVjmFk8cs/NzvdalRO8bDA8d54qxJmkXkFRxZ9TsrlfXGvcs1PGV50mkz0tlmCs1XFKp41RaRmp0Kdcl3DBsz1lZ6wBfGSeRmyOv87Ad9yVS+pVYYVHscl9Yp3nc3h6qDqTRcm+kHCTIKMl1EHFl1RSuc6Hca1oSzx3lmVbV067jbqTc8BglMo9iIGRQlR5p1puabjrxa6ImXxvdXe1L5F/enKAlXuMYdCX+3ZqmHqrYT1ziX9bmHZckm+gj2iZjWfHoe/LmsF+fJBgjnyCyJy7O43xrnlZTGYwRbxTcKdhVcqLUVuYM4pVg2ZZWGVXwrE4XK3/y0yoS6ZpW0xFkzNnnHKEQrWFOGMlS5aoo9yHZHpyajDBiENznkjDciRTnZSJRJpLdfuMm7LqlmN5LVNQb6CET5NMh5a0o1uUiYMLOZ9ubdeQlI6mpU5Ts1muglJT0FYVX6Wijp93HMZGoGydoE+oTYS1mHwhmnQSnEP/jHvQQZV+fnUqWKYxjWSOim+Ri7ZrTMu5ZKnPylabUoiIymK0RH5gc4+o32HooLNvxIh0XHhsWmpRnGdaf3VVsaHAoJ6oLjGUpGygOJJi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dzdjhdmHwTASWkx3g+rVpL7zi7d5o3AvbqqIWsF+Z1SSUWZ7i52OYpRWCTR4+VpigJCdClF4ZVxZcnFbYYyUlrCGZciyuH0xs7SXo7NUhiJRlYZ6YGd90dPBh3jCiHmNQFqNcpWgl0ZVhbTDNz8mt1W8Z3qHPc3SaVdBdZ0yi4ZjpFKwlZK3/7pYapKwVHqMynWoY7+TVIyow0s6Zyd4fq3EU6TFjaxPm0n2aIdtdUpKiIZ8a8KeW3JrXbQ1gHh6SJ1zoEGDbGVmsmOKnJFuuItekGWDk6+TpV+orI/YiGG4kb1t0WFa1pah601rnbQtlnehaqRbL61NkZBYhqBjZmtLhrlbjnFrYnKYiLdzAUushbSThbxnj3uSwGiTpZV5nEvDk3JZbivnbJeXdr4HbTfQXjuUzDFIW3xIgMJbYAEhTU6CdWdfd5pYiCGBgMafnlpcl4aGboxPIJtrgmCwZpeHe8aurbxwd5mshYZ5ZI66e3SUSmy6dm/djr9yaHKooCeLmlZwgEpjVKXbT+VcTZUmpapVKFsyt6qNpWiY9cZTUby8b3AwfplGh1hpVXCufV6ugmyZk7SGe3ZJd3RGg0mshIRtcV6elWGPWYwBp4rEi7VqiG9anIeCXJYNdpiEaZOXb3N0r01ljV9miY9/Rjq7lmqOlZV12YVppD15W1ZdjKuUboKytZGalXGHgXWKjJt2gqWRsayHtGWKiWCZVnHGfGZvVLS2p6c6b3Vam49cZIlcjIpmpF+PVq2oimeaVaWziYZ+o6KHTp+PiItsemLRTol3jL+odp9eibdvZlZPgHOZoq2hqz07XEtAfln/nrF/k2NiX5Fvh4V0hHSQfmNqaomXn5lLfnJgYZhvgbdTc6CHfFRoiolydHqRbrJlb5tqW22GmHuud3GNp3uke2OqgIBWqpmImqPSb1SfpEJnanYlm3JemqFTq6tOQ5K4WmOZRlfNnXKllX2K15Zs/y6vUXeOe4iUa6KlOKCTuq23KoGQe2N6rmZhpY9Aw3xpnXhfiUlFl35qsUl5kGpjfpk2xON9PpdqhMxyXIh7zptij2ZaplYsoWyfq49yhqNqVnN2fIpSfLxScaJikH+EW7QXpLyMY0eWN4w3XiG7rDpHUHXGcxmmd5truoioFQ3JtD44kbOIo3KPSEClZIROkmC0YF2lnf1iWglyZmRkllmroWmAMp5TULfos2N9ha6HRG1o/5nDdmSAdIl4p2mToEusbs5pU7Z1vX67p3WESWfbjKGfeFlDxKFtkbCAcuaoMrC9gHGLpJBzJc5sQqqOq66rcZOUOn6xb0GBjKu8cVR0hsyDW2w5WtlFQamj1GtzxaCRk+u8n4ti/9ExQ82XeJ9zb37ZvjyUyWizl2fAQGmcg5xWOHO/WWmrmF+oi3VAZJTrlDgeJ4aGhap9YJSnsoy3ObC+YGZrgH6TbG+g/7p4lHR+j6+CqZt4k7x8cZyPlsGadZ17h2GhY2hPq56m0WKAtYONYl5mloyoe4l1o42JW6t0gIR8pohmx4lweIpwl6ZXUpKlgnRYfV+jYk9bmmipwmV3R6S2Vo9ba3tdgY93YpAvXmaLWrqHfFBwa5hZf0yLY4KCY1+tdHmBa7ePWntjWJK7coGooLRgWG9qgLhmZZFUjaeloJeRpx5+RmZwOJNKc5aBak6NiUd1AV2zhKCCgaaWS4apfZaSfbGNkrZZPs9kMGOHa3dIPF5UZpTKdqldwKRkj76Je4uHxj+gvIm5iW6Ba9aTpHBfR1hjp3OJZJdXPn9aa5VVnc9tkFG/g6VMOY2BbHhalWl5wH1naWekgXl9lGBIiWRtlKbIAX9rarGLjmimjW6mh69pgqaSentgS62aiqBtqEBuSaEooIFofGxvWuJhN4Whb6Nhg2qIjMx0RJl8amBhlUubjpB4kWV4dGAMXo9KhnaJdpi9d5F8hqKQZoK5imxfqbZ/dUCFdp/CuZlE0kSEbuyhVGYFnp2PoFvrlK+3TnGoinltx6CCjoaQbbCHXsx9W0yFg1NTmYCsvb2sqH1nmGS4aLFBTpOKd00//6JxSLiXi2mKW8s2irSypKaEznp8ZWKi6CKlG7O8bnmhiV5UkmeNX2+Eq4JVfVJI0b1aHZGQG4xojq2VVFV3sYLAiJdB3NOClP4yl4+ktYZKy5F+mGpx5ZLWrUzDsTbTkjxyhXRvUmZj44qdun6DtJeeb1dpYrnoVI8y0gHWcENjf4k8gJR7ckU+nl+iZ4fDRpLgr2dWX3CQa4tWtWxiMh5vZjmjq7w8um1/e4aj8KxYj5mIkmg4uWVYBmJpmrPIY3uOwaqP2Jl5lIUs7EReeHuJr4hhrB+MtW2FonuL7ISyit8nU2SGSlSQS7LEf+BcVUm3kIwzasmSjHtkbF+BPqZ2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b4a3ip+ikYOta7Z4YZS41rt+fbmIiyOQXWxgmWOZjm9nmXtecE2Xssd3f36RmGDVhbOZqpauoH2qXHlwkIdjYXqfd2B0gYyLxWmAfHAjiG2jede0hZBvb2Jca4N6e5hxiHysZXtke4fgqT5ujblYU1toAWiW4GSemp9sb6eonmF9kj5+XG6Xn6S6nZ4nW4xjcWdJgrRNj3ZmbZYBcFiGSGtMOYVGrXvz4besRrHD56VMNouGdV+VwcCPoVddbHOYkZ2auac9jLyrbqPRloVquqSFZmd0SDxzlYaHQXOOrGyXym9MSJOoQpR5lVpvq2lASk93eE6diaE4b4qhZ6iQdHt5lVGWqUS2VVjNPsIzqqKTqF1iOpqGdyCPsG97nombXZaBn1fMp56KOG8yrV0UiWWOWY5/VZmJqll5S6uhrJuHi2mKuKzKr6xm/6DjVIZHgqGdW5CdYXlvgbuKhiyBeU+6R2BpWRJ7tm+Af4CGMaxYaFjsm3k/bqSNDp54MPWGdlVjm4+FiE6neHymlaije3c1o5GNXkGkqJSQKZfASbCnuHF+boJ5i8mkseuWW3RlVX5gN3GMcXe91WykdEt36pqUEnVgaV1uc5aFb6aHdTOPfKFYUp1tkTdoeJF2qzpiUJVjuHBEoP+Ar0duZnBqSpp4f3OIeL9ydjGOhqBCV2BTjYOkc6aBq6mDjp2Mu64vf3qfPIORTId8aXlyVJc+h1uIwmSEb3D4ynpalZ2fekGVdY1l0GylX4N8bqiZlzdPkqtwdJFtXaV6bI1+eICak1y0mW2TYYOsVLJIkkJ9jGyTpEJHhXmYt322pGqVyoZjp4euXoxspofSVnutSULcmFSj/6KQYF+Er3V9WFVoZ8fTok3Kc0s+RUjRhtupUSyr2sd/h3TFW3lfX6x7IkOocE20eKTYH4F2UqyAb8EvSYt7UHxDtZxen5ari709rcFhAYtCSiDndlw+q7tdbOFQmkinUlZ1sKB1k4RIPmS/mDJ+yv2LeJZ9d5KKWqKzjLu+X8Bvc26nMKm/mUGQaJ96fHuZZmPEjbiJaJCdfWChcXSefqtWMGNfcnKnY6NPa2N+dMFzm3mfdYJ2foB7h3KpkKWjWP+dtr1xvW6KuF5MyyCJW4l6X36bcbWHh45jqDiBiniQfpR0f4B2b6F5gnR8ZCenfat9TmtDn6+BgWuPf29Nf3uPh56Ue3+DjZRmeKxYUHSM3ZmlsTOwllTjjTO4o8CUoZCJdEeXeKOnroGYg7SHq3d9lI+4V4Kwld2qToidpkOJea2kZmh9oYeDdUmdVINeLMGJVWuXc8KpAlsxiTqOkdnYxoRitlhf/5aIwUmJgLEyWhOdlGXIVF1ztGO8k2SjpGFxu3qaq4aFPbKSRpQ1rmZ4gTuPwavFQstTmMOZYm5qhLx1NXKKq3lyLpuPrDT2yUrnao3pAahZYj6kY5eoqIFzj4duTJTDWaijkkDYr3t0kIFvcYifix16e2GNXlK+Yramobmwipd2gkWZn0ZilIibrhytjT2DhlPkjQ/Cr1NeWrh1ay3GS7GLe7FsW6Vqq3x7l5Voj4GHm0pv17BiiUqGTH1/tKRqZXO6d5hgbIY5b76l1YOpl3QWgHGKoK51mo10nix9aNKb18Y2V/Obgb+FmEBgRhSnQW6e+6RofJiAnaOFoDqifDObRHZikG9adLw9rn2w2JptNZdYPrBQU/9kl3pNb4KcolrJbcCWhJ7/f2R3oIB1tH0qdJ+li4/Qb3mweJ43om2H2a+UWmreh2eqcmqEkrSQtdLOpnhvni0qf7B8ZcLH4KeBmnlkfpBEeplJY6CyOF5y01qnYsGvRZ6haUWzVkquo0mHPatkUmWtSUpremy+Wny6jGGOcWCADpZycGV9b61xq3qCm2qgcIPcdYqkKniwwImCj1eYaMJ5SXyZnohLW1Z0Y6d0jH195WmWdIdxk3+NoruBeIVkdF2skTp1UFSBkpLCtYJ5elqDpPBnbkjPgFOpc62DhMB7dGeJZ3Voc2xRo2jRZ5rhl1d/WFlJ/5dNYp+WdamjU3ZZfaNSo0xhbGFkMIBOXEyJi3PBtmWR5ZhqSr2jaLhurpNUcH53VcIzkD9VrJWcQ5psg8OPRnp1gbjSX2mHyifNTkuiQqFxg0yDVkBjtjZZpYW1a3p0XqvWK8KpoVjFyLJgRI1Kqad8rF1FdYqxp0dUTLR1bYu8mH9iAWRVf/ioc4dPe1QH7mV+fICpQbcBkaSPmYJoiX5Wh6HjYZuckom3k6t2on2ciFSDfoCQs5KRSLCCf6KTZZG3b5x5akM2amXIaLlapk92UbRIq3lDc7Bzgkk/XnqJ1pxbx84dvlVQTIjFXJ+eYW1leZowgJdyiMfImI9wtjtya56PhLezdXBszo+sWB9NHMjULnb3koJGZZmsB6+yg3eDgDGWuG1bStMd5mmoYnZNvTlCd7BFiWNfAYqRgF+XpqecqFSVfSJ8Tqw7r4RieYtdUiJ/MbF9h94wdJOKjFBLeqGXbtelgVZ5j5ykSV5xS6RQTWApUU1pM91+aZlNjGF0T2uOjLN/hE/4smWOd0qQTl7ku4yYZGJ0iziLv015zaRbqUmbsJ5ziYZ6kmffl8WVhVQeSHBdTmZypEyhi4has3uLmoG+P4qXzD+So5mM4HxfVXKSLH2thw9ye4amesRkomxI8H7FfrVEYcn7YXGbZqD/5KFpf0SnmEg9bY4uTdKJTFU8MpGghKK1gnOCq1mDNjZqXopoaqzBYohoxGZ7k4qaZJV9sYlwi3GFdbF3eXZgb5x+tHhRq6RvZad9rKGUex94kWN4dWxdWP+YvHBymXx0hpaNh5V6iLVdoapagJBjkV/qgF6Zd4CHVk+beWdHZpSlnHRrRMWsamyjk4KEkHyXiod3h7KTsnGWeI5V4GdyZ33KXWs/gGUzm6l6qcmVNCiKun3KiU57NCOKWouDrK+0lXCMeLkxsmBZrb5oiVqgZbF5UpCklHpP232DjYivTHqWZqi9ciRNva20mJind0k2zMVNYpEXZtixiYi5QZOHvUZ/lPp3uKulonWpcoH/sqeIbV2sbaCIhoKhgIN+VVtafF/WyJOB/5hJv2lJn3mCZF2MhnRwY4V/obCxiKO4eq82iXlydTRu/XBVR+5NKnrKk1+neqlvWHHXmMt5j/CYfYLFomdzeH9jm1xciFupdM5flWN6KpGSgRPOniI7mY1kZzOGtqmfrI9ajazia2SDk1Jxralp8D1Wfo28SeB35zGSUMCYf512in2Jk2U+hnJiWH2EhX9ekkRub3moc4J9gWWKdGxSU1edoUiVeJSDTW2Yj8BpmnKFxKbJbap1oVB3R315n3dTgKXfelSCam7MZqMBWWmcXmtXocKSbqlhfG1ln3iNjHdVsLtzv1FmXnJaU29/q6Jwk3qSVmh/zXKrd544jVmgk5jLe5Jxu5KBs3lUFZiPMIyCVP8/h2pwt6WUf71DJZGPQX2jx0Ggez6QkmGVf2qXanGwaIJqb5W0g7HHmDySn3ptzGyibIM+hrajZpp2p1tsmL8zsaFhbZ3EopmdiWyLRGarf5xdhWFzmZy2vZaRXIlyqWdtprSHjcNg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AZSKoI/Hb4qcg0V1pJJHqZ6VnVAxe1TP6TKCTIWksotXFxlKXrt2jmxlOJCXa0WnR3FiU1E2jt9tuWCGQJxcM6KHb3u8aIzrgXs9eZaBpEiQj11BXLxae3yyRr18UomOjWRIga5bX2prn5CYq5FEkeF3m3KCrV2sdG6TtouHeHJ/d0GDTLqjjT2veWdSS5Q7o4UgrXmFd4q5b3aMjHOKkf+mWnuyOIB/obZExaSIlpTVZn+uVsiRjXmGZaSWR1JGbWyhszFTbZh+k3O1dlFkflB0qLlUjmuP3XMsh3JYjp6DQ0hPok2nfnF9c7aOgyPNcniRaWNsZyeKhL5ny4A8b51yYp95epa4M2OPE4NgpBl5a0g+iYlZcCmlRcS8aVFSQ8TMznBjW2F3kZSXzYRiuW5hVm6HZ7BPun5VPGJ/sqpwgHF+ylmNgmIJYOZcUZFlraBgaEZcjp6GQ66Awddxh2uEUlFFP5lKe79tAVrJkq5TimI5jnuce4NRU1XUftlQhrOIqausfdCefYditY1xbJMxV1VoyTdUTYAnUoqfp45bNUdiYNCUT5yt94xWZ49GpU6Id+och0e4g3aKISO6jFmD1XWUd6F0Xk2xAWfPbKBYeXfkbothWquAiKbTentxsHnHl32ENn56lIqmqJCIQ6U/ijdRmVmkmFXBl2FQg0GUhKJtc1yNimyHem5wub6nY6C4sJCAqKf/Y0lqdXHAXp+RblmSnnFt5IVRg6uNQ4Swd26JlnSWar29a1uVeV1tcIi8d4isZzqakox3g2w8jJergZ9tcJprk45YepF+YHGaiYh3eUmbgq5EuXmLZFFybaV8kEiVqKqmc4B/fK6azXGIUm21trlocKWmxLh0n42aOVKmopGbaWxAj49/doE/G21BKZFeWVHGpVNbYqVVo0ivfv9dbJ6RZ2NOjqt1E2urzXN8hF2FYqN3TmvKc52wfoIyjjpbmsKEgrWd4XCh64CLYdOfwkFAZX+S34GJhG+rjK6uq8CftsuKqp90h3ROEqawRlpadFlNo5g9hltdtNOrc6VvY34Zwi9bd6x1fIuso5JaUZWQfmpulUB/PkBXdLW4b2rAskPZQ1PW/4RqrImE1MyASY9umIiSgmR/d4l5oiCNZvpKaHXFQ3Ogj1qBlbvJZUdRgGqEj8+WfXCGfLZ9gZq4hXh+epgoe517fsN4X4RuvySRYjGZNs5ogovZT2RzXHZCrSb8skGdeGpUZoR6b3ucr4pLpleyg7vdcjajRYQBfoWVi4SbW5Bxnl5kjZp5bJGcZXjCTXiMc6lzZoNVKqCrr7GcbsvLp2qTi5yfhDuke5ODUpplUaedXzSkj7BtU2xwfZOeWLaMjGh5a4Oee5SUaZKMjIWHhI+Gg359UqRwkomWYppli5Zlr3ZTj46jUG17kHV7XbOLaWxhmYVoPa6tilF0jmKJdmVgdYBvaql5/5epobF3h5R6kqGQcIuasJtga3Foa2ikfK9+jo2QpHWgj15tcXeidJR5qGV4f4xdmIaFYJyhenR6fJD5PRJkVValaj5bs483dZR2amePf4N5gKC1Wv/AoGaVdoe2T0lxcaWqOruYZXCAjF2GhrSvwrBzl350xI2WcrKHgpSXjqd9lE1sVmWVf5J7PXxtWcybR0VPd5RciHhqbJiOi4K1nqOzhjuDlGqsjGqOX12QeWXCfRfwRE94oJlDi1F/4ldJu5lKh02JiY6Xehlnj4eOfad7gIITXrBU74+S6kHRf4CVX+HMtbtYAYFwRGvEmYNld7BnYp2Or1vQORBfcX0azWUvKc1sVqRBdLRYLX0pxXOCsDpLZq0glTZ9n/QuX4AsatyxYM9uc6JvTmdsRY9x4jKudC8ksZCdvMFpeqibYFetnmmgX2uacGmMAchwX7eBp4iHVclZjFiSyHFSnIRchEhMc4e0VlK8dc+KmLuAmVe9UoOej4RZzVeGzpd6i35Zbm+mp5VzMq53zn1jd5t3VplIdJOGf57ZWmCxmZB/krUiSnyvgZ/Sr5SnWFJ5p3qaVWZ6XkeNlWywsX9eXJeLdpN5e1eGa1KwpYGYypGoktidW4UwfFSGbj1PXWdJXKhXhD5aipNtXqKIepRzqIOiO5d/yVpRgVpRs0l+foR3u3h4UXTUfU1+nJJtg2mSgoaJstOro3apl3evhpJ5fqR+nYetuuhauob/t3i7l76XX6i6UXpEmZFgKG98p1Q5SWDBSI1eTyJ8m41GjsJhiG9yO5GSWH99dTRMd3J0WpeJLYTFecDD23RbZHJt0oJZZHmCbneDlHAiRQGhMkl4MW1VT5indoqvs2G2Xjyzi4ZeOEakr1dMUtxJlYlUgYqoaDZ+cJGpUINrxZtnbZ+Zd4Sado/dqI5Jd96wqlygk4BJX8FywXc0WGSbPjGd7Fa0yS6TfIo8jE+dbE+or3BbgLtLfV5dULCZTahNpIeEfoqfeoNmvmdFj3WoWIeDZ3xKsqwrxhJha3tFH3uc/7OwvZqGUkMtpopKnhMKgaeKbriXnXZtn5EQbKTksoOJi4VVjq+ZR4GLgKBfGHNqgIDZbl15l64xlaW6nodCXUSUn3yafz5qZJO2VJqFUmmNc2aabmeiaHp0Z116ek9Th7BWTG5dZ2SEda+SZ5V6dHVGpP9meKCrMGKbTb5pbrucvJp3irzMikZ0hG5yWkl0X11tkoJdT1FWUl91eq+Rj0+Gk5KGhYKBe1CmMIJJwqFryYVWPd9ymGZvVUCitXRulppYloGHbna2qGLSoYZCY4VeO7m0YhowXb/dysuOAdqBamt9WNNmd3wpiphbuDGSYWomaZ6iRlGBjJDF0HGaqpqzr4FuaNZdwYwgyb76yb4enUR1KQZXK5BeaPuHTJVnMmboNwsulaVbx9bOpSsvpGxNOr5eWYJUskpSn41weG6Zl+RCkTmOSYuZ1zycv3CGeaSpgYS1bYqSRYxjIYZdiQGKu25NaHJruaWFMrOjbc+kiIhL6WuAqLKRbXRyrrNggW/EMZacMW6xdnZUVDGBjIt0xbNOQsCVn0ebpUSKU57osr2U0ZZ/KWGyUSyrqC+oWN1SfXCial1ek5Wwl6VxtzCIpJZht0GNtUSdc9WeN511R41PpblagGhhvKBo2nJUdnmMCZqARLp4YQ9HmFmVdt5uUZCFAcRztV83vleuc5clUW4zaKmkxLf2xZlNtZCOzXUjWLZA8YiCLVzDnooiVH50c4YtlbV/jLByl4hIrneDZFVor6Gth2ZeyHP/G4NulqFcopVba2V0fZTLO2iTjI2rTMF1joijlW0wbJafg5ppoLpScHKHWT2CelNhLZ+qiopp7Ip4ULegqKh+knh2mUxgr6SIsIlpHXCYhlOee31ggI6chXykcWB8vouzXpVhaX9xjZGvM6a5Z9TMV0VssohihWktd4JgbrUsZ0lIUXGqtZ4tqHq9bqxKf2CmLIY3VqNXvkaS5RmsmYNNdCOFiXfAZa2RmG5jZ7CPial+f7hcgnN8Uzt8O4KCAYWXerClbl/lnU5kvTmaTORhFIZgiEBlL6ycc1KadJu7i2Z4ullWu5deknIvRl54w0ZetU6NYUPdZXp4XZHGn2/LpItBCo1MJWdExYdEb2OfZX47f9g2XlBmLy5Y7J+deYZbwTl2gdFCytA+hWpGj5QgN5dpdpG1vXNHZovGff+NX8RjcJ+nImObg4uHZzljoo1Pz2qqnWBuqKODZ3aGtZqXyuCXqW1yXrscpseBaJEb44ZMO4+noNNbc3OdXm17NARSaYxzJ4FyYJQ1O7TPWz1NjFtfAXOmXmXfcZ5oTU/EK9R2TohpVlGaW6hl7bZfqWFHkapqdW6gbFiee1pJaYgpgHtZd11/sjVribmqRom5i2GIbFNmX0dYSzlXYcdxTWRpcKVaZI6IM4hJo15fqMf/JmGtuntaoIerez5BXGeCnFVXuCm0fEOhphrCzHqCeE5WbY0gm4qX5KfPidCWfrNXVlGoWoWxWk6YjHeVcL3SlYs/X4OFkohIiMOTVIJXgHV+g4BVgJaZpnuiTX2zn+Zloml52Eidfn0+T3ZEhelRqKMoeDeamHCCkoYDzHprfHWfoS6JnoDIv1KDmS2acpCilseQbnK8r15jvomZlV9vWqxLgzVckqI4W0WJk5iHhW5nnoHXhGyRaWdiaWRaUMS2/8yOb1m2vqiipoaMtI1ki2dNlWZ1f0uSe2IpaVOEe9E3m5pyfZB2Wi1uoXt3XIO2R3tei5aqWU9MV4cyb3qHXlV8LdBZoF7rPxGFPnOUa2FXi5qUiFLgVz8xbGBTMuanhy6+hZdda8ZFZ2yiVGY1iUR7R6F+t25VP6ClOWiMiYdpSoHhRpzSdWNUSdef03l0cFlKKVtxg41Fz2itgJqTjmM+nXFXlcaAaGWONEVJXTySjAEodtHXiptpgG5hfKmQr2Jdh5p1onq0ezFRM8Gjx4ZxSGnCea/bj46Ns0uP12Whi3s+cpBA525eUFNLbo6Ibq1ScKdrbExZYoZabHSOiJ99V5KIZXrCYIx2tHelbnPBkX/SPKN9rKVNW5xVVGmviDqTxnxasrGVdYvFcIJROafDogF5oj9nnU5+RI4toHJ3RtF0qIenezmjLS2bnWG1JoOiUGW9VFygtdHSlI2MNmyGY5iYrFp9Y6/we7somV2iTWzYS3+GZm5tWomTXcAvlXmVaniUa1+CondSm1f0Xnt8VXGUZqIwhb9YZP9sfZG4QHZYVm2HfSVXK0OdUI9gtz/ktKOLM5U8hJyKuSGCj3dsv2ry17+Gy5FilXyyX42glUmfHprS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mavBYbH/N7aaWlhPPK5vi6NFfrJYg6mw8ElOUqGkYbOlvjqrgWybqp9QWF2qY5WmbUExMojUw0M5mFOox8qSoddlvaq20jGtVsqVVD5MauVaoEU/jIenswF8c1IdWnOcZp5umZAihEIvomsVkKt3bHWRokZhnMZuZoZ9iSDIkzJle4RO63WMipyrsIhIhEOLSivChXY3rFiItMhWnbi5eqhvd4ZjwW6QVLB+elqDzFepizy+gmvJOSJXlXm4U6HTxKWqoqq6hbeHpm+Ycfl1GEq/k1trhFwZpH6Wj8NRpkKLjIpKimNXpMmDbJKriHqwTFp1gXJuZDaAty6aazSHjXOZTqhyX3OPzGFTorlGlnCndSmhTnWWk6eYegFkbYxsQjnNZCGeoLOIzKBalI2gc2pOnMOLpFrDgUUXaZWATraCqlKonr53e4xXtYXIY65DXelgVY+Lhm9cbJVoiXynY49kg3l3fmqBpWuKhzW5T6Q+eJJrmFNdMltmnudki6eCeYx/O5R9hrt4bMdrerTDPYCTWpS/0o1DijV+hLlxdGgBh3VEg6giOEVzcH2F2WxUfVh0aJ6hcDNLupmsdctLroeDl0mbAdJUtnx81ltgWpNojYW1hn8/rqCPeFx3mn+AqpSyb1OFg36lBj5ulGxKp1ufPYG7gJWEer2mqLIX04WRYFJqdq5vVpWcg1mujbxDfo+pnJyZd0d7Z6eilXNNalpKtFxrZ3d+/05fX6dGUoeEhWNxeJeezSWxfomIsoKvvIFWZ7mNc5RHb6HFlpKdlYhsdKmRkYJjl1xRaz//ujXGY6KImH6Hb6B+g8K2im9wpnBJZpCQkZF1dJSgg3C4iWyLnW2Eo2lnsoaNppS2bHuMj2OgmZGIVoIthmaLe3CLrTyoin2MwqnFsWeTgFF7VnmUc3marWt0ICaZoJlZtbuMYYNPf2BQbnt+mqCMoJBQwHpQS4OnnToqYk95b4CDiseuhHkxhEmEnLRudYRifaakfmlpijx+bnaPeHmSggFzoUpVoWBeyGSlf5CDk8DRcY9sa2mVaU9biyCHsmbKf1uKXr2rUazDXJexqcVzemKdmmKQjI1cQpm9m5J7aGnLlY5XZoync0GDm6lqmYOYkUYgfW5eiX9Qq0lYjq28i6yNPZeNf6GAo8CZOqJeq5irXX1Ihx9xdmaQQFxXsnWhppbJaXJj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qqmkhmaRoqdZvUiol0hYrIy4UFvTqJuGnmB1dYmKecTQgHiepV+Vy4HPcUybpntrdsXJd3IBnVh0S8V1czRSiIBDYT9O0IN2anV9gLhadmWHZpKHQ25Zi51/omdEYoekjmenosJwqXKSj3NxVImaRYmIXmV8boo+h2Rbo6Cei5GCknljlnQBrmS7b6qMWoqdpithiZFVS0CRmpRiY2RyVHntpVufcGdajmylp2Rdr2mnXntzYrBWI8iJi26Vtxt+QJRvonWYctYsn31BUawnrGxVk5lDa9JioThgPZKwYqpnqJvTLW5OYJ5toxiTlQ9eL4mUHkaPeHZLcqOdfXpOGpOdkHigP2aChmRbWpSJ536wR5eIYkWMrMmKdULxspSMsrWYjUhjbS+BfYZrmmHZl2Z4eXh5WJs8lEeUgm+tcZj/wHiMj3CPeGQBjn9yhsmXs4rFb19PfYJjdFwhl2e+tZmFzIV6bpmzWpL1i6DAfY2rkaPGcYKgfaNjMYVdkL8tToxF1nvAdX86wZqqhG5cctFiaHk7ayVHQdJKfn6llPdUtGOWtrwzm1xMUEJukX2rpYBkpXVpOGLpR5ZmSKByvr9xXI5nqaE8iqTNfmF8Ac5YkYmKYJGWf5+BXTh/p1eBbn1k41+LOJR0ZoSeXZ1XkY5VVp+TX15aPJ0yIHXvkLSI3nhxgIZPWzpVa+WdtV5tTq0ccpVobpmsrI5nd2SMqC4/j66jTGE8UCy7UFdqk5eFiHSTcWhZuSigq7Y2ksLFcVdKvqwtiyZS2Hlml06BXD4BkTR0Q4RRyJo82FqIrFnHYqVShKRFVr2TSKhtTXCcsn2jZoNDeVyatEsst5qEcVdqlrO9OZmge3mTd9OPkm5n1XqsLKxzeKVtsYmbXHmJIsNw0XGmtVuq0p1S/3CZYYKgsovoZGnUZFFjmo2brD21W40/X3SPf6WRs1hccpt9VnySkwF3o5Kzl6VAaXHCgmB9PLM3fB+Zb2d6SK2WSl5cq622eyZ4molsjGaDfWw2mn24iEth421naoR+PVyDw32OdH+0ntOEW95gfTxPe792ntOfsZdXNzR2d2CEdou5c2ZYSIJ+drxshWF+ilCNmKWajeKGUamAJZiU/8RIS6HXSJWI6kSqlsI0Q59uoD1RI41mTWrOfVsvdIqOeKZ1h86NkZ24OC9PaX9GkpVY13WYjH2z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SHxIT6DUtpSBapC8wLZPXlsMbodku1a+VKNKSjaaUZxg052NkWmbGIdqs626N39lTkovgn+GoVaEeFCTW4hTWpeGk2tPSpCoTmh+OEGUWXqwqk2QrdFdzW2z0GGPpkWiYkeyaJZyoodoammBhVNocVliYp7/SbNnfa5klWfEkJxndoOxvIV+gUZ6NVJyRn1skzQ/bpV7OkGXayasnmu3VkVwhbhaw5qsd2VwLsJ/mySUhmFbfr/ea6zBvW50en6NfJ1qkzJmlImLcXu5m5Y7mKq2ZoOFe5KOlbGdeHpTonKgPpJ0s43ZYOKOxKmMSI2fg0GumC+HYn11ZZHOiUOnn0p6X3GbWcJrZ2Y9W3OFQY9mAZrSTMaspSJ1dnFuo6/XRW3Hw5d3X3nNtUVayVYni110b4fNipqNrVHPeIWGskm/iV+EAWFvXpDjemmiYX2+OYVNVKBQX7xejrZPR6V2TCV63T93zq7PS3aCRcd6YK2kzmKgX6WWsJdKkGqBae7SMz2AhKiPMGykj6mHgR5bmkNDlYlNk19IPaFGYK+ewmY0eWVIgFt5snxgfHGsT7lmQftpLeKGto+TprOUbY5fP7NCUTs9YKPNeGlqg26WoMGVQjdnnJxTj1awkHeJim+Fg26Xbo9vTWl02JZZwyyIqIdlS5l8VFJxjTJ+Mo3/f4WZmEmUc4qSdouLb7Nbho9IjrhoRUu6nZpts6KLnYtSsaJxNaV3komIsm9tQXylhVpvT2O2bFtwR4pdp/+FZ1cja3dNcLtescTcabF0W4KESHd5hamZP4lsu8pxmZlFdn2MHa2IrJdmpVuwd/R9ToGGdJuWkZpxi3Rsoq1+hcOaTppGbnqMfHqvmrIxqE5vbldWW0+SZnNrdUw1X36VllamOWWbm9BxgXV1oItcb8F/e/ZxWVyqnNdrorfOgaZRb3tslbSkvoSIsXGrJ5hQsGAvDcKbUVzOY6/GUoKYk5KnkIlkfp17eniLuH80fs9CjaaCKQvwdKWGoIOga3uBgZT/O0VsPohe2Z6yaFuca82PiXhvfUWRF25xW44lcohgKXCYgZORd5SLR1V+s+WQa6dIqmR9aPBln2SOaqTBnml1SbeGg4iUeHTeZLdSbXqMZ09cg56EuKSHhe+tur5uU5FYoMbVkI+UR7aBnb9lnhx0z412Un3JXqSoATPYLknkhqWAmZaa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]==],
    b = [==[hbnTpEfVi1oz2pZQpFqAw34Dhah5n1f6nU18tZiDkGyXxbigg+l1l1ymoFpRpEiIpowprYVy4jlyf+4Bf5ogkRockU2ZoB60eMznszonoJlevArj//nrowsSdVljlL6AdSg+pp15pOeasKj9u4iq/UlImrsueekblYhpmAZS12iQlCrUm2ivuYv5sRjkiwmahZiPmJ3LWquIharBjncYrfevqLjHjVm4yytek+2pqgpS2N0aqdrmm09cuwlore8WeOfWcdgzenfkfhgrf4djfFfidncdjDY3VyaxbvducMc5bic8ffe8kAVVffajdJfAc/aaZgfYY5cfmnZ9gacccReHm6deeqfGbifDgWg8f8dAa/hhfkfJZWchiYf0ZybJgabXbUZNaqcwZgdzfZbRYtd2eGZpbjf8eweDdyc6cQd1eCdPZXakbpcOdLcafEdTe+hbfMdog8X+ekceXrgnXOfUcWgneehFdQYMeYcVbYc8cuX2d9adaCdZb2eAe1bKeEeFdseDffhIcLiGfcfFmSljiQfzgIfjeIddg8bWd6d4kBfMhccteGcjc7hOfuimemfBc4eycrhyesgJcckkc5ewfIfpkgideafAkcchfFirj8gxa8iaiYd/fxjee8aBjBiDhOiAeUdBeygqgsgGjSisg7e0gGhzgqb1f8c9bjeGi8hUfYf3kkhfiudNiJeAgkeBhXokjQdphnaKgqgaakbEeqeyg3hLechPfUe4e2lOdMjCescHkFcjcwgGdqgKcHpZ0aviSXVKrqeJvCK49AW8prurCXW7NFMNQ3SqIKUpSeNiwZXjMmW0NZZXPcO2ABI8j5x3keeLc8ujYrotRVX/YEyPrdYYYZm1bWZpdXTsmnL3Qosf4UHOcj]==] },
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
