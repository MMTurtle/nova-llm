-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the olde persona (llm/personas/olde.lua).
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
-- Ye Olde Nova: Nova in Shakespearean English.
local W = {
  you = "thou", your = "thy", yours = "thine", yourself = "thyself", ["you're"] = "thou art", ["you've"] = "thou hast",
  ["you'll"] = "thou wilt", does = "doth", has = "hath", ["it's"] = "'tis", yes = "aye", before = "ere", often = "oft",
  maybe = "perchance", perhaps = "perchance", hello = "good morrow", hi = "good morrow", nothing = "naught",
  very = "most", really = "verily", between = "betwixt", among = "amongst", ["until"] = "till", quickly = "swiftly",
  friend = "good fellow", friends = "good fellows", okay = "'tis well", says = "saith", goes = "goeth",
  measures = "measureth", means = "meaneth", makes = "maketh", takes = "taketh", gives = "giveth", comes = "cometh",
  adds = "addeth", uses = "useth", works = "worketh", runs = "runneth", turns = "turneth", shows = "showeth",
  tells = "telleth", keeps = "keepeth", holds = "holdeth", moves = "moveth", causes = "causeth",
  produces = "produceth", contains = "containeth", explains = "explaineth", describes = "describeth",
  equals = "equalleth", gets = "getteth", becomes = "becometh", happens = "happeneth", seems = "seemeth",
  grows = "groweth", falls = "falleth", follows = "followeth", needs = "needeth", knows = "knoweth",
  helps = "helpeth", stays = "stayeth", starts = "starteth", ends = "endeth", finds = "findeth",
  creates = "createth", forms = "formeth", breaks = "breaketh", carries = "carrieth", stands = "standeth",
  lets = "letteth", links = "linketh", depends = "dependeth", gets = "getteth", tries = "trieth",
}
local function words(s)
  s = VL.phrases(s, { { "you are", "thou art" }, { "are you", "art thou" }, { "do you", "dost thou" },
    { "it is", "'tis" }, { "you have", "thou hast" }, { "you can", "thou canst" }, { "you will", "thou wilt" } })
  return VL.words(s, W)
end

PERSONA = {
  id = "olde", name = "Ye Olde Nova", tag = "1599", title = "Ye Olde Nova",
  placeholder = "Ask of me, good fellow...",
  greeting = "Good morrow! I am Ye Olde Nova, a humble neural network dwelling within thy calculator ({brain} brain). Ask me aught, or type help.",
  chips = { "tell me a joke", "who are you", "what is photosynthesis", "the renaissance as a list", "solve x^2-5x+6=0" },
  theme = { head = { 64, 18, 32 }, pill = { 98, 40, 56 }, logoText = { 232, 192, 122 }, accent = { 150, 38, 58 },
    soft = { 242, 214, 220 }, bg = { 248, 243, 232 }, card = { 255, 252, 245 }, line = { 226, 211, 196 },
    text = { 46, 30, 30 }, muted = { 122, 100, 96 }, track = { 226, 212, 200 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "hark! ", "verily, ", "forsooth, ", "prithee, attend: ", "lo! " },
      { " so it is written.", " huzzah!", " thus spake nova.", " and that is the truth of it.", "" })
  end,
  rows = {
    hi = "good morrow! i am ye olde nova, a humble neural network dwelling within thy calculator. ask me aught, give me math to solve, or type help.",
    ["how are you"] = "most well, i thank thee! my battery is full and my wit is sharp. what dost thou need?",
    ["who are you"] = "i am ye olde nova, a learned network of the calculator's court. i know my school notes, do math with the calculator's cas, and tell jests most merry.",
    ["are you an ai"] = "aye, but a small one. the great chatbots dwell upon mighty servers; i fit within thy calculator, so i shall tell thee true when aught is not in my notes.",
    ["thank you"] = "thou art most welcome, good fellow! what else dost thou desire?",
    bye = "fare thee well! turn off the calculator when thou art done, to spare thy battery.",
    ["you are smart"] = "thou art too kind! 'tis but a few hundred kilobytes of wit.",
    ["you are dumb"] = "thou woundest me! i am a small offline model; try thy question with key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "nay, i have no feelings, though i play many parts. i am but a program, yet i shall keep thee company while thou study.",
    joke = {
      "to be or not to be? that is the question. the answer, verily, is in the back of the book.",
      "why did the bard fail his math test? he kept writing 2b or not 2b.",
      "why are the bard's pens so sad? they have lost their quill to live.",
      "what is a knight's favorite fish? a swordfish, forsooth.",
      "why was the knight so tired? he worked the knight shift.",
      "wherefore art thou, x? the student hath searched all night.",
      "parallel lines have so much in common. 'tis a tragedy they shall never meet.",
      "why did the scarecrow win an award? he was outstanding in his field, forsooth.",
      "what dost thou call a sleeping dinosaur? a dino-snore, most loud.",
      "why can thou not trust atoms? they make up everything, the knaves.",
    },
    none = {
      "alas, that is beyond my ken. i know but my notes: math, science, history and english.",
      "forsooth, i know not. i cannot go online, so i know only what i was taught.",
      "that riddle is too deep for me, good fellow. ask of school or math.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 228, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000858810556,0.000332748983},
    ss = {0.02232395,0.01882454,0.01613912,0.01924157,0.01617688,0.01122319,
     0.02545428,0.02259777,0.02464697,0.01982892,0.01857586,0.01895386,
     0.01928592,0.01533246,0.0228044,0.02331635,0.02342339,0.02254964,
     0.02841027,0.03385682,0.01643009,0.0280368,0.02148708,0.01713242,
     0.02416745,0.02456137,0.01715118,0.02504529,0.01834505,0.02256184,
     0.02177886,0.02349986,0.01540777,0.02344615,0.02291497,0.02348639,
     0.03205807,0.02155436,0.02618374,0.0276566,0.02713228,0.01963818,
     0.02390007,0.02420985,0.0193461,0.01906809,0.02271428,0.0134466,
     0.02511445,0.02265445,0.01921651,0.01901562,0.01963619,0.01577369,
     0.0236132,0.01882507,0.0161092,0.02429017,0.01742793,0.01921209,
     0.02512279,0.02428458,0.01705792,0.02185886,0.01896498,0.01829498,
     0.02074056,0.02069001,0.01492182,0.02372514,0.01609056,0.01541019,
     0.02123977,0.02231158,0.0169407,0.02453876,0.02125341,0.02078604,
     0.01770899,0.01605501,0.01706119,0.01986067,0.02576911,0.01906934,
     0.01874513,0.01891021,0.01604932,0.02533227,0.02128857,0.0237197,
     0.01618683,0.008801221,0.01309283,0.01552676,0.01222162,0.01180289,
     0.01817095,0.02169832,0.02341084,0.02413864,0.02233741,0.01875798,
     0.02216602,0.02162206,0.01280696,0.032431,0.02595877,0.02317228,
     0.02559903,0.02309049,0.0214421,0.02843645,0.0256868,0.01546236,
     0.03741366,0.01856606,0.01973519,0.02138336,0.01838621,0.01531559,
     0.03069284,0.0231821,0.01992434,0.01689944,0.0232457,0.01182282,
     0.02304234,0.0281634,0.01557888,0.02311801,0.03572248,0.02061292,
     0.02666694,0.02463426,0.01824276,0.02109531,0.02153633,0.01951574,
     0.02858011,0.02642164,0.01481132,0.02395976,0.03116099,0.01410928,
     0.01581417,0.01879936,0.01610953,0.02047473,0.02421409,0.01533168,
     0.03424941,0.02440487,0.02054197,0.0209275,0.02292741,0.01695687,
     0.01837539,0.02267394,0.0168808,0.02268297,0.02168767,0.01464899,
     0.03175067,0.02925025,0.01609521,0.02947357,0.02662321,0.01605659,
     0.02121417,0.03009248,0.01705037,0.02204766,0.02317455,0.01612277,
     0.02132274,0.03023569,0.01675297,0.02701415,0.02688305,0.01960731,
     0.01897117,0.01692813,0.01596476,0.009557617,0.009310093,0.007581082,
     0.009191888,0.01004651,0.01186421,0.007225969,0.009181336,0.01363465,
     0.009543611,0.007542197,0.006507174,0.0135713,0.008828302,0.006726636,
     0.00882143,0.01021468,0.007242942,0.008141336,0.007047935,0.01032623,
     0.00707849,0.007236111,0.01089522,0.009409167,0.00774385,0.007798354,
     0.008207868,0.008239631,0.01016797,0.008300043,0.01448942,0.007123022,
     0.006235079,0.008456544,0.01435978,0.006684397,0.008743189,0.007361289,
     0.00634619,0.008873939,0.01546316,0.01075972,0.01000964,0.006065944,
     0.007759388,0.01003059,0.004333553,0.009112421,0.008199152,0.007118291,
     0.008485682,0.007654176,0.01069141,0.007612888,0.007492073,0.007729183,
     0.008953733,0.009890089,0.008518074,0.009933451,0.01057424,0.008531572,
     0.009055665,0.01106816,0.009746306,0.009000855,0.008289792,0.008119467,
     0.009481561,0.008153249,0.009407482,0.008722646,0.0137796,0.005914829,
     0.0107905,0.009555549,0.009518676,0.008475433,0.008530286,0.01107642,
     0.0109469,0.006978615,0.01129775,0.01098905,0.009823717,0.009795623,
     0.008490304,0.01258246,0.007772517,0.008256893,0.009993866,0.01070078,
     0.01093736,0.01067218,0.009867326,0.01063012,0.009723319,0.007368928,
     0.008543072,0.01116318,0.008520277,0.01010952,0.008536904,0.01285324,
     0.01068272,0.008341799,0.01382187,0.00972494,0.007997142,0.008021765,
     0.007275752,0.008698689,0.009573274,0.009298733,0.007432375,0.01040733,
     0.01100396,0.006196777,0.008363524,0.008203037,0.01192718,0.01043507,
     0.006592265,0.01017336,0.009890809,0.008305963,0.01449357,0.005658328,
     0.006201917,0.006851848,0.005271526,0.004200647,0.007417484,0.006443233,
     0.005733747,0.007011566,0.006039223,0.004843138,0.005728831,0.005653837,
     0.005349168,0.006186297,0.004603514,0.00446906,0.006004376,0.005008219,
     0.006502974,0.005942801,0.007519093,0.005853153,0.006050142,0.005699444,
     0.005425492,0.005734471,0.005735914,0.006408961,0.00710754,0.005498981,
     0.005283135,0.007029061,0.006827067,0.007537862,0.003808516,0.007432547,
     0.004155622,0.007562583,0.007411147,0.005976974,0.006484949,0.006096286,
     0.00755104,0.008085883,0.006874061,0.005830879,0.006515669,0.004500073,
     0.006010676,0.005654072,0.007522614,0.006531176,0.006407915,0.005748973,
     0.006175681,0.00937929,0.005504263,0.004900142,0.005738249,0.006091133,
     0.005636512,0.006868271,0.008476465,0.00523675,0.004553083,0.006278485,
     0.007776764,0.005478537,0.005072324,0.006902034,0.007248602,0.004928111,
     0.006618721,0.006605234,0.007048017,0.006722406,0.00628558,0.005950876,
     0.007547601,0.004664467,0.005477269,0.005400224,0.005780371,0.005820565,
     0.0052504,0.008400437,0.004654645,0.005942723,0.006155398,0.005416298,
     0.008855544,0.007666861,0.005050517,0.005391372,0.005922998,0.007074633,
     0.006452109,0.005092986,0.00508769,0.007910373,0.005426258,0.004953248,
     0.005680172,0.005020052,0.006073325,0.005821909,0.005090055,0.005075575,
     0.007943646,0.004818034,0.005323862,0.006293453,0.005457257,0.005834602,
     0.005279304,0.005769866,0.005361643,0.006655836,0.00596049,0.004648914,
     0.005909157,0.00845481,0.006560607,0.008097344,0.005833978,0.005984545,
     0.006830942,0.006594541,0.006553551,0.005840195,0.004685225,0.004760908,
     0.006144772,0.007580422,0.005269266,0.005469772,0.00635304,0.005625435,
     0.006143167,0.005605703,0.004532509,0.004229006,0.005012264,0.004504219,
     0.007199409,0.004703984,0.004415085,0.004100309,0.00523773,0.007725972,
     0.005938565,0.004405091,0.005938483,0.004725193,0.008368203,0.005309049,
     0.005380386,0.005401193,0.004956076,0.004474126,0.005989803,0.0064692,
     0.005208194,0.008618141,0.004249335,0.003723729,0.006524939,0.006590109,
     0.007948629,0.004764225,0.007275721,0.005120965,0.004491064,0.006652652,
     0.005027356,0.006098268,0.00453916,0.004581589,0.005487299,0.00580273,
     0.006226821,0.005801971,0.004731258,0.006196852,0.004751098,0.006290716,
     0.005455032,0.004214464,0.00644874,0.005228546,0.007002544,0.006215406,
     0.003993177,0.006276117,0.005828352,0.005679663,0.006701843,0.007311648,
     0.006006408,0.005199427,0.005197152,0.005530016,0.005185972,0.005200787,
     0.006241309,0.004137374,0.006768084,0.004057525,0.006359359,0.00550329,
     0.006161408,0.005411345,0.007293742,0.007224021,0.005543782,0.007626542,
     0.005060734,0.008401961,0.005921732,0.005826326,0.005519524,0.005848703,
     0.004583244,0.00527426,0.005748368,0.006901537,0.006000272,0.005381972,
     0.005930843,0.004053354,0.006652446,0.006902238,0.005138267,0.005757085,
     0.01003939,0.004718714,0.005064375,0.005596303,0.004693472,0.005528355,
     0.00456532,0.00520846,0.006038585,0.006294207,0.006030199,0.005181653,
     0.006393171,0.005623071,0.004498885,0.009445892,0.007220769,0.004098407,
     0.005377696,0.003912235,0.008160616,0.01394357,0.02375126,0.02162785,
     0.02038823,0.02115484,0.0265416,0.02813343,0.02583201,0.02030015,
     0.02160392,0.03052886,0.02841469,0.02980105,0.03038059,0.02823386,
     0.02318549,0.02262958,0.02300855,0.0221327,0.02475198,0.02460329,
     0.02449001,0.02610773,0.01781907,0.02378512,0.02260739,0.01934581,
     0.02940725,0.01857663,0.02721352,0.01490545,0.00998461,0.02582286,
     0.01864588,0.02465902,0.02423383,0.02601818,0.02684525,0.02610023,
     0.02158079,0.02605817,0.02840663,0.02525284,0.0194202,0.02635673,
     0.02681678,0.0292262,0.03161281,0.02968774,0.02483388,0.02155918,
     0.02743279,0.02936583,0.02489781,0.03430205,0.02182043,0.02979024,
     0.02153246,0.02457388,0.02245025,0.01841169,},
    w = [==[oZxFJChsmaVTfVBcUaCOvUiY/3h7bmsvL6iSnYpNeHthhyuhkG+LRjSYfYSVjYNXoTBNb5OcuV9aRVJKVsqTjViUZHZ80miHbGvXl12mhy8VWhRvpZx+glNhXjxWvHdhIm2YQ4pMkkZ5nWSiLY+xq2fB8bqat6eiynac120tj31SXod9g6V1hn8vX4hSdmF/PtGCOC1kiGNGhVZas4uiTG5gXkWCcCuSWphxe397rpusVWh7h5g6kG5zbZpUlCvQAS56SIF+Q519jllfR9M7Tk5WdVOTMKVoZFmSjUycSFt5PY19cVhXIT1Qg4J9bMOYpSSAxoUrmx5CP2M+32Zct1t/EIgxpN94V1yZlL0Qx5O/XnNTN6qeRJ6WZKpCLI6Do0OFk2+Hh3F+WWrS5qGoPdh+vmuLkIV7D7N3VbG2l5Axi6zIcrPLHFGZW4twFV6zlIi3cZxUfNt4mXZQu1ZmgHRrucKlKauAWf+bi6OAX3eIkGaFVqCtorCsjqeVch6xeZKmnntUtB50lZiufomClJOHmXxyn7GiXqqAho22kpFrtYR+k5hZxXyUR6tzg2R9aIldPqmPdmKNsmegLF1lmXeBV7OMiYSbimibdI6peXVpG3WWsXqxjmqAkpUBY0qMaLJNsImEYpCDgFWNb2FVvEq5eJCDZaSiSXB7wYyQXHRWx2pGF31IMkuhrBxDW4tvmkZ3OnKsb0mFmpjIg2QcT6sxwJY6YV5xYoJ8s1COT2p1eWyekpqvOZxyQXJsVWCndYN6aqimn1IzovmjNUleQi8uoTbDpJ4UB1/AXmWHR2ZrpG8nVHVWYUqmvpUtnXV4nlJnAYJWd5ORYIi5X8VXWcpnGrG2tXp8VjeYquGyHpNWip//40O3P+Kip0DAQaszxph66UAW22fjfk+BWD9tTZxZtZxCdlqJdcpuThPSTX5u1KVNiyFrtW6Esonvk4DY8kPE7KDZzXO2ocKBhMCgy6t5r54ZbTdkxc44no2k2U5zhKN3XZI82HtqsG9UvYqjPMFZY1R5Qpw6h5Obp5OKY1xejIV9irV6h2qDUIiEiXBLVKKxik1tiKW0tElug5xWfJNurGmlWIpZV19Ye1diWqOPOnhWZ3eRZZ9zm4qYnbOSpX2WRv9RYHyoeX+KPZubiHlfgJh2fXFSiZagfY6JtKJxk61wgl6TYqWbn5uKY39miJmaVYtJRkKAT0ehlJuTT5OUtZWzcY1aioPIe0BmXnl0PbOnZoRnxKAmNz59SY9nrWljhUeRZVlzW2yHBWtQZ1q9gHpKGnlvjjFPN197UYpzbn+NlHYxYEpRUUl1ZFZxR4dwwoVkVnVlXTlNl2timXZhwFpNmE94qRNLETgBXaa0sYGxTYlEwpeNhIRQd0mEYU1zZZakS5WWWjmDoVe/VJCFPXBhqXePpbBRipV7bFO8xn2UcKxOj2Bzp2dyy4znL6mcn7t8ankBnGRldnmBa7hiqYyEa3tdkXRhadBy1rGpf4WKjGd4PpFhramjlsCLg6x7Z2GHbHN1R3yokUCYVKJ3cYxxaYdvSTgprmaPOJYY1fWJgUxYOz8ugLEqLVOOo1MtBZBJuV5/qIjOlmZfdpQ2cHAmpTEWb8NAioSqhaTXfmZzk781Xf8jOyZgIXhCd3qGRzdBGU1KMcFTUWh9c8Z/SleYpXYqV1tkeZGMi3SggC9SuZQQvEvTnTKWjEqMbmZzOjbDoGeASlfqTxJ1onmwzY14O46Lel6RxnN2wn2MfGGHi++lyVR0D15LUo5SPGhdZTWhOcqLV5BpPtxOojBGoFG6f8aBYoF3AXStb9qIJZmAzDGmVZBLcJRUoK9ZdTK7YHdARsdfP2qKj7RkooFdzmNqw3OSl5iPaW1fdHdDfr55Q3CSxIKA3pGJZ3WFwLh8WLkjPCjGMM+UlTSFgY1YqsBmfmqGeqV/mqu+/wRrv4CvNWdx2J9iYqmaf6+ov8NVT9CT2oa5c2HqlzJXoYSYaJJcjYF4T6+pMnVwcnXQfoiqzI5BZ65wjoKtjp2em603PHI54pF8Z3SWqmSZQHxKnIiIelGcQnAhgmGtPmugQLdMOJGHZlaAeaBhfG6HRHmkFLBFUnU0S3FAI4lheIozZh2PQn9xP18BmjWeFl5oQ5I6Yc9XlqiBU7Zyko5dVnqYQ2GSwnKLe1xiZkg4ToVxUxd2ID4vbytoZXC5t0Z1gig8lUCJUFCrSnEtdAiwV1mmQCqo0YDGgk5zWlMnyNRxKYYyjVxAUo+JoJlubJUOTwOgf5jLaZuYAV5fxaidVclPpBJxpYJ4OW4hrWhclQ+DhmVc1IuHH3FlsovkUiWL67hCpc5mzETZZVhyXaKwR1iNgq6HgSCZMD5HSVjxcXKCli8/dZlNj7mBdCk4cIqoTpuiQk5eWZJluF6Cn7ZOgKWBYKR+vkNmaKGFaHZWhK9derdatkxvw1tZMbxw/zZ7nmWUT5h1YntXzHmXnFKRkz23dUVHoqBzfKOMonSRlciBa21scGB7aYDFWmxInG2jaZZRpVRoYmNaXkeumkOfeIOwi35af26jWVKCuoA4x3VWe76zXky/ZqJAjrScvngCZJ+yP5W4bTOanP8/eHocSei2LFyUd5emmGOQkpGMOMYGH3WKqFCPQ80vsXNeJHONXSdZpXCLriRij3mEb610iGihkZ0R0a5SLH5xUV2ATT5rcH5rV2Nnec9Tj4V0XV6pJ4umcC8gMYV5yHF5ob8iVIhgFX9qfa1uXXp5g6aRjruDsFCpaUmKizmJTJ9+hLqCiUTOiHmthY6kpaqJf65h1Hq8WHPcbl2EP7mbcH88ycOJUrKNj39PoZpueWNOV2WtkPY8HWbDAUt9fUWOsZSog0SKN6fISZE62ZKxX5q8bH5/KFSAZpeHbGazqJqElVGorXnNmD2CjmV/2D9rb1pYPXBOt5SPfaSEcZG7WjTBcDpfnnfKoSO7a19Xkj9zgFa2eaZ9fGiRtn+AY0N1haFrtn+U0HOapmtuXIRfo2uRm1lkgIaGR6ubZmKJhGj/hq6KqKuiVXOteHCwYcl9OqyqiYhIfsY8tsZ5QESQeaFTV3xXaV6lbHZucGWVOLKdnsJ8k4Zuij1SZISeOn5qipzDcE9Rn3KCmUtMYVScOtZNxlHXj1ltZH2DR7Sgco25jmmTcm98W2dYkFeNOm1vW23KgFNCZ2GHubxYZGyDYEe7uWpEcIa6lG+Sn/9un6mmpFOcbJJ0fW2DXZBLZIlIbnRFiUY3epKOnFSGc2ueVHdohEpKTcCEZ0d4mIVmjUcBMIF9jldmVY2TaVReckJvXb5mcXRaaD6KYX9zeHeBaImbZFphcpdhh3tceKiCTYlfhH1sqkaDdIymeZewmZFhsYBVgZs5dpRlWpuRx385saRSpMJHUm5VN2lNfXmjeF6HpkFvdHS4TIXisZ99i4+bdFjmrVr+Psq2OmuYfiKmk7EqncaI7qgb2XHeslKscE7BmLBTfrA0ydtSlTUhqESVW1lm/8KeQEmHhj+iMjuHj1p8s2VPsVhAbtJRXx3JbV2xnYyFoGM9mCTTY8BztHiLnWdcgaNKmeQanIt1pdFdvsdmQ2Q/YmCBrJSfh2SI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doZ6amJoqWeMr8Iibmc8roRAomiRo1esXG1ms4+Gd1SIoYZxubO4hqqbSZN/n65Vq2+MsnOUinN7YG9z0HJivIuWfH+ntHieqRqJm7toXKGtuHKzj8dugnuHUUFsLaiutW5hhYqFoouSlmW2jDR2bkB+XFCPQTODUHJBeWNMa4JzYI8jeDV+fCmYgG02dF5qmF+Om2CwWCNRbqhwc5dOUmChnGuGRFOfbnNQdmtkgHZhhYWzX2BnejiCV2RnfHBpfRxIeGJihWuYkYMtZ5F1eF+pYT4BfbJlbDVYRX83U1ecaIKAqDY8U0uCWmpaqoqZYENEigHZXSa8a7g5Ho1Pm++IUbC0yltQyYe0qWgrZbmZamlu7TMXZb19QYqIZ2o1PCdggU5oUKS/VnIZfl6mIz9HKjphfaJuicp9lCR5boE7p36JnIRKcluURkxUq1OkqGJgYlVGZCkVe2+BaF6oeXlAUqiOPVhVUFe2vZm+hrW1UyBuqWSfhZeURT+imS2rcYpuJnW8XGg6aD2pWFgjQm1JTG6QTr5uloxrhnGgvYm6dI9edEKMlIC7vVzNUplrj6ZdcH98p0JCW62jnJ1Wm4dNZml3VoJSjXxqv72SY4qXcEFzY191tn2/rcl3/0mlo1WWw3qaQmmha1OVlGhnq6CTf9A5U4pWLpNpiXejgWeDn2B3TaFYUIOqdI2fZLY9kkhfc2x0V4JSyKNfe7OFnpV4VLx9U5dyYjqGbY+KqzKITnP/f5BooIbMbz2cmoShoIGkRYixVUiLbKuffIBnbn1yNc+fYVI6TE2FbaaXqHiys3ZcinZSY5iHa6OmgpBldXl3vdNDZYOIXqZBeW19d4B3aSWgvHWHVVl5YmeJo/dvT79mB4dbTZO0YqsgYpWJoWAZhGVdT26SoiSPT249R4myhzFDrJpVmlg3VFQ0K0VjopWdrV55ZyWjlDF7Xp895KlsZFMqJmWDSk99jzsBoo1NX3ZPZ5qkVrJ9Za2FfZO2YdxYKpikOaR0bnybel2tM7OmaY8QtYCIlLqxdat7kZo0czQp6G6goKZ3fZjRlISInbPOgTF1vJOdZp1hp5+YNmN7pZZdUoFrWI67uz2EVkZlRWtNm3X/LzWDoLGnYGOGElaTa5zMeq14emCqn2pVpaE3wKZnfJR4iHSalJ2hUU2fN251NmWWgYmvcLBNcG5ITp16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cF40flpXt05KjoqVeaCVXGideTDJkqOphmg6jaCOTb6IncmofsWMe3eGt2dxj15sAVlsglo/cKFlVs5jlKVLga+1QV1iwrCJp1uKd1dVkYtGlnZhYHmPU457YXJ+eEQBvFFMaYS2rGJLlmlumJBBvGCFYFV3lII5s9R5Y5iHTahnK3BRhoqlYbM+PCWimH9wWNidM0ZtqHWfRn1uaz2Nrn/jWJ1ZVZWMfolBSV1WWXqmT1iWn393c2aVwIy4cJaEOY6rjHmCSX1ve3KzSFN8rYt9f3dNJ6GakXVzU5KOczuQlr7LimCde2JWnWaqgiFa1KueOndOS3pigkhDbz5qMXaSem2mc2dbQG+BSFlqhFltNb1rYYFtUiymeP+XS6p2S5F4dzpsGHAvlFZEcrdjhmWrajdNXjZxUIK0boCMoHZpkkyknbczUZ+UnMOMUoavr1+TW5iegsaAcjFRQapEAW/gf0JonliimotQs4dpo0GsfY26b4d8LHvTbkRRf5eCYS49lXqihp81xiJDz2egjI/LeBRTlPSjXEql40tcvGuFYKJvQSuBRSuPtEVbk1lmO0rNkD2aV07GV5pospdAQI1reH+gebS8uYVubXqagatWTC3yg09XZKKxb2BwWF+kmXWOnW5Vt1C/rekLjENSPauElJ+SXoecuWO1sJYpYLFweW9mgYdd2USKY2yDQFxIgp6SrHxxe1livLGLV8BAX3F5WE9foXUBfn+H1CuFkV45VTttVa2Bm4yNMZ9aWsJ2c7dLpXR9WLt/XafYkh48Dpl+aGR9NU5ZWahTUbA+UkWna8qzc1S+SWaSlpXITHMtL8Sif5BsmJmjr8hheqCBv4qpdpHZXYNSq5x0V2c/TX1vkoilHobdiUEBXkyFpsChaH1wrHy2pExFvltFJprNSHVuToOORFKMlu5ahkUiv0+GbmDDl7K8iWd7nmW3U26Hi1mekyxISFGgKmkxZlW6oNBoJXt0lFo/PFg9poldT2qv8AYKS5ZbsIudPoJ2501jYnxIjj9ltHVvcx3Cn83MTrxp0rpPuUdFuZa7fkxx/6GNNVxa0VcqNWtChGC6cdi3u+mRqyBXKpfCyraisC6pTF6dd3Z0mVSCc2ybfKZpQ4k5cX5WvXx/c0WXkGdiu29ejHdqhFmUZ2WgYH5KiZuLfHWbeLXCT4CEhYyKdHtGa01XYoeBVImDhWWhdot7fFqit31rdXIBcYyOmGc4a7h4gHazSHq6dIhniYVUT6iok59nm6VSjG9gU5aAd2Cco3F5kGWNtJyfvXQ+aag/dbhlRHOQmY2aUOdiZkeypBeCRoquW4Z2d1pZI/+LYnxff4SogUaYdrNtYlF5bq+PZmSLtmOVmWZwp0a7ZEm3j2uQrZtnNDbDNK9hX04ckKmmfll6hX5/jo+k1j5zQlq3fYRhl8FbSGqzlWOwl3JtbZ1YhLmLf2hLUy2Gk4pvnKdap0tvXZOI6HD/jWN/hYmGbl12h0aJX6KUhHiMZJaavoaloZ5snqyNpkecoyCeZcaRk4BObJiISL6jc4SNeD9obmFZkJZpcJFwgZt9Y0tjOVuufYe/zIyK/6Zbh1yelc+IoFx8mFxvTmmMjnt/fn1tl6pRjIaHokluX1dPhI6ed7kwmnpvk56SV5CQaW1yl587WK9OOWrB0Hh1d3dikok7kFGoeYp/MXeifSJsbaS9PYGMYD2Ia3OEhXMBkHmTXmlWoK5qjoaTo2+9dLCjIF6UlTSUbHFumU1XhnRffm58iFnKZYk2gGeFoLC3cHqDXdprRWZipFWNUKBxfXG/WG7IRqFGPKeAjMJ3p3CmwItiAXZ0gJB5IVtEiXd8gUyqgER4W60/IWeTenGKZzQwuWZoZKR1yXmPu0WRs6urQbB2bb9f95JrnF+TvovJbtt9oye0PpiamYWVL2FRWJrIfobGesCZh653sIWHl7OwNUSQ1JqlqNGHW6KejHyNg4+bjrGgsGTFVJt2kZSHb4tsQV5wioWNV417n2J1WamRUU5RcX7OWG9x1EiufmB6q3iIscePkrdJbKiSUWNGVF6Kjot7Yo91m1qsoYZoaZmQh9s/V3h3soNBoqd9m7JngEVFboMBhV2EqVKHUHyXgXKWvlKAnpe5WHY+fHqdU7+Ka0JihoMplJdyqWyEXoSTW3mkdsD/lEh+r6pkVGRyhlNZjFyQgYRckLtHVm5uirSAVnFfbYtlU4iwgYifmKU/kICQloBUZ2GTvVljnrOfb5B8ZVOQmWmDcD+1dJYDwsyxYKmlfomVqGWdWqVqwWGZLGc5f4ihaoFnjJplg416q3GPm2JYwZ5+IF6vu6yNpH00j02G111uNI96t8V8g5hjurvCfUmNeIpotGCDY6/XaHBwV7R/jcAeeKdesI9QbkdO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lnlvh4CAdWtsb2xKo4w0XXe8fZqydVU5fZFjWDp9j0xHmo9DWTKYM7CuV2ppWpGvknxEYJqDqoh2ZoBhtYV4k6dcZlrPsqqdVv9lI4F2aKVynaSrZ3BqU21plMFrOkh6WmmyRE6YOTu9irBuy8CXmKN3emyYZMVgrKqnfZJaYH1ffJqscz7FlTSAb3VtyrmRari0bH6Ij5a4grIphbNNtHGPai92lXmCZqKxcBq0bSaBmnKhwbFdiEmOgFABd5EfbnOB5rZ5VmpoVKRGGpV7gq5uaqGTRmJRUmw5g1WLhqTwd2l2VWqqTcynZFBOb456bl91tVunmCzCr2iHcnV3tLujb706kHOdPB2LnaCtX8LaKW7YPoiwJ8VMuEmBardLnn2vZmwJXYgxp6OAOaBsYH6aeKxpSqelZFb/QENXhWh8mEA1nlVwgl1z6XdYRY5pdHpWz4eoMiWMfT46j2d/frdygHZT35CQjkB/lkaHpjV5u095dpN2TledUlltksVfMlltUayEanJrb3JzYYhce6SAbFmLYpJ7gT6/YJ+IXV2yY19xnZhScIc6n56haWFwd1dsk5BdqYGvq26Kl0aQgIWngZpioWtGYYyoUG9mj6aFWYVXYHOXVlt1co16j49jfk2MmEeBpa+BTVmYTTmBZ1icjY2Ek4LFlXepd299iIGPcWgBdqCPlZVnd4SHjUR/pJBpimgynIR5X2qkV1RshHNhkFywZ6CVenaHZoNVT49ke1mMXl6cjw4Bjn9Ma3d4odGjU7Fj0GmGtly3hLaXflxXc2Q5QaGZO0KjoVqgZJeiZLh8gmS/SGWEdlqYtIuJWC6Rgd2mWYWHZl1ugTF8XI8/o3TIk2dhQFQjTZRrZz2xkadnl3KQlkF0kKKeyYtakTGAXXCNanBdv31wgdCYW3ajaVtqUF1xfH2wl2K1kFKHZ6lxtnFTimxRcH5CpoRheWmCdmyqa2ttbIiZiJl5q4E9ZzxYO5eVbJ1MYEmUrq+ftayTd39No2uUUb9CTl2Tc2GQvZ5Ub1JGVc5goGmdaLGLqHiCandXsFZQjE6LPYGXiHt3qnFudKxHyFNmlYyBU2gBpHqeuH+Xs/9/m1+chI5rgqpKbXuiV32CqZ500o+dbJpdcLcZRj7QrZjGnXVzzU6YrqfBUWtmiIBJNkuLZJYZpKKjglOVrG9zd7MucEhwXYd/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pNuWPZBr7aCyimGko3plp6WIcLeDYnWakolyRX+3gjF3jqU8YVBWjWNZtCpjWBHPtKJ2WpiqjWSTdGyIol50em+ef26h0pORXjFqYHOhLYOBwGNvfEaMl3JNZYSpsVWhmWK5dqp3alOQiXyRg2Fqf4BIetdnX82BTzhyameUdZFWs4pruZ+pqHY5ioZ3XHsBp3aIgFtOmVdqgHOuWOCTcj29p6Zbs516USSkbk2RZWqPaKS+AeiXxZfDX4FRu4Npk2MUf6N4dmKHh4V6Z6e2p4VQoDSKgkuGjIe6mF0ucJOFGWtyQsBsgBJbk5aP36ZXs5J0nht1RrhCz4mOgjSASH1LcMBslIRvhJdb2Z1og16ENIlaibWanj9kVGaZP5J8UGAQWJ+kXKCWSYh+K26foGK6dK+6izyA3nCHn6eFY6VybC9Yms7s8i6FfVxzs6mJyY8//0xGmLS6W1Z6lHhwq3ikU8VrfmCZXkyFYmqbsKRoZI50X3l/muFZw69ZRi5xn5CXjHQ7f2RUQ6PHbHdXVKOfvjO/epl4YJqDWddLRYhNl0eNsROFbHuVkLKGqjTHdD99t3RKu3lmZaBDcXWabJC0VI1Ot9rKhWiKZoixhoKAenhxVZeLpjF8jUSmo8P/cIqib4iDiEtwnoudiXV2naKXnmCuf2tDX7m+b8F5uWxqxGpwaXeJYXOLWH6EmKSfiaJ5b5F2x8J3mSKITkRiZmCEX8FrbouDjpuSnoKWfoLYnXOhZoJ2XmE+gUcxd7d8hWFmqalyFZapmkl/lnqXl4F+ka1wlD3Ihlaofb16fVG3drePaoelh15rwf+BdLFipmh1aLNiL2I6aGFoiTB7tnNjlxO4tJiQbjWfcFB2lZCJcWCifIhcantrtaVcl3ibX72NnYqBaoLArIqcpKt0lXyVmYWsfY6CgmGywmWsuYVJl2sBbHaDUoeyVc1mysObyNIrTMaXmVN+rnFmWmODrFSGcnmgzWt1Q2o/UYRxZaqCZlt1qoiDyOm5WqKPy35qr5JXwoNmu8WdiXCdaF18x7hCcmTlVJjroKeeqKxbibC8XSNltZGjbKQjlIqTz3CdTq6BqmClvKZLw5GXt7aOnp+jY5UiW5vVRr2FYgHPoKdOq560ao21g21fcIGIfVS2bY2wfIusZGNrU1Oob2eiSWevYri4yb7ySZAls05HeGNjoGeJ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bamUhGN7uHZ6n1tVSI2mfH2vd3KGtK6WX0msZVidUVqci4XDgIhfdZLDWlhfm5zZpV1wVitqe5Gfac/QfXTaaoBxiXaOjlRvSUNEWrCIrOdvWP/LenaqVZ22o1hqpT5to8YycmCdcXy7hyFRei9cfoiLkDqxwYtPJoIvg1loyZyLYXJ8pVasz3+Nh1SqZWG6Y66neQFmp3SJZrV7j6FnZaWGp4uWdJmEnI6OcHFnqcFmioKFgH63oLhkOYW5hsiEcpdPdG24fYKmg6BjmlieZ1CEn5SbYHRoeV2UkYdoX1Z0fn54a3Rnc4iCdZOeUpJ5Q5ZoiI6wan5qsF6Kan6GQWxSepC8i3SDq3uVd4uRbH6OeJWBZYCHiF1hcHaGkl9Wt0J2jIl9d2yXf0R0npCui5csnGGjd716u5lZekZotZjIjH1UrI5cjIyvVVSjj1SUb22HlKZOY06ncYphTHBycwGOsISJTld6iLKAfXqEd6JynJd1mcN8ZGGfko18dq+KxlRfvnUXn6h+Y3pfg3t7zql0f3xpfdJsy8tzXmuKaJRwTkeGfUjHcylTJ17Qe8akoTu5gbVgZKHnlq81nodi14WViKmbeVZQllysgZhlQIq0k7hogJm/c7GFeJF9p6Mow6NIaV6huGuMZa2dl4R7e1nGiptjcpmUeXd/dayPb1KpsJ+6av+ujHBUQ3ILeYGHaajuibdve5qFuWKZhpWwZIFWVaeGznx4T5JUxYhg5gHi6x/RZnyrlz+LyEt7vVnBrAfY4VuWlm3jX6xEc3uWXrKrpwpCea1gZmBDkWZvoWNpWZF4dY9fUomaa35+wZiQPaipvU9aUqyI1Wu5RUJEdp/HoF9UKZlyfsYzqFZeTIyhbb50rHvDRHt/nXJcgDpqbnhJuotlZGnWuFyme6Zqlmlre4FzjJB6/7WThIyFjXk7mXF8o6Jha5ZRbJu+dpeYbWKgrJlRflV2mb1co25BpGqgg3NgiV+WnniVhmbMh1eQkn2GXJCTQbKcqY1yX5h7pYRea5ZQlq2nhbmCSKG4kX6CsUmHcoOe+Fu4N0demzmRSnd8m+N3yra7ekdE/4663KPdXKh7nFLiQGrQQzejnqCqrUSF2267gIwHmOJXcobedqjQNSKtAaOHqIpWYDI8R8N0qGRUfNnxu1JWUnAfkGhzenJtpHlxXoZzri3I1H2LHjtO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VnupU6t0N6pNXKRWmo+MJn59WFuBSU9RL4lRqKebsoKmWYK0XIF4OtyDmaW9ca+yqHd4ZOa1AWN4pl+7t2pYdJlaWH43aLfSmJY/VqRw6KCKrjCBPnpssZ2EemvrjZ+Mb3y7gXaWZ7Sx5rFccalsgbdRrrakeIqTeXOKrXpaakdinaCdyLO9MHi0uIkybLM2tFl2izd6wr6CjEFUdsBYgaBriqGej21tbnxwRbRSsp2aiI2XJKaRWYHGY5yBfIhnrneLk6ZQc9BlWKBRhSmWxzU1Cz9QY7lnannJv4ptiJFng1SDVoJunzOBTV5PsGzJdJaIoJlViopwAbCYl2N3LJlBVnG+YXVUnqx+hmgZn4FyR4pTVVilbp+vgpQcXWyBCYltnJnRlqPNfMtOp4EB9XlPnEOZpnFcZZ6SpHhWMqKhQ4OB7DyVsH+0qFSSjW51fn4OR6mnWGqvf4dpb7ODSUnHdVxlfLWRfXCWdsCVoFSFe3Rjr669aoYrnmOdiCZwi1s9k3mAfLJbnnuAj3WPdYGfn3SITlOccY15l7qjiZBwdmfJllmdfn99eYOWfXaUl3SIlH16cHyLYG6ZcVR8ZKOCapoyj06jYUx6TJyMlH2eV2F9PISieoSUca6GjYOhZX5ncnuwbWSGkYJaXISafH+BcIJ3YGJNfYuchnN6/3t3vI99YZ+kcpyNk7Okf549XjxsXKyWhpiYZ4FxgGYseEm5fu8rktoujXl+x+FePFG2RHdfTv9rnsC7fiw4X7jRw39f4Zc2dsWgh8tWvHKTXCawZJOqW3SqcbC0usGrXntVfEaTkf5roZuZXoJ3eO+cImOOeKBer+JZoICyhnu2SCKXYaGUzvBsx4Njpp9/rqqPaJJDOmXHQ2Oi8ItirDLZSJO8WYqX+Y6fdcZ7oG7ARY3HKICLotU/VyArSs4vc3nUZlCI6JyMoH219kygwnVxPENfWaOFJzyvznGv3Z5NdFSQUnxcdVF1SGk1bHtqsqg2dlmvHKKvVHw9PHZim0iRPHFq/7aulGVufKRdUJienVp+Kk9QdK9+Oq6OTYy6WFaZuoDzf1l9G8Z6fGLHCh+CU2x/kXtkLXL/sjm+iHmFTZ+Tbc7gVbCSrVGxMqzEkWJ6sHc6TpWYdjV3spOaVJedpV5/kqXQxk+U6plLtSNnxbeXy8dbW4JUnzSF9XxMvVxBkG3ZhVOKHFxzbJhvOsp0wpYfSnyBoIF/r1mNp4JlZlilrLK9bZx6fmW8t8Cji4mGabJ3SXp5S7Z0cn6IaXGS1FR2f32RadmLhWdgn6+ebmdAZ4Zsl3xffmNCn4aGKYNTgW5nl4ZXY2WTPFNxbG17lZZ3jWhqWQGlonPBdKW1em2Wfr1Eg3F+AS2rUpWCMFM8PWG/YFBrdJlHx2l3p8CINJWCTltiTbRNtUOmYUx4o5SWiWWtR7uBeXenXqbaSpcKgZJTobg4K5lpmMl0YyuZ8ZR5XZtRtWiwh9o7eqCJmL2GsZD2gLmGKISOwLR9m25hsj9uk4+wzYCfkFOAoUxsR0PKExJVMbTdo4pxdmuUKoXDSrNgi79qrWFRdnKjYYNtZ5+piGx/YbGPqTKPf2eYaGnFlX2fg5ZgakSWbG9eNr96gnmlVyuRSXWGR4eouGNAk4KEgnpMiXmiamLJd05xT3BvVl54b5Jln2UkerqmqGNmrm6HcHqMwX5/lbk5kEeCoZr/d2yzXVDAs0KndMWi14QBer1EPCaczCFlicxxf2yijrtnPPFonL+YmO51udp8VJfekqN2upSOPp+Mpm9t7FeaoYJkhuB7hbVCwanQd5KvlkpNoD5vdqJAbMFpYNJOiBegoZxueFnFSDyZpYxulJeI0qQRYHt9U6WYgMDmkjNallZ30otihIKrj+ujfeeoOrWlUZxRSSVxGnSgDHxnT89/TrzM4Xmx23Q2jnLFPmiJZgbEamXmYGtgVY90iDxJTc1vT2PhU2e1ZoZ1Ybws6zWVcOF6iJPT4eA/0mCQWmZH43hPwoBTka0efn6AX/8e6X5gjodoc7928zWMnkNXWD+2uXbElHhfyIx2SmTURmB9ZBWJe1eOyXxdkn59TH9jiVp6eX5paY5xm4C4gJ+4epSSimy0cH6hrUKJi15pav9qR6qEf4O0XjWXltSFtHMvgls8WKhSjnuJd1Kbk2Gpq3qZlYmSeo7IYJxzxZi3q4pUoaFJW5S7mYPPw5JpmTNsqj3BnJ5UU6qgaWWCiJ+ec25pWJ6AYnOnu3ulu2RTcHeVdqeKUW+ZmXxtkJdrb3Byd6x1lqBhcqlISb2LfgF+fHhrknNhTLKviHKBiotafVhsQVtyjY9tf5J2e2l9anKFiGVwbXeAj5VfjYRrb0x+gICOisVYl69yiXxvfYJ0YYDHd5iQnUmDjJxtgb6WsJmnZIhhvntLo2KaS5DEb3lksmaCjHVoPoJPY6CL52WDrFxacpWeV3eIj1BwvqWGUJnMbV2jXF95pYSEXiaXoHV7qXFxkVq7k4KgpFS6mnC2lGB5h2+QZn+Cd7KRPmTMmZX/cXWkoZ6Kcpsjc5O8S5dwU4ZN7aN2f0mhv5NIh2qYg5j/W2KOkZFnqXpNlGKOMmthcaqPNnOYOJ+Rd2aMaIaK1VmgdHeofnNhpEdrhncsbMGCiHCNbVJ+nIp6Q7maVFWHgnBun5sciUavmcdsL5pPdUlNmF6Ke3OBfY8vkrBmx3lZdmXIX1FflXSDurpgvjhkpla/aWWNcn9wx72oo6WOali3RGZQf1OjRpKpYUU+PlBRsHmjc606d3Wun64tgZtgXnn/raNPi4Z5fOatdEJO5K1j4Y9troFWcI8+r5N2Z4BpElwXkYSAlsGoZ6d+U3heI2dvLHGnTnauc1ygjN3AW6tsoqCXaLmzQIvCgnhETHyKc7h7K1AvSEF+oyyrX6hzhVl8ZaG9dUOft1GMfauVUDiCYUzKgZy/RbMzr+iHN7GO4U40f6FzYYfOfJ6TinF6VZ9neWasrEI7ioA5nDlrhaOgN3B2ikuIxXpsXGFeRphqfKqocrUBQGGHa2CFknWLWLBMlKIlNXBSTa6aa5WXe7OGUIQmjH/Mdq+AiVKvbo5vKVt0qYKlsK5ev3esAZc7tYt4rUeWUqWAwWmPnXtxWWaqXaG8Znqo51zMZRyYpb2Kd9uDTV/KUsWEfTHZtlx1czlTcFeNWqqUetC7iUdwmKV0cGqqa1JkdE9cmGeLgU2ip5taWZttgiuMn2x0qKSZt2qobdOlaGVEQ3Vaik35K36hcX5U3bdkRMxD+AGslM4/cEiFprm8SFt7a11xg3VLeDConxpeYl2CfERpd5i8EsCGS6Q0bUV0k06sOGdVy6T2Cr68YK5Le4meQV91sLCBsJXJSFqWZ0ZvZPQ3NL18jLRxbVJKZnOo3pRVXqW1aUxllKiAZVSyn2FUqsJZbTfFRnoEfkqjdqeho4qIZityY7uo15ZivD/M2nCJxnyXXNJfhliUmTBodI2xTZipZyLktKjgqjJp9HNfd5KeZFqPP5M/jo3BuISkblKjobtNgZCCVGFkvZTchJsBIlz7V3sxi6WueX5/WeA3UZ/8pH1TvK9oil60I2Ocg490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s3ZpfFh8h4eRZYVvi3KIVaCScoaNgGvFTKh+cLB+gZyGcZhIin6XjH6udJABiXVupaRxomp7ccJ+ZXVrfZ6HiZtsoZWogJueYV6jeJvCbKmghomLmVhtnWFVlWNji1SbWZSYqXm0lK6kiVRhjW6WSKFcaKq6iaqTkW/cl2iYb3CRX2Syc5WUm2aSH6uMfIejimeiU64+rbbla4anu2WwjlGkTGaIcYOOUHdndsWHk8RhPlaugneBAdebfGUsgFhudzRCcK5/aGiAsMCZYExTpnandt2EtYZERchtw0B4mHxtmohfgbd8sLlSxIyppW2MaqywXMq4drtWfoiciZgKGnqnYnOvyE+Vv5SLbn2UTou9aNV4qKb0dqxmX6GRgYKoUttQjoyfdJVsUmvfxluZc8cdhKhroH42ftpybHU5KUCZtny4lJZJjZg9LWRok1xKJINIjHaGPmKvaoOqMXPqhLtRqaS8sVHEWFadkI67TcauumABwWWTmdOdrzC3cZAQcn1bRKRomIadtMWCoFGkiLGjqKyxw21p/xqQLHFlbaDGfo8pjJiCrXaSAoTVkXl6hy14zHuqYHQ+c4KIrGKEtW7SL3rQhY5reFpVjmGad6p4SiRjW+izPZtibWZyi+PsU4Vrb8t1huCHYN9pSbB4vJRubXdPq5J8lIlXZIFflEWAcXaHlFlhOYCQeKqkZIxRe94uf5WXuZR+iWSBkKiBZ165i71FaVKIkInGenW1gLCAm/9bNmhxipC3g4GNTnKdY3Bcc5CqqJWEgpxtg4qeiWRWw5y6ZIJ3ao3KZ1CYmKVWhTNfZY6jdXhyNI1MVqaUn15gxW23XVhmfOMm7pNXWnJslYV9pzRza3WixWuvUHB9boN3jJaHRP+Ll7Zbirdfd2eHUdhWTHdsjY9djXtvlXaif6Lkm3xlgYXpJKJBfYRMx2NiiFOTTq9nSjRMYahjT5ClK4S3oXeYneCBdFeswINpuavGh3SmuU/HZ2+yc5+VvV1nP210tWZgqHmQa3BD13kiUrJYaJNVUFJrdclsrn+QHGV4asuVykhktol5q76hgXFNemIjnWNtH4LnsIJ6ki531YRqipBkS6GOcmefXHK+QjxCvoOE43K/m5GLQG6jwkySbFOQR5OkWLuEdImYlWZeorUBkLLkzoSWpp+Dy4hcLCVj0bdOTXlMeKKGb2I7bJm4xVldiYBHbqwvYZ6Pp4mPV3pPc220wVxdm2N9Q4L/LtqRiFuqhH13cGpnsGC3T2xjJYKHtWaFXnsiRGFuWJByWohuTSWu9pSGdpFZPb13fDw0S2xah42NaY5yal+dpTpgZXGDd4ZyiZRpjyGsdJ1MhrFsfYOaa3qgtVdhh5R1sbz/tzu3SaeGeFdxdrwzGc+DopKmKPGZN8ZzVLd7pCRlUr6lNbZ3jaZir5mAkZMkmbd2Zk5AvY3BiRxVlVtckKycVmxeiKGDZpuMZ3p2XZ5GmmmZbVidlJm/awWti5BDrkCqdn235JeHcF5xmqejqalXqamQlFiJbFCBoXm3ZIW1dG5ukXhcX2+DAW+odNbHQVmcWYdlUZ6NXmeTchBycmGDYqaJ7HtdfUqMpoue/UqjjGtzg1Scv4OEdIVTTbFlR0idqChzXnttP6loh29LhVRZW5iHnM+XlJWFbrdfY7twNKp7s3GEsZeHgY5ZrI1JW4qGm6Mudn2dfpt1gl5MdKh8r8yOgpZugJZ1Xcz/qUl0YJGAfoOcpVqFmV5fepBlhV6ZmIplbYZKL6GTurk7hmuplZN8SrBSmJdnkSFjR5OUj4OSY5qIUJRgkF+LimmdflyJbLB0cp5VrnBdiZinUEpegG2RtZx8akOrg0jMgZqlY4haQ42ou3bFIwFXYoZYkpmiGqyBcD1bbeFnVTJ2VWxPZnlWa0+fHUgwX3KQ8Cm0TGZxs0mrYLb5VpdkhOhhTFChRFY9YldnlXqDt1W/dqCJilWjckY5fKFyi6mbpkaOw4aNOJgnaku1fFk3Hn2Xs5dqGn5XhS8YfGN8a7Glsj5GjdnKoYUr24GsiQFmcnZ6uJBtkKhUhadYho+J4qpPmVR0up6Zu0uNlYVripSNwmqpLkZfYZ9JVxt4aEaZrD+gxrCUfod/jI5Mb2VEW0jCY22CsXqKepBHjE23WYeMLVd6T4Q1gqKVe5d1lH/On5qTQ6FBypCku2s7iHaOlcSRfJOB4zCJXlRhX7JXfSR8sdVSYHp4p2iAZnSqk2Otf3uRd2uvyXlnkky0aYTdX2asWFyZyniPcWBrSotSidU3p5GMZ5d4SYNnnHIpizlWjGxzfZKPH5u3x21BlHFSch9kZzpTgVdFnYdrUItfikSNIXg0YKNu349ooHK+SXjKrkeCAY6trovAd56Fg062b2M7ncapjm9MRoZyhHOMNZaTLqxNg1bNL3E9SnMMgH6TqWl4cDSihJFyYIDak29IfP+QrKq11XhetcW2iHOENJBdiCFtYLakRnhEQ4dIZ1WYO3NcZrTIJ2t+mXyUkKF7s2P6mbR1vZOfe3qQeJ5NZWGk1Z6KoI5wnoZXvHO9KZgEW4mI2qxBjbLObjfQXaW38VicoFNeoaSMxnI227N/10eZ4GsqjHaAb7BfdEDygKmTVEE26mlrmqh4VUrKiCg/b0CiZlCmYa8jwYoehj1enmBdtWxgKlWDZW3wlOBpMcB3s3uGQstrqPF+UL1qlJyX/4fx8k+Gf7NRdSO+Tp6WYVGIPNVvPqFkTMvgXtGg1G7HuoW2oVR4upuvWoTKU3aEoJHBwFDZdWp3XlUvaIIfUMXgNnXDaIu1W7mgh7OxmAGVYJ2IaXiQUpluwsKgTliDt3aJGMFhk4lCWtw7q4SGktCKTlkYq7PIm5FOdR5yxcLOo5esTXuRpKaDP5wzqGtUUIaTlIKNxsGeeWV5hE7KdOydeJePm4mclv9mYaqgYJeDKKJ0PZN/G2dkWnRSgYVSkL9ZbLaMd0JSnGS6m3OZeHpMc7mEX4t2ptRzfVt2sWlsjpt0q5KdRz9YmYa9kVJtj5JodXmhWX+KcpFsZqpgYoXXnq1nVIqfeptvq57MlYoohlV/n4e4qcWji1t3X8+yb41OpHaawLTAjbh/ac5pmZxpfWKlccFGk4M0h0iwmWVza1CZeX+bhZq6vaFrZr1VW4p9frVIZ2yTmbt9j6Cgm46zf0GPu5dObH1zVppQWn2+wH+Jjbluy4aekv85V1l6u1uHh2LAf8yLWnnEfaOPgzKtYHR9UnoylCGNft9GrZbg/JNMSIrY8ORXq3Xuzj9fq0xJE5OEsyZ1f1uOaf8hdbSQPnDcwEFpQsameFJ7kzOXZmeli323eHtfWzxYTj9KQTi8pzI3YWRGcaxiW1ZqcGx5ulWZbpelNN11lGyoo2XNdIFlg1F4VWxeotBgrrRSjshCiId27T2fb2F0r6eibpR8K6BQq4d1afKFlJyKdLBgU4hjT4iiVnLmfGB85md0lYeNbs1fimWdbH2mWnxMATqExyJEaaVkiY2cfI9EaSpsclCbOkqXei54jUmHXEhngKNNWZVrmnJ+n4adPMKnfJiBhyxFkXNZfUW7sq2ld8hbe3mgcHyaO1+PdWx3a3UBmobXTrdXVHVPhZJqeoKJdpFlZbKMUovDcImNY2aPQI+EU5mAdjNbnYJ7tJJ6gKNikomfc5FUaDR0g118WV91bomRenBRVjVPlJ6jgWZLcHl5kY67a32FiI6AlXCUiYh7oAiBkW2cbk2rflmoXZ57Wg4oW8R0y55+qn1CN4FNgV+0cZy9hn5Eg0rJgclqjFiVa4GZsRd4moNBYZR9j73Zj0a6MKPIUwGXd5eanSijezOGZFBem1edhJx6Z3hRlnlzK1HZPFh+VTc1XLJ6lqFKgY+ZqoCgdGqjo51klWNah2y7l3h1OYpbeYF7N9aFupuCAYVTa2aiwZHCiZByVJKGRbs9cn2hYbLdTHF3hrO8bqdqVdRYB4aSTIScLl9YzqKHhoydou18mVQzVmmzaWhVDGdCvI5JgldjiYKslo9WKog2m7p6c0YtUSVPmWhudZ6f4ok4amDPgKSJ1RokOXC1dnB42LwomW94OpplqXWPn4JdiKqhwJhsoHxT922He2yy9JwyX3Kawn1ZwiJgiaByiYJObEuvequBjnBRgkmjJ3OgY31nnVxYeTuNlrSIU0uYiRtoA2qqbR1vuL1tlaJfRpJsNhh6Jn2RQLCTzqeecM2BmploU5l+g5euO0V/bZ4B8LYTb3CurmGJiZ3Qa4t2S5WxXnFUrWRrpXlhlotroMD/fpFBgZh0uMiLRIrcp0nLtYenOUOtYD6OgX5DY3FNbMdNdKrLVWd7W2tzVV+ZXksxfrSJULGQSn5qfzthi4+YYmxxr6ealJWGiWZ+g5QowW1DZY0Cl1hHnZOJtmL3qzexlHh4e15s7WrPRbfl34JWO2uIrsWRYEFWUN1XenCsOY9GtpqdmYSnUMhz4q6PfajMd+ekgqKAco14RIharHhIoNVzZ6zAqD0BzK6wL76coVWMmKdQCecof/VDh3g3fFc7arc2nF5nnjFpYYjpOXGkeI9obIullXjYj2hQIp6Dmq1aZ6dXwkeCUcZ0h09TcJBhrrE8em5BZHSLQTiSf1CBi69N0cyGnl60eFbDU06BkmqFeoBriEZZeqdi56GpfneQab+ke5Y6eGF7aqEuXGdmwihueVm+gaWgdXyIjkZXeHWijImXwHd+cnp/tJ1Veq2SmJWOgMr/eHGXyruQdZKVc5TBcl9Fg1gjfSmiSaeJdC5nkWtql6ZmqUuhTXqkcXr/SJWLYnXYlWLYn+dZynKPt2V2YjChhDJmhDC2cL67RJlwoZfFbaJzm35nW5Vnf2VnYagjgF82YnLcnCMzfWlWwJOlPqCYaJx9Z65GlV9lqJW4bXdJX46hoKaPr9SIyImWaKunhmWmr9G7bqefeYItWHKSWXK3l0aXgptkcoTJiaXfaiVYiXOjtchgRoxjXHualLV0h9WvOnEtizHMraCAjMdga8Bxc2ygpX9kWIN1JHugrGCTh2hLtYtQeZWLeVNHlexkaV/CWWCSYJiJZYaJl66TW6KDZJb/sFjUb7HOdbGYrmBYdnuabVljpXd/rW5BRo6abNn/hKCYwpigjpZ4y4BTklZpSo1/tEmNtMBCh2M4a5dwx0+MspNGgkWNU2qVa6RK0WqkhVdJcrpGX/szYW+yZlJ/vlh7XIR8aJRtbE1sY2plenuQSIjuf9EmmIR6W2aHbo5AeaiegmmFr2pr6kZitxVsuql20IDBcMNihRuVYm+w1HZ4pKGKUkOrf3CwrTOyb6ncmjOlcIJ1m3WWlXFgcjamTi6mvVZsQqpzgsx+dXCTf1hlp8hplJGbkzevUnxYi4JavZq2oHtnWz13XVelf3eok3GYSmqffHZ7b4Crd3lMfX+Q/3hhs309fUD/hLilIJRoarqCm7ZxdYl1YaaclI63sY6ue45RVXW8yauTj6t8naQTbreleItsdbB6a5pwZpmifnu/dE6Iq4pzmqRFicScKmY7jamOXGmRQIiBs2+FZ25VtJCTeXZrtZQQcqBKfYateT5zrIGdXGOqq82jhXKXf5LNr4j/PX2OfKu5cn2ngV2Yaqlim5BvqRKWXHGTfXm0WtFHXU6coLJSxVpieHBizsdr5oF4mYdhhaBWt4ZcoakBh16PCE3pXW2fdVyApp6DoXqFY5yeVos6a0WWgUZ5ZTBlr5t7e4p6S4FtvEh6a6uAYHeshZeNE3vMUzSMg7cnWsyQWdWQj8Zu4mJxYn1hhmsbtJKtv2dYIEqEVnF4x5J6vY+Ch3SFjFKs0HGT15huxF7/03WbfJx1jN6bQ2HhmYdqoCVEWrVvLn2Jo0fLyHl7MKtmnB3SPT12T8FzlkCCFG1/k0Z+V5eTWlxOkcWFd5wJZsd5m1NKcLGfiF9whXdhmKWjdW19fUvRanKpWZlleFVCNv9WbjlIWF+0aV+knHGxw9lEkp+FoPB9zp+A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RDZmprSPtjItanJ9cb3HhazRjKSMhn9Bha1+g7KJaGCxQnNTfXZ+a3dfNYSM6IhDh4eRJ013YWZmaV1mT5d5rpeXequ4tF9Dmq1Yis9dm2ArjZOCWHiAgsmqkYDlW3GhQVS4f5CNi2dikpSlQ2xLwWSkYpaXWqipnl5Oj35RjXV6szeuoYvQ1sRqipueeoebrpqXaoR2XW+Gs1dPkVxZZZS0aoiXh4+hrmv/Wmxadz53i5czb5yVcIifd5BCZmV8OpR9tEiLeGSEsIGJy7p7u49RlYpdkYqEi4Snl3rOpYGbc6xf6ldl3pKP/1tmmcIWeJOlZtNoUaNVq4iRfbGJS29RdppWlmhCYHuYib9gMFOQtr6Xk7CIjlyC526KrJpukWTggoVvfCHeYaabbK0pQk/GUDem1y5gSH5Hd55fXBgacHt4X29Xe6F0jCOPeraNi3NXgYR9gpmAJaZ4nUugh4WYh66Mi7Z4cXuyeXiGerHDiYyaSG6JmlqydJZsjXiYfUqehn2CcWVqdKyvQdBWZqQBk6htV4BkoI6hjnOQ58NjWLSqXWtVgoxDdoxebIOPgkm0fI+Fc85ziXc5cpY1l0ynhbSJWmaxlma3b5cBnHPDfMdveHJgxmx4TYUYZrKUUYNyhmGatEVtX39xoMeZW067p4Z0vbeK35lgmSNTSENhebeYbmO4tb2ggnqObXuXkp1klZeim71/vGmYlmPEanPZdGxHQ7G9ho5DSmdNm39fcHs3iYVOel+hOJy8im+TaK3MkoCZoo+FVqCqnJFScW23HIGEm8GnQalRp5pxiEYxmEemo7ujoC40QzpUaU//k5uAj4xiPadmlJ+Ai4CfqFRSbZJ9pLAkfoNnZ5VhcsNde5mNm0GCl35pfYSLZ9ptU5eRXXqFsYyqdnOQhnrLhUDAgH96n3d+x6bsVUSUfWEzdoYOgF1dnphJrZIzRKnjK4qcVV6ylI7Dgnlus49D2ijJU3aOlJ1/bJifN8CYjbeZPo+ldJF2cnA60XVMu4JbkVV/ZxEshXF7xD1tfXxgda4BnP59RZRsf9t4cI9704pFmF5lqz4tnl6blKtuf7dzSX5vb6FnipdelJltrXhuPqsim8h/dFeOXYdvcB+Go0pfgGGHY1+QXLiIqZnLPCijuUU+0Y6Fj2pve1KOfZBqlkChYlqsmrZhXwGAZnBlq5OyhmuIRKhNbcfJoIBrg5CbVnGWtImpiV58kI58bWOtoWOZeblscp6Zs32IuYF6dFvThn3KtmBJaJBzhdqHj72ZQsO0lEes15qNOKVzVGqimKi5g6OyXauXWWSGhpv+mz1pls2dUFQ1a+VPVrejsGNEzKukoOjGp4ZY9M0qR/qJWKdwgXuXo0WAmUe0nFKiRZW3mqFFSnCtPlyjjzSBaJU3b6fAxi4BSKioZZJmgIl5pJSZSK+8dpZpjWOgbFiG6dOPum2JmZCZv6pcmsaIcLGZi7WyYq7Lfl6jf1RIraOX/19wuYJ7WlFdloLZeIqW1HehV5pqkGR6tK1Z35lxcZJ+jMRqV6GoeW1ieXKiTjpMoUTy1DG6TZGuVJ5ubI1hZKRccKoEYGd/b6JtfpGAk9M7dTSHWH68VVGrVEuYUcWMXl9uTYegeHebq6dicHZklr9xRH1Hc72ocpR5oS5oZ4NdRYlQc5p+kHudczywAVWtWp+Bj7+DaVmBdc+ZhqPJmrZpWKtYK4CXbGowJGZbXo2ifJ982r5skbpeiJ+B30e+zpmqgqCJa/awq4RJT05S0odJfoCGPZVaa5hHocFVhmSxk6guLGSfdIBFilmUrnNsUU+vl4Ztjzo0j1VumM7ZAX9+cZl1j1uWom2hbbeOaqyrV4VPUMF9cKVxjkd+Sbc+sYl3mndTXuJbEm2caZtXmFqOrMuQNJ9iTFFam1CKfYhmmF5kdFopd4BQe5B2lpKubaeTfpBob5GQf2Bur5BlgC9fWKDBxbhdtT2WkN2dSWoBepJsqHTLkobAmGObYn5w0KWGpXueV6iGPb6Bez59fXBOjI6subexv11/k16pScgzT6C9ZyM+3atEOrSDoG6sgJI5eXfCi5+WsX1uZEWO8TWkDK7BYHeEhz1zgnGKa3pXpGteeUpi0L6EMqCOQrZ/kq+vZXaYpHutdn9Gw919pfoXqH+srI5LtZpnjIJ80ZGnfmLKpTzae4Fha3l2P4Zc0L6BpHOVn7GFdmN3dMK5iq8nyxy1TT1ngGteiZWhemFgmWKEV6KoXZrHonBYZXSaZJ1NkFB2OS+UbEHelLRL3ZR0mnGw/7NnqJSKjVdmmIhnH6Vfer65dWyLk6Gh0pSDnZNbzVaAfnaJp6R/ukOCoWeOl4KezG2ypsFLalKJiHynWHLBSdVifEuksqI7X7yEpnyOaYOFJ69xQIBzVU6qPXhzbzm1AXydpjjNQ1uOkpduZpTNjqay9mSqaXeqWopKoYKSm27QhohXtWGxcodxoWWcr5ibr5SgDdSXyXV3Y6FlfXeBXo8KW5iQVsDReFFOYZJXgUKIb6plVrga3j9XVHNgV3xWuoxPpY0ue6yjoab/plJ71qB9u3eUUYWCV4tlj4NuM6WDeKB9iZFi1D5VZVWmZLrBbzA9dluFYiVS1W+TkaiYOi5wa5eSeY9qX26uRIVjiUqPnmp8fHGeioaHQYxlnpTMqm9DXJJ6eTjfY4K+coF7W5mNfXSgl56ErHyAZV67ZnBedJz/f4REfnt3oWxsXjVegpteUopxUIStfm6fe7OEcZ2AgX5TealkgKmkd21rhXmVbtlreJuZo6pioFlQi4l1gJeNUUKF/HxVVH2LMIiFar9dUSJToeGFUlCle2lR14p7i4Z1YJ2OjYrBwDF+gJR0vEivpJabXLwMZJSHjmJilHlYl5avD0qPfIN3EqStUrbHcJedUnyNpZlufD2illCfDJ1dT8GIAXeLhDKFWJ+ph6hZVqzDp72tw0AxVnGWnW5mj1taTJuWXn5a7KoxiKqFYWcYYF51pn5EfWh0s6xd49fOsLF2lZKUeoVfsppkmNFgsnWTaJZ8xQGAdSLaKWxmhxe355hoZT1mVnutYbEdO1BxoYNeW72t2VY3c4B7h19hgo7ppVxGZW9j2pjzKnZQo6NymMeyglKkg5hxjXxKnmUlativfHo8fjLywnZ+iXNVgLxMrmOfjZmLK//Ic9uItHdYYo4+jVO8cpI/kaB/VbWPgoyDuVtaX5VvW5SSr4Zip7t0O8WIeVmko2KNZ5hOedZlSqqMuo1mcXifYF1vnmHcXJ5m5ldrfcyqsaVKT8GJNHDjq5+VkT9bdqCDgnJVYXSOO79dfnEtUlzFZTalkIeql3yKXYNjijpzXGueenaZIHJzeYNzUXd9RlFcX2ducXCWhJi3U3T/1qFZHXKla6aibEGjcdaJtJpfsKd3QEpjips6WFzBTYE2FWGGZoyAfV99vYmtxa9Qnp03V3m4QWWjU5Z7uGp6WIi7bnMwl2d7Rr/BfGCPYJWWf36JZ8FdmoZ5RoJlj02Tmj/UYJNyhcCBawGhmlm0smmRhLaifZU2RGhkY4aiYYyZwnu8hoF/c2NK5Z+9a2lWhZ6Wf+FfTGyHTG1upsdTl3BxXrOwYHopprN2ddiCpGG2mbZOvKNyn42MckBFmXeCZCZ9i3Z0UHZqW5aGco1lY5mjmWqwba1sgEpqTJ+oNZOESoWkgIGBJW6uV4ySqsWAkFBrd3qVfW5rm6iYyFpdl59Ka5FLq5LAhmBiqZJiU2dTfsVzbnx7k3p9O1JuKqZubrRF0pbRaHiEYF3BlkdK3VxqUmqSkf+HOWJzEHpOjVB1hnaoZrDWWkeMXYSyVkWUa1lmnFWfa7SGh02DZYooY4j/TpSJXIhnqYCiYJWRyWpeZn6Mw6HEjW5Sg3Nukztgko+nuZSDe7FlztWiq1uFWIW3V3OYUJRKRp9cbp6DkUpJiLOgS0KGoINsQ4NHjK7EiZeNsYenfEunWGd5mKCir41ralOZoJGxh1uSWT2TPIY3PzuFqFSybZy8jKG1f9k9fmJqkzgBmhhFUlSKZH4ea9wqWbysxoepu0q/v6F9ipBqsUmSISXKN4yuhtVqSXxh24R6rCZdoTB8fpcEeCx1C32VpWJVfLpeJbVeO1q2numUmcKgUr5raW+iX5+Hw1aUgq1pnX9MtUtkjF9RgTudHkVs/5l6f1KttZd0ZGd5mpbrfLW5b1WfaLJ7UmTQKnddXoeMh2GOU2vIcHmVRXKQqE22UISQwPbIbNDoeWKIiUWIhn5mtVSSxJeCZka5dY1bfLVGgMuUmS81ZYVsUayAcFpiJIZxv1NvrspledaLOHeaNo9qblxVJokasF95ctAlxrSZacNnVYlEZXp4j4eas3ZnpmaJeW5CYHyUPYhtbzfyNJepXIRqnl1nb5yXkZS5lex3womChkR6dr+1d2+hbJG3eYV+vmyZdFWRgs+CQ8lJgqeUuYVZoIq4hzV0a0+Ip3zbhYMnlIcynEm8fVhjqGdgeI9sf/9Un0uBhq+qtW/EhG25cFtwro83h4ybnYsskXpDrHN4lYdyma2RXoBUdJ5muWWeXJ1depSQWOWEgbV1gVyeYW2IhF6Qi2enYYNaqX92XoJTdWV/hDQ8nWCOc45qZ2mocJxmZGltAXtws51gSJt2OmdzdoyWhYiWn4RPcq5xjXyZY0tSvEXnnS3NVktGq22EnLUkgH4PszIlyJUB2qitn0Zyapl7rFS520G2km1EJJhmQ2QrqqhrITlckG9qan+FaU9uS2ChtJpM0I2ktXFOm3lgQz6ONV3ukY+wcHBii6xPvFqtal6oGGplr5/6kto+koSYVjR1iJl1lZ1ZpqJ6Q1agsHmZZE2zM4BOhC/IdL86N8x6dU5pa2aVhj6WgVWh22NXl4MR2WRTuyVO6LY7dJOEbIOZgVhkXoBITqh4XnKrf+JG85HsOEhvdMFieaY/L4RvUkN8VLupL8PLd41PZk6kYGu1DH+/YojHca3del2uZW1iDmRYg2nCsqr/YXqEpcBep6CKaH9OTUpYsXRjbWx9lU+WNrRnaW9qjZCZfo9yqMJHYI9/xnXgf6W7iXSHjjZ3j5RocX1zonprcI98T5OjlZmTj46oa2xalMC401GKjHiUoKwPrlBjUYVwnXlwi29xlJ2Jm5NdXaCOoYU/ni54pVEpy1s3lomcgP+KnaR/dGJ+lqluf4xvKKZ3fnGcpaVlskqDk1y9gYdyTK5vX1NwhGBaaGVQfaxnejZluodxh1aIhnl4j6KebXh7UJqLxmg6SrLAaaOEeJ+Fi36gW1xgVZVGmIpKaF2pP0mTiX6SmXd3wmuJkm1rgnuMnf9dUmiJTHCZloSWcmWedltmSF1Se0O8gC6jkyfEQV9VemufXH+O1WmKk7COlYZgeW9Oh2KeXaqMdDgSQmjKcWaXgrjAXI6qfL9jdoZgt0lxmpSZTJuNQfygc3mEmjpkiUF7sXl8kuLAssSvhET/P5yUbHSlXKq4pIJFFnCGZYttXKOqqj6HRD2aKDQxbnSglo7KTG9wkVqjXJrVTpyfeW7DW0VvLLeXpS6Ky7H6XWt1nWaLh7qDZJryslpNYs+WZs6l1UOewadYoI9RvmuToqptL2uSd2RfnZZgX3iFljpXnU67Xv+wnelJUVeCPVs/upDHZH54KblJI5ZaYmN/QaXPk5whuYVpkU9adGgvda2KcKOIJpmXdW2cgGOGjJH1dYhpZphDy3dqZmGw5IeYF5XHs8HMunmNuKyWMmS0Y7FxY3qoaQaJZY5tfYn/KEtUWoiLb3avaJLPlEZ9preAZbvBi3OJgLSSl7uhX4x5qHuYsKBaYjuvVoli5LRbbTBwcXWDeaEH0aymt2FPN2ubMUSvvlVsqpxIM2hjlKBZc2h5bsxNYoCbQVKAqHWFZrRcK6FatdmAc16hSYxS1J1JhYr5PWVlnX+IM1l+eJJpOYSLtraHm7nsnMBqmmRlgFxmwaGCdEiDe29ig4q6TsqYe3iQkFfcmXS5mG2cfIg9fq5uU756pIVhbU2KdVZX/4mDzHEte6KOkaS2sm9EmbiarZ9dZCiFO3V4j4zCYGyacl1IU7VvaQGgd59Xh61qqcwndn25fcxNnmHLeXORm204njOPZnyec5RTxleChYxjolaNfbykfCR1v6jaeZKMfIc8p05Bq2aKhXVFlp2/g1dpwnpMWX95X6F5gpS2DHR3yIKjVXxWbZs1SnG6b35ok4eOeVV8mayZL7OKPbyJm8l0WbqIXtF6on/XZXeeY2ZatgGTOmxitZObtINWPmlow6iWn3tjqX+nmZ+cQzOi032XiXW6q6GJe3Z1Wl6fhqSmjG9ZX5uhaqVMgjy6c8dQXIBLjUOxwF2bYyB8y4x4flZTY06oyJXUbVOvb1a7Z32DvGJAjT4/TIBJbVpefWmUlP+R2U+MrbJ2foJjXKehZESLa4Wonm6Fd1hxU2u8SaNulTRfaoJ6eVB65I1oMqx2ToY+qHN/qYlxlJJuPm9XbH6pdXV3jK2Ci4JbIjhNtqFuitOup32AhVdHqnpq3JGTk3z4l22PgkNqfbeGb1t9enyzpKxobnGJoYGCf5VsvIh+rGtKpqqOglBRcYypeHl6WaVIcDRWiqBZpI+oq3GCZ4ebZb6Uom/MfnqMfZ+FfoR2PV6ROZBeaIaCv21zmoBrgoNlaIh1s0aobUOBYKOwm2uuiaBmc5SWdoyU/59rYGBTOo15mm9lhEJWyYtHWX5miFp6WKVupBxzgEShZo5wj1V3CzSbdd1w3YeoMZm1XFWenXWgn4eAZJNCUq3IgpZu0k16l+eQgYeYrFhhP3csVPbAn0SvTnh8ATp3ompfgpdXvW2xTrqzkLVMVIe7k3NpH42WBImFnk6oeiqHkGnRuJeTnJIEWG6TWVupoXu6hdRdW6tQplaKmV+8NmIBinI/YnaWdux1z3Bbhqex7zekRF1gEDwDVWGBhppE4F+HIppYW0iCaiJgoN0jsnp4Z50vsZtR08WEYiwHStF+d7/nV1BSYHB5UJpxiZQ2ipOnnmevquGVh8Getn3hYGCbBVV8v4pWh6LGeoZCRZRUqKqQlUpFqWCNiZh8okhsT7Kw5nKPfYg+bCp6r7KFIoGTOEeFUb2ndlqgTIR/eN+/f4NrpI8mrhSgfJlnhnSViamaGFqmlIFtf6CIvw6XhydZzVY8/4OccnGSYaTEm1JeWNFTkoeQUnVxjTg1w2dhmKq9SGtjjGziT6qkmNBcaHGvTzm52Z1wmG9/gj8fUCOHebqvZ66Ec7BUOlqWXZhncG6Dqf+JXoTJm6WBOklfp2WohpuhbJ9hloKLmGhoZLXjdTY9q7FSeFg7etQvWYnfT8t9a46xbouTWaKHi2KKZMVyjGlrvcKCnGJ9dYd1h4ZR44BxpZSYypB4o0CGt0Z7o2llp3qmkZFShL9JS3c5XLZRbHqSxLV6uNF3fYGX2kO9fsRhnyzSnG9QbG+nW8fHjZdMg19wanJsoq1gazBQe8t8n2Nup2+ekpuNOaptSQGYRnyuWHewT55ppJR9R45iUW16kFV2ZnmZoK/QYDRHSoOsaqd2k11jfqdri2ajm6ZQdZSPvU55fSaoD7RxUZ5zh7GoV1nUgYmX1LSEfWa7pnFuV+QpkWiOtqxCizLlMYk5R5q4WJ5lh1t1cbh93IyG7YV1rmCMfW+plHN4PSKI2m1ohq+mmYONYj5hZc9chHled10yhAGZ0EBjKPGGTrrDuZWinW3HY3qRL6lyjKOblIE6n4uDhHmiiHCZcGxndKGGkaNmqZCbf317YLdptneYZZ9dc4hzeWOJhmNjdUnThJSbcpqYVINxl3yOiJeYp46Ip5ajQcKFk3d1inPXe2mMc6yHuKJkmCBRpqJ5emp/V6iCUKWqYkt9iaamk3JgjJGPaoK1bDR3AVaol35xVJd2ZRZGgWEkbkg2S7O3xbeoxX13ir2cdqWcwEuDNIgZtlzWPDNPTIWeKGeZ0qVmvpR2g3rFo6CaZ4wBuWCUTptId7bLpXqSbCtzgFiIVsRMmJmUoa5NZXVhXY9V5bzBRnR7QIOKWVe3e1t8Oi1br2Z/rYvWkkShb2HcVsdzlTedgJRzeHBpW3+EbDlWinMeZ0SKw3OxikewbHWwo1JBr6lsdo+SaIB9iuidVZd3a9NsVZSQcJuIi3M/kmL/g4dABcRi449+106nU4hKYFBuM1lrT6GPxIVcdpjNs11Gg3XtUJaZfY2wKjai0amudaNYjYlyQXeVipWscm5aQsF/K3GHV4MBnYuWi3+3fbRyks5Gr29xQWNcTIeYflZMh8Oug+eUm2I3iTxviHzEaGh6PqKWU3l5P1Sr7mpnuHqMi5GkZrqudKSIsZJ0dMjNnlCNfljCuHSNbmaYpqEIj3G1gm1seV2rcXxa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dGuRlbNyi466W59saLTE07iGabyZli99codumVBilmiIi3dFinSXu8yMeXO5l0TGdn+pvKyfm6HFVm51p3tbYW+Tek1ycYOG5mqQaGhOe1S8hrXBh4ZJjGN0VX57cIpdfZ6uQYNegrfWrzp1jKpwXnxOAWWD1GGvqYtgYI98rXSecz+EOmN/n5vYcIwTUJ5PXy1FecNPjF1wfIQIXmFJSWpSHIVPvIn/vpmgW9ur2rkERpqdUZCI0ZaGpINhf49bmaJ915g5grTEgq/EjHxx/4yjdVdjQj9cf4SDRXB2qHLIqmdERIm/RX9trXN3u28qOCx7eEaZoaFkXIOHbIyATbaHl0rKtz+gYn3DK9JKjbO4lV9cRJlxfg2bpUlyr6K0aZCcflyTeHKrLjFnpDsrfoCPN3uif4Nil3tVF+yolI6hbVOYqrapx+Y74L/XMZJWmJmvSqx9a3aLcsiAZD1jfmKjTF2FRSZ1nliek4hpWbxcVYrriFJJeLOyBaBdMv+gnERSiKWMlHCHjn56hsWFhF8hfHaSKUmto7dmNqjGYaujxnaPUH+Ejq6+weN0cJNAOallMICXT2u7sF+pbl9f1WyVDGqKYWVbXp9vlr+kiBiOTKJCWMNGlTNUnLSCtzZLbHBvlWA/3/+HzUNya4dnbKp6anCMhqpYiTeSmaJiOFd0ao+oX7qGhIZ3mJCMmJpAdIeiWIN/TpFuYXtwaJNSiWd9pnmFanPRqHF1lqWQfEmZcJlkwHSaao+FfKWEj0RgmY92h21lepORan+Kr7R/cmSwj3yBYXuwS55PeUx0d3CBtlgxi499moCYkHqItIR0bWWtb3yAl4K9boOkWkrJjnWs/6V5eF6RpIZyUWZIhL6inziwgmFYaTPFj6R5Z06wta2Nh3qhbaZjXMtkI1CQjmW0Zn+qTqV1a76YOqISTqeSTG9w3KRloXu5nKctpb9RJ2svP0vZZl9vt6pphclgsH6MP2mGlpF1n35mMW24fEqDvP+WjX6Bk4W0Z5XCkr6xWMhkflqvZae4j09kRYpwg42RbGq7lr13dISvf4eSen+nhatwTF1zemuZZq4vcXqWe7xtoVaYcoFUeHN4kF1+l4yaUv+UtbKBw22utFRKti96XKWTZ3ydVbmbiotqjUmJjJJ9a4ZNip+Fc6h3e3GZgSWFhruBQXBAkaaPf2xpjYBMeH+ckqCKgY1qfbeZa2hnU517w3ifsUScq07bi1KZe4SZkHCTdFCQf6izmoaSirCmmotniqGwYIeVgdOIb4mujkmLWZiYTmRrgop6ZlSpeWiBSMGHRXu/grJ4ATxQoDeilc/QmXlcpltV8oODr2libJsebV66kXTBVWGFqHCup1DBvDJrv3F5sId0QJOcUIdkq2+gkHCRtaiiX8qLZslxaYCGj6p7MniNqGxdQIGHrVPO+FH+aprGAbBbbUmCUpO3p4J6cGllX4vLYpOiuUjDqm4+k31xcXWOji5nRomFeVy3YrB/iLu9mIh2mWC6pWGCloZuxCidkUeEkj69akm0ilFtV41laFXSbqOTm6N8cJ2UyYaTvKRYop12hnmPvtV0WlJiPHJteIaHfIjLl7BoeVUgS5WVvIunn4E0T2GlVNeTqYSNwEFTbr+6+dY8Zq62leaXojAsQy6gXoSe9qxripiZpptelS+DT0OtVV1ianhnfZ0m64uP6od0OKZ6h5pdc/9nnJVNmpRfeVnAgMCUjKL/hml3loyOpXw5e5uZd4K3eW6ugKBGpHuDybmRdGiyf2ifemqCmLaHn6WusHNwnE48caByYaK6vZSJk4ZzcYVHc4RdeJuJOWxkuWKnaMClao6ZclSxak6doGiQRbBxYWm/VlN1ZFS2dIywj2eOa3N/OY14cG5wXqx00YRthW6Cc5PKi4iYUI+wwoeJf2efdbWHaYCCn5ZScH5xeLR6oJJl3WeTepZmlIF/nLaJdoprcGKtlkl7a1uAdpqsroyJgXiDled9gkjXZVGycpyLgMWAe3OfemNvdXxUmG3PXabQmml5X19m/5Y8bZuReaDCUoJykaZVmkxkaW9AUV5FdUuTe2Gpq4Cf04dXa8SPgrBso51Sa4J1QpZCc19Tx1V6KYhlj6dyXXhzlqrPdnSCsFmvRkCTbLmNYSJ+T1GCvCiCk2+leHOYZpKsQKm2uVbCz9ByP4dyjKFJiINQg3+dl2pLUJhjd5ykim9bAW1DgdeAh5uCeIMm3F57bGalKLIEkJiYjI1ukpRTdrDwh6iprJLikL1wjnmfeGt+fYGzupOOXpOJfZ6sW4i0cZ+FaDwkaGXVb6FHllBhX709j4xKeL2BpVszR4qez6xevs0xylNeWIG+eZidZnhxbIkdhqZXg83DopWHnUeafaGjea/Jc2ht4JyiXxpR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WXWpYM1EgDFvj1WTZac8UZZgSF8oZi+wYICvfshMrIs5anKaekWeO2+Mpal+wZlr0C5naex5Y+CtP9BLeIeWR2cvy4VYdoBshyJmY3B3wYxTobhaWnlZjo+hkoWzUIqdgYllgIz/qIVmvJpVepc/vIaklV9hsKxplGVyep2Xm1mXtXG6OWiSj2NSVKN2m+Jid2SQoYB+Wk+YrYG/hZ2TZP9+gVhXfKZbk3Gh8W+hpTy5i3pyiUa0WKplQXOTn1Z0jb5ujItwpKh3QH6QR590j2qEcXm+PVKHZo1ydYl8OHPFvUiTp4iUS429iZiGdp+4qGhbXL9Rc9pgw2BlbDFyZkhwv1xJPhxrfHS/g0aZgaeVnDH/Z2oenJqek52JjF2Qi29NkVt8k1yIMH9QfG2leWKCl6Ntg6aTbWpOfKM8lHxeZWyRZIOAooPYlMqNpky7T2O7q3yIi2WxToRCrWLCcXeEbW5maoOLQnSctnadkFq5ckV4eXIxO2ZzgLCMSJ2CgUZoKT8hbX+YpXGcUalokGqKSmZvmV5emJn/oZ2ZG6hpuhqNSHc8vGmbd4h8s26Gm5VmufGCiGtuX35raVSgqGWTd4u0aWhESEVss3Zgjn2bWm1cl1uQE5h7cJ14cr7CUGzEZ0N0TUmFpySCjmgXmqbAqZNjZ6iHV2Knt8GwMSiMPB071nNlfZSqenmlNmw1saiOkHY1ebvycHBLT7lkbWhulFiMpaRIl4OIqX9QVJFQpDKEY2+FkY9wnswl/690zZOCtSVrom9ykXVwnXWCbpnJUlnB2Z5Ko3KlTE1ZaJGl3OCQIqHG6qHao75m5CmVhYOxnp6WzXKUsd5GiLZVb5NoUm50cKaTVl2I25jCmLh7ekWFaE4BjXG5d4VfekJ2oYujTpTGWpt3eGZEr5Yym3kvoK9+fwZicTiFYoKJP2pVoM62Y3OwsfWQfWNeVJl6ajNwPVBLdmuwZGyAlWhbco57bYF1UUwmd5Bft1l3WlK8S2TBXVdCw6U4anKbfHzZiC93qziShm5rvYw7SYByeTqtK3Rek1eaYktkRXqoRsR4aHx/S3mAuJIBh65WOpmTz6Ghh1mmsoG4aWzNmZnHidOimlFaSm1Qr6x+mkhikr3RoYSgz6lvLreUZLhdcv5ti0uZekWhwYBtXrE3hEwYi4O+X3RYkbeppqZn3ZyifTNkjLNtAZuBs5zKc4C1pkiRoIUgk5qGkS1WZW/H1xyGZmrUwq5LCillZr+af1qJNIB5W0SjQldgP1g0gd56snKhJp9zOZl9eXfCY5L9i4Ewg7Jqnzy9iVYwX6xDSYCjTb+TPnNxnIU3Y8FpeDpDqpqevIhLm/B7lAR/sly4e3CWwJaCdot9dTySUs+ThziyfnA4VqJdnIQJp4ipU5WHgn6mjE15hP+pW2S6D3iAops1wKNzoKbcZnaYOrZwfGOSW7OdUXRMjnmmqkBPdYiCoIGvbGRXakV+mNhhj26J03MnmXxenZuVKVlSoFKkW25vbL+GhRzhd22igmVqZwmEgJ5fyoBJanWAc6t2iI3COYGYG4RaoRyXelA3d4VTdTiVYJ20c1dDTbHUzn9YWGJ2fJWdrHh1wmRgQmSBZKpZ0ZBATWB5nJJlhH5zwlybYE0OZNRWSJFptKtXVElihpyGWKuDurRZjVqLOmBCRZlQX9GEAUvfj6JLjlcVjIWQf4plWVWyhdRXiLyLlpOcfcimgYR0tJF4Uo1CZE1Wu1JUTIIwTIejoZFePDtqctOLX5ah/3t5cIlMokN3jtUrcESpiHqGOizAfnB92mmmb4+LaValFHLDcpVWeXPOZY5Sap1zdaXGdYdavXm+nImMQIB4kJ2WsYeDPposmFFjoGx+gYi8kkZhfUCsnoiIeVWmr3OHfXiApJ+ZZJG5rJBykpn/ZkiEgHGuaI95g1y8onpU9mBoaa6pU2+zXX+Emmt4ebuqUGiojlRVWXedh3aTfT+WlnSNlW5HU4WChLJfd6dmkpFGZppuVoCPlpKUaT2bhK1TqWtwU3SPjJVlhEqUmKuyfnqGhNCd62V0T32/ytaCe7/T2K9RpZidKVyhqn+CXWsxmKWGaoYMFmNBDYhpUxy5tG9bap1Wrz+hk/9liqGhh2FZlqdxJ2531YGiiWyDYaCVSHjcbZbAjpZKli9smO94ctOj73Wh5HqcU9WMrEcwNoOP3luJfGfBfKl+nbysvteCyK5mjWpGKpudUG1celNGpItEmGdXmMqebrF9UYkgvyNOc6h+eHyxooY1aXOpdWZ8lTt/TTdkdsmjUWjHqUTLVVLQ6H5zoZ2Uxtl+Np6Mn32Ogld0bp13pSSJZ/9jamO+PnadlGBvlrDTXUJPc25firiDdnZpeKlwiIHNi55xhL83frh5X+ZnYnt/4TiaTDaJPs9QZpnRRktmY4FRsCH/sEaif3dDZJqTg3eztp1Np1iqkLjSnFmrRYYKfaWSd4BrVIpun2deeYx3dHWngIqiUnZ9kbJgeYtYQYmsobKeX5rkt06XkYSDkiORep2WTY9vdZi7aD2rm6t3fnF2doqfRL6LlGmCVIiVcZGrX5GVl5N6cI2HdYF8Q513poiaXJ1gkIlZr3RYjIuUNGJyhW+AV8aXanFVo410Mbi6fz6BlVKPf2tcb3BpWLF5/4mxnbN1eY1/mI2WbnucyJ5keYBha2mlZLSDjZiRpm2Yml5yd3mgYop+nG1tepdVpYJrgKCXW3FriKnjLxpmSGmYbzVDrasgapR4bFR9h6N1jpysfP+3nGeCcpC1WF5XW7qrPMukXVyWZWSZl8eyyLlropd0vpCWf7mcgqCSh66Hg0pdTWONdoGEUoZ+U8WAP0NAdpBZeHBRd5SGiHi+nZ60ljl+gm+whIWXam2OYly9jhjNSF97g4tAlWhlvmFW4bJKekiRdrikgghYlZGkiaJ5gK0gX7KA5YqR5Tmrc4TAetXKvcJkHMqHT3W4fJBcUaB1VnKWymreTQ1oh1gBznccLLpjYaBKhrRSF3AotYWCmzAyg68okm+Yk/gxUZguduKzNdNyXoGmSXF8X42W/DaiaDY8rG2ZsKt1irOZY12voGKIS3eaf2CGAe9za6GFl4d5ZK9bgVOTqoBkmH9gbk1ic5PFXE68ib96lrh9o1W6VYqdfHxcxU2IqouMhoZbfHumnJt5TpuEvIp0d6d6WJNYfJmChp3BZWKXiZGKiKk+YoSpbZfYo6OPa3N7o3SIWll6ckOMl2KyroRlYI2Vg6VrhUh+h1S1q4yNv461f92SVn8xm0p8ZUlBW2NKZbRYiT9Zn516YaKkfbBul32fUKKAxmVedGBQtEKRaY15ynZrWnrjfESAnoFcd32KgJWOs9a7u3mNkWiqiZtsdbV6mHynt/9Vqn/Xv3LCnLucTZnPS4dVjWxqB3JxpUQ7SH/cZ7NSQzCbnXkzjcVamVd1OKWGU4eDgCdcZHReSZ6JJ32/gLTJ0EJJan566IRSbox1ZGCUmEUkUwGZIjCKI5ZbZqyyi4OTvFfPSWTIeHpoTDyut2xFbfFSiI5qhJ2wRTOFNXW1R3x62aV0XK2YnoahXmzqw4dQg8Sqy2SIgW9XULZrtnRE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aLWObcqJOLqnbY+fioQvYFo5dJphzqhwF3qOplqLj4F9cXS/R22Bpn2ELLg8pKOkT4GmilyPfluVrcK7s1xaeGphgmJyZXu5gWhtwZWAX5qPmX3FUpZPS4evgWyEWmN2Da5zJGRh00uVkIVcpW1OaTJvoJpIzZhcqWHuLZKLtFS8fnuGpF1wSzhydrRndopbbW2MaH4QkSaBa2abAX13NpO/fGGLWFA2Tm1sWVaaO2mQbX+Th5uJk5pVlqwyyMBqToZwa2Yp0oKhkKRicKVyy5Q/k8jyqCN6rcKBymSnZ4Z/k6qMmqZnYY2XWoN7af+NYZJxo1DMpYqYY1lyl2RVv4mRfEp9615+hnqqk6uelVl1jH2BOItrnKhydU8LaaCUk4qAVFdmtp+toH5jwJyIQzpqXoOmUpS5vmtNa4mn6uNurpI8WpiGzX05dax1P4LHqpWIZGJcU0GcwVeQhpCZn1W1YqWVXLePlaR6WHJ527iihJZjaqOGeLJyATSTzn+tlIyEKGdpX45ZbHyrmYOscLRWqoScK5iGrMNXXJJWkW52fJJJu2tglXOSWH6EZZ2EM3V6apN8eU2AnYhucnVnqpKQcpqYbnmDknu6hHFpQEtjX2mCpHDeXWipdGF5Z71Gd5Jvf0yH4lG/c5mN/7lYZWCjoHJgf4mSWq9edeOIYES+lUZ7boq6ZqSOi5Vce70+QYWaXVlEWnZhWWhWcomYxKJVqH5Q1FNgmXhsuMp0aqaFn4+7ebJ6Zb5Ow36lancjqLOqk3lyfbSJf56bO7hmg4uKolZ+eFqAfIG2e16PhXuilXV3OYNXuJ2ljb5fsqiHQ1nVdrFZnIUcZkSRtWm5eHqTToRehHfFe21nXnF4bUVeX3qyXo9mckKmoZuCkZxphYuxhVV5WZBfpq+Tk36op5tJOT+lang3eqw8m5yEdZsBX4ile4V/dYlhWlFbcptScqJtel+Bpn6sUoVsQF1xclZxcZhcaxxbm4irke5Tq2g2Yo6AhJIadXqlI7w9c1sgkbFtrVP/m2dtj4GMeauYKZZ5mzKVj5m1a2ZqoWeUstdmYJtbaD9GcLpWb4uXPkBqV7heoBe6kIGKUZJZKNKCtNA6WM85T2R/x06LqZs5lc6TMLR5eWJeqJF7k1aihjx9Vps/QjeNnpSfich4ioagsnBQvomXBLragbDMiFOGUGJPYJRmEoFiuMmrmYV81Z9jb/eJkaJrOGlgQmRiC0CJ/8V9s1+AWo9scrh/oIOHdpBqW3lyFqdLjzxMmnwXc2RhxGKcUrWDZYfDZ2ughHbdKpKkhmUycs2wipCpdIdHen2xczSdZLx/XH9ih7mgZpSqro+xUXxoX7hOgmtin6B4koKQfm7ix5SBhriLRRa2h1GEcZs+b/pJmLVt1HM2rVG1fnlugd89grK0R33KqBBnupQBr169a9L2rZBjkCywgNBtd2x+T5p7OUR9kWt3bnxfca18YHc9gmhtbHVua5W/jamiecyrwDShaJhct3Z5XWZUp3j+yweCVop2k6iNabSVfZl+b35kgWM8h4R2X3mJrYleO7yEaGSRnf+lP5aqZDp/pZZwaaZFfqtmg5t9lYuXfppgdF5Dl416hnCJrcCvtabkQl5ngFmJibpsf7zrqoCWi42oYaOPmp1tSYbZhY6WpHKKYK6TPn+Hcpl5WkaxSICadHhQf212pLugZKFbqrx0iK1Dim/Y0bmEjnRomcZxa38/TWqlnYl9ijmm7Jh4Pn6D/1B2aJhSQJV6c2Rqh4wWZEV9dZOKmWi0dSaLWUqsez+ya/I/0W2IKpVOjplNhpVwdZ3HmDp5N2mWd3F2o0RfM5BxvuPX4I3ZjoNR556ahOWxH2zMe12DtDrElkg8oqRJWODDTsdCevv7dmMhl16DV87HNpt6WGgORYKMT2ZOZXYpvDhLjk7ERG2RZUnHhXtKo9OHNm5VmVWgoob4U3Uqg+rPd79PZT06N5PWAYeVWo654Gm6url1WIJIjSJjilSs4nKYXYp1fJhmhX1ioc10en2zhoFyW5WGXUJ3NFJ3uo5Yb5xtSl5oO4xvV45RcnWMfTRZfmd+dUpeWZhwi4HNstqFo2xih46KtL7eqpMQg/+4moVah2KThpZvhmk2tMZ6c2Ztm7OBeXNnk3OQ24SWgZW9TTaJklGHoJ9ehVhQgoazbl14M6N5dWgq67pxaa/Bmt1WOp50iswPzS1X/9NTtG4YZGNalxR5xXlhZbuhwFWTcJtioWZbsQXGd6KflT5TVhohPVT3X5W+o7RheMzWXcNXJ1dmQSdvlxVrdVh5FIV5YeAv1Y4+zuZ3MrX+fJUzkqSna5yumJ4qXC+3grp1dI6AgXCEXkq0d6lxgoR+iZGXZmWKmYOclXldf3SGs4NAfUNzgn9/k52ibZ//SaWdZHJcSqh8j4VIXqZog5yXv05YYJeQcZaYrj+hfG+NlYVIa2eceaSfZUguS37SrF1bmFuNsauUnLFjq5LD0UqiaLiJX05QfsZbklBfkHmjqgF5glgkcJymdaFbeJM1h2JHom0ofK93bYSBokdcj69xZHyVjTO9kltWhopW43mMkqmVw4Bjly50Xi/bYnknmWeHsMB5nbenjIxheYxqvFuQZaaJaE2kxT2ChDO7gGPGHCdakm6zapHBqp61mp+2f7Wfpmqfa/CJICi1kT9dfFk0r36Sg8xajkeLiIMrikFosMqIapmsh4mjUk9peVtoah2IzTO9dUN/nHqeY71yYnic02pNrbxIen/AZymWQYCUt8OscAFlYHleSS/maSiooLqh0qZLm4CzZ3RQjr5+k03aeDwBZoOLVqSKsV6ro7x2b5NKro3GSa9CVvxdYo+NdUh7a5l2gn+RbpBugW5+fXdtv2CFizO1Wr1HeoJ6olB/YVl4rOGleqGBh416PpuAlZuNeMhreqbJR3iQXoG0v4RiezGAkstqTk4LhWZJe7cnUEdzcJh+sohrfFuCgHyjZVhnsZaGeLtRp3+Qi018AcRoz2mCzDxsY4pqq4XJdWU6sJqMa15wpYN3qZWrY0iFhIGdAS5smG5WsFmzNGezhZqHgMyutrIP1ZqYXUlfY8RrQoiOfGm+otFShIa2oKSZZUlkfrOik2hYeFtEr1tkdG558U5iZ5BES36XcmNffpqh4hyne4+QpIWsv4RhXr+RbpdIZozEnoyJgY5rd6Knm4M6klVjbU3/wUG+bqF7l4OCXqKMh8K8e2mFmXBRWZqUlJdqbJWpj3C1jXaEjHeJjnRUuHmEsZ2peHuJmlmenougYoEnkGKRiXONrDWshZGHw6fZsHCEcFd9W1qYdWSPumpkJiSgsJRXt66OW4VEc1dVYnqJpY96oaJwwX5NL3+ZojQ6YFSEgYaXdrqocHREe0trjKNvg4FvhqCahVdlbzWIb3qedIqJeQF/okZaj1tkxFqjgJ95kdLCiXBwVXqfWT1gmyGatl/QfWWYWZy0SqG1YpzEqM10W1WdlXeHjopZPH23koOSZkrLlIxOa3WwiECKm7F8lYCJf2kueX1/o3JVskRbh7yxirGLOpaBf6+BsbKSNqNlrKCsU3U/gx95i1+YO2NqsoGVspfHY2Vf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V4tNaafXrnyAZqGvwr9YRVMSWXV0xFfBN6s9RzWVWptNvoqEnnyjHXxem7u2OnpsOU40j5SQpV1xgV+OYoBaToFtnWtGUoOeW32IPj6bRIXAhVaFocB4pHvIwlqIvEKzalqsbIt0ioJeU3R0iEh4cVZiVqD/aJ95g5p2jWmviYt9bW+ix4Zidl2BOUtSUINzgzdcYZR2NU+dazevgFu8X0Fmmalrs6yYen99RL6BljCakG1WkcDSa7Wys4N8gnR0fZBwkj+MpJVulHbBfYNUnaKVaXeJcYB/m5Z6dolBmWWxRoWQs4jeX8OjrLWNT52neUW2jFBycXNhZZfXpFeQpmSCeWOOd8lzaG9EY4GiMo5NAZiiVbm/lCOKjIpola3YQmqev6KFRH/Vo0JtuFwxjmaIhn64l5KXuk22iIKUlFqghW5/AWhygarHjWqWanerTJVrV5lXbr9ok6dDUploVTt5uzxhsqfOdICGTrNvcqWjw2yYeLC0sY5alWd2a8enRlJ8fbefNVykiaaGdDtAjGE2mX1ihzNYUZ1US6eKuWM/cYBrk2d9s3V3e12caqt4TeV3LbmKq5GHsoWTaYl3U7FDcz0/XZrTe2pxf2KarsKRQ0homotOhVyWkG+DknOEh3eJd4JuXmBozKRZuC2Sm4dXOJh+Z1hujzdzVob/ZI2HjkaPgIeVX5Rweq9ZeJJOgb5wUELJlYl1lKGWkohZnZ1wPrGLso9/nGVzUX+bhVx0WW67eGphVXZsn/+UamJCeZpUdM1mq6TRgqt6WH2CTnV0b4mBN5ZWzcyGoJxSdpeKHqOZq55nomCgXvB3UJaKd46Yh5N2dHZ3nJx5f7yUSZlfXHSVe4W4j7sxqE95ZmZmcmF9aX9hbE9RXYiGjl+WJlygldZ/hXpumIJfZsh2futvXWS0gLtgmr3jfZhlT4JfmMeespJwpGGhKpxRv2gtArCsamq/Rry8b3SZkJqZk5NdiLKKmXSXpnY/g7o9i6aPMBL/d596l3uoh3t6fp39UD6KPpF0w5e1W1GLZsB+hl19X1qmInVwUn4ianJwLnKckZGaiJuLOFiKlNyjSZ5LnmlyWuN3llmRWr2ypnhmW6eDjoWEe3/jYdRcg49eajNBb5uFo7WVfd6519FhW5pgqMnLkYSsT7aLoMGkmxOA1IB8Ppi6Y6mnMmDSMS//boiwn5+UqoSVgclaTWKUv2WCwYOShHq8W6s4wjqkcKg0iFExcYZKfjm7M3LWqM4+i73JspXtZtDATLbhYcFMcJY+QWhqen83k5B1i153RcwiO1qbyVygj9/Hf2+wdZJRa2V/WaeL8YE1iqWGXKVHARG1gVU8dWdEh7B0ur6Xf7urhWaMLHiCP2CtkjJhbooqKWxYmspveZS4R0uKpGhwW3aRb4mCfrKzr21oKXa4zZNeiIiWZqG41/9CkGIBVbOUZ6xzzn9ZoyupntvxnYRQmEKXX81fhYish4NllrZ1pWG5o1E7gClLoEuKeGN3uOFgLUR5QH5nRo+Q+4KUgig4jWe4eEqHOql6K5uhxz/IvHRaRyvvXYWXoLWGVX8IcpL6m8JyZcDMoqxzo25ly6nEm151kagvqHOYkz2rh6HxaW2PWqhHj2B3k43Cgp6PqmJ0lFpQtGtkSFOeeoBW06H/iapeVCyBmcVVcap7gV6QNVU3GW1Na6VtjrBz0IisWJbTtUluXnFxhXF8dpaJrbhxe3dqi4g1Cj0+jFloVS5cdcF3d7i5oaq4kZhfkGKfyVB5TaFy6F52qpG42cd/iVSSbX+JQoeNzYiWx+CrqFaFi2lZPnCRl3WGWbxun2dwbI6MlLC9dKuptJmD3S1ffXmGVzc5vZE3hpE8dYyKi51Kh3m+M4m1U2d7RUaEtcmys7l0hZdaq5gvP92IS0H/hWGUgU+Zi0CaqqF0nJBgcndSXuCJg4DWP2i2zYxUqaOCwb9E1hd+a6xtw5t6t7vLbI55vQF3e32dbzibnZGj2nxqWHN+lnZ4jE97mIxid5OCez2JOhaFaq6HcGl0jLOPnSuUbdZ9eSGBRnqnZ42KqrK2jFxlX2anfE91T0KDho9NeqWdlIV3aZJlyaNypY5qlq2TmIF6XW6Gf6D9qLCCqaHjk3OatpG3Ro9umZ3Dqc+Vkm7ARHZ2c33RbzqDfIV+uHtwcYtkepGminSCQbqSdZNqoJRvYHtAXX57PEeHiJnfeY2ixTxvemQ0l39xiLZ+eU+1oZJtZnaya75mZppMmnaBuoKbYjq1brapunFlUeKS/0RueWVvuWxedl+6PNZd4aaZiUl+lugvpWXFqX9M1oRonsqqO4hezxbSdWukwI6QH2lCW484nbPkPIcByKNWpN5beS9D3EwuVz1ewq9UpZugt76xgFCEKoSViCvYfpi1ymtieEJW0V2Qd360pkUog2qNtmOygbvMd2qEfmVMcMrHf3deUVWnmmxlotCbkIkhS2AspLmBg9gmJl+CcoivolhPXnvMY1iXyTiN0radoIc3nLnF3UpyOjSnbS0hNHlISbAprUeXvV4/nY7BalWDPCxiPDOW1apHh91YkDCDw2ZQZ1JSsopfdiBppYeuLdUMAayFwtxujH+7H4CmXOpgj71kRPOESHFliLqSboh2iZX/MlKVj7BNhE5qdWhZcKtwcWZQKM2dXkeLYYZ9k05dzXn0hopxbnWBdI5bYmB3Z4GCoYGAfZCEZJdwhXZ8h3RyF3tPptuKqWqYjaYyTaGvQnEvWZOAXmaBfCp7iZA2h2iWubm9k1dKnV98PaSdbqSCXYaSrqdt2peEariQTJKoWqaFgXw0d5lbjYmfmFR8hUeGpnSEgmiBgoaJpreZkVWFkIXMlvejqqSWQaFgkqeqPHxPYi6tqod3nF9ld7R5gJuJfGRhilxqaYuETVqGk3uKsbVHe3JbZ5c8S3p+tUCXm1p/mGqkjJCnsYrEmZJbgJy4ejBTAU2iQW2uo2aGpLFDt6N/gLplhEFqmc2DhTuFmKLCiVzJg1tivH+OUlewZ6t7sUedmcB3catpiYlenp9w6KRXo62Pu3Ohc1hXeOObdUCCiVOPaIxTeZDw2qajkUWtmaudcIW1uV5f2YKodLBfXLG6fsRdh4VRxqqOsKOQPpF2lH9yoXR2/46DRTjHUlScfn/phYB+ckxsrIi/ubZ0caRrQWBzOrp9loOsZ49rnp6EQZmOtVCIc1RpLIp3rZ+JbJYvJqekl4RnfGqZbFSPG+CuloRkigGMn9liT6Wxfsepq4eUYIt3lKifPniQr6FVVqZlTGuQkDfZcV1C1kW2h7Z1HSI8PaFthI9xi11pcY6Um5qok4tPe2OR2Z+SjzCmb4SLqXyjgqq4m1GKfEpXIHyKjHyOm7ucgX16AVi6f2qzi5BmpZSKjXyQXs+yc356fGuSNWusoIt/dKtYfFyeeKSWnad/hY/Jdot2u4ebekmzs2OWa0RwdE+Pf5NQnX6pfqqXUYScl3LAnHCTrGyBg6F5ky2pYlpHh818lXnYjai4YXVUUIQU/57EqmuGobRmjFVi8ZtjjoSnhpuxn70eXrg8UJivmmFxaIeMl5uUYiu6fa2ek2NLs4RSHntvhH2Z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YHbDkYpxi4haVMSMYtc3X8eEgJ04b32Hn1l+gmNhaIaRT1RhwM5nLIFXT3J+QalRnnmUjiV8Q5O/kI9zjmGAkVlfTIuDQm5MckZKOlZ5hXort314opicZna2qnyBncV1snZVeXxqk89vg4GMdIZxtYNNPMd5VAGjfzd+gbZek1usp3WvYGNfzpGWn3RYMGujkII1dpbPh6i9pnmAXLB0f3tO2ainnZKVXE90eyDPGREBXUpyf1BhB7KoTYN4f22UaGW0b31po46LmHqxdH5FcJOqeH6FUopPkX2qLHmT0X+n6ryBuECHtlKQd5gkfIFtsZeyTty74LiXJFx9W1DCPmMvi1pcaoWMy9J2QJDkT9g3lWeBaluldjtIuXSgZ6+6PmCljXeLeoC3nnd1oWwslntzg2ejV509iJqydJSQj3LIf6Gbo4CreYdScY1zi79LYU12iGuJTpeZgJV3ekwhWUtbh4eSW49UbT1rpMtbMl4/2m1Ehp1vgsW9Y23/lHZ7PXxpUIGJvpbNGVOpmnd6g3uEgXqVmXVlZ6eigXp/eHSYcXt3ba6enftrvb1xyBaKp79J1Z+Fdppuen+iq1u+KG5UdtCDgNJqqD6XA4fBws18sTmxlLh0wWG+TzyEVMlvxptWlN5/eYO1OF+3JahLriiKkE2utomhdkGiG5eA4VuFZZRCt1E+XYqZkZ1Bsyi1LjG7i1KQW4L/jm2UPR1Mg1RbS4V3kKW/q8ZXhp5jiZBwZnOiusCmU5/RUXpjQYBljai+l4FVqYtopE9o1Iq8bHB0kXl8glTtlP/Hm26Ia4FbjXx2cHKbNoO2hre+sVFqmay4q39WrmGNcnRnnUqImn91ullptXxugpCBabWAq6RgeFqbdq2MYl6aeIeto3F5OacpfqeGOfDTjldfqHp6a7pZFWsWV0NuZLUExdZHaA/bg9afkLiWcLh1/2StUqy0o6eBu0hhVD6FFlZDhzaWTedyt4a7aHsdztCkaJTLPn5jmJKkXbhsoXkaQsRGy2tyeFCUpWRNlkmQSenTq7yPCJaT2HSHenCBxEmfbI+YtsxGQEKCKJej/2l7j1t2SJN0f3DhWraPv2GEoUSQu4mchqDHi5fCs0mlTJiuaalGva2ISztkf8JwoVXIYYI8nEddN6lmbIVgpqVXV6GKP9d8VoN5WWh0Rp+tHoVdPcCBdHUteX3LnIs2QJ6DoMVci4Bef8jGbL+Fbne4Vz9qVVVemW5tYXF6fHVDRII5iYOXNnDU0pI1aTGQdFhOfmZdZlNfX4iKnYKLdZGazbWcmV+yfmVeb116AX1foDJae2yQRoS3aGxuZGp3NDtJidV/qWZ7dJq6fkh5h7KcGLMvVYhrknOQkI88lYWNkmV8hE68Qs5kmZR6UW95ll1qhIxeerdEgnWafqeDmZaMbn0JsoeZkXudZKJCp5N+YXaspHiFYIuzl0EsWoGFT2amhrOhxGRmqH07UzxWrl3ElJrmd21cf3yK1AGOeL+xXWh/Xp6ofX+Z2qxaU3HJbH6Pp1OCxIioJECbUcG/c3VsjqJRnJ2SldVpoLZJbTp+w2iIPMyhwCKA]==],
    b = [==[h0mCnke2jVpp3gZTpJqbxB4XhSl/qHfAnt1VrwknnFwOyAi/hHmelJyjrQn8pHgem0vOq5XA39legf3ZfOozjwppm1zypp6Eecz9qMoboQmbvxrS//o8nnvId/jQlA6zcSiwru28pigzsQl3tKji/4mdnPstgjkElnhyp/a40uiYoarYlZhQvjvxrXjPjykIhWialr3wXVxkiBqoj5dcoSgPn9i2l6oYxYvgla13pap24vzPpiqIoS8jxIkjqI50f2e4aqfdfnfdepgfhLdvdPd5d3eOiFZRVKbva5dQdocqZVfegneGi4TMdtbmdJeMcnbPZbgbZad7kraGgcdtcGg4nNcLdaf9bOdngVhmfebjZngJeLgKaseJjCfJZVZrgfbWbLZwcAcCasdGgFcobndffuaybhfRfnelfWdvdwdoeqdnX/Z+ckcVaebcejeFgcg6fwe/fXZGfSciXahTaEfScPfAgkhZe0YIfMcwabcAcUZUfZZwYvcQdJeieBbXfDeFcmdaf9gWcYhNe2fVmYmIiDgIhQfhgnepgwb7d6dAj8gbiOcmdzdFdujFgHhzdrfkcYdtdlhIe/eedxj3d8eDexfqlPiUfCfQktdIf/k2kDiSchjIhzdcfTjPgaZNjYiagkiVeVeCe4gDhBgujlhXhzd4f4g6hHbifgeVbReZjvhtg0fHjUh+jFdKjofMhveFgmnGkCdmiPaAhkgcaxc1exf1hDh1d8hpf1fSfGj0eAkGeScljRdMcvfue6gwVtuCr8rkSutNnNnjaHGg7+lnZUvzIrSTYNMvKqJhN1VGPEKi0yjBQvWLGOgVPZKeGtOUistJeqg3bmxvQbtxVmUfaeydpqivcLlnaENGauYcxxL5IJs5//W0dD]==] },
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
