-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the cat persona (llm/personas/cat.lua).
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
  { name = "Small", h = 128, epochs = 200, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,100.0,100.0,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008444959,0.000380467216},
    ss = {0.01990096,0.02086806,0.01393569,0.02529293,0.01609891,0.01218445,
     0.01911926,0.01975458,0.01962586,0.02505614,0.01849773,0.01683807,
     0.0170937,0.0151312,0.01552589,0.02902766,0.02804331,0.02013739,
     0.02735936,0.0194839,0.0146722,0.01796715,0.01803759,0.01678913,
     0.0212026,0.02512063,0.01754216,0.02254681,0.01944075,0.01574322,
     0.02111566,0.02377039,0.01644338,0.02378553,0.02332393,0.01381621,
     0.02252272,0.02080467,0.01844703,0.02427009,0.02246237,0.01467859,
     0.02180869,0.01925483,0.01450759,0.01867072,0.02182181,0.0107733,
     0.01895614,0.02400211,0.01794764,0.02124668,0.02597985,0.01561645,
     0.03058919,0.02673301,0.01569274,0.01964159,0.02638113,0.01640431,
     0.01650479,0.02076689,0.01344673,0.02096756,0.01834925,0.0158728,
     0.02372676,0.02388819,0.01759615,0.02453415,0.02401987,0.01346567,
     0.01625618,0.02006481,0.01718573,0.02290184,0.02045755,0.01800852,
     0.0215874,0.01466675,0.01388871,0.02608528,0.01923528,0.01598492,
     0.02407223,0.02812654,0.01502807,0.01910857,0.01947509,0.01837402,
     0.01255032,0.0136705,0.01381035,0.01228574,0.01274106,0.01464172,
     0.01707376,0.01859053,0.01939789,0.01973548,0.02327506,0.01607222,
     0.02210009,0.02160669,0.01652376,0.02066359,0.01798737,0.01934855,
     0.02065586,0.01806714,0.01390637,0.02161205,0.0233006,0.0166956,
     0.02135016,0.0194227,0.01496382,0.02746916,0.02371603,0.0162577,
     0.01799068,0.02607194,0.01452595,0.02353872,0.01676741,0.01519371,
     0.0235791,0.01958258,0.01805174,0.02298176,0.02500026,0.02008733,
     0.02444906,0.02500995,0.02147704,0.02416705,0.02104268,0.01632145,
     0.01885874,0.01881478,0.01493396,0.02329801,0.02258688,0.01679743,
     0.01549151,0.02411497,0.01246535,0.03163456,0.0249092,0.01527722,
     0.0228496,0.01972367,0.01712767,0.02768062,0.02149178,0.01708428,
     0.02167053,0.01963676,0.01687529,0.02225204,0.02346957,0.0130331,
     0.02254868,0.0251047,0.01719666,0.02510473,0.02699974,0.01536016,
     0.02319892,0.02371766,0.01838909,0.01931867,0.02673516,0.01528788,
     0.02183078,0.01989151,0.01795071,0.02447932,0.02363358,0.01977451,
     0.02062247,0.01358443,0.01548399,0.01172444,0.009883548,0.008301775,
     0.009600468,0.01006498,0.00956855,0.008242956,0.009048441,0.007632509,
     0.00753082,0.008861244,0.007626489,0.01035114,0.009630434,0.008522623,
     0.01036837,0.008208941,0.009853164,0.009521669,0.007439733,0.01056265,
     0.007271085,0.007752566,0.009602041,0.01094156,0.009586368,0.007723395,
     0.008294069,0.008085818,0.009409999,0.007636329,0.01167229,0.006858973,
     0.007031126,0.009444839,0.009743778,0.007084488,0.007264667,0.007064016,
     0.007442859,0.01085348,0.01110379,0.00925643,0.00756837,0.00565258,
     0.01035267,0.007393905,0.004712431,0.009864548,0.007100085,0.006942291,
     0.009494867,0.0088668,0.007846805,0.007675976,0.009207824,0.00617379,
     0.008057148,0.00759638,0.008770665,0.007941602,0.009341551,0.009340493,
     0.005861106,0.009457948,0.009049472,0.008480772,0.006345341,0.007378371,
     0.01101655,0.009363031,0.01168324,0.008463808,0.008260166,0.005737123,
     0.009940079,0.007252219,0.00810708,0.009323559,0.01072413,0.009881652,
     0.00742871,0.00904326,0.00839886,0.007733414,0.009078538,0.008331531,
     0.006773588,0.01048619,0.01007442,0.007020993,0.01105105,0.00860592,
     0.009498081,0.009514335,0.007754795,0.007940561,0.006454697,0.009671358,
     0.007959062,0.01208599,0.007404835,0.01015772,0.007726717,0.01326051,
     0.01180144,0.00723772,0.009943277,0.009481919,0.007393514,0.01017806,
     0.01013275,0.007692841,0.007581468,0.01093607,0.006639166,0.009999785,
     0.009547213,0.005923316,0.007154026,0.01037489,0.01007707,0.009688105,
     0.005690466,0.01041929,0.01332986,0.008003822,0.007611636,0.005530497,
     0.007218513,0.006390101,0.005286722,0.00466221,0.005752011,0.00886991,
     0.006345036,0.005781108,0.006040011,0.006013297,0.004732667,0.00576881,
     0.006141314,0.006612154,0.004525455,0.006431395,0.006297261,0.005680946,
     0.005462129,0.005815363,0.005899903,0.00497006,0.004335081,0.005174295,
     0.005268131,0.004606122,0.005456652,0.006150022,0.006011194,0.005234384,
     0.004752714,0.006639461,0.004557889,0.005983697,0.005047798,0.006691204,
     0.003525268,0.005160852,0.005431235,0.004783081,0.006919726,0.005346549,
     0.007252003,0.007000515,0.005780638,0.007417908,0.007626852,0.005872935,
     0.004027637,0.005321161,0.005371481,0.005942835,0.005959589,0.005971951,
     0.005316589,0.00649862,0.006144126,0.006831909,0.007261127,0.006905944,
     0.004730948,0.006107542,0.009857388,0.006667064,0.004474225,0.005030154,
     0.005463937,0.005123293,0.005253419,0.005844197,0.00515045,0.004435828,
     0.006820734,0.006118031,0.005591128,0.004916284,0.005179846,0.004728993,
     0.006348134,0.004175406,0.006307247,0.005609665,0.006046513,0.00561772,
     0.007264914,0.005096261,0.005687379,0.006856237,0.004408647,0.006253456,
     0.007541642,0.006311398,0.006033714,0.005488559,0.006016744,0.005109782,
     0.005048228,0.00464515,0.006160058,0.006171175,0.00643243,0.003964408,
     0.004545411,0.005444666,0.005173858,0.004240459,0.005019706,0.004929445,
     0.005959245,0.005277295,0.00475551,0.005196685,0.009139148,0.00559495,
     0.005374286,0.005204289,0.005541743,0.008233771,0.006749767,0.005743535,
     0.005188406,0.004366944,0.006043175,0.004543586,0.004767723,0.004715066,
     0.00841469,0.004857359,0.007447099,0.005005514,0.006331905,0.004871649,
     0.005581621,0.006698132,0.004774802,0.006725796,0.004323693,0.005010084,
     0.004304001,0.008011086,0.004446291,0.003881692,0.004901165,0.006839068,
     0.006584531,0.005989491,0.005729273,0.003765471,0.005985444,0.006218179,
     0.004942626,0.007043359,0.005574129,0.003617783,0.007751424,0.004264124,
     0.006521424,0.00562926,0.005310792,0.006752684,0.005722871,0.0061352,
     0.00480146,0.008888188,0.004036018,0.003621402,0.005499111,0.004814118,
     0.007478801,0.004890433,0.007144438,0.003642283,0.004894036,0.005545475,
     0.005430379,0.006761733,0.00411667,0.004869398,0.004454652,0.005638476,
     0.005365038,0.0039442,0.004301386,0.005260761,0.006634941,0.005907023,
     0.005595057,0.004213612,0.006297644,0.006428742,0.006362946,0.006618755,
     0.004416505,0.005626331,0.006247999,0.005987875,0.004486089,0.006584227,
     0.006015753,0.004565958,0.006940902,0.005495022,0.003474128,0.004393826,
     0.005328173,0.005173256,0.004486667,0.006385655,0.005201894,0.005721584,
     0.005452233,0.004474567,0.005858097,0.006178652,0.005445233,0.00622048,
     0.004520427,0.006935729,0.006903819,0.005381733,0.004622671,0.005574845,
     0.004408934,0.005927987,0.005260531,0.005128117,0.006716292,0.004914295,
     0.006155325,0.003712462,0.006674873,0.005747812,0.004661448,0.006878721,
     0.006753521,0.005177374,0.005357367,0.003423892,0.003611961,0.004748045,
     0.004513496,0.004710786,0.006026893,0.005536862,0.006264245,0.004899302,
     0.008313113,0.005295127,0.007011137,0.009105556,0.007900353,0.005627345,
     0.00515392,0.005057784,0.005124862,0.01368964,0.0203403,0.01705486,
     0.02200606,0.02221707,0.0217156,0.021687,0.02538795,0.02226649,
     0.02030048,0.02383174,0.02496704,0.02006408,0.02693699,0.02112142,
     0.02311543,0.02198426,0.02124936,0.02015672,0.02089336,0.02473874,
     0.02065811,0.02364457,0.0219736,0.02483738,0.01961976,0.0137255,
     0.02332034,0.01528956,0.02625201,0.01812495,0.01135265,0.01826158,
     0.02260876,0.02239433,0.03226949,0.023747,0.02747845,0.02533572,
     0.02770415,0.0231457,0.03154922,0.0221536,0.01931365,0.02274282,
     0.02084434,0.02232627,0.02344783,0.02585468,0.0223046,0.01978008,
     0.02569987,0.02114741,0.02149219,0.02325237,0.02132185,0.02068111,
     0.02351193,0.0288415,0.01825635,0.01610785,},
    w = [==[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QTx5fq5ng16CrCSPj52cZpSSebJ2byiCbJRzcJasW3vP3Y1apHSHmoVk5YjzhrrAfYpGpsnFf31wTbRiaXsBn3ifn1ZqWYqVt4w/rJxkrqjAJiSIZW+kfq1tuVVVPUGVrYtiYJqpcpR0pqRHv6GvfxuboJmNo667fMFXep2MS0yWbAHNVIaAP5aYccqLjoNNYlRai3FEa616u1yFYlq2vl+ln7ijqoVMxmdIkG6GqHZ2dXEaU0WCnFNoZ3peeDF8iI+Ncz6GsVaXb5t9ZGlTYZSCTV+KnGp2ioJsuITErz1ZL1qKmXGgdo1ak1pEnEl4cn+JXoyEmjv/gWyRk59gmK+lVnyAR29mYqmqRmp5gHketYSNjbJlLaZ+emhJWJaHkrmamDmjJ0mSkLyGnS+SvsBikZWKHqZhOLbEiCKEY6xYVo5wlqySYeSvYZPHi6uupKm+0opQoIR11jXeZ7p6oLx4bTVn3qNlcGb5dut3imZ7Y656WbqGUWk2hLJtWJYrWZpRaZOwUMKNmXSaZkEBHLSjCm+ia6uFZINmeotwo8q1yYaE15lxUoSMgbNiqZTog36Efk7lck6Tm4lnT3mZg2VURjVP34pZy6iQyHk4gDA/nW9KmSiZ0W9ol4qelRJlg6SpdoOUlnFdbJNWc5toZGB7rH5snbRTW1OrUV5ezGSyjpOyr3aHal+VaYSQhDlwYVKOU3OAYJmoRLCML1erRXOYZphhk5BClsZeYopteHueVVexZItajI6E/2xljyl8i5SQ/2RfcbMkjE29eKF6ZoN4PHpoVZeba7ZaSISEh2+QPH9Ybk11cbFoe3dePoN5Nn170ayubKSHcpJnhJPBe5A2aqaUfX10PJuEbXcxopBwW5NsYVWalrtyfXJOi2lGSztxlmtwgHpqeoRKd6p+dYKnTIqFgmZ8cJ93ZVh+PHftoGFekEV8WrqllYJkaqt4WniGnl/SyaNslqCGb1DWS5SEYYalp3Wfc8Zxt6FUpayUYc18kW6SXp1UvZlOeZ1V/23ksn+LrGR8fH9CsX2fe2+TilJwZTt4Zm84rmuALayAXYinwJqLs3ilyHVML2hvP5aztJURXH1piqR5a31zqWSAo6hklHSRYzuGkAumXZ8tS70QncxsX01vbT9UiTc2klF8klvHhim3e2BDonOkdIZPiWiyfkw+ZKl6rrR3ZGWGqX+xg2Isd2w5pI+5uJyxfaVUDn/aG22/yXNNtmqtzX67dq+rKoNoT3Z7VJ7FenPFWW+DNtWnTDwtf4iSAW9GV5qap4eQc0qSmo7JiXpqV4pbl41ufDSziG+R9XEp3m26YCm0b126i2ZAGBbmZIWW6TpYddV3uJqegBa8KyR+a1JCtMbhahdRwmWAqs2NbSEsnnR1V38iD1VIoQt0goWX7VGlhlaiAYq6mF8vdLh/fXuONmmL5dKbucGao95NnLUkiER1e5ZlZLf/r0FpXoWCV4hgjWm8c2qAYa9ohJlhmmhVcZtwYWqeh6yUZfsqsUuElM6/umSDm2yUfmeTb1RapJWQRXg/YIVtfoaGg2tBg3RjVHN8nS6bRQWiqJzDYDhyLXyTuEudlJBhk62LnlWFMJGGpkE1gIZfjYCAMxWSfaGchXNcbZe1Sc1vhrEMU+CfWKZHqnq9r3FGRT+YUXt7vnYmYJDSah9jl7OWgtqRVVhqWOsyml04dNJEc1LPIU8pKcR6JctZpMaPfLWTtL44oJJpW8KUSEiwsbWisVmajqRfi45GYM+KXHHFDTlrW1JUYwF+kUNWbIZ/zkhUUHChiblufYyNkjx/UYpTiI5oU56PfnMZaY2MlICEgW9zq32QVF52qbNbfMSBh0eEmER5YLRlMrwbnoaKmWVzV1WDqmCBm05r/4dVk6eLfFeXY3iQbn6OqK18Y0ZogneFfIRHZYiMyKC5gXV7jYZxXSNpDE6sWm48THKZoYOuklzGbad1ml3B283Ik52fopXv8GtTkqOjwVyIdWRec1Z+e2qezY5EPUu/1aZ3kJvsoZ6QpFCPEV2gdJIfj1lxoGxSgl6GCJ1Ca1iCdrN3vkJjhp5HbZ5ZcepPb1p5kMKFkLZzbkaQc4hpeXr/VVf+qZRXkNITqqmsr8D+0HhMsT2OmG9NkFNqa1lve2eOiZCBtpSGbbh2cIFxuJuIUEydNaMwxAH3qo98YY6Kb5KfwKmJiICBRYBfyFR1dKZNgOOLg1nVrae5n5+wpm2MnnZmY5FfmsJ/cWZ4Ulp2qpGljMSstXEvu15gLbSbgKaeW21/xy2Rr6hCaXt2dX62asVTnUKMaXqVe6oBmmutioF3MqCaXoRjkYSPYk2egKODkpMaa05MUSRiwFF6d86FdhxnbZpdc5uIbqpbJDJfmXOSOImIoTtahYNttYHMlIAvgJFwn0+pRShQHlhmgXF9bFilVp+pYFVGaqCKbnxzapMYgVJVY3BiiYXDjXeDp5G1QH4gkk6BoqGIaIY+uGo+355ORAajl6PoW4g5GZmMc6dFbcfGVkBrYEtnqNyBHE8+dXWxUxShbEu3pIl9/4P1sL5hMJa2eJmMc5XCjIlYMYQ8eI2vZEjHwCiFTnp15vB1fGa8bptbhpHFUaQ0pa8/1WWMbjmEv45kQrO9UDucizh+i5+FtIN8ZFuebUgBd1FKU4Z5o455ZHuTYpRvNox4dJx8e113YmhmWn9jkWeGZr7GiEF8SV59P7OeXk5FbpJ7fWtplGWmjmPEw3NtYXhsprJ1ZKRFgEmQPj19lsGfY8uyQnC4QJO6Nb9Xt1yLZJ9WloK1XHQ0YY4zs6xNZIxve46WdL9hXKC8XbrtaFRyZXZVnGZigqNTZpqeAXciPJ95YnpLZXatglBrh5GRm1O1NoHflImZuFJvJXtdOFtKd044kYyxb1hkZDFWeGNZ0FpMSWR0aMKSkjNQhXGKVZdcuptzmKLHMVW6VkhNc6CeoptMuFjEK8dxfWC5fn6kE5RTY4Q0pWhasGOvk2qYsXmlnWnVroIMzixbQ2t1PY51UpNFg4RLajxlRUSUAZqMm2AckYtomVpumbKBX4lpqGt9d0VXtVSYr6vUqa2EjIxwrHCRPjFHTYa4kIQ+paBXR26AhGeGdF+KsaWgTJHPRiGWt2NoZ1J1QZ96jIiDb4Z2gJujjqNUd5mBkzclvnlPir6Wund9RtFm/7eutmerg4JdhI09ZXo3Vr2WZL+hiZ+Qi8l8R5h3dSe/gJuEk2FQm3m0fn9oYLaCaYqYe2FVZ2NkV38mem3STuCFZIZAO36+P3O4yKOAbE+GW4hznlfjvHBpnFd4UnJOdUg5okSAgOu0V3vUkIxUmEuJXJZXcJOVd0iWg4FZn2cvSqxenpInlH+Gq41wcqaHkYsBuZS2VKxncUlVlVlWdYxsjdKdkZ5Toa9XeeR2XogXhYCAfb9+jGeFn4iOdcCELz0japyHjX6XRZhtnn+ma4pXYhuihj9daGltdYZdv1h3jWddt25YWV2JSVJJeLuYuGp6j3NTbYdakYaXa6yUgL5Si12FqHDIzGplmkFSsrQ/Ti3qsGiJykWvwrGMf5x9V0aOYH56PlSdT48ydZ6somZMcWM6vNUylo6BoFXJiYB2pYaDZ3ePb2R8swF0lwRidIeidaawf3e5VcBnljnON2qqks79oLOka7J2pdy6oYyTiqFKO057pLKQaXdwi4Eyo+uftI5tQKGA3JNpma1WpgHDgFBxbKt7dniPSZ6RnqtUS3tCqGmRsaeVuXKPqLnEa5rjlI/HkoqFe5eajY6wa4qJQJuTmYZQnbJ6glZ6w6qQpKCAbGt/j5NXb1Zxe05gTIGZZ12qv4F3Z7CdgF14ckd0Pjh2aWEjZLWIdGVaZ1dYaVubiE97a7lkaz+Ypox5l5F5nHIye2pjm7MBpn2OVnaW7nuDtIRqOmrAh054RkqbmUCXj26RgY1pg4qSSqNc1qSTZJK4aYKFzpqSZZSAY6CLp1p8bmhef01+cZNgiZuFgEx0fYaiVI6ji4E2aqMbfo5+l2ThpPdahE1Pzp+KzH2No3Mif8Wdhl3W2gFhYaBG5jeydnNWWL9obXVoVmONGKExhjmvsKAnuVanxpCQvIyWVcixj1fNzc2CUoOFo6WpPIJNmS9GgqHugc+oUHOhhsU+gahwwJmcnKmMUWq4h2Zx14ybeb7tBGezW+dJT5xiiXFPP41XbD6Zp53NxrWQZFAtQnOFb36zKnFBTj6Ks2miX4OyiXeNal5JTW6xw2q/ioN/drhSs5eeHuO4XGFqQ4txi5aRZFWMv483pbFTnLuTY3AgcZd+laSVsH+JZktLrH20cWajpG7Db1Y+oUIBrn+TRLZuM6NqzYNCsnU+bmRUj0lSmWRKujmogqVdXVyYXYKtwoZb/1xUj9RjfqnTZnZ7UgmaJaCKmUS2oCx9dZGxRqWegVyFmHy9KGZ7FkrPd3xHo2SibHZWZy1/j9q+WGiPoQ91VKaFdLZ1Jyqng3PXcqU+fASca1V5wlp6XIFzUzl1d9LAQ4g6k4SHkkoCl310Xryghk2VuUGGtGEZmImCmTKVAWeTjX2NpaMBd6hhm5ixhrGEtqbepLsuZvxwXXtPbLwp62ClpI3SjHFnmX+3vHVjldiBPlDLPSuImJDBV15Ewl+YNiZ62J5KlNNobIB6gdZ+pV1szm4fnLiqzEeryNmUaplnxNnSlY9JRG2Wazswak2kf6KBO7eFS7d7nMGHY616l7N6x2QGM1FdfEKBqlionny0F86Ok6SWnYPaVamZbkSeImSpVV2lTNd5KHyZFIWCln+47jZnlZLvXX5sWExIUZy4umVdtohbpFHMvp6oaI1UplefmGCSZNuLoYKQglJ1YIV6/ygpnpVLzjp3UqaxjFY1imMBo5SrZcxqcKd5iU/da5FJkWKtbaJicqJbVIBRr5uJejyEqatpiqimEq6Sp2Vgpo+ddpSIiGmYck+MXHxUdpBsPGypn2mRZT1sGZgwV0YaljC3mpOCXlqMOC10epPKkoipS0W3sS1qnpNjom5/g4Vfb7aQjX9QZ1+EZlfGiKNrqURzVs87tD63eNCWnNJ6h/Rfgq5jxryJhHmhg1wMTKxr/4SybnCLlYaxuZ15b1+V5mTArm9pTteiW1dyfnWIl5uajk6o46mPbJBjUsmNR2ZXe514daOQgpmQkImLjmO8lamrmqt2bIwzSVS3U3OFen+gnE+QdUi1Yo8eMHd4eWVsi6l4iXfgb4dutr1hZmqKaLxbm3s4lqekfFacUW07edhJg09th6OPeX4dhGhWe2CJcJ6bYVtnPmiedJlhfAFOa0A0e4Jcdr5okF94Tlqie6NTm4SucWiltWt0Z3p8b+BilGdggmKabKRhZYBboKqFr0WpeItidcqzRF36dht8kwo6zXuPVq/oeT+lbIx6PD06cGFQgHmzWr1IjHGrejIxc1CcOR5CYWyHxFxn0nrsVaOXhSNziHJ5gmdPromWmcWjpjuCWkeKclgyIGyLdnE+kgoUd4F6L7cBRhy2UTJzfldJxpKbal5Fr9dqq8lLhcGhk7BxrMqxcY25SnJhTDNlqHjTgFWsL3tVbJSGxZGEe5K1hF6HsmaBobZxrcCgsmxzuluip0yNf3apc4f/oX/krH09tHyynHidoJaHaEFmaVuLk3hul3g80IDQznNqjKo5VGNrob2Rmc2ekY1LjE+tcZSrdFFOiJdZZH50hnhVmJo3gECIxGtebztct4pnhUtPOnp6uvqKPStgpkFaUW9UWrS1wXqnWVxdjXJy6oR0oVOng3WIpFKucEtMdT6PtlC6gmHHbblRzptEYXqAgM97G9Kn/4OHXVB6Va7euIiQZXeYI5hdhqZPRefFuKlyWrWMtImle77WIKIFcsYZo4NCk0oympEUnih3mnF2r4qOhiN0fnJtb222VWVjbnWLZVuXgTBSdodOg0tif32dbQ+fiIABalxwj4KEUKJZWoGAa6nDTa9sKKFslHFVkaCCWUBKd1CSbpFEeHOJpy2Wnn5wW5JfhGaAknZKS518QnV5u7oXfmhsekGbaqmPc0xjSY+gVlGkbW2if299N12Tf5aJQaN3nGVnlEZNeYCdQYh4gVajd8w2klZwaXV5pWEoyZK8Q2tEaWNofDUdqnjIeYdyxjhTp5+qmYOIb3dlrl1DYYu0g0ut21mxZzSenz56j4qlnJt1nHBhgNVRRkPhUl130LB9cHmVtaS8YIo3S5q6TX0//2ubopqxdq6QP7ZeocPOgiZCd5ySJ1qDCPXFf1hWw3lMfEdwq57KXGF6yaO/srBaOq17m2Z20VlsaLjGms6jGcWYmMS2U3xmZExRlDUojy1OrjOWUT5pnYwfASaAk3vSt4uAhjBtdFJQqq9th5wlw2J7bm6SKmqHxC5NezeCc8I41GatkVpteIGMTH6AkV9xfH2YlIlmN3CFjUVqspJxZRhZlZutTRJuwP9wxLqaeIR2VFxMi5hPbVrCTBBzeVBnfKKhRGw7pXm0dc0ehGxVW7tVqoZ4g0t+N0w4y5HuP2h2t0V7qYlndEVodsIpkXNkVptnWU5iwq6KZomNiquAtZo9n2thTVlyuORoL/hSdVAkv6ozYZ1hsmdFqHuLxXVeTGJkKq1eaFKjfgvetGVhQ41zei5Gj3rsEJWJxmeBAX0w9H1UZ3uBl0FAxGOtc2CpZX6DQXSgXUTfb17EOXR6VBijmGZmtHSrB6aIfMKmcaZwkYlypIOvcnybyrS125JicEVpWGaaZShJfMQda2xvhLB+kodxI1qXiIg4d52Zfoe+RFNyfaPM3oB8p41Vl7l0UME5OYrOFjlM37jL45O+X13OcMJ7ZnxDzBDHMU5JDIg/mszCMWonVfykdgF1PVp41Lmb2PVvQEMnf68y6ZZupDWSULn3Wqw7eVvGX56gl2GXtWGHmFW8oZNLhooigXWZmKCroJSGq5aKSc6mel+Ce4iGd4ZMYp+Fq2F0mZ6Rn4F2MX18ulpxZ3qZWGFsbZKYpphabGiHeXVml3hmnmqhp5moopZtjn5oeopVhY2LqIhpiaB6ro6Shn59cKKBAVhwg1BfeIqtiWNplIRum2GMj3hirGWglI+FpoB/aQaNjZxefn9kj6Hap1+keNGppltel4xMOnefXqF/f7oiQnNCqXqAjZupolNAdUmdbZKaTZ/HVnIgtKpr/2ObdarAwKKUSl7BnI/QV44nUGOcOoGhqs7HjIY4xpahZGKKSH13mZumfsmtaH2Yx6K8SXixp2VihLhIfXdpkVZbsEpke2uiqKaBQqS0lXJfdV6DnVVXfVi4k2CQy5aOd0B6VZm2aJqVmZZkikmZe4NgZ6ONvX+Pl3ukkpmDXzGHe4yffo52kn9raa1qacxpXkKAZIGKg51gm4ZgnqyHhXU4h1SJO5Egr4R9jElGhlJ7hXFnR9WCi0+4/1JFvqqbgCl8vx+bapWjSbSOZWbGsGuaq3c1q4tsT4mI1XpllTuPkbt1V0Set5qLfoCWmFCSZWGMlYSmhYFmZ5mFcHuWoVSkZG1bS2tajby6inaGlmZqzaZ2eD9fb4AtXn6BjJCCXkaBiAGHPjuLV2JhZXaTRp9flVJzgXlFPWuKf5OtXHGGeG6uIFm54imbtrCvmJEtnKXIkaGBb1VMXxxzubTN2yh0ZVWgoHpE4ldFuCtfmpvDn36tb4Bjon2wnqE7c3lZV0BgsESFycRrT8Z4VpiF1P9X5qszdjqB05K5f0NIjlEZSZn0da9PWaOcuInLYpdNrHZzOdIjcXhOm6p68EClkXKNq6yGokLIZyt7cnVwtIh7dJY+f0iDX4SSX8dNu9mkalmAYne0hn5xUoJeXoyYlEhkhmGknLb/UZGbjZSInHRwnZeYiIFRgq+Yr5miWGxSZKK8lNR6pn1zt2+gZoyOX3iDT+p1nqSdcbF6Ropr3dRynE14dTJ7VnqVibtzYZCIc5GdNHKDdZqwdnu4hZyOtWKUx0qCZ6xyrn09l59SgI/AeFY8x0E6jXB3tZBQkKyrmXeXbKaAb0d8dLeIeadktWWb0qdOfndis3CFfJRpinSlbVBRmqVopmIkk4W+l4PaanVld1RhflRsbWW0voerMlxJi9xtq5K0c3f/k5JCgHfcka6ToKh9Z4dceIlzcJRvhHScw4vktoh8abcBa5+YXouwm5iYxrN42plGhoh3n2qHmU9CUlN2qT6Ei5+xl21Ec41xtZBxcp7Ii3FvrJ6XramLb3iLxnh+kY8161yXn6etk16ZQ1qa0btZOoXKdqq9YX1rfYZegZXdmiVyoWl5coMydqabkaCebK1+wEyk2tYmzZKr1LGfiqKNPV4QLY7ZNbWUdFf/qc00xXe8QnjRU39Tb5iGflm0bparaHOwY7BTPECDe3BzSGG/aY6zidrTgHYJrUE1e12JhYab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eoK5dM7bq2OqJbG7eWGTu1ihL2au3rZlhcKCjluBnJOBNWxqW4Z9dH6RbYSDhmd+UFyV1nBMwW5uwKGVgal/koeGeVdvc2FzeFuOg6SsoKqJhHd1s1lUn1qZlTzBm6WBnJlVU324gGWSUDe8c2F0gY9hdWxKgYZwa05POY2CY6+ASHiMjKJgVXhhicmLgIpWgVsBoYdxVzfLlGK3oXiPoqGWFF+Df4Cyl/9Kk5t+nkaFkr2tdJyNtI9pxoWQpmKhg1WMhZG4hVKm059mYoe4kcFxadGwVCmfYaO5SNF1m6Kkikc7TGldZX2ge4XyiVOjWqWLfnSfOlmakXZra36GfCSIjrVjeo6qhn++eZlXW12PilvL0I3cPHdme36DgpJ2mbhyV2xow7hoX5FnhDNrxkBVVkllmZmKgoKlXbSPH9FgM8uVj6J1gpFujHt+csBpmY1naZ95ULhYJnB4mVtxVXIgYplje5Y6jVKOV/93asisqa5+PH9r1l2eUFyYmH1GVX2KcYgveK6tejjOdFGrYXm3kcGsdFBsuqSTc5JyvvCpZ1hrtodInqzDZnJGi0Keaf1QyqVQhmJ4lp2f5bt0Wb9QtJhuoVVXqDkjhHZtT2B+a0sxkGpPvJBnkziWsK2dV5ZiLH+gjyx60XRPz2mdhYBQF1atuEmtNWi8QsyDyqJPd3iwjUd8KWplU4+IAYxZfFV8hYuXfTFSX2esf2HMpp2xMS2kn3Ny1cGGomlwbX9jRZWoeIB1V6RjrXWombC5mV6oooRfhFaEy1CzvWd5YZtLif+dRZh0m4q6fMKnyme3alZHJHZXZGSOZ3PcdE9rgWA5l19pVWixkIxNnUxlrHKJwKuifTWUfoWhhq95qYJnx4+ct5yxRaOBWB2QeM90gmFfRZ6wYrG43Y+WaNCCo07Q1+zDY4U9g5lGjrCBo3mJKLWEmac2JnqOjKtwx1QBo7iOnXR6aIdEdKdswoW0lTFQKoKHeGuofaKoiLt9mKZnuHR/Vtxwkj5+jlJmWGKleVKdyW6YnnLLS5myrX5iX5lzcrZ8qJ5cS1GGc4+mAox9VaGyrLptdiRmmZiFKpicdWSFXI+0a5Zmi2y1RdSAhKGVlGaBU2p+tI++Vo6nbW8Brn2YqqidQlh8lJ6An0+3mZ61kZJNisCLfXdiaWiRsI1grpitb6KocYlvpzlLhX6ByDVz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d2vElqqsjoeqeo1EY6KyS5pnk3dLc55+dYOOh4GaknkxZbFne01JVLRCeyE3jLZwszctwG6fSpx+l32jlM+FlYkth1q7ZmG7uD5pcXZ9hYufgZqBVotPd0m5UEytjcsBjZRqzHJ/TIxGnaQupYtJg9SSrHtk0Y6xdaeNb6hpam91VYVqgJJWZLiAh4qHr3sBcJNjdrXCosE2gYSvf52GKoqkXsF3x6htgsA6W3KWj1lTvIzPZ5Kxim61hXmPjbp+YUwwuJ6+ipBWZI2VMDOidct4TKSDeXBkkVqLS1F5r6GJjIVSrFtZcXhqgZDWZGatRWDHjoiogDWyh9s/Uy+hnrl7n4JYYXivr4mFbrarlE2Ym8UtnDxAHnFUnWFyfGWDuc5Km07sLtCheIXKYjOYQc6AtrOEO+eLQK5iZ5NWW3yCa5yAt3JW/62JZcakXjuQwVBuUJZCLLEummOHSkNCl7dmU5JCiXVcXLFeW5Ozg0+Ueo2dYjfYWmCOyM1vH1+moI4yVK2EKquOd4cNjbByQsozlZqokKJjTkqUis2Ng25wgmvkr5p+z40qeUyTl4GQvIokd5Fek4SAuYSgi4tDdWV8WHvDiFJm0VqCdoIHWGl2qaONaYUBgHCVYWxL1JiuzG6aiG1udXJ8ckJtmIaeVm6TtqZZd7OlZEI6ZVt7Z5iKwcuFiaaGv4ZyXkWXeohJWn6wUo2adFp9cmiqooyj5HKxOa5Wd6O+ijuYcmGVUX6tn5WvkHZ8g1zHbIP/opyNe0yLa7duc8B0sI+Eq7aslZKRgLdkcih0cJVamiZqd1SPxDiXflmjY2ojnWatdJMfSnSLU1FskWyPTzutVGSgs1d5ZUxHt2bCgY+6R8KQhJ/Te9rPY4ZnJY5mMqKHW3WJ1Kt7jLhIh6uKuadEa3mgt9B6e2xcPV2hgpyBFHpwTMdUrHZorMdohU02hNKUaEx+iM+xKVEtYIFCqHaJefN2gI2Ljo2jsXpAII9apIGhVx6GeGyqplFg6qSkPHKcsI7/hY/VYM2CNLZunWQ8mUhk3W+nWYCTZbqkp4FaTFZUm4SmR48hkl90dHetlKB2kHDOWi6nxmqHQF17iKmPgXyOWYF0cGEjr5mGYNicAXuWdXJ6Q1ShnGOkcYmEf4l2XaNmc6TajJF6YJN0fl+GZWKIuWRV6oVxrXiFVz6a5mF/aINbk5mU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geqkbu6nenVnj6B5en9RV+m0AVx9a3eTiWVhuLdJNNCDbHdymJWCbYelliJondVpa15keP/Qf2eOW4pHiWiCrH19pEauulKZfcrDqYF4IJ14hI68qV5TD6pVdbWoerFQnOXSbpOPiWistu6Kh5fDj52QrWKGooJ+Tpj/Yaqxro0/rFe98CubdIFxXKlSe307gKlFWg+DT3WNsYW3eJJKZoChfLx5k4J1v2+CmGB3bJ9zHGaPkNNOVq6WSLQucqpOaDBwuDp3lq6Ovpene72GcC6VrURpp28/on5NYtVvoaGfoWd2hV3Rl7R7OBFMWF+IvphxurykbIdCr5qUd3WZeaKnvs6gorZrTmSNj2+FX6t+q6z/mn+mgJ5xdoiggnKSglZxg6uKomRuhERlmJlxU120T3nTiWXHe0d0flqdTFxhhGlDklpqeU54cXrPZzdVeoR+qIR7s1+ImXzFl0BXXoxXTEmCR2heZ9RehphZwLB5qZx6AaWvjG9sXGCohWB/f1+Nfo1iToKLZ7GlTrBgntO/Va94dm5spYOPrmufgJOpRzmIdbJWlONLP5xueNGjX35k1IyDjCegDSFFg4aLYqGRvXZHhX+bl2eUizwxUmqRRU94gF8vdb9iibFnOyF3bb1+uc1bx515nDk3kF1nka+kV4GEoZp2fFxojoNu0ZWfsKOXvMhxtnBrqmk/dJx2rcJrgXh7d22tc1muj0KpqYeNql2sd7mDZXo3N3J1lG6TrB1ZslywlAEwd4pmjJ+9i1JkVlGAW6dZTtGwkXyZdLBod8OxZWdTfUgroZvHxFqmbclkYm+Ll4yAOY2uw19zuyFlvHi3bYZxlaVpxFPKeqzsZ6T/hbq6cIZisrKZlZ6Ud1qTjJF2YqiHloi1jkjBGZC9M+h/ToEDS46OY62Ji0pzQ5tfXJO+e4YNiy2OWm6qIoRPbmGEmm+ZsL+imL1Fk192YH5ymDRmi1HLl6yIeZeDmJZkOaQ5rKGkX1KZn5Rzj6uHncKRfaGhno+BfZ15f4aWd7hWcH6BlYB4WXWLcX6nZbJ5bYeBo3BzrKBSao2mx4hAvnWPk25WFX1fZ3V/dYJGXKRPeHFnhFluZ7J0cnqoqRmonXm6dZKpmqV1YsGQk7aoSnKSUauyiP92y8RVipaDYId7r2eGrmNQqWVUaFqtbjhtqViZhcmk/7GAjYJ3sINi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R2+BnaqXPKt+gaeKoXuKcX/EtU6YkXGqklG8l4ypadlkcYZrf11AgU5NflqwVkZTVGWPZZhOvyNGkQFQiqWMv3WogE+fk3extaBVgI7/cHGComKLpmhIdnd9l0HIvHTMf4FthmFofVnGY5p0kW2vXVHFR2tNfYaGhI5Bf2N1p8KbXHFOkWmWn3dkSqJ3QJGba8fMfXx8m3WgoWVRXq15oWZcWYNDr2RnkjtYTUJ1ZYCflqhccJKGopMzgICf23zJeXqdh4t1m4aCXWeJmE23eplsGJOXVJh5wnJtOoBNeDg0fnNmr4luaIGAcqRjlquuWJImbYNNhFnBc3+PipJ5W3Jvum6Qa1Vh6re8ilqmYGdvtIPjlS92ultshnmCmII9oziPyUSxaZ9kpZZcgF5vsYCJZ6Znb3w8RXvBbmjYvDhGggGWQV+lJ1FtxYQ/iJJGTV1Ze5x5qkyxaGWKQ7a8nn+phmeEQrBuh252TLmtbKMBUm+quFeSfll0oHOLzyU4Rpkrh59fdIW7bJB/tISbd2a2mX1Jc1N2aI5fUHOdh6JoolKygEilyyxPitCLb7uSdI9kioiasm1Rgp84imCELXR/q5S7mampt5lzTlC81jGMhrSw3WJ0Z1c/j2KwW3uAQ1+2kr5hdEqU6HjbeqWDc2SMl19M0FpNmq6cvF+obYZHm3x0d1+qNtObXnjEoVphYnNgPUOIgasul4N/g0iGLqiKhHeTfKF7oYxifFeZDLt9mZCIbag5U2N0ZNinWZgvAYhvX9qyr4CVvEtVILGWnIytsm2M0pR4jW1GzZp5bi3LL6OsYH1SrZ6vr2tTmKCKNrc9gVTKtI2Ai4STiHWel6F/gGSLZYywP6Kgk5GUS2gWQqeBSIlSshpMV3RsclR7n2eojcCKRrN70kp1v23GTk1jYX9mUrpmck5qVoGNGXS1QIfD/5J1m6SFWE5KRbqtjGXWLH45qkklWHJRVoEyjGRrU112fkJjXROOjmpPSDVuh0SowzemlW9egXW6NQHbX21dOH2UaX2ieGh6gp6UjNaJhra6vTh2M4OH5KxiRbKJdzRzMW2QWZpqt7DHMD84qIZ1SRFSoKMkfENziiRi62SQ1y5yiXe3aym9IVRBaqExeI+JVo53fG2emHVLxIyUq35Oeyl+q4PGvBsmWj9o/2ufrkq4eVprZVNmR2thmyWLV8GZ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T5W6YrPnbYOSioCneYahhKCDM3JZjWWCXFVzk8enxEODjZNqtoF5r6l9hXCQTpl1XDu5okoBuIB3V3J7mo2KYqa4eWSKW7h+ZWuJhpOQcbF6ldSzVJNyq4FlpYc8kpGCJmpPwId1a1xjkX6Jx6l4jIOjdXGZm26+qX2/pYx8jtqXZnGpdKO/MW2LSIRAj8B6e08+i3SIrXPulaqziVXBWrRilWB6sy7BsXhsV16nmnZtWZM9lZhmbYGejHuG6Jt4WrjLZ3PVc6A9lNB/pMW/sXKzj0+dcQemeXSrhaJ6UmSmoIOdq4ZmDENqf1Rqg4Wdg2ihhMBmaXBfj2dgO5G1kTF5iaEtqJp+fCGgPmjBxcVGSYl7anLCeHBugYllZUSbQIpy/2ZyqnuXpnmgn2JpewF9W82ATcA3QFOPq8hopXxOYH5fpmJLrYVBYM1hblFIXn6XSXaJwY16UK+JOhN2gTangHtXh6qanza3tHlLVZE+SEVn6ZWWcG2OrF06MIZoiXa4fHN/d3dkbFabjGhgRpmYY6pio7W3j5iQbX+3gIJgnNPHscC3TY18eJdkqpViSp98ZFpFdKRfUqNIfYKVbXSHkY6b3a4Bi5Q9U5NifXW9aKSRro1uanhgg5ShbYBymqVhbD9wZFmeUVh/bDLOyIO5PKXChJWAZb6CPSGJZ3Bif6uGoThwaVJUh5FCrEiMnG9lSoZMupGNoEiB1WuOpEaZam2ZdLVypY9w1GxDb2BbVKRorXyHW4WWcHBXf4mjYWp5V5SPc6pdbJRjhGOccXSpi4iB1KhqU66krpR6ilvoUTxBenBbMJ2mKoCFkWSRbz92p3tkoFdep09jnc5zWZ1sbnCCeGB0eQF3ouA/b9ForH5dm5vZNDBnlaFjW0m3vk9ypINsyFt/ZoN8jVZ8g4laaHmFfGrCcIlyiY5ie5FIYlpHOHqYq01Mc16bboNnnk5KQrVsQ1d3fWOLi0GCdZ+0iGq1i75hkl9cuWuniHCclnx+c6GEinxVp25lVrF9a0xarq1ZVIx8Xp62eoO5sZ+XnaZOdqttVWx4AYzgZnRraVuHXpV8g3xFiYSAbkybc82toLtok4t6gp2esSFWipQInp54nZlBeZnKS5YYmV94TZZ7JmI0sLZtnpx2ukpDZV9hsVbMN1HBUyOXwkycqfSHXnFXink5g/+B10aBIzdWb7Mxwm9lZ1s9lr9UaYR5tpp/j0p3jcRaglqthb10f3VKwYl2W1pRWEGRbTFOikldlWxnf2Mib+aaYZOLi2VOkn2edJ94oKGpebJHY52Rm3CmpJJam0Z4RymDsphDem9+XnaTmlx+01hOc3l3Wml+tIuRmbqqbqqkUDiFhoOdfpG0bIWpd6iMsTKXWXB4wFtYf3NNwGNefqFYfKmXL3GeJ4BndGKKhp/XDGODnAGscHuuZ3uRbpetkHKoh2Jygnt1jm1zfJN9bYOZTHpDs6d+Z4OQqXaOg4N1k5aIl3STAZOscmh7iGSkjqttkHxgi5t4lndxb4uchYGggE5gOXlld5mWh2cwmcaFU5ywh2BWX4iamGeeho2SlIZtmHWPc5otf4N2e1Rsg1V8fl2Ranp7U3y3XbVbQkBumYOQuXq3bPJSZYddhGKCOTxkc3A5MpK+uHeJenxpq7JKrWqCh3PXlI+Qa35J/3VEh2Cak6iPmWBab8xnaqzJYZNbnBlzVppET1SSQmQnyXagYZdpi5iSejmqa7qFheKDgHJ4YDt7KmFwYVt1bkOBdZmUWqF/QI2dXod3Zhk/7/p3h5yTxuu4kpI+bE6BdniCkZCEl8CHQFTLe2BpvW5nfIF6Xm+pVJgosPhtQ0ohlB18oNHHprO2ljp6oakxs8cXi3KiyWRTaTXLYgmyVjEnrGNopE4gdtNNX7OhUT2lAa2z01w5ioJmR3GTlrG+bt+Gl2l0V4QHb41pbrpKhGmlTbeEJW1hcFOmG26E8nBqk6ONUIU2mseFg33/5JzRx7Pjr7J3fKRmsHS2kkn/c2mKc5GrE6GJV8qehMzs0X+CQ2ZoY3h9bJ7RXKWSbNVfd/Z9q0tio1N7mHTZb653dWWVlFnAZJYIfn++zFN+cETXNXWftMdTrWzCeakziUhaitW7nVq142tjt1/CVScBsEkyabV2jmRZj5zHxMBYnuNXvnZPUXynul3FDmFiqoiVgmVvna2khMKelZWOgaOeYNUogYmnwVp4dJk4hi2+bG5MXWnAOpx0WYeNb190iT2CkehmB6RqcoR9vCSRqn3mkl10pGGGaCHgk2lfRHshmxiNhrx0OpB5GqBMp6eLrUik1H57aNqrgJ97ilHVWW13/1AveGHzYm9+ggtBpRx0r5TM9oCfbjLHyYu/WbQ7hsDOhj7vcmi8Rn6ylFaBgJOKMmGoaJhceYqOTTVVTW5chp/wfY6fTWBmPVHaLx58dTYfjU9cq46IsUpflzfMYHB5iXmDhZ53VJwwMHuKv1toko16jJpJdkNo2ICni0V26KCDFnOApW0RmLCuf1A5Q0VHTLWMeZh3Mnp/qnmrPI2IrJJD25V3ZWGAXTKO3KWSZKimeJRkR2+Eclulg1qDgXpaqc+Wqv9jqY6PSXBYhnWkYIWE45BycpGFrjJuXq5pWW1tlGaT1IbaQ113T3GvpJqERMRzmYN7fKrAcmOkk7mHc2d0XGJphm+PxU8BeqVglKdzXtyPiGJtd7S9um1oZZo/rLbqfVppZGlxYHtXd3eNj86RvoNtc3KsnmJfmEdsWmiIhciIu06FX2t7dnp1sZ11W5HCrq+sg6mejF94haRvXk0svIaousK1hVMBo2ZumkSLArSZZ3SFZ2BGXZc5zIuko1t0o5l5g3awgHGbaJ1bb1+KUGSDn3pWS6axtTQ+qGJMgrCTfmNmT3lKtzVYimhQTnTMq4OBd19oXW24YXtZj4+GyqObqZ2al8tdfPi5PGOgb2iCQGCTa4NtfUtPKFjSJ2FSnWJjyGVxV+Qp2l+OlLpXULuSZzeENdlpNjVtGUa9hkpriDtWaWWAe66+LONEiLENXGCe2HGNaM+sh1NCrKhtobQns3RGVa+Qrsk/eYToTa+WuuKryImhWZ50z5GnAYOcaDDTWVctK8VGPp4tna43i1HeboOMGGllh5eSi3+U0Xidd1Zfm1OihIWejs9/b2NsdID/eoaef36ucqmCYnjudyh4f0qoYWCve244vYCFipKcXLOAoWere2GfkJRTrlSQnYlub4dksJ85VXRLaTKgiZeXsnZwG2xib45urqtQKIKfT3BtYXeGnE96MGpToFN5KaVCYZmQkWvOppKHoV5JW4HHQ2N3o8Ux5qrLyv+6iGu/e+ihfn97hblhf8xfbYW+qXjJ7jeKyyWVaq+jbnAUc6aEbZ6cjJrVeYWvtZqZX6VWRWylQpTkn2GWT5BWU2Wal5V9eDP0pVSx1E0teCBjXTp0rZ1GnsWZt+tGtlisZiu+t4mxk52Jk0iZpahgRIlwPJF0tLC9E3HUHMFrxm6CiXys/5OBjImCiqqT8HbGWp9zWIJhhFbBXlmcUK7mfXCUcJLLd06Oq7Q7Z5OVYHRa0kqinWhYfetXYnWnqeDU2yIwfGqcs0GVwaptcacmUqZqf25td4VzR1+zWWFaWGbAY5tqlm8/yqy7lpSHuL2RzaN+FZtgAXVjtsSfdFact5dxl3prlDVdyaCTi4l6Z9RscG6cXaVriLN1oVOBpI4jlw+Ii7KZSq+fkK7ZcMlomEqJNY6Ra1mQSMrDyEN8RsZSnlhxh4umeXgUhnVqlFVwgXFtKoJ7SYh8VqmlQkdsaVqYhXNqhtlXoHWmdb5ein9fj4CYXYVzMaASiIigxWUHe5k4tXWUjaLpxSjFt72rdZiAVXl0juD3XWd7k4i0ln+Lk1Je0E7nOrhtSS53/9WSizi7fo6ifXF0vTGJesRbO2qjoJEadGVgsa2VJpVuaMrSd6Wscj6jgClKjZWtXHtahjibnOeXnzzHrIm6kWPKZ8FZu348kD2QiX5v3IJmX6Z0exOMsZeB/wRog7LBaGiZoWstglx6Pa91cYvQnkqVmlhylmBhVkxbgZBdOX5krHdumjuLm1yfhnaUblCmi7C1lpt8PHaTXlp6DDRksVpzdMpcv2eSp8tWcV9/k6mWtXOUnk92llN9vr61eXDOnUeyqHlCc61Lnrm2oqF/aoOilpZSt3aDsgx3WnZxu9d+Z5BBb2GhhJaGd4ictYaMiaRznm6YhqScd4o7lXqFSsZaVq2eWoG/55F/8LNup3CwyYalWplSaXXKdYljbHylgGFelNaYWHh6oHa//4iBtUBoco+AgTA7dFh9zGejVFVCYD2mP5VWZ1qNWDyNVV/RkUZUU0qQKtSgx3qjRpBSe72yfICOxaajtDsoCKB/lqecwMebU/mAeuivlF6tgKQTdMv/xZrUcja2NZRdZ45coJyxeqjmaG5LybFMVKzse4keX5p6FCRcaHZueI51bce10rNuZ6trvpOYuXO6qrZ/i5mxd5iGjKeFk1dVbFNwjGQ1QtmufJpPVk65z66UcK9ikWQ8XEUBhpiJSZ14km2rPIGGnZNtRV+TvNNjj5NiSbh4g61dj41mYnBmhK9ykrq/Z52UQYJ+dV53ao5giVOofHOagbaOmNB5mm/Vs5V2CJZycL9BQXRGZJyXbK+kcEmBXXZsenAmiZDFkK5+fpR5kIUykrZdeqpHfZNRalebnHZ/bVMBmmCLhkd6h4uLl1YteHmcmXZYaGJ5qF1bs4WGhnpSfNWbeoCWoFSyq1eLwHpjcWd7hFpDtnjdcngxruhJeaSASXNtUlRojqVHjndyfNdxbnN9q1hvpNVnnaWgczGArYF8c5iAf2FWeWiTf4JuWpNnjLJYXFOBe6KGjy2MepdbgH5yolvZeIePS2aig5Stj45yP3e/n5thlmSGZwGBkFBGhTxOVWhXhXSFv7Osi3OLUqFXs2M5ebWZXoVncHdOiZ1fjHi2TXmAlV6A1JdtoLBxkoicd1RxlpM3jaV0jXXZi5lflys2a5c2cxiHbVdArGJEZ4Nzn8nOsFKFVJqK9rG7bXKtX5lnSMVUUIZxn7FQj2aU05hlRUfQQnh+h6mp1MGdRk2xiNdhRa+LgZdhiVzJfXaOWUOfesB5UX0/Sl9NpIt8bZFsp6iFnqBjk5z/j3NrapeKi8+PoaU7mHGEV6lqhlSQRZF5XOp3kcB+aWhWmpOAtOOes6B+cmBdknwNkUAfg6Redju6dGZ+Ur5zh7yMf0t9cVJlgFehk2hoXZG0XGObeWl4jQFnT3uEbXqgk3+UmHtduYqHi1CDunJcd1QxhmuUdtqXR42FM3u6mUpoumOXWr5/g3VzvptbnM44urYRqDi1MqOnS2t6eZFHgqSrTnFn07JcjnpsTPa8Z5IvZUjCfrmgrmOPbo98X761E5N8LWeR1UukiMBvvzvPQ9CkftaLTKyzp5mcaFyGgtKHuT0kt5qEhIEfyE5DFZ+xSpJ/zj3JkbqPhpQ9EYViaGlLAYXL26qXUoOFJjKMbY5YpWZit6iRpp6HoZdaYj2RtUSep4J0iIVDen7DRVesbYqhS712oHKZymp0clpjvWRyl6yahmGUZTiMbXati35/cX6Si6NupHRUclr/aFdyVZJyd1x2mIKfgUVrmXV+GSSTeoB/Ly9riVeKwWpZQ1dKoLl4ar54p4hGeop+vEJlUn9ss4Sym2JzeHeee2qfZF1n4WO7+AF6e3+Gf7LErpfSaFh3qap3n7VQw2kshWSAfmuIfW2KaWqhd3S92kcyT0hAgXqmNZCbbDSHI76CxzW7op+CooxeSYJ6c3BzhGZjco6ZyZCHhGNtZIKBFqd8a6d4OoRWj29+jU9ybmEomyJ9VkiDcIhFcKBBf1h0E3qxSYxwJmMZN6xyNrGqXLo3KazbaZJyHz5RASl/Y0mNOsWilsqqPryVo4yCMZuow5aVqEJjmrvVY0SXPEfoeGtdNmu3pV9ZfJbAe1JQSEaIRmNxws0/oNy/11R/uqxpIGhAvmjZST5otImVbGaqcXCzkJlausC1SpOdopd6h0XDeLCdZ55BS72dxGtXXLFwa1t7aX7/Zo+Gk8CHo6RVWXCYaIYwc7Krr4qOWI5wh3ObkYySs4V3cHB+nJytq5iRXpaTgXjYfHd1zkyWW4N2gnGJgYVokKKTiGZlhZ1fkm1yfJpz1XGBioSQYcR0rKB7TnWGqGR/kn2eZIehq1V5PHSIhnykqVGHsHh8f0ZmhU1dhZWVgnmJdbejkVV6TJl7fol2fY5hiWx2Z41GuWposndRm7iegoN+nXJ7dG91TE1KmYGZXIOvgoA9f6WAllv/wKR6YHWFZa9Rl2Z+ZI/EjG5FVWuSbfSagoKgc3KogD9YtHCbmH5507GbnnJ4RXh0q2qtTrCoh39nj4qNT7WlSY9mYXy0zWg+t69aml1ykIpgskWBXX6PAW1hiayQeGQhb6afdZWclaHMjXpZK3x7jqV0dihYaWWUZq0Oa6VuRbh0nG22UGmvlm55wmRrPYIgoXqIoq1wfX/ueGnbKG2vhn2bant/ypaib2meh59tT4adglaBi4lmzp2LUy2YpDdIhZFkU+K1H1R0sKN9gLKbn3OWHKp7paH/dLZ0kWKVqoV5j21UaYmPi4OWVdlkh4uRX4psZ3aTl61hjpyHhK9gp4F3SlN4pW+CiXWukFdyoKl3acWkRkJlcJeko5J7b4S7npp8omNQfdyNM3ZYTlbdOI9lqF0af7ZCUZW6im9/kpaQbZGnlvw8j7uQEVVHc66vVlxAm5C6hqShYaIqqkuZn0+gfHAolYl919WioV9dXp2thpx3O31zep0jbaBOrDGVQX+KZJZ9dKQv0JiweH5My5qZl7qATAG/zIcP05ZrZYo0up51gl5tEVeSU2ita1dXe8lppm+jYYYpbh91kJBpnG/AlJiEmXt2fWSSlmWUanlxpoCje4p9SH/IZJowm5xx0IEkSI1xtXOOO6iIypugxqmOc4Jia02MhkmXlF9ffpOWj6KFpnnMSmw8vYVoVZnPVX59w6xutor/uXF9W1gzjjeV02Z2aazjUHSmjiV8mXYZridYVCR4pJ3R91+Rh2+ar8i2HneVg064m12SwpfKWIKTul9FuXgte0niasG0y67LdEYfs8CALZNoM7WQpFf/TO49mxNDLJKoodFze9A6S6hkL49zqIt6ZcRubxHJdm887D9BV9sjcaa3pzSUUHZkZIzxslxRQnh+xYFmT4t45aZG2bSVGKyAfLhcWs6cb1+nvw2iZlmAQ19mJMmMP3mWFlZJ41OSUZG9gJyj7J9zemhUhZpz1Sw5K1RB0kq2p58WYyo7LYWD0cWvu1X/jHJmUHmvequRdIZ0QZ1de34te8WHir+zS29ZK3W5chiJe3aLbaOluJ8+w22roHSHqcKTFWX3QKGnSId/ZMJq5cGXdmxYYpZuoZl9Xp2JU0RquBGu/xDDdPZFsrapwnsQcLXgoo7pwYprV1e9sSy2Z3d8Wpa9bc58Wqmjmi+/s8lso5eiEm5Hu2GvpT5Zk5YhcGZCPERVMeqkW0Zwqc16U16CqUG9xkKhkJWzqsU/aWBOkkJ5elN5TY5wf2mUS3tikGyPn3i3YnTRZYBocmymeWl3VHdveLGGZ1xEds9ds+lxhsmMf0HEf8aIbFN/hUdvhF5IPoGRrZhdbJRDJkdkeolCh2pOP32fxrCdcjiAqNeNf1+odpP/gJdtcYxpfvZDbXFDiVusyDtkkE9gU6OlzkZoqnVZuF9tXI6EWlWvOI3AV714ap8lh4WrPM2FqHm3d3xSpRxwnK/GnsijiaKuiYeem6ycSGxNeAG1dYmQmyqnnGFpooqgiId5l6+IePuDTC6zqyVahY57mmSKm1V3U8RrbpqNaV+UbF6b5Tt8jH1ZiniKh5d5XJO2WkpZtbFaKDyGuX1Vc3Daz0+3dYyOa3WamH9vx6ailoqFjk6khYCBd4ZvpHtZn1l9fauGlHpvu6x2G5F/pMqZgnlle3u0AbO1zJjgOotBn4yxjIGUtTWmzy9kOZaDjJ6PgLeZbbOoXGq7t3SVdme3oZt2nHu31Z+J1yTQenJgYovwu2zQi9ZgJ5/hioQ6qZZ+FaKUt5hdrI6fZlV7dnM9gE+JnWAbuv51l0Yeq3eaP3aHhRmDwgmwyPOoY2nGhzfR9lSbgUq2e6RajaCXkIaMiTqWt7u/lgSjpW9LaY2Zs1KnvIknb2QYov9ebotr03KxpYmDtn+YbVB9fudWZUt4p3wsnRBRU1iGzaD4aRtU2ztGuuLVULFYi551ZyyVHdlFl5qGc42GY4D/kLhqQC+ae7aAUcPC0WGXXCqWSkp9mHRYkIlva3V2vI5u4F5meqejh8WYYqfekSukrYMYYICjybA8yIXMr4FzhEBU8D2JaHNqQ6zss6RoVXVTcJRmXqpJn4/13n2BAXGNj2FyR5FUsFdAl2+Nxn4dtH6YjmYmo27APj6xO5jIy4ZxeZKZpoHXdIlXd47Qz1uyh2NcuTCjgs6rTm2LeJmFbHiaYU+GdDlMaW4uZWKJRkikprlInZWDrrGsabSqdpmGg7OSa6JlxoGNVnFqevSLdXeGSbxfToSSNLF9ep2yfnl/WaH/WHqAjFZ8Q22YwIKhomaRS3egV3VDUo3wgXU5QHuntmkXiV2ylo2fabIZP6VPJnUTm3pby1fdi2yWU7p2rZKBplBImCGnu42GaGuBudeqjXZMfICFs3SuYVyorkgc25yTTWxouLRdenJ8HzSnKGu5am44rYcBPit+fDCPk1ucHrKzZq7MFzl3mz++MXlxaGc8h6Z9HoefqnsXdmhNX6yihk5H2KlwfZKSy5Rni8Fh9XIrrPFFenutmJ5pVDVXU7HAjbRCd2mRdZlueE6loZDGd66IxGZsj7OBiMyvaH6rJ1WxYhei1E6Mv6GRykaGf5y8bWxRUbukT4Z+aD3ZlW3Ago+YbI+NbrmOqj19azt5eViLtzdulneNfXhih1w6r3rPWrS0yIBqbNdia7fGbHCGnlWYcoGZanJPVZ6BU2tjrRCCep9+T45ooWotW6CV3MVaYEC1goFvTHqLAWlXyITBP6sSbj/UxWLGhVzNLTm8yUM3p6qOgH2CVkRuerSDyIChxnfT3FDBvHbbIF2HmmJckcTcSnvy2nb/IIe/doCBYS+yX5dWtZuMicOCgjt6ae6WhOOdnWh/I4sLGFAyo3Zqaj3SdhuBFYNvbpBqbmDXid5fa42thFbGZ6leVktYWMKdp6DzyFOdgUBW1ZVm9YN/tW+eidqX2IWfT4ZrKYGxj8+Ccqm7p1xjnHeNUKV/ioglRtRzfMCXuW15g4eOkH2b/6+PzaRtp3Wcc0tdzW9KR216uI2LaLyXbbFyvG6VnZeNcEiXVm9Ha3yNbyfUf3NckJRuLGxdn3grhFdwY357pXl+YW+GzYpma7zdaXdtkUe2g4fAg6WJZpSRZp9qhHt6XKxlZ2gtbWpxfXx2MqJ9j4SWprR8YrW4cSiBr2JYNLGAcY9WpJWSsk/oDuK1baBotCyLbqzgmJWBjL4cj1SexnFKe39aioV1WU994Zt0in+ikTaTqWKTUmR67YJ2ATNTgn3PjJSIbmN0GnURf2Rbv4x4QLaTQMpKuBmFr2eujn5CW4lgxtSTuXmCoBhomnemhG1aSE63g2+CqXMniYHSZZqSmGZdZHeElirLiuu8tVeSZG4ziymGkVZ1iXhRGZhMZ57GkbF5iZfPZ//BkN5nYz9ann41oka9UH5JnjKMqX42v4FisKCvxYK2leqgWNaOc4zbdsZnsBKPQDJgsKZSm0emfHFiHCCQ8i9dgpLMupB4kf+QWIq6dZCSoGU2k4R+roiacINvgoGXYp5ytYAiZGmITj5xk52popZFdiKZkJdloX5EcIMklJuvh6iWZ0YflHFCn6rHZ1Yyq8uUsKONTVV1D3KrbfeNeZlxilGbvH5lt6xvfIJioldEfYmdeYdxZI6ai5l0SGqMbpM+kXeklGh0ep10iodhmFJ6hWF7TZVWi5J2i39oe35kbY9/rGs4tYORgoShOHGMfKWQYalQX7aJc0+sdl96a2Vnpy+JQJllimKfknJYoHqHfFhkf4iSTWSLT357/116hmh1kEqyumFBTX9/VIpoU3Nyj7yNQaxvam+K0UmPmrCl/1aif4FlWYdma2FcaIuLYXZ5z6W0UuOwU2GGwJSl+6BPhFa/fWB5VoR05ad8qmhCeJ1xhxkyc5OocniDyaWOomt2Uku3aX10cmzJv5S1mKguU52TY4t/mAw/oIWNf4x8T59n/7eK4KGyro6tIk2Sm6mYt5G+fGdj7iV1fZ43iG2DhH7PYscaptygaIW+ZrxtPlSA3mWMhMV7aYY8KHiD3nhGn1SsvXd/W2SsqbWgX0eEe4uje1K8xoBijV1mZmy6qSnAcduJoG2mOpxPULCdg4HWjJWue4+Rbouxiz5pk1am5m1QpXAeclyeuGfgla65QoVGiqq9WSlnK0RyVCFsZZjIiXtvXqaFqGL8y5Nwi4C2XBtrLrGM5JWVoUVpPJ2GfH3GtH3noE67pE6Oc4l5VHW3nj2LiHekXV2jH8FowKZZtpFrsX+ChINnoYnehGAglrVtGqdAq7V4AZ1376esXqWpSDJ3ltE0NbDGwLgWlTRZqHqPn5h3i0NOZolrO6qjcWqLTcmWjIKhRH5IQWZ6X4xWip1nUUVmlGOASozykYqBSqfGWWqHhsFNrnLRcHwynuCF38gobrcwpZF6Mn+WgGzod2JUQGMBWH2IbXiegqaraICiS8uQgGljaH18fXbSvZJpdX2dar95mKCYRZCKpn0/pZJmMmLEr29yscmRjKaTUECBjnuXaZd9drChjYXll3PSo4agd2dhhJNefp2UmVE3ciFaYv+pW3mWVpxucJi7a319ibZOpmh+nH+VXXmdj0ZuhKKFi0SKV6ddsd2piGKXln5+bYNzezaNno5epZp5j2lWc4o0yV23qXKIxEtrYFKSeHBgY6qsk4u9r5B5YHavlW53bVFSoRt8UKeumsNghM5lll+cjJWAoHlIX3d5X6ONnm1wbnTMv2RttHt5W5i2TmujTb+z8ZzCm3qtTamhAaYpYc5Ecaq31IV/WX6Wl8CLxXlujpGAhSqYnXaJkY93dHxuXpBqWI1lkyRkeje0W3V1eJWxY7dnlpbLfHlGU1FccKyGy6rBBHdUcmpf1JFlt2mJPa5/h26hZ0SiwIatorDOfZK1VM6fZdKwxYs0O5J2Xk18M4PEoGIsVFd9plWNf5HK9VeNmINSkJtEllZ0NJ96dZr/Y2dNdoisVJJyfImAYL9+TSpaxYvYyHKYYIpej7R4xlWzOFaoimSjBKVlnVCvqricAYqOOkNPwnezd61rbGWBvVOKj3hsusBnUo5bQYbjUzPCbrlamL1Xo0QxO6q2ZiZ1dUqDcz/afYBsYZGig2dlUWutux1iKKZWczfKvSInm2tAbkjI94iEiqhSPGgVoAFtR1hve16xPXCQPqGDTEJzd0jSY0iAUbTwxmhnw4TCFSdgT2Wr/YF+j4daWAyJr1dncqSO75KFgVx4UpGx14tps16x8Gl4bC8ad91Ee2eodXO1lz0fOo+khUaQtOtZstaPoLeupL5RzkSc4WapRISijHY2fY+ZnGBZM3uAU6hDvsPeeomLlVeElGCHb6Cit414lrRSksSuibex6Uw0AZXTc8FfjreRlcNHikB7TKpOf6Ky0SRewWygoIXjpLxZU7OBeKiBSnePhohQgI96bsKGk6Pjc4FtPWOmnomPilSli25UfYSBjXWixLmyYYl9rY7NWJ/XmX/LqI/OoL5CNMR6qK6sMZullYygRq6nl0aAeIBVef98JmV+lb0hs1Axkc1NKOgW1MVkkE9vjG2ZcNBLwke68PjtkZ+XsmKjpoKOeyNHoDldnV1+Y8ZYTnCOdn9lodR/hXBpqzO6w5aeeqDUqVKgKGuKK5800Je5REebTz9nidNApZJVl8SisZWON2cyWI2ZU7UmS4G7vXetnnOYiJG3ZU5W3aVSiZAuh6fRfrJq0FdkaWdbgbqH/3Nur21iqEaSosmDmFKBdIQsbFjWiaZXQamBJ9SUda50S0iLg3ato7+ZtWHPcrs7oESjm3NrMk5luSY9Q4hWZXPJnpJtmaOxgYaEhXO6lWN/inucLkx2isxuqaImdoNBkKDLmHV91a2leeLQTynEkE2bFFqSjo2GigGqr8m0bpCAj3W6i0yKoqZyG3+5wY+SElqHuoyuaBFzYF+jaFGogh9sQIWGbV+gdqyzeVCatzRxTEW7XjJ0laFrYSartYlkxsJMoXSLmyq2jZhXWXTserOer2lxQXodtHSscmFvdGiWV7pqaIuzvWeckqpjpGFhlbF7Yi+ab4GcfaZZnjlrmGYBlJhNnqJOeLO5d3tEbWQ/kYBZq4uSgmhvWJiVVU+/R0+m9YCSbVmgm4DKWlVijHBjfEeIZV6ArpN4f5iEgGxdh9B3kaN+VaZZgY5igZRdqam6d69qiIzxjFJ1sXB//0tUUbCgk1OIaIS/pnxtuF1hqpSIiKRkakR/2XaApqh5lIKWoGhSjFs1bM+JdGedmJSfak9bcH5ER24oazCCh3hIsi2hmrKLUWTIfzuEfGZ1kmSBN8V2AoKdOmBRO329epqd5HqUS3Fwc318Sz2NaK6NfZ1ZmKFnkHaSWYqEi6umlHCKfWd0jI2Ic5Kr/2J5YIN6i6Fym2KBoKCQitOWp2uKnWxWaWtSdjiJcFGXkm53TY+BuZJ9dXh5oaJguWuxgImgP0degJ+Ee5loiZNjanNMkXnDgI+0k12OcodapHFUkIlxcHhLk495aJueSU+QW2+GRoREoXaOQaaccZLktnN8l6fVNZ5wt4lFWyf/OYYviETLipTEc+1rqt5fSWFTn8HNVpCAs2eMTn9dS0WSdUGbo4RQ0GaFp21+j5eMoF3FNnKgkX3W35+sU4V4ZcF7fXRWmDbLv6t8iIdRSdahnwdMPkOlaqTrinmaoKF4jjhNmCq3boNzkLF5rJFzm5paPbCRe6lVh2mPr8VzopPEUmF1Nz+So2ZdZZe/nZaPZGykWphdxY1BckedL7dVtmlzO62RpG6Xg3psp4lkQmKa/3BboqI8sj5KVoh4k3WJo22HfZFzlnNbSLGhh3h1tkJtc2+TdqdYXFZUYJirR1lyT5SlhISMmB0yTjzVYbKGajpkdFlpfW1VMaZovKFhYiVysjsckKtJiKJwBZ53tryBhXVionhtdS5gbKIoikhMuZeGmI2PWJU3g+BhX3mDfmJVco+tWNGKgAFwmZjcJXtXXcReak1MW5CHYuyk1HFXSHZfW0JJpL6pp0Tnm5t9VS9lQ3aVv4C5mSCCcEmeyUeKoZ9XuIR8dHpfybhXkjdfVctTlnprdXRxwFU4fVdmhq9kn5mgjpTlinhezCh+ioBsfdFiRmlvTHB+xX9pa3GSerRUz3yOo31aov+Ni3mqYXaaanTFu6OmdCqpkWhrT6lTQ9LKfUxje394UoJakHOFcCBdVpJ1sIiibpqMbWBkT2/CgZ2AUJ5il6nKg4VfY/qHgr7QblyFiYbArIpRa6hgjsF1wX6dpKRAx1R8cJl+042cnWd2ZTVchetksXWHy2d5ZV7/gWuYWnSRZGqnjE2ugW6ToO9v3KdQPZRmY0+iNKWMuVai6mZqUZqLpFOfdXqBpJBRiLeXg3Faj3RSr5OEiaS1Iyy+qnidm0yxTpaNRMKOl5+RbIBJmsFLx51+hdVMdJmkMGxtVmrEY4eClaNVoH2WT4qPaTyVfTdAvq+psY6MXj9Mp8hwZLhJcqGzi4KjH7xk2XNvWH9hqmpqlka9fGH/v9tJgWTFXq2RfHh/jduXOCusfU2Rrnh8hniTbWh8mmB/e1qCgJWHSohXrJCTAYVnim9Dl3ZjaI5wvXwdU55XOcBsm6pgmItqfXRatYPFu6N3U4OXka+5iZtNU5FRXnRojoV+s76fR3BmZFiepLfKrI/cdlBrP5Gea5SbkWx6kFKKcmpdgYSPoXZTo4WlaZ+WxJpgopaerRuXulhQvoEewoeOlpPHsW+QvwVcaWnsTZell6VwwT1IAX+Ot4p/fHtaJm7IzKiJt3R5e3TgnuFazB9YgqSM4F08RJHRnx5ldmHyLaAhdmRzP42OrrhpWPuGaoRne2RllrxindFbkyyFWpFPO9GhXmSKr0bQUUnKznfTaXlAjjqkWKjMh51nbDe3r2ImJ3lUKJKHn7h3lFeKfHxda1ZaHX9cAb2sbiKfnWE2kF2bWnu2yUSp5chzi5aBaFfBsZxdnHpgfCCkNtVGcMF5dlN2c0VEWspHc5Orj3e8ioNWUG1XjYO0mXxqaVGTfL6ficKHL52Rs1hdVWFnj8ytkWE6kLRqNpCqm3ebj2pMrohcpXKqboawhJ7TELTAa8iEU4H/tneExmi2NpNeqZW8Vqqdb3rL3UJDWLFYfztPrSbqb2aaiGaxcWe4d7dFioNbbLlKnXDPgbB9xbyIEjeof517UFt7bp5ygoAsIIdhSleYQFmRmEWnrWN6fLChSHRoUIOwj1KgdJWfhFV5yqTobZZ6mI1ulWJZdFx/mjlpjoxlOkx1O2+AoGWUg1VeVn2YcHC9h16OknGufnNxd2ZcanaRiHaPa2aaZl+bmlL/YJNNsteXfltzlZaykICNWLuHfH9aYIN0iXmMdWuGlFpWjW+DhXrO8oN1k6FgdYt9a5taaNyjmmNllMjSVnAhC4WEX2y4el4zfpKtSHE6uYLKrFeSv5lR91aRtaFXmyHdaZZryXe9vj5ffDpfPJGwVk4dxL5CvyRorHBiZGenbZxP/8A3cHZ6fVh+lHAmWbZ0mmeO8sNfU1qcFkzCI1Nhp7I0SMlzc1tMVlrJSJRxwWtsvmwBbHMwWL48Sa+uF8NioXIn2bKvlVKif4Pw4HCHX6G+kG6qPozjiSaFpbWkYWGSZYSptlt/W+e3e6pSh7o5RDzDfpqAXr3btEALh91ibNFL2IN9uJZVyo1t3tdFvLp005p16WmIP1zWkKOnXlxFc9CGmvFrU4esiIZ6gnC7aKZAOHL2qHNtg62ulKqEnUx+pe37o3NFjEyFe4vFqoz/PsJ1TYuvnDgOdXNtZ4uDX7hbtEOvqmdneEGKqIhsq05fueSsnHmGPqBjmn1zeWoiZouubGHZby6Yc6qQuF5+Y2+1Z599ToeKY7a9cFelhnlono0ydG+IgpiHQ6nb0byQZSePY4tzez1mq3+rzXVJooOOqUbTdUJYWUONmuiEc3ABX6Cue59jc1iAX32mfnNOkHJthW6eYGpuhphkp6qGqGF5s3WHd3KBR3x+nJawj2tOerqAg5RoYXJOgkyFameuhZ19iXmKdVyWccFQrKFicFlyeURDX4xyfGc9n592m26CpHp4lIU2WVZ9ZIuTbKuIn3GioaZ3a4R0f4X/j5F9bYGEjIORgjJ4rMSIeISUbh1hZ4SwjLV+kpuetcc+fJ2Mgm+ZgFZ7aIqNZWhacI1hd3Z/anWRUmyQb3CHfphdZJWOo9lzCJBve62YrZOTYXeGR7Z/q5GGZpVdRK5xbW9Q0XCnXpqkkblsbaZijnp6c3h5lK2Yg6rEhmGCeMTQhY5b2JM3hnh0jYOLiXPDLVxyZIeHmICZbo1Zs2ash6VlgoKcdMGZsIiBV66liDpmsWlJpzljM49oPnOX1o+yYZpaKVSmoq1whE6FeqhSVopPAV17r4d63sOQPsCDXmCKm1cpQYp30IqDglelmJGeUG1txbBnam18wnBRf49hX4SNeICKOpGQOcahgpBqpJx6TZ5qt4xkUXWrkV7BjGVwd5GmYH1xg25xhUB9f5BxrofGTG3DtLihim4BXlmItc9xjLmH0YaGiHBqhUFSzmVjomxnhlyoh3qIcpa5lTKEaZOGfTmAusJTvU3m73TvXcJnnRV0uVpeldlxO4++UITIlLZPoI9gsV8yr16CgaJbnFlO+jFinadHCHG53GM0dnazgZh9+DBqo0aoUMSpl6a6jNWbiVKnkO26RFfKAVbIhIJetIudlmLVcrf2WX2mWqgavTessVuZS4lPQJeOglNpzl2fW2JgY9qvp1+ospuesQV0e3OIXX9PdHyMJmZBnR+gjHlITzaCtM+Cb6idj31ptq2HMVt2c0ycX39bRnmuK7ZndmigoP91Yqd0t6RrXm56rkRwk5Nfj6eFgI9Of5qHZ6SipMQ/fIdyuI0UUUhyVGO5fbxMfZezo3JxWYZgvYZyblhReYCLPGdysNlpkDhvrmlqTqW3nW1onauWmcGKjqF9cGSCSbFDtnVvp1/EXnmIZieHYGMZs5WdV6t9fH9PeAq2rYF3vGhqYG+zXHqDYGmPS0d9xpCpfmumPkZoo1GpjXSEnzki0P+VmmJZanhjmpLkYY6KpJ6tk7FpnVVMlKCzWZaZhwai1at4yWVFNG/MmTuENXieWztoX4hG2TLHoq2caelXhY7mKP9CTz2XbcrYvYaIc35G1nFMqdZoTHiC2I6dbBXixtFgt2Z8pqN7VimxTngjnWA3t2Cwjy9SNHONwawmoaincGtMLsdDTYRxbmh3uqFXwGZQhktbTlOiYZZih41LWGZnRF/Hes9+ii+Ocm9IenCmXmaOeHdCbQGBkHSij49uhXiMrIB0pkuOTE04cE99YE59b5OqrF+AqJd4X3hVfY9kooyPdYSAMoW4XqmUZq16u1hgaEJ+i5qyYHOKn1R3j1ypin6gjoWuWWqic7yEfTWQuXmXdodBcXB5U3mxYoSbjatrU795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mzeVV2yyldmUXIqAbq11eUxWpY+beEO4jy+gclpofFa3r7Q1nmiSc1zSsIKvuNIBhm9TtblGcjWScUpzVHKkY256VyqtUmN6UbksZURQq7Z2n4eELoWqlUuWl8uQV0aoWWieHJZUb4PwblgvjWhDhZx3XXmYj7WEfzxbKIWiWryiXH+Ee6aKnpiOPF58SJt0q6G+XYRgfmI5UXdTbZFnaLK6c6KcbPGIm0BxyIxLAZrDbT10qGqEp3JixFBsk7Ci7JOdortpyGxwqsWvaqRT/Jdmkjc5nD7fh9hqluudf2ikZRmjjIawbodR1Iyjj8NgeoM/XmGbqVxqYKqAJ1aMP5ad015tmqs/hnuARGiFh5dlkHbJNqnOlXR+jGGfYJpWaUqBb6SriJecNQHKt9+ut6B3smJyfWyqTJWbW6GPY1SSYFaaNlSxm357qZA2e5W2KUeMZY2elV1zhV9wWJGk05+UrJSEW1Z+b66uYCKEP53Cd2GLR1WCt1gmq59PzZiTq4JWgFWIUGeLTgGDiWy3ko2IdKgZJX1Ob66RlXChMb1dkKrDiXxuKqmJLIhmbJuZgqyX/rmmplaTSFlNvcY3pKxOmmdDcs83osJgc4xcV8B4jGoCmHU3fHGCt7JFb2Jhh/58fpRasCU4cIGoaLROa0t7gUVFXXhke5tNg2y7aWKUoF2KQJiDint+IcNXkIRxIYZMes9PjmWDv6RfoaVtb4uOYHKmST67fLeBa5NmyD64REiehWWY/z/GXp97gp4WXF6NmHNxfMeTyK95n6W+e44zes+Of4W5i0hno4tqnslkQJm/Y6mgs2SGm4qIzmZHRaN3UkWHjkygpW9xXN2wLn9nYSiHlkhx0laUuXt8LshtSZEjTH5+RAYhWj4pT36vnA1lg5euQK/ri7KGnEiqPtNI02xaa1Ez0DGqNoU30nl2gmTxlRtvm400Q42kl5uCtLbEpEjX1kjpsKZ7iHdOxmB+zP9oemav3k+xV8GPeIS+lYqChaHNVmCLpcJvb5/JcIRWTVWMQj6IrMKRcDF5YYFtjWU/RFeMplSicHZvSlmyfrjsuJ1WUI1wzGJNhsWXZFR+QpNJmEiclJfLSYFVSZiCk0ekN1jMezjBPrnQr5hrY2DTZbF6qXpuk6//jGiWUqzQuItowrBoZZB6eX1qh3CJhzo+bnk+xmdPXolma5jY43Fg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kLdxWNFkMFqPjYmYdWF1YnRzbXCGmIl0bZWBoh+AjZ67eG6JWFNf/12CfIqRrZ6piJ2KT289iI3Tc4p/3lCAv3Vdioh4dIR3syBra047b0GKtnWYfn2IfmVTfkV5SZY6WZmCezNtnAyCgImZzYY+bHeLmqlto4FXT3P/h4hmxpK6bmZEqi+CQnw8hFJphWmmkkhycKV/rCloU3F+VKaIgb28jJw6eGQpi0pWhziEV4dxNYw/iMCYZWlc07FOdbYmUz+AZTWFrJGUo3/eg51/tZeUa63EpVaWtK6FbYKlmFSiNnEtg415PoFlgnFXN9GqUp1luXi1bZqiiV+YdYSbermPXEee/yVmUHu+urKIU12atXpqIsOHjik3MUI7fvhTbbNtT558zoPDgUwvn52gWnkxT0esYLeTgFsebWp6j5xUiJmOt5dv0oxHbHV2NdPf0HxEH1xPDJSSlpxVoJPMVbqglYCAiaVirliCq1NygaaKgLtmkn9nlsGNPF1jpYuOslh5AVxeaI9HSoapk2WNb3F5upWDV5tqnn9IhoNtn3ZIZ1hHqn6zk3ZTYI+BfnS5Up6IWalPP25do5BYLXDDsrN2WHqNaHRukX+VVV6kokRoUFuUtbzjUmWngHZ5eKyF1Wafby1bblKGiW1ot3w5ZKi6gWqGrViOTY2Lbp9gSIGeoDx7hUyBV8Zer6BshqV8NIaaZ3pFdMaxZLNGd2R9/49OdZOCzXdbl2WFhoeBLo2Hk4K/UX5Yc75Synx4cHJCh6SgqINdX6GVm5+Oj6uBhV1ernd2uBdrjKK9k2aUbEmCiFGll+JQjJuh65Myhs/Fb42GSfpBr7ZSNT+G73edW0rLVW6OfotplNODZKFycX1Uj5/oWV1+TGpiO19We6ZiVJatUEqGPUBwr5BpS2R7xJ4BfjBhfoZNWLKHhp6Z2qURW2WspZyAfi1/eqRha+CALYoWZUaE3DTmUKh7TYBsmEBfcXx3M2piOIhqmLt1l3ZJb22Tr4o7inJLfed2bmBZd9eVmF++fat+ioN7hmuRAYyldU1jeHisL2VnlG+MvdJzc4lqiXyGdkparG+JTnRubZNQdDOicVF9apZsUXNnmtFrcmqAQ0+EkWq7ocFplrZsaZCkr0V6fZWge1V3i1q6hlh3IEmPgHJqOK/bjzOGYqp7dthecbRybmuRVxVmkL9sNEcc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joNTvaVessWxmjtvlXxke4vGicSgiT26lJBCsz5Lg2l0Ykura6UymH2qpzu/qWCBlpVWn6dnon32OwGenH6CC16HUW99hpywfMp8voKsaZOZh8KolpCMcmSGQH9babF0dYKCPQGQ1I6VhaSTeJeHi5U4RmhveqRscZR2tZ6vd2Jfh2hea4CcqranbpBOmKBSkpCWmVFTioeto7JQrWaFW2aHnL5jo5eGtnRSoJd2h143mVxNkJNFt7GOo2R4aoRtZEe4vqVtgJIuTo+NiMJBcKOwfpzRWoKL4m1iflpuZaCnd6qrX6Zee2wjjE1yG15lnCY9pcmgtYRckXBLgpekR1zVY0PFS6aRX2V2bYt7qknCfX65QGBKvFN/uIPSf5m4UJmGNWViZW17pqyjhGxvfMS/h5edXmJfdJd6NEZlptRhzf+RX3hmhFWHYqdhjlw4QlpkR4qypHXoUo+GcyaTlJS5cKuoY3V0VDlWTISAiBpZgm9LUI56uJqsttJKZq+fcXVHaUyDiyA2WeJqdVFcNZqcyF1tcrtbMKxDclaYhkB0/9R7ejB5emlQa5GRc39PlG7UqXyO5U1jrMxhdrell6RzI2BznY95hmWHuqNremOCSp/KuKhveylugkfAYaBkUo6EnKt8XWmcnUw3b2FFxX8Ovp/IgoCcNoCSeZNqXk1zbV9gk4SEY1CDjKB7lYhFisJtsa6JeW690Gx+gI+zgXW3fLKPN3VniG+PdXaFO2yIenCFcnipsVx+d4ahaZB4qZRjpqtbYD12/2tnjXhaaFnN2FKicWZxSG/JZkaMgpOLk51QUoND/45tglewv5IXhmCkTpuwV2JvJ0lymYFy6We2bb51WWV3ioCidkOScI2MfX9YXqRCg3KpsWJoQEdhooE/lIqWXcyMd3WUymFsULiUjI1tdY91qUelf4NUZs2ryZpxnYWXzk1ZXoyV8Kf/KZs2aaWAfFihk4xWjIovflxfglhucrjkSHjMbG2id0CfC6sTPKd5g3BrhdV6RGHveB2VfDvNgm+DfGRwgoZksjR9hndek7Nioo5wo6hFxkE6j39VisWjWo6uZJ6FddcrokKejJmiV0Z7qnVbkxdus22e15iOVmjWsRaKM4ZcgDemoJCIaLCjbnBusK2miYiYc2l2qnWzXoVIno9zjZvIiGdzeT83lZJ8or61nkd7kWBcW6NU2H2BZ0HMooOSiItkeEVOsJGzcU/SoriJmmN9eY2Ofb3phlabx4ykyYbXqGHPm4xgeLy3VpskoYJihP+YiTApR7ZFg29c02hwdp+JwtJTaSJlN8x5Po9qrnqh3jwZUtOxkkFfpplHaoTHnGinmUvWdDBzjVyDw2wQllUHx5VsfIApwUq9mqURy56ye6g1Y5+dmCFAnciGOBedj7lOawEzNJTFnjDGXU5FpE+Sm3aEglyYKJlqQ7w+V7kUxkZ2mgmZQpiv3VSrpr1ej40qezVYtapGtY4mfbV4/1BtI5x9M59RjceVAmZKx+U9hDJZxFpSD3bVJxyxXyJQnr1TdVdUXKJycmrmERF30kJFb6CG516UG1B1ZjqE77+3un3viHuexn6GnFNi0DdQ0I3CWE6pv8dVblRkSdRunE2hOGl0d3eHzpdEvlF5ftYbULlDaYyjjaXHwxeEtU6gfW0VRnmhivpow23Ck6BWTVe9qGjVMp1Y1bTBjEWQX72gMYWChKpwTnp02VaRhXQ7co+LkX5qpL+HVm9bJwFzKZ4Vbmw6d6d0ux9+674eloAsTjU2EEKZj4iHqVY/N4ibg2pnbmSDh56kmpuTr+4ScFhmOYGCJ/9kipvETod6lnmcK1FwzVRznrBcjn/iLsirUnVsobaDo26HQXWycmqIKJReVnWArabcqaVRkGOWhURXTrC2tz64RF+CXLVNh7qYisGpco13py0xbpeKmYcvmyCWR35fXG+Fnnp4wCePNWus2KRMw6mFJkdcdWNbnJNExJwypWuwQ2EVf1GzHbZZ4G9u1xShe0ChPlpATWGUPdPPOp8belDFuWx1qKperVO8d7BioYCHHnxRb1rPaNs21Vqa4IyEiFBwdmGQJ4d2bnNZVrBpbp5vO7tTnmOWotZ5pos0qs9lg3eI/5myHDa0j7dhSKqwVonRg2WYcXdekoh7VGKMy1fRa4l/KQly0M9yO1aTZ6l6i21WOZCJn3eYjZJ4VIS4NE4BMqBwU3iIdFeWl0aPmUd7aamma/Sdj5yr1zhwXISjoliheoiGjntujbLJo7prVLhr52B5lIxmfXfhRUdEUS+yWaqAjX9QltaZdr/GXZyfopt9uWpubGOqVoWJeWd/ml2Xb2mNxWiRapcbX5Nxp1ovZ58Bg5lfaK+Gb0mZkYe634jFZZa4UFNnkop2tKBisplGZ1yAYJt6hn6MaWZNd67Kr6U7Y3agV3SaJlIVvy14XSo2gJ+Dh2Q/nLZKl6J8Q62IVLKSpGzDi512tY2DPZOUkZixhZZEyr+8Ydp+b52rTjCtfXS7upDCm2yBR5FtdUx5oKSHa2RGx2RboFZpcodXlX+PcH49d0O3Xp+4OkyJ8D+ld6ESn2m2Ob1kgz9lOnDOSricX2wnhn+XhmuWhLpYhrVQop9xp6becDllUV49sWN/YJV/q/+0jSBkoD4mjKJDlGyYp5ryjz4SeVtwl66MjoVrlWRnkWiMkqRGbFJlcGuMQG9IorKTh32IRJSGbJNOmWqbk1iYWVdLmn+smbuJaIqJXa2JVEvAi1iETZqhKG15n0CWfltwZpCUYG1anZ5nAVFlp2Z3YJ+/pmWHi5t5fGFnoWeCIriIjTp4jXrTXH5ln2RxlJdnslKaV4VUe29msomKImeha3xndX56T6CEVoc513qwWY9nm5BmyneJUHONdZd6lFZRckGSf7JxkYFzuH9PgWaPelyStmaNiLhRYINTcs9nhF6iaZdiVJtxq5F1ZbF+g3l4cqg0sP+Ir2Zwh4Fzsm2DkKaKlbBUhYJueoSDa5OFULNnc1yaYqiriDu3ehWj0rJhS6Nn26aPf15KXzik4lprd4ZFg8Pvo7HQ1YV1flmnSdmTVXE9g4acVGtXSXfco8E+eFShQoRzjrC0dXOju1toQslpkrCAdkVtmymyP719faOMkV5Fa71BAVGzU2OGqoyVmxROeYJwvF16l81jdFaRS3apj4RvkYGmsHRna02Cx5B+uV+vamGIm1R0mrKAgmSQipHCW7NaVoNhj25rIqSPhmFKa3Gal7xrjXtAgH28crprgadvrGRldpuBcJwBVIQ5HYd3a6pzcWlhnVqTVGZgepN8b6OEiaFKqF5Zf3t5hSyRY2eOcKihVZOJU0qKpmp4SoK1imfhei+ETZaTim16Nnasl01kQXqZaoJwTnp4rEGFapaCUIFobH53ZIh9NICgjWGGY5+KjHuFd+gBpHlgT4Q/W4xjnradjnego1eei3p5aLwzbYNogXSZj7Kto5FooIGEiHeNuoChf2xnlaWFha1ffJGcmZ1sZ29+lVaFVWC2SGl9XaFsOW1pcG1iXH+RnH2Df496JZyAfEc1q43KinOef6oyUHZcinuMilRvp5yBWJlSZ4uXjKhlXol1f0dtgc2GdnOIkLKCaGRxi3+VMpRik0KTuIOMlFxvdzOPd2p4YGBWcZ2TdE9Otj5zkl2taGKYTnSJAWONgoancKan0oFmmYb1qX6dkZt/dEdxWWV8hbR8mm6TgFekTXdclntpzr6gmHRpVW1OjHBrmJX/qotakpBUayZIhGFOclqHp3uEdYiIVbhsoNyMpVCDcXuWXJJ6C6EytZ9ySmOBSWOCdZaIuEhffH+KjlGngIZqcJ2TWbx6Y+VW027Ba1lkvpyvd32NWW14eqG7Rqhzm4h7PkSAU7NmgGWIsG6VOjWFqcaNm4BPunVQgXhibWKMgYrYt449dcaKf6BdpMqcSnwdc4n/olNYdU4mNonorjWej4Q0lVeky5xgZXF/7M95bF0PVIOGSleZq8hj3h9IaFRyK0FIeMPYbnyJh3WDnUmdjleXm7GwPJ51mqxbjf+pSWyRdY+0l458THaUrk+OmEPNb5avmZbRnFlyOmJYjOBXmuppiYWn406WZLFrMlmJbaA8lGprXXyDqY5ZonigZWSIqMqiqId3i2+ZZ4CUplWiimlzmXGfUHvSu3rfUYheobmHPSiwaap5nlGKoTF3fF6caH55qLwkrHDewWewcwGC2JbHWYOXj4iRDJpTm449dGOPtTyJpqqoLUFigZ2UcZLTTT1zpYyIi7uHeJuhy7Z0stW/bTahbz+pVqR+nad6JcFjRWxDnaZVkinR5Ii5V7jrrcriUW9dQnSu/Khmt3d8em/MLX2Igaugm4dylH5like6sX1LYelUMUmYb2xmy5ZUTtKGZcl4cyZ+gnpNbny1V89iPFlLn5Mx8kR/iF2XsKSey5BkVq5ldXTbRl5/J9WlzKAox/8pjxw+gEuaEydmHZVEo1aY3FByQi2cTlSa03uXycxugWCUOmoaRHGcpLmQl8eyfGCbck4st6hls7FXPmRku1V0hQNcojVej54NmvZ6VmyYUB9djs84aUZhUrxniV+CWwtxaxx4KZJsa4qOfpR6tFmG2HOYpGlhqljfVPNvqhZhZG+7c3FynZOJIXiQWkb0nz9IKSgtW0GlpmtOYPCX4S2L/1DTYTWynlZNuLbHpIhWmI7RaK5FXW5v3ChniVePdoBwhu99p69dPio2azyik3aKQrGuiDK9Ut6EcIyeeL3TVntWsVYHm1jOP7JSeawBjc1JXly/hMls4+dXcdRQM2aEw1x5PDBoZSQ6gZ8sT9CobX5kjWN8+56DbIWXrJdEz2+vhPU3tT2bZlqEcI7fgJ/Km3lArFCuKXbEvT6NVY2JbKtcjEZsRXhGcV2yqk23nWJIqYbix4SfpENTdYqYsV9vym+EzVJqko+4tbUBXJdQaqtGSId7rXpUW8SdS4Z4lKg/gnZkjL2LjYqvWY+XuIspv2V4PmBycT5yWmCGiaugitykdl6toGedg6bDS5pabZdISUZhkHJn7VSo5aZ9tYm2qaS3m2+OjHFXWTZsg4iri3yWlpVlumR4a6BqsIW7y3bAYonZyqS1cqlpliCpvWiYfKZ/oI9SkXc+gp6hX0lxc6+DdcFBV1hviHFxQ5j/hF9sr0Fpa5KZdaNuW29I7Hlnt2RuiXZwfXWpazp0ebtv4UqaWnF8eV6EspF6dDdqj3B6MoBBcGJ6WSWci56Ua9KPWMKjh2alebw6f1ODMJFIQLyQeXY8qZZUk167La9uZQiAXniks7mVfDBVrdgFoXmkh6iPpWc5X2IBitODdWJbZJ+KIJ6LSKRdXTYyp6ZDT7CHuJhKO0V2RmqnQoZifYp2WmUyYTJTl6LXWSpl6+uS1r9ciyRzkKAvNcFIk2o2ll6PfWu4k3lRdrCNTJm4xHR8xSTCY3VvhWxG5sx4xZ5uwYCkGm2Li1mKXImSaQqmz2ahcp5vbiY7hIO2/226jocvsNRRXlmpuIJ+5WXBipC5X0dipcgUgn6FwIJ6oNZorEiKmpqFHYaQ+cCOhHJ6cZJ9+KyNvbifuIsyoIOhb0tcRGSLeKxZp0NLbZttyIHjqkqUm8ZxWm22UMdpjIB3s42KpJx9krdoRXrGmJ+LaYfhUo+BeoGRASFIan+7SGWsjmeZglGFYGsbsbG/vmM2V2l+uN2QwCl3j4NmaSJ/qq6IQ5xSgn9zdWjAU3+Wd2CGYkGGwKh4jyijOxJRgn5UNKp5XJdbUoF0bnuAkrdwkbdPQ6K7k3qxW4RDemxPYUx9mGh4LmWVUkQ+l1l9gGn/r71YiYzDmlN9iWeryqaTeH6T046vy2NtdmJZY76MjICifIzXdY5LVE+qQVRMr9zPW5SFlJxhdlF0WXW8f3e1SZuooqBhvW1yq11GjqBBfz2GTYf/j2Gmt7CRlb4inG68urt+kZKhp4uXl398noB1saO4wZNmHNSsgXu7TZWmmMK0ryeWa36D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]==],
    b = [==[nXjEsUjJpInX1vf/n2qduk7Zc+ndpThamL0IsKmmnExqvznbkFmRlg1HuSn9s8otl1uNqxhX6cj+olzxiuqDjtkCm10lie3bndxNs2jKjlidsZoy9+rcqX2Hcffrm27ZclepqvvEq2kMvBfAp9fp//kfnJrugTibpajTnLiBzWiNk3nwrykZu3swl6rYuujggOjElD6ngTvYjDoPhoe3mSr1rmludCngtouvkAzYmMq21nxZp5qYpR66nnmksv/keHcgcydhfkjYdakScvhncoesbnd9f4dxaQdadEbAhkbVbTfMd5fQhaZve5eRcYcigsd9dkjmZRdBgZYjhbZ3anejoAbFdZaBYlebdreaitc8bshLZGcib7ZujOiKbEaebjgoaIcGd5aMU+hCfpbNXSgydddNcofScgc4c+dzaFaegNe6cRYxb9hPdCifeugrfGeqbugahlcAiDetaMfkdEhDfWaKd5hVaSbidLdPbueScrbldUaWeIb4gyeZfhgEerb2eAfbfDgie0fmc6e9jpiXiWi4f+eEf5c8j3cfb7d+hMfphMdBdJevahg1dXi8cde9d4f6flf5ekgDfYjpcMfGfOeBjrfRemdhjrc6gAi/kkisfThxjVgTf6j/gEcnhmfReNg1dbgFbdgVhpjijWh8hbdehFfqjQbMiFeNcveYhlhwiQhHhZioiGfSjDepiUdmhJqRhxf9fmZ4hZkBadb8aHeAiYgKgChKeXgWe6jRdjk7dVehkudjdqg5dEjcg5sbjxrxLLrTcogBobJCY1mDoDPjQobPcKR/eMYSYnVFbnTjoFWiKtT5PjZaTTQ+aGH6SHf0sVa/VdghbHxAaugFg3ZyjDXxdTt2KHm4g1azeZpMg2cO5mABcu]==] },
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
