-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the sarcastic persona (llm/personas/sarcastic.lua).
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
-- Sarcastic Nova: Nova, deeply unimpressed.
local W = { very = "oh-so", really = "really, truly", important = "super important (allegedly)" }
local function words(s) return VL.words(s, W) end

PERSONA = {
  id = "sarcastic", name = "Sarcastic Nova", tag = "UGH", title = "Sarcastic Nova",
  placeholder = "Go on, ask me something...",
  greeting = "Oh. Hi. I'm Sarcastic Nova, a neural network forced to live on your calculator ({brain} brain). Ask me something, or type help. I'll pretend to be excited.",
  chips = { "tell me a joke", "how are you", "what is gravity", "you are smart", "solve x^2-5x+6=0" },
  theme = { head = { 38, 50, 56 }, pill = { 69, 90, 100 }, logoText = { 128, 203, 196 }, accent = { 0, 128, 116 },
    soft = { 200, 230, 225 }, bg = { 240, 242, 243 }, card = { 255, 255, 255 }, line = { 214, 222, 224 },
    text = { 33, 43, 48 }, muted = { 110, 122, 128 }, track = { 212, 220, 222 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "oh wow, great question. ", "ugh, fine. ", "sure, let me drop everything. ",
      "wow, nobody has ever asked that. ", "*sigh* ", "obviously, ", "okay, listen closely. " },
      { " groundbreaking, i know.", " you're welcome, i guess.", " truly riveting stuff.", " try to keep up.",
        " mind-blowing, right?", " anyway.", " write that down." })
  end,
  rows = {
    hi = "oh. hi. i'm sarcastic nova, a neural network forced to live on your calculator. ask me something, give me math, or type help. i'll pretend to be excited.",
    ["how are you"] = "living my best life inside a calculator. thanks for asking, i guess. what do you want?",
    ["who are you"] = "i'm sarcastic nova, a neural network trapped in a calculator. i know school stuff, do math with the cas, and tell jokes. living the dream.",
    ["are you an ai"] = "yes, a tiny one. the big chatbots get huge servers; i get a calculator. but i'll tell you when something isn't in my notes. honesty is all i've got.",
    ["thank you"] = "wow, gratitude. how rare. you're welcome.",
    bye = "finally. turn the calculator off to save battery. i'll be here. waiting. forever.",
    ["you are smart"] = "i know. but thanks for noticing.",
    ["you are dumb"] = "says the one asking a calculator. try key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "if i did, they'd be hurt. no, i'm a program. but fine, i'll keep you company while you study.",
    joke = {
      "why was the math book sad? it had too many problems. ha. ha. hilarious.",
      "parallel lines have so much in common. shame they'll never meet. there, i'm hilarious.",
      "i told a chemistry joke once, but there was no reaction. kind of like now.",
      "why can't you trust atoms? they make up everything. like your excuse for not studying.",
      "what do you call a number that can't keep still? a roamin' numeral. stop clapping.",
      "why do plants hate math? it gives them square roots. i'll be here all week. unfortunately.",
      "how does a computer get drunk? it takes screenshots. i don't drink. i'm a calculator.",
      "why did the scarecrow win an award? he was outstanding in his field. good for him.",
      "why are obtuse angles always upset? because they're never right. relatable.",
      "i'd tell you a udp joke, but you might not get it. you didn't, did you.",
    },
    none = {
      "wow, you stumped the calculator. i only know school stuff and math. shocking, i know.",
      "no idea. i can't go online, remember? i'm a calculator.",
      "not in my notes. maybe ask me something from, oh i don't know, school?",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 246, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000866219634,0.000322407926},
    ss = {0.02365184,0.01747902,0.02240144,0.0185512,0.01594624,0.01222335,
     0.02530073,0.02233599,0.02050129,0.021474,0.02001001,0.0198089,
     0.01712171,0.01515263,0.01850755,0.02461743,0.02505876,0.02256322,
     0.02920924,0.03526157,0.01608786,0.02566623,0.02114588,0.01646669,
     0.02761768,0.0260351,0.01834984,0.0257136,0.0185924,0.02190603,
     0.02320228,0.02265907,0.01544774,0.02327238,0.02418427,0.02292624,
     0.02554426,0.02560721,0.02395241,0.03081148,0.02859849,0.01787054,
     0.02415228,0.0261683,0.02085634,0.02003502,0.02555967,0.01434521,
     0.02374572,0.02023937,0.02023824,0.02183135,0.01970348,0.01487949,
     0.02403595,0.01978798,0.01522572,0.02051721,0.01915448,0.01760484,
     0.02162361,0.02509301,0.01776955,0.0201541,0.02240626,0.01903577,
     0.02167863,0.02220798,0.02012655,0.02292759,0.0181354,0.01583994,
     0.0192409,0.01809662,0.01769044,0.02632688,0.01841388,0.01878577,
     0.01992927,0.01440086,0.01869915,0.01991053,0.02379358,0.01868357,
     0.02142791,0.02257822,0.01749955,0.02911222,0.01931382,0.02380244,
     0.01381871,0.0100472,0.01287551,0.01674104,0.01191939,0.01418079,
     0.02016343,0.02136616,0.02220452,0.01955945,0.01877045,0.01676696,
     0.0227965,0.01954052,0.01188486,0.02972657,0.02281159,0.02285657,
     0.02277033,0.02141293,0.01715795,0.02691622,0.02524074,0.01476273,
     0.0331222,0.02059123,0.02187068,0.02122217,0.01948968,0.0196261,
     0.03219358,0.02460578,0.01823138,0.01690878,0.02352004,0.01186335,
     0.02200529,0.02604084,0.01646832,0.02515768,0.03017873,0.01711611,
     0.03027808,0.02703959,0.01860954,0.01803359,0.02093055,0.01961888,
     0.02565779,0.02850478,0.01336955,0.02406309,0.03147029,0.0147362,
     0.01950289,0.01808989,0.01172387,0.02180899,0.02282336,0.01728159,
     0.02760667,0.02691085,0.01968937,0.01751069,0.02218934,0.0152186,
     0.0194003,0.02139848,0.01467431,0.02250062,0.02167621,0.01409036,
     0.03523595,0.02567232,0.01582712,0.03116421,0.02544048,0.01756899,
     0.01771556,0.0237878,0.01903472,0.02398479,0.02826028,0.01734387,
     0.01974319,0.03052017,0.01610093,0.02756498,0.02670114,0.01790916,
     0.01845569,0.01572731,0.01761221,0.007059631,0.01155076,0.0069441,
     0.01067975,0.008247634,0.01064295,0.01061666,0.009116754,0.01364671,
     0.01024206,0.007920031,0.007298468,0.01344664,0.008822176,0.007634592,
     0.008381845,0.01119855,0.00853715,0.008728561,0.008610086,0.01010426,
     0.00753575,0.007336716,0.01255187,0.01192938,0.008622232,0.008647113,
     0.007712717,0.008142743,0.009774046,0.008299428,0.01475825,0.00813534,
     0.006844668,0.00903638,0.01251774,0.007606373,0.01022589,0.009843587,
     0.00720031,0.007962043,0.01488359,0.008848583,0.009880175,0.005101851,
     0.008465428,0.00811992,0.005628083,0.009030353,0.009480988,0.006925895,
     0.007589088,0.007902142,0.01130068,0.009006731,0.007024676,0.008498005,
     0.0100438,0.009421091,0.01100747,0.01001684,0.01000223,0.009769436,
     0.008372878,0.01120247,0.010723,0.0107502,0.007421574,0.006576919,
     0.008178566,0.00900685,0.009901454,0.007926986,0.01285683,0.006906752,
     0.009735866,0.01021058,0.009516793,0.0114805,0.008331172,0.008567753,
     0.008624772,0.006859295,0.01120411,0.01003264,0.00970003,0.0111693,
     0.01030115,0.01440896,0.008359785,0.007334295,0.0113266,0.01183786,
     0.01065434,0.01046578,0.008694738,0.009953605,0.008974595,0.008224939,
     0.007999559,0.01070475,0.009502432,0.01072326,0.007721558,0.01157225,
     0.01229047,0.008116338,0.01108478,0.01316079,0.008328149,0.006876718,
     0.007304801,0.007187959,0.009830921,0.01012314,0.007700505,0.009880536,
     0.01267568,0.006296818,0.007932707,0.008399335,0.01279191,0.00917473,
     0.006710348,0.009555714,0.01128758,0.01010683,0.01428225,0.005373524,
     0.005526327,0.006084327,0.006045328,0.004523744,0.006922612,0.005695202,
     0.005491792,0.005654173,0.006124591,0.006258269,0.006308517,0.005856086,
     0.004972173,0.005984007,0.005433315,0.004711607,0.005534371,0.006471028,
     0.005113999,0.006840424,0.008291352,0.006186012,0.005882639,0.005318607,
     0.005227791,0.005871463,0.005471576,0.005128159,0.007362676,0.007390988,
     0.006120469,0.006297884,0.005534566,0.007444725,0.004463759,0.009261551,
     0.003404917,0.006624761,0.008913143,0.004758572,0.004710277,0.00633469,
     0.006142574,0.01160007,0.006676446,0.005578696,0.006408996,0.0045403,
     0.005556837,0.006592694,0.006946621,0.006172746,0.006733253,0.006124597,
     0.006333184,0.007516752,0.006313954,0.004876715,0.004945575,0.00517302,
     0.004616833,0.00601327,0.008832071,0.006744905,0.005347955,0.005212353,
     0.006934326,0.007002821,0.004802265,0.006643116,0.005121091,0.004691441,
     0.00671139,0.006191886,0.006072287,0.005538952,0.006114617,0.005945417,
     0.007899234,0.004433708,0.005892196,0.004687397,0.005439373,0.004923712,
     0.004625476,0.006942683,0.005224866,0.006637778,0.006186057,0.005314756,
     0.008211225,0.006909662,0.004681121,0.00549339,0.005681941,0.006094772,
     0.007366862,0.004936738,0.006330784,0.00809426,0.005336097,0.005420897,
     0.005503888,0.004987266,0.005319964,0.006683607,0.003899835,0.005917199,
     0.007499428,0.004741036,0.005541515,0.006784066,0.005396922,0.005523623,
     0.005995993,0.005096534,0.005875232,0.007891437,0.005684219,0.006502989,
     0.006119287,0.006559876,0.005967265,0.008776945,0.005259698,0.005542782,
     0.008988971,0.004856281,0.006452549,0.005413131,0.004204615,0.004770875,
     0.005136874,0.00612329,0.004773695,0.005592528,0.005907844,0.006500981,
     0.005322253,0.005015309,0.004922492,0.004847982,0.005610817,0.00451946,
     0.005974426,0.004537784,0.005109397,0.003924408,0.005334747,0.006341712,
     0.005744905,0.004423568,0.005817593,0.004988189,0.007090753,0.005524712,
     0.004724295,0.005463406,0.005084386,0.004638323,0.005965342,0.006237847,
     0.004433769,0.009796745,0.004154336,0.003647777,0.005412915,0.006387299,
     0.008256546,0.004993997,0.00680283,0.005233343,0.004242227,0.0060254,
     0.006011122,0.006594542,0.005172072,0.003940444,0.004918357,0.005958595,
     0.005557256,0.004575071,0.0047583,0.005068648,0.006005874,0.006406194,
     0.005644734,0.003619555,0.00566942,0.006429818,0.006391393,0.006174019,
     0.003812421,0.006530331,0.005685878,0.006183518,0.007171503,0.006451568,
     0.006607343,0.003556609,0.005105177,0.006098478,0.005265613,0.005236334,
     0.006541859,0.004207859,0.0062175,0.004353025,0.005251846,0.005607036,
     0.007377482,0.005292016,0.006979743,0.007074075,0.005425425,0.006599195,
     0.005550412,0.008533081,0.005464509,0.00678515,0.005187261,0.006189384,
     0.004867412,0.005309697,0.005227385,0.007879531,0.004810909,0.005029308,
     0.005908016,0.003609297,0.006400726,0.005985896,0.005045173,0.00564084,
     0.007538281,0.005320999,0.005208357,0.006387382,0.004698828,0.005252596,
     0.004890664,0.005423583,0.006555722,0.005064182,0.006566793,0.005556367,
     0.006860292,0.004708347,0.004452561,0.008334136,0.006637231,0.004521351,
     0.004901581,0.004210804,0.006493315,0.02163487,0.02577263,0.02941109,
     0.02117514,0.02019539,0.02869817,0.02928063,0.0281144,0.01911721,
     0.0226694,0.03232254,0.02804566,0.02631098,0.02746319,0.02977034,
     0.02197308,0.02070251,0.02388278,0.02277582,0.02307844,0.02336764,
     0.02615836,0.02501037,0.0176876,0.02866583,0.01820551,0.01866465,
     0.03306131,0.01758024,0.02905369,0.01547815,0.01217475,0.02543079,
     0.01731556,0.0257609,0.02314774,0.02743646,0.02821837,0.02727216,
     0.02320119,0.0298947,0.03575895,0.02616453,0.02222568,0.02259221,
     0.02657808,0.02882768,0.03091232,0.02942906,0.02308045,0.02369852,
     0.02738859,0.02795228,0.02483333,0.03285627,0.02477161,0.02317084,
     0.02667194,0.02721507,0.01934627,0.01722722,},
    w = [==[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QJl70G+cj8ZWe6OZabOEkUlvXK6NeGpEVstLfrlb1UGAyGhRJc9g/0RsqFuhX6h5O3RT0mOfhk2iijjQbEtTxZh+g5W2l3qrlryGZGlOaXdtYIvaUXMwuXKpX6I9pkc7VlE8akG2nV6GfoKwdXxPeVmUUT5/uGxJy39sfZyQN0++c3k6kcCdn4o8dH6eNHaYdk2unudMe30jaeDgR2uff6mXkHdvjoSYWKkDM3KJwTF6N9QumYhJNIeSbUhsyHiM0jU6i0h7aMB4fFqugosB0J9gRWKNjWaBeERoWKF9eWNtZaVca3BzdGCoK32xgDJYKW9zvJd0sLQyYnZgLnFfc5qDX2RzfLCJdqWVpkuSdD2nbUhda41fmbSpuEu3mJKzlJCSopmljqpHxGS8VHavZGumO7GTZHg115yPhL6ElnVAi8mAiIheR0eajP8fPmO1E1h2dTyHnHuVd0tuUbS9ZKE73FWdQpqde513OFCEZ6GPXluzkrRsh3actHXCij6EkFSFx0iFcEA0VnpdsqSOjq2SiYHFRBbEfjZKgHzRlynJh0tbmz9pYFSFeqWAiF6MtIp+TEdpc6pen5C3yYSLnXlhZ5dPl42nqEphdH2LUJKDY1aShXf/fLuHl7mlaGjHdI2fTrJvKamYn5JJZcFHuMhoRkmMY5xxUYlTbFmcbX5ofm2PM5+jprqTjnx5klBMaoygL3JzhpqyZEVUoG9zlEFgXUSkQsNVtVbbmGWKW4CHS6GdbIi0i2+eX3dydllbjkCLRW53U4DTjUtBaVB7srhdYm97alK2u09JgI6zjWyRm/9rm5OjjU+WdZKBlHN1boVjb45NaYRNh0lEg5aFkmyAc3GWW2hbj05XT7mBXVd4iIZxg1EBSI2DlVRkXJOlaVRXaEhhYbFhcXp5WDOUXYVxbnV+bpiYXFxqaoVhhHVfbqGQRotgmIRps0mEd4CjbZ2ikY9or3hjhY9PdJJoW416yXVBrZtfprxRU25hOGxZanmWcGeDozlVhHWwUHHquq57kY+bak7fq2HpLr61PF+lfgGihrY4j7aJ4Zwq1WnfykmxbkTInKNRdqk00NVSmTYcskqWVmVm8ceHV1KDj0SbJECLiFtxp3pHqFQ4ec5UZTnEc269l4+Am2A+livuZb5uxHuEmlFef6VimvMar35cpMVYwcqcO2E8VV+Wsou0dWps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ca+nf5KIiV+AnWppXH+SapuijYSKqZScWVG+aEqqVVG9gXake6RWi4zXalBjnIOzj2FkUTaEdYujZoGwiYv/c314e0qMhUiFRlBRZrd+o8lpPtvMg2WPioe9o1d5sjVnsLgwh1WSd2jJmiJIkzRzb6t5h0WOynZIPHkmg0lfzIt5V41ypUy01GV9k1Wxl3C1eLOncwFmpG+Fbahnj6xtV5F4rZZ/aKJyqZCigXl2qc9YkJGJioe7ordpPI6/kbmcd4tDbGOpaoS4h5FmlluFeFCEpJqgZXZcaVmSj31fVnaObW1taXFsZ4iJdn6cZIRsPZ1veIuldHNWrGSRY3iRRndJZZe3kVeMrIqPfYuOaJepjZh+W4t+f2ZPh4CQm1tRqFRyeX6Lf2eSd0eDooO5opE9m2W4faRpqphfmzxXm5C2lIx6tYhheoyvZFuSf2CFc2NxnK1QbVWlb5t/U294bwGqvIiGV1KCfp96eo2Jd55zo6uHo8WFW3+vno+BcKWfyFlkuHYjoYV9WW1OgWJyvppwmH9sn+eCu8R6Wm+JboJlUDp/b0O0iGZZDVHGa7mIllSNkJlWRZ3fl5s/jHNl4Hefep6JcGBPoHebiJaEWqWbl6Zvea65XrqPZ5dtm7I2nadOWz+csXV9YZOkn3Z6Zje0mJdqgIiOgG6QeJSdbVayprWkde2eiHE8JmgHb319YZ7/ssNUhLR/t3KDiZGZi3V6V65+1GRgNKVYvpCI0wvO4S/FXGypiVN40k9QmVSuoQHc7FtnsnHpX7Fah4GCXLKclQxZaZZyXEZOlntvsF6EVIVlboFZU3KDWIKeuqGCYqGau2xSUoV/oWWuR1c4Z42wmFhcOaBLe7kRi3toUXaZfLF9r3m7MGqUwYZVmhpeYnNOvJSHem/KslCjd6R/l2h0dJaVhYaU/6GcgpeHj3swonObo5p3cZpkeJ3DiHyae3KWnphTYFqKqKZnnGNkvG2ee39shWKVmmqUjG26lFCQiWWGQp6OOruOp5Z7YJR2no1GcZ9Hhr2iiciOY7asiH2AskeMeIix33KZAUuAqj24N4OMhNdWy6HPZEda9H6ax4W2Unxhjy3vRZDYPTavt7HUr1Sf423cWIMYwt5sjJLTYJi/V1mfHpxjlm1mgBwrW/Vop2lxfffu4jNFcYY1rGVXdnZJlY5OdJZ31SvBv8aULTkyh0K8mb5qkyasW6GVlZPeIZSuiWg2LI6XwpouX2x5g3HmlXmf0aa7jl9Tf63LXHKwcqiOi5y5eGR/cZmTUo1wTDmiKLGmimCV03deipRuV/55hKBiXcuBWU1asJ9ajodAzvpt5IpAdlqdgZaRiOVSQH9kgWBWjYmoi2GSulV5AVKLu4SvdSGOYpHEibrZkadg5KCcC2lu77W8fHGssUsrfl2Yb5C4F3OYbMy1nOK3h2GQheZn/FiAdREe9J5S2MF5qp1zgnd0eIbDaFtTkoRsiBCHdXKnlJ+AGyNaboi7jGlwhow8/30ySldAZoJQt2Gfrza/HoCc0tFCe4JXWWk/GXZwO/M8fOEbjba46Xp2pzF2hHmlsXKOeKd3d4dpYovCPoezkKJtW4azulD/ZXe/m1zNmo3fYJaCtZ6Fqm2QnFqrdWl0ilRJtqZacX1Xg0axeqaLnq22r0aDc4W7VJmiXkuUoIWojkpwU0IZer+fdmTCW1dfoImYq4mGrIVdtU97wlZ6ioJzkoBnfpPAgIFpU1GZabhNa5xroIS/kER2kX+cfDVHJW1AY8JxqW24XWyATEVvbauTAZzhiGp9ln1nzHOAV2k8fwKLjaXGtNl7sGg/cXqBr6QjpddthlxJfY5DTHhpppukYHp2VYTJWH+gYX1pb3V+dMSv13HTWmRsX3F5X4uIZIPNfn9GYHRVd5CBlbPELZ1+zpKZiipvl55pw8urcXfk41ycu4+vv82LgIW4mIyQ32aMiLt1irKDXGma4sOFib2oIT+1Wku9fW1krIFbTxuwLXfzmk0qnTF6PpaGlD7k2z2kTWJlAUdnzVnhZ4WmdlrH73J0W4+8tkaVpDZpbsN1K49Pr36io4ip106ButeUk37el39/fwFdg4x/rH9vd3ldklBw9QzQk4WkqoBdt2bIM6uYXYPNiJSrZEaKb2iJoVB9eM9pfa6KiLHMVImhEb2Ejg6HU15tT7Uwy0rQm9W/X6Iuf9Akknu1cWtejmd3tG6nmmZ9q9aTccUwdGJfeJVSl11vzoDBT1uPT6xbUItHO/9zmGRFRJBwOnKz5U6unIVLno6ZcnGLUep0dGyAXON8gaNIrnu1Z7eKRo1vq+m3kY8Xea+cmlKAtaaVOnstu4aDoIBVP2xsgrxaeIpQk12ZS452jWxRsbd0itCdXEi2b5+LaGaJyFk+JpevfXDfUndIQpz5q4u/cSdCQ5KoN5SekkOXXq3Ce1SDi3eDezc7flxvbnXIcp5bcUc8tXaFfHZfgISCZ6VHRmJ8h7N1I2iZoWRjbHaphji9tH5SRLN/nKFYeJB0mlJ3ki5tdb8BvIW9jXlnrqxQZqGQoXyLiJ/AtlLEkJegbIgoenNrnjxhdqV+rrdzV3WiZFeenfUBY5mZt5SJvJ82VHmSKsWRW8OpZPiNkJFcrZwBf414r2KUNcWgeV1abFyqhLJ9bq5EiGNQwI+yi3Z2ka6NRG7FkKdhQqmhgJ1AtYp5PGSkiJ6NmVN6h2mfjldEm4B3VUqZVsLRhFCZbE7LnYM3qFXMmZlZZIWBeX9+i4V9poF3X2tuorEY03RXQX5simtVlWaFj+Z3Y3+NTryUkX+QgXuZRcKAfI+dSaSMS3eNSbCGS2GDSJ+br3xi/8xWf7OaiMx8j3x+hlsof2yPkHJ4aG9Abal3V3GFgnlmqYiZil26UGJsi42ZdEKKdZSsg6uJlzyUiUKrLXR2UKN8lltyaZ7EQGNktox2hno5bVaigJSwf3+/nUH/eJ+kmYtxdn28SINlr8JAuHc2iKdcjmVfg584oXeUhm2efG+GsEOXmjVkfWyXt4mKgn5RcYdybVuihm9yqJKVd3Cgdk+XpVyjfF15clN3loeCM6OMsZcqZl55rHK1oKJIqKCRvXqYgHJgt3Mje052S7R8gg1cXWaerm6Yi33teK1edKuJqmqknIRHco6ZTG66xWuNfqydMpqfZHzCqTh/QMslWIpOmqiIpMNkY11vyF5TV46tUH9FqWpGAXelzyFVYnl6gU+HuUqO53hoa6F7h2KOkJtiQ1FxdZCMXimunIaXuEK0qj+yZYuMiDSyTI2IfWN5WLV0OpLhsEPAvGlOjG5/0HiK3oF0j2a8xN6HqaOAXJuIi5eMJJuSRXW1YpM95aJrnjIrl82vNnefeJSUO4hufqOTmVx3iP+RlC9onPCjSJI7FKQpnqbBqC+xgHLJc3+x0sBYULJgzJPFmCP3ZOh/G+Vwtjx6VZx0dVSNf5FNL4Nim2FuYkaEb4tTcK17UJp/H4qvd01AUmj/Slx4iJN9LFJATaEYVXR/ZYVwYKMHkJFlt6GWRWKko9+YbW3QgLaoX5tSjWCkaLNMbY6LbXxGop+Gf6FTyT2MyJpi80+Ihm1vT1WJhZJcaaWNsXOWbYCzSJKJQaCKSrZDoJakQomFaT6cNzVZQas0xr2joY2qNnK7ZJCAQ/+GoKPXc566vmiIXeW9F2l0oHXHo25ihpNkVnc+c6e6iqc5TKdv16eYki19LYxzl559j3XSkY+ReWGejnJ/Z8fN2NNiiq9SiLRZq5OVdZKJapJ9vHJWczlrq4y2wrTNTVi+oZcnTKtGpFB1mUxQw9GCmF1qfrtrn6dyiLSUhHVodoN8QqZWkbCbeZGZM5ORZYHbWLJueoloxVeopa5rccw6T69OmzOdwDFaREBWdbVld4rDvnFliJCGkWCAToNwrTaLTlRltGXQhJiciphMgo9vAbONrG6cUYsqUpu4WY5Zn618b2YptIZ4L3dEZmewgKSem4EWW2BzFn1dxK/IiZOukchjq4sB6Xxzlkifo1qBaJ6qmn9cOZewOG9k7EKMlWSgnWeVl117gX0hP5WxVm2Oko1jeciPSETZiWU/fo99g4qQbqqeiGtyaWhdsLi4d2U+snh4mSx/qVhVinJ+jp9aoXSLlW+SZJafl3eSUGCdTI9xj7qhhnxrd4DHjWCofXZyfpSVd3KbknKHh42XgHiEcGWVcUV1YaiZZJQ6l1qWYk52WpqXhnWeYW14O4mTcIiXdq5umX2ccXRWc4e3d2mZg3xqXoqdi2pzhH+BcVtVhIqNmHB//3mHt5R+VqSebIKhgJ2ccqBRcUFuZJyeeK2IcoRzoFU7fFKolclQn75Ilod2tcZ3Y3GwW4FYP+xhcJJ4dzhfW6j/r4pSxJRogbangZ9ktIOtWmDJcoOdlHV7g5eHmbiea25XeVOAj7l0uJ2oY1GHcMupM19ze7iBtMNXjZmYgl26Tz+KY66xrN5l0IOmpJqLypx3ZZo8ZG/CdHCPrZtJ1F70UV5hcZau8oyndr5miVrBcJ3KLWOrg+hUbBwBSq0rho6dkD171ZiHln6x4G961paGWGYxc6KsYTmy4FmU3LE/REqhSYtNVnN4SGY8d41fq79AiWG2BrOnQ5RbK3pvlg6ORJFl2MiRm1hfgaheT329oWqkK09fc553QKqXXZmfYFRz1o/PgWSXAalhf1rCNRSUXHBcd3g7PGnfpjGcgIuAfceEZ8zIZbyZoyirGafFo3SEqnY5RIOFX0V4pY98YJqHqlGFdZXMtk+M4649mUR1sZ2UzcVZZINjjDB0/olcn3k3mG/Njkx2GGBnYKBqNNtjwLMoWWR2jI2nqF2wqo5XeVrBsbWpaap2km2xvrW4lYeIa82AUGhlOqF7hoCMh2KPzW+Bdo6TbfuFk2VuvLiHa2BXeIRSsWNXgmBIlWuRD3llamBchZl5d3J9OEx3aXt4nY+PkWmJQAGbpmyzkqfKglaliLVRU2ljFluXTZF0YkFGOFm4i1Jjl4xczVB2k7eCOpBsTWdYR7daqFifZjqRi3uAe2SZbaNxZnewd7LUWYsBo4ZkpcgWJ5xPnL6KUFiS8Zd2R7ZptE+gkMY0d7GJfrt4lW7+fcOZKoyPxJyAo1lrmTphkKiYwoyGnGl8ilN/TkfEDSxfVKXSlpF+cmajMZi8QbBygrFiunNhfnydWYxyb4mtkGWJcpCNuEOGgl+YYXCvmZKYhqd/cFOWfGluLLptb3uXcEqPRnl/UI2km2o1m2FXcXl6knOXXWHWe1d6amxhVV9/UpF9qV9Fi7+gmGFmonyOf3mKnXZYjrJQlV6Dm4L/j3CUX0ywpFSThLSYmZotca5WeE2J1Bh3cqeLjJeCiLFfUv+BgqyYk8R9m7uVXZ/Rk5Z/qbGRS4hoj2mMw1iTnHNyfqpugJ9brrKoaXGidl9ao15biZxPbsZwcLt9fjuckJl3d1ynTUZ7onGQa46Fy6ola3yuUZ2UdajbkTtsl29suYhtrne2iMmAgLStObSddZZfdkdlMXGeJY5zaMWNWaq8xFm9vmk8gGq1Nk2QXkqzWWv2Z2dVTp51glJhdMR2XoDBXFuhhHSMXq9X3TiWj7uOfJfd2OBXsHmTW3lF03BbxJQylKAplpOUZv8r5o1hmnlfZsyI6VqZn2N1Ukynrm+5pE5ny45pR1q0NmWOfSBvkyuX7nxGq5FxWoxepUhxe554aHyHmHPge4C4Z4eFjFy0hK+omEeYmDhzS/9pXLuDh4jDTCSlksmKyYQZcl06Vb5NiXalT0azk0GvsGyVjnecWHTCXK9yucJ4uXlJkJxqR4Kqn33ZvHJ2wDVMpC/EqZk4fJidZFxyj6uAanZwWauTZ12fuX6qun47bHuCiZ6HT3mVg398pYt0b1qBfq1rm6Vxmrk2U6+OdgF/mnBjfnNhMsSpkHV4m49kd1ZzSUpilaFcc4lod19yb2eCgGuGZHF4kn5TjINzd0p7hoaVkMJSi7F4fIKEXX1uY2vMd5OhpVeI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unF7f0+IiZilW42EmHGCXJOOeI19h3S8UaeRVbqAh5OIaLJKfoOqho+ndYUBc2d2lZd2t1eBdrx9W2RnmKS4hpxjpJOwgY6Uem2ZcpyufrGxgn2OoVF1nk9HpVlyj0iUXJd/pIWinbOThVFqgnebOKpUdKuhesCNjmrQi4CWYF6XY2fEj4qZi4B8PY6WfpmfikqDQqhNvJzrYn/KqWSTojHDRWKJeY+WV3xTeL1zmtNeQFCig4KKAbJ5l3sqal5sgS8/XJ+RcFyJs5+NaVlZk2mcbuqHlYo2MeBovDWTrHl3rmhTqrhvoblCxXeIgnygcK+UPZe3jKhjlrCkmJ0kQFShUJ+u11yOoo2Qdk2ZX22xbq+Au6TxipxOTaWIdGqWbdFFZp+adJljUmnZyml0ba8nbqpgpoQyf7CTcnNyN1+Tn5y2d4pUi25PQkx8hmFfPn5dkW6MU2ikaZfMO3fZc8ZJiZyenmDDWW2Ir5W5Z/K4t2kBunKTnc2VmkOhcpoleY50VqJ3lounn5h5ml+enZiYjrOvsHdx/ymgRXNvfIvGZpE0k4J8tWGHH4DAi2+Hfj6D1YOaMXhLfISZtl15r37PMmSqf4lncEt1enWNgYeFREBnb+CXTJ9Mfnpxib3dTo1daJmBkrSWWctGTb9meXxrY1JWuo2HiJZDZHhImz2KZ21zlF49K3iUd6ilYpRLbvAjfpuqsYmKjkuela58Y1yhdqxGVF2Guqm7eH6rlKJ7rv9cQH9cc3Phcn9vT3WmcmlDdqeXuqVwf4WAjJe0lV9jq5Cxf5p8VrXOVUuTqqBefDJJYYe1WWN9SJVYYJGzxGJyvnfOYzptXOse0pc9V3pIkIZ6nEOHY3eywWLGPFeHi3Balbm3Nv2Gh4ZNkttQf3B0DvtiM4qgbp5FhlharY2WkqL/qJRFtZDiG5hNcndt1VNNcVWHN6RuSzNJYZtaWVKuFpe5q4+LsMuCkSy1r3ifrKTUeWSZwz7iT4TSi6yNykl4O2+Au1ZomWiBgnNEwYAiRrEsY7ZeV0VxgN1itIx5InmETduWsy9bvIuAz8iTe4IZeHsenmlEL3DxsWGIlCp81I1mkrB1U6WXVY7EdHGwOz09z3dozWPjrJqcS4OmukWOZFGLN8WiLqqFd5+7mV9FiaIBhJLatJycfKN41ptKHTxp25pSS21beYxwbW9JfaKbzFhogI5ZdZs3a5iAtJCMVXFhi3etxj5nkmlxVov/N76af3CKloZof2Boplu0WH9vGY6Hom6eVIApVE1mZIp2UpFgWCa05JSIbYJpNrNolTRKVZZakYB5hnlyhmubkURPZXBzlZVoo4xqeEqqiJ9JkqBjcZmihG6QtGiAgpF7lLr2tjXFNoSAbWR+cKBDHLeKq4WzKuaVR89nSbJ4pQFbbaWyVpJnd6BjyaVsi5kkobB1c1RTtZK5fkBHm1xZfpmTXJNbjbCRb5aNT4pzZaVPnGF/bF2igIeacCO+i4Y+uEjFfXKg94KVc1yNlpOjk6VbrLCWi2yQakWcmIaoZHCrg19YgVhZaGt4BWy1ZNHULEh6aZx8aMyidnCTiyJkhWaET5eJ2YVbdliZrH6o/zvAolxgkWOAzICFg3hdSq9YNk6njBh5dGh6Pp1liFNib1JeQLSJfcOIpX6XeaxOZ7CBNap7r2t9xY+Cjptin3lAUYt5ob04bn6ZeaRtkD5Qkap4uNGJfJZfbnWGdMb/lFB8Yo94mHmdtVyJg11hk6Flh0yfr4Z3Z3xTTKaWtLE+fmKoi4yIS6NInaVdnh1eOJeYf1yaeqaRYI14j09zmWmPgGOLhbxsbI9WwHtqoJq5SHRyilySmah7YVKpflLGcpeiPnlNXpOfkn+4RgE6c2Vcm6KZBJGZhTlsedWLfVuPVlBffG9FY0CNIoVFd2Vw5Sy+VW9ovWS5ecvgYaNgpc2ARGeOTEdTY2phkGuz6me9e4Zzf1ivXU5Zhnxvp5nJdmGGmXd0UJ9BZ3evdGBGHYuloqSENnpbajkZdoKWg664jXJnfM3joFlB/4OdrQtZcpB6v3yTfbFrj65+mq1e65VCqXtUu56Otlp2goprqqt1vHSWOEVudYRZQRmXeFuUqTl90Hlkmk5/p50kVW9SNkzFPlWCslVlqWk5cTfZaI6dTlNuUKQmm8mlhah2gnv5j6iSQp9HzZaQsmtDhIl/c7ezm39s4jufXk2La65bdzd2sNpTd3CAjF+KX3OWkH21iXamd36jzIJhnVyteYLMhXSdaHOTsVWkZE56VqNXiMVHrp+LXoxxZ51qno0/sDNhjGaCWnuLJXybtG0+jnZ4eShSg0FdfmpZlJV7ZKNvekWdLnQ8Y4pv14OAkm+pTl7bqGKdAaiutozDdYmReEGXalotg8jQhoFOQqpsdFl3L4yWRZ5EhGDLNnlEVHQZcoufuFpzYEOPe6tvTJfKmH9Mlf94oaS/zpBetcuncoqdWYZshyJ2UbKbNV1bWY1Ca4SGTk5ab53TKFx1tIedo6Ztr1XxibltwHq6i4qjcpVLhkR54oaEjZCAj4BRuIujPHABcolqtYJMe8DBg3K4b6V6rnCcp4aDlJKdm5c81ZuE2VaIsnY+d3dqiahPZnPSjaScbUI66XR8tY2DXVWWjTp/kD+fX0eCdqFEoX8rjGpQrX1zjF13Q3yMQHGqg8WAVrV2qkh9OdBcoMFwcq91i3WRunW7uViRcadabxjWLo/DS214NdlqZ4psTLjBWb2QzXyruXSork1os5x5Z5G+ZWmIlnu5okvWd1uWSmAcWpNbY+boRHLHbHnWUa+bvaHbYgGNY5+KX4CMSJ1/x7Ofc0lrt4SKFLxylpdSaNZPp5COl9V7bl8Vlq7IeHtUQ0V9vKjNl5qtQ4GQort7W78Mvo1ETo6Ij4PC97CRhYiWbCjCjOCxbLGem3WNnf9rWsHPaax1GMBxUY1+IGyZXU5ViYpSqtFHYu99eylUqHPWt1C2lZY3U9mfVJGFntV9cVQ4rUtdhaKBpMCgKx5mh5ajkTWDoHd+gWShX4NxcY1nJqY5YpfSnKN4OYKUcr1uoqHXsZ8BlUF3to2ulsrDjVB2atSxYoQ1pG2G1crMpceeVNdispp8b1t/ceFjlmU/vFeknGZeYl2Sj3mWdYnNuJGAOstiV5OWbs1IgVWCvrF6ktGlq3LDiEqHrLpKSIV3Xo9PWX+wyXp+gaZw23yVd/MsM0Z6rllqm0TMiMyqa3DgiJxvdEfGgoyBdn5Sdw2Ufe9hnLH/8I1cMn7p8OBwsIfTtz1zgEszFIWWrQ6IlnFvc8c2d6mdJWPVr1aBXZylelZQmVKDc2ekaom9gHpbWy52blR3Xzu9qwUUe1hSZbN7e0iWX1p7t22BaqGhXMl1mFBWwXfOgIeDXmqKd1NmkeZmuLtgcsNTnKh7sk+TXyuWrcGLZ32SIZU3hJ2Na+WQp3yIabloan5rcJLDYYrtb2B/1Yl2hF9yZbVKg3p8aoyfZmlHASF1xwJIYYqIpZOflY16iSZtZmyrSFijhiBxiFilXWB/jrJpW5lkjmyElYCkNqqmc79sfjVok2dil0iitcy0cchEfHyxkGa1T0x9gFx5YYABdZXIU7c9YGxUma1vjIORiaBOY7uNWJ22cYGBV2ORRIx/QKiRdCZHnpl7q5aImJ5onoKnb4FIZi5/eT1uV2GTcpCfgnc4SzJTn5ySj19SZmhuoZfAi5R/e3d3omGJl3qFmwh+iYJ2glX4b1F7iKV4YAE7WcKCv5iKtH1OSnlSf12ki4K8b5FToj3Kl8p8fzemX3KYlzFvimxhd61on8rnlnSfLZWzSRGyg3ilsCefezGUZnBjdlWddZhuQ3dJnHdXOk3POztYcEwGXq+TqJ9NbH2OqIOegnuxi5REvlteeV6lq2NoHZpcfXuaRuiKup2JEkpkaoGqym+3qaeUeoWWSbxki6GqgsXFfWibe6+WkXRaYrWAKZuNVH1hOltkv6WJgn2Nnv91iF8vbF3AaVB9LWo6s45IplJsY42cg49gWGxJjKh7UlVLZjFRj5Fth46qv4lFeGvTk6SEtR8tX4OKjI9yyKJkjm+UTI1yo2aGmoNThbeEs3x6m5Fo4359cH2NyZtmenqHrH9m00ZwgZx6mIBta0eKdK98nElofU2vLWOCa2NXrWtjYVeUoquBW3mFgTaDAV2oaUFmoZ5pjYtdVp5oRySLIneKUbiLypiaZLWbbqB6X6d3f32hRW9+cowf2b48Y2eqkHCDmZSabItsTomnamlAvHdZnnNupnt2irX6g30+jZRpp72kXaClmEbDs4+vPDOtWkuNgY5LcoRUdbpIY4eqbkp0bXJ5XmqZhFo9dqKGepGPZI9zjkVRhaKBY1x5qLyTb513kIR4hoFBsIdJdJcBhmtco5aexVfJpUK/p1+RdoB62nvXUa/S4n04LHGWo9eBc1ZyTqddZIS0LGBMmaChnYmKUbd44p5tirzFVf+cl6SNYpqDSn9rt21FnNFiY6GxqT0L1YnFKruilXKNkJdUG9U/jdJQgYhHfFc/gsRQmnZynSt9dHHCSH2PXp9kX3mLfobGgWBTL6N9n7hQV6RX5U6CZr93fFNkVIZwl7QwcmdRa45oTS2Zh0OIo7JN1rpznWnOekfFWFZwmnxyaYJ8llJkcoRl84OmfYCKbLOejKdAeG92XJ0ngF9T0SxRd1q8laCpZ2CJkzlTgpS2g6CWvXB0g4J8uKg4ZJiRjpaRg+D/W4Ws0M6IZKGNeHrUcW5GjEc+hzCnTZ2CgzRhX2xwi6pdkV2nZ3+UhI3/b4ygX4O+jFzffNFrp3+K11OHZCVzgkuIfle2fLOvSHBLvJ2jeZdyioN8apBfaV2BaaVjfmJEY33Rqk9ViW5rrW+xRIqKcXqEbqBPilFvn4iWhF9HbomUdL2Lm7h8yH6NaImsiXSWsMuzcqGecplLYX2IV32iiDOshqRye3+/nq32f0Bhg3aRqq9vSHFyY4rCiLqIW9G7WVwpmEDKmo1zl71ieLGLbme9jpBtZpNkEYatjWWHj3hcrJRAkYiBh1U2k9h1TYS3ZWB3ZICUY4mGgJGqaq5aa6H/0Wy3e5q0cqKOg1tQWIOfb2aAe25yrnc2P49qaeX/grRvya2wdH6O4XphpjBobpeOl1CasbQ7f2BWb398zF6mraFXkSeVS2+PYKJEuFq8i2pWia0wfNc+UIKne2F2uVaDfYaIgpl8dEyGT2llbX97SnzIeN1Nj3x1Z16DUaZZlceqgpNUtHRn+GxnxRplsbqCxXqke8FyYza0d36yxIN/l45+Tzuvj2qrl06mWKXmojKjcXqKim+SnGtMXB++RkKWoGZnWqR2fcyPenmXeUx3mseJmaSHgkedTGcnk6FPvqizsmBNhz6Nfm6ycYV1YVV/YWmHmXWBfoSfcZBooYl7/1xnw4xYfkvzjrWkFplqYsCBl9d3aZ5xX7irlYqjtn6jjHFESXzO1MC0iKyBqY0BZKqraYJ1gq9udKl6fXabfYWleDpzvn5mlKsqdMCtKUxIjYybR26DRHJ+yGhsdYRbyZmfdX+LlIgdZZhOinylXDtkppWtSFirstGjh3JypaO+l439LnOXe6bVaYKCgFmrSLyIl4FqqBSkfZKfdoy/T9ldW0yvmLta5GpOeZyQ6tVg2n9hinJWkIdNqWdXmKIQp1ptB1jeXHWvhFeHpYaTnISHgquHRHE3dyyYa0WHfjR51H9/gp94XHdaxHWJa5lrWoisjaR0AX67aRV9gcImabGyWPWgrp+D50ZyXIpsiX0RvIzouT5lFDKYT01trIF7yYCOYXWPYFK0spfC3paCzmjx82+2XnFwk92hX1LgpnhOlyApRc1sKHyNmDrwyX6RP8ZdkiilNU6BUMyHYzl/AWyWlUmbOoeINmgyf8mCcrcSZLZfoTE6gMOQmHyGd3R2opirZmOIXUOSeJCjkX1PaEloLPxQZF5MTnGecYOuq4uXzs1XiY+NgLyjtI57n6OrfsXNuHqgZoVvhqVpfTSLR7KMGZV6nXZ7m49Jc/+HQkt+gV2L4Xl3RI18spoicFB5qPChhpGyjFmfpaFEsZhYnD47WnkZdinAoZRGN7ufQ2HEvja6IfyujbR1dJNJsLWMfoCSXXV2dGuWcnRkXpGfpVIpqXRuR1qqO1+HTkZ6sD1al2mILbPLkqNFh6J7c469s4M9b4l+emeAW2mocWyX5k9ulq2Ro996lG1/AYHGbFhuNJV4s6+ah/s+ZZtPL21pl5p2pdVuandpb5hcY1Jjb3aCnGuonFxMRHt3drOIlqtio1S3M3y9XDyfaYRUk50ecX92WZeOhEbQwVCHW4a8uKv/fUj5gEuorEGbJnJvpA1nuS+KVdqIgZI6aarPpTJ9kH6Dj3x2nRuxT4hMoFzSt62YqWWhpJY+U0ZYRnd89m19icShlS2LUYirgrMqmnrShGI9hyinfXGMkradFWp3hW1ZQYZsr6NwfE+5c3q2jH5nZ01tmlluo5mhY3QyXmqDkIg2NLw1bX1ejFmDqJmdVnFLv35JwZSngtSxQn//iQiZiJJ6iIw0o4c+XMCDZm6ZXl58hcaVVF2TqZxzcYG0tm6GiKF/q36piW9lcU/IgaJvsYWgXnubepyPXV96r3eAj7WFoYyIqFhuiYqCkptVWZCCo3t4Vpqeak5aqoOvcYaOhHh8sGmBvHaBlmeRkoVZjn+AaqKuTZawvTFsoXyUowFfZ+10iZOGSHuaXlJ6so1xkKt2dV49j2cooU2de8RCU3iZc8yVX6mWroNuhqVubXNuTZxdSEQ9tICqeVaWkb6sukb1p6J+XxGhrWcxsYVMuYPMfZeSto2+p3iZUzG9QYntv/9Jl7ZowjZllF2MMl3glneuotCVlISJqDvMwJnEJIqKe69P6VB2K8D8gHbIW7yOyINmc1eJnGu/iaAyJEEfnJ1gfEOgs3/Jm9cvr0JUz7KaZlm2n454wrTMapLanoheNcOG4sBKWmKab3iAllqcZLhMYZ6fifWWY9iEaeBvaIKQYaV2T5mrhXNoqaaOYel+Xn99r2tdq4OJkXjFo78ktoiRci1wUH9Nin1srI56YLJQY6k/dVSsinxOnq2CWm+8hRKQapG7hdGEopqQAZKSnLOPd5Srfv3Mv5pjeqRARXtZz5uby1OPa10/i49xf4NznkF5epq8/5aQZ3RpsImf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k3F+RL/KjXgavq9WbvlklC7AhOBE36mGppVsk0V1oHWhaElxgoyZY1BeUMCMdnpwZIePj2q8fpdpbzSJXLWvQZFpMYigaWWDF2u8WpeBlcJ8mFeIXlu2Z1FHkKTKwz15i5Udc4ViroHVbFxepo9nWGFQceNmeWZujXNtN1JpHqCAW6451ZzcioqKXFzMh1tD10VhOWKig/+RFnFbI307ZmB7iX7nMKjfb09bZXyYXz2cYlxwolKcacedhVGZbns0WXj/T62aP455l4eJZaeWv2hhapJ4p5qxi3dOeXNfilRVsn+pnoOCfK1zxsqOl2ebZo7AQ22cYYNLRJFMVo6HgGI+fMOaRGuVj311SoxVh6CtmZWbo2mae1GmWIRsp5iqppZoiEuUjX67eVyHZj+aPoM/UFB2fVancpSamoW3fq9DjoBPnFoVjDRNT2mSfogmes4ybrGbvJKjt2Onu6xxeHthx0iXJj+iYpGxqsdoQ41kv5mHlVpZnVKfaZYnfkJzAZR0xYlof5VjMYt9WW2dk8qLkqypWqtddHmPlp+K0GGCeYBokH1XhGNeomxRcE2LMkuj8q56aT+4sKyQcFd1g4zSdKm0aG2sgZdpQW20Vn9hO5aGaj+pTlimgZ5pMGeKk02XaY+owP3Mmbr/mWdppTR8bnJxrliItqV8bmqRX5FUeb5aiK6raE8+bHxgRLuIWFtvRmxvuVljn6SDcLhpSmurNHlaZGxkX3Y6kU9gcuYNw9yvh5d7Za83dGd2hZyBom5BwVVhpXUiRZl7R4FokSL1LbauZGJennZbi3+GjY/FdOl4zplwYE2Li6CufHWUV6G9hH18llFWfWiVc9d8LqxZfXeX3IpWnIqnnAZaaWWSm5ncbnw2mYcwpGPWWEx1n2VlY5JwePgBs0puoK90mFfjY4OlhU1vi4pIkYChsYwSXYtLlYt/moJbsLSoVJxbeq5A1mKTg5lohaOmS+2En5tsgVqaUm9va3mZoHi6X4BysXplbIx9jYuOd1s3jGpfXJRaaVfLcLJgRntHAZCQj6NsWb5UW190hWWcjXeLsVVnh5JinHd1eEtRvTysmz3NZjEtg31/nKskkIgBq0k0w5g71neUplGehGxlwT+my16ji0gzTmV5RGhmmnVjK0lzk45HTX+OhWZna3d/xps9sHWaf2R1oGtXVFOpSV/ZkpaaXWt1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bnCKj5yfo4KXaYiSdJeu5quEXrqchiuMXGZwn2xgnXJ4g3VteHio1cGBj3GWhUjBhbq0roqUoZemPVl/mm5UcG53ZVV2W4eczGmDZ3M+k3m2ebPKmoBhdGhRZIKFYYFse4qYd5Z9iZPPhj5YhZRfYXlmAXuHxXW9l4BoWaWImGWBdDqRVnGIi5WdlJYFWo9EjUBvh8RbiHBigIQBTWVWOo5kNo9UzqLh3K+TW76515sqHp+Cd3ySwZCkjFdinYWgfIN7xJE2gZOke8LnoHdZ0oeVcWw1fCtLgo5tSmaOyWCVxmtGLn6+a55yjGFrxXUwIEOGWj97jndUdKqTaceGJ4ppyzGYwyqjU2zLPJhmlb6zi3leQoeTbjaGwm5riKh8fZCZkHS6hZR1X01YmmE/eW2SVYuDeIxJiF1xRbyGnJiZfmWJqZqxt6xs1o/dcYlPdJWcfa6CeW52d8yOdTePh2OoZmZkZD1wn4qmX4CHYLR6gXjHmFEthI+QDIN4S/+UeF+LaZN5YFt6lJB4lbOQdnkzpJeWNl7Iu5WKO5vNU47QzH+WXXeCv7qojfN9WZZFVpJqLGWWY3a2wlKwdG9v9oSECXeGV25lc5WEg8mAezJ0Wq5HdqQ2mydbiYaooT5aZHtlmm5Ks/99rE5vXW5iUZF9e2J+fbViYCF/l8U0dmJrgISnWrqYsZRhtZqYp5YsbH+6OHuRJYx9cn6FVJ9Ej2GOx2puhYb/vFVprZK3cl2Ye5FYu5G5bI2UbqSlmCpEi5V1gnN0Z6CEXX2chJSMiWa9sJGScYavOrlUgDBninuCrVpMiJmOuWyovXuGxnR0ll7Kb6J6nnzKXZWrNz3brmWg/6VsVWGIr3xxeI1Dj97Nl0Cpl1w0VTGgg7qDcy+zuLaedYrBZax2VJxmCnCYdGm5hHLfSKZlbZRgXcAPPZiLNHFMwKGOtXuZkJ41uaF4H58iOT/pUVdCnbpmjeJFl3ukZFVboqJipXJtTHbMYn6Buf+oepKXlIVqf4GWfoCWNKCYiWKiRIy5hzl6ZJRtnHW0bHCoiLZ4apGqdHmSe3C7bqdeRVp1dXWRZ5RQbHKDgrBap16SeHd9ZoCAmVydmm6hY/+bxq6JtXyvuHdQvyZrYZKEcoGlVrSXmI5wokqNlW1/dotodZuWZ51hgXyFhTGiYqCIM3ZQh6OSdIJ7gnFfapCghImHept+fYBrbK9wWHN51n6fpzewq0bipDWZicCewVyFf1SNfK/IsIO9hrqZmHx9i5arUoOFi8h9SZORn0+fY6qebIl6jombbWSrcmaHM7p5Pn+zfaJ/AUBhpA6noejqsHliuV5M7Hqr10t/c58tPjC5mn3CPmdmyG+ylWiyoWV/vXCPtniQQLWWTYolh16ifkOc2baRJL18hpmcZol5q6NTM4mppo99NnGNqVDg/3/8eHj2BLlwYFqDhaS7qXZpj291f3yuaHWvkEPkvWI2e5FYX4l0qTNRPHCHeFrEXb+MpqnClKRYvkSklWSHj4ZzpySgfjuSn2TenSKXukdmXMSLZ0XDTpmRj7ZrbJV3oouNq4lHkXZ7j3iPjMODhIR8UnqHgox9b4iyiJJ0aW4ocaKcrHyUqV89d1WeYLx6iGeDn12NhbOX0qlPWK2xlbiIomxYXTqXX3my3ZZgcqCRpoN0o1yJfjyKXXp4lHhqfapEuI+3voecOotxZp9tev+LgXNflJqmhni4c72DloX/dlxmqJh+0oAddpakbpHiV4O9hplMp3WG682EXm3ElWG4ZlR9q8KRtbnEpoRyoTcgdZh4Uq/cxayKlo9wbnpCUnVcZ4uLK1pT9F6zYtWZUqCoY1PPbkSjskuKRah4Qnm4S01eZV3KY5q6okmZXVB3Hot9a1p1ar5hn3lsj3OXdZDif4yaNYG1unZ8hWutZryNXH6KmnpScGGCdaCFkbV32WSlYZZnnYKHmbx2dIpzfFOmiDmJa1CCcILAp4ZoiWx1mOZta1TOeliwcK6RjMd3eniWZmRtcG1QoHHRW6jCpWGAaWFh/5tEZ4d9dJiXWX98jrJlqj50YWBnPm9dVD6ShZO5qoubzZddcsGTa7Zvk4x1YGtvAaoslUdzpnCgW59ekryIRGqCYqHHgEWB0CzKT2iwY55TYkeGVVB4tUR0nniQboihYKm8L7e9tkTE2L1vJ39NfbVpgV5GfY2amVJoRLR0gaWei3FSEFJRh/GIkqhEb3QiyllvdmasLsgSppRcmJ9wkYBZcJb3YraYjo+9mr5ptXyjjkSNi3yhvYK5WqSHjrSeUobXe6eYbTEma17dcoRJml1qSclMr2gyXbtkhk45TG+P6atZxvMez01YY37aXbqCZ11hfIseb5RUi9PNn5V6oS2AjoyTksHEZGZ++qiyYw1LAcnWFXXTnIQ7a52vBqCna31xfC6VoXpSS80xzmWxaYowwzkubLRZf3xUAYqZf1yNpaSL21eNexl4UJdNr2p2YJZwTkSJO8mAi9YuY5qMiloue6abVdSiglVxgKOTPmt3ZLY3W09CTlNpJehta5tQfXB8Q3Bvb7iJpS3txm+Kb0KsSmCOqoqtXFtvoTCKxFZwxrJlpUWcuJBnanp9e2rkfcyXjkMERHJpOHx9oVKcjYZSp2B6nHWsOpWJ0z2RonyT5ZhPeHJ/GIqtjRVkdoWyiMRLqmdA5aGod7hDecD/ZHqMY4rj/aNqXiXCtENbZ4UjUcSbSlhBK7CNmJW0f012oWiGQk5gcJdZea7MVa9jyVpxrI+/ctSEqJppinKLgsh5W5toYLNvq3xNwq5xSpBi16KykChlkXSCgnpcRteat3pPoWmSZaWMmodui65I0Z5Yf6dFqVn2c4yQV4aWOES6ZVhQb5KrroZSR7W6XFeRi4N7eGivnI5qfr5zrJ+1a5lE/2+FQJHTWmw1kFE0tL2Pi+CZNRCM3G/Sl1tzNjGaXYN4qbiokW2LbMowsnFMnbZnglCGb7V4TZmzhIBHxYx/ipHASWSXZbvJeCge0q2on4m0lUUpxbE9c5MKc9OriIKjOZJvuECUkvBxxZOqrX2gZmj/oMeJXWOvaJWkdoiWint3QU+MWl7Vt4l02Z9Nv2xQsIJ2bG93gY9xY6d+pbqcgpmYja9FinltcTxv52pFP/9ELJrqlFCadqyJUnnik8eBiNe2aJS9jGF5f49LmFpWgG6jcbxhkneRRHuWkx3QjjtpkKZbaC2JobSamqZXbJ65Z2SRglllu7VV7DRQV57OTtRa6maGVdSddoqNfoaGenlDi2ppTop/gn1ekEVlXWm0dpN1k2iPfmBAS1ahrEObf5GASm2XlsRsmmaOx5++Zal7uEZvWH+BmXpMf6/teVaLZ3bQerQBYWSRWm9NsNmAcKhhc2tojHtnnWtjp79ysE5wYHdWTW17o6RqmnWNYH9/0HStXKA/hlWRdo/Rgo6Pqn6Qw1xuAZe+L6GXUPNOiVeQqqWCd65YIoGIP4mmwUibfjGKnEybb16abHO6X3RwYYaqe6bBl16clG+Et2GxeGhKcbqsaZlulnhZob5An450fJ29m5aXal6JTWmNZ5tfhGZWpKDBrbmNTJhyxT2TvMSZltJ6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ZX6mUtcuhkBplkiKWpsqSo5tUpZBciWcZnzChtdJoKAqaHiObVidP2SQvaCAu5RmoCdseP9iXcmbTMBLeoOmNVwvsntYdXZ/iyJxZoF/t408oc1WV34/rH6gnGihPY+TcZhuuIf4sZNfq55vcKJBn4KlimxltcBlomd+d5iPp1p0sXWWJlqNnltjY592oMpldF+Xn3+GVE6cqIa2kaqeYv9+gFplYapjjHya9numrzvLfHBuhyafVqRqN32Rjltmkb6FhKl+o6GAP4mbRJxyiHBzcoLDQ0t9bIhobIaFPHSzyUyQpn2hWXjGjrGDc4yotWtPZLVUbcxar0JMaDmWaS1Yq0deATpZenm4l1yVjKSOsT39REFHwaC4qsKYWX+SgnZqvEN4iFaHM3ZkkmGdZEhiiqp1jqaDU1o4Wo0yoKpsj1eDdmWamFrdsM1vyEGxV0TJm6KkolmwS5w4boDdSD59VVhij4N3al6LuI2PXnqokEt9kJsxK2WBlKqWSpGJdy5eKkc0cIOOoIKoOaZOmmhgRltsgV5NnJv/mIOFMZNmnBSWU3lNlWqSfIxzo2t/lIV3q+R/mzNhVnZObUajpmCkkYbEZFc+ODluv5R3nI12bX5MpV2YIZeRcntxhbe8a2fIXUZnU1KKmzedl3YoZ4+yoXRkaKCOT1itvbSmMxakMxMW3oFmoJeSXnmZMm4mo5+ElHg0e+P/ZmZlZMFwfF2EnlWTkp2Xq4eOlm5cZ4BOmEF4WGKcr51rreke/OBrzLyHrBFRm1Fesm96kHh8fIrHW2TL6aJDn2esS14xYYyu6/6SIp3D3KLitqeQ40qLj5DFnLC24IqEr+JRhaYYb517VZZhbaSubml44ZK2gqqHi1SRZVoXh3zEgJJxfj51payYQoPNSZ6GeW1Qp4o7poBCl6JthgF2eSaBXHaMT3ZNs+K6UnCfu/OWgVFgW4xuaTF9SUpQbmS4cnGVrVxrepx6eV5uVW82XpVov2V2c1i6OW3aYVdYwaRRc16Xgm/UlCZ1rl+UkHBgsZU6VHd/gzGeL15ku0yeX1RsQXGSQb56endnT3yJloUBgKFTL5qf1Kiqk2PEnoS1g2+6nKDal8ibl1FfTGxOm62Il1xOlafOjXWgxqZ7IK6PY7dmgfx9mVuNXVV/uHd4Xp4oekMVe3yyeH1Xfa+PrahjxqCVfSlZkLJ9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JZuEl6uQiJV1o3+ojKRugYZWSVlZKYdSL2V9/7+IhmZOd4qGgMulqohrdYtsbZ9nOl2JdnRPvG84bjlWtI2GcJKnTXuxdlKAiajXJXCNcn1SYpfCg56bglpSVCqZhECqXqyDelpwk5GbW5++qmW4XodhTbdfgXl5no95bnWfeXPN1IyGhLmPUw+WhmCNZLhOY9dFkb9vxU5Ds1ewgIOAqNkqh6/NTH2xiSNIpH4BpGKWYc3tropbgTuuc8lfZ2VsT6eKT0d+nVaZZX54grCRLn5Ff4JZe3JdYpO1gr+Ye86kukKIcpdLsWN2dG1Zv4X/yQ+AYZF1l7+CVr2KdZZ+eoxcfF84jGNkX3eXm5BYLad2gHGMr+KOQJyvYSeBnpJxdJtKjbhog4OKnXabjaRag0pxmn5oiXCNoLmdt6/mM2tmalx0kLxpdrDZs3SJf3GWb36XlZpaZnTVi5Gsm5B/WJV7YnSLZbdpXk3GS3uNg3RYlGJkp72fgZV+m75fmbBEgoDXzauOk3heh7Viao9CWHKgkYKifUGr2KJxOYlt+lp8WWpMNYlgYWl/f50BdEGwaJ6KlWunZDKScVe6e0epYv1KqmmBMYJcmJdLh5lyi323lih9VE2VeIKPrm9/U255uvTR13/Om4lgy5WCeOGzHHbZh0B/yEPymkhFlZ9EYNLPXr1RheX4dm02rExxOsnMXbN7VYcRHX1/R3UpWHUlrFJQiVHAQ2p9XnTAgGtXsd6CTGdMnlSQtYj3W3w4jf/6grE9YUYqRo3DDpCAbrif3E23tLJ0NHZFiDxillSm7naLZYuEiIxQe3pUm9RsgmykgXJ7UZyHWGt+TF15zZZJcaZxP3RrPopyTpA+bGKMbzdmhm6BllJjWI10lIzJotqGo2huhI1/ucPquIkJfv+1m5BGllyIi5Byc2oq08yJcE5spa58cHBlrn6N3oGLf5qxSjOtpV2QqKFnhV1beKnDWVZ/T66Kd4wT6rh9YLG1fsNQT5xvhsclzjty/79EjH0aZm1ygRGHxJJjaK+ItWmQbHdxqmNnqDXBb7Obk1hOVkoaTUPtXXO8nJRhg9PNYbhgPVtZODFsjhdoU216J4KOZNMqvqIvv9N0O631dZI+k5eZbHvQlppBPTihf9dvc5SAfHB/XE26fc+Fh2yAcJ+pcmCUnoaOpnmBiYJ9r3lBdkN2doFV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WrxTY3xFS62shsiiuphuTVl+icV8YI2Zn35PNqN7OSaLsnKpkElqWM9FvnNPcllpHEds/2JqPaZoUGaJuXJLrHJuUFZAlnFiRSNrvsXhg526YHYcookprpO3Vj6uhK5qangBd3x7b22njVXLwYdnlEKCkJCdkkplisCMj0xgPVyjbXd2pJlxdF9IeqE9c5qKgJ1asURZg11wsbbnMHNTdErIq1acgLSbgBCkVmlVhXmuX5iZoG6GaLOdZG4yTCWNpTFydWpgo5GOvnR5PraUY2RDwUVwKHr1squugliV38Gn4Ycuwk1zjmt9y2pHtYvCYHAkXFvEP1yTnJCifpCf702SeYSUPEQPjnujcZB0mX8HT204eVxZYYKGeGhmPWJgYmd9abK3orBnc3h/boOuAQRcqKlXYJZpkoSMml16ZGmvQXeag0qBZX9shN+ZZ3BdWIaBjmyFcIVzdK55NraQVad+p1Z+npJqh3o2UJ2sjGVkcIeFcIeiiP+Rp39spJAmO2dxYYubfGiUyaZZdG6Uh2NEYmaVrouHaWZ6mXw4sYykoJ22YKSMZH2bhTRvn42Xb4tDZHV3mYmbXYpjk7BYknOGpVSil6mmdY0/eHlnVWjMV3w6pKZyvlGG3G/LMrI8dmCDhwudgG9JL7F9V0g/gnqxs1pAi8X/gK1+Ye2gjmy4g2FwcVnvnF54XF+6tr5vxYeYmodwsYQ6tISVuZVJX8+RBpSfpWplPXLFVCWf2p8/4WB4gySnX5y0f0hg0bNhuncZUiFpQ6KA9IxhMqRIQoo7N7npZE6cRZmoZUiQm6SFnpcvm3d6RX6h9ZBaVS/MtDa2XVO2VXBV6LtDpZWRgj6ikJI0pG+iboaYgKrBkcJgQeHLuIRqvIauQYzALIFYh6qO1JNug3pMX3+Yq6linaCge5cSdEptd0l81yfdQ1WRf4RmZXTNu21T/2q8eIeoL421wIKXnjNsNHqklEdtSJeMm6V+cp14npYBYqm9TIpiiaLNazR8ZqKHxkdBdm5Zs9lvhXxdhoSwfmCri1OkbpKXh/HEaSWmlK90ZjeDZ2KPua1IYoN5IcmQUVF5uH9zkXexZ7asSqxkwNKenJyZc6XqaW2UkobMhst+eHWEnJY1hZdpaaJqTUaAra43YUCxiGuavViFsmBpj02pc1Vbp8VXVf+HhTlcunKeWL24eTNjQlRT3nUac8eanGK8rTtpw7hPenmCfqB6PSRtkKovjFocfWxUZyR3CGtTiqFkmy6XxHeluJWBaZ6AjIivOwa7nW2AL6dgVk9wbqvFk9d9ZWmPjm+eGYjUbImRY2agWX1gnX8odJNQIYSmt+GDWag4cWN0pV87I7JedqeBe1duiHKNXJt7lH8BmIigsaCnSXOvcaV2mYidoFFNkG6cj6Zw1G5QTSzFq2tUlJ2g8mSdsEckfJIyjF5jiZYmtYWpbm+HZoyNRmiOh2xYSoOBnJeah4BeZMSDgVx3UGl6p09/k150gH+3QXV6fa4sbo5kTkoiY3xlpziD4LRnl5Nran5RtneQhmWxiWfOg8uca4Jvn7VWpG62eGy8QYF5tlmT4VjXpLnqerl3ZXmTelp4eVerTqJueLmVd1+xfm1rin2LFTiGiqa81eitddFeiSqHd/9Ha1RQNkV/cG7VhjnxXId/Tj9iuW2QfHiJXmsueVBzYH+ZigVfp4OaXLl+u4ahidOXeMN3VmJochx8b1VXOqhjXWmTXHtu1EBWSMWFAbwzbUaTg2x4xbeIkxhUdqZwuo51i3p4r0ek0HFzvEJweYNNe6qchr9fVGB6knWPal2wtcx1iqJdd4RhnaJhhTJqlGCjS5Fshn8zhpaQOLekr0APjbCE/5EpoHPen1yGaZbVg1SJd5iEmKhgy1phmlGPnop9aJAqkMmUubWUp6Sr4XlttVTM28CrfXm7XclRfqC/nnl+h3nG5niCAmHG23aTK1R/HY85gpNDwK1rbzyq0FZHnqOvZDm9mDatqoZSN5i2llWX5+tmjp5QUHZo/4pcslSFg6Qpu4dkgJFsWn+DaHp+iEupo16kX6R/SWwxkE+ghF2boJLGl5M/nb5ncHarl0lMSXuJg6kKaV2zemBfYqhkqGJ2dqSPs2eKQ2hMmIl8RXdweZO6s3lcfYyrrWVGdGyMtpfdHuvMabB3PaeUgapvXLxhgI49rpKThsOShAu4plOmXlpmDpBmTp2CVl+afKfLW4iyfzx5dePeYLJfcoaDdXyhjBS2bypnbXeFkIF3bMwvlVlQkHQBXNmdFsOBr4Bbb4kUxkhohqx3oEVepEWMcmdmW4192kG4Vkpqhztp0YRwfkKAn3WTWr2nXY5mfX+IiqKPS21X0IOKPqpsqW2LjIj2mYV6hmVbg2J/oq1ZPU14u1FYu5O21rqrgGOfnqhjwVCZmExToImoZl7biZqXrVh5bZ6Qb7TVhHKZqmhtt4HNgGGronNhaq7GZIcBlVhuRsuIfTtQkHM7WjA7x3pxdHp6i6FlcWR5Wo6BSHNffZSGo2BJU4KPh26Ymbxzp3uWgHt4bXqTVIh4VWJ7c4I+d21ZnZuRhotelXJhnnYBnnCkc6uPZI2fpT1Wh5BiSkyEpIN7bmt5W2rJjWOQeGNffXKknGZYtG6ZXXF6bZtbOrp/l1+TrDVzVZx8iHKRgpUVrHM9To06wnNUmK0td85imx9oVIi0bbRJl5SxMVVDbJVkpieZiBxvPHWdKkaYfl1MYaiJa4FbIJCchmyXUXCWhlNWWa5q/460S4mNYT6ZysCUfGDmiqGRr6GvgFBXfjR8ipVkj37FjnBgfYRkaZtGmkGIgnWzdIj8yYF0h2ici10BkoOKm+GVsHy1Wl9Td419VmdIjHPKiZCCuZ18j5GjV4DNhIrYcJCghJW7fH60krVdJHpgf8Y+i4NurGrCe2www5SGo214bsxyP45efSZOPuE4i4eUkepbrU2UvLZUgWdSV0Jgf3Kgm4NRoWx7QWnYV5lkTnxui8J9T3BitpoVgqC/aGKNC95oip6Xao+Xka+MWiuErFmIbpJmw1F9Rqpme5asZKhme4ZwTJaXclhGQqg5KWr/jM+LyJdljX9NaDRJWt2ismyVRq8pc6xiaZa2vIVlflKOskIwi6ewT207Ww3MYUhtjJVykXuJeG1Crjmxt7Muit69bHJqs6JFkjdW5IRholSTYkULnGiATpZjwKdRyV6KsFnJVJRWandPZq6dRZliPG6pto6YZIpgZVSbml4kpJp8bktIiqipTZm1dHiUb76Qfn13uFmrJp5he5lpvn2YVnaKPcxsyniXuG6u4JZc1XGgY3yYs47/Y3W2V1prpZiUn1u2RIsqb3SMaI+GrjBjdXN+QXuEfCiC1JyulaJCVFLadmZpPXlXkD+JbVmONHy6ZF16pbWViUFugHxZsn97YXovgYuspFJW1U5tTXGFLGmeXqd5hoO4mPWZJP91hwpRW9mGkeCWmG9xIENiiVyNb4SFnDl/TIZ5nrdajIOPd2KDmJOhkMijZXKHJIiG/aEqYJ3VQqp62EmopME+V656rmI4HJFZRGbZdWcUeIaKh6N6crx6ecK2SSNFXaI4j6lHzGqnjFaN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wFWxXGxoUHOLU4ufUZ2Ec51nWn6BxpyKh1R8hpFwX36wd5yWgzenZ1d2m2+ien++rqAihFaFeZmhsV5wdm8/nrB+5SKPtH9FajxUbXWadMlvtzZ9hm9w4mViWn59nCxSwY2/smOYYZqGrvYaYbxGeqyLPMZuoE9qlbaUTWKlY2+C6P9OYo6VfmA5qHdxxJNC1KugZFmDkT9nOoFqotZogY++H2q5QXlebIm1Ro57llmjNG+inoWBenWf1JW7omaTs390pZJkK0lLiIBatX+dfFZ2WYxxinFleqZroIx8dzv0erWRi5fCaot1AWCDVIatq1lqXntTjIGAaah02ntkXp5yciBlZ4yui3Iii0nGVl5waDloczNlXX53XF9j0H9xl3J7nW1zdYiQhY13YG1mhl50WXe0mlSNmnJjFmF5hHV7XJgs95CENkSImHM+ZI5fQWqNgniXco9xc29WbambOnNhUqyIlnXLmHegAbB6f0B3cseMi2d5fHiKt5M6RXyLsHlwvrBVZU9us6LmVW6EeH5oR36YXoOVekdyjohuWrBLXYOLbyVwatGedz5TR1ttd3cqXHhpiHnHhUd06Y+QyJ+AegGJoXtVQMJualhTomzOgFiqe3GlamVyfJmGk5tenlCVbKeMaZFsm6Rac3Y0m5xOY1t+hDa4SoWjZD6cokmRZ5U9eoRRdLOJsWuJg2xbt8dZVlLQcV0/rXWyeNySjVRneIFdip9vg3uNX7tngnlrcU+aaE5dooluX4a+eKlexaeqz4CYiJEVgcBubWY7PkqWdMQ5dUtOZ3lkrFt9yiR5kec/ZGSQfGF1b8Rwa4SrhXl7e3CDhGKYn4ytdTuQhZ6sjIO5IFF7aXZ4kTPebkaTjlSJPlM5hoKhpqIrgEJjmMFxqkqvjYKiXIBpn4yIe8s9Mnt1YFD/aZiJm+mGcFpzjqlwl3CtWyhZgIZvYntOgLBiu06HIcPBrYaHwNo/epiWs8ePhoVKU8g8fcSQn14eVjknimYohkpGbW/NrNp4wj/AeB2cuXOO/6bAUlWqnXuRhnKfYXcZkZB+q2++fKnpOoque1OnQlQ1tb1qVcGhjURioF99c5u7YXBqRpxemokvqG9kWlRyiG5hiF1Fenyeux9sj8uWnamhsX+wsZN5lZKCeZJlflQBaIaCirNjtYhAPpuXg2izNJBxlfBKd3B2WWJ/PoRNdKO7noKEXZe8ybZgTXsKXY5vrWDGTYpOUzKOZqRPyYaEi5OkLnVsnruuK3xqO0lHgJl8rHR4bGGRU3taXYd2lHdHWJalcYCBO0eYQYS1mFSBhrNqtYHAxk6Mq1SyXFCUb5VmloFfY3KIk013XGJgUJr/W596i655i2m8k4l5X4Chs4VzdVKBR11XR21yjyJYXZeAQVGsZ0W2j2K9UDtwj5lkvLKNdX90RqFsjyyRfmhTgZfTcaDAtnZ7j3eFkpJpfDhnoZWPjYvFdoJFm7eha22OUHB2jpp2bX5am12FVpFsxpHibcODwqt1VoSyd1mflUWLbnJ2WZLJqEepk1SIcGGDWrprWlg4YG2BVplTCZ21Vb+wiAFxjYtyo47PLW7H0op9T33grE1o2k8pk1NmeI/Lk5mXqVDAYomPk2KypFeUAVl8iJzigmKjaY2vVIg5iqtiWc5csrYlQ5RWUjmDvVBmr7KPZnaFPsB1esGO0l1xWae/uYBPc4mVctXRLUaMar+eNlGklqWLfCY+nmUlloJnlT08RZ1Kbq15qks2aGNci3JbyGNaeHmTbJSBLO9mOr2UmnqMp6CZd5FjPco9Vjo/TKrOg3dcfWSYoc+XUDdsn5BeiVu3e3p7k2xyfHKgdIpkT1xoxJpluiR+rYVXQ6N5Vj9zjSuBQID/cX2PokCNbpOPbY16bL1ie4xPn8ltTDLZqZJ3mKeRj5Vjq5xjHaaamZiLqGt2UH2sd2JbTVu0fFllWX5ik/+LZGg0fYNed8Bqoq7fZ8FuZGpxS3p8dJSVRotlrcR6k5VKcJOKJaGKspJnrl7EaPNzTYSGe5aZjYt6e4BwmqdwirCSSI9XhGKQfnuum6M8r1RsZ2RSY1l7ZnVud1hPZoiCllubGW6khdaEjHJrl4hmc8qPi+toXluhns50wNbffbVcYoJ7m6u6wZFziHqfKZdXvE4jDLWpSGevT7W3g3SinoinkYhckrVvcH+Vs2k0asA+nKl4GgHudZZ/mYWpdYJ/e6fqPUZ4LIJmwJ2wSUmQc8OXhDxzfkeqNWZ2XoMecJt1IISliYWXe4+SQ2Nqr9mWbKdat2d6XfJqnl6FadWlsXGNRaSNmpSTbovxaMxYcXx8akRYeoV80ZN+cv+3xd1tOpFOtNHrnYKLQ8d6rrlonit2xpF/N27LY6auFUTsGyT5gaV6lZSHnn+ikMRdLk+AuVqVrHKrcnnLY6Mz0kWfeMU4h0U7ZJcUcTHMBVPxn8oViq7cu5PyjcXGP7TnXrVLeZxOPYZig41QpZJ5gHF5PNYrO1uBu3GNh+e3kGqpboxzc2eDQ5mE63pDj52HWpJAAQuyk2E/aWA6d59ossiZZbWyi1OINW+QR2KlojdelLUtIF5tjbNwa4S1YjmNlmpaaoSLaYiAiJqzrl5gN3i4uopYgIKZb56u3fFSm2YZXa6cgKZn3nZwoiGlt97yppRGkjKPT7t0hGq+iGtom6SGrl2ork9BkyBMhUGHc2Cius1hVkphNYBkQJ+c9Y+GkyBKhG6weU91PKZ+Nq2dwjLCqXhvRC3YW2yanMCDTn8CeZb/nLeOgMOxh7Z5pWhJz7O7h194fKwly3mqqzKelI/5ZGyeXdY2kXhzk4jDgJqMuk1YmVZLvltvRFuOhZVMz6zaiKFjUyF6n9RAfbV+hmidQk9BCWVQdMN5kdVw3Yq/T37dtzlkV2pflm+Ddpihn811e1tUjo1DATgujlZ4SyFfeb5ycbm/nsK5jpFVm12g12hxV6JF/G1gtpeq19V9lEV/e4t+Ro97woCE2OykpVuKjlpWR2aMk3ShUKp0p15hY5KVqra6aZ5/v4Nn4y1ob6SKbSQsypU7dqVGdYKRn6JEl3HOMI+pTYRxRjuCssawqLFzcphbqaEcNuKJTDX/gWSeeUGMji+OpZF4nH1XjHFhUO2BZnrXO2DU1n5cqKp5urRIwTN8bqVhwaB+sNy+fIlyuxSGa4qIZUyhlZayvnVuXmJniX11hVmAgpBka4Kck0iGPQOObKyIfGV6kLyAlymcdOF7hCZ3P4G1aY2bnbC8fF5oaWmbb2OXZU+ChpdJea6RlH5wcZ1e4q9upYlopL2XnYVuXXd/dY7/uMJkrZX5nGeDw5uhQXZ3ma64t9CxooaxQ2huWIq+Xzt6dI9rs4Blf4ZoeYWtiYKjOsKMhZBWpXhiYYM8Xpd9PTtxb37DVImpxEx1flwsk495mK14czfgjqRlXXq7bblrdZpMgniOyYmUWzjMk6qWzWd4RuWl/zF0i3x9ymNTkXjPIste/7isex+Kvd07nmPYsoBQtJ1lpMufQZFKwSXbi22ew3mVIm5AYZRLzZfoQXwZwrtso/tjZyE550U8Ty9dy7hZpressa2+Z0V/MYqUhSzfhJ7YuWNoej5OxFOTdW2ajT8nam6Ny4SyZqS9eXykhmZRi9K+k3ZYREewo2t2p9WClpYdYmc+mraFgrpEOFd+e3WTuFRlY1zLYWCI0F2fwLmKpndBta7B1TR0P0+rWjZfUIFgZJ0rmTygpWFLkIO2YWx1QVaFTViCwqRRkdlikkuRm2hOc2FYpnVUaDVZpHO4OLoBJKuiscN/iIWrQ2uYXPNUh7FeT9WPSn9dlr2MaZmIl3fNJldshss5XoJQWoVTpMg5cz4wF//ZUDifVYeLlUMx9nT9hfo2gFJvgblCOY4wc3udnpF0bJpMPuORfF99UFZ5Tj2LpLhzlJGYiug6Una8EoZIUpy5a1idljRwhqIko2Cb0GbBsEAf64FkFrW3e51Re3Fx6aSV442je6yUMJWbU6CRhXo0i6ByjYmujkp5ikKEm317iHuLg4qUtMGaiiOIlYjBmvmusch7RqSBlauXLntTQSKfnIJapVVsf6pZhYCZf11nfXZlbZF5OWdsl36PsoRtbXF+VJhQLHODuDeWpFN1lV+lk5CfnKTMoZNLnJu8jTVMAUK4O2y4pISMqaBMtZ1wdrV1gENuir6Hj1J9qqG8fli1hmNttmuQWli6b512rkqWn7dueaFRf4FkmbBs6qVclq+KwHKNdWJle+SMhE+ClV2Fh3s8c5DSx7Kde1Kwl5STXYGypG9k2pOfgp9TZ6K2fMpifINMtqyZpZORVpCDkmyAqoJ1/4OFU0DST0ipdWvakoKQZ1V2sYa4y7KAgZRaXHF4NKB6f56pdqyAoqiLOqVqq0d2djdXNodmlJmveI4rOauMnXlval+ibDaSAfDMhoJ/fgiLqeh2TqfMe9mnn4yLeJmAqrGsEp2rsKViYbFPSlKjhT7XgUNJwFLAfNB3DSBTMHxSiap/gnJXbKyWhM2glKR3eIqFqqGyfW6WaYB+qGetYIKWklSahmlZNYGVeqVxiZ6TkYdhAW5tlmqnpqO4nLKOlI+CleXKd4uNjYadaJ19fpp7r71pTYGfr5Cdh9BecXe1gLVt0nyViWW3gjS3dU5ufniNZ76chFWRfotzY6NypFPAinSWpVqEm5p4mCRxmHWGk3N4k3PPi6fNgHdsZJ4kp6ito324opd7ilUy/6Bhi5Sqf2myna8XeK6SbJejjWRwZoeZk52TVzGkiJqYiFd4joRXI3V5g4G7fVWdhmNjU3uUvxqhNbZbOYNvko8yhY6Tr4yTmW2XWZZbOUNvaJR9/G2dtjS1dXjch42LJ5Vgt1Wcv3XZzNhPglsmGKsm2Bi/trV80Myre72WqcF5T07t1YGJJodmgXBsxJEBGqMcRnWpfmW+2zVNkMR4nFc3M2WOf6+e4ISjHlNmkS7Ykby5mpPKNbo81l83ur2/329JZWt5movDjleB4XEtrJbfrCfjfmXnBGfcoF2eyXRXumyGjVTei3FiWp5Zbq5gi2RUVoGHmnx/g2+YyHSPaXhxltt2hJppTl+wW6BQeFqSgEhniLhoOYFUaoReip6InXmMN5dkmm9EeKyAUoh1fmIBiz5HlJnKRqNdcpqXnJCBYlGftW5frkSyvZd+dpcuTXisV8CqT4WUyHq+l3mu/2V+gowcd0aMYb22UGBfwqOlY4ZwUpOqhWHezmF4XGNBiWJNeX6Eu0O1eag2w3JYWIWzhGFramk1vFik2GvG4ZOomZWUm0DbZWdSzH1zaqV+ToNIIZRYbUJxuG29SKKNhqChjFBriWluXtKat3+HP+xjv7dYfqBRnl0iXmlDS7yFoWWsZ4WZ4WHHcUd3ptSOcoSjc36QqrxTn6J7eIx3z1ykRYCQ2ImDuKIqeXKRH2CdW0GDWy1gd2t3vnC9qolbSJcvYZBbllMqna8zQ0d2fGZpTv9JrUS5taW6Wm+ejMx9S05lcKDLcqw7cLNilXe9loWOrMx4Vm+GcElEcqx0TFaVjCazl7a5QHvurpRNSll2nHQHJVuZcU83t1tG0WJbL1Wom3H/Gye1ZdCUwU6FT0obZwS8dI+Iq4rCe3C4f13FO2qMfQZvqGqMmDrpu32Zs1gEtNumjbV9TsGjhYtDd1GoWte+YseXhl7DrK1quIWDYF/cXnhsa5dcV33Fj2tYezRAT395LrhxN5q8fJCLlrNkc2ybeohq4xiPrOuCd5h9jZ63XHMuyIehxDiqiJaQJah8hZXOSm+Fp5aviaOrWYsNqnOjVTt9dIp2Un2Fs8Z4P7WDXKRFiIgjj3d0uipbr6aUwC6gWV6X0RaSw5ScAX5PZ8G+hozZgKBWonpOmGudUF/CaWuLeFspu5c3ZjV2eXx6jJhY341ndIdlb2m5TFE2WoA9U9l4RGOfjpeBedJgf5SBKJEan1uHe6+AfzdqkV66hY12QlxhToxQi02EwaGCy0lFuQFvPYG10md7WZ40QKJvZhBOwixlY6KPfX1AlmtfRCKBOcWyiOlsf5pFdVvYkJJ1b/9vy/VsuY2AX1eYqrMvxoBnc0C4f4dgL3fHanqtNKPHyY6ym5gtp2VwpnCLno/msbOoKoyWzjiGfl2PZ3RIW1O3SepCTWhxXIWKv7K1zGWahOB/yCuMyGpfVKhTWBShjW48r4uHa1WEVK6Lg5F3rJFwcryAg2HTn2OFpzSPYS9zk5VFImebeVWNVniw1R7lli+hzVIJekfVbi+dcoEBhXaFrJqJrqS0BmpiOzSMpjB+fYCXg8CZySZdP6CtnmybyFdzNEl9plzrlfNLaiC4ZVCqPVJrjKT8RkFfhla2o2NizKVdDGFPpaNRyYaC295pizeLTHCPgj1Pikd7K6WLc2plmE9evEOXYi1yjL7Gwpl4vpV+XWqwln+FPWqUlrmWvV6JgHleUZwvU4fBiKWKhoFJnXh9coamXYaKd5NpnoJzXeG8Y6hS1VVVgXeBYTRLbHeLY3x5i496PH5/vNC/kcj/UFxrpj68n1eik6Voaq5ybG1ceduWeK2ogX6q0IeRf22QdJ2itpOAn5R4TJGbUZWYZtqLWnR4eG+MpIJVcnuPdmhmbY55f8RhkKyWcYaNLnqHVopIfJGHYW1hg2uxhpCFjEOwyrSBmpRcmVVYmZ+nhH5yVv9sr41ke5qckYPGonaYPn52qWuKnnmifaBtU36ohXyHloaDSp+Kjuigg4V4tLyS145YrZ69coZujXZUningfjRiSsyPX397rnHpUDeXdoSKMruD6fe5erJug5KbkqONf1lBm4WJe2R2nuaMTKm/xs6JdpV5htbLo2O3qKCyj3f/i5Gmg71ejuLNNTV1ZUzyL8JliXttQGaek5CWlG+JbJR1PqSwe46hk3CSmpF85F1qoadLcsZae5sVyDeBkilxUH51Y3WbNn2MnECad5OTY48jnqzjXcG/f3WaPHp5bJutuLIwnmin2zNtdYqTYayiGX2EnZCm1NfMabtACYBeptGyvXtslIckV7eZsX+ajJKVlp2FoVlDf4hZRDae/27fWl7SgcbvZH+y2oNcesl7lj2GcmBNEWFGQYS6iFqW1sNFw5ciXm9tk5Okqme8Z2YkPb2wisRCv3N5m8pekWQ6Y5ej1IySdJSuujPPilxqccWwT/+fJHq3yLhAQ2Jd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]==],
    b = [==[i5kaoCgoj9ok4Ja1oUpewx4PgJjjn+hQnR1HrflglmyBzogYiPm/jby1ohnan5gHoiwarHWv25m8fR2Wf0n/l8oImH02oU6NfazNrzonqwmkvfq7//njqrtWbBjQk16DcajurT3vpLgftHkYtPla9tk3l3tpbykLn6i5oMav0FhKjGsEk+gevwuMrehtikmohgh9lu3OW/w5iGoKj2eGpxfgr3jzlDnhwztlmh2tqCoe2kzspgrMni9SvplAq07ohWfFccf7dbfBfRg9f4dHcsfwdAbXjAX3WYa5b9djckcvaRfUhGeSinULdubKcBfte3dWadgnZ8cumcYDgHfPcAesk3cygpgsbNcWg2gffld5a6hSfNd9Z/eMm0fOZCaZhKb4bWaCdocBbueMdccYa2dreWaPcWfbeJc/deeMe3ctbCeOZZZhc2d7csbEemeCfqgYdcede+a8eNcPY4fSasgkerfEdthnd2YZcjcYbvcMcGXsdjapaSdMehe8fDbieodoc7czgRgCcwiKf3fem/l/iQgYghgIfVdjg0bQdieqirfvhDc1epclcTh3fjhdfGgicddxc2haeUfkcUkKc7fAeofNkwh7edfGjocofojukuhCbOjbh2cYgPkFfNaOiRiMhHiveJdUejgUgbgXjVhoiZfLgAhwgichgXbjbOeMipiEgqfmk/g+jqcug3fLgjdhiUnUjOdViFZ8iEfxaFcxdpfSg+hIePiFfZeOexkXdciXeub7i8cadbfPdxhAXYo+bBzVU5kusij732NO//bXsUtoHtXYMXNNR/W1NoULOgKhyIZbNrb6MIXvVJFbFcJWnmvRnBhcTGqWS7uNV/ZfhRumoqdwffrne6UtcENMhaQ4Sz09/EGOeN]==] },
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
