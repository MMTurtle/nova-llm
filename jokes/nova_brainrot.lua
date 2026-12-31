-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the brainrot persona (llm/personas/brainrot.lua).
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
  { name = "Small", h = 128, epochs = 403, short = true, sizes = {24192,49152,384,8064,63}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,76,87,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008602404,0.000313991855},
    ss = {0.02217948,0.02718804,0.01338126,0.02470894,0.01941796,0.01187807,
     0.02170925,0.02512432,0.02211027,0.02713496,0.020958,0.01708617,
     0.01845169,0.01456125,0.01364704,0.02408975,0.02990854,0.02282137,
     0.02392658,0.02029324,0.01587077,0.01887732,0.018463,0.01450646,
     0.01939134,0.0250705,0.01902879,0.02292702,0.02027061,0.01857227,
     0.01902252,0.02169891,0.01626947,0.02685797,0.02285696,0.014302,
     0.02869244,0.02256158,0.02274273,0.02738626,0.02547912,0.01853363,
     0.0226674,0.01998727,0.01594073,0.01992367,0.02171378,0.01091794,
     0.02178063,0.025214,0.01699153,0.02163201,0.02273681,0.0145016,
     0.02940102,0.02684496,0.01689916,0.02179676,0.02507272,0.01624907,
     0.01810908,0.02386749,0.0188961,0.02212951,0.02020758,0.01719695,
     0.02289382,0.02601886,0.01725187,0.02395725,0.02665687,0.01426848,
     0.01792619,0.0202142,0.01943683,0.02212915,0.02270124,0.01838096,
     0.02171789,0.0131824,0.01340907,0.02658452,0.02026179,0.01685377,
     0.02333162,0.02547342,0.01803194,0.01925304,0.0170134,0.01882597,
     0.007526495,0.007320161,0.007237754,0.01548484,0.01243642,0.01162896,
     0.01480708,0.01386565,0.0173669,0.01528791,0.01315651,0.01470712,
     0.02288258,0.01809696,0.02178241,0.02076795,0.02370535,0.01684068,
     0.02095973,0.02051688,0.01577602,0.01808149,0.02389644,0.01772629,
     0.0233654,0.01694832,0.01451987,0.02571683,0.02479286,0.01479252,
     0.02037799,0.02147124,0.01407892,0.02777387,0.02360635,0.01695561,
     0.0176056,0.02583994,0.0168363,0.02393864,0.01771579,0.0153039,
     0.02428245,0.01987108,0.02003735,0.02709465,0.03012996,0.01770509,
     0.02333725,0.03014412,0.02196039,0.02523573,0.02005339,0.015293,
     0.02053109,0.01720012,0.01490018,0.02398496,0.02671741,0.01720909,
     0.0172894,0.02231138,0.01183818,0.02981155,0.0210736,0.01621478,
     0.02269161,0.02602328,0.01615698,0.02131649,0.02002869,0.01596942,
     0.02042878,0.02118433,0.0187624,0.01878034,0.02343513,0.01264182,
     0.02411947,0.02395308,0.01918286,0.02629405,0.02386678,0.01675794,
     0.02716033,0.02363754,0.01898057,0.02259146,0.02854456,0.0160344,
     0.020051,0.02067414,0.01887406,0.02782063,0.02243618,0.01756575,
     0.02209382,0.01881433,0.02044867,0.01024427,0.009734882,0.007605964,
     0.008608856,0.008642779,0.009546953,0.009467594,0.008964312,0.007870399,
     0.006629877,0.01021827,0.007404219,0.01100039,0.0117251,0.007565125,
     0.009539996,0.009004591,0.009471156,0.009175975,0.008104376,0.009602184,
     0.006533063,0.006450924,0.009524918,0.01184184,0.008705575,0.007334953,
     0.008277353,0.009347566,0.009075169,0.00642567,0.01121484,0.008926472,
     0.00803934,0.008823645,0.01273481,0.008451351,0.008138591,0.006172594,
     0.00861684,0.01004151,0.009828583,0.009728325,0.008313925,0.005630412,
     0.01042426,0.008233253,0.004596156,0.01110266,0.008074357,0.006550206,
     0.009738809,0.008907067,0.008338038,0.008766591,0.01057367,0.00684342,
     0.009008612,0.008475405,0.007403686,0.006922401,0.009021585,0.01138352,
     0.006017117,0.008774658,0.006784814,0.008403603,0.007459782,0.007321024,
     0.01019042,0.007861632,0.01331676,0.008636375,0.008892891,0.006235247,
     0.009954942,0.007715244,0.007579755,0.008361886,0.01061744,0.01022018,
     0.008555002,0.01023304,0.007584299,0.007550194,0.007908396,0.0090584,
     0.008275892,0.009251473,0.01235703,0.006807441,0.009675944,0.0106159,
     0.01216206,0.008393303,0.009801414,0.009513235,0.006297978,0.009248474,
     0.007117746,0.01237104,0.006531285,0.01075213,0.007000061,0.01267036,
     0.0121994,0.00769043,0.008544552,0.01076083,0.007748425,0.01002271,
     0.01027223,0.00804251,0.007467855,0.009829173,0.007362454,0.009549268,
     0.00960851,0.005219186,0.008734609,0.01258567,0.00934061,0.01021443,
     0.005571612,0.01041949,0.01261523,0.009883006,0.007316016,0.005752643,
     0.007498521,0.006910858,0.005373778,0.005591626,0.005379377,0.006286271,
     0.006967014,0.006099339,0.006139303,0.006168244,0.004676505,0.005985226,
     0.005991402,0.006903616,0.004073097,0.004899464,0.005964031,0.006075293,
     0.005157015,0.005949194,0.005295542,0.005266261,0.004736978,0.005245738,
     0.005430294,0.004150974,0.00566603,0.005355372,0.005427322,0.005465693,
     0.005064875,0.005576828,0.003973831,0.005103401,0.004964698,0.005694731,
     0.003301034,0.005530773,0.00610422,0.004548542,0.006277151,0.006245179,
     0.006843498,0.007644615,0.005354665,0.009203994,0.006579633,0.005296418,
     0.005314513,0.006007269,0.005935145,0.004952935,0.00694356,0.005211029,
     0.004727089,0.007367084,0.005353181,0.00595935,0.006757034,0.004452304,
     0.004706537,0.005153012,0.00609217,0.007343527,0.004746316,0.004970433,
     0.005986704,0.00668488,0.006034396,0.007135216,0.0056953,0.005730536,
     0.006643682,0.006832695,0.006617543,0.004483224,0.005680404,0.004461609,
     0.005603673,0.004256181,0.006182592,0.005445539,0.006053048,0.007097316,
     0.006197399,0.006411102,0.004213733,0.005554938,0.004571527,0.005721844,
     0.007517305,0.007877829,0.006059594,0.00772711,0.005185759,0.005173449,
     0.006790867,0.005965173,0.006621267,0.0062029,0.005840635,0.004615104,
     0.004994724,0.004939182,0.004320481,0.004450167,0.00469825,0.005241432,
     0.007123677,0.005530425,0.004485474,0.005808093,0.008891039,0.005283585,
     0.005052401,0.005288821,0.005711511,0.008486317,0.006665269,0.00623352,
     0.005434219,0.005961472,0.006092324,0.005062447,0.00535215,0.005791514,
     0.008105168,0.004881267,0.006671477,0.005266053,0.006161777,0.005094376,
     0.006894083,0.00742281,0.00460646,0.006930126,0.004832209,0.006381524,
     0.003803307,0.008324066,0.005454946,0.004321655,0.005101893,0.00577157,
     0.006811904,0.006179664,0.005330402,0.004067665,0.005531527,0.005369416,
     0.005548514,0.007008019,0.005553444,0.004063222,0.00749344,0.004880517,
     0.005748175,0.005526225,0.005105703,0.005631612,0.004797565,0.0055898,
     0.004615327,0.00717486,0.003905586,0.003611385,0.006245616,0.005033517,
     0.006256842,0.005175277,0.007339007,0.004027903,0.005147245,0.006220634,
     0.006668312,0.007265664,0.004095739,0.005162635,0.004633957,0.006120529,
     0.006219501,0.004062668,0.00456517,0.005730335,0.006046121,0.005937961,
     0.004318847,0.00443934,0.00591814,0.005906416,0.007418599,0.006615337,
     0.004442611,0.005384209,0.00653704,0.006269286,0.004078075,0.006982908,
     0.005346349,0.004768145,0.005976099,0.005633706,0.003704563,0.004006933,
     0.006127315,0.004642435,0.004384787,0.006359292,0.005104776,0.006688147,
     0.005519535,0.004693376,0.006377516,0.006494032,0.005314826,0.006309787,
     0.005057945,0.006847282,0.006239831,0.005461883,0.004509352,0.007196314,
     0.00448019,0.006049698,0.005704454,0.005578141,0.006645579,0.004417767,
     0.004399418,0.003969965,0.006748287,0.008204393,0.004305129,0.00730313,
     0.005761441,0.005354384,0.005908277,0.00373951,0.003767463,0.004880842,
     0.005303595,0.005252156,0.005432596,0.005560551,0.006399554,0.004943712,
     0.007875334,0.006707991,0.006392803,0.007268814,0.005628714,0.005857439,
     0.004665034,0.005096259,0.006591396,0.01568343,0.02292577,0.02404067,
     0.02445663,0.01753056,0.02491097,0.02407332,0.02622519,0.02064184,
     0.01856632,0.02534641,0.02546434,0.0235491,0.02875705,0.02358822,
     0.02692978,0.02303673,0.02206952,0.0216224,0.02115031,0.03239705,
     0.02605731,0.0245336,0.0238324,0.02793387,0.02770562,0.01301581,
     0.02536706,0.01704695,0.02724859,0.01699741,0.01936142,0.01908108,
     0.01518663,0.01838359,0.0204017,0.02376156,0.0338027,0.02738661,
     0.03183597,0.02721981,0.03074241,0.02316449,0.03485487,0.0240818,
     0.02290448,0.02234357,0.02306512,0.02578334,0.02873531,0.02948652,
     0.02601838,0.0244703,0.02645702,0.02452139,0.02561265,0.03132557,
     0.02535886,0.02004744,0.02304324,0.03057892,0.01829006,0.01808294,
     },
    w = [==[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dVKMdG0ylXWGaS1GbG6fW4h9V3CGjox8hm1jQlaedIexgmJeaHllfl9pUIeIb5GXcVpXZFVmUX1vf1B7kGpljkGTdDojTz/FcFs7rDOYuHVGWDZzamBnh8pyrcSSemx4nqVxh02CzIrHZEOeGK98mii9ccjAjpZ9hp5yUGaAAcMRbJdrh7kLf6eKT6FDO4xpgKVMkLqM1dgUyJtyv+GEkDanknVig3uJomnYIz6VTF48ikUWrUV8nVWZLZKl67SnW6lllJF+sJDNDYaRyS11ra7BPGM3ypeQmEZTo147eWLVvXZEf1+kbqBqUGGYVoZ9lXuPY4ukQU2VPI55YL/L5IejWo9WR6WF4rR4VH9XunmSvutucWlDvVE6fI16YpctvHJsbVhVK3/4crhgfpJ7Y3CzfDUyq2JfqW5vi9JEXHVhdi2n7pZ7aXh7NFlhqHF1av+bPoeCetI2nnqXyjX/Vmh3otuAhCZxnYbYnmKBlYmbKW2WkIyDiUZTWz+1mk11l5s8UsQzzKTGlU9bRXwesmhanHmdsqlhfYymisuVUjtfZ1teU1WAq3C2rs6Sabh+LUwqg1Gvba5ZW1Geg0dKY55eUnCAbHSbgD0+jIlmbYeCmEyRnLlSwFG6VGt1a6Bri3tjj1OKmnJ3eoRpdMNtlGZXWbgmjHZJfoZTPLtzaJo9r4ByYWx7UYFVkmXGa2e63YWRl79Yt4GXNF1ysWigiZiklpmAgZqWtaiRq2dLiXGfhnZqa2ZrqnHKk5W5oKVFfryPhm//w4yOg4jHUraLnYB5XW69P09vnV25qL+oZ16ZQilbvZ8eMdJCb3SDLk+O0oOPkZSRT41gs2BGAWtQs4JUnmtjGp2BpF80QndmbXo5c4Jni6tHYXNz4X5NjLu3ZleBTjmHH4GxkoeWEqdoh5hTSXeLjnplauPKwmNTUE9lmF6FYweSbHVnbY6oi0tefKCRq1tHZDpGPYw8gD20ss1HYv+TMWQ3anlXtMEqbqGGO1pBxJ57nkSHeWieqXp/ZXxygGlZcJOS0XFbplIqrzQ2j6VVmY1jdnKXiF+3XqJ0eStOUZR40npEWYxpbHW1qISNTWBUp1Z/aGi8fWCAjnZ9TFBqv2F9lVRLYUhqp4+DrXmAT1g+ZZbnSabTTVp+QJyHY412v0dN2FdxQl1tmnUuhJBqbX6KQI5sRzu8QsA44YBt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XY2MK5WXd9iNko5VW1tTgW4vabFdvE2OYErHvUyknK+rq4Y51WxNnYGKqXh1b3oST0qIpWFjWXRfex9bhZKLZyyoq5iZcZmMYmtXZ3B4SWZxlGRdeohjy3mwv1NjRVyKk1CYd2JPlVg+n0F3coCdX4F2k0n/lFSJlI5ocLi6WYqEXXZRZa6WV3ZzhG8Fs2abhLNvJJ5rhH9UcZ2go7mlmkagQEmYnsZjkkVtwN9gkqeJI5liZa6zhxJyY51TVY9lk69/WdSfWY62h5yqm668zYZTo41z0kbXbcJ2o7GCeDln3KNwbFzngMyKkWJucqpwYa5rT2FHeJxsZ5ZHVpxYY6CxWb2TnIOjcVATJbSjAXWmc6p7bodZgHltpb6uvJuAzph+X32Kgql0rIrNeniChk/Wc1CHn5ZjTI+WiFtNUSZM63FT26mK23oveSw6mWxAmjqZz2tmnYCilQ9if5yibXqWmIBheptNcpxjXGaBs351p5VOUkyvWFhd10iujY6usnOIX2iVUn+NgjBzXVKOQ36OUaK/ObmRNlO1SG2abY5dlY1DjtVnYIhpfnaeSFO9X5VdhZWF/11YjzCAfZWH/1RYeLEmi024dJxmWHqGVY6HRaiZXbNwYW16kFOZUYZDejNybaqMeXdiO3N2S2B106efboluX5l8i4O5gIREXpWfgmZuNKeNbHQypIdnW4JoXl2Pi8hzm2BPcF9MUENmbl6HeHx0gncwaayCZn+oU5J4dGd5ZbKMWEqLUIb4oVx4ekeih73Bn39aZMFjUJSKmVi8rpF6j5aKdTzoIpaLV3mbm3G3V7SDunpgqrCTXNSYuG6qUoVer35FeppW/1nEomV+xF56aoRpsn24cHuil1JQcT5/gYNKsHmSUpWAZo6s5aWXtYeytIxfN3iBU7PFwaE6ZVVxap91XXWUo2iGna1qi2yFeDWHrhyqZY4pUqQBotFxcVFxgFNPfjdOsE+DnF/Fhy60kmNZmW+bfZBTbXG4dFIwYI1oqqt0RmqBrXqufWkuimg/pIS3rJahjqpgFInSImC2xoZawWOsx4udd6O8PIRqXnGHLKK9gXO8Tnt+FcOoXTZAg5WLCmQ2ZbSFno90fzKgrn3IaW5QT1xBpIKAfC/ChIWs82VQxGfYZWC5bmTEknAqLhfqZmeV51tqc9dtrI6Zgie0MTlPaj9MpbfsVxs6vlyRttixejc5s3hwY5QLK3kwvC2LjY558k6mYmmWHX7Isl1BXbqEXoGkRlWQ99eNyL2iq/9Me684hGV7daNKYZbWp1NqUZN4UYJkhW3GdW6GeKVghI5rj25aa5R2QGi7laWDYv8quUuFkr27uWJ+kFV6YmV8d1JVj4uVcZE/VaBtjH1/iGpMjGFvXG5rlhGiQw6WlJLDZDRkI4Wjy2WrhpdfiMGIk1uMJKGMrToripNXiXp4MwmNcpWhiHNkcaeyXMOAYasrU9WgWaNMqIi8pnFHPGakWnNxyXEpXIS9cEhpnKeYgM6KT018XPE9l2k/ct9Vb1TUNlw2JqmBOsRirrmTfayJp6tAno5iWbSSW1GooKOuoWiQfZJtkW1QfceFYXS2AVNqY1NUVg6BlUJKe3J7vFJbUYmhicRXeoGHkRx+ZolMhHFxQJSNgXUubXmJjouCdHZstYKJTTxvkqFcadKGnl+Wh0aGY5x3Q7gBnoqJh3+UUktqmlppm1GK151KhKOKi1mXe1ykemafpqZ+X1JflYqjYXtJZoCenKO1fX58kYN9WhZLF1S3VXA5dXCpwHCppV60XJmAkWHPxsK+nKWFwJXe34FXjJeo1G96eIJRak55g3ihv41XSUTK0blojrTqnpeaokOjB2mkaaA5jGVnqX9QkVOTHJhEZXN0WI+TwGtWlZ1HYahGY+pbgUuLhbKAfJRsXluObH5ncnvsXVD/pYlTl8wSibKYtMfpsHxJsUmRqntErVdqZ1GBi4GLfp17vIt5gcpykI51s5KLREWgM5w60QHlpYF4XH2NbZOkubSci3qPYX5Uwkx7aa5Ij+akflvBr5m9pqeupmd+mn9ib5libMCBbmN3aFtrpp6qlLGssng7yFdOMcmihqOyV2N8vzuTtapRcYVvf3aRaLxYrneNanSaeZ0emlu9fol0JqqgVndhnHaLYUKQd5pjr5EBckJhUjtctFyBZ8qBayxzdZdAdKyIa7NdGyhen2ONUHuKkEVkiY5orHbem31kiIpyo1SYSxdhKVJjc4SCbUOlYK6YclsuZI58hZF6c4c0f2xJdX1AjZG2nYN/noGhPn42kUCGqZaWZYg5wIgt35VERC2ol7D9SppELJqGaqJDfszDZVFcUlFgsc+KJE5Dd4KvUS2iYWDaqJOB/3L9rcpgP6S4c56CeJS8toJiJ4g6ZYGrYkDIuBp5SYBk59yAgFrEeqFjiIC7WZ1CpasvzlSJYk52pI9yNKjDWiqooVpzjKyDs4OVaVaedkgBc0xPW3+ClpB2YXSYY4pmNo91b5Z7ekd5anFlU35njGWHZL6/hVJ9Ul9/SK2fYU9GdY6Ag212n2eljXu4uXNxanlvoq12Z5lPgU6MQkGCjbSbbcW8T3SyT5S5QMFbrWCIXptaloa7bXo0YIw5saNQc49pgYuPebpfYqG+X8D/WmSHdXdkq3tve5VkYYmkLXMpSKSLcnhBgnehhlNmfJNrkVydQ323e3R/pWt3I3JqQmdwjFFCk3ehfnVkbVU+gHZR205oOXd3c7KRjEdVcGp+W5VeoKBzjJi9THKhV2BeeaOZkJdYp12WS8SBcWGtcHa1B4ZoZY9Jk2FwrVqNjmSKroSYloGpmW4rt0dmTGx8UJBkWZRDaIJhYl1TTm+DAZt+mWUtm4lkqXxskbJ3YHliqW6FdV5drG+gqqzMmcKVdXZwqYObVEVBV5mqhohRn6ZgXGh3hHd8dlWBipSPU5O7VjuWqHxrb2t7SJV+gn+Lcnh5h5KQhZtVi5KDmjcrxYZPqsKXuotsR+Rs/63Fp2q/gZRxg40vZGwNSc2dbNSSip6EfNx4RJpViSOeka6NjVcuknm3iHxkcNBuZoqTc3VPZGJcWG4fcoThUu+UXHxGQoG7KW2/2aVycG9/UZRvo2Dh1GVppFGAY3RIfVYruUV+hvqnVGjZjZ5RiD2JepRYaYqQbzuBdHNwjHA6UMBUiJchrotznIN7b7mHm4oBo6atY551i1ddj1pcb4Vqk+ukhZlQuMVah+aHWokSgIR5nrp0j3V3j6CWeKOGFTwffsp9nHOWWZWMlHuoX3deYx63hT5jcGF1a5tau0xliVEs0mdhX2aHSkwvg9SUwXGDlYxcioVvfoF6gp+Yjq9aim6BnXu3vnR4hlVTnZwydy7Wm2mNtV6lsZ1/brqHSlmRXYV0LW6BcawsbrCseG9peV1Uo8FSlo2Dn2PQg4hnsIWFbXqJcXR0ngFxqhVslpCmibewcHilQ7BygELHSoWMmsPYlciseqJ9tMqkj4qGj6NSRFd9pK2eaW1dfYo/nOCcr3p0SZWQ25Joj7pltgGzc0x0cq6BenuNRqmalqlPSnxKuHCWwKuZqXqJuK/EaZrgjorCkoqQY6OZkoSnY5KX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nbKOhHw5fU+KLZcJtImGeEVAklB3eHRyMdqHmUaz/z1Ht6u1hkRjpDt0aJGoSJmEZHzBwmm5xIQppJRgOIdt3Xp+pyGTmL6OXiuFs4Vyh3WRr0t3emOip5ivdZpqZoJ5iIiWmTGqeVxQb1hMmKGqiH2TjXhQz7FufyZsZoUpYW9ci42ZeVF/hwGFSDqXbVtqeYSpLptpo1uEeoc3PE+Fe6urcG6NgV2iMmiw3jqLqqmvqIo6nKC3kZCDeDpVXDWRt8PP0DtidlyxoH49xHdJyDpknpW5r4KhZnFvpYCqfp9Mf4N3a05VsUh8u816X75uWH2J7P9d2b8/d0WM0qGfe1hCoFkvPpTrdKFKZZqrp4Pda5NJpWp2VOA5YYVdppGd1DusgXGNpqWLo0vBcSt+eH17tIyFd51PhFF/Yn2OZ7FaudembluEXnanhYhzVXteZYmXhj5gi2Ggm67/YY6diJWBnH1tnJKbiH9QjaWVqpmhXGlacZy0j9dzon59sW+YX46LaHOSVbl2lJ2Xc6p2V4plyshvlkyIaTt5T3Cahrd0YIiQkZedLHN+cqGreX21Z6CSwmGN6lF+Uqpzv3dGiaM4cnLdbC4vykoqm3dxs51Km7bHs2CAabBteVSGdNB8eLdpzWao0rk0imdluXSUWqVbi3+5a1ExjMh7u08He2LBfIvjW3VGenBrlEZyW0+31Xa8GE0/d/9ssY+uh3Hkl5I1fnbjmKOek6B/ao5dfoN8c4RvhoOjyX/XnpN8bLYBeZyUYX6onZmBvrZ21pFBiIuEonh1qk9IP2xvu0GNhZmxlm9KeYp2s4tvfJbOdW1eoqmVqauYd3qIx4lzk5g/9lmYoKOvkW6XPFiVzbheQnXXaLPBbHljg4tVe5bUlCd2oXB1e5EigKSZlYeSc7GGqEil5OEt0Xqv0ayliaiENIYCK4/lR7asdVr9obc6yH+5On/XT4xOe5aFglqsZY25Y3G6XZNTQUCAfW5tQ2i6ZYXDhtnUe3wBq0IqhVl/h4qP0YWaaoNZ26B+S4lNrkRujWVmRnuowl+Pg5+bR3+IdYSqVCp8pGR6PqOblYg4tFiiOog5Xad3r2ZuVpgoAUqBlXGxbKFiWY9x0oauY1B7zIeWWcSGg0N5kVC0dm9LZTqCdTp2fWdrLmIdcHmPrWt1eI1qaLNwvlVQWqOwjmDLmpiJHna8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p6dkTWVmlbqUbX5XhlQBmnF1akvIiXKji3CbkKaUKHeQeY2vkuVVjoaInj2GhMGHZ6WQuapTvqN/oGx5Y0+ThX22cTuPpbeHcZGuhbBnbsaaX0CkWI6+Z9xkq4+0ejxJUGtMdIShjIPvjlPGXKB5bYGbQlaJpWRhbnGeqz+NhKNtd3aegJ+9cnhbIWSXh0/T5or/XKxveouHe61ymrCKJGdpxNFlS5B0gTRqy0JvRVBveY6KiJaxQ8alROpjLceWmZRhTJqJj4N7ZMlSsHlzZZp+Y6iHI22OuFp7bHcBaJ5Qc4wbhVDBVuVxdOGfrqiaLWhV116nX2yIlWgwXmKXP4ozi8HAdTfAb3WhY3muitKsgzdnvKeLbpRRwu3VZylmz21fsLHdbVpJj0rGi/A7t5g9fDB/h4OC9rZ9VpRxvJaX32dKuUwjhFp4Ql3EcUY4nXhMvIRXzjeXnbqLV4xRAXaSkz2J3HRE1VjIkG9gASOo1kSxX2vLNb5XxMJUfHaPZEiMQ2pLUHl6E5A9mGCOpHZoXSxLakm8hWemlpzIJBG1mVFb5cZ9vXJvcJlpUZnDYniCZ7Fh0oWrmJi+mmijuX1Li012xjixrE9kYY0+av+hQp59lYO6fuqjznCtcVpMI3Vjc1F6c1T7a0xYhWw0lHJVSUaain1YvkVErVGf0L+rcCaHeaHAjJB/tHxp4oC3w5myQ6tyeSV2esN0iYhlQ56YTc2ny5+ZcNBprl6z1eS8b6Uup6JjtMiHtXeJAaSPe744L3Whbb10ulYYh895oYJ2ZplCXrpjy3zJhS9/MXGQinyfhr65iLlggJtmsHiIUOxfrz+DkV1jYICVbFOcxGiHiXW+XL24toaAb4hqaKd+0qFvWGF/coeuBoJlZ5uvoaCBcTJvrY2ZUZaXflCTTI6tf4pskm23b751i4OwjYeBYGuJrne6ZoiUdnoBvY6JoZ2TVlxxiJqFlGWumJ67hoJmkLuQfXl3anF3rJiCkoiaeqSSd3p6pTRTgGyGwThyZImVlnGdNFh6olyuXHuOYG2LQL+Pg4mza361SpGMVym/hURxk61EPq+qXW10uOXeyTGpnnhjh7Pggjy0Njmuf8OOenHUUGu6ZZSykqFgYJ1eRP/MOk+4eXyNvU5lwiJaTZ5kYESDcHuxXk9rmnleYnhbiKiA1nwljVpV6nN6tMrghZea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n5BXba6YipmLpZcBboQ9dsHQmc1CcoWzV43ASXiJS+OOx5WCje0RLleilFZswonWT4/HoTrEi4lhntJuglA2trXPnIpdUJedJyStUsB4O59qbG9aqk29LGJwts2PloBSwlBrYHF6mnnjUWiaQX+7iHWRnETJku48RhXBj8NyoI1NfYS5xnGbTLOvommWg6VLnSZdUIdltFlrmHx4u9RVi1nwSLW1n5bQVjWMX7WUzc+KK8xxUKhHfKFvZHqmd6aXroVU/5NuX92BWHmHizdPVpBYS64svYqPTkxRnqVGW5BpiGNmbo9OdYW1cl2ce5ecTEnoYHKGutKDGlu+c3I0Y7qWKbmEcJAekbuRTstIhq6eZqNjWD+undmDkXNqgmrHnKqKxIRRbVeJn3uHwZk4iJ5NoIOLr4mThpFKeGRvVXGlhGRdw2t7gmcQT1yRn4yWf3sBhGWHRldQy5qtwnSMelx7TIh+gUBWioWta4KNqZVobb6eaiUxS215XJaCmKV/f7h+rnaBYkOUmYlFXX2bTLujXHl3XlWynGS23mvlJ6lsjqndfESLf1eMWH/IpLChoFFmU3TIZnX/qMOGhk93W6xkWL5ztXyPvb/FlIaQdqB3aClmXn5/njpfW1aGzEe1eTOvWGEjrFK/e4YKVWmHUndfqGeJXETAYoe6nmWEUE1Q0WOvgIbKQtudkpziZuXCVX9SMIxREXugb4yi06ZbfsApiL6nvLd/bKKYv7x4XnNCSmK5b6dWCnpoSdg/i4tjvdxDezwTZ+ete2mPmczRMj8PKpotl4ZsZeKPfqKchXebolpIHXtpm3SpdAGUel60qmBBwrDEMmiRnJPMf3LzPb9hLcFxo0hIoVxc0XOLWIKHbrersI9YVFldiWmgVHogmGxtV4q9j5FyfIzSSy6Wsmh/OnVniaSYe12SZnSOZWMJxpFxYL6pE3SHgoFxQUuqpWCqe4t4cKl0epFqcafTkZtxW6RudFmCe2GTqnFg/2lrtW+JQjmh7nF9Y4BRlJaZg2q1T2pnQrC2hmOfeJaFaneITYC0VlVsR9B7R2ODrk2HucGkpD2Vd7hpgo2BInNglFJiaMiTfU2Jao9kh3JJgYRzpHyXX2ek75aHf7Jst3eInEiHWoGVoIKEm2CSep7CXl5QlUhbasNw/5NTrJp7VcB8Z7VGc4+2jnZRh3plhG2OnIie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s46abM+AYIyeeKV1fcReWqyhU7dyQGVlpIxjv/FrZ66BYK9Nnn2dZpOdTGCA4qWQi9mPfKSfv1mbSytAd81WmV6ic1uMmXeLc4OVwWhqYI/heW6cunuUF4FslI+WintXx4H/oJaIt4mEj6xXlpJnnpyqf5KufmxTZrCyt4tvaYaKl8COwJell7xmwH58nYJGr6OTY4uaUGGDj1KCjTxm1291nneseNB9MFFCa11oZoaOfW2pm5ZVmH9/dZp1VFhZT4acQmRycb15XrKovoCIhn1baaZmdohdnZdVnqydgHdh7JpgQGuwQsWOfVSWaJqhboSrh42wXKYyRUydtmkdgqmZor6UfZNXjz+UcmCcMSd/h5akS2wWY4W2kKxlc2m/raGKp7p3XFGfSDtvXo9pn4xuYYFMvmUrh2tcOCGJfZChWip1VI9Ff4YkgoZdH60BvEeTdbPBl3fLgniEcJODs4+mpmtqgeGRQtGXcqVsm4iVzEvDgI5pnFeZuuaKY541upmPd4mNznyIRNhnkIhNbI3wb0SibW9Kh3t3sY6Pea16SYKCl46qRgF+TWxdfoV/OXk5dpR5Y4RhdD6KbJRSg2KomU2JZV55el+upLaEZ3KrupangYvFdohLkJaxmHJmWLOvOaxb7o6bWESLUF90aqKLe1yDj2SQj6V+0GJIeWNppKRFm8X/ipCJ5nlqhYFx13RfwGGLeXChSayZpX+Ob4Klrk2cspVlJ5dcU2eSXUa5kQZ1eGNThW90THo4plZ+SXN/IIg9N35haXnYdYCCYbwve3o/WbNHpYqe4YWakTBkhjjBmHOMnLIwRnnqOU2ewn905LJ/YGh6X7fboGmgOFOj16fOyneMf1Cx3s2UORmtd77VYzmDN8ioJV95VSTaeFTTJ6SA/5jKfSWBb7Swn3o6DDmFbNe3YpZsrqKVpbObiIYfrppySGBLka+9YXkTsmR298deQCimUpaiYtOhM8q0wkKkS8uHdYeXQ3NcUFiggaKq5a42uL50g562cZmnkeCLevumbXB8maNzdm9oTeSWAWCBVmCAZm1h2alLKsyCbHBWgYyAfGadlyBmn71aWml2gPPUem+Sc5lTg0WQ2TpoqDCtzVyCi8bSoGNsJoiNnnvMpGNcD4wziqO7j5U5j+/gfpKAk164v9mdhMy+p5hioWl9zKSXQIr/dqWxo3o+2EGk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eHRXb549doJxk1NaZoiKg3J5WTlYftmnn65eu3ITaHgnpH5IZWVhn2RhlpGHq5jM/4LAjml+PKIt98LVts6JarG7gr5gqo52VZCJp1R/fzFOUXKkX2J34zWbgqNTarWhNLCqtpNTAXFphTAyJYC3vT6Rb8ahk4uLnlfcS2mmPz9tTn1prrapzqmYiKWlccuJQ1yxf5WGwYBnoGNsnVuZW33LnXF2q5mdXbB2joLdwFjWa8aqkFU3jA5ZhaSnRFyrkJ9KkMOLgpx8dO2OTs2eV2Z+Zpmefp6DhXCThYh1oXJgsHNshTw0ZcVvzpGLemd8cmk1cl6UcZ57qlpYkIhPYXtkfmmXYGOP/1hpll12XZRaf4pNnmd0eKJ7j2SslqlLgKWNl5GTYntHgZRcckqQhoOUqpV3fYd7jYuGb36FZ4t0l4eKqnm+eKeanHe4iYOEZaO0bmZnbb4arXlqhVlYV4mWkqnE/404fHiUjq1kVD9CrtCNVnBPTuBDT3OQV1qJfoyMmrtTUslSTYRazVxSpplhboWRcdKWaHmFm3GbdKWjjaKRFHGsk11zirKUhZGIRml+i4qTgpWrw5FdgmCeom1SrKCSgViHs5hdn5FyoodtYa58UpxDnP95T2w7PlKZc3wssKKiK0nWoGLDk49OU16zMDeTdJ7Opr1WlGWHj/Gcjn5qX2Wul5F2VI1GaEiMUz+uk6Wwf4w6VnidYtRKTXA3ipWZjGG6glWKrn96fE9Za5ibSgmAiiZvjEOOiF5zk1t93GydiX5aYc2RyGdst2uiaVqjd2SXoF5wekq0ez6/UWKgZsxqQpGCgrF5YoCEdKNjPlurVUBCpIStbGM/lLOquf+4XHZbwVFp4GiiQZfozZduio17blpihbKRakmHphdctYJ1jHeNmE1+lkiro4eLmYJquHM5iqFpmbiamX5wuWqcmqhzd4WTlHLe6YzCiYx8ao+Pg3NbftuT2K1+ga9OrnZNk2f/s3Ohy2tlFnGAtDIxnJmqiTOPWnVROlqzHHWXjqaOTZaHioeeu1d3enDPpEmgcojAdlWpc5CrWM6Dh2lvpmMeb1Fhe1KjTFBdSFukaYMkqTIslg4dhb2FuJR+kUivmHHd3HNvc6H1Z1KZmldx00kldWZ3qmTjwVX0oJ9znVNtfF7Bd6NXaW+rT2O1YFlKepp+aG4whFNkp9m9cYQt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vHrniYt/hoRZjo96WGJPb3iXtFmSWmtdgGWniYUvRZlrasPmbadrZ6B+WsdqsblwXHmIM12Bk+levJqPaqq4lIqmUGV0aWFCa4GGkIqhXpRgfmpfqUwnfGR0blA3hZJKhWMvk4Smyp98kKNdgWg4o4ZgrGK7mVlegf9WaJqaQplewFBqfZzLSMa9eBc3PlNmRJite7WBllhyZrd/grjbfoJyVrxpzCiJZXuLznV9dZeJaXicfGZWeXCVU6Vyg6G6YFGPvl2BZrIBnEVosqxaQzlbd4JywaBZTGleiF5uZbxFsyPHc1mArWJvgYW/un5wttSggq5l25uNHJCEaSlhRFc6X0+Fc3TFb4u/wHiDSLC0oYFvjKeR4p9KkLWnf2uBk0FhZnuNKVeLaHV3XGWuyVSEe1hJoqqvSbVfuHThZqWei4lespCQXDveYol4j0t9lbuNapX/Koi/WMV3ssm/mY+BN3K3dXl3SWl7gu2Ch5ywlltsQVU5r8SvjER1XNG7ZJ9dS5cfhsZGMW+st4qoR3Q8Qn2+TFtymJdxm1obWIahh128o8ZaRrZojnR5OairpC5C8WtvvQGDfWpjz8pOV3Jig+vKU3NJiNCifm1bhq3ktH7eiyjrI4OXdmSbp1EcV6eRY7Jgc7lYk4l0eNKjrXxBardfhIidmG/gfh494bSuY5PPiouATqJ046Lqho+VzUxsalNcjC1LgNmbaC2UvV9/xIXVwGJ3jKaVX7V1256ejo1utXqGpcNrjLB/4v/BTopSVcWCP4c/c3hKn72qcXR/v4uNcVSvglhAqSpMc7lXVIR7LVhO0XzRuHiFilyUmZ+ajbvBnIA6oaKSyICcXJWceWtwWrxmoHhOj4k6S32OmF1ILnWPeHw5hZGmyF8mf0+MVU+VY1/nbjmMyHrrZKKJuc5wb4VQYJIuZJzQV3GVjoV9rXiGZUZjyTp5oyCuh5SvjzN0n5SLYpCw/5Jread2foBdPn6TnHfLi8KPYKFiuFVyi4I/q123aq2BT8CpUZeqTbfES6eHq2ymfnamlaiNGIJWdHmMVllSwNu5ujSbaEZUnHixvH1WbIx/Iq+FXyTWvGIHtlmfbHVSq5Zld8CudW2tbceGXnmGmI6EcLafnOGyZ5U9wGVlp4kdgqDtAZFCxX2WaHWBj4Q+1Zc/rnfIi3ybhVjL05ikj4+Li9mHR2O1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e1ObgmOFqnJngq2bo/9nr3xuYmdknn+2WHqw2LOMa5a3qU2FYZpyXmtrgUqQ3lXbXV9+VXullpeOQKJzooN1hbejdmiUmZeGc3hqhGx1iGt3o2ABhKJ3fJNtXNqBiGtsgaSqnFhWfbRLnaS2V2FoaXN4e35rd2eSqMqMoXuAhW6BoD5ipmNmZ1Z/qo10yVOZb2l+hX6Qr8FuUZqtioWSiJdqik07d6d1YVYwv5mUyqWrg2ksqG+MjYZtObeZdne0a5FRY6pdz5dyk1tRonR1lHSEcFiseot0ZF2CPVyjmXBfZYDX2TtIuVVobLZ1h1t4Vl03ql1wgotVSWK/uXGChIJjZkmoi3KDkYliw4V7rYeNqMRylf+xP4qZhnFYZDatXIJjiWdPQV3DMIZMeX1ktoWOWrpUyYCRlLF+QJ2agkJrTq9jOk+AR2XVfFZWnmBndnCKpaKbPsc7cqM3aHCSx2SpcM+ZiFhpqo1rm6YqsW9oaqKZopZGi3rFUYSBoqDO0XyTeY542JGuAYKOa1S4ZnQuMKNTN5U6lIUdY07VT5OEOoSFda+VvIaftXqyb15Sk2SWom56j8uTc2CEXm3/ipKxfWWpcoN4VoLjlx5ab3erT1e2Y2oTqoNceZuhV6Z9klW3an7EicBPuViEoXJ3dHhgyMFFPmJvWlChnZeduXBYDGJ3aI1ii553LZrASI5/R3J9olyCJmxnoECcNq08OpOcipDJp5iYyIWDXnOxRl+PitEzzamuq/OIenWynP+GeIxmiMJ2f7pyUX64fo6c3lV7rTK7h6l8blxGcK5rgYutZo32n3+Yp5eKZ5tsU2mmTY/ZrWqSRY1QgIOTgZpohWTqlH2nyV5GhR9ZV0GAxLNBoI+zlONHrXy9cSGcqoigdJSNgk+AiJFrbZVuUm+AoqKMOG26OcpYvHJ8d4Hb/5yAg3d4g7CI0VSod6hyY3RjeFfFilaZXdPHmW2YZqLUYmqFnZA6ho++U4CIzVeYiVxkg/5pf3ObsOLHyi09i12moDR/tIhbdak+b6N5il96YI5fQWixWFmFTmXBVYVZkXBayaemiaKk4LWa7YlsBp5hFH8OxbOealedtIVWuF5erUFo1aWXi31njMxpWX5ebrxIcs2Rw0prqZgegBZZptaXN6KVqcXeiKZol12dN6GghmCdVcvY4zWGNcpNyFx2jYOXfYsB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iWFvso9IrIFgeopwxmyHeZWNa7h3rpqOVXuAp2h9mH6yYXyjql5fKIx8lIWSnF2ToXSDhEBrhkhZjZaronKZdp6mplSNR5WZZKRnfYtppFxza5BSwGNrn3hUqrOhi5SDoH1uU3ttY3hMeoCIZJGlhpYxab6ti0T/sJJ6YGyNY6hHk2qCUpTHfXNEWlSQZfd0cXydYVKbkD5pnHGHg3dx5qCSj3R/c494lHGfX4+ddYSIhn+fVa+bapVmY2+PvnZcsZZKqVVzmnh2wmCTVHaSAWxbkqOHaH9YcIp9cJeOhZSRf3FgRImImZmFkERie2mLZJY6VJWAUrx1o1uqXWSLfmqLnHN1TGFTkHCFZppvgZLhbXm0Xm+ag3SYgXmupIeCe2SWda5/ammeg0KVpo5nvqeRZRWQkTtMfYhjUfO0IHNlxbFkhJuexGWxAYx6opHnkJOdhmKNbptufWZPcYJ+jnqicdR2kGqXcIRZaHKHrsNUu4yXgplMs45tR4N9sXGOVpPLh258hqadavavTFRWaHKyqn6If6a6oal9rVhpm8FnRIBkXFrCRoNfnHBYmLFxW4uWfnhxj4SWbZdWYP9Oj8aGVFdXdqefeWtVf3WpVpaBfJpYjGOapUaGb3w9iJWOpaqElmJkdHOoh41iaoRls5IpboNmol59S3l/b3OAb6ZFrHWpfoVaun2dt6F0WFCqnpEir3VzaIUcvKCNkWtqIEatT1K4WlJajbpUlE6WapAiYhyclJdgnWq5tntviIV7boh9m4mRZU1rrnKbSH5oJKfPbZ9Ei6WC3KoeN3dgw5CZSr2Aspqr1aGWe3luYVt7iE+2m2c0mqK6fs6VtH3FL08jyoF8WLXRYIST0KpVs5b/sISNSlA3fEWc44NrZ63sel6phjxaqGYBqERZHyx/wXHT+lyKgoaLvZ22I26OhFesmmuczovOeXSI521EvIYygjzCkdjFyLvEejkrt7ucXoBpV52JoVr9MtJYxC5FTnO8kJhibMVJRqRUN31+qZFSk9tobSXdfXZn81RLSe4ma5/NujGeW32RTWe/knJYU1mksnxpcIl+kJVoraB4MZ6Idoc4dN6KcGCdjSyOc2RtTpZnTMtxQnyQJWE18HSIWZaWdKad559umIFBhHl/olZxVlVso2q0mpJOfSdCTnCGqrymvEL/e2h5WYKzk3CQmoiKZo1mc4hFccOLora1VGxKWISWkVKRe3lve5iUqolTs3GzeHqIoa+dMnrQRZydWHuchbtkx5uIi3p9dYtYfZV9hLSJQV55oyme/025ZNJft56zqZQ2aaWUmojbkYNmVkylliSGXnZmX5ebba6FU7mZnj3Ss7xdqIiUGkxgsFWzsF5IjIIokn1fV29bceOMemdzoqFlRIN7hCezzk+dgZ26v8BPgVc5gz+BYEFeUKtog3mKU49xe3mHh3elaEXFfHxjgX6Zj0x8aWxgha2Tf0xIcrZdofF1f7GwelO+abqpil2ZgDVOf3I4NpOLlYRZZIdLEz1Cl6VEjnGBNHKVyLF6WlOer7WfdlmUXbf/d5V/jo9kfux0fWVBjmaJzkh2lGtuUrWkpVeEnVA/yVtwXqmBPkm7Oam+UeKSXZRNmL6nQ66hunugeoadvxpjnbjLpMaSdaPCjJPGmMajNolYWQGrlJ2XbSmKkYNiu6KVmnpYoKKTdOCeL1iUoSNphJiIpVtknVurbrSQZK6hhWWSWI+m7yaYl75Fp5OJgqqSaaumdHhI571VMRqMuWx0WEfdqHqefZWPaU+ndn2Psr3PsIiYo2KrioekZrqOlpZbpnZWp6GLlo1WvJdgE4Cwy7KBfoBfZpe6GOD/33PuKn0lg6CXnD2Ldzer5xCOKKyQqLmRiZN/e6/Ai2awyX+YbU6hqoKJuHiC+6i4yD7EmpCLcZPiqm+0a65TPnDKgq9hxXxwIoVul5U7mYGHVGZwqGlwj1GYnjwVuPZocltTm3icVnmiaE2PyyKnk+mZfnrUgSudzEF0iWGkWZuQkKuOtnltdVWGm6WVjwGPlWxVdo7CpFCqupQ0kmsmqctyVnhDynuRtpiwpX6KaGahdr9FXFBmzFQQljxYWS+c37PMb0FlwVBbmtLXMpBjlYyLRClsAbVBkqGodoiKnKvyq9KPNUOOoPJPM7CLt3idrUqeVU2Lh31LYX1zgTh3trGyxX6CgKbNa7V7cJTSkT6ytYBMaYONvJVBioHDp5yDgmZQ4zuYa6JNaYm1oYl8I3t7kZZ0Z7RmosL/6F5zGnSAt2KcPnh9yz8/hGmS1ns4qIuZhGwrm26iPECqTrrPyW92XouUq4bdco1Pi4nw6yKsdGN561Smd6m6S5GLfJahXWmVXz50TjwwelA8mU5uPlOxv89OiJk9qbCMh7qkQXd7rsiZYZZhvHanO3lel+ycUWxlafEcV7tnFatofLncmHB5YJbcl5CMnmBCV2yIwnuN22LOO0uLg10LT4H/h2c7dEqKwG1JpU6+a2yaStccJroyFTBElolTykj0gV6fPchuy4aaql9bqg6Duo53Y4xlsNatjJBJk5x9kEugb1TinxAf3MiQWFdZidFdb3BXFUWeWZbCdZVafIZBODJdUUGdXUCPIc+kXJrWD1OTmDGpKY2BgGFYib1yXGuXZWstVkVbcKGLkkJszbNoXIGpcmZkTr5P6V5qlf80aGW/dp03bFl3bIqqncNTa1h9haZ1Zned1HaeinmpyHFYmqyJk5LMcn2hEmqKdyOik1p8wa2CxV1gdmzbVF9Si7ifMo6BajrVmHOhn6mAgpCTg8C4w16KZS6DaVqi2yOHg2trkVxRmUBkw4rweaSZ04WJYudrXuPWV3CXlCOQYYONdXlkTau7bG1csQZkfoVfd6Fup2oNVpp1055QTD/nmHZabYONAV+D0nbDPKAxdS7EsGncamTwXEe2xVxJpLSJe4qIaFaPdaV1x26stZaq2Z+amEP/FVlcb3xwXJKwbGLbo37zHmXIXk6QljvKWqBgooyJeuaLWXiaTKunp9egd32TXGQ0Jn0leHqFP2HOgRF0CnlUbXSITW7Bh7xGZpPVoli3brhqdUxSO6ScuYP6pkSwfzlykYxSwnuWi2h+gLiguH6raZNnWnGbfraSZpSDmlx4hn6jaayGfJE6a8FndcOko2tNjH1xlnHK/72Kwp+EonWcjnNtzG5RTmaOpneUcKZ1ireNsY6RlYqRaz6DY4VAhYGJjEO0jJl4nJ6ORmJrco5OgmFbbHZeoIJ7dm+FnI17bJq5fJKDpz+flJLIXpd3fqK0Z5JqipRrXb5wR1lRNYRuS4piQJx/g3R/rpeSaLG1WRphvGVTMr6GtXRwoJJ80W/LAd7Bb3NzoT99V8jXkqBghMkpg02fy3JVb4NcenBeYEWF945miYmuoyyCbm+IaFSE5oJ3FDJvhJ7Ld4FvdXJ0QGQii2lozoKGMqKKPc9Kog56p4Kfj3UNjbFnmOmfoXuBqS9elXarjFVNTFSVaVlso6E9tmzVaJOBsHthbIdynSfFpfCvpW3JVX4TeTisj2BpsodpAp5HgoL6l6yfXIzQZf/1jrNyZRhnrokpiWinRpVTskCVupBJp6tw456s3YnBns2hhKCleIjtaNeHwQGiWVyK1JdAfVWvrZZMUEuA3FdHgprAjHd/qMiRRmG2VGx4dXcutnJnlnRudopoZ4hYbYyLvVUnb1aAbUN/eqaonotqcUK0iJhqo51UjX9UaKBvcqSwhnoxfYZ8r7O6Q41errB5hY2NVzJwB4WWWMSbkpqWe32PrnJgsqqCeYBosGExeIyUbH2DVIeRc6OGWWlucqRUi26agXSJhKVylnhdlEB+iIGIW55FepyPen9fjopkcJh8l2wmpGuBfWytSnF8hIx3XadGX6RsX0eleWxvbVxaoEaBPY9Pj3Kjk21arXmadVVdeGyeU26SdJZ4/12FinGCiUimvHU/U159Y7mDTXA9isJ0E89xbWSJ0VCHjZKu/1eSjUp6XYZ2aDhAY5BxWWiIx56jUOS9bFmN3paQxYZMnmeZoESTf5Bx84qBl2FDj52CfjgbeXq2hIRmq5Zwo1hzVkOjWmBwclqup5F4gJwQS5aRUH51kiJbjXd+bZ1+bpVV76NjxrO5pYzEVViol8OvnYencFxs5zqCZ5weo52V0InBbPlRt7awdofbbbJANz2O5ZCEgrJggolzI4Saqmw3q2GooESLt3GrnJWacV6CcpWhUm2r/4Vdb4qAYbTMiybZeryZqFuBcbA9ZseQpajCm41vW5hoXZugfzFslES665tbxHY6dGiyqHbvp6TLP2tnZcmtWiRlNkOEXzR7VrfPwFxNgcJ+nHXUt4Ixb7C+dApZSaGY13CysHVqaX14cWOGqYvwtCzZzFJzdaJvbGyia1mDwo6mTH6bN7CHk6J5vFQ7o5RltKOAfY3Zj2k4o6prH6tOpaBvDYlr/628WZuOJ0RSiaY2S7j/uqcMazNnoZdzr5xrsDs3Yl15IpmiaGWHM8uce2+mNFguW29zV3BIUaRGTFt/iVdsTnjqioWAXpzEfG6IkadZmXDWZHcejNSD1qY2dLE1loeqRZCiao3sao9LYU0Ihmqnd0+Vf7OdPZGTTr5jg3xZeI5qeIHTuot7aIGrW+2FlpKWVIZ+tZFKoY+BVWLNkJSPvsqFmKmcV0ORqI2gbnl/dJmjmmjGeFjKs4uinWxfr4xTcI15pj8lkhZXfP+pSoCYU6ZiX6rAXIZforZVsGF2kJOVa2aqlldRg5WVgUl7T75eocutpGmZrGh9eX9OdTqojmxvqK1miJBhfH5ZkYTPmJ7E/yVVZjqaeFtwY4u2io7Vk3SNYHvAe4tygGJ7whVwXMS+l99HrdB/nk2VlsDPdnRkWEuAP8Kqo2iCT1vUr4R6mn57H3GuU2C/UcSX3Hzlg2OXYLKuFKkwVdRfVYy+xZCda4almPSTyYRwiYiTkB2ErnCRwJRygH2HU3+JWrSBhSRBg026VGGOen2rasdlfIWgjH5deG9qccSVm4LODmtVXVZR1H9ol4eXKpeThG6ZSolyiXqoi4/FWZW2Z8OwZ9ussZRWcZ2ObkhkP2i4qoEZGmqilW+ZjIjt43WFWJdci6gyaVV1MaF9b5//b2M9ZZe4V5hHc4xvi7OVah9ih8DV5091inlLadlsmj50TFila0yQAbo8hV6pkrN+HnuMJRRgq1HFeKZzqVOVtzZys1+Ff6FMV4I1PXfnRUqojJhNkodwg0JGRqmraUeAYVSdRFa0a4qQaqOVnjhWPWGvvAlNO6eIbTLglD0amlwJUXzC02p1aJNSS51CkgFYVGuHdIuEVnCMRcyEVT+AdUiyUjh0Z7LbyElYsIykUlJ3THSu1YGcmYJIUjWQcWpjdZ+gnZRse3mKVY7CoqKHtFG10kFfkllact95c11zjYOUrVQyVap4qFCsmrx4s96Hi7iloIlrn12nlHKeSmqEhGlomqiag1ZUdW1+b64xyJjPe61frE54REuocaa9rn96qb9qmPerr8aq3UYoE3iti6JRa526nf9Od1t7esQ8k4Tgxy5hrJ+Zr6vWn5s8SbFvdYVJQVmoYp0tgnWKTKOVztGngJVnR1etnZSZgF+ldGllZ5t3dWy0wqS2gJWWxKS1UZnOfHx5l4rSmadALshxqGS4K62TbIKYScquqTmjeGE2eP+NHX+DiaFHkURMh9dhR8kvsrFRgUGOc3xhdsB22USj39C7fcCooHKGppCKeks2h2ZOhVBihKVPUIRrXI9Xn8GASk55iC3Sla+VpJHCtWGWMol4WJWBxIXBVV6FJF9rZ796nplmga6ExWeiRHQ5W2qCXK5ISZqgqGOHhGOBoJ20T31qs5eFdIEaT8/ifHxnz218enJfbp1o/4ZBp2t0l1CZrq5wgCB+j5c/dXLhh7FWgaRoS6aggYGGVEiRcmK4ma+2mmLZlKBglVmJgXF+TWphmkBLU4aASU6Yl5yLdK6npXqgn32DdHSmgna7UnuKm/9roqw9aXlblae0pHaAqZm3WrzKgiSwnWeoNGdzeV/GeTTDuKyigYFXh0+ioEKDn6d5IZCqkWyYTXp8o5TOixCFaXWeWmWOgz10OniRjm97XJ64elmAmnVqcEPRY0GFpJZCiEiuqJ97rbZpjGipmjh8fK0vc2vkob+cj3CMYm4Bd3yyUGhhb1+DW51yaYCpu4WMlpBFyn5Tlaxwe0SZZIGIfZxYnFJ6iUc9qpxhrrRQhpWtdG9XcUtPmZ15pY/DhYqSX5SkTkSwUCxq5n+MYlqmlYK+Q1uEi3BgYkSKkFukwbR5dKaNl2xidNdzhpxoZaJYepmIhYBWmYm9eaRijX26hktsqH+C6ldOWJmTkkGLcm/Tt4aBqm5hpYeQi58+c0GFwYl6paN0hm+XhXBbmE0va86YamCZm5KRakhYaYo3QGg4bFOAdW1LvC6ol7VwSWHCiUF4hWJ5gXOASLxwAYCpU1k+Q5PJgqKP4HyUVHp7oHuCVD+XUp+QdI1/np5Yb3ehT4aJjKOWmnx6e3hwjJ+FaZKO/2VwXY5viY13nFGDppuWZcmHr4V6sGpZX39CcCyNdEx+j2dzXKVxspp2c3+ApKJsm228eYWrPyZqWpGQg694lY1eVHpdnX/FcHTFiEiZYIZQtYJUjYJvbnk8k31yaqKgRFeOY2txQIZCloeGaKCaWqfivXODjq62K7GC13YucCX8JJgpjEejYpqvIexjm7huR2pqir/qXYuIslORUoByRD+pbjOccI5cumaHvleSd4N4nIXgOGF9inn/16iAY4V+VbuJbGdElzvJrKSGgW9EN9uikhlCNlmmY6fRf2edp5RzYCteqCi6Yo9iicJYppJsk6BdQ6mOg61Sg2mXpMd4pYzITVx9PT+FpVFNbpHLjXuHZWG0VYBZzH88cECbKbg9n3BoSpyNmXyfZHxqyoFqS1ie/1xwq5optTxZVo5mlHl/o3iEhY13l3NqTbOggohzsE9sZXCKcJtXYV5JR5CfQlN6UZefeX+dgRdETl/UX7mFbENodERtb25KQq1tx59pZhBprysxmJ9Yh4pwDJttwLKEk3J1ioSEaz5jcqgrlENjp6t4k3acUKw+esBxZod4W3Bgbp2reuWggARrmp7UMH1nXMZtZkEuTpyUZNqk1H1JS3RVXUZiqMSvnjn/jpd+cAVvMnesv424kC19Z0ySyUh5spxhsH2HcIdospFSgEhrTbNhl350g3110mdGompzip5inZiXeI7JjYtnxT55k5hwfbxgOIFuWnWSrnVYb3iVgJxfsniPj4Zuqf+HmoyvVnWQbH+wqJ2rgTasimFbc6BWP8G5kVligHCNX3J+h3F6XjtfWZdylaGOhJ6UdoBzR4OJdLaNRIdGlZ60XYdoXOyUeKvHc35ygJHLrn9ugY50esRhkIG2oqxRk1x0Wnylrn+qsWtjc0drlM5MqXl5zIqCckf/kFKNZH5vaF6df2eRlFeJiMVy2ptdPIJ8WkubPoKHvnR64otZYK+bfE2XdmJfrpFbnbKWhXdHh3dKq4uLe4q1FjWvmWqhqS60OYmJQbqJkKGVXJFOl9w8ubCLhNhWbJOfUm2BUG3JU5qJi6tinoOVQ5CQUkeTgjk8yp6rnYiBWC9Sss5vbZBDZaazkn6jHspm3HJvaHlasl15kUjDbmr/wts0inG+XpSKYH+BhrOIOTazak6Ts4mPhXGOamammFuCfW+Si5x+Vodfm5CNAYJslIJYinNfaoV3tX0zUp9aQchKl75fmo91jXBbsJK8sJh3Qnqpmp+xl49AVp1vYoB3j4aAwKiJXW1hXUmTn6jntJTnf0hhPomZaKOadW19i2GXal9pe4CHsGVam3mVZISSvoxplZqcmiqmsGxYwoQopnuIl4jNpWiPvA5hXVXdZXzAl5GDu0hJAXSBs4J+aYpPIVLJr5uGrJWGeYrbpsxfxzRleqZ/yGNEOJzQozt/amD8SJwrbXB7PZl/oLlrSvF0Yn5rcUpzoaRso91tiz6KW4JeN76LU3iBsC7PTV7H1Yq2en5JpV6EXom9e5poWUaRj3Y+O4RnN4WHm7JkmLCLdXBRaj9jKnJeAbqrfiiMnWhMd1KBZHOfsiat0rpzcI51elqhpZ90lHZsayqVMK5abraNcWp2XiRZcKVbeYGuWpW4m45nXYBaioiih3WNdVGIfLGOlaOfW4mOuWV2Wol6m6WVlWFWxaxHO8Z6mJiKsFBQinQjZk61b3u9co3SO4+2c9yYFIflT5tvxlz5T34WsITNXIJfmISv1FZcaq9foC85tRr3cW66j3t+llhbldAynHBmU7tBs3HeiG+ks5SHAR+qk65MV1uBL4yXhp1VMHhAaGDNNTtTqT/QwWmrXKyOCXdndHmejmCJdZOljWl3zprgb417lIZxjVRXgVuRqktojIBjQUt4PnaEomuUhF1lXoeqeHC5fVqSmGnBjoR0d2xycnSQe3uXdm2RXVmfm0z/VZBToMqecGNdo5avipSPYbuIfIlpXolvh3GFdHGGhFFjknd/gXDN5H2GiZZYfoSAbZZeV7GYjGlqorS6L20/KX+PWmuWmG1YlZ6ub0U/s3XIpoaKwZhP4nWLlplSmDLTV4ZzvJC7qlBcdD9pbYN/RUZHuJ9duR5gmG5zRWybeKFn/7tCcpJzi2Z3kGY5WJt2kGGSzb1cU2idI0m/J2JXpatOXKhniV9zgleYcaluw3N4xHEBfYAycMBdYJi1O7pflYMluKmdiVaQcHXr02eUZbS4fW6kS5Dygyd8qKeTgF+hf4KYwmBnXcjhfMpTi8FLP0eudp+LXKbhsT8wfNdlaLpWzn6CyIVbw2V02dlb1q52zZN4wGF7RXrOg6m1UFFTd9dqkbJbbKSYjpp/dn+tbKUuPm/ypmKNlK6rgqF6k2CRn+rnpHs1l12VaJj8rYH/Pr6SW4yafEcebZFyaIF4YL9ppkacpIJbhz2WtIxtr3FV0OSvs4iaPKBdh2lth4cUYYOvb2zJdDCuj7ehq1hzWJy4ep5vQ4ifVKSzh2anlm1gm48vo2GSWKuGPo/CrMKIXwuDVYVmaEtdqIib12YytVyksznibCtIUEOGmd+YcmMBXaSyZ4N3hj2KU3afdoQ6pnJfa2CqY2dqkZ9uxbuAtFyOuGuebXRzTnyOsZu0iGNPf9hyXH5YaohjmDaBcWOwdJ2EkHh+bE+SbcpBvbN8a0ZqalpFaH9vgGkzl690m2xvkp6JhII/nFpgYIqhbrSDgnSWh6xoZ4V/eo3bjpFtdImWhpWMdEN8ocB4Y5CVWip4cW2mdZ+EjpzAra1UcJWChF2wfmxibIR/eIBgboZmeG+ZeHqOXnSNdJaSap1VaImmotp7AYlxgMeQpYZ7d4WVU7uGqJqOg4FCTrZ/X2lEvWiwUpKgmsxxf6pvoGx5dXaDjLKWcKC/kV+Heqisg5o234xQloeEhISEinvRMFh2cn2Xm3afWIlfx1HBlqdqdnmlcLeMsIOKTaS3jGxixXM/oS1nSo1kM2OZ35HcYJlxLjmjoaVohmF9UK9MUn1eAVB4noKK4cqbDbOHY3eYq1g9PJeO2piTlV6uqaqQM2t6zKxzUoWC1m9sc6dqXX6CcGyGM3eaKbiUgm9nrZRvTKN4zYlVWGytjlbDb05khI6ceGSDfmpmd0xugoRncGjmUk7HscSPjXABX02FsOVvesNzzp2Gmll0lylR3V5hi1+AlEuglnWVc6WynzpucIyGlz6gqbRjskvq54L/YttEnR1012Jbh7x4Ro6lTZDCYbZtp4lconU8rmeHp6FJmXw+2CRrjJtLC3qj2XEje1uhfImL+TVepUmPLMTLgaqdlcyHfEJ8nvLATV+4DTqxg5Rhmm+ckW+te7P+X3uwdJswqT6VnlGiXpBZVLpnZ2yKykihQIFViemjm1m2q6SdqxpdjXB2W3hMXH+TGU4priSGgWhKOROKs+JjkqSteoVkt6mTDG15elKAXHdiNpWLN6Fpf1Wtif92ba1b1KF5Vj94xDV1lJZ9fZSXjoxBfqCOdpu2k8FSaZR0uY4NQ1R9ZGTKi9VdlpG2jUdhUX6Eqp53U0ZQdnOEKVprvc9WpieNg152S5vHm29eoKSMjrySe49rb1JyQq08uHZRvWreeH6AVCmOWWs3wKGqaqWBXqp6cgKxooVuxXJyVW2yVI2AZmKHPDKRq4CPg32rPyhKjnKjeYdtuRwWxf+heYJacJJcjYHhaJhqvXXKibVTkE5BjaevQoqVhQqV2K93iWk2VovCkliAXnqOfUp8UJVTw0i3spiLYMFwl3XcN/9Uak2ib8DRtZ6TgoRH1INbodtoP6p+1YaWlS7kz69Up09ulbecZTKfVXUuflxKrkuqjzpMRWyZq6w7kq60gl9FOa9YTXJpf1h7s6ZSsGdogWVdWGKRVJpZhZ5ZUFheQFrHisuFiWOhaGM/hXCVa16UhXRcZgFrjXaufINujXKAnY2IqUN+RUUxWY99Z0BvZ5WbtnqKlJB+VnQ8goRioHOla5NxLH2wUaKVcbNtxG1cckiJd4TFZ297rWKDlVXIj32fh22kWmieiMmIfkN933CadKBfendbVnOXdoyUfKlQXMNxb5RbPKJxjlYpeGqKWJ97VZ5gcZdbXFrGmz6Sk/41tLtIhYjCU26vLLdEYpdYhk1GnliTRP9iZ3+sTZlX1sRbZpI1kohScZdnezXDiKGOcKxvqrZqeHWIm3mfX2+SZ11ho3ebnnOdaoBWnq+TG342VaCyf2tFjYJfqJJ+O59z/0yks1V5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creSoZqVOY1yW6VtlYTPUmhIgF1FW39bdJNZV6HIfpKWgv96nUxk5YlGFJ/Cb0pdimx2pm5Wtk9tksKm7JKqor5gwGuOj7Cyf6dF65VnjC4+m1TgjNBxjt6rn3eZWhObh32yd41Ry22fg75GgIdDXmeYnll1T59vKEKkL8ux+FdpoqkxgHaSQISKsLNImnfXNcTrtWZ+gGKlW5xVbmyObci6jIiDJAHVn/i236Z2vHBof2q4Qqq2aoiNd159VEGZMzrBn39YupY2d5WxMTmTbpSgg2p+oVd6RK+r2LCHtXqKSEptQ6enOhR8OnfQcm6RVFGGsVUzrrBmqqKDon9af1iKYHOLSQeUoGiygYNpc6JSJndNiJuFoWqiLKpXdb+0m4NzNruWLoJ0ZYupb6uA6c2ymVSwSE1Fsr00lZxJpmZle8ZBp6mBYpxXV8F4n14BnI09emGKu61WhGheluRtnHNPtz5RcnV5dKZdcEuLeEFQa3VjdqFcjHuvdFuSrVWQR4ySg32SFK9UiHx0Mo5IeuhJjF+LuaFnl5KIi5KaYnOkT1bLdrReRqJ7wEO/SVSDl1iI/0HCaaNjhpgWaWh8q5GBgL2PvbaMnJvOf4Y6eNmOh4Wzez5ijIBkjNhnPIe2a6ygnUyDqpChtGdEUKVwUUKHc0ifnWd5gc6aRnZbYwh8f0x7vlyJm413IbtiYoo+Rnl4SRUzRz4lYWt9iSBiiZCZPpzLh5ecpUyRNsRQylxUX2o9yDyUP3FA0Fx2hmTsjRtwp5lFU3Wlj3mKqayollbH2XDRoZeJkHVEvWaWyP9iiHKwy1ylacSIinyoiJSBfYzQVE2BoLdmba29d4WCVVCZOC2PqNV7hUF9VIxzmWhJRF+fqESXa3qGUD26Xq35opBWR3pyuE1gg6Z9Xll0gWFUpkOJmJrNSXlqUZdqrWe2TWS9d1qlRb/NuHh/e3f/aZFqtFdui6X2jnGRYqLHqHxjxJV+TGuDhHyPinSJp08+XkVS3F1cWIdlfJbUynJigFKzOVBj166mmJhYc1ZVbVSdQoima4VbZLhjuDp6W71xPLwvfXyDeoKmVIR05JkrZXVCS4mCW3UTb48eqzR1SHMzUqeU/4q0yp5UR4Eyr8pJeTEldlxchoiK11qKR3iFfcdbjrRBkXh4X8nIRn6Ig6Orh4c0ga14oaEkY4OWno20OH1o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rJhyn7eIjcV4hLBq/6Iirch2P5uWZkmNgqSWioFtuUaE1ceOiTc1cUC7w4mBl2ymn5R7gsN7UE+2kj9wakmPaIifRYVNrY2tRJCOtUqMlE2PjFyNip6Mh3ZSm/8ha2l2O118KHKWqYqVi5LWfItfVXV6iJ53qEiUo8dhb2KOtYyEnaJWZp1peXhPdGJxpdKDa8Chn4OXamTCl2CCv6VggmfULqRrj4u7om6ehZSWhY+tXXaXfjGRW4Vzjntuh3WnY8GLe0qYNTZaXr1juE6hX5Cdoi5fYWosL5NxsZG2pJaZjIapX4OnX250aVCYh3OVYldw4sP/aUqAZV+ANmdYlUV2VZ4/d4NOamumXpN1wM2QrVq0YoyLyn2wlWK3gMJYTldiPoihcF9jR5Z+oqa4eZ2ZoHQrfV+Hmn2cn46DUM1PtXpur2yOUExmmVJUUpqDxEdvr75pmoiIjLSNcH56e1eYrTl4aZGXjJmww7KMadOaM57hfV1ytZuzgWdmd1tGiRhTT3Z3hnx2ucBwyVN1kaJU7IvFrVNntGI4cJxJkm3JSuuYddgrtaZZg62EN4L/Z6ZNfm2K71+TbHSj0I0305Vym1SGc2l+TElGYZt+TYsFATpdR5urRnJ0slmCnVJZl1ZzfohpcJl4ICLEk6GzU3Qlt7JFMkBgP5FXbZ/amZXrhEO6K1BRHeC+MXjSgARwTGakcpOPRqNNZX5acHhaP1dWNbNUVyl3RbalypE5q3nWFWB9orZ2WJ8jkZSUVKCLzU92ibPSij+JhTu0nhZ7X4GcX5932P9hlpa9gmBedIGcd5qod4OMd3pfRXe3cUN/TnB4aJ+vh2pTZFaviH2yOmiEjIKferVpj3Fvk7GFbLxmbXFEmX5yhJ5SwXRze2uarJ+BWHeJd3Jdw4mGWIWQ2I29gsC+eneOZ15prNluvmlU4TSOkl50i4eBNHutaUW5ZWLZrZ3Ne5bIm5m4gqGVTpZh519hboGpj3uH2ZaMaUS6f3+NlpMxVk+811OHmJlgdcymWEdbY7mqW8KzsJEpcxlndNdfhUSQxqIsUbJOXjZqup10e5p9M56Vb1ppf1gpRlKpnkdqSLaUAVKElnx6uUuPVZg8spReTVZqj5zKfayYUnxHeI2EoWyucFlmTqk7eIhVpZ5odajZe6+c1qwosDySZYaDkXR3lHePiEOVWoqDgmt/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hkufq241NENvsGKobaIYgq6GoHxJZrNzRHOriKpYoIKmS6akXqF2mJiGXn+vk1+miRFXeGdGiWtoQ1x+rZqViIdvMsOEbl9/S4mib02KqorotGGITY50XnRGcHRtkYN/e22ngKOrWJW+n8eJZVKcXaCnc3uqkDFhjqBKbD2ZkoJ1dp1+XIKKpI3Nj4kviWNyp4mxknped22RYo2NiZaSfblospOOpGtpZaCpAd+fjLywbXFycY2LhZis7MFcmVmO581OXCZQh7uwJluWmNNtsoRSs9B9RfqMJ7kNXYtmCsPWS0/X574jaUZ3ytaxjNKopIVItzBUK8g8d7g+hZ2v4Hh8J2Q2iK8kPXiBwVvjg1Jba3PSp5S1SnPFlMzL1YaQQJwTizJ3AWvQdLAVxqZT7o2R0JHNd1Relt1tkFBYo4W5a1LhopWAxYx4NFLWb6qE4FGNkquMQdk3lZqtQauE27hzhcSMUbeFbYJekptubVWDhXyodIEduY+x/8avj7vBkKl7hIFyOzheoj3cJa9ugZV7So9pq7HScrS9oKuRUl9jmXRvXFRPuaRleFHVo7xtiDebg7V7g1dKyWqVQ7IomWhvI2V6irdkaq/Ja5+Kw4mANo52pQTHtgiVkcI/gNeATmdpP/Scvt95j2akRGOUlM+eb61tRCHNs9skmJF5VvxcdKqsATVSIVWqltDAuY1ebXV9qkyntY71kHFAkUO6u0+EC2yydXx/4rJKCplmVGaLR9HSeJqCdUden4KInW9flWc5UKWDbVlvO0+KdXVzZf91dG10ZIh1vapuaWqalVx9jZ3FxYeWonBlktDEgJWAbVGBXLp9lJ5qrIhSI4WOdKAul5ZxPnVBgV5/mYu3Y3qNlYiWV4OAkV+BfLykp1OkTYBQa3qRmoSKlUOZlHy6jYJs/3Vkbohlc4t/VV9hd4SAia2bh66VZGKbmW+Up4phd2yFokCVbmBWYl1rZ6qQh5hlkpXEgZyKaY6lqGORkIBlZrV9k1yQYI1xmFqCsEaQi4+QmmVbOaOLb5GIkXlwTpF/cotpgXKla3WLs4maZMVvi0tMhWGJwqpjdZCVcm9vmHxwpCFZm16WfWhKi4OMjnyIf5xzVW2GP9eCgqnWj4+Wco5ZmIKEoIygnZFoW4uWVZNX732UdHd4lKtvbYqMeIesnpd2sohEXqd8gpH/Y5eGgIpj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XnkskYiSh9pzSX530kZNsFxQRkO8g26srVaVsYWmlsCCinV0fkaLgV1WS2p8kWeixofDhlfSvHKTIxRdf4BEq4b4zauD0ZlYhoYzkL2CtJevu90BdjS0b1TJpU9LRB+DGp5mZWxgaK296GdJbmF/bKaafZWQQMV40GvmaFJUw4iUQ4Cidk/GpEXTGzy9X5CUI3iHpaNwaGt/SGqUokt/UbPPizWkPWRdgTWcToeLkoZGqkqDnH6ci643kJIxWG+PeBBTSYEsSjtWQdh4AcmljtS3ymWM7I9ddpm0iMpWTmtwXnXpXoqAm3NmVsF4R1nvb1YHx5QsJGjAkoYx0cJNx4lmMqRnh3xkUwsxyJ+iNIycwaDlqaJ3gkXAa2Vmfqa3r+aLj1BVf1sRylAbAWE8QWurUgmtiIWexIVnhTRyoXRnikZ+spBhfECYT36kZqiEmEGdgZSFqkSDaauForatYpk5ro6lho+oMbdgUcqcymqtrq+cbiFyfW45nHyIKZaNUmJnae3Fjz6WvmXMMH1+dmls0YlXSb5exlrji0NcedpkbIeeuc2ejH9JcKugbEhxqnCji3S2h6OCiKN7tGNxqHKas3OPNC1teKOhjFVAerZUhla4mXeAins3cKFDeqtugUhsMZcqhG2ze1hWIOVQPlbTaICkzpWQ/6mrVl+Hr3R90qmerztOmpNzjHR1n7OBkmVuiWaju3FtzHJ9bDqbdS5tYk7Ako3Z7dJsXHp/gOaKaU2ZnWSZi4h9gDexRj+FgJjOdeZ2sTqhyMZkebtpk5CeXJF1VGKEXWNogsm0LXnUcmJjuT2BPEKYE2NDen9dk1mrpINpsx+hdX6LnmM3VJ2QcoKglr63N7xFlisBrYCshIp71byAXG2CQYWZay7ohE1pmafefZt8PLNLdVBsqcaYRiSp8F6KVy5324a0oHikg90woqBOas+mopWIfZdBnSY19aDSzcyUtZJ3cZSKr9ej4gGIrHZjutE1ZKSw4+F5ZcJo0mKHcMWixaAybMRvdIdknM3ZdKjPTqmEY54FqavCbj4fdamheG5KUx5qMkl6jr9vYptwOLtlplt5XBh5IVZUso6ChWObeoco4oyEh0mIXVSQcpfUk2/SlIGZioZwdHteyFxDSLV6XzzHp3eMzVCUVJi+qU6g3TSWhYJjw1uGcoxfGj7mTJ41WDVThqIyh5NfdX37rf7/nQijo7dfgoZ0kenWaE3EQ1O1WV5eTUyPia+FfmJ4kqGNbHq1v1aeRqJgKVp/iH2euH9i2IV5gn2BqAqlxmSeVYt7amdVcHOvrKlfuF6aUKthdVqzYnuccLxpn5KhikmponqxYEaKajmnkT64YGn/eod8O2p/nHDBiH2rl5Gkd0p0fp2gtXukQVNpxEeakzB3W454S0vvdBNU2128Y7JXdB2NzshujlxYuZC7gKdobAFQGCi7qK3FrIOXtaG3rVpyaJmnt3FBeUJgWZ0vmHKFdZ9v0o2jO4NaxCpZIlg3dlBIXsCWweRFd0OsrjrE+nOhpU2daFBza3OQhGlVbbo8cVzpZZRkqH1DrIZ3u7WRabdabXZ6nY6/lkj/qGlzTYSQTJqFqVmDUHFhbVusnoqUfjRuoLGlM4hGk9Q6nIqewIl+nLPBVbutZELPhrWUqZtaW6LNasl0e23qsJFKbHSLb0ZlVcZSS320pH5soHYwcsWRT1KZxnCbtFWBcZKZj8Geo1LHNs3xYxCXlnnRk4zam9uT]==],
    b = [==[pljttsinq6od1birl+qvtk8vdCmwoNhml10Fulncldt7vjkSijmvlj0qvFoTs2oZmKv2pygJ4mkSoI0NiWozjXkPoFxvg01rpEwmr7j6iMhostmh7Sssqi1ncbdzmG4zbYeztTxoqXiEsjdtqYd2//iRnxrad4kFsYiWmZge0Lf/kao3sJjXvHsPlepdvdjjhSl8mG45iTvlhxp4jPb9mvqIsjkbcBlhujvIi5zll0qmzxzrpsqipI6Cm+mYsC/Qd4czcDd9gQjRfEkGc6gZdBdebedgg0cnahfKfGbshIcRchevd8eDg8ZmgBf3bPbPf5cmcQjoW5dmhfX+g8aobXeQo6bTcJaaaiePdhe9iTdVcvhRZlcFdnXpkVi+atZlcWglbCanbTZhXDg0hGbwWlf7ereecxe9chfSd3evbvbDfDfubYZBbOgsb7jNeVg0d9dNbTgPg3eEiGd1amdhemhFhabGfufvcYbHdwcHb+dkcAdNdwcmfaceiSdUelgze9brdfgcecfcfyfzdZfwjZhZimj+fnd6gCdVj8c3bzdth9fggGdJdeezabg1eCjNc+fAeAgCgIf8edgFfjkCc5eMfBdpjJfKdqcJkTdzfKkEliitf8f1jvgYhFkJgWdbiTfeeOgydnfBb2gGjOkIkEi9hre5gsfakBcTihc3dEdghyh7isgWhqjyhleXjgfCiVdwfzq+i2f6gCaohSjfcbbnc8e5hhgpfQh5fdf3dmi9djj6dQctljdIeMhzc+jsYG7AgAxAKajdghdVXXFTl+bhkUQdQ7YKazOXe3V0gnRRcubYukO0IdVMRuUhRPOXW3LNUWABfsoomXqDQ9lvmp3vXkcaTEgbZaLgi8xVJhjPh6WYfQp2VfY7+1DEaI]==] },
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
