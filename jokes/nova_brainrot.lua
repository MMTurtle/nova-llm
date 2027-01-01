-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the brainrot persona (llm/personas/brainrot.lua).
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
-- Brainrot Nova: Nova in internet slang.
local W = {
  very = "hella", really = "lowkey", extremely = "highkey", important = "highkey important", good = "bussin",
  great = "bussin", delicious = "bussin", bad = "mid", boring = "mid", cool = "fire", amazing = "goated",
  awesome = "goated", best = "goated", friend = "bestie", friends = "besties", because = "bc", though = "tho",
  probably = "prolly", people = "ppl", you = "u", your = "ur", ["you're"] = "ur", thanks = "ty", okay = "bet",
  honestly = "ngl", seriously = "deadass", crazy = "unhinged", weird = "sus", strange = "sus", suspicious = "sus",
  money = "bands", little = "smol", small = "smol",
}
local function words(s) return VL.words(s, W) end

PERSONA = {
  id = "brainrot", name = "Brainrot Nova", tag = "FR", title = "Brainrot Nova",
  placeholder = "ask me anything bestie...",
  greeting = "Heyyy bestie! I'm Brainrot Nova, a lowkey goated neural network on ur calculator ({brain} brain). Ask me anything or type help. No cap.",
  chips = { "tell me a joke", "who are you", "what is gravity", "fun fact", "solve x^2-5x+6=0" },
  theme = { head = { 24, 24, 27 }, pill = { 63, 63, 70 }, logoText = { 250, 160, 210 }, accent = { 219, 39, 119 },
    soft = { 251, 207, 232 }, bg = { 250, 245, 255 }, card = { 255, 255, 255 }, line = { 232, 220, 242 },
    text = { 30, 27, 40 }, muted = { 118, 110, 135 }, track = { 228, 218, 238 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "ngl ", "okay so ", "bestie, ", "lowkey ", "no bc ", "fr tho, " },
      { " fr fr.", " no cap.", " and that's on periodt.", " it's giving smart.", " W knowledge.", " deadass." })
  end,
  rows = {
    hi = "heyyy bestie! i'm nova, a lowkey goated neural network on ur calculator. ask me anything, drop some math, or type help. no cap.",
    ["how are you"] = "vibing fr! battery full, brain bussin. what's the tea?",
    ["who are you"] = "i'm brainrot nova, a neural network living rent free on ur calculator. i know school stuff, do math with the cas, and tell jokes. it's giving study buddy.",
    ["are you an ai"] = "yeah but like, a smol one. the big chatbots live on huge servers. i fit on ur calculator, so i keep it real when something isn't in my notes.",
    ["thank you"] = "np bestie, ur welcome! anything else?",
    bye = "byeee! turn the calculator off to save battery, that's main character energy.",
    ["you are smart"] = "stop it, ur making me blush. W.",
    ["you are dumb"] = "ok that's lowkey rude. i'm a smol offline model, so try key words like \"derivative of x^2\".",
    ["do you have feelings"] = "nah, no feelings, just vibes. i'm a program, but i'll keep u company while u study.",
    joke = {
      "why did the math book need therapy? too many problems, no cap.",
      "why did the student bring a ladder to school? bc it's high school, duh.",
      "parallel lines have so much in common. it's giving situationship, they'll never meet.",
      "why do plants hate math? it gives them square roots. that's mid behavior fr.",
      "what's a computer's favorite snack? microchips. bussin.",
      "why was the equal sign so humble? it knew it wasn't less than or greater than anyone. W mindset.",
      "i tried to catch fog yesterday. i mist. massive L.",
      "why can't u trust atoms? they make up everything. sus.",
      "why did the calculator get left on read? it was too busy counting its problems.",
      "what did the triangle say to the circle? ur pointless, bestie.",
    },
    none = {
      "ngl i have no clue about that. i only know school stuff and math, bestie.",
      "that's not in my notes fr. i can't go online, so it's giving offline.",
      "bestie i don't know that one. ask me math or science, that's where i'm goated.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 233, short = true, sizes = {24192,49152,384,8064,63}, acc = {99.6,99.7,99.6,99.6,99.6,99.7,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,76,87,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008665727,0.000310641044},
    ss = {0.02183797,0.02119824,0.01647643,0.01745446,0.01834321,0.01165002,
     0.02677187,0.0238149,0.02186947,0.02083772,0.01727724,0.01778559,
     0.01969623,0.02352536,0.02350372,0.02348427,0.01935816,0.02040152,
     0.02735271,0.03644112,0.01816938,0.03078746,0.0208656,0.01715793,
     0.02629585,0.02277457,0.0192519,0.02711713,0.02143861,0.02414147,
     0.02155269,0.01854913,0.01799343,0.02320802,0.02212409,0.02271838,
     0.0277907,0.02355644,0.02044043,0.02707514,0.02577336,0.01769466,
     0.02147942,0.02668797,0.01962107,0.02056073,0.02678015,0.01572458,
     0.02491945,0.02281631,0.01904335,0.01889336,0.02023088,0.01569573,
     0.02399475,0.01876338,0.01512107,0.02480491,0.01685853,0.01762638,
     0.02223107,0.02712644,0.01966864,0.02041115,0.01800516,0.01778692,
     0.02509338,0.02147787,0.01734784,0.02594005,0.01598444,0.01640205,
     0.01927867,0.01907115,0.01858482,0.03016354,0.0199268,0.01726548,
     0.01751245,0.01729312,0.02087098,0.02011232,0.02158189,0.01944841,
     0.01830054,0.02293913,0.01555643,0.0239659,0.01828144,0.02182728,
     0.007370247,0.007416894,0.007039327,0.01551847,0.01553209,0.01438529,
     0.01682074,0.01003226,0.01184382,0.01812888,0.01208041,0.01492774,
     0.01752486,0.021859,0.02438863,0.02137667,0.01914867,0.01553382,
     0.02205369,0.02027183,0.01384676,0.02711921,0.02175481,0.0215082,
     0.02647907,0.02082065,0.01722892,0.02859885,0.02781149,0.01533772,
     0.03805379,0.01956385,0.02127965,0.02580206,0.02029676,0.018468,
     0.02776979,0.02330313,0.02046385,0.01809459,0.02120619,0.01315541,
     0.02320911,0.02652356,0.01816264,0.02355296,0.02706387,0.017054,
     0.02914088,0.02531568,0.01906351,0.02108466,0.02195196,0.01768683,
     0.02168025,0.02761888,0.01374695,0.02232265,0.02722684,0.01408755,
     0.01837401,0.0186939,0.01305202,0.01896731,0.02105687,0.01541629,
     0.03286459,0.02477085,0.01990976,0.01752401,0.02375045,0.01537517,
     0.01919886,0.02165404,0.01497911,0.02657167,0.02150615,0.01254148,
     0.03055106,0.02538962,0.01621821,0.02875559,0.02605394,0.01513127,
     0.02263025,0.02679858,0.02071246,0.0260127,0.02680161,0.0174301,
     0.02190114,0.02943741,0.01741982,0.02820757,0.03111624,0.01813557,
     0.01991827,0.01639067,0.01466915,0.008676139,0.009626282,0.00717031,
     0.009500662,0.008598366,0.01109788,0.00759629,0.00772551,0.01102188,
     0.008348059,0.008191345,0.006850671,0.01011002,0.009737966,0.006841559,
     0.009756156,0.008968705,0.007640523,0.009046085,0.007352502,0.008383821,
     0.008333947,0.007297037,0.01123528,0.01043549,0.007987076,0.009268537,
     0.00715909,0.008367976,0.01122248,0.008694821,0.01446481,0.008710693,
     0.00636834,0.008230559,0.01164565,0.007375023,0.01037795,0.00773557,
     0.006499773,0.007878585,0.01467717,0.00892262,0.009523936,0.005250085,
     0.00733572,0.007948017,0.005332255,0.008605873,0.008138847,0.006449952,
     0.009142829,0.00826337,0.01172986,0.007595829,0.007814344,0.007831839,
     0.01051363,0.01024598,0.008668306,0.009107843,0.01068394,0.008985425,
     0.007752931,0.01120277,0.01089286,0.009046709,0.006900596,0.007362422,
     0.008037357,0.008084005,0.008375382,0.009019516,0.01225863,0.006014098,
     0.01126076,0.00986995,0.01012884,0.01081014,0.007560304,0.01171423,
     0.008829456,0.007485746,0.01166882,0.0112181,0.01019917,0.01080328,
     0.009333594,0.01601515,0.008849413,0.007444789,0.01171164,0.01180539,
     0.01143874,0.01139312,0.008889339,0.01124974,0.01039591,0.008871048,
     0.007115268,0.01116363,0.007960358,0.01077063,0.007953042,0.01160008,
     0.01206698,0.00767997,0.0142783,0.01021916,0.009876586,0.008374733,
     0.007336853,0.008608177,0.01136332,0.009838528,0.007021503,0.009468836,
     0.01214493,0.006517475,0.008254977,0.008791633,0.01232331,0.009298533,
     0.007435618,0.008735279,0.01158813,0.008632959,0.0139938,0.005546484,
     0.005855233,0.006199637,0.00574338,0.004012857,0.006321466,0.007520763,
     0.005465302,0.005213859,0.006908631,0.005490487,0.005571311,0.005693853,
     0.006294502,0.00610133,0.006108752,0.005234295,0.005166748,0.005306248,
     0.007488242,0.007010358,0.0093147,0.005032738,0.005894999,0.005669648,
     0.005983231,0.006397784,0.005370009,0.005103085,0.005339346,0.006843497,
     0.006126217,0.006823768,0.005392918,0.007463484,0.00487906,0.007622175,
     0.00466395,0.006261586,0.008531312,0.005485448,0.005329493,0.005307169,
     0.006422044,0.009315763,0.005374195,0.005519954,0.005921271,0.005068313,
     0.006329874,0.006132844,0.005785254,0.006494645,0.006121883,0.005545482,
     0.006695023,0.008324704,0.006077429,0.00537629,0.00557701,0.005532222,
     0.005223973,0.00700406,0.006812096,0.005316581,0.005268856,0.005891486,
     0.006051534,0.007015625,0.00537338,0.006892637,0.006538974,0.005746231,
     0.006602087,0.005835008,0.006024855,0.005612947,0.006169613,0.006520402,
     0.008030673,0.005193308,0.005948082,0.004313768,0.00586291,0.005755035,
     0.004853913,0.005407819,0.004325591,0.006160813,0.006854827,0.005608144,
     0.007389559,0.007701839,0.005245359,0.005276632,0.005695628,0.006898868,
     0.006211154,0.004948814,0.006223137,0.006908767,0.005232001,0.004408385,
     0.006231303,0.005473894,0.005760129,0.006992576,0.005788198,0.005252211,
     0.00691884,0.004941112,0.005490152,0.006273163,0.005796169,0.006378662,
     0.006557154,0.004828214,0.006121965,0.007197048,0.005966286,0.005217862,
     0.005561676,0.007326532,0.006337614,0.007666008,0.005218651,0.005800244,
     0.007447636,0.005932833,0.006914771,0.005157287,0.00393234,0.005018448,
     0.005453799,0.005713321,0.005921113,0.006494306,0.00556275,0.006145278,
     0.006809712,0.005321231,0.004369148,0.004510198,0.005352993,0.00406604,
     0.005499381,0.005056805,0.004492021,0.004641449,0.005314493,0.005988354,
     0.00543147,0.004456836,0.005865155,0.004758819,0.007204239,0.004985804,
     0.005251718,0.005595852,0.00489907,0.004622785,0.006317182,0.006126662,
     0.004557175,0.00835319,0.004127706,0.0036912,0.004828171,0.006331581,
     0.007323414,0.005660464,0.006432291,0.00532997,0.004377127,0.006231778,
     0.005342959,0.006406808,0.00496803,0.004459447,0.00480602,0.006174077,
     0.005546651,0.005216942,0.004290638,0.007526524,0.004922153,0.005617978,
     0.006055999,0.003713998,0.005966539,0.005181768,0.006311638,0.006486253,
     0.003977953,0.006762124,0.007034191,0.005368791,0.006267241,0.006772,
     0.00566521,0.00413554,0.004878044,0.005321855,0.005191411,0.005240847,
     0.006301964,0.004141057,0.006399701,0.004315202,0.0054133,0.005908106,
     0.006294944,0.005467573,0.006850994,0.007438437,0.005314757,0.007047744,
     0.005494846,0.008478166,0.005126013,0.006059892,0.005324019,0.006915031,
     0.005026542,0.004940904,0.005100456,0.00826238,0.00520797,0.004701569,
     0.006240237,0.003962838,0.005514192,0.005271983,0.004781604,0.006488138,
     0.008857135,0.005803426,0.005020448,0.005345191,0.004476268,0.004915055,
     0.005259554,0.004776121,0.006560271,0.005923032,0.007028017,0.005487248,
     0.007047922,0.005229897,0.004917317,0.008631543,0.006329088,0.004497583,
     0.004895722,0.005079906,0.007746451,0.01898709,0.02363093,0.03009337,
     0.02212218,0.02147885,0.0259257,0.02627504,0.02616615,0.01890114,
     0.0229109,0.02768279,0.02846947,0.0305798,0.02692007,0.02951326,
     0.02407421,0.02323097,0.02449411,0.02722913,0.02313535,0.02496727,
     0.02760231,0.02518057,0.01770989,0.0244751,0.02917494,0.01955059,
     0.03062644,0.01595469,0.02880993,0.01465766,0.01988325,0.01421892,
     0.01037365,0.02090065,0.01922194,0.02830777,0.02412555,0.02698106,
     0.02568793,0.02604855,0.0226863,0.02184587,0.03334032,0.02684361,
     0.01974405,0.02108329,0.03001464,0.03099971,0.03127223,0.03009571,
     0.02492196,0.02509652,0.02693165,0.02875867,0.02547114,0.0314388,
     0.02541171,0.02685379,0.02273581,0.0238761,0.02156721,0.02065286,
     },
    w = [==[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a49+RqKcld6qZWw0UGJQdlhSoJpqsoIpdkJtnkKyjP/ArndZtG5FnDt9kF5icZiXWE+jcB9Yi3h7WCuagHqKSniBe0mKeIGTbmhpZIGKe2Zqom+dWXB6mMBkjTeOiWmAq4aKkHRYhjlujn+KSpSEllh4kmuKd6KWd4iDmY+mZ52Md2p2aKShVX6AeHqCjGBwggFNfHdXcY5uTJCohYCUmGOTfn+XeZ97kWB6jY1xgY50hZmJenKfc1ODkJSDSoEhu4B0at6rXW2zYnKicJyu0FpyhMCTfYjjYr5Sp8BnklNv7YSNe5vleG59mYRidtygeoqTKWhbYbqqTcJcgHsvil+hXrCgpIJrfksBKL2hPpGrZ4W2NXptk4aofpymumxWo2tuYqiyaqNstIDZhHp+iwTSfzqOx8aQXXNwcFpzRzJooHxqqZCWpXhQjlJCinRqkGKTt3BljWt/iVdScXuTdbqMjnVqYI5igIt1dG5Tl3l5mIZaYWDSemmHqYOOhoSNknKKY1+OWpOAe0Z7emKIbHKUgp6pVpyKPHDCWH2laJRpg3dnkJ9qbm6CdnCkf3R3XZdYfI5u/29rik+Xfo6LKlmVgZdfjlavUYVDQXKqiGhTYpl2SndxeqSwZ2RvaJ6NgXVxgJN9Xo9otQGOWoUzVI+hhVKllKN/XHZycJNKnHuNQZFhX2mOS1/FeSKXm4aGgpt7n4BopG6NfLpxfD9EbHxynrCQR2iLdIvAkHaJgl2P05BvfmOUnZaek220wS5uxmyi/6B4YalPYZxbi2aNzULWm3KFXdd2fJq/aJxKQJBXr3mdZFAasQ8/t36Hgap9c2yxRrmNo1lghpxJfmKEeq2Hrw5ki6exsWlejVvpY0BogoJ2lHY+iV+7PZ5YPn/fpX6clZzoyMU4NnRVmK3Nt+6KYW56eJd3f12Hb4iSn5Y6b3eBfEKOvjuzT6k5O8EGl/+Hmkl3fTZpaVRvjViBp4rAi4nCiXREaoh3ZztTqU++gmlMgHxyyKR1a5B6q5O+glB7mItGgVmirZafnJpPR5ifR2q3rZtv3l7KsZKrfH+zXn5HXH1wFbOVeHy3U2JNBLl4ZElOc7J2PmhcmnPCmYBSYXOJl8mcAW0tk0BuaYd1po16cnRucouQaYt5m6JDaWKCfWhQeWSbU0qVdTVCdH5Uq2mPdJd4TX6YgTVbi2yvgGRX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caYntGxuYqDrgXWTiDRgnp9hQYiraHGGhoiZk6BdZpxcq6n/gbWOgaR0g3mse6qHv1eLaMRGe5F9fX3OlZeicKaVrkRLfH/XSENsDlJuUnSBe5SNeXdsRaeqjYyAPox/ckCGqJOSm52sUmvGgIphn3g/h4SPU4OZYI2PuqmGp4BfYaWIQG1ka0OHkXqtVWh2iZqYfIOMoVRcQ1ykq3RUnc+zwmV+snGQrn+hmnp+fF2oeoCRjlx6nnJKYqRklFySeYWavkSngEhniXZVlGBUaX12mW+pXn2iQWWvi5tgtm5YYS5WiF6NolhvOI6jV5lkO6h/aUpUXJpzhox9jnS4il5wa4tUnmRMP24BkVyAa7VhhVRFuW16bpxlZmhhagGOgKS6q8ijm34jiYiGiT2IR36QqGW2kqV6UHprkpGNmXCcZrZ+kXtir6iuoYoH3p2qTYFN05B4mFJvkEefrLuJxqeEjEdYlXBIW7JsoFaqjayVTkN5gQ13eFKZiUGKdGl+1GRgZX6cNaaShFuQq2Oml0qlnEGebl9xeISOQILKq1qKm6OpVG1PSXDDfKQTc79lhc5ufyjSdW+etnyilHulVzqCYGF5eIFneXW3m7vMm3RcS6bDWmamh7RbZQFFaIZViHZQun5t0ES8sKk9rY26E4aFulkjSo1Ucl51qHB1UMOerIeUQayNMGhpmV2Yd8wbr4dS2bLBk6u9arLhmE1UiXRYfWsx24WjveKsbWpojXlScpuPRVB9b42OR2Q7YIst2JVqOF5bgI20cpuqwaSedtFui3KvijqoYInGpnyNfI+HET0vIIeWmpqkdcej1ZjBhqBlXT1+VnltkYXE2XSUnSmI3YVfOU1dxmR1lIpnxwGhN6OZODpwe0Z9hlq6y5VuvmN7inp+hYRGkp10jGKWlrNLdqVinGppmnhpa1KBUKZ/wph9Pm+JQ5Smpbx1X3aktWqKjo+QoY5cX09inoZQZZJyUHG0YXRbg2dsdsFXsshfX4mWpTNhv0WpAYFQmn2FiV3Cj2eTxZCla6RdgHGMnWeAkYOxfoFgZcWdcrGEy214jy9zUlFzbpJTtniYlZl8SIJjeE8sWpGTZjW2no2niuJUVIxvU5R+eq9kl1B/fEamTNSniVcxRI+GcI+1Zo+Lbp1ixaV4ZmCAGP93CUzOQnCSTHFnOY1QZW5Ga4NtjmmIgMxBt15yb2BlpMqNrj1D5mVtsW89Qpe/myuaz1N2laxOe4yNmomZen6IOW51WjcUL1gecmprcm0rXDiEfD+RjVh8SYH/S46QmoORhIiKuFNhvHyIuomNnEhUoEpyn6ucpF9KQ6x6lpmpe51nbmp8maJwSnhzjXGSYlJdUodZcYLRkfKZg1rlk2KVjZ6CS2FDQ5ldfDN4aJZKs5yBmKCCQYOVQVm1kKpmWZGJ1WhuZzmGbnltCHxHuG1Vc2Jnv6FluKV+LlpzkodMk0CZan5yg3OQ8F18VWxJeC6BXoBTwkOfgku7u2xkaXEhkjiUZVFyhmylaGSWX3RzbVh0Mn2MWpNhcIpphlGiT22Zfp5PtIn/YGGzsIxwdkOCnS9yaUYxWWSIcmXjVVeH43VDppSNhosdV2lTYLpGXXuzlJRhprydTY2vmKWyq7aLIq5KLoNdfbmBmTmKwWu+XnO7ccyGanx3dZhlH2V5w2pWLF+PaZuMYcZ4jGzrglzn/3tklpftN9Z4gDCDqjwEsKBykZKCeWVYSnuENqNCe3mEVW5iXbyhYlZ9iXlta2e4aEOQomBdZsgBI4lgVX56KnBNM06hQHtQO6yoQrlWWD2gh9lCRmNQHnSMfxdXWXygXXmsRnt7PMF4an9wh4ZeKIa6a3+BKjxXh6SKtaZ4coZ2oi5+eYRgj4U3rXCJsl+JdMFzlUiDapZeMo9YUoeIm4XgID9miplm/3F3PJNSsHxUnDKYk2eLSTSfQa44Qb9/jbV5YAtxf5i0oW+0hbbpkoCRfGpgdYmUs0Jba1NRYoY8P6fAoKg8nVFvSZStbUClUla8S42vSGeGMCSPPNNIR1d2Lm2YLlLCQpG5YUaOomWdf1K0iRFN1rtlQ26UbFSXvFuSE3PDmaldRcijbDnChII6pTanSqwm3VHcYoil7mmW7LxvaCBsh0l0x+BltdGKkTmFg8aKYU89b2bKtVhugkOiTZ9junOOhH+C/396jedP3XJuqEA1LlJRY9iwNMtwu0OORnmsxnWaSmLaJLm4kHi/h5oogMVupKSdTzpe/fSFlZ+kqICToopgTSknZKi/opvKiZNuonxqVoJn1HJ3u4SwtIGQ/71ytaJ1j06NZDiol4trlFWIdoi4jV7Jk4ZteFWBpLeIRru4jGo9UH2VQXGrXnWsfI62LJdYfjs62iRUNlpwS2aQSHKHXEXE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oaraTGqbsX0rYKJLqWFtkFVfv8h1gVxriMhff5xrcZOehXxneIh6YJ9ujZ2alYqYMqCWW3fMXaN3cY90t2aWnKBVadFLX5Q5oUaTsDxSMVdVdbdYdIm/rGtdipV4hDCIToFmoUZ6WFNisHO3gJSZhZlhhXRzAZWHl2SKRYpVYHCrZ5ZdkqZhhlErtX2FSmZWS2eXfJ68lXssXl1oIoBilLa2i5C6g71pnHsB6nlenWSWmGttUp2com4/KrG4I3ts7UGeqXScj2W0o2CAb3svQ3qcY26fh39mebmaQE/UjktZc6eUh3uShaickHJ1cHBUo7SyhIRYlYmCgTN8pFpiknqOnb5SrnKUjmyOVIyckG6PRlyuWoR0ibSXiI5qdnTXj1qogoSGco+Ge2uNiXGMi42GfYJ4XWCWXFWEbrCUdJFAllKbXFN8WqCVrnGWbHWIPoaVfXiGfLZ7lXePd45Za4WyiF6SiIRRUYuWgXuGfYaCeVdagJCEl3J9/3SDu5aFZaShbIeOn5GBhphaYlpte6KfZqd1eqd8jVpEhlWraLdJh7wQjXt5sMB3X3OoU3lvOv9sdHWDh0N/eKvVsWFOsJVij66egp1NzXGuaFfAZYaOgn+Ze4KSj8GZbm9YXVV5msNnraKWdWl/YtKlN3Bwd6lyqt5XmoycklisXkuQdrqgwL9Zvk2FqotnvKh5fZInXG+zYG9+u3NQrmHYQ4SBZpSt2oa5addqmnXZe5TAJlCGps1JYRwVdb85homthzh85Y51qHCi30WW0WiCS44sV62ZTEy9tVO+/6Qye0uDToEzTURoY1EwYIRQuo83oU2aJrGpS4BCNHdzjy2JTXpp5u2nm0N5iLRkYYixlGugI0Nai5lwRNGbXGasUmR4wZT4c1OACuBTf2W4LASJX4J0kW9QXG3nrx+rkHyHb7J5c7rNYcSKvzfMAbfMtWiWoYY4P4J8YhN4t5qDVbiKrWhjebLZ0kCc6ZA9tUOKwpSs385IWYNUkjZ25IlNuWREnl7TdFx0FW1mdaF6J81byZcuUV+DpZGarV+vr4JSZ1WhvtGtcqt0kWi1uqzGl7eTaaqHPmBuQbZybXyId2SK4GWEeouQYt6Qn1lTn7eaUmhCX19nqXBTkWs0l4yJJ4NVf1xdgppZemeHOlNegGZ1maCIol15RwGajWPNeqTEnV2lkOJHXXCOBWqWRpJmQENmOGzBfmlgloBYvG5zkaxyR45TTWNtV6tftEWqZkZ9iWiGZ0t3c6CWeoi0YK+4UoMGomxMmbhaPoJnh85pbSiM/5GkU61rs2igg7xFkJFxg9KIf2jhcqidMHx/v6iZmWmCokd4pZ6pxHymoGKJoEtvTTXMBilkC67MmZZ1b1OJMoC5ZZxxhKVdqXRbcYuZZYVibn6NkneWZI+YtD92kFeNTYWvmZqeZ5BoelOWcG9rO7Z8b3d6bkOdVXlrZIefrWRIjnhlfHRziYKXa33YeEF/X4N1Xml4ZXuGpF4vj6expmxqqoqNg3t9o3Bph65Ijk+OlH3/emO5Zjy0qDiGYt+PqpkOacdSYSd61gFebMmbb4yudbVrXP2Bn6enptWBntuCR5+2oYR+j6eIQH55mGx64GSYwIFYhq9piZVgn7miZ3q0g1xKtGRdmqpAbdhqVtlifieikJ18j2a6Z0mCv3SIhJZ36MofZ4OWU6F8g6DknBh9pmqFp5xZoGWqe96BhtWdPMSbb5tSVUBhMEehAk84W8xxhc2uxGOlrmo0nFvMMUx5VBHGWVPwWGpVMpmKiVVbd81eYmvCVmy3doCQV7Q7/z3HfruIgY3X7fB012J/Rl5IyH1HwIZHhYsTeqN5V/4H6Itdr3E9gsuR/lSUll5wPUiapXnQj01iv4OAWm3iRWeUcit8h0CEwmhXkaB7UIFgf0ONj3+BcoZ0qnbxl3/EaKKJmW3JerCxpVeaej5+Wv9kU7F+e42zSUWarOGKsX4oaFpNbJo4unmHdS6dp1masXGRk5CkbXu1Y65ot8aLxoFXoa5jKIuZpGnct22FxDo4t0Gvj4lQPqqaeXBze8SIa3RlW6SGZlyiwmmxxWBEdYR1e5GMSHCPjIR0n4x2bnOHh7NqkKJikrpCWbyOjQF3lHRwhm1uMLWyiXlejJ5TiVpoRlRWi6NnfH1wamCUZHaId1GFYXVvlIpNjIh4gleCdnyZncpkl7t/jHVsdodqdHvTg5qim1aNkZBgh6CS4pqkXYZav4IniV+PV5/SX3tNuoJ3gnNlRINUTqGQ7HByvTVFaYObXGicm1NcyoyNO6TXaF2+PU+EpZRtWDudtnuBn3tbnE6vj5C4vz+5v4OrkWuAiHWed3CPfKikNmG6lKTrX2vZmI+WXr0ig5+jKqKLVpNH/517djONuZRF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d3iBr8Z1W4VjR462jqqEc6maSXNUmzq8sYxwhbVpdaWJgmOYkIN0WIRcFZemrViVi4hLtYlYaZOPf2xIoLp4VV2/XWV6YIOSZZiLgoaQO6RzaqD/y3indp+5fJaJlVJma4iPf21rj3JsqncjT5OLddX/i62FvKCmc4d513ZXpVR/P4eSjliSqL5EeEtIcIlruHOSm4dmixCaXYeUapNWznO6j1QzdKxSZsdQb1eYf1lu1FCGiH2EY29hcF1fSldeVHqbP4fpeMVUh2yLbXN7X6RBkqagdHNWvHF97mZOsUBzwLRwx4W2dLmRdSGubYmSwoR5q4eNWj63kmiymz2UWZ3Qj0SofpBtk4+Pg3pldTOsWV2koYFqX5pmhMqXXmmUdGFfgbaHe4qEgzWTSo9Pmodiv5ionW1rcV98ZHagjYewZVN/ZHqJkoZ2XouBcHp0mIqe/2tY4odagTrdeMCvLKJlUrN/ncmBaI9jS76VgXiyv3yHaYdHXJLDz6Gilr1qnLYBYrm0X3t8a593aJN1hp2Ff4ymZjBzroxhnKE+dcODImJFfa6VaGB3O3mH012GbI9Rw42ibYFyo4cOhKNEmJizaj1elJOeSkquo9KmfGikiIDGnI38MV6Kbpu4aY2gc2ybZqd3k6FtryuDeX2ae3a4UMNsYFa2oK1mz2NbboR/xMZd34lRhIFYjpFClXtJkakBolhzCFnYYmqzkXSmn5F7s31qbqeOTXo1bTOkeS+LWjFhv5Z7g4JwToFzvVWRaZB3comia5RoJ5y7VDGFk8IsbaadUOd1kbGHxmN4aGxcfXkZqoXIt2VOIlONYWh0xXtxvXx8f2F4fWPDk32jx4plx2353YC6YHVdqt+xTk/yjXZekyYtdbCIMIR8o1PDuY+TSKdinjabRz5iUbGVgVNsAXR7kVyOUoGdZYNWfr6MgLYxcLF5pEZLbqWScF9yiV5do5OwZnNsdTyYbXqtjJFYgGdZP/1CeX5GVnmjZm+0t4qezP9gkId5g+h7tpF5n7OpgaK2s5SCdJ1MkpFxSzuVMpuLMLZusX9wkJhNb++ETFKSi1iG6YKCSHxxxLMqflBzqcuSjbiqiGKGsYZpl6JgmkBVXJYobEbgdpc3QJaPTHvfvjeeK9qYerR3cY0ypsVwnoSmU2xvhVm2gG+QZKOQm14ty5J+LkmWIyeGUjZtojJblGiLFaq5mr5JbJ1uXYHGu2pHbZh0olqQYmqrdWam5T52l6F+oMqSk3ZlAZnTbVhfPXV5sLCcj9gid7JFJGZ1goB9suVySJ9Ya6hbZVFdiXCcpYGZpFZDSJB8lsyKfLtuqViaQoCvcDque35cmJ0RYm9eUq2MgUmkt1yCXX6zoqr/a0Tyi0OklEWIJDKDoAthzkaDUMVpf50lWpfYlUhtlYmfkGtqoym3P3I6lHjItJ+SzFigl542WVp3V5pnymN7fcSUeiCZgn2pf6Alk2nKo3ImaDKnqG2OlMGmI1lomnE6RIBUr5GGXUTPY53CioZEYEtde2Jqna6oSGY1cnWNo65FRNALVoFRhml8vJWUV2hWwoRZrYqWgr+oRYzsWwGifYZRgYcfjZxAieeOO22dUWaDg5+gQkCexb9tbJiwnledlp+BwX6btXdeXjzHc4lgwX2dX3ymgH6PeFCBtHJ9nrOLvZh9oFZgjJt4nYxkV4hhnIFwZYuhgFBEr5C+dmiQjYxru3F9soF9iVuGmZNck4mBZaKwQ5iVrC57pm6EoAFkXuJyfJulW4iXamF4upaHhKphaWZCnVkmolaLeL5KWmetaL+UaZaJpHtuiKp2kFiDRpVcQDs/0nGdb0SCm6SNxUnrnK52VjScmp5EqmMws4/maLCJnIizhJCrc0G7On3W1v+Hi5B3tmNWjlqrOla/l1+eqMi3o2hykU3O2LrYGKWVc7k24mdSMMDkhGu7ZaqwpqRfgGp/eoDVkJ4mKVoRgHV3lkWTmZm8j8snwUZJucmJUnfJkIiMpKLTf5nBd551Pbxu5cRQYFyZYm2NqU+XaaU9dZ6udcmMaOFxYclpdZyDfIlpNJGlWGFkpqaVaNWDTZd4oGl1mYqHl4/KsaYTl3ajZTeHhXEzlnpzoqNrWdZoZ5BAameXaF5Gm6eLXHq+kCCRcJimdc2Ei5qtAZ25rKiPY5OtevnHtod2gaNCWoFMzoavx1+edWBPgZlzbneFkk5gc5WY/5yDR25hvJOSwLR/mKVcgLOFXWmCgohAwmVik4zAcHqXX3dW4zKje39beaU/mH1KSlaXb02hrVVomZ+JaWxCgWhYimlnc8J1bK+km35UYrWNXoyKWHd9Z5F7P3plfUiBpHCThnWbZJ93ynZ5iV6Yfld0RlxzmmVgflukXGl/fKR/WFfXkI6Uu3uOqMNggHqdo/9yU5RwgBPNPsS7cZ2XJlK8TErEfXAgQ769mIhTVS9FLG+5joBHB7WQiHVmLcg8PF/YDmyOxlZ6cdNaa0d3gJKub4OCnXeYx35fiImJeYGhln+pbKiYdJOgia58jZh8XYl/eKlruIdnqrNvfZygrFtmUq+Uga+JjbeRe6vJVJqMnm5iMpJZWlGObIyGnrVMmLJxkuGPfVxEaX6xlp18dWt2mbCPfZt4h/97h3xZlz0+krSBhoSzh1lwt3J0XnxcdKCXd2+OjGi+gXiWglGFeoWDln1uymtrcHkB3H53dzVoRFmZcoqNOX1Zm7VXFIiGrFcsiUh3lr6TopaQ1bAdaYxPMgk/t19jbJhLUlXMXpiOpDPEqpOAuEmgzMw2LaxSMZS/G41AhyZjkaV97X2JOlFRxaoqT1drYo/XlKNpbG2OZ15Ngu2swMOUYIxgjpOd/aJYcHdeip6XjoKQMIu4bCrBU2Bvzf+BtduMf3holLOYzISbcHWRlsTNkUWyoIXQYlR4dGe0d1LAbmmCma13k5yqN8aFflJ5MXClxnpdckuhsJ2Rl3HUZ4mzi31wXV5kiHWPW52DepFPr7xYznZ4waLTdWJ/bVeLn3qOSU6ieoC7k4uIbkpeK4LwJ+pnnZRhRnttf5Zp/3SgxKhHOMhnu5xObGXNloSnheB9lEOGZtOFia9jqVSLUXZOdHhh1nuTlJilXraUpXuXh9pnhYRnR41ngEAupcV/wZ51l5NVqpM6oIxxb5hikFyCup+8nYu+XHhSc5TGUIWjpFelRX7ZbNqTeq4jZsDTb5ZwtENPUkc1giYlpZR3iIGPn3LOhGmvxZ9ruV14ckKowUvBlGt7yIQBh3wDshE6x6x7S4CUaKuup3pqj5jEZDxKqWdgKVMFYDiBkW5dxpRgoZZoO6yPSR6Vo15MZ62KepOT3dZVO3WBkU9Cj3qrcJaqdsRsZH45yLq41zyJm4U1j495dod1emdhWrhGj4yXd92mlqVQsvJirn9mLc50i3KrTriKoW/MGl2Yf6RflIOVa3cYtHgB04R5FmmEgXl6hMBvZFuOSGl4doNjRFhmf5GVtnIzr4mvcz9XxIWYoYBYhJG7e6pkvHvSiGAvW3HflFtzcEt5lSvRdY9sS3ViTY2iR2rRof9Yb2uadYxeWHq0vV1xpUZ4MIBwfYyBjIqemJ6GNW1KksKLX3WdbnSmhNhwXXdHiot9hrt3PJSdSo9ga2+eY4J0d4eIaZlKn2U3YnSUq6J4fXqMk3BtjkhzmXyFnl2AUGm1cWp6ZU+Rd0GKn3NWb6OMdop7sW2Iqmxgh7Jz0bbGb5oQg1pz0nicj59bYYtWdHCBur6D11+if4Vd6n4tQ51dWXBpm4oBu51oozyacG/RaUa7m2uJklJhW6epnquKXDdXYJKifZ2DpYKTc5B2goR9EkaSuYNck25jWXZ4e92GmITDhnCJQZRoYLJvj4NTcGaRz4tsemBrenczSIR5u5B9kJZ1pJeGS4T3eG8YoGeKS2WWP5cgTUlNZo8yoGWHi3ZdW1eT43BwVZooXp2isw6Vq0xvn35akXld8ZldNpCQ5WyrfGqCbW1yeQ1Mc22/m4DBp3lXjjqSe4iwqHaYZG6PUgFRrllidYeNYlduXakxbohiP3pxnpKTjmZlOsuMVnl0ZqlrsXSpkGFzbZJ1sX+WXfSWapLYTHJ4Vdlb4L9llpaCrmycGZyRmoLRU6NW1ZuHcWWdZtasPsplx/+qS9dIMpB7f6NirFdReUl7LlZGW0+UmZNXaYB3az3iq/BmRJF3bXlSej5uazy5i43FUW+RcJmqcrsJtI6Kl5U8mVxnkYJHmWdatHpuXVx/e050sqiNoG5LqzxyUZY1/46He2yHZ0hVx5uic2p1hpeho2ayTUXSZ1h+x51raFGafHZmZDs9RU+DfKhkc2uxSL5hhVtCoIy2dG1sk6hdeGmkYHZhTrStqTRjgaqNpauIlM1AgYiSxzOGo4hnVXKWPZdeqYVEhsWTjIaWbYZ2cYJQXnutlXdzpaCAtnBUc6mFoFyGnH9O4pB8Vk5tZIhki5Z6hQFfvjmpq4UpRW17g2Z/WofqfIeXdjGZbntnzJ+KUbC+nYqJepK3g3GBUDrEkWaTU2+YaVlllWl8rp54rHV4O3hyjN5dTiZ2vb9Nf6VitYuMWKyE8niWXeaelYSDZwOCZ4K4aHWUaJBoanlKqEGZlYRps2moeFFrVFwWMIZxWWGWRW9SkjmHbFZffP2Mf4WAM195g5GfeEd6l41uWqF9gX5Mg2nEe1akkiRSZ3+SVHtkeVNNkpeiblaCQYiZbq0BWq90iklvWoqMeH5IhpVKw6y47X8sW3p1m7TQD46RiEa/fW6trEKR5IGFq3CCe5WMnaxdXadffVQDb3eHeJOcn7bRo65mK06I4qCsdzx7sZ11Q2xqjH6KddSIvmuWej5WpoSTOEsPelyNaOtbhle1UryZm3aBtWVFt5F2q0qSav9YbUxgboyuMHyISJdoioukcnKLh0qifU+GT6KNc5FsbJaHdrCbknCzcKqLdKSBR4WSjixfoW+ToUybg0FbO2pvpI5XkYVmMG2M1IWkcFdsiV+WWFRJfm6GqYxmtmuMnWRdnkmBeFmkhbub/4VWe5prgIdpZoGGs7RkZn12slK4lXKUvJRwOqF2ckWZ2DV5b9gUU1JiS7VNN0rDkVZJSqlAbV+GO+qhnS2Etot1yJCPP5leUI2Yi7ZDpaayTNJXXFhc7jF3m+ZNiKSPiDRPe4zRm3uGTX0wryhOmZLNwWtkcM9uIDFSSoslmIvCggFdqYdradSEnKo6Plc7h8R53Jt2M/2LYtKNtYR2c0xioJuyTJ2PcnxQnoGJfmJfYXREhGug4oeCU2Rcg5pdzGSFT5FXikGHK3hnskS4h1yGVeSulkQBs6dxWsZ/RWeGgYCEQnQ7rKaMyVpoj5edeml8cnmhrj+IeX6KsIBniG2lU191hmSCmCNxdpNuYIGPWlmWmk6Uma10eoBVS8ojxmVaNnCCqqbSfVuDsJ6deaF6d6ziUn09d5lfb2O+f3ptuX6/y4GOmoJcVIJhh4mKvn21S2mKfZSam8m8ASSSVVuKMqmKgIOsY3x0pZ6sXGSHRG+KVnhLUpdfXpSBW1gibht1eqqHkYGMlWOSeM2drmV8rn5fOyBPg1G4rZxhV4h5clSUfMVbn6tjYGBHl8SK0Zeonnp9hFJkcLZKinqkprW/tpKYTpiGUNeZpoguRICchayNY6hrkESUenAtdp1rjIM8aS5qistBeVNyxziUg3uWdDV5Z1ZWZQFLtH1xWo0+HV+alIa/cFOlf3mlYDnSpr+3hXyWea9MaqmYbIc2doqZdnstenposapjmp6uu5Xmedmdl5Nbh5qpjresp3SdeLdizHOT6s5V0IKyxmwmgwFlo017W0e5UouXfUmurF6hPllvm4YcImqSfk5uPYWEpXydeIOSTHBxv25ry2BycYSOaZXEmrmiYlSu+U46LaxvxnfIn6TOob8zoP1NmIhocIuIjntPgH1vlnqSgmNmaH14io9Wt2SJfk9wcXRfg49vfHVlZLRufYeGbphkjZxyd6Nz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vAFLrfouqULXjkiAoNhsn3+zuFFNRkrAfma3aU1Sh7UzV3qJWHqHQZFXSaFgbWGEiV5VXGTWU2pz1I16npmicbWpl4hMSVipS3Vahs1Nz5dObn5ogVlSKVtxnLtkkLNmetGuLYBLxsCJF1+Jqo+aKJh1gPF0pIGsqZ6XUkeUooahr3GKwbBIYX2vmSl2gXGBbn2DVjaACGuFfsV+Ws+Rxp2M/1qYn2uqjZGzSFWxTWWsqGGFU+WWgWBma6Fae2JUQ6OV0Ii7iZeNYGxYgFmtUnGJcoeQk69xVLBLT69zcXBmtXVsfFlOQ2RX45Rrkp5Mbs181lY+pU+lYp4Ror6YWICkccycg59kj6Zfkkd2ZmOCOnJ5mpa+dWOLnFbIlGJtUWB9k09lX6v/hGisdm5jZZOUqW5hgntucFqFemyEXTySZKRYoUVKdq+TqtpcfUegRlBrf6xN45TJWEhJqKJghn9ogl3/sGPSO5JWekJXkn+c1Ul/uZtmMAay5I1ahoGsr0ZrcKkHrHy2UGpEuc6kiMiJet9hb7BU1btziZuscmCFik6AZcrCbYaQG5U2wVjLpllppuiOTMSNSlR+mmp7ZVakjbVjU7+BcMRjh4aSVmWAf05bXJPSvLWimX+Uf2eeIJyDd2BtglyIRdiv5YJ4sXS0kE5rpIFNhIBsum6Mw5GSY1jBv/+7o6p4gpVHbZWIv6C4U6+/rnWZSlogLbdwYKJ/M9lqez9vPnFkYmo7Vn9hwbAbT7T3rk6cNMBkMRCHeTVLfnidLrFvMH5NZHOqucWfX0hueSmyiEuKw3GLjhpyvKGVUahwbsCOX6X+jXJfW1lEWYc/P6tmY3K9o155pYA3F5eOhr2LonqqjS6K3WKbeElo42I0er2YkZqYJ9pLon+fknPEWLPFp00/hFgblWr/jpq7kJ13tm8tdZswWIhhb3OVf6J9a6Sxc5agqWKBY3B6nnKaXW1hlKCExXe2m551kJ9fX2eGeHZXkXZoe3V/lJmHkJKmWWyHmomMUYR5UWqm/06IaadynWyEi4OBaJWNoXesjHqokHKAeHZvXJNqoIB4ZYpWpmGGi1GGfWuCh32AbGJ8kbFphT2Gk41yqIuMmn5eWDWWOE9ezXnhsKKUmV7HLcw1S7Zif398Y4xgcZmAoqhOY2VZf6SOi3+FhgGHqNajj4WEpGBSLnh1dciilJN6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kYSBimpjjFWuIh5mcX/TsCBdlGEgfcthT2izXICBrWLQiZdToYehQpqurZ58m2l9AWeHUp+NnkyVV7WAc2tYlWOQUXGRc3hVSnZLgqeOgourg3a9a4hllJK4a3+rZFyGdmKNeMBmRnmAanupWYGpqpdhc5idkXeTc5V0fHlghn+lG5aUVHqBiqB5s51zk56HkpSPfD2SwFB+cFx8k2Witod3cn+TXFRxkJ5hfY+CN2OlVqp/gXeTll+ikLdwnV2bkb9wp1E9nfNWpHJ9SYtkSpWBgqCFcpJzVpZ4kZiWXcaXzHaVi7h9l6mXg4CBgIt4lLh0nGF6cZ5lfU6SWmx2V25thadmDcbBtoOAM3Fg/3Oycl2Cc0FmjIDWuRS3b1yAeUJTbDzfgHazeXuBe6pBbNfZi8NjsEyBaS1IU7WyMplqnHChdDi/jHyceWePu7O6vYBvcG29gumk22yVnkCigWWClt5Vw241jLxYewGKr5xspqp6l8OLhYTee51ApaKhUZBopUK2c2imunI4gidiaCmyNV1nUIBx13uxsK6VdYGJVnk4al7SmI/DFoLdkpavTafFYotMy9eUqm5bnYBErDCdRE5d2zdbtFSCkpSiRIV1ZIB7kHphgLpOdjdgK/1tbYRPc3ifSHDAucmoq6fTX4k6XtuVcXUZS694e6Z/o7hvfKw8JWfL2oVnQHN9LjIBeG6VtPtxfLR0mJm0cnN9IClqXVy2w111h4+kq3kBf5CUsjykT69wYZucZlzHeJaUf465l4e2WHhbl3M6S5cjWsWePJp3X2hnsIJxbXxyx43SnJhnZpmrnGo8WHR9QFWWoWizX+BOsoDDSvN7iI7UdHI4m8BuSDnZCWWqe15vrIGmjjiqhkxFnUyQnDOemYqciWWpe3G1k0h6WjlyoJeDfsFfrj9cvrqbdzi9MpLXuH/EtZJOdaq7bHaX5XWPgXt0cKJeispl/3iDk3pjd563TiKaa3+QynqdbsNXc0t4TXlye9+ZNVLXam+EYG2HiGV0vYrVUY/Dv61jfpanhb20YFmre3yLR2qQHVqcq8hph5Ci1Z+KkmVTiVuKdrtmTzw5g05NQO1jnIaptcS/qntpa0txVKudQHPUiZYzwYVqPjw6gH6H/3ahTolMjlF3qEZEiqR6kXp0gJhQiA02XVRTlbdWkIXJrT2fYaqwUYmvYJZpO1YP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MWCHkpWwgXcGaotlYBVqX8lcm2hKd5ABcYRlNXtyN45W0av7yaeRZdqa26gxK5iFcWqJ25ydkmRafo+rhaWT4nlTjKqubLnClYmAvKCzZ050Uw+KmbB0T2aNs2rIzYtPOlzIZ31ur3iRyW4iNklqak58fIpJaZ2aX7x2QJNnqzHCuza3Z3bHPtRpisWkoHNgUZFtfDKfu2yMrp51SJeqqXmVl6WRL2ZUmVwcWIKZPHR/b3Zlk2Z8QNuRqql9hJKiobWxw7lR/5nSSZRVcZmPWJxpfleBe66Xiieiak2+OVl0VVCBto6DfGtzb59rc3LYn19VaJSeDn9/VfqNa1Zkj6KrYFtfb3CmnOSzXkNCi4uDRV6wpnlrQ6XCRavLz4l5REKEhLS6jf+SSoVTR2VOOWqqVrTvy3TDZkiE73iJJXh9TWZzbKORnbSBhjSCQsFQYcxhth1Lc6eGrSGAaYZbmmkxl++mzlN1aodVhIWLYWh9bKJOdRiVrr49Tl5Cf+OEdrOgyZtVj4ibl4NHcJWhUnSASpltdY5sWns8nnCgrGKEg239v1Npi5qick+Se5B1wY+YbpaqhauijTNThpZ1ZXZrSZ2YZY6ddpObjmuko43AcIu4VbZPfT5qnHSAuFdNknZ6s2CPf4uBrHdnhWTFeHyCrXzTXJelPkzHumCe/5pjcWeOvGZxY2xFjLyliia6el9hXyLpp8h1b1miu8KPb3aufX1CZsRcJkyqhlmmh3+vQJdedalLUbgBOaV8cGdSrLFzkY6mr7FBjattMJImNFbKcltIp7FWoMxjtYWofXxQpZJ8jJhyRYTGiHGWwvy3ZY+llnidc3SogZS1Xr2gnF2gRKjLgFl/aZt8qYmdVVK4ns5rZn+JjXm2UmmbX7pbQEpmhWyvY6VOdXuRj7ZPmV+cfHdkd4J6k02iiZmxW/+Hx9aV4HGUnk5U1yCFXZFwX3egULyljnxVhjR9gn98Z5xUeaF6iZWHeFeIZymbWppmXnZFkbeXl26SZIlQYYmQuaaJf5Z9iY16ZYRZRGBx1pSZpDWKgD3EkyWAicOzqmuRnHl0X5K3vaCyc8OcoXx5j5etZpyggPOpcICLgzapWaKnUXt0h5mSdmmoZ312QLyJPHzbkcF+ASFVnCWUhePsp3VJtU5M2ZigyGeTkII8SFS5g3/nb3SDnm6EiYHHvlyGx4Kxy5CJX5acRYw+u0W9kFCj3ZahOb5zcKWAi3h9gbJ8AYOSum+YRnCUm1LA7mT9cYvQBLVPjz6PebrDoY1uhGeee3DCeaS2hzmhpV9Jf4xcfX2gnDaSRHN+aUO8iKyNqsC5h4xZol6Pj0uCgIJ/0CadjkmimGDRjSaJkFBHOK9+e0m/Z6WNnIxkcZB6zJaasG9qjJJYn3CMm7N9d0dqW2OHb49ob3S8iYRLjFUwfJ2JzIaaiXZFglildst2oHpymE2Lf6+gzMc4Z7PIksWOlV+EUiqrUH2r46ZVcK6KxrpeakG3YUixemN1g5BckMIuxpGxu36nR5tqfJk2ev+Al4lVc5OJqGuza7+PmZz/hlp1p4GWsnZFbY2ue5bcX26xg6UznYiU2b+NYmPRhXefck+EjK6Nqri9rHtlmE01cbxuYanCuKx9nXlebJw8cXlpcJuTNWBqxluwYL2aVJWXX1q5V1CdlVmMOKVgWVStTU5lW1a3bYumoGSYW1uAQJpxY1F7arFunoxyj22Jbp3ajYqmSn+gr4Jxg2agfLqVZHyFoolXdXd+bKR0mpFz1GuYapRslG2PoqV8foByeFunplBhXFeMhZGuqouHjGiOmN91f07TgV6ncK6XZL5+hGuDc2ttdF9djHPLcKDEmmuDYVlt/41HVpSWg6ibQHl3k5pjl1xzaWtsQHhJajWUjIqlv3ep4JNnZMiOaLFWroxheHxuLKQ1iDJOqIGQG5JPh6yHVHCAWKPOgGNyvVDaTkS2UZlmbUZuaj1iwj94qXmng2+mgIvbIr65wV7GxMKFUopck7hhhWlEhomnq11YUKtyfbewpo5XAVtBf/2Kh4hGaHAkqGplkLSbNcQNh5xVd51rqnVUbqrjc7ephpPbqs95o4fNhVl1eGmjvI/DV7KqbrWJXYjXY7OMZSsneU7XZ7BHuUxhS8Q6oXlKY59zoTcuUHyY7rNMwdch1kBVWHnDRZyRcYh+crYaerFimtjTpKqAthyWdZuJfsfhZ09v/7PXawNiC8r4SXTjl4ZNZYiwAbijXXB1hjl4pGh/T8AW23ysaog1ylIrgKZRjIJuEJiRdlaTqbuf6H56hh9xUZFDlHp6gJRoVB6JSblqodU8b3h3hF5Eg5aWYNGnnF+BjZadPVGEYa9cYlBHXWdxNc5paaNbg2B6SHd4ap56gkD5m3eWXkyYQVvPq5KhVlRtdyGYwGZgyLFgoEmXnKCBcmeXiWHavrmKkVoWVHFdMH5slFqTjoZRsnOooo6vNoqRvUJ0opeczJNwcIGAHpSekhxqj4uDbLtJr3BY846qhbZQZsDtY2yNeJD/56Jvb0mktkJPhJEpRs6QP2M7L5uzlqecj2iNq2uKTBlnS31gT8u4TYhosUpbr225SKWaubWHlIJngtx7b4liXaptsWgHza+COIB/w6ycmDpTqWJ1cXtOQP+iyohOmmx3fZN6jIlqfbVjxadEgK9Hn0Lsc3SycZGZblqteVtGbpyrtpFWS6iuTUzJlHWSdH2rs2+HlbeTsGWydY9E4m2aZX28Zmc/d3I2s6yJh8qPQyR4xnS1kWt7S0yIbIB7oLasmW2Scak+qlporLFpfV9/i6mIT4ipkopM1IB6fIW8UXqbbazJbCQ8w6agiIq0jWJIwrxbbokkd860i4eeUJN2pVyVh+t3uJuVnm+SZHP/mrOMZFmzg46Bi4qLjXmBWmqFanjBn5uL/5xHsmdIo3N/cXuOhYhrWL2QoLapZZmeipVEgH19WEhyyIU/TuRPSYjQpGGndaF+XHfIjaNojMGjZYelqmVydYZVn3hckGmecLBhmWt8Uo6MfCXIlydXlJx1ik2HqK6mpJVUcp/EcWKYiGV6ppZ2zUOAjZevT89i30+EbNeFhY+Cfn2Li20qhnZ3XXp5hnpZlUhzXHGVg5F5gFyDiVtMTl+jqVCQc4eGR3Sdmb1ypGqJ2p3JZrN4uEp3Q45+gXpJh7zmcF6MYW3ZcK4BXmWWXmNqxcp9YaVnc11kl3N0hW5es8Zur19/V2laT2iKoqdqunSLT2lu02+kdpEyekqHep3qdoiTpoGepnFwAZqIMJmfSudsemZ+qqSPfZpOJKODPHuf0DuWgz9qcG2gfXypdnPBY25mbaLAjby1dlemlWdzrXazYlBJbrCaRItpqHx2i8Q8nql7fpqujIeqgGt+PWWbfahOkWxcpabUvauPWntWsUaApaeij89tf5J8paRmf8Vfj42RsYOUXoZBfmuZUrFi42Kpb8TCYXhcdI+ntoOJYlSMdIhujX1ektJ/h3WQcD13sntAm3lflXJqkbxyWoOaiYXWoIlZgJ2wVqCpk4C4ep12ioiGR3F6ZHiSeoB1fWtxhZEBjFCZgZKSpplru1ePoF2sdZZefGs/M6d7iluHL7B8hGhRo8P6iIiVeq6zj4ZSZJ0ntS9zc3VLRy2aGo1so4anlD9nVoXCmGqRQoKLnD/fdXmErIBWTZJtumBPO22Oc1SktkjqH/9Am9CLbEQ0YO+RmpZ7Zoyqfh0kNYythdeBY2uFqUSLpm5dZpS0xHVpgYhveLRuKXx5ZWCIUCiur6jqAnBnCXFnj2ZNq5FFeI3EHk2DZ8LDpsD0cUKK9F2rxZ8anmKc0Za7vCvDYmuIkmYTsEyjKY8Bi5J8enKFvTuN0KO9fIJc+sJBsW1ggVWajkFqeXt+11eg4/lrUVDdRCWKLz9c5L4qXKKFQkHjWhB0fNAW0IVidGJR66EnOe6BX665M42GtGeKtYaGhIOOSL2e3DmReN/LrZS63lnHS16jgIuiX2WRf0VwbW1GW7RnlXmSW8x5ZRzBcLLBTIfM3WVfmb0sO6ZO4I5EnJhPf+KCnv9WzteJuXWvuVd3XH91kYqpgV0qWqqOgHcclnCbeJNvgYNkRbqNXNfGh7Bz/46fpqJtpDnEv8C6woKJqnVsl5XwiZjQqKxfVquKm10vRHJ2XluKc15/cmnOpUtksl+/uqVchIGy6bqSXGZ8O7OtnQ59pUJSZKO+XWXTRGfYd82shaSYOKa4aHJ1ZIq5eal1YDFYslKakd9aY4LKkKeFbqTPkZdwaB+WXx5giFN5yYa5hndzosFiuGDiVp09cgeByHZFXecRg7GJcodUQWByfIK+laoquYg2cSbVL2g0Kzur19a0f7+e3NVFYo98YW2GorFTTTbCTYhvuGwr+3HEulxfIHFQS9H/XHSHLU/Pb98VVdOYbLG5bSZtM6dn7Tguv2WslcSaqI1YW45c3jFvpJ/UkMOsoWBtfft4NVKVZpbbfsyDk0bOkqWmYj9okr9YdlusiERLaLNNpJNqbImQxlpUbnWfsBNZfyWPloJ0GFtVkI1EYK6tcoX/tdZ6dVs8frNmh2iOydSHDbqHnqetjHksRri0SZGbwNu3Xm2daWqKsXtvggfPbFFsl2Fizolqy0huV4m3ZsBSp8uJoYxar6qQfVNxg1eSjnZikn5TgUi0VnFyZpxfgIR2Y21rv2u9o7h4oVWIs6fvdWxcwYfCtXRqwZhUkwGdgHJPHIanm2GuY1esdjSccJaxi4J+o9g3YUFvI0OgVJhvanhtZHuXtj95m3hqUZtwoYeakWmYyapkhFZd3oRyUz6OeqOdgKJ4kpm2M2KQS5DBI6uzXaQ+p45SMH1xYG1eQDS0p5TGcFmSRGWSO05sPaGDQmpre3CjhnTRL4vz5eKYl01VGCaQwMF3tqZiv5Vxm65ns1ha2bdfyrbumHW0kXxkNbX/5TeSlmGClUF3lGxTnU+4w0/sRN9fqHRvo357eqW3RauPdbDbaFw7r8Rwg29bb19kesF0v1Z131Bp1bA8WnRnkHuPtopHSnlmzDugoojUTpGzhceLRJBWNo+pi9mxU3WlMHTEbIpid5q8cmi1n2SHnZWwW4wfll7Oa3pyiM17Vv+WnXBuv0hee6dDldV2fVZ1qcEhmYBzW1hvi35Ke4F+UWCelWZ/rAE/OFWoh/ZsatORhUBcqU+Cenp7YECBi4NoZr+9RbBukXedP3CRUoZ5nsRJR2GWgl9Vf00sPE5YtJxxuqxmp5LIZcR/T5uJc3MSb3Vdb5CSgXlToW2ofM93tIWkuZCYo31qaGFDC5djT71YSF+hrig5M1V4zpjZY0JUcql4WbaOiJSucIdosGuQzGPRoF2BZ0iUfF0umHWgTIyPyrWYXkTAf1eMkKR4dm9Qe5GCFWeAdD/B8FSXq2JPWVpwhm+ecKWu/04sen+Qioyqt3s2g46Ln5CGe3iytkefn2Vfnim2bK6cbylm/0die5FvWH90lHJqRMOHiER2inhOqoOzq6hph6t3YHOxO7xjWm6OaKrAsViPOnU5rWM7mqx2R5OGra+RWIr+YnNEmYhWgYuAeEJuTnIWeXRceXpOk2pXXy9lgcUKa6CBXppQU6hPRI4UgFs+hbOFoHyRf3xzcmFxi3eoj9A2dpIiBFPZBYinWCuSe4yIXqupNZ0+yyJSigxIooqKSJ4xZp6ZdUh+4YiVQDJyh8mgaUk1mnaA3XnFgqWRj3lTwcNIZGyUZZeHfZ2KMY66U4ynaF12gYioXqG6TSdWsUWiSFaEVk+8XZuFbSMvXumJiQGF5D2FlYhgn2lbCZiQEE6nbKdZirdudnepbcszgzGBm3OcSLYsQ5ZmUY41dzOcVom5dttGkKAudHmYdmGYRn+ds7hnsY9k3xhrWv92WN2ZRMpFhIN7L4Us1IVmZHJvfhxgY497rpRBucBfVopco42mn12qX3aFgYpho4zwvpVrxZBXc6xsrYacfl5aqa1zmF94epCLplV6uIKKMGqKll9cV5h1jttjcmSPrHiBRUmXpHfIp6eXWOeDh1RWaqxOkX+j/3SaoknKkWFbiD6yVrdoPmiJkmFmmrp0jqdrsaaHR4OVQKVzlFWCgXfAPFOBZYVnYIeGRHG90EuVpISaV3jEmqp8aaGwqn1PWcBTc7BMtUxqhFKSihtornAqKkZSYVrEsk6Naqp/kDP0QIorqYG7ntCdaGjFe4VVtEdkkmWEMHROhlmbenJ1irGPfp2VfWxOYJANm4Z7Xz95aICclWj/m+x9zVnHZEy4oZ+VnDidLGwmm37aSnOLVJJPeI2SWGGgtYyZhGyVZUGCknNDWXJ8nbKZRnSKjDxSLFo2f4iprGu0SK9fpFV8QHhmg2deqqn/p7iOI5p3lhiYTnVB2UeZcY90tXV9dopzqfV9kEVuU4pEXlO2oluTn5CpX000UDpisJRdm5B3U25SnUugF6R9e5d4fsfAVWHYTT10PUaDqyiSg3s5YKW9nYNndrGAZlWTrbq0VSOmMCBU3INnhJKVYXGZOXEguKeKiGw3e9T/aHBlTa5jbVthp1WkpJN8q3qLkmFRappgjC6DYGOKnH9us7M05ttX1KKCri5Yo3NznYRmlHKKi5nNWnq40KAul3yJZl9Ga5DB4+SWPabCyrTur6aA3VFymZy7k6WY04+ToOI+g7JBc5JxUo6AgIadanp/5JOscqKEgldedl8BjV28cohcajhroaudS4K9WYh4b2RzqIw6l508lph1iAZucTN9aoufNoJVss7FUXqzsvOOhWNtZYRxbEJ3QkpJd1mqbW53nGppcJZ4Yl1kTl0lX5psxl54bXK+ZmnNXVBgzZk7emyndXbgjyBywT6hkmVttpotaGtqfD2dK3ROnUmsYU94RGSAT8x6c3WJT253hngEj5pNNpeL1o6wj1y3nH62fF3MjKb1ns+WlVxxL2FMi6V0iVpbqbzMlHOf16JbHqyXUtlTk/+LfGCRel+LrXNtW7lAiEoUi2nRW4tWh62WmrVzwaqfiSpygbl2A4mUtJzEbXaWbVBompRCXJackis9e3jZ6iOFaYHHw65RCQFnedaOgFtbR3t+bmmkPnRdXU0rhOt+v0+CG6FcKK+RYnbKZ4z1fngqg5pppyixilpJU7ZRZJmVTMuLPXaSi247da1heHlXu82Ts3c8kO+IjEWCvlWrcXqTyJd3f3qLgkh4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kt6ASwqTmkBvbbk2aeJVm8aBvDs0nEvHe4KBfdEzbKXCWpCxmw1wu5kVsF6XW+j1n4lZijHJfslqYEuWRrZ8Lk96kmGKanlskrWtN343jnBufnBpY7LFqrGWg9WksyyShpNErHJvb25brnn/1AiRVYpuoZ+Fc7WEaY5/c3lbenY4hH5nYoCctJdNOaaMdHCJutCTSpKoVyx7po5ybadJmq5plpZ7nYWTiaRdgU1bmHl6mGWMqcqfuKzoMGJcdGl6j8tph7bdrXmPiG6faZuUhqhmVZfdiIWeroqQZrJyRniKhbVuVFapRXGaaYhWiHB2pK2nYJqCoLlke6tBdYXlsrmak4xfjLV0c4tDT2uelou6jUuf6qSDOHtr/1lpXHVDUJh7a2x3gZMHbTmOd6lwi3moYCyRaEzAe0iFWPtHumJ2NJJPiptHnIyDiIO3lzRuWXh1kGiEtGxdVW9qq9LP0oe/qbJhzpaFl96ZCnXKkzuUuDfEhkxXq5NdTuqsSb9dce77dlZCj1F5OMenT5txa2McRHuUREk/YX0qskJBjzjAN2WUcFnJb15Vnc5wNGlOoU2jp5H/WXook/PZb68dcTwgPY3ZCZeHZH2izGi9tshcWYhXpEhNVFqe8nGCUXhzkZVae4pgnc18h3eViHp1Zo+JVXF4NmV5ypZNeMBsOGRmOYZ9RpRAdm2QfTZdc3WLjk9vVo6FiJDBqcl+rXpzioOHq77dro8Rf/+yl4FGj12KhI5lcHUyxcl8eF1xpKF7d3VapHaKz4eWf4+oPjqYl0+RqaBag2JreJS/bGGDUp+WeJoj5rONbJi9odNAVKVoe8UTsUBn7s5Il2cVjn1tgw+XxpJneaejx2yXeIyNs2pqpgHOcaGprztRWzgiSmXmVpWdlbpxeM7gZ7VoKlxUMkNnnBNnWE5/Nn2IcMwqwp00wN5sLLLoc5pKrJC8dpu7tIc5cCWwePBsgXN6gmubVzG6f8FxiXp4dp2if1yPm4+soHN9i2qGr4hFdUpKh4N0mqG0Xqj/SqaIR3dRUa+KkH1McaVwfKam0UVYJ4SSba6uuSGlfW+op5VDcHS4daWobTotOnrTuV04j0mowcuEprVlrqe13TasWMqKSlBDf7ldskMykHm6mQF+dF8taH2mYbJkhqMwmk1JnGs3f56HdnWJlU5hpLR8aX97fimkgUBtdJVU1YGKj6acpXZUiUt1VyjTdm06pFeAtLdRqau0ipZ7eI95uoKIU6OJc1yHvGGJoE26hWi7MCJkk1SnVXu9tp6xrKm2ha+Nim1kbuWHQzi3hj98flYkrICbkb9ZglCShXYnfkxYi7iLX5usgIKqR1N2dm9pcUCKvi6xcDiMlGqvSK1mXWuR0WVApq9ZkXWtazyfS2Kctb+ZVwJpUH1zVS/KaxymnLuL15hZmWmgXmFSftWKoWXThUABYpF7UayMqzuwqbeEc41Cw5DUXatNWPFbSY2PfoRjd46HgoSeZJ1ulk+geX1nvHtxfzu1P7tDj4BLp0pzU2xfrOiXbZuVaoN6JaGHh7OYhtNreYrJOnSjY3m0zHNagC6Pn7V7a2IQf35Hfo8tQlJiaJRwvXtZmlR/bICObFVoqpt/jK5en5WEjVWKAb5rynBs115uXnRYk36VdG4wn5qEaF5woGt1p5elYEaId26nBR1qmF1OrF+nRHG8b5mMfsaswbYH1IaEZUVubLZhS6SYcUusk75LjomtpqWQdFJwbbeykmxOa1hIxF5nXHB0/1hVaaY9PYx+c15ffo6o2Q6/b5+JtISnwIVqZqmOkI80bJfCqpaqnHxrVL+pm4tIlllkd0r/1UG7Z59ykIOFYquAitTAd3x1mXdJZpKUk4tsaYuhiHK4hnJsmHmJiHJdsoyLmpq5b254jluzloGLVoEljmuck3WJpkORgoeCw6LVq3mWcWB6W12Yf3autGtZIyqdqqhRr7iSYY1Jf1loaXWCl6F5ip1hsn9OSYKhmUpAX1F3cY6nd8Oncmwxi096mbSFdoNfgLB5ins3ZziVamp4Zn+fhQF5oWhKqlpaynqpjpuUiszOeZF7aHegUkpZkC+JuFfFl2CNW6SwPbSYYZmmprWBbHWbjXqChYtVMHuynZ6TaGbSp5debYasWzZ5n7ZzsmqbcXs0bXaKjXtEpkxrdKHHjZZ5SqCLa7SFqMaaObRtoaqyYGdKnDxrjm+lMUFzsn6iuI7WaHReqJBtB5NuvMtNUnMXbYtBqGF1flVuv1+KnoWJo0+KammYm7KS/4ZbpaxIqneVP3qDnJV1Klqkp1csiURrsnZug52a03xzlSVjbbzlknytUZuLcitWalOetoCmi1+5kcWBTIV/xXGkrahJWIJrQ3OI3r2SomKje5WisG2fa7+avltUn46leMxokruFhrKPubKs0Y9Tga95ZIN/dWuHc55ta5B8sDeVVOB1YFpYXFm4m3R8v4mJgKJ5qoiBQl3KXkRqOomQj4pvOKMBhu6VJ1ZlvnaemluGkmbJe4Vzb4OAmZ0BaXyKeYN9gVqUo6dze1OVbJhya1CllY5beIGZnKKQj5RyfrJwtJtmhn5+PmBwk4xUorWPTJ6GhbaHeXKKe3qwqolkcY+xbriVfnmqnWNrhax2fi18pIeMiliuc1p3hYNIgIGdnr9Nk16JYWuQVJhIaFaVNnJk1ix+pWgNNnNcka5/wM5UcFJVcJ2adHRhoolOio16iP9l3Mq/QzOck42WLJg+P4ZAeZmGg6SKOqOZpYW8pHugpauOEHpIzzrKqF7Gf805J6RSIXfqbpFnH8x3wHy5PHRjozdueH6YdImBa0pmvIsaZ1NyyLKUuFFVcWkooYt+rTlbttRMvXWVe42FXGB+kFuavj2jeYaCln6zcLKeYeOYWG/XYl9yl46GsV5zj3WDg2RVYZiEf2mVybFlr4qcmLo7qWCAl22Dnl+HrolcbFumY8mduLdW0r5JXWlmUG/OjICagZ6N3KSWf250qIgBubNLdaWGRnxla2FibZ2Ef0MnF4RlPDrBOmikuVVUmCIkk2olcJuMsnN4iSWUT8qEgc9z1JnAPzlbZWh5fZqjYKHD2kjEY0xiXJeoOU2ikwF+VZBTXFOaW3CcfFdxaU6mfJhxPadPMzObgOOAmWFcYGm2a4K0ibt6YmVMlo52bGCNwT+qZpXXL06J01KqmpVZprV3m5qdnItPorZTin1LU55xV7agh0OXhWRDJXe2g2ZYoXJUb5aVmnVCiXN0dKyMQHB8YlZhhJhfJoM6bIhxe3SHAWGIl5ROqppjn3edcYqLsLqNv7hPXH2XtI2TXWguz6K0bpS0voVpOHFYfpVysDZpZlCxgsCTknJ4kJuMak+uNSqJopzGjJF7iYW9W+OKjEqjg1l+cY12jamGvmyzuJufamGU16h5hXR5vkN5bJfQesZXaGtCVbSfg9CxwaBbSl52lb50aWmSjXdjMJ1dLR+etm+xoU9lWrRBzHBVYVh0L0Vy/19tTp9sUGt8vHVCrH1qQGpJnm1gTCdntsjklJDDWWYVpaATsYW6UkGfkrdvaX8EcHx7cXu5jGDFuKVblUOKZ6OImE5dnrSNhktmRUynd3N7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S8Vxql2NT2qzV6RlLn50klmPcaBvep1dwKuBjYBAiZXZdCdtbG51qkVMaJaQneiHfVJSn10zjY9PvdhtkWrQ1WlLXl6LYtKaxX1mnoGbpZejKG85wyqFhIJue7BVaKKrQiywccxsMoVc0nWBrGxsT4MjYo7/VXWhiHy7cEyajj27cKO+ccqnHy16j4SmjZZVjoi7apu0nJg3HYc2rLtsc7ZitqeAZXeKaTSbyF5eXK6fZXm1Zyn0oihpvnRYrjFAzEqNUoRdlH3/sW6LPbOxgKNfb1zEapGLUV1Fj7egZ4wsn28Tk31cZS6RcJJurJM1d3WnnKZ8l2WPpI16hXWpNWp3imR+o59uho5neIh/fbiZonhCc3ywZqiOnqCUbFaYUohdofCEoJk4gXpylXZ1q3+TaVZ/hXmWdi+XlppiiIx/T16cWYiUg4WjpoGdwMlSZZ1x5acpr3xjK1/HuYRwTXN1abn/TpJp51ZRo1d7KpCJd21Lb2eUjZJ1VYHIlL9ZgleblLaXxYyKYGXa4X5AJvBpqcSZjm2Ne57KXq5titiSojqFYL9FPYivSHOAgo92uitehV/W1ZJyaay3jUmCeIyBsU7LUDCtp4KDjjB6y9eRmH+IoVxttYqJhaU7jH5ni+GdZCc4IK9faIeODM+dl55qhl7nc4xRcrBTxqu7QsmmjLBJnjBTnYE6iv9EdVU5K4lL21hIVnJP3V1uJ1FGScFzTlJSpnclhztqj0ttkAujZVa6SZ+SVJNRYplat3JVS4qjmGrMpwGhYKqQamNiOlGWrl90ZJRngqBYp3i7x3iJTKpwe3luWWVofIGXa7i+hHhudpWdqHZcmo9UrmF6TnwtXXBkhGK0h6pfhmR9hkJ3c4J3Kp9y1Ga/WWKKcYV4l6+giHubkmqwkpOEl71qpo2KW4x3roqVh2maf3x2jn1xmMiDUYmKOKOehIpw0Y1qd8JhZ4S5S6LUjIeQqJ+rloKooW1xMKuMcG+6pFhwem2FpzZ3kpmvZ4R7a6SYNZsBnWX5VHd/UAIzn5SdCsbihmx2TpARqYeibGuNvRZSVZehnbJli5WnnHC5elhoS1d3oG9HX2WDL1MWgmbFRIvR/nJbjEHHWYC8dZWKjkSDUH8sbq1eeJGyaHiuZqWKjJt+mbeLkq6OYjsFgnRjn7GKeWSGiaWIYE6Fg44Bs22dx4XHyGKTj7CxvdZMLF7Vaxd7d3qBLoVIlMdGYF50TXxgQ85zsGCCezhPorGHqZiAacGPQqxoka03KZG6gUNo0sl9QHVwYlebzvmDk6Q0lFKgoHKQW5+FmnGCVHBjnWWHl/NSjYphnngqaWFsf2ddeZCsl4WNdu90pJqDrcGlSVQPimLhX3hHj3ocYcPErCmKYFmCx6J6iY0qeouFqsBLRIoBLG1siVNofrx18ZJnPzWaK1tihZWOUex1eqJvn2mhYHWjiZ5+VqIqzb1wa4GoRohLUnq0hlV4RY+Lo8Juul7QiW2IpJ7MnXR3L2Z1lrx3hbuxg52jik9sK6DJWG2VO3hpYJ2OcZq/lKtKv3FpnmLFV9WbrLZlcEKjoTZykXl+O5Ootb08Qq7/llasglOlqbq2TDKVbYxohVN+xzaVMEywbVOloWh3rcCElXCLYmN8lZXiUrSLq31LZIZ3fg+DjXesjVmTkU6jsV9ccYFibZihi3m3yo4OrGfQlYhqm8GTc3fG2Yehe3Vyia1Q/3qbhJmeP5FuYZxIn2OkrIF2XquXYbCyjWtPd2RqSXJkSrd0hjB3s2XGZ4yvWl9ObZJ6cjblp5tmkHtqlUaUSoBbSil+ZqdkY5OUjF9Qn31mTmyQWaNlLnxhboI/fa2Mo1GaqU4BsFuPRLOCbVV8W5Kgk5nSl7I7hEiLiJZ9n1K5QEF/vJGDpUas8Dx+nUhrgUiklK6LrqGAfYpcWXxvOYuwxJGVvaiEjHR8qW9dfoqYgKmidGl5vl6KlSaEVnWGm6cTo/ZubXuLTiiHpelBVluDZ5Rjkk6YJBlykzFeWZpob218daV2vo2O/0iCumtUpZa0Y9h2njxqaG2xRoOenJ+ONYKkK1vhsCo+Alk8cGOeq21lPuel11uK1p7BaA6eelFnqpars3tbiYSvnJcvhnRa0UNMjiFUmFR6dWl9xoKbel86sHClfJJyo4S5pZuse7tkdHyShKBLOc26o4FOgIuLc2ZlWl1dYXGiiJJhcoZswUBmYf9jgoY4kUimYU1ARnpuWZKjVJKMc4tfPYajmKmjaXd4XISDRIyThJJ+f2avYE1xmHuchHKwsZcdc0xob5l+pl5GbY4slLh+qySOm4RVcVBYenWqf9dvt255hXdp2XZqcZGGpixsya7CrWSsapKLq98yYY9FnM6KGsV6s11skKuTU2O5bVd88/9aY6CKbGRAvXiDvZ1EzpaQX0BadD9iOGN2lc1rgI6eJXO7Q2l0bnrZTaeGmWG0VFeZc4SKcXuF5Y+lmXOSkJtrlZJyUDVQjnRkr4ScfluQaZF4lFxiiaFkp5JweDz/eae0eIC8eJJ6BVmMWoqzoWl3cXlYk2thYJaH205WYaZjfSFpboWOhn0ujnbEUV6PbmFsaB96VYZ2Tm9kxYR0nniAhG58fouedaN7bmBrhGJqXHCydGCQo39qI1dxmHmJUpo3y5qaI0KRtZdEZZtqNleKhGedhol0aXdjg7l6JYBwbY6BfoO3mGunAbl+p1J0Z9OdiVZ9W4571LE/PoeZsndjxJJIV01csq/3R4d2coBhHIuxT6+efVFijY15Y55RTIZvWCR5ZsmqgkRiPmxdhnw9WmtXg2vDjjFO8qaLyqBvhQGDnHZWMs9ZY2BNkGLUhEjMdoOTaml3hZt8jqBgsESrYqSDbZVsuqhienMnsaNRdEuKjAarSo+VZzKTsFSsbYxAf206W7hyuHGMgWRQw99VREbRb1JFsGmygt12lFJ2eYVeoJ53e3GHh7tyg4FcaEWRXF1ntJBjUpHOcaZu2ral0I2Qfogab8RxhGowT0Wjf8dEgEJGW351tViKyRuDh+s8elmidFeMc7mAa4+neH52cnR2jFifqGysekaZdrWhi4+8B0t6W2xvmDTRYD+Yh1KcPlEzi4Oqq7EphTNvor90qE6wmoaaWIB6rJB4hddDOHF6cEP/XoqMnv+mjXJbnHY8w5CSJgqMkFhaKqdBo6hWyzhxKtvDg4ehrv9TgJrEq7OTwHlDTMsqcp+zb29CPSpdun4OoBoqX3/Ws90ctFqvfB+MkHR935a8UXmEtcGXsHlxW2MhaoZouUzNaXOxNKLXYk+mSmYfhYp+Ta9RsU93kFyJdXC5ams+RHlKoHwojnNZbnBymn12dmZad3OnyCB0nbFwnqeMyn+2lsWBin+JlJxnfmEBaH1yhLBlsXtMY5mceXWmLopkpe5TfmuIXTt5LXdBapfAwIKDXZ+0z7lcTk4GX5trs1q5RaRUOTd/U5hVwp58jHqcIXNoobyvHXlmQEpEdnqDrnWFgG6WVH9VXpB2o3cyX4eaYXZ2P0eaOoqwkU6WmL1WwnHJ0leCsjLNVE6nb592nX5aVHR0kltra1NxVcL/Uqdvf6d+m2LBkINudG6twIRpiVtwNlBSRXhrlChOd5R9MU+uaCKxl17HZDNhlbBstbGYe49nPLp3mkCMiVheeqXqa6K6qnB3gYR8YY9/hTh8pJR6d4C3koNJmJ6rc3eHdIR/lK+AcZJLpGiQJoR6qbDZetmXs62CUZKnc0Gxok2NX3p4dam9oUa0nUl5XWmTXLlsXW08V2qNOY9lAZG5Vcifnht3gIJtm6PKMme70Y14VoPfpkBl1F0rg2JecYO6kaGknGmuf4CIkG2umld4AXGAerK7l3KliXepS5FLYq9PbLRceLk/RIdcWSZ4yUFdsKqcaXiLVL93Z52aynaTYJ+srYhJi3lzb8yRPUGgdKCOO2+XhJ2GkjFRhGVKpKFgjV5MQZNucYd4ylpAXoFtgVF/uYNkhGiWbpdpM+N1O7p6mZCBqo+YZZGBPMovSzs+UqjXY1JheWCjn9WUSzFrsY5VgliiinWGh2d/e4aRgo5cTF1ryplcqxWXqIZiKp92WUp7jyCDQ4j/e3yIoVGIdpKEXoJ7ZbRlhZROiq96TTjHnoppkLGXlIpUoJp5MqqJqaCMm25sTXigelhyVFvBdk9oT5Fzsf+GbmFGeIhYf7lpprTmdbZtXINrSH1xgIWMQIVit81/lJNIdn2LLqOPopVsq26nbt9cR4+BfqCRl5NsfX50n6l3ibeDUaJKeG2BgH2lm7c+pFpxcm1gZV+ObHdvelNKYn6Krk+PJVyPm898l3Btm4Fnert2g+tvYGeussSBtbbafqVcboNlnaStrodmnF24H6FMr0QzAbKwRWTEWrzLdIKjkYSYl5JMjbNzen6GrH9QX8ZNr6WAKB39bKCLoIOcfIaNeqLiQUCCQ4ld0ZWnaleLbLShdmyBclKXMGWHYYgobZR2G3mya4WghJKES1eGp9CZV6JfoGR0Z/B7m1uAbafCm2SGYZ1lloWNcnvaac1Ihoh4W0dle5+IuKGOhf+3ztV0T3harcHXl4WETMiOpbFqpB5lyJR0QXzHV5SeBlvrRj7ufqhxlo+Hmm+egcdsM01swHWXp3KufGjUWqY2slOZe7s3kVU8YpcudzG6FmfbpMghiarBxYvvhr+5SLzdW69NcaFQPHlrcZBRko1uml1tVMolRlmUunCeiOG2lHCTcodtfnh9U6iE8oM0jZx3YZ9OBAGth188a2dEf5xvl8eTa6ezml6DJmGKSG+ljTljh7U2ElxdlctieqK3Wj2Mk2NlSHiLaoFwiKKqqlhZOWu2tJlUXIqMb4mb1u1cjGQBXJ+PZ6R4u4FrnTekoM/hnIlViDiMXcx3fm6jg3FpkZxllFWqm1JVjENkhFeHc4SAq9dbRl9yXYl1VZp+4YZ0lzhFjG+qZkqCVqF3L5ubtFWwl5JxWSfMdG2XlKt8anofd5P1obR1e7GvrKd8oHxIyK3Efm2Bg7RHwZShmVqtd6H8ZXOYVrM5qHd3qnC+hbOJtzhrmGdCtmheO2+WeJ1Wqr32kaZrSyR5ks9OhLN2j094VE83BHdFeLZrnMV785uZUozTul1gVVNrkm53eJefo7SReW9UjpNXCjpDlE5/SCBRbLtvb6C6rL66q5FHhWSs21hrSKho/2F0vJq+6c92kDqCeIx5S5ONuoOVx9yppWJ9ilZoSF50goaiVbF1rHZqaJGSoK+8XZ6rv4SD6ihjYnqNX0s/xpNAhqNHeIaIr6dNnoa7JYyaX3x5SC+Np8ekoLGAaJRLpZUpTNiVQyb/mGGkgE+MkEaMpal2pYZkinJdWtyIfpXSO2fGuH9Tq610vbM+uDl5Z7FQrpF+wsa2fJKFrBWbZo+Xd1qnl4uhzX1uTW52hndvimF2nJtqd5eGoUGJTwqOZaWUd3OBiL+CjTmCadeBgzJ1Un3EdYCXp6uxlFpyYGOtcXaCVlOPhKlRca+MmHhqao9s5Jh3npl6lLCRkGxwb2mJZpj/sb5+oZr+mnCavpGZO4iIn5qwvsypppKwUHFsYYy8XjKEfX5puIdif4NPeIiqjIOWP66Cj5Jfq25zXocwV4p/KVOAg5LcWo6swTlce3M1g49ykK2EfUbGqaVoZnW2eb9ncZtRj3KAyG6PXjrRjaWSwn19YOSW/z95hGdytGxOpGPIL8hs682kdTiPm9U6pXvMqYJZuZZthcaWKZNH0yi/glm91m2hJV9LXZ0sx7DqQnwBxKteq/FMax0h/jwpUTh20r9kuba/uMuxbUOcOIuWmi7deYq6rlNzbT9hxmOBin+1m08fXmGKxFm4grvZgouYcmdPgtm4gXVMOUapkHiEwtKTmqQkYHEtp7J7kbU1J0J0Z4KPrU5gf2zGSVGZ1D+X1MSlrYsstbmr6y16IEG5aDFYT31IPpgilEm9rlhSh33LXlZtO0WGPVF5zpc4nfBagDmExWhNWVZXu3dXeCtWsVbDG9gLI7GoybV4g5WvOXenYf9WfMFUWtykPodrpLyfZJB5e3bUTVR/cZ1kTn+PXGhLf8xZhVRXLcekdmSUb4x9kWNqqnf/lW5riIN6Z4ZaVn1UmlyQm32CbZGKUpSIh5J/Wn1yP32IrcV2iGqahJFBa3G8NXZjV6GXaGiUhzmIh31Qb1yCqp2xp2JSpH1oc6CubaRpe3anwJJ2v5SfeZ2JaoqmXZyLfHc2hqJji4qWk1OBmD94k3CEjG6Nj5WUp6qkhmF+kni1l/+gm6x8SZlPg6CZNXRLdDqgoWlmqltxW6Z5d4uAaF9ma1x2ZY55TGFzlYmMupxlb3dlRpRMSZCErU2TnF9wpGmdhIumh4bRmZNPk5zEc0JSCk2mQGqroYSLsaA+spl7bKx0f0lRjsSRikB6kJ25c2C4hlVYvXKXUFG+b510sEKOgsB1e51QZolylb5f96dnjqGZvXqKdG5efeOPgEGKlVyQfptDZIvh0Kidf0WnlJeTcX2somZ56Yuxc6hLXqWnecBejo1Ov6WdwKOWSop8knFyqY1v/2+PQzjWTEqxfH7GdY9zTVJ+p4Pq2K91fqheM1h4Rb10kXS/bcBboqiPN5RmpCqEaztfK5OClI6SV6gyLqqOl2Vmf2WtdCGGAu//io5KfwWZouVrWau0aOWhmouNQ5qEmK6oGo6gup1VXqlOPVyQeTHhczsxrkOyjLZxBBdWQI5hhbRcnH9giqKhkKycpZlzmihlo4CSiHN5jl9SmFirVKCtdGd8Z3F6PnF5V691i5mchnNfAYedi4WykaR2qq6ni0x/cs2+cnORpI2TUbm/jn55nGtUaIqkiKCLqp6FZoeyeXY/rn6lUHSgo22hdUuLfGONUJeDopeie4qiY4BPqz+ioGVqnnB/mZWBbVhMrpJFhal8W1l9Q5uuZFunkY16+IJmsMKovmqElHKGk5Oce1lManlainWGYJqPjkaROlN2cYr/lGGJpJOUa3M+T2qZj3qufHiUcx2vfpSbl1aVpHqPh1OEm2JykGdpdZFxdXqoqJSMspNedNJhjUpjpIOHg2uaZJykb3tZqn6hlIKFj4RJoH9cfJSTlIxcf4OCc2lpba93ibn/Vo6IZY9lel6KZJzD1HVmlXyVo4eIlnVKcaVykn5pkYSSf2evall5apZhizRulpCti5Zah2Fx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d7M0YZmsouORaoB2fo9belRKdEjLe4OIqmp+3JG+t5xlpmSaU2Snf3NcL6F8hVGbonbLdEqTvYRVIRZjb6YytGrrz6Rs1m1BbJINluJ0qXS2srYBmjKSk42eYn12ESmKVahHWnqYbdenpF+OgE5XlGiqbHOAQlxu4zqvVW95y5B7boiPYmXFk13WN1nLcoSkRoRnj5xEf4BbX3mJpkpbULndaT2HV0CCgUCsUpp5l4MWcz2LxoiMgIZvh6NSZE19kSxmQ3JJR0RSi4uMLLZ+epWOr2B9rrtteae1fqp1RH6BbpDMYIqTmmt8c7aNRVPYglIBp346e3W3ZJNVr8h3rWFcTdeZpKxsTy99lIV8Oo2YxImsr6OIgWrAZ4KITtW3kouLnGNjiXMt0A4bFVNNdH1ZWgGxmkOBam15jmRlynpwcpyPmLJ9vleBVmWVmod9cVV2WpOGnjV6lNCGqe+keLY9c7pegWyYGYiBZJ6LrVzRuc2rkx1ucVc9x0lWL49ecmyTeOTTcEie7lbNLJFyikxWpHsrQ6lktnKzp1VLopCFdn52sYZ7eKpmMJpvfoBrmECoO4S1yYGFi45a2H6ZkqKKtH+TUWuGcmzKVFJSXn99e1+WiWWTeYBSKHNGX3x6llyJUm87b6rZcjJkROZdSYKgdojHzVV3/5N+mS2Eakp7obO00x9fqZxlhZKJgol0lZ1zem2vyHFlfnJ6jYF5cmuskYr/a4vEXr4ljJCjWs6kdmuOb2V+ma9hwjlvSoLEcX3Aa5tNlhySm8jMZbxHroG4eMVku09Uc0y8eL2bU5bVeHprukVWukGBXq8tjXhnqbqXq2dGjBiRg+FqgXOOVahXRFt3pIubXLYfuzdXq6JmnE+D5ZR0ckEmYoFLXlSPdIGfspLhVIaNXW+MXWl7m6rGnzyr2j+GdSNpaZKtvqF8RbmBU7FHaN6Iv3xnbJFidn5O9Zj/0JlnhXR/XZh4eXB2oD15wnrXvshBZJ3BxraBS8B0lHlpQJdWjaR/fqRNTYdoWoiLgma8dqWrUo9Jkn+ljXFbqnWTyZZ/bUiXOYGsejPy6J5qWpBsZnSsbyZYFVssYmKpLrnRNl0S2XXNpIG0tFyjdPpmsGaqu6WTccY0eD5siBlWUYpZmlXvcq2OrnRpK7a8qHCk1yOEap6GqWGxWJpzFWW4ZM5faHJUhLB9Wog9kjrdur7JlwG7sbNjfWxgk7xujHSXmK26UXIuSSaZov9xdopkYVSpQHBvxlbFg6JGZqRdt7aHwLyqq5TBvaplo1yvqGCvRK+8h14zTG2+g6lm7mpnNb9YVjmnaVd6TLm0ZWuOkEnmmmqviE12ZleTvAtnTz68WHGISHNuzaKhTDSmb4TMSnBvVIa9xXjIamtusWNtZWNCQ6GLf1mSl4KJcFZjX69mgj185debM4hF0mZceV9yZk1kYWBtk4utg4uyrtOxgalKrMuCaVNpZwGmepsdbIlphHd783t1b2FwbDNgUGzGg6tnX2KpzWtKcp+lhxmINkCOZXdTg4SDQYykf5lrhldOx1TTa26oeT1mk5R+ZYm2RWO5LZaThnejf8KeiW9/AZ+lm4Vyo3uUTbaZkGyrqoqCfll0lGY9L2d6dl13povBtpFRdKx6TmFVTKJu2aOGtJN4YY6Dk8MKfX+ttWRbZ4OZkGtskdimRG93r3JZkapWlcyFrDdakVbSmYB5b4itZIedjKnFWpWZTmRBib5ihFWxmqo8]==],
    b = [==[jYmQnYgiiSli4ZaqnppUwu2YgqkRoFiPnCzyrgj1k/xuzBhyiJnQkExtrLn+pufbmawPrkZR3MlcgO3EgNqbmJommz1Mpu6Mfh0puAoPqknMvBqH/Enlp9vTdwlZl+49bPgesB2opkhwsUlYr5iP//janVsncelInGkQoEan0UgInSrFjQg+vivMppg6jGm5jdhzmV3lWjwJihrLlMgkozdroshwjvmfyFvamI3Dqgpb3Hz7prpJlx8ovElFtP6ff/e+ZWg2elfLc6g9gubgdAc7evcaitYUWwaTdbexcoclZ7d9gyfDiTTCeMb7fKeOdzbXYbgabMdPlpY3fofUdpf/nFe3elfBatd/iLgkgqdBY4hAfwd7bgedlcgDadbje0b4bpZIbqciaec4fxcSYfehdiZtb0gOdzgDeedmdTe1crfWXkX3cQcCcOcjfbdCfqgpgAekfiYzf5dWYsfVZVfnepfyfIfoeFYXd0bqbOb9abatc+ZMZWdEcvb2dva/eydteOdufxgdbag4f7fYmaljgdgAgQfcfme9gbbtd+c4j6f7gyd3eRc1dHiMe5hZezfmc/dAcphreze+dfkAc3dlegfxkliZene6j2dEgdkAkXhtcEiRiJdmgKjCfoZgjAh+hCiEeWdZfBfZhNgZjeioh0fFf8g3g+cAfqdzbZeEjfgngjfKlPgcj9dEiCd+gUd6iDnpjgcdhhZAg5fwakcXc9e0hNhVeIhrfveWgClFdqizdsbojgchd+fbdmfaVrzhdY1oNxXOufmdapK46IXomurZABRQJGGnOBLENZTMMEMQ6ZSwP5UDK8VBNbXXUBBAB7L4mCsxsBfDUDv9WYvpTqThnqz2lSbOaPyUZ5b+VuPS6UIoLZpA80FvZa]==] },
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
