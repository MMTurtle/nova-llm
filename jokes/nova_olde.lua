-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the olde persona (llm/personas/olde.lua).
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
  { name = "Small", h = 128, epochs = 238, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,99.6,99.7,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0009097585,0.00033360353},
    ss = {0.01573293,0.02717898,0.0151321,0.02145964,0.0195435,0.01218746,
     0.02179417,0.01927716,0.02304506,0.02240331,0.0202251,0.01900226,
     0.01539204,0.01638192,0.01414856,0.02107847,0.02850449,0.01975355,
     0.02661633,0.02512518,0.01791099,0.01751083,0.01809905,0.01574404,
     0.02032104,0.02147409,0.02232827,0.0217786,0.02092863,0.01735521,
     0.02038675,0.02053171,0.01794827,0.02305518,0.02127434,0.01374465,
     0.02498786,0.02451785,0.01972464,0.02813642,0.02693172,0.01654704,
     0.02145712,0.01788621,0.01414873,0.01822976,0.02077005,0.0103325,
     0.02107276,0.02534961,0.01842021,0.02168369,0.02506319,0.01547235,
     0.02713059,0.02369227,0.01440377,0.02038344,0.02499109,0.01740918,
     0.0169658,0.02432099,0.01349521,0.01935616,0.01781156,0.02120684,
     0.02736225,0.0215945,0.0143165,0.02386019,0.02576943,0.01430331,
     0.02054039,0.02374895,0.0145571,0.02080989,0.02248931,0.01945531,
     0.02470017,0.01341905,0.01198838,0.02588225,0.02088613,0.01630712,
     0.02221968,0.02841969,0.01657305,0.01989717,0.01776614,0.01958292,
     0.01072562,0.01353386,0.01422991,0.01071146,0.01316281,0.01323133,
     0.01994154,0.01925468,0.0196939,0.02093382,0.02201892,0.01698023,
     0.02083689,0.02124161,0.0176816,0.02133818,0.02074943,0.01820791,
     0.02227328,0.01921108,0.01548074,0.02599914,0.02363024,0.0162542,
     0.01958926,0.02262605,0.01497251,0.02347366,0.01871333,0.01695246,
     0.0170906,0.02743322,0.01484649,0.02036565,0.01821011,0.01439007,
     0.02117795,0.0216039,0.01701915,0.02706017,0.02950442,0.01855331,
     0.02191835,0.03084743,0.02372128,0.02557328,0.02190799,0.0148996,
     0.01902496,0.01978189,0.01447033,0.02238429,0.02482583,0.015144,
     0.01766649,0.02072129,0.01305267,0.03116828,0.0217769,0.01585628,
     0.02250473,0.02304083,0.02117625,0.0207003,0.0215327,0.01718245,
     0.01938537,0.01926851,0.01858746,0.01874169,0.02130707,0.01346835,
     0.02248648,0.02402248,0.02005124,0.02708127,0.02700036,0.01798484,
     0.02784344,0.02363806,0.0182229,0.01963129,0.03067701,0.01587145,
     0.02323108,0.02565247,0.01699351,0.02051658,0.02623223,0.01547318,
     0.0235373,0.01540008,0.01757608,0.009905806,0.009196811,0.007705741,
     0.008851891,0.008304773,0.009218562,0.008747323,0.01033823,0.01173207,
     0.006270031,0.008510257,0.008051689,0.01235853,0.01048368,0.00828758,
     0.01036961,0.009507558,0.009710732,0.007680276,0.008828686,0.008214833,
     0.006781667,0.006077135,0.00866089,0.01174772,0.01070136,0.00722465,
     0.008271852,0.007160806,0.009766053,0.007640028,0.01117332,0.008594427,
     0.007858646,0.009597172,0.009332868,0.007916264,0.008349903,0.006474037,
     0.008088378,0.01050979,0.01036126,0.009705438,0.007599051,0.005755024,
     0.009675706,0.008384435,0.004831919,0.01023076,0.007851003,0.006021359,
     0.009256019,0.009148417,0.009138069,0.00810388,0.01018655,0.007126168,
     0.008255635,0.007324436,0.008167527,0.008082724,0.01064359,0.01059852,
     0.006959747,0.009117824,0.008453433,0.009161179,0.007069989,0.007932864,
     0.01061517,0.008077679,0.01165194,0.01017314,0.009772611,0.006207077,
     0.01172673,0.008206671,0.008381201,0.008282467,0.008906317,0.009498195,
     0.009357143,0.00824861,0.008262794,0.00659365,0.009772131,0.008550553,
     0.007491257,0.01069905,0.01162535,0.006476164,0.01004416,0.01109946,
     0.009712622,0.009316931,0.007485211,0.007787919,0.006675396,0.008990615,
     0.007547396,0.01253852,0.006439585,0.009636305,0.008148846,0.01455765,
     0.01021766,0.008512605,0.007918715,0.009553983,0.007692723,0.01106389,
     0.009450409,0.007117393,0.007596794,0.008659238,0.008103104,0.009403502,
     0.01069052,0.00513841,0.009719754,0.01217335,0.007569312,0.009486757,
     0.005499551,0.01050006,0.01211332,0.009199336,0.008990994,0.005428512,
     0.005704906,0.006178704,0.004988068,0.005787235,0.004880107,0.007330197,
     0.00647304,0.006337139,0.006882774,0.005955374,0.004765712,0.00534782,
     0.005747739,0.006907641,0.004495523,0.005759993,0.006353005,0.005774968,
     0.005135486,0.005369281,0.005669491,0.005584485,0.004548184,0.00506006,
     0.005218103,0.004706892,0.005388811,0.006869835,0.006172703,0.005355413,
     0.005291706,0.005297736,0.004472546,0.005521065,0.005597499,0.006394075,
     0.00394598,0.004941304,0.006004249,0.005139655,0.00611887,0.005238359,
     0.006866016,0.007440099,0.005593107,0.008049971,0.00630871,0.005940396,
     0.004606493,0.004910871,0.005209784,0.004754011,0.005157471,0.007177921,
     0.005169836,0.006592704,0.005250406,0.00572306,0.005706505,0.005196945,
     0.004840218,0.005051394,0.007132801,0.006409419,0.004733117,0.00487087,
     0.005656992,0.005763843,0.005731866,0.005637599,0.0044215,0.005397202,
     0.006376278,0.006402855,0.005728146,0.005221337,0.005802863,0.004045052,
     0.004778469,0.004462677,0.007583212,0.006046425,0.006875548,0.006533657,
     0.006560887,0.004864183,0.005156913,0.00671464,0.004973703,0.00594641,
     0.007282606,0.00687481,0.005511981,0.006007866,0.004848379,0.005799242,
     0.006405069,0.006488312,0.006082245,0.007316707,0.006034398,0.004567271,
     0.006283017,0.00530585,0.00484326,0.003964705,0.004974827,0.006990256,
     0.005530585,0.006451678,0.004963028,0.005225819,0.009755522,0.005993255,
     0.004999566,0.004890527,0.00607808,0.006951033,0.006239949,0.006785481,
     0.005079488,0.005646691,0.005866628,0.004130132,0.00594452,0.004268874,
     0.007428295,0.005483289,0.006985957,0.005046352,0.005139048,0.005137768,
     0.006838116,0.006676594,0.004572377,0.005848401,0.005338202,0.006325989,
     0.004470877,0.007630244,0.004692609,0.004239015,0.005113446,0.005828609,
     0.006889195,0.006707444,0.005288947,0.0039358,0.005331444,0.00629208,
     0.005022619,0.007020458,0.00488971,0.005177406,0.007996632,0.00494717,
     0.006200672,0.007479541,0.004654336,0.005581058,0.004724368,0.005313047,
     0.004682363,0.008064792,0.005280865,0.003867098,0.004837064,0.004447199,
     0.007356781,0.00481903,0.007369467,0.003858074,0.00475162,0.005790193,
     0.006208542,0.007558093,0.004231676,0.004687388,0.00413648,0.006209096,
     0.006124812,0.004048234,0.004199782,0.005675485,0.006058137,0.007011274,
     0.004682662,0.004538995,0.005771051,0.006226131,0.006169985,0.006487086,
     0.004676212,0.005057111,0.005419626,0.007356858,0.004570221,0.007420997,
     0.005717498,0.004777688,0.005699837,0.007439529,0.004058381,0.004245588,
     0.006699585,0.004882516,0.00505616,0.0063534,0.004835717,0.005559349,
     0.00609285,0.005158076,0.006418621,0.005513145,0.005409466,0.006645014,
     0.005051008,0.00695837,0.006324188,0.005737938,0.00423364,0.007363844,
     0.004786315,0.005995751,0.005229057,0.00498637,0.007238211,0.004524158,
     0.004940931,0.004151711,0.006845741,0.007294189,0.004214127,0.006925695,
     0.006397294,0.005266462,0.005583335,0.00418274,0.003449362,0.004654252,
     0.004959323,0.004967722,0.006785004,0.005520305,0.007223915,0.005574889,
     0.007291435,0.005335339,0.007231674,0.008559568,0.006460675,0.005896019,
     0.005229535,0.005473885,0.005745726,0.01375009,0.02138162,0.02068465,
     0.02328321,0.01940022,0.02104765,0.02427912,0.02498453,0.02142204,
     0.0186059,0.02654007,0.02450311,0.02063885,0.025991,0.02376568,
     0.0218085,0.01969665,0.02101283,0.02283777,0.02233328,0.02442331,
     0.02353133,0.02174852,0.02370109,0.02541737,0.01954521,0.01212038,
     0.02235403,0.01757128,0.02834126,0.01544651,0.01035336,0.0184995,
     0.02214027,0.02184177,0.03263015,0.02515719,0.02788852,0.02274103,
     0.02632066,0.02559109,0.03168416,0.02233813,0.02336822,0.02223187,
     0.02369581,0.02547538,0.02582894,0.02636186,0.02545757,0.02202358,
     0.02540938,0.02450895,0.02371687,0.02963736,0.02100715,0.01960583,
     0.02332233,0.02832975,0.0163482,0.01838587,},
    w = [==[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UVCWeZxubGuGpC2JjLOgWZWhacJ1UTB4coRkd5O3VmzTzIJQq3eVmoxj54fflLC8a3NHuMO7iYKEV7ZdaYYBpoCdjk5qUnqVqI0/rJZctaLBIzGGX125frl2wjFASEOGpolgZoCigphuoK5EtKO4khWQoJOMobC9ecVnepaSTGOadAHHWIJ2MKCUeKeTkI1TWmdafWdKc7Nsv1N8cFG/uVSfl6+qnIZPxmNMkIGGpXd7bXIpVEKLnV5laXVmgC6JgI6EaTGjxpehbIqIboleSXqISm9ypWV6mZNpvW63zVpZL159iXOjgJNQnWc5ljt9U2mIZpRbmib/fWx1iZ1xgLKuVnqKSGR2aKmfVl5xfFYDunqJg6VfIqtxflpLaJaekr2RpUavHkilgNBuiz6PyLtzg6qLG6dfTreegh17aJhgWHtolJiEWL6WV5WzipWqoqWtzJRasIZ6vEDSdrJ7lrKOfjxuzItybF7peNeKiWR0aK6EYqp3S2MzdJ5xYHo4YJVWaoysRLuNkICZbUUUJKeVAXmaYp6Bbolfdo1xm8e0vomM2J98W4KDgaFtoo/Se5GRd03ffVSWkJhvW5GRiV9WUCtP8YJW0aGEwHU5fCsynnBEpC6G0mdrmH6elh1hepSrcGuRlXhmc5RccJtiYnJ/q4J7o6JNVEurYVph1VmskJGxpX2FZlyVaYKVfi9xWFGJTHSGVpe/QqmTOVOvTXKbaJhejIpHoNBgZ4hwd4ebXFmwXo9ehoh//3RgjzKBjouc/2hLh74hhDq3a5tpNnqBVHJ+RrSebLRgbH+ShEOnL4czdStyc69VdYJzN3RqS2By2KOncYV7X41+e4vOeZQ0PqKqdGJePIqQa3cTppFpY451UFGjjLJmondha1tFN1J2iXh3foJncpI6dbl5TXmqUpGDflN+XpWAXy6LNIf/vE5WfkeOZb+2pJZva+VuXpCZnUratK9znqaeYDzuRZKdRY+rwHOiP9VywnlnuKKIddyAvFaZPpxwvoBBdatZ+27jto56v199T45NsYG5gXOoojg7fDd5cnlDt2WPSb58YZOq2KGRxIbKz5tUCWtsRqjMr6MJVkl3iLxjVW9slWWOp5hpk3+HbTqPpR+bYaQ+UqwHlceAbkhxcFhNij1BlGV3m2TIkjbDeV5TpXWlhnVSfXO4c0k0RJuJsrVgT4GJqYG3gGQ4h285po6uoY+ff6pIEX7SMXDHx3BMv2Gl03qsfHGqOXxfVHB2PqXEhHKyXW53O8ahYklEgpuOAV5ecoJvi6N1bxOqmILZfFRwOnpZhIuFijG2mYS42pYmyZ7NXTq3X1bBdIM5FiXrdYS/4z9pdM1xto6+aRK0HylITktRrMLrVAVrtnp3xc2bZisuonCCU3cBA2k/piF/eZKK8kGoUkeeDojNql0hUKmUWlWVYVCD+NmR3LClpvdugpQ/lFR0eo9lZK7hrWJdUoSMVW1minGzameCdKhpmaZkq2JSeaBiSGeojaWbXvANumKXoc++wm1tlU6Sc1OQaF9Zn5GQboBLbYZYhXCGgGtZinNnYF5vqzKWWQGLnJbDYDR+K3GRuG+pmoRsmrSTiV57HpaHo089goNmlX9yGxePbp6dfXhxdYepVM17aLAdUtKpVqRGrJa7qXNLQkaoUWd0vH4qVaPSeydhlrCXfc6LjUZtX/pDj2MnNck9Zk/bJFsxIr9/LthsuLybkq2WpcI0pZpSTcKcTlSrrbeuulWRgpttlodRbtePYWjIFlNYbVdPYQF3oklHd3SEw1tVS3aNf9JwgICCnhxzYIJMnndvR7KXiGspZn+AjYGBhmJuxX+HSyBtl7U+eNt8oUeJnzeFTqJ4GsEBrJiFi2KfUWdSrmR3hVmY+3pVia59aVKqSWitdmiHsb2LWTVkmXuiY39ITnyosae4c4iAh5BuZidWC0fKbmhEMWWZr3metT/ScrF0rF+7zMfFjrCRl5fq2V9XjaOrv2l9fHtyWUuXgZCk0oRRSEu5zauEiInWiqScr1WZDYGTcIcnjnJasmtOmWF6AXtOaH6KfJGCtVxZhqphTalkYeJlfkF0irqQcJBvc0+iZIx9f3T2VmvdoopYducSi6WosLf8kHVpsmN9k3hTo1huX1NtkICLdpeXqIl3gtN0gn5mvZWHSVilJ6460QHrp5V6V5uNcZ6ZuamXf4SFTndhwFN3aZ48ee6TfmfIrLy5obSgo3SEg21acZBXd7d/f2F1TmN8qIyoj7OerXI+sWZiKZ2pgaiWVGNy3ymWtKRGZIWMZm6iZ8A9u2aEbW6kdZsPj3SsZoB4K7SZUIdGqoV/TGaQdZpHlZEOZEBSSyVjvV2ObtyIVAFqd6k5Z7WXda5VDxVOpVOEOYOpnVJhlIt9rYXflYdCgo2DrUWmQQJjKUtsgXiIgjCfUrencFoxZ6WHh4Z+focwk1FLaIk+gJXHj4iEqoaeQ4kxmEFnl5GJYolAvnI/2JxgOhegjK7yV5BIF5KQdppJgbzRW0RfV2pcq9CDIUxQf36uXSmbfT+wnYSH/4LrqbtjQ6qvg6OKeZC3j4paL35Ge4yfY1rC2jR6VG190t1/fmitgJtZlIWtVp05k6M7yl6RY0+Ct4NzO6mpbC6YfFKEj6J9tICPa1iZdEkBb09ETX2AsI59ZXmWaIxqLo9zd5F2fEB3ZmNkT4ZjkmKQYczSfz+CQV16P7esY006c5B7h2l4iGiwjXDAvHZwZHJqqblpVqVEfUKNNi2CoL6cbtCqR2i+SZjANsZbu2SUWJ5XlI7AX3EtXI8zrapSYYpteouXasleXaawY6n/fVlvbnNmqXZidpRYZ4CcE3UpSJuBanhCfWuRfGlyhYiAlEaaP3u5fYaAo1RlMIRqQ2ZfalU8hGycfHZnaj49hWFc0l9fV4GCaMuWgT5PamSbZ41nlp1tnpmwR0ueX0pQfp2ts49BnmDDQbWFcGyleH6rJJZoapNRo2xlqGCVkW+NtnihoXeso3YwuFteVXBtUopnT5E+cntmc1RzWWCDAZV/kGcvi49unYdglJeKT3RnkXV1hVtZr2+Tsam2k7Z3fntlnX6fWkY9QJKfgohHp6JkUGtveXN1e2Rzl6GbTpi2WjOEq31lcmCHSKFsiIiBanBsjYyYnZNRiZh7kCUwsnMjqrqdxYRsVMt6/7jVrmOzfHZjfpcpZFowZLmKZs2MjZ+WhdKBNZFaiCKwe6WSf1tKqn2xfIRtZMdfY4qTd3tLY2VfTnQvb1zjMdCYcYgmO4POPWSz6Zl5e3yEV4pmvFvn1nB1oU6JXWw6clIqoiaDiO+vV3jug5NRjVF6XplTeJWbcz2EbnRxlnI1PKJWqJYQiH2HtpFxdbWQiJUTx6CuXZx6gEBTnjdIbn9rl9+DlKVAq5JOcP99TIAEiXCNkZ9+ilSalLObh8Z6GjQdg6FylYuVWKx1kHyqaYVzYxO2eEliglJ9e5pMwEFlhVpLvl1eUHCGQkcpa9SOu4eFmnBna4h7mneCfaWcl6RShFaAkn+wo3tynFJerLFRUCPIr2F9r2qhv4mNgKZ5VGKZWnppTGSpXqEVdpawf4Rfc2VOmsZFf5ODjmS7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a4F8gl2YQUt0kGy5YpKVXYuLYNKBj3iVfHapUpaaeCykhkljh5VYWbGiVYCBqd//1kWqkniKkaGsX0iwXFSdcrC/b4W3RHTNVZKMjpBmfqtrReirQFiiZXmApld9rjtlZJtkW0+BgX2+elKCdZB8ZohXZ4+J1oVCo09dzHVblcbMd4qJjVqjpYyZXWl+5DSqXYFpST61d39+jpCkhq9VZY1HerR4Pp2Ci6pqc3xhfapffXuEb2yYVI6dV7N6cqh6kHtVXY7Sd5dwgXk6mqh6e8FQbtRxc2uLfJ9grX5RaF5kNauqWqVlfJeFY12CVnF0cFl6YKdzWZ53lGiLdUqQa6hSjlphfoWvloP/e3Jic5eXXHJZKZS/c8hiqoWzT1NGwXNdgMxtZH1skTNud17bjqxRfH+IodEqm8BWlgVmlnqMkHIc5XoFj2LAXyTMikCndgWzr7022FrBXnCqm9RusBbQ0JhUhmIWlGJ+kY5WRHhrsoe7yLF+YIWCvHpFLZujg5l8lXQB2oueTqiHdaqsvJyUV1aJiaS3vrCrQVJ+IV6CpofHlpe+sXiWVgF+mrLWem7qWJRuZJekg4yNoGp4Z7GKka+Tk2BVjHCkh6O9dpy3dIaQfvlYWnKyKeCS0I5FiG5VhT9z07OFlq+ZsKhbhnaiXoOuhYBjUo9nTVCtbmGzfqhylNKQmGpYgG4ks5GAdnrilpZIpY4ikFd7g1XYhaigOZeOf1uFqa9ws5F44zPBuyuChauFqVHhlU90loPBrY3H6F0dj2rhTO+5i2qNa7VvYwFxc5OyQ3Q4RzODgHSdX4SIXnBPfl1qDjmPr5KdTKqJnqCxV4SXPXyRfl1qapu3jneHS7U7bYlAoHN1psSZl5umdIONqpNl6KnHkmtYlnd3tGtuMaGBjWinRqB//4+CmH5rvYpc7aB6bKxtr11dhm8ijkVPW9lttnKffmOCSE+Hu7tscJRNPL53g2lhZ4ebmYFVvXWpz45PeWOPvW60jIttfZB5ZKVxar+bLH6Hey9hVKdaa7q3ZIqCmIB+fZOmjDnFjH6esnT/jZBTU124hpF8bJ59lnufVnlhlrGspkmRip6XlWjcGb9+jVtqqO+ea4DRpEp+aUBqjlOVfZq2kWCtA5uCfmekntfKiEdhO8GKZ2utnqGlWlw8e6VkgFGngtOcuXtNd6luzWmTiH9rjm5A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cGq+Ul2+qUCKofrFkbA9OHyGhKWgfXiIpatfWoOJa6RbOcVVapjFR/98pmGAXcWcXZdbSOeSaoeCf3uZ7qFfdmh5YKJvgZMkiUZkh5V6MUoOl5+EartluZ2khWouQjVBbp5yX8F9byht2HhvhICPjLk5SGBUl3WUd4n7M9OXSdmEgFgjc0uBpoOPPnySaHd7qFGJe3s1g5+KnH2XlY6HND+WjLt+d32gM5E7hl/TbT2VPuWNkXSYf6ipUcEhoXZat4ltAVJGYYl7eWt+k5S+oLRroFaXebZXZrFcd5fbypPUg7yhZGVwv71hdpCH00ucdX+8qsRys2ZDXKOoT0eRFFeTGs210I6EVFnkR3mThHRUTmxcUYMrh0mtV7Bygs+8gmKTZKq9sVyUal1iR3uKV4V2Z6Waqki3g0qGQouAf6yqkkiUblysLIzZ42iCazZ+YYh6YWpobHL/e2xXX49qf0FoXoZXm0hcRoaIn2FuopR8eVQ6h1Q3k5p0VkZxdJLnocS3fy+29EjSTaGNfukgEohogUDAal+NfvFci5Jbv4J9WY5+Z4Lyg8abcoc0kbK4m808ZNbuQpNAsilArm61yFoBc8SqXqy6tpWItIGwJHs0tSxZTXqiUes6UG2cQ4WVUkVtl4Xki0GI04nQobtt8egiPHRHbW9nsJ66cV1OXKmch/Bda1t8bK+2d5OgblKbhV19hz96dq5kYWqudq3gY7BXaG6ciHxlmxmznkV8NU6gcZKaukSbjr/PXISOknKjd1aAmzqmcFqybomPlpqhe7SxsmTRyfKWfGasq5BDq5Gfm5l3lYQ0wW+ejYpw/5Jvf3eHeXBGc2qHbDtfcY+dy3qs1ktyzpGMiXXYZoN0hXhoUVqUoIeLUH2rfpmVjVyIh49henOTl1irPIPEg3OZbIJzZjWgbXSZpYN1QLhNb54nZKXGaCSpV6Fsm12JbAFlJpQ8iJHAq2S4l19NikxpUY7MdYU8jaNft5SWpoB6qqBbiWSgrHW4qapzbXaBjUPhgal+LY2Em36VdeiHX3+Inl54XZF40Z+zfzR3bGqLnVx5jX+xj5mRbsFPgKqlW433rF1vVr59Qs2XiJKNooBKcpJtS9O3mFmHomQ8WkyFKz6UVK2SjqeGyHGkiRt0UapwcKpbvVyJcEy1/z9BQXSNi6esyIy3Qo23epGAMY20MKBPcJRmga2Nj8VquMOgaKGgrS9QTjmkf23YgbyCVrB3sVFpYnaWk6Ow4XN9zHxkp2M8olJWXIiFpEpaU1RTOmK9dlDWqGqtdWqQx/97fX9YmVeMJrp8zX5//XaMnVpgTDiKfGlMVr2BZVyciamwcGmdjo18cngzsL2gZroqg5N2pX2IbE2i/4hOfoPDg2qynFhGgpee12ahtG+Km8VdeWt4nDLRTZins4XmsZTJt15YfTD2MU402U+MaVkdjqKkTHKe90CMynCeLZNTekZvhkarIHwycIlwcLRlGLmQz0MciwyJO3QnfW1iqIOzm29jaX/RYBdx11gzs+CJ+bRJZBfqponTLmx5dk11aaJHqsmPT01JjnOjkoyko44hPXF4xKnAfJ1/aMCVZJCCQoR2MH+VZbBpAbGybm2dRm9GumOK0cJvooKevDNPh8OiWmONU24vn1WZX3DCR/RWbYVOY2VRM4dMW4XcIVMsoK7ud92SuoRLN35vbKaSxzrzTIuAf7mYm5RqOXiKh0u2a8Og03lrVtmJbIONnmhwj5BzMHWsc42qf62jgKBEdsWTgXWHdEtJuHx9VpF6dXSoZXl8fcSGhlWOoVMqk5JlckGNk4mWrYBFhQFonFdkYoJgYJ9lcohOo4pxal6MiKpmpZKyd5Q+vXqBTm2aY0F8YW5ocHtUboVDV1uZqZTLkM1VZJHDUFp+q0T53LBOu1OUNSBHnGhZu4hhj6l6uYGpMmiQvoas6b9gXVDrP3usgjW8ccg9fKmDYH6Zp8CscXyV73mDZBI6dqFnkrKKYaf/skBtO5BuT1lmTzaDWVZEoZtSoSeDXZx7J9GMnF7W4X+GkV3X7JSapefvMHBWN01bfFXAmXGEyHqas11lVdx6dwnkeYFEVDSWao2Wg1Z2f2CRSIt/dmWpgFObkTprg4lphaSnAZOFWcqOnXeXxXyDP1ZIlnefXryxfWGIlH2eLow+aIWdU5aybEmgYKzQurFxUYaSsq2CG0eLfCqUTqE9WqBRkIpFsjF+qUCziYguZoMzydpzm0FfQ2tsnKPFtn94eESRgK2ktLhcuCG/Zqaa2KeRzqRkjGisym5dcKErTWFcvEbYkW7eyCxh31CHf2KfOHV2Zjdqe1uGfjZ/smOMhXRWOFGgaYiJfze5f3kpN2nFVW+Qcpt/tX+QOY9Bt32eZn1S+sJQuaOnfAGDZ5yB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pFJtkliHWLg7cIN5lB9viXXAZKeyb4KvgYSRjIiwVWR4oluaskSXAbxbcmjQacN4LmORvGNmm0ZkbT1mj3hmbnBeIH29sbJ/gH9+erAxMxI5M45Cj0Z0k451hUKDiENrKX3Eu5Jxr0J9ZFenl4e3NXa1lICoeaC2w2ljZZdxUoeRm1qMXLU8aoDWWJ1MMrF9oXhuapVHtbOLh6qGdpJUYpttVbZ0jJiCmFWIl8RoeqhxjGx9gp+ydUyGLSZIhEedi5dsj3htY6iFT4B8UcSUSVVPkhqIc6yslgGDfqRRdWNxj6+loFxwXal6gdmMqXM4irWQY1muaGjCoqJ2dH2ugXx/Y2KCpj6cNmzOtKOYJ06unm6Pi86oj6eJsnR6cDd8bapuu05raGCMYqmmr3idZ1d2rE5+j4Vib2BWT42RSK5gdyWcSJhkaYJdXXGPdIwpYYhSeIalaJBiKb1dtoptAYBHq3qfmGNdxodalpZhVEVzhcyWmFXFh8dyUkpTgWeFzciJkXdtq1CZdpLSlCFjPp117a16r1y2k3FyilphqjK1dpGim29sX+NYYZ6ZJU6mhVhxVPM5r7BhizN4fYJPhVjOnJbDe2J9cXY1dkRlpJ5bv5dNbJeCzp8BwsiNPydVmJd4kKq+e2yMMk3I0mtkTGZGOp6YjX6eXWOkdrOgZNGSsZuCL4iWWK++YXOXhIVTWlWgpZWWlj9iTmCE/1F6fneJiH2ZmuZnkotWdjyhewHSgYJtnEGApGargonThHtoYmCNhnxL6IkztsNkwllqdr5YzLJ7eJl6n9RieIOR7ZCVJB9OR5FRwYnAocp7SVRtZsmlmb1eiV7GgmRdQ5VZZf+ZlnWYiYJtToOIi38+lUZ0jpV3vmVqfnWfo4t9i3CCcWg3enafT1PQNGGcjS94tY6TknJYdok6fX9TXZGyWHldnZCViX5AlH2VdmCdxoQhQaRmN464datcfJiq4WqeldUzwaOSRHx5cFNTt32RaVRqmWpogFvmP+BldUOgr7R1xWd7bE2qg8lUsFuynnGGjpjloCayVIurrUuGimx5IFV5/5lzT2SopHxRarU+pLW8QLjNc3xtgGdDfQJBepY7QJmuU9+hmXYYcnZklExLizh0sXd6sY9Idnt1pIy6IVl3U75ro3l3f31+iyS0qEivXLV8XGioY6c/g9aIcLRxvJ/KmX5sW8Noe2ZDSoN5jpCylHW8camGSM1HZ5qZv3tLbFmzZb56U42CciJturl8fIel1Zk6/Yu6D2yNO51ufgFDxKh/S82NWxtwmFiKdld8e3SybYcxSZtuF9vDnmqRy3+Hf6jMuplKVGNXc8adxnGFjXh5x4mE3JD1YktejMVjTsZCisKmI4ikrX6PkTuRusiFrtZqmpZJbCVKzo+hp2BgeJNzi5JeoUB8YlrLQlV6lGkBgHToiJqUhxVORFN9igk/klhayU1b1lRtXDhtnlWJWnyTIZ96il+LNniltTdL3G7Kbqd6JFserjIk6Hpamzp6maqGbYCzo3mgV1iBoo9+0YhTbLWoVKBr94GQlpegNaaKSomUZ5ukd2Oear8BgaSkoX6epmBrg6KKko3UgcWiaXXENZXBmnFkKE5QY12TkY6YW4KhgIKWjWWjt6GemGJdaIceqSxDb4FnwYi9cWJXlyvCsf8zWYjYxz9/aX13dWbD0JJib84nfWhlJGNkVJZvXHR2hbJtSQFXXOWhf4h0l3fngbSclIt7ULSHMMNmPLCZJKXAtYaPhWFmrpxIxdptU5BWjYOglRhFRZm7Z4V5or1VlpxtjHpmn1lYYouGmoXkb1qRd7iWiUi0yr6J8legMt+KU4aqWW5mlHegcXxdeai6n6Zgq6ezk5YgyaxojT/LZZ7yaFKqep+H6a2IrWq1p6CkloSmSou3tmqWiEUogk9oz4JubSCcYFzOOl15kHpppoT/nb1QS00Ka3TSkqaaizuUkJpwoXGNzFy2wHhir71pPSiSNMFBO6uT4aZ2epIJhI04c9ZKlXaFnphmh2mmWbtho1j/l45RD3ZqmFNZrpwFg1XIKc2FX5R4l5JuJKN6qLSJnKLkl1nSeJzVRDugx2ShuEaMNttqRNGzQKPWl222bLeLmWk0kmhshUvAYpjbb5CpoFJ1U3Fqdq2RaWRqkkdkfNFIhFPLeXu6YWePgry7YblpSkdkugSQvYV+PQZYsKWPe8lMlzJSjYlfvZSRrG/BlH1dR6ar9+A4aHpng1TfSvVkeLF3UGd8gYErILJLW2OumD6R07aXfn9ipOdjWHCKtZ2XV3yQfHsqtUSKdXaJlZHckKGHgokqe4Wlg6y5eEmWYVvRiSDac7R3HHZbKneibYWsSXpKlf+cn2tEeJWNij6LVuvYoWuPTpWlzmNwSkSqkmZpha0HSnfqStFwkmhMYaMUk4q2rEmGfJU0B4SSS/JcbrxVqJ7Mcuy6VgU0oIKjjNNJvFtdu7VdoI2FbgFmbBVJWyllZIDneZ+bXyYSVayZalsSVXqBbo3BdqajLkBzp0ZTf3dflkKBx4l/nk5Yn2H0r5aDzHNScpRFo39aqbeCpqaVmWHBi6OdYNGJgqaSaWuivVyZhZ+nXmF+wlZqOGxOrXe2ZYuJV124lCuFnOFyql54UEyFYZZ3cJ9zbsKnm3uIf4Gleql/X3KjOytqaL6PnbNrn43fmlWDqpXBuJ94nnC7igF/Y3RDMaGHwrF3Q7BejWNTqnlrl2hZxFBvm5RKmlmVrbGrL4NNqEFRT/+unbGdjuuWbsaPI5CQjnuTRglgp9Wdx3mdVLZuG2Q7kH29YZRzNIluvnWiIph9sLewXVZwZOclu8dwk2i9UzaaY1OzlyW0ivk5vFVraXbKi3b2mclxe/+BpHE2sassjHtNv+nXXU8xinfGYWSCZdNNfJSnsIqilImzcVn8eqxg0oxis76CkVxjf1yjmrROmVJZhUaZTlLT0GdZuqAxLjl1tYxYgbdoZmB0WDhfSoJzZFxVYGk/dGOdj3hOep1kZaebxJvbObaer5Siiq9yu6ufJk2DpoUBoshbfWeTqIh3bVi8ZbKXX0iecGOiVrctyHyBMGpmr3fGrVhuVpPAdmj/dG/ryGN5j49tZC6gVHOdsW1RY2saaslmLFu20KhvcqaVh3pUg2NBha6NOS9pgXq2oENWm7VKc2x2n3dlaW9Ge4nrRJUNW7WJSU9enIWli7iy03BvmJDPe3qQLpB3lbi8Q8G4jDRgeJargVGIWzldbpqYgHKyV65FiNWTxXKwL62Rj/NtW5VDkLJObXuHeKCQiWWPmYU0jZFdcq2DiaBGXJbKSbY4K1Vlp02DmKJ4mdV2hudcg3qWe+I4a194R0ire2y4moJ6hJWMooWtb4G6p4mUZkudlP+oZs1gwAJdrMU6cH+zMHuJtZlYnZ80ba1rXJK8q6AUan1uhIt/k4uGm1ibVFaNdsJ8eGChiodwl8WO2DRwcm9rfP+n6/NDkYulhtk4lDZfvmR+d1l7UcfCYG1tq2BciYWaTHmbiN4iYTVIc0OCNTRPTm8yibT75XiHbGKvZ46dc4DNqLU6UzI8iaL/TaSFQ4x9GJ+cnGSTq2uzQJObX3uwtI+5i2+0eZGIYqJpkU5HpICUSQawqGuxmZGuS6Z2U38xf4KpfJxaErR6rYtRgUtpXoAnZWRjhJR8i01vPLFLjLBnaouugJ1gSYKDjXpmqJ7Bs42edJC2opJ8U3eBiZ6nT7F7LKZ+tnOVZ+BwgIAeS29rjoGqfHV5qZWFUU1ug8z/Tp9ZtImphc+EVHWFY56CjrJsXpPCYbNsUmJdmppVpep5WKihXahXtYWVQ5eKUlGE1X+Zf86HfKl5qml/RCxFdMh2nYuNbmyOkn6FdXSRsHFvRZ7XcIiuwoyuKYhyfpSOjoJSoIX/ip+L4H+TiHlMgIt7v77UdH2lfHlYc7fBqJV4cKZxdqupx2mtnsZw2XeIsXQSuJOmZX17VFyMmlNrozd4516EgXOShNGPKE44eIRBXpl0UneJipZGppWAZ3t7VoBLS2KpQVFQZ/1wRKmLrnVii3thibx3YYFXlMQtsumraWBd7ZhmWXKsRLuPf1uoc3yLe42Rnn6FZps0REx+vHoebKKHqa6eaIFui1qdf2SqUC6CfKm4THEUcIWrkbhYbmK3opN8rZ5+dV+qXExcTJpeo4V1Xn4xwlJAh3tgSRh7g5OcWSN6VHZajXE5mIFkLp8Bv2GKgJS4o3bIhG2OgIFlkIymonhTjtefN9eUb7N3tnS0zC/NhLMyt1y1z9V0XqFG4MCsbbigx5qbNtdklXYuO6L/jmCSSm1TjWGCqZNxgepkFWOChbLESwF9LV9ReIJ5Lm4wWqaAYX9UakGiUoxEdXm4v1JzcGljejypo8iOZXGPto/KhJvvbYw5odvhm4lWUuGqMJ5N7JqVXSd3Tkt3XJXEfkRijDyKkJ6J1UlGfVl8vONNzeD1lpGL92I7aF5m/0hOvz+QZF6dLZV8cIyIc32tpFStqpN4G6M+UliNY0DWrSlXnIw0eGNbXJg6o1NRRGaBBpBaL6JuXWzvel+zROUjhoBfM9A5soKp+4SdjSVhiD6+n492nM5EU2rXIk6S3IiPw656WGJvasPKo2OuOF6exbnCqn6klmyF19CCRBvAhq3ZZCx0QaymO1R/ah/jhGrcJJmP/5jaXh6nnrKmolNcOVaeYMquQMFov414pMaZWKcYeJx3Tm1FkaKla2AhsGxr3Y5xQCigXI+4VKmWM9ysslqgJsiOfompO21JW2jJk8O0yI4jl8dzbbikb5yIbtKfcO2OZoSIgadeg19ZXN22HnZhV12Wd4lxwMFBROCSZGiIhpJpc5yeih9nn9OCfF9edPbhdkKIbKhLqneguFt0oUS43lSpjLavnmRiPIyPsW/IpWlgAYtCkdCnfaY6h97ib4mVsFm0w/97h5qtk5KmuWWHt3GLPHX+cJ6ll3tHxkCxwiimhouEd9FaV4hUn7kXVw2DeXSxvIKheoRgXp/GbqJ/nnR56n6PnnpuRJB5Hm+cftU/d7iRWrY5fZlNe1hZxxRumZuUspCEYKKHSz6TtSuEl1JZsYsuWNJul3SSqGd7fG7jhqN8Pw9cXWGPrpt5pLGheX9DuoKHd2ykhqONrtqlo8J6Z2KOfW+EaJWGkpn/l5ecdJBtZn+geHmSiWB6iqKAn2ZwkUlni5GPTGepVIqmeFS/gV50e1KdRGFydGRDlGN4a1d4cnnAfUlaj3eQlIp3sFOOl4S7lVlcVHBOTm6JTW47VslUoH5V3b2LoJdxF5TFjWaDYY65g1icfGZgiHFpL1RtacKdZ6JuvP3fQ75rfXJGkquyx4VyW8yfHhx+SN5tm/9YOKVUdKywQWRzx5GChDmpDhpNa3J+Zq6at4sxh5SiojiwmBQ8iiiXOkprkmNKYOplg6l7Q0SCiLGKv8BrqXd5sEtEqXptiKOoaad9tIhfcGOJmZSI1Z61lZGEuLZuqW+AyntifZaHvNN8kFWQg1+reWWIhy6XrZaVwE+iY6eNX3ksNXuUkVuo2ByJz3yUjQFQfINjk27PinlXQ15zXsE3NtaxrK6lf7ZsYb2RcHw6iksoyX7Lz1N9ecJyjGijkJ2SK4OkuXN5uDliv47KZ3t7mp9tk1rqg6HvarXjetWOa5VaqK7LpneRijK6g4p9enV9oJKqoVKWOXyzQ+CTVHUBYnaYXa+JmkmOUbBZXpqac38ahCd9Yk6mH3NQfmB4o1yEtdOJic47hHZ7U3yAfjZXimzPgqWTd31/iJtyNbNEtpR9XVyUqoSGhqqHiL6Phqeum7CDhISBhHOffZtqcYWghoCATHGPbJubYZ6CbHV2nGN6upNrb3ulqJlSqXWAkmZVMHhrgXuVVoxRbYdFeXdcdn1bb6d9a22srkCnoXeudIq9eJiBfMKKfauuZW1xULOekP92wtFhaomVXp+eqWt0rXlWk35VflC6ZzWHr3iQi8aW+KmnnX9mrI1Pm3RusYhil65Wsmc5l2NvhJ8+/1i2v2XIrnx66VmseTCEiF51WIAaUDtRlylZlplygmluSlxVgHloi45tX5dbT5HkrppmZKbGwY1rXIMpg6aVU6pxZV1noG1qrIvCe9eycoOLenp+e4JsUU9VQ6RZd8ficqGsspxiio2doZt0zJmjmpFxSoFye8h4lIWvhGm/n5mFl8RjlqaaRU+OPlBsX89xnHRQTQlKYrKnvn+hAY2emIKbjaika5GSQlxusVJMdZ23pzmlg5KbeLN+vnKs2appqVeRnWPIdX6fRm5n1JV7dcCmc5AIHyNU5bqBv4meo3pSpl/ucpTBTJuih2iQOvOcPbuhH72OoXVKhZZriKiRpkNo6IslwbVxgPFluJ+eom7Jl2xka9aLnkJnh4+J6btCar0gcWBKlLajUlmKoS6Aj3uKcmBLaY2CjgZ7e1mipSjWhHpVif/Vf8FP/2R3PG9f3qTVdnQyEiuwmH5iRnV7gAqJtV1C+HZzjHx0hd2KUn9oW5tfr5h/p2aArq9ikqVTZ3jKZ6e9lVSMm4a9jVG4auYkLrM0nl3AU6cFgT+imp5NpDBPO14+gE6hTmLARq2Bf4SAlWRqQDyKcJCXMqVoRUx6hshkzKB/gIeVeG2aj4jQR7ysjVOcuxVnvMFjurqHTGg5lyz/5KKNbWl3PaO3z4iDoVjmR5GKpSWBiWRoonGMVtt0iFTKL+JyRDJqtMeflECVki1bdcTLHU7BS8P5XaB7VVQNannG7otrh1sClb5h25BQ0a2wbE+xjao+1I23vm12hFvFno1/a3GYn6VXa7phiYBndWZWhXGprUGKb1VoZ5SmW9WxjsiGkIWpj75RnbOVZdtNd7OFR6lIUoeDmqZdn3GJp4FrieNvhs5Zb7x8qXGQKmiMgZIvsKuHhr5+iqxfbkJSgmxlaWP/Vi1/fY2ia2e1sqm9VHeBboCQmZyhdbfnjY2isbgapKz/e5eJs4GYcU0Wm2x+lcJ+f2JUtICLg2uH4bxTpJeenFR3poWCe2mKmp1tIXrBlGVGj62famJ0eIhmu2yMs257n6BYj753alhbhkB0W3Bh7m6Xe34FUXaAgWdBm11gbr7ERp2kr2NlbJmPlpN5i4+TUuE3hq1TfIVzkndUnmJWh6OSSpKTLaFisUpIifuihIyQwcjbYacg4+KqTjhqG6evSpnmkMF7zSq1G6CnrWh2gXZ6WYc4gItEgNbFOF0/dgTEhs1cog9zpVuZ3nRuL6WHMpfao5kSg4ZppjpeRdVin3Bq2oxQoFq2iHz4nzQBm2F9cIkpDoV9Z3LFXKqDZ5lxVHlHSIu/p+otIm7sobaVj3KZh7ifmSuRN058qF1yn4icYIK3g2WGpP+xUG2jbJSPYa9PgpEUw5hjfq6hHn3qR498epyQQoAlcHmIZ80QW28iX5N2tlacfDiNirFe3Z1khWq8mGR3Yit/aSVJYUaZfFGEen1vgnhfllymvllfRq12X1x1pHfSm61QZ1OInZg4rtOZiFnbYYVX1pmmsGSk04eX/7V7gz1C2qNsv39tp6rBlq5cXSi8qcKamVqx0q8wmCuikGZWOH07XlloYGSxXXp/x3wQa+4/TXWAo1QEtJxKFIrOnbxjQbrDlRxkjTyBYaKmhvM74adFpvHFbkWOaG1kYm12fXM3o4mBj72SlUvQcomcnX+GOn1cR3Iwm18yc2JZlViYfHg5kkJXiGJ8holBi2XbSwGtjFWIgXBSqXc6djxHbYZySJXLs4R5cHZmfwmCdG6wu2rBnMNRgn+vdHyZUIOveWOJX2MxZ26LjsZbYEh2cKdXh6VWr1FQrrdep1iJmrlsbLRfSooBatu0enxxbkeCuJesPXgeilTnVoy6TrFNl9NuX5KEeJpUOMSOqY3PjqVro6xBzT+lpbdeI3h0sb+YHYZ9cpShvi4/a4NmeYY9QZ99PoV8VnFFTFeaSTmnfZaJWmh4pJ1Ubmq4gU1+fpLBFo2kelqUQWFutGChZFhur0bCYYtcY1JYea13YYF6qYNnh65jmr2utnC3Yoppsi9qc3aOs5BOiqovjqxTepVbj0uJYmZsgT6WoHodxYiZdItGc2FcaTOnrXd/dmSSinyQuUc4aJaOiU9+p29mL3dhQJuHZv+WhFleg76qjvR9ay9Bn26D52WcrEV8b3WWEJk6/4E4X7eSpZ91fHWEdmxCZ1qjrV10Voq9njCKWamjz2S1pHFbZY84bHtegMJucZ5qqjTOdTqMjYtoanuapzG2ao3GWqPF3l2Tf3WiVYxzm4Oid6aMrKShu0eePGGsa3xxm42fUVFIwY07upOWXltyHaSAlLRve3SZfst/a6BUxbCIdY58fWOTlIV7b1KUpjtSMWJyUE5/PW9kinWPn3NWsp+cl2qOXmN2X2Nmb6R7bnRTgWmMf7N7EXBPqqKNanW3TEhzqmPIpQGKsolZant/poWZjjRWn4ezSENwma6lhlagjIlYp4+8c5pxmTtlcoNzl32+U51oYY2kj3Btf71Xyqxyg32ZcyuKoqOiOmaod3qOfZaNp4oqrZF9kqNwhHo8dkx7pZN9/2BjaXuFcnZxe2zUV1ZfZ5dcpGeDm4O8yblyc2pmYHqQgHB+skSpv2BKeHhwQaCGf4WuUpJfcIVyi69Rh4+gjJ5sWJ14pKi5gah5crR5f5SKYW+rj9q1b53LYppeXYHGjjphXIaV4dKeMJh6qP+noFDqdbRkpJCsXrSY5yyGlOS0jQhyN8F6pV9c755Ib6O5cjewrq/oT66qhECGYZ90onxmhFWWlIK7bi5ZT1FcUnxcbdJkwo9EnmhvYHiDXpZ6ed3kdJSo2WamMjp/S0+iW5OnRXWb4nBvJKlxM685VrZViE2HY6l5bLWel1doma+MS9WQuIa+f1PQfMpNip6gWJyCNZT1eps0jDUB91V61MhKwJZpUaUiso9toWd9dV5RrYF4srOJf44PWWyPVCjKeHVeaH+zaEU0dEiuQXrzvLlDUIBNhqfBn1lSbc9+evDBf6A9q7EqpgHhNaxZnaqRxZDPa2SCxr17cIdpJ3CGR57Hj4+JkbqoOXGQeFh4KJGFSXCAQyeqZpFoiIcynYXAhNRiLVyZuZdOi59xb9fDS+K2X2fEtFlHZXuPnlTTZNBWq79Ha2o/wUdGV0RqWSJAiY6ZVAdSlWekcgGYfsKJUYVZWYV7hv9adW+vcOyYcDJ7b6ITtKpaw2+naa5Kqoi3nYaDkYuQZ3pxgoDHg1SpfddypWi/WzyAdHiSa6utR76XP6N6f1HKR42zupZlrzpWfH+bcW25S8KOOxl4hY6EcphMeUZKop1FkH5w14qAZMLlULBr3Yiaf3CqVHGieFCWpXyjZ5KThVtrer+qgjRaOlqV10qLsouHbJ16k11vkNaBlIlnn2JWgcJ1SV+aX4Rrm3k6C4uIaLqSkXhbp4OUfU5FlZ5lZXJBvnGogYdvbXZ+no5wlz9mdpVTeXKwi4hYnGqVa3eObVaH/7ZteF+CoX93clFqX33EkVLmYHdUMpeIfnVmlcCeoWt7tZGr94WN0pHjXZXOVs1dlYo+b6LLmqlUS1OrjGpumCpniZVlZ6uig0IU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g7V8UMRiT4jPgoOcyWxqooKSY5a8doJwNbA3lnZRHkBNgyksXXaet9SOx4aBOHEy3KegOlJSUo7cdWw/NtJpenH2oWmjnY+KL3tLXxBOSc7oek+w0JeEmImgrJWTbK6SW6mVWlK9m01hxJ+FY2ivf6RrgrqddFqKO6WFdaR6rP5kcK1Vn4iQHaGcUVs7dRWEe4+yjNmiacSCjVVCjJdwd7bQdm5VDjefbP/4hK51fdl/iKWmoXupTHB+eKlXe3JuvZl7ksSAvLJQM4KZlZIBck9+dn6RfWVwo2RkSYIqr0pgg9KEwtqliYqGUGY5PHNndpOyuo6QiaGmtI501GtjYWJuonk9n1qxgrh0anlxf2G4v4NjgFWZWWlQf5tWlV1unpflcEeCioZ+s3d+gHxlgXtldnhZb3uOpo5yjaKNZqWWmk+DloqEP3F3OpWEmS6pgZhQg31vgaVkj7jRe3Unor55RGJ7aB6NsYKoyOdviIKEarBuTnaLZX2ZZYdxUFrWrM5leVS7ekhiNmx+MYPKlFqkrT14X4yvw11oW5l/oX6lvLmwfVu3pr2Dr3ytUAFGcFlYn71Vr3uUiYetn2yTjaBTrUEt7ax/fkRah39kYj57Y2CnjbJmcHS2T1uEjko5mbdP1HV1w5N7Q6kn7rByQWucNmCHiMbRha1ehGq/cvpsYE5yc1dnqv9WlS9Xgn0wY3m/obibqVFol8A6QDiITZ5fOGGYaAHRda16qoGT356BWraBO05mm6/D+WZIoM2bu4KAe064cv9zblRko44xcVhgQI1thEw/MDWKjnxLdopMdzRnpYVhhLqNzYGNrL0jGJyQaXqRtFzQoLGZc0rY5VPEkmGeknU/J1VZaYozQnCTeYt1gFudPF10cIJMkl9LRFtxf8tr0FlAkhaThYDIgWyTXO9kc2yUvJVAJ3BVj6mrh5izmHPXjm59ZXK/omF6fH9TcoBxP5WOg7xZepuzdoqpfIxgo35jpoNvXnrWXxghX59VsMQ/bl2BXG6QVGfUbTV9ZWOqSomBLZV9YcX3aGLWuGJbu30aoMuYjop2QNqAdnlqn5B6UUp+lJV2cK7/Ov/HbpCUSpOZVGwrl5SOr5NPpneBvtSvjXiAyMGP1OKR6SeUlHe0nbq5bu2bU6ype8SJnX05lopxUJGImq2WVpWxu2vhbEKEMl2pYsmReItXSqBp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XIJul4mSIFtXVGdhhIz/l2aLS3JlWUbcRFKEMT4oZ3lri3OhfkpyiA+7R26dj36NjaB/cHE/SF+N14Rri7dtopZZd2OC4VWnf2uO65+BCWx8toBO1rOfjy0yPEAvgKt1oZCjYnSMl2KKX4+JoI873pdIeoamhFByyZSVb5KjYZdmZ3yOe0F4iFOSqGUrgIeRo/+BrJxrTnpEfY2Yd27CwbaJY4ifqCiJXIhZS31kqFqo8nr/S3qLJoSfiKGESrV4nZNiZai1cHmzkpuAioh0mFlpmHyKr2INfdRcfpR5Mu58iFeScrGioFGCdMJHn63rYFJcgGuBV5VIk1OJls6PmZGcZoGXuF0/v0dkbVB7faCA0D+Cg3lya4RxrrSLYKawnZyso7VvhmA4iKJ0Rio3u4KNtLe4gEcBsltbooRqCLd2ZnmUS2QqS4sj3pWDsjd8p5NzhHWMgFmglZ+HXXGlP3N1rnJAQoqmtjg63EY/eddSgE9kQHgiu0JLm31IPYbYpY2nc3pFaFG8fU9faqKXuYucw4SVutxxd+CzM464Wo1YNz6Vi3xvaGJ8VHLCM0ZhlmBVwXWATqNhvH7CgLVoQ6BshyaBY5mEGnhuP3jQTF11rWFTZFecipWrU6VHaLwycIWMpl+hWcWef1RQspR/r6wkxGB1nquDl6RGimnMNZecn8DIunymZql9yn2iAYqap169dnFAQKpbRrQdbI9RZkzkVo19DWhpgKSYgYySe5W4dGl7lXuqoGiYjMppgVVwbX3/qZmwbm66folwc4X0gR9qg2e/dlKrbEw5soKHg3muVIt+jVK8dom+sMI5zluBqmddWo1buqI3WHlPcWiGmpOiqmRnIo2Cj4JknqmPFJvLP3FiVWphj2xVM1dYhTuGLrtHIY9lcJPDto19tHpdTG7TXmx5hdY+urGov/+mrFmjiNyaSXBPib1UZaVrSHWxn3Km/0RstB+TpZeTZGNGZpVhXoeQhIjzkIe0q6qCb55lSGWPO6XQsU6BVHRcTWyQZJ+RblDvmmGwzT1DUFF6T2BruscNncahgPFUuXeflSTIoouUjIdmcVWcf5FsbnqRU2VroJ6PHGfDPLFasXB6n4jI8J6TeZNkcJqQ3XqwZql5T2mOhTLMT1ibXvXDin6bYXa2ZmKmtKQIhYW7RFt88HOgnVtIZf9Yan+if9TFuAshcHHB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js1ihyy+mIdTzlplQ+MBb4uunFCMYomEb4uronN4O22Nj398Z5aGv6RnxLBKOZR8YZVIe8mDd3WQpiKYbWp0RaFMWLR8VoaIRUNj/2iWSp6aa5+W3a+EqIQ7loWazjJRV0hsul+sqpdIgUg+UYB5w6LCuVPplW+QZnm3hpqOfYuKVq1eb4BKfdidkq/IX2VbVHuobDCGh5Jgapiem5BAo3enjW6OjLV3Sm3/U424WZKTT51ev6N9d32Qg4xZlaaMdoSKX1FxthqW1Ea+YNpZr5yil58sg4+wj5q2k3qYWmmApD6hXIeBe5G8aaeVZ7CThz/RiMlctnqbNGZenkbKp2Vug44uf5JLQk9hacWpqUNwi7OKPVV4ek7FtTuxeqTKrcMza3M+iyZyX21IbKB2cm2ZS46AY3KUj37DPW63TJCHcHemhVODclxphb2RXVpRls6Fx/+FjqeLilTWbq+NiVyWhjxuloVTdZuVr5JaRpVKBkk8hZ1io395DXqT2sWOgTSLx8KciFChc7TelY5xfXFjeOV2cEMkcl+NyUd3kWlhY4aguTdthV5Ly19eXpqXTVeVT5a+Us+baaBCgJGSNKmKm3mTbndJsSF0gpS7h7CId6mpiYeZo7eLW3VdYgGtjpODh0eNkYFpo4SrdnqBlpSKdsCQSS6rlSxZg5aHlF5vikyDa6ttV6qHZF+AYGGgySmSkatrmXCGc4udVKG+YWtY1cxZATSMw41MZlm9qFKogYeLXEWpZHlcnKCPooGdiHKfmXyLTqCRxIhUn21OatKaoIdTysF6M2GxqMqehm1cYlzmINTR24T4I282tnS1mUuSh1uwwiqgQo6HuqySjq+VQaufgXGptldrilmiloaxkVmR+899/hPGj4lxXpqosW/OeKdbPZDVkpJSrYaFU5CEsn5Mq5GMak9zklw/mXGhuGMfqNB5lEctjoWcUHGMgD2jkwuvleqji2+sgi3I5j6Lhk6LdZmKiMqEqIV+d0KTgqiblgKVi3VJfY20ukyguGFJjGYlwf9HgYZfsJaRpMy5qH6df3KjbMU7dERhumVyhjZ6XVl31ZvAUFJnw1FYmtejV6Bxe5iDVDltNM9fjaegdI92l3P/l62PVluHc8h5Xr6SwX97cUyUZld8h1ZkWXp8a0VqnpmXr3OAcJGocJuGmo+9o2W502o/VHGloahlhIfBmYd8hlaW1DaQeVRgVaCOl4xZQ3ZIfIV7RcJsuaHv7XWVNHOOl3KxHnJrpFFIj29luF0bnKmgpEUexWugN0aNSXbQyZ6Ga52ks6Lsi3MrZ7/B/zyplGFtoz+qlZa2S1yDcJiTV4OjVE2SZmRQaV1HqD9oK2+rx9FAirBuhJyfaJ2QZ5GYi5yncp9szoujXmihZOeVKph+PN9aSqONPcNsgbS3gn54b6S8fq2Mh1FzOlqZyW5U0EqhTnCSd3w2WYjcdFlVHV6Mn58ko17AY4WqS8w0JqQlHX89lpN3x0X4d22nLaFyz6KErW1YkjZ1tYN0QXRlov+Ckn9pkH5Yim2OX07GmmETyI1cSnNoidJsaVh8AkOjPJrNdW0+k4EtNRqTNGF5bzuHE9yLapnzMVhimRDVQIxke1xAh7meWJmLhnNKZHlVbaKtUS9z0XsPc4+r0IN1kNlv5mI/pv8nYHijQdRefkRlaLXmoMg3RGBJh9iNaVuprGSbXpefs2hsY5yPl4Wnf6COC0KxYAlvqKN5pKKM0GFso6vDZmhEg6iVT5y8iEXTmEq2n4Zxg6OTeauOqVeOhUZ4UVF24Dt9jHqMe1RTjkKHt2vdgLB3u3iHSupIW8DSW2CPqk5Rh3uxdXtKZK6bhnxYjgF7bm9lS5BmtmE7Y3eautdIblfcu2qBOn1mIFKlumaZN7sbcTa4mV+wfXrIRXWvtXY7po1+bIKLdFx7hIibxniFo5KstpKmmla4J2RUimVvan+iaWnImma2MW7CS22OclKparJqlHKFl9SQi1WAZ6h4nK+MjH9pSX8uQGhVeH17bWWsh0hqJ5paf3R7dHG1orRTf4rBgVSyfKhuZ2JrT6KOqo//sFOWeU2Ia5V+77l4oF2Rcf+90H/sTH1HGY2sddiGZ6GXlHSIgXOnQrGNZbEtetRJdMyilHtPgo2Vymiz+L6bxpuLp2qNhV9pxG02R1hwo419fppjfquXv5SBlaapd0aGQVpdjYaWZx/QeJZil5SMMT9+iJtBl3RqdnKDu3Nrhmp7t5xzSLq3boJ3lFKooIGfdaODX5KUbYN6i25haKhnXWVERXR2cY54W5lngZWYnKeIgqanVyFepWxRNaeDjXdZjpdtrW7LIuOrYWlxq1WISs/RhYNvfa8heVatrHx1aHJlm4V+ZFyevYd1k4anhkl4ll19Y2p13YyKAUtgen3IlJSCeGJUJl8zfz1oyICNTNCpR8pKpjtplFaZzJpfa4N2it56lHdanUNhfFqqk2VbO1+aeFd+pYlIgGDXbL9zu15MfXRWpzPKfP/Er3SUQWcqYS2hhGmBdItaN6ZegHzHeZdYcXjRZf71gOJTd0Jbt6I5nWfeP5FMy0iMzZk6xYSg06mL0IPmoMmogbazY6PsXdFPuAGYYl1gnMhRinGJkIpaKkaI0klLaY/QwYCHd++wSmyQR3+Mf0InfolOj5SKn4Z4W6+dfJl71GYteXaoZTKZcputvZdRdDWveImGmJ9LZHAbPNd+cayee2I8k3FZj4qxNHtMwaJyjY+SKyyRGIWlP+KAeLmUhFeVqXV8n6JkhpFUtXBEcHiQaX+HU2+YfItzSWSEgZNeh3ush3Z6cphtfYNrkUt7anxzVp9Xg4p+hXVsiJNqcY2OqWxHqnmAg2uXO3J3ep2OWZVHVqByaEumf2JSe1hnpDx5PoJbeHuRknBsl2OddV5cbWybW3eOZ398/2F8f3NtjU7Dt144N1hlWqF7c4Z4fI19R5ljjnqGwmWEuaWk5EmDZFV8bINubkRUbHZ/a3h9obWQetmXXV2HwpSPqp9DkmyZhEaShnt34aNxnkZHfp6QdTEnbn6obYlipaKnk2JlUz6palyBh4PElZSBm5MkXauDW3lglAE3j4Ggdod+WsJo89qjuIzmoL7kVGCVtLe4oq/vjKRY3yV2eJY7fZKY3Hrblq4wmbHKUG+rdLRESDKj3FuVnaJ3iYdmI2yivIUibYW0rkuBwXWvoKqTfkuJbnWbhFuY/6BBlW9oUYatnTWxc5yvg19ePrxRW9iQTqKUjYaHPn9/WJadZRVWpTic0aAymmBHXUSmqlLxx8j9L5ZaOLaTZ0NtT2trUC6IVavQilJjZ8V8kW/ns4holYOrVzRbIqJz22q+rnuJYHqGfW2hpnHauirRll5bh5mCcGeqoFF/62nCWXmUAatjraxFroVbq3tJlWtisoiri39NjtSLHaA+iqWOEn6G24qPg4uoN1lfaMtHTX/G1K8joDGFsJyGl5VimCM0an9gTqSzZmqTS7mPi5yrPmE/XkJ5TFxZaI9kV2d0nmd+fnXJhmx2Va26eoCOkbxOwIrAYIEeerOYuLZFaqFIenqSOHuEaW3GY4djZGMBWWiCjnSgkbGcYm+uX51qjX1xhZVkXny9yJJpXnmsYN2RoqOIJ4+CxYg8q7dsUVTiqIOfvciSlrWrcDySrn6kU4Whj52lp3rweG/dsYapqGpvn6hIc5GLpCo3kQFTY/ulX5KoTKpzcrjbQ4dQkaVCqGB4nXSCZ2WTmUprdYmHllCjQreIn+W9jnOhsGhpeXBtVUSsjlRQrrJ3kYRZYV5Go3PWrp509AdVZlKCVWiNUmCreJe7k2B4a4LFgHFdbVVQpAdnTY/Rnthbm/izjEenk6CmkoyCbGpvYNubo2Vjalj1q2xlrpaWOJSnTFnfH/iY/6jtpEeiW6efHKY3WPU1fJe/vHZodH2dnPOjykt0lXJxUi2MinSgrZmTcXhoSo17XmxuejhNfEegUG5zcoGldaxheKCxgnZJfWxyf8tprIiyIW42c3VFu4WEto9+Q7qphVB4TUiBkYaJpoTQaZ+/c8eVYNagoXgxWHt8e1xWXIO+qHMkQ2qAp4iJlHjdzWWAZpBIh7Q9dVKCQpxphID/anFXXoygYn9ncYp6frh9SAlfhHP0zmaMfIZPV8N2klO2ZECAjEOVAbdumDnGc5pyMGOOMwxjw3PDjqKRo1TJukKBgXFXtqxwc65iSX/7X0OiYJw3ps1onS88ReHNZCCUdkOrVjjAgZmLNo51X1pmWFWW0hliQX9qczDZpCwbrVgqTGDL+Hxnh8RiH3I1igFIbWRya3+9ZVyBKYyLXlFtc0i0ZEVvcKrgrGRzqJazT1l4V3674oGSl3VPYBtvwHBNea6bsaSEgJaBabKltY9wr0vC12tmuiVhdcJmdlmMi3ilp1tYTbxvm0bQrNxjpr2UoqSOlJ14rlSRtnyZQVSTiFpdpY+MjVRiZFd2apZH0arRgVqQmVt8T3J9Z7mcrIN4kYpu0u+qjbitu1xIAr3QlsBodcCcidtPvWtnU6JLdrfH3EBX8XF1wZPXr9YocLVygqA7PYOkfrdQgZGOTqOewpOVk5yPLWi5o258cEGMgltmVo2Oo5WEusmjS7Nik32wM32Tlo3Ip57/r5ggLMqLy5ukJI7WZ6m3Sfixukq0bFWDdv9/PWWOxcAxq14pj+RnQqsH6MRmeFeXXHVEb8Fx1VnDwei8Y52gxnKjgYlGaUcxkjR/sFxOeutCRnFzRq1Qoe2Uj0Vqn0D0aMF2W6OitVOyM49jLqhQ/n+uPjGPRWplcM5atJNbcKedkVWtSFVpVHubY5s7TIWmmWeIgGWfiJ+nNl5QsoZpoq4dScq1gKGEq2puc4dZb7Fq/5ZZrll1s09rs8FlgD2afJE/fHrNcp1hXpCCS7qSdISCTUahU2GUk8KLoF/gi6BitVGRgo1yToZchkxGaIldR2asgIpyhXu6r3uVrYKvsIqYgnDkQzGDd8F0/nwvN4xkmpe/tXRjvaXPguv0hQTLklLKAUWVfGrLnzju3Mytt493j12SpUWKupZCIXCEnI5+Pz6ZsKnkiRSOZD6yc1OnYyJ5PH6xiU2gNcqhiVWVgVtRhinicClvpIIhfxC2rZhxrNQ+olqqpyK8mMM9WXr/gL5jrn87T3wGpJzQVXBklFGGZrx9jYKdvaKQlZ9BwnxYkKtxdyGPcGyhbKNvmixRc1ckmX5At8s2jqayeGRNkGNKmZljlKKimY2OR42WRFjTa0R6/4OqfCajpHvNYCyNi4hmb0iefHSm1bB7Saein2BaZvdxir2TXrFdh5RylpJulKiubqVeiYPehk14nGaG619BXKKkclWVbHrLsIVvsmNPsYB2mZRKbktzy49tpZFpjH2Ugl5eiGRNfMOdbl6gl6GOel5dbIpIPXpGb0yFhYZCviykiqBpV1vFgzGFjmR0jWt9UcKAAX2cV0pLQ3jAdKSMy3uXY3p3jHGCWTyGaaORfINmlptYgnWSUX+OeJ+Tj3F+gGV6jpiBboaY/11qbY56c49wnEuOqZKabtqUq4CDkl50bG5cdCqmeESJkmptTJx5taB6eoRyoqJWlmezg4ajLi9oa7B9gqVsgm1rc25VmHrHh4S6hGKUaIxMq4BWlYloZHlUrYxxV6ObQU6OaWSBOlltnHp7LZqOg6HbpHeGq7KtMK98125Cdir/R5kseGCsoHyyK/BmrstdTVxhjrzfTnqHq1SMW3RhSlLCjTGYfqFetnqer06PdaRllHrfNFmUiG/l2bGWTmpia8GPcYxJoj/pmJujfXNjTtGTlx07GkipVIbffl+LsZt9fy1hvwvHZH9ejs5Eo49doLZWS6qOib9JfF6EsM1ymqnFTmR6I0GUp1oqZprihWqRSmyaUIVa6Hw5byukJsA4nk9eSp6UpG+ncnxz145uO1a2/2dZnqkqrUwtR4NtoHF5sX+McJBulGxrPMyflolruktZem2YbZpZQGNSSaeqM0FrPaS0iZaTjB9EU07fXql+jkJrdj5ycHBaOJN7wp1lZSKBrj8wi7VZfqaHCY6GwL+RlHF8wIlbcTpafKInlEhWsqhgi4eVWZk4j8llZYOTk3VlhI+oXM6QbQFmoY7QR4hhUstiXlVJUJeIYuuuu3dQTHpgZEFhr7OoqFDfnqWDXgtlNHasvIeqlixkkViPwk6EkpNZqXZ9YIdmpZ5akkxiUbRToGtqan57xV9Hh2t6iq9pjJ+vepnYinxywCGNkYt4irJsTIJ6UHuHpXRpb2mFhJhetnKLoIdin/97iZigeYKAZJK4raOnXz6tlW9pUaJbSLe8hW5of3SCcn50g35zYDVnVo6OmqB8eWeggot0QmOOarl8V55Jmqu2XWpnWvupYoW0fG58l3+cpIUqinZrlcBtso21tKpBzV+AZZmArJKnqVmQdSJ2kbR1m1Cg65dYelX/iVaNcK5zZ2ejhWqDi2mxqP1b6HxJXKmCfDOXQIGG0mt59HZfLa+cnU+PeWR2yIlUcqeeh3BEhnpCsYaTn4e3ISimroehqkKxPYeHPcGhhZGGaopYntdBt6SCg8VNdp6pOGxxVni/U5CSnLlZe42nQ5iFXTKLiD1DurKzrpGGTy9TsM97UZ1TeKSojoauHMBt6GxchnRiultyjDrQa2L/zOxCiWWyaKetbH2Bj8mVPjqdaU6bqoySmG6fXlOeqmGCe0iHhp2FY4ter5KcAYJflHg+modxeZJ6u3wUR6hiQ842lcJqqJFtin9EtHzXx6d2Mn6gqNTGmYo/Xp18ZY1vmY1vr7mVSHRhUmKjtK3mqonQi0yAOZSrcJCTlXB5flieYXBkfIiVsWpornycX5aN0GhpjJORpzOnrnFWskQ1wWuKi4y0pmiIrSBaclDHTJWylI5uu0FoAXp3to51c41mJHmwtZqLpYmedVzin8dkv0VtiaqGvm9iU4m/nlZ/bm7zVJASeXJySJZ/nKxyW9t2dYVlfHJomaZzo8lnkkSFYIhYSrOdRXuhszu2UGHTuXyrc31WjUmVYae7eIloQk2bvYknTnNQOaKCma1/m3x3go9KamNZQpFPAauWjy6LoHNoU2FtW4Onwz+g07NReH6GeHKprrdqlXl9dU+TXbFOg6KGbXJqdytaeLpcf3eYjInFno5jTXtlipGnioWDZmSklbqMjpZ/UpK7oV+DZ4t2e6SImVdOqZJmRqSWf4l0i1NxlnFDg3O3YIaaUH3gVay3b8edXlm1SbFrqG/IZIpGroPFUqFffYjKx2JLfo+DdiRwgw3/bIq1mn6lhTfDf6kDiaCBRc1LpEnynpCCa4mCMU+KY4F9WneFUaidVKpJZaCEUEO/IndXt4e2rlKgdW2lO3Zma5KnlVmfe5Crg2WK5aj2g5aMoIJxglxnbWOapz1ikoVuRk9+JnOPnG+ChGBfY3GveGzHhV6RnVPEjXiAdXJvcHeAiXGZYF6iZHqynFL/UIxJvdWkW2VmlpqohX2JWMl7fHdfYYhxiX+KZ1+Ihk9SlnCGi23C8oOMjapmeHp+SZ5wabmRcoRjnsPQTHk4Dm97QX/CgnZRe5O/RXBLr4C+tHSTx3xm/2GNppZkpzHZcoRpx5fQwFdUdktScoKGWGkTy5xNtSZTtH5riWqYZqpO/MNUdpNpiU9vn244S6t9eFGo3apZU22aEzbKLFVOqLpnXaleZmVki2q6gLJt0FVsw3EBeYIoXspMYJmtM8hsloEq06SqlVSccoT3tl5/WbfIgY2vMa/VkSl/loyiel+7b26Lnm5zWdy2dLxiarhQSkS7dY57Z6DislAffNNOYLZm8HuItYVbw4F70dZW35VjuaR5yXFrR2q6jYerR148h8Z5ndhkdp+il4ltgIC7WKQ7Sm7OsHV5h7utiZ92mVKAkNTnpG5FlkWGcKXDpX7/PKqpP3adgkUid2yIUIpya8V2uFmirIBtekqQsI5otlBXvtyisHqHQaJbiZNseHk1dIrRdGrLby6haqeKpld8Voykh5yMQ4CeXqXChkGoe39jpIA1lGqYZK1+UJq3stmNdAeHY5ZubTdrr4WvzW1Ip26Zozrfbxo/U0F/ld6VYl4BT5yyhYthe1d/WnmlgXs2sWBibmmWbXp3japtlcl/u2t+tlGdc25zTHd/raKphWNXdsp0boBdYXFXjUt+ZG6shaKMhn6AhlqLZMBRpa91fEpRc04mVqFcf0w4l8Jrn2h0ppiFf3o4Z2aBcoCOcp+DjYiPlKGBbYWFio7qh42FiI+ZnZGGfTd4oqp9hoSaUjJkbW6lhaGDiqq0upVRcJ6RgGugelVmXpOBaHB5bX96bG2JjHCrQnt9dG9vb5FhZaicqshzAYl7ea6Rq42NYpWaUrh2nqF3fZBxOalof3xLyoqebaaciKBhf7dojmRieICVjKKGf5mciEqRcMDQlJdH23tfnIh3homUhmXDN1KAaH2RrHmfaH9bs06fqqBoe4Z+d6mTpY14U66ihltosW9Coj1qP5eTR2qS0ZrFVqNrNk6plaR4iGqAaalRUYdaAWd1k36ew6CdO7WAa1qbm1svW4GZ1I2XeEOdtZygOFVtybNhb4SCy31edJJrU2iLcIepOHqTNaeqbJ57pn98SqB0rphkUWG2nmfMi2ticJOugZODiXpsYUhmenp9gnnwUE7HvrKTfn4BVkuIrN14iLuAzINymGp2oCBKy2N9d2xbonKom3iEaaOqqkBqYJd5gj+RscJIuUHG43rfX9pLkAuC4GxTb8p7PJycMKeqcK1anpVljWA1rWVuhZRbo3NE3iiIlohQKIKP1VpCYl29fZ18/SloljG5S7Wtapm1msuFe1KYgODoVFm/FEe/c3BfjXungHvUe6v/VnmxbJUWrz2QrGWiRJZYR7Zfa2tsyVeUU2hgc9OTrGfawIqdnTppZmyLSJlebIigDmFOlzqPg2xtUyOI1eOOabiYhYtxtK2VM11kblSTZ4ZjO36nG61mhVqhkf+FdMdmwop7TkKKnE5rmo94sqOwlJ9IiZGFeZecfsJKcZFXxZocVk1hOHKvhtlhlanZsFVTT3+VunhvUzVlZnqGL2R1madkkkB+jXN9M6S4oWt9mJ+torGAeZ55b1yHQaxOs3Fg2XvEeGmBY0iJhnI5rI6fVKh/dap3egGionZms2NrV2vQWIJ/bWWNTkZ/vIedhHWuXE9Nm2yihJRpq0EVovekrHNMZ4g8gHredIRwvXu3gZpYmmBIi7C4VHxviAWZ0qRtpH4vSoepkkiFPHGqclBzT5ZP0TinoaOOecN1lY/mK/9DaE6ebLzWvJ2SZG1Bwmdrp+R+Q31/0n6GizjyxNlYsVKCoayYVRyfSWhHlFU+vWWtkTdNVFWcrKEckKu6bWFORbRFU4x0hlNlzLlkv4FVckxaTWSPRJhNcWZSTlVkTE27esh+iVejY3E4h3mOY2iSj3JOaQFliXiwkn1ygHqInJVcr1KLPEoxb4h3aDxtZ4+cqHt8pZaJTYJEfIphnIuIb4txNZ+kZ66rYK1isIBcaUeNmJG3cXqHtWiDjVfNjmudjoK1SXaKf8uPejij0myXkIRTcX+AWHSQcIOQgqxXbcaBaJZZQ6xih04jk1Z/Xp5pYLBjX5NRNXXFh0SZkO4stdI9k6DUWGS9IrlvX3VKeko1p0q3Qf9KZo+vWJRTtNRRUZsngYE3hsd1bxzKlpp5ZKSNt7RxjW2MoX2uY2p/a0Fyp3OWm3C6e3ZWmLCSSogxaZGtgGdgiIhbkpltVZmB/0SXr2xtX1SkwmVoe6KDfaaSfWp2f35UWWiAj1Kq14eOU8RafI9YW6uBlKF+toWbuEN1l1lTXzOXR3RhaIN5g4F8daOiiYKEhLh+hmVqbMt1g3iTdVOyQoKwWWVXnXx2Pk6jrVGHlJCNYYGvfsWEUGCnmY1jr6NUaGSRjWKUz3naXrxfhlxaWipfeHzCrzhQnpZbi53/b9Gir1CQiLupEZdTOG+XcbOdsBCjfoSTxEm3iK90s3ZcUpB3hkeLkW9Gc8CDg3NxWleXg3uozoJ5pHmGiRFqbImxOq9ceqwmcVfIiaGBknqOfVywcpScwaVskpm/uEZqcoSTLoWhknu4T89eWk9xmWdWf2e5dAmCO5FvWU6KOpGNdqqRyLbKUur/J5JYiWhtP1GKoUO5kpJehYujbUNpjeJaZWZtWZBHanJovHd+XZFzcmqTr5tWnMusnnOFZH1JmmZzZndsY01ZmI6LbJSniYIehDtickiKrnx5el96eIBnllyJVVpiwZmWrjN8ZGxcxZp7XHuWYZCUmoczlpSKa5+Pxen/cbtGgolHh42rf5egV62rpYdpb2FBbIFFYEKsZHi+iqFYpYk8raMvg5ursxCNbmFmrmpyP1+pgEBxZIDKfIY6OWPQjZhBdplby6lPWaOw2aS9pkpqmjKNZWyboJ6W7Xx0gpRqfJx4eqaAao2OkZ2QZWxpwG55dbR0aHZ8oZtbqZW8aGeHYH6he4WgX4V6eX19ildkqJxaa5J6loiGcD5lm1aFXn99im5MtY+IgJWjv6Sbe4FnQGyUhFGGQkVzfW6ninS7qVd9i5OJc2doV1M0gp1hpVmnZIqZYV2Wq1OI/6o6aHVaWkLpgjur+k2gN8OBqG8zYmVJfkzKLMtdh0qtph2EMoJZFIuYvKdxPJVJqZgLcYh9W46qn5qRgXGxVn+alneipdafrpvCY0kxIjeEpaRnarJApf+hWjuXq6ljcaVnbuifgcVke5l/W1Gx1ruOb5ZNXXmQ04mKMW2KfIOjWJl1e5iWVShqc8aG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fahiSsVgJVRzl3SRZnFdWZV2ZXqKoYdcio5umhV8h5Ctm3Z+YVNs3lmCd6mPrrjBfoqHLH1MjpDqfouD62CDy1tSc4hveHxptwF2Zzknb0yEj3qMaH9xhlEyWmKFZJsYV5KIeUB4ii+DgICvqXxDaX+Xhqt6oHxcVnr/UnRsuJexfG1jri6CYHdSb1l2j1t/pEx+fqh1qENub3yNUqCndqeyko88gmxSlU1kjFtvVop3RXxIl65/bGBmqrxWc4cmVVx8Zkd1rJeHr3fOco90rp2IZom+j2WQrat+boGUmmCXRGoubXW+P3RyiD1hJMzBR7dtxJKpa3a1iWmUdH6FfcCjTEOR/xh4OGenuqp8SX58wW58OauRkzhKIDs3n+k3dbWBaZxap3jccw5FqKGfZWopZ1uBQ7eHek0ndGiIkZdbj7N5q5pyxGlHZ2Z7P9rU34ZEHGEtHamUn7B3opvXE7iZfIqEeJlsl2V8uFN7haCCfKJZj3ZzebOjOF5jwJiZmHZ7AV5cbolMW3aZjHOjg3twq4x/YY9fqoNKmoduho1JbFZWnnyhfXh3WHFzaXitWaSGV5BrYXBUpZRfO2fEuKx1UHd9aGZvkYGSYG2klk5pdGiBu7PWbIS0jGNye55axV2gdS5LeUxkfnJruHVPap6/g3qPqmGJUJCPZYhgM4O8rTN/f1KGUMBzqKNriaKJMYWIeHZDXcm1aKcveVd0/3tAeHyJx1xbqGCZiYluPYl/hpDIRIpTa8ZNyW9yf1xTf6WRunNoVaqOnqGVgLSFjl5lrZNxpQmPjavElGqWYGaLfWCQi99tmaKztqhCjarJcoqFUOZApLpQWkeJ+mN2Z0HRLYqMd3ZaiOdoXZR1VF1lkpreWYR1QlhfXHBbfopSPp2qL1iTDT9vp515UWp3y58BbSR0fX09VLuJfoyB1aQHgmCsuoyKbC+chaJRb+FySqUvXlGWyD3iXqdzYqGEX0ZFdXlnJH9RKnJYwdN1kHtCaG19qYwpfXQ1UN5tdlRGeuuFolzJnK1ylYB6k32pAYXAdUlhf3u2K1hgj2KR0NGHaJ5jlG+FeD1Qm3KAP2ZlZaRVhTekd1NuYKNbQ2pvnO1bgVaINyiRoVbLkr5Ym7mAYIaouiJtio2ybGpniSivml10UlOefV51P5WljGSLa018j6lxXZFueHeHcSyLjaVMT1hSS3XSn1lbmKmskoZZZW3Pa49dVIqMbIREQZSezX+EwotZin1tl87/mKGTY0x/jaRjqVFmv7ByfHmYdVNajoxoToFfomqWgTOUfXaGnIuGTZ+arK6QPq5vXoxjj7d1bXdOWYz+lycoZ1GOKoDVfXCtjrWLTYKGVzF2abCin3pwdpFbtGeNfX6foiyIx3afgadUjYRJfLKPrLEd50ZokceknMsThrSfEWLPQmBTn1M0lyFxk5nIlohwkoV0UrRXGk9TLVJ4jwFzbTFgRopmZ5Z/m1dQf4yTnLJjYnOjWrF1pu2luX5HTFZen1iIL+ZakYPqwSKJQYRdq3ijd+2LiaaNdbSGk1RJoZ9ih8J0XtB+W6SAhZJiUeJ4SbHJmFl4W4+JeJkhP7qY2G+Od3WZuJBsk3ctUXh2iEaYtLVptYz2e6R4hkTCqv9pj5HKri24azVhOeCLc8Npg2e+doiCiouFr3Konlu7i2FofP+vbYd9uV9sZmqWrrbdd4KBwoCce61SkaLRz4Gzj1NSqLiGoptwcH9rVo9vw1VN1ciMpX8zl15ycpxQWnuze5Fl4ZtDoVq4dpGEll9JakJkoDqTfUism82Zj3qTLoGOaqC6gqM6h29feUygcq5pY2VsuWlvTVynwaybq2mmlDqLw4FZjcuUYm+rly9e3CJefXhIrJOLJ6CjWp2Ig4jTTEaOnFRXfn+HHaJ1dVBLadJxSp12Rn5IjAFVlpC2XpueYG1xdaVtotqHPlOUWEm4d1GYwooLc9nsnVEngHhMRKByCWhxdK62sYduirF5cpXbnCtxqXjLukd4RpFgZ5NahYxqrO1kXJB0g15niEWCEHmGSIdg/5JuNZZmcUtwXMNlV3drT2yHFz93b2OcxJlfrZlSWaC3vMK4rIBDab/ckaqbi4smkt/orj9+sVGLoKGgqnSMdJ7AYJBXV7VXY3A9jliUx0+OWnNXY1KTh3eynnlMeTSbiJS/Iyh0boWDjH1KtL+2VHexT8dkmXxQrJNzK2J1sF5qiWMBqleHl1i1ks93WYmhrpCKa9aXe2ltr1eNgKZ9kGJKb1yFYJPLVaPYk5B3X7iOJMCkX8V6Q31xZlKHXliIgmTGebh1aq2BuqpgXIrvhHNZmrixak1Oq7NhfhmvfIc1vZK0qpWPQW2cj+M3gHRncMBWYH6FfHGbio1Ca1Z7rXOeyEpLjgTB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lI9UzJNjmZm8lDx2lHBuh2nHmb2qiz+VjZovvFA1fXVvW0+jYqRImHalmD2voXJ0lZ9Rk5tyq5X0KRKWoH94AWyLZmx9j4u2jsNuvIqXgo2TaaO2iJKUklZ7MXpSY8hjfpGCUQGb1YSSkaR8gJyGjKcsUoVyl45gfYSSqpq0bXdrjGtVaH23j6y1caFUm6ZWj4KDjlFNoIyPsqtLtHOBRlZ6l7J7qpZ1qX1OnZJ9kEIumldQg5VNqpqcp2lsbXBxf1m4pKFsd4kvTIOBhrVbap6qm4i5XouD2X90gGFidKSrdaOhcZZmYXE8lmdwR19bnCJRmLqToXhnjXJiiJOFTWHNa0WrXY2baV17Yo+CoHHTgm20WF50rWF5oXG/jYq6Zo2LSlVYUmJ2noeWg158bLq1hJ+OVXVmebSCPVNyqdRjwf+dbWyFg2JsdpZkmVgtPnZgSXvAbHvfSYNzZhSCopiwYrOtVpFfYypbQn2cnxeIlWZWXLhwtrerv81GZc2uaodAXXF/lTQmXO1rclZTP6ye1FVpZ7NaPblIZFadkUKE/8JZhyyNimJfYWKLf5ZCm4DoxH984UtdrddbjKqUpbRqBml4npiEg3qToZVsfWiMMY23mbN8mSRvjzW3WJRjU5F4oZ5waXaTmzwreGlNv2oJzKjSj3WlK4ORe4tuWVVnfl5usIeKgFOViJhyh5I+icaCza+NbWDFvG5+d5e+bpK6e6yQR2hri3WBV2yBSXeJc3iHco6bx2B5gnemYYGIwJlXsalhSniB/1txeINXcVjCvk2baGxkPmTSVE+MhHGEiJ9YVI9R/35gj3GmraAGcnKoZaqtWkt4Iz99oIBk/Xu2WsV6X3Vuf4qdXlWeaouoeWhQbaJgiF6nolZ2VU1slIQokn6fWtaHioiZtVBkK82ZeoBjYIl6k06deJxLcNKmypxtgHaSxktNSKSN1bH2JZxZX5R8bGqxq41YmqFOiFVojWlgaKHkPne6YXKoekylAaIaUpd7bnJ8f9aAPGbqeimfc1PPjWuEkoiAcXtdpBiThmGBkqxxg4WGrZtUyF5ciYxce9aTU6a0hp5uiMBWmFiJgJKdUD5+rWlJiBNvr3St18inb1/UvzCNWJZPoEKgjYCIfsend2uAqLSjlnmYant1sHa5V55DgpNjlY6skGtqf0k+h4d5m8WxhEFypkdqXp1Rp4OobEbHqIeZgo1jfUdFqHiiiU3JoauFkXuJgI6KdNK/bUGkv36gzIXXmEvUlphwg7W/Y4Ilo4RXev+pkS0wQblEeHVgxXJwdoh5vMNseCxxUdB6TXxupIqEtVomXM2mcExTmKFbcYG7nHGVfUTCYF1nkl2Jk18jklEUvK5qdIdCvWuZj5sBsI2lWqpEY4mQlzlBiLt4TC2ef51leAxMUYTAqUS/dG1Vmmert2mLkFh1SoxmaqxAX6AooEGSqByGPJWexGWogoNob5kLhTcbsqBLy98QjL1T5i5jCpiGQ4pijbq8AXZHt91rgCh5w1Q9H2LPPBmSZidBm9FTdjdcPG2EZZfxAg5aw0ZDZHh5s1aQD1ltd0yZ+cfU0nzproWruaKbpFSLyAlLxqeuZ1CnrtZnh01wXPd5j2KkMVqXeYOCtnJLoDmEk80qVrc8Z8aZvJzBsj16lGqeZocJTIWYhv9nt2O3fqo9V368vHXRQIxt06zFjlqnd8DEZo2BgLRnT2xqoWiNlGlOeIWBq5RjrLR4dnxlLRBiGIY8UWw5epxDwQln27owlJVEVTYiJ0K4gZOPl2tMNmmMdmlTbGKMfrajmLCTqNkVbm95PHt/OP9mm5ayb3pwiHOILFxryWJfgLZEaJXMTdSrRoVxk5d/kGNwKI2kd3WPM5xXS2GWnp/1qpY9gGqck0JdTrW1ul7KP2aBYcNbc5aYn6mbbm93uD8yY3WRf2ohnTCNRHZ6Y2+BlpZetjmQMVyrzNZKw6JcH0B9mWRYj5RN2p8eoGfeQYEniIK2FL9v3YRqxTWmjkzCWGxJTmCXXr/dVpE7d0XMvVRwmaJPpTypi6hGlH+NAWRxWkzfebpN12yS0JeWnVNwdl2RDIiPaXZee7uUca5sR59SqXCDfdV+sX4zsN5kaneU64+xKEq0eLNvLrqkVpOrgmCbdGVubnB6eGmBlXbRdYx3LQxsr69iL3aHYZxXg0pFKYOBzGyHi56PVomaP2gBRJxrSJ2RYXSKtUWIh3Jzi6uUicyYe6WIyUyVcmySol+IZYygiWiBf6TTlp9bV6uIuVprpqhWZGS7N1FJWSHCiplsiHFAceSGhqivZpCJZ710uFlygF2jT4Jvf4x1eGaWaGqPwHOHdKEccpdpvV48cowBhqJdXaqPbTappYWzx5XJV36eO1JUlIt1rJuKsI1bYG6WapppW4l0cF5Zf7/Jq5cyVpWUZXGBREQPuUODXEYgZJ57jnZcq7xFu6heTq1kWZerpl+ykYeDwH53WqJ+h4+hc5g72425bMmQa4qWVDSeaWezrYK+kW9/ZYFrgj9ljquMY3pWwVhahmaTb4xUk6COfXxocFLQZJvBR1+Z2kiYjZEcpWq7VLBeeFJpOF7LS8iWZmA0j3yKiYCiiKlhrp9ZjZNxhp3TekqCWVxMvFt6WJKIqP+qgiBqpVo2nqw1m2yRr4/jmEwBeVxdr6GQfoZpcHF1gXJ1la1GjHhji22SMo9CkaaagWFxXHSSQlVLj1yJlnaAX043m5Kic7Rse4KXcpWJWlubY1Z+VZqRGW6Di0hjbVtxW3GOcJ17iqGIPVNnn3udVJK2pn2XppltjjOJsHdaOJSjilmHjXW7ZIluhHp9m35oq0yScWVgaW9gynmSCWqsYWtpXX53UqCCRXY4tpKtc510hp5H/26KWVire6BnklQ9hSGKhsN8nJ1ftXtDd2GUaFaUpHagjcpeSI1Pdc1uaU2yYpp0Wp1kvphwcKd3em9varc3tP+EnFBlf3pRrYCAoaybnKVfgHmUjJ6XRqCiSMuEd2qaOq2+j0m3iT+x17Rfbqhy0aJ+lmg4akOy0UpUglRYfrHnrqa60HRvg2m1NOSHaXM6goasWHhnR1q2nrFBek6fXoBtpsCng2uarllqVbl2qaxmeSpMhDGrQcKMibCOlmBGWLomAXKdWmOFoHWerQY/kXplklR0m91FgkebHWuRhYJ6f5OcrHJpck2KyoV1nFGQanOBpmNtmq18hHWmh320S79dS3xmgHBcK6yfrGZQammgkLp2h4pJhHu0g61of6Z0r2d2hJGZbKQBUns1LI1mcK1xcGhenHSbQ29obJOAZ5h9iJdUn1pheX+JeTOSYXZ6YJq0YZiZVF6BnV6UNWC+f3LZeSaVPpmcoWZtJ2uklVlgPG2se4NpY29tn16ZTol5hHlae2mBZ3mHM5+dj1Sba6Z1nYFwdtgBqntpa348b491pcSdeHeZqWamhm9tfao4cYxqg26Uj8K+oaN1pXeJj3V4w3Sig2RqpqKCg6pQcpCnoqRUZF92iVx4YXu6M6J7a6p1KHR6iGdyXHmtnn54p3RrIpB6ayYZv4rge3PGf6hTUFhlloaug1uBn5+Meo1XQZ2Zo6hoT3Zrk0RDjM2WR4GQlcOTO5JgkJaELJGAlDiV3IW0rFFVeD+fjIpkYUQ+iKuSZ1dIqy2Anj7IRGymR3+qAW6Ak6elerul5310fn/wpq6pdpd+a0BzXH6KmLtvqm6IlmGwV4NVl3FuvbSglmNkR41ee3F0oKP/mohpnaVVeCxPkVtTameGlW51gHCESLB7i+WYo1iCeIGcZmWYELM5uqZuS2OBOWSHapiItWBhiIqKglyygIx1g5iMTKqSbcRBw2u7e21UyK7SdJGKSHZslKChTLBhpIiGV21zU6FqeG+CrHCMQziIwcCDk35QqWJGhnZZcmaNjnrBrY1KbtaLkKkwqs+0UX4BgXvwrHJoaUgQPoLtqR+akp08oWya0ZlcaluL6OB/UXYNY32rUHKhodJk+RhYaldhIUdhYsXMcXmMkGKAYGmRm0Wrm7meLJRtnJ1YovWnXF6giIqei3uPOmWOpVqSkz+0dJKumKHGk2l0R19ajMxtl/9hc5Cx0naPbqB6N2WHjJBJonBzS4x9k5dojpKZZlmJkcOKoGWKjHSEcouXr2SVqGltlXemVHy9r4zoO5poi66TMyeyi5iGqE6EsDtdhl6rZW5siZtH2pHZiYOidjOHxMapSnxomlZwFYpkpJo3dl2rr1eBp6qVZWtqjJuLZW+5M0tXq5a1rbaAOW+cq7VJuKHJXiC+bzmnXYKNbsWEJr5pY1xMbp1nfgG0pJ6/c8nQnJ/jQGlsZ2luxqZvjoxvj4SgSHSXjL6JeIeaip5aY1m9hFWgqK0vfC/LWJk+5HpxKJhNWoFqlkeLmaZFdnOUKsBifDBTU7AgSL7j1Hejl5ZaxFlqR7c3RS3kiTaLJr7grKoQ/7xrfUlSd25wWBdhSY08okHnonZPfRg4rFp+o6i5nsF2Wlq6VHJCM32Vi7vBzcpwn7GvS7g0UXmXqqR0WZZsw1ptiRRzpDBXkLoTkfJwVHmVVCtbhtc0ZUJaXrxlh1mYUCFvbyRzEZBffYB5eoZxs1J92YWrq19Kp13TZudqnyBhcoGvfH+MkJh/PXumUkXpsjxRHz87cUuismxNW+Oa3EWP/1G+UBitpDxbrrq8pn5Jj5DPVqFFYV9w7TlsjzJkSkeA0sV6wpuUjx9GiISJdl9+cpzZjobJK4lwdHmNnKSMOWNmvFAV10aQWaVDd9IZhIlUc2XOfZ9t8NBIc/9waomElnKsZ01vjltiM4UYY+2ndZ5bW2s3oYOedoF3jcuXhpvXksOjeG14fTaFZIRoanV2o4lsuIyHUnCFnUqOX4h+YphLwkN/UHRHW0aocFatpzhPl5LZvqWZuC5tgY2Wt055nGV/3FVrgYmqmaABTsp2mZliRZKIpm9RcrmVX4+ApJldh4uHqNOPm4+wYpqKr5kyjWyFT2Z7Yy1dYnyKkbt8eM+CbGuTnXCNk5a3cn6JmptOOj9vkI1hwVqxzpiIr4ixpbPXqH2AhWs/UT2jW5uleGGljpBnzH95Xq12u4LUwGmpbIHcyJ+peMOIgCGiq4CgaaN0l3tBnYZYi7WdYDmNZMGTd8FIXFlki35jQqH/d15xmWVrb5C1c65rYYdJvoBvqmVjiYB2hXWdelKAZqp47EGrWn+YdmuZw32DjmVJXWt/Hos7XWyuLza+gKd+UnSfYKyBnJLAWnpBhHB6aqVHV758tZVHmKV9m0rCYH9yhReCV1mjn7VqrS5Dm68BlHGygPaImnQgSTUTpO97VH5bZpyFHXaAUsRGTU4x04YtUMeHjXVaj2BpN32CZ5k5Ya90F2RFaFBhnoXTcQSA6OSTxLJBiz1djqI7PbNSkWAwoneji2apg35SeZ+MSZO3sI59sCi8ZXdhkodK2ap6sZdzu3+gDnmSjFKMboeFbgGowVuaaJ1zaTMsjIC143W0k4Q8orpdd1Gsn5l42GS/hYawb1pfs60cmHiEwZ6ImOJ0jUuGiJJ4GHiB5cOejXR4X5N99LCExLyWrY4rooKZZFFrUVR9eq1gnz1ZTJ9qzovTs2asla13WnW2WMB4g4d+sYd/l4Z5gaVdQ3vEn5SKZI/gW499go6WAR1OinCoOWyqik+4gHF+Vl0Lxrelo2k3SWh5ysF/rRN8lnphXz6Hual1RatSiGxyglqqWnmKg6CLj2t+rsoakj+IAQVpm1BNOp6PY8phlmONZHuYVZxFn8ZaW6WxhYK3aHFCX4dOd2Chp1+WHVlfeFVQi0Bqf3PelMBAd42/ikhgXXWqx5WmYoOSw6Kcx1Fma3hhSKyAwXWRf3DGc6Faa1DhZUlOo8vAUpKLeao1flFxSoqxbn2XRZPCj5xLyWZyqGJjl6xKkzeTZI3djUy6xZyQoMITtVW7xrCFjZWqzpSjoGWNmIiA5ri/xNpVBNixgWHGUoSWjc2qsi6EfXeNbHCFR2fdfk+moG//1qTHHXItn14edWq6cWeIRnGE4LU7muO+e6qeNJShd4Xob0Npli9Rhp31pFOje1SLbIppGmCXkWMIYoy3W4dpbEWKV6WgvVBxo6ybnExlr2N2yVedUpdxb3prboF+e11Jn2d0kmiXAarOXqyXbupiraLJmraGZbaTvKBXamhFT1BGT28+glxhtW2HMVJinmqkkbLEdzddbYddpZ+3vaGaTcBji2Cwfl5EetCJeo+WW4ZmhGRpSkheqYldlC5tkbSKRKl3qJOckZJHlVMto3RaVlaCv4LGXHy/uZaEgZfKkWG0YY+LlzSAl2KfJHibPZ2Ud2KAiBxjbmBVjetnhD5FgUB4YkJkAZFZFMyViBB1cIaGO6C0OaKRdcjRYFeXwKJ9xWQGa3yIf3R/xIGI5kbWp6KBSk/HUzuCB3x8yci3ki6VS3WNN3kfLpmrWMOJ08krPZ9YOBl0qSx6zKl5f2eOfv9hdJClY0OiRr97sYmXjHxhYK6zQViicdRFFyirxmiNKgl1snBFoDw+cpY6XoiSUbul8GJIUHOIfV5jdoV7tEyhW2MEVJ9XWOuBt3HIloulZLCNqLJga1NogZSDhVmVYXjJudR6W1yHpqBZlkicbnh8iHOXnlRuZbVPaJBuq5WDaU53uVphZ66nYkqLnpV+bGj/jp6JgYyHdNJpl0tOjM9ffmCeZ7J9T2qFnYIyXcKEhK1RZlEadJ+UsKKEp2t5V2ebaI+OuGfFU9dMnrXBjrB3YVNKPeZ7PK4gj7nRe6+XW2mEZ457dZaYWb+Gr8NHmo9ELJqjaJeoooBVi4mTdv9rd1yilWhmgbtor5g4m4KdflbhRI5QXHOEaWSJecI8wGlnUmd7j4amaId3ZldDWIxpo1uCJId7oLpx22F1xkCShZmHj92FSaCjicmht7e6GMdubFN6n4yCfomIaoPqAYEttWdDCK6+Y0a/dJK3nUqpvGaLa3KLn5muSFJyz3JgoLlFoI58RT+bboxvc5S9m0OQer3jgFivOpBFrZJ6fXF2qJBhZ3iOqTO2iXbDIncKenR/EqU3h5AyxIdtVXS2g9OMbWlxjlNKeMNWxoZ/a6aMk9e4NIGagnG+D5j2i8yWwjela4oBgbtftNODtKqQ/cOkXbyQpb3do1OmfHKZrbXMUiSLMIpHYHt8VONoQVKQKmm6p0CljTAwx3bsnVFiVZeplUKClZd3wb2SdbVupdKElXAlpjl2No2GgX1vDs/yxMtaaaLL6IJIoJ+zm8KtjmSNjZl1N4CSn3IUtKOMlphoOZ5RH1S1zHVpkqigspbBi60tJGChR7N9nZlWoK9l3DsvIURxnQGBcG5SZKtxk6Wmfb6pkW6dKEShjJW0vXGla5J1xGB5tXVgcKuQWEimi4SKRXeWDYypgqKEXK5kFo6WW9doai6nTMN98t5RfqEbnKdTtoCBxmRiuS2zvZHJbo9qiVGwSYGOXoG5wnHNmquRjjqNkFc4sZh0dkueQHe5sZSBaYJgPEAePYdQ/2WUeVGjt46vZI5sFauuG2e60Y/TkGIhVyDEf4aWtsihVqxqcuDCtLwXaHnUp2ajf3Zzbslkll1g5L9KdpZotFKuyszvqaZgb8NtOW2SmabKpqyIvqOMXDVy4YbeLWR0cZF7fayse2x3fmauwLuWSHxOrUyGcRWeaaQ4HZRnZ4N9tn+paX2qtzZXkHRdhbahoKmF7P9cdB9MbaRlR4RAKSmbWlRpaPJ4VGKTgc/hr21bYm1ueorTg4NgvUhThae5TMbImaq4dm/qVKN5fXdVn6drl4Gfj2QuYFW4q8WvNbxapcpDcoOriUGJgbWs1nuMr5JKQlmDfVBRmz9Udm1ToWSan6N+hcO+zIKPWX+oWFi/k+Ozi7yfrF1bjYdPRH6OkErJdX6zKVvFZ42AYnO/mIR5Z8GzZaCDjZ3kJ2SThbgBjZ7Fus47uDZtq5aoaJOFt6yEO4OLj1GdZX6blENVa564g5V1JEWHmW2UqUg2/4BliXVwZnhhJ0+BXZ6Yc6GZgctzjU+of++RKTNOQHrQNpqpx622qVJuTnqroWRVd5tjg2M0c5SkZs5+Z5iru5c+ZlKsjsl+fXZ8dZGPhsrZz3Vpo3Kxc4ePsm2acoFXzl7h05eTnFqBZ4BraJyKuE+XlKe1nXGnUr8ljU+8UbCyT2PVX2FxskNZio4HV5VQSXx9UYP/W1yzcWyLdmMIoLCN0KLEez5rYVB+gruwKGpLTnVshJZqxcltYl6YytmaxVdqeLWk7mFZoJtJWoJerE6ziqXA5OB5Z3K1z1uQaV6Ts6K0gWjLfNBQhFV2dm+fc2ZFpIOqU3JtEoOCZJCXaGQ3jnypff+ccHVNkUN1WUa0trqKZryZlpV6TqI/aHCmsG7VmXRoq1hjzH1auGXeV2yzZnpoj3KLg0Ndmmi7kp53oI0/WpezZHp/aJ55WFdygtY5g2t8fWkJu86JopEdhGSWt29/2mxWO5W8bhBg/5RPpZyYmXdjtavMnmQsXV6+aYMYT4uWY8I+gJKinj6wfXHWa3zZj117sUNVkXCabo5FCyZF33FYhmufnnQnSltumlXDaKwYfLF/jX9PUZmSPW6jhq1tkXSgW7WaS6l2ipmSZ4LHpGamcBFpdGwcq3h2O0WToKCYemJwFsF9SkmbTaaHgky31Z7YmEd5H6V2ZYZSdEdajESUhHiylKK6Razdq6KfSGmzUJJ5cZfFk2dikt4yhyCYjGdrbsVwRYCNoIHWdqcBzFx3yF64llNPe393MJx4npF7hcl62V95nX6SfL+ZFs97fbStgneNc3dvlZSo38t8pmKR5MZNWyZckqW4KmKGnedqqm5Qr7SOWP+MIrFHSLiVHcntLjqo8NMzWDx/6dS8dsZwqYE/tUtsR8VJbaZMh6KntnJvImMoO6gsJGGHwlbuXFZfcXbHnY69V4vUl+LGpoR+Q4UHiTBpF4vPbYp1x45a8I+X0qjSej9YjuVtiVtio36xg0DMq555u5GUOHP0U6iG4VuIrrKSPewlhLaiNZmPx7xmmcqNXsKLbXlmlKRpcmZgYHSeaIcWq5Gy/8q7nMHRhrVwkn9fRDt4r0bsA7iDf4+BPZVosLTEhKTPk6KcYWRvkndEZ1dAr5xSVD/Qm6Z3fiObjKWLjF5bt3KPS6BGhnd7QoBykbdyi8/FcZR0qI2PNKeHoR+ptxOGg7NSf8WPV3pCQv+lwsp/i2+SKEF+ocmjcatqUTCwp7A1gYiAVt9blJSfKUFWKVmmlMCnxotmdHN/sVKimorJfXdJnDinpV53GD7OhH2Cuq9JJJ+Ynm1yhbjgdmuEk2COsZ6jlU2ChZd9ZZRvhzybcEaZdnuyRP+BfWZybI6Wr2aRXXKfkGeQka+ew3SdkodgdemrbI5sZHGQSq2akK1rnKhNVmKBfqdocnmRR5FSVWyNoYagc3eLr3lQIIOEm2SRdbmBlVm1WINcbHyglVumnXV0oWqmP4uR922AeXAjl4Z/nqy3dI1qYlbDgp1bgVJ7okx+Z8hYh2ghVqpupaChf1WRs6+ckHOIWYirrFjNe3xbjbqIclWPimqASnpKjHibrZeTkoOWt5gxW1peSVCUqmqhRP+RaoTHi4qOi4WfT5eemIWwgoJ8nhV2i2ZPxVxVsD1RgF2nezOMJoRsiAGfwoHhxNM+cl2SDpqRyjCpjoSsqYHPftaGW4OIVUq6tULJZH53gjWlX111D4ZPi1K/k3SudGVpha1SaaZEV1GRXWa/X6XXQnycQC+Ci5QoPovDKEOk9YpFxcV+t05ua3mBUZuZyCvHtnB2g22ffxnkg2HOJ5Cvn7w26eNxnzyRfWq4aYZ7jExCSJWObV5+WKK7TYiEr4R4coteBZ9bWpGFdX4xW4SwY71bGFg0jjRwq9s2wHw7gE5dKqAU+bVFYLhEdIFTH3iUMmqVpz4zfbQxe28WOnZlPXZoWXuCNovSq1Eg94WXY7x+bYQqWl6wT+X/QYRUlMSsSVhPQ4WffIUBcKiHcWOafHexk322TIpWfKdEf2WJsUWCiHtekYZOg45yaGyTd4Ryh7Rwfo1UUY1XeplTvFlrnUSTr2GXlm+xfwykdGypnKyfp3pjW1psRFp4c2CUvUdKXKa2lKtblqCImkRtX8eBi7OxgX95apVz239vaaZShVxkMcdX9JajapLD0nCkeF6hrNmHlaCAgZ9+j8GJuHBTkpCIpzuZZUp88G+I8pMwfm9/TmxpeUZcMktgr2WD/2KzlpSMVa5VtpR4V1GevfIkFDgykGFfQtyK3z55kbKJUYyKartiTSZNYIj2gcU3qqdne1TguYHHxsK9QGqQcFt3lXJsbmackYRxio+Cf5jCa21/bnNuXI1mZYKcZIla0ZJwp6WtaUKVrY+yNk12XMd7mVKMbTtloFGOf3GEZHetWXqgT2yCR2SWeX+DjViDpki1/5KHyoBpuJqHZIt9bK6fUoZzm3djiJV7laKYZ3vYiq59rrhxX1idf3RlnKt8jpXEk2MxsF9+kZSBWUV8NpWQRKvBe1pSq0aohaBN4xzCerqFg1GYuKSCWEpG23nK7iSNhoHOVptTgsh0WXCQlJ+VisO2dYsjc6J3ikZOJkGva3qAttyVXpZFk284n6BEknphpRtKrr18gFqiPSZfoyCMxamTAVNhXrWQkF/NrIludns1s6CcKaOzX2xamjkT/5BSdz5eg4uChJhsnnOaY4tui6OYTo15QLiHQb57i1Wcj8TOT6N5f4N+hndIaxeHkZesOqicxFrFlpGjN4esbo5Fjnd0k1Gb1EdIqShVr2ji+oVyWpt8jo+BjE5lqVF+Z653ZFxHhYc+PjqQXuK4gvRcsAkwoG/PWbJ9Wvt/tfxQobiIaF6iRaNKnoZjcBbmkJBySICmiVRTPqz//ZK6h7tfaXB0qqSohurclquXOnFi4ih3rlJUZI42X1KxQJ+CJp1oM7+9x5GwzFNgrcO3oDyipHBTTNVBaQ6ek5o00E5jakKeTpN3jrVomniWR6lvUHiMc3p+hEp1dEOJcqJRlEmkOV14Wq94rUe/dnBg2zgxiXStZDJ3cocBnTxkUJ9QvXxqMnlidTiaXFCmioNug3dOulChSeetpoCklI+RVnaXiIjEpK5bgYqkTHWjXHlW6HGzj2WYpHaTgXBqm8yUNGsdrqNK0XliZ7hMh2yrVJyprDYniSdqOmZsXWNosgFWmKDbVTV/fKeY2bhHoN5FdWR6dXlmG1qSga9gnmOyfI2oP6ZDHq/UPZSQddA+n4anZZCKmVh4joMkT26XV6iecJ86m2xvcpE1dVA7aGW4QmR6pH6LeH5sZqa/tZzSRz9seGSUiYjGooFrfaOCrYBDdsVkkqe0lGqQe3+zclOBkniizrHGgINtSIyfPZWsW7a+WKOWmoOxtahcqZC+YnZBooFdnH5lqHeLiW1wMWdbeX1YQJCQcohprVmwiIJ5lWWpx6VxkbWDpFmKn5FnnoNCUv9vlZJZgKanqHi0fXC6cHVIn1CRfHSLa5mAbG6+cZJ9g1ZUabBkUMTHns1noMJOyqU5rZfjc658dWJOeyr/xEtOV6uAUILBfWvkOF10f3WLAb93urLLSb90lqyNgXqOaYtgsYqEVlhtd7V0fc3G0+FDj5RvdXCtpSS2n4yNoVX0Voafod8xb87qdjk/gUfDJ5tebISAHHmZg7CZnGxLLKFubLq9rZL4c15DYSqCpmdydtVKh4ORO39pfaZrYkCNilFSYpOOJT5dcDOQgFaGmpGSvGnWa7vEmFGLXUWCSDKMkoN1wFOLzXLCgH2Rbn1beEkut424/2mlrsOQUJWcZYhnlCxooJ1pX8tmjJWkZo1geKTFY617ljIdoGGogW+bSVeL2H2vFLPCZHCBs1Vmcx+hSkhpno+CbL+JDY+sc+9B3rtUl41vW36rgGPS7EYmerHQhHxvsYGUi9uYZLeaisalun1sWF1nh2a5e5QxV7VmdeWgaYjN6MMvfjZlY65ml3VclF5tpW5MxqF3/1efh7RPg6FTvXiVVpOkJKdH2qqDeW9v1XKNdTOGLm6ekC8cb4mdXUxBaZxxtHWsjmmOSIZ+eHycfJOPt7DPkjRwPLZpIHRnfT5kZQGBvE1Li4csmBWDMpRFckPDkIyTiV5ML5V2llwRdG2edqtioKh0T08LVsZAOXeQaZ6+oTs/zFdnoMjc24lzEJtTx0HVd1ggfHFgia5NrIiNT7Nsn5TlMpVyboi/ebxVlJJuba5fVH8/e4eMWJ9tkVdP/2uPmpCxIWC8L5hgRmFzgIN8r+ekeLJvF9otcbjXa19bgJhwmEi6gKqlxuuITnewW2t4b2mSTpXTZGx3aVE9pqu9en9VG23dl4BddGrZll08G11bd9uUX2OLtFN5U4Q2cU6Qf45JP2pqRCY/bXZ6wEVSvJVCqm05eE43yaYUSHGue6qbRGZvnHKTfGYvf2eSfYBkm1SjwGqAZn6AedOWcbrVgamGKnKDT3uq/4ESYbugcoatMJO8ZlJb83glm184er5ryl9JVTdZHrJpumlfWYqGrGFPQDCrhHlIzn5kgYhuk3io26fPg3ddn+G44Xpjs5R7iqMU2Y6kbohsdt3bttl0ZGCUqFV8fEldkpdQ3o1+WIOd11ZvloFp66A8WG6vlU2Hk41b8bIBdTF7gLhHi7zjrXiUUp64b0SASr97k6eBPn5UN5+1skawUmV8laewqVZudlZJcIAyqoC5eJSnakeRSpfGAZtwkGaKpbxqg7ZSa2h7cJ6lm2BY1Ih2eqzbgjtnRaxsqn6Xh3lUFpirjliGiWNmeDZvZmVVcLV3XKuKgYl8z5k/aKhuvIWMsNe1dit4ZnNWTijAoZJbVYhWe6mhJ2a40VSjY1ZYer9IYMNifyGJq7WSf2x6YXl3hnqX1ZSMdbsruG5EeUJXlpogUJq2TrhqYpZCQIBbZWlVjqTYU43Fklsjj2iWgHdVabefiFU9IoYwtbEao4//wTyVdqNAKpShdWW7kk6GX46akkaSYMiPanxcL7lwjIlCdBl5p6d/vGRQaIO6YkyeZz5EXXyIdrSwSLB7fZyIwoOaemtzXISUdGtUYJCWVaLBj7eKVry0hZEpFT6EcFS2iPrPlnTWnWF9iSuQxoWXoqXEwwFxKJ99W8mqTGM7HpYtlVpgcGFzpb7lW1l5Xnlon5aNiYdFyGnKZOJnVE+viJNLbaRwRcycNdoOOr9ei6EraaC3pWl0goJfa4iaVX04q8WBTpQ3bmp/RKFDmoyNjz6gQoaMfKZ4rzyUgT5XcaB4FldeeytSJUs7xF8BuJaJyqu4WI7of2h3paKUz1pIaF5uZtFQkHuSbmpiyIFITvR1VgS5hi83bcmRhjzLwlHChV89pm6ZgWleDjTCo5tNfp7TttGWloWNSslvgXd8sLmo8HuUVEiNZh/NOxsIa1MqcqpWC7yQdqPBhGaYSHm6eWKDSYS5oHlvTo0/eKponoaaPphspZC7KYZvtWWhtp1anFG3hJiViZcuuFBZzKXAZpejl6B1JV5raiesd4Qyj5NhdW1Q/8qNOZzAZtQobIdpe2rLiE5Uy1LaTvKEMUyL0WFkkJWmvZeMizNjpaF5SXe8b658fcSPrn6Um4fHWXKhe6StXn1IKXRxpZuMXElqv1FwOqCNiaByczZnhjp2rm90Tmg5kSF2brVhWEkZ21sqX8J7ea3Ch4T/m6hQUH2gc42wpKqcOVy5hZuFemWstZCTTXmGa565iGSoXn9YPXhxEmxxVNGUieXk7VxtcX6A5IFZU5OVaKR7nXSEMLoqQpV5n8J58me5FprTyYWEw3KhkZZOhXFVYJxXU2dWxL4siOZ1j2a6RX1GNpoSXUWBk12PWKKnkmmoC52HfKOdXUBUmKhod7eQractuzmcLwG/kJtzkHjUr5dUZXJDgJJ0K/B8UHOpuM6LpnBYulN1WWyW1atcKb3WU447G1TnobaOYX6V0EKpe1ePva9ynnaKjTywNUjvm8jG8ZCrmZRlqHSw7I/UAYfBdmO3y0Nrnr7132lrz4vwfXmSzq3GtkJt2mdtinmMxMl6rbtJwIdfig6vg8BGUg+Dm6VXalxnNFBAYmCOsG+Cg3w/wWq1YXdjKJg1WFOtbnuKZpB6hjrekJJ/YHBgWKV3h+6Ac+aEkZaZl2qjb2O3Yk5cw3FuOsCdhm/KWIJboLqrPJriK5ePbFi1Yph7im45QeRTpkxiQ0malUyGn0aEde2u//SSFZCZum1wf3yH1MZkXqY2VJhMbmFVUZeOvoSLdmyNj5Jreqa9Z55HmGoyWW2Og37FaXLZenh/inSHHJy7b5tcfo15dX1xa4aTtly+aqpetVyJSLhelX1inm2gjKZ9O7awWqFUPpxWMr+VLs97Wf+Sf5Q1U1ijZal4eriQkqF3THN9yJCoW6JSZGLPT5mIIJ1Xho8yTadnH1CadtRUgWOiOYfhwIu8dTjDf8d+3GpCGCpAMcSyqtaKYJustbPORDBeo3SpP1BxOS+CqEyGg6R9bYHkYoItcX26IxwvP0x8d11ez3ig6mN3VpOxPv/cMnKdKbxjNISPak2db1ZnuTUse/Zre3nJkUOnTmyfppyK/VWgZH65eq2YVv+1fX1UdodRp36qSZVHamJmX7CjlpNvYT6fpYw3flSJ0i6FiLm/ezyWuLRZpaR6MaSGtHm0uFdQncVxx4eCdeabfztwZ490U2w/rDNblbWmelGpfidsvYlXPJfNY5G5V4qNkJChr5CuVtkrtsJVL5OKc7uNk+Cqw5aA]==],
    b = [==[pWjEr7hqoVn/z0h0mgrDtQ7RbdnboHiEk5yTr8m1lkuttXkui0m8m5z1rpmmqhoDm5wRo9gV4OjzmLy2hpnslEiWmew7iMz+nqv6qkkIi5iKqhmB5AssqR1FfagXmT3tdHfFtouKpblKr7bmqZfp//iwpGrAgnjxoahGpahuyoglkTpUqnjRunramoqgtSjIickClz4KhtvjfOnwj1dlnDqBoskxbal2qPwckfyYk5nh0RxZoQqtmH62ovlUr67oejb4cRd8fljgfdkKcRgdcOd1cidlfxcVcrcydPbRhudjbSfFd8eVhBaZfOgHcrcJgUd1dTkbXseZglYghmbXcJd+nNcJdxaSaQeqdCfvhKd6cqfhazcKbcY2kMiBaPZkdXhZbocEbobkYpgDd3b/WefZcucucsdBdYdEd1dramaGgUeNdWYzd5fLdUiPfnhagYd+c2gwiLdoiVhJZxd6f2gZeRa/gAhDadcad2cGcXdJcdeDeHb8d+ath2dpfSh0eackecfpfOhGeGfIc7fik/i4h3h/gGfif1eXkAcpcUd7hhfifseddvfFbhhvcZipcUe3euezglghevf4fjj7dEeIfgeGi4ewereBjBdlf/jukPhxf9gZiTf+ftj9g4c/iXgEfSgTd4fHcJfJhojQjEiLiAephNfkjLbkhbdfcneOibiAj+hlhejUide0iZeahiepf+p+idfef3bDhDjva4becvflhzgBfRhmfVgZdQhwdrkzcBddkodjduh8ctj3Z90nrDjiRq3qYbhpUfABkndJYdXOOaWaf+OyfmQga/N+VdVEjvbjMZUbP2Y3U2MDTMLfbBmepaktbKo+j04Sa5bPIEY/kbTleznsPBhbf7i6bzlxYkfJ2kKWbM]==] },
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
