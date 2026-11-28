-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the brainrot persona (llm/personas/brainrot.lua).
platform.apiLevel = "2.0"
do
-- Helpers for Nova's joke personalities (llm/personas/*.lua).
-- A persona's voice() rewrites Nova's lowercase notes in its own style. The same function makes the
-- persona's training data on the PC (make_persona_data.lua) and restyles Nova's fixed replies on the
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
  { name = "Small", h = 128, epochs = 252, short = true, sizes = {24192,49152,384,8064,63}, acc = {98.7,99.0,100.0,100.0,100.0,100.0,99.2,99.3},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,76,87,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000854539452,0.000292842917},
    ss = {0.02174733,0.02714437,0.01371795,0.02417993,0.01936203,0.01181913,
     0.02121005,0.02350944,0.02105848,0.02635024,0.02077476,0.01697956,
     0.01786798,0.01487835,0.01333673,0.02387818,0.02939814,0.02317592,
     0.02321719,0.01905347,0.01585273,0.01899527,0.01776463,0.01427405,
     0.01926669,0.02419612,0.01948972,0.02263078,0.02003914,0.01851633,
     0.01893979,0.02144267,0.01587598,0.02641601,0.02170193,0.01412995,
     0.02770402,0.02208025,0.02225475,0.02652431,0.02603178,0.01804494,
     0.02275676,0.01955027,0.01575983,0.01960493,0.02112439,0.01043179,
     0.02143854,0.0241594,0.01678638,0.02021854,0.0219703,0.01447182,
     0.02903001,0.02663662,0.01692639,0.02109177,0.02470206,0.016152,
     0.01768698,0.02271388,0.01819488,0.02203136,0.01982195,0.01684956,
     0.02261752,0.02557196,0.01706212,0.02349546,0.02637613,0.01412711,
     0.01787499,0.01995937,0.01938634,0.02205315,0.02230068,0.01756264,
     0.02185454,0.01232338,0.01293189,0.02552403,0.0201003,0.01638944,
     0.02334712,0.02587113,0.01763777,0.01876907,0.01647282,0.01820162,
     0.007404423,0.006761731,0.00693473,0.0131679,0.01064864,0.01037071,
     0.014443,0.01411369,0.01709766,0.01482044,0.01378543,0.01455737,
     0.02191589,0.01757487,0.02108939,0.02028006,0.02267085,0.0165946,
     0.02119521,0.02028723,0.01557743,0.01793372,0.02362847,0.01679975,
     0.02326629,0.01693788,0.01442324,0.02512383,0.02496125,0.01441258,
     0.02004071,0.02123552,0.01414012,0.02764458,0.02362701,0.01662368,
     0.01724364,0.02588757,0.01630431,0.02370951,0.01784483,0.01507066,
     0.02379733,0.01968593,0.01958623,0.02674651,0.02949822,0.01742078,
     0.02354167,0.02974684,0.02178413,0.02477228,0.02036516,0.0151247,
     0.02030746,0.01696677,0.01477817,0.02401782,0.02625286,0.01688368,
     0.01706359,0.02233952,0.01177264,0.02962869,0.02067,0.01621355,
     0.02264343,0.02526003,0.01581663,0.02103153,0.01967559,0.01549435,
     0.01990577,0.02117442,0.01887479,0.01808212,0.02342968,0.01263413,
     0.02356311,0.02346846,0.0187793,0.02608432,0.02378745,0.01660497,
     0.02720625,0.02354889,0.01866322,0.02222226,0.02781644,0.01530079,
     0.020015,0.02011289,0.0188326,0.02763747,0.0225388,0.01757915,
     0.02183252,0.01854416,0.01957091,0.01008777,0.009537122,0.00749961,
     0.008897268,0.009115533,0.009484455,0.009102469,0.008878454,0.007720695,
     0.006641158,0.01028013,0.007436421,0.01076715,0.01140537,0.00748345,
     0.009585081,0.008954722,0.009344801,0.008913854,0.008080066,0.009569603,
     0.006331313,0.006453918,0.009287383,0.01190217,0.008863741,0.007220037,
     0.008125407,0.008980291,0.009078343,0.00640772,0.01120739,0.008864155,
     0.007806448,0.008672159,0.0122918,0.008558871,0.007951147,0.006169835,
     0.008387417,0.009901794,0.01008768,0.009594072,0.008532972,0.005482882,
     0.01024323,0.008044602,0.004405916,0.01081768,0.007986056,0.006571542,
     0.01006303,0.008661297,0.008223236,0.008637933,0.01044224,0.006795838,
     0.008716477,0.008566262,0.007304965,0.006853001,0.009256141,0.0113368,
     0.00560257,0.008697342,0.006938324,0.008077469,0.007368163,0.007405476,
     0.01026571,0.007891924,0.01314857,0.008253798,0.008809231,0.006213623,
     0.009701618,0.007787944,0.007599724,0.0083038,0.01062008,0.01021357,
     0.008434131,0.01034499,0.007692969,0.007468073,0.007844452,0.008913226,
     0.008090908,0.009149868,0.01198046,0.006705959,0.009535538,0.01070119,
     0.01212641,0.008537229,0.00984306,0.009505677,0.006124559,0.009100198,
     0.007140921,0.01225455,0.006815871,0.010358,0.007038384,0.01304343,
     0.01197194,0.00765493,0.008391765,0.01092903,0.007754501,0.009794214,
     0.01011947,0.007984797,0.007228582,0.009708306,0.007297832,0.009400666,
     0.00958956,0.005216131,0.008726892,0.01280184,0.009016858,0.01010079,
     0.005733193,0.01044408,0.01215737,0.009651441,0.007236566,0.005734315,
     0.007589971,0.006944037,0.005420882,0.005501573,0.005325991,0.00627527,
     0.006880647,0.005969221,0.006255327,0.006051499,0.004634441,0.005993681,
     0.005981979,0.006972021,0.004095473,0.005079473,0.005865011,0.006382739,
     0.005056762,0.006012417,0.005145761,0.005116194,0.004748451,0.005129279,
     0.005349457,0.004190337,0.005639184,0.0054117,0.005486716,0.005432594,
     0.005157223,0.00563564,0.003951534,0.005101987,0.004955574,0.005783366,
     0.003299069,0.005533221,0.005830773,0.004451053,0.006020904,0.006117237,
     0.006852428,0.00770197,0.005405302,0.009296934,0.006605397,0.005162731,
     0.005227185,0.005938724,0.006017152,0.004973872,0.006893491,0.004937899,
     0.004727042,0.007199687,0.005356003,0.005885318,0.006747352,0.004416566,
     0.004676475,0.005155332,0.005857868,0.007202284,0.004580853,0.004950627,
     0.006030133,0.006661673,0.005959348,0.007130621,0.005707221,0.005584385,
     0.006770174,0.007069295,0.006495095,0.004476872,0.005617858,0.004328916,
     0.005586174,0.004367372,0.006120375,0.005340836,0.006109585,0.007094376,
     0.006233111,0.006212907,0.004190429,0.005483445,0.004587005,0.005592029,
     0.007428697,0.007690987,0.006210684,0.007624649,0.005085717,0.005132297,
     0.006651339,0.006011825,0.006447305,0.006082405,0.005804991,0.004391867,
     0.004995262,0.004934832,0.004544284,0.004611581,0.004887689,0.005131056,
     0.006865482,0.005577163,0.004747013,0.005766941,0.009040368,0.005080585,
     0.005041037,0.005240267,0.005681013,0.00824366,0.006504152,0.006204163,
     0.005401696,0.005994554,0.006067614,0.005218479,0.005308911,0.00567565,
     0.007998008,0.004888206,0.006555831,0.005061811,0.006126462,0.004974165,
     0.006685591,0.007190734,0.00464297,0.006734393,0.004800226,0.006361696,
     0.003846715,0.008214101,0.005373235,0.004341485,0.005025815,0.006039797,
     0.006754296,0.006280663,0.005248272,0.003979957,0.005467819,0.005437706,
     0.005671247,0.007090249,0.005454933,0.003908848,0.00757048,0.004727443,
     0.005682716,0.005424141,0.005083541,0.005447156,0.00489352,0.005578161,
     0.004435094,0.00723052,0.003834033,0.00339208,0.006213992,0.004914757,
     0.006252265,0.005187222,0.007245729,0.004000142,0.005009918,0.006095268,
     0.006584186,0.00723634,0.004010904,0.005254136,0.004496833,0.006150953,
     0.006068488,0.003999729,0.004406974,0.005603519,0.005862378,0.005789194,
     0.004409428,0.004268938,0.005845777,0.005920232,0.007191997,0.006650151,
     0.004384904,0.005325948,0.006347553,0.006265132,0.003883858,0.006861406,
     0.005232634,0.004558807,0.006104977,0.005446593,0.003620215,0.004000507,
     0.005967889,0.004695644,0.004477894,0.006222833,0.004995867,0.00637114,
     0.005544437,0.004660849,0.006146135,0.006268843,0.005172004,0.006450632,
     0.00480042,0.006366972,0.006183793,0.005355037,0.004496604,0.007167085,
     0.004387561,0.006097648,0.005663226,0.00541283,0.006787453,0.004408819,
     0.004382326,0.003950875,0.006648689,0.008258286,0.004066917,0.007102775,
     0.005786387,0.005212841,0.005839949,0.003622808,0.003678427,0.004826097,
     0.00525157,0.005054957,0.005393757,0.005604512,0.006469699,0.004843419,
     0.007858831,0.006478552,0.00638928,0.007114689,0.005473145,0.005688128,
     0.004692644,0.005067289,0.006540647,0.01363543,0.02158773,0.02308369,
     0.02205884,0.01588944,0.02418711,0.02248782,0.025498,0.02013719,
     0.0179527,0.02441364,0.02463388,0.02262708,0.02767109,0.02234199,
     0.02605789,0.02245284,0.02060606,0.02090508,0.02008252,0.03077899,
     0.02398145,0.02403126,0.02268703,0.02676443,0.02589888,0.01254582,
     0.02398124,0.01595724,0.02678949,0.01519465,0.01664406,0.01610423,
     0.01353758,0.01693843,0.02069032,0.02259476,0.03306217,0.02636854,
     0.03080806,0.02561774,0.02941839,0.02212636,0.03364895,0.02293086,
     0.02191863,0.02113951,0.02185877,0.02477198,0.02753666,0.0282382,
     0.02466977,0.02318021,0.02510982,0.02339991,0.02410048,0.02987841,
     0.02406922,0.01973054,0.0216078,0.02998079,0.01759831,0.0178564,
     },
    w = [==[PYJegLF0iJhyWGZSm1hnr2tzmoeobItuX2RMr7Zce8o0boJKi7KyPk6VYntdbItZTkd7UpU2PXlpZsNHZjOIlnZZe29+Yp52VsmbinigfpuPmnCVkaC5f4lzd4pynolxsZlcaIZhcYdDaIuBUU+8kW6T+Iab15dpqo2aWXMBWndgi2yGkW90e6GNcX+IQpdNc7xulod+AV5UWG1vfaOTgnJ5bpCPoUB5h2Gdf3WTenOeoVBxXHN2mE2IgMGsjm9jcXNhZ2B9gGGZcJwoN5piP5SJjYA6rlyHi21HenSJZHZck2l3bnhkb2VXhWFRsXR9XFUzdX1noG1nm3lzkoxDn+6+cWuAfLA4WBXZ2Y53uUigrXtqcVh3Z7F+SsFrboKyJ1BBW5ZXhEKNjJ/F/5m0LoFJ00GQoZFba1eHTILKma5ZY7bjZ2VyLojMi4rEh2mxxZKQkXkrQGR/No2aq5S5V27WtXunp6e1jMRR15nKjMeQn4zdOICmdIlJhEV+IhGvZnaViIpyr094foyWlIZxtFSPjnd9mJWYV46UeGqcmayIuoiPt39foJSeAWl2lW+peHdOPoR9WHeGeIqhapmbg22BV7B0fJRsUGiHboeroJN6Zo19r4JReIGfpJtVjmOPeGNykFd6aH57bGeJc3sonnKXeaWUjr54lmpgcX2EUqZgzpk3Rp41cT2OnjtSPH9kjU9dRF2LgGd7cK3OfFVpUqlftZJAbGtrUn9mjkyge3lEaJqPpo2eLn5YYFeURl6uiI95f7G4jFwwfM2gU35qW1plmTK2lp1JU5rCWWyTXHSVv1JKiZpxXmORpKkqnYZ3pm+cAaFwXYaWYn2XgpuPXuJTPLmqo3RaNk/Wjea6OoxZcJPz4WLAU8iotWu3MqpBqn9F2lEF8U7/Z0aGYjV1mJKRw5JjfF2MdcCOiSDVWptr0aVMny1dxIem3oX4spLT72LGzpTwxG2Wo3RuiJq7wJmJm8ovYytwwvYDo5aps0xzmoZvJJJQnI9mrT1TwYCGfaGjh36TT19plp2R/7ZufmE/Y6upiJiGsJNIWJxGOYZHUHBHUFNscpianS4yXHNaoWMNkaGoHXdzaHp3alubc0+Ze3J3qIOLaYcJoImRts1/XpKwRZ1tGpSVbnxQb1F5eW9VdX5lhk0eXWluar3LtT+CW7SNuJqqZIW/m497mGWEvTKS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dVKLdmoulXeGaS1Ha2ygXoh6VXCEjIx7hGllQ1Wec4ezhWFjaHdifF9qTomFb5GZcVxXZVRjU35uf1B7kGhmjkSVdD0kTz/Fb1k5qzOXuHVHVzVwaWBmiMhzr8SReWl2oKNthU2E0IzJZESdFKt4myW9bsbCjJV9iJ92UmuBAcIQaZ1rhLkKgaiNTqVEOItqgqRJjsGP09oZyJtuv+KFkDiokXBhgHmHnmfWIEKUSlo6iUESrEp9m1acLZGl57iqXKljlZF9so7JC4WRxyl1qq/DPGA3yJeLmUhWoV09eWPVu3VCf2Ckb6JnUWKXVod6l3mPY4ykRE2UO496YL3Q44ejWZBXSaWF4bN4WIBau3qTvepwcGZDvk87fIl7Y5YuunNrbllULoH3b7tff5J6Y3CzeTcyqmhhqW1wi89FXHRjdTCo75Z7aXV6NFlgpXJybf+aPYeDedE4nnmTyTX/VWt2odqAhSVvn4fXn2KBlImaJ2yUj4x+iUdTWjq0mUx2lpw6T8UwzaTFlVBbQ3wes2hYnHeesahmfYqlisiTUjtcaVdfUlaAqm+yrc2VZLd9K0spg0+ubK1aWlCdgklKYp1fTnCBbHGcgD1BjYlnbYSBmUuRnLlRwFG6Vmx1a6Bqintkj1KLmXB2e4NqdcNvk2VZWLYsjHZKfYZUOrpyZ5k+r35yYW17UIJVkWXFa2m52YORl79YuoGWMF5ysmifipmjlpmAgZqVtaiRrGdLiHCghnVpa2hrq3LJkpS5oKRFf76Oh27/xYyOgonFUrSJnYJ5XG2+PlFvml+5qb+qal2XQydfupsgMdVDcnODK1OP1IGNk5eQU4xft2JFAWlPrYBVn2tiG5yBo1o1Q3RnbXU5dINpiqpHYG9z4H5OjLy5Zld9UDmMIYOxmImUEqZniZpUTXiOjXVmaeDLwGhTUE9lml+FZQWTanRob46sjEZefaCRqFxIZDRDPYs4fzi3ss5GX/+TNmM6Z3pYs78nbZ6DPFo/xJ18nESJeGmfqXqAZ3pwhGNbb5SQ0XBcplMnsTI5jqZSmo5jeXGXg2C3XqF2eytNU5N41H1GV4poa3K2qoOPTmFVp1iAZGm+fl5+jXt+T01svl99l1ZMYERopJCErXmBTVo+Y5fqSajVS1qAP5yDZZB0wkZK21d0PltsmXYriI9lb4SNPJNoQzi8QMsz5IBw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W4yLJ5aXedqOk45WWltSgWwuZ7FfvU2PYUnHvkyknrGsrIY31mpMnoKKqXl0bXcST0iLpF9jWnVeex9biJGMZSynqpeZcJqLY21YZ3J3SGVxlmVfe4pkynmywFNjRF2KlFeYeWdOk1k9nkF5cH+eXoR5k0j/k1WKko1ocLm6V4qEXHlQZ7CXV3NwhWoIsWqbgrVvI55qg31TcJ+ipLmlm0OfPUibm8dhk0Rvw99fk6aKIppfY66zhw9yZJ9TVY5nka9/WdSdWY62hp2qnK28zYhRpYx100XYbsF1o7GEeTlp26RvbFzngMuIkGNtcaxuYK9rS2FFdp1uZZVGV5xXZaGwVryTnYKkcE8UJbSkAXWmc6p7bYhZfnpto72wvZyAzph/X3yJg6l1qorOenqBhk/Yc06HoZVkS5CXh1pOUCpM6HFS26qK2HsweS07l29CmzuZzGxmnIWhlxJif5yibXuXmIBjeppNcpxjXmWBsn11pZhOUkyvV1he1kmujoyusXWGX2iVU3+NgjByXFOMRH+QUqK/O7qQNVOySW2cbpBdlY1Ej9ZmYIZqfXWeSVa9YZVfg5WE/11ZkDOAfpaI/1ZZeLMkik22c5tnV3yFVI2IRaiaXLJvYW56j1KYT4lDejVybqqMeHVjP3N2S2B00qegcIpvYJt6jYC5gIZDX5afg2dvM6eNbXQyoohoWoFpYFyMjcZxl2FPcWBMTkJnb1yGdnt0g3MwaayDZX6nU5J4dGd5Z7OLVkyLT4f3n155fUihh72/n39bZsNiUZWJmVi8r5B5kZeKdD3nI5aJVnqdnXK3WLOCundgq66UXtOWuG+pUoZfrn9FeplW/1nCoGd9w157bIVosn+3cHuhl1FQcT2AgYJMsHqRUZWAZ4up4aWXtIiytYtgNneAVLDEvqE5ZVNwbZ91XXSSpGeHna1pjGyFdzSHrRupZI4pUaYBo9NxcFFxf1NMfzlNr02DnGDHhy21kGJYmW6cfY5VbW65dFIxX4xprKxzRWqCrnuvfGgvimc+pIO2q5Oij6pgE4nTIGG5yIZawWKsyIued6K6O4VoXm+HMaa+f3K7THuAEsSmWTQ/gpiLCWU6aa6Fn452fDeirnrHbXBRTV89poGDeyvFg4eq+2RPxGXXZ167bGXFkm4tLRjsamuW6VppctdrrI6cgSWxLzZTaUFLpbjvVhM7xFqTu9qydzQ8snpvYZcHKnUyvi2MjI949E+nX2WWG37KtF1AXLuHX36gRleO+teOyr+lqf9Nga46hWN6dKJPYZjWplRrT5J5UoJjhmzGdG2GeKNghI9tjmxba5J0Qmm7lqWDYP8ouE2GkLy7uWJ9kFd9Y2d8eFJVkYuTb5A+Vp9ujH1+iGxKimJvXG9ulRWiQw2VkpPBYzNmJIWjy2aqh5hhhsCLlFmLJaCOrTouiZNYiHt2MwmNcpahhnNkcqWzWsaAY6wpU9mhWqNLqIm9pXFGOGekWXNxynApXIi9cEVpnamZgNCMTUt8W/U8lmg/ceJTblTWMls3I6mCOMVhr7ySfbCKqK9AnY9gWLaSWk6roaWso2iQfZNrkm5PfMmIXnO3AVJqZFJTVwx/k0FIeXF7vk1bUIiliMVYfIOFkhx9ZIlNhHVuQZKPgXcubHiLjYiEdXZst4CKTj5wkaNcatGHml6XikeIYpp1RbgBn4mKh4GUUE9tm1lpm0+I2ZtJhqOLhFiYeVyke2edp6V/XlJel42mYnpJZ4Kfn6O2fn97koN9XBZNFVS3VXA7dG+pv3KnpV62W5qBkV/PxsO6m6SGv5Hc3oFVi5ep0nJ7d4NQbFB4h3ajwY9YSkPJzbdqja/pm5iZoEajDGikbJ86jWRmqXxPk1WUGZVFZnN0V5CSwGtXlZ5JYaZIZelagk2JhrCBfpVxXVuMbn1ndHrrW1D/polUls0ViKyatMTtsHpNskqPqntGrVZpZ1CBi32LfZ58wIt5gcpxj450tJKJREKjM5o70QHmpYJ1W32MbZKkvLSdinqPX35Uw056aa5Gjuelfl3Cr5m+pqWwpmiAmX1ibpphb8KCb2J3Z1lrppyqkrOts3g6yFdRMcuihaSvVmN8wDmUtqtOcIVwfnePa71XrXSOanWZeZ0ZmVi/foh0J6uhVnhgm3WHYEORdpphr5EBckJgTztatVx/ZcuBbCtwdJk/dayJa7NdGidcnmSNUX2MkkNkiY9nr3jemnxjiIxypVSZSxVgJ1JidIOEbkKmXq2ZcVsvYY98hZF5dYczfmlIdX5AjJK5nYB/oIKiPX02k0CHqpeTZIU7wYgv4pdFRC2ombD8TJpDKpqGaqNEfMzGZFBdUFFisNGKJU5DeIGuUiuhZF3ZqpKF/3D9q8tfQKS2dZ+Bd5S+tYNjKog5ZYKsYz/LuBp7SYBh6N1/glzEeqBliYG7WZxCpKovz1WJYlB2pZB0NafEWyqmo1t0jK2FtISVaVaedUYBc09PW3+Cl5B3YXWXYopnNo9zb5d7ekZ4aXFlVH5mjWOJZMDBhFF+UV5/R66fYE5EdI5/g2x2oWamjHu4unJxaHluo652ZppOgk2NQUCCjbeab8W7TXK0TpO6QMJasGCIXptal4W8bHozX406sKNPcZBpg42Qd7pfYqC8Xr//WmaHdHdirXpve5ViYImhLHMpSKWJb3hCgnWhhVJnfJNskV2cQn62fHSAo2p1JXJqQmhtjFBDk3ihgXZkbVQ+fnVS205oP3h0crOPjURVc2t+XZVfoqB0jpq+S3OiVl5deaKYjpdZqV6ZSsR/cF+vcHO2CYVpZJBKk19vsFmNj2OLsISamIKqmm8qt0ZlS2x7UpBjWJRDaIRhYVpVTm6CAZt/mmUunIplqXluk7J2X3ljqW6GdV1erGygq63KmMWUdndxqYOcU0VCVpmqh4hPn6dfXGh2hXd8dVWAi5aRUZO8VjeWqnxrbmx7SJZ+hICMcHh5iZSShJtVi5KBmjUsxoROqcSXvY1rRuRp/6/HqGu/gJJvg44uZGsMSc+ea9WTip+Dfd14QppWhSCgka6OjFUxknm3inxgbtBtZYqUdHVOZmFZWG8ecoTlUO6TXnxKQIC+J2+82aZ0cnJ/UpNwpV/j02VqpFGAYHZHfVQqtkR+hf+nVGjajZxRijyIeJNYaYqQcDyBc3VvjG85UMBViJUjrYl0nIJ7b7iGm4oBpKWsY511ilNdkVtbb4Zqk+ilhZpRtcNbhOeIWogTgIR6nrlykHV3jp+WeaSGGD0gfMd9m3SXWZSLlH2mYXdfYh+4hD5ib2Bza5pbu0tlilAv0GhhYWaGS08xg9GVv3SDlIxcioVwfX99gp6ajq5Zi26Cnny5vnN4g1VSnJ0xdS3XnWiMtV6ks52Ab7aISleSXYR0LGyDcKwscLCueG9oeF1So8NQl46EoGTQg4dor4aGbnqIcXVzngFxqxVslI+niLixbnimQ7F0gELIS4SNmcLalMmse6R9tMykkIqDjqJTRFh8o62dam1gfopAneGcsHl0SpWP25JokLlktgG0dEl1cq2BeXuOR6ealapPSXxKtnCYwKuZqXqIuK7Ca5nijYjDk4mQY6SakYSnY5OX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nbKOg303fk+KKpgGtImHeEU/k1B2eXNyMN6Hlka0/ztFt6u2hUJkpjl1apGqRZ2FYnbEwme7x4MqppNgNoZs3nh/pB+SmsCRWyqJtYdxiHSRr0l5fWOko5ixd5draIB4iIeXmzGpeVpNbFdMmqSqh36SjXVQ0rFwfyhqZoMnXnFdjo6bd1B8hQGHRzaVaFpndoGoKJtqpFqEeoc3PVCDe6utbm2Mfl6iMGav3DyLq6ewp4k7mp24lJCFeDpVXTWPucLO0DtjdlyxoH09w3RLxztjnJa5r4GhZ3JwpH+pf55Lf4J4bExVsUZ9vc16Xb9wWIGH6/9d2cE+ekWM06CefFhBn1owPpXrc6BIY5mqp4Pca5RMpmp2UuA6YIZbpZOb1Dyqg3GMpaWKok3BcSx+eH17tY2Ed5xPhFGAY32PZ7Bbt9alb1uFXnelhYdyVnpfZoqYiD5gi2Ggmq3/Y4+dh5SCnHtsnJOaiH9SjKSUqZmhWmlbcpuzj9VyoX98sG6YYI6LaXWQVbt1k5yWdKp3WIlnycdvl02Kajx4T3GahrV0YomQkpidKHF9caOre3+3aJ+Uw16O6kt9Ua1yvnZDiaU6c3HjbCouzkconXZxtZ9HnrjJtGCCaLBrelKEddF8dblq0men1Lswimlot3KVWKRZiH25bFIxjMZ5vk4GfWDFfI3oWHNFfW9qkkNwXE+51nW/E0k9dv9qspKtg27ml5QxgHXkmaSfkp+AaYxbf4V7c4NvhISjyH7WnpJ8bbQBeJqVYn+nnZqAwLR11pFCiIqEoXh3qE5JQmxvu0CPg5ivlW5MeIt4tIpufJbPd25eo6iUqayXd3mHx4lylZlA9FmXn6KtkW2XPVmWzblfQ3PWaLPAbXljg4tXe5bSlCZ2oXB1fJIjgqSak4uUc7CEp0il4+At0Hmr0a6ni6iDNoMELI/kR7Wqdlz8oLg8yH65PYDWT4tQepaFg1urZIy3ZXC3XZNSQD5/fm9rRWi5ZoXChNrSenwBqkMrhViAioqR0YWZa4NZ2qB9TohQq0ZuimVmR3unw1+Sg5+fSHyHdIaoVCp6pGd5PaKalos4s1mjOoY4Xah2sGZrWZglAUiAlXC0baJjWo9y0YmuYVB6zIaUWMWFhEV3j0+2dG5KZDiBdjt1fGZrLWQab3ePrWp3eY1rarVxvlVQXKSyjmLMm5iHHHe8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p6dkTWhkkruWbn1Zg1EBnnF3aUjIjXCkiXCdkamVInSPeI20kulTjoeFnTuGhcCDZaSQtqpRw6KDoW10ZUqVhX63bzmQpLiFcJGwhbFoa8qdW0KmVpC8ZN5grJKxezhJT2hKdYWkjYHvj0/GW6F5cIKYRFeKomNjbXCfqj6Lg6RtcXeegJ68cXhZH2WWikzU44r/W6xueouFgK1smrOIJWRpxdFjSo5ygDJty0JwRFFueYyJipG0RMmjRutjL8aXnpNgTZ2IjYR5ZctPrnZ3Z5t7Y6mFJWqKuFh6aXgBZ5lPdIoZhlHAU+Z1dOKjqqmYKGxU2V+qXWqKlmgzY2CYQYo4i8K/dzbAcHSiYICwidKsgThruKaLbJROw+vRaStjx29ks63Ya1xLkk3Cjeo/tZlAgTR9g4GE77R6VZNxupOU2WdJuE4ng1l1QFvAckk7nHlMu4hbyDqbn7aJVotTBXSSlEaI2XNG0VjEjm9dASap1UWxW27JNrdcwL5TenePaEyMR2xHUoB8Fo5DlWGIpnZqYTZOb1C5hGejlZ/CLRqwllJf4MKBunJwc5VpUpi+Y3SDaa9gzYKll5a4lWefs4FMjVB5wjixqVFlYY1Ba/+eRZt/koG1f+SeyXOncVxLJnRndlN4c1jwbFBbhmk8lnFZS0qZiX1WuUhHqVSbzbircCyIeKS7jJF/sXtr236wwpWyRKpzeSVzfsJ1iYZnQKCZS8yjy6CXbc1trVyy1OC7bqI1qKNitMaKtHmFAaeRfr85LHmjbL91ulEVic95nYByYplDYLphyn7MiTR9MW6Ph3yfg722ir9igJpqr3mFUuhfrUKCkl5jXH6ValKcxGWHjHm9Xr67u4iAcIdqaKp/0aFuVl6AcIevBIFjaJ6voqCCcTByro6WT5abfk6USo6vfYlsk2u1bsF4ioKzjod/Xm6JrXm8ZomWeH0Bwo+IoZ+VV1xwiJ2DlGavmZy/h4Rjk7ySfXl1ZnF3rJh/k4ideaeRdXt6pzJOgWuIxTVxY4mVlXCeMFZ5pFuyWnqOYG6IQMKNgoWybH+0SpGMWyi/iUZwj6tCP7GrYXB2vObfxi+qoX1hibHggDa6PDeugsaUfG7UUWa7aZKvkqFkZJ1fQv/JPky6d3yMvkxnvyRcT55jXEOCcnuxX0tulnxdX3xbhqmB2H0ni1ZY63B5t8njh5WapUKjho6PV2d31yepb5JWTyvHUXFui2znoMtXWKA9kNOKNYqYj79qeYVLcNcyXnF/VHeVRoGtNsJmVbl7qpkuaJnrY5V6hXQPmLZss+Y6QOtwW3expLpnvH1bYWZNMLnGa7RSa46qO0aPOJCDg0qTSLxxRZNYqU9wcUCWTNMreFaKaXXCpmr/hGFihZqiYG5CQ5Szg71ipX26WEgxuHhtgq5ma49seT1zZXXGm6NpdHNwzNsctMM8lBJloH5+nWZC1K8BkWa9eSfZgUOWcwyfwKRLvXu3Y2Szo7tngC/bwJtqalM3fItqgopcXmxvs4agz66OYZOC0n6BNpmfbZRwpH0cuoGcVZxxhqu4qIepXmuecKChmI2gU2GDRmR3l5GRmIykrnaXUwGciqzAh3XdbohteJqhb36Li3qVdbt7fI2TgWZjhnaamoOqX5mbfX2KftJgVGyZJcaQtH9Nl4hMhWWAwaaGn6SVepppjIKld4a2iG56a4NvYFSdaWetgaRolKl3dW91d2EznJKGcGrNrJI7o4kxsFZ/XFDXd7KhKpOacV9TcLhCsp1v7ySqyiqXfsuOtx7/zlJpuX+7n3y7w2Y6ll3VFtW5qmSNXsxpcghljLy7SnAsSA9+iku0a218TGtqgldkGkKUxIyVRpiMuaOpd4ORUG6Rfl5TZZbHfW+QSa4zhYE7noxippOGd5StZo+Wj4hJ/6S3ZGFslIB2mnZ5GauNh1CPLrGT1YeXhYZvvY9Ax5KQddJFrkVgb2gZfkJBVepVwTpxd3GSbzui15pvc4VZF8JxVyxsgISjp2xlvV6byJQxW2N9tEqnmIN9iaONXMBmZIy4JJxxkxxOXLNrWsapdHR1ep9OZ5qMhSigkGqWuYP/epdRbFW+fpaVdpqRhYOdaINRs7uyr155V5WTm47ELamHlGtvqsaYb3K8qDl/Zjtjl3CTgIS+o1moEpx/hH2Qg7PEcUFoXbR5dX2hjp6zQmEsa6RtemG0Y9ORqnpUcrJyyX+Ij4BpdGpNsU64fq5pflXTebmStTCZYKlbd1OFW7r5foJJVWZubJ2rwkOdmWpkv2aGW8f1XdxwhJSTiKjPYUWJgHKNYbBrQXGMU9aGQ2c/s6GAmcmSRrpRN2x7UaJ8N1o3VYxZa02qldh0aoVVbmQ3dH4pestiKXNZgno6ZsDMnEiyg4Z/AY+sjJVfs0Bxbc56VZ7Qi0hwS2e0VWZHseuzdDp0hJmpyo/yP7aCokCUiMCOkKyepG+rlHRnwoGnfG6MgbR9kHJojYFlsYVtTmOgN4D/nZsvuYKNkUNup4aUGJsVVEVglK6Hw6+J1nAcnUNalYHlh6B6Vm1zTn11jpk3sIeYsaJhDYBigsl7lD5Momy6kMKQgEo0aFKSczHuU5CdQo69OS1peZJwdFfqT6p0uMKfgoJWbb98g2ppech+eIntlma7ullzh2iScVJs/66Yg55QBZDOkVCmdp7NeC5ZZy5ODKiMcyLVWpuOR5quZTSpgImPPmqdo1w5OHdB02VyfcHKfFmXrYqUnmCEcGh7bn6wamGLZFaamykuWizElaN6WWtqx36yYGwaLs1giUaB/3FpSUY8Wk9moIy3OHurn4qjd3VNkW6/ZZOLgHmwmZC4gbN7qzxgiWCXi5FXhtxntnFbZGofOlk5bbeVdZF0JIVuSIyJE48ze4SYU+XPjlaaTGsqDmBkTISEeE5+l192j4e6YWeSvf5fiZqIwo20jQFrgHtNgcuLmtiki3rXlYmfZalxoZN1kGfBjMdRrk6imaxteDNb3W12kpLJG0CEiDmOPMiHs6xzUwaTUliGsWV8UUhrP3l4Y0CkzmuDVUyFKYuahXSXemhoVUaTl6GHScuu4kIpUbZ3p6iqIWWAgyxSt6CImFKp/2uhWYeXiMp2azBQWW6QwE5CH6fOWo97m4bCz4ixvYFieKfKPrg+nVCabXCeTC6Bicah0khif4yLWNmCPK7diW6TQ7NzxF5JaFBmWq0YLXbQgqjCXFGdjdqPbo2Kj1FFmYVdanWLinlVtpu0giqGdhiLwZkd23ifcHq2kpO6fWF6XP90S8OMaYxhUntcZcOtenSgXHVqbWqRbZ1nXrBoqKyHbeB/jZBOT7NwlHuHRKOSi1y5e0WExIphfW+fUpKPHqyFt2R3knlgYad/Y5OQf8h6tHmWcKNHbIdhd5FPmp+WyUVsqZmQkmGBqG8qZo6RNVO6blu6icC6iq+1hp9GWqW8TZhheE9Ql6heUm59k3aqkWA9d6VagFJCQrk0hBkairNuxzkOtmmDPKd2o5vKkNF7qpoBh22saVyxiSWGc3SEfoetkrCbYIxRYVDJT062l8YIoXxRtJB4Ro1VvbZUmo1PmOSazV9R54+yS4OCcM53YWNrantNoI9Xba2ViJuLpaABc4M7b8DRm9BBcoWyU4zCTHqHSuOMyJd5kewXK1qdklNzxYrUS4vJnjjCiYdhnNFxgkw6s7jQn49aUJWcJyirVMJ3OptqbnBYrU25MmBxusyLmINRwlZvZm11mnzkV2eYQnq4hneTmUXJkOs+Qhm+ksFzoIxKfIC4xnGbS7Oto2eag6ZNnCVbS4ZnsVpplnt7v9NRjlfxQrq6oZbUVzaMX7iWz9KGK81wUqpFeZ5xZX+neKeWs4lU/5FyX9yDV3iHkzRNVY5VSK0pvImMTkpPoaxGXpFhiGhhc45Hdoi2dFqdepqcS0TqXW+Guc+EGlvAcm42YryWLL2Kc5AakbeTU8pHhqudZ6NlVj6snNWEkHNof23AnauIw4ZRbVWKn3yFwJk3h59NoYGKroqVhpBMemRwVW+lg2Vbwml7fmcST1qRoo6Yf3sBg2WJSlZNyJirxHORelx7TIh+f0FWhoSvbISMqJVmb76gaCY1S3B5XJiCl6V9f7Z/rneBYkKQl4pEYH+fTriiVnR1YFi0nmm123LjKapqkKbefkOHfFiNX33EpKugmVJoVXPKZW//pcCGh0t5W6tkW8B1sIGSuLnGkoaPdp92ayppXn13nT5hXFiFzUe0ezWuWmEkrlHBfocPVmuGUnRgpmaLX0i9ZYi0oWOCVEpP0GGvgYrFRdqek5jnZebCXHtTMI1SEH2lboui2aRdgMUpi7+lvrZ+a5+XwLt5XXM/TGO+bqlZAXhuSNZAh4diwN5FezwQZOmvemaMmdHUMEALLZcsl4l2Y+SPgKKXhnieolhOHH1poXmrcwKTf2C2qV9EwbLILmeQnZLQfXL6O8NfLcNwn0lHoFte1HSOVoGHbbarsoxZUlpbi2qdVH4dmWtvV4y6kZNzfYzRTC2asWSAOW9oiKaae1+SZXaNaGUKxZVwYcCsEnOFgIBuP0yqqGGreYp4cqhzeZJobqjVkZtvWqVudViAel+UrG1f/2hutm+KQTai8HF9YYFRlJibg2myT2hnP7C6iGegeJeJaXaJSoG2VlJsRdN5RWSCsU2JusWkpD2Yeblpgo+BIHNclVBeac6RfEqKZZBjinRHgYRypXyXXGmm9JiIf7NounSLnUaIWIGXoIKFnmCSeaDFXGBNk0ZWZ8Rv/5FQr5t6UsJ/Z7hCcY+3jHdQh3tnimyLmoiigrKKVpJ0j4akQ9FwkLd7dDtJtrydvEW1e4dTSKx5e/A5h2GVwYqJJbs8SyyAHGO/Qlpya5CPdo1PObNY73a5qG9rbNgJPWF1oFWSA2ltPIFAZGFbXn0od2mpM2xmaGdirdRnYSxmQC6BhbV8cWWwoH51t2mFMlv/ynWAdcJiYc7Yd709sJknSkqM2qJ/jXISVoX/F1/s8H9GlUKmQ6rMxOisaUyndv5ko0EVl2umlGrKsipXq9qDvmI8OGa2WmCQiyhOv2OJyHFtkDyIdDMiPJiQqhOWtGh/kueDe07ojIQQTdh9tYAzRqqulGpHY56XoKPgcm58ZMRPIddErnM01qOBnmF8u3d+dIvXwbB0ZQzGxnF6Vm5C1bVnXk5hzIPjdoGIaoazfKqLZpnZpHOSlLmmmgFVe1SJaHN1maaYl2xqKIrFZqB8nHtjfoiZQmN+QVZnkzWBbI+wkXuxfKljUJK1a52eymRHqq6P0bFhdo1reGdkl2Otrls3pHGOmniYj5JiarqutbJvVKiLtpZff4t1VGKcd4ljdKVkiJ/Zb9J9kMR2jzK0dV6No3Z8m5yqK7hdpoGWW5avTTjSsJ1faJGqaoiHcOF/z4WoklGAVD+kTntsVG98st1sn76Ibyxla+dCjKeTg1apFLrTOUiSandLd4OfVbyzt0n/i4GV2KDmU3Jr43p/laFvmalKdEN8L3q4iKNfWENX5XEkS1hqya02hUNOgbZrrVFDUbKOX0d2ia3Qd39Rq511yf+OR0NLZ3FrsIamj6Bzx3BwZXR1SJE/PGVgxlyYkKh7iI6Nhppia5FVc4MZRGKspruIp6uxYV6CkKJ2vHeAcRR8epJwqr6LzllC/+DDdqHKbpV0SjSEXneHZHGMQz7be6xdi3RG/lGbbcugektzbiOUZz/TVW6ncW61s1+DgjVgg7N1RYXdQV6ayYtOaR9xdWNzoB85QWWjRimioHeuXYRfr09+YGCKdzBxktlV5nJbqm43k6tjqImuh22H3IKQDIJjmHjPanScXXOGoVKMltq/iq1aTXJ8gqqDjYJ4pqR1bIeOcYqBXK9mdZDAX+doknJ6X7Oia4RqV8J7bYRzf3qEx59hb31cdI1xd35JkzZ6cqeKOD8wip2CgrNxrIOqbGlHS1Relp1pZKaEazl6zHFidX6RjMU6TmNujImmmYTTT5iJVcdueW0BZlCMqoaiRW+BbYd0pWSkdYg8g5qQe3egipSJPl6MlZ6SYHGfPIhOgWTKbk+KUOiwgGabZKWrarYlnYdnqI5oAVVDV497bmmAh4a+kr1ZpVKed7BHZJhVZ5vTsoDEfKGaa2B9q6VVYJ+YwVGUcnmfn8BswmhjaLGcWkmcGVWZIsioz6eCO2K4PXOghn1RYWg/TnscimCwYMNhnsL/eVyOa6+rrUu8YlVxWYSCSKJgR4yCpFyiiEJ8JY1ygKyXfjagZVS5J4jP5odxlTliWI14jWZsY5H/dFxUXZReZkByWGk9rU1jT4GmmFpskJRkh1YxkTkuiZRxT0daXKzDqanAlT6d6TG+QnV8eOsyD4RzkFeoa2OMiuxcoot4zmmBZJB4aXvkeJikfIZNk5y0iexUSOHDMG4kpxM7jJmD4WUBiMKmTpXLtYZ3tna0B4kuzy1lSXalPe9NSXavc4RoT2k4mV/rfSSP1ozesqeV6OUMNXM7W31qt460gFJMcKS/ieiJg22Ha7G2bHqYYVmPfl5/kU1ya5hfU3WUj6X/PohiYXOSh31ykRquo1CFRmiSbYd4uzuZnb+3bYqElVGxY1eTkT2LfWKyepmTkoWxjLCnn1y+0+CCeV22r3VZr5WnjZOBoIZDoniZgY5y6JFyeZJ7Y2Y+gmabX2FhgICiq22cxHJm14GJfIXUf5t8eH5bRkqcr4WBUYCqlKScgVOQi49ucmq0i02+PJu/k4KRYpiCSxClgYGXr3d7Pq5HiJtNXKjqfRiTTZZPpmd2eQF2SoA3gny0o0ueoF9Nd0tyW3THiIBJk6pesGuornmHoJVQj2Ofn3q7idZ7RWWLnUXec8Z2PKlgyF5hfv94SFuAjG5sXZChxKWfhCFfUGmCrlBcgqSKkK6Dar1ZY5nNSYnzn2lwMrBlRtiHlJCfq41pc4+HSuCnmWR8m3dPdmOAOEGUW8F3oJORxGuHdDWBWLxtjrN5zFuKV1+89llgWWOTqcKYu6GwLYnIoJxxPYyxQrxiUJZwVK16osBnupaEVXWCrzVIZD+vhWnXfJp7QqOJqEl4VoOkkZWc6npytXZcpGhdjjJvWm+BySBcSWlZSkSjkEbfrWaaiWOepv93lXNZm3WTDb15vI2F9V+Jml1eVy+igT5SIpGcfz+gR76mcXKRi2CJencnqqunZfQ/gZZ/tIZ/ZSvW6IpUdX/TflCSkEJWepGvw22gwlKci7RYXoJ+o0KwWHaxsIPapq/ds21mZjTrMnEyzGKjXVMulbSNS3yhxUOUxWNoVaBXgVRjjlSyNZJQcW5+ZMFrMLCQxV07hAGiWnQ7gGZUoI+wk5hjf2beXiVczVM2wMh6vJdbckuZ06TORXiJiV2hodNEm7mnTWJWZVqbfouxkoIsP3GFqsSsdZBvTryLWLWRU5J/LJq2b6Z0Jqq5W2CyXXRbq0xgzLtnl3mkzy9eiPKgSV9sO28+qlanUXTOc/9nc25hWmBLGZ9BaZbUJ0Axm67gV7mloWRGKHeLVqycvhb0bbCPZpd9dY+CQ3iMf0Ozas2RumtxVdx1XpV1nlp6j49fMl+nVoqkeqqfcZJCbMWXdXmanFhIr4BkU5VceHOhXXmIbb6YmWqSjWI1gaRueWGRgIOGsYxSfAF0nkh1amxjYIltmXpglo5ecmebbKJztJqVaJ5M0JB+WHuEaFaFaXt2b4hmZYFOVWOkrpmxWsNYb4/CUkCKoEm11sFUrUmGRDlUlJg826yCuKxzn4KjGHK10ErG9MKeXUXuTIyqhCnLaMswXLCFTH69oM27YXaoyoOGZitUf2xLjcOTYrbLv1FvHXBkYG+EVT2OSVNhnH0zwSZbPpB2P+BzoXbw/4hLZnzA7XNwm/v9P2pWLC11jkXuhI911J2Fr0N2P8h6YA3ni3wncTZ8UZaaflKScm2STJeBbF2rfDCmnCRtdZNZeJe7AXOjYrGRsl+Fz3p5O04/l26McNzJbXB2hYKnFGwxS4Spb6uxVWaUhMKvubWSZ3CepaJpNVyymjWZRqNYbndgt4hkuDyZo0ehjZs2ZYk+x7tzpU50N3hdjaCgr3t1flqZfqeSw5Nakjy7j56n236NophwoHmrrW95dZs1W2tDrFnGlXHXzBdJvFisdF60VX2BVzRVn1eigzyGvlJ+gYpiO1mRhnx+hDfEcnlNQXWZUYSeY4SLj4RpPIo+oJqEcoJI/6hxx7CtgwuVcpV+ipc9sEyNW3xHiJ2fO2xVUGTEhIxxVlurgYW+2ndep5SVhoN9bXlZtmge2ogySlFyoZWjmplFmJGUaXaECUt8RUZ5lEKOhI1nSnLVaHz/YJ4gFbJCbllLlZu0RhGDeHdkQr1Irac5v3JzhTGkmUt/dbw1MaJokiqj9VWBrYl4JbZ916I0qJmuXelxJzNzjpac2oZjd82Q/47JsYtil4Zlfo1KukYdjteN0qMuqqSIhZXPbqu5gGiMjFVcoIJLjb6tYGNIizqkSEinu9aIlZTHQa1UqmypWzdzaI6+kLzJrkMiYy3ORuVCbrKTfWkzQXe4OVHicX7Ho1tkjmhfkaeGodhbfoGfYk9VeYFIw1//X4aioEGuumK2o89olVCkhsHCdXVYkp5xXLBMpiU5aYJBf3ludamVfKBacnSOoY6CT1psrpS7N7JqDo2vjn9xsWSxoWibfluSUaubzlavuTJmL1C9VohNnHTayXtqd4QxjqiufT58z5SEmnSKmFOk216vaG//y8qUcjGjZ6JtnpUF0ZDCV39KpWOltWe2M2iSzk/YJ16BgIuyjb13Zxmhtid3TnFayVBlb1aMbFXTojyaNp+li02CYF1tb4qti1axW6OmSXhss3B9ck9tLrmpZSRlU7ukyW5UirGPW1RCRmbcrYKrpo6smUyghK1PbJSWGsqWdpSQYY2RKFp7C5aBzTqX2oJgmmKdpH6VHGmPqFB3fGsWcIrjVNSij7iBCc/ccahzc21BjIOcLBBYWuF6T6VLnamONHQBU2apw2qaY5tT13mOwq8YfECLlqcpuJO5vk+PTGOWdVV3s2tGqU18Qa1ns0yrNb0odsKNiURElsWLmFtQw9CymnBGaULngldXd8GNn4aTLJtvnpSQeY5bhEx8Xv8rn1+W2eQ1wo2KoZqHbZZ0PxV9iIB1tBAoT2B4l1Jvi3aka3BVXoJ8zUKbkElnhoaNT5CrkXqteH7GVHKTRLaAmGsnVYGHfF+FUZFaUMOUiYCRhFpTjptifJ15cKtHzkF6h9yiVlmLlm13t5OYk3B9oomdfQ6ul16HeaGhtmnEbIOAeE7Dp4poY1Sfom2Gbmqil39SV32nRKDEbHyIPL3Dk7VgTAGNYqpsYGi2eam5f2CWW1NjdVqOR6ijsXVhtqSXhlSNbKaprXJyimiDq317qHrEjjuLi4ZbDFZ2cHGis1K2G2P/k49lkrVuVq7HT3uVanNxl3SFaLlFR1iv4JhIfHNhh5Z+WJQ7RpeisYlys1YPUXWbhImfc5d5w2h9WH9UXrJ+xpdcdlU1WiGbFpCKb7Gih8t9RXmlTIOOoLxwMU9roZiUsKgwdmCMQJSFuJ1Ca6CdYlB8lHx+dHxOZGBn49cdnJ63my4zlk2gEpl/goqcWn/ek5xKTmmKQlXC94KNorGJzP+YopxrP5s1WW+5B1xQekDMykmvfsZCf67Okrl8R4xUf1R8GZRm1pqAgLyfPmq1SqdWbiNPcdGRcbItl7OOLJqu0XBlPHUy3IeZcL+Gj5IolnSgaylvg82IXaPIpZyke4WfO25ZfZVoub6HjIlphqCUTYFSVYnserzB5V66dZaniL6LlIGHtJ+Sl5I5EMu4YZRYfm3QRE/iE7ZavIljUlJ7lpKAppR/n41ngnRUqZFBeFKbc1kqropPg4Yvjpszb8PBP1eHkAHepXtyZiK3wVHQZq3JMYljeHqCVcfaqqrQmI5twJOChIVHXpR3pUxzejP0dmGzRKmUATDQzI4lqa3LWJ2AVh+jHY9OTba9nJephP5ATUMOHXhlNbaNoNHojKJUWJ0MSpKld3+muDp0WWBmhqVMVpIxSZ/Hb095eS2Zjo5ojCTCJ2PDla2ZnIp1QXPGgyfJvVN4b6wC1qVokSoroyVbnrnKeduNrWK5LaZPunUj/0x8cYmGb2l0XZR7uUWRYUQyloQLfSp4kQvKeUq5focbtsY9rk6Wi9dKPhdLhBOgY5xlklaUgopcti0smG5yUULQp5t+HlORk9BhkL+teyZqjaBZmY6YjO0Ti0dKroiWRVpxqXvIeTPNWXuFpJWCJZJ5znFpiJQxOs57ooS+blSSjYeRiW58fW/MuqKxijLRW4m2UTFrpUCUYddWXctXscjBeqSllp1EsFV/UHpzIKIYgh9+Xq6vZoStfG1mTHGHJ9VHgpU0w4pMewtyzI1lGoDifqOKx4FppW2BYWf/nax4V3mP0mZ6tYBbn3ljR5VkdkWPjH+sxoU2Yoib5rJtUZ9Ys39yi79Zm7yFV5vudY9KAZSJa41wwoI7nW5zjHaUkqZ7et9SqJ/HrXFxbmCHeWeGjqCMsZ2PUGJXflhyINBUrVKQoDiInKahl4Shg8ZLbYSQfp/CZFjKQ6miPIqCcI52h3qrupB9fJoPNHSjzbVoqaU2lOW7hJqOzUtLUmuvgaaiiTCtRYSLiGKNW1upVKwJFaiOW16SeHoEpJAvyKpzuEtBaXeddU82n8Puyp15q/3V7HqUWVC2atbRlsTgdpt7oW44x20BpZp9j2GUQ56Z2F6LhjFvgq6oqnygG73AXdxweYR6rHGrm7rZWVyBRXDlnXYcsYOIAVhjimfDYDSaY2xCkolbS0+ra4q6sbOSMDtpcqTSWYM3iM2Ke3ZMiISHT3qIh2OZ631OcmaIIng9RqeEJ6mxi4W1hWVqcELZjpKY5Zc+pY+Cf13AZHh/01JYgGWpn22c/GbNd5PrgH/NSZyUz6OiZv8EmZVCWKLDgnaFuzDUmDZGhUvtUuDdduWmbEfccm2VhWSBXcmJoNATMomLkVGPdVmgrmF/UHMmX79xnMKNTKWqhIBYDElN4ygrWX9AioVeZVt+rWAzdk8yfEKVJkiNi217OHa9p7xIa4ZYoEaiuUifwl7OJ+ebi95akpc9fL99fFidtTUjxoNyN9nWkK9ulF/CbWvQ0voas5ZbwJq/wjaxw2xhVsGZpHI1obdVdoXSQGVgSTlKgTp6nkOiZl11cZo/GkJhWBTgJn2hlKumOk9uv25NAVeDwBOiObR9GcRjGNN2tKDAcCEhprSoftQ9R7uHoaNNpHmqUBhpXGpP9Y5LX68ocIQzQFexsY0/QqC7uriKa31dgol+hKWhoowfiFplQW5/VXGWhf9JwIt/iqqthGRaanxQlaN0X1Idkam1noOXb0NfR4dfXoKCxa+fuIB9aamDnpVtV5VohYp8ZYCvZV/CmXhofRt3gH+ocahXKb+hFoOYc59ebHWMYyKoXZ4Njk9CvIQXmpRhqkhzZI+V0TrzaZzkeml7R5m2GqDSWuBjGJbAvlRNhK1EQIiERtOdvGg9tpG+k7O3d7mdd62tU7QyVHJpq2tkPIdWaSAvOrVRkoU+AWnNaqdRo09Pj3a8W6eXdnJij0+RdG+8oI+zR3Kjg5mZTXdPoVqPoXoj4DN2o1wBnopJPaDCZsqYV4GTp5C/8HNqKXd4iTyy4lubm7x84ql0ZGdMg3QLmY5cdY++i2m4nkKuzSd6jpqthNZFapJRaEDATXp5woazvrljYFVdXjJ4uJWUX1uPU5C5eLB/XLHedXFxi4Oaf8rEiJ2HcX4uv2ShbSebfLc2Tn6/pqyiLoBaQZB6o4Bnl1i9ZddEYnN9jCSJnm6qoqLLS2elZIGilIXATVVzjlHEkVyqAbFXSVnbjMNsI2Z/vWJknBWBiz50oHRobnR1L3ykqKqFkohkfrkbTwwwNG08j2VdhYxzt0yAp0l+NZKfnq9bhxh+VG6Xi2nNQnquh4ahXZyut3RDdphgXI+xlkmWXqZNgn/TgZxURrBioXZnZIt0hp55kZyFnJthbH5nLZyMZJCVoVl1n61uaphhb1xwgX6wgXeBRy5XdkmmcotslGBrYIOCUlZkYLOoVWRhhyaIa6WijQF+maBmc2aKh6iVrGlSVLV6k9OBn5A0jqKQTz6dfmexlatufnvSmHaoTXpwuzukJU/7fbaJCmSkfXaOm9uciaZ1u1t+ZSxubrZ0vz1uXV91VbjA1GKUWEV9qFNnpXpwc0xfN62HHbJabiSbOJdQeHZDSlychYosVppDe42HYatuGdJXmaFZAWRAsIiromhJ0IlOpJdMVCtvkuGrj2XUk8N6TkRTcHKY3ed6j510wGWUerrNlhRgTKd3/7GN6DzlqYBpq0YwmSG9ZXGmjHBsUOQ/UNB/GlahkmtoZ+Feps5gf0dsi3NTYF2qiaTGdlZ0kXwQW1tlqZp70aFYbYp4wogdyr6LMx5iksSii6SrlUaoD1DIz1tyM29ZTol7lIGAKUSaXLWUgb2ho6KWV32BWcCZfnjFhW9mW1WvoWqank5tSl1+8U5sl25dkYWSpdmFmL1vfTmffiO/W3h9skyavmuKiWW/i3ltUmp+mGyEy4NZzc2Ir1xOgMRruaWccXlxmeF2YWiL/37KPVBQMoozvpLGqL5uVmGXbdOokLBRuWD7p3hMSo9lYv++fnKoioxuSI+GjYY/fVRyla2NolhrWoyckJCkf3ujaGw+lmOMOzPJNT6TjyZ+sY+Al2VSe5U7ZJJtbZ63SIlbrpaQfWQuonNtcUmksHtLLZ1ROKzGfrlHa4vL7UqYrLg26LyMJHF4gTwlqmqOVl9WrnNOkoDqQt9xXC57zMNpxFxiZFmnar0tt0WzjVyRhIfjnRfDVoSojmudgHeBDFV36XGENV2eyYgcd6xLvpyvTcy+YpxwnXdKhgsse65EJnqYSd+EwHche3+dk19AjTNsoFVsn3kzaoaUrHWxAVhHTNB6uIp5ok6CjgW1oWTiRa6JYGCzVnk3fNF1Yrhrm5nSk2qBSttUlHRBOa+fp4iS12yscJ1xU9NCXaarmWJTbVKCa7ZyYcJpdxmBp898iqmx0pw8+HSdAXCeRpZqiA0wqLZ2Otxtexd0tHF0eEVog32+THwuU5tfLfXcdWvFwH6Sb7Klp6s0YVtibMKY5YBglIdoqX+U5aD0RFhYhqmFTMdRqMOsN1vAkIOXfz6kp6mWpe5ooqVPUSJC4J9sulFwaXdkmXZgmkWUdmTHImZ8mnkBh2zUio+MjAdDN057iAdUhHtyvFhc1F5eh2GDn1N7OY6iGqCImmeEU3qFuzBPyoK9dLqBJFUTtCk52WWCqS5Xip+FbaKil4SkU2uOknV6yZpfa52xVZte/3SOmZOZNKiieJKCbISghG2YZqESbaWml1mhm3F0bZKQd4/AfMClYnXHO6C2lnl6OVJ2YVmfi5KhbJafdnCacGCYtKF/m15nYnNHqytOa4Rvr5Grg2ZniEeSyuNBgYHNnFCccolbUIamxYN6ZNdBfniBIGNiaomFhW+BbbyIZgh5VtO6d2l4olS/l8ysb3aScKtuQq1/Go54LK3HsHmTeoZcm6pHuuZ+R4pTkIifggFDNHqYWZmQosRVfattj290pU5vWJRyvYW+amGPfIRzbDqrpK2g0n+iL82iLIKxZmqbfW6Yen1eba/po595pb+fmaUwxZlkek3ha5z+gjm3dZKM/7CI1HzDp5yRlYWcU4q1v3mngSYuhkpg0ZlZdySKbmPMO3KDgG9+xJ//g6woUEkXX2vek6uZkyx3pb5qlH+Cx0mstmd/lL9fOielWbNLUsCE1qKFnooiqJVGdspGi4B/m6RUk2uYYshTjWfelppcAXRml3NenLIbfGO2RqJ7bYtzpnRjRpeLuKCQjp3KvWmck6jFU0WCznSSoEqCU8ZpOsLIRna3jGW8ZsyMj249iGJ/gEmqZ52ni6OdjXJ6cHGAjKCcVnN7l11klK1bgkzBW4W8YWiRg6yfebdhcECBojqAvHiWQwdXlZ62aNJDsTWcg413koORyJ2nlFeOW4W/9v9IZZJSinH8U86JXp5uW3lOlD84G7hTLFq4fzecyI+LppdRreFfSXSavK+nVYd/i2oUuDp5pouEq6H2kLKagYImaYR7iMreg1SXgEHTdDvHj4uZTXM1MYGZclDLKHNwevyRxXJodIJ0l1mCZNbBkYBrU4G1sHWCQ0SYsGlSdagcS4XlNMVlgWRtiqpEiY6inlh9mG8+L5GWNOx0gcE0iqu1XcXDUAE/k36Cn6ojl11bm7tTtJepbCNsVlZnZD6AeYvPZ3qYfRsMS5+RdHIWT3t2bJjVi5SJQzVxsXBhbGpjjzqAtotRp1dgnVnjw71w1VlJVaZytnJzzLd8o4R7hE7TkJeid/a7gq/AUlWav2acgsXBWIWJvYZrJUgwqo3FTaSCQGK4kSZlj/NqvVZmUTKSYIdvRZt4Y7uroYWThnqzfr99U3K+MSB4V9qTocJbeaH5pj6Dw4bBxr93pmnChgGYRn0uI6eXmJt5OsBrnFpjrKx2pElPrndnk41Rl1Klxt+kQoFNr0GCUP/IqJueaNiRTbF7LMB/jomdSyllwumutI2oZqQ/F4IupF6+aoqsLo5g65RwUJl8wbmaVVqUbOJDtrVoj3e9YCaZWW2RnB21j8ttwlVugWqkjnLpoKl9d+OCo4gfiphLdndAn+jMT15LjHnPQoxvlrVqhYOxk4Wup5mtoTvha7dqt3lIirORl2p7l1VskqRWgn1tf1ClVEvIm2xt0KxJM2tzppZMgJNmkGqMRTZ8O3V2iF1XYotEiGyUjlxiYJaBYbOPw6a4MraTqKSZlZGFuXuyOEd3onQBnM9rmGiI0otZZ0rCf5KzSyeMhlWNRMUuwoyKQ5FnsobAqGVpWaecgkH5Z3nux2V8qIJ7RgSnS2qadGhgZ38jc7ZgLG+/0Z9lfaWMj35EdmY7XLKIUglshYzRrTE7nsRCWkiMhHBMeXYyraD/OYcZYbloWkMXp6vdsdKzz3uRh4TFT5Z1Fnl3n7OrQLq5nE5aYZqejmKCckpuho6ZeIyRYsxbodedsYjASq2NgNlhW6hbo6JahoWXc62ahmx2g4Q+kZBwWJmFg3tBbKDLTK44MlBiqE+Am6hia7aAkd9KeGiSitpSaXVsUmW0X2G3hYaChaqiiJa1aICdppd+Sk6hi/+SetpHwglRmsc4Z2OKL3V+jKVimItKfbtlU5u2oZUSaIN4hId1f3eVxlDAQVN6cM5yWkOlmYdZcaazyk1XbGZeeNiM/+BDk3m6iMxCjEpfuXiniV2RVL+dcoRpx19Mb5i4WXCgg9wbXCBMjFNmMixZTJQ3fbH31257gleWaYq6nnO5tpA5YVQ9lJX/VZqESZCEFKSKdVyGrnDGVouuXILo45e/fW6rhIWjbKV7iE00tG2pUwyOkHixsaSxM7VZPnJNloOsg3ZuHKaDppNWckVeX4Ygb2VXgKJzgmJxUcxdnMBpeY6fW6heYqOPnF9wpq2quYaffZiosJSCfoF+fpSxYKaBVLOavW2LZsVlYWkZRHZfeHiog3luvJKBWnR1k7D/SKRksoybcNCBYIugdqJ1fr5hW6uiU7RuQmRko5BjvuxwZK2DXq9NnICcaJKaSWJ/4KWMideNfKWdvVuZTStBdM1Yl2ShdFqJmnmKc4KUwGhlXpDheHCYu3mVGYBtkpWWiX5TxoP/oJWKuoyCj6tclpBpnpurfpOtfGtTZbK0tolxaYiJmL6NwpepkLxqwX98oINEq6GSYoebU16FkFeDkD1m12xxnHipec16M1FEbGFnZoeQf3ClmpZWmH5+c5t3VVhZUYacQmVxcb12XbCnwH+Fh3xaaaZnd4dZoJlTm6udgnZj6JliQmyyR8OSe1WXZ5efbYCniY2tXKI3SU+ctGghhaeZoLuTfZNYkEKRdWKaMyV/hpeiTW8bZIe0kLBocWi/rKGFqLh2XlKeTj9uXpBpnYpvXn9HuWEviGteOR+LepGdWS11VI5GfYclf4pcIa0Bu0uVdLK/lXbIgXaJb4+EtI6mp2tqguCRQ9CVb6Jom4mYy0fBgYxqnFWXuuSIYJo2tpmOeIuNyn+HSddpkIdQbIrscEShbG9KiHtzso2Ne613RoKBmI+rSAF+Tm9cf4KBOXc4dJV4ZINhcj6LapVUg2Gomk6HZVt8fFyvpLWIZXOqvJaogIrDdYhOj5mwmHFmXbSwOqpY8I6dV0SGUVxzaqKLfVyEjWOVj6OBz1xJdmRto6lFm8b/jJOJ43lthH9w03VkwV+LeG+fTauapH+NcICmqk6dtJRnKpReUmmSW0e2kwJ3dmVNim1yTX87qlF7T3SAI4s8OH1kaXfVcX2GX74xe3ZCV7VHp4ic34adkjRihjTDm3mSnLIsTXrsP0idw4B36Lh9X2V5Zbjam2ijOFGh2qbQzHmTeUuv5tOVPhGsd8LZZzaENMmpH192UCfgeFbaJqGB/5vNfyaKdLC3oXo8CDmIbNi3Wphlr56QpbOaiYIcrppxSWJIkbDAYYEVsGJz9cteQCmlVJSgZdKgL8u2yESoSdCGcouZP3JbTVmggqSq6K82uLxygp23b5emjeGQe/6mcnF3mqV0c3BnT+eYAWSCV1+DZW1h1qhIL86BbW9ZgYuAe2idmCJon8FeXmxzgPLVe2+RcJhSg0qS2jloqjKw0FiHjsPVn2NrKIuOm3zNpGZjDoYwiKa/j5U3jvLjepGDj123u9afgcm+oJdhpml+z6SXPoj/dKOzpXw72D2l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dHdXdZ08eYVvj1RbZ4eIgnZ4WTJXgNmnnq5kvHESZXgno3xJZWZin15hmpeHrZfN/YHDjmx5QKMm98fWssqJbbC9isBfrZR1VpKKqVZ6fi5NTnikXmVy2TCbg6NUabOhNq2stZFUAXFriDQzJ4S7vz6Mbsqgl4uKoVffTWqqPz1wS3xor7KkzqqYh6Kjc8mGPVivgJmDwYVooGdqnVuZV37LoXN4qpWbWrd2kIDcvVrPa8OnkFc6iRBah6alRFurj6FKlLqMgph6d+qOTMueVGV+Zpubfp9/hW+Vh4h1nXBir3Nqgj01ZsRxyY+IfGh8cm8yb2KQcp57qVlekIlPY39lf2eXYmKS/1hom2F4YZRZhIlPnGp0d596i2iqlaVOgZ+OmpCRY3tHgI9fckyTh4OVqpR3fYl9jIqCcH+Gaox0lYaHp3i7e6aam3e0i4KIZaOzb2ZnbL4br3hqhVxYWY6SkqjD/5M8fHiUkKtnVjxKsc6PWXRMUNpIUnKNVVyHfYuLm7lOV8VSToZbz1pSopphbYWOcdGVbHqInHGedqSljZqNF3Sok11yia+ShZSHR2Z9i4mSgpevwJJig2KdpWhTrqCRgFaIrJxdnpN1pIdrXq99U51Bmv94U207PE2WdYEssqaiLUjVpGLCmI5MVV6wNDiTcpnNnrxYk2OBkumZjX1rX2Wuk4x0Uo9CZ0iLWESwkqasg4w6WHicYdJLUWw2jpWckmi5f1aKs4J+fU9aZ5ycTQt9iihtjUiJhWF0j1d/1W6ciH9iYcmSzWhvu2mhaFifdWmToGByeUe4fUC8VGSlY8ZqQZCBf7N5ZICBdaFkQV2rV0E/ooKobWQ+lLSttf+8XnVcv1Nr4GikRZfjy5VyjIh+bFtiiLKVaUuFpxlgu4NujnePlkuAmUirpYSKl4VluXM8jKRrnK+bl4ByuGqfmKdxdISPl2zi6Y3Ah4yAa5OOgnVVgOOT2q1+g7RLr3dFlWn/sXWmx2lnFm19tig2nJeqiy+JWXZOOVqzFHeQkKaPTpWJiYehuFh6eXLOpkmkcoq8dVmndJOtVM59gWpuomkccUtjfk2hTklZR16oa38ipTcrlgkagr+Iu45+jTyqmHLd3Hlsd6D2bFSYnVx00UUlcWR1qGfix1fxnp56nVZtd2fFdaJRZGyvTGezXVlKe59/amwwhlJpqNq4cIcuhpFviHNTTZFxMnKJZtjJUU9qwkp5o0Q/bslnnJE6Z2Yzu1J3oldPTjtkaIyusMNtToeguaEegU+v/4zNhm/XlJqVoHyHMkOdfkmecX5gApqVW45mt2tmQo1bc09Qd5JrxXGMaoeHd4V/d52+WG46aYBulWjBgn6tkKGMbo1fq3qZa2tf5Zy2km2jdnppxIW+oC1ep3mEhnGTgntQtSyX/UnIa45Ro3lkfHBtt4phZZhukXpERY66aGDCwzhzfQGGTk6ROll/yHw9jmRZXGMub4ZskVp6m1SJUcK6mYSuRouNW7ueqGt0SLSkcLkWVmyapnaohmFMozd5x1ojOHEidXZtf3XBeH+OuHeVcGepdWgvam6LWoeFVVF4nql2m06biF20yEpCk71rhal0b3FfgpeCimN7ebc6jV2YAYiQjKqUfHKQzp5yKXfCzSeEgIyp/1VujGhMxDqyUGyMWHqtrqxgdkynxnTFfJCdinm3imZFv1JkhdKZqYWifJJBx46AaWSGVL6IUX+Ut014dodqaTF1oJ5BbYqWiDWSKMKZnnane5mAm3h3iVmAK7uGg6N/h6A3eVhfVeqIYXg1GJ+IR82zknmujGVvPsSbmnC+rqdp2JRwcpNkyaSTcmLcPLOnSZVho1a7mnFcmqiCPZVZdG7Jo4OXYnydhIaBoYBmjHiViZyhL6OrvJqJY3IaTq6KS7J2oR9gKHR7XltooE2vj6GXYbCaxk99xW6tQz9lYoFMYqJvZT5RaHhjAVylXHiwx7llr5RoUjkvG71XomLUNW8pkFkWY5FZbHUvn2NnXF1tgymIcChTWpByfT+DcRHXpWWPrZdvgHqvbQ/qKHVaJmWHeKingFSAfI21p+OEi7/qnWaUV4+D06ZjNpR1mUBfHoGpUINYZKeoJyYXeGByWlBum7w4cCZubQF4+0ZO8kODnnJ2ejHYDjtNRI1LfJ1uVoCIdWuYhHZev5CYmoNJYxtWt3HUuyUuTEdw52WIjE/Dckd8Y2WAUHFwoSJzXaqpplyFlUqoy1tXVkdcYrmOZm2kU3WViRl9dD2diYB3eTWVIgEoSXWXQHW3YW28ZVOBj4CYZG8mVUW0fJTELkp8dk6sNqePbHqKGkxgVrA3XZFX6ajGwpBWkJdqhX6XjX66jWI6gVBsly9Wvo6DtaxOSExbbaRtTpBdQi5beIyaf4CNAYNOgGpntepDk1O+p5GJk6VlkYaevKF3SWljjXGCZEGcdHuagXJufllcY56qTrNPjDp3pygyntW5iO6FnVtZaXGBSkHIfpgyTGqHk2Q5oEErt2vSbJpUjl9DbnWVmnKrjv9tQYOKdIp4bKiKRUGHiZ0zXoQwyLpkpKdxcHZ0XZVdfHx+a2ZMlI6AYKN5kD9Vma5ncH1tgkigX7N2xH6LlfSrlI2oqm90sZpnbphBVXeSg0iRdICKXs61HYKOVnUItlVqSb+hgVWbhFtwDpKsg7xts6qmlU6HbuUHg6e/EofigU9kvDKCV39+k0xX/562vJ5oxrhxIYXZYDeHMkZpm6iJuJmHauNyTcKsYbq7TXLKjcgjaXVdk7eODYSDuGGTVZFjBpUKy6opj2CtiGK1Oy1ROYN1Morpn0NZ0Hj3Yo87uIBUOdlOLUlzXpulkqqWNU55y2BMfrOav9jdhzGh7/t1dmVkvXPIiuq4nycPioaneKXHmsV7ldwamGtQnnalwZhywu56fmc7nG/HcWF9fz3YsILQR41bSp1+lVlY25pqtGR7a2rsZHWUjmd1p5E1TFOGTZlZqkWKepZiXAFQtXpPYryKOamoWXOYYXxZH35spWJkXM+Ngn6CXZ+9fGzRe0KOZ6SmeZl2vmGDtHyr/3mzt0KNlT5pbHOUUYlu1T98qnoyTTehzZxt3WP7naYktKK9lYKaXnZ1Ub54Iq4sOJ6MjW5ez9p2jGRinpFsnKVeVGfdj5c9V56OaY7uqZ5fm4SipmIuxYJ5acxJisRouLCKdYamSndkMmuCiKaAQm9u1nWbx7CUVWRFa9FvVGbGb5xWyH5JNG5Sl2WNem+UmIdSI5A7aphVSL59tKCehXJ/ZHmevk9xkUqVSlqeNJZ9hJVUkViYWqGvfpCBn7+IWW+Epa2Gb6Ttp2b/Y1mFZYaYnVRng3N4KJBknWBzTT+UWXxWiGMka5BMl4Bir4R2qvV1ZrxQkIeKhiK+b2SYUYiodH+VhrXQZJNfSMjCsIVLPG2Xlk264k+fm0xaZVi1iFZzlo2PtYZb1HNri26Yd5J1iJZ+oBOluYq3UIbBYmyAd2SbbqdYd3+Xodo/t0RhAa1TlYKx4IlecGmWJ1otwpeAUsXso1SZH9ozlWmel3x8fopxlJkVbYqKRcCqmtK4mam9jY9ejXlEi8AyiJ14QHGapoR0OXllxFmQd5RVjqFhpZ/EpS6fLJN7h7KbMU2tf2dZn2dSPnplduxZgXpilFSTunpNcwGMc64vWHzCuZxhVtOZeZFaXzlRrzXOUIRaUKhMRMW0aUQ2woKkmY2qq46bbKrCbm2GcJO4Z8RwjjmMfJR+GauGcGpklKhPtgyHgSxxbcptfM2Fi8KnGDlVrtl5VrO1S5CtNwK1dR+cx0SQeIC1MFSvk5ir3G1zRFlzi15+aaLOnwFXkoe9wIwgmlc+3rNaYMA/fURuTGG3jHleXWqXc2C/oMSsdr1TrIaagZ1f2m6joqdrJ6vVWXR8L1M9XK+4zSNubDCIXLh2/25honJwV9l8s4uxJYm5X2h8v5CClQVfJJg3QFQsW3uV0G9VlEsTWJNxkMSpPKEtnm6miHCdgX8bYZfKc4+nV3pevgiUurFGsHFQNmjN1oFqbjTYYMSphXIagZk1K9CSy5VkrXGRTKHMdHCo/5SXg6jxKXdbvb+Ij2l+xoKnYJC9cou+dYigSnWDgz5Kd3l34Jtog3SdnIrCXYqMe5JEsW9IfapyiYFbdU2soDtxFYSJzYgPTLNXnh8p5Y9Cc6kbTopCQDhthHZrlXh7aL9PgDznuV6Yuk6foH6rZfBotLgvLZ5aAZ5NYIGUaIOcKKtdKmm6uHpnloGGe3DpcWpqVHwglnWVVanHTsOVGLJiG5Jxx7+d4YqFttqxYkVLXU0yOEC4R56osK1uK1ZgYkJFYXHJoQ6VrFzCnES2kjGMYakpgDueiI+PF3V3TIiSbLMfr5V0c2EZHacSVHwBu3p9jWxZmWGUeo83oo+Ca2kwV3kYcixebclSnqi1uJR4r6uEtWy7lmSKX6yTIoXMiWl6nKx3QyvUqG+BSrOBp5tqcMebly3rjmyUp160i4SAQIBSnX1kes5MoqJBY1hldR08gnGlhbqpmXpOaYiDishmUVmRUoKOp918Ad5iroddgWa93W5OmadyZyGME6nzocApQXxslb6YTnrZJJUtbTuyCZo8sDagxYGcnI+MhIyQY7BlQWTAkqGK1HFojH6sVsS2eJBWJKBZe2hcQE1AjRsvOYK4vbWetXOFFH5IrrNyQERZWmnmblxYMsBij2nmjXDNfqmFLHxIZwFNQpLxdy5t6GmIgI+9lIh7eG6dWaCVa2OvmClvuYZlVYqlgJlOq6qrmW5aQYmAg4SPx+hVZcE7sXWXEcSKZj5RaUqYdpKYkruhkK14d1JQhLpzdLPghWtgKjSLicThfpOkreN9g6STgohjcY5bcpNspF9o7JF+mM2X4KlTNqyBhnoBm3SvsIrQXlRZnoxaRphVrUZTiNeMvuzIlX59X1AbIXRwbbGQjaKZo7OHwqBZ9GVhT39GsLcMpmS4ocCSPVp2nTm352x8iDiEZG1HdpZSvn1TrJLwd0BpaH+VuGORdX1SfFCCgHszQ02Ej45wo7p2ja6M3WZgxXdfIKJ6UpGrrg26rpdKen5vgKF4fsbXZHpava+GQl2CUwGgsJKTrO5zjMWjbZpsV2WkT1yLVm+XTEzlyOQ3bjjPZ2eOL1mALHuWhVndxERyYJKe4UtvgK2DjIGZqfSgg0/Wv6NvpaZ8bR0rcleDp8Bwo5GQlnihplmCaJJvi1gqy4OAdDMukJFbdlVrcWiTdM1iWmfPO1WsnUdVl5xp3nZynrJlRXw548dWT3idU2d0a9fIlMFcaFXYbv9aaj+DglNhue9belJXhIA+anzvoaWpfV9ao59iXR6dWIaBVFWJdBDAkYiGq2iZ15urVaFrSW6ck6Kn34RhnqSupFxcfEiydf96cXFol4RLdjhSXnRtbF81MkVztndcgZxWai9copJpmMyw1qCiw59AI6GFWZChoUa7m8msYjja4F+3nFVzh3dSEFlzVYs6P1iTZrZ0cWaiKV+GcGU5jGZgWFBmZ+hbuV1SehiTiIbGf26TcbmJZGOVqKNFNYFGe6q6d52knWPDi5CMeIi+mXNXjFiYZZmVYYRpkr5Jn4qjbHechXxIg39nqnuIWXLPcEdIZK5csZxtcmCVcHOjVXytZGNlY0qeP5pbIZt2ScL/f1Dax0Zpp20trdqMqZ9WTPmDf4BkeH9ieFhrk4lvZcDTRsegqZKMLnibUm4qs2yie4xZkkqV08vaYD913ceU6u9L01yij6mwxM3Dif+kZJuPkN9khWx/nJxrXLWLeJuyMIlqhEugjHyQTEGnZ/KiXqxinax1PnS6fmmITZOYh2PBfpmYynleaziHoORCnZguSt+0XUKToY6oClGMc4jEgrlYv0g1iIubc4aqeKR4icB4B4SOf46TcrQ5nvuJ5GV+AXdJdVIskqBo/F2ckU5vnFWKkJs3z6FdXTukqnY6h06xnp01E4Gdr2GDE5qJm7R2k5VgFPZzYYVhbxieiXAwpKqGq2KRikh0q8ttx5mgQ3KHvplgYYtjpbUsdoNspkoZfHtf557fuGBfvoQwuteOMuBwXp67eW+Fvn+xhqKIgEVjMthVk1x9iFt3bnYfhm9ux20xgGMjfL5UnkhovVJcwO+wIziKFphQn1S7V4CoeFKlp1JlYxphlZ6akYNw0p1CmH+BuYqOiECEtJlWZAFxYJxsldTR1yhWrVpOhHmHrtOjsF2ZOs2Ehn53X1tvmRaUkLu2pOt5zH/t+JhJNM1is2x0eJSgW3l1ZGeJebfydNzdTjx6ToEX3HRpTKp5yOZlWnzJIl9wsI5hkkYVosCRAYo1eatjrp5/pkJmqk5BeV2ST2rnne2vMXNDl41dp3KXkLeukEc5hBR/bnV32w2HmYCwGsq3g4aDaXOAZ5mml4rRYIaRpVOqpTOAfKJNdip8iXDu4JNOapfSyGZsCf2BiSmIoXv/0NCSkdDDImW+953FZ6eciHcFbIN225Svw3d0ZsN+cUmMlaG/SKl/5fF7fGgxo5iNl2GuLV87k3C6RKOAy2udRjU9ZHpmlsWVx7bJZg9y/mjiX2h2dyUZgqVNk2nSgJRseHZ/q1+Hlouh0Faj4MPBsmykIpw+USZ9N+ZSj3GwSpRVil6FpIl5fP9ghXxHNHlIKHRnULh+aXpclRaKTo2ihItlprtNu5RAgCeSbppdaZNXgIJ5gbOUrZg/g5hmbzO2eXlNjVVsirWndK+oGCtnaK+hEWZKZlBtXjB14tlj8a14nji4s0lWEGWKdoImqJpvrXicy5PGZIhpu7EhoI2Msyleb22LUM2SbWZLPWd+caCEYnKhfYFsZ69h/4+Cx2thkUt3OI55P6tWkqWNU5dvOWqGkLGOgxTDe66QiYSfeT1hp2V2r4iJOhiYWlO5l1+pd7uYbZbZ2m6Gcp+hxn82m2VIZK6DqVJitLOSf0gpbD5timBIj3alNZBxJyzTglJLbLQBnkNrolm5cmzQYjqt2SqPWzF7WSm2mgy0kIxXY7l2lHE4vWjKosnGmztKaF5RrpXduGx3c7acVceTzq9IqlRb0ZRqzKI8hqhtFn2DBKmY7TBxe2Vce10Tl796QGYdbHFBSamIGt66bVq2QTgPh1dRjYhErb//a2OPqzvBWKmVuVd2YzSjpKKbo1aWWW69JKluyZ2Qf5mWkH7vqpXAhZxVfGlTRWiBRG6XlXJga6S0Z2LBfDllhzaDcI2HkXBr24tFp6dElpdweru7fGZ3RT2wfm26xmJLoX2ag7RXfYUFiYCbuai5rXKvhkqArXeH1XGjlkdQikaBxkhslZS4ckevwJZud4lqjzyPt24BxVxqnVl8gTerc5dJfX5IODqR2JA7eEWQLI5fb3lHtcg3nMNtVE2MinqPr0hZeaM5XFc/soKAcFabfW16pEz8e6FRjdtSf0Sab41Us0rWgWF1SaRbZ4ItbVqPepNCad2Ss154q3XCd05WiJWeMHKRg3mxSU1mhGOrn2+oq5aSgId0mIydgW6WrY2lYV6Jfztxs5h7ZISsj2Svg0eFYkVYnYpza7ZVU4VpiqeEXF91XXmfpGm5sZdpaV8sht6Tfn9puKB3KAF7lK+Sj6Jaa4SCaEZFcLysdH/ukbN1R3yMq5KZG4hWsnHDZ1WSRS2KxA1uFoJWrRp5SHplr5F67nu+oZaGkOZWXku4c3J/i8mGpoOFqEx7b3Cfbc+tpHbcu7OPxU5kU5fMX8LTi3dtoHlClpmJcZZwNm+zLWYQgomfUVp8WmdanYVpoKsBeqh6mp4uRV6hZBH/WcVki4yYXWCAQ2yOnUKax355VXrDxXzMoFeCaXR2eVGYfIZ8f8huk65TbKGsjWW8hjuGPnlmJ6tKeckgeWmYJGjgc39cc5NrYGBYQFwRaIxse49ogHN1bJaliHe4jrGelJFiq6aAR4d0S8abLM9LcTJ9WJ2kdz19bG2dYXKAqIMuopKDeGbSYKhsaYdYqq9YSlqndXyGcJuAiIqbZX1WeVx2VrGEpaWOgWWJVYl0tXx5Vol+UJR6o6Nwk2uF/3RgpVhag36RZIRdk21qfzZqlY1hkFePea1jQ7V2dIyW6Icwh4N4pEM4cnWLjlxvi4ZPeWVbpXt5fXu/jmVqg4M/ZpV2l7p6eF0BgVd6QlyJVpBrZXFMXWNtwZCHcau0Wj/GQqOMpIOScVWLf0VIjoCLPTuvVXCElKlge0mBTj5zxJuTj3p1W0RSk4Oqg3vJTHKpZ0+BU464QBKLZ1tr7XvAtIPBxp2Cu4ScjohpWkmSwY43pUguOD6ri6xgaKmBp6zfCHycT1ZufkouU5pBjIuchZholrAbTYmvXpW7jzLzwLyId3tbWsGvSmFhX5t3oVxvjrXMZp//jal2qZVhZdp9a5l8hm4+jnRpvHvriIiChIRTiZJ7VmJOb32ZsVaPW2xgeWGkhocqRpZrZ8Dkaa1tYaJ6VM1msbtwXn2HN12Ek+pbuZ2PZqqzloymTmVxaWRDaYODj4qbXZFgfm1crkUjfGZ2bVY1g49Lgl4slYiix52Bi6Jaf2c6pIdlq2O6llhif/9VZJmbPZteu05ld5vNR8a7exg1PFNmP5iqfbeCl1dzZLR9iLzfe4RvWLxqyiaMaXmMzm55epmIaneafGdXgG+XVKVvhqW6Wk+Nul1+Z7MBnkVlsaxfQz1ddoF0w59ZTGheh15zaMBIsiPHb1p/qV9xfIm/vXlyttSiga5i1JqHH4+IZihcQVQ/XVOEc3LGb4y8v3qFR6+2oYBsi62O5KJJkbykd2p9lkNfaX2QKVOHaXh2W2Sqx1aCe1hHpK6uTbNat3LdZ6eiiYZftI+OXT7eYYx6jVB/kbyPbJb/K4TAW8N2scq5mY+CPHC2dnl5RmZ4heuBhputklxsPlU5rMCviUVzXdG4Y5tdSpgggcBKLnKotY2jSXM+SX2+TF1xlph0mVsdXYWih163o8JVR7Vqj3d9O6WmpS9D725vugGAg25jz8VNVXVee+rNVHFGi82jfG1cha7ktnvkiC3qIISVdGGaplEeXaWNZ61jdbdXkYx4ec+jsH1DYbReg4ydlXDefyE33rGtY47PioWETaJ24Z/ohIiZyUttbFNgjy9Nf9SZZiuUwWF7xIrZuVp1kaiWWbh23JucjI1wtHeGpsNtjrN93P/ETopTVcSBQIQ/cHpQob2ocXSCvo6Mc1a0gVk/qC1Ob7hVUIZ6LFtQ1H7NtneDiVqVmaOYjbjAm305p6GPyISdW5Kbd25wXLtno3tTlo84S36InVlKL3mPeHk5iZOoxl8pf1KLVk6NYGTmcTmNyHrqYqWOwM9rboJOX5UqZ5vQVHSZjoJ6qnSIYkRj0Dd/pSW1i4+skCp0n52OZ5Gx/5dufK5weX9ZN3yZnnnRi8iQX59gvFVzioU7rV25ZqmDUMGvUpitSb7NSKeJrG+oenKllqiUEoRTcXmJUVZTvt66vTKZaklUnXarwHxTa5B7ILSGXyjUtl4JtlyaZnlZrJVjc8Cpd2qvcMKHYnaGlYuJcLSbmt+xY5E+wmNnqIUfgqPpAZJDw4GVaXZ/jn1C05VFrnLFjX+YiFfN2JKikIyNjdyESmO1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fFGcfGGFqHFmga2Zo/9ks31uZGhenIG0U3yx2K+Na5m4qEyBXpxzXWtofkqR21XYX2J/VXyjnJqQQqFzooN2hrGid2WUm5WGd3Zug21wiGp3p2ABhKJ1eJRnXtmCiW1sfqSso1hYfLBKnKK6Wl5nanN9eIFqd2qYpMaLpHl/hXGBoUBiqGJmZVh/p492x1iXcGl+hHyPrLxrVZ+rioiUi5NniU5AdqNyX1QvwJiVy6OpgmksqWyMkIRuOreVcnS1bI5TZqpc05tzkl5Qo3Z1lnOEbVaqeYxtZl2AQV6kknFmZoPX2T5MvFRkbLFyiFp3VV40rV1wgoxVR2PCunCHhH9lZUysiHCAkYhhwoiAroqPqMRslf+wQYuYh3dYYzavXoJmjGZTQ13GM4RNeHliuYeMWL1Rw4KTkbB4RZuigkFrS7BhNU+FR2XTfVlXnWBjcm6Ip6OaQMU9daU4amuUx2erbtCaiFNqpoxpoq0nsm1jbKSap5dIhnjJUIGBopnSznuQeY971pCsAYCPcVO8YXotLaNYNpU4mogdYk7eUZSHN4OAdquStIWesHixblpSkWeVom56jMeMdV+CXm//i5CyfWipdIZ2WIXhlx5bb3WmTlm0YGoZpodcdZagWqZ6j1i2a3zAiLtQt1qEnnJ2dnhkyL5FQ2FwW1CinJSctG5bEmR4aopijpx3M57AS42ASXN6oGCGK2xlnUKaNq8/OpSbiY/HppaYxYR+XXWwQmOPis4zx6euq/CJeniwnP+EdIhqi79zfLV1UHm1fo6e1lqAqTi1h6h/cl9Fcqxvg4isZo7vnYGWpJSIa5tsVGmhT5DVrWiQRolSfoKQgZZrgGTij32jylxGhCNZVkCCw6tFoJayktpIqny6ciedp4OgdZSNgU2DjZBqbZZxVnN+p6SLOHC+Oc1avXN+eoHX/Zl+hHd6g7CI01GrdqhwYXNjdljFi1WeX9XKmG6aZqPUZGiEn5Q+ipXDUH+K0VWZiF1nhv9lfnWWruLGzC47jWKoojGCtotcdao6bp56imB6YZFkP2uzXFaFT2LCWYdbkHFZzqmjiaKh3bWY5YRxBqJfFYAPvK+iaVibsYRSs2Faqj5q1qSZjIJriM1jV3xkb7lJbMeUxUZsqpYhgxhhptSRO6OTqMHchaZplWCfPKCdg2KbUszZ4DSKOctRx116ioObe4gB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jF9yspBJrn5hd4twy2yKdo6KbLx0rZqNVXp/pGp6l36wYnqjrWFgJ4x/kIiRnl6UoHKDhEFqg0hbiZiqnnKYe5qpo1WQR5eUZqRke4lnoVtxbI9WvGJpoXZVqLWji5SBnnpuTnlrYHZJf4KJYZGmhpM0bL2rjEL/spJ7YmmKZapGj2iEUZPGgHZCWVWVZ/92dHqdYFabkUFpmXCHhXVz5qKUkHeAcJF3lnWeW5GgeYaJh3+gVrOcZ5VlYW6QvXZXs5ZLqlZznXhzw16RVHWTAWxYkaKGaH1ZdId8cJiNhZWRfW9dQYqHm5iFkURgf2qKYZg5UpWAT7l2pVupXGKPfmuMnXN2TmJPlWyGZZtwgo/jcHu3W3GbhXOagXinqIqCemSbdqx6a2ydh0CSpY9mvKORZBaSkzxMe4lmU+uzKHNkw61of5iewWurAYl/o47lkJCag2SMbptqeWlRbYWBjniccdFzjG2VcYNZaW2Iq8Fat4yWfpdRr41tS4R7sXSTWJTEgm56gqCZaeyuS1NVZHS0qYCFgaK3oah/q1pqncJmQ4BfWlbHRoBfnW9ZlrFtV4qZe3ZzjYaUbZhWYv9Qj8eIU1dVd6abeGlTgHalVZODe5ddi2OYpEWMcHw+ipOSpqWHkmJlc3Sph45kZ4Nks5IqbIlkoV6BS3qBbnp7b6ZErHSsgIhbuX6ct6R4V0+rn5Ekq3p4a4gfuqKLj29oG0KsS063WU5ahr9Zl1WXaZAcYR+dkpdeo2i6s31vi4qAb4iBnIqKYE5psnKZSX9pI6bNZZxCiqWE2qYhOXhhypOXRb6Aspuq2qOSeH5yZFh7ik+4mmg1maO8gtCTtn/IL04mx4F+WbHTWIGQ1atWtpb/r4OKRU41eESa5INqaKrtel6lhzlbqG4BpERXJi5/u3HT+2CPgoKIvaCzJG6OglKonGeby4jQfneK6G5EuX4thTvBkdnFzbzCeDkqt8KgX39rVqKLoVv5MsxZwC1KTHS7lJxfb8VKRKJWN398qpJTi95tbxvZfnJj9lhJSu4lbqbQtzKdV3uRSWjBlHFTUVqis3lob4Z7kpdrrqB7L56LeIk5dN2Lb2GejCuRd2FuSpZpTsxtQ3uMJGA17HKGV5OVc6Od5aBvloJCg3uAolZuVVRuo2ewm5JNfyRAT2+FsL2mvET/eWl6WX+xk2yNmYqGZ41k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q6Jw3J2p1ozBocWkgqOkd4LuZtmFvQGjU1qJ1Zo9fVuvsZJOVUyA309FgZi9j3d9qMeTQ2K5Um54eHMxt21nlXtud4ZkZYZaboqLvFsibFV7aUSAfKKmnYhob0C2hJVsoplYh4BTY5pxd6eug3sygYZ7sbC1Q4lirq16ho2LVjNyBYSUVsCbk5eXeH+NrXJgr6iDeoBnrWA0d42Uan2FVoWSc6KIWWpwcqJYinCagXeIhqRzlXlgk0N8h4CJXJ1IepyKfIFgi4xkb5d+lmwnpm2BfnGrTHB/hI16XqZJYKVtYEeneWxrbltcn0h/Po9QkHOkjm5bqXqadVVgd22cVG+RdpV5/12Fim+Ci0asuXE7V198Yb6BUG48ir5xEc1uamCI1k2Gj5Cu/0+NjVF2V4R1Zj1AYJJ4WGiDyJ2iTui+b1eN3pOPxYFKoGiaokaTfo5u+49+mGM9kZ+AfTwXdn29hINjsZptpFNxUUGqU2FublmwqY95e6AMSZeNT4B7lh1VjXKIbp+CcJlW8qNhx7G9pI7EVFWmmMmsnIylbVtp6jyCY54boqCR0IC/cfpRtreudYzaa7FDOjqN55GHhrZlg4d2JoGUqmk2qGGkoUSFtG6qoJKbc2GBbpOiVXGn/4pib4eDZrfLiSXZe7yTp1yGcK4+Y8ePoqq+mZJwYZpuYaSlfjFwkkW6655ewnw/bWqvqXfrp6XORmllaNGrWidlMEKEXTN8VrPRvVhPf8SAmHrRs4QxcKu9cQ1cSqOg23Cyr3JoZH14b2OLqoPvrS/WxFNzdJ5tbW6kbVSIxpSmSXeaOrCQjaV6vlVAoZJkrJ6AeIvYkmc5oKlvHqtRpZ5zC4dv/6+4XJ6QJkhUiqM5S7n/xKcQbzNnopV4uJ9tqz42Z2B8I5ilaGWJMcqdenSkNlsrWXFwWHJMT6NMS1t3jFZuTHbtioR9XaPIfW2JkaVXm3DVYHccjdCH1Kk8drI5k4WnQ5GgbYvvZZJRXUwHhG+ie1CVf7OcPZWWTsBjgnpeeJJmeYHOv4x9aYGxWuyElZGaU4aAt5FHnpOGUGXMkpSSwc+CmamaVj6Op42gb3uBc5yhm2rGdlfOspCgn2tfsYtQbot4qT8jkBVWd/+qSYSUUKVlXqvEW4ZaoLlUtGB8kpKSaWKpmFFRgZmXg0p7T8Jgo82uo2aXrmiFeYFPdDeokGltra5iiI9hfoFWkn/Rl57B/ylZZjWdd1lwYpG3iJLZlXCOZ3jBdY1xf2GAvxdvXMW+jt5FrNF/nUmXlL7IdHpkWkqAPb+npmiDS1vas4J6nYB7HXqyTF6/T8KX4nviimGYYbSwFK4zU9BbW5LBx5ObcImlnfKTxIFvj4aZjh2IsW6Rw5R1foOHUoSIW7OBhiY+hE66VWONfnupZMdmfIamj3xbe2xoccONmIHNDnBXXFdU0oJlmoSVKqCQi2yXS4luiH2ljI/EV4yzacizYdqrr5ZVbZyNc0tpPWq5qIEWG26hmG6ajoTw5HWGV5hdhaszZ1V5L5p4bqX/Zmk4ZZW2V5xLc4xzjraPaSJph7rQ4091iHhPZ9xooEp8SlelbFWNAbs+h1ukkrN7HnaKJRVgqlPCe6V2q1SXvDZ0r2GIg6BVU4EwPHTfQ0WmjJ5RkopuhEFISq2ubUaBYVKdRVO1cYuMZqGUoDVaP2WqwwxQOKWJZjbgmT0SoFsKTn3D32l0b5lQRpZAlgFbVWqId4qAVXKLSciAV0GAc0mzVjt0aa/azEtYr4+oUlB4TXer04OclINJVDGSdGtldZ2inJhpfHiLV4y/pZyPrk+z0EBhlldbb9x4dV9yi3+XsVI1V6t7qFOwmL19sd6GjLOkoIdqoV+lmHegSGeJiWdlnqicgVZSd21+bKoyyaDMf6hipFR6RUqoc6XCsn53qMBsl/Wrr8mq3UwrEHyti6ZSaJm3nP9Pd112ecM+k4vhxzBerpuWrK3WoZg9Trd0dodIQlqmYp8xhHeHUaWT0M6kgpZkSVitnpOZgWGjdWpnY5Z3dG+1wqO4gZqUw6W8TpbLfX6BmYrNl6VAM8RyqV+2LKuVcoOVRsSsq0CldWM6ef+LIneIhZ9JkUZKhdZeR8czs7FQhEuLb3hhdsB600uj3My5ebylpHWLq4+LeVI6g2lRiVJlhKJSW4NuYZFVncGBUVB6hzPJk6uToY6/r1qaN4mAV5GCxYG9XF+HLGRrYrx3mZplgKmIx3CgQnQ3WmmDX6hMTJGeqWWJhV6AoaGyUn9rr5qBdXwaU8zjdX9qym5zfHJiaJ1q/4ZCqmR1mk2dra9ufiGEjZI/cm3liaxXfqZoSqefgX+FTUmQb2G3ma27nWTWlp9alleKgHB9TnBilURJUoqBRU+Xkp6OdaytoHiin4CGdHGlgnO7UXeJnv9qoag6cHtYlaazo3qArZ23WMHMgCSwmmenMWl2eF7JejbBuLCjgIJWh1WgokSHoql8HpGsjWuUSnR5opLPiwuHaXqcWGKNhz1wPneRjXF/V5+3flmGn3FrbEXTYz+GpZlChkatqqJ4q7Zmi2mjnDV6eKgwd2zmnL+aj3KNYm4Bcny0VGlgb16GW5tzaIOwuoWQlI9DzHtWlq5vf0KWZYKMeppXm1R3jUk9rJhksbNNiZiwcm9WckpOmpd2pY/Eg4qSXpOlTUavVCxs6ICPZlelkoG/RlaFi29iYESPlFyixLF5daaPm25jdtd0gp5rZqVde5qGhn9Xm4a/eKBijX+5hEhvq4GE6VhRWJeUkUWKcW/WtYh9qG5fpISQjp0/dUF/wYV5o6NxhXeWiHBcmlAwb8yYaGCamZSQbUpdbI01QWk5bFODdW9NuC2nk7Z1TF/BjEB4g2R7gG6CR7hsAYKqVFo/Q4/IgKCP3XuUVnl8oXiBU0CZVp+Rdo5+oZxXc3ehS4aJiqSWmX16enZwjKCGbI6N/2RzXo5viot2nVSFp5mVY82JsIR5sWpXYH5EcTCPcE6Aj2dwWadzs553eHx/pKRrm2y8e4WuOiNqW5CQgLB3lo5cVHpcnIDGb3PFikabXoZQtIFUjINvbXU4l4BxaKGhRF2LYmtzPYVDkYSFaKKaW6jewHSDkqi4LLKC2HItcCX+I5QqjkOraJqxIu1nmLdtS2hrjcPvWoqGt06OVH5vSD6qbC+ebY1eummKvlWRc4h0nYPfMFuAjXf/2ad/YoN7VbuMbWRAlTjNr6aEgG1CMtWglhdGL1yoYKvSf2GfrJRzZCRaqSm9Yo1jicJcqJNskqBgQqmQg6xQhGmUpsd4oZHGTl58PT+FpFFGb5DGjnqJZmGwWIJZzH88cUGaK708oHFnTJqKl32fZ3trxX9qTFSg/1ltqZsrtjxaVpFmkniAo3eEgo94k3NqTrSggohys1BqaW+McppZYl9KQ5CeRFN7UZefdH+bfxdET17TYLuHbT9mdEJrbGxHPqpry6FnagZurisvm6Fch45yCqFrwrSDkHN0iIWEbj1gb6culkFkrad9knScU6o5e8VwZ4l7WW5fbZ+reOaggwZmmqHYLXxlW8hkZEEvUJ2UZ9qk0XtIR3hTYkNcpMaznDv/jZV+cQJyMXavwoy4kit6ZkqSy0Z5sZxfs3yHcYRltJVOgUVoTrddmn9zgHx012ZFpGp0ip5inpeVeIzLjopnxT14lZVvfr5hOYNtXXOUsHNWbnaVgZtdsnqRk4Vwqv+ImoyxU3SPb36ypp6rgzKqjWBXc6BVPsG2k1xjf26OXnF+hm55XTpgWp1vkqOLhJyUcn9xSICJdbaNQohFlZu4XItuWvGTeKzKc310gpTPs4Nug5Rze8FfkIS3pK5QllhxWX6qq4GtsGxjc0Rnm8lIq3V6zIiEckr/kVCLY4JyZ1qieWmWl1WJi8lw3Z1dOoR8XkecPoKCt3R954VUYK6ZfUWVeGJdtIlfma+VhnNKg3NPrYuKfIy1GDawlWyiqS+zNYmLRbaIkKCRWY5Rlt0+uLCKgtZWa5WdUG2BVGvGUpmIiahinYSVSY6NVEWOgT1CyJ2qo4aCVy9UsM1ucJFFY6O0kX6jIcZl23N0Z35bslt7kUe/b2j/vtk5i3C9Y5OMYn2Eh7OGOjixa1KTs4mNhnCLaGKjmlt+fHKTjJh7WYpfm5GNAYVtlIFVi3RgbYV6tnwyU55YP8lOlLxhm5BxjXFespHCr5h1Qn2pnJ2zmJNCVJ5vZIF3joiAwamHWW5hXkmToazntpbpg0hgQIybaaKYdnF5i12WZl5oe36EtWZYnHiWZYSPv49plZadnCimsG5Xv4QpqXyLk4nPqGqRuwtfXVXcY3m6lZR/vklKAXWBuH6AaolQIFfIrp+FrJOJeonYpMZexjhfeaZ+xmBHPpvPnzt/aV78R6ApbW93PpeAm7dpTe52YYJpckx4naFtodxqijiEV4NiNr2GU3iDrjDNTmPE0o26gHxGo1yEX4fBfJdrWUaWknk/N4JkNIaGl65gmKeMdG5SakFkLHRdAbWqfiqJnWxMdEyBaHWfriiq0LhxbY53eV6ipZ9wl3pqaimaK69acLWOdml1WyZcdKRbeoGqXpG4m4xmXX9ZjYqhg3iJd02Oeq+Ol6KZX42RvGh2W4t6l6aTmmRVxKtFPcV1k5qIr05PhW8oa0e5cXe9eYnTQZWweNWYG4ffV5JxyF/6S4Adr4bIU4Rmm4Gx1VJcaLFmnC8ysxr4bHW5jnqGl1pakss0mnxoVrlGqHjjj2+frZKDASali6pSWmR5NJKahptUMnZFa1jKOTdSrEvMw3OpXK6ODnZndHmej16Jd5Kjjmt2z5vhb417lYRxjVdVgluTqEhoi4BmQkp3O3WFoW2WhF1lXYureXC5fVqTmGi/j4J1eWlzc3SQeXuXeGuRXlqgmU7/VpFSosifcWJhopquiZWRYb2IeotuXYlwh3CEcm+JhU9jk3WAhW/O5HuKiphZfIKAbJZdWLGXjWhroLK7L207KH6SW2qYlmxZl5+sakpDsnbLo4iKwphN43WKl5lWmDTRWYVzvI65qk9ac0BobIR/RkVItqJfuR5kmW9zSGyceKNm/7lFc5Rzi2h0kWU6WJt1j2SRzr9ZUmicIEnAJ2Jap6tMXKhmhmNxgFWZcq1uv3B4wnEBf340b7pbXpS0Ortil4MmuaaciVWRb3Xo1mqUabO5fWujRpDuhit8o6aUgGSifYKYwGJqY8vfecdUisBJQketepaNWKLer0A0gtVnaLZZz3uDxINcwmR019da0q94ypN7v2F5R3jOgKO2U05TdtJqk7FdbKSakpl/doKsbaM0O3HwpmGMlbKsfp58k16UneropX45mFeYZ5jyr4H/PL6PXI6ZfEUeb45xaYJ2Y71rpEaboYBbiDmXtYltsXNWzeCwsYeYPaJhiW1whoYTY4OvcGrMei2tkbKdqVZzW5u0eKBtQIqgVaWxiGenknFhnI8wo2SUV6yFO5TCssGFXxKEWYdmaExgpoqb22s2smCmrj3dbS5OV0uHmdWVc2QBYaKwaYF1hEaJVneeeog8pXJhbWKlZmZujpx0vLeAtFyOtG+ccHl2U3qLqZuviGRSgNJwYIFcaIhhmDiAcGawdZyJknt+aFKOasVFubB9cEtpbllLaoBpgGo2l650m21ykZ2GhYM+oFtkY4iicLGEiXiUh61mZoKEeZDckpFrdIiYh5COc0V9pL15YpCWWSt1cm2jeKCFjJ67qqxVcJOBhV2xgGxlaoeAd4FjcIdqfm6Wdn2QX2+McZWSa5xXaYuioNx4AYpvf8OOpoh6d4aUUbqGqJySgYBBTrSBYW1Hv2esVpKfmsp1gKVtnW12dXWGiLKScJzAkGGFd6aphJo13Y9QlYqDiYSGiXnLMFp1cH+TmnaeWIphwVW9lKlrenqlcrSPsIOLU6O3iWhjxHc/oy5rSo9oOWSZ2pLZY5hxMD2knqRphmR+VKtNU4BdAVV6n4SG3saXFLCKZnWUqVk/QZaN2ZuTlWCuqKiNMWx3yq5xVIaC1G1qb6hmWXmDbWuJN3eWKLmTg3JmqpRwS6B3zolUWGyujFrEb0lgfo2efGaFfW1pd0ttg4Jrb2rkVE/ItsaQjG8BX0iEs+NuecJwzJ6Hmld0nipP2V1jjmF9k0qgk3mXcaaxnjpwc42FmUOdrLViskvp6IP/YNpGnBZ51mRch8F6RI+pS4/FYrlsqIpdpnQ8qGSCoqNQmIA92CVrjZROCnal2XEseFmge4uK9TdapUSPLcXJgKmmkc2GfUV7nu/AUF+6Dz6xfZNilnGclW+ufbj/Wn2ydKAurTeZoU+bWohaUrZuZGyGy0qjQH9biOainFm0rKeaqhZgh250V3hOX4CTGU4sqyCKf2ZKOQ+QsuRikqiwfYhitquTCW1zelF/W3ZgNJCLOKBsflSvi/90brBe0516VUV5wTNyk5Z/fZWVjYo/faGQdpizksBUbJNvuY8OQVF+Y2fJidlbk5e0kElgVICBrKB3VUdTfXSFLFttvMpVoCeKhl12S5fDmW5in6KJjbmSeItqblRyQbA9tnJTwGjYdH6CVSmMYW09vKKnbKCAYaZ6cAO0ooRtxHRwV220U42CZ2CHOzaOrIGPhX+qQyxJjXGieoRrth0TwP+ed4FecpFdjIXhaZhuvnTNibJakVBFi6itRYyRhAuT06x4iW05Woy/kFeBXHePeU16UZpVw0izrJaMZr9ul3TbPf9WbE6ebrvPtZyNgYJI04Fdn9ZrO6R604eWlTHhzK5Vp01xlbecZjicWnQxgFtNrU6plD9LRmyWqKc8kKywgmFHPKtbT3FogVd9sadSsWhof2VZWmKRVJlfiJxbUFthQ1rEiciFg2KfamJAhHGTaF6ThnNeZgFojnWsf4FsjHR+noqKqER/R0UyW5J8a0RuaJKatX2GlYp+V3Q9gYRjnXajapRyLn2tU6SScrFuxm1cckmKd4TCZm58rWODk1bIjX6dhm2kW2WchcqGfkN+4HWYc6BeenpeV3GXdI6WfadRWMdwcpZdRqJvi1QpdmqKW6B4WKBibpNYWlzEmz+PkPQ0tLdJhYbDVGuzKrlEX5ZYhU9IoFiSQ/9iaoKsTphZ18RZZJE2kYdPcZlnfDXAiqGOcqxyqLRpeHODnHihXm6SaF5gpXedoHSdaoBXna6VHH42VKCwhWhEiYJeppJ/OZ1x/UimtlR4TESb1U5NYo6SjLKtg1V2dGs/W2qKrVC5/4aTZ9FFa5pgSbdflaN/qJmrtjpQomAkUgimZoVnRG53inyIisGjmW2AiNiJdkdpYtR7eJyAf0LFIH2vPFtMn4d0PD20sTCGm6+saITFbcdyVj+wlYhdprFNTYuimnKYtJvlf7tThmlaWSRbd3LHzChOn22IhYbufcmkq0Oshb23BKVbNjiGfbaZtwmQkn6h1FSqpcaKvYNaZpyIgkmbo1RHXZx/fItxa3KalFSe4IWFmJOWkQFZY5S+Sq59bqopYUHDi5KhxoR/gFzDdZKrvK1fqHe+sFBeUXy1K42plGanQLJQdThof2BJe4GocQGVP4ttXEKfPLN2h6yJt87LTdzbHnBfdWV+R1yHslS1mXZXlo2naUFoa+xWVWF3aIU+ZlFov4JvhJ1sdVR4tJU5k6e5lFuIbZlZoV1gX3ppZV9RkKGPZI2zh304gzxbbkqVvIBgdWtpfp5tim61TElXyJnIgShuYFZ9t6WMdWCCQJGKp6UYkZFsgKCQvuj/ebA9dodRZ4G+hpKxWLCNrHpSU1dBX2ArbyWfZIC/g5ddsYIhqLcphKl5xxR/ZGJ2g3VkO2infj2KbZfYin8pV1/hfIY3eY1Hz7BTVquy3K3LiklrnCeFZ2ONjpyr/Ih+jIpik6trf6eFb7B1ioamUUhf6Gh1gLNzZIyUo7pPtprMUFqpaIOvh4qcWXlqZZ6NdThsvJhVXXBkiKODRyBfmEmMVJd7iWlHyYWCjprGyMKtep+GJ3qShTRdOSlmdkbDmnPDxFCEjpGEYmNfUUU4opl1qVnHWnKeWkW+rUZu/4tAbG1pVWzZdVms802BT8WGm2tIbHZNh1O/Ib9shEuekC2BRoVfQLegtbGGOKZFrLIdiJ5wX3Kqs5qzjHelYImQopGngsGclZe1elhEODZ2qZlwhpk+rv+sXza2pZlzf65pa+qHc79ilYKOX2G216+Cc5V1WoeBvGeYLWmbh3mIRJNpcpKtciR9aLRpHppKnmBv2nKRppijfpttJoN1ljlM2lKfWVvbeJaiqIJ7n1R/kL95hX2LYEjGcGOTEH5oLb6BmcFRnXQ4Y8hDMqakcZqvabHDcnk9Q3pTdz3Lin06XLEvmoSlTOWHhXCPuqcBbZ9xX8SY3Ha1mJYZpaZpZoednohTSpoBf35lgWE8OnViaJ2bvS+FRoWJq258o6N92Yuph7ZjmKZpjUOhpvF8WpXpf4qH1XZfcMaTfo19gzpbT9qxf5iJi2aLMIxpvkq/fzhFFExOjrCbdaNysBSNN7CHr3OlsV5GcyAly5x4kaGJwxPzfGw6F1M2FEFaxHVaUHWSr1rHlJRVdOpVg4CVgEy2jF3LR3B6mZV9qU1icZuaPIZss5l+ZLzcLmaGXI2V/3lrVEJ+S5RXdnBPlVRlLXGHbI+Ir4e+P1VglLdFkk2fg2tesFcWRsd/i49Wc4NJT21XdZ94Zaqojq+XTiFweEhSZXh2T4iUTol1jpiPxLGRTWqTfXxDQIF+hpBYn5aK0sdXdNuUq3dummQBNKpIdF9cln9rcWE8i5N+n2haN3mKgoqTOoySxpiclz1NqF1Dj7AtoFmavFxOSZlzfpyOzZOZUIRqVmxqSkemf1KOl2S6U5pQLZ89Xru9VZKPhoS5k4yjbGiwkZV7uX9TQY5Xf62PcImjcG67eqM4OHKCZz5jpbl1j3mPaJvJb3WxiLmnyIVblIT/rLyRNaSKe8xybWCepJJRgpmyjpZQjWHfgp5jXiJHqbp2c5irfYueclugnIW5vl2yZ4hPj1HPU9eRYI7HmItRJL9Xh3fZpah2p1aNqVfCa7RrdnhGdLFvkutGYXWut4mXvDY+s+XEyEyiTpCBkvtGg8do/7BobnJlIU6mk4KbdMdYqIp+mHFNCaFVB5ErUUm7hVZag6pZd0fJooG1bb6gr1mEesyVMX5q15iZyIaeYctHMlbRbJl0x780sXSSdJ2cjcq37TmwotR1b5yZhC2LmU5+eE90VZCHdbBMnnN7nOYx6baVbswWFc2Em4CDknmKjX1BVpYkK47KgJZhZQ5KsAiLi2aMO3G5oYVJU5w+mCukrR/CS61bYq9Vllywp3f/OyvLxFxbu7da377FSo2moydGX2iSe7BAozDAgrhRZXCTMU/dnnueil2/hzxKrY+El46oR1ihcI9geCWAnnWGiVupwGlugrZ6RDFFqV+pZFiqiN+NZXGic8FedG9gmZlxlVmjkzm4bHF4lHafsKk/wXKYc0fXq4qgh94kiYhwqKJGpxKUfTieYVyjc2N1REKeS2qFR7laWUZEmJmEnYd2S5Ktpz+SeMuDZSu/WnufAbBwYIrVbFhPj18pnpRuUGmtmZ5xkUleVn6kTrykV36BcLiPopqXO41zWaBqmIXOUGVFf11DWYJbdJNdVZ/HfI2Xhf98mU1k4ohIE6PFcU5aiWp4p3BXuE9qk8Cm7pKsnMJgxWqLkbOyf6lD6pRmjzBAnFLgj9JtkOCtoXWXVxOch36xdopPynKhhb1BgIRFXWqZoVd3UKFsJ0SiMcew+Vxpn6kwfXWUPoGNq7JOnnPWM8DptWh+fGKlXZhTbGuNb8W6jIqFJwHTofS33qJ3umxtgWe0P6mzboiPdWB7VkGXMzq/oItbu5A3dZawNDyPb5OfhGh+oVV4Sqyn2a6Es4GHSElwRKaoPRiBNnjMcGuQUk2GrlU2sbNkraKGoX9cgFyKYHSJTw6Znmuyf4BqdKJOK3hNiJqGnGueMKtadbqzmYJ2ObeXMIhzZ4qrbq5/6MmwnFSwR0tEscA0k5xGo2Zme8dApqh9Z5xYWr11oF0BnIhAel2LuKdVg2telOJrnHlUuEFPb3l8cqVdd0qJeENQaXRkeaJej3yvc16SrlSPSImQiHiOFLBTiXx0Mo1HeupEi2KKuZ9llZSKhZCXYnOmT1jMc7dhSKJ5w0G+R1eEl1mM/0O/aKNjhZsZamh8qpGAgruNvreHmp3Of4o9d9SNiISyez5jjX9ljtlmOoi0aq2enUyBppGgtmhFUad1VkGJdkqYnGl3gc6aSXZcZQh7fkx6wGGLnIl3IbleY407PHh6ShUzS0InZHCAhyNgiY2aQ5nNiZOXpEuTOcZOyV5WXms/yzmWQHFGzl50g2Tpjh5vppRHT3SkjXaHpaqqkljF1nHMn5iGjHZEvGaWyf9kiXatyVyoZcOMioCph5eCforRVkyCn7dqaq27eYZ/UlKZOymQqtJ8iD1/U4V4mGVMQmCfqEObbHuIUji2XrH5oI1YRXVwuUtfhamAWVd2hGVSqEOKmp3LSX1oVJdrr2a2SWPAdFmgSMXLtXl9eXX/aZZqs1pxiqr5kHCQXqLJrXxhyI9+TWuBg3mPinSKqE46XUhT3F9bVYNjepjSzXNnf1OzOlJm2rColppYclZXaVOeP4qqbYVaZb1ivTh5WsFtPrwtfH6Ce4GoToB05pYtZXlES4iBW3QUco8gqDZ1R3I1VKaU/4yzyaBSRH40sMtLezMmdV1dh4aM2FuMSHiFfMhakbY+j3h2YMnGSIKIgaCiiIk1ga17oZ8tXnyUnoyyNnxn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r5Zwn7qOjMl4g6xj/6IfrM13PZ+aZUaKfqSbioFsukWF2MaPkDkxcTq8wYmDmGqlnZd9gceAS0q7lT1yaUKTZYagRIJIr4ywPY+MskyLlk6SkVeMh6GOiHZRnv8Yamt1N1l8Im+Xq4uXjo7VfoxbU3d2i6BzrUOVqcpecGOOuI6CnqBTZKFoeHhMcFxypdZ+Z8Odo4WZa2HGm12IxqddgmfUIaRvk4u/qG2fhJiWgpCwXXaXfCmTXIVyjnhuiHGrY8SKfUeYLzFbWsVhu0qoXZKcpCpgYmktLpJtr5S3ppeZi4ioXYSpX25yalOYiHOZYlhw4MP/akqBY2J8NWxVmEZ5Tp5AdoVMamuoYZN3v8uTrlyvZI2Ly36ul2W3hL9YTFtiQYihdWBmSZeDoqi6eJ2anW4pfl+Il32coo6HUM9PtXZwq26NT09jmlFVUp16xkdtrrxnnISHiq+GcX96eliWsDh5aZSVjJi0xbKNadCZNJ7jfmByuJqtf2lodlpCiRZVT3Z2hn1zt8B1y094kKFT6pHEr1Ros2M7cKBLkmrHTOqYddsruKNYgqmBOYP/a6VQfW2K8l+QbXSf0o820pdymFSDdWl+S0ZJYZx+T4gHAT9dR5mrSnF2rVd+oFVemFV3fIdsbZh3ICXCmaG0U3MjtrNCMz9cPYtWbp7WkpfrikK1K1JWI928OXfRgAJwT2elc5aQRqNMZYJbbntbRFtbM7JYXCp5Q7arx444rnvSGWB/o7t1WqMgjpKPUqKMzVB5jLDPiDuFhziunht9XYCaYZx31v9klJS6iGFbdH+bdpuneoKMd3xgSnm3cUKCUm53aJ+vim1UY1WuiHuxOW+CjIOee7RrjXBskbaFarpnb3VFnXxyhJ5UwHNzfW2YrJ9/VniJd3JewImGVoWO2Y28f8C+d3eQZF9rq9lzvGhT4TaKlGF1j4aCN3ivaEe+ZWPdq5nPepTKmJu1hKKSTZZh7F9jboKrkHyI2JWNakG3gn2PlpMyV06+1lGFl5lldM6lWUheZrisXMS4sJEmchppb9NjhkiVxqUoU7JNXTZpt512e5h/MKCUbFxof1QmSVOmnElsR7mRAVWAmH56u1COWZU+rpJaUFRqjp3Jf6+cT3pIdoqBoWytcVpnUKc9e4lZo5xpdqfaeqye060rrzyRZIaDknR5kniNhkWUW4mCgmuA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hUyfq280N0JxrmCrbKEYga6Gnn5GZLR0QXarhqtZoIOnS6amXJ91mZiHYH+1ll+ojhBWc2dEkGtnQlx8rJuVhYVuMMSDb16BTIikck+Nq4vpt1+LTI10XHNDbG9tj39+eW6mhaWuVJjBn8iNX1iZWJyodHqtjzNei59GbDuXkYF5c6B9WIaKpo3Qj4kyiGBzq4qyjXZddmyOY46PhpqTf7xmspWLpGhlZaSpAdqjirmxdnFycpiIgpiu28NcmViG5MRSXjFUhraxLGaXktV1s4VStdF7SvWRJLsQWYpxDMDbSU3T5MErb0R6wtSxhtCdoINIty9cM8JId7FBh5yq23Z9J2U4gbEnPG17w1jjflVdanDMpZS5RnPLkcjBz4WTQJATijFsAWrMeK8hx6NQ7o2OzpLPd1Fcld9tk1FWpYa4a1XioJKAxot3NVHab6yC3k+MmKyPQNg3lputPaiD27hzh8aOUbyFb4BflJdua1OEg3mlcIIcupGx/8e0j7zDkap3hXxyOjtbozzdJLByf5V9R5Bqq7LRb7O/n6qVU19jmXNsWVRPuKNpeFDZpMdtiDCcf7V5hVZKyGqSR7UqmWpwJXJ4irdka7nSap+Nw4yANJR3ogHFswWVjMJDg9Z7TmhhOf2ivdd7kmSgO1qQlcyec69oRCHMtd8jl5J3W/5VeK6sBi9MIVCqldC/v5ZfbnKHr1SpsYz2km9AlEPBu1OCCWKxdnp+5bFHEJVlVmWISc/PeZqDdkpgn4SLl2xflGc6UaaEbVdxPlOLd3R2ZP91cmxyY4h0u6dvaWualV99j57DwIeUonNmkc3DfpJ/bVODWbp8k6JorohSKIaOd6IylJZzPnRDfl+AmYy2ZH2MmIaSW4OEkl+BfLqjo1SiUIFVbniPmoKNk0KXlXq5kX5y/3RibYplc41/VF9gdoR9hq2eiauXYmKbmW6TqJFddWqHpEKYa15VYV9pbLGThJpllJPBhKKFZpGloGaUkn9kZLR4k1yUYZFyl1iAskiNkpGUmWxfPaaMdJSHk3dtVZB/cYpohG+kanWPs4WdYsJujUtKhGKNwatjdpSVcW9um3xspyFWnVuSgGZFj3+MjYCGgp52UXGCPNmAfqvXipGVcJBSloWCoYmcoJJkXYyVUZRS9nuWcnZ3lq5tbYqLd42ooJl2toxCX6h9hZL/aZmFgYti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]==],
    b = [==[plj/t3ipq0od1piwmKrFtu8+dOm0odh0l50Ku6nYl/uNvjkai5mtln04vGogtJocmlwMqFga4vkOoG0SiPpIjNkOoPx8g+1xo4wesHkPiNh1srmZ7mszqr1hcxeGmV5Hb0e0tdxtqgiXs1d0qXeO//i4oArneakis5iRm3gs0IgMkpo4sWjovJsVlepsvejqhWl8mA49iVv3h2qKi/cSmvqSsbkfcPlxuvvSjDz2l0q1z8zjpzqzpK6HnRmjsC/ad3cob9d4gVjDfDkBcsgldDdabcdgg3cnakfEe6bohLcScYevdxd3g+Z0f3fubRbSfucmcSjmXZdhhVX7hKasbUeFoqbYcWalaceUdde4iYdVc4hHZecGdZXrkVi6apZscYglbMa0blZbW6gwg7b3WtgBeheUcye2cafSd0ewblbJfAfnbYZObWgfbyjLeHgfeLdQbcgOg6eMiDd6axdeeshFhabNfrf8cQbNdvcOb7dccPdNdncbfKcYiEdSebg4fBbpdjgZedfffmf1dcfojdhqiej4fseHgCdQj3c/b0dxh/fhgMdJdbe3aSg/eAjHc4fFeGgIgLf2ehf7fskGcxeJfFdvjNfGdlcTkLd3fPkIlficf4f0jhgWhCkHgTdRiafdeTg5defDbvgEjWj/kMjFhse2g8fVkAccidc7dKdghvh1iogXhrjuhleejgfEiQdwf0qzizf2gEaohQjacSboc7e9higofQh7fff4dci2dikQdOc0lldSeTh1c/jkWi78iKyXQfjafrdxYNDDnVaNlmQCQ3X7aYPAflWbgCSmccbPuOQEJUUUSnWwUFQEY2LBTSAjf0oPnPqQR1mdnO5JXxbbTvgFZcKvhsxqJHlNhqWDhIrHTuaG/1ABaX]==] },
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
  local n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+to%s+(%a+)$")
  if not n then n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+in%s+(%a+)$") end
  if not n then n, u1, u2 = s:match("^([%-]?[%d%.]+)%s*(%a+)%s+into%s+(%a+)$") end
  if not n then
    local a, num, b = s:match("^how many%s+(%a+)%s+in%s+(%S+)%s+(%a+)$")
    if a then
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

  -- percentages
  local p, of = s:match("([%d%.]+)%s*%%%s*of%s*([%d%.]+)")
  if not p then p, of = s:match("([%d%.]+)%s*percent%s*of%s*([%d%.]+)") end
  if p and tonumber(p) and tonumber(of) then
    return p .. "% of " .. of .. " is " .. fmt(tonumber(p) * tonumber(of) / 100) .. "."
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
  local tryExpr = trim(prepExpr(body))
  if looksLikeMath(body:gsub("plus", "+"):gsub("minus", "-"):gsub("times", "*"):gsub("divided by", "/")
      :gsub("multiplied by", "*"):gsub("squared", "^2"):gsub("cubed", "^3"):gsub("to the power of", "^")
      :gsub("square root of", "sqrt"):gsub("over", "/"), true) then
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
      kb[#kb + 1] = { k = vars[1], q = qset, chat = inChat, vars = vars, kw = kw, kwn = kwn, vw = vw }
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

local function freeBrain()
  PS, PSc, US, USc, OS, OSc = {}, {}, {}, {}, {}, {}
  bz, br, bn, bo = {}, {}, {}, {}
  loader = nil
  collectgarbage("collect")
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

local function loadBrain(i)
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
  loadBrain(i)
end

local function findBrain(name)
  for i, b in ipairs(BRAINS) do
    if b.name:lower() == name then return i end
  end
  return nil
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
      if e.q[w] then s = s + 2 * idf[w] * wt end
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
      if v == m then return e.k end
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
    if e.chat then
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
  local command = msg == "help" or msg == "?" or msg == "commands" or msg == "about" or msg == "brains"
    or msg == "clear" or msg == "model card" or msg == "score" or msg == "quiz" or msg:find("riddle")
    or msg:find("^brain%s") or msg:find("^effort%s") or msg:find("^temp")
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
  if msg == "about" or msg == "model card" or msg == "model info" or msg == "about you" then reply(modelCard(), true) return end
  if msg == "brains" or msg == "list brains" then
    local lines = {}
    for i = 1, #BRAINS do lines[#lines + 1] = (i == brainIndex and "> " or "- ") .. brainLine(i) end
    reply("Available brains (switch with brain <name> or the menu key):\n" .. table.concat(lines, "\n"), true)
    return
  end
  local bn_ = msg:match("^brain%s+(%a+)$") or msg:match("^use%s+(%a+)%s+brain$")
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
  local brainMenu = { "Brain" }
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
  if brainIndex and brainIndex > 1 then
    loadMsg = "The " .. failed .. " brain didn't fit in memory (" .. tostring(err) .. "), so I switched to " .. BRAINS[brainIndex - 1].name .. "."
    loadBrain(brainIndex - 1)
  else
    netReady = true
    add("bot", "Error loading the network: " .. tostring(err))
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
  elseif not netReady then
    local ok, err = coroutine.resume(loader)
    if not ok then
      loadFailed(err)
    elseif coroutine.status(loader) == "dead" then
      netReady = true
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

function on.paint(gc)
  painted = true
  local ok, err = pcall(paintBody, gc)
  if not ok then
    pcall(function()
      gc:setColorRGB(170, 0, 0)
      gc:setFont("sansserif", "r", 9)
      gc:drawString("Nova error: " .. tostring(err), 4, 30, "top")
    end)
  end
end
