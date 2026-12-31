-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the dramatic persona (llm/personas/dramatic.lua).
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
  { name = "Small", h = 128, epochs = 300, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,100.0,100.0,99.6,99.7,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000869597367,0.0002805955},
    ss = {0.01757679,0.02025535,0.01598125,0.02447132,0.01810081,0.01151705,
     0.02004546,0.02243531,0.02111872,0.02683911,0.02006997,0.02341644,
     0.02048667,0.01720965,0.0140467,0.02824797,0.02635836,0.01976933,
     0.02775864,0.02165209,0.01732819,0.02055982,0.0196893,0.01467849,
     0.02525723,0.03138434,0.0197513,0.02341397,0.02089022,0.01737822,
     0.01768245,0.02513474,0.01490942,0.02125421,0.02275089,0.01456317,
     0.02369116,0.02342274,0.01681154,0.02612669,0.02668007,0.01514438,
     0.02170733,0.01899519,0.01514592,0.02143397,0.02365732,0.01019269,
     0.02006132,0.02319641,0.01400915,0.02179725,0.02408988,0.01661761,
     0.02778417,0.02630317,0.01542371,0.0237669,0.02210709,0.01700867,
     0.01688126,0.02383633,0.01811172,0.0204998,0.01893121,0.01830397,
     0.02219566,0.02174997,0.01775276,0.02229473,0.0254972,0.01453993,
     0.01859748,0.02149323,0.01790332,0.02125384,0.01897874,0.01547548,
     0.02120978,0.01466524,0.01241136,0.02465653,0.02321175,0.01683474,
     0.02348282,0.02445949,0.01554964,0.02081693,0.01866702,0.01797815,
     0.01072706,0.01414576,0.01319199,0.01322847,0.01285291,0.01437384,
     0.01843087,0.01789559,0.02141593,0.01820124,0.02352175,0.01670822,
     0.01952428,0.02240889,0.01891848,0.01927479,0.02132249,0.02148492,
     0.02490221,0.01875097,0.01373418,0.0256131,0.02077591,0.01576714,
     0.01744315,0.02438559,0.01392582,0.0230517,0.02135527,0.02049915,
     0.01935222,0.02996738,0.01641653,0.02078368,0.02070804,0.01476223,
     0.02650243,0.02176834,0.01763125,0.02756998,0.03122857,0.01920403,
     0.02384537,0.02902972,0.02221101,0.02186937,0.02146033,0.01607024,
     0.01863773,0.02057527,0.0155308,0.02283127,0.02478444,0.01607558,
     0.01492395,0.02321382,0.01293258,0.02930017,0.02182109,0.01495108,
     0.02439466,0.02391835,0.0206539,0.02476372,0.02032003,0.01722727,
     0.02285174,0.0201911,0.01841535,0.02201754,0.02441348,0.01401665,
     0.01933987,0.02471036,0.01871301,0.02291225,0.02765879,0.01643394,
     0.02796919,0.02641103,0.01868482,0.02037224,0.02780528,0.01719069,
     0.02026908,0.02061452,0.01780833,0.02823458,0.02449006,0.017059,
     0.02037201,0.01869283,0.01623814,0.01134897,0.009233386,0.007793384,
     0.009473923,0.01020608,0.01112991,0.008431076,0.008530875,0.008815907,
     0.007679326,0.008882002,0.008219486,0.009781,0.01233075,0.007592852,
     0.01040181,0.009404147,0.009435572,0.01002431,0.007873748,0.009441517,
     0.006510147,0.007438645,0.009205961,0.01108448,0.01129531,0.008536193,
     0.008057227,0.009336408,0.01011987,0.007070116,0.01025992,0.007709429,
     0.007729551,0.00940797,0.008840483,0.007136526,0.009186414,0.006825915,
     0.007114091,0.01130415,0.01003,0.009860001,0.007398637,0.004613604,
     0.01011536,0.008189783,0.004435431,0.009571102,0.006782087,0.005684226,
     0.008548954,0.008472204,0.009391948,0.008448969,0.009971744,0.007219952,
     0.009526336,0.008678063,0.008911847,0.007510296,0.009406242,0.01144767,
     0.00711318,0.008526333,0.008456511,0.008410041,0.006178622,0.008596139,
     0.01047085,0.009167473,0.01389903,0.00872625,0.009803046,0.007688828,
     0.00979912,0.006908671,0.008533561,0.008282202,0.009369655,0.01021055,
     0.008779327,0.007934421,0.008862417,0.007203302,0.009001404,0.009750023,
     0.008259298,0.00975727,0.01005759,0.006806861,0.01147928,0.01018734,
     0.009257394,0.009899086,0.008839989,0.01169642,0.006646008,0.009591874,
     0.008119562,0.01103475,0.007339945,0.01008268,0.008116167,0.01562423,
     0.01167103,0.00708601,0.009940361,0.009292481,0.0100593,0.0110684,
     0.00997641,0.007096506,0.007419618,0.01058341,0.008500159,0.009958464,
     0.01095683,0.00448489,0.007902204,0.01327549,0.007900664,0.009829221,
     0.005801504,0.01027459,0.01306118,0.01018591,0.007854602,0.005259672,
     0.007423562,0.006688117,0.005221673,0.005854847,0.006464297,0.005625551,
     0.008351601,0.005050823,0.00509556,0.005994447,0.006577402,0.005394243,
     0.005512659,0.007464258,0.004536558,0.005208015,0.00601217,0.007211569,
     0.004839646,0.006131952,0.005302094,0.005304935,0.004602156,0.005742361,
     0.006553487,0.005590367,0.006263293,0.005279668,0.00569288,0.005838301,
     0.005478968,0.005818508,0.004191668,0.005716526,0.005834899,0.006065261,
     0.003592375,0.00596945,0.005906687,0.004477413,0.0067291,0.006266724,
     0.007602923,0.008369564,0.005343457,0.00883183,0.006792793,0.005704111,
     0.004530351,0.005928973,0.005394521,0.004678041,0.006661176,0.005921389,
     0.00484513,0.007950322,0.006261227,0.006997283,0.006018343,0.004831412,
     0.005845448,0.005562812,0.006657877,0.006925191,0.004908951,0.005510862,
     0.004840023,0.007007094,0.005893757,0.006722185,0.004662565,0.005174342,
     0.006143029,0.007118028,0.006793851,0.005383484,0.005176045,0.004434387,
     0.005493912,0.00420219,0.006413181,0.005610579,0.006383932,0.005717799,
     0.005574273,0.006110392,0.005269894,0.00571062,0.004062199,0.00601527,
     0.007204392,0.006313602,0.004977528,0.006248475,0.006029819,0.005017685,
     0.006164797,0.005114873,0.005369047,0.006108765,0.00599577,0.004541755,
     0.006018353,0.005389378,0.005274936,0.005794984,0.005107018,0.005599856,
     0.005270998,0.005384581,0.005967443,0.005816302,0.008282634,0.006284926,
     0.005378717,0.005438236,0.006255745,0.00854192,0.007727251,0.007318585,
     0.007202597,0.005675682,0.005612246,0.004739275,0.005096,0.005375856,
     0.009143,0.005412174,0.006746271,0.005366817,0.005362629,0.005956176,
     0.005951289,0.007612839,0.004737647,0.005995221,0.00588829,0.004987495,
     0.004104801,0.00761178,0.004756868,0.004180165,0.00531131,0.006541883,
     0.006993219,0.005926365,0.005285319,0.004289478,0.005629096,0.00674546,
     0.005571428,0.006460967,0.005335364,0.004075784,0.009672888,0.004948141,
     0.00627797,0.005862694,0.004822601,0.005938849,0.005020983,0.004766758,
     0.005342461,0.008181387,0.003692754,0.004263141,0.00487503,0.004471401,
     0.005635667,0.005648626,0.007644039,0.003735463,0.004436107,0.006322376,
     0.006548362,0.007434243,0.004498491,0.005388101,0.0043303,0.006181293,
     0.005170461,0.00418591,0.004553026,0.00601552,0.00571357,0.005128838,
     0.004308863,0.004396797,0.007279815,0.006633148,0.007003535,0.007542943,
     0.004614329,0.004941994,0.005487433,0.006297588,0.004912106,0.005991263,
     0.007147867,0.004502951,0.006998014,0.005778798,0.003764795,0.004581392,
     0.005747365,0.004517382,0.005212272,0.006806796,0.005429783,0.006121093,
     0.005598607,0.004773823,0.005980569,0.005895821,0.005325365,0.007327107,
     0.00552148,0.006560503,0.005277265,0.005668856,0.004343977,0.006117299,
     0.004535236,0.00581204,0.005075031,0.005612672,0.007555004,0.004462058,
     0.005634244,0.004089637,0.006775132,0.005866691,0.00441141,0.00781699,
     0.00766048,0.00491303,0.005552275,0.00402844,0.003678407,0.005470433,
     0.005776593,0.004701244,0.007801233,0.00488929,0.006261139,0.003936812,
     0.008277931,0.005685288,0.005894315,0.00695308,0.006090488,0.005867297,
     0.004904198,0.005724352,0.004773634,0.01505799,0.02324721,0.02140319,
     0.02199107,0.02090945,0.02342894,0.02452144,0.02647285,0.0232139,
     0.02144043,0.02538633,0.02429108,0.01943715,0.0276358,0.0240013,
     0.02557203,0.02390772,0.01974794,0.02313462,0.02323534,0.02922632,
     0.02576233,0.03047242,0.02313761,0.02655928,0.0237084,0.01260699,
     0.02504246,0.01560915,0.02922707,0.01708869,0.01291878,0.02042592,
     0.02327535,0.02224925,0.0319624,0.02655414,0.0266823,0.02429215,
     0.03240361,0.02163056,0.03150235,0.02521582,0.02209702,0.02274705,
     0.02277602,0.02648407,0.02394754,0.02859051,0.0253733,0.02264476,
     0.02593679,0.02510154,0.02338434,0.03038964,0.02207349,0.02096936,
     0.02330033,0.03115067,0.01718702,0.01789772,},
    w = [==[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b5luplqXUi5cP29ve3+Gc1WXWLCHdlU+f6KFjI10cpMBcVdWbZ9LiYmqnXeGko60P3gslVN3k56HX4tHwYFE16BNSi2pl6jlV4NQIImMcpZRf7nEXkxlVlhsr8yHJ0w+bnGZSDqUczy8oISV/4bmrctXVJiwgp91eJu+hYRhMYNJd4Kgbk7Av0CAR32Ay9qBcU+5eJJgkHisWKFAnq490FyXbFOIqY1rQq68ZxyphFF0i5yFpIqQflGdbkkBb0NJWoF+npNyY4KUYYxpLYx7bpSBgE17Y2hqVIVokVKJYsPQgkqEQ1V9P7irWE48fJp+gmh5kWWvkXq5xG5tcXZtord0XZ1Gf0eOOyaBlb+gaNarQm+vQpHEMcJaul2LZJ9Sk4q8bXovYow8vKxhaI1qeoyWdLxfYZ64aLX/amRneXdnnltndIdTWY2TK28mSaKFZHdPh2Wheld+fot5jmigVIXCjXqCmW53KX5sTGted0xEiXWWdn9YYEA+b2NUxDphTHtiermVkTBNd2yDY5Zlr6FyiI7GOF6gVU5Ecp+IhIxUp2KbSrx0V2usbnyqHpJoX4NFkXNhmWabjVSOunGmmni0noM5t01qVXNvU4tiUJZPfYFUW1diW2B7AaF9mWg6jnZjpXZeoJ16Tndho2lrbGtUmXiYpqC8l696h393nn6nX0lRWZ+ikINElJhtWHl5iHB+em56nJulU4nCWy2Kq29pcWuNSpWFg4GCbHdmf6GkZpJkhJuDmkBAo4FUlLuZrnxWZNBq/7jCsni0eINxjpcwY1RHXcCcW92giq2WhNd2SZJjgBa9lp97nWU+m369koZeXdNvWIqgantrWmpdYXo2XGvqU+SFYX08MoPBPGyY5qlxe2CCUo56kFjU4XFvi2OJc2oxaUAtqFGBdNCUWXHZiI9dl1qQXJNscIqNbEeLd4JnmnFBSqNilZcdrndrtH91bKWNi5ABsJO2YKVseVFdmGdfcohkjfSnhplQn7hUWemDZ4gWhXiAitFuhE2Pjp6hgcCDLiImcLuGkICVUZ+GoXaaaJ9nXB6jezdogG1Qb5BnvltqgW1LtWtfXWd9Rk46htmYxYePmmtgcXZrinaJbqyCfKNheGqFl3q0oneCm05YpbA8ZTjMqWZ6vWOrtpCCf5V9YludT3KETV2NdZUZip+snXlTYmNaktBUiZyRnW2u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sdzRj5Y3rY6jUll7YXV5mJungcGiX4qb05ezLW2xoFJngsFKfYFWn1RktEtkdHehqKSEPZu4lXFifmJ/qVFWd2K5k3WPxpeSckJ8VaayZ5aWkpdsjDyUfXtaZ6uRunyVe3ydl52SXyuAgpmXenxnjn5iZ7dtVspqVUSGan6RbJ5dkX1unq59fnQ6hVGNNJIZs4iEf0tFmk9rfXZxQNGGmEOp/05Luae0iTN4wCSNb5KySq17d2mtpWKru1gwmpRnW4xtzIWAnhmJpK59XzaGoImCdI+Ok1pzXFeSlXueiXeCXKiUbo+imk+namJjRVtAm6qckYSHfFJzvI52g0VzbWFDX2pai5eRdzyCiQF/Rzd6cXJ3cIeoSI5oml92kI5AVmCCh5C4coCKb32fH1a63TGctLCmnoQolqvDnJ6GcltQYTSDv87c2BZ9eUu1rXlK0V5KviFopojArXSsaW5zl46XpKFLboJiW01OtDp9u9FvZLGPR35z5P9f2qw0fCmF2JeueEY5ik8jTZX0aZxVa6+sqobZY39Nnmx1RtobZ45cnZ+G1D+vf3OMo6WIo1jJdCtzcXZxuI98e5tAgk2QYoWRYbxWtN6fblJ4X3mnho9uVHxaYYWelD1qkWWioaX/S4+ZhpJ/nndvmpimioJTgJ6YpJmeV21QaJ24hdB1oH+AumuZYJCMZnKOVNJyo6Wed6h7VYJp1sh7m02UcTp4YXiYir14ZZOIfo2ZPnZxdKqodZezj4+PtF6H2ESFXp5tw3JBdp1Wbo/AeExRtmxImV+Ks481kaaqvGiMZKJ2hlRyetSFVbRqpF2MzLdQdW97sXGDd49sj5SgV3BVisBxqlgBj3K+moHETYRaYmdfhlRrcFyhu3avPVZCbsJ2nZuNe3DanpZWgmrXkqWgna6XiINhfn1/dJhrf4WWwIHUsH5xZLgWZ6GZZ3ipmpmCuLR+2YVBfneIl32BlkhJSl5fujuJhI6qlmlTdohst5FwfqrKiYR2sKGWoK2KeHyPvn92iINB/1OXpKumkWGdPWSfya5nL4DOe624bHBZd5BjiZHMoCx3nXF2do0lhqKbkJmfcat4oU+Xz9MyzYGozJ2YiqWKQXoKOIrSQ6yVdmn/o6hGs4CvRoTMRoFYfJGFf1qrbIiraW24Yp5KQjd2fnduTGa8ZJG5e87Pi30Nq1I1eVx/iniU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WXjIZsHOs3CuKa3CfHB9nmufKlyp0ahwea5vmWt1m5utO3VZR6KOZHyLbY2FimuXRE665mtK3HBwy7SVp5WXmn6Ek2dteWtXf2SJYIyYtrWAgnF1oFVQtnGtkj7IhbGDnZ9dQoSqjGKEQTmjgWd1ao5fbYJJbW99Y1NnQoeYZqCAXoF6oapzVmpkibd5dH5he1ABuIpsbWDZkmikrXGClrKMIE9/daK1pf9fkZaKoz2AlN6bYXx6oJdUx5Kho12JbV+PkIKfgEG0paBecoiemMlxbcG2UTGvRqq/Zc9urqumjUg7VmpEbHN/gn/7j1jRWYyIemGeOVOEm3BjbV+ajjSGns53a4mOe2zMeIdNUmmWpVCm84vzVZ9vgXmBbptxocqKV3dcw7BnQpp4tTBsu1diQmVzjoeOhICkLKWSHeRURMqHp7dsgZunm5V5eMBRpWpsapttRZ9tAYmEs1eOYHsDX4dWbIA/gV6kTvB3dMOOrp2NM3mC1mGxXWmSiGlcXoJ7XI0vi8ayj1HDdGOoWI2mlsSpez1fvrOGd4pvxeavgVhztHtJl6zJVH9gtVTFauwvwZ5bmjZ+Z6F+4cd4U59Rtq13oWNOzmQBi2p/Sm2ZY1k6mW5AzY5Xnz6ToZ9vUXd1JXKRik+P1WdHwGuwa15GETWgszykQXO8QrWSwK9djYKZlEaCN5NbSGV/DJlOkWB7nYJwcx5acUOrgV+ymYuzXSimoWh73rV7t3FsknlvZpSdf4lybK5euH+alJOphm+Xj3dFeCuLwkC+nGNvZZJPjvKORpdqkHW2mcWYzGStimM/J5toa16PdGD/iF5pgXhFaWdtSWykiHU5sVZdq1ubu5ijbyyOcZerhZVbmod0wnmRx5iuTqxzXERtfI9gm3xjSJOTbLbHyY6Lg7dGsEG2pezBc5JkoqpOk6mFkpuARZ51h783MZCvdbx3v00Bib5Wr2F9W41lerCMu4qkmT1kUHGMa3a5faKeh6J7kKdfrIB7UMt0qkuGjlppbG+qeVKis02Gd3isVLHCunt9cG1odK6MmKx0Tlx2bYCeDoh0a46roK9pZiputpiUQZO2cV6NRne2dpNvimO4UsdkhZO0k2KGQ3xwtH2zZoaRcH0BvnhspqeuQkN3erqAlGTAmY+2fJ9VnLeDeXRifGqKtJN8oJO5fLKPgnx0rUNnc4KE0jZjcY6GflqTRUp6r1y1Xn2sVoSLML9qh3mdd3h/VJiAbTC/j0xUlppiUdK2Y3d8xfH/4S+uuoVygL7EaSqWY0SpgMS3a2/cR3W/VoW7mptGhaVKMfzGO0DGS3CQtENlmztSZKdbaCdcbH6/ZGJXjWdIaIpZgI5x0HonhFF43mY7p9fQfXmJtlWnoKmxbVxv1zafZIlkQ0PBXoF6doO8rqxVcL1ObMt3NZZ/qatof25DabpZeGGOgl2aWXynRcl6asJsnog8d6LnY4GNZmcUmrdRq8tUWt53WW6Tj69euo5AV2RSK62iTZhXY3GMUDR2NH2CcniDWLZtMY50q2WZiEiaUNUwc2SBUWS+k4X/eXhReJakbn5KNJWvhbpFqZyfWFBdlmRegbJneXx0fEF6h3a3kZNAfnF0trFIpbo8kw9dln6AmW5G0ZgBiFugcS7RhjuKbyil0LBAuWvDX2ujibNrnTLX0YBgXF5AjnaAbY5YVHWDvoOcr76MW4mJuXd3QJagXqiElGQgtpaLZHp9kpy0p52dc2+Mhpmit5edRDCQMldvmJLLpIG5qXiHVgqQncPRcm3/UJ5uZLB0g4Gai3qfacl1dbGij19kjnGWlHK5V5mkfHOSh+hVQ3CPIu2bxW1BjYBqiEZ45rOQi6SInKNnd26khoSqjH58XHltXGC8ZmGngqFytrZ4i29ndGYuk3x6cXrvtZlVkWkwp1qCWF3qj5irQ6GmimRqc6hPvpd6/zm+sTeKbZqDpTbqskpqsom6l3myzWxKiHvFTPqsq4OaXsVWXipmbLCrPGpNSC6VhIvCeW5yY15lXVpeHTuZ1ZSpVZeSj4++f4iAUmSCZld0S5rUeX6TOKhUaok7sn5Ykax2cZujTZOhqJlh4be9a0dDjm9NqVxhCaeVgl+yGrOM/6lsmHtjwJdZ9qh3P75b00xQpF0emjE3atxen0yza2eDWUaSzoVre3g+H+NfeCxmaZKap35LtYKwvYYmgjqawVHKf6pthI57abVCkcuQPnxnbyteT6JLgZOrXWmhcJVzXY2bgUW3hY+hsHj/eolqVkK5jYWFdHp7lHmaY3hfnaqRnFaIUJqAqYLLKaN8nmVurMGmiVm8mUyFakdslmyQlHG7k2avGaWKb3ONoamzek95PqaEfYWpnpiMSGZKdJV2hWCvhMyFqX1hebVsxHSWkomCfWJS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wpFnnZBGieCleqR/015aYGqjd5CajF3HVYOcpGuIUGurYrA4LqCIg3uhgKYBsnxPsKFqkl5if3OjY4BsodXM0Y5pvdK53IeSbT2ed6GllqDcbJaIqWBMw4EIkIeCk2CZWoGdnF6viWdxg5KisXqqQKeqZMaNbpBgmZLVk6PFYk+ERYHmjWwJqp1vAYJ1jEjDakGZYYoti32FQ2LCZGS8ncCwKTN2aoLqTJlpk+p8VnlAhIp/Y4F+VlGN7oJZeYF+NF03WJiFJI3jx5i0hmBqZzywe6CN2ZRWt5CKdVidb3qR319DfGPjm3GH52TDdoP8iXLOKJqTrZiDaf8VhpNYSH6zbXF4qUbGq1Q8iEDRd87PZ9avpm3fgYmhn3p+aa+TnrEqYJOSg2xujnq514iIZGAzZp+jg72gTaZ9X3pMLGlTxCApUIBKYpZvVWh/g3dEc4dVii+fV0iSo2+RaJWmlsF4Z6B8pkGu3kGosoW7Jqp0nMZHjZE4mt1VS0Wimys5y1WHQa+tj8WOkFjCcVXVwNwsrnpUwJXRvzGhtm10PMaJq3Fvq417bG3COW5tZDBHiEmQnUKwanhbdI9TR0NnhEvRF3t/g5aMQyCEj11ABldeviesNcB6GpxuL/94j6nhYxswlb2NXONlJZtynqI/v3+bXypjRW0495k8T6MhkJ4MGy/AprBJLLPWy9OKZZpDf6WSh7qe1X4qeitUPW5rQIOSlvpBu5Okm5+/fnqJSXo+kLFsWVMrfq68kWKOZ0ZCRXZgRY55rbmoxIN1VZ2Nm4hkX4p2g2V1W4+/UHTUrG54ZQGkUpCoXr9VJbyaKHiYVIRDZ2SlW0OPYYIgoV5auX8ugJJRlE98bYuFwEj/b4TSaG2mXJ2ZJ6HWU7lWMJ6tqnNcWpReM2WxRrGGyVVWnHqsfKe1dbqMh6alSqdfU3t1moF1N39peyhFUMY+kWxYDW25TZ5Shz9cjF21aqKggm1FlnijkVWatXPDSI6mi3qbZYBXrXSEo3Uw1SGPmWUBq4A2XKK9csCJZY+lrJrN+HRnUFZyj0mow3ell6Nb0LiTTYBmlXIPmpRwj4eNa26WpVu82SJxboqOe9tVdYZYZ12uUnV9q4ylpJNebVZebzV6r4eMamGIWoa8XraVVqXFanJsgKKMirm7i5iLiYsnsXPQbSealqFZWqCyjbWEMY5fWI+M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jKYTXmbtMrh5sGhVh7U7b4yq1Up6pmRhI4+eN9FoaM5RmbPKZ9vOWgE2fnZpesU+mEFfl6tIpXWIeCBgYkhvgTeVbYHgYW+WZzkmXI2aU2cUVnFkmKbLdphxUzJ9xE9FlIZzlkqAvol2nWJwoXXcqKtexWRTcqBhz4Fcv7qMpKdphFrXaX+6bNSZh7LAXFi4zlSzebKqaF18q2F/L3Q4rLDcXqSJVni7mzeWm7hrqXBmU1aZaKdnW6OMdauotnmDjH9ufL1oZXmmQSyAVcp3kLNQg4L/okNwuXi6vbKZqFelhRWvU5k4P5etu65dZ9drhVdwbYRhim5NqmhYln5giVWww8q/SHFWwEdqYN3LoKqRkNOjcqhmJKGidHSOciFuq8ydl222VaZZNoRTnGmefXypNZRf1pV6LpF/xLO3ZU+Rerg2qdE+pH29XTGvYF+Gijishs9nxFpUbWrJrIH/pqWDbNF/s288aJ9EfZdXueKtRlhUknSyeoRdfq1Wh5S1fZXJoX+XoUXHTLtVxY5flb+nnGBrklKwjJdTcG5deV68VUrHym5vxJdIO3Rxrn9LiJ1Rg3+RWkZoQGV1amVVVoI0k2qLhWM9U56He414r5HBR7SYua+YsreZwZ+iI1N1npEBp8dsj1GIxJ9WckbYhcSYXzqSdGqTPrwy3YadR14+qoHii2KMRrF+ZW3pa6H/slx7dnGBTR2lQGeNlF1ObWE4abxNMJ68162EdqSeinUfiWxagZx5Vh1VeKCvlkV1e6BMYFxrlWBQjYBRk6T0WaYBfbh5KGo2wKbTtMGxzl1inYrQWYNsIZ1hqqehQLO/lVRUdqihfVeIZ0xXbpCUboGlW8pEpN+4vX/FSqSVieNyWaJPp5hjZJ2lj5mrfWZpkJYpcI9VU6d8h4MwXpfOV5YfKVo3w0BfoqV6mduHfuVTeGOZk/M8ZGNxWV29Y1nSkYGHhaeglpiyfmutmJNpPUaplP+TWeYvxwFLpMEjXWyQLnycq55RqKA/ma9tVm+1pZ0oZ4VcmYuEjI2No0C9X1KYY7uWbmKflHdokqOoyERkaWxSg/OW8OpDiYKhheA8nzFnwWySdFqIVLu6b4Vpv1NbfZvJTluxfdMsd0FLaEBnNzNgVnQtdbTo1nyBal+Nb3e9o325w6NRa1ZKlY3/baeLWZt3MJiSkWOOwXu2Zo2scX7Ay5mbeIaWgYWdaKdbfkdcoH6gTg6XlXuhraWtW6OCWHc2jn2UeI9uMJJ8nY5SfVd2V38tZmx1ioimgGNxU7RoiaJqe4F+dJhcZo6Qm2uAnqemso2NZJSfgph+fm92hISmbqdzPb6lqGiNhOdhe2gdR3c5hIajp3B3xaqCV2OIkb//a7hsn4STeuaCXl6Eb6Zfg7doX5W3U79qOWNqnp9toudxVa2GXLhgpI+bRIqXPkVf7JyccsqJX6+Yw2h4SD1MXbJopYqjbWqVtX6YioeAuXhQTJjvfHOcs32wNIuUfo2Bo5MzwIrsrJeNxaV+fopAlF1xrM/uiI+vhIBBX8efyYV1eI1/o6yY4KWZesBv+mduqnMBpIqWa3qTWkZ8d1N5pTR682ZilHeLb9uaJEcbWmZZWYuKaXm2pYdNlXyHZI1sU15bUW7OLVVjbvSTOKqxzXebfn5tcsRsXXBWmeE6pM+pgnph04drWn2bSLKYelqkcIWYe3iagYinZo0vXk2cwXMuZpiYp6mSc4Rkm2mSZm+dRzOPi5WsV4ELfIWmhbhrb1evnJNmq6aCaEeOUUBkUYhbpIR4XXdOsVk4eXVrQhR7goujVjJvRIZKh4M/jnNqP5oBrWmJkI67n4XTim6of5Flnp6sw2hfXtqGTMyUVaFZppKxwEKZc585pFqwz8aGfYpPuaKihLKFwpyTJ9peiWVCQXf8kW6xOVpCemlqtp5yc7x3LIaRdYWmVgF7VFVTjougSWU1Z5VNZYRcYlOxdJZeeXWPoFlufYN9iWi1vN+UUnOUuIKsm5TdZpFMlK+noH1leb2ZSZxv/3+RYUlpX1+DaKWohlZ3fFaNhoqVz2FUcoJtnZxWlaHak4WK5HdkgI56xltW0WZ1bl15XISAd4WIcoammF18nYSGWZdRYXaIZEq2njBueHRYcHFlZ5lDvFhmV22cP4VkWKFpZW3QaXWLXLVggnpYUqZfnpWkxXKQiVx0ijidiICPpbUtWEvfRDGeqop/2pRgYnBvg7jbfWOeOFKas8Tqw42ajE+L09VoXiS5ap3Aeht9Ov+ST2KDbCvbZm7nF6Cizpe/XD1/gsS6bHxdHEinf++1Wr5ap6mAnbiQZLQQb5RrbnxVlqrFbIo8qmBv7aV5UEGmZYKme62EL+Gtxk6sL7mLnJKLSnBHSmrEkqGawq9Hj6GBabOYfaOWeNKyYdylfnmGmKRfgFNdYcKkAnl9YXiUV2xKwbk8Wcijem2DjXSFZn+OkSZXk9NxfoFVg//iZWR3VJJdgm+MsFZulEG02XOlf7S1sWh2NqCUfIewlFRkEHwmosCGZbhiuNvAeYSNpGnCtv+lYImzk4ejtXZztoWETpvyT5aYoYQ9xDeu2lmudJeAea5YOnYXmaU1YiR8RpucxIqgfJlVi5jHgJJ9gHlt5X2zqGR4P3l9RWmQjchAUKSNWKcle69Hd1R9uRxnmZGDt4eKcbGKV0uItyFyiXFTk5c8brh/mYKSrW52e2nbibR4MwFYWl+VtqJ3sbaxbok0tJSwhX2hhrijut++pdF5XoGRfXSgVZ57lLf7mJmrd4tgc3ePjG2egVeBi6uDrF1lfzVwnpSITWalP3rPhF+1ezl/cUqUUlRggnJUo2Vqbzt1eG7NYzRPjVuBmpFytVuhn2K5lERgSKxQWG1gWIpgZNpvhY1Vzp9+s6WBI4KKnoF1fmu6e1CGb1Zren1SLIt/cai5OJBrwejTT8qBiXBfqZKnrmqSZZiXMS+ibrlar+5jR55zj8iQRnlZ1Y+SeEaSAS5aboZvVJeYqI46mYCznTqLlzBDhlSjWWSCak5XgcFDhZ9pRkJhmLGJuMBYkJOOoGY8oXJpb6ethoJ4nop6hmWXn4Zq0YHChaB0vsB8kXOBsnhwhJtivrWGlXGZnHCMcGeijimfq5KJulCQeKaXXnAeFnyPnHmi1CZvz1mHbwE5mH5vpZG6fXVvQVWPTKdBT9moqYqXiZ50b8KkamRAYUQqsIrLxUF7gshth4LJhol1TZGwq1WUyjxhyXOmg5V5lqODoVXeapz+Zr/dkLy+XoxJlqqft2OdY0W7lI+IVoiSnXG2mVGOMoq5NvCLY3IPTmOEWY2NfzZtM6dZYnKmdnABhCiSX2+YJIdgh3RyjXF7tb2dlNpPfHVobH95cEZvc0rcjZeVe5GCkJBhQ65SmpqbV1eWmHZ0iZ6KjKSHgZigkaJ2iIp9e3udfp1jfn6Ohnl/Qn2KYYOScpd6c3CBmVl9pKxybX6aqI5bsHWCg3ZYOnxugIeFb4RUcoZbcXtdhmpneqtzdW+fqTedlXSodJC1h592friJlLKjWXluTLWhhP95scRYc4aGVaqFrGSEnXtHq2s/bWG+dDN7tmuSgr6G/6meg3l+qoxbj3BbqIV/p5VfiF1Iq1B1cJ5S52SPqGbLlGSOym2Nfk2almp/PWkqOVhmnT9qlIthioVhXVVrd3hsfZJxarB9TIrPjY5qYr2uuKl5fYhJjJCoU4phdXF1mW5voIvFgcjDc5KDoaN2ZnBnX1JfJaVHatXvgXup0KE+gJGcrKtlwZaFmntgQ45hc6mYp2jMpTfXnLp0l9lzcKONKUKoET12cNd9kIBDeQE1dbPFzYSXFlypn3CcZpevVqSCKVFdx14vfa+5nyC4poO1YLxtxG7N8qNPwlmSxWrflpKSYo+Cx62Bar6Ieoc2N1F9yL10o46IqHGDrWfFZpmzZLJ3bGKjPv+AZLZyQ6udkFhcfKFrXLmFq02EzqQ/u4ZZjcpUuX+Xo4Gomo55ULKGjVZefZOD16hVVKZBclFTrL2gZ1uskTmCaYagfGtpV51qjx+GeqO9iSK6cYlxk8awoN5t7GJ2PlRb15bngIsyCinCmnh6Qml2jAKhxH4n6IRzpZV0ha6iYKxeZqGEtK2Os15/q5ZSe7FhUonEX4C1k2mVhXa7mGaoV/8fEZZWkVO4OZAPjmeuvKM2pUZhHV1Nd1+KXnLGNLtvf5B/do5wLi1xU6eKPaB6OE97ibFV2oV1gll/eW6eo4XCabW/mkGMnjdkp8FTmLCNNXZYgGea4JKIeGl8bpXEo3CLnmXIQY2cjAl8d25wnWt1h8+Ni3HLQb6zL01nw7iVbz+vhld2jqyiOWidXsDJaKV+ZUABfXCz8KJMiZkfrc14w4Jsu560bGScga1OuJOPrHZ0gly9boOPhnOCg7piXc5TmIpsj21Uk4iJyC6HglFSb5ufYOGcguhqq4Okh6xFqHSOhNlbZoZvZ9JAZJGNippbpWCIvZhiiseDis58XsGNonuIK36Tl5QcwahxibiRhp1kdmdWf3pwi2L/azZmhJime1KhsKOtU3J2bWOLpLS7hq+3dYOivsYJmpnjdo6KqX56eEYtiEyQjb+agGE/soF8iF1+v85JtImupmluoIuOYnCSi65eHIGfoUs8i56lemaTho1+nEuVqmOVgZ5Pn5lifmZZmV2aV2dh1WyXeZUBWIVremJneT5mabyyOamyrXNrZJKKlIR6kpducslDhNpDcYxvo4VbplxKgpmpSZOVQ4duuyVbe9J/kaKR0cjBb30k0Ma9UEpiIKDDToTSncKcphqsJY+zmIFzp6GFb4QbjKFCiqK1JGZkegG2eMtVtCFTtXKhxnuFRqFlLIfDnJYmi5B9kzh8XOBfmoN5wKMxtHO9pl71sDIKiHSmh2U1B4FucX3KbMNmcZl2SlJlVJ7HmeYmHWrVrs+VnXCScMuhs0CAb1FZoXJQo3+ea5mxXn+Cs/+bYU61g52EVqlYdIcbrZhZWLCcJoPYUIFwhbaMPH8gbH+DXbYlZG8mT5KAsmqjljeZjqAz0KVfg3mqdVJ1UCRsgxo+XleOe0dxjHtuqpF7hVuVpl5MWa96aV1wxYSujotaZGx+fJBHj8KloF3PbGt9qJ6hsF+au4qq/6F9lz1G3ZlX4HqGpdKapapnczSbir+rlGGPuJlNvG6Ihn1pTl10ZkJSa2CHaH92nIQqc9Iye4N8jnoxlIdXQojYiKhXRK7Eh0BKj0hrbJWOgtEz2LBlnMmzkEKbbWd9Z2RxiHY5rZJ4e8d5gUfUaZSJqZmaNnhSUHJgqlwzfWtdjVKRcYU3fi5UeluPc4JUjWTcYgGdkm9/fns5l28zjk1fTmxoUqa/nXeIi3tyXwl4bW2jpobBkMVag2Wve3uYTn6kgWZ7WG04Ynp/oclMdE9oibxTkpo7lzpBuLRqlkqhmrtuXsNtQIcBdcGUdoCAcm6GpoW+TZMliGjUb5y/V6NSe8hlbo+PcpJXObGUr37ThK9pl6gx40aLtKJfNnuAx5eNJ5lydJ6QuT0zY5tjd35UQYx7WY1vb1xMW1KmYV+2fp5rR0Vom6Jbe3y4hVWUaYvWKH2bjGKhWnRzomWohnV8qErQaH9yW19nfaGJPXtoupBqcKBeo72myX61Z5NXnFVshHJupJxMj6k0ko5de41OgjlyRW9/eVSImX4vuXOpf21Hd2JOb1ONuYVve0yJkIWZzUgogGyckklsrZ2FPYxTI5WKef+Oc0ZMdLCRmuymfElHsIeG0V++qkx8iImWCJBB/pU8WoxtyaZpXTteYG0mpzmJml1scp9wfiiqRrKrv3vXtoZFZaVfh4M7dc5sc7FEoCrbhxdjmpuBS220g0W/LZHkOaP2tkGcg2SHjoNxhqHPfaRSrsWe40OcOEOocH9jl6ChWmBCrqBXk7aKWixqAceCoIx4oGG7VuKIZ65Rqs96UY5mnk6Mpop3fTSPqzVNGFFsY0NgNXdYjmWEt5FRzLifhFaaUW5ma1pUi8BzV4V9dGGVbZuRAWNVlJScc3eVOW91s23IixBzs3s5eZxyjoyGiiZcl8LaMSF+hKmolVOLgHJf1aGnZJmInSRUZYlbm3LTUahOSHm3oWFvlK9fvalvlXuReT5+nKaSP1ijbH2WdZGQlXA+p56ckn1ub3dOek6EqY14/0pohHOQdmtsfXC3cWhlcXR9jGCLsHKpzrB2fnBednqlgHhzpFa4uF1jhINVQoqBf4HAZ4VgVX9qk8NefJaMd7aGZKCVo6TBfsCNbJ+Lf6SeVGm5kJqlcJSSVIpYZ4vlbUBYcneH2tOiVXpjnuuamXfahMJWkIbAVqGT10asc964gwFAUrFvmntn1adMda6mbkqxl6P1coeelVRtZJl8jXR0bHKUln3OdzeOW1ddQ25io9qVxohOjWZeXYN4bqaDiMXBhZmI1HGnCjZkaEqYfJbDSX6g7Wx4Ja9cLJw5bNNakUZ+VXdjgq+BnmFDbKCZVMSDo33BllfbZslcfJ6vcI1uVZf/ZY8jlhcVwjdo6NZPjIxtV68IpoSTpn2ic2ZSiIRfkr6IcZcTWoufNjHQcndaaoS1QDc/ekm8SYfsqrpUWIFTlajbqXBlfLR8bN26iZBbuIgBmgjnUqNrmrWCtqi4dV58xsF8f4peNHiPV4nInJhxeKKTQGdvhlhsLouMUGZVSUWtVGNld4ots5OJf6NhU1zQqJJthaByXtazUNOlXXO9y3NIaYZtl169bJxTqcg8VVdIuGBEYFN4VxE9eJaPWjBOtU17fRHJdMmZkGVfWJ5Zmf9GnHmTd++iYSmXTJ0rqbJnlGWjdJlgvX7AdmqKmZyrhGlsknDYk1yUfMKAhXDMai2La3OTXbiIYrSPS511k0uyOnuot6Vexj45eISZaXiwSdeIOwWBinqbebBalDRPsJJNnoBa5J1hdafiMrR8zXKfoIOnWzfGhEmWqZaVY2iTk2JegreXjzlSUml9yGJ9lYh8go98lElqbsN/gY5em3ZPoct7TnWCX5ZptZE4AX6PaaOHjmZvqoOPhVw4j6GBd2pNvnqrg4t2ZXZ9ppuAhEtTb5JpfISgjYNhmVqGcnp/S2CC8p9uX1yJlHCXcFRfZIS4qVP1bHhPWK9rk3xribuwi1x7upiN5Y9+unXEYpq1YLhyfY0waKGnkZlPVmGmhnGGfjSLkI54e6GojlA0iG1NuiV3TlBbP5KEbmuvpW56jyywoalLdoV4m3SwL6pqznSDfGNwfDN/fn5idyBWf3Fben+9rMOJSE9z/GtPogFj0sZqatKSZMF4q5xxr2lcKmWVWq1lSbissoKks7t/OadkvUrAfC5vkYxtc7xCkpOQtYNnMEeDiymObnWfgcOfd8KZW4NNppZsfXlXkD9ne6J7XFaOWzpmlNSJnJt4sGsBoWEol2ZhbGN6rmCGj4hunqOp+52WoGSSW5cwxsfAobJqkqu2f7h3rqmHbbOVlEqAcy88TWutUGNfyC+Pga1KadbXN5Svr31YApKJiF4vN3nI7SZpVq+Jrm+aayjtZ3WKPkCFQ2Juq62v4sKqhYzLVsdnYW2WirGdqrE/x2xao1J+RG/WuFuYj3ueXLd4d3zBqE22bZyjgE1JkAFfh8a2Q26iiaNVfaKNjI57fvB6RLiva2RtgJmNi5RtiH6wfZlpnWViq1+Yd1A7adSeyoGbb3d5f3dHaIeWc6VojmWIh31RYYBblVuYYXWB/2lxjGCSc4Z4eaJU1miPfpGIfG6ynZlLbZabn4yeUJ5Qa4dOclSXkHe6qm6JZ5yMkHl2i3l6XnNqfo1/vGyqfaCEm4KTj5qUdH/QYW1mesEMtFpdqWVLQ66Lk5y3/4dMaHh1fIlvSk1TxcKLQmc5eOhSXWiFX3StdXaOtKNiY8NdamRjt19el4pGfICcdrGOa19+gHV3crSQiH6OLHqUq4aTdMmUb4VxO0Z5f3iRf5mvta+EbFiMlW12ucKVXUODqa9Op6B014BhUKF8ZchOnf9zQIo/RlyTdn0jpZ3CC1fRqWGrj4NPcFixPVagoIbDgbs3kFlpi+6SlXlfUUKhcHh2N29sV1pbSTmombS4i4EtX4N+gdk2Xmo4fq+Sk0K5lkOHj52QhTxCg5qbZRqVpSVdmWt/sWlmlGR840eIqI9vWtOA2W1owGCXX3mjam6UpG5PjDmuZz6aWk2sd6Z8L5Kgf61ha3V0k6piUEueS0VCp6Kdb2ZPp5monP+8TGRSqklv22eNO4nNtqB/nZ2BcGpej8+UXXBqskNZrYZwmGGhozlci2aUn4R5qWtdoHZElp5iwLeIoHlxt5OTcKV0gYV6jHbJs6K7nIyNdqKdlX1facqPzKubkbNlg2k9dH7OuFuZoGJgQ3KTtzdapn6vpTBwgZJqWYi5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h598U69uaW6/kJ6ttm14mXuWW6qkfJJnSq5OhH9bTnJff0IyVniUxLmNonSeLHxcxZqDYGNkYGLOYmxjOap/b2X/l4qic8mCXGxMazBmctXZcTWIr3iLnZLbl4SGdqCZQ42iQGW/kVRrqmeEaoWwlK5Zc5ycnFxWXI1snqGS0t1baLZljWGZOJOFYIBZh0inoZCem6+DhbiQe1Jl0J6BZa3pen1XMT2CjcLRpYyiga94aq2ueXl1TniJc55uimRtspR9jeRtt8E5K7+8m48Ec1N3rnfBeDhltXxmSIk+nFk8le12sPSjs5p8U3gIGmFyfL2uqqqbl62oy5dt/21/Q1lkrp4mo3fCk7aaG1d3mVbOuqNwnEmYOlFITZxZk4Jdj572bTVifnWRq199coNnV0VQnJVMXEpvvaFysLOUVb2GtUl3o4d0MX5tVYeSgyrNg5onf5J5gIhkkbveiHJUttFhL21zcx2spHaazNlsmLGeXK1SY4VtU4CWg5ORaEmvq9heiUOqemFgLXdgI5iygDvNnkSVb4q34zOMVZhlk5GaufCRfmCzt5V+4H6MbgEHZCpteMhYtoOTppaktjmmf4ZkmEVF3o6TWi8+iYVGWUF5ZlSbU850fni7RlChm0ZKh3RlyGOJspd9Z4E+470+HXCPZHOUhLa5i7RAYlevbNBhYER0dElmwtBTjkNwlKgTYojRtLSokGNZpKtLSiiYcZNrZ1h9YgHRh4yMvZqYwn6oc7NSRG5npZO35WhOg8KmsHVsey+sgP+Yh2NJn4oqhWBtRWFNaVQ7Qi6Ut4ZheqdHZzVvw3ZSdNeK2JmdqLFDFLJianufjV/SjLyTgFvR+WmgnzqPo3Y+L2KBYLFAQlWmhqBtkF6ZQGyHZ2ZQn2lvPGFhiqosnlBbah2FfIndeWKpbshygIORsZ1RNYo6jKKYmpexc2KqbGJyao23q2WYiYCJX5CIapSGcKF7loq/a4+ciYp6jnxVro5zdoDRZIszU5ZTsbZhgVmpWoSrd3uhWWp+UDqtTJ2LR5iYZc78Z0+4zk9trWA4r8Olo412Nv+Jjohhp32Jj0d6nZhXbJLeRemf04+NQpatVG03qH3Nk3VSp4Fet/e+TlZRz8KXy9o881qphYTEmq2maeOZXp2Rctqtr5Bvcl+CT6CUXseYnaONmFqzf1CwL1eEr9WafqJDi4pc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cDtGnmy6dZWtZXOsWVl1bI6WaiSdbU9p3YuXx4aUor51j3uGs39hh2SarZZAgnUoUEqwe6xlWq1SnpHdL2yUelltczU5X6RMe66YibVglqMgcHiWaJGxnzbM07V4W3BfXrmrSGNoWLR9n1ZhqMGbW5btlq9bvYOTdr5aXndrYIxhZm2QqYP/qH9Zk5xWgYyBQmliXYCfrFe3gndBmWeXhmI6TJZ0eLHhnZhwbpVyY7dokKlwanWIOVZip/9it2qNW4XGbpzGW26gZFNlVo6Hv5hXXqllaZBDx100kWKBU2kcaaRXdIwOlX6MzXF+adw5bGtE5GNcon/jv1NpjdtqgJCcW6JpsXVBapzfY7y+dR46N5aNPpy5g7d7cE9hT6lufMrLdoBbW5B6tSWwdoaV9Vpxhn+YaH6LeoB8mZ6wTKh2r6upW2aIok5hmNcrqSaDs5NYXhtAbHlmyoY8XV5aaWVse+9TojjLSEeWpI9ph3+3uIZ7w8eBbLFcfZWDAX9rXUhdbzlAWEh0iI7EjH16w26USqnIlpFkuKuJuJtCdr2JXG1vmFKJbYhxK1p6e6JoeIvCqEaFi0RKpH2wT5dnq1TfcXqnkIZg05alWy7MnJqVlVaTb8WYZ3j/Lm2+VMt5wMO5mpimLWOrfpiXI1A6htJ8a2ibYEp2S1830Kypp0uBbb+gZ3QyWccdgrk7MFLDxWCjQX8sUJC1L3Rkorta2G0ZV3KwoXTdsYtaRrBQcYCvN6yjqk5C+Z9qmgtlc1tq4dhcVkgwb//OVIMZf9fAYY9Wf73cf4/IiCvnRKGHdYWphVUdc9DUU6pHasxSgKJ4eMW1emxMh3dUqmmetXXYdg81+KKObZrOhnKCRqlowc/RZorIrUR+im5ikj5hftO3Zi2tj2d9pLrqqXi4hsOmWbBww5KJm5J3r3BxxdJNi6KE3v+2Splubd2USHRLpX5lnameXmORj7Kiq0nOaW9FfyJXdZ9kN72HM11KrJ/Mm1t9XltjjJ6UfLDFsKNAtZKIpHWkcG5uaYeIVphhnntinZMxOIVz1k9BOIiMgKM6o5O/vlQoZHmVPUqXY4DXdHtu7pKyY6KPqblnap0+QnM6X6nCTXqEjW5xjXHAe2ljxx19tUK5en6qpg9zhol8d5Gp/5lnaZRHcYVsX4C7foCnhMeAdLSTsHZgk31llmKWhJlmda2cXKXJdKbHTZmEqG+fem2UkJKBJnJih1aOWEFii8+juE2HdmROroJ5qJ1XaYGfWqqGbUSXj28fzUq1RntZon+VirK+lUulkreRTlx6jp+hbKGJjuWoSH5EpHBkoHoMlHO6J31AxJGDYEqFk4ONwaBfmHGqd2uQnoS6tY+2jpd/p/uleXaoY67YKmJsQ69RideedlciiWh3rFb/eaKtkE++b71Pn0dqvCq9kmV3WmDDh4ONY6JWn5OkPICRgntryaR+fJy2hXiwi5NEjbx7kL60rYmOnUibegGbkGqwh698YVCVkYmrvX9eN19reUCChZ+NpF2XesKQYHxnoWtScXGugV5mXp5fuIRsjE2VeVfSxMhbUY57WXHDZYJWd5+NYFWFZpJvz3Bye355kHt3g2BsZy11aLqZQeFUTFyXzcuWm4RPZoF7qldlloZgeLVMfERFYWaLPm6Vg6lvabN1LAFueiGMel5JgJ6PiRivp2JMZW1iSziAu6WXcl9wkzNOGXaKmp3Rh5txYYlga3d/eYJ/WJeMU6hmuHWpfH+eYIm2hnFnntCtydKpR39gf51/oWlxVY+lbmdFgZVKUZpHapONc4yGqpGb/4granZNQZRhlnHPfJmAooV8bYlcdLuGXIVumpNYckaKaTl2TFOPYFOtz3bQU5KeeGhdgL2NYRJpYnVagrCBhiuMg2ZEbpc/tUt9sXJNVW9Wp5Wgn0yTqWSXm0WHYUWWb6aNu51h1WdNW2FtRqduk4yCk4uKbYJJZoGbhF6CWp+kW8Fre4xefmKeeHCnaXWe171UVKGv2JqEaofSUiYmZqJ4J5qVLWWRk0euZzZmvHdSrmE7iltaj+pfRoRrZqOZTix0ggGgn+Q2idtenHV9mK/6KiCVfHZqSirFyidzi5RJ5WdvUmaaazhsaJEhZHhoZa/SooRngqp5an83XUIWCZCUykRRen16b2FSnkNbJthlEiqUhoRjbUtvp6/bYn+/kqR6kmZZvHTCTVivg6t0bZ2jlZBLyE5SKK1wRGJDpMNKPYiJTbDCclzAtKWQjs8Ve7RNJWprAYTjaXE9dzuUIJCDh0A2sGBhf06gdba9nY94m5eQf6t5skBVfZMBdpp7q4RYc5TLdZI2q32BaXmHPWVWmZ1hl4RsoV1KcYpqp1enTFzOZTGXlk6FfcegUW5lcYRibvl/ukaVNVFUbqdXm2c0bnI+j7syUGqDsZaLeE93nLZbhXCPd7iErn2Ws5h5VW5KZ1qjejNoclRHnIFofXkxcsGqaIGkinteaaeabbeHjr2UjLVzZJpux4CVoJFgrl6BIU2Gu41CinBwaIWelYBl8VFWcWCBY3abrYide7mhdtHHRDifpJ63boKkZ4aIiaCYtyGcQ1tks4RYgWBHuFpoi6CNb56eIGqjLpmBeWmKmobaI3WXgAGoaGvEbGKnabrFlFuJjEJ/dG1Xg2JoeZOfWX+EOIc6laB5LXiYjJ2WW2Nni6SPhWWIArnAVz1ylWTAmtdjrmpYsrZ3mF9Ua4SgklW1lDZVGnVHfI6Um2cbt/+KPa/Ei0U6T5mwqGi4f6J+iJmBs3qOdnhFapdxeTM7fh13hnCtU1VbNnePYKlcXUV9qXKPuXKzfOFVdYR7jYaGPihNnYI6MpmqnoWTgndxiLNWe2ySjXrnjXGJcHE5/2pPf12TmI+hpVBoiLtmgqC0V61SlxJxcoU5VGODWnIyzXCPRIRyfrGkfWCpiKFslNpwnHFVZyqRImFnkWJbZ2Kjn698h6NSJZeSbYhhaCuA4cl0n32Pwc3Af5hJZHd0cY6er7FvlbKFMHqcl1lJtXtkg4KNhGKUdppHf+2RVFA2bjpnqtzRkq6imC11pZY/zb1Hj46snZNRXzXCij61bjcsk2hfnl8zaadOSbOLUVynELCQyFE2t3Z5VqltdanIf7uDc4JrZZwBUZtsmqhRe5jBcpNnKneJZ0uiHIFs8oJ3hLR3TlxLlLp+e1j/5H6t47CsmYu3eZRiU1SMfF2/g2d+hqqUQ6Gcg319xLOsvoBvNGxUfWqSZZu5PqiRXb16d8ZzkFNinENmZIzBgcOllnmkcXiWX4ogl5vT1WaDaEneUHOTn61LunCjXtk4nk5mh97Hk0bK1WJfylmiWx4Btj1Sccugen5fgMq8xtFevLEhxGGFZpCs0EG8AVArpnFinjV/t6Gmodd0QomMeqKpabsGjnOPrT9ubJQ1mCHEjn9ZdoDOVrqCTpG3XQRme0KYgcRTC7NLcpdMsTamwJyqcXllvn2HdC3TnV5gRnZeeECgjJpyVGuKWotgh5aDkjiniomMb7qhiXtYe1rJbWuCx2FUZ1jGanBsojNKjFSArWuvz3KJRiqbtIfCXaxhnq/RmFLTh2vMVFajfVKBnoiKUnigWWxTiZSNUlw/YnhUgJ7/kIGVQFRnP2nhUDttVFNBX2OBnGKWZkhfhz6wPpR8lpF0krJLXZU+TVuoxmlle5x3oX1Daj94nXSNaF170491G2tvnHI8j6O+mEJQVlljcqV+gZd7hWtpmFWRQo2etYBBro9sU4WKg0N/vpejcYmceLhiYlh5kVyzgWuabHddoZeDnP+VuJBhbG5Ko3i1Y4K/zbVYap+bolCOb6hcYHpfdFSG82HQaXSGXnt6kZqkSK1vk4N9frmobWmIn5iTpWRrcFdpaHiHnE8BdrJocodocsmGp4SFbJugsGtnZ5ZenbDcRkRyil2JTWpPdXWWnLKWlo2FdHyLnl9Wm2JObFqQkpV+wViLgnWGimqIvq1+b4WxspCmnaF+gGBjfY9UU0xLyH28wsC9h2EHpl55jn6AG7aVZ4CqZ4k6aZgxzKGliXVSmYFohpKyYXWdgZxKcEqHMmKSoZ5oS32izj8krlBNc65oelx8QnA+nB44kncjRHXdxYybiHheYmK2a1iCZIKN1pOcwqOsjrZnhv/JOW+odW9UZy20eHB9gF07TWqtJW9El4F3unSPXMJJ1XCSY7RnMqabgTGVM7NaNj5yPlPKfU11pVV3c3d7d42iKdVNXJxKSVuXrWiVa+CHi1NKsIF7pbQfq39GaJl3f4dBiHyyWJ2iu6TIrH6XeatgyqenCHZxaFe9ZX8zM8UyP6wpjowkbm7/f6F5JWJWi7eBgI+ovFrMhGZAq2bZipWpfKiCaXlqa4H4hIebeHekfKWEZor/nDlxhVu5Wm6XcVxbtJGAhY25MKWPmD+sV4bFmLtNzVGMpXhgXIFgzMwfaGFocUedi6SIo3tXEXKXiZlxpZl3HJW9UHuJR3F0nEJ0JmFekk2dHr1ZNaB7f33NwJSifGdyUXfQcnqReL40r5ifs/esj3WddtWbbHmDhb1qbLBoVHyxh5PC6D5ypAGLbbGgaF1GdpV1Z4qveJPqepC5op2bdqF7W3+VSrbbh2VdVXk/R31zfqKWhEThmoK3uWc8dGqESVV/rKBkiaWlk95OvnCmXzGrnpSvhZd2jnR9oJJiXaxuUop9vJWCOmyxKs5qg29+epbA/6mNfYCLi6yR4mGuc7Ncb4prh2O0nVeoXpm6lF6ae4OtjGaYj4VFdpqhXGmW0FuhlW9igu2DkYOOnMi2wS1GilSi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m2SMilFt4S+ceE12WaC6p3xyTJVDY6F9TqVGg5z65nFtAWh8qG+fP6pVrk1SmFeQumVBtXaQf0c/i0aYOFuIZqTH1FJrap2crWHRamg9hKW+8lm1jVxXqU6Gc5muSU50pJeQUo98Umd3ilhOZ3FZtUSJJzmWvuFjnJV5mqp0gLOhc4NtvJeQT6CNrG6HVUuEbMOHSH6Ubf9yUaWSWJ2JiMK6g1t8bKHRbIxvnUxwYnR/yHmSqWOubGyaY0w0aY/pb1c3RmqUoJsRsWDRW3aBY6gnPZ48Q09SoXNjs1XFalmbZ7VumYdwonNfeiaNnHB3YHR/kNKrj41GgYtYknGaYVO8m0kezIl4RoZjj7E9fmR7HzF3SX+waIJaZYA5Rz95ZlKmc2GDTrKFeJHJN0hzi1+4THNxempzfrSNfH6GdXQ5b2xyZH2sZmNWvaBMX4mSoGmAirRUvGRajP87fXehbn9xf2JfcqfJhqBheml8fpx+d3Gfs5mtfX6JrW9paKN+kZqqeoHGNmOWgzOo1m2GknqgtWCBjHPOXXhJYt2SOnOXfF/ho2XOfX2bjpmYf7yJqk56dzyAZFmdySWTi517k3lihl9Uolv/eL2UuotoisZcWKSadlqlhGJ6ene0alc8XMWOf2CJsRSMeWVffbBzqWMqaZN6ke1rYVi1d3SPUX+EF2pzrnqsZ5oWkCXXqGOwTmHzKD++rm4lnpl6mo99eEl3gqqCwoegoIupu3+ypkb1GzB3o2F2ZY/SiYrh127JAYPRZ3B3iDSKULdXrJJ/nuuFWlSSYcaNsbecmGaYSmshJoxQlXFxTFfFdS10EXdpSnVnh37RmrhhaJDKdFrQdn1vdEJrTp6dv3r/wFCekDFwp3F1/5lye3+Fg/i+2m3fYpA+LYy1hM6RabeEoVt+jmOkQcaSia4Kc9lWab22i25TaGiDp4G/+rebv5mMn3KtdVVp6WY8TVycn5F/edGBdNKSyn2UtYaKk1KcY3U6aG+zeDPRjaxPsJ2kK2RhjYRJiltXenx+r3WXfW95vpF/ZrzCYpOTmFaYmpG/Z5uhUpqaYphwi4l2Vr5qNXEyVGuGV4ZfQaZ7hXemk7pwYqSbZyhXqoBoN8F0oW1VnJd2uWLeBO+iUml6jjaPWaX0l59ujq8gh2OJyXlAjYhbeohlXGd7z4NZi4ayd0eelHeCaTxw6KNmAUlikm3VgJJ+fGdzKmMxcUhlsWZ5WJieSLdYny9zl5GbloQ2Up1flLiSr4xrhj5nl2utc3JSVl6PgHWArYFJgXu7ZJ6Kn2tRb5JmpRegnu+ap2qkUIotbkCSd19plJ9rNo54eY7enKuSgozAcP/PUsJ+e0dei4gzfF2qU4VnwEt8yHZQvHJTvKGx0V6/pceEZr6ObW//ZM2GozWvXEljq7hPj1OssGFGKEh7zh1bn6K/26GLjuOBI2yTZWm0hHoYsIuBsp57iKhqR46jj3VIpGMpYlt9Qz+EnaS+rm1kXGSPZ6F8lZtMbWtXX7ynfba0gGo3k0o1nLeraG4YiJ+Glp99SUaSMo+BZqp1dJN2j4KUtW1zrKx7d5w9p1dIc3ahZ3yCUnibkZuDPXuUe683lXW+oHOQfpaQkmpeqlN8inaRTa1Gg4F+kYxmgYtucqp7tHAlqnmLcHarLH93e7KJbrw9aJ9/ZDmbglVffXhttCJxQJRUlnCgh35WoFuXWlZNiV+WQHiNYXts/1l9k3B1mDG1sWxTVFVzS5h9ZXhWerZ/SLtMeYmkuGWlrp6q/z6Sf1F5cnqlW2FmcXJxWV9spqiZUty2YV561ZOouI5JnpSRkGiBbIpp4Z5XlV9aeYaOdkAjeXaIhYVkx4+GmWiaZlOmYX1raFe+sY+Jk5oyS6CIYItmkyIubnmdkIyRda91/66cxsHhv4+qU0SjkMrWoKDFjn9otC5uZ4lEaYapumqjdsxTtK6obHK1b5wxSxiA35OLhq+Sbm5+I1qdmYBZiHiJq2Cbm2iWsLyUh0WYb5qcjVS22G1tg3xlWXDFgjrDgKKOv2mIUpxJUeiWh4+zh4OTgoSjVKi2iihanT2y4o0vt3c4fFSJ0HDizrfHN3xiQJ61XDVuYWRtYC9HaJDEnUKAb7psfYXSuXRWpYqWVwF8NrSA6XmauYd9X3ZzXV2Dl3DRizjBp06DrKyFdWTFpVaKh4irRWmNPrJ+oa9g1WpJro9ud459lI2rpYg9j6p7HJJxj5mGKXxZ5Ym+hoO0Wk12b6xGRJfKuasfoUJqoIWKjZhpmUlUbH12SbKTXVl1Pr+of4SuQ1tJY1N5UVdbXoxTYmx4e1lfVXTJqYBwQ7q0bnibb7t5mYW5Y29AbdKHuJxMfZtKjnh1L4uKfHDZY3dQaGUBeIuYlmZ9jaqhUYaPWLRNhmlscJd4im7LynZpZIC0a8ygnoOVMIeLtpw9o56IUlHKnJODvsqIh6ylYD6Nd5OtX61+d6iNsZfCm2i9oI+XnnRnpJtxXIiQtEg7jShjX/+4X5WcWqxrb7XXYItHmbBeon+FoXKSe1OghmN1jouchmKoU7FloMO8momEx3afdXCAcz+mjIxlsIxigndse4JXqmKxpY+N6VRid2KtUW1LR4KEeX+zkG50QJ2VbIuIfm2VtShhZ66RkNxSocV8tGqIjKSReH2MenF+UqqUrGd6cGP/wW1ppXKBUpWha1rAZsqP8n24f1WRcLqtGqQ+fM1Rb3OSwIOEbYGsmM+Rt2OFwHiViSOVe4yGnqiPYIZ1cHdeYql0eUl0gUioV15+nnifeq5pk5mnl3hQWXlrZ5hwkYrGKXJfa1Nou3yLxIqRccGBgHSMQWhvo4eImJ3EcZaph62tS66XqHE2TqCMdnBhVn23tXQsS2iBgWqGkoTOznqTgJ5LkJc8ZmSPRZKBm4n/amRXcJaxZJVbg39+dsOeVDlmaWPRsj6Ih4lfWbKBilCHT3KXaFGTAY5mnWOfgZFiSHaMWEV1nHyuh5+IllmQq2CIi4xplIY7TIxMVXend1ORgolljrFxfEgmZ6eeZlmCaEV/WGzEeYmATY2Df2ZucX2WnDteQJ+DgCLak0k2ol40ZmS65H5vibJXXHsBiBpXbkSYbJ2TcZeNdZ56MEBnh0aldUZyW6DlwXlsq4vWKk9zSHqfyoePi31XbAJ1h2FldpmtxqNcanhpQY+wpnJ/hkumx3hUmT1ff7g/jl+KcIOytUVCV518mHCzvLlquNmHrKWmlqVjqkeMfGvFWG6dXWQzd4WueW9dZ5J5cJ5J1pnDk1iGk1BzPFCthabKzHFprYRtlN6Hoaeuy2YlEYjGl4pRe5Stjslif3tec6Y4l6XHxi5h3JuHw6/pjqkTOpR/h4pRJWjEkYs5hXeHN6uOmeu3iJFnPGqniZmacUqehE0vkp1vYoCk4M7XWo6F/5C6cZnGmX+pmYPZo4BHTeF8woW7EJOqbmqRUO2kuE2gYXpzdeaTIlaxhqJGimQmedNDOb0Bz6dSh012dn9PcMdS0VfAv83SY4uEzJGblnFtbFJBmmdPjmlmebdUQHJWTJuEgtWJjl1/vUrTe5x0f6y/mjWpKJS1Um1s14vFR1yWMHtqbcZgpL9efKh0umLMLX5aX1yVYqdHSHV7nHmHfWWvkKi7JntquntndrcTWMzDW6RvwmBwaXFVb6hq/0xNnE9WrHCMlKh3jx6PgaRFbGn/nbJUdJdtJ8BtcoNpMGGlYGWRvL2fzGfdhINmrEqnenJgSXtEij05TXGYIleAsZp5jXaognJ9s32BfmWPfGK2IVOLoM1kp3U2fHovn62bwWR8vJ7Va+y2WDO9dGmCG0mYdISqii6ds6+qcpp7kWaGqFOElZtvF5iemomLVU6Mm5XWeAGHP2WOXWKbbk5bXIaBnF+hVqW0gWiIjJl5hz3LcTV3sq1cakCal6p9mLlIsnyWqjyPebFIXGfigr2VroZ2XWwkr5XDhG9hgGOVYrhSfoLFsoeenWxWtI54i4F6dTuci4mUc6Bdk0htf28BpHNfo6Y8jK22eHRMfltjgI2AhImeiJZ7W4ihbkewVUGFw4CHZTyrknWsSGZ9m2NhcVCfjF2Jx5lyZZ2LhFVIa858kaN8ZbFaaox2bIFgjp21fJ1fjJTZj1NppXWD61dlZbGYiViPbHXKpYh5sGFipYaNn6JKb0xqzW53iaF1jY+jh1lLfGFCc86DY22jj6JncU1Sd4VERYE4elSFdoNMrCaigbJsR2WvgUR+hGCBkGiMS7pjAXmmQ1tRSX7CbaCR0H2KXHptf4F1UkycbKKXc5Rhj45ffm+MXIl9iaainnGCd2J8kJmYb4ud/2hyZYp7iZBll0h8qKOYksqPto2Qj21nXG5SbiWYeVeCqndsOYZ/vKd2a393padXrXK/boCwNzhqdKeNgaV2jIlnb35UiIHAiX62j0akdIFKpoVgi4loY3QzlIZ7Zp+VP1+GYXVwRXVQlnl1UbKVZpe/mHeHf5GzNL9lvo5ZcSnnSKI2lk60iHHHV/t0p7luP2NnecbOYIx9t12McnFtQkqtcj2Yd5hhs3WQpluTjpZws4DURGaJfYfn5IigWolwY6B+dW5inDW/r4CHf1xEQ9uwkRs0F1mmdnm/bYefvpaBkCdNqwG7ZIlols1/uZx3nI9SOcKakMV5jVOVrNd3oJzURE16JTafqWtRYp3YkYmVT2a2S6hbzItEZz6wKsI3nVBbPJyErHKaZopkuI9jQlWi/3hZoaQUskE/TIBmjm+Hp3qBdJZzoWtkQK+oiJN0u0diWmmNbZ9JcEtFQ5qtQVx+SaWdeICknSxGeFvIXreTekF6e06AZ3JPSZVztJl4dy9zq0k+k6BhjI5aJZJ9p7CNiHt3sYRtezNhdaNEmk5urqF4kICPaJVMd8FwaHyFZm5obJKkX9OXeQF2oZ7SU4hhV71lXlRIV6CLZ9GbuXRUS2xZaU5cnrOWskrOh5iFcS1xRXi4zI20fxB/bVmSyT+BmaJIqYl7dn5boqtBe0dtNM9LoHaBZoB1y2BGl2V5nK5il5eCjZrbiYJ01i9ynIV0hsJfVX1tR26RpXhcYG+me5JYrn+Stntzpf+GiY+nV4mQa4u3taWcYCynkWFeUqJTJMm3lmhqbXKZU3dec3R1fh9TR5Z1kqilf42BY1lpZIaiZrGETIs7nqerjI9yd/+ta62ki2dzj4myvYhaf5hzfaNepn6gjZxgwmuGcoWRpVCyrIR2ZEhdcdJLpZCK13COdFS5gWWhaJ2GcnmjlnmdlHadi6xt05pJZo9oaTylPpiBumyTvX1Zb7CLoDC6cWB3tpF7faKTfnJQhH5Dp4d0eZWoIivBrWuupDOuM5qXR9GRgpKLbJtZjcZYsqWBjNpLcKWXY22IXnDAVJKDmq5prYmbSIOQYk+VdkM8va2npJCOXTlWrchicqVGbJ+plIGyI9Rm0G5yaHRgsVZ0jELHYmP/v9tNmFeyVYWWgHt4kdORRj2ba02KqnmduHyZZWeLuFl+W12BhaGNYoFVo5GWG4RymGg6qnVhZ5lxs4YnSqNZJcNalbZspJV5gHZHp3PZuqxoRISXobWpmYYvS45tZXpvoZV22LmPSG1WVVeirK3/vX/aeD9kL5CYaZubmXiOeF2ZaVRgiHuNtVJLlIiOZZ6oyaJkgpuWpTOXp2tZs182toR1m5G6qXaRoCxnaGOrXJOkkZpzs1BQAYKPoXh4f4lsOGPCsKCKmJV2dm/CnbxzrkNgf6qBvmxVWJe+mEyEfGzkW5UbZW1iV4F5lKV0aMGEeJFpgGmElaZ5ncFtmDCQX4dhRLecaHCBnU23WHmsxoa1cXZKcCOxd5TgbolxhESxsnMfF3k1M4l8n9F9kYaKYExucEBcImRPAdO4lBiRmmVDkW5WZXme2Can4750f4iEYW+qsaeMb28/USqoEqlQbMOPilh7ZVBYYMo9dIqcgJi3pn9IW2dhq3m1ZWyLYVO6i9l1mb+YOqGbt3NtUmB4e6x8jkAjoo1QTq29qKWtoklYpGJhknWkbHSOYpzTVnK4TMmJZm7dX5JUsWXUQ5xPwo7/VqWamJ+eumcrZ4FVa1lbojbWdnmzjnWhgW+smr8Yi3ZqN7dWyFvGg5WTpmhcJjmEjZeEY2RzNqqJi4c7QnxrRGi8MlWCpkG22FFpZaa3O5BoZnqliFarf5mohGB6z5//fZd6j4Rfk1tRe2OIpDlgk4lvPkxuOHiAoWWJiV5ZXoKpcHK9fGyXk2i3iX9yc2RzaHeIiGuTb2GdXXmhnkb4UZU+qs6Mf2FlpKK0iICMXraPeIttbYpyi3ucZmWCgEpWk26Com/C+Y18i51XepF4aaJWa8yap3xdqq3IMn83HYGjPWu/knpFeYy3MFFJoo/Fomic1n9Z+GyV1JFblTjoV41csZLAo09ZUDRCYpCgQl8nwsomrxZrt1xhimytZ7JZ/7BWdZZyfGCNmWcvP7CQjWKk0cpnVGmfGjjAEVFSlrJNSbNeglKMcU+scblqxk2BtU8PmXchfbVJX5OqH8BWmYku1aOfnVKud3j/4WyIap+7l4CnOJnchi2IoKWhalKiYGuWu1+BS9y+fL1TfL9QMEKtiJp+XZ3mrFhPeetgWrZfz3x9rolqtZF1zNZPxrprzKNq23aCS2S8pJ+nT1hOgtN6ktlScYF+iIl7doq/d6o/RHXjoHV8kLaxkXl5jFaQj9PgmHlLjTyUdYT/vovmP6WdR4SqjUceY2x4W41vfKp3pU6fqF9XekCepoWAzGJkw9ynnX6BTblblIRlcHo7cIm7dnDGbUGqaKqQqF2DXXGveaCNQXCdaa2tn2Kmd3lun5E/knSLeJ+JR4nCrsaHbyKKaYNic0Ztrn6hy3U6sHqgoEvabTBZWkV6i82BemQBYpWyeLNyfkqMUninfmBIoHVnfnyZanlnmJtup6aCtWCHrWSEcm50QneVs5e2jmFZecNqcJVjaWlKlDeDe2mqfqKVhHd9dmGFgrZKqLB0fmVycFlRaJZtmFFEhbhwonFog4mGlH5HoVd/aJqhcLeNmIGOg5hwZX15iITfdZmPb5Gak5KQbDZ6lLN+ZJqdUSxQaHO2fp6OlaCix6xkcY+nkV6oflpjdXyDZnlfY5ZtcF6Rc4aLTXiLdYR+d4tPZYOYotF7AZBle6iJoISbiGyITqSWk4SMX4FJS7CDbmhYwnmnWKGYj89KbJNsjGt1e26FkaiqabKzhFiJdsSYjoM825lPon5jjIR+hmTTOlh5X3iKqYasa4Vbx2GpiJ1yeoGLcrycop2KSa+5ikBdxWctqjlUNYR8Q3qHypzFV5hmMz2nnZZ3g0t8cKhKNYNNAV+EpZSL6L2hNLWiZliArFoeXYaX2n+ojnepsIiaSG90vqZ0ZnSa0XpVb5hvXk2NXH2mN3yUK7GqiIVjmYR1TLFjzKRnWnKpjGfNbWBVhZedb3Fui3BaXkJrjHxylYrZR0nLo76VlHYBWlJ6t+d5m8SBx3+DmGZYiCVS10xkfmVvllGohXCSeqeoni1ifIuBhC2RpKdstFji3mbYVsJeliqX021Xir5+NZKPRYKymbpcmpNwnnRKk0t3ipNEoHxY1DWMmqRMGZCbw2I8c4fIeoqE9zZekFumQKqifbKikd2AeUuWl+bKaDnEFju/aYhjgniskFzEj7z/YnWwc6MookCnmlOgSZlJZK6LkWF6wV6nbH5kct6Lk4m1rqqLuTlacmiYbIVNY3uUE086nSGme3NMOhiIuuWEZrGReHNswLKICo53eGOQX3dqP4uOKpdrX053jP98cLl6xo12VF5ptyxpfI2Cfp6FmZBRnoSWhJ+nitBQe6mDupMNXUKIQkOtgNxxd5quwURfT4SXwH58W1hZdnKZV3Z6nMFxlUV5pG1sSZm3kXBzpKSHi7SCkLNzfG97R45sq4R0r2rRbXh4ZzaIbm9Fr4+aYamBbYZqdAGgpXyIrnF7YYS0TnN6gF6HSDmGuJG0fnWXO05dlF+mlXd9mT0jw9eTmmlPcZVidpLLeIxll3eeh7xfsWxEfqukV4R9lBiPzqBin4dXUXa0mUiCRIiObVR4SZdKukivn5qKdcRVf4HtO/9QdTqfc8PHoIiOc3xG0nFUmeZrR4l7z4aNeSfdvsNbvmmFpLeETiuuOGkwiFI6omOvmjRVLXiWwYs0p6eeVXJCN7haXX5oeEZrxKRVzW1Pj15KSmSlVaBkenBWVGJeQmjNfc+FqEylVGZFeXakZHGYhnpKYgFOl32piY5ujmWsppJqqj+LQUNGYnh4bzBoY46ppI+Ro4aHWoRCd5deiHKZao92M4/CUpykZax/vltib0l4eKKnVHt/q2uEilPHinmoj2rOV2GlfMKWbziT0nOvaYlSd4WHVXWgapGUdptWVMJrbY5pRrpphkkwb1uFWpx9V6FpYHxIUk/Ufi6TiL8jsNRHnJDNWnDDGbVZZ4s+gFc6mz6tW/9Yb2eqWItmwsZeZowreog9eKZwcyfQjqOGZZ6EsLNydXSIlH6gY2uMdkZlrGausHe4doxgnZ6ROYs2aZC0f2hJhI5ojJt9VJ52/U2ZrWB0UT+c0VRVY6SFjKqIiluCdoJSU1aEqEuq7ZuOVdQ2XolVXL9ssaSLx4yUr0GIl0UBTSKmNX1vYoF4jaOChseTlXR+pcV5ZWFVYtVzdXqNfT7FLnSqOWJYiXySKzixti+Ih6aibHuzfclpRnOvrXlasZlLTV2jkXmcs3XbgqBff311ZRp7gGjavzdZrX19mJT/kZKVjWCQiKqlM5d8UUKQe7eWnR6Kc3+Iv2KbkJ53x3xobIhrhVWQdIhXY6uPcIdybmSUi3Wa6GmVmYeHkB5uU429Tp17f4k9anKjj5ShsoWBf16NhYeGrqp5ooG0uWhucIScOoOgkX+NMLttfkp8cGJVhHWYdwF0QJVUa0qNQJKCiqSTxszKYejOKndyjWJ2QWKGmlupkolajIqme0pYgeNYa3hva5Y7YGJuuHyFfJhnbFWOqZ5CltyyrWmAdYdapGhpY3l1b1VMeqaGY46niY4lhUxoglBqoH+AfHVvhod8kU+oUERKtZSYkzxoZl9EwJR+a3iNYaSdpqs1nZ1qaLSUuN77lqlHfYtShYOkeYOkaaaYp49rdU1LbnE3cUueaImwk5dco4U8oL41gah8xwF7YVtinIhiP1KchEZ4Xn3Of4FCSG7Vj4xPdqJNta1bSKu65aXGkUiBqUN6YXCZnJ2e7nGAiad6lKB8dKePaqOCo52TW2pPxH1pdsBwXYN4qbRGopS4XWlcb3C2fGepYoVzVn2AfERkuahMZ1xnlIuNXydbkEKAVpNzj11Qv3yTjZuuvMWQbY9yKWWTfThhMSZld1iek2CttGqBc4qCb2hcQE0dh49wvVere2yAVEejsUZ5/4FXd3tQUnbTdUOz/zaMQdWWnXJDWIQ9gmPCEfRdd0GrqS6dSJtTN5OQwLSFNJE9nK4JjrN2NWarrJC7gnqlZH6Mo4+xtMKpnoq2U19YPj9quo5maq0smv6jS1GstHxybKVmZ+KgiMBNj5FwX1uz4LtqhpBTR4GHw42bLGmYkn2oSY57b46SOT1xc8Fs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MpNufpmMh4pan1xXaZmET3FpbIqFp1iBJqJ7pnmpebMoc3SEknhQc628m3iIQiZ/ZXVAm5Z4c02hZlh8jVFYjEOVcJuJYHHAVau5vm9mU9E3fmRzn1aSBTSJIHdiT1q8eV+Ue6tTgQGHpENfsHJHR0RtYFm4ekVPYF14hqiLhLZ3gFBnj4F2Y22dWVlfqoGarWLLUoaUX4W1fKeKVoRwQ6CclziEa1mJnoRjUpGDglaIgWaRdJKnSECCkrCMWlKjcIRox6V/iaC2vMlfdq1yc4CFoqCVinOQrld6lIqMgIOWVzR4qaSVtr1yVWxqiGp2fzdhrmBanXVKpINYfHSiXnOVZnaMqYyiZldoWEeCmpiOlnYtjJOTmyyRXIuRaMCFWYB1zqn/s2tzprObgWRyZpGCQsF2m0I7ipp0hYgzc510ZK+th86Ej459oq1GTH+OUqxQfm+hoFOUYWaipGiOdn16ep5piJihlot9oHVRgJVyOqDSo7NtqYqYdKOPnUSKf3eOsIWgWXPcX2RWsm6Ylq6ZgoJIbHZ0fJdTnjiNf3lXnmf/ba1Ss4yvrJ1afylrQpPEhYSVpaeYY0ZljopsQMLHU3xmQlc2qoxufKUis0uHlWxpPrPQi6Sll5KaqomUiZ1bQE9alodkllaJf4dXu2OkXjQojL9wpWuRtUtHGcN0iAF2r4qSZKDVjylMUnRuek2cdUWxdpOfTl1mK3OfYm9OfKFadIyGcVaDdIRxfahml1VEvtpnYXyQjHLCh3B7b3GUfWRyi76MfjiKam2lX6ybaUxkWk6nupmKYkd2RGpgYESXtaNZEGCSgICTXognvc9gaFtwdqlNlIVrSTicYMhWhFWdfph3AXBXoX+5GTSOmkxrl0boiZ50TrNtkIG+uAkxkWxHaKE2mmyPl2iiZ0WXw3XRsB9X3StqtZ53i2eOXb59gliXZn9hgKaU2D6NsGpykF2fWkKJXLB7k5pnTIBfYXy9W6tg1JqJiX+XVUQ6CW+W8VEt0k5tWWYKtCl9LECOW8Ta0HuNi5RzZUuVmlSIwKa9c2jRoaaxZI2jtrJjvCJtTJBr4It4ZX88noC7YGhgfspITWJdSEydAeF+XYW4kz95zmc9i4sRznoycSqNcMpvZg+Nzzk8tEtkSMF3qOeabWhxqS9/cL2djrWNQ46IWK+SnVGdpIGkTV09bm9HPF6IiqpQWt5yIDt1joagi25+WW99Xn2OpIZ4T3tpdiJ5d46sfoRyTEhW81t2cK2BwZ+jg5SeSF5UeIW0kZB86VR2tXVbdoVjgXmOyQFySzMzdlWIqGq0d35ne2pmk1RxQpU8V5R9cDFruiKFloSqwXVDan2ZnKlto49aV4D/bnlQ0JjBgFtcnCyKYnRHdVl7ml+QpExqcJ16rjNkZ4iOXKmga6qunJwrb2k0hzhfjThzT4JkOodHmrOHeF5pyMsnea40P0l3bDhwqaaGs2nIcnFxoqGLZoDRlli0qbx2ZYGEk0WCRIQreZabQGZzllRjKdGkV6VUs4TCdXKqgnuOdnere7OWRkKd/y1wO4SruaqIRW2No3RvJKx+kEZZD0xFk+xMjrJ1XZ9rzXu3emE/raamXXo7T1KTTrmLfl8meFx5fZtQd7iXrY1suYRFdoWAMavY0YhbS2VBBqCHh7yTmY/EOLupcY+Dmpppo2BYvjxvdqmKkKFiiWhznK6XLUZskZOprFqUAVZYZo86X3+fo4WlgHlswXt/W5pip5c+e3hrj5QzemYwqoalg3tiUHlkeZCzP4+EM6I8PGdYnn1gRVjLqrZ3N3yFY31mmIOVY0uSkzV6Z1uhubDgXH+9hYp+h61VxWWiezNoaFt4em+Hq4BQd52tfnaLqHN8TpKGhpFcQnyfkUp+jlGCZrBopp93ha2jPpGQdntObLnCf402dlmQ/4dQdIB7wW5ypW6YgHp9VIp8nY/BXYdbgbxPwGxydHFWh6abjHpkco+Hl6qOfa19im5gnodlozN9iZzAoHWQXFSag0+ngt2Si62r0rwwkMjVbImeY/tFpMpLM0d/6WuDUFfWXH2Dbohel+l5a55rVHRYe5jgYV57RH1lVH9Yf5E/S42ZM1qTRkVxxr+ESl58zJUBaCZudo5YcbWkg7Ke3ZIBaXKlt6OCgyR/arBSiOiGLKYXblWc3UTRYJJsV4pogktcb3R5Q2ltK39bnLN4kHtFb2yOmYI8fHJLbuN9d1tNe8yPpHC7m8VyhYeEioqNAY6wfFpsdoC1PGVjlnKDvrdyd4dlmniBc09Mh3J3Rmh0b5dRei+cf1d0XKhxQ3Zbm9JihmiBNFiMlG+7nKxmk7J1dJGCrktphJSjcm9yiVivlVqMMmV0gnV+La6CjkxxT5N2nrxkTKqIe1mwUjyFrZFXNUcgKnbnf1qHlKDEpGFUTkztQJFRS2+oeaZdSq9cpW6atJpwm1JmrcH/h5mIZEmsj6FNsFdo+qKPcH6bejRsoZ9sQm49kHGiWRyYoIxznYloLcOUjrHBB7NsXKdnfOVfWHBNYXnyqzo1TIqiOZbldVe4g7WxV2KLWSR5as6df5RhenZysm+NiH+0uSOTy3eYabFPlXlFcnFnxJ4i4FB3ptWig8IBl5e1B3n1QW9vpkZJkzd3fZ7hqH1oj49oZ7I2ESwoK0aPnwlybDZoPXpyWaZ5i1RMV4GVoONFX1e6bbOSoequyGFeZGZxrGqILM9KlmXguyCNQXhxlW2Oc+GFpZqZhbWEcmA+vKRjis2DirJxU4B7jX5oKNeBWsjRjU1cdrKTeYYwS62PzHqOhFiLwZhfl2lAU298hz+akphdvZTjiJp6i0O+if9yfGnVoxy3akSAQeRahp1tkVmzf4d7lIR+pGbddU24kldTS+25bXtxz1lYbleOv8rmZpCT1ZGXWMBKd5Pe4Wm9r09ZmOqSqZ1gfHeGXoRU1lBsw9uekoAVimZpZ4FHR2bDhIpw6J04pmjAlo6RjnZHdldVnlOoiDuun/+ro3WXMoezc6zHcr49c3lIei2nl6wnVndrv2VUPVWrvp14vnW+lDiR35J0duqcUFWfhCl18SkummhjvY+rM6qwToqDhoruUTeLs21diYeFKaiFg3ZHfMpoYJx4SoEuhhRgf37PZouednB9eKJSs86vQluGWUy/b2KDwKABePPUojwxknlJOLVwGGODap22l5F6dLFuibPXrTV5o43HpE9pLm9ccopYeItZq+1pb6B2jl1yfDKEAWKDV3to7YRrSq2Edm5xYsV7TmZ5X22LJl50dHSQrJCQg6JrXpu1vsm7rXwuX7HDraSdlIoNed3pwkWdqkWrnJWTp2h6gaK5WIhGYK5YYXk9iGCF2WWLXGttYEandX2xm19ldzN7do6wPTp8hXN4mnt3o8u4XXOjT8Vomm5YqJJyQ2xwtF5Rr2gBpHKbmlabptJuTXuupXOPZbiKdVhxq0h7ZqaBiWxJaWt9corPS6urf55zcbeTQceOdryKQHWEbV2VbEN4dk/DkLZxbpV10KloUnHnenxbn6mhYUtmqrRWah22bW82vIiqpIWLRm2EkbhFendsarxrdml/iIiBcYkvaYaFloCXuEhqdQG0ioSgPLHnaIqKepmaTWFRnL1py3Zyk3C1sGl8d2aAkI+ejF6OdXbAxoYzPWNtZ4ZoRhZoVXT5fhohnJ2GlqWyqeZKstyk34TDsZ11fRiAcop0g1kkjYWujCGwmGI8hXagZ5lrdd1SclyXX5NWfWe7cciy1EhotLR2WZtwh1a+V5iHb5NkyGmtf4aAh5WGaH2XY1yTjH5ov2Rsd6V3hYB+bHlioJFLmF6bPbptcG+tyWGGVYGSUpdoOmZjg3y0Zpr/s5jgWZ+1jHdydU+Kfb1NmIWGYnJig1hgvTzpUNUUiTd2coNNiD1KrcBgiaWvg1+nblVzkMs8Vlds1WGxX1+ZUotagWg7oFuM5Ydnndh4ujKmayG0N0rBg87AZmWjjLg9bT+lMgK0sLOm3II8hoD0QmWRbWFhbXfRj2QJTK1TXKGDojuqqtlUQJA3jH3JAWWKgG5tP8LWY1JOcpEZd3seX7xarJxtkpDBua1TrHiYkc5COsRofltenqV5qpyUe3/r8LaBY4yRoMx9pKa2drXDcI2CUE6np5I7gxabilp0KW4BgGuGo5soJYfUXO2fjDya001vTDvIYWVRVJirjqsac3JrimCzhXOh38lI8X/BSTA7koFFaXlbeoqRWHp5e9yYcZd/cDRZMsB/LXKphGBlo1lXT1W9ZaesduF5soYBuoTPs1VSX3xtZGePd5HnYqcfbnilupLIhlWNf2Wdf3ZwbGk+gnWZUGN4nFqchXVRToyQeok4hKR2zweoN6Goh1GTrnxbhqtxcLo4Z5pmocDRXIh5gH1Rc09IbpVsoGntS1i5ceu8v5VuhJuuataVh6KjpbUnRIZztV9oYniUY17OvXNliG5XZlR1p2aEybylYW9yfkthlYt/dXoBaKxgb2F8izicnYqNrav0s4J4UxV3QpKjW4yLlk9CQnCupoaVz4qCRn1IXaNHfJpsmu2RdI9j1pBTSVuLhEJ+PKOWVWqgV5isln9hcF6WX3abeYuzjGGIb1NWczVSF2qJXWNLvAGFgK18yEdru7FygJtop7Gml5yWZI21dlplkTahuVWFh3zJYUupDY11gYODcraAeY5XXXism4dJS5hzhbl1ez3uc5xKunGWjzp7eKOKjZSr1Y5VZE+Oi4IsmChuireCZHSOXHGv1XiaesOFcIxxka+NyUdHaFVnmjtyWVlKxlN2fpbAE1mJg20uV7F6tag/hJcBfLleilRXuURWf2p0olV4mnI2fo2adrKUyF1ttXCAgoKdVYdWlbSZt5y7dWh1qiNovLuHUsLMvXtyi3KqcqvJpIZkH7pysEp9bkh/gM22aG6WytOnZqGkv0+Id64gp25qZpGGmqSMonykUoKZlGSgd6aJxnpWeIpjooSJkamNh7xvjKeE/6QtjrB6R6+PaUiLjJ6EkJ9zs0x8ycOTg0dHYkWvy4iHoXyvl51ucsqYUlC8jkRtcFWaZKCjJXxYp42aTnmJtViZnkeLmWF/bZWYe4NXl/8GVGtjO3J4H4KMyH2Ok4a5c4RmSnZsnK9+sz2LnbdccmF/vJCTpqhmba5odl1SdXRzusypdsCItZ6XQlfFoVp6yKx/hl7JInOGk43OuGufgZV+bny1b3eSeCCSWYhzmnZmnHeac9aCi1CYMURoWrp6v1+0apCcsyxeZzwnJ4x2m5bEm6x+g2+xW324Tlx3YU2rcnaLa1Ri4Oj/WSp2YlCAG4dCdSR7PZQlXJZHNlSNWY+CwtGFq1GrYI2I5HautHG4hNdQRlBINJGhdmdZNI5/ocfJhZuGl4oTdlSAmIO6jYpkPO9RvnJemXeXQjthpS9rVpdkw0Rrn7Bci4GNkKJ6eKV7iWGanESDaqiGjJG45bKQa7SXMqPXoXN8r5edbnJrlFVrfwlYWGB6jnh+r6aGyWJfY7NP7YC2wjtytVA9fcdWkXXAQuiqk8sXmqNMcaeXMp7/eZdVdmWE+lmMdVenwJo22KB8mlOAil+FOj5Cbo1/RX8BFFlIOnWjRnmJj0uVlEtflXadjICUbZiiDhnTlKO9KnlSlLA0O1NwQ4xEeJq6qpT0jjm5MCRNTZHXLH7Fig1bU02sYaiBSZpRR3ZUTV9TRnVGI7RxdDSHObmezYdAjZPYFGSapop1QIohkJGZUIV/x0pygLf0gyp9fUiSjBhgKHuXYYh69v9cjJHKimxQfV6He5yni5ONbH1YWUzMcT6PR2p8Zp7GonI/elOypJKqK2t3jH2XkL5og21KisVqXahZUXBNr4Vhmq1CjZGGkWydtqV9Uniad2phtJeRWH9d7oyshM3LdF6fV1Vjo9Zw31tD6CKamViCo2x1L4S9TUmmclfMwZOzdom1l6K8fJKnWo9U1lo/Vn6ik393wYWNgE6xdYKWkKc7aF7K3VWCh5hpcrOXXlBSYb+XRsuvpoE2eixobb9mgVqaup4gVatMaVJkso1hcqWKKp2Vbmp8dGAtTz2LkGR+PsmEAT6DnIZ2vGaYR1xVuJmRWVV5YJjRfaecU2xGio2em2+zcllMTK8ujoJtmpNFfbLghZSSuK4pniiuanh3lXN2kXKjcUqRZJWAg3t2lXx/dS1lh7RRem6Ncrgwhm2VgE89qLHAZoFHiFWsqFWsseB8dQFzfGRfn3SmucKaxZRdcs+TjlA7TCyQsQpui4ZEaYRxjZZOUn54aF0+gmx9P0//v2N9Ti6C6La0u3AxuXWVlaWRtntpsIC+TYE2TLDuU4yYVp1/rIaqm4KPcGp7SQU6xZlUaMhcoHk5W3WUkWZaSI5pbYdQUXtKkno2TWaKns7AH1dhtY9/JFZYsq9Gh6imoHuNhWh3e16hdEt5u2m6ZGx5XY5wb3k7bql6pIC9paFSOIFIQ5+eim1ba4RunMyOeH8HR3XGySt6mIqoo7yya+d2iJBuqJ8BOUtmUoS6g19JnV9xg7xwfEVVgD6xy2hjmVhF0IWBZpJ5urDwZm2nPlnPS2eQXJljhosrIqButoeMTpNqcItMhFqGfLSrnJ3Lh3lYbJpNS56bdrI9Rrt5NFxutLSAUGFrWG6kjVFoUpU/f4uNYNyxvqhdmG5PjlNUdWVuoKGeaIRVf1GSKnG8Xk3YPnXGnWSClHyPWIV7qf+bi4+poYOOeHbjO0OTeHGaVsyJolhHcK+UjYGaczKtYXGWVGVEnNd+eEZxYGdBNVCVaZk/X1iNtW5GapnpV3GsmrGElnSHf6RtgbIBfmpcU6efx61kcWHhk1mjQnaaeLFvl81gbIZUJw2CpmdTfDirqV1yj6aVOLWLSJhuqnrWr5h6YH+7W9F7rJlfpExSiWmPZHJId55xbIWYfUoJjFZhVz2B0kTic1Zvf25XkIeAjIoxzzrgdI/aaC6KnJBrMkO45IVcqSN5jIyzTa1jlqaYm34fTZNhJnGCwm6YZgHKtYtLWKJoWbCwioKSe2BYhZdSgqWor4+TfIVqdF5KlG6bhcBmkFuIWH9RmHpSl0uGSBtlV0endqAp3KKXtoeKIpRkj3yVb6Nxp6XAanC5tKEVeKGDwqutkT8+q7GHcYa8a2WHcsA7cFxkzF6Ux2B3jIyHjj6HSZd38YSVX/pNm0aDqZFvLs+neqpYLVpXkY5gso9eqKe5gzxujoBldnSgorqnfB2ng6I7oVUwhZd1gj6oQJg0n4SdlzXKqnNrm49okphvp3vdTRSUunRvAVh4VG+OjauReMJ3x4Wdd4GGY8y1iI59eWeHNXhQbr14hY6MTQGO6HiMhKJ2hYiRh4oyWH1tiKVpdI51kZK6cXBviGtceoanrrOpfpJGoJxen5Cco05QlpCgspxRqVmLVG6QmbdhrZeDuG5Rqot3glU3kU1cjYY8o4+zn22Fe21acTzBpZxvfXg1SX2vlqwta5ylfpi7WoCZ5YNqgldoX7K2iZ+hYLFjbGMfmF1hLWNRsSdPtsKQrYZfenhGgrKTNmLJZTucTIeNTVOFZJWBrF7Pho3GRl9uvld8yHjVmo69Vp+ULl5hTFhaspOagF1yjs3QjqSoW2tdfqN5Lk9dtMpi0/+ya4WNdWeJa4VjlmApMV1TTY6xlX7vT5CeWQtulI63ZLO2aIRrdURXU4V5nSJwmnpWZ396uaCnwdZNcb2obHFSWmN9lC81W/9jgENYOaeW2VlmZaRaQMlgc2Gfi0yI+b1neSShfVlQV4J8aZBLlG3myHOb0lVWq8FglKeXkqRUMlpsoZthhWl3rZx7e2R5WZG0qqZ3hCd7hzytYqBiUo55lp91ZWqkmU8+fHJewnIFuJbNfIurNoOOfo9sVGCBgGNukHiGblmDi4R4iIU0frtyuqqIcli4tYiDhKGza3y6d6aXRnZclXGTaXWDOWmBgXF2b4icumGJiYSaW4ePqIdfoahtVl14/2R4doNtgWSvxU6bgmJtXHnZRVGUloiBlJtjaZNg/32DlGWfpZYlq3aVbJSeamdrIk18m3Fz8HGvY7x5ZWRXdHSSgluZdY+WfmpWdZk5l26jiFxuUVSHqIM/lWSaU9qQf4iUpFpsScOUi4RocohvnW2gf5Fbdsijwq5yjIyQp1tqZJuE0a7/MbRBXKZ6eHSoro1RpaI8hFVeh1JoaaLdNH66bWGseVmsDagiR62FhmJzjeOPUGnnZSWgdjHIelKLhGR/c41Bvz2JfHFnh7tmkJOKo65DwT0RjYhJZsqEV5GxZZyJdMU8ozKfmIySXDR+rH1TfBt6vXKf3J+AS2XvuiKRRaJPh0iXlpqGd8qcaHl8s7ChknyjZnp5une8VZY9lpZzh5W0iIpYeD4vkYV4pb2/jUeFnl9maZ5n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qXDIhXFxWYtxnCWBiZB3qMqGZMhuocd+fWs/uEmEVpBeblCdHq//yr1kVqbF23FhjY7ld8S3oViMe7BZTIiTlHkJto+NaINxOatAAkXD1F98iK2jrLzbka00Cnq8S7VwlJdOkqpy31pBFUGLmARkW286aMCHoae/W7OHnoKVSUqsmpbXvWqrWaSJxmOCwH9jV52mSSWkgYF4Pm+LC5O0jpmKcaNSJX6ZcNJkZj+ePayU+v9Ieo4Wl8xUs3qixFdLuj2rzIuyRX9joVawNZCNXXu/s37Hl6qFjz+KiVk5t3tScUedRI3HqIl9cmpqPTghXIxn/32efmGcsIqZVa6ED62AJnKs1KzYjFsgUSfRjJiHpqi1TLCId83Co9QiYJHImGedfnGbZLpkgUxF6MFTdJV6ym+nxsLmk61xe8BYM3eDkpPNlZpm1p2LbzJ84IvgIpOMiZabcp+ecXCZf2Kfzr6lXIM9skOJghRuV6o9LpNiboKHzHbCVHWcojpKgmBUhZm0iKGH7OtMWixYWqxXPX1JMEGYfDxycP93U292ZcDUxlxzXVh7gJfehHZntUdYoZutZa+qjZGogXfqUaZ6a4ZnpK9uiHmOkHE0XmGqssCsQ69tp6JGeICff2F4daqRy4COq4BcV1B0eFlDn05kW2Rhm1+dmaV5jMDDyYybcoqeWXCpjN+ch76qoVFajXZAM4uPgDu5eX+pQ2G4ZoiDhm21qol5f6+vdZ+Nk6nUQ2+OjK8BfpS8vrxGqUN1mKaya4+Fw6x9VYqbfVqIaYSMnj86eLS2cptzM0uDtG93p0gw7IlnfHFqSmxUI0hiUqeWf6Cej8CEnFCLhv+TNjYfTnzdNaCrurbKqmZxVXiyjG9Xardfhls7f5yrfsZtb5uhvo1Rb1h9kMN5gWiDcpKKdaC6uXVckFW+aY6NqHx8e3NXvV+3xZaGjGZsYWuHWnxwp1uMiZp+sXK2V59JiGm5VpegZoO0fm+QmkVdeXkiWItIX3B/XIjXV2qKk2p8cGE2m5iCs5udeTpzcFdtYKesYWhrUoNYfbByv6qDZXyKt7ibrmpnfaec/3pLhpVcfodrnVOee4nQ5uGTXWW74GV5hmGQpY2yinnedNNgiWaKc2SjfWhCrJixT3BxAZaBbJCxbmwkZ3ivlO2OZ2VvkT5sSkyzt7albK2Kgad/SpdQbXSfmnbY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6UdCqSxYlmjj/4JrVYmBjn93kj5UokR+WbR7aFgnb4hCTTGaXefCfu5imgs/l3LWWqxtdPZ9xfxrybaQSUyqPa1RoX5Wdi7foZKAVX+vh19OX5/m/4mkgshba1RuopuNlujWiaKXOGpg1jOBr15QZJY2WUi5SplyC5N8Nse0z5GxzGNrsryxoTqdqnNbUrc6bBOrh6RK1lZraD2LSJmLirt1nZ+nQKJxXIWSdH9+h1yJe1mCgqRTmF6kN2eEWKx1o1qvhnh1yD88hIOqY0RmaIwBkFhrYJFZuo9yOnlub0KPWHeZi4ZtjI5YtkyaSsKUtXOOkZCqaHuSh4e4mK1kcJWiXHOVZ4Fm0Gazh1iUooWliXJnj7t+NmY6qqJWyYVhaqlWem2bYYGPvSInoyxrJlp8O2liwgRVlqLrUAF2h6iZ9shQuexLbnKDXmuFC1WOhaxSt064fYelT8s0HbrhMrqcXtYyk3+lco11fkJ+mnMmXGuwSKOZda8hpGpaVH0xfVsxXk60U2Rqsn+NgIphVbbTvb3gMRFneXO0hHykkYBYV7d0ppVAbbNZi6aukmqffpSoaFmEhnd7vrTAjo1nRpKgQpiYT7qfXp2MrYnOx5ZOppjJVYJHl3ZZjIdln2OAiHd5KFtZiJBFVqKNbm5tsUKoeH9zml+k1aKMia5+qnx5r6Fvfnk0Vv9lj4VfdaCqv3epg3q2fnNSolKOjn6AbK2YdXG9caR3c1JZbLlMYbO+msV0prhDvI8/nprOh6eLeWJKfSnup0tZV6WPToipeGrbSm55hXqAAbR+rbq1VcWFnqWcinWQVoJXpXqBX2hoY610hb6zzctZkZNoen+nnjSjooqFm0rpUJOSo8NQc9Xea0Q+g2PYMoZRaINvF4SRlLGel35dOatybKjMnJ/qcGVMNlhtpV51muAmppd5L35whsNwZzeZiDxBTpCZH0ZuRC20glWInr2Ws2XtXNelj2uHUX17Rx6Ra3pTqHGEuXDoj3OWapFCdT8utKK//4KSgsufRr+ddpN7lzBbk4RgZbx2fKyibYpujqrBf6KYgVUqo1Chd29/dGNv1I6xOJauXHOGlmh6gyOWUTptg51vSp2KLo69e+467aBVjoBbTnm4iGDY7VcpZ6m5b5NZtIWIn9uNf6l/qM+JznRjMH9ti1mukKwwWKtgYcuPX5CY/+cqnjWDZnSHd2pmpXBYq2ZKxJly+lSAcdNdTp1kvHaHRKSwI6BQzKp3gW+E9GeAZit9JnmciyATdZmkW1A8Z4pLyYCoh2OcPISLbJGbhoyYx73Qp0ZeNMxxImVWfElhWBB70lY4i4coigWLMJRSgT3NoJWZg2dJMYd2iUsBbFWUXbBPmryIW0YFR9syN5KXeJXLqRstu1Fql+Le1IdrD4hPx0C9d1YZdFlLkL5booiURa1ppZvrHpNyZIvAgcJTdpR3bIpYZ4ExaIKQRJF2kGZW/2CGkJzBHVi+RpxiRn16gHN4nfOvd69tH+c3oMvUeF5dbpZgpFTEhKesuPqAYW+mYlZ3cG+NSp3dcGJxelpUm5m4g4dXD2vtqZNMYW7ei3VbHG9KdM6VZFqGvUp1WZI2YU+KfY4wWG95SBknVniFx0JL0ppqwl8bdkQ18pEEWWKhebGhNltwoWeZhlsjZV+IkoZxjl+zxWOGao6Ngt2MYs/ggLqBHoOQRY+q/4sNYtSNbo2mFnqvaDxE9mwdoF8tbs19x2s/USZgGr5pvWt7XHl6pmtQOiyziHlKwX9ndJJzhnug35nJfnFsqMeo5H1iu5iJh5Uq6Y2oaoVbh9TPueCAaWCTqFGId05HgpRQ336CXouUvmJ0l4tp5585Z4GlnlOHjZVf464BZDN4dK1gib3YlnCWSJDIXTiCV8Bpj6eOQn9SMJiprl6rYWhvmqacqkVydmROaYQ3noy8bJSeZDqQQp3BAZh3k2COn99rgchpZ1t4Y5yimWZU046CcJ7gdjN7NqJYqXWMgmZeKZStlFaMh3ZYcUJ4b3NKipJ/dLOajpB60YBJbr52xYp0vNvAdDBsa25gSh69rYVlSItOb7mpH17HvFanaFZqgsY/UrhXgCSer76IhVt3ao5hg16O2HVxS7MwwH9GiEQ+gapXXJy9YZ90R489SGZUWFtddZLdYZKZkXMBfoeNe1tXYbWFiEdLNps9sqcgkYz1rkhxVZw5H4usmUXCfWpxYqeMjT2vZap+gXKOIrNqpnpLhwetoaeK4lxUe3SqPHG5SzFARqiAc7mrPIy0gKGrt4SPgGZvX4CTZnFSVZV+VKS7hrSWRMXKgZQYEWWFa0jAg//RmHvfo1+AiSyRvoSWoqi4zAR7PaBuUcmeUGQ7JKUllFlfY2pvu7DcT05yZndliJWGc49Kv1/ebuBXa02qiYpHcqF8S8iUQs4fUrhnjZ0RfKKhn2locnZiYICsUHZBvsaFO5c8b2p/Q5hAiZORfz+sS42Hg5yMskuOjkJxZ5eCFFFIgi5TNE1Ow3ESuZOIy73SZHvieIl5mLqNyVdIcn5pdctRgoCRcF1Uxm5AV/d9VgHSlTUzaM6PhDnPu0jBhUg/qm+LgWZeIEC6kI05f669nuOpqIp7Q6VldnB8s7Sw85CdQ0h7XyLRRQwYYjo2ZaZbAbiXhJ69kW2sOW6rcGKITHK2l11vRIY/aMB6rX+YKpB6jHitRI5vqICWtKldrkOkj5OHi5EWuFtW3qnMarO3u6B7DW9kciipf4MrkZZQYmtr79OhPJ/FXM4RbohpdXfGfU5MwVfeWeOYPFF8zFROio2vsZeLezhnsq5rPnm7a6uMgsCDqqSZlIbBYnuheam6Xoo4OG1wma6kVz6Es0t0TKCRjamBfTlmhzt8u2R8PnI0kCaNZqNnXVUh8lErT8psg67Nkor/nqo/Wo63dZGzuKKYPF2njoFygV+etJumVoWCVJ+tgGSsaXNkN31lGXZYQMeMntbt415ed4t+/6dnNaiEVayMiWKCJrg3SJqCictd+kq3Ja6/3mhtxnOrnqVbf3w9VIxUUlt+vL4hoOZugFK7MXVJNq4vZjZwgmOdYKCVhmyoM5t6dpujUEg8o8R+abWBxrA3w0KYOxSzeKt/s3rosIRHVoM9lYlrKeJsV3SjpOJlo2lOo2BzQmCOv7ZoHqjGd29HE3X/k7OjdZOGvx+TfjhxuIZ8lm5zileyJ0bwk9K6x4ummaFscIyV3Y/PI5PbeVWt90dqtqPbwpaD1XLKhHGm2njDkU5wwndaWYaHxc5SusVE0oyOjxi0utdIRSODt8Jnj0dcG0hFY2put4B8jllG1W2iXYRWCoszRlrAfIKKcpF5jEHpgYSXWHNkYY13mt+TeN2ohJqOnliDaFW0dTRQv2JpPrWLc4SuY5hUjp2ZR63mNJGDfmfKQIJji20mW9hBn0hiLFmWlyyHjWGEaPah8v+dH5Wps2CAg0qd5cdaWr1EWcBXcWNhV4yTqHiQbWSFopZwdbG+ZLNSmG9LYniAepy9fYjifHOQd4CeIZmzYadjeHh5bFlzYqOlr2i+c45ZpVuQNLZZdnxlnGmmhaaSTq+mcZpaSaJWOsecMdNiTP+cgY9BYWugasRpgquZkrN2WnpwuJWqa6JPX2TUX5GTJIJekHE3ScJ9Q2G5gutyl0SBDIHbvDSHZleoeMFzuXhICjk7Puyos8KaimeNp7qyPD9ir8LJkFFYY1dflTeSo4CJhZDbl48dgIiWLkc0VkWQNytxrX3D7FFmTraxMu6ye4mbL9B1TmZ6W2Z3bk6FpRtRZf9rSWO4iCqqVHTAoYtgwkCIZnm2lq6dQe+icYA7hZtEh3jFVZBKc3ZsaLSkc3d/SFKktpg7kUt7yxF9kLnFgGSepchck55oQJ2ayXOoqVNImddqunqAgP+vqDlccYZ2RllZviFfg7irj2WwaC5ozI1AU6rPdJLCSn+NlpycsqutesNExvpXJKKfa8yDm8yYzIOA]==],
    b = [==[pHjtsyilpTmo1lhwovq/tU6peimeprijkSzitbm+oNwLuukskjmgl00buKoAswoGnbwdouhD5Tk7naziiGm5k0jKl3ybjDz6pFu/tqjDhJh8rQnS81uRq305eYejl24odOffrRxwpojJuLchqJd8//japIpTgfkTn4irl+g40jhek6oUt2jdunrkjqpAuyiqgpkpmh7zinv9hCoLjUcXleqSp6lOcclltLv9iFzTmEpu1Dy1o8pSmo7ZpRlFrA9ZeJb5dHc9fsjkfalheliCcjeHbYbrhsc6aZd4dSbJhMbMddfidhfkgyaAfMfldbajgNcycTj3Y5dsgIYmhAa/aLc7oQcIcachaYeGdqeJixdTdNhhZHdkbvYek3iFaea1ddhTaecJcbbQYFfreBb5YZf3csdUc3focjeAdCc7YMbSgIewbiYFc+gIcFjyexf6fEdxaohZgIc5i3fYaPeGe3gZfWbFdpgwambGeIchaYcSd5dSdrcfdKcCgXelfTgjeTbPcSfdeYhNetfbdofqkqipililfIfRf7eNjdcmcaeHgafCgTd8dBeeaNiFcqi2c1f1exfVgGhhfBgbgtkLdKdzguemiEfJfUc+jtd+e3jYlDigfXgahmgPg3k2hSczh6gSgCgAe4frbvg2hKkNknioiEeYgrgOkRbgiCdDczeRhahGidhWg4i7hyeaiMehiidygnqTiEgSgBY0hOi2bsbabHe+iQgIfNhngUgKeOjAdmibczdSlNc0ehhcdWjnYz00ycyaLPteX4khj9DKk+PrmFQdJFX6bpM2gbW2dfVhZQW1sQH9NTSzNqOJRqKnSxDOUPmez2flQniPpO97Z1e9QabLmTJoZhtbGGpNf0eLm5koavTswyABY+]==] },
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
