-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the dramatic persona (llm/personas/dramatic.lua).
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
  { name = "Small", gen = 2, h = 128, epochs = 243, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.3,99.4,99.6,99.7,99.6,99.7,99.3,99.4},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008643063,0.000339869},
    ss = {0.02101848,0.01723648,0.01782481,0.01836386,0.01752384,0.01244323,
     0.02452971,0.02272105,0.02190854,0.0235059,0.01642639,0.01987457,
     0.01797585,0.0154092,0.02517394,0.02414566,0.02577903,0.02136346,
     0.02975602,0.03605667,0.01627571,0.02898609,0.02026007,0.01595246,
     0.02490026,0.02127301,0.02053095,0.02551205,0.01738956,0.02393053,
     0.0207544,0.02122651,0.01729832,0.02464604,0.0238105,0.02314367,
     0.03086442,0.02134708,0.0232471,0.03263728,0.02765186,0.02017537,
     0.02546044,0.02435085,0.02209282,0.02098321,0.02296351,0.01389887,
     0.02550831,0.02523396,0.02033823,0.0240315,0.02177729,0.01596954,
     0.02243972,0.02085129,0.0153849,0.02675487,0.02094407,0.01652833,
     0.02198982,0.02384589,0.0191547,0.01873282,0.0202381,0.01848556,
     0.02491672,0.02174327,0.01744479,0.02326046,0.01760779,0.01698495,
     0.02340662,0.01900367,0.0175246,0.02667281,0.01798767,0.0204593,
     0.01783194,0.01625312,0.01964736,0.02238212,0.02064746,0.0195048,
     0.01833444,0.02118597,0.01731813,0.02297484,0.01787005,0.02129017,
     0.01446227,0.01243726,0.01336285,0.01525868,0.01355257,0.01591908,
     0.0190015,0.02136281,0.0247505,0.02306694,0.01835475,0.01554935,
     0.01796749,0.02189906,0.0127304,0.02510303,0.02115215,0.02113056,
     0.02935655,0.0205987,0.01977328,0.02441604,0.02251081,0.01641572,
     0.03718237,0.01818275,0.02082895,0.02193736,0.02071682,0.01721263,
     0.02652414,0.02483269,0.02062715,0.01509669,0.02179367,0.01446021,
     0.02056956,0.02615304,0.01709969,0.02471367,0.03025507,0.01672522,
     0.02898126,0.0284406,0.01685943,0.01625736,0.02451833,0.01902061,
     0.02111016,0.02614797,0.01464864,0.02715969,0.02995851,0.01499488,
     0.01696035,0.01816066,0.01520547,0.0211112,0.02585689,0.01636989,
     0.0346057,0.02750541,0.01870067,0.01721784,0.02345643,0.01602273,
     0.020362,0.02046446,0.01543173,0.02338378,0.02060739,0.01529879,
     0.03063842,0.02549388,0.02148446,0.03081626,0.02633499,0.01519884,
     0.02243843,0.02785782,0.02011815,0.01946869,0.02749123,0.01481499,
     0.02130215,0.0321873,0.01788874,0.02366637,0.02706545,0.01977526,
     0.0185199,0.01812495,0.01405511,0.008086232,0.01167697,0.006478573,
     0.009338544,0.009527061,0.01112981,0.006835078,0.008430256,0.01199036,
     0.009385925,0.007968163,0.006976917,0.01239038,0.01081504,0.007028635,
     0.009617512,0.008785253,0.007171559,0.008665117,0.008342899,0.009805908,
     0.006640656,0.007351511,0.01220587,0.01040436,0.008231488,0.008374602,
     0.006874054,0.009012385,0.008612658,0.007742662,0.01378821,0.006745916,
     0.006001395,0.007914027,0.01319546,0.007644594,0.00929793,0.008936307,
     0.00837655,0.008242901,0.01581379,0.009761116,0.01003197,0.006013042,
     0.006939379,0.008575902,0.00540503,0.009633904,0.008514292,0.006092661,
     0.006907414,0.008369703,0.0111148,0.00934625,0.007632398,0.009067373,
     0.009563478,0.01268331,0.008604992,0.01059816,0.0111695,0.01022993,
     0.008800571,0.009542483,0.01261508,0.008787091,0.00757418,0.007675403,
     0.009128895,0.00839617,0.01067625,0.007771411,0.01382955,0.006804638,
     0.009724484,0.01034061,0.008677038,0.009886508,0.008782577,0.01080963,
     0.007608917,0.007755247,0.0102855,0.01099211,0.009875025,0.01053984,
     0.00860318,0.01446344,0.009633498,0.008296258,0.01112356,0.01204131,
     0.01121989,0.01000841,0.009380302,0.01196511,0.01006232,0.009628985,
     0.008044794,0.009880339,0.008883894,0.009078777,0.01187155,0.01234218,
     0.00975613,0.008102757,0.01295438,0.0101886,0.007955471,0.008385492,
     0.007129654,0.008265142,0.00824701,0.008795425,0.007224532,0.01024518,
     0.01124335,0.005782661,0.009565508,0.00948513,0.01196638,0.0107543,
     0.008483385,0.01043316,0.008041337,0.009942242,0.01459467,0.006023063,
     0.005044498,0.006958719,0.00515238,0.004052975,0.007720108,0.006343327,
     0.005303608,0.005917805,0.006073873,0.0067545,0.006206018,0.006854319,
     0.006535865,0.006293286,0.005863664,0.004687477,0.005493375,0.005165098,
     0.004285369,0.006353138,0.007574317,0.006387255,0.006312811,0.005076782,
     0.006192485,0.006051975,0.00727423,0.005781495,0.005429981,0.00600086,
     0.005651533,0.006621282,0.007234624,0.008640317,0.00446045,0.007747485,
     0.004435528,0.007232514,0.007410334,0.004983663,0.005500612,0.005618017,
     0.006273988,0.00973425,0.00778471,0.006575989,0.005447746,0.004415918,
     0.007796028,0.006199741,0.007859586,0.006440619,0.005766427,0.005204745,
     0.006325325,0.00776875,0.006171645,0.005663409,0.007698739,0.006024962,
     0.006061875,0.006568827,0.007551342,0.006262628,0.005197423,0.005713755,
     0.006719158,0.006795001,0.005577056,0.005894665,0.006477566,0.004986385,
     0.00665219,0.007768058,0.005900719,0.006179569,0.006262609,0.005385193,
     0.007352956,0.00412922,0.005564425,0.004899981,0.007156643,0.005314857,
     0.005670829,0.006060032,0.004434103,0.005693912,0.005975949,0.005780594,
     0.007460193,0.007229883,0.005585225,0.00488372,0.005725105,0.007645447,
     0.006074812,0.005023026,0.005994056,0.006377222,0.00659389,0.005020153,
     0.006715178,0.005775216,0.005258668,0.004974315,0.004531908,0.005439252,
     0.007036622,0.004716042,0.004735191,0.006278913,0.006042605,0.005016972,
     0.006112605,0.00539455,0.005906592,0.0072802,0.006857648,0.00528925,
     0.006707187,0.006728327,0.005345957,0.00821337,0.005459843,0.005316756,
     0.006958951,0.005394549,0.005924996,0.004801255,0.004841421,0.004716264,
     0.005318265,0.007707815,0.005280078,0.005681886,0.006350813,0.006367749,
     0.007525268,0.005732648,0.004800842,0.004209414,0.006288918,0.004348897,
     0.005729261,0.004586988,0.00489243,0.003894541,0.005157312,0.006379263,
     0.005735607,0.004479252,0.005338459,0.004115028,0.008784187,0.004848166,
     0.005091326,0.006001008,0.005480429,0.005062162,0.006478959,0.006272079,
     0.004854868,0.009175118,0.004610144,0.003685482,0.006593798,0.007596949,
     0.008057547,0.005031077,0.006438655,0.005296973,0.004652722,0.006420149,
     0.00693368,0.005840277,0.004965532,0.00395875,0.005674287,0.005406663,
     0.006059451,0.005006181,0.004531316,0.007184638,0.005337097,0.007146084,
     0.005667394,0.00416365,0.005601905,0.005900835,0.006510909,0.00660415,
     0.003763962,0.006579317,0.004668837,0.006163956,0.007202686,0.006666144,
     0.005836733,0.004088794,0.005129731,0.005150452,0.00510132,0.00585361,
     0.006528355,0.004374227,0.007225522,0.004828766,0.005215207,0.005472964,
     0.007043051,0.005126715,0.007701733,0.007169777,0.005250288,0.007545376,
     0.005081046,0.00867888,0.005557833,0.005846728,0.005383498,0.00524148,
     0.004523337,0.005002831,0.005430089,0.007713216,0.005155187,0.005120839,
     0.006089089,0.004284709,0.005356854,0.006161147,0.005255706,0.006347262,
     0.008270888,0.005419775,0.005042289,0.005242198,0.00471709,0.004779778,
     0.005109243,0.004957224,0.006674999,0.00557509,0.005956776,0.006481019,
     0.0063507,0.005817573,0.004133214,0.009068338,0.007633817,0.004607694,
     0.004810811,0.00381631,0.009187569,0.01334059,0.02392651,0.02704031,
     0.02308986,0.02144762,0.0238185,0.02707462,0.02642604,0.02069579,
     0.02312901,0.02765461,0.02804271,0.02566152,0.02917171,0.0277139,
     0.02385653,0.02308638,0.02601882,0.02574637,0.02291363,0.02453729,
     0.02316018,0.02638415,0.01685279,0.02332934,0.02315197,0.02144956,
     0.0312099,0.01771629,0.02193845,0.01423648,0.009815041,0.02126436,
     0.01700806,0.02831507,0.02386406,0.02735923,0.02502522,0.02640405,
     0.02630595,0.02516167,0.03142779,0.0256121,0.0184588,0.02406734,
     0.02968987,0.02615792,0.02954968,0.02853262,0.02542241,0.02246779,
     0.02786763,0.02731481,0.02546542,0.03312544,0.02700848,0.02479111,
     0.02528743,0.02162945,0.02017614,0.0193953,},
    w = [==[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Ynx2wF+Sl7hnjJyNbqKnnGOQd6iBiIdofLZZZrpux0KGvXZcM8VN/01/p2iBZqdkXGdWwW6bjlWYjljEeU5Xr5pqdoSNnmCrlqWDbHFlbG1/X3rWSnhcmGKfcpBWn0xUbVVUa1Suj1yCf4GoYYBqe4KGVGF8rGtO2W5TgsGUPlioZolNqr9qqKApb3CVXY+le2CznuRVj4U+aNjaTHWXa5CTsWR6mpKXMcMBI2h+oGWMQNFLpZpUJXp3f0xqr3Bs3iZElXt2YJ1yhVuof4cNw4l9WopIdU5fZSaGaJlwam17XMdPgWR6O2ChHYitbShHAnVoz4WaosUmXXtZImNacKCDcHJ3f5uVibuZqEyVbTiJckRsWnlvbLd7n1KljJe9hG+rt42LfrRPyFnEanPdhlyCQsyVaXoi4bSPWr2Tj31AlaiNgFR1WEKvjf8xLV67AV19ezp8mpOffUGCM5XCS45D41i1R5uth4hfOVONcpiLaF6xpItsj1mcqHy8hWSGaF15zEV0ZTpNZ4pAuZiikqWIfWCzGhG7diQ8nXHgpjjKdGhNj05tdkqefJxZeViLqodwVjpxe7ZktY6q13Krm3piZolSlIG3klpiiaKnP56bWlOFhH7/fbqGp7KaambJg52zVbB9LcGggpRSZtQ8nLd+LUWTdp9taotNbVuaXoVpi2aQN5+UqbOGjoV0jUJSa4yiNXh4eZzBcVhVnHeAiFJWXzmtRsVHsGDHkHRrY4SSVJSCcZSgfnmcX2htfWtGjFuHSHFtWWm3iVhQdFJ3sLZpZGuBcliqn2JciWqnkHB3mv9xiZ2nnViTbJSYiGiHaYBahZNTWnlKhk9Jf5KDi2KGbWuUT3JggVFRQbeAXlN1koFskVoBQZKBrVRjW5GbYlNkZD9ZbaFof3JkeEGMYnh8b4GBaYyfcFxnbIplfXthdKaLRHlbj4JjqkSAcY6ibpCpmpR6sH5ajqNJg5hiYZSBvHtDrqNYnsM/XGhdL2xMZXOWdWOJnUVedHKzPn3krraAjJGVaFfhqlvoPtS3JVuQfxGygL0zk7mQ5aIk1mDuw0y0bkTVmbROfqs3wthRlEwUqkaWVHtx9ryQQGGFfzqjKi6UkWZvrX1JqVEvbtNUXSHOcHPThpB6oF9IljTmcsJqs4GCm1hWf6l5kekBqY9lospTvsWbRWg8al6GrXmsil6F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jIJ/m3KNfGZzYnJAr4NUUFe/dqLRUS9EbqJlYhB3cD9TqKZAaCGXL7G4V3xtZqTRkpQ6Z5pbrXF6Zn1atX96j6thaVzXwbWeW/9kLYiJZaNzlrKqVnBpVG5qns1/NjuBV2m1MFGtLTfOk8ReyrOclKRtbnyZY8RkuaWuhZRRVn1Zdqe7ck7GmSuEZmdi0sWLb7vAan+QnJK6gLctmLBMyHqOaS6AjniBbpa+agyvc0OJn3akpK9UjkmWdksBbpMseH2Ex7VzW21vTqFOKZd4e6Z5cJaRRm9XUHAygEuIh7jfdmB1T2moW76hVlRTbYN5bmdzpF6pkzG5uG6KZHhzqrGgdLlDjnOgQBuMlKasW8PmNnXBRpeqMrpMvFCAY61GpIKrcXQJX4U+rp2JQZZlY4WTda1iSaa3ZWD/XE9VZ2tdllE5sFd6d26Kv5pcN4GKcHdH04CeNiyYe21VkWmIi8SAkG1n7ZuCkzeFkDt6oDx1tVmZgXx1RGGuO1iEj7ZNLVc5QqWAZGxydW9hUZJViaGGVmmGY293f0O6a52aYl+yXmBkmZ9Te6JXtJCiaEFzanJjlpxlwnrFsl2bqSp/hXumfI1jqVw8RaygV3Vli7h5bIxQVod6Sz9cVoqCkZNTgViEpUGItLx5PleSQjKKX06Ni5JwnXnQdXCcdnF0j396VmoBjq6FlZ1XXYKHjUCEv5Bwm24umZKBTGW+Y1NgimFoj0+5cq+Ugm+IY4g+SZpMd1GNSE+xlQQBq4FEeZFdt+K6VbNR4XJ5w0LelcKce1Mpb2RUP4WvRkyisVuiYJCNebeOeVPNNW95jlafqoONXxWHjOmgb46OZFlaaC9yS4hMpmnPiWBnQkogGJl2UjnMuY50oI6smSp5h4Wh6YFmmTiISlNuZnNbsoJmgO6vbnqwbWhgSWNmdISlh2elk1qWkr9ur2ReinFNhXxXqYhlgG14eW6YYmtzgoadiJCGpnpbdihPUoenfZ9lb1STnKGVxKeBgYVVqmCPXcVTRmaQY22aqJZQcz5LU7N7oGmaWq+Ol4l7cntjmmlkjk2YS4GMin16oW1odKg+uVJmooicY1gBpXagrXuMvf98k2awkpx3l5dbbXqZZXmFuZxstJGSfYdpgLgzUU2wsYOim5hZwHGevZytUmhtV31KVF6SdYs2iJilh1eIsnKKdcI9aVRkZYaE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Y9OaVIqNimd5wF1hYIu9XozJk6eJxpSfa2G+bVSiTHm1a3Wzj55VeIDLZGp+uo7Ai2hgUypoe5+9dp/AjX3hY29bhHp8ilVnJW1TZcuHm7xeN//Ki2eSc4bImGp3s0Fwvss8dkSOjH3GlwFRfytIcrV4l0GIsWw9KXwih0VYx4mAXmtfo0K/0nuHf1G9dVzCfLydVAFwpGx+c69qir9gWpGKpY2GcJ2Ko5GugoGCuN9WmpF6iHrTrbV2L5S4mcWHeJ1OnGi6cWuofoxYjUuea1iBpJGjbHRrdmWmiplfWGh2gHdcaHNqcneYd4GRSn54Oo1ti5W9YGRMrlGUZmuhP2ZRdp6/knODqWaVd4CQcK+ldaSBZY54emdNen1uj1hMrEZ5fpOLfn2Vdl9tsIOjpYE0uGjFibp60adoh1pdmYHXlot4rIZeeZ/DZl21g2GIdG19l69BYEejZHNsSnptXQ6XzI1tUTuXh5p7hY2Bi7GJjJRkq7yEaYWfkXmMd56Tw19oxmsBoY91bmFChGdVxKJ7fnZ1iseAy7p1aFyIdpFmRUCcd2GflVNpFl62ZrKbkkKob8dbVZDehLc8nnV/wYGSe6ugcmJWq2GnmIl/QX2bm7Jbfpmkc6iMgpJzo8NVl4E+Y0akxnmdZ5u3sHl8j3XAh3tZg5Kla1+Mhoabbkiwq5q8VdqanF1RKXkwepiJZ67/gMBRd5mDq3GIeZSeiIVyXKd0xohQNX4v24J98SLW0BW/WYmfgS2eyTtLnmCvsCLk/0RxlZDHcbNahICSULeWmhcxkolWO05lqVxtmWSUYo9hjXpxYYuMXp+Hy6aLZJ+twYB4X36Frou2SUoVcouwkEtWELJlecoUu21tVYOeeMR1wXG+NmR4tnlWnipUaoNCtpmFboTlv0GjYqmNnmh3eJZ9lXed/7yNdZmGfno4k2CAnLlyaKFjfpjAi26SZHSaqJRHclGIo6tZmFNatF6vf4xyimaEqmuakTzEkFt1lHKHSI6STciIp6B1XJ5sj3lWfqA9hsKoj76QWrG9kpOCsTqGioam0WfENHhykVCnVYCDhrtmyKG1allV/42XzojGYaCBiV7HSm/vQ0GKq6WZmWCCtX6SdnErpulSh5/WXZCyU06lIp99mXtGeEVMRb6AnXFPedvcwE5GdnZBkVtoe4FlnHxjb4pyuya4sXWoOz9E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lkqFKIdwd6GNRNlztrMZaGF9oYeKp2afpppie1Cd0NGhfa5jl3aovauvh6ODaMRyTo1ZUK5/gI6DeHOF6XWBeJaXd9KWaoNWqKx5XGtFWmp2ooZQgmpJmYiWQoVbbUVFiIVkflp2S1padHyJjIWUl1hlRQGOsXC9eJzHe2SphLU/b3RwAUyEN4dwfk47PHCleF9ol29dw117fr1xPpd5PG16ObtTrk2hNU9roWyScl6VapV6d4afhqO2SIokqnlsk7w9PJxui/KGWD2A23d4XrdhxliajcpBbY13gsF6npbxgaGMH4aV1MGQoHGZkClhnqmxxYeavj97nE9zOkLTIzNVOb7TrYt+cFyTMJXQVqp9h79sq2pkb4iiYpJxW5anlWmPcZKjwzmbf0+PWHezoGuYa5l4dkt9cXZkJbpceHigbiSORGGNSpirrGcrnGZZfG1jhGeZY1/Pe099Z3ttVVh+T5R+nlMlfcKimnhqnoCQaWiGo3xrmq84qUGHnYD/kl6jaEmyx0GYccabr3YBXqlodECEzCFre6eTmIWWbat5QvSIoJimodOWo5+PZKC5oJxykcScT5OFd2d1zHZ4po5jbK1ol5dqqKC3dmixil4+mk9Oe5BIYrVkbb+EfEeVpKRoc1yVX0yDrI+Jbplq5LMnaXqATp6Yd7XfoVlWmH2TlphRjnKUhsWWhbqjRcCjcK1UYERhQWKCKI5fVqN8a6u9slOosXM2o3K6N2KbXT6jdmfFZGJVW5F5glFgZrZQdnXET26ZboeJba5e+VWMdKdveJ672LdWtW6MWHZc3oVvwoJLfKwud4WVV/8224Nxl35jirp76lyemmGEVEumsH23jWdiwXuSYl/MQE51cCCGmlSi4WI+lYtlSZh7olaTdoaKcXlws462pZLTapSOfGbHg4utszyCeTJSa/9jT8KGe3avZ0iamNOTxIMec0pMfa0+pmuSaEOpnUOxumOll4eJV3y8QaFasq9+v3JqgaBlNG6Xq2/B2XVioR15pUjVrYhaUZSXcHJ/iLSEdXh0Wp2AcFiZn4uqtmxBfnmBia+TUXSjlY1noZ2FgXKKirJmj5l1nLA3XcqOdgF5fmlmh3JeOcGuhXJ2ko5fflBsVmBpmJZqeJh9ZGKBdISFlFqPWox+jYFZlYVuhlV3j4OTjcVVjqiFaYeFandwaoHLZ5uQmVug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XoefqZ5QsJRxgZE2aKGSiqyesoxkXXBWYnyBiWKJjHVHyW+GyHZzZp6DipR0cVtFUHajbKxsUHGOn15XcoxObnyMtoNiW3eXaVSQL4BmXF+LaIydSoucbaN4541NUE5epn+QsoFiAYR+IXdaZo5qTKlncKN4iGlihZCKWsuBoo/EfHsgoG+UyIzhZ6W9sFxYo4rjdapPGJmyoYykzm/HcI50hZiXXXqPY3poaFOnYajLRljMinpziEVOTICtdI52l3RLoJ15f36L/7VJnWBWhE2jdpN4jT6klrKaL4q1bF9si+SYiY58fptj53aOq6iNmZmHoY62RW+EfJeBiqydypynfgGxbJmLi6FifpidfXZ9j5DCl2qutIWB0ZzeZJ/BUqKGl6WWaYXAX5yXlJ4iNJVufbGSil2sh3WdY8G5dmCdolxZmWRIe3OV0m+OdVude3OIhIw4sU6HoatHk46Hn3hhmaOobnOGaD/Yy39WT096zIK30rCYUJdoy4pcxY60k/OJn0yl02KL1UFzw6Cxj1xnbIampzR6bNBJR3+lN2l4RaCvZ2uZVgW+Ubysc6Xa0U17TfM30GlVIZOWe2+TeJjhgaldgnpjNuKalI2An1GSjsZfkNdjgl+LAcBVa2GVfILNfqJ/kkrQP4WSw6VCwW90UM/fOhSTlo6Gtndi17JoW5E9a3dCgXqLQ51ucpeyWKZ21HZXfSekZ6iO/6OFXWVJfoyUv0x2iK41gGtZfWfInUukgnur7nFNjSulXVd6ZqUfeTxLWTtdaFmCjIqDdYlWb5ReqmmYplxPSlLGeHVnY5WQgk5FbsNejMpdn9N8v8tp07C4iVeOe2N0q1yYPl51uoFxcp2QxpN+m51kU6Kngm1zeWhvnU+JqVL/VHmskT29pF6wEJmhnClazkSGktuAjIyImayqerqRcIRq5So2aIWdV6pnpmS1l4+Lb1+PmXZ0Sze7gZpaZq4tfWt0s2aHwpKZUplghWuMxqaUOF2Ac4dxOHFpT163hZt7pKKDxbU+RolTh0SbgH6whnwscoGcyNugn3KcjY69ra9EeMWBWbneYppNVs+dWqhkmEAB2lmrg1F9W7U3ebGfZqeZh5qhLSFwgEehhrSFrbaob39ou0ZuVHaYkTjXqYVhvX+Ve7iDxNZamsObYFd6imuOIJiGvad1pIU7go+BooCKbqSEaoOuvH17e2mCnZ6OZp93m2l7VI+ia5B8jW62T7OSd7N2i5+Sap07lI2xhJKgdJwBk4BzhsJ8oEt5dslZXW9onph4ka1pl4muj5aeYlulgpazfrq2gn6MpE5fo2Bbl2t2gk6UUJicpY+1nrekgD6EmF6qXJJed7zLd7KXd3bpf3GLalmFhFzPnIqEmoqdDbKLcaGToXSeNro7uKvpWX2stFOtjiK1G2OPdIiMPoBIdLeIm+dvR1ynb3aZAdiEsGMkfnl1ZSlRVcCfa0qvrKmdc01HmWqxZu5ulbg1PetNxEaOq3+Bo2VRreBgprtHxniDmnigYLigLKSrh5tbgIShmJQkNma2VpGkt1x8soGYWm6JW2ikhbCWmIvZc8Fha6WFemyWZr5Ug5yKgn1kW2HPrllwf7M6iaZ9m3tYkbmDcIxsOWCUmomqjYxuhZdeR2J4l19pMIRAenmIYFKTcYGfUW7QdMxKhIihmnG1XW2PmZW2PM+oj3ABw3WCXcKHnS6gbo8WaI1XS6NfhaWLwLJ/tVmiiLqrub6i13x6/yuaRnFef5fXaK8jnZGOuYB8DYLZdoqOhzti4W+hRmNVcIx+z2qVr2XwK2rWg5NvckVOfF6OlIKJLjRjadWoE5dWfYKGk9HQZ4NwarJllKaFYfhuO71SqIBaiWFNoKB0iqtMZXtXlTiAfV9rmGs+JGeXfLOZV5tIbdkfeZyjv451g0yEoMB8Vme5kLE4Ykt+sKSydIKblaZ4uf9tKo9yi3W9f4mMY3+wZmlCcp3Cs6mPdoRzdbG4q1tdu4yrdJKMUp7RUESinqJbeSlyZ6iyb2ltMo9DSpK1pGuFs3vXbEttassh9ZdLTmRYj6aEkhhoiYO1x4S9RZNokJJynpyPTd6Wj6lgkslriox8WN5dOYiGg39NkVF/lHinmqvmgXpcknvqP5NEhYJixlJXe0OgH4h7NzRWapliSo2jK4C5lZGZf8OFfEufrGp8qbO8eXSFvkj/Xl3EaKR9tm1lPnGAtlxYlmOZbG5b3HEvWpdDZ5hwTlxskbVioIWXTXBxSLWizEh1wox9squ0fn0tfYs4qV9SCX/ipYiVmTeLsHqKqYtfT3uhWXepf2idUzg+03h6vUzPiGuZNoGZsG5/VFyMU5+eSbdffKujgFJinJ8BmKXPvYeSfJJ50atyLht5xapSV3Vqi5tucoFJeaHA0WxLknZbca49gauJuZaOZVh0fXbHz1h0lWJuT3r/JcZ6iWqYmoNgfmRwo1W7PXltKIWSnXSPVooxOGJ1b5d1YIB1WCTJ6qeUdYFQOZhtlEBUU5Bgk4eCh4yAemqZm0BTYXOHan1stpBXgTaUfZNLb51faIWabIeQnWJ7jYF5s7fhsjO2Xpx3jXJsdKhHKLyAnZmzL7+MO71sS7p6oQFVVLybVaZwi5lYspt0ka08nZ13aVxIqKO2hDdZin5rgpeKSXRciqqFa6eJWoKBXadWgGR+fmKOnHOnjSClin5DsFWkkpCu7Xx5YF1vfai0pbtlrbSKmUmYe0+HrHqtdou+VW9njGdScWV8AWe4XdHOM017WJlfT8qgbVqMeiB+fGF4Yq9u7WdlezysnoW09lSpoF1vjU6a2ZB8hnFsX9NoUjGjkDKFYF9yPplvlnJndE9qPJF6hNqPgHeSdbxFYsNuKa12pWmDsKhXc5hXiXVkZ4d8ia83cn6OmYt0hVlEfpOJrMSRfo5pdYd+Z8L/kUFnXH1xjX+3s1eYkWNjiIhUh0aQoH1tWntGLZlrtbcyiXeomol5XLhjoaRjkjBnSZ+hiXuWYpeLWYVimVJ4lFugeXOFgLhvaZhkrXlghZyqTEhtjW2XrrODaEC3e0XFcp6mTpdZTKShq2qzRAFJdWJefIqOJI+RaD15fdeDakuVOEZsbnk1Y1SEEmZkW0tj81bLPnlzsl+bb8D5Y7JZjsVKQHmOSnBebXZ3r4KjtWGhb51qnF2uVVA9fHV6pqS9n0iMoIaDYZlAd1WweF1RGYWYw6JsNGpKciIcf3p6dK2qi2CDhND0t4Im+5OkuQFubpxjxIuEfrFigolTkZKBuZZJoWxW1rWhkVWGeoVyhpqLmX6gN1N1UZ1IYhSYcViMnVOS04yVdol4sJgqV2NeQUOySoFru2uchHNHWEPPUXi4RFyHQZIseLGPlqaMfH77h62tVoxa0n+2uH4qj6R9lreaj7Bc1T2QUUuBY5RWgjOKrtVFeGx6jHmTXn6JlWq5elimdGqx02FWiFOwd3vZfHqaYleOvYGmcWZ2X4pcdtQ5pZGgcZppPpFypYVCrUlopVqHa4OGEaStp29Thol2fjNTe0NTc15YopZ6bI9wfV2QNphCX5xv3oOGp46+UFvXqGSEAaWmrn2la4KDfEqrX1oykcHYh3NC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R4OCZoXFg2ngieJmpJGMs1uAWy6CbVJ+e0fQibubR4N7uJSjjY9yiGdrdpRAeGeUVqBRfH1HW3rNnlJBfmlbk3KlQqmQeH6CbZlUlmV9roeibWlEV6OwfKyJl9ZyuIGGbZalanatrbrJfaKZZ4ZLU3KBZnyej0GbhI5oe5HKibzEZEtYbFqMvKuPZYNyRoWqksRxase2SnQnnDzMnpxkjaRUb86ahXqOh25pWYeQMX+WiGSkiHVcsZRObJx5dW0prshoYW2+bl+OVKSeWI+djpeQXbN0W53/vmunfrK5d5qOnlA3an+Gfnd4h4OIrXI5QbKVaN3/gr2Ktpenk5KMzYVNu2FxhYGXmGyQnbgzjmJGkKdOsGeXpn5kkCyZRXaXaYVGvEaUkFtWfqpPcOtKdl2malN7rVeScJCAgXNjckZoX2lwdomESaDPfNwof2l2QGSGZpVOi7OLh3NnuXyN/nppsz1vnLp4uo3Phst9aBeYaI2X3Hadmo6eOTSRjXfFnzWXcazZhTmZZ5t9mIKekI1UeSu4V0iSt2tOa6l+jdGaaGWaZWxssdOGZKGKk0qOPoQcjnlc3JKlsXBZh2t/Vku3e4ydXFuHWoOJrmKUg5mnc4RdfYiT/19h0ZBHZzfvjMuuNJ1laqRskMl4eZd3WqnHhnmtp3uYhIlEQ4G4xr+QosF9j5wBYMWjenh3Y69iaJV8iISYc5Wmfj58yHpdj6gwgL2JMkdPkaGXToJwJnF6uF2CZntHrqqPgIh4qociipg7joOhZUBhs4CTRVOSvOWicXl8ip63o4/xK35+fJ3QaYuCeGybW6Bpl4xskyGTfZF+bH/HWbZ3ZU2mm7J7xWJdc5V1089t2opgnnJunodaqHk6q50Xm3pvG1fMVGOucFmXnZF7pmaRaLygRZU6dkGXemx4ZC6CuZt/i4mFWXVquWaAaqOFc4iqe4VzNnTCWSN3orZOYKWtWv+IsKx+y1lyeXxriXgrvoTPumBRLkSHUVpc23hivJR/W2uIc0ugpH+VxpOGv1f3/2q4ZoKGw+GtVkbhwY5blTI/ZrZ+OGmWm0PM1Jd0R69yqziZSUF1R7uEbjdnD3Ojmld/VXqMS4JXeruFW5w6Z5lWpE5UhsyMfn15anttqbOpknqOeT6XcYWwXIJLeVZyUv9kcGRQQ3+iZoOVnXetydFlnYOMmMegnpJ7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ojNZzE1t4Hl+OEtVXoiqe3x3aGZ6oWihZDeb3ZiNpypuJImBaHKrS4+inpnLxGGbhLSnoZ9nWVB1kK2xX5mFkIGhbamviFOFT2OGUpNb1LSPdIWifL5kknZ0fm9tZ4mPsHRvfotlnyG6r4WtTIdflgF+ap2jlJe0tYJagHe6sqmEUkZ9qxdTptVSpzjOoEyFsNNue36dp0xGW0qslXitaEZpdq48XX+KVVWBVpdjaKpRcFiKiYNUWnDeS1tu15tZjX2sY6zGi3w5W31+UV6Nsq9Wt7eaWpNgqGVSNVV+p6tlvsM+Za+rKn5Lq7t+B1ubtZSCRYJ6uMmBoXqx1KijaW+El5C702R7tbdgX4K1gjigj2xraHOBa1Z3JnaXPcSdVsCBnoqL/3i/m42zjrqsQXPAaV2NkYFseuGGblVzVJ88aHp4V4ihy4qmd6SQXWVcYlm4am6MeGqfmrOMZ7JMWMaBXm5huXdLcl5OW0x9zZesjp9ClNiPuEVUikesZaEGjNSWSnmCnbibi6c8iopXZ1h1bVaEYHyPhJKmbmp2lFGqlW40SV9xl22EaoH/gWKufW2FaoiijYFOg15vV01zdIt0em+Og4hjnFk3cdXOy/VbmA+7ay06dJ4qxpuoXkJPyKFPs71dWWzftEzMVZ4hlzwqlluw2nBJqo9SaRWo0Khal2/EtD9lZq0BeWGZRW6MwczBdd2aT+tTYIZIs8p/Yp7wdHh/qjaSRcq+kG+WG6Ql1zzDl1BPuNGKcK9nRTl3lWJcVU27j7mQccBilc49iYGRQFh6plpwarjuxq6LmX5ycni2LZF/fXR/mH2QYNGY/HVrmnmtYD50ioNclnpdkG6ekGWajmXIoe7MnMR+f5JhjnqCyZ66O4vxr3paTWYtQ71UcadfVc2MVFiXMotUg2VZWGRWw7M2Wqv/z06oSaVpW0tBlDNnnXKDP7mEN2YjSZaqot+GYXl0aTHCiUN2n0jFdCNUnpSIRZtHdf+OnrTpmWV2L1VPcp2FS5JOhZa4pVmSi4YHOKBubtqSk46npExRtFitgVRVzlISYKShjZ55HsdBn2mgoVCnSoOzl3ojmHQPnUD/h33OQ5h7fXgpW6gzi2SMim2PiLdsS8u4Y6jSzFabUomGyF6zQ39gdZCl4WDpobNtwop0W3drWmlQm2lYfnRTsqLBopuoMjGVpWqhOJRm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djZjhtiIwTATWk13gujYpr7zirR4o3AxbqmJXL9/aVSSUmR7ipyQYZRZCjV3+VZkgZOcDFN1ZFhbdHBaYoyWkq+HYsS0vXsvtbObo7FViCNRloR6Y2h7ztHEhnfDiHqNQFqPcpWel0RWh7PCNUMls1e7ZnyIPs3Qa1lDc6Ayi4lkolCulZK0/7hXa5OvVXqNynSmZMGUVIqnxUs4ZiZ4fqvFUaPGjqtRnUn1aYZwc0pIiol8a8GeW25vXLMzgHt4Q5t3o0WDbGdosGKInZNsuYpekWWDk66SpV+mrZLXh2S5kbxp02Bb1pSh6k9snrYulnugaaNaMK9OkZBbiJ5maGlMhrZYjnJqYXGXibZ0AUuvhrSShrpmjnqTwmmUpZl4m0zEknJbby7nbZiXeLoFbTfSXzyUyS5GWn1Jf8JbYQEfS0+DdmhgdpdciCCEgMWfnlpcloeHb4lQIJlphV+vZ5aGesWurL9yd5urhYd4ZYu7e3WTSW68d2/djb5zaW+moSaLmFZwgUpiUaTbS+JdTJYnpa1UKVowtqqOpmia9sVQTrvAbm8zfJZFhlxtVnGue1+ugmuYkrSGenVKdXVJhEuqg4Vucl+fk2KQWYwBp4jDi7ZpiG9bm4mBXpQNd5iEa5GWcXJ1rlFljGBniY9+SD28lmuOlJR11oVooz55W1dcjqyXcH+xtZCZlXGIgHaKjZt0g6SSr6yJs2aJil+aVW/FfGdvVLO1p6g6bXRcmo1cY4pejIllol6NWK+qi2iaWKe0ioV+o6OHUKCOiI1oeWLST4x4jMCmdp9fibhwaFRRgXOao6ygqD47XEw/fVj/nq9/lmRjX5FviIRwhHSRfWVpaoyUn5pKf3JfYZlvgbZSdKGHfFRoi4hxdXqQbrFkcJtrXG6HlXyvd3GLpHmmfGGpgIBVp5qLmqLQb1WgoUFoancjnHNemaBSrKxORJO2WWOaRlfOnHGmloCK2pRv/zCvUXiMe4eVaqKiOZ6Su6+3KoOSe2N6rmVipo5CxXxpoHleikdDl39pskd5kWpkfZs3xuV9QJhphM91XYh90ZlikGZYo1UvoW6erI50hKRpVXF2fYpTe75TdZ9jkYCDXLQVn7yKYkWZOY03XiS6rDlJTnHEcxmneZtxuomlFg/Jsz86j7SIpHOQRkClY4NNkGCzXlyonP1hWghwY2RkklysoGSCMp1TT7XltWV8ha6JSG1o/5jAdGeCdIp3pmiSoU2ua9BqVbl2wX63pHSFQ2jZiqGieFhEwKFuj7KAcueoMLLCfnCMpY5zI81rQKuPqq6rcI6XOH6yckB/jKq8cU91h86HWWs3WdtAO6ue02p1yKKQle2+ooxh/9EzQs+Vd6JxbX/cuzyTyGewl2fCQGufgZpROnPCWGiqmWCqh3c+YZPwlDYaJYiCgqh6YJOlsoy4OLTAXWdrgn2TbW6g/7t2lHR+jrGDqpx5kr17cZyQlsKadZ18h1+iYmhPrJ2l1GN/soSLYV5ml4yoeoh2o4uKXa1zgIR7p4doxopyeIpvlqZYUpGngXRZe12iYU5cm2iow2R5RaO1VZBcbHtbhI51Y5AwX2iKWrmHflFxbZhcfUqKZYGEYmCsdXmCa7eOV3liVpK8coKoorRfVm9ufrlmZJFSj6mloJqQphx+RWVvN5RJdJZ/a1COikZ4AV6zhKGCg6mXTISqgJiTfa+NkbdYPs9hMWOJa3hFOl9RZZLNd6ldv6Vjj8CJeomJyUCgu4a6iG6BatiUp29eRVNiqXOMZ5dVOX1aapZUntBskFC+g6dLN4uAa3lalGl6v31namWlgnp9k15HiWRtlqjIAX5oabKKjmeoj26mhrBpg6iSeX1fTa2biqFuqUBvR6MloX9pem5uWeNgN4iib6Jgg2iHjNB1QJp7aVtilkmakY95lGR4dF8KXY9KhXeKeJq8dZJ7h6KRaIK7imxfqbaAdT6Hdp7BuplH0kOEb+qeVWUHnpyQn13rkrC3UnKqintwyJ+AjIaRb6+JX8l9XU2GhVRUmn+qvbupqHhnlmS2aK9DT5SHdk5B/6NwSLeWjGmKX8s3ibSypKWFzHt7ZmSl5yOjGrW6bnmhiVtXk2eNX3CErIRUfVJI0r1YHZCQG4lqkKmSVFh5soS/iZlB29KDl/80l46iuIVLypKAmWxz5ZLWrE3DsTfRkz1yiHNtT2di4Yqdt4GCs5acb1doYLnmVY800wPXbkZjfog9f5Z7ckU+nV+fY4XHR5PhrmhWX3KNaYpVtG5kMCBvZDijq7w7um5/fIml8atXk5mKkWc7uWVYCmVplrTIY3uLxKiO1Zd6k4cr6kRieXyKsIRhrCCOtGuEonuK64Sxit4nV2KHSVWTS63Cf9xbWEu0kIs2aciQjH5hbWCAQaV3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boi0iaCij4Ssa7J9YZS51Lt/fbmJiySOXm9gl2OXkG5ol3pecE2XtMR4foGRl1/UhbSZqZasoH2sWnlvkIdjYXugeF50gouLxmmBe28ki22jeNi0h5Jwa2RbaYN9ephxiHytZntke4XfpjxujblZVVtmAWmS4GafnaBub6WknGJ8k0B8W3CVnaW9nJwkWothcWdHgrNPj3Nla5kBb1mESGpMOYZFrXv347euRbPH6qVOM4yIcl+UwcCQoVhdanSbkp6auqc9j7msbaHSlYhqvKaFZmd1RjtyloeHP3GPrW2Xym1MRpKrP5R6lVlurmo/SUx2ek2fiKM3b4ueZ6iQdXt7mlGWq0W4VFbOPMQzqaKVp1xhOZmFeB2Or2x5nIWaXZZ+nVbQpp+HN20zql0VhmWRWI5/VZmJq1l7Tq2gr5qJimmLu63Msa5m/6DhUoVGgZ+dXZGcYnxwgLmKhC6BeVO4R2NpWhF6tnCBfoKFL6xZZVjqm3g6b6aPDp54MfiFdVZgnI+Fhk6meHmolqmje3c2pJCMYT+kppSOKZrBSa2luHCBboF5isilr+mYWnFkV35gNXCOcHq/1m6kdE555peWEXNhaV5tcZaGb6WFdzKOeqFYU55tkjhpeJJ4qzllUJZjt29En/+DrUVtaXFqSZl4f3OEeLx0djGOhqFAV11UjoWkdKiEqaqAjJuIvK0xfnqdPIKRTYd8a3lxVJY/iFyGwmWDcG/2x3tblpqgeUKXdY1m0GylYIR+bqiZlzhQkalwd5BsXaV5aI19eYGZkl6zm22SZIGrVLRIkkN7imyQpkVJhnuZtX+1pGqVyIVlp4WsX4xtpIjTV3ysTEPdlVSi/6KRY1+CrnZ/W1doZsjSpk/Kdks+R0rRhdurUyqt2MZ/h3HHX3diYrB6IEWob02yeKfXIIJ0VKqCbsIvRot5T3tEtJlbnZWnjb0+qr5eAYtASyLqc1pAqr5ab+JRmUalUlN2taF3lINHQGa/mTSBzv2PeZZ9eJGLWaKzjru6X8BrdW+qLqi/nT+RaZ56e3yYZWHIjreJZ5KcfGCicnOff65YMmRec3KpYqVQa2N+c8B1m3ehdIJ1gIB9iHKojqajVv+ctrtyvW+LuF5MyR+LXIp5YX6ecrSGho5iqTmAiHeQfpVzf4B4bqF6gXR8ZCenfKt8TGlBn69/g2uNf29Pf3yPh5+Ve3+Cj5NpeapaUXON3JijsDatlVXgizS2pL+SnZGJdkiWe6CnrH+chLWHqXt7lZK3VoGwlNmsToiap0OIdKyiZGl9oIiDc0ybV4JfLr6KU2yXdMGoAVk1ijqNj9jbyIZgs1dd+5iEv0yIf7EzXBiZk2jDVF9zsWK2lGOho2Nxu3mdrIeEQbSTRJQ0q2N4hTiPway/QsxWl8aaYm1pg7l1NHONq3ZzL52NrjP4zEjqaYvsAapWYzymaJepqYR0koluSZTCWaelk0HYr3xzlYRtc4qhiRt6emONXVG+YrWnorexiph0hEOYnURmkoaarxmsjDuBg1LnjA7ErlNYWbR2bC3GSrKPfK9uXaRppnx+mJVoj4KGm01u1Kxhi0yDSXx/saRrYnW5eJdga4g7b7yi1IWml3MWfnGLna50mI11oSt+aM+Z1MQ4V/Cegr2FmkRkRhinQ2+b+6Fpe5uAnaKHoD2iejObRHVkkXFbc7o+rnuv15ltN5VbQq9PU/9olntNboOao13Ja8GXhZ7/gGR3oYB2tHwpcZ+mjI/Rb3mxeKA1o2yJ3LGWWWnfiGaqcmuGkraPttLQp3luni4rfrF8YsTI4aV/nHljfo9DeJhLY5+0Nlxy1FmqY8SvRZ2hZkK1VUevokiHPatkUWStR0dse23AV326il+NcmJ8DZdxc2R+ba1xrHqCmmqgb4PddImnKnixwIuDj1aZZsR6SHuZnolKWlVzY6dzi3x96GiXc4Vyk3yLpLyEdoVjc1uskzlyUFSAkpHCtYB4eVyEpPJnb0fRgVGpcq2ChcR5dWaMaHVpcmtPpGXTZpjimVZ/WFdH/5ZLYKCWdKiiU3ZYfKRRo0tga2BiL35QXkuMjnLBt2ST4pprSsCla7hxrpJScX13V8Mxkj1UrJOcQJtrhsSRSHp2gb7PXGiHzSnKTUuiQp9wgkyCV0FluTVYpYi1a31uXKrWLMOroVjExrVhQI5Kp6Z/rV9CdYmxpUhRTLJ1b4y7loBhAWNSffOpdYpSelYG6mV8fICqPrcBkaONl4VoiX5Yh6HkZJyekIq4lK52ooCeiVOBe4CQs5GUSrCCfqOSZpC4b516aUQ1aWbJZ7hbpU12UbVGrHpBcLFzg0o/X3qK1ZxcydAevFROTIjFXKCfYWxkeJkwf5dxh8bHmpFwtzxya5+OhbazdG1u0ZSvWRtNHcnSLnX3k4NFZJqtCK+xg3aDgC6Ztm1bStQe5WynY3RMvTtCdrBFiWFfAYqSf2GVpKidp1WTfSN7Tas8roRieIteUSOBMLN+iOAzdJWLjVBKeaGYbNmlf1d2jZ2lSmBxSaNQTF8mUk1rM9yAaJlNjWBzUGqOjLJ+hU73sGeOd0qQT1/muo2aYmRziDiKv057zqZbq0iasp1xjIZ7lWfhmceWhlMdSHFeSWhypE2kjolZtHmMm4HAPIuVzD2To5mL4X1eVXOULYCvhg1xe4enesZlpGtH8H7HgLRDYcr8YXGdZp//5aJogkOql0c9b48uS9SKTVU6MJKhhqC1gnKBrFiDNTZqXohma6vEYIppxmV8lomdY5d9sohwi3GHcrF2eXZgb5x7tHlQrKNwZad7r6CUex56k2J5dmpcVf+XvHFxmn1zhpeNhJd5ibZapK1Xf49ik1/tf1+ZeYGHVE6geGZGZJSlnXNrQcataWukkoCEkHmWiol2ibCTtHOWeI9V5GdyZn7KW2tAgWQxmqh5qsmVNCmKunzMiVB6NCWKXIqDqa6zlXGMeLowsmBYqr1ph1qfZLJ4Uo+llXpO2X2BjYmsTXqWZ6i7dCRMuq60mZmod0g0y8NPZJEYZdewh4i5Q5WHu0aAlPl3uaujoHOocH7/sqaGbF6sb5+Gh4OggIJ+VFxcfGPWxpKC/5dIvGtLoHl/ZV6MiXRwYYR/oayxhqC2eqw5iXVwcTdu+3FXR+9OK3rJkl+me6pxWXHWlsh8j+yXfYDCoWd1eYFkmVxgiFyndcpglmN5LI+RhBbMmyU8mo9kZjSGt6mgqZBZjKnfbGWCk1NwraRp7z5Xf427St915TKTUb6Yfpt4in+IlGI/iHNjV3yEhX9fkkVub3mmc4F9gWaLdWtRVFmboEmUd5SDTG2YkMJqmXOExKXHbKp2oE93R314nndWgKXdeFODaWzMZqUBWWecXWtYnsCTbqlifW1loHmMjXdXsbp0v1FnYHJYU3B/q6Fyk3qUV2h9zHKrdp43jVmgkJvLfpN0uJODtHhXFJmNLo2DU/8/hmhut6aUfsBBJY+RQn6lyD+ffD2NkGGWfmyZaXCwaX9pcZS1g7HHmDmSnnluzW2ia4U+iLekZZZ0qFxsmcA1saJha57GpZmdi2mMRGWsgJ5bhGBymaC3vZWSXIpzqmdupbWGi8Zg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AZKKoo3Kb4udg0VzopJHqJqVnkwwfVTO7TOCTYOms41XExpIX7xzjmtmOY+Wa0WqRnJhU1M1j+FtuV6FP5tdNKKFbHy9aI3sgHw/e5WDpkeSkl1BXb1ZeXywR758UomPjWVIg65aYGtsoJKZqZFCkOJ4mnGCrV+tdW6RtIqId3J+eEKDTLqkjT2uemVTSpU6o4YhrHmHdoi3b3eMjHOLkP+mWnuzOIB/oLZDxaWHlZPWZX2sVMeQjneFZKWWR1NHb2qgsjFVbpd+lXW3d09jflB0qrpUjGqM3XMsh3FZjaCDQUhPo0qne258dLWNhCDOcniTaGRuZyeKhb9nyn47a510YaB2e5a4MWSNEYFeoxd6aEY/iYlYcSmlRcO9ak9PQsTNznJkWmJ4kZOWzoRhtW9iVW+FaLBNvX9UOmF/s6hvgHF/x1iLgWAKXuVeUpJlrqBfaEhdjZ+FQK6AwNdwh2yEUFJFQJhMeb1rAVzIka9SjGE4jXuceIJRVVTWftpRh7SIqaqrfNGdfIZlto1vbpIxV1RpyjhTTYIoUoqgp49cNEliYdCUUJ2t9o1YZo5IpFGIduodh0m3g3WIISS4jFqD1XWXdZ9zW06wAWfPbKJZeXXlbIthWKuBiajTfH1vsXnImHyENn15lYyrqJGKQ6U/jDdSmVqilljClmFPgkCVhKFtdFuLimuHe21vu7uoY564r4+Ap6b/Y0prd3HBXJ6PbliTnHJu5INTgqqNQ4KveHCIlHSVa769aliUeV1tcIe9doesaTqckY13hWw9ipWqg55sbppskpBYeZF+YHGai4l5eEmaf61HuXmJY1Nzbqd8kUuTqKumdIB9eq6a0nKIUG21tLhpcaOmwrd0no6ZN1Kmo4+ZamxAjY2AdoI+HGxAKJBfWFPGpVJbYqRTokivff9fbJ2TZmVMjqp1GGuqy3R7hl2EYaR2T2zIdZuvgIIyjjxcl8SEf7Wc4HCg7YCJX9OdwUVCZX6T4IGHgG2rjq2vqr+ftMmHp512hXRLD6avR1tadVdNo5g9hl5et9CqcqZvZHoawi9ceax1e4ysoJFYUZWQfWpulEB/Pz5WdLO3bGvAskXaQ1bT/4VurYqE08mASY9ulIWPgWR+d4h5oyCNZ/hHZ3TGQHKdjlyAl7zIZ0dSfWeDjs6XfXGJerR7gZy6hXt/epomfZx7fcN2X4VtwCWSYjGWOM9ogIraTWFxXHhErif8sUCceGlVZ4Z6b3qgrYtLpleyhLvccDWjRoEBfoWVi4SaXI10nlpmjZd5bJKcZnrFUHmMdapyZoRYKp6rr62acMzLqG2TiZuehDqhepKFUZ1oUKaeYTWika9uUWxxfJSeWLaLjGh5bISee5WVapKLjIaIg4+GgX1+UKNwk4iXYppli5ZlsHdTj46iU217kHR7XbOMaG1hmIVoPa2tilF0j2GJdWRgdX9vaql4/5eqobF3h5R8k6CPcIuar5pga3Foa2mkfK9+jo6PpHWgkF5ucnigc5N4qGV3fo1fl4aHYZyheHR6e5D7PRFkVVSkaD5bso83dZV1ameMf4J4gKG1W//BoWaUdYa1TkhxcaSqO7yYZnKAjF6GhrWxwrBxmH91w42XdLGHgZWXjqd+lE1sV2OTf5R8Pn1tWMuaRkRPd5VdiHprbZiOjYO2naS0hj2BlGmtjWyPYF2ReWbCfBfxRU91nZlCjFJ+4lVIvJlJiE2KipCZeBdpjomLf6l8goMUXrFU8JGS60HWgIGSYObKtbxVAX5tQmvFmoJleLFoZp6Nr1zUORBdcX0Yz2QtKM5qWKJCc7ZWKnwnxnR+szpJZqwgljd9nvMtYH8tad60XtNvdqJxTGlwRJBx4zGvdS8ksJGbvMJpeqebX1etnGmgX2yacWqLAcZwX7aBpIiHVchYi1aTxm9TnIVahkdMdIa0VlK9eM+JmLuDmVm9UYScjoRYzlWH0Zd6jX9YcXGpppdyMq52z35jdZx3VZhKdJWFfp3ZWmCyl5CAkbUhS3yvgp7Ur5OoV1J5p3qWVGZ7XkeOlmyysH9fXJeLdJV3fFaGalGvpYKZyZKokNqcWoUwf1SHbj1QXWdHXqlYhT1bi5RtXqKIepZ0qIOjOZiAyVlQglpTs0d+fYN3vHh4UnXTf01+nZNthWmTgoiKsdWro3enmXevh5R8faV9nYeru+hauIb/uHe8l7+YXam7UXpBmo9lKW97p1I3SGDESI1dTyF9n4tGjcNfhW9xPJKTV4CBdTNMd3R1WZiHK4XFfMLD23VbY3Fu0YVZY3iAbHiDkW8gRgGfM0R5Mm9VTpmocY2ttV+5XT60i4ZdOEemtFdNUtxJlotUgYyoajWAb46qUoRtxpxqbp+bd4WZc4/cqYtId9ywq12fk4BIYMBzwHUwVmWaPTKb7Va1xzCUe4k+ik6da1Gqr3Bcf71Kel5dULGZTqlMpYaEgImffINlv2VGj3WnWoSEZ31JsqwrxxNianpEIHud/7KuvZqIUEAppYdKnREJgKeKcLiWnXZtnpIPbaPlsIOJi4RUj66ZR32NgaBeF3JrgIDYbl55l64zlKW6oIdDXUaUoH2Xfz5rZZK2VZmFVGiMcmaabmehaXl2ZF54fU5ThLFXSm9dZ2SBdLGTZ5h7dHRHov9ndp+pMGaZUMBsbrabuZt4irzMiUZzhG1yWkt1YF1slIBgT1NWVF9xe6+QkE+FkpWIhIN+fFCnNIJMv6BryoZYPt9xl2VvVD6jtXVxlZxZlYCEb3a0qGLPoIVDZIVdPbe3YxkyXb/cyMyQAdmBZmp7WtNnd3wqiZdctTKRY20lap6iRlCBjJDC0HKaqZu0r4FtZ9RdwIslx772yL0cnkd2KwdYLpFdbvqGS5NmMWfoOAstlKRYyNfOqCsroG1MN75bWIRTsUtPoIxvd26amuU+jDmPSYqZ2jqcwHOCeqGmgoW0bYiUQ4tjHoheigGLu2xNaHJqu6eDMbSgb9CgiYlM6mqAqLKObnR0sLRfgHDDL5ihMm+xdXRUUTCDjYxzw7VMQMWWoEedpEOOU5/usbyX0ZaAKV60TiquoSuoWtxUfXGfbFxjk5OylaV0ty6Lp5diuECNtkGfctOhM5x1RotQo7hbfmlewJ9o23RRdXmLCJ1+Q7l3ZAxJmliZet5qUJCFAcd0t104u1Ovd5clUW8zZ6mkxbj2x5pLtpGMzngiVrU/8oaELFzFnowjUnx0cYQsmLN+i7J2l4lHr3aFZVNorqCrh2Zgx3L/HYRulaFbpJZca2V0f5PNOmiTjY6qS8B1j4iilW8xapeehZpnn7lScXKIWz2Ee1NhL6Csi4lq6ol3Ubafqad9k3h1mkxgraSJsIpoHm+YhVOde35hf4+cg3ykcGB8wIqyW5Vha4BxjZOvMqW3ZtXMV0Zss4djiWord4FibrUtaUtJUXGss50vqXq7b6xMgWSmK4U5UaJYvUaQ4huqmINRdSKGiHfAZayPl3BkZ7COiKp9f7dfgnR9Uz18PIOAAYSXeLClbV/knE9lvjqbTeRjF4ZgiEFlLKyZdFOYdJy6i2h5uVpWt5ZekXQwRmB3wEhetE+OYkTaZXt3W4/FnXHJootCDItPKWhExYhGb2afZoA6gdY4X1BmLDBY6aCdd4dbvzp1g81Exsw8hGtEjZIjOJVod5C0vnFJZovIfP+MY8NlcJ2nJWSagIuFaTtjoo5SzmepnV9vp6OCZ3SFtZuWyt6XqGtxXrwgp8aEaZEa4YVMPI2ooc9bcnOcXm1+NQRTZo10JoJ1YZU2PbXOWzxNi1tfAXKiYGPicp9sTU3IKdZ3TohqV02dXqlm7LZdqWBGkaxod2+hbliee1tNaogqgXtXeFt9sjRsirqoRoq4imGIbVVmXklZTDhXY8lzTmRscqNZZo6IMolIoV5gqMj/KF+rvXlYooere0BAW2eDnFVXuie1fEWlphzDznyAeU9UbI8fm4mW5abPiNGWf7RVV0+oWoWxWk+XjXaUcLrUlIo/XYOHjYdHisGSUoJYf3SCgoBYgJiapnqiTX6ynuNjo2h62Uede3w+UHZEhupVqKIoezedl3CDlIYGynprfHefojKLnn/FwVaBli+bcZCgl8WPcHS9rF9jvoqZlF1xXKxNgjVckqA4WkeJk5iHiG5qnn/WhW2NamlmaWVZUMO2/8uPb1m4vKaepoSNsY5jjGdOl2dzf0qTfWMsaVaCfM87mpt0fI54Wy5uoXt0XYK0R3tejZioWFBMWoIxbH2IXlV9LNBYnV7qQhKHPHOUaWFUjZyViFLhVkAxbWFSMuamiC/AhZpebMVFZ2qfU2g0iUV6SKB/u21WQJ+mOWiNiodoSoLgSJ3RdGZVStec0HlycFlJKVxvg41CzmmtgZyOjWQ/n3NYl8aBZ2SNNEVLXjuTiAEjd87WjJpofHBhe6yQrmRaiJl1pny1ezJRM8GkyIlwR2nFeq/ajZGNskqQ1mWji3g9dJBA52xeUVNKb46Jbq1Qb6dsbkpZYohaanaNip9+WZGJYnvCYop2tnWlbnHCkH3UOqJ9rqVOW51XU2yvijqTx3tatrGSdYvFc4NROanFogF3pkFonk99RY4roXJ0RNR2qIenfDikKimbm2G2JYOhUGW8VFyhuNHVk4qLNWuFYZaarVl8X7Hyfb4nmF2lTWzbSX2CZW1tWomVXcAtknuSanmUa1uAoXVSnlb1YHl9VnKVZaMvhr9YZP9qe5K6P3daVmyKeyJUKUGfT49iukDltaWLM5U6hZuKuiGCkHdqv23x1r2GzJFilXizYoygl0qfHJrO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mau+YrH/OLOZWFdRPatujKBEfrFZhKmw8ElNUaCmYrSivTqsgGyaq5tPWFuoZJWnbEEvM4fVvkQ5mFSqxMuRodZmvqm00zCqV8iUV0JLauZaoUY/ioWosAF9c1MeWXGcZaBtmY8gg0Mro2kUka54bHiPoUlhn8dqZoWAiSPJlDBne4ZO7HSMi56osYZIhkWNSizDhHY1q1mHtslWnbi5eadvc4VkwG6QVLF+fFiEy1irjDjAg2vONyJWlXq5UqDUxKSppaq7g7qJp3GVcPl1GErAlF1qg1wZpX+Wj8JRpkKMjIlKjGFXpMmDapCriHmyTVpzgXBrZjV+tyyaazOIjXSaTapwX3OSzV9TobtHlHGqdCmfT3SVk6eaeQFjbI1tQDnNYSCdobSHzKFYk42gcmpOnMOKpF7DgUUWaZaDTbWCq1Knnr95fI1WtYPIY69CXOpfVY6Oh3Bda5hriX+sY49jg3h5f2uDqGuIgzO5UKM9d5BplFNgNFxnoOhniaiEeY2APJZ+hrx3bcZterTCPoCXXZS90Y1FhzZ9hLpxdWgCh3VDhKciN0R0b32G12tUf1h2aaCicjNMuZeudcdJrIWElUidAdFVuXt61l5eWZZnj4Ozh34/r6CPeV52mn+Aq5Szb1GFg36lBT5wkmxJp1idPYG8gJWFer2np7IW1IaRYFFrdq5vV5Weg1itjb1DfI2qnJ6ZeEZ6Z6ailHJQalhItFxrZnd+/09gXahFU4eFg2NveJegzSKyf4mIs4OvvIFWaLqNc5NFbqHIl5KclIttc6mRkIJhlltQbD7/ujXGY6OImH+GbaF+g8O2iXBxpW9JZ5GPj5J1dpWhhHC3iW2Km26EpWlnsYWOpZW2anuMkGKgl4+HVoIshGaLe3GMrTymiX6NxKvHr2iRf1B9VneVdHmbrWlyICaWoJhXs7yLYYNOfmFQbnt+mqCMn41Pv3hQSoSmnjsqYlB3cIOFicauhnovhEmEm7ZtcoRffaejfWhniTmAbnaNeHiUgwF0oUhVomFeyGOlgZGEksLQdIxubWmVZ1BYix2Hs2bKgFyKXr2tT63CXJeyqcRyfGOemmGRjo1aQZi9mZB6aGnKmY5WZYymc0CBnKppmYWZkUQgfXFdin9Pq0pXkKu7i6yOPZWNf6KApcCZO6FgrJesXX1IiSBweGeQQF1UsXSfpZXJa3Nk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qKmkhmSQoadau0upl0dZq4u5U1rSppmFnV11dYmMecPSgHedpmCTyoDPcU2cpXlpdsbId3IBnld0TMV2dDZSioFFXUBP0IR1a3V8f7ZaeGWFaJCHQm9Zi52BoWdFYIeij2empcRyp3CRjHRvVIeZRoeKX2R7boo/iGRaoqCfjJCBknZklXMBrmW6bqyLW4meoyxjiZFWSkCSm5ViZWRxVXjso1yfbWdaj2ykpWRcr2mmX3tyYrBXI8WKi2+TuBp/QJNvoXaXcdQson5BUK8qsG1VlptCadBjoTpgPpGwYqtmqZrTLXBQYJ5spBaVlBBbL4mUHEWPdnRLcqGdfXpOHJCdkXefQGWDhmRcWpWJ53+yR5uLY0GLrMiIdkLwsZONsrOXjElkbTGCfYZsmGDamWV6eXl7WZw+lUOUgnKtdJr/wHWMj3KNeGUBjoJ0iM2Zs4vEb19OfIVlcVshl2i8t5mIy4V4b5WyWpL1iaDAfY+rkqPGcoOgfqVjMoZfj8AuT5BJ13u/c386wJmnhW5ccNJiaXlAbSNGQtFLfH6klfZVsmWVtrg2mV9LUkJwjYCso4Bko3hqO2DqSJdnRqBzvb9zXI5np6A9iaTMfWN8Acxaj4mLYJCWfp6CXjd9qVeCb35k42CMOpR0ZYOdYJ1Yk49VWJ+UX2BfPpkyI3Ttj7SJ3ntygIVQWj1Va+SdtGFxTK0fcpZpbputq41meGSMqi8+jqujTGI9UCy8U1ZqlJaEh3WQcmhZuiefqrQ5ksTFcFlKvqktjipS2Hlnlk18XD0DkjRyRINUyZo81FmHrFnJY6VQg6RGU76VR6hrT3Cds36kZoNDeV+as04ruZ2FcFZqlrK8OJiienmSdNOPk29n03urLaxxeaNus4qaXXuIJMFwznCmtFyp0Z1V/2+YX4Oeso7oZWrTZlFhm4ybrkCyXI5CX3SPgKGPsltbcph+Vn2SlAFzoJGvlaRBaXG/gmF+PLA6fB+ZbGd5SKuWS2Bbq6u0fSh0mYhqjmeCfWw4nH65jExi5G1mbIV9PVyEvn+Nd4K1ns+FW91efTpOesB3ntOgs5VXOTV1dl+Id4u3c2ZVSYN+d7luhmJ+i1KNmKOVjt+FVql/JJqU/8RFTaDYR5mI6kOrmMMxQKJunz5PJItlS2nQflktdImNeqR1iM+Njp+6OC1PZn1FlJdW13SXjHy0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SX1IT5/VtZOBao28wLZOXF4Nb4dku1a+UqRKSjaZUZtf0pyMkGecGYVqsqy7OH9lTkowgX+GoVaEeFCSW4dSWZaGkmtOSpKoTmh+OEGUWXqwq02QrdFezW20zmCQp0WiYkezaJVyoodnammChVNncVlhYp//SLNnfq9jl2bEj5xmd4SzvIZ+gkV7NlFyRXxskzJAbpV7OUKYayatnmu3VUVwhrhaw5msd2ZvLsJ/nCOTh2Baf7/da6rAvG5zen6LfZxpkzRnlIeJc3u4mpY8mam1aIOEfJCMk7Cbd3xTonKfP5F1s43ZYOCNwqiNSY2fg0KumDKGY350ZZHOikSmn0t7YXGZWcNrZ2Y9XXOEQY9lAZvQTMaspCJ1dnBuo6/WRG7FwZd2XnnOs0ZcyVcoilt0cIfLi5qNrVLOd4aFsEm9imGEAWJwX5HjemmhYX69OoVNVJ9QX7tejrROR6V1TSZ63UB3zq3PTHaDRsh7YKykzWKhX6WXsJdJkGqBau3TND1/hKeQMGulj6iGgh5bmUNDlYlNkmBJPKFGYbCewmc0eWZIf1t5s3tffXGrUblnQvlpLeGFto+TpbGUa49gPrRCUjo9YKPOd2lpgm+XoMKUQzdom51Sj1axkHeJinCDg26Ybo5wTGhz1pdXwiyIp4dmS5l8U1JxjDJ/M43/f4WYl0iUdIuSdouLcLJYhY9IjrhqRUy6nZpusaKMnYxTsKBxNaZ5k4mIsW9sQX2mhlpwT2W1bllwRopepv+GZlgjbHhNcLtdsMXcaa90WoKBSnd5hqmZP4ltvcpymZlFd3uLHK2Jq5lopVqvdvOBToGFdJuVkZpxi3Vto61/hcOaT5pFb3mMfXuvmrIzqkxwb1hXWk6TZXNrdE00X32WlValOWabm9JygnZzoIxdbsGAe/VwWVqqnNZqpLjOgqdRcHxtlLWlv4WIsXKrJplQsV8uDMObUVzPYrHIU4GYk5KnkYljfp96fHqMuH8zfdJBjaiBKArxc6WGoIOha3mBgZP/OkVrPIde156yZlybbM+OiHhwfkSTFm1xWY0jcohhKHGZgJORdZSKR1R/tOaOa6ZIqmV7aO5loGONa6XDnmh2SbmHhImUeHTgaLhSbXqOZ09cg52EuKKGhO+tusBuUZBaoMbXkJCVRrWCm8BnnhxzzI12UnvKX6SpATTYLUjlh6aBl5Wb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]==],
    b = [==[hbnPo9fVi9ov2bZapHp8w13+hliCn2f0nV12tRiDkMySxciphEl+lwyboCpSpAiPpiwlrWWK4dlxf335f8ofkWoXkV2ToO6seNzlszokoIlYvBro//nxomsPdnlnlM52dcg6pj18pPetsIj6uwiq/QlPmzsteekclVhsmCZY1yiRk5rcm1iwuTvzsMjmiumdhWiPmN3GWwuQhcrIjlcbrWe4qMjPjdm4yutlk/2jqfpR2G0Zqfrjm79eurllrc8PeOfWcjg6eifnfjgmf5dqfGfjdncfjKY6V5azbqdycTc3bhc/fcfCj9VafdamdFe8dIahZtfcZAcemwaCgXcmcNeOmtdkeofDbjfAgfg7gAdAbIhdfkfLZVcliafuZ4bLgdbUbNZNauczZsd1fdbWY0d4eIZybkf9eveDd2c8cXd6eFdVZUalbrcWdUcge/dSfGhYfMdvg6YNejcmXzgnXdfYcYgieZhIdYYReOcgbec3czX6eDafaIdfb8d8e0bdeEeEdveGfjhKcNiCfdfHmRlhiQfxgJfgeNdfg7bYd6d4j7fKhfcyeIclc5hKfuikejfCc9etcvh1eogFcgkbdAetfHfokfibeVe/kXcgfBinj3gxbAiXiReCfujbe8aFjCiAhGiAeYdEexgpgvgHjTiqg+evgDhxgpb6f3dAbheJi/hRfYf0kehhiwdNiGeAgnd9hVocjOdthjaQgqgfaibGetezg4hLefhOfWe1ewlHdPi8excIj+crcwgEdxgGcVpl02vNUSVTrLdhvDLH88WIpXuRCnXAMTMCQLSNHyUIS7NswEV5OyWvN5Y+PqPEABLVjwx7kwduc1umYxokRsYEXZyZr1ZHYanfa6Z1dYULmzLKP/sZ4bGrcf]==] },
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
