-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the cat persona (llm/personas/cat.lua).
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
  { name = "Small", gen = 2, h = 128, epochs = 260, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008891129,0.0003706861},
    ss = {0.02323978,0.01873753,0.01738438,0.01373245,0.01562274,0.01245726,
     0.02049433,0.0223247,0.02102403,0.02281851,0.0204629,0.01826627,
     0.01803444,0.01737609,0.0229017,0.02489702,0.02334553,0.01830838,
     0.02533842,0.02924753,0.01530404,0.02469803,0.02143124,0.02196114,
     0.02541034,0.02918924,0.02083196,0.02782802,0.02153234,0.02463161,
     0.02120249,0.02460686,0.01942935,0.02429035,0.02399095,0.02129076,
     0.02779768,0.02013127,0.02113668,0.03087457,0.03062799,0.02203589,
     0.02267489,0.02747246,0.02109761,0.02145276,0.02255474,0.01639112,
     0.02907222,0.02391776,0.01954907,0.01766384,0.02226496,0.01507109,
     0.02255967,0.01822163,0.01504954,0.02311955,0.01636028,0.01547607,
     0.0252131,0.02842092,0.01953999,0.02070242,0.02316653,0.01787304,
     0.02069109,0.02417868,0.01668368,0.02099522,0.01833804,0.01754256,
     0.01869173,0.01851406,0.0178162,0.0258876,0.02385225,0.02026057,
     0.02316211,0.01541875,0.01945238,0.02127453,0.0227121,0.01929052,
     0.02070246,0.02393497,0.01844905,0.02189545,0.02002325,0.02238399,
     0.01509159,0.00979674,0.01484903,0.01850524,0.01267667,0.01505513,
     0.01705169,0.02284857,0.02500144,0.01818182,0.01877534,0.01545008,
     0.0214786,0.02367376,0.01239126,0.0233296,0.02052282,0.02147502,
     0.02084129,0.02253124,0.0196746,0.02932821,0.02759989,0.01642086,
     0.03713434,0.01802524,0.02148667,0.02788726,0.01930618,0.01747276,
     0.0281549,0.02357615,0.01977506,0.01834541,0.01941436,0.01233336,
     0.02049615,0.02577375,0.01720039,0.02512676,0.02532119,0.01648526,
     0.02925692,0.02614133,0.01714298,0.02113868,0.02172051,0.01862735,
     0.03157348,0.02800751,0.01499299,0.02056504,0.0280418,0.0149022,
     0.016978,0.01888538,0.01444884,0.02037256,0.02438654,0.01854664,
     0.02909885,0.02496464,0.01916412,0.01993609,0.0254763,0.01629124,
     0.01986684,0.02051555,0.01746835,0.02207582,0.0197864,0.01368217,
     0.03331238,0.02825755,0.01955816,0.02962784,0.02797718,0.01611843,
     0.01957497,0.02967589,0.01937291,0.02043712,0.03071676,0.02001525,
     0.02063499,0.02879787,0.0191375,0.02438505,0.0287675,0.02129146,
     0.02121628,0.01572642,0.01418503,0.007941232,0.01302464,0.007399819,
     0.009040186,0.008882707,0.009931259,0.009219004,0.007601189,0.01219406,
     0.008280471,0.007391574,0.006468439,0.0142974,0.009492976,0.008034025,
     0.008215294,0.009460674,0.008185945,0.008375108,0.008074446,0.008706464,
     0.007315037,0.007140546,0.01091589,0.009253271,0.008993336,0.008323529,
     0.00759351,0.008650895,0.009859854,0.008610877,0.01373856,0.008388176,
     0.005843709,0.008085313,0.0138406,0.007606325,0.01110768,0.009354727,
     0.007386492,0.01014811,0.01464551,0.009049142,0.009724595,0.005559772,
     0.006692077,0.009401951,0.00463495,0.008458318,0.008400689,0.006765614,
     0.00835868,0.007806506,0.00906492,0.007858463,0.007006587,0.007853375,
     0.009296567,0.01018039,0.008791039,0.009442283,0.01091147,0.008346625,
     0.009023246,0.008214539,0.01071227,0.009633243,0.006971018,0.007739229,
     0.009509578,0.008318707,0.008638618,0.007644515,0.01187201,0.00750609,
     0.01254926,0.009640982,0.009366272,0.009487027,0.0078214,0.01154331,
     0.01269834,0.007787507,0.01105518,0.01072167,0.009112241,0.01270289,
     0.009592192,0.01513645,0.008326775,0.008529721,0.00950892,0.01087745,
     0.01093586,0.009234713,0.01193711,0.01150986,0.01235904,0.008351649,
     0.007939009,0.0127942,0.00847402,0.008810521,0.008563465,0.01171167,
     0.01038004,0.01059706,0.01370894,0.01273821,0.00814961,0.008922794,
     0.007281627,0.008436787,0.00923745,0.01054474,0.008514474,0.01109806,
     0.01252446,0.005758258,0.009373811,0.01024432,0.01326437,0.01007362,
     0.006660236,0.009146022,0.01022121,0.009677917,0.01425312,0.005442749,
     0.005071938,0.00635821,0.005076785,0.00456322,0.006264183,0.006530842,
     0.005318367,0.007145065,0.005310437,0.007533673,0.006141683,0.006015488,
     0.005727734,0.00643622,0.005521485,0.006207645,0.006047063,0.005862367,
     0.005488559,0.007319108,0.008105293,0.006355552,0.006362854,0.005829659,
     0.007708761,0.00667472,0.00648797,0.005919459,0.0104405,0.005699397,
     0.005913601,0.006882469,0.006487775,0.007804022,0.004602594,0.006657666,
     0.004794286,0.007974664,0.007683234,0.005425272,0.004839014,0.005564425,
     0.006304558,0.01033952,0.005303203,0.005152442,0.006524483,0.00440754,
     0.004935648,0.006547593,0.005969915,0.006789264,0.007423469,0.00510982,
     0.005682326,0.006933006,0.00605612,0.006842413,0.004913241,0.005788936,
     0.00697078,0.006973297,0.00625048,0.005689383,0.005120642,0.005632654,
     0.006407392,0.005821384,0.004881971,0.005849381,0.0058558,0.004779885,
     0.006305635,0.006245715,0.005122919,0.00598172,0.004858899,0.005155936,
     0.008025415,0.004112086,0.006644709,0.005213067,0.005585068,0.006333909,
     0.004964671,0.006177945,0.004211875,0.006252719,0.005672531,0.005799548,
     0.008945666,0.006675348,0.005077888,0.005478173,0.005224381,0.005831278,
     0.005929575,0.005567711,0.00628924,0.00683018,0.005831478,0.004744539,
     0.006363096,0.005901325,0.005991257,0.007491852,0.004214501,0.006094076,
     0.007719765,0.004060831,0.005196975,0.00623228,0.005366679,0.004866621,
     0.007374349,0.005652556,0.004687512,0.007040451,0.007153064,0.006711299,
     0.006674699,0.006564885,0.005264183,0.007686778,0.005622468,0.006174893,
     0.006660095,0.005893443,0.005311872,0.005006525,0.004896461,0.005013915,
     0.005803231,0.00718043,0.005302313,0.006138725,0.005353118,0.005525636,
     0.00517507,0.005012191,0.004837041,0.004798161,0.004934043,0.004607095,
     0.005437024,0.004626421,0.004949162,0.004087159,0.005328099,0.006386578,
     0.005587854,0.004666046,0.005693581,0.004678847,0.006121102,0.005524268,
     0.00556258,0.005889265,0.005314424,0.004912183,0.005449911,0.006470389,
     0.004463207,0.009250661,0.004629775,0.003377231,0.006427295,0.00722722,
     0.009396389,0.00507476,0.005878827,0.004743664,0.004505102,0.006709195,
     0.005260505,0.00575912,0.005791077,0.004443961,0.005176975,0.005541581,
     0.005403429,0.00514034,0.004724274,0.007054129,0.005830187,0.005761485,
     0.005423949,0.004030583,0.006108705,0.005287796,0.006765337,0.006431539,
     0.003538431,0.007241349,0.004740264,0.006266822,0.006761312,0.006470347,
     0.005217748,0.003853344,0.00563439,0.007010954,0.005626571,0.004852868,
     0.006865839,0.004226089,0.00644078,0.004173423,0.004369215,0.005618272,
     0.006807897,0.005228371,0.006725256,0.007551405,0.005973899,0.007047018,
     0.004698546,0.007742293,0.005567174,0.005427913,0.004870744,0.005735593,
     0.004290457,0.004824676,0.005578293,0.007721258,0.005003008,0.005134108,
     0.005717311,0.003708674,0.005429459,0.006317272,0.004986242,0.005457084,
     0.006815417,0.005247817,0.005761385,0.005424412,0.004428506,0.005573289,
     0.004507626,0.00475209,0.00702133,0.005317799,0.006480679,0.005689582,
     0.006004392,0.005692021,0.005302645,0.008389866,0.006911754,0.005006676,
     0.004830144,0.00408428,0.007920646,0.01522711,0.02346789,0.02302781,
     0.02122125,0.02066098,0.0270055,0.02554548,0.02406556,0.02403433,
     0.02378798,0.02918655,0.02672286,0.02716633,0.02521657,0.02803896,
     0.02403222,0.02204077,0.02242351,0.02101489,0.02462524,0.02358138,
     0.0276725,0.03042859,0.01830332,0.02400893,0.01889562,0.01843567,
     0.03338734,0.01814797,0.0372253,0.01617196,0.01083758,0.02231632,
     0.0179939,0.02670193,0.02564703,0.02490256,0.02387208,0.02844309,
     0.02531161,0.02304373,0.03004651,0.02508929,0.02218779,0.02125537,
     0.03010959,0.02837807,0.03024033,0.0302112,0.02568569,0.02158851,
     0.02738048,0.02652396,0.0272559,0.03180179,0.02653434,0.02336761,
     0.02651166,0.02445629,0.02250619,0.02033425,},
    w = [==[uaJsUh4+w9BIgFU8Vo9/nDKy/4N7imJVN3SclU9Hi5VzbCC3l2V6SDWGcYWDxVxcl0hhWJOEwYFpgnOERp1zfXRjLqmsqWtIeXP1UGqIfD1hMRJcnopXfTdpdBVUmWyCUmxvZp1plYLKgWGVCoiHjECV7caRmqqZtaiK82MlrqcygIOLlnqxc2VyfVxtYmh3dsWBNm+c0Fp6flVVuH2EgFGjc06odVegcJtnfHldkpiuOFtPgalSgU6hcrxGlUvJAWqfe4JZNneIWo9kEscrSVhLk0lDSJxsZkqEsW+EM06bi4uRX2FnOGuUg3WWppqLyjyKrYYqtwJYQkkW0GtipHmFGYw8oLyZRGeVsrcQxZWxcIhkHJerQoe5c6tVTJKAgG12jGuPiHuHWmrf0YmpNq+GuW6jd6mlUa2JVa2nl5JTfKK2drfZAW11RYN/aYGyc3yqYZ5ZkaxyvIBPkF6CeHFvqaerUauTQcizbaaFaY6GjnSHT4ajfaqOjTGOkDuUW6y/n5Q3yyl1j5qua352qqGBkHdWscKjTM+BgZ3IoHZFyJGLs6NK3HOZHdWDiFN/cIFLKr+XdB1+r06nFVVgqI5mUt+Cp4mkhXiiYpysNXFMJHGSyWubkm99kK4BYkqjP9VKuIBrTZ+AeWGQc0U30ifEX6xqUreqI1uO3qWPKIZQxWVRA21JMlOfpCZLQ5Jjhz54NXCscEeBnpjOfl80Ra05xpctV0+AZYJvujSiXmF6dHCin4m4JZh+TmNVR12tZoRlZ6qZq0kjrvKMLElPTjYgniPKsZ4MAWS0VWWTUGhjn3cWVG5PWjmmsJweknt3nVNxAYI/co+FXIKxdrpjVb9pK6+zs1l3XFGlqt62J41Xjpz/2iKtTtSgp0a0RKY5w5520EsY0HPYdFV/WkFpV5NXsJRSc1WFa7tnRybGT4N8z65EjzN5t4OBn5TekITV6U693ZrT0HSxl7Rzg8Sew6d8q7AjZz5gucdBoZWlz1N3gJ5qWZk90HVlp3VKwYiOW6JOTF6VN3VAbWyElqCQU2Q6gJV+bbuOZJFiQoV6hXlHUJjBeDFMlqmv1mJ2d6wxa7l/3EuqapE6NIBCkzBfZIttT2cwSHiYPK0YsbB5ebOorqDDYf9FaJSNeXeNSI6Pk39qxX+biYg+grSSmoSuqm55uJmcpEmec4ici0yQRb1PaX2MP3ctQ0mCbVWhdYeIZXB/rJuaYopxkaOzh15YlmuPOq66jYc5wXYvKySMgp2Ihnhcf0FuTEp7V4FbGVt6W3HRg1BULVlJYUtVUJtrVZVZX4CXr2deekpqV0pia2JmQ6tgwI5ja2yAb0Rsr2w5k4d6qXRVhThqfBFOTVsBebTQpJLjP5VKpZuIn4VMhjmES0FodHSMYIh5QR6kjkfNRqCQPl5VwGqUnLcwnJZZWWOsuIWIWZg8rkVdtnd0vnXRF8eulMSYb3kBu2w/bYeBYLBUoHOCYnxmfnZjYslxz8CxfYN/nmFvDW14r6mpo7CNc66KXER8dF5vOaG1cz2JT5uYcYNwQI9aTTY0plB2ToYPwP+YiFhOVU0ifLE3TlSVkl1YHH5zv3R9lI6XqWJ+c7hgsmEqijExZ7pQjoWfdYevlGNmkbsmX+0sNypgFWk7eodiPg01IkhKP9BWXEthdaqPT2molkBcg2R1ZoeVgISUm0hunqwTvUy0myCSkDZ1eVZsMCmfjGGHSYLVOjd3qmmUyo9gSoSXek17xH9+0oKYY2uOle+Wrk+JM1g8ZYVqRl+FWjeQS7tsVaV8Q75OwSVLpyiVfMx5epNiAXywh9FrJZOR1TWzPopBh4JDp7Bba0raboA/JalpS296oqtvqXmJuIOD23aLl46PbW1tcWNfh8t8Q16j4XR2xZ6XcG92vLN2ZZ8mNCfGDel9jEmOfoVvss9keGqNeaFjsKmx8QFZw4G8Skt7vMVzXLKHcKWesLdIT7+P2GzKbnDslCBBnYKQb55dfH10PdCoJYRib23qY46m3I1FXreAfoGbk56klZUzMGlK+4yeZmeFmGaeVYBrf3mKaU+BNGIQely5QGucQMZRR66ub3B/ZpGNcYSDN3auDKBBMogxYnlBEHNfaYc+gyyFOVNHQUcBsTWIEmFtT4NNZNVInqiEO72Co4dGXnmSO2yGt3RwZ09XZ0gtSoB0UR5rGEM9cSBuY4OppmONjyFSnEeESV6fTnYxSQmicHeSU0OWuZS5k2l1XmU1vsiCLYNOiG82YYN5l3GOdYcnXiWYc4+edoCWKGNrsbiJUtBeshljlm54ZHchyHxqogGkem96vnRxL1B9sYK8QECWxKVRisVqwUTTZFyNT5WgNWlxiJWGeiufL1NhbGDthJWGkjRQb5Faw8R/TCc+gJ2UV5KKWkdjSIR6x26Gfa9YhqeVbKOTsFCFdLB8inpkdbRZfL9jzTaCr3ZnOMpg/1R7imiMXKJhVXlWwHeZg2ebj1y7hE9Gr5Ffga2Om22ZkL+FYHVlaXV7f4vHVHFOsGGUbKFLoGBFW1VDbEu6lVyBf3u4aYNif2SMUlODs2g2xm5jj7mHMG20XX9UmZ99onw9XX+aSnqLdkqwouFGf5ogatGyQ3mojIucfm2BwICUQZkBIXGVpFKNR89Lp4FnK4d5dTxb1mZ8yyxsjn9ncKpleGqXiK4J2KJ3PHpWXF95bEhwZ7FUbWlzbad8eGh2gVGxMXDLaCk1FoJoz3BnmLAVbZVpGYdacJ2Eaj9yeq5/h7uPq0udajORm0WHWpFtfMKAxk2zjZOXja6hiZ6djrlBsnDBZVG1a2SgMcWcYmwm27ODXcWnkX9cjrmIi21SRFSicekeAVLMC1GMZzOIjJyqfFKBL7K/X4gd6mKyYZ2qd3V4PkZ5ZJ93d1PIiap6g2qjv27Dl02DXlSE3jRgaD5FUIk1uqGqlKyHd5LBSgjKaB9anXfkowHVc1R1nz5hgT+cbqhhglmTq59+S0Bpi8BgoJiY7Yayj1dkYJlGpoGmokBieYaLTIqYWVd5hXD5eNyLoKqbclzDZIW2Ptx0HK+hhJQtedtHyMpmKEWPZ6NgV41IfVahdXVuc1+COrO7sayCinpvfDtHdIKpLYF7k6q5aERFrH+Ek0xWUkOyO8FFwknpk1VtX3FrQqumd4+ufWKpXm1pelxYc0qMNFhsSnDdmT9CekN0tcZjbW14Vj6+qF9PjHuxm3iEq/9gmJmnl0KZcZtwh2V6c4FNgYVUXoQ4lT02f5qLlmKOZ2ehSoZejUlLOsOKbFJ+mn9rj1kBLI96m1dtVaOhY0NYZT1tWrtTZXhUXiiEVH9Ycm97bpCZZkxLcZBXc3ZVareBOYFWmYBrsSiKeZWmZ5ikrIxXvHlbjqM3f5NiS5eM2HIysKhYp9I5TGhNNGRFaXiXbmSMqj5YcW+9T3/rs75tmZOhclrhpF7/Nb+zOGGReAOtksorm6ad5pol0Vfpw1iwYyy9pJ5LZq05x8pblUQJvUicS1Nl+NKKS0ZygzGrIjaVjllvpXRGoko1b89VYxjGdWvRk4Vqk11FnQ3iR79Gx4eEnFdWgrJnmdwNu4ZqqehYw8GLRUc0YFCLtYafgV6FeaJTXKOJhEhPY7h+h314fq2sp1acanSzZSNnrliiWWiAm2J2QYGjIoRLfB2mr32bXWiSkWJ8X3ouAXml9luVbpWqOJOQbEs9hH1gaxOHgE9pWjEBXW6Xk5OKk5o+M3t7Fjpcd3mcial7MFouKxNxcZxsaIk6CFSNhnmnhoUcAY6vpnxflFtNKZBgZGCPS0+ZXNxViEhobZ+4a4NXdNBdQ2lNkZ+XWX1NiZh0rlphypNudFw4kWJSkMVeYXieI2FNe918h2J9coFxqVlOvVAuTVo/o8BXaV2SbkmYmXursWqEhmeJiDpghaghaVJPTGUhN4mzgnCQYIiPdo5144dcqYZWf4BzmrJUNGhwtUZ/VWCHgWuwmqePYXDFZGI/YmlXUXV1L4CLa2t2YYumWYNhbnBfiENyrW5dOW90Y7KXhY+wn2WCkoFzXmovtWl8c4RjAYp7VoKBUYCmb6lZSj5zNieLr+dwUYBZZphfpnCqS7Dej7zEbMcaqsxabVTdbGCQPVhrMKSZSUQpc0PMLmBXZklAkIh3Uo5iZq6FW1dGa6m9NqOvnXyJhJsthHxpZGhZKIlKSphNh7CofTVPZ2uyNEh6KTtpnpNqXsichrmTYYNqLIqZSZllg46PlX68YXYsUmJxs1+AXnlle1CCemySqB6aAZBcc2FUoXF2go9hZ1xSSWhJd3piYnNFWWp4WF90S0Bz1ot3gINtYih+ioZUd6oBRXkvakGTeExhp4NZY0eepoSfOYV8YpNNiV90rL+NXGZthmmhcJ9viz9Dcj1ZM6RatROwJ4hXuX0zekhOspi9ZaR+vZoUaI9+Y2CGX4N0VbxRi4i2Oph2qJCTa5BogoXEiVXXgYC7YWF4vP+DnYmUncGQm590jihacpFwv1ycg46ymbSqZFKFrZyfnYl4q6GcVgd+gHd46rpLRjFxbmpshBBwojKaiXZml5l3ZZaDWnczYremqIJzcVxFWZqCsZXOfHGUdpV4Lc9rXMKSLdXBgFx/b4CMjWCHo09ydopdPHNOd4aqlmV0U7Njb2rF/02hWWdnY0KMTlBWk4BAjj2YaJqJOmJrkb4xSbCqrXl3r3KJXZKSUJC2I617nJaWa4tEe5lfctSxbW12lryhWTqXmI5WUquxhaJxeZpj8YNgWJqGeGVwn5BIVDNQs1lEfYxzU4IliKCoJ5GKuXOA6JGRszV4hoz5NlRqIJaKYaAqWJd6RIJdVKJxrkB3dJpvn2iCnIGLbqeZnmy3n3pFQzSabtJYeqR8jZGleWxwlkxez4V2bzF0OzKCrY2LnFVZOFlnoToeb7SOmG+oumJ4YB5aLnmzAZhpZ8VjslWYPZ0vcn54hV+PgEiJeo2McXKMlEdWk4xyom9mea1Vr4VedFFafmpdY4VhdH5lP1V0s32Fe0SrcmSKWaCwVF+Xo4R8ropvj7C1b0OCieWOY4WMiopkZshCVH6Mp5dTVWVfl73/ZX+OkWmQcXWmTIOBfqFuk1x7fpOKg4lWb4otXH8/SWqsOpy3VTBG4kZUSp18mWG6ldGOSpxzkc48Uo5cX06ZX05ZbhRU9JXqlY1Phoj0aKBSTrKWf2GQqYKhqE9rlFkjY0oBnBJcmKBt5VKGhIWJrqSQmblKkHh6rw9zb7KRj3qbdZYPYHdow2BfXCCXi1WY6WxJnHuGO44yeXAdoIV6bZ6CUsObzs1QbJSfqFRvXJBvrnmQ3cyOg0mkW22PakMBwn3Ox3V0bFB2tJaBr4dheI978omEmJePPsEgjKc8lVgtczN3q2dY1bwslH2KYGRKqJRodHF7trRaY0yBqHV4vFeQikR+fMmgXMCbnEhOV4x2cjJ/hZMZl8srvYesfeJV425bpC6PT5piWl6bNnyHdprDqKycka1hbXeJn0Beb3ZIoFAibGU+PHhgVYtfZIgBTXVadl2KulvMY7t7WFCXe6hplWS+hXF8aZNgZae6cYFzS3s8sap8c1aLdFOBmZp6bl1q7Yq1cFW3zqR6K52LdX+4jnt5yo9QRc1yuHs9XG6HbHViN3ZvhI1kVkB1cmN/6n9Ag7lYXT9xo2VQWTJIgWlzbquWZCArhitNUoQuw3pebDMqE34/oLLFa6FRXaSFUUd2S6GqLEeDTnCPZixHhE6FN5VvVG8LrG6BibwhZh/CBmRuh6ppNZexcnunY5NIj51EY6WAVmj/hHtYqFzETZl4jm5YZcCwkltYUmxhqyV+pl1Pn46mQYBpclNnYLyDL8K5Yp9aevhjbWn1QnWNK3lvKmVrfAyDhkO3vlNwaz6BWQSEhjWdfYEy02tma5S8c3pFhzY4Xh6RhnkBST9snsVcgGCARIFSk8+1IG/btp9oUVErSDFheWmHk4NodnrDPWGCeaiHeJWMdYqFEDR2oYWWdaK+oFKAcI58amVtrFOQpMwsaGUnu4E7pXeMmFmyYVVwupiMaUaBoYFqt8ykga2hQ4CCqqNLumuHv2atpHSBYX9m1XdmzH6SdXiTuIOorgGQobFkVL+8unSei89rc4ikVERXMbqku2Zje4J+sZifmGnUfExndj6bYVSBSieJKWszikBYgoKbm24vZlRyfCF1gnQmYH9kkFmXmGWiVBoVTJOGbH1KTHSNmGCdWGybXXQ3gIRmbXhXe3O7VYyUgEB8eSVVjG0lhzBpaXpiiXeFhHchiW1kZzmAby0BkXtDbC1iRKBOWlOGaYSKpRlAMUmNWplgs2DBdFNMoAG5dBWfd6oSIKNZptVzOau8miN7y6CEtVQSS8i5fJSVzDEpXPeTR4inVVtQQmRqfXtMZ3PQbXE+flXJEDlrTRBDYYqDhsGApBCKbqlYvWybgmZQcHx/BEQyxkeshoJUWG9SZ2IDkZS7ekJxTmlHTrmgVIlPL3d74Kezede1PQVp3F3BoJuUVUOjijelcJJzJoiwZmNGYR7ETjAWLFw9MV2FT6uEpI5HZ2C7xXeok5drXjiDiYO+wVPVZYh7hrpvcJJ2ki8dV5fCha5poKgyZWhvSY9jg4JqtrSyZnKXWEFlYl+Gso3GmfeE/0+vsmKdxpmYNFmjVzGgl15dpJdxktBGRXd2N5Voo4S9jXdxjGR+XI9iYKKnZ4Oja6VGjU1wiG1pYYZLvJhhcNCMk5xsTLCAU6B1VkGEeqV1sDp1S3T/doNzrInNglWWgoeSqY6VS5TDhUuXeJiRfXdzYHluNc21YWBDS1SBYZeRqG+YupBjhW9HZqFzbqmpg5VueYx8vrk+bnd8ZKVIeHp3eHZoczGyr26Ja1BmYGuTne9lWbNnE4ZLTZm2YaQ9cp6TqGQBgHxjaGWZmkOITGs4W4iejjI9wJJbi01PY1U7SllTooeKk1eBeS2Nj0d6ZaJCzq9hZ0sLL3CCU1WDlUEXo4dYUndabY6hZK6Jb6aXdo+lW79hGJOpTZ6AcICsiF+wR7WgcoIrr22Xna28iqZ4mntPd0cp5W2ZnbFthpbMhm2Qi6m5iT56mo2jX45lqKmQI3eXootdUnZvS5CzyEuGVFtuUmtlk3PuSEONk7WnVmWNAWebdZ3Wgq+FjWG6nG9Xl39GordoZ5CPh12IhrSmV0aaQmVrRFGOQ3q5fbFNgGxHXJhxg7ABbI6aQUqvtUwrqs+Ifn+aZ3l9eXtdo4dQWjKhiot/kVWgf1SMPojPw3iZaLlOZ5+nmomgU0hMdYRofaGirHpDnXVzfbCWe8aRXo9Bhme3l4hEjWl/noiKR0qatXONlmJWa7+xUHZ+b2Jroq+UUpOZXIB0cXRxQ1Z+b28yN3i3hv9WYUB8i41LfYaEXldZZJiLm3twc6BqdXVfbWgggKdzdHZvlohkiZOPOnB8cUt8WDqkgI2btyJ9mHZmd1F9eYJLPYlXoHhchb92qF4uiF6JU4J5XWBwa1OBrF9Wq2F8klCGY55rwsewXHmtdSk+IIFhZV5ZloOsZr97NqeKkEs6dHl9ZFucVq2IaF94R2prepRu0j5uqG3EcmZwhpSYhE5zlMJ8yRZxkYFdQJeSkZSFa4GJQYeAq4aRbnJOSX9+QWcyAaCgNYVjN9KqapSxhXZem3RqpVRtobqOnc2CmIKhKXShYaRiL7sRhHCHhjWJZj6iQJSHUIyhR5Z3HnsuAV5xXJN4g4hdVqtSq6FihVyhF4VyJINsKchbochBhn+miFmaU8Z7fYWIUF1nR56LPH6fVmBkfom3hAVcuDnCRq99kWbPSndYRVeDeY9nnWdvbrCiheA0d5JgcbJWfIqiMIOa1nhDwoxmdjeLrJLRhmgkP2NrhYSIaHwSlFh7hcp/dW5xVljRtXqCgIySqGNzcJ5zjE1ygK99W4yJnnYBmWyKgpeWRlB2sqaFpjScfaNvoXxpnGieezWDn7V2Uo9RandBWoaWW62urlOOilqdXzmqN3RrN410p2tv1HA2mIVM1lxrS4BJrLf/kOHRWa5lYJKoXVOepsKfnWpvW45DcX6Mc3CMo3CtfH7XYXVpb5YpqqmOq6tMiYFisI65MmBsUEVjL4WSnGeKgJVjoa5cfZQ5m4eykVGnk6qmo5GSjVZ0nY18d5SCZVHNVHWtZGSbYLm1j4p+hF5LiJKjkIhpZFw4WmaMk7GCj694YVCGyH+gdYx1TlekhHKPZlSweItvhW5eh3Jpg5VcXF5gaE1Hm1RuZmJdcF9MfWZmjV18napfl3yWoH1tj5l4XpDAx4SVfGlyfKeUlrGbg6A4k1dQQ3urb3xCeoFlsFuTem59tndsonEBVqdlW3WETW2GX2edXX56oJpvl3WnDlxSVj6qUHLGJ3+og4aKiV5/r3IpQ2iSxqxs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pMmUSJds3JWofWCQpIpkqp+MeKiSXnmTi4t3YXOnjjZsgKlMd1lIf11PoB1fXwHawZ96TJeigW6Tb2F8nmN2b2umfWSh1ZqIVj5jYpWfMXJ8w1dyf0GSlIFLaYunqmCkllKZdKlrX2mPh3Kbf1x7h3dGettkXdd7QzhvbmqYe4lHvnVprK2frHAsg2qATH8HnIGAgV9Pj1d0hXCxa+GJcTq8sa1YsZxoViudVEJWgnKGYqapAd+K05GrbIE1sJeCcEgkjKWqgmickIWncIjAnotCrkKPgkuCkIC8h30wa6uPIGF+P9BviQ9Uo4eM5J100KlflCNyQbRUuZiDeEmRTYNghbVPlYhVpoVwyp1sbVZXQZtxd6+UjlxaU2ypcJyGZ3UpYpWMbKSjSYh5InOas1i0b7fKfUCB20+Mn6B/Zqh8bDZas+j/8hqQfGRwp7iS5ppI+ks9jKK1ZkN8lXlqo46lXMJth16gf0GEVFiRr7FqcJyUTW+HneZSxaU6OSFmhZiaoXFCiGZSNLHbbIBUR6+qrxzVcrFiVZB0T800Lm5MjE93wSOLdYCWh6uEtDTJcTd0omtGu3xzY51IcHGUa4mvV5NTtM7Mg2yFaXG3kIaHem9xXZWGkUVtlU2josH/dH6bboqEjlB8noqdh22Cm6uRkV6siXA/ZLPRbsN3snJewXpnaHiLam2JVnyAkKeZiJ6AaoZ6u8V+nyl5XEFbZ2qLcMpqY4ixl56YoISMiIa4nYiJZGxzRFJHcUMxdrBqjVp5lKN9GZW3mUhvq3WOloWQnIFvmy/MmWOohbdzbl2kdqqMX2+Ii1Jqqv+AYKdrlWhqfqtnYV06N25NeShzq1ZQkhK4w5iLXzSceFJri42QgFOyeoNXW19ktKKLo4CNbLaNp3p4amfCtIuRr7hvm4KBrZS1kXx4e2adw2Syq4w0mG0Tc3SATYbEQL1rz86N18sgSdaSikGVq3FUVHF+tV2GfoihvGRpRHVBU2t9daOMXGNwq3+Lz+W1Xqusy4Rex5ZF0HRkotqimGChZ12Iza00g2bwTpv/mr6ft69fnLHdViBmvKOUcqwRnY6S02edX6yWpGSzwqIyxpSWt7yTop2lY50SW5rMMLqCYQHboJZJoaa6YJC1inZZeYSIflOxaI2phoGxaU96UUiSc1yDSmO5a7PAy8LqTpAgrU1Oa1hirG6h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nk25gFSTvqGkdZlmiIR4pnmTiXmwd25ZY8qhV56GsXKAiDByWF9lkZFjo3WXmZuESnhZhVZAXZGEYzy6noahkONbTod4UoWAeqloekuAiUqYPd6uj2BASoiDZ5zBYpuLYZhnvqeBeGSMKf98IVu6WIiOQ2ZtT4BSW4NWb4ZjhX2KjsZDullkfnllo7mBuz1Iy1lcuWFAT5KslSyPz0hzk41xhZqWpIKlc5GVYmmENBwBF2AUlWhcYH8MW1OBYk/Hi2BbPovoYpZxq4WipnxLnU1PwYR7w5emnWBnvUR4paWlpUw9J7qHh5aedadidWSDpaCPSJR7kHKMUj5pSmx/YJbQnf+Qkmu6kGhygKt6blA2K6xnkTaFT7Mox7NytJN9R5WFQFOxsKdhS52WwHFxayyDZYhwAYpSx21VfmdKxJNcsKaJKjd+m4pNgSijZoh5p2yR6nJzSl5LiDZ4VXtSuDK9dj/DvG+BcGAqgzSbbkNzimyVXHOKTIN3YlqEMYJ7ToppcZdgcUKiTWuvloFOxI/rV06woZ1udUR7iEF+cV1IYWR6g2+6WG+R1XdIyZGhhpcyXUFBVL1cYYewhpZlsrGpSq2csourwa+LM7RDN39VjJlyxWxwtHCZVXSrba52ZpaVnaxKJY12o2GDR1KGeZuoZ7CCfFPQh2Xl1XVerYXhH75phEl+pk0BuImMk6OAbWpUToJwPrBKdHSEZmxLermQTmOAhYc7ZXWqbk6QlGp+btQBQYBZVYFjN3tVHz+Ya3w6OJ+/Y5aCazKGi8tDSlE2QF6DhBxSWoaLUYinX4x0UaV+Z4F/k5heTIagcXtzPStUjZJuoJhyipyEg0xrgHZnjnA6tGONok6TZMCJmGt3dpBdOY5hX4aOmozHQDpgiqmA/3yAKKNkhmlXljqfiFFuVSiXQLtWW759fr9nagSPgqSrpHuifqLtlmeVlmtPcY6jrlA/j2RSZ5sqWZnlo5xlfENkWHLaZEiCQVqvO43BXFt9MCt5PLJ5QHZlIXeHLTjZWaepW1qAr3uiYVWZfwxp0qNkO4WKXmugtFqVK2G8mMRiSceOUj/ZhII+l0KiWuM84jrcS6qP4ziK4bJrXF9oglSgyeRCm/HXhDyCgq6BYiYwYoCormtxfSmzRZOB1nyKhImk/4mcvOBc44JpnUY7I11UZMTBOrlquzqIPmfhzmKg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VHagUKNuMJ6AQrNrj5ubO5aKZDCrJ11TNZU8oYyqoo/CTI+8Xo2HXf+upMHHcpiZr3uVY76tCYJflmfGnGNOX5tnZIlOcbCsw4pDZ5x11a2GmC1wUpJxoqJweVjTlIp7cFaqfYCkbLXC2alefalLfaZMk5qgdJaYcYB7u4xbbkRVoZa1r7zGPl+nmpIwWcdQolxphDR01dRygVV9abxSkJ9znaOKjWVedYR+RZplpY6mgIOwO5ypYHLEVbZ6f4ZgxEKKnLdTdPBVYa8wj0KZzyo2RzlPeLlbbWnVxXxlh6J6llJ4YXB4lzNqUURwr3fVc6eahalblIiRAaN7rFZ5PZA8Tny+SHxQm6eAiWkgtXGSTnVjYGmaj6KepJ8rW3F9KYZXoKPHiXjEdLpsmpkB33lum1SSnHCPTaSVlI8+MprIN3127kGen3WMq3qUjHVpioNEOJKZamWPe4SNkLd5VDzRf0dDiqWKfW2Db62YkXRsd31LyLHEhYtXs215gRmYsF4/lHZglplJpmaHiXGFcpOeiW2OXl+gapCAkcSee4ZvUXz1jFildH2Ae4p1gXWepmyZlJKIc2OEY1WpZVN8b6eYaIVNpGGNVk9xVayeqWmiV2BxPoSbgHyNdbiGjHSVY35YaIy4eWSwk4BWXnybgntyfYOCel1KfI+Pi3GI/4yZvpJ2cZudi2yGh7OJg6NdcTtxgIagha+NZZN2oFc3iU6Ujc40kstMk3180PZvXHSiUGxyQthkbYundTx5eKj/kmhCyIpVb6SMgqRgsW7DW0a9aZuhlGZzgH+GhMelfmZfhmWJf8JgwYaXaGOIdtmeUHhue7Z7rctdmJedfXGqayGVbLeuusxY1H50h55v1rBwgo4WY4rigmSMrn1aw0PoRYemcHiQ/2SqaMRetTzRY7CxN16QguQ/ZgomWsIcYJHDliuV57edfomx6F2C5nVgRHcpV5OdQ1e/v1a/9pYsXFSad4lYYVp8VHo2X4BkqYtLpFuiIZuCRo1PA4JlsDKVN4Zi/L2ykGZ5gcNbTKXEpVCMHDhqi7mVWLJsYZCrUHKVopK7llCQDrtqiWffGxSWWXVvt3BYNnf/yDWjbX5thqp1YdDpaM6fxjq2A7a+t1Kco5g6S4iBXCd8yYN9Rra1kkeEh6rT3EF79aNPr1Bfu5Su0M1IQ4pQnEeM/ZdUuF8/hG/alFt9CmmDYZh+PcJunpU2aXONmLKMrWaPsHdSfVq5rrmwc6pygG+ivb2/kKWGdK6IQHhvUKxmcnuCgWeHy06Ol4GIbeWLlW9ZtqOha25pX3tkkmhekWRNiJCQO3tSgHd2kXhyflycOmZybn+IkomBmmFnTwGdmGfDe6fIeFSekr5YXIduBEyMTYN8X0w8Pmeyf2tpoHxN0mJkX7qBRJ1vW2ZnTKVdhVCwTCp7n3iEdlKWZKGIe4Ogh67NTo0DkoRpnrowPZRXmNiFaEOX9ZqnTLtttVuujLg8dpaGeNJzlZD/bKSVIpGgyb6Qk4J6rVVjlaOcpYyanVWBiYCLT1zPL0A+RJPNnIdzeGOMNoK2Uppzha54nV1bhIKXcJptco2ljXmUbZ6apUSdeWmRY3qoo5aidYJzdEeUbm53ObqFe4mHbFCfWHZ0WJyco3NJkHdzdnNzjHWZanjSgFp6a3hhYWN3ZIKLoFRVjbqlnm5ylnGBcnySqXp0hqFQgV59koH/d1idbGHLukiSaaSQrZMTea5UUz+H3CJybJqSlHalfLZrXv96p5WDlMGLpa+LW5/MmKN1uqyZUZuSfHdtxmmLm4l3crF1fLVps6G8goWfjVxenlBRg4laYs5kZ79mbTuQhqN2jWSnTEeCnHuJd4+Ox6AsbXCMSZmPgq3Ik05UjGtZt5Fkk2ivgcaHgdeoJ8ClcpJaVDpVJkyfIXZVXM9vXKGlqGC+wXc/h3G9UHWJRUiaZlrfZWJbVKRvh1NlVr1UeXXTYnu7X5N4aq9T2jaJhrWJg4nc1to5r2CNU1NO9INPunFbkJAmiJCaXv8M25JkjoFQds176jaCg32HWFStqX3HlFlfwm17dVPGPHOLa016iE2BvltjgJh2UIFllEt+hHqDh3d9n43KeKXCeKeAiGWjhaKsq1eKhWFzbv98aKWHcHewXVeQqMKCun8seVlnY5tFi3eZaEadnGaToYB0hYWiZX6kU6NgsLd8o3tjkZVfUJylkmStvHFql1Z6kkmkm4VXY6CoeGWEgq+Eb39WUZ99bEGMq3izs2BAfn+MhKyDR4aSm3J1poBub2WKebl4oqJ2jLtOWa6EdQGAkGhnlmtYObu9hnGJkZBgg0xfT1tqfoRpf4FvbV99cW17iHB6X3huo4ZEjHd2aU6FiHmaj89Gk7R0eoNxfXRcW3jKZ5GPjlGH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RKV/eJh7K42kSa1qgWrALn1AQlsIZW2Rr1J/UkB9eIRtQIGwjI1OhP19kJynwI9NueKkfJSSSoF2iyJqdKWuNmhVRJ5LaIWPNmdsca7WLU10l3mrkL2ExFv/i5xm0YSahHWaYpFea1hm2o58wIRZjJZe0HjDL2kBkopzp5oqj7O1gnHEb7Cdu1pzzGJHl6yBnXYk0p+Px1Bs3WoppW6QiMhPbWzVdaeaYBlH/V18mpCeU1eyiC1efTWuWzyacZQ5pHMzdFxO2YBoj3d5JnaBNXPsi8t8LMKEvz92SNOGifFoWpeImW2f3WK4xmd3la1aeyL5MaG9amaNRclyWJtrRuy2Vsit2GmZw1qpn1FktnWhX4TYVIV2lYGrmWPJnVClWVoJbI8lT+/0LXbObYvKQrKFrqvGezCkUpaQSJmHQadarbaUJkVv2HyVJcGEoJEsQeE6toGDkNKMVXYBm7LRgmxhahRfwb7Mi6q/PomQk5JyTIJElJk+WpqGkIPJ5KGUhWN8bjKfeNqOb5yKo2+Ugv9cXLGrbXt0N7J/VYyTKHeEZmdPjHRWerRGe8mseEt0pma5qIKTepJFgdGccot1mdSBelZgs1JtfpSDl6yiQlZsh4+ucUlqe42Aem6eYpZ5hpRva5NWW4vlipprYWOGcJh1m4+3o3Qqf1t1mpejk5SqmlODWrmTgY5ZnnWGs5rIeKiCWsJrm4iSglqHbcZmfnZifmevlmRvZ1d/bHeHhZWxsY+DWrdMU36YdshWeGyGs6qBlqmFfIqljFuXnJZJYXyVX4dKU36c0Itui5+IvWyVf/9EU2aItm57lGS5g7+cXHqfi5iMblawfXFcTWM8Zx6Pgsk+pqns/4poaIbZ6eJekYfQ0T6Ki2VsEJxzoRqXnFh+dsVTcLWfOWPcqV52aa+KamBdiE17jZici260hnNuVjFiYEhMblmmrxNFeHY3TLJnYEdwTG2sp02OcaSvSbx2mlh2sFnajpKRV0V5V3JRquhgt8tWabdAj5+EzlifYEWMqbFxWZt6IZ5EnoSRXexvmIqTXJxrZJNxSJe0ZWLqdGCQ2XFhl35qV+Jli1tyV5ueZYRpAQhrxyZLZ4JyiJqwi5FqiDdpckqTQWaSbU+KdVF1gVNxkKtfUJlfkWlnlqOtPuCjdbOGdEFil3Npm1OqpbymfLlQeny9hGyjOFJ6ZVd9VosBg5fKWsFdVHBikqR0f3KNfaBudrKgUn2vcImQVV9/MZNvU5iKYE5fkYF3o46Miq5jmIGpcINVXTyHiU1vZWmKd4OVcns/XTNPf6GehG08a29qmZa6kI2JhKmIoWyGpnKIkAWHooF6s17kikeUaHlXhBIbUeh1t6toqHNIKW1UY267aYXEVXUzphjMtrWfiFOdW3CuqQR8kpVVgaBYmM/UpmykNIjkRwGPboSNoyetpjtwbV2HfXGXm5eGS4pfX3g2KYPCP0BqZ04DZ7OPsqs2fp+buZuVaoG9eLtYjGtCmmW7n5RsD5JWi2qMW8OBtoVpAWdcaG6OvnqlhYF7dHd/aJ9ToZu0e6a9cmR/hrGkiJFxT8iGGo+NXYNwN0t0vqSOf6qIqt5znm1DcU/fWGxmMmtOtIdge0Jgg32blJ90YXxRibKGZGZGXDVmn3Jpf5qqqZFFaV60jZ6nuzVhUYDDcpd406dfgIGESYhauGGMnJFdgqyB3Jplt5Ra/3GtbIudzqBHbGKXq31kzUZoo6V9k4xXX0qEfaJ2q1pcg0OVQXGWaW9giF5ZcEmEnLZ9X4WNhSiQD1qYX0FzlrZrnJxaZ6h3PiJ/NX+FUpiGx6OkbcuHd514Y45gaJWpQVxhZqAN5cE2bGCpnGSTn4uuYm5kT4Slb2BcrmllomxUkpR+hanyiYRJp5tjqLKjWY2yjV+2q4qBRzedclBvjoRaboJffLVPd3mkb0J3aH9xW16iXz9Pd5yLgKSRU3xnh0ZZj5V2ZXNxp5Kmi55qfmJ/l5czo4JKaoMBgltjpKGftHfenlW1j159a4OI7WbXRYrEyopQO3KNqr+JW2ZeSM1HbYiwHYRJfp+jf3CeM7Go6Z6geMy4ev+eZ5yCX5BuR3hiq3c6lMpicKnEnkcSz562OLaUkXCinXU9DOAkm9g9dYhOdEsrhr9Dq2dzoD96gWnFP3eef6d3TY2WkXLUhXFRUJOXnZp4VqxT2juBWsF2jGleaottppZDh2dPaJNlckGCgV2VoZ9Uyax2imOzeFW1Umx4kHphd3h7q15qe5Bg44G2jX19jbCgY5c0YWx3b6cwd3Bbxktgj1jBeqiijoOQhCxHgp6ngJSUsXaBaYOBrKxQbICRk6WTiNH/inmkxqOBfaKkhoLBYI5PqHQXeAq3V6FreDJ/ZllymspWvkG4bJCqeZL/Rn+IYXXUbnDdjuVVxYWJunKJSiyUjitoj1TObbusQH9qyImvg39zg5uEX5VieVyRX54xflk+QHjfpTw3jVdenZzBRq6WZ4eFXqMtmVh4spqRfV5Ybo63sKSMrtyMtHOoXZCodXGnqru5gJyXfplBUlqSZXymjR6qhqNwbW3Zm5nqfz9DfmeWwZ9pU3puTIGgm8J6YsezQnAzoT61rXxfitBofcmbYm2Ton9raI1oAX6TjGWVjH1UuZJJcpx0fk4FleBrXG3DgF+NYZeaa5ySbq+TZ7FpcrH8r2XDcLi/gLGToTtEeY6jfG1niH12rW80PY6MX9j/kqlww5yZnY+Gz3tKl1xtV4uDqVmkuLdUhFM5gqdiyF+lro9UkT2bUnWkaqRNwl2fkFE3irlDYuVKdXS9d2R3vGSRfHuWaZ5jhkJrUFx1YXqBQXnRebNAeG9+Zl6NdJpVh8+2gI5PpXhy4l1yxSR91aBa2bD2l7lcVR7CU2yh65V+mYOBOiidoWnImCyMZJzVuiuehJNpfJWOl4ZlYw7CTkt8wF9WNrdzedCYXFmhV1F2mcdemKOKmkF4OJMdu4B305jLsGU4gTGnVEnEe42yhlt7Uo2iu2x5aXuld4JmhoCS/0dlzJldYzfFebegJrFyZq51jMOGdIiCbZyjhoupn3+Vd4RZVIC6sMaYi6F6kZQWeqGke4h/eqF2Xn5rfYaGhYaWdmFyqYpUnJJAjaaIQWJbjKiTZn56THaPuGuDfJBwqYGLdJh1qZIcg5xehoiMa1Z1mJOLUGimk8qTfouNgYG4npr/QYiBdJmhfnqIkGCSVrJxk5l4oS2PeX6WZnXUU8RdY0KgjLV4xHBjhXx+zdFw0o9FiWxAlJFMj3ROoZ4BloJxLV3cV12dZmSHnphvlneEkK+ZToc3ZUqfbUaWZTR4s6R4i5OHV5Nn1FJ9dKF9cXvEjJOGK4bFcipugKVQaJihW8GAwq5z2FR+dXhniX4uo4i5qWZnQlR5ZWp1wHlwrpGEgnGEcVOarpmht4yCqG7/13uub3uDncehWmDQmJFthjxHbrJzUHZxk0vKyoRyO690pzeWUFVtVKR1cjh/IWiNoV98ZI2Wc29Mib6HdbUsbbR3jk1fYaWUm3F/dGpuq4accHp9cGiNdICgaoFEUWVZRP5kiGtKWWOoWIG2nHm3ttRjhIOIjtdwxHR/msGeaMPMuI6jZ4dgcZNTZiyYTa55M5iKvZSJx6Uua/+TP1WVjm6B1oF9PHV8sZhCfT1is9aOi57Bczqaq4tsmbV0skdqWooPhy78kpFBRbWHS3PZwjOTJu+yZ7NoeogotsKMiW6rS3N5jlacmm5vcaObolhEw3l9Tk2aATuvUz1/o0BSnHyJEqu6oaw3b6OEdYTHuIUwfLVvhnCaQl+jcmay2UeYp7GDodRym19mDnjWYV9ZJZSMo6ybfeFLeKYuKYFxoHaSq9WGZ4tca6tsWVhpeXegm021u1BaVJ12ma+ZkpV5nVenP4G4b0Sma4xrg5Emc2poUY5mcFuZnVZ/XZCtoJf/b0XUekennD54LWmWjyt0tkuSc7tycX0vZaHGozt7hI+HlIJ1hhOrNIFfqFrCn6KiqHGxn4lKU0traJV0yIZ8cqipjS+RZIixcZUomHa2umNOZyuNi3atf66QOXl+k09sLJBro6pmc1q/YHSpo3FUPDeGjGBlk36gY2EjWlV9l5AxJrkuX49ug3Rol4ygVHZPwItTsKata8S8UoL/aQSrgJJqeIYuoII7YN97PEiSaoV9iLeKQDqWv6pvc3+/qkuTk5qB26CWsmdmXWXMf4JZw4FfX5evc5ibXUtss3KCn7qFxYh+mFdemphfvZRSRpR6i3xUU5GOfzlMq7DRi2+Lfnpi2VKCvnyXimeLqp8vmoqRZ5y6QYaRzieKpXtznhNQS/9+cp2XWaSIUlZk0Y1ulKJ5c3ElqloFulGOi8c3VmCaftF+f5+XvJVvjKRug290RoZgPEcn0n2ceR13n8KepE/soJF8c0vAsm1KpYBTqn+5fI2bkpyxjZKoWkjXSGHNuPJikK+NvkppeEurTnTij2KdsMvMkYOLjVDRx5vIF6iKc7BIxl92Rczfc3OoT6qbtXp9hVOPlmu6h445LEgBgGpOflGWooaqhMxSs01cnqqJUmyop4ONkJ+/cHHUhIhxTL1wxtVoP12ZdoJ7qGincatIapOjhd2Oa9Jed7Bsg36IbapZXqKVa0lsoqKFav94S4dqs3pknqmFjJa+sKEasGSwYFOSeo1kmXlsmpVkVM1udY0+nGGcd1JNk5V/aXW9jSOhcJO3hLxjpoShB6+mko2JaZjAeu7PvZRgfaobP3dK5ai4z1Gtd2Q/daRna4WHrz57aY+h/6mjU1tCso+Sx7RzobFXoLuCY1SSnZkot25Tu3vnYn6Chnlb7gWcdXJGe7xIqGYnJmCTUDmQkFlYmZF5eHQ+bWhhdE9iZbpReqO5pJtfZKyXd6KLcnaKXXaRN19Pb09ruoGdjmyrcaCEuYaHhF2Nn2JtY2l/mnF6iW+fY1R7fZiPc2u9hpOCrnWCqsZwd3aSqP9tXnJZgDOwUrp+eKiATmjBbGS5c29KYLSxk49DYUlfR26lloFgO7KMlHiTVKFPXoudM2qAqWJ+abJ8aVWIhZGba5CKnWWGsYFgfISHcpKxlnWVf5Wzfna4lptvc5J/ZZV6fsNiyZNtq7JphZSsp2dfTayFbq2OibaGjLGrXad8h3lwRYpnb1aXhZ10uLZIoaVtnueXgGhUcIWxjX6BfXN4p6CGhZ9tnP9yg3ZVeFBSkKmIkn+ojGNowWyQXHhffLqnhHihjVChl3rohUxteZCRioVlvGp3bHIsz3iGal9vVV+DV4deUIJwep57MoptnGUre2aXrLKgiYyQzaxEcqVjSBtKpHBnTp1gUGq0g42goFiyo3t5qUyesqVcO5lXXIehN39SjFhymZR744V2T4A4q5RVV2JrgYq9laJmc3mfanNkdNKXyaWUdq5MnYqW/457j3VZfJKSf21nFKGwXQGzbmt21O6kqvqLc195mqyc022WfmulhsHdpTWdmWDdaT5wYWW7hFLNXT1/vcVifqutOv6PelFqJ3qq0WNUgluIs6Z8r1/dZoO/ZIJqgliAjHWKaqigZqQ2qNBo0GlZ1K7kYWNyY2NqqmShXmOjkpnQb5KCWkZiSZrkKOlpiItyIXxgfIeH/2qJtqlRQLKToZWLhnO7hXqKaeJ4fT5wbMuQk8t1iWx2a5szcoB7tJZwoo+MZrCuonh6fMGFbIVuVnZqeEBPqbdrv5eCkXlchXBbpXNoX5GJaEt/wbWlmpe8dH9QlZmoV5GXrynHd4jRbcRvfp9NabG9b790qFNmQDMrhQ8Fj5pujYOOgXuse4KXsoBOumJtXSKiuEepknZ+0o4JmnREsQFmw6GNU2mgQOK4xYqDhr6mhkpsq0hdFkwzPiqIjng2xnqGq4xqPXqdYxl0pDdnl8Foe5qB2LZRL3mOo2BuqZ6YXrWxarJglaEMuc+z7kmQqXRFiYWiioiJqGtYbJ5OdY+ZYr2+qahJm/9PuYp2OdhUoV2zXL6Oo3OzJGySg49ghoWLX3Mdq5MWxJOAH22oc3SFlLpyUFtkUHdzkJBvSllkg32uvGwvrJKydWZrvXeipolZlpWVYKhdy23Tgzo2Z2nQd3F/Xm2FmUDcYohaXndSSY2kQ4DJpP9caH6lg6A6YnKk0kplr1mKE4tldJ5ug4uWmH9+Kl9Kh9d8ZHd+Z3u1iOtSdGdDo4mTjsx5KqKyOJxHZHymb3tfcH5zbpZHmH0zS4GQsZF8boGBo2tbe0FomX+BmFiBWGSnaVt6ZTCbbiJ+im0jYr2dZWmPw3ueqWx1abqAyrijcLcmZ05+xZKjdplqRZVWbHqWo6R0vlarjJpGznw9cpkxZo5ccngBr5hXvT+Pd2OsbkS/iXBloUVXdbSOkbalczx4a4qrk6Z0onmHbHZoinduHU58vW9cflhyOoBkdMeLioGwlnd3PJN5dKVnlJUye32Kw3l2o4GOh39IWIpqvYx4naVzkJiFUXfabHQ5kFaUYmKPYacnXURceo1RmmKZmHdtXUORqn1YXJEobIiBpR2jrHhnkXJSgYVa/5dZM5S2umWcaFJ/Z3dgeC1EbXO7pX2eqXhnh0x9g4uyoGekX2uXXRJgr2B0iY+RT1lfapkheJFtQnqGpXR/gV1LVOCScIFSgatruH+MlHd9WmZxsnSMXfOSgou9YGmDdOFr3rdVlIF9o0uBFJ2BboywhJdCsIaKhnV/kOCOX71tr/+5X8BeTYRwXrxYjnVJeWeLKU1qb1WYj3ZVgYaWhVXItMuQPpNxRWlJmURzgk+TpZK1Xnh2cIuod50TpoWDlYpNrV1jlH5ii2xbn3R9cWqBflB3tI+KpE9EuzeGYpxC/4+Hd3VjZ2pJmpuAhWeRoZ6kmVOgWknMWmGauJRoX1CVhHBudhI8cFqPc7takmKrRrNwh00zl5Cie3F8jJRNaX+PZH9lXMC7lz5bdY5tirp9m9k/dYqVz0Z5opNkcWeXLL0rpoBCo9uZg4ulWYJ+SmZJTYarjHeBtLKUuWhOXLKIpnKNjmpF7oORUVleP5NuhamMmgF1yimgwmsnUFdxpHNoUonagqGQbjB/Vmllypx2TMSyu5qHepGvk4+LXTicfle1YHGFZk5Ri19tpJl6unF3KniBhNtORi2Ku8VTepZRuISCYr2N/4CLddWXkoaVZSpmV4isbm6NY6l4Y3lOp2qdrHNWuminaGlYYFwySo15ZFqGSGBkkkmQaGFzd+iHiYOINWdtfomXfTVziYBuYJuLmnI7iGjLcl66gDJFbIuUXoNmbVZTmYCMYlWDOXuxVq1EcaVwhluDaZGXmoRykIRRopjBxG8/WpF0jZ2wMm6mji2weUCMlWh1vnV5k2iDhpCPi9VXPYJrnD0BZlaCen+SlL69pLKPP2B2trSgiV16rqZjSlhleHqfh8JprG6Yi3JdnHWWQ1oogEaTcMh9iFiQVLqnhHiJpV8+vX1gk4OVe8w6d2mBXHmeP6B6UaJ1iYiodH6Ci2OviFSGUZSIbn1TZIaFdqKepnOef6qTep2ASIZ2hjJij4CFok6PgENtSn1nnJRIj39lQGmivHajWlxujl6QZnJiaYV8oqF8pHSFiWZhlEiUhHO1mKmi/4tddZZqeX9wYZmSprN4YJZ5uWKlvnGhoYxbLJd1Xi5+6Glkh8YhdTpwa5xQYD3fn1ZsR6AwZ2BkMumWmDaku31goIhyMZNnaaiUcZ5GrI22SrhUPodv8SKNvN5SiH6kdkhLb6PanGN4XmhLyCxsj5rbsFuEb65oITB7K30kfni0jAVxwoZ/Zr6TpZAmbmJhkLmN2WlzR/+QacqPr4SMbytMkajKQ6CKZYNKtaiDW2M8QGxSfXWh6IuJiFpvjYNk4HZwU3lujjmONXduyj3EXFKBXOKip0UBn8xnSeaIOmmEeXRyI2Beq6qtxFtmgIqgklpsdGu+vVOTc3lynpVrjoOyalt6i1eKrRtzhJtoYJCdZTiKkB2ff7ZadnpWXLouoXSEV3qKu5jJeF56gp2QZbqNhayyVJgwdJlSiHy+gY9/oW2uyX5/lJlTU2l7gaqLwVqzYU96aZCChbfIAS6Sb1OGRKWBknynUJCDnZGPTVtwP3WEP3UyiJhQY6ujZV80fQ9lda+Ho6Vyr4CUb8yRpWx6s4dmRD1Uj228npRck5GKazKfe+xPoaZhX1tUm8eS7o3OjKpqeTF9RLRBhoqxorvXnKORX26fZMqblK4rMHaxhrSqe6xMijijbnw5YaqhaXtCcDp7bt8lejeHxlaiiHKRfT1tbT9eUAFEvnprW25FEFK5j4SqZWqUc5+lbFXgrr+aqXbEdapda6GWbIgZU3SNi2wej2KCrKh2hae3q5fWfM2mrKhOga2zppOOtlOYa6Rg2XSg2MBrxWnDs00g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nDVpzWZv84F2O1RXbHLXcJyAc3GJuWF/cBig6pRtoyiHFpmcX4WLYoWdiY/F00uQqrKqmaNZT0yDo8CsaoZZmoGYVrq5kS1pUWd8S5Fouq+adGinfqc7o3tsjmx9fIuXpYVlmZFIqieu3pOHbZxqfSqJa6KcnXulpZJNW4+9kLiDJlF/ugxGsOpAoFT/nTCRvLh6lJSo11c7YkDEgl3DWFNUa5dIW6SSfHCEUJBVcMVcblimhX9MUFnQKomZ7YdyepjMXKq7b69EQl2TXHWLmr5RpoZjbnJpnGdlPmSttrhLkKl0fbB7P3k/u8aTAWGIo5acGJmXjsJ7h1+tq5qnaUyMlIKkwl2J0aw7Z5etejiRk313lo2OZjWNHlqhfLmmeM+NoGiU742dl4a0e6DGVoejYUubmVd+R9l/l1hpc5VYdGleSY6XwomQcJ5dUHBedlXdXaF9b5CHi9FgZ6E6eZaLi1tIhI19amQ/XVFzxoSfl2knTNWU5WRFiTqgaZcUleaEW3mFh/+Wm4RHlI15lz9sVYCOWIKIm5rEe1ZwcCS3do1GQWqHmTx0Y4jqjGBzfWxlXIWPqHJhjD93eSl/gpN7UE+Canlgb3ZMlsKJ0shgl0SgbEaAea46opzYRFZjkahprow/loHXr1vFUbNNgDJjhVWn222fr3xjbAGFr5Ncg36st3t6factjXtwLZSFtN6uhcN/a7tbdqlgrot0jIKXcHxdoGCMULXAoXKlIpAsvV3AkTeIsdJjZa54aFpckXKXXWmsdL51ZdB3latJfYd4VWiRkmd/gKbOscidmWtzh1+tWJaJbZGCoFOHYqyt/2ZyuG+5inKMlZ1PoIResHl2qJWfnF2LoN+fpYWOqpNYcnJ4qJa7aq7RvIxzQn0zTsWGg5ZsO7qKQi2COJtjfU1Ve39TqKw7dbLlt0+wVbFiRTVpeBZ/sGuPPN2JQ4hCXXetotWWNFmGeV6zjppmwE2ciS9ZmaeWV5xtd9y3gqbgnWiJPG8tm4lERrk9iJrWsnCTcmIoSHyKW8mJiHWilmBvxG6Tglw1qIE6ZaKXdIidK5ZWq1qzjTTQdIWutmtaj2JEklL/f3jLVpCEcl8OhZVEY2mftHZuhZF0eLCyapadpkqHXHeTm2uZc3tafKmGvFjDmLJhq5dfanGnPY57nWZlfX9nk5KlhKa/XG+oimyXO4djUGet/0N6X4hzo4OCgnWVVo+GlnargWuqnXKOcXdVQrs2sIx3bXdPsWeYpzqGg2h9dHdeaVxoueJgmCp/cZRxsXqIx4tkXS+GOGFoznDKtK+wi2KyCsk9VquDeWlvbqJwc4VZwJZaYWp9cZuCam+KaQGDkduob4lWhVRMLYVrlbaHq5l5uCSfp2Ypg8hTpHq0LVKyt2e/YoJcgn9sY5+sjU5xcmCBZZp6dGp0w4t9enaNhGl3gmxLPFaCfKFYKmFgUY1MvbWZlnFyeZBkbW09aoHFmLCOtIpm/36CgJSEmp/CM6iEmrKBkqBerFZ4mX6QWm6Gv4BtoqdqdVyhs2+wb7abioRzfYNrPJidq5CVmXe6MMh1h0d0e2RbinqcwGufbYSbbWpvRGCDkDdKc2yZkoR6uDyMkmF2hFF7Uz95jKieu5SZZZJQGlG+TKpZsXGBOnGPvGG8u18BPlGZaWGIqNI0fsVUgDldemFMa1SOcdR2jI1nb4lRkIidl01fp6h7HF1e0FzBdYSpkjaqna+DWVJZg6VnpUtmrnl1d5E2y7xaVrG0ZFGbP7y5fl8+YMA9gTtmlJL7doFgRtYxfyOos7CJhp+ERnuvf8WGiHVSYn+drptOY6JZYAF1l39scnW6enJls02Te2aoVXlGZXZ1ZtFKU9qJS9fYTL7NiWiPZU1ljVGIZFp4ZnFshpK/koljaoaoTUujRqdekHa1h96qVoe7eb5KkoSdTK6AiI1Ql2JstoJhi1M8fmGhJ6FNNWvHmUaJjYJdZYdMm2upQhFdnWaWqMCrhOJOttmNQFJFXaGKZS7lgXp+TimrlIeniJZ7V6vRi2ytpKdvajZgoDqKj5u2UspGPXR2tWVlzJOGYLxEsq+QWT1FnH1lfgqoRqtlaoV2aRhdUq81b5l4ni5lxG7KiW5TVVDktFs1WG42onByAWKeVIN2om18g4e8s2leqN9eb4I0u6dUSGGuXm+MY2ymhbFWbFtEXLBclVGDhaF7eMFGuHVVgqGCU6GEuXuPPI5Xo02MYJeklW1/gI9xbFFmoqV9oGSFi3tfk3W6R7GglZ3Kn1R3fHVMsoZ8uH9+S4RXpZhngC3BLW+FT/+wczBej4tUdItEWz91S01+f4yrX5l0aWigqpvCoqx6X5WbrZR4aaeKkrGRc46pdXS2ireRX4yWVkrRTrNpjEN7gHlWaXJ/zLhMipCGfXK1soXJ229V4ApbiER2qYBGUNeLaWhAAaJodnN4c3p7l513s4aYQ4Bfb4qMaJjgll7DZjdcRExtjVuegshfdq61pmytN5ViV5KeNz5JXJNWN5aaU7JwYKmxg/5VRs1wrqdjhnqSycbEiZxxZHycolhJipuOiLNvyYFBVJtvaHqET5BjslRkt1LkwK6CiKSF2sdQfqlwZ4mfYaKFe4k/ztK0hrtwVm+koVmCaYOMf1BGa6qdNv94fWNiqJPon9N9h6+rN0C4zrU3hgGzYVCCnRxZbm6UOHZnsWNxc7yiltYroZ5pglluX3U8QJ2ZnLucp5iqbsHCuX25nXzQcHpSsHh7aLVxn16fec+lgGWXWS6uNqB2bJcOnX6OyYmxtW5HNKN/jKd4c221l7FsTlZzhj1TkYpWTVmFZUyFcX6FoXGKRoVkelSCiHqKXIl9XF1hj5d4dJWjjH1nk5KBhlVgP2BhZXt3nbZch2iDlFm1f619fX2HkHFikmuqcGpzgI+NpY2KZ32JbnRzgXSacmSmfJuggl18gp+BaJWMfKCOjY2RiLGed5eOnlJwi4hvcapQ/2t8doKtbZxzc5F2o5F/hcWhqaI/l6xoAXAtn0HEWuN3uFd1e5BUlom3glk217SNrYVAZJqF+H5wZo59JH+EsN3PjJqsh2arrLO0hVxfrHzSyLhaVVON2HSWpwF9l2S62X22VrCmTWx+hGEtWWuAiFOyZS50jlxibl2OZ5yVIZcocYKZcn1pf2XNhZ1G7kmzg6CjnKiZf1NksJxfK1Zec5h5kXR4h12VVn9/VqeApGhoQL2MaUuuin0cOWx5YY68PZOwg11mdW/UpERVcpadd2hsh7W5cGM5W5los3penlJ/QWiFZ5NNk3PAfF90bdRArKWYdG94YsCTZWpygXN7ZoWUrrBzlAFwiXd0QU66ncZgjqhQdiuZnlKZjoljg597lF5qPKaKxcecjXCUYZZ/ip163VdkjliJtnd4aNgnl3Fpo1qUk5fnaJuBYU6gdrdqvoyms8OOvHPca2ygjoVjg3UBmMCgPaKUZaWAmGsqVH+Ye2knmYiLoau1LIRyZ41reECGWU2CrYCSlqk5hpxHboF4h46EmnRhYOKFjAx3qVCbgJp8aJVxlri7cpVuVsSDlWxSiXKmYm2XbnZmYjOeaJCfhH82mYIxfaeiSH9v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Sm92nCZaeWNoTWR4roFQfEFYc0ZtOXuN0YVsbFWQorimaZRMYZiySXABZYFfSmiYiZxGj9R1rYhGiGV4QVTRlHGvilJnR71OTZ6xbnc7frKqi0G8mo2Vj2eujJDKTB2nNot/VEp8YF88dDd2jYORijWDWU1XbWWWl+iNjYtolJalfJR6npM/VYijTXORMZGcVIV8kYBghMU5gIqbhqKYuXykwImBnrmYe4yoiJBv0HWOurdWtmBbrqGBkI1EkIhxOsYZNllxqTxtfnPdfWmGf4+SLIBgcK1WaFhcqoClfV+Rmpigd5hSjYZClWC0lEyogJJSfuWut50ycDFWmJSGTA6nnSErctqeUFoBV4CYq5RVQ1xm03Rqv2FXaVBseXNiY2VjpVlwQ46jdGmbXHqzeF7HT9CXi4GQhJGVlHx0oz9pU12qu4GGl2+to5VmX46Xf1J3mG5nUW97w1lfoqOMQ8VWZYyBhqCEbcNDnbSckYqIXXpva4+exqShkYyFj62GWFpYdl58XoiQYQFqhquTVpOdnJmAS4mMS5eVbJSwYgW4P4p6UHRdJFxfj3uqmfrZwq5zurZRhTLQ1Y6xcp9Ul35jXKSP/3iZEYqXUMiJWayZS1DrjG5JWXWUlnheMoE2bVrFjFVaeWByYkiXoJVdu1OkUT8IkplaX4V0qq07cI1oNIJqe1Ctjnk/6362XVbArauNLZVyl5dzIa94eLdDfJSxcHGxWkc3ZJ9Fw1Ri0nbLOFw7pM/BgrW1jlnAmr6PAUTmvmpSoziMkmEyqqfVx7x1ek1IeIrkkKRZdKpecYh5dWejiFhtVzuKZ3mrN01vV4STcpiJd5iObyXAQEKVcZRSgX1jZI1LbYLsq1KEal6FtVNqyZnMjW+kNaqF3XG9gJK6SYqJaLaZg3bhhluSYnOQj5c7YXJBgcVzgGSj3rGyYEWaillxrZdr/3BywYGpm2CYr1MjiEGBiWm4fKawS7hqraB/tLl8fk+ddaKml1ONmEGmXWeQnHKhcG1zeVFWxYqERn5kko6eY5lzbKx3NpJ/W4BMjYb6WMBCbHtrqLq0k3NJxq6gP/mG0nAzQcWZhoZJeJ7PcwFvdod33ZXJX3grcCZzYNjMlTqDfFRZeiadQpTkQJStxwdPZet44o1/op2SabJjtJBWsEpkuGx3Wo01g5U/qWOfMGXHobhuV8tnnqt4WA0nNYVoyqeIREKpf0RLSGzaXWGHK6JrdpaenwHia3Wtgjs9JomrfpzKcD9OrIufr2VXfYVXFjOccoZJZ1tBoI6sibhUn2lPWniZZEmJiN6eiI5tl+YVlF9XsDQNdI0wwEYakXvIxeaL1n+enaKbRH5tk2eewd5IjHqganmAvjl4eIEDp1bdeKyPfjiOddTRsH1ijzt5R6csZJmsZWabWH+N8kdAF1WayrVng2djuZ6FgVmzweHVAVGcfU19bpBZa30S0X6DWsGSvcY4ZnhJs2IJfI6mgmd/j4J2p0OwqS2dk6M5gpdknYRsrEl0q3Bki6WESo+HoYrnUKtXnbVC5niMZX+HblpkrUllHHxMomQupnwoeFSHY8B6lEU5tni4UH06VnC9h5W8OomCq4YjlI2dniBUqGp51It+PXGHQ7yXp1U+b8SNqft8c31YqH1Zrp5vauCCuIq9hbnLIKN1dplzWYRyW0hqV3BudmyNNxEzeIdqZHBfl4lEiUSHAWghYm5EWFScJbxxj404uzqdx1ztfNuzYqWhimS6qAi7bXyNmKpZtEqbhUm1/95CnRTJwDtbzEel2JbWYYpqkk17lVhEbqiceJWHaUsukHdKd6vSfGajVqNox5NymWhiXumlcqONQIOyWG+Ze4tXcKCnVG+LBouWa0jBamWAWoxEHydcWpl9P0hvvtero4GDkX9pnrujgn+SUXY0bpAromK3uL24PkS5n1VkW1ecjI1kymiofJNqUHVxnduTcf+Xn0yRiIN4g4s/gHhwWmyzkWGZd0jKk1uLvJp4gYFvgEaBrFyRY5NbfG9km3esbnaCiFbRh1t/QCQ/bs92w4R1gHfJkW6gfXWHSKp/clddfWeIlYt3uYNah4WbPy9jgYF6W1lmWL1vqGZ6b3z8rR9zLGBlz33bibdKmcqYerm8qm6DabR8V2a0zYVar4uKaU1tRqXk7F6jY13EkkYBnUZhollXfFFzqH1323KpdKqHGbNkH25WkB5acJt3c12fkpmLa56Vens2pmyEtYiasV3RbnmBkCL/VY6POo+PN3Y+2TJ3S16UQ0+IVjpSzatuTZhiqzFbcK1Xg3LTP31zKnVyHsmKi1ogQX5JbUi1mVN+ZOPBgMH2hGt/7Kd7gcLv9yw8lRmoxcFJUqUohTN+PqOPU+p79I2YKn5uf1mVTU22WXmkIYTadBjdfXCdiMGMrn6Yctd3a63o272ofcuLkyKWaINtj26Lo1+JfW9rhYWbxdeNg3uSqk3NlJC9q3Gei6WjOlpnj1pJbW6FenB2ZI2gzlRijHIzbXPDgqa9gYxKjnBRW4p7cYN1hojOfIGBho3Cf0phk6dqaXdiAW999GC6n4F5b6B8rlqFdi54U0ChuMCldaYia5BohUxUeb9efmNVa4gBZ2tkVHhFOXRPtabawZ+bZc6Ss5AwR2uCfHaXrJKjmldiiHymbIqHqodaap+zc7PLiphl3ZqGbWRydjpogpF6QmGEsX22vkpZXYSwVaKIhpN0sm4XW1dfZ2KOeJdbco6lW6xrW6ppn02lo06YU2i+LqVnf56gkoNvWId0gjWXmnhmrqKAaqd8nIOmj6N5SFtTjloqdF6RRW9yXJ5jlmJUPrqVk5WiiWCHoJGssrp+zKLTeoZ5do+JWIuHS4SZi7l5hVdtc1iZZXN8gk10k36lc4ZvYJJ7jZ3WoXNVb5+aAXSRWe6cl3F9gZuXhn1xk56iiZyMW25HkJ6CQmOjkrFiT4rJSqGuxY2JTXKOf9Skm/9tUplPWHpmNn9odZW8ulSpf1Z33ZR9HluHbHFxUH57la5+gkKHZptlV8VllD1zgpF7njl0c29ugXlWo9ucuWBybmZgdpyXfmdqoZlMdB6EjKdpUHFqfqSoeMKGn6xwkHWBl65NkIWuU3yXLYqDTIJeQpwpiWimumNwaHrwtllXmZardEOIZaRp64ewdZ+EfJe2hDFJio9nZ2FzesaAaZN/dp2bimCjrYyTapWvLJ5CfT5+e3KaomIpmoCMp32QiX+StHJ5rFuoeYdj0ZLaVnunVlDnx2aQ/6lqcGmlq0pSSmNFb8HNrEy3mUpeWA/EpcqGbSuXyMaYY2e2aWxDS59qIEuscTPOfHblG4ZrfplwTNMeO7txXWlV1bF6uKixl8cdubxZA34xPFX1P05gp7xcbe9spJx+Z1dwspFShpJMUGvOmkSOwP+zdqO4jo+zhpe4fLPYV+KYolp0TqnGoz9dS6V7knWHYWS7icR+b4l8e2KVXm+xjrtXV1Njh3usZsBKS3R6fcJjjGScd4ODaIt9qkSikJOhaP+grLx90GiwtXZV2x5+XqJwdY6jSqibcpKIlySeiXiKmYttZKCJZpKbaHWgiCDDhK9wSWdkhqWXjGltZXBwYYJ7m615fJtqapiHfKhiYHR6wmOlrUjJgVKuoUSajYi2io+Dgz51bJ+wtKKgesuXk6Npqoi9O2iwgb+ZhXKkkjGEcqa2TlaHmZ6NmE2CdXp8RsCpZHiwmLOFAUdRfih4kt/Xuo1qulUl4W2PwzGAYogsb0e+lG/BdnJ5wFyvr2bFr0x+rJB4tJCXXKSfNYUsqiuaeliVvJurbLSHisGRdXmIksJnVpGUu12MO3KPp07o9Xv/fIeyL5lqTl6JU32vuHBZbmh6Y5XJb5ygn0DIpn5MqWl7U11xrzhrUHWJh0TCasGYlJyhi5dlu0SPt3B0eoGDpDy3kDmDe2WnjhySfG1bYMdtcDy5W6WdgZ+ccpqH2IGWyX5inJCYlZiJp9llTVWGP3yFpGuLZKfnmJxrZFwCaKietL15cYorcGqdStN1k213tTh4fcTB3bk6VL/gmeSIikFjQCeZS4Sg/7xpdI+R05B8lCd+cjyrXXx4gXJ8bqEv8JCwp5iGNZB9XpxBX/BunYg8iX9xeWfEb7yakI7/hk9nn4B/u3dBfZybcInMfGi0gJA9r3qK1buUamnHk3WsclKJlbGVq729ooJzpkAvf6FpUqrDwIyCmYRocY5AdG5YdJeJQWd31GiwbNWxXZGcdFizdUuqlFxzP6B5V22tSlFvY17FaHixll2WV3J1OohseXNmWaVmwI5ujWuOaIPTiXu3O4G7wX1igmideNmNYHaMn3hEalSKfcJ7nLlm3lideZVspXuPh7aHbpBkd1Gli0OOb012co7KrZV/jmFrpvaBb0TkdEmucqyTiNSAe2ecaGJwjHBelnLcXqnKnl2BWWBR/51EXpiKhKK7VX1ui5tjnUVWcnF0JYxdXzqplYq8rXyc7HhkddKFYM2FpptxhXtyNqhNjEBvpHOUXKJsjrp4RnmDX6fWelFzxDC3YVixXq5Sah2WWkZ3vCRxqHCzcY6NeZzWMbu9s0DDtcFqNoFTna2EpnQ3gYyko0pbSb9ngpp+dIJeAWlahuGalI9cdWorpYR1fHiaPaYIh4tqf5tXnIZWfqzSYaenmZnGlcdnnIKxfmB9c3mcvo2BU5l7iLCKc4nIdpiJblU3bWrRcaBXikhpRsFUq3VJdKhui1NBYnZ71I1bu8Mn0lZHV4jJdaGQhnh7hJc1faRnjsC9mpByl0iRi6GVlLi6bW18xomQaB1kAb/mMGvcjXVEYJW2IbGSaHhwfDGSjnVcUccpxGmoaHhVwUsvhLFPf4RvEpKYfmSPoayR7Et1eSNxTZlEoXJfeZtxTSiOL8GHmN06fY+Hh1k4k5qnadSmjWVwjqKPPGx0gKZJX1o+S0J2FcNxdKNKfmF/TW+DaMaEoD7/vXiWfkuyR1vFnIe6XltXq0eOxl9tvqBhqlaOtZx5ln2GiF/OZ8WJj08mXHFiLnprqVyOlIhPm2qik3+pP4yivT6TonuQ1IVtcH6ELmWSjht2cHyld7BOqXFN95Gqha4/cMf/XoqTVprs46VxeTqiq1E8j4YrR8OOUVlFLbCamYqmhVp7tFl/UzBoUZVdZbe8VpJnnVdfmIiWacuKr5t9i5l7lMhkcYVoeJF0p4JRxa58UqBxzaGflSNRoWaFf2VpU/+Uv4Vpin16g5l3cYFxmrBsqJpnm6RTpkHTfHioaYCAW1m0aWVndIqck45tQZWWX1yojYiFkYOpnXBygHqKsXt8codN0m1shX3QZ2M7iWE6rrCMhsabRyuDu3XBjV17QzOIZq+Qn6iXoWyac9U0wHlVoa5tfmKWYbF9RIyfenhCxntwg5LFQ2eJaqG8fCtBxJmwqZSwelNE1atgcpMZY8qxlHGnRqFyvU+Fk/Frr5igtnakUHj/urSCa1fGZZqPoIWTmoqESlZcb3TRuJOQ/qNYvHpcnYx7ZouKe4lgTaZ/pqujYKGrhaM+en5uXSxr13FWRelGQoO5nleheJCPUHnNhbNkkeCbaKO2sVtac4NjqWtnhFWFZ7VVoH2GOoCKkz+7g0ddfJFqez17m6CZmZFfcZvAdVWdlV59xKdd/zZKY5XOPc9u5HKYUc2Yb5GRcY+RgnxCgXNdWYKPjYRfm0lybXqVd5R6j2WEiFpPQkKqtkaqcY5/S4Gkn9Rol2GO06fReb19wEhxSXuFinZOfKj5cEaGXHrcer8BUmGMY19XtNyLeaJdZFtlmXp7pllhocFstE96VHBJVVeEsatlmZaOVX910nW1abI1iU+ehLHljYmUsHeYrXJjBoWlIYqUTP9HdQ13iqykhKlBIrt0L428qziagUOLiWGfbV2fWWfObHpyda6Sk9PDhlWJm4t5tHK+XG88eNSeR5lvj3lunc9ItZ2XeqWvjJ2wa2t6NW6hgZ9YqnJXj6W7trmyb5188VCCxaiVlb9WYqDGpcRTfL1gd4lmmG+Yb35HgTy1W7pJ9WHCgdPYcnlAY421yIGvkki+WY1il4OHeuaPbmRoYkaAwIRDj5xorGB3XZmIWHqVjXj4oIhRrnu6aJSwi3zlfJZTkaeSPHGAZVWtcn5ScFl1mHoBblCaZp9ww6t42jWzyV+lbbZ5cX48P7mJf3GHNLyUfGpguMv8i4KHdK6YjHZMUpgx1B9pY4dJZCK1HIpppn2QkTB3YJDRsWyZL5CEsUvaWJZ8r2lPOopssndSM2WRYTOmyU73Kf8lo9WGZT4obfSYmKF+XmushhMmMbS2b8t+P2SMqVafhGFYZoyywWWAel1YhLtgG4lif16HTFCh3a78K2d6F4t6g3JDv4hWXXzIRk2tXbbDpc7efkSF8UuzwYMPo26b2K3Bny3TYWKLcWhLpmKrLoMOl4mNj256wjmT3XOSaIVr/5tDpGhockyzlUBpan6QooOpwfxpgFzLRyCRITRlyag6UpF/O1OjV0RqgeId14V8iGJe1Y4nL+55dbORQH6LuXJ8pnKMg4GJYLKW/0aJfs3Bo2XFt1O3W12okpGcX1yLZkOLfGA8Y6R7iWiZWc1saRrFdp3ZVZTP1nBik7A7QpRKypRTmp5Igth4neZOyeKWuXamx1VtWoiGhomHdVVQY6CPiHcpmomVgpZ9dn1uSOSNUtXUgLVb/36hp6hJqjGrpt6k04aGrXZ6i4nAg6rOurxgX7i2jl42QnadSl17cWubenbIvmRgqE67uL9vepG33cGiZFWIOcywoR92q0VFc6nKV2/KYFzZiNSmnqGWLcCtZXtfXpHIfKmNfiBaqU+ck+5ZaHqzrbeKbaHGva9pZBqDWxJReaRxsoCJm4aBsLl2mWqdW4xQdgF2uotlSfIjhsCeZnldPHFqhoDAhY04mHtEhTe9K3YkOkF9t826cr6a8MBFaIp7VFyIdI0zUEGmd5xvrkZF1nzLvlxhEW5iTL7vd3+cVGTHUMApg894Y6XEazFcQal8uFYQp1ahpcSbmpRaWJdE5TKrkpCXfrW/l2NfcfSJL2esaJ3UgNJ/nlC7iLa4XD9shb9VeHG+iC86Xp5HuXp5eY5Osl1ibn+QtQ9silt8sHB6C1eCnJJFZ6Olfon/uq+AY3BRgrJskGecvdmVHq6AhbSvkG8yVL+uXLSqwsqFV3J1RWmWgXd7ewndaUJRfntExIBp01p5fHyyec5Uc9yTmo5hqaqCiDRhjViGpXqAk5IxgUfVTWt9VJNOm4BcVnVytEq8hrNklliFyq3sb15UuHu7pEx154VMjgXGpXtSCnq7ll/IV1uwkECBY6Cnk5GGodMkWDleASqUZIhghp1PhI+PykKhpWd/NndnqouflG6KoaNtbGpn2ZZuXVOYm354ipR7jpGqSWd+Rm+rHoafdLZFnYBtLnB9hH5tSE+Popa0amN8WWOWRU9XTqGJQmtqjIKPmobROoXA2uSsoGZlNy52qMButZltq5xomKtinkpiwZtqvLPChou5glKIR8Hm/0mcnlt9jjh6n3NTlVnI+TT/M892hG2AlYuCcb+7U799Z6X7a08asMeFkEJhgEpyis1wz1Zn+1BntcA3Zmxgpnagp7pFT5NR1zKxvYLQJIG5g8luSodtQ4ePodmlVVqwF264cHJffLTeb2+0mVKXhKW9ZJMaok7ef2dudsyHePe/lGuL0itqgc5cnr6Lb2l2pL4pn3ZPbkRsgJZKU315QHGhoHGgpx02REqogf9gZtWAjEttsiViYX5id0OBlpZ2Z7ysR6RgcGvOTm18cYOFm8dARjucgGpVfloQOUlcu5Jsoqpqoo/pX76QT4xtcYgeeJFedLidiYlklGCViZWGroeuoo2Nqn9uXnJiEJdlQo9tK32YoE47LHKcyH22b0pfb6pyZumVh4ave21fnF+c0l7jilJuVTGWh3RKiXSYaH2MiL+AQkmlgWSGfKZxe3JRd46UJUJ1d0vD7Fmbn488Vlx0iVekcYaw/14qhm+QpIycyYpKiGtnsot+gn+yimp+oXpXmR+1gKiPXihN/01mj5dtWGx+l3djR7WSkDx1hn5aonm8nZloeaV+dnysNL1tU3KXWa67u1SXQoxCrGtLlLR4RH56pbqja5T3cH49lpBVkYRZdUt1THYegINghXhPmHJnckJqmsQReqF7aZtiUKxlU4dBdmJOkqBulneng3+TgGVknY+ljcYnf5E4Il3NGYitVFSqdpSRW6yZNZk3xzVOlCpci5SVQpc6f6SafWF1zXCPRT1qi6auYD4xh3+A3zq8gamBfGdeo700j3uWXaiLfZ+bO5K0NpWpVk58fo6TgpizcBVdr0moM0WLW2enaZZ7YwErZdCNgBiUozx4iKdLpWhUBIOZH1iSb6hnguNpTX2Yc9M9kk5mnlSIWa83W3xpS5Q1dSusbIPQfNY9mbAwfWyGcE+JV32Ls6lvs6Fv1yhdZv9mVsujMb9ZfYykNFgttHtXc216hRt0aHuMwIw0n8lrSH5js4CRmWitWIaSa4Nlm573p5RgsKRkcKc5r4S+clNqq8ZwoXd+hJmUtF6Nq3ONPVqLllljXJ11oM5ucmKhn36CUVWatIjAnaacWP9/f1VRaaxelZag73armjmvjmduhy2vUKVMQXqXk1xdlrNrh550qKl6RoCbQp14m2Bsf4HHKFmRbYV6coBpNmy300mipoGZToe9iJ+JgZy8tHlbWLlTbKZY6jU6Zi1/ZjBlsJlXBCE5Y3WRxz+eeKeExD3rOYNTrJ+rfLl/gVylhmxShj5zjHd/H25YrprBek1rnbCWgpOTdlgxh5pXtFZpYUdrT1JzqHH/geSB3EbPfETUk4l9gzylOZI3gIr1UUx0aIx3UIHBTWCk9GWRc1PDe05cenkmJ3F7d7d8RY+Fc0ZhHV1AgWuYlX2ZVKpKqmN2S1FcjWxnpZb3m5yQJ6posi6SQ4lCxGqMcI99nHxpfZB3nvJ5kU1wZXpnZmSxo2udi4ilVk8wPz1uynhtl5yCanRbqmSWAZ6Ad3hta6nNamu7akVtTkeXmkB7kXEmkbC2n4F0dJ5wW1aSu7WqLEilOC9Av3FidaCrdYOjLlsduJiQk3c/Z9j/ZWdRWrd0bHF6jVeKpqFXqH6RgXtUZnRuiSRmZW6Ir5F4uJwf4LBmyLFmwjJ4oV9krH5thWx5kY6/TmW/3ZkyoWyrOGxTcYSi8s6NLJq8xJvNrKRy5EN2h43JgqSjzLOHnuJPgqBUfXl2WJhwdKemcWp/1ZGujrF9hElmblkBl4C9cphLdUtrlpSgUoivXJSMb3Zds4I4np47lppviQJ1eDqJaYaNTXNQsri5VoKesuKDiVBZUI5taVqJR1NpZGyscnpzl290fpB7eFNoVmgyaJNkqllyemWnZHfEYVRS0ZU6eGJ9eZ7WlStnkWh9godqtpdDZHx+hkiqSIFloWiSaFRxSmuPV7F5f3xzTGh5qoQafpJLL6eR4paei2Kqm3yXhHDIorjdociZlmZuXmNMo6WOi0lglbvElHmXwq5iO6yRXtFfbP+Bm1SWiD+Opm+CU7tJflQeg3yyb4I2iaKZpJ9ezLaAkzCDlqWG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j6uoYM2JGMK+e1eGfXgxEkYiWKFsrsVYAZuNqEqcjJ6dZmnAVlycum6BJ7QxkaC8OHW4YFehhFh4u67XuUA2b1tVrW6Agn2ngX2QtaNtbaGSmkzhW4NfQm+XhkmVR1ViKcF1OHVYymeQnYFojFtDWzyEnJZyr35srk3bAZiAvlCnUnyKjWGCUzl3b6hfZX1sYWJ8hngpkTemdW6KEnt/OonPeEqPUE4xUngwXE+eMWyRVoGSdpiSjKh6nLBAtsNhX4p5emchxYaIkaSYX59qx5dBla7utlJgr7Bvu3aMeE+FjqB3oKxpV4SeVXB1cv+NgZ6EmVvEoI6RZ11ooGlcx4qbclF73VuGfoalm6WllJ1whYuBLnCFpp9hY2sQbKKMnISOU1Zpp5Svmo5qon+VRytuXnWRUpm7smdMaZek2e1epqFCOI17zXE8W7J2O4XIr4KGd2tXhFqtsWqGfIaThnGbYKiHVcKTo4NYWWqF5LmIm5RdaqiGfap2AUSNtWSwrp59Gm9gTIdpVHmYoHeyZ6Njq2OfMZ55esdcfZpei29oZKQvuF2JeHOJe4xvZKScNIJobp6HVTuLr394ZFh9vXiOeqaNim9oa56xg4ppL1RlWm6b2W7WQH26niqLWcN7h45cfVSHxFnUe4xs/6pWWVappWx3hpKUW75bfu6CSkTCnDqCaY2/TKehkJZUb69OX5asS0M9SIliS3VUeIejxZtonpdJ7kBYmoiLu81saqlxnYbCd5NiZNBSxomaRm4bttClmW6FlaicgaJ8Pblcd5OLul14Y0x2gZzljVCQiHvAgINYOIFBpLm5npdZwMCdKU3jZ8BmhHIhUil10V6ZkXWZNIpEkIDLcJB5aXFTdClgYHvdP29EcE66vYmLmYt1dIuRvDV7VKldsJGcl2++upJZJTfReH0rdbgilKWKgr4BRneheYx7kFJwNE89dKFLd6VehECquEbQOJx+Nz97o2R+ao9TYDlQeo6gj/NYmF8/Z3p5coswenqiMpdAflpJhLVnnTvtnnhsd3eIhbGaGIB8rzCKe5S5ZWqHlF6HqcdtcY5ickU8YqBiYJGjV0lgaLplngHKjXZ5XYJhPMqIm9U7UsQyWVN8yUSTl6pAl8ahLKZ7XWFdi3hwlzeWg0eSUI5PSG2Cd16vj5qBkXOZoG5UnXSOJLq/dK2dhGSIZo1dbo5pU4dnsqKejJh2p5qLh6Vnn4CENldpQoJTMHhu/6Z6kYxQdIWUYZ2SoYR2cYpLVYx3OHVUk2hXrlhJXk5qoY16bH2qdIaEcFuGhrvTQHl7b4NacresdI5xWo1ZZIGSiVexcqVzX213ka2We5KwrW6iTXN6ZrhZhnR7l355cG+gc4vpw5yQerSCYROQfV2BgsNFcNhKkLlswEU5okepgHuCiLo3d5+mT2+vgRdrv5MBo0+cZ9r8joxYgCKoir5tZGNtT8aWVj+ArWaRaYZheI14UVkxlWt7ioBSZZyydr6Sf8iezUCUfZlAsVJ/anJnuoz+vQGVWpWDi5KRW8WafJ6Sg2hQhXhGl3xoXXmfxolJO7GBf3mDsOOmU5ueYDJ8mZprdqBCh8NxgJOAnpSZj81lg1dYlY9ikIKPs8GhtqPsQml7e1t9icJpkKjfsnyFbnaPaqKYmp1xbo/Oj2WyoHuFYJVtK3uLcZtxU02ySHmXZlJbjmdcmrSbXJB8pL+CgK5NenzRyLZ4n3pih8FXX3pDTXqqh3WKikKi3aiDToJh7HNzZpZOUJdyaVZifpkNYj6JfZd5k16jdjh+aVS9fj+hTv88uHZ3P4FOkpZUjI56cH+ajiWBTmmHfnt+pjdtMXljouj013zPiZ1WypmYfNq8JHfbmER3vUTJh0NdqpNdZtjLWsZbeuLxgVwtpFF+U966TL1hX2cYTYiMW3AgR34aok5ad0u7MoGAbWjJinZrqtBnSGtRplOHnIj/YEo3jd/pcMksYE0vOo/WIJ9/b7iyyE+uyd5yVWZYpz9RVmCX53iGZGt2aZBZdHpip8p8gH+miHt2XpGAV1J2P1iCyI1XdqpsOlRzL4ZvU4k9iG+UeSJgg2iJrVduZZBwkpLAptV/tXVYiI15sLrWrJYVi/+7nIs/mGSFfJ13b3kww7d2fFRfkJ97eGhtoXiRy5GKf5KqODmRrFSRrJ5dhFhrdJC5blB+N7usiIkJ6MByZpq6rM5KRZhskdYpuFtg/69AqHUggG5zlAmOxppXhLKYxliXYZJ7pmZOshHDfpuuq0s+cDcvRlvtWpytpbxkkMzdYLZpKmRMNEV8iwZkXWFtHYpuZdMrx5hFtudQMKj5d5JAoK+aaIPOtnhATjCnhMdiiYiVg2yydhi9auByfWeEfraKXEiRxKGXqm5akG59wIA+fiNXgHdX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pHZkkW6TtE1XmIVn3rfBbHKHnYNiSTEXdBtGW610Upihk4hq5KqMyqKpaLqZd0OGw3uZgZAuiYpuBEOtz7xYkYphvsqHeoDNbcBSfVKxdn6mpneYd2WIULBhsFmogJzjf213rpxop1mdZKxAvRmjeYVxjUyiS5+qRz9y/2uczVMSzXR5RsNfxVGJWHS/XKRvJWFZl02Qdqt4dJ9YtriDk3JNkKzkaC1kfXx3qDNUV5Oil+6Ujl5iiWpCc4hPtf53pG3Y4opTdUatRbqFvIZxpYddj36cPKNauj27ZpSCi5RXecG9PUePcqtgII1szHiPuF1gdZ1IbGbuUWeEhpKTdlG7jkqPWozsiM+eSEJyXnGurow5WmbDX66Lm34gRHlRrsh8Xrh5poSLc2mYbESNwFNjYo+jeUKqfED/mC5trHp3vT8o2F+ZVmdYqYDfj0eQYtPGZqVAdDHGaI1qT0hGoqmak5wvkk0eeWVBiTige559oqQljYq3ncqFn2F/m39qjHOlR3VgkjqRkot5ZqZXjqB8R6GSpl9LX3edkqKXm7CgdGGYJ5NotPRqw45Bi2Vmf29+mZKKeYWQjG+tYAG2jYR5cY6FRF2SaoyKbKeVdYChurtZc5OLypI7v4ZYQ2KhtXh6XXSNda//ZpePz1NLo2x3N3mNqGNAcW+OiIh9hYXHisJeX1mTj7uSqJuOX2PQ03Q6Ls5qsMebhmaNd6zGXKxtk9p9pU5qYbM4Q4SkTGl1hI1+sTpZeEfvs31hhI3PakN9bXpbv23BVFh3oHxlm1B1xNSorHqBnU5htnKhdpxBhpFmh9S7gFVGDrdhdZCIH9SVupODdV//eJJikLirwqyqNtGAkJdNsThFkmZFrNpOcGA/OYtS0llPXXtszWF0JUZRPqdpRJE6oGshf0Vvhkl0lwukdljCS7CKNXldXqlFk3aKTJimp4LInQGWTcy8aG1tQEmhnGpygYpteI9Vol+214SRTJNsbXpqa1l0ZISPfLqRkod1c5ehoH1mqJBhtHd7Wn0wRnJbfFSlhqR8i2lwhE12fINjJpl40GGyTV+LbXZylqehlnyBjXKxlZ92katzrJZ+TWposIhtgWSYe4J/iGdbfKuaU19wTY+ISmFysHiab8RxdYrBXqLAg4WFxKOeu3CTp4OFWrJigoiIvE50j1dUjFNjg62afJR2V5iXZ4Ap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XHjHkItyf49fXL2Oa9VGV82JgKJKeGqImEhyillsc5GwUV07yN5cH39GWHl6Qq5eqZiNhhZ5VIrDgqGEhHeAtEVxS4CJMF5Egz5MOVR7nYkk1X9toqfAaW+vxHhvrLx3v2pIj39zks1ajo2IcXtiwIZER86DTwGzeTRebs1XjlS8u4C1UVZG15qlm3VTNnmFg3M1earafLS5o2qCZK5oe4tVzrORkX+kdWyDdCTOFR0OXU9xe0pdAaupXHxoc2d9bGvFd4Vrn5CWp3O+WW9Wc4yfe3eHWopYlHmoM3GOxH6R46qQr0B+uFiUZKshgXZ3opiwXdGb17aVKXV2UUOxV2MshFJwd4hyzNJ+R7LXTNQzhXh9a06khy9PqnioabmuWVGnlmJ3gXCyi3Nyrmkoh3Z+eXGkZqZBi5q/gouIklbHi6qRmI65foJZeo1pksJPVEFzhXV/WZSPc615eUggbTxaeISLXYdQfTRlodVYKGo56klIgbxub83PYF//j4aGK4BjVnSWvZ3YDkmoi3V5moyGfn6iiGtpYKqseYCVfXWOfXl+ZKh9gf93nrGHuR+CtK1ouqqMdYeCaYqkvEu1N3ROfbpkeshinVmhEYqZt81nqymykLh0x2ioUFJsWMR0u5lZmtZueYukTWmiR41wsxubkmSqtKOvaDGLH5F9yGRlb5BJpmZJVIOFlJlgsR+mR0u0mGKUb4fwiW99ShxLgjdSO5yIi7PfkdlAd4BPe4tYcHCqu93MRr/pN3pjCZBhnsq/s3dOrntzgD1dzI3DV3GAk15rdGT/nPvbfXeKfI9Vg5F0dI6eIY3gf9jKxlFeoNrMu4M6smGUenlOi1iHnGaFvWRVrItjpJSJX8x+q6pMuE6uZcKUUFipiY21qmtwVZFMh6FwTejUn0dom3Jrd6NjSW87Y0dibLI6oLZTXB7RacSZg62xZo+M+F+sapu1mqdzuzt+WnWQO1tii0+MXNyGoIyjeGY7ttebc6HAKoxfpJOAWqJlkXAeaK1g02hne115pmhbkUOLQMbDsLmZAZ+GvmWNc2OXnVebdZqVob9ZbCJSKZaF/32FhnxzSK9kZW/FZMyRuFB8nFKKr43BmarHmK2tuFqtYpS3dr5UwaWTYzpgYbZsoGT1fno2pGFrIZdZZ3JJt6VjXZV1T9mJVJRxTG5dZaGtB105TM15hIBEbHLNpIYrQZx8lNJlloxchcHZZNNvgF2wZmFgXFdKlYKIY3aKkHVqQHZxhHuhPInq4IJVfC/RWlNge3tuNkpYb3WNgJief7Cuz6Z8r2DGvpdxX1teAZVmrhpxeHh/co7idop2WWh7I2dYXtJzolJldre8dDxjn5SMJ4YuYI53iUaVmJE/gJyeq1WmTVDAVL53d6CBMVlph4ZkjpU7Zs8/iZONgqJ/w5qEb4MBq5CapJWZYaBoxKKsbY+uln2Khnmuj1AvYH2BUmqnlqy3sl+HrGoxX0VQrWK2l5iig3BZioyVyyyDgZq3cmVxgZqsfYuO3K9CZIa0cWJ9mU+Ry4akJkmUPM+lfIBwf65vk4WRq8tMm5pLXTp9v1qHQbSSmUqA]==],
    b = [==[jBnmnchNkHnk33aMmjoXvs2tgrj2n6iKk3zKq/khkMvwwlh7iPnNjGyDoql+nThkngxnrSXH2rknfC3cdvoglboFkwzlns5YhCzbtLnzoelqvZpu//orqStrcajTkD4mbohErf49pBhms3jusCj4+8lZmlrRa1kYkzjQo1b00Mh/lCsFi2heunvDsRmuiRnrfljWmi2PWEvHhwpojDdRpWeyoHkJkAoNwxszjG3Gpgoc27zEqpsCm45lujk2p36Ef8fbb5fzfaefeBeqgnbtd6cdfJbwjuZfYAabcLdnc8cSaCfUgadbhlS8eqcFalfXd9btZmgUaJcCmOZMgFeJddeZmFdHeVfZbfdphqfLgcb9Zqikd9fxa2dakGgYbqbxfWbibYYpb5cVcJd4eJc/aBdJf0aActg1c1dDc9eDfLdWcad3YvYuc2cFbhbVdydddVhLeveye0YTfXcZYDgXX/f7dyeUdCgHeaY2dndhbRc4alYicjY2b9dDeIeXdJc2fMd6dYdFfMgPbihze0fInHlAgofmgxf1fVdvhLbJeGdyjNgbf5dceBc3cfjBfDg8djfwdbd0dLhoeGe0dOjZc1e3e4f0jliJetfTkPcwfLjCkKhpbRjfhVdGf1ivf/aZjhgoh7iOePdbfefwfvfxjHh7gmeofdhDhKclf3d1bPdyjwhXfWfskdhoi2b3ipfOg/d5g1nXjWeJg/Z2hNgbaAcedhenhVg8eGiJedeDfMj3dci8e9cLjSc+eHe3d3f0dn0ij2vfVPnPnLjBsJJlwym2iNqSNjUpKbR1WBSDKJV7NuMAtcXhOmYoLmfBUyIYLCOsdyivlPTnSkpTMArMUwiYqWt3omqoag2LZhREYPQpnnMrTgq1//BUZr]==] },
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
