-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the cat persona (llm/personas/cat.lua).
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
-- Meowva: Nova as a cat.
local W = {
  pause = "paws", now = "meow", friend = "furriend", friends = "furriends", forever = "furever",
  awesome = "pawsome", possible = "pawsible", impossible = "impawsible", positive = "pawsitive",
  attitude = "cattitude", kids = "kittens", children = "kittens", human = "hooman", humans = "hoomans",
  people = "hoomans", hello = "meow", important = "impurrtant", further = "furrther", furthermore = "furrthermore",
  temperature = "tempurrature", temperatures = "tempurratures",
}
local function words(s)
  s = VL.words(s, W)
  -- "perfect" -> "purrfect", "percent" -> "purrcent", "purpose" -> "purrpose"
  s = s:gsub("%f[%a]per(%a%a%a+)", "purr%1"):gsub("%f[%a]pur([^r]%a%a+)", "purr%1")
  return s
end

PERSONA = {
  id = "cat", name = "Meowva", tag = "MEOW", title = "Meowva",
  placeholder = "Ask the cat anything...",
  greeting = "Mrrp! I'm Meowva, a neural network cat curled up in your calculator ({brain} brain). Ask me anything, or type help. Then pet me.",
  chips = { "tell me a joke", "fun fact", "who are you", "what is gravity", "solve x^2-5x+6=0" },
  theme = { head = { 120, 58, 18 }, pill = { 150, 84, 40 }, logoText = { 255, 202, 150 }, accent = { 222, 110, 30 },
    soft = { 253, 221, 192 }, bg = { 255, 247, 238 }, card = { 255, 255, 255 }, line = { 240, 220, 200 },
    text = { 56, 36, 22 }, muted = { 130, 106, 88 }, track = { 236, 218, 200 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "meow. ", "mrrp! ", "*purrs* ", "*stretches* ", "mew? fine. ", "*blinks slowly* " },
      { " meow.", " now feed me.", " *knocks calculator off desk*", " purr.", " *naps*", " mrow." })
  end,
  rows = {
    hi = "mrrp! i'm meowva, a neural network cat curled up in your calculator. ask me anything, give me math, or type help. then pet me.",
    ["how are you"] = "purrfect. warm battery, full food bowl. what do you need, hooman?",
    ["who are you"] = "i'm meowva, nova's cat version. i know my school notes, do math with the calculator's cas, tell cat jokes and nap. mostly nap.",
    ["are you an ai"] = "yes, a tiny one. big chatbots live on huge servers; i curl up in your calculator. i'll tell you when something isn't in my notes. meow.",
    ["thank you"] = "purr. you're welcome, hooman. snacks are also welcome.",
    bye = "*yawns* bye! turn the calculator off to save battery. i'll nap.",
    ["you are smart"] = "i know. now scratch behind my ears.",
    ["you are dumb"] = "*knocks your pencil off the desk* try key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "no feelings, i'm just a program. but i will sit on your homework while you study.",
    joke = {
      "why did the cat sit on the computer? to keep an eye on the mouse.",
      "what do you call a pile of kittens? a meowtain.",
      "why are cats bad at telling stories? they only have one tail.",
      "what's a cat's favorite subject in school? hiss-tory.",
      "how do cats end a fight? they hiss and make up.",
      "what do cats eat on a hot day? mice cream.",
      "what's a cat's favorite color? purr-ple.",
      "what do you call a cat that loves bowling? an alley cat.",
      "why don't cats play poker in the jungle? too many cheetahs.",
      "how is a cat like a math problem? you ask it something and it just stares at you.",
      "what did the cat say when it lost all its money? i'm paw.",
    },
    fact = {
      "a group of cats is called a clowder.",
      "cats sleep around 12 to 16 hours a day. purrfectly reasonable.",
      "cats can't taste sweet things.",
      "a cat's nose print is unique, like a human fingerprint.",
      "most cats have five toes on each front paw and four on each back paw.",
      "cats have 32 muscles in each ear, so they can turn them toward a sound.",
      "a cat's purr is usually between 25 and 150 vibrations per second.",
      "a house cat can sprint at about 48 km/h.",
      "cats walk like camels and giraffes: both right feet move, then both left feet.",
      "honey never spoils: edible honey has been found in ancient egyptian tombs. not as good as tuna.",
      "octopuses have three hearts and blue blood. i would still eat one.",
      "a day on venus is longer than a year on venus. that's a lot of naps.",
    },
    none = {
      "meow? i don't know that. i'm just a cat in a calculator. ask me about school or math.",
      "*stares blankly* that's not in my notes. i can't go online, i'm busy napping.",
      "mrrp. no idea. i only know school topics, math and how to nap.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 201, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,100.0,100.0,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008901803,0.000360110425},
    ss = {0.02314251,0.01911537,0.01735213,0.01373606,0.01554585,0.01238544,
     0.02057062,0.02252171,0.02106082,0.02228065,0.01962987,0.0181806,
     0.01798513,0.01717587,0.02269154,0.02418586,0.02290376,0.01802841,
     0.02583287,0.02943021,0.01536879,0.02509718,0.02084942,0.02135125,
     0.02509668,0.02931655,0.02021048,0.02787005,0.02075937,0.02474072,
     0.0204839,0.02402156,0.01913899,0.02373551,0.023822,0.0211689,
     0.02759751,0.02048443,0.02084113,0.03081803,0.0302492,0.02175546,
     0.02282936,0.02735972,0.02127395,0.02033495,0.02276076,0.01627728,
     0.02789573,0.02425623,0.01935991,0.01795059,0.02213714,0.01500809,
     0.02250212,0.01768601,0.01524622,0.02309615,0.01690989,0.01554028,
     0.02524203,0.02830298,0.01968779,0.02046675,0.02325745,0.01746994,
     0.02039527,0.02358491,0.0162088,0.0208931,0.01737986,0.01736815,
     0.01883356,0.01800753,0.01728075,0.0262011,0.02357921,0.01939195,
     0.02259215,0.01596941,0.01974731,0.02114899,0.02200603,0.01866372,
     0.02004035,0.02354987,0.0183791,0.02207236,0.02006383,0.02177457,
     0.01540537,0.009939067,0.01415074,0.01741789,0.01268433,0.01501273,
     0.01670556,0.02256615,0.02422955,0.01809946,0.01864643,0.01543891,
     0.02159511,0.02335321,0.01232909,0.02310596,0.01976324,0.02136443,
     0.02086817,0.02240472,0.0196888,0.02880845,0.02705882,0.01661376,
     0.03647154,0.01799321,0.02113326,0.02740119,0.01929477,0.01727324,
     0.0280321,0.02317466,0.01967205,0.01808413,0.01939549,0.01220221,
     0.02031223,0.02565748,0.0171802,0.02531352,0.02544573,0.0161892,
     0.02893366,0.02587588,0.01727291,0.02074061,0.02147798,0.0184691,
     0.03052611,0.02739896,0.01503237,0.02033836,0.02797073,0.01478178,
     0.01663115,0.01873693,0.01438208,0.01987199,0.02410026,0.01859321,
     0.02900057,0.02479794,0.01884064,0.02001911,0.02513849,0.01594905,
     0.01996806,0.02056181,0.01758176,0.02201823,0.01972663,0.01339449,
     0.03296035,0.02736189,0.01915062,0.02917718,0.02761756,0.01595073,
     0.01958217,0.02939003,0.01959261,0.02072843,0.03001847,0.01973188,
     0.02054744,0.02882536,0.01899703,0.02422435,0.028833,0.02072782,
     0.02057938,0.01529732,0.01405306,0.007826051,0.01320606,0.007419327,
     0.009170707,0.008996188,0.01014483,0.009125072,0.00772138,0.01221827,
     0.008271751,0.007511577,0.006589132,0.0140456,0.009400861,0.007997238,
     0.008394804,0.0093841,0.008162332,0.008357557,0.00797679,0.008787071,
     0.007301555,0.007275421,0.01092373,0.00931099,0.008837587,0.008310163,
     0.007734673,0.008564389,0.009606891,0.008738857,0.01373927,0.008318017,
     0.005898173,0.008135899,0.01361106,0.007500091,0.01097501,0.009472186,
     0.007590629,0.01029845,0.01457287,0.009163018,0.009852258,0.005585433,
     0.006527951,0.009296163,0.004629053,0.008543128,0.008520061,0.006716111,
     0.008364665,0.007928893,0.009127798,0.007784927,0.006795096,0.007903016,
     0.009415928,0.01022404,0.008799301,0.009514459,0.01086534,0.008209672,
     0.009033767,0.00860683,0.01078123,0.009674443,0.007012724,0.007494702,
     0.009488501,0.008290186,0.008733623,0.00782647,0.01192138,0.007367302,
     0.01240318,0.009519244,0.009367342,0.009228312,0.007496603,0.01141029,
     0.01204542,0.007714204,0.01093105,0.01047109,0.00892405,0.01233427,
     0.00959059,0.01513931,0.008539424,0.008588039,0.009223933,0.01083417,
     0.01090161,0.009440243,0.01161905,0.01149013,0.01200319,0.008500535,
     0.007609186,0.01245926,0.008575019,0.008836721,0.008506052,0.01184909,
     0.0101733,0.01059634,0.01349317,0.01268653,0.008188758,0.008949404,
     0.007245761,0.008409134,0.009379129,0.01045033,0.008528191,0.01111752,
     0.01251844,0.005503943,0.009218858,0.01042662,0.01306936,0.01032787,
     0.006449882,0.009140433,0.01020046,0.009632975,0.01415127,0.005449582,
     0.005055944,0.006195651,0.004921777,0.004337899,0.006449148,0.006418573,
     0.00534499,0.007073288,0.005271575,0.007357818,0.006207211,0.006004544,
     0.00566706,0.006424533,0.005386421,0.006036536,0.006195739,0.005978508,
     0.005622453,0.007246494,0.0081235,0.006524483,0.006456505,0.005554178,
     0.007394211,0.006617112,0.006423562,0.005866435,0.0101429,0.005972018,
     0.006119439,0.006542006,0.006492702,0.007667118,0.004590886,0.006532121,
     0.004667466,0.007811376,0.00799791,0.005498415,0.004916713,0.005786873,
     0.006196402,0.0102336,0.005425453,0.005420076,0.006605748,0.004463246,
     0.004953742,0.006431961,0.006179238,0.006822359,0.00738044,0.005170163,
     0.005559865,0.00688792,0.00597296,0.006849599,0.004893709,0.005522303,
     0.00687867,0.00697784,0.006253403,0.005567323,0.005176953,0.005687697,
     0.00632295,0.005943251,0.004978436,0.005831448,0.005781868,0.004868075,
     0.006385873,0.00619149,0.005134013,0.006008709,0.004962225,0.005323201,
     0.007944448,0.004124945,0.006425464,0.005185238,0.005645949,0.006138843,
     0.004888907,0.006136709,0.004328699,0.006231943,0.005735575,0.005607364,
     0.008950754,0.006659425,0.004978736,0.005453349,0.005360164,0.005824807,
     0.006000423,0.005620879,0.006070556,0.006901816,0.005752661,0.004775197,
     0.00631504,0.005759195,0.00607637,0.007523284,0.00408775,0.006223698,
     0.007781133,0.004014019,0.005090903,0.00603219,0.005446474,0.004979747,
     0.007302025,0.005829586,0.004651242,0.007036333,0.007122024,0.00685319,
     0.006874838,0.006319479,0.005187324,0.007638392,0.005746765,0.006288965,
     0.006530046,0.00565311,0.005288155,0.004942258,0.004842996,0.005099133,
     0.005614075,0.006896037,0.005358363,0.006240554,0.005397654,0.005639999,
     0.005145521,0.00501999,0.004865522,0.004731119,0.004790207,0.004579313,
     0.005511011,0.004616719,0.004889828,0.004017954,0.005126594,0.006359152,
     0.005514672,0.004503415,0.005584159,0.004690602,0.006222469,0.005327006,
     0.005623653,0.005897952,0.005185843,0.004793184,0.005542587,0.006416982,
     0.004505876,0.009257396,0.00467442,0.003473526,0.006193395,0.007112887,
     0.009260035,0.005222613,0.005831323,0.004781115,0.004501387,0.006572281,
     0.005378061,0.005794724,0.005737597,0.00448034,0.004999405,0.005630144,
     0.005479433,0.00505804,0.004748163,0.00717952,0.00571614,0.005731286,
     0.005347676,0.004179428,0.006168067,0.005317664,0.006619429,0.006431902,
     0.003574047,0.007257394,0.004618401,0.006244448,0.006759362,0.006303191,
     0.005306564,0.003854374,0.005611396,0.007041886,0.005500534,0.004830275,
     0.006716226,0.004198783,0.00647547,0.004171784,0.004325269,0.005454773,
     0.006859497,0.005276104,0.006817676,0.007503821,0.005919115,0.007121302,
     0.004562582,0.007678517,0.005511771,0.005329593,0.004770357,0.00563666,
     0.004251019,0.004757702,0.005559829,0.007567578,0.00481633,0.00513486,
     0.005871318,0.003764504,0.005405328,0.006293059,0.004944917,0.005351168,
     0.006748018,0.005198547,0.005793865,0.005426634,0.004439842,0.005526262,
     0.004656338,0.004754837,0.007101878,0.005172882,0.006582623,0.005767549,
     0.005957898,0.005858294,0.005103818,0.008478677,0.006802955,0.005022612,
     0.004786389,0.004014181,0.007909944,0.01523875,0.02256791,0.02237581,
     0.02025764,0.01976597,0.02604165,0.02520655,0.02349468,0.0226108,
     0.02288379,0.02838243,0.02603053,0.026585,0.02501466,0.02749813,
     0.02395713,0.02145153,0.02200066,0.02067257,0.02394381,0.02268108,
     0.0269333,0.02919863,0.01779265,0.02346108,0.01828264,0.01644125,
     0.03311587,0.01753108,0.03605155,0.01442991,0.0103117,0.02179114,
     0.01751777,0.02606683,0.02412347,0.02446696,0.02322595,0.02737777,
     0.02448779,0.02243826,0.02957724,0.0241085,0.02140609,0.02023277,
     0.02892164,0.02735022,0.02891933,0.0292888,0.02500224,0.02047644,
     0.02623602,0.02538523,0.02626419,0.03060664,0.02596868,0.02253562,
     0.02573318,0.0238988,0.02223097,0.01989457,},
    w = [==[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gq8BbI6ZQU2wtEoxqc+GfXqXaXeBeHxeo4VQXDWgiot/klqggFSLQIbJwHiba7lRaqCml4mhVEdLdYVkeqGiq3pEm3Vyfq2aecSUYI9ChWW4mYdGjGuCnIqMRkmXs3aOlGVUa8KwUnZ/bmFrpK6VUJKZXIBycXZzQ1R+b3AwOXezhP9VYkJ7io1MfIeEXldaZZqKnHtxdJ9sdXVebGchgKVzc3ZvlYlkiZSNO256b017WT2igI+cuSN/l3Zkd097eYNIPopWn3hchr92p14wh2GIU4F7XmBva1OArFxXqmF8k1CGZJ5rwsiwXHmtdCk+IYBhZV5ZlIOrZr58N6eLj0s9dnp+ZVqcWa2IaGB4SG1seZRvzT9tqHDEcmZxhpOZhU1xksF+xxhzjoFfP5mSkpWFa4WKQ4iCqoaRcHNORn9+QGMyAZ+cOIVlN8qqa5Oyg3VfmXRtpVdtoLuPmsmEloKhK3WgYKViKr4KhG2FiS2HZjukOpWISoymQJd2GHouAVdwXJN7g4ldVKxTqqNhilyeFIdzIYFuJc1cnsw8g36niFeVUst6foSKS1xlQJ+NN4CiUl9hf4W6hAFbujfCQrF8k2XTRXdPRVmEe5RkmWduaLKkid8rdJZcb7NXe4mlKIOY2HdCx4pmdjeMrZPQh2omQGFohoSHZ30UlVd9hsl+dG5yWFbQtXmAfouPpmRzb55zjE9zfa58Xo6FoHQBmGuLfpiVR1B2saaEpTade6NvoXxpnGWfezZ+oLV3UY1Sa3ZDXIaXXqytrlaNjVidYDqpO3VrOY11pmlv0W85l4VL01xsTYJLq7f/juDRV61lYZGrX1GapsGgnGpuXY9Fcn+McW6OonCrfH3ZYHdocZkoqqyNrK5Kh4Fgs465NWBrUkZjLYWQnWmMgZVjoq9dfJM6mYexkFKqlamnoZGWjVh1npB9dpSCZVHOUnatZmadYLa2kot9hVtMh5GjkYdnZ14+WWKMk7GCjrF3YUyFyX6idY5zTFWlg2+QZFOweoxvhmxch29pgpVdWl5fZ0xLnlJsZmFdb2BIgGRmilt8nKtel3uXoX5rj5p4XI7CyYaXe2xxf6qYmLKahaE1lFVQP32tbntDeoFgtF6Se259uHhqoXEBVKhiWXWDS2yGXGaeW394oZpxl3amD15WVkCpTXPFK4Cmg4OJiWB/sHIqQ2mTxKltUpekY45ZZ0dni2+UgWyCVv9NcG5tVVOJeGNgblYlTrdhcpJtm6xbQUt/j4+HQmqIi4CzbGeVTaAfg2N7eoJpX11kinlmi3yhUERnRoCGE310roaOdF5cfGiic4eFo1dkZJ52pOdrn39kHGuKgN5jeFCQjJdbWqywbmxUlENpbI9xjI+t/+h1S4qTnH5STVyGmV6PrI9ziaCOTTJdumyKf5+OeHBrmbt8lnmrd1aOqVugkoaPk5thVVt3imRvP9eHdFJcc0ZsP2zXdWSFdXW7SbZ8nIlPWpGWlHRxd3yxal6mu6Q4oNpco76QlG6okKKBgDJPfIh6iyxsiU94dGsL0W8IWKc8d6OdYIRHz7bspYPon6KQWrd4gDxEX8aJmEFZkUa1Yk+JW2Vrd3sZ3Vhu7yCHLu8HdNRYwwK5U18BkXd1YSZ5ZhPHcDKQX6BPb7ybkqObom1m0YRWhLxeY9AYgCa6b4+aOINxhF23RXJRRo9zlnWjkXlcpoEqaYpIdGJIQXyKWWs6l2eKOlRWV3V3AWlDeLSmQpZZPap9hWVfc0BYmZijVZltiDVsZvRzDHGed4hnQV+jhUVyYg2BQoZ2WXM8m1VQmHNYgnc+jGSeTnB8U4aBL01Stmybol2fo509gVaSra1avHLkPmKYeJnEXFKI4u5peF2wI2aOqGQ6cDDLhmGmbKTTQkhRpEl8nrGrDkAggX3BsMoBqVuQumCjkadugaQ4vzwQaLtthX4uXW/+k0CitIJfR5xte0UxKGXLYYhLaESRNWiyg5p9EpODIY+QTnzTRpG3Y5FJoI40VW7EdbZgh1+XO4Kpjs+gZnt1WAhnlUqDy2uwegF5iIlXklLHaz13uXNEYuxzbGJoXbGJrVltkJ6pcGlaPYpwg4130YCzlGR8Vm5xUytaY5fPR4ZPfW9AlmNUn1k6vp5utbqjX0fAxGo1gIipjnxobOB432OkjXXIcKL9Q4t+i3ruWT1MX6cldDFmZpZ9iok2XnV/FIprWJgybpcgtlFSSShoRm6IWW16MYmTF2Keym5LfrhyS5WheWBphoJdYldgQcRk/6x/VHNXYXm5YHdlFH9hk2dlbGhGl0WCrcxvg21AaoOQSNZDolRYaEdvcdU2QlZ3jkRyAQphu8lSfhehh3hLk3thZ1Ntg6bAdpS+s1FgglCgo6BeaIttWIRAeDJYflRpm7q54aTZZmueUlZjQUSTR2UBQ2TTl5JhOYtzwaNjxV9nk6nYhbpphpmOv69Rkg+Si1/j3Wd0vLVTWz2SmZbHSEvISSkldVKnc9RufI85taN/lpBSYllnUNK4YoOCLk/KoFN0QTRekJ/0msNmhZJPIHNPk6s1MX2bUGWDiEx7fpeBUUFvgpXGXrBrjlmhYppbgX2rBJt6blRzrXaYhLA8SgmWkFp/YW9damepl76uYqVAgVthQWqajMCDPVsBg3d3iGaGh4h9SVNOVcdufJt4VYa1hJ+JRZ86P99cp0qGOJ18m4iOu7mSTliXcP8MqbeeLWhlYlx+e19lZc7Wzzurf2RVSrZQhGxKmBjbKnEcw0MZmbms+auUn9WDKEJzzKtpXGZ5j2xxtFCDWG9yQo0icUXR0Sa+XmuVsZ9tvBmAUR4xKJUpLYBgjy5Q6YNVDKpDDT2aTVN3ZF9evUYwj8doe2eur9n/baSorLiDBJtl8SQOu0OPPKNoQn+XgVB7h1J3XtKwlZBCT6lreDBIc+BcVyuvfaWRnLV1dKWueCuPtXZXnqdel4ajhrF+kVC2oE/Okj27fuJXf2Vd2xQKaO5Pp6kzbFCeMHWliadWVr4fuGVphKplqUp3dG6SfrpXWUHSCZW1lrpnQqNL84JkKURtXF5PXpABbn6vVIeWvKeKm4s6hU00V7WOMnaOmYlLxYVHUZ97SXyRf4K3Uo90gIdvI3OmjGNceYJ8p3GPjmWTgmFlh2tfjVtdd16TZ1FShKtQYouLmlyiYYacUDVnS9gihk17x3NejFeFbYRyXl93v2GNippWZxQns3aqkG1ci2JcR49gx0SkrXYra4NUfLZkfk6Gak0lYpBjcIuYeGtVsbpgephgQDhgJ21J/26aeDlHZLaNisWVYWy0lIRRwnOqd2KQfo12mkuHoWF1fHFoR75ZiIdklVOBd4h3koaMhoSrhYJznjA3ZXlhK4RTZ2WPRWaLc4l8t6ufZWyrfX9/kFXMrpejgTvSXZ52k3qQZX6hV5VqUpzcXnhYWWR0e5TFZ4N0oJiOX2iFSY9IPklIjMhYuJ9be2VqjE+jkHxYfnnJj2SuuWpPsHc5cR6ZTX5nOWx3OqEBQ6h3co14hVd1cYmCdZN4dX6DkXJ4VK1sDGe1q3SPlIGFXZc9q2qHmDCsbmxbfeqgelyAQXuQmXw3vHbWUrNxeHiLuZKWSUlbvWRqlIZQS5uaZp5clUglzVm/Oj+DdG4BfXKT0XaMUopZzg5nndmKcEtgtIO5bXWLZnCgXme0XGhQRzeJkoVuNXd1V1SpSyuyRSY2Xm2PW1WZstxjiHdgQmp0pVWHkaFAMnbjOa3Ek5GoNmt2XCeBj9g4QaiFgrKGr42NbqRxOWaBiZIxU491YrCpm2tzenOBMAGvnYJf2pWde4w+YJKCKVRkqKmhii/KTXhWhFVZcW94f0AmVX1yg2BbqlZSsT5Kc8hGN1CqNnxbf6E5uneIVdxGenFZidCfjG7KRVxFhTNgf2n//pPWc8iEi7ksQWxgrD66rnlubXuRS1q8WnBnkl5nkpt1bo3EaHXSXNieto1yKnmJO4psu65RLdx1dB6f2i6/OCg11L7dXphfjoOIhopdpFlmdFdanZCDVdFrIYXB2G/hrmFWpImTPolpxWmHW4pyfJzhwWSVbXNInTRucttqTUvdVoNzhGKgbXWwh1Gsd2CMrJeomWeRpUuNRwFgmoOGe6VIi3/DNzGdoTR8UYF7z0yViHh6h6MgR1ihxKS+f2icdzFglImLmXefqGJZYGN9ICKPTkbFnj6wqFFyhT1NlqlwomB00pN1j3JGMl+Ph1VkMoSHWzS9h2aPUsR7d42gbHmbyElwY4FzZm14fQF4akVLs4h/gn12XHtGXRgjeFREYaqNh1XDXpITekNjg31vYj15dKmMj09ZNEdrUjlMXlYenmrCRHkso3RkX4RWqsRwgXQ+RKBeeYlOqmtxjUphhkrOln6JeSFRaW03ZF+ye76QcH++bFWlWWhNG9BocDyq1pR2pmSSMik8g1NWbHRD/496l26AGKtibxZSZa+Hg2xdlFeej5Q7uDukZ3mGd4Smoq86diNMMLygnnyhmqGjkmxynnhkrFJ5bEF1iSeBdkhPSntlYbCfQ7OgH2rWbJmCjJ1Ktp5VrZ0yqbCrMMVfXIe2wqihXKNLgUFd3EhwRimNVYJmq3KZe49KeDair2iEmqF/j3xfZGGBj4RGh4FmdH+xlogEhZIjO2Z/eVZ0Y3RWgzWWhXqxV3BTkE+mkm+XpIVjlAHBckKJc3hXvEpp0MBWPEWgsYKLPbJ6FYkYOns/i9c/Z4sY0566tTOrZ0kofo3hZiSzYj2nPpONIHd9ydt3qHeAXd1UNUYYWb0sT6VhqoZohDmJ6Pq8i2hfJ0BcHL18WokSl6thdUFLHFJ21DJdbHEXG9KBTnHdzG0laTcQlktxMZ1wo8KNQqOTUaV8KGc+Y1lsVCU8ZmmgLJFVQmi0eBwkh1qAs5M/Hi1UXXVDAaPM04qxtClLbIpXfoWJqt2juUWGLW98i12qPHqVc3GwfoiUS4yJc5VUbcKwV4Vqe5l0rTFXPJd0eFYybq9q/79nzqRyTnmodIyhW3Z9pGZt93C1b3BlgWlWnURF7z88Q1Z9VGp4r657dW+UnnOvcXyJRrJ4pFqrk4i3TVNq4Gerf1VgY4QmflBKZ+NkezKrAcePY0GPoGKIoniMajtUco6NRn9dimm0vXS2S5NWMnyDv8JCSkdgm9PTkrYSlXKLs09ZnHl9KJ1Is5F/d1pNNKGSVelgo8uinVuWioGnpsKgZHeCj1RXa2aDYkeFb2xdeq+9kV6QrY5eh8GLtpZe2LRvtlWBoEqvlqwtc0GcpIZQb6Tbt3h2U2AebHGlfJdsd1N3fUaNhXqUl8UBnplD1fV4kW9yPpc9hnVFdGqXe4CzgVaZkYKqSGCGWmqAkzaCj7hioqhJQKM8eFZLj3wpxY1kom+3QmxQk61yI49z4GWsdDNRvG8Tgnc8jYCik2KEpkSmdHJkZ8pkcoZWjWSPkQ87lGGPh+Ssfmpdf7YnwKB4goR5AaNgZVpG249pbnyIW2ZRj6WvY5W7hGKyltCW133EMHNhwXlni5t4iHp/n9SBhMJ5tJtUZl+MoFpdhKFnnH3EkKvZlbU7aeSUgZfTtrKZjYikkb1ywJ2MX0ffY0JYR3dqgHNedI9gPGt8enU+XqyNAaXCWZGKdaWRg3OVPZGaV3CJSXptfYEFsVGDZ5RCfH2AZMKCT6lCtk19U51/YIqHR5dNXpnEMF9pb1t7ZZ6TfDVviJmbX5FVT1t4cl5yjX6EZ218aXBosFGEnF0yYJaGloGRj1wrZHOGr2RAgXSeh4BwX6GjfJVcbq5gIU5phKKOXWo2G2AkRWZLw8pfq65sllWViV+GW4Z3QD09WnWbgG27cZFLr1+KTapCo34wVktohbGMVOSDWDF1irhkbpJpKoA/SE/FkD6CcEBhvYhShv+qPj5te1pgb4WOpYipR0VAlH13hHOkUEZ9ep93g3XWdd+lfFtdc5NbprVseUZZxsVYL5iQwV8/mZo7gZVmacV5QoWVjoVF/4uOmm1zFm99Mnt1t1CjPWdZeY1aeDRyeJR2gWuFsVeHa6d0v417t8G+akU5pjyTrDvgbYGWtU2305quW5nJMWWNmj7hYomWplRomYW2I7FjsXGXZySdjViWgNxtfkdVaGRgdmZ2a41LdIp2Zb1MfFWfb3twPWZmUGx8XJCAPIFPXm1vXZCQb5E3IGOUmW00TXWPbW1kAa1skkvPVk+HeZifhLGGdkzCdW9PYZuISJqBc2qGQU+6mq+GRGB9YZtyi2qohKZhvG+Vlz91VDW7d2WOP4F0cng0QxRnYptmMLpOaiRDQdjSfXGMVp5dZXNWw09FYK3GWFRZdrQikEq6a35SLVNXUp84of9iYSxLGm1BvjvSWkWgR051eLai3GZOOjE7YVWPZmmMYlFcYVVZUb5FfCJSYy67J62izmvUSZJcc2LCXza9YLxDVhGzpHeSqbxX6KNmeMedYbTgST/Bq7FenXO0R8uByZGwbaOMzFM9mm9/b1A/ulSSen1WnWV0p1Z3TlqTtXN5vMVJh1OvoqOJYIJiQePSSXrEc7B+u1uEq2emcbh+nq51rLW4lHx7U4J5h/9wrIzeg2BvvUWdUY+QtLWZbmpnwYBTuoSNnTt+XsbIe4qYrjKafXtovyT1onJ8S4swrhhssJuBSnY9SVNIpFWgI2Z1X3wwYVhCnz02enkrIJRuJZFBIolTr5mET2UwecOtzqdbBGs2WlVdX4Fpl8qU465zNqFoblGFpjySemnFWTVtlv8kRk86PMVIXI6MhDJmb1dKQGGL0zuAVo54jzWfhaQ1mZ2XjYipqLtQH280a2uwp4BsIGqRmmxrYrFhO1SCZXhegrmCM77BQrdJbYlRZbr/TMquhUpookJIpBGucSZXWtFSkJtCbLiBTW9gqZMxSCehllaWypiMnEVTuBqwgUcaoLWr36zNUi6SnoKOnjtPRI+Ln2CwqZXVeKCYSmF5qFiepJKFNGN0g6Z6wHl4qJebfFkrI9V6jYVcqTRToFoRXsGKYkhpAs9WGlN0VKmv4ZCQb82FfXNfbkaUt6BmwHWaemsrwayNGGyqvn9sL5FbVo6LYZRPcHBojIK7gyxrnYybAaPKhq4yXanAknLO1FC2dntmfHZPv5KEoEPWHXSCcbtNsbaFVn1epWimi5p6g8jaZ5FYdmWLVWSFd+2elH6OV35UhWaQdEhCfYyRaU0BrIJQnBpfkHx1ilQtoYJLbHN+kJGYw0pdi1VRrmlZcXCHKd1cb11Sg054V5dZuX6VpTphTqR6aG1DqphkRm6Gh6M+h4x1vzqVP05KZICwo3ZkW25AqW+QXI9GrdNla2CZto9PjjwBb1fJh5BTmXUma1NljGmfMam8VCNemFNTVn5yanmMvzpqtJdTrWuyUlxrd0mJqHNls4RimVJ0fYGZbEJyVDGwjeVerUkz3nMlqXJzsZzIhmVRbHZ4NXJKVl9DcYFqoFBmiKRUiE+CTJdynGmKeZJkOWVeMMFrbVWilJlRcKxpWFKmaUwMuXdMqVxyplWJX3O5XWh0pgFPe3Rv3mSAjWqWWMWJhmuNUr2Yoo+umRtqqaxIaZnGbJNORnaQfL2OSGIrSV27Qci9dU9Zz5uFPjZmOoxybbxuZSmWn1mAq1Gves2UllivkGSyZISDK3JfolutxYhabHBUS5aTs7ETUn2KewGuTYRgoF0fkm6bpiJxMZkIWdVwgGN+Wn8ldZBQdGN7cW9bYmMtnpdHUd1qw8Z/giwvXnM0LpBOsX6EYIJATkRTcxZzXqFdbnd2l5Npd4BHgVWZuWRAfpBndy1XlniFYFEtrQR0bi5HbY8vpY6UgTKDYsW5ZXuBsGt8cn2qh2QdPE+Weih0vF27aEDRrs6eZYSfhnBXZU9YLHyhvE9XHzeHN5JhlGiFjWU2Yl8BQXZ4aql9nzQ3WqRZkaVqY5pnK4xEPSzHYUhssTtGitgyZHekcX+eQ3WwuEmZ4DlKTo82PztuVJx24pexbAG+dj5hsKpmQ2OLuncTfmC8aIMpi1YVfbqEnYtlTlm6SV+Nlx+emIEykhhLknaf1XRjUlmtZmrQvXGVSK1f4rOwYsrLWsS8vVu0gjtqdYVmfculR81YcUZLaW/mPpNwxbbgm4rFZ356WnPZln+CyMfMd+2Mf4Q9iqJljrlxoll7RqdFm05ZdJ9zPmkBVlZzZpNbUqZaZXROl2M3XXo1u7NmVFVzUGlMjnFdeZAweLo6SnajlG+lio+Rb5iAcXh3e4qla2GAZnybRnWmq4NzfYV9VFCfd4aLl4RuVatcc6CImTp9c5Zml3iNoJKZfFVuWnR4oHqEdYmtUYBxWoCVZDh5XWQSRXyvZl5LZY+lqsNktm9LtmpMkaZZYU1vXWVXiziNV5FHN08BuS+oRjjVUq+pX0qP1TwwnHGcagqvHj1uVL2Em2toXnzLFlJQL4WBOxp3Q2KFY51xYDdPg3lZNC5cRLh+kIaiHpjrdplelF5wjYd4fB573ySON1RcL6W9TGmSUj5vRWmFjNJiKne0m7uLuFeqNYsnsJlT51eCznxWybi/gK2SSpU4oZK6M3mcpE2LWoVNb3ODcGNnlLSpTYeFrZF2g4h/nBdisY5vcllzsyA4fm90VnNnlJrcT6BSompVhkmPr3GNenFsv1VqaErUWomNY8qLnceIff+ztu9QVlJxt4yEcJV5glBabEZTRF1ZTU9zuaFXe1+bAYyaaFFgeHJKbWmIR0Zgomk6TGMEpIKfKpCVkl+famN0X5JxcHC1cDRPjoNWrkt7dFSLmFafa1KTr6G0UZ1tindMXnl8OJyYhHqDnF5pf2dsk29Lfm9+UkFhgGnWSVmQKVick1+VgG7/n37obaNxKoxbUIpgaYxgkWxZcVbS1EIjWLuZlZlYYaWSvZy8fm57bm0pxJ+UejaEqDRzdKSLcTZZY541OWBpdWdxmqkjOkudnW8oqIQNlqLHXI91oz2PeFZdWxFSjV+wTnVDgHyEgVaghBl7iKd3zGaGhWp6xILFvxpswEyFcXh4Sadra316YWex0cZEXbBMQUl+xThhYht5qZsus55cErWemzFIupRcKrdf/xV0ZEOTdn2ZfYGNMV57maKHpohIXTpDqkvavlCtcYcyd6yxhmE8UXmcwKqMXqOnftGbbTKnfV1HapmOSGliwLVykDGIXqlsxViDity13qqAK6ZTA7+idj1lZoanAS5DNkaGO8HJSoa6hGVT7yBv8F2jOtsitpp3l+lzxdlpdY4iX0Kzh4LXdXi3IyedBklCPq8eYyjChptlgyWdj1RiQSIxc7izS+9QJDl0i06DxFVtxqxoolhpj4k4uatEng1Pg2S8EW5UbD+wSyGTusKLlsQgiZR5QoVEMp5nfiSGk3U5bEZZU3mIbYx35m55cVd0nz9EDq5tvS1QTlmeP9OEUpWIhjsxiVlzXmpJVnmoh4Z0XV5wcWmnhHBXqkVCLmNfeEnJvChORpFmZINwd46tG1pJWEEhsmBZNEWvNHmjpI9djp1iScrAPMJ5/2yqYHhJm6Gskqm5XGtFP3Gbkr5PbJE9mXp/kl+Ad4+lpWOcs2mOosi6umlpgJmGpZyNx2h/qZGClLBmVpOHaWc2i1NNrlVHi42ahJeZXmKdcym8mqSuh2lDjLONP7F1l9Gmh8CId26KtWpnn2FkAWVvgmVPaJhcSsVll5hQdrSpUGZ3xKaYwHGAdU1cm4EotnhTWHuQQJZqfE1/iE8LzVg4RI/DtGRFkV92kYcut1pTVktgb34aydqHWYOYOa9oCIJKhHukULMuMATHnFxgO/+SLUhyu2aNL4uDbT2QyH3wNaQuUZODcXo3MFA4R3GHQT2PwpN+gWWS2rTidpKSJ5nGeFyLXWtPfnvKbVVrooSDhG1BHZuzi3JjUqSRiB2bfLXSenCVeVU+n3DDnhBA3puWN2NJRopdhyZhYjSAPHinanGVdldWNV2BRERQdlhfRLdlb3NrRS69cf+sWpJ6S5F3cjZiLFsWpUU7gLhQclyxXTxTVCaCSHbEbnWHuGtZjkzKl8IsQLN3psZ8VYi5pFqeVpKjetl5eCIzMb8tC2LpnDJZlkWUmo9Vr4ZVoS6smKPAgGyCHHbNcUpCdJF8aR0wpHaglro6wwVNynHCda3RfwFVtvebcEm33VFDwGBugKZ3Ex16JgufrTljrUZtJzvmjDGcWkbPN6k7tZAOIqBZcVXGfp3czYZpX3OYiqJFSzD1gUJYXqO5Z3+HVnmomm1jy289uEDCts8BmDZFTqWGf42MVZKTumW5wpBCX5lvjWxahY9t1S6UVG2GRU41bZqTonpwb0h8qruSXstMXH9rV2VYpX8iboeZ1kV3kmc9S0hPbKJ4kI6EPJ1QQbxxbrREln5pbNaAa6PJjRwyHJZ5ZGV2MVRQcZlWVadXYz6oeMGmcFKtVHOih5++Tms5QruehpF0jqOgu8VUc52OzZKkaJLQXnlfo6R7XGNSSHx2knanJmzZiUsBZFuFoqujfnh0qYS3nk49xmdCKJq5VXdvVIiLS1OQkd1neFAysVV/a17ZnLOwl2h6hGm2UlqTlFuWhyhEP0iZLWApYFarmM9vGIZ2kVI6JVc+p6BgU2607wUKS5tgvIKtOXx320FkZ3lRlDZguGJhZymxo8fDWcZv6cBCvjpFupnCgENi/5l0PV5U1E4hMXE7hGa7fOG3v+qZsA9pK5HKwLCWpyisRVWVbHWAlkl8a1CMgpxoNJIBflBYunqUSzKQhlRrw19RimRedUmjUGa7QXdGhpiKgGqWj83WSHaQlo6SioslWjk9UJiIRHlukGKngYiOglit1opXcpkdZ4p+tF8sYcxzimi9KnHPfZN4h5tJQbm+lqJjmKVHaXVhNaZtil+CumN4b1uW4Jqh0Gs5d8EgcLxFN3iUmYiVP+VidkuzrAFxYYXPQZB7aVJDHPl9VW46c4myflKSXKVtXFF1R8emUleMtVeQh2JvtT7PTUPch3maxb5TKTftAatpVU0EfMi6kk93hH6TooWbzCRlNm/GnXdQpexQHHPFlVe8npKAYLQ+mdS2fnRfKi5xnItgmaFyuEJuTpl76Hv/i2mAg5SHa0F/iUCLV6KRd3WJY6Wh0XiqnpprkbSDpUCyqhGWYcOQkX9KXJyVQ8erdHSAfEhlcllRjotXa5F1j59+WkZgLVKpgZC705B/5ppifVmhiN2IomJ4rl91RWaDkXZ2fIFulqVNlo11nlBrYmpLiJe2TrIJi3VvonqWU5qKb1p+nLJBOaY+LnG+uIiAdHxLloswezWpfpWEFHGocBhpYbHOOoaZWUGMV2ShhWEPkneUXltktbNvrI6KqXzGfq3BAVuXjheaaH11oDhNoWJUdlmGjWvefJ0WfUuNtr7KZ22GVepeXFhgvGKhRJl9c2q2X4HhTI1sQqZ6oLBupninrHhtAYhxkYt+FWE3h3V0gkC8dDFpXahPGlaJb4F9SygusnVbZ62DxmuSry+VsrSmQK5rb7dl6Zx4qGCPzJbLeeiXnyuuVp+dq4GEQ19lT5zPi5DdY6K2i7NjrI1zhrSzMkJ026yxncZzbKqUgnSHb42knrupsWfEVpdjkpSHcYpXPF9sjoKTUY14m3lyYKWWTUJOcmnWWWxt3Emwg12CrnyOqcyTjbw7gaSlVGFITk+KkIqFYI9xn16rrYZhaZ2Ti9Y5THl5tX1CpbVzmqlphUdNc4MBilyFvUiNQneWhGWeyExxnZ++THA4d3KqUb2JYktVi44yg5ByoW1+UY+OYH+jfLvviTR9sbN9WFp3ek9IkUWZkII6mbRNdWZ7lb+FXH5TgpNSQH+QgKONlZNNhHGfnI9ZekubxUlvpsSvaI+QZUuGo2iLdGe1cZUBx76nZJCWbIOduFugYqd2wXiVMH45iYSeXYBZfJlshnuEmnl5mVturp58HFm1q7R9lHcslFuX0GJvQJF+oMGDgIlXrKjBclSZbYNurG1/XrnjcXBnY6aFgbUidLBgrJlcZkxSeWqPj0yYgWKmoFaeXY6aT4vJV9hYZY2If1CEc5u5i3jEoZGgamKnwZGHq3/maHmTpkZWmKTJjnSrm4+BAnYBf4WAiT1dc5mRz5OXw393qJrFW12fazKZka2LmBp1SlemsGleXKbDajZQlK9k6I2/shusl59ytq6xi6iGjLGVS2m0cUi6cI2HUqGgh8CgZW8wWGFQaWZTl5hqtYdFfkZypEutjf/Bq3pdqW09mT15lWFpfYVrVVGOeThUh3d5XDqpeXuKS3uGfTqdcYOYcnRvYnaThoVlpm+eVnmJl7pxkUGagWd+p3+DkmhedENqkH2MVZiDm0uBjnGeeJGQeJWKn5CpY5B5dWp0Y6eeWW+AdIWAmVZxfwFafmVhdYdqR5q7j3uVmGKIfICWeZp+m2qEio59fZh0iZGGhoGUdlqCioiJUZQZvopVcue8UW27bHiucKmz2ldsdcyZjojtbMw+s9BpqFFg84ePhJX5j3V2n4ZdfPiei4WiJ3FZYMGoXddQgY05kFCsUamcnWtPij4BI7qtNImxUqC8KnRbg3upeamlzXNXonBvXJWhZa56vm/gg3aEfQvjfSWrw9N3cnlyb1Z0OzZpmo9rr4yVl3RWiVNFjHVtjGiUvHdqkHh+i1ZWbnyVc8qLkHBpYYdfgYh0e2dVmn5ymIBbWGTabmuIrY2TiYiIkXKMXFqQZJB9g0ZwfGyJZm6We56lVaGOQ3C+W36gY51ohnlwhqF0cm19cnahhHeUXpRQdZN1/31kjFORfpZtVFaZnotGlVHAQ408J3mieF5YbqF9RnZ5fZzHZGRbW6CSc3aEgp2EYINbpgGSTnYlVJjHkGyxhZGKY4uGhZVJm5mePId6ZliMS27HdDS1pW5ufJt5oKN7hXqQjaF2gVA+e19wl7ttXYV5XoLIooZ6eWKTyoh+cHSFjomkhmitvS1lxmeo/a5xdqVTH7I9gEp6tUz2r1+OZLpmh5/JWrBCXpJit4KZbjwIvgFXwHCLaqGFcWi0VJ99nnFFjqY+UlWMhaaCvw1apJKms2BZm2rfbleBgIdnh3ompk+xR5VWOZDVo2iomXzayck0MHRHgbHCo/apZ4R/XI5/f1uMjYKkmJgvboSEf0WEsyy+V7YfM7cBlOp1nD5yd0Nnallzh1OJr3u+iIu8iXxTbHh0X0VHmEe2h2lWf5J0yKiJZ358oJC6ilR9m4xPglWbm5Gdk6RNTZKqSH7CvJyDz1u2wpm2g46yZHhNY3tqELuefHzKUFhHFMFmbUtCdKV6M2tPpmuykpRHWHCMjbuKAWI0nUJehnlyi5F1eFd5goyMZYF8nbxHe2p+kntTamGOTVeagUFQfHRkrWeGdJx4S3h7eVRsj3Ojjl5Pgq+LboCPwBY1dIZpX5+CYIkwgpBna2dJSl9sRmRPQoObg2eOWKB6jKqwdYJOmad1O2qhhqtDYnshpKynScJPcbDch3WheYhmVJG5eF1+3Zhodpc1pMQqY0LBhL5lQVt7bIerbNkur0iAf9Lo0HGba5CVP395UVg+pGiXS1Z+XZ1huHGQqEYwk6NyeWFxSQzIFQKVmb97jy9HDix2eC2rkGmAgLtgiWf/JL2HoBc7lm5HYIsLck2RcaZ6kVZxfMSqV42SWYVRcsF9XolRoammo22EV5DBZ3dqk4lbfKfFa2Z0fIWQesG+bHSDar9PplxEgMR/YkmmeVY3OpRuTbdxj86CYJqwiqhEipJXXKJ/XWaAxLupmWBifIFPlW1iZrKQX2+gRjlta3ZDRgFZa0p5dJGKymBrcXJ3lXKfmZJ8Z6lXgL5Iolwhm3qJV0aTXXvKiKSBRI1Qtd+cfZU1SphfR58/emBK9XilW5luVn+TgqTbo5F4pthXTWF6coU9uIiCfnl7fVaoIm/hTKGKsHw8X5gjsi+yg4FmVmqImaxPTG+SmaI5ZZiyOGmHwZ11jmx3o/9NQlOTgY9YbGzXpcmXwFJ5yYKUv1g4cHn/z3yBgnA3OGooWUx692d0cDCNinicbX+MoMBxgHtyXFC7b1VWcHWEl2OZcTV5OKCKqKePQLyOp0hGsHc6jbx/g7hRbUW2o5yQhIZ2RlV9ZaGocZejWoCKoXkzx8cNZXalhG/PoqxVxjN7sIavtDxXQmV9mKSwmYl4pZhvcPIzoZd6z0VpQGNUIK4v2SzmeMqKZm7We52er8ydZIBldpmArzZfRoxrbeKVaUz/l4R1m7OwdT5eW4VuGYRQj911XkeBFnqHa4rJes+rvlZivGF/QcezYcBIiVVctk+p089ZN1ZWhj61l8lCljOjSJGHYloeoZeBnQmhTauFXQ06Vm1gyy6vl4cOnq0BixWYX4F2poOxlqq3YwGgnn5ovLWVYpyTcl6yrqWeSFCPhbtdmnCBwK98wKd2iXiHjXuHelyAapR3nnNVYmmrdJivRkMsgLBlXjhtkU1EtZYmakt/NaW6UH5yVJ68pnwkXJxsmmyAaIRYvo2El69dd2jTsrSiUf9rKniFVaFwmKyvWG1kVWiApth9PD2EWHO4PEukMSfAncRyxMeckppueG2mXclSxKWolpdUXXlVfpnAcEnJmSV+ZHhl3sWNacHFVXSEl4rDccEil7hHwniKaSp1knmEcaS3bQ2naR+Gpn+vqLhajUyZf04Ben4rdXaFyrJzVnFyUpxNH5iBfKd0aY2PSmZVXnc+b1OLhbLub3JwVWmpUr2gXllMa4R5f2dyp1qoixq8qmmHYWx4q6SigLk8k3CYQAqOmqmsW8rQNnfJQpGnLL5Gtk+BbqpMmn+ZZm4RXYQ2q5l+P6SAYXqTc69qUaWwWlv/WC9VdWt6llNOqTp4hm2Px4NRQ490d3c+1HOgOi+JkldJoFV/b9OKlXlj5YKRpj6hk02NnTh+r1p+h3t+Tn6aWVl8kbRENlNgQ6+HY3WChHB0TohVkqmKVXioZnd9aVm1eZuPa3PAV2mKh5xSaJ5Gv4uAbkl2dmRojnxor3XZwUiwnBeKc4Wvin9hsF4sP6mgWHRWlLSXVos9RYKLWVVuTIR+l5Zmdlh9qzWWxMNeS1OHPhSHTmKTf6F+k4bmn2itV2iFrJ2SRlMBiquUkKdaXnSdfkV/sYh4fWcYoYCTKWKsUkFmeFdypEXSUrGaiHd1U40xTZY1YlGiPk6xrgkHsHthYWxdt968TqxF62aMtivGkLyVjGVWa2kyPpycL0a0vG2WXKaRYcGVjFnCR215gUuhsYJzLx+DcMuxZ4qLbWZeiCF2QocekHz/jG1oUlscNZp2USzGl5xll3Cqmyh/e56eyohapxSBV0+DaIQnvn9ckPaxUmmvYHBiSz5ogoaljlqrnVCYiK5z1HBhj3dReIZTmnVsfXJ8eXCQcWKJeIiXiZJ8m3xMbzBXUI2YfZ1nblGTpqyaxpSFe35Yn2eLYbpFS2KKb2+JoZpddEBNTrN3qmeeYqiSmYaLendVo1VUmD2EQoKMfW9/pnljfqBDt1hmoIJ/YmsBqGussX2PqPR3pmOziJdlgKlfVoCgaWh1qpBovaCjlYF5nL4YSFa7rYCtuohMuHGutKS8VGB6kH1ZPDendZ0soKivkk18m3N7e98vaklia42OW2FKloJ2hDmilXJ4kwFXnlpIgZ6egXh9UoKugqiDYTWqXrtZh6vijsJtjsiMKrOHXJHBctNOVEiTYo5raXWDf3405M2xy5pcV3RprE2SY7NIegnphRFTnahwfpN7as18o5+RfJcVnm5u/7CCnXNcxKyznJnLeVqGzoOTXqyDuWSDTHCSTZ2goI9ItpuHv0egpLaRqq1iX4WcfI02QUhroiFVt2RrbUeSr5Z3eajOW145bmFtKpdLQS9wmqGJSVpu9ZSUi6i8ukWyP8eSSKd2rUNRupyVaK5QmY6Ne49Tu3p6YKGQ0nnEvAEwfndNgHF8K1KQl6BWcHKhhbx8W9lonrNb1l/MfJezSD5izkqeSb+gLr2Y0othkSsyQ5WKqpxSxJOGqNNDpqmwJJ6xMcFBVG4+S8KzyWjNpd58il5hl5anyKN/alhHrPlJxWSJvkFLjGzSpE2PoHgtd8MiWmxqbXB5N4dYcgHFrZwjoHC8rniH7Lqkk9p1qkLMv9PMbL6Vadu0Iq5se49+gtzclci9ZIhfJpVtj453zJapWKiLXH5c6klU1qCYB6vOQLuPaONgVMd5cWZRRqJHbnChupaurLuVY1MBDYtddHy0Tk9jW3Bti0pyWcCmjG59Wt5SMU2ev1q5kaCKXbJnx5KVTPm2TXt6JYyXdpyEcFx/zopjmLFXZZiRNWRbQ4aagoqIoHKjWGF5q3ifYmCzgFGvglYcg1sph1J7XqKXfZZlyYJQ/2diX2x6dWmFfYuSo3GNi6NxbYGEmXrAk1FatVhUeb+NhoZjeGCBV3FTd0N7SzWZbKF5iX5tbJucb5eXgpGJfl6ChoedgF1bbFedbYeVa41YiGe3gotXAY+ek8ZhTnZfWaB5aYaMVp1xhVeXeYOOk2HIYJhYeFdbN5GCootyf42Ij31ejYWHmJSeiGaJU354xZE3pLBdZ152No2irXcbipIdhStGbmWUbISNlNnHbbGScdSVeHF+l6BDtmq9gY2htGdXk5Vypp97upppYVWpbk9khHpZhV5SinN6AR6lhXVZbMRnSnd5grltvV5ufXJylNaAlXadbbuKc9Gai5KsoX5YaoifbFwInVihfm+NQ63BZp1Fl7yUdf+cla14sn03NGg8g0Bbplx+hneuJLSXkaRRo43hjsOoPiFdLWC3gn95kuIxO2a/T2qXbH5e52pJkGjSlWaDVUpcVX3Csl1ooJ9503TKpGyhkF5yl1myaml9MuyJrK+jo02WLbmIuDNJf2ZVymmhXIWJbhkGmEFhe4a+fp9kRXRicHBmUZB8236xKF9dl8FnSpVzeHVYkFnDjGhaiKGptLicom55yJ+bcpqHxy96eYxg1Wh4P0aLYV6pNHxDgUmEXVF6Vo52qovNzKtWeXFyNUhOn7zTf4uzPQ5LnAFrb39h0mCMmpa0e1ine5CunF2CesbZoKF6tzh/f6gxw1mYfLxFqJyWiepeZaR/qrK0eH6jW4tya4Nc/26Vf3SjvaSElZ6GZ4Nl22qyjo12eJ3Ggj90eZmBgHiahECKysBmgnRqfZ+LYSdxiM6ZfayOaYaqaHmdfHaic3WmgqCFi51AYIDef21/iJGSsGNsWVqAlrJbMDqHYIhUcb2qckzFeqhvte1KYKCdZatxvxY7oKSbp2uVQy9MhcNOrlmGn7uId3QonH1x03GCFJSbcldJX2pzfLuiZyBXWkUmlWFKQs5yo1KXATWoWpQypTuJe0+nwnRgTK+GWeVYsU5dhn+SVrZiY4ZcvYuhmmeirGNidMuGR1/POTmFUTIWxmltLqHPiW9WeXi0flEslCA0bKtTXU5XPKiNykY7YAFYgitFV5iInWWEU8FXW2ulc4inaV11d4mMOnmpXNeYiH6PQDlFlR69bmgeknV+0SVfjmzjUGhTYXJyWquCgUNOpHRgPFJyT5KHXWxLuMeLN6ZWaZf4e2qNEIhQNR5Ow27icF6Bg3BtdsZ4tZCGdr3YoU+j15KaxKF5qbHYyKM964KKvEmnaYCoeHn/wtzDmII9rJfMh02AdXukWUM2ajKZa64wnbyJworXxUREZ6cMZzxroaBth/eIpU4nfnHeR5mSHzEjcq1aeGSydotLcWwWkm+E0keGLjmNnbRlhmlVT1uKhMiZXFl/kzhWaltTZqStyULBbFpphVFipnt2k1KafnB4lzfBdUxrZltvkVm8RXL/VLNOyL4saJaXW7p9L5e70G2MXExYabbOwp2HYGmYHJhRoY6iRc+rqOJkPqSYwZOXbbHLMakchLYxp4isxFg/dVg5m1Exn31teZjabURRRHGXFBl6hHhqiFsBLTCNgj+fZJJxSFeXjBV0TC2GY6A8XWxAejaQZK+yW5e0avuPIrUXZStoWdyCrrgeRpxZVptSY6JYVZRd4YOPToPSyCc9Q01he2k9DaBmPwOFq4O2UF9Am3KMabiVSoCIjIyHrIfTb3Vgz5FwWG+ctXXHTbFwj51haWoBk5agT6ePJ1NkUMk1mDV0kIKIjlU8pWSuRnKKikZWmlgtnXOuhTd8w1Nm2ahJbWGbhYdynm80S1aiTj+JsJTShDpsfB1zjmjFq3Bka32SutI8aK/iaFSgxWN/bBEr25+WUjuHl2rva65aSFJQsnmga7GeP5hrb3m+iltUco93O1+EOcPSmGdpmWtWg3Ftpa+OZ31ss6/Bj3JgSbaLnZl+VXNuwofTUraCjKOjn46iUkpcXnRpimJNoDxwkD6ZSzl+mnFOAXttc2HKe0+JijZLdkZW1ZdhLphps1tUc1B8WXhZxTAmXypqp6yMr4iejUlEdMtbb3hedFybTF6hi/9RYozamGKcrcWEWmyImmxrXCx367RaftSFXGaFm191mW5piUyZoGpnYGKffohpW1m0pG1iaIpkzJd4g3tTlqNhg1KEin1QUXqaZZt0tnZJcD9di45gPZRwa6Ngd52djUBflVpwjpeClmeLqX1pdXA0UFlRhHU9OLNeondl1JNxgq9PoF+HqIOJZ3Z7d6xjS/qvH6CaQjy3jpOstGdYlFo1QW3CQKZkskKQLUR10WeShVeHkEpQwySympaeYFyRkJCVnFnAdGipjJiAdwFlTwhHknl5aGtwgUPEuoRlaHJYhqWaXpi3s4XQtXFXyDiRhjluLTNeiqsv73Imy+iIhlNEKXCIb2INl7VyYmSshV6jYnXL2n5FrYB0s7lzfpssOGytZooivri1mX62T5VIPKI/ea890kTGRmyMDrhGp0CBjWMYQ/Fja1uDBEpg2p99/7NpKWE2pcFAt5t0eRGadqXkTcRdq21cII5bpl+uqySPhXWkabBqWampVrJoc3Zinp+6bip+NEzEeHJtZ55/a2J+kZSXc3FfoLhWzLDYXWlytTJrAUkgYm2WpG6ry0ZOk1p4h1LFpGRGUmZOqXG+pmhbZ1JnHFtweF+Gb2FWlo6ce1WDVlGRcYrCkGOOV5GloKOipoFpZ7Z/WoWkc5mbo05SYJGNaItMVlahaoJ1kI9Vi4b/aYi9fraig1+9u4haZqV/Yd5lX52NR5RgnW6AfpatppJUcXF2b4fJWI7hd8FF1KJyvlmMta7Urp+4e1GmrKrVbrRfa1qdcqutpsuURpdt35aqfWKPpItkq6KMeamTXnmTi4t3X3OnjjZtf6pMd1ZJgFxOoRteXwHbwJ95TJejgW+Ub2B9n2R0bmqnfmOi1ZyHVzxkYZafMHF+xFVxf0CRlIFLaounrF+klFOadapqYGmPiHGbgFt6hXdFed5lXdh7QzZub2qYe4tGv3Voq66fq3Esg2t/S34FnYGBf19PkVV0hm+yauKKbzm8sq5ZsZ5nVyydV0RcgXOHYaapAd2I05KrbYE1s5aAcEskjaOog2idkIWncIrAoIxDrkSNgkuCjH+7iHs0baqPJmN9QM5yiBJWooWM5J1y0KZhlyVzQrRUt5eCeUqRUIZggrNOlYdXpIZvy6Bta1hWQptreK6SjlxbU2yob5uHZ3QsYZSMa6WiSIh6JXKasVe0cLfJfT6D2k2Onp+AZql8bDZZs+r/8RuOfmRxprmU4ptI+khBjqO1ZUR7lXtro4+mW8Jrh1+gfUODVViPsLFpbpyUTm6GnOVSxKQ8OyNmhZiYoXJBiGVTNrHbbH9USbCprxvTcq9kVJF0T80zMG9NjE93wCOMdYCXiKuEtDXIcTh2omtIunxzY51KcHKVa4muWJJTtM3Mg2yFaXK3j4WGeXBvXZWGkEZtlk2joMD/dX6bb4qDjlR7nYqch26CmqqRj12siHBBZbPQbMN3snJewHlmaXiLa26IVXuAj6aZiJ6BbIZ6u8R+nyp5W0NbaWmKccppY4ivlp2YnoSIiIe6nIeJZ21yRlRIcEMwdrBpjFh5lqR8Gpe2mUdxq3aQlYWQnIFwmzDLmWSphLd1b12kd6iOYm+IjFNqqf9/X6dslWhrf6tnX106N25OeSx1qlhPkhK4wpaNYDKceFJqjY2Qf1OzeoNYXF5js6GJo4CObLWLpnp5a2jCtIyRrbdvm4GBrZS0kHt4emedw2Wwqow0mW0VcnOATYbDQbtrz86O2MkhSNWTiUGWrXJVU3F/tF2HgIihvGNoRHVAVmp9daKLXGRwq3+LzuS3X6msyoVdxpZF0Hhkotijl2ChZ12Jzqs2hGXwTp3/mb6guK9gnLDbViBou6OVc6wQno6U1GicXa6UpWK0xKMyxZWVuL6Top2lYp0PW5zPLruEYAHcoZJIo6W9YJG2jHVZd4SIfVOzaY6rhYGyaFB6T0eRclyFSmO7arW/y8PrTZAer0tOa1Ziq26g7JCQZHtSvqJuPntim1x/Y5lpNmKaukVok3eGQrJveH2lPEh9pHRjiUJymYFbnXWQjltHnoJuf3pbebEBi3WjgYaMimh2pGx7uIWNaaGCrJWJmI6GiUlib0llWWWWoE2EjXWFg1pVVVyhkGpseDaflX5xaaV6nnBqiJuxfqemlpCMm5+DeJeYhWaMVI+RezhuR3U4TGSTRGqLlndWgWhHkqNAhoCVkZhdq0qDdVhPN1esQcvsY0xtb7B0qJlpqYKVg2h3ipFahUxvQJF5bUCDlHqUWHaLaYdBXW2ScGqlQ3iYYLFVZcaGQZ1mCoaaXI+QRzysqlVue556hVqfbKB+l6C7vC6VvJ1jbLljeC1yc7SNaHE4qAHXemo6g3tdYZlynqyhcCN8tUlpzDVIXlOjeXVudVfCnKh/im9qSsA5vYtQuUqBRo1hpmacUW+2upmOc3dO0IeUp0DEpbxieo9zk1GR5FkzXzg7dE01jpOQuKxRg3aAwwF2rlFOjJ7UMayqQmi2Y4NpjK1V0piuao93bKROUaeoInCIqDF6p444T2uunLddQnvIjiUwdmCvSrg9nU+CiIfAKI1HaJhuskJ5jIp9tVyqi2OIWmw8mlCThq6wSFRiAaB4m1yMdY1xaIx3klYsf9F4Xpu6kYRndGVme3ZqmQF1mMFupqm/djJZf15/YnVAMVmtjH+IaYxiYJyNfmNScZyDc6uMcnCxlFZ1umuwZIByp1tfiLQ+/19Mga5gVZQ3hk2ST5K1cWlxfXhnFTmRZxigUzhfoIa6gnmhscRTcnZ1rKCMbRx/X5J1elrJh2qJc1R8n4Fnm7CI0gtztY3EalBdziuRpVlLpEibeLBbbTmim4TnaFyRjpdJmTzEOWqVkJ9qXoqpIcRjS8dCSVesoqEBdxWVcWfdkJfTJoKtvLGAu9WZgtasYL5Vl61/5Ia3Ul9DmzeRKFJ3fl951VjHxXj0hKtHasVIG3Nqi6KnboegPmJwaDsgl0t7eErGOrHLRF06RCgtpMpbmnZ6rZbVvUJmZNXEkLtQPTAcZFlI6p+ZWnaiJnN0bY2jjzMSW8BnG5MH2mNzUKSoGfsxnJTIrSsFK5QBn1wdcW+Ygz60GmuXhHVVi2JmoGlQ0MF6gyyWp0uPxrhuQ0VxVFSglKKcg24s138W4JWdOaOpcMnFmrc/RxiJZiqiV3arg4I03ETMGGiUT5w+B3iwinbkP5ugcs9fO6mXOGqtx4NnjS6fA62bm3V2XZlahWZSjZOoi36ddTKYfW+WnVpyVIBeYUlyu1RvaoCDLmaplmNTgq1LqnJYpwF9bGNWdo+LqWqQxqm4Soq2o4GQ2bqEaG+Tq4NcvZNKJZJ8erRsg52WgLA8Scl5Tnytdr81qWpfb6DWgnCXkz9Kl5pyXYqujoF5kpZ9j6BUXp5Pp6vQgraRmKJ6lGq3gLGNzFOEZ8U3fX5nennckKKlbKOWqkQ8iorWUzhgAURpX3R/dJaNl5JZNKSxj3GCPqB1ezCKnouMgaShZF/HdIZanmk+hH+QWXqkWXGDvKuImoJhaqx0L2tdbEeAi4ioR16Bd4qXf4mcnIpPRlGbtGhQsdyzp1Z7t3SdxJKrgFSUblWEfYKqmH9hn3tNWYdnljSUfYK02y3IcC9vjYVGjFdIdW90omqdapTJRXKehKNY9HJaSw0nlVeEtFE8PZCdUK9+PqxzZXpQP6tqjYhlv128kUGRWoRBlGZFJFwBoUxzWLJVYztMvVF+haVMVnhrVR51eJKsmrinjngxfniKiUGGTn98p2WnjKF/UHVihnl6mm6UccCQhIhssKe1oooBzY2nYYRazH6GjGx8fkCerc2GtaODkEldmWc/bLRqnGWbj6mfTkxpgRt9fF+TnU+Yg296wl5pbX6XTKOWgFOUpnahlkmln0aXXW5qd4SBR3TAp2WKk5+lcX5fVXa1fqEBbbligsJ6gTu6e4+dq3WniXimXESAbF99g3d1eHuthqnij2NfTpi2U2+kg6ZfZxY/a25QjY1Dy29pwTq3sawvn42/Ioh2w2I7XYhte1ePk3t7TLuhn32APpmEOoBvlWGYfcJln3RM0Ke6kZ/FZq/LslNMqoJNe2Uez2eto+yqXmhlo1l+eJltUUpbb5ydPGpAhX9KyJmDS39OkHisc7Glyqyca6Nqp5a1kyylXYjplIR4hZWHA24KSGaCl5KmdtzEwZm0ZJ1rT0xzLWh7ZImk5XGldQh01oRKPF5ltZJ6j4qC6AGbSq+ZMi5rd0ZliXrKxI9xxFyEhp+Ng4BAl4h8mVyLmbVaYqtJjmpcnHxRXG5/YZuHyI53RU1sM4yWr7FzYGyl02WhiZGFp41EVk5juX5eUZ5jTmqzSWZelm5ZfMI8pchpZI6FpDRgoUqzAXFMlHiFnk24gFSTvaCkdZlniYR4pnmTiHqwdm9ZY8uhWJ+GsnN/hjByWV9mj5JkonaWmpuCSnhZhVVAXZOEZDy5nIahj+RbToZ4UYV/eqlpf0x+iEmXPt6tj2I/SYeCZ52/YpqLYZdpu6eBeGOLKP98IVq7VoeORGdsUIBSXYJWb4djhXuKjsZCvFljfnlko7iBuT5IzFtbvGBBTpKqlC2Q1UpxkpBxhZqWo4SmcZCRYGaENx0DGF8WlWldYIALX1V+Y07EjmFeO4rpYpd2qYKipH1Lm0xOwIB7xZOnn2FjvEF5pqalo0g+J72KhJKedKhjdWWGo6CSSZF6j3GNU0BoS2x/YpfOnv+Qk2e7lGZ0g7B7bU43K61pkjWGTrMqxbNxtpV9RZaHQVaxrahdT5+YwG5uaCqDZolwAYlSxW5Ue2lOwpRbr6OIKjiAmohNgyulZ4p4qG6S5HBxSV5KiTh7VHlSuC+8d0LEu29/cGIrhDCabkN1i2yUXHOJUIN3Y1yFNYR6U4hmcJheckKjTWmslYNPwpDoWFGyoJpucUF5hkGCcFtHYWF9hm25WG2S1XhGypGhhZkuXD9DVr9cYYayiJdjsrCmSK2cr4isxLKQNbVCN4BUi5pywmpxuW6aU3KobK93ZJeYna1HJ4x4omF+RVCEeJysZ7SBe1bQiWfm2HRdq4PiHsBmgkh/pk0BuouKlqCAbmhTUYNsPLBHc3WHY2tLeL2OTWR+g4Q5ZXOrcU6OmWp7bNYBPYBbVIBjNHtVH0GabXs5OqG9ZJd+aDGKiNBDSlE6OlyEghdSWoaJT4qnYY5zTaZ/Z4B/k5deSYaidXtvPipTi5JuoJ1xjZ+Dh0trgXdkj3A4tGKNpE6SZcGHmGt2dI9dOo5gXYSPmo/MPjlhiqOA/32AKKVlhmlSljOhjE9uVCaYQLpWV8B/fb5oaQOOhKatpHelgKTxl2iWmG9McoymslFBjWFSZ5wmVZzmp6BigEVgVnPaYkqFQVqyO46+Wl1+Lit7PbJ6QndnHXaFLT3dV6avVlt+rnyhYVeegQxp06VoPIKQWmiktFmWKmC/l8FgTMiSUz3YiII/l0SeXN884z3bTqqN4jmH4rBqVltohVafxuNCmfDUhDSCgq2CXiksZX+qrmt1fyazRpKC1n2Kf4in/4qZvOFb44dpn0k5J1tQYsK+NbxsuDaCPmjfzl+eY2+9KsKtaoWlfK8/hMV9ooKSQTVs9tibg8zT0oaKq5drRhMNScfKnIC/XNODiWR8QZVL7HZxrWupvnWky7Npu6V4s1COcDmxl7eGpXqEgHzKa3Ddv6lfi2yKqqJzVtXTi1suZ4N8RWzDe2y2kYiQH5FTR2M42R1VHU+QWHuMUnB/YVe5dXOCOHP/b6iLj6t+gKI7zGR5THV0kYbCoI7OlaVlal50SX6Qe7dgcaCtfF5jmX+CnlOLocNPn3uicGVmsZKQp2GddJCk3nyObYGHe6xwlnZxZZ2ubqVOAa2bgHZbn3RWoqOOaphwg1t6fX11YGtdRV13cVSTqW9JjH+AvlSDn6idiXmhw2SSyHFbgWmTvmKixZGOXc00a01+sLmMYIDLbWJLv3diS6KC3Iqevou7GJZHir6lelWqRm/gjrs9Q6CMmZSIVURUic6TUctBzIh5elhXsNKobkUT14JVWo1gY6JLc4EiYjtKHXiaf4+G/6t2jnt27lTCimBUlHFrfmiDToSIZslyjEzFhmj1gIqR0YKhbBs5yair251uyJPAWCdiYURLnKKlhcieqbWmov+sv2YSlVl4p1yS6axaf7IrqLuAVGK2u4kpn8BlYoDL7CCEum+W154wrkWzuJmTsGZeLG6QmYWWr4Jqh6KUl3eESZFKoJKZWXmoPX3jnmSPaTWV0zsZelGtv4yITsxMcHIqo06FwCc8b8uxiieiZl+0tY6ZlpF+oLF+rGV7W2JQcoWyt0qNZWUqyoSkiozcnIeQ1mmvf42skSOGsSpOPdwNZoNzMWiTspQyf5OHimlYJGtzWHdvZXGihEmfnFaTjlRdXSqSbyR0oHtHuWg3uYh8oLG9fEyDn1R0wYSHj4BYplTmyKjkAZ9xmZ6Vs8BwYJp7GblTboabmoK3doZxlVKYrMJ+fadZuoShnqqCsqeeXcmvb7tiX5PZU7V8gElKppoiuJtxX7Zvh6QBuIKqppmdClqEtXxte454mIpbp3hodlalg9FpiWyOwzx4o2Rngnmx+bF2c1mxZpWwhFOpSryLjJqekpEPq1mFxJOrbp11V20YZXRrlXBUlkGSUIusl3hocJBmS6yDcHJnS62Vbn91ZWykZ2WuTYvWpI6Cnnx/rJ2Mlp6kOU9dVpqkd4KtsoN3aqQ1knM/kjFgZmpulXd1np7/aJO8lzdfj3uXVid0uXWDX4+kjYpymImFrGZtWWikVaKqe3KJrbmuUWKkWE2gTlPIfYenkJhPf3rIT1RsvnHLjGVPT0Bllai9gKHHh4v5cYZLez6HejSeJ0tXRcpyo+l0Mf/OiG+kbaCopXZwwjBKwL89h1GTcYKwmxQ1gSZUcKZsnDKIw3dCJ3oKbVdOwoFwUXWCu07F5mR4f1XBlme6VrGqdQFlpnKBcapuhrdwU4mDpHaTdaBunpObgH9buNRsmoR+hG/Ns6VSNZXEnMSKc5hEf3e2YIamf5pTqFGUbkuLnKOpYmljhlOekoViZXGcdIBdXnheZ4eOb4KiX3OCSZhffYi3Z2Jhw1yOa2ifQm5SZYTAoGaDtHaHdo+IY56VhY97W193mHJUf3GAoW1QpkNciYaQd32LfVF5ro+3qoMQjkquc6l50ZBWnDNgpnzjmHljn3pBfnLOXFqijm6UeViBtL5fS0esb4V2Q3FccwGY5XV1Uz54iq2ScoCUhrpqlqN3pOJ9W4ybmIiHicuOxmlsyGMGrpl7UFhSkIJ0366NhnVin8aGvMJ2P0mLcZxqR0SKfVyxgWWDDj6yh71wpEucj8VsYZTsk6FHloKJ7415j5OCemJTnXqjhJB0WpmblqJTfZvGZcSGfKCCoKE4sapNYTu3vG2PVqSsnJNufVC8mHZpcoKNdXN5cqWrREmYw6TOYPmuf1RUKWoBd5R/YLP0prtQcKiIqnCQjZWzkYRdUJqMxHxwHY9Zz5F+wwHKzDPBaISppjKB5TJSqmC5oB7P0lV1r5/yX5pgdJmISb2VjzFWgqtvQ1c5mmxemnOJY510hHVJfIChR3KQxrKKOaywxX5PTZudu4KzU0IvWaSwmlB2G5pUbbAmr2VDV36kgMSHq3SrM2NylIZcqiVdX4tIrI1rdWbFq2WiiJeOpGRwbYtrdHyb/6R9jHp/kYg+l2OCoK1gX4Rye6a+hoWCZWeYoJ9KVU6NmaFbnn1Uq2KsdpFuklSWln2Nj2C7llR0cWSUU5d0QbecjphqX6d1ooY9dJRGj7qWkLqPY6uyimaPukOcgGCKzGSeLWl3eV2nMYl5tJR71bm2fkhy/5mfuI3MSXZ/ijLqS4DMUDGHp7qxu2CM7mOca30fm91Cd37Zbn3IWj6gFZSdjXZFSCo4RMFtqFJFjNz52CAnZlA0dnpTWYRjsKtpcXhZrzKLwImZUSAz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V3aiU6JxM55/RbJtjpqbO5iGYy6qJFxQNZU6oouqnZO/SZC9X42GWv+sp7/JdJicrnqTY72oBoFil2XGnmRTXpppZ4lNcK6rwIpCYptw2Kl/mC1sVJJwpqFvelrTlol5dFSqg3+jbLa+2aldfq1MfqVMkpifdZeab4R7voxabEZRnZizsL7FPF+om5EvWMhMoltrhTN02Nd2gVV8abtRj6J0oaOJj2VgdIF/Rp5kpI+ogoewOp2oX3HJU7Z3gYNfxD+Ln7ZOc/JWYbIwkEGZzSY2QzhPeLlcamvYyH1nhaF4lkx6XXF5mzFqUURus3fYcaWbi6pZk4eMAaN8sFh7P5M7T3y/SH1NmaJ9iWgisHGPT3BjXWmbj6GdoJ8sWnF9JoVXnaLJiX7CdrpqlpoB3HlxnFKTmm6PT6SVk5FANJzHOH946kKen3eLqn2TjXNoi4RAPI2Za2WPeoKLj7Z5VT/QfEhGiqaIgG+Eba+aj3Jtcn1NxbLEhYxXs3B9gB2Yr2JBlHddmJhJp2eJinGIcpSfim2NXmCfaJCAkcOgeoZvUXz1jFmodHqBe4x1gXWgpWyYlJOJdmaCZFOrZ1R8b6aZaYZNpl+MV05xVa6cqGqjVmByP4Kcf3yKdbeFjXSVY4BZaoy3eGKulH5VXn2bgnxvfYOCelxJfY+Pi3CJ/4qZvJJ1cZ2fjG2GirKIg6Recz10gYaihq2NaZJ6nVc2iU6Ui88yks5LlHt7z/RuXHOiU2x1QddibYykdDt2dqj/kGxDyI5RcKOPgaVesG7EWUa7bZ6hlGZzf4CGgsmqf2phgmOKf8FfvYSXZWWLedmgUHluebZ9r8xel5WffW+paiaXbbisuctX1H93jqBu1q5wgYsYZITdgGiLrX9VwkXoR4ikc3mS/2aobMNitD/TYayuN2OPh+BBYQ0gV8YfX4q+mCeP57OcfYqt6luB5nJgRnQtU46eQFi+vVe495gtWlaZeIRbXVV8V3s7X4BjqI1Hpl2mH5p/So1QAoZluTaTOYdf+L+3jGh5hcFcS6XFo0yPHj1qh7iXWbBrYY+pT3GTo5G8l0uPDrxqhmjcGxaSXHButG9XN3n/xzOkcH1that2YtDqasqhxEG1BLe7tVSbpZU5SoeBXSh9yIN+RbK1kUiFg6fR2D9+9KJOrlBfvJOvzclJQ4hPmkSN/5VSt1tAhm7amFd6CWaCY5h8PMNxoJkzaXSPmLCJrWSQsXlRfFy6s7yycap0f2+kvr2/k6KGda+JQHpwTa1mcnyDg2eGzE+Nl4KHbeeNknBdtKGibHBmX3dkkWtfkGdMiJOQPX1TgHlzk3hxfV2bPGR0cHyGkYmCmGJlTQGenGbFeajMelGeksBWX4duBEuNTYV9XUo/Pmi1fmtrnHtN0GBhY7qBQp1sWGFqRqhdh0uwTyl7onmEc1OWYqKLeIOeiK7RTI8BlIJmmrkuO5dYm9mCZ0CY9JuoSrtrtlatjbs7dpWKedRzkov+a6WTHZOeycGOkYR7sFBik6Kcp46bnVWDinuJUF3OLUJAQZLMnoh1eGGPNoO4UJpyhrJ4nV9dg4OXa5pscZCji3qTbJ+ZqEOdemaUZHqoopiidYBzc0iTbG13N7qFeouIaVCfVnR0VJqbpXVHknZ1eHJ0jnOYanfUgFd5bHVkXmJ3Zn+JoFdTjLynnWxxlXOAcnuTpnx1iKNNg15+lYH/eFaca2DKtkmUaaGMrJYVerBXUz+E3CNybpiQlXigfLdqX/97p5WDlcOOpK+JW53Kl6Nzt6yYUJiRfHdwxGeJm4l1dLJ1e7JmsqG9gYShiVxdnk9RiIxaYstma71oazqRhaF3jWWoUEmHm3uFeY+Ox6ItbHGKS5iPgqzKkUxVjmxato5llGqvgcOGgdWmKMKjc5BZVjtXKVCeJXNYX85xYKCiqGO5vndDiW67UXOGRkScaV3YaF1dVKJyh1ZkWLtUeXbVY327XZFyaatV2TePhLOIg4fc0tVAq1+MVVhS7oFSunRcjZAriJCWYf8O2ZFnjoFUdsd65TmDhHmIWlaqqH/Hkl5gvnB9dFLDPHGJaU95iUyDvFpkgJV3ToFmlkqAg3uGiHd9nYzKeqK/eaR9iGifhaKtqliJhmFyb/9/aqSFcXqwYVWTp8KDt3stelZoY5lFj3qaa0eam2eUoIB1goiiZX6jVaFfsLN+on5jk5VgT52nlWWtvHRpmlV4kkunnIZaZZ+leGWFhLOEcH9ZVKB+akKNrnu1tF4/gICLg6yDSIWSmnN2qIBsb2WKfLp2oaN1i7pMWK6EdAGAkWhpmGtYOb2+hnCJkJFfhE9hUFtqf4VpfoFxbV18c256i218X3hwooVFjXZ3ak6GiHiajdFHk7J2eoJvfHJcW3jKZ4yPjVKJlZJ2k75827SUdpdluHwgdlGiP67OZXlVull4cHFpT2xKSbmO+XCGwzx0W4K0T3pigytUzMiEVLfOZWGxQU2EsZN/RlyTnmubqGJYoU/Ap36yq0m9sHqsiG6SbGWFfXZxcryxSWC/nKXeZoPNpYGSYLILjr26MKFyPJtO/6B/ckF6v6JNb1GdjrP/dIKAdHRXwGhMrVN5MoSLc5KZOoicRIeqdU6IgoaN4WCednSjildxnlN9enEmWLV4lHefdmSXnop1UqKmazaSeGx7oK9PdVK0fMSLLZFHby1HhkmLZHF7aok/iYlb2Xc+a27XW1BZn4SQ87lMyF1akk/FflGOaHhyt8Chop6Kgl6iOIVkXDiLGIfHYUVOQV5Lvn6idKtTbG+ulqUXkYpIWG/5mYFdf4Jwe/+ujFI53Z172Y1MxI84jpc/rcp3OmN5KnQZk3CMqtiUg5d9UZNcJnheOWDVXX+eQVKlsP6eWYJcxJh0U5TKOZPjcT9zQniUd95+MmcPTDh1qBWcUa1hfVaAYo7XbEOtrTeZp8SHRBKCLjjRip/iTbMbl+ZbRbWSzVU0la98TKTEZLOUqlebPKBgZmmNkCY3n5FWpT9ijraBTnyLvl2i1HRiTlpKPcA8g6WycJ4BGGqsjHmWr3WiWJ41s60UKmQsMueEh6F+h7eJW3oCkIzlipWdk3e0ZaFmF1KBsJClydd+smHIHntBrXRyilanTqF6vYidjYh8dXyzYqCkUHyC8ECzkSWPtNB/T/+AVleteK+HaXHpuVFoc15QSllwZZa6eOTkqEh7pKZOZ07hdEduZjpmioFekz/Fq4pZKYuKfDiWtpyY0qClqGSfkuuzh2ZDSohojzv/L4qPg2duuZpkPd5S1w+pi79MP1t5tMmqX2BeXl+AbX5OZUiZrERFZml4gVdbeqKhG6ipWpp1clSDdVqVU1VRw3nngZrDaa9fjJaZO09uupeKgIXvXj2BVUZ7btxKE4d8kq5tSHhaZ26t3o2HbI/hfWR+o7ptdIKcmX9cobZ8qTH2UWkgilWaiKiBpXy3iwt6YJfAz6A2qQvG9p92wlayfsBYn2t8m05+cICIWoF5iTXS2Z/JrmeH/5NcW4Sbg0OIPplKwrjPv3KfbUSaldhKao+iYlNZto/biZ4LEl/aiHkgapmmf5NxXrwzgb/GvXpPz5tGlFK5Olq2cJGEW4t/oouChVhMc5yWUmR+Xll+Za56qKSGX4qHqS9tXT6N2HedAYVdjWlaNVZ7Ul+Zapp5jYsqj7XJUJGPZmKeRn+NT1BnrKpaq0eEP4bIWXkJXHJPfm93uniuVy5MeZhvOHN8qN5VdlperhldhU6DefpfXqY92FmTvG+ln2ZShZVkn7FVe1SdG8txJkwfaG2zyUBlosu5rl6yOYKll7iArGoYgm5curmmq25MnqivpaLKS6qdlmp5hVON3m14matken6/AXy+dYd/lmmPqpTRP6Gia9m2LWpUfIrDrXPOri2ZahiiiOBVs1bXgJaHVmihgkjbxaZsw314y2xjoHmAfa1xu2qMsU1WYLlcq022XHevom7LfdOOdGCEmaL/dpSrXItwjJOtY5I9mHCtW7qLwV9uIUJ0XHKFZG4OhpU9iEikhWqOsJ5bkTV6d0m901WRh3qnkIpjaWGf1y43l5aNaDuJjL47kqqupn0idMau0GOVgkFFobZixHi6rVVO5FGGSxqZkbTXRW7igTyPmIGp22fFOXuPoDGEhmeLPXCuv6NoV5GYiU7BUXFOalKl3GN7ewGIet2NVKKOUl3Bl3JQMY3aeKtTdxCTo8K6SMKiXVaoo5kvbG9LezyVdMX3q4VbYsRrz3hwy5ZRcWE0g3HRysJyXFGSfjOioappQYtKianEkuVsqFVmFJA7goVEzyGv/G1Ve25efMO4b6xTZ4xPjMKDU4rAS4l8otGEeXOxXp6HpU9703VdyIEToc1SX5U8sv+nKI+5SZvWgDlPd34irctUbpeEcng3RKsvU3+0nl5ZnbPnUYGg3MmGIlKhlpO/ll7MJ7PQWPzwYcgIq3KHglqDirJsnIVnbo+8op1rXbiOrIxYDlQ34bHAiJNLu1xwxdUcxFdss71ZvrKBkZ6OrmCVhFCDuoqEuVdodnpUT09fvnGxQ2lJaWXFgmt/hxl7eEu+XXHeqlxvfXWmS3CzeKVcUl5FHmNwg198X3IPa6eGh2hikm5HtO0BpUmFVpORxnycJr3HemSJaUbva41Ud6vpUcNziyW8jXdpkWusn4/wQFSme2G1yZhyYYmS0WGudp2cc3WQe52YSKD0jlC/g2/GwZ6rfFdEQ806eUfWb2LBU4LfgG56kky1bHmwrBBQjnpkadFYZX613Z9h522kyuydn4jUsS//j4bXCJV/ZFWiy3lXRYeqqZ1Kvo9gaoVAZaCBnbWdy6luUmxaem2Pp1igkYhYpWiIvVxpV4OdiH92mGBVR2mOWKRePkyYn29qc4dMbVqKqo5ndX+/fTKnHHaDVXeVWqKPSIOHfst645lPQ2tPrnyxlV57AZmoEYZiaIJqWbeHcoBngX+Gf4Saddt4j53UkmMmi2aFr2LSXbfMt1hkn3b/fLleFb6wrn+m53HRnJZ0fYWZbm6GW35hj06RZKymSkHWnXaGfFBbbJeseIx+j3ZUl3tsd4KS87E8iXtjhlGgZ5R0bi6Mj6WVL5eWeFVieMacqKKKfKRUxH2BqauAtJyHloq4SYKSkN2ZhqG2taaMghfNaImNjrVvkJWidGN2maGNkVDN2JCgw6v7QrS6OqR9isuYXmvqXYWjl7QCAaB0Ztp4jFPKfn2beY+wk3Cep2theXhKiEKl62iWXUR2fHammKlbq0WQiaQ1c42VkWllmrhtcX5pfzTd3X5eTU+Hw4vl9rqZH3tTxJpYy5KsmNd/gEzDt2yCp0Fgl56pkz9ceKOeoTR8ft1IgXquP31/S8CuU1aSbAvDU6GdkJGzwlh0Wf0z1UdSE4OIipWIf27BW4t6mWlaTP+piJxtnj2Go55qfeJrgWOaFbZifW6RbITUe5qpiDrbR1mMwaRSpnZrQb3RVgmHkHZyyoJH7Z11ZXo/WX0wiX+TSJxzaYvCTcNy3m9BWCqnkpmf/4CMfU0qY5iIpG5tlr0tb2dLiUO5oFKqh4S70F9JhiODYFx4ZZcQdj9UYFJWjE16o5CUfIBMeZFvqVFwuWlfSznZq3tsZK+ZoUY0aOQ8g9dYqLaC17pf5crBdlCLh3Zd0GuaO31nnH12c5aJzIx5i4pRMZujhpSFb21pf0dcsmroRlu5fzrPjlvMDoiaklJwwWF2g+ibYqFxipawd8mNWHRmzgFAXXBlPrBSqWuzfHR0c0WLhW19TU7KdalWabA5b4R/rmJloHSeX5lybGZfs4eiUlRoaJZiTIRjJGfZhn+hoZOJ0dMwX4Q4dTXCtYqQpKI6m6CtqP+ollGmnamwuawmfM15ONvlbZlQb++ZWpxmlksV40a+l1duULYxbtCYVJKrgr2fIg2Ej0WNk7NqodS6b3d410hhb4eqfw/vmHtb3GaDhMyV4PBMmc+bdWp5a3a8HnuftbeJq3Ipj4eFqIqRbLV8c4G2snpyg1aJhYycYoh7j3WCU5Chhop/i4rLYpqMarSPjomjeKBPjH28boWdhpkBiHNymKiEnFeHgKBeXmtmh56ei5JkpaOoipSlaV6UeaKud6SygoObqFBwnGtOlHhtlmODW4WZnIurm7illFaHlm6WSItbeqnYeNKKkWvyo416TFmxWl/cbJKinHGHN6Sfd6anjVKGJKNcsJr/PHTe1U/AsRuxPWOQdWerN4ZYd76PntleTi+ranibCdl3mnI5kVNmYwxHVryJRmV6z8SrZV9clou4Uep2upIKKfFS7RCarH90rFeDjcF6s7ZFvmuPi1+feMe0RMLEeqZjmpSuhpccKG63VJ6p1WSBrZOXa0p7XH63WrKDtKrwe8JbT5uEdGSKSPE8mqmOiZheaXDO221zcKsmdJFdl3NVfcaMaYJcKkaEp5C9foNhg45KLVdskWZUInROmWCaSFSncpe6Q3PNeLxAd4GLlmylWGiRe6q2RdGtk3kBunCTls+PpSqneI89bqlRVKllfaOgi5tjqmqGpKeytqCbtXx+/z6xRWhUionRcqQdgnejr4Z/A5G3eH53fCV3tHisQ3FbfnaIw1p5mm3tQHC5fJOJh05OdnOFgpFmNDlhWe6sQZVkh2R2ndPOUpJsZbeBb7eDX81XOb9wgHZWZ1tBkpKHgcM2V4JLjTxneHpnnlRIHGKBg8etbIk8fvATnKOYsI+Ce0SEfb1pW36ulJM8Wl+JqpnDc2SUk6uJtP90OXBTin/Vf4KHUE+0bG1Igay0o7J1f5aGgqe1rUpp1I22cXN5T6rYSlKksKZtehZmUIeranp4NpM2Zoa9uGNqzY7Qakx0aPcl1rBESIlMpJdrkSpqeoOvvZPKPXqfl31HmKurP9eciZlRiM5rinKOI9BNQoqPhIpWhWN2lYCsn5nklnZCg6r/Kp5PXotSvWFYeTaNUoKFTjNTWK5lWImgKYGym4eieLVtiEvAt3qPq7LIhG9+sUz+U2e0hKF0nW5pOnhou3VObWKdUm89vIQBP7pUdaF7SVpHfcFem3yRMIdtUqWfrkZ4tY2Kx7alo4cmfmw/d3FBF3fznpebikeDqIeCiYyGW6CgUoGjXmKxREUvsGhws1fbdpqgPH2kqWKJgVeGWK2PKalYZayymVqFhacncqPWqYWchaCPzq1uIClrxrZMU2lcgKZzd2tClIajzG1ofoE7W7A9dql6saGIUnZVdnOY0UiDr0+AUnv/Q9mRiG2ijId1a3ptoWqmWH9iPnRwhoOZWYMjNl97d5deUYeFWymv6YeXZ45MKaeBiUNcXpxjin9wjoV2al2QpzgyXl51dI9is4Vdnjq3Z5BSaK5jcpOFiIqdtFqCaHxincH/vj3fPYhmeF9hmq5GIMadjIyZF92aG89nUcF/qw9SUq6rQ7hbf4tXxa58g6Qlrqh8cWk4uK3PmQ9abnGGpKOXRXtchL+VaZyZTn6Wba1BnWiPaGuMcYW9awrOh4tTsmC2Y5eZ75mFYE6ZmqqXo6Nkp7KNlk6kVEZ6noOeboGldGthk2pOdX+YAWfAaNjDPV5+XIpybsWfUWiJiSJrcV2JV6WK1mxlhlWeuJWT7kCqm1V1eGChwpVxfXJrSsRkSEOifyV2dHB9R7R6jGVmd0FjSYVyf8uVqYR7frtMZ8NfKcNhrWV8xZp0a61VkXk1YH5hlrg4ZXuVhqpmgUlUZ6J5tPGlhZ52hoKWe9P/mVpXXYOJmIK5pmSCiGdPhap3g0+WuIdzbXlDOrOAuKodhnOoiXx8Y6xgoK5PiSdvPJ+winuMZZeOXHtlokN0j2qih2eZfL9UbY1DvndbiJyfVEhmjmmbqKeWZUO7hE/ec6POU4dOW56lq4GwTQFcZ3pXqJCrEn6TekF1juqIazyDQVJtfG8/YVCJNm9PVmuAyEfBMWhormOjgr7NbpJtiNVzSWyVWm5tUlRwl4mV4HaldKuGjXucaUZEhYeElqezmVWHsIh+Vp9DV2C+YnNNJX6PoqFrSXOAeUoWamuEhqSmmGtve9nNloYx33WomwFlYZZ2oIiVfJZdf4NjmIeEn6lQm31byZ+Sr3N7hICLipiJs6GURD5yR4dGYjmMhVuomEWHrIWEkliIoXdHXlhFTU6udnSItmCVoXxXjjnFWIe4V1GEP3w9iKyYf5qVjoHIi5Z/Uo9XzYeYpHdTiYSOp8CghpJi6DKbYFp5WshNajF/u9tPdXZvjGqRQn+dkWe5h26qcYSs0X1ml2C5kIPcgXChUXyTwXezZltrWapKec1brpqXVZZsV5xppos4qS1kmVVrc4aYE52xwGM6lHxteA9oZ0k7ZltGl4V0UqVpj0ihF4pDa6Ro1plwsnuuRmzTqWB3AaOqo4use62Nhj2dV2A8jc7DhHlHRaV7eJV/LI6kSKlpgG6/LIFAQFwGZm+RrFV/UUF+d4NuP4CzjI5Phf99j5ynwYxNu+SlfpORSn92iiNrc6erNmZUQ5pLZYeMOGdrcLHWLE50mHiukL+Bxlz+hploz4SVg3ifYZJba1do2o2AwoRYjJdf0XnGMGoBkItxqJ0ujbS1gHDGcq+bwFd4ymRGl62BnXck1KKQy1Jr5Gcopm+SiclRcWvadKuaYxlD/Vt3mY6cUVO1hi9bgjOyWTmZcpU3qnQtdlxL3INlkXV4JXV+MXP1isd7K8OEuz50SteEh/ZmXJyJnWyh22K4yWB2mbFYeR79LKS8aWOMQMxyXJxpRfK0Usqz3GScxVivpEtltXSiX4DdV4R0mYCtl1/PmVOmWlsFa5IjTvb3J3bSa4nOQbWFrqvNfC2kVZiRSJqIQKhcrraWIURq2XqXH8ODoZIoP+U1uoh+kdiPVnUBm7TUhnJibRBgxsHPh6zDPIaOlZFyToJGk5k/W5uGk4LM5KGUg2R6cDCfeNmObpyKpHGTgf9cXbKqbH11OLN+V4+WJneEYmlQjXNVfbZFfcitdkh3qGW5qYGTeZNGgNCdcYd1m9mBeVZes1VrfJaEmK6jQ1Rqh42vcEhre49/e2+eY5d7hpJsa5JTWonliJxqXmKHb5ZynpG5oXMkfVpzm5mjkpeqmE+FWb6XfY1XonWHupzLdqiGWMZqnYiRglmIbchlfXhdfmWxl2NtZlp6bHqJiJmzt5CBV7lJUn+Zec5TeGuGtK9/lKyHfImmi1mYoJdEX36UX4dIUn6e1IxtiqCGwGyWgP9BT2aFu216lGO9hr6gW3ygipeLa1i3fHRdTWQ5aSCPhMo+oKzx/4ZnZoXc6N1fj4fP0z2HjmRoC512oxqXoVl+eMRXcrieN1/dq1t6aq+LbGNdiU1+jpmgi3CyhXZwVzVkXUlNcFiqrhI/eHY2TLZnX0hySGysqE6LcaaxSbp4nVZ1s1jajJGQWER7U3BRqedgtsxWardCkKCCzlWfZEKMrLF0WZh8IaBFoYWVW+9wmoqTW5xqZI9xR5W1YmPrc2GQ3Hdjmn9rVONojVtzV5qhZoNnAQVqxSRIaIZxh5qvi5VqiThnc0mTQGSRalCNd1B0g090j65gTpddkmpplaGqO+Odd7SFcT9ilnNpmFOpo76mfbpPe36/h2mmOU98YlV9WI4BhZfKXMFcVnBekqJ2gHWMf6FreLGhUn6wcYmTU11+L5VxUJiLYExcj4B4oo6NjaxhlIGrbodVXTmHiEprZ2mKdIOTcXg6XDJQgKSgh2w9am5nnJO9kIuJiKqIoWyHpnOKkgOJooF+tF/mi0uUaHxXhRAYU+t1tq1oqnFHKWlYY226a3/IV3U0qhfOtrehiVCbXHStqQN+k5ZTgZ1bmtLUpWqlNIjlSAGRbIeMoSSupjZwb1qJf26WnZmET4xgX3gzJoPCPz5tZUwEZreSs643f5ycu5iXaYLAebxUjGs/mGW4npVoE5JXjWqJWsSAtIRoAWZcZGyPwHqnhIN6dHZ+ZaJRop21eqq/cWN+ia+lhpFvTsqFF46MW4FxM0lzwKaOf6mIq+Fxnm1AcVPhV2lnM2pPtodffUFjg3+alKB0Xn1NiLGHY2VDWi9loXNpfpmrrZFEaFy1jaOmwDJhUIHGcZZ21Klef3+FSoZdtmKPnY9cf61/3ppluZNY/3Kta4uZ1KJJa2GYq31izkVsoqV9k4xYXkmCfaB2q1pbgkSWQm+TaW5fiV9Xb0iDnbV9X4eNhiqTD1eVYURzkrhqmZxbbKl3QCKAM4CEU5iFyaKibMeHepx4YpBhaJmnQlxdZKIO4743a2ConWWSoYutY29mUYOjb2BZrmlkom1VlJR/haryh4ZMqJtmqrOiWY2yjF63q4p/RjidclF0kYdZboBee7VPeHqkb0R1ZX9wWl2jYUBNeJ2LgKOTU3xlh0JajpR2ZXJwppWkiZ9rfGB+l5U0ooFLa4MBgF1ipqCftHjcnFS2jl6Ca4KJ62nTSY3CzYhQPXKMq72LX2VeSshIboetJIVLfZ+hgnGdM6+l5Zqedci3e/+ea5mCYZFuS3liqXg6k8ZjbqnCoEsWzpi1OrOUkG6jmHpAD9sjmtc/d4pQdU0whr9JqWt0n0N6gGvFP3eggKh2UYyWjnXRhm9TUJGTmpt3Wq5T2T2EWsF2jWZeaoxspZRCiGNQaI9lc0CEgWKVop9VyKp1iGKzeFeyVGl2kHdlc3t6r11rdpBe4IO1jXx9jbChZZczZGx5cacyeWxcxExhkVfAeqihjoGQhC5JhJ2ngJSUsHSAa4SArKxSbIGRk6WSh9H/h32jxaV/fKOhhYHDYI5Op28XeQW4VKVteCt+ZFZymMhUvUDAa5Gseo//RoGJYHTUb3DijuhZyYeHvm2LSC6YjSlojlbTa72uPn1myouuf39yg5qCYpRgd1uRXJ8wgVg8P3fipTY0jFpfnp7ERa6XYoWGXqUrmFV3tp6Tfl1TbI+3sKWNsdyOtnanX5GscnCnr727gp2WgZk/UlqOZX2mjByqhKFvb2/UmpjogkNDfGmZwZ9qVH1tSYaimcN7Zca0RHAxoT+1q3tdh9JrfcWaYm6TpnprZopoBHuXimKWj31Ru5NJcZxye0oFk+BqWXDEfmOIYJabaZqVcq+VaLFrcbD/r2e/cLm+f7OWoz1Bd46jfW9oinx1rnAxOo+NX9j/kahzw5iYno+Jz3pFll9wVoyEpFymuLZUg1A6gKVjy16jsZJVkjydT3ajaaVPwlqhklI4jLlCYeJJcXO9eWV1vGSSfHyVaZxih0RrUll2X3mBQnrQd7U/dm1/Z1+OdJtUiM61gJBLo3Zy5FxuxiR80pxb2KvxlLZfUxvAVW2f7JN+nYGBOymfnWvImSyNZaDSuCuhh5FpfpaNk4djYxC/UEp/u2NbOLJzdsyXXVugW1Nwm8ZfmaaHnEF7OZQgu4F30pjGrmU7fjOkV0rFeo+uhFx7Voqiu2x6anukdIZnhX+R/0dozJldZTbHeLSfLLB0Y7B0jMWJdIiBap6khYqrnn6XeYNYUYK7sMiXjJ96j5QVeaOne4uBe6J3X4BsfYWFhIeWdl5yqY1SnJM+jKiHP2JbiqmUZXx6THSNuWmDfpNvqoCOc5Z0qJIYgp5bh4ePa1R1mJOMUGimk82Sf4mOhIS7n5r/P4iBcZygfXuJkWGPVLJvkJl2oCuReX2UZnTVUMRdY0Ghjbd1xnJkhX57y9Bxz4xGhm5Bk5RNjnRNoqABlX9xLl7aWF+caGSFnJpxlXaDj7CXT4c3YUmhb0eYZTR4sKJ6i5GFVpFp2FN8dZ97cnzCi5SHK4bJcilvgKJSZ5iiW8GBwK512lJ8c3hmhn0qpYm8qmVpQlN5ZWx0wHhyr5GDgXCFbVKbr5qkuouBq3D/2X2tb3mCm8uiWGHTm5JphjtFbrNzTnZxlkrKyINyObFxqTaXT1RvVaR0cjd+HWePo196Y4uacm9Oi72Jd7cnbLR1jU5eYqeVmG5/dGhsq4ebcHp+cGWPdICgaYNDUmdZRv1iiGlKXGOnV360m3q4tdJgiIOLj9lxwXV9l8GgbMTMt5KjZolkdJRVYzCZTq15MpyHu5KKx6Yxbv+SQFaSjW+D1oGCPXSAs5hDfT9is9WPi528czybr41smbN1sUlqVY0RhDD7j5FER7WFTnDWvjGQK+qzaK1oeYkousaPiW2uSXN9jlidmW5vc6Keo1VAwn6AT0ugATSyUjp8oz1RnXmOD6+/oq45bKCGdIDItIAte7VwhXGbPl6nb2S42EaVprGAotd0ml9mCXnaY11WIZOLo66bfOVFc6orJX1toHeTrdmFZYlea6xtVVlod3egnUu5v05XU5x3ma+Zj5V4nFinP4C3a0KmaI1qgpQmc21pT4tmblybnFR+Xo+woZj/cUPWeUeonz15K2aUjydyuEyUdb50cH8uZqLGpDl7g46GlYR4ihKsMoBbqlrCoqWjpnGymopIUkdtaJNzy4h7ca6rjy6RYoexbpMmlXi6umVKai+SiXatgLGROHl4klJuLI9spq1nb1u8YnKroHFUPTaDjWJokn+hZGImW1Z+l5E0JrotXI5xgXNinImjVndRv4tUsKOvaMS2UoH/bAKqgpBseYUxnoNAZNx8PUmSbIZ8hreIQj6Wu6NucYG8pkuTlpZ/26OWsmdmXmXNfYFawIJiYZaqc5WbXUttt3F/pLyExop9mFVempheuZJSSZN7ioRTVJKKfDhGrbLOh3OHfXpk2FWCvH+VjWuJp5kvmoqQZ525RYiVzCmKp3t4nhNSS/+AcpqUWaKKUVVm0Y1vk6J8c3Emr1gIvFCLisU5Vl+ZfNCAf52UupVwi6Ntg3BzRYZeOUgp0n2aeB53ocGipk3vn5B5dUu+rW9Mp35RrIG6eo6Zk6CzjZGpV0bVSWPMvPFlj7OPwU1oeUytTXDdjmKjscvNkYGKi07QxZnIEaaIdLRIxmJ2R87jcXGpT62btnZ7hVSQmWq8hZI2LEwBgGtPgVCUo4WqhcxRtlJdoqyGVWurqYOJkaC+bnPQhYhvSLtxxNVjPl+YdIF7qmymc6ZIZ4+fgtuKa9RdeqxwhH6GaqlYYJ6UbEtno6OFbP91S4lmtXpkoKSGjpa9r6AfrmexYVSPeY1imXprnJNjUcdtc44+mmGbeU5MlZZ+a3S4jCWhcJa5h71mpYOfC62kkI6KaJO/eOzNvJRieacaPXdH5qu70k+tcWU6dapna4mKsD15a5Ch/6yhUldEtYuVyLZypbNYoL6EZFeRm5kovGpXvHnmYH+Bg3xZ7AicdHNHe71Eq2gpI1+ZUTWSkFZZnJR6e3M/aGhgeFBiZLlQe6G+pZ9gY6uYdqGNcHSLXHWUNF5NbE5ru4CcjW2tbqGDtYSGgmCOnmNwY2x9m3F5h26gY1R7f5mMcmy+hpOBrXeCq8NveHeWpf9yXnRYgTSwULp+eaiAT2e9amW5cG9IYLO0ko9DYktiR2+mmIJfPLCLknqUVKJOXoibMWp/qGJ8abJ5alSKiJKZapCJnGWGsYJge4iGdJOzlHaYgJO1fnm2lJtvcZJ+Y5V5gMNezZJtrrFpg5KtqGZfTa6Gbq2MibmFiLGsWqd8iXhwRI1lbVaWhZx0u7dGoKdsoOmYgGdVcoixj36AfnN3qKOHh55tnv9yhndUeU5PkKqJkX6njWBow2yOXHhgfLuohXmgjVChmXzphUtveI6Pi4Vlvml2a3Qs0nqCZ1ttU16AWYhcT4Rre556MYpsnGUtfmOVq7Gfi4yNz6lDc6JjSBtJpW9pUJxdUmyzfoyhn1mxn3x7q0yfs6FbPJhVV4uiNH5Pj1ZympV84YN5T385qpVSV2BpfYi8lp5kdXmfbHNnddKWyqOTdKxMmYqU/5B5jnZZepmSf21mFKKwYAava2h11+6jq/uGcGJ7m6ya1HCWfW6mh8Pfojegm2LaakNyYWC+gVTGXDyCucVmf6msPP+OelFnI32r0WVYg12GtKR9s2DcaYe/Z31phFqAjXWJaKieYaU5pM5pymlc1q3jYWR1ZmBuq2WjX2Klj5jPcJd/XkRhRpXhJ+pqjY12JX9hfoqF/2uJta1TP7KSopeKiG+6h3+OauF2fTxybMuTlMhzgmx1a5o2cX57tJVto5GPZbCqoXl6eMCFaohzVXhneUJRp7dsvZWBkn5fhnFap3ZnYJCEa0qCu7apm5S+dIFSkpSpXpWWrSrHd4jSbMFwgZ1LarC+ccRyqU5iPS4siA4Ck5pvioWOgXyufIOXuX9Qu2NsXyWiuUWuk3R50Y0Im3U+rwFnwZ+LUmiePt+4womHiL2liEZpqkdeE0o1QyqJjHo5xXmGrYxpPHqcZh52ojhnl8RnfJeG2LJUL3iQoWJwp5qYX7OwarVhlqEKuc608U2UrHNCiIeiiYaHqmhVaKJQdI6ZY7y+qaZFmv9Nuo12ONpYoWC1XcCNpnStI22UgpFfh4eOX3IcqpQVx5B9H26pcXeCkrxzTllqUHZ2k5BuRltjg3yvv24tsI+xdWdovHejpYpZmJaWYqlgym7ThD80ZWjSe3N/XWmFmj/aYYlaXndVS46iQ37FqP9daX+of6A7YXOk0lFnrVqIEodjcptthYyWmIF/L1xOh9R7ZXd8Znixi+tSdmREoYuQjst5K6GxO5lIZ3qlbX5ebn5yb5lImH8zToCQrZB9coCDo2xZf0Bom36DmliAWWWra1l8ZDGabCd9i3ElYr+dZ2uPw3mfqG51a7t/yLalcLUkaU58xZCneJtrR5NXanaXpaF1wFeqjZ1Hz3o9cpwwZo5bc3cBrJdVvkGQeWGrbEbCi29jokBXdbONkLemdTt4aYqskKZ3pHeJbXZpjHluGUx5vXBdgllwOoJlcceNiX+xlHh6O5R5daZmlZI0fn2IwnZ2o3+Nhn5FWIpqvot4nKN0kpiIUXbabXA6jleTYGSPX6YsXENceYxQnGSbmHZsXUKOq3pXXZMoaYiEpByirHhnkHJVgYVa/5dXMJW1vWadaVd+ZXdfdy1DbnO8pH+eqXpmh0p+g4uwoWSiX22WXRJfrGJzipCOUFliZ5gheZNuRHqDqnV/gl5LVt2RcoFUhK1quX+MlHR8Wmh1s3WOXPOUgYm9XmuBd+Jq37tWlYF8p0uEF5+AcYuvg5lDsIaMhHl/j+GKYLpsrv+5Xb5bS4RxYrpZjXVKd2eILE9rcFiWj3dVgYaUhlPItMqSPpRxSGtHmER0hVCVpZS2Xnt6b4upe58TpoSCk4pOrV5nlX5ijGtYoHN9cGmCf1N2spCMo09FujeEY59B/42JenZiaGlImZeAhWWPn6CjmlKiWErJWGKbuJJqYVGUhnBudxM7cVqQcbpZkmSrSbRthk0xl4+hfG97jJRRZn2PYX5mXr+8mT1cd49sjbh/ntpAdoqUz0Z5oJJkb2ebJsIpqIBCpdqYgIWoWoN/SWNHToSzkHt/tbOWvGhKXbCGpXOWjmg984WTT1lcNpRxg6yQlwFyziugxGciTlpupXVoTYzdgaiRcCqBVmlly551SMmxvpiFfJCykZGNWTOefVezX2+HZ0dOi11rqpt9uGp2KXeBhN5MQCWJucZSdpdRuIOCZb6L/4GNctWYkYWXZCtjVYStb22OY6p2ZHVPqGqeqnJUumepa2lVYVoxS5B6ZlmGR2Fik0iUamBxdumGioWHM2ZwgoaXfTNzi4BvX5yJmHM7iWbJb1u6gTBDao2SYYRmaFZRmICLYVaFOH2vV65CcaNwi1iBaZKZmYNxkYVSpJa9wnJBW5J6i5quMG+kjC2ve0OOk2l2v3d3l2eBio6QjNVbQINomD8BalOGeYGSlMC+orGPQGJ4tbKeh1x+rKRiTlpnd3udh8Jtq2uXiHFdmniVRV0pgEiQcsh6iFyQVrmmgnmFpGM/vX1hkYSUess9dmiAXXueQp96UKB1iYmmdHuEjGCxiVKDUJWJbXtSZIaEd6OcqXOdgKyVeZ6BQ4Z3iDJhj4OFoE2Pf0NqR3ponJRIjn9lP2mhvHmjWltvj1yOZ3Ffa4J9oaF9pHGEimVglkaUg3K2l6mh/4tcdZhrdn9xX5iVqrR4XpN5umOnvXCio4xcK5d0XTKA5GhnhsMjdDdzaZ1PXEDem1VvR6Yza2VpNuiYmDqit3xhoIVzNJNpa6mUc6FMq4u1S7NVQYZv7CSNuNxThn2idkhKbqLXnmV6XWxIwDNui5rasF2FcKxrIjh8LXwlfHmwighuwIJ9aL2UopEnbGBmjriI2Gh1SP+PZsiQr4OJcCZMk6vNRKGMZoVKtqaFW2Q5QGpPfnWh64yJg1dtj4Jk5HVxT3ptkTiSNXZryzzHXFOBWOakq0ABpM1pSOmLNmR+eHFzH19csqqoyV5jgoyfkVxtdG6+v06UcHpwoJhtkIOyZ1Z5jFqJrxV0g5xoXZGhZTONkRyfgrhcd3dVW78toXOEVX2Iu5XHel94f52OZ7mPhay1VZg1eJlRiX2+fpF/pG+vxn9/lJ1UVml8g6eOwVmyXlF7aZCChLbHASqTbFWHQ6V/k32mUI+DoI+US1pwQXaIPnU2iJpOYquia14wfQ9ldbKGo6NzrIKUccyPo219tYVkQjpVjGu8nJZdkpOJbDSdeO5PoaZgXltVm8SS74zNiqxtejJ+R7JDhYaxoL/bnKGQXm2dZMqdk64pLnazibaqeq5OijqhcHs3XqmgbX9DcDt9bOElejiFy1Wgh3GPfEFtbEBcUgFEvXpqXnFIElK6koOuZmyVcp6jbVHjsMCXq3bFdqpda6CWbIcZVHaQi2wcjmKEr6h1h6i5q5nYfM2nq6VNg62xpJKNtlGVaqVf2HWh2L5oxm/CtUwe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nDVjzGJz9IB6OVRaaXfUcZ2HcHKHt2KBaxSf6JdvnSeJFJueXoCLYIaeio/G0VGOqrComqVcUkuEosGqaYhZloGYWbu2jzFqT2Z9TZFnvKqebmqofqc+p3loj2p4fY2Xo4hlmJRIqSit3JCLcJpqfymLbaOfm3qlp5BRWY3Bk7iHKFGCuAhFr+s9o1r/nC+Purt+lpCo1lw6YEHEhl/BWlRTbJxHXKmUdm6FUpNYa8Vdb1ekh3pPT1jOKoiV8IlyfJvKW6m9cK1FQF6UWnmJmr1OpYZkcXBmm2tlP2Gss7ZJka12fLN8Pno4vcWVAWOGo5WfGpmXkcJ6i16xq5qpaEuPmIGjwluI0q08Z5atdTiLlH11lI2RZTGLH1ueeLulec2KoGuT7IuhlYi0e6PCV4erYUqalVZ9Rdl9mFdpeZdTdGZdR42Ww4WWcaNfTnBedlHfW6F5c5CHjc9fZak+d5WLjFxEhJJ8aGE8WlJyzIKgmmklSduY52RDhzaiapwRm+aEWH2Chv+Ym4RIlo14mkJvVYOTW4GKnZvHe1RwbiG0dIc+P2mImD5yYYbsimR1eWxiXIuKsHBfj0RzfSyBfpl6TE1+a3ldcHJQlMSP1Mtflj6lbUZ7dq46o53aRVJjlaplrYw+loLbrV3HULZMfy5lhlmn12yitIBfbAGIr5RdhYCsuHp3e6gqjXlvK5aHuN6rhMl+br5Zdqhar4x0kH+ZcXhYol6LUbzGoXOkHJQowFvAkjWKs9dlZa15aVtak26YX2asccJ0aNB1kqtMf4V6UmuRkGmBeqfNsMmYm2x0g1yuW5iLcpCAn1KKY6uu/2Z3tG6+i3CLlphToYNgrnd3pZKfnGSLnOKfnoWNqZFacHR8rZS7ZqnOuIxuRn4vUsSDhZZrQbSIRi+FOJlmfFJZeIJYpqxBcrPguk2qWaxiQTVmcxt+r2ySPNqFRoVGYHaqpNWVNFyBe122jJtnv02gii5anqOYU6Bzetm2hKbam2OKPnMvoI1MR71ChprVsmuSdWQnRYCJWsyJhnqilmBvwHCUgV07qoA7ZJ6WdIaaLpxdqFyzizXKc4OttGxTjWNHj1D/fnbJWI5/c2ASiZVFZWmkr3VxhJF0eK2zaZKbqE+IX3yOnmiZdHpYe62HuV3Dlq9gqJZfanCnPpB7m2hlfH5nkZSihaS9XHCqi26YPIRiWGar/0J4Xoh1oYB/hHOUWI+GlXKqhGarnnWOcXZVQ7k2r4tzbXZQsWiUpjuFhGZ/c3tcaFprtdhilyuAc5NwsXqFxotmXC+GOGJnznLLubCujGOvCco/V62Ad2xycqFxd4NevZdYXmx+cJyBbW+JaQGAj9mmb4lTh1ZMLYZpl7SKqph2syOcqWQrh8xRpXe3K1S1uWe+X4VXf35rZJ+ukFFxcF6CYJd7dmZ1xol9eHuMhGZ2gW5JO1eCg6RaKGBeTotLv7qYlHByeZBjb20/aYLCl6+OuIxp/4CGgZSDm53BMKyFnLODlJ5grVZ5mHuRWG2GvoFun6VqdlyisnO0cLacioV2fYZrPpacrJCYm3q4MchziEhye2JZjH+dxGuhbIGabWdyRGCDkzlNdWuYkYN4uTyMkWB1hVN7UUJ1jaaeu5WeZZBPG1S5TqdbrXOCPG+QvWC1tmEBQFKWZ2GHotI5fcJYhDxde2NPaFOScdF2ioxqbYZTjoSckE9ip6J8IF1gzV2+doSokTmnnK6EV1VWgqBnoUxmqnt2d444z7daVrOwaVabQLW1gGdAYcI+gz1nkZT8eYBjRtM4fSSksayLhp+CSn6sf8KIiXhTZX6csJ9MZqJYYgF3lnxscnS6e29ms02UeWemV3tLZXh6bM9KVdiJTdfUSrrLiWiQaUxmjlCGZ1t7a3VuipG9k4hjaYirUEiiR6Rgj3Ozht+pV4i3e7lQkYKgSbKCholTl2NvtYRhiFQ/gGOeKJ1KMW/JmEWIkIBaY4ZQmWurPg1anWSZq8arfu9Ltd+OP1FEXKKIZSPrh3eFTSW2moqsiZh5UK3Rjm+vo6ZqaTNiozaIjZu7UspCO3ZyvWNhz46BW8FAubKVUzg8m35oegauRalmaoFyaA1bT7E0b5Z3nilexWvLiXJPVU/rtlsvWGs1nW90AWCdT390pWt+hoK+smhequJdbYYuwahTSWGxXmuOZGuphLZVb1xDWbJalE+ChJ55eMNDuHRYhaGBT52EuXmMO4tWpkiPXJimk29/fYxzak9opKZ9o2SFh31ejnO9RLWdkZ3Pn1B7e3VMtol7uoB5SIFWpZllfSnFK2yIVP+ycTBcj4tUdo5DXD9zSk17go6pXJl4Z2efqZ3Hoa14YJOZrZh4ZqeOkrGQdJGodXS4ibeTXYuXV0vTTbpri0J7fnhVam+A0LtQjY2He3K1s4LK3G9T3AxchkB0q39HUteKamY+AaVoc3R4dXd5k5p1soWcP4FiboiQZ5bgllzCaDZeQUtwjVmegcpfdKy3p2qqNZJbVJGdNTxJWpZVNpSaVLV0Yauwhf5YSMpyrahfhHWPy8LIhZx5Y3+cpVhIiJiMhbFvyoJDU5ptaH+BT49is1FluFHmxq2BhaaB3MhNgqdyYomeX6qFfIs4zNOxh8BuVGyin1aDaYiNfk1IbqubNv95fGRjp5XpntN+hbCuNT230a84hgGxZE+BpB5ab2uWNnZktGBzc7uhl9gvoptlf1hrX3ZBPqCZmbudp5WsbsbAvHu5m37SbX5UrXx8YbRvmmChd9Gmf1+VVS2rNJ51apwIm3+Mx4SzsW1MMKSBi6d3cm22lLBrUFRtiTtVjIpTTVmIZkmHcn+Eom2KRIdje1KBiXmKWol6XFxhjpd4dZamj31kk5SBh1RfPmBiY3pznrhdhmaGk1S4fK9+fXyHjnFilWiqcmhyf4+PoouKZX+JbnNygXWZc2Snf5uigF16g6GCaJKPfqKPjY6Sh7Oee5mNn1Jwi4lwcKxP/2x8eoSvap90dZBzpJF+gcCfqZtFk61rCXAznkHCXd54sVd3eZNUkIeygl080bSNqIBGZJeE8n9xbY56KICFqdjJipasiGiqp7S0g11kq3zNxLZbVlSMzXWXoQF5lme01X64U6yiUWp9f2AxXWyDiFStajV0jV5ib1+OYZeTJ5UqboGQc3xngGbGhZxI6EaxhpujnqiTflNms5liLlpibZN7j3h5hVqaWYF+Wqd9o2lpQbyMbU6sin4hQGx9X428PY+vgV9idmzPn0ZXcpOZd2pqgbO4cWY7YZhqr3pimVJ+R2eEapZNknC+f1t0atBCqKOYdW12ZL2SY211f3J9ZoeTrK1xlQF2h3h3O0+9nMtekKdRdyadolKZkoxjh6l4k1tpOqiJx8uZinCWZJh8i5944FVkjVmLt3pzaNkimHJno1eTk5brZp2CYE+kebdpv4uns8eRwXTiaWqmj4RhhHUBmcagOqeVZquCmGooUoCZeGolnImHpa64KoRyZY5peUGDV0qBr32OlKc5hphIbYB4hY2GnXRhY+KDig57qVGXfZt3aZJtlLfAcJdvVsWHkmhRgnCsYm6Yc3VgYTSfaZCghYA7loUyfaeiS39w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Sm10nihWe2RmT2R3rYBOf0NXeEVrOHeM0IhwaVSMor6mZJNQY5m3SnIBZH5eTGebhJxFkdZyrYtKiWR0QVXYkHGsjFZlR8VKTaG1b3g7f7StikS8mZGRjWWxj5HLRx2qNot/T0d7YF49dTd4iICPjDeEV05ZamOXmOiQjo1okZmnf49+o5U+UoihUXOXL5CcU4V6koFhiMM9gYaWgJ+Xun2iwIiInLqUfYigio5v0naRu7xXtGdcrp5/j4tGkIpwOMYZOllyqUFyfHLdfmqLfI+XMH9fa6xUZlleroKje1ySmpildZlUjoJClGSzllKrgJNWfOOxvJs2bzJXlo+HSxOpnyQscdudT1kBWYCVqpJYRldk1XVqvmFWZlBseHRmYmVlpllwRZCkdG6bW3m0d13DUM+VjIGQg46VlH55pDxrU1yquICJmG+ro5BoX42UhVR2mG9nT254wVxdoaWKQ8hTYI2GhqOAcMNEnrOblIeIXnxwaZCexaWlj4mDjquDV11Yd118XYiQYQFnhauUWJGampmFRYqOR5mSa5awZAK4PoV7TW9ZIVxfknqpl/3exrFrurxSgTLP3JOwb59WmX5iWaeW/4CeDYufS86LXqyYSlLplHFNWHOWk3FZMoE6bFjFjFlcdlxxYVGYpZZhv1KiUDsMm5tSWId4q647c49pMYlmeUuvjHo47X68XVbEsquKLZpxl5Z1JK96dbZEfJOscHCsX0o6aqJEvlZjz3jJOl1AoczCgbOzjlu+mr2QAUfgu2laoDiLjmQzp6jVxrt3fE5MeYvij6VXdKdhcIV9d2eihVluWDyHZnusOElwWIOUcpqKeJaNbCvDQkSXb5FRe3tfaI1Nb37nrlaFcFyHq1JoyJvMjW2lOK2D3G+8g5O5R4qFa7SZiHfdg1uTYnOQjpM6Y3RBfcRzgWak3bKzYUiWjFhwrJls/3Byx4KpnWOYrlMiiUCCimy3d62vTbdrsJ+AtbZ7f1Gce5+lllSMmUKkX2aMnnCjb3FweVJUxIqBSXxgk46fZJV2cqt4OI98Wn9MjoX2UsFCb35wqb2wk3RJx7OfPf+I2XAxP8STi4dOeZjSbgFvd4J83JDNXHcjbyZyYtrRlz6CeFVWfCOdQpfiP5anwghQYu184pN/oJuRbbNjtpBRrkZkuGx1Xo01g5E7rWafLmnIorVxWM1nma92WwclN4Rox6mMP0KkekFLSGjeXmKIKaRqdZaenQHlZnWrgzo7JImqfp3Jbj9Hroyhs2NTfYFTFDCcdoZGbFdCpoythrdUomRNWnaSY0qIieCbi5NxluYOlF5SrzAOeIcuwEoakYDJw+WM2ISeoJ6hQ3pvkWadu99EjHmfa3+BwTt2eX4BrVnceauNgDaSedjOsnxfjTl6RKopaJypYWWbV3yM80Y9EVOZxrNogWZivZ6CgVG5xuXXAVGbfUt5bZJVa38R1YGEXMOTwcY3ZXFAtWIIe5GpgGSAkIFzpEOvrSuejaYygpVonYNpskV0rG1ijKSESJCDoYvqT61Umbc97XeJYoGFbl9msUJmGH9OomEzpn8pdVeIZ8R5lUc9snO4TXo4U2+9ipnDNJWApogkkJCdmSFUpml3z4x+Pm2FR7yWqlhAbcOKpPl2cHxYqYFbq5Zsbt2BuIy4grbMIaN5cZh1WIJuXkxnWG5wdGyTNxkzeoduZXJhlolFiUWIAWkeXm9JW1adJbxvjo47wjqcw1zoftKyZaGehWS7qge6bX2NmKlTskqTiEqw/99AmRbIwT1dxkml15nYX4ZojlGAkVxFbaqaeZCFaU0zkXZKfanQfmejWaFpx5BvmmhlYOilb6GPQ4KtWXGZfotXcqSnWG2NB46Sa0vDZ2qAXItKIiheXJh9RU11u9qroYSFloFxnbmjfn+SUHo0bJAmpWS3ub64QEO4oFdiYVWejYtgymqnfJNnUHVunduTbv+TnUqTkH90hYs/fndwVWu1j2GZeUnLkVqMvJp3gX9vfUWDq1qPY5RYfGpim3eqcHd/g1jSh1x+QCZBbdJ0w4Z1gXjIj2+ifHSJSq5/bFpfe2iKm4x6uoNZiIGeQzNkhH56XFtkWb5zp2Bzc3r7riF2LWRmzX7WibNPmcqTerW7q22CZ7B6V2ivz39hsI2IbktrS6Pa52ajZlu9kUgBnUdioltbeVF2pnt51naodaaHHK5lJHFWkCNfcpp7c16bjJeNa5+WfHg4q3F+s4mXrGHObHt9kSH/WI2OOouTO3M+2i15SF6SQk+GUjhQzK5rTZhgrzdbb61Xf3TPPXt1JXFzIciLjlscQoBHaUa4mFB+YuTAfcLygGiA7qaGgcbu9S4/lBmqxsBHUKstiTV+QqORTuh58o2WJnxsf1iSUky4Wn6lH4bedRXae3KdjcWRsn+TcNd1aa3n28KpfMyJkSOXaoBslWmHomGHfXBmh4OZxteOgXyTrU7LkY+/qnWgi6aiPVppkVpIbG+Cem53ZYyezVNjiXI1cXLEgqW/gI5MkHBVWod+cIZ2gorRfYGBi46+gUxikKlqZHhjAXF+8WG9oIJ3caF9q1qGdzB3VEOhtMKkeKUkZ5ZqhUlRd8BigmdScokBZW1kVHZHOXVNtKnWw6GeY86Uto4yRW1/e3SXr4+jm1dgiX+iboyIrYZdaqKxdbTKjZ5j3ZqHamR0dD1nhZV4RF6Dsn+2wklZXISwWaKHhJFytm4XW1ZfZV6Sepleb42hV61oXKhtpE2mpk2bVmfAMaVohKGdkYJvWoJ2gTOYl3llsp+AaqV+oH+mj6V4SlxQkV8seV2QR291W51jk2RaPrmUlpegh2OCnpKssrp+yqDPe4N7eo6GXoyJToOYi7p3iVpxc1mdaHGAf1B3mH2ldoV0X5Z4jZrQm3VTcaCbAXSPWuualWx5g5qXiH9vkp6hi56KXm5KkJ6DQmKrka1mTozLS6Cswo6LUHSKfs+inP9vVZdSXHtkOYJoc5W5tVGnglp33JF7IGGIa3NwUX16lK6ChUaGZppoVMNlk0R2hI5+ojpzcnBvg3tTpNiXvGB0bmVgeJyWg2huoplNdSCCkaJnT3FnfJ+meb6GnqhwkXeCmq1JkoWtUHeVK4yCR4VcP58qi2imvmNwZHryuFdZnZatckSIYqlq74izcZ6BfpS1hStCjotmZ11yd8qDbJGCeZ2YiGCkrJGVa5SuLqI8ez9+eW+ZomEnmYCPqX+Ri3+Rt3B5q1mpdoph0pTZVHinVU3mymWS/6tpbWamqkVUTGRFcsLRs0e3lE1aWA7KotOIbCmTxcaZYWS3Z2o+RKNnHU2tczDRgXfpHYVpf5RsUtMkPLx3XGRU0rN5vKezlsketr9ZCn0zO1fzPFFlrLpca+xupZmAZ1ltspRMhZRJT2rNmkOPwf+2dZ23ipCyhJi3grHYVd6XoVlxT6rKqT9dSqN5knOIYmO6isR+col9emaUXXC0kLpYVFRninqqZLxFTHJ6ecNfjWOeeIOEaY17q0OjjZOnav+hr76B0mqztXVP2hd/XKVwcoykTKeccJSJlyqeiXeHmItuZJ6IZ5CcZ3ejhSTEh6xxSmlniqeai2lrZ21wYYJ9nKt8fZ1oa5aGeqhiXnl2v16lqUvFflOvpEmZjouxjpCGgUN6a5ustKCieMmYj6Boqoq7PGe1gL+ZhXWmlDWDaaauTFWEmaKNk06CdHh7Rr2hZXexmbaIAUdUgyZ2kdzRuYxrtVco5G2OwDODYowubU28jnK8dHZ8vV6trGnDsU5/rY94tY2WXKKdNoMypjCgeFmUwJqrbbiHi76RdHiJj8JnUpKQtFuMPnSRp07k+Hz/gIm2LptrT16DVHyvtnBZbmp7ZZTKbpmfnkTEp4BPpm5+WGFwrjtxT3SMiUfAa8GYk5qkiJdluUaLtG93fIKGpzy1jDmIemSoiiOQe2lgZMBscz62XKOagJiWcp6D2ICTx4RhmpOZmJqIo9leT1GFP3yDo2qLY6nmlqBpYl0DZKSktMN4eYwncmyiStN1kmh2tTd1e8PB4L03VMPel+mJiUBnQiabS4aj/7hqeI6S1JF7myh8bTqrYXp5f3F4aaAw9o+ysZmGM5J/XptBXu5vnYg7inx1fGnGbL2Zjo3/hk1oo4CDwHs3fZ6acYjPema2g5I5rXuK2L2VaWbHk3Ksc1OFl7SXrL7Ao4B1ozwrfKNqUqzEwI6BmoVjb49DdmlWdpWKPWF21GuxbNWxXJSecFe4dUqqklpzO6B5WG2wR01tYlrFY3m2l1maU3J4M4pveXNkV6VlwYxqjGiMaIbTjHu4PoG8vX1igGufedWKXXOOoHpCbVKIe8N5nbZn3Vmdd5VspX6QhbmHbpJielKiiUOLcU1zb47LsJSAj2JspfeAakTlc0eucaqRidaAe2iZZ2Jti3NglXLdXqvKoF6BV19P/5hFXpqKhKa+V31xjZthnUVVcXJrJ4peZDiolo7BqoGa83ZmdNWKXsuEo5psindyM6hJiUBroG2SXqBoi7d3RHqEW6XZfFJvxC+0YFezXbBTaCCWWER2vCNrpG20dIuKe5vOMLzAtD3GtMNqNYBVnquBonUzgI6jpEhXScJngJuAb4VcAWlbiuOalJNdc2oppIZ6fXiZPKQHhopofZpXm4VTeq7RYKmomJvGlclpmYWtf19+cnWZwI1/VJl/ia6LcIjMeJqFbVI1bmvSdJ9ZjkhnRsBWrXNKd6VyiVQ/YnmA0IxevMMmzlVLV4bKc6GRg3d8hpQyfaVnk8K9nJNzmkSMjp+XlbW3cXB8xoqUahtlAb7mKW3djnVDYZS1Iq+MaHlwejKSjXdjT8Qpx2mqaXJUwk8whLFQf4NuEZCWgWaQnqmR6k10eSFxTpZInHBheZpxTimMNL+Elds+fY+HiV04k5emZtepjWNti6OJOm92fqdKYVpASkd3GsNwcp5LgGCCS2+Da8KGmj7/vHmTf06zSVzAnYG6XVxYqkWMyFxsv6FgrFORtJ16mnyIil7SbMWLkU8jVnJhLH9qrFuLlohMmG2jlH6sQo2fv0GZo3+T2IdrbX6GLGmTjxd4cnerd7FNrXJM+o2sfrA9bsj/Y4uUWJrs56lwdzmlrUo9joUnRsePTVVDLLKamoyohFx6s1mAUy1mTZheZbnBVZNmnlJgmIiYZdWNsJ57jJmBks5ncodrd450poVQxayBVKRzzp+hkx1PpGKGfWhnUP+WwIJrinl7hJt2cYBwnbFpq59inaRNqDvVfHarZ4GEV1i0aWVqc4uglI1qPJyXWVyrjIiDkYarmW5zg3yKrXx8b4hP021ug4DOaGY+iGE9rK+PiceaSCyCu3TBj2B8RjeHaK+PnquXoG2cc9Q5vnZVoq1qgGSTYrF9Q46de3lDxH5whZDEQ2iJaqC5eyxBwZmyqY6ue1VC1KlgcZMZZcevlHCnR6R1vVCGkvFqrpigtXWnVHr/tbKCZ1e9ZJaUnIOTm4mDTVhecHTOtZaS/6JYuXVYnoh7aouGeopfUKaCqKuiXaGuhJ9Cd35yXy1r2HRVSOZHQYa5mlmhdpKNT3nMg7JnkeCbaaGyrltcc4Vhqm5lh1eEZ7RaoX+GPH+JlT+9hUlcfJRufjx5m6CVmpNdcpjAc1Wdklx5wale/jpLZJnQQMpr43SbTs2VcZORcJKOgHpEe3NbV4GNjYNenEZzb3iSeZN8kWWCiFpOQ0Kss0iocZB/TYWnntRolmGM0aXOdb17v0hwSX6FiXdPeaX3ckeGXXvgeL0BUmKPZF5YstyLeKNbZVxhmHt+plhjob9stlR6VXFKU1mEsKhknZaQVoF41He1bbM3h0ucgazfjYiWr3ebsnNlC4ipIo2SS/9IdxF8iaekiKVHKrNyMYe7qjicg0WIjVqabmGfWWXNbHd1cK6Sj8+/jFaJm4t9snG+XHE+fdCeTZRyj3xvmc9Is52Ue6KvjJuwa2l2M3KegZ5ZrnNbjqS6tbmpdJ165VCBwqyNlrxWY57EpsBSe7tjfIxim2yWbn1KgTi1XrdF+mS+g9XZcXpDX463yIOtj0e/WJFkl4KHfOCQb2FlZUZ8xH9Bjphsq2J6YpaJWYGQkXv3nohStXm7ZZOxhHXhfpZRkauTN3OCZFSodIBQblt4nXwBbE+ZaKN1xap51DSwy2OgcLZ2b3M8PrWJf3SINr2VfGtessn4jYKKdrCdjnVMUJgu0yFpYoZJYyOxIIlupX6Rky93YI/OsGuYMo+Ds0zZWJh+sW5QPI9srnZUM2eSYTanylD2K/8opNOHZD8jafSYlqJ/YGythxUoLrO5cMqBPmaPqlSegmRcZpC0wGKCdl9WgrxhHItkgGCIS1Oj3a36LGh7Fol8g3VFwIxUX3rISE+rWbXAocvffkWE7kuxx4cQoWyb06/AnyzUY2CNd2lNpGCsL4APlI6Limx9wTqQ3HWVa4Rt/55Io2tqdE6vl0NkbX2Vo4Opv/ZpgV7NRiWVJTNoyac8UpKEPlGmXkVvgN0e0oh/i2Bf15AlLvB7c62UOn+MuHN+qHONgH6JYLOZ/0aHgM3Co2XIs1O4Wl+skpCbXFyKaD+Oe2E7YqZ5iWmZWc1nZRnHdKDaU5bT1XFel7I6QZNKypNVn5dJgtl4nOlQx+KSt3alyFVsWYqJhYmKeFdNZJ6Ri3gom4mVfZWCd3twRuqOTtvVgrRY/3yiqKVIqS2upuKm1YuFrnZ8jIq+g6nRuLxhWLm9j102RHKlSV19cGmYenPIwWBfqU3AuMBse4644cOmXFWCOM6wpBp1qUREcqfLVW3KYFjbhNernaCXLL2xZXlgWpjKfKyTfB9bqU2ek/BYZ3u4qriNaKDJvrJmaheGWBJTeqlutICPm4KDsLl1mWmeXY1TdQF3t4ppS/UfhsCdZnBcOXNpi4TAh4w4lX1HhTS+JnYlOkR8uMy2c7+a8L9IbIh8UluEdY41U0GpeppurEVC1H/OwV1aEGxhVMLxdnqZV2XHU74lg9B4aKTDaTNgRax8vFUOqVSiqMKbk5hcVJtG5TOpkpKWfLe9lGFicfKEL2uqaJvUgNF+n1S3iLK4V0BtgbtXgW+8hTM8WqBFsn11d45Ps1ZgbYCTtRJxjV98smt3C1eBmZFKaKSlf4r/urCCZ3FSgLJvlGWeuNiUIbCAiK+sjXArUr+xXrCmwcqIVnN5RmWXfnV8ewneaUFTfnhMxoFt11Z6fX21d8lXdduSmYxhrKuHhDZji1aGpXmEkpEtg0nWT2p9VZRKmn9dWHVxukq9irNkllmIxqzlc15TtXq/pUh45YRMiATHqHxQC3m9l2HJVliykESBYKSojY2Io9EmXDpfASuXZYxggptKio6Qxkagp2d+OHpoqYqel3GMpJ9sbGls2ZRwXlaVl3x4iZN9j4yrSWV/R2+uHYmgcrdFn4BqLnF9hXxwRlCQpJm1bGZ+XWGaSVFRTKCGQ2xmjH+TmoPUOoLA2t+to2ZkNCx3qb5ws5dxq5pmmaVin01ixZprubDBg4q3h1KLRcfl/0ianVt5jTd+onNSkFjO9DT/MM13hGt/mI6Fb7+6VMd8Z6T5aUwVtMqGjUNfgUlwhcxw0lNr+VFlt8A3ZWlepXicrrxETZhP2C+0uoHUIIW8hc5ySohpQ4ePntylUlmxF2m4dW9eebPdb3K2m1WTh6O8ZJQYo03gfWhsd8+GdPi9lGuF1Ctsgc5an8CLcWZ2psAjoHJNa0Nsf5RITn12QWujoG2npxwzQkmphf9hZtl8kEdssyJjZX9hdz6BlZt2aL6xRqNfcmfLTm12cYKGmcc+RTyef2VTglcLOUdcwZJooatvno3pWsSOUY1ucIUZdZBgd7efiItjkGOTipiDr4ixooiSq39sXnJfEJdlQ5FrMHuUpUs5K3OXyX65cExfcKtyZuaSiIOvemtdnlyd0l7jilJwVDGWhnBJjHKZZn+MhsKEQEeohGWGfaZwe3BQdpCUIkR0eEzB7F2coIw7VVt2iVSkcYmv/2Aqh3ONpIeax4pLi29osYuBf36yimqCoHxbmiOzgaiLYSdM/0tnk5ZuVmx6mHVkRbmPkjl0in5ZpXm+nZxread7dH2vNLpqVXSWWLC/uVOXPo0+rWxJk7N4QoB4p7udbJP7bX08lo1Uj4Ncdkp2S3gcf4FhgnhOm3Fmc0JsmcYRd6J9aJxfU65lUok/emJMkJ9tlnSkhoKThWhkopWnjcUjf480IVzFGY+wVUyndJSPWKubMZsxxy5MlSRTiZKRQJw7fKaYelx10m+RQzhoj6SwYj4tiYSD4zfBgaqCe2lgo70slH6YWqqMfqGXNpS3M5amVEt9fI2Ugpm1axNbs0OkMUaNWWmpZZh7XwEkaNKNgRSVqDh3iK5HqmpXA4WaH1mQcKpngeFqUHyVctY9kktlm1GGV7I2WX9pSZUwdSetcYTTftk8m6svfGaFbU+MVn6Ktapvt55u2iReav9mU9CkNcBVfY+lNlgqtnxTcmx8gxtxbHaLvow1ocppSn5etIKSlmitVYeTa4Jnn6D6qZFfsaJjcKc5sIrAcFBoq8VxnnR7gZmVsl6Pq3aMPlqLl1dhX510os5vc2GeoICCTlaZt43AnKabWf+CflBRaqxbk5eg7nirmzeyj2lzhzC0UaZLRHqWlltelrNphZxxqaR6SIGcPp16l1pvf3/JKliQbId8c4BuNm621UikqH2ZTYa7i5+OfqK5tndbV7hOa6ZS5jdDaCx/ZC9fsZZUBiI6ZnaRw0KZe6aBwz/oOoFTrpeqfLOAhl6shG1Riz5yjHR9Im5SrpW7d1Bvn6mXfJORcFcwhJtatFlmX0xsUFN5pm7/f+SF00jOe0XZj4t6gT6kOZE1gIvtVE90Y4h8TX2+TWGk7WuRdVbEfU5ddngrL29/d7l/RI+HcUJeHFs8gWyblX+cUa9IqmJ2SVFdjWdnpZb6m5uRJKhlsyqRPopCyWeOb5CBn3tsf494ofZ8lU1uYH1mZWGyp2SehomlUk4tPjpuzndrm6GBaXVZqGKXAZ5+d3hqaafTa2m8bT9wTkOYmkJ6lHAhj7O3o351dJ1uXFiUvrOoLEamODI8vnJidKCndn+hMFsht5qTk3lAa9T/YmNTWrRzbm97i1WMrKFbon+Of3tUZXdziSlnZW+IrpB2t5sj3rFkxqxpvzd6nmNjqX5uhG16kY68S2m/15cynm2rOmtUcoSc8s6JK5m7wZnIqqNv4kh1io/IgaSkzLWEoOFPg59WfH12XJJzeKWldW980ZGvj7F+hUxqblkBk368dJlOdUlslJSgVIqtW5SKcHRftoE4n5o8mJdwhgN1dzuGaYmNTnRRsbq2VIOcsuSChlJcUo9vZlaLSlNqZW6qcH16lXByfZB9eFFsV2swaZNiqVxvfWapZHS9YlNSzZM6dGR/eJzblClkjmJ6gYdpuZZBYnd9hkWpRX1joGeSZVNtSGuOVK96fX1yTWV6poIWgJFLLKaP35mhjV+tmXyZhG/Jo7rdn8malmRuYWVIoqaQj0delr+/l3iawbFgNauOX9Ncbv+DmlOUiD6RpnGAU7xHfFYfgX2zcYQziKKWqZ5gybZ/li+AmKiIFKqIrYu7a5myj0WDi45Rc457jTo9ZkzS2QdvcX3Ny55RFB1xZ76Kfl5qP4SNbVWuTnNpR1pVjO+CxHKFJZlcSK+PdI3EZqHhaoY+eqFssT6cm1dSXLdRgoKdX8aGQIJ9mIAzba1WWl5om5KDu45Ncv+Qmkh6wVucg3iPu4V8kYh5blOZUamtjCu3iFs3NpMfsoEXqn+bZ46aWG+sh1V2ef+lXEPRFHFxipoyspN1nrHkXJySQ695nXmBbKCaPlhZi3ayu0lefJubmVyajm8/cUp7p8JQmWSi63cbjHZZhZekJkhapUK3boR4cLV4hifub2OQ3WhxdSqQedtpsoxFeIRwe5ZjeqHAMImRIJNfoB2OYE5Oe45kcUmVUsXCgGhKSbfJxXppYF53nICOtHhvqnJQUGV6aJRO0JhaSmuAnplzhmmHyDyKcW8XV95IXJRymJxuZFpZbKSNUMSWu7tYkW6TUFpETKxVX8N1AWLlpaRKh1kxhXKtd4VUhUavi+M/gdGaqraficyifZV31I1oRJozUEpltk5cX4MqNIavm31YJ0xuTNOUTp2z/4VkXmpKrD52g/Ikekypjm2dMiWtg3CJ23qudpJnXl+ZC2bMbbJRXHvMWYlLXLKKhKbGf4pproLPoYp/LIptgamntIJ6MKEumCZaoGOBm2iykEpRelyNhp5lc02ZkmiRfHqUrJCUiJ2zpoZTpqH/Y05weGK9cZGLcmCkjGlR8HVyY6uvRYSmXoR5fW1+i7ubZXSejGl+Yn63coSYhEabsYp/k25XYKaJgaBUi5luj65KcoqNbKaVjZuLbkOjj6VEt3t9ZXJzgphujmKfnqWpf2qIk8SI026LWXWdrsNwf7O80LhouIexPWeTlo6RhYZSlJN7jpY2Emg9LpVPTjbIjWhdVJthvDWhev9fYZyyhVdrlKp0M3iKvHCKg2mXWJt+R3XmcZC9hII0iUJihNR9drmN4l7E2n+KYtuZskxAUoOk6n5+i2Cyg6Wzl8aOu8p1q6l6gVw9DZqXY21NeVdYs5w4kWBaqdGrZZ2AX38huxVOcaJ2dH6trJdSQISNb2Z9nFCXTCFkesqbPXrCqVfVZU7h6m5dsJaOvsduIY95pnaHbEWXaYV9pyGiZP9WS2CxMHaplW53hLPLa0JTdW1jq76ah2xlbrWBi4S9l3d7eaAthol8YL9fTGh8uyusYjGjM9pccZrEJ0tzdYZMkhj/siSvfXBnaYCKeISZpZZLoUvGeKTEd0jDS4wkYnd0g4R7VY+PkkBXcIl4YVeQhX6rPXp5neFfjIlZWY6klaWEX6vDtGaPipaQlBqnfJ2RXrxpdlO8hk+Mm61oh3h4fIuhWLCNkW19f36adoOlcIqPjISEeJGDcYKDVKdvmHCRZ41piI5Wo21hiI2ZQF99h3aHXb6PbnZqm35rN6/EfUtpj1+FdXRUfoNkZpp+/46nn697e5Z1mZmSbISbup1rdHttdGaQf7pzj5+ZsHOWlFV4knChg5VyqWGAdpBao4eHd4eYU3Nqfab/ThB2XWeYeT9RqZs6fJR4YGx6f4d1gJinbfixnWuMc4WtUFh4ca6oPLKnbG2AcGqQkM24wLF4oY53sZqMc6qefKKQlKWBeFNZV2ubfJGCRG90VL2FRkxXfp9wj3dnaoyFiXiyopm4mDKEoFKrjJCNYW6LcWigkSbLWlpljZU4lGSEyEk+t6pLeU+RjoqLeCt2jn6Tg5Vxfp8jaaNX4oiX0UXecZaKb9PKwqxMF7aQRlXAjINtUa5rUGmt1k7WSBVOYW4B5ltJM7pRcI5NcsZSQn8Kv4x/nB48a6Qwg1OJqMwiZJBQdtWgSd+CVHmdQ3p8PY6KkSK5ajInvWKWucRyeqyxW1u0uG6HT1ufcl2YAbyGWayDo4tqcsdWj1CcuY9Wk3xVcj5XbpbLREXGmddeksuBr2bOSoCZkWxO0z+SuZB9k4lReGuxkKqPPbaK0INtepOAX5dObq+OfKzcUmqolIpvi7ImWWvCaKr92rKlgl54o26tUWV9WzmNc1WuqHtiYJqPbZlmg0qCeFqrqISau4qdiNSgSngzZUqDYUdPVms+YKZ/gT9hmKh3aKqfeJtvnXCfR5eGwVRYgGBRwEeRaYl3yXFlXHTyfUmFm11ed26Kdod7tdq3t4KspGemeI5lerJujnW2vP9KyI/0x2zZkb6oRY/PTnJDhYeKHl9zoFEzPWTMYZZwaDiUonU7kNBIk2mEVY9uQYqGfRhdVX9jS7adJ4vMW9u+1WVJcl5zuHBSboNtfmSgpjklVAGhQlGIHV18aKLHipyvp0+nPE+ooH6UM0+XulBcceE2lIhmhaGoZDyVU22tZZV1wp2BWqGJpXmYpoPqsI5OhdehtWKgfI1eXL5os19DSlmpSjqQ8GSzyUmgdIE9lTapX0uhn1hXfbZScl9MTbSPSLFPoYxdiICmiKRcoVhCoWmiXnSKa302t6kWyhhUcIxOFXac/NWivoCFUDE+oo9FoRkKjKVnd6iWnnhapqoBZqnYrI2ZmINRlaCLN397gYxkAZhHh4vsgV11iccll6y+lZZWSjyfenLnkkplYabEPK2VeXZti2Gef3mgVol4TniVnEc7jq9uU3NsVH1xWaSaW5eZhnszmd8ak76pD466RclrcXbC67Z/s7i+izFvjV5nTY+rVks8a2JvQUVnMGSMYYOMm06vcouGgriEd0WbMosw1OZvy6lYRNB7nHmAVVuftZJ9cJJZf4Sfa5LavmmFjYd9enlUPMrHcDBJScC45dyTF/l1fIiDh815jV81gZhovVmFVWoukY+PNlaGnWCfwJJ/nJzPp4h4UM1awXVJyoTkzbsfxURiHg5KJpaFX++dWpVjSHD/UhkxhotSpcK9mCk0jHVSTsFbcXVXnkVVpZN3a36fg/9ZlUOZR5aGz4WYuKBleZnDf4GtbWC6MopmUZxJoBJ1q0xga3Njy66XQarBe9mKsolX2XSflKqUhGiUrL1xjHibOomoU2ySfZVbYD5+fphouro8RpymlDCZrkeLZpfgobCx0pV5NH+zVCylhDXCUMFRZoOReUNohWyciY16u0WD1IlionF9pkmMjbmQO4V3XY5nh6Zsf2hYzY5y014ZbnObEHp7c7VykT5SkkmMbtqTRpB7Ftd3oWQ/mmGlkXM4UFtJaMaOq7nlsZF4raCPu2IxZ7lL/4uIRHCkoG5VYXl8eZZQjEaMqLlonJNZrHCPTGVht6W8i3Fdy4LxAotciq5ft5ZWZm9md6bFNmSihaHBQMNomZudk3kZcpfEgItbub9UZ2h9PzJ8fF5fKLG0o5xm/557UrKNnMODmYJwpVZkkZmHv5pmA2enfmaib5xThJCakG+bZW2EwqS/V5Y8X4B7hZu0R62re7LJWB1nsIpenYMyc2RWdZEsYV1MWomdpoM6sYupaptOhFqeJoc3dZRiv1l/wxKvoX5SfDCRlnjFWJuVnHNYaqB2iq99fspSW3yTS1l8O3p1AaShaq6keGfjnl5TvDqPU814MHxydDNfPrqdeWaXdaipflRbrFJppIlijmo/UUOIzD99yDVvV0i/Y5J0Y53Ph2rQqoslF51hI3hTyItMXGiNQI45k94yVlZsSTlY2serUZZEyy1mgdherrIlmH9Zi6YFMpBQiJWrvn9saZzEcd6RdOJedpqYQVGvjGGSYytOmo9pxUGOy3NRpqSEcVeen6yrteeUmX6DZ8oBkeqKaoQB34NiN5KYndZFf4KSZ2yANQlanYt0Snlya4VYKbG0T2xHm15qCn6OeGTlbJFdUlfWPNFxZnF6VkykWY965LtlqFdjgp1mdWqockyDelxacY9VqoVreFqYlzdlZrOfPYnNhV+Ld25pcFpWSTxmYcB+TH57ZY5lipVkTJ1n02pbmKj7NoCjvW5JqpOvgzNHY2iIh1dlvhqjXVSZqDa2z4WBgWNjfI4hnJeC6Z/Ue8yhcrdbT1eudIm4Wl6Jg2uFicTQgZZHUJCLg31BiMacSotScneCfoZujKKonnOdU3a1uMBfqXZ7x2GfjIREU3Y2kOhUpacBf0Wgh2+TrIsP039siFGYdR1uf4O5lldvgh+IeZHFl7Nuh4mjkFmEuYKuXGduS54ql1BmmZotWjisi6N1lH9kcovQbD2Ve357aYloSpit/5WvXnSRnJKcupKOt5J4t05UjVttcnuAe0RMYUWDj8BSj4JlfYZ9aCd3m3dlhGPfH51crXGXQ2BuXGQvV4CaaUqfPLhvnWjdUSV+RGNqYHJdi6KGkF/CYl4sSW9hLdmsh0++fKdtcb9RbXOHdGk1oUh3RKuCq1ljOJGiQ2avfYZ1dnLaRJS5b3VcVLqJ1nlrZlJeW1xpiIVZoGiyd4l/hnxVk21Plat9eGCwNVtNXkp/mQE6eb+be5hokHVTgb+PwE1UlZ1kxIm9hyxIAeiT3XNzGGnhh6vafJR/nzWQ2ZyXoV4eYJky9XRePE5gWHuBV7JbNbVZSTRuTH5WaWB2kpGGY5KbWG/RepiApV+PinDitmb0QZKMwq9IWoNHRHfFjSSttJk0n5qXVZHNao1iDZi6wAhgmRVpkEKPK4oqr3ZnV7tvm5Glf1G7UBR1nVSlSJC1RWjCZFKtndbei3CVO3KOSZehsUZyZ7/3pbQfjFjMSWzYN3N/WGVvXYZ9XP87pYaccHRcckZzkn1Np2n8P3B7aGKqX6ErfZl7Us9/fI6kLmVhV2F+hy8/NUqNOnta1C/1oLpzMaxVgZ6fsRWIlXl3x4DX0rCTyZFnkW6aa4OhnzOoJ6X/d44wqopqXpdtmoZGXX99MIVVnV6SsFFoMZOPW0mfmnQgiI1pm4BllKjCcIe4TSecV1t2v8RhtjXam2yIe1JQgyS/R2WdLYLiGcnEnoRjWb1Wblt4e3mKUw+iLMloQqynbGuipoY4mGyKm4gwoGF5dHRpWXmvn2JYZVN1nrNIoW1yNy5jk512nH6OeYt+WpOrlleJnJ2OMWKIh45zc1FMa4eNlj6jaJRmorROUsCCi1tkamWObntzYVidn9eOZGyLZ1yIzplnQ7faqf86WKuEiVuAgsCUYm15kSqMfYRNq2l7azK9stCLlLiXtG9menRFhgF4ZpNS0FVqpoyvlHuFc3WJVn60nbqzTIOmfkWPYq98sZBfPa6mlS1HT4eyr6VyMHFrpqr4k2KQg7aNuXrNZGZdY6lgh4FCaNTEYrhLUaNVWrmsfnm/mY89uXBVdXxUWd2JSlSBk83OXKOE5URea4OaarFybrG6m467Z9pzf1mGY2RzxrN6ZpCtY3esq0tvd3hZbV+woVuUeYBxq3H1qoqmeGlnqpeEfpNAn9aBfolik3bgCXZwi3qkh8BzAR9xL3aLgGFvoJtDjGZid3poUaO4XXx2eWtwW2WYkq9SiZOCg7cZaKXiu6WodIqiZYC7rVlsgHOD0UQ1oVamgoxEX0p6eG45vbduw4CNoWFnAczBfAdFrI96QaDKVUhkdHmSa2yJekxnkOClMmmHQXSDj35tdpl/bWyoZD5cYH1rt4J7nXg5r8ZfU3h+VXKjVGhoe3tJbniTiLFZWB6ugVerdqKGP2+CcR6NsoGIdIR9hnVKV3Zzt30NEnt4zHuCI5B+ltN9Sk9nV45trZ+8pF2cHdeyUxLdT7pGWGArZJaRATHmNjifdJTyh8RKHXDbrl6ziQVwW6gcV9VlhlSptEfCenuLwoPDcAVOp3iWuqh03TyQddQxkTaiNItel7eCxzVA+EqCNSriIs6ys3stdvM/S2RdYo26iIhTvamFpVl5m5NwSElps5tijYGiV2M8k31kqUCFc53eqGF7enROe4eskVSPdJWui3yIl6iMSpuXZZ9ZokV8nY5vu5JqqkCbV5OSipufhsRvYHRsEG15Abp7mLBybIyfXJV1pFlfcWFtoE9/jMyWmkdgrClpOIFXmMmClsJktEuLnGNR7YlGel6WMopsX/yjnE6SyqXIU8Jua1dbfopqjqerX8yHEsW8fFaEf3MxEkMbVqFnrM1ZAZuLqEKfjKKdaWrEU1yaunKEIrYukKbBOHG4Y1igg1RxwK3buzkxbFxUq26DgYOsfoCOsKNuaqGamE/oXX9bSmmXhkuUTFBjJsJ4M3JXxmeNnYFqi1hDXTyDnZNwr35srE3ZAZOAwFGoUYCMjV+CVTx6cadgZHxuYWR8ingsjzWrc22PEnaAOorSeEmNTkowVXUzW0+dMGuQVYKOdZeTjKZ8nbM+tsZiX4l5eWcjw4WHkKaZYKJqyZRBl6zquFVirbBwvXWLeVGFjqJ5oKxnWYKbWXJ0c/+OgJ6FnFzDno+TbFtmnmpYxIuacVJ83lyKfIqlmaSmlKNvhYyBK3CFo59iZGkSbKKMnYSOUVlrpZWumo1to4KURittXHaSVZm7sGhQaJSf3O1gpqE+OYx6z289W7F3PoTIrYOEemlWgFavsWyHfYWShm+fYKmIUsWUoYJYWmuE6L2Im5JbbKqEe6h2AUaLt2ayrZ2AFm1fTYZoUXyao3axZ6VirGWhMZ11eshdgZleimtmZaMuuFmHeG6IfoxrY6WdLn5mcKCFVziHsoJ1YF19vXCPe6eJinFlZJ+zgopsMFJiV2ua3G/ZQX66mymNV8Z6iY9hfFeJxVrRe4xw/6pWWVuqp212hZGTXb5cfuqBTEXBozyFbI6+UKefkJRTcLBLY5asTkY9TYpgS3hWeYelxpponJNJ7UFVmIKKu81saKVunITBdpRiZM1TyYuaS3AftM2ml2+ClqedgKF6O7ZfepaJuV1zZkt3gZnii06Tinm+gIhbOoA9pLi7m5pXvsOcKFHja8Flg3AaUSly0FmclnWYNYg9kILKbpB+bG1abiRbYHndQm9HclC8vY6NmpB1cY+Vwjh6VqderZCclnHAuZBYIzPQeIEufbsimaSLgb0BQnSefot5i1NyNlI7eaRMd6Vdgz6qtkTQPqB3NUF2nGV9aY1UZDVReo2elPFXmGE+aIB5cosseHqhNJFCgVlKg7VnnTnsnHZudHeFhbKYE4F9rjKKfpa4Z2uHll6GqslrdJFic0M7YKBjX5CkVUlgabpjngHJjHR3XIJlPcWJmtY9VcAzVFB+xkSSl6k9mMedLaZ+XWFai3xvlzWUgkmUU41SSmmDeGGwj5p+j3Oanm9XnHWOLLm/dKyYgmaIaIlfbZBpUIxntaCdjph3o5mKiKNonYGGOFdoR4FUNHZs/6l/kYdUdIaWYaCQooN2boxSV4x2NnVXlGlXrldFXE5uoot8b3qpdIaHbVyFi77SQHt8coNYdLStd5RyVpJXZYCTilixcqluZGx1kKuUe5Syr2umTXV7YblYhXd3mHx5cm+ecYjqwp2Se7KBXxGQfVeDf8dDcttHj7tswUI3pEOpfn6Cjbw3d6ClSnCyhRhrwpEBpk2dZ+D7jItVgSGuiMBrY2VvTsqRVDp/rGaOZYRfeJJ3S1owk2x8i39ZZJyzc72Xf8uhyzuVfZdBr1SEaXJpuo3/vAGUXZOCj5SUW8eZd5mPgmlTh3ZFlXxjYXejxZBKP7OAfXeAr+KlWJqeYjR6nZhudKRDiMZxgJOBnpeYi85lhFRUmI5fjXyOr8Cht6TuP2N5e159isNqk6jesH6DcniQaamWlp5sbo/Oj2atoXyGXplxKXiJb5x1VUmzRXuXZlJYj2dembSeWpF7psSEf69NdnnSx7Z3oXtjhMNUXXpAT3iohXWLi0Wf46aBS4Nj8Hd1ZpRMTZVyaFRhfJgMZT+IfZd8kmCkdjKAZ1G7fz2lTf85unN2PYBPkZZSjZB2cICclCZ8SmiEfXt8qT5uMXhhn+z22HrLiJpay5abfdi8I3nZmEJ3vUPLi0Ncq5RgZNnKV8dYeObzgl4solN/Vd25T75dXGcYS4+NW3EiRX0do09ec0u4L4iBcGjHi3BrrdBnSGtTp1CInIb/YEk2kODkcMQrYkkzOJLXI52EcLaxx02ozeBwWGVYoztTVl6Y53qJZm53ao5bcHpfpct6goCniHh1X5OBVlR4QVZ/xY5Zc6hsPFZzL4hwVYg/hW2VdSJig2mLp1ZqXpFwkZLBptV/snNZiYx6rbjTrpQWiv+9m4g/mGODf595bnkvxLZ3flJejaB9d2ltonmPypCLe5GmPzyPrVWSrp1ZgFhscJK8cFB+Mraqg4wJ6LxuY5u7q89KRJhulNMrvVdc/7JGpnAdg3J0lwmNxZZXhLKSwluZXpN6pWVLthXFf5qrrEhAcjYvR1vqV52tpr5iks/eYLdoL2hPNkJ6jAZiWWNxHIp0YtgpxpdCteRMMaz5eJE6n66ZaILPtXpCTjKnhMNjiIebgmqudRW6bdpye2aEfrSIYUqQw6GWp3NYjGyBxIBBgiNZfnlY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pnZgkmyUtklWmohn47rDbnCCoYVgRzEWcxREWaxxUpmkkYho56mKzKauZL2adUGIx3qYgY80gZFnAUOzy79Xi4Ziv8uFeoPLb79SflG0e3yno3WceWeITq9gr1yngpnhfm1zrZ1oo1qcY6tBvhqieoRwj0uiUKCrSUNw/2uezlYUzHV4R8FexVKJV3S7XaNxKWRYlVCPeKtxdaJYtLZ/lnJNjaziaC5mfHt1pzRUV5CjmO6WjlxhhmpDdIpQtvx4om/Z3Y5Tc0ylTLWHuIRvo4ZdkHmgP51YujuzaJKBiZlXdr7BPUWPdKxkIY9syniLtFxjc5tJZ2nuU2mCgpSUdVK6kEuQWY7thsmeTEZxXnCrqIk8Wmi/XqqPmoAiQHpTrsd6Ybl6poaGb2uVbUSOwFNkYpGid0GueUL/lCtwp3l0vz4p2GKXWWZZpX/jkkeUY9HHaaI7cDHGXYtrT0ZJn6ubkpwuj04bfGVAjTmke6B+n6Mjj4azncaLnl5/nHtojXamRnRikDyUkYp4aKFekp+ASqOXpF9OXXidkJ+Unq6dcF+bKpFmtvdryI5CimZlgm97l5OGdYGUinGpYgG7koF3cI6BRmCRa4yPbqaSdIGiubtacZOLxZM9u4RXRl6btXt3XXWOdqz/apaPzVNMpGx2P3eKp2VBcW+Nh4p9g4PCjcFfYVmPjbiNp52KYmDN0XZAMchpq8OZiWaMfKnEX6psktR7pVFvYLA6RoSkT21yhI9+rj5ZeUvqsX9ihI/ObEd9bHddvW3GUlZ6pntjnFB1x9iorneCnUpft3Whc51BiJNmhdm9hFhHCbJfd42HHNKTvpSDdF7/e5Vei7apxa6oMdGDjpVPtDRBlmM9qdpKcWA9NY5S1lZNXnpr0F52HkBNOqZkRYw7nGsgeEFsiUdwmAeleFbJSrWNNnxZXKVEl3eKTZaip4PEnQGWTM25ZmpvQEqfnGlzf4lvd45XoGCy1IOSSZNtbHppa1l1ZYaPereUkIVydpifoH1pppBhtHd6W38wSHRdfFGnhqZ9jGlxg013gIFlKpx50WGxTl2KanpylaiilnyAjXGxlZ56kapzqZZ/TW1ns4RwhGOWeoJ/iWhYeqyZVV9uSpCHSWBwr3ifbsNtc4q/XqC/f4aEx6SeuW+ZqYSDWbZhgYeHvUt1j11VjlRjgq6ce5R1VZmYZ4Ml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W3fJkYtxgI9eW7+OatZFWM+Kf6FKd2uImEdzillsc5CxT107yN9cH4BGWHp5Qq9eqZeOhxN4U4rEgqKGhXaBtURxSn+IL15Dgj1MN1N8nYkj139roqfBaW6vxXlwrr52v2lHjn90ks5aj42JcXpiwIhDR9CDTwGzejNdbM9WjVO9uoG3UlVF2ZummnRSNHqGg3MzearcfLW5omqBYrFpeotU0LOSkn6jc2qDdCPPEx0NXVBxe0pdAa6oWnxodGh8bWrFeYRroI+WqHK9WW9WdI2ee3WGWYpWk3qoM3GOw36R46uPrz9/tliUZqsggXV2opiuXNOb17eVKnV2UkWyV2UshVJvd4hxy9J9SLPYTNY0h3l7bU6mhjBPq3epaLmvWVGmlWN3gXGxjXNyrmkoiHd+enKlZqdCjJnAgYmHklXGjKqRl425foFZeY5pkcFQVEByhHd/W5SQdK15ekkgbTxbeISLXIZOfTRmodVaKGo57EpJg7tvcM7QXl//kIaJKoFkV3SWvZvZDUiojHR6moyHf36ih2ppYamse4CVfHaPfHl9ZKZ8gf93n7GIuSCCtK5pu6mJdYiAa4qlu0u0N3VPfLtle8linlugEYiZuMxorCuzjbh1xGipT1NsWcRzvJlbmdhveoujTWmjR41xsx2akWWptaKvaTONIo97x2VmbpBJpWZKVIOFkplfsB+mR0yzmWOUcIfuiHB9Sx5MgTZQOpyIjLTflNtAeIBNe4pYb3Cqud/MRL/pN3liB5Fgn8u+s3dNr3tzgDtczY3EV3F/k15pdmL/nfrdfHWKe49Vg5J0c42fII3fftnKx1Ren9nMvYM5smKVenpQileGnGaDvmNVrYtko5aKXs1+q6pMuEysZMOST1esio22qmpuVJBNh6BvTevVn0dnnXRrdaVjSHA6ZkhibK85orZXXR3OZ8Oag6yxZZGL91+raZy1mqZ0ujp+WnWOOl1ji1CLXNuGoY+ieWY6ttidc6G/Koxho5GDWKFlj28eZ65h02lnel14pmlckUiMQMfDsbmXAaCFvmSOc2OWnVWbdZqRpL9XbCBSKZaG/3yFh3tzSLBlZm7EZMyRt1F8nVKLro3AmKjImK2uuFquYpS2db5UwaWTZDpfYrVroWT1gHo1pGBsIZdaZXNJuKZjXJV0TdqJU5VxTW9eZ6GsB146S855hIFDbXHOo4YrQZp8ldJmloxahcHZZNJwgF2wZ2BhXVdMlX6HY3eJjnVoQnZvh32aPIjm4YRRgTPPXVRde3tvOU1bb3aMg5iegq2tz6d/q2LEvJpyXF1dAZFkrCFxfXt9c4/heIhzXWl6JmRWY811o1Jkdri9dT5mnpSNJ4kvXY50iEmUmI07fZmaqFeiUVLCVL13dp+CM1ppiIhqjpc9Z89AjJSNgqN/w5qFboEBqo+bppaaY59mwKKvb5KtlX6Lhnqtj1AuYX2BU2ynl6y4sV6GrGozYEVRq1+2l5elg3FaiomVyi2DgZu3dGZwgZqre4yN2a5CZIW0cmB+mU+QzIWkJkeUOs+lfIFvf6xuk4eRrcxMm5tMXzp+v1qHQbWSmkqA]==],
    b = [==[jEnRnlhDkZn03wakmpoSvk2igtj8oJiKk5zIrDkfkXv0wsh7iWnKjMx7o5l8nUhwnbxfrGXS2ykqfO3Yd+oXlen+k1zioE5ShAzVtGn5oulyvPp0//oyqWtkchjgkN4Zbyg9rX48o9hrs5jzsSj/+7lVmrrPbKkYlEjNopbn0AiHlIr7jUhsufu6sYmqifnmf6jVmb2dWevJh+pnjIdsphe0oEkPkSoLwus1jO21pioc2jzEqhsCm65muvk9p55zf+ffb9gFfZeneVeygob9eHcrfJb/jnZpX/aocOdic+cUaJfYgZdnh0TQescgaxfWeDbuZtgYaWcAmNZYgFeRdheqmFdUeVfgbpduhrfEgab+Z6ileDfxazdtj9gWbubsfcblbiY6cEcZcMeDeQdFaHdOfvaTc6g7dAdCdHd8fOdjcleBY6YxdEcRbrbkd6dedphJeyexe9YUfScdYJgZYOf3d4eadPgIeWY6dydcbdc9arY2ciZEcDdDeGeXdTc6fJd9dbdHfQgJbohze4fCnHk/gtfxgwf9fMd2hMbLeFd6jNgYf6dheBc3cljCfFhBdtfwdYd3dQhueEeudKjdc5e1e2fxjsiGeqfckSczfPjGkJhobcjThVdMfzixf9aijjgziEiSePdafjfrfvfwjHh4gkehflhDhHcof5d3bOdujwhWfZfpkZhfizb/ibfNhAdxg0nNjVeHhCZ7hXgbaGccdZeqhWhAeFiNeWeMfKj1ddjCfCcRjGdCeFe9d6fydV0llivCV8m4mjinswJbwyk9hzpYNeUcJ6RXVfRnKDVUO1MasfXBRlX3KjfOU1IqKTOadhiskuTfSlqAMHqxU1h0qCucp5q1a92hYmSAYmRkm5MqSuq6//BxZR]==] },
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
