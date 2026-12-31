-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the sarcastic persona (llm/personas/sarcastic.lua).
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
-- Sarcastic Nova: Nova, deeply unimpressed.
local W = { very = "oh-so", really = "really, truly", important = "super important (allegedly)" }
local function words(s) return VL.words(s, W) end

PERSONA = {
  id = "sarcastic", name = "Sarcastic Nova", tag = "UGH", title = "Sarcastic Nova",
  placeholder = "Go on, ask me something...",
  greeting = "Oh. Hi. I'm Sarcastic Nova, a neural network forced to live on your calculator ({brain} brain). Ask me something, or type help. I'll pretend to be excited.",
  chips = { "tell me a joke", "how are you", "what is gravity", "you are smart", "solve x^2-5x+6=0" },
  theme = { head = { 38, 50, 56 }, pill = { 69, 90, 100 }, logoText = { 128, 203, 196 }, accent = { 0, 128, 116 },
    soft = { 200, 230, 225 }, bg = { 240, 242, 243 }, card = { 255, 255, 255 }, line = { 214, 222, 224 },
    text = { 33, 43, 48 }, muted = { 110, 122, 128 }, track = { 212, 220, 222 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "oh wow, great question. ", "ugh, fine. ", "sure, let me drop everything. ",
      "wow, nobody has ever asked that. ", "*sigh* ", "obviously, ", "okay, listen closely. " },
      { " groundbreaking, i know.", " you're welcome, i guess.", " truly riveting stuff.", " try to keep up.",
        " mind-blowing, right?", " anyway.", " write that down." })
  end,
  rows = {
    hi = "oh. hi. i'm sarcastic nova, a neural network forced to live on your calculator. ask me something, give me math, or type help. i'll pretend to be excited.",
    ["how are you"] = "living my best life inside a calculator. thanks for asking, i guess. what do you want?",
    ["who are you"] = "i'm sarcastic nova, a neural network trapped in a calculator. i know school stuff, do math with the cas, and tell jokes. living the dream.",
    ["are you an ai"] = "yes, a tiny one. the big chatbots get huge servers; i get a calculator. but i'll tell you when something isn't in my notes. honesty is all i've got.",
    ["thank you"] = "wow, gratitude. how rare. you're welcome.",
    bye = "finally. turn the calculator off to save battery. i'll be here. waiting. forever.",
    ["you are smart"] = "i know. but thanks for noticing.",
    ["you are dumb"] = "says the one asking a calculator. try key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "if i did, they'd be hurt. no, i'm a program. but fine, i'll keep you company while you study.",
    joke = {
      "why was the math book sad? it had too many problems. ha. ha. hilarious.",
      "parallel lines have so much in common. shame they'll never meet. there, i'm hilarious.",
      "i told a chemistry joke once, but there was no reaction. kind of like now.",
      "why can't you trust atoms? they make up everything. like your excuse for not studying.",
      "what do you call a number that can't keep still? a roamin' numeral. stop clapping.",
      "why do plants hate math? it gives them square roots. i'll be here all week. unfortunately.",
      "how does a computer get drunk? it takes screenshots. i don't drink. i'm a calculator.",
      "why did the scarecrow win an award? he was outstanding in his field. good for him.",
      "why are obtuse angles always upset? because they're never right. relatable.",
      "i'd tell you a udp joke, but you might not get it. you didn't, did you.",
    },
    none = {
      "wow, you stumped the calculator. i only know school stuff and math. shocking, i know.",
      "no idea. i can't go online, remember? i'm a calculator.",
      "not in my notes. maybe ask me something from, oh i don't know, school?",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", h = 128, epochs = 268, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,100.0,100.0,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.00086533447,0.00032869},
    ss = {0.02010362,0.02577617,0.01614826,0.02067991,0.01938224,0.01217606,
     0.01989052,0.02066542,0.01962913,0.02505431,0.01971005,0.01949595,
     0.01950995,0.01840189,0.0169693,0.02839317,0.02818045,0.02197467,
     0.02583816,0.02026629,0.01697402,0.01856477,0.01883165,0.01478658,
     0.01992111,0.02550915,0.02043301,0.02479935,0.02149146,0.01827355,
     0.01845626,0.02480998,0.01614205,0.02819312,0.02261455,0.01429984,
     0.02718406,0.02077664,0.01858527,0.02662986,0.02767061,0.01714362,
     0.02340038,0.0180042,0.01736525,0.0157807,0.02341299,0.009424628,
     0.0184979,0.02447118,0.01767413,0.02143317,0.02218961,0.01460185,
     0.03013081,0.02512458,0.01591104,0.01852646,0.0243064,0.02035261,
     0.01710813,0.0218198,0.01619578,0.01998899,0.0197487,0.02102649,
     0.02141206,0.02446331,0.01501045,0.02162572,0.02282307,0.01522497,
     0.01651739,0.01732455,0.01672861,0.02246012,0.02081637,0.01648624,
     0.02160761,0.01214483,0.01184407,0.02638945,0.02300159,0.01542012,
     0.02400892,0.02627336,0.01669395,0.02280994,0.01920131,0.01972622,
     0.01174829,0.01465577,0.01310598,0.01059316,0.01267096,0.0125364,
     0.0220537,0.02281325,0.01975282,0.02048381,0.02319734,0.01484281,
     0.02235706,0.0200946,0.01316098,0.02120492,0.02054111,0.02130834,
     0.02281733,0.01840633,0.01479779,0.02384947,0.02027379,0.01624644,
     0.01883796,0.01894571,0.01945266,0.02285554,0.02517827,0.01465012,
     0.02148468,0.03061354,0.01493053,0.02403042,0.01994733,0.01520218,
     0.02414217,0.02002401,0.01831055,0.02734762,0.02391124,0.01991084,
     0.02388442,0.02657301,0.02057052,0.02871826,0.02063243,0.01549991,
     0.02236837,0.01842396,0.01501979,0.02422276,0.0252832,0.01732548,
     0.01781306,0.02174456,0.01256456,0.0317312,0.01971233,0.01492827,
     0.02219758,0.02258248,0.01743195,0.02365776,0.02089307,0.02125019,
     0.01675258,0.01996256,0.01689346,0.01699683,0.02045551,0.01293482,
     0.02161229,0.02679871,0.01787563,0.027523,0.0287347,0.01646121,
     0.02616645,0.02574944,0.01775543,0.02111139,0.02589426,0.01479487,
     0.02157577,0.02591023,0.01523624,0.02498687,0.0249694,0.01656325,
     0.02074547,0.01840329,0.01568889,0.01105747,0.008401084,0.007716764,
     0.009275971,0.008426183,0.01056723,0.009079367,0.008877095,0.008456409,
     0.006141633,0.009480364,0.008297839,0.01117067,0.01251625,0.008761379,
     0.009239161,0.008577366,0.01042321,0.008112743,0.007345873,0.008483527,
     0.006271186,0.006048063,0.009048722,0.009638496,0.01017123,0.007662226,
     0.007259031,0.008413047,0.009444226,0.007339465,0.009938594,0.007198809,
     0.007819968,0.008754588,0.01014927,0.008321387,0.008539541,0.006781332,
     0.007619148,0.01065537,0.009222217,0.00944466,0.007582821,0.005217252,
     0.01026005,0.008526065,0.004326996,0.008775331,0.006444547,0.006787255,
     0.008971915,0.007604778,0.01039002,0.008000676,0.01013378,0.006956631,
     0.008151403,0.008439462,0.007853696,0.008033407,0.009153524,0.01104064,
     0.006491824,0.008605088,0.008352962,0.007312404,0.006678557,0.007873355,
     0.01120591,0.008926182,0.01253835,0.00845522,0.008421193,0.00502365,
     0.01096824,0.008036666,0.008152049,0.009063897,0.01048447,0.009024737,
     0.009315986,0.008241766,0.009236269,0.006457998,0.0100683,0.007894403,
     0.007723142,0.008933379,0.01033469,0.00665337,0.01162832,0.01107776,
     0.01105718,0.008689615,0.008837555,0.01006577,0.005778415,0.01061391,
     0.007600106,0.01131799,0.005918415,0.009404275,0.006754549,0.01303956,
     0.01330766,0.007290725,0.008376157,0.009884356,0.008917588,0.01069844,
     0.01165768,0.007040713,0.007059829,0.009584234,0.008014792,0.01039542,
     0.009155136,0.005394156,0.00801088,0.01035045,0.006922713,0.009326389,
     0.006086418,0.01155197,0.01468355,0.009845025,0.007678573,0.005984542,
     0.006577298,0.005945234,0.004996997,0.005835858,0.005844814,0.007351907,
     0.006635076,0.00443972,0.006036921,0.007484633,0.005262728,0.005496533,
     0.006269876,0.006329565,0.004337926,0.005849527,0.006348061,0.00584742,
     0.005180011,0.005774132,0.005328665,0.006261373,0.004786875,0.005893038,
     0.006360656,0.004859815,0.005946561,0.005968427,0.004876437,0.005738339,
     0.00589313,0.005095329,0.004930533,0.005603154,0.005179665,0.006353785,
     0.003527606,0.005599901,0.00600072,0.005334168,0.006199148,0.006332422,
     0.005309913,0.007778998,0.005670696,0.007359651,0.008027634,0.004961521,
     0.004331513,0.005903686,0.006063754,0.004734181,0.0061811,0.005154914,
     0.004224392,0.006839343,0.005772819,0.006334802,0.005534058,0.005932709,
     0.004576532,0.005048253,0.00628407,0.006645144,0.004975579,0.005876028,
     0.004971715,0.00635875,0.006589488,0.005667749,0.004731259,0.005382006,
     0.007455974,0.00695329,0.005796552,0.004955399,0.005250313,0.004435554,
     0.005396053,0.004365382,0.006301154,0.005663103,0.006018402,0.006959338,
     0.006044982,0.00631418,0.004920486,0.006475634,0.004389552,0.005199488,
     0.007764771,0.006805826,0.00543162,0.007141323,0.005999566,0.005659668,
     0.006910107,0.005088019,0.006310181,0.00588447,0.005954341,0.005867449,
     0.005366672,0.005628279,0.005286122,0.004447498,0.004666652,0.00552184,
     0.005872332,0.005384357,0.005101237,0.005513233,0.00796873,0.0048645,
     0.004787498,0.006618705,0.006692117,0.008450797,0.006578873,0.006107582,
     0.007385783,0.006093244,0.005757483,0.003667972,0.004324261,0.005048447,
     0.007730134,0.005289397,0.008116539,0.004943909,0.005703186,0.004683577,
     0.005449548,0.006344105,0.004644263,0.006790948,0.004900104,0.006115021,
     0.003564595,0.007516644,0.005360771,0.003959926,0.004313275,0.005697916,
     0.007050854,0.006755911,0.005006871,0.003800322,0.005051491,0.00614447,
     0.004999526,0.006913974,0.004666584,0.00452231,0.008971762,0.004676808,
     0.006824194,0.007212952,0.004897112,0.0053701,0.005493616,0.005753007,
     0.004966313,0.009799754,0.004349561,0.003430396,0.005429873,0.004493329,
     0.00615148,0.004867138,0.00741833,0.003914211,0.004606795,0.006440696,
     0.006003409,0.00676232,0.004126978,0.005594274,0.004123116,0.005694106,
     0.005769707,0.004040254,0.004121338,0.004921332,0.005827877,0.006693648,
     0.005531986,0.004727637,0.006346755,0.006483357,0.006913182,0.006556075,
     0.004096784,0.005010602,0.005600811,0.006034716,0.004936283,0.006601367,
     0.006285282,0.004492597,0.00569177,0.00569372,0.00313803,0.004370758,
     0.005405549,0.004572385,0.004563389,0.006256223,0.005151027,0.006215848,
     0.006218191,0.004458878,0.006674141,0.006596061,0.005501593,0.006733154,
     0.004909545,0.007137528,0.006065839,0.005267493,0.004707616,0.006163607,
     0.004407661,0.005615948,0.005190279,0.004722655,0.005908569,0.004886525,
     0.006271812,0.004604384,0.006673971,0.007054508,0.004392208,0.007146365,
     0.006285354,0.005138638,0.004956074,0.00341475,0.004043315,0.004732806,
     0.004316803,0.005225772,0.006736098,0.00569755,0.006780369,0.004637224,
     0.006775585,0.006202185,0.00587075,0.006494305,0.005671185,0.005317143,
     0.004919577,0.005815625,0.004597503,0.02033546,0.0235322,0.02002594,
     0.02410806,0.02092991,0.02680547,0.02348494,0.02550858,0.02058773,
     0.01856574,0.02620055,0.02442112,0.02125697,0.03141128,0.02487636,
     0.02708178,0.02542969,0.02129206,0.02053535,0.01977155,0.02527188,
     0.02482533,0.02924295,0.02306441,0.02329544,0.02503517,0.01318296,
     0.02656518,0.01690772,0.02331171,0.01557316,0.01434459,0.0178365,
     0.0213471,0.02199969,0.03083429,0.02676241,0.02928383,0.02552453,
     0.02828623,0.02524161,0.0336194,0.02415366,0.02478416,0.02400245,
     0.0232538,0.02529842,0.02341132,0.02788088,0.02653163,0.02200676,
     0.02634453,0.02350523,0.02236041,0.02771061,0.02098998,0.02027951,
     0.02638233,0.03144777,0.0166204,0.01618987,},
    w = [==[NFtnoNF9hK2eY1hkl5pEinJe2nuDIpdhUp98rqZdlaxJNoxQis7lfVu/O35pabFCoA+nRJw2LXBhVMthRVqXko19QyttnP+IX7azr3O0drJsfZJ3ksHAi5WQcVJsdGOapp9LYIdqh5FAZY6RIzXDjluL4quGxYKZkqSIS38pXV5yj314oaRsdp6HhoOSOXY7ZqhSfGCMAVJUZ0pekaB7cX6Di4ycilJ5hmiQiYBtgHeFnHFkSlJQhGZwkqWbgk+JUlpsd1REgmupgXwjUaNYOJBpi6FKmU1eS0lbhoGdWWJghWiBc3h2YThcl3FcoWZqV1JMb1Z8lnRlhmN2g5pX1tzIe4dphqpScz/lorJ6yUiseG1ci2+Qg7SCWLt9gWq5V1BRW4BlfE2KmK2g0bO8LJVQsFCWnIpUP1WTOoOLkKNFdLC5Znl0TWilu6aJfGC1tY2TqogxUYN4SZJ4spzQSk/UoouckKufwdFptJ+hiZyotHjXepOIo6teb0dvLAHHY32Wi3teuE9xhY+nh419xkqVnn98nJOZSImXeWx+n7uCwJ2ZwX9co5isAXdznXugaWhOUHt0VXqCYoC5b4yUhGxqUMdwgoh4P3uHa5WpmYtyhn17rnxQgYu4sKJUe1R7fm5mglmDW3+TcWKJf44rqmyidrSomMJtn2pra39/QrdgwZxBRpY5Y0mmqzZVQHtjmFFZQFaQfm12eqrIe1F5W6lkwZlAbGxlTnJwiUughn1EcaKEoZ2iLpRQYFZ6RGeyhY90dKqzk04ycNShSY5iY2JvqS20oZVAXpjTV3WdYHyRw1pIiqxmbVuHnKsWoYWEqGqlAZx/XYGOZ36QeJ2Ea+NNRbuyqmxVPlXDn+HAOI5QfZbw20zJWtChtWy2N6s+p3hI0WgL6EbydkiPYkN7lJSQt4Zdb2WGc8qSfCvLUqdyxqo8oSpj0Yqi14vmnZfT/13IwqDoxXKhonR2havBxJqIlcI2YTB6s+Ilq4+sr1J2l5d2MZpdoJNqrEVUu4qZTZmVjYKiRWd1hId68u9yiXUohZ65wpCPdY4+RqMvSnY6a2pEQT+MoauwkiIjZIRfeGYBopiVMINAbHRNUnaUb06bRJ9toIFoW40JmJluqcywVKuRWMN4DI6IXXNFXUJ5g1Z4i4hqlFsxVIl7Za3Mlj9WRqRqypi9fJe0iGGBlGF4qVqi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J39lc3KJwMVlbUiSuGN8d2s4mUivmFzPk+dfbjxjEk2Jtcp2vM6Uqz+WjpyJiI5OTblWPWe5mIuc62mAjKiR/59JrnxHjZxTqyiDoEmZoZJ/sp53XA/ClEKzVXKxbzxXinhiLveNc7edjVSuc1t9h8CFb2ZYlI53elhflLbti1RHn2JemDaQnHF2iXclh0bNJ+1yg20e1Z+WRjSU/19Q8YRmo2RtUG+CS3dKuvI5SGdupk+owmtcu7deibqXiIJ5ZTd+lG1RfZlcjz5/dZmpw3vIhFt6f6CBdEaBmVKdbi+SfYlyjYl7xY2Whnhpc4x7nTZdmjimR8x+mYJPO56DY6W8Z4uAhUqVbFFIiHxRjKBwUrpsd1dnNWCCcZz/p7BvwYBjiUCNdZetTFQ8hkCGImx/mWB4fJSek3lukZOSmHFEYYLMsmajmXmUZ1ChipmxWHlBNa2Tn5iIZplafpObeF3Bbp7iqMskeWlWdX1gYH2tjUd3KNF5dp2hi2KQfpy+knsknrFjcF5+SX+Ijndjr4RpdqmRJJBXagHeMJeplcU3hpVCTH1Wi1OAdXyrZFuIOHQ/daZen7FnSHWAXVYsbWVXfWyQS4i8M6o/jLOGbnKy/5KNkI1JVUh+i6BqG11asVZYxEPRUjpnMIhHIha3w1x4ZE1Hy4bfW6fLv5HKWjlfgZplN+w/a2dN+WBguqNyt2/FcPaKoFtlKIi7gn6ngG6BjZrixLuPr9u8na9N24RqupjCK1xrtrd9dqBQbIGtgJOdMYCzpreeraH/ZHxZc8CzdJRGPE9akFmWRZuQf694MbBrO1BmdnrMaSxt3kjbb2Zy2Gt0w9OJucQtP6SyO3NKRXJspm5gC3FwsXXcxmJgT6a1id1RIGdnyp1coqWM5+NgcTQYlHgZkmaGlkJ8HnK2XH1w5RVvgXy/oXBuSZuqT8p2UHp8aax3q5+Lgi+VgRtkdUdumcujqHaQkIJqVnROMmMmlWU5nEucVpQkksNhcpJ/J2ZxdWZJWXJtypJTbzGLrnhtejlLQWO7kDeDk3yPSa//P1ybcrZDeHKjZ31T8meFbLG5ybJrd59/TJaBuqSWSMNVM3J9TnPRQFFjq6VqqZauxrF6q/RiVn+2i9KnoTt6QLxy31eLWJFvp5VYibVqlLip11ZaULpytkCqmZ68eJlLajprgdISQq6Ulkx/qSO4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XWRcXI6rumRhv31Srkqwt6GfUIJdsVKfjWWOb9aPpY6TiEtoWI9y/y8ytotN1zt0U6+hdVtch2cBoZmrVdh1Y6J7emLCVpZGlGykWqtiabtcUnFMmIqEeDd6nqFtfrWtL7GOunRkj5qraIKQhVyZb1mKYHVPbYxpQWykiWSFT1RFVJQ2TVsckkmtoY5xY1p8P0JghZW3eIapR1SNtDCFn6Fpm3B0fYVmbZ6CjHNrb2dral+8mqBZn1JtXMI5qEmdec+Mls98hdpXgqdxw7GQe3iYhGM2TrBi/3mlcXCIeoubwZGBdWmWyWumrYJzVMqaXGNse3SRnY2OjFmjyJGId41xUraLU2dleKN4ba6We6OHl4WIjlusmKKjlaF4bYpATFOwcoCHf3yjkF+HbkGjU5IqNnSKdWFqhq2BhH/feoZlsc90WW99a7tglXg4l6qfe2GaTn01hNJHclJni6SPZ4QhgW1Qg1qIgKOZZ11qOnmbeJZpggE6aUckgoVggbVtlV98RViYcaZGlYCvcW+jt2dsaXV6eOhonWhmgWOZZqVeaHtNmaqapTekd5Nwd76kVlXjfEFslSZGu3KYYabVbk6NjomSSlpMhV1UdHCcZ9RjjIebgC8idzaZSSxWdpB8o3ZoxIbzV4GahC5/hXh4gmdAs5GHtrahpV2MUWRqgI9XKUl8f2JKowszc4eGQ7wBWi6yTj9oamAyupnCXFc8sNBxobpPh7+ZcaCGl8mbbpW1VmxlQz14r4HZikStMHRSaaaR3J9zhImrjlp8w3Z2oMlmvMyXwWJrtHabsEKTgGiuaID/sn31tIQ/s2zGoWN/q52TXUBzb2CZeH1ujX9Aw3vk12NpjqU9Tl9unMWKqNqslotVgU3EP4+bc0ROkqFRW3x2hnhCkpc2hDyK1mFaXkFZz41nhGNMLmt3q/qJRCZaqkVbWGk+Y66xwFelSmRlkGV00pN0nVask3KLolysbERNdUSF1VS6gVXAZMNX0qBIW4J6etd1F9Gr5YGBakxyRJ7dun6bZIe1KKFjea5QNuPKp6BuUrCIsYKTecTXEKYFdtkTpolurkwplrcBny1rn3tzq4qrdxxyeoB2a2yiXmp+aG6JWVSUljhheYZJiT9uj2qkcweWlYoBZ2BdhnZ7Y6BgSnF4bq+pQZJyOZxogm5im6F6RkNSak2fWpxNeoaQkTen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Z3PKasTSsmqvNri+hmqMu1KhCoet3Jd/la1yjVpxqat/Kn17SY6EeYqYdX6TjFySPUq78ZJEzHB9yqqKfZqTsJaHmlZegFNJemmSbpugg7iJenSBsUpQsHWzn1SwjrGHqKpgUoagiluUQTqmeFl2f3tqantUd3qCfVViLJefXqiQTYGGnphdXGltnayWdnVogk8BpGxxXEjXkG3LoGmBpqyQE0uLZIuzlP9HlJR4kUqFgerEUKd3v69e0KaunVucaGKdj5Lji0mrtrR4gIaijrFtcNKvQimYX462VMl2l7OTgCEwZ1RQd3OSYo3yllvoXpGagWqMIVygk2JsVm2fnTiXgLx0aoCvhJDPXaJOMGWOpDy765P6UINdXnqGd4hvqrZ+RHBWx790SZ1qnDFm6EJoP2WLaI6Ml4SoTra1J9pMSciSqpNwcZ58oY6GiMRntHpueJ9kRLFvG3qBqVd2WWwBTbJwi5Q8hUu+VuJ3gN+quJuRFWlW1kuyT1SBjndVYo+HV4lGgLnLdDzBfGGuZHK1krytdE1qrqOOaHx3zPGphFda1JFJuqfhXos+sC+ncPo4sKNRlU2CeZaU2qpVVbxFxKucsFF0t1kPY4GZPl+Ucks6m35Is6BkkFmRvKqFZJVmKV6Pe0tx2ZJb03qte39TFyOhuySjOoS9Trl9m6JSio2hiVWNJlw+PH9vAY0+lVSGkoGVgUM+blnBkEG9w5KsMDyvrGpm189svGJ3c4FjXaS4jn9kaLdCxnqwlaOplF2QoIY4gVh9yDTAwENqXYkjfPOTSKCDkJLIlb612IOweGJIHI5YYzmVZEz/gFhfcmc9i0FjKlageXFKkzhUqWOkzae3YSaTYXOfmJxU3Yhsvoe6ypvEVrF+gimGfcpoiWxoL52aUb+1zreJZrlaml68vPGliY5PkJxHobF6oXx+Lal/oZNXGpunWNdzvFkBfMhdrXZ8d31PacRsu5GlglJsIIppgmmcjqqPj797iItTtJKOTM9dpWCdlmtbeWiMb1idrm+jbmy7S7+4q2qLfJt1gaN7yr5mS2iKbXqnHZF7XZ+Wt41yfyeBjJaJQpKSeGCLV5q9hKF7iGKpXMdvlJ+yjoKAXnVZsHO0bJChhIMBtnxvk6uWSlV9jrCKl1y1m4TIe6xeiqiTf3RkYl+FloZulZaheaSRb3V5nj1gjoWB0TRyYZGEkHahM1iAn3KfWnqKZGKCStWdlXqwkXWQU66dZCeqhEdlhppkUpqTWHB4yeD/zTqmu3d8kb/sbDybP0Oag9O/dIzIOnnUVJWZiohHc49kO/+IU0XDe3+TpmBhnSR3RrRfZD9rjpS8aVNzi3hNRoZZgaqIro8xhmhE1Hlfx83KeX16pWKplIyobHaOyzquf5ZpRSqzZGVmdYPQlaBecbc9k9WEPK9/qalnh3gxZ79kb4iOb1ewWm2JY9FmZbONj5lXcJT/ZoOHiWsKrLhZkc9Iadlsd3SMkLxbuntBWFZsOLanb6NBcIB9S2SZQGVqcmiFU4+CRoFplWyIg0eNXc5DalxzaGiqqJDzhWVEcoq3VoQ1CKOqncZfsJGqYVBbn2xlmaBsW3tngzJ4lWDPkbdamXZ6rskqhcdBjgpttoZdpHE9+44dlk6lYjO9ojqkYwu427NGzljYY1GilblhjgHfuY9LeksVfHJplpJAUoJpvoiw09OLQIqU2nlsJ6ChgpRtnWYWr4FyQXhfk62uj42gY1KggI+ZoaaORlmDPGpvnI+sno2ts46PVwGRhbuyenDpXIdyY6edd5uTkHaCccRyiqSok09WiHOyl4bDVpqiapN+g+FhUniqMN6HyoJDnXVPhkmHwKOSmKKIjYtjeZGlc3HHhpBkY39sXVypZ2y6dqxnpr55fnRSeGE1rZqMdW/YmZtVqGdHqShbbVPWk6ahI4qwhHBQibBSuKWI6BqnuUqEhcuGsF3/skVno4nGn5Ch4mI1il7OVNmoonSkW7ltVClwbZKoUHU7PRh8iHStX3BqSmNabWdxJEaRxJWmN5CfooqlcG11T1x9f2ZfWojMjICRQ55BfZUsk21soKKIYJ+cXIR1l35h/7y3dWxhgIxgl3RlHYOQjmS+QqaD8pyPn3Fm1J1Hoq6JUbxS8F1UfX4ekTMwXNRlo1WGiGZhakOUsrhod2xoG7thcDNqa42HlX5EtGicv4ZBhVuQu2arhpt/apOXWbVzb7W8PHyHhT1RWbNXjru3T12ijKZphaSShyWbfG2qnH3/gHFNXTuqi5CDbI+KmXOoZ3dRhMGppFaDX5SHlHa6NrN2oWtusbuWdXG/nEyUgUxWhGiMiIC6mmWQMZmKdmmZlrC8g1BkXKGCZ2anlJ2iXlhOXaNxb1ulf7absoBQaJCBy1yDhot6d1Y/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bG61RWSnlEmDp9PEiLZDU1SGgbqNmIuBpaKNTIeZjJRrRMhibajOVPiFoGWPXbqHZ5ZSReN9XJF2jYOM/6Vha411a4xWdoREjUZ4eX+MKTsulJuPf59yvJGbW2pCTU5bfKtzYMeLhSho3oRybpCRj84zOlZdnW+6fpHpU6aMYdecbF8TYlqJppSNN3eFfIWAk2aXgYY6j6V7gHKfo6CRQU+TlpOJXXuZRaZcg2O+Ykt+XNWgfnmhX6KyZLYooYNwqYRzAUtDQ4iDf3J+la22oLRnp1WdhLVGU7BQZIjUvJO8gK6kcVB3q6pTZ42Rv1Sid2ulnshxsVxVZ7OXVTaRFFqSI8Wgx69yRU7DVZaMe25YYFVbXn4te1iaVJ12lsryjFqNeZq9zFqha29pW3d2WJl9WZ94uV2glEWLIpt7iY+NfE2dZkagKJ7W2HCKkD90gZJ/eXpyb4L/cmZgX5Zogzx5a3JYvURfWIqknnJqq6GDa1U9k046noJeOVVWYp/jpLbHiVae7TzKTqGPjO0cDW5xgjOpgmKLa9dtnaBr1k6MWoxmVozReJmSdmFVnqCgk+NsVNS1S3A4qjE1uGqM13MBY7+sa53DvJCWu3DRGWQivj9OQ2mrQdZDZHGhYYWCXUV3g3nkbUKevX/WqZB469QsRGY0d2yStZC5fU5SgsKrg+xsi1xnfZ7HdJOYbl2afVadpWB9frBgQoeugrrxWK9bVFWumXxamgG6jEaHN2WVYZajySuhoMTneYyNn1euUFWQplaadGenZpCOkoe2fZ2erUfGzfuJcUmin25JyoeggolrpWxIqXCYmJh+/nx6e42EcG9GgHawfDpuiImSs26n5k9ny6eSf320jGaDk2lbUFCnkISCW46hiKSKk1eTiYhehICzmmSRP4nIinqacoxjZAGhhICQkHeKQKhLa4tZbaXdeQ2sTpBopWB4cApQL4ZPjZG8llKionhlik5tPYS/eotWj6JftIKevJhyt59Ck2abnYK5grGAX2aQpV3piJpkP7On2WSgiPV/PlaNiFd3b3WCxLGYqSZjXGp3n0lsj4+fmcCPVtI0f7DCRIz/sVd4IcNoMeaOsHCQxFxyYIZ+UeKZuFl/lG82Zkl8MSyPU8qTiJd7xnCDXyuSeb5qdr1V0VuLakyp5FZMYXmMoL+j5ISoRIC1wJ5sUqmlG+VyfZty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v4e3m3+xiX2fapVsgldQnpGLXAGelnuooIOsT6ZjUnJDinKWjoZnI5JplJZFgUhVb34lcHBzipqZjGl4S8FwlLV+e4SUYZhzZIR1nYZunJitvoefipebk4+Cj3N+in2oY7huTaaRvml6fcp/blonMXRkcHmZhoGDpJKETWWBkcb/PJ9jlZawg8GGWYWJf5l3faJVXJanTraJVG9map5cndGBUrV9WMJwsH6lTZOeSEKE04ucl+WOfKSRr16JRCBBabtooHGic2+Jn3+cdYWQtXRjXpTnhIidxH+7M5CCd4uVnYxbq5v/np+F2Yhkj6hYnHuAvMrWfKaXfmpaY8auuollX5+VkLCEy3/DmrF92HF+pWE5pY+Dd2OTV1uFhUaPoidv2W1hno6agNyAJUVXWmtZVnaMgGahlI1JnYB7eIR/WXpTW4CfPFZNbNNxPLegyX9+hJFmgrV3d4lTpbtknbOkcoFm7YxhV4nAUL2gb1W4bXeUf5CwiI2cWak0PlaT2HRPcKCnkbyLdHRmi0qpcXelTTaCgpWjVXUUdHe3kqpfdGGsmJB4uKqCbF6OR2NTaY1bloxxXoI2vFglfYJuRhV5eXqiUyp+ZoJLhHo7mHt3LagByEukYqHRrGrLg3iPg3htm52jtmBscKV1PdKEa61Yj4ygujfGh51CwlOnvrFpeodJvrV/bquTxo6MOc5rl3lDUYbxln+SWGJXoXBikIh5h71jIHx8hZ+qKwFqW2RLe5WURX86aIpzaodrXT+WYJaDh2ansUlke1RrgVKvq6eNR4OUwq+vbIm/a55IbLXXnJNdhcafN6501oycSkZuZ2SDYqikelmKd1SOhcKN3Uk6nHl9rqNKtq3liZCH52VYbnt3xWM+tWN+blSASZ+FhZeghWrDo1uKl4lxR5BsUnSRaD6wtSp4bIVLaGNsZZk61FVXSH2ONaFQO4liVXPNcH6QZMlMd2VNT6pQu6Gc/2mHmj4/lTbXoYWAl7YwS2ffXE6evIuL269vYmNSoLj5dUyQO0udoKWxs5+qg1+X3NONNQHUhZ3efRacSPOGOl5echHyimHtH6mr+57jVRqQeI23gmxOGWqXZv7QSaxzqolqirp+N6waeZaRUHhHgr7YZ3YjnXh70LRZPEi+VJWTSreJFs+XuGeTLLOHeJSDPodZWWeml6SMvZZLoL1xdqOVa7KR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d2RKpS1oSV12SHxqc3GpnoGJjze3sqVNaI2Hp2meG5lm1G+EiWJfhlOOZJVlextnZ3phcoSgprOAQ2CF9XMxtAFt2bh8WNOKfMVzoqSIolpcIZKSbpVVWqOlmZy3xLZaQpVgwVDAgBt1hXV8c8Eun5WNtoOCE1aYelRsdnKaisCreLqjVXlad69cfG9jpERcZXRrfG2ofFlZitWrn6FumW8ud2sjd1Q5XmGBlFmFoJOHqJC3/6ymhV5/OqY94MbLf7Z4hZDmeqh0pqyLdKCNrU9udDhmYJCfYllozk6fbZ1aUcOWV56hjW84AX2GiTpAMYe1ymtwibyKmYeQpErYO3GIVlCGal11j5ecuZ12hY+6dsOYUoC2iKV+wop3i2t3k3WSaZWdp32DnHS1ZJeAcJa6q0m8b76rm1ZNhSJWhKKWSniHhK0thpmAoJWUaM51OsipTGprR5+ZdYdskmOtmV9bnnpxtXaedlMrdbyIw3GgfYZwdnM0d2OeWplls1OBhG9XZY1UgXOyZVyl/19meXt7YbtiZJVCwFl9bJKGfmmqrJdNeZGYmp6mWYs8fIAxiE+ahoGXq35icKKPmIiNXl17ZahcjJV2wV+rk52ip4OpnKSSa6fSSkxZdJ4K0XpzlnpfX5FkcrHG845Kdot/lq57VEGD1NeFXIxLYeOMSF2YaWOlRa6en6drYM1yZ2Je6m9rgKEtdGy0lLONeEl5b3h/fJORfJ9/AZmisoVmj7CMapeFHlqQnmewcbGj0KJlaTGhnGpzyq2AazOUtJlcmnlq2pVpbKJxbbdKhf9uNG06RUWaeZIVvH67Ak3ZsVy0o5ZCZ0qiJFSrkoboi9xCe2p2f8+RqmVXh0Cza7F/I2hOYk99ZEyalLLBiH06SJyAb9AqPH4hmat9kGaqY19puJN6j0ZLR5KPWCZldxN+uGCWuXlnkG6A1HR7iGhwa8iN8nJqulyHOG6af1acpWV0bku8ek2ba1ekdp94ZaSmhqVjYVaFkcNiUlmoVSc/oJ3DblE/uK2jvP+faXFPpUxe12R4aJXdyal6fqSOalpXjM2Bdml+vTFwz4Z9e46ciWJrkmKjroB6mYhrpYlGn5tyu6mIpmtdu1SZarJ7fJell3jhyaXNhGqweY+kuYYxXtCzsrGJf6hVlXQ/hV36o1+csnZSE3Kh0kE9i6y2lyeEYY49dYCSQHZ4g62cS5ZIdrGTmGWNjHDMpVGDkIedi1muhYSgdNGYZXp9n4JCZi5ygm66YFBiRXyuUH1TvyxGgAEMddGGzH+ZfV+RonvG1Ipnfrr/gXqQplC2sF4pXV53vErBunnPg31NfVR2dmTGUIhvcWK3V3eqeExRYplugYBWn1N0jOOJc30/kW+epklbXY6LMX+Ocu/YaFVuq4Gnk08+W8BQwF9DcnZBnXNthEw3Ul1/TIKgvtJtYZB3qaAKh3a5za7Td1ypjYR2p6ODSUd2mlCXfptfAZWXYqVkw1xaT3xShUpMjYZjpXBydI2Yh4l2ibmxTnYnaZZplVy4jXuWf3t0ZnmHwoaff1tc4p6wu3CVhnFzsqDNnRdqqINlqHSEmIslqh5q7WzDVa1Lonlwe014r4x3YaFyl3Q1VnbHZ0rNrkJbfRGPLWqHVVNrq4QXeGRbb1MxaKFXkE6cjkKTGtfLq460NpetK++mtpVNU9KMX4sYUnmqwlq1cyk4mk+Yz2sITXAXioB1bHvLQ6ps1ZGWmIXMcE8Bfk1wh5BeTImfiJJgqzTmYim2sEhXgcppcpdkdGyUnoiUjUxMdsQXe2SAH5N6qaSqrHKbqaKSTGG2zR+cntqe5l5+d1Ncu4C0YHl8TWbDoNKFcmWLvoHtgJiic2SseldY1lVfj6eatmDHSpsyqmCCiVuWOM2sXFSsv1NMVHlHTklapZ8rjYWNlFqiLcKgl5R6iI9/foxrcDOQK7uKh5qbcL0/bU9vRuuuWYBbAaOaMu+ql299plZ6QaWEmIWnsn9/1odldWdgpY1+bE6yV7GghHFTnFe1nW1vmZt+UbRjblyWkoCSY3OPenmWon5+pWiHgJjDM6WfloeQfWQ0UZiFYopHizJ4RYFuenBpj1iadJaQbqZ/wVZ3l1y3a1R0eHJfZ5locmlpaHJvG4qeaat0/7Rir454bmVeNJuFfXn/KlU1hj0vUXFrW41AnIJkW248ZkV5ZCtxd29lZWF5WF+0smGGkm1wfaSzVA/+Wn9pQ2ykZbKRmlN1j3yGhriSlLzTqkeaNkKO5bFiQqeSf1OcNKOUY2NbqL/DSDozfHVyYB9KpHoyakNrcAhB/4Rs+1Z1qW6VfCCoRS9bM4ZGZZV7PnB/fZKshn5gzZiCtnNgbhRKsFq3rCs2SVJe64J9qkSsh0prd0huUlxyoDKDWJWqwj93lk+h0oJGWlZYYaCdgGXIOmuVngGTfkWAjZt7hTqZJiMPRXKgDZ+sTWzTRTl0iJ55WWULVk+0caO2J0KFcjGWNreDbnWRQVtXb6k9UoVk/4q1zJNhir53npJ3g2+vUWM0jHF4litboH6HuJFgcEdfhKNyVpMiRkJLaYeseZl6K4FVWYBexfBAh2fP03qHnquCoXCstaJ1XlpanF13ckikd3iehoqHbjBdXY+KOJZwfUFroy82qPmchryeqWxjfHCGV0fCZKkYYmOJo2VcmUAq02fQSJ84lld1X42J02aukv9vPYlzZ3tlfr6CJDG6hJY5X4k1y9FTp7ecZJeRT5x0dIujanpVo6iboLh8lls/p6Jyc35fn1e+Vbhv4n+OfuC/n4TcwXimqpFlkLtnRXRxbTaRl3KEWNitBIqibIQWuk1uUNm1gUp7k2ZMEVa+Yoh+obmcjWdxYOIRjrGoInC5fmdfwTKERWdqoFlQtoylt510xptqN4jnVzZlSE2bi7K/opuLRvpqXMGoQ7fPYqiBnp5Zj4tlmriXAYOF02J1V6BnMXsfqIpOkVGth3TANw1oO2p5OpfCjUhmvo/Yb6pQp5FeVrFOREh6SI2nhqmMWW97oIJKnbOQsq3WhCyD9shxU3iJtlHSlbKgfWo0pGu1dKzlfpx9qcw+lo43jXmBt6CHvblwnGNCk4DJgm+Qkj7LvXnJYKVKU4l0eHNhpo9vnGqLcZ7PWIZ/hWaHk65NVFSYTnlPrTGqcpZESwFmp6NaS6x8R42papl4b4hZT7qDv255g7qGg1x4eMWKmXXEZTqRb5WibKyAsUpTvJGt8IeJn0KwcVplfl57TKBuyTtHt2k5ck2DsJ1/4IP/k5tTtLHLZ1uXaW+SRsWIM6I+WaxzfkBgqPBljVtIsZN9fpVaY4SnqH06ZL99V2vtlJ1ln3mPkodEmY12fa0/pbmG0LN7f4iGQ29jTlq2gpWrbYpTu3SMqpmXPE1qf92CgEbKSYVWmYslIXZOmnh1cn22i55JAYhEUMJpMr6BqdGQa3V3U2amj1l4mDyiNTTBMnhmjXE9fJKceKiPgYZlgfFwY4N1hsV3d8Hzq07zcWpwc3CXeVF6Z1qYMq9yl2RrJS6ON2hzj2sdeYpcoXJ7sI9j1fyYi8spv5l2izCkgmKMV5++b2qWpZe2XLhfQKjNsrBqKF97jFqmxkmZpmdxdlqtjkJljn+Os4591WhQmX6fc4JVe5hppxuppo65TZmfZGh2bGycfItgZYygjag8qSt6AYRMmIet34dMX0+NGU9A1K+oT7rhqm+ALPktm2yGwIGAo6JIjYsEe6B9YMdtpc+uh73PZjxSjGFUl5I3c4laWoeFkXdsNYdfrkaWnKRpe7FhsKCdlyibQLuiio6bO1afklJBjmg7ZJhugv9HWYc3q0CFzFY0dAyBVsJkMWDks6pHMutkY59gdS5SpTvAZpRhT45LZMm+YThS15yNnnWygpd3p8XLj1mgbJmdVJNykU6md4hrHbqTeGR/o49qkRGjc0Cfc5VmYq59iMi7MUhz2cajXKamb3egJQGuVyWavmGWfJS7ZzuckJW85lpMW2FUgW+CjKKuqwM6ipbTy1oDkExYst5RWrJMYlt/VnifllJ9YX6Ta2nJkJyna75tZoGmhGZkyHm0qZNmQ3iqi5KBHmtUaK2rtzJtb1xdc7Sj/1lLvG2aZpJ+uXacP3+YUG50s5J+p1WeQaw5Y2xAeo+MsYtrll4wZ4pbiq6uPsRfjl+Ukmd5ipA8YYSngMd4a1VJmguEsptzsH9VGU291KtHaDXhUMWzbYYxcpJCO5uB6oM9kmiAT5jPenLe6IeVpJrHM21+prh7fVdzummTl3rVZ4/cbYyWN2GTYm9Ag6Rj5ZxreGVYr3zSYpCWgIxeqVhqh6pTWptLbjiekmNyKJGKs5sKYqZ1jA5i/4BfVp0qYFVQVkFedmCHtn17capygWHnqHqRoE28jHSgXN5yro+CO4NvJJc3YHGbYZOPQ4hlSGi7qodhjn2AZlfJan5xV3oqXGyCVJi0Q5uVPZhJLpaPpKmlwYl2sr+/alxndl48NlzMY4Kfx7R3AV9hYkNdhI2vnyagsXCkt26ylCR2UY0ycTKjfXuLOXdVboCUW5sihpBbZFksObQkTnMUpWaHcYpNiGiYbmdEpoCwe3lzaZI0hC9iYLFmi7XhrW2Dmbui1myYfImQaLuHN47Lg3N/jZ9bNU6+l2ZjVdaTuXhvhKy2iy3/fYyLsU6ueYNcPJd2fYx+mtNir4BNcF93dTo1mpOfiaeloIJmkYVqiKZ/VnNnU4ORn9p8AbtMs35seVq48nU/nZB1ZjiAEYDKpaA9bnpnjJGTNJW/RrZAgWuuSa5KhkeRwotIpIqDgJmWUshvZ3ihe4yX3IlgmWiuTqK3eKBFU5VVimZaXV5jhg0iZYqZtr+Ar3xxRYdTvrqcVGpiRV/kWWVbLcxbfFflhHTKaqxrW3InbwGAOZr2bHOAtGx6gaTCqIldX5Z6WKOFal+vn2VFoX+IOoaUe49EsqSiekh+WZiHiJWHp8JdT8tqqW64LKqbaDpEdz6WkbB3sryGe798smlciaFNhKm7g3VpPzKPjcjfeqaNk7SadKSScpihPHlVe7VefHtkzpx8nMaMq7RJLqR8jXsIcW2GlGXOdj1Yp29kUYw4uUdmsNxpx9u3mKKQb2UQNV1SW5ycv5OjjbyQv55y/4pzYH1ds5gZh2yhr6yaUH6Bi2Sown9Xfy2Pa2VRa31wkodmopbicit7hZV/uXyRiXtdf2xyhY1KWFFxnpV0uqqafMN4rzpWoXhjLZBvKn6OoCbNj4A4d5Fwb6BqurrvYJRXuqJ3UEmZJgxp1YKjvPdggcyxS51WYJeNYLmWYYiTQDO80Nc+gVbBdHBbIlp3DXLKez/csTySgYnL6jlIao5vfp2Ux/yfZDbkuKdvvZ2MgxoBdEJWn8JprI2ToGSZlUqok3lvnD5G06ByXTZMnItzc1iAfE2bcrBZcYHIQViWk01Xi4lbz4Z4v5BvSJZN36piRIGVPnCOdLzKgpw+cmSxbOR7bUaDlUpzuOhFoUZ7m4EgaGvMpaWbml+ElqhEWA2Zaa5bQGOTkgHPi3d8pW6k6HGPVapkYl+JhKq184JCndWNs1xunkC3rf+OnmZTmHcxk1plSI1gim9KTEmqj2ZjcadSb0Fqp1Q+e7iWxYiHvaBIKpmOZ2KSjDylgK6idE3a3Gy/f0GEiIVWR36UdaVzW3KCZZx1imWWSmmPXnxdgV1GVW5sfNFbt0pecB5+iIjJgGWMXcR5WnJ4oa1aOoRRs5KZg5qzpFToe16UToHUvVd4kWh1ZKR1epJ7c5dXi4y7fXy4kJphe29BwolqWnLqW1s8catQxLNzhkh3SGGjR3PMWl1QVlitSoljV42LZ+P/hEjRuFFoy2I2kbWFqHdwJ+9uj2VPmG9rYkJ1rIJrjt7sO8W7tHidSXfBX4cXuH+ukn5gkYR2rqW0W1CC07Ro3ud1vjejnpPBp7yXddSjVJh/eb9ghXJsen5eHoN8h5KUQ7WkgE2hfU92Ske1acmlTqVcmJ5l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Y3FXiqZ4WlJua3NCiK3yh46JKGpeXTbqQDhyjDY/ZFxwnXqchWWMmULARGGJkJiUfqB6aYlHQYGUrmdYhJp6ioZfai1+royhhV952nt4KYF0qmsugr2qnDFMVFdgX5mKi4ODZVGBmV6oZHh2raU4vY9waoB4glGIwY2SaaWojphcaWiDhUmdfn6Emk9xgauJlf9puKaYQnFYkHCsbZGeza93aHSdiUR5Qpl4ToFvvU2i/n7/OlaAV36egaSnTq5nnoBtVrOzd420lIihj416Xnxeh3elplcbc7WGg5Jic+VkoHZ8e4/Erlp6a4ktsavlTGBad2CCZpJRXXGGttKgrW6NXnGPhk1Vk1VVa1aCmqaCxVaYi2+OcXt/xN5kUKrHmp25mJ2Cg0NJeZJtU1RM3pSfxp+3c1cndliCjGeQI7xtcWGKZ4VGQJRO38VvmYCOnX+CbIWHe1OrbYddbG+YR3WTpYFaRm3K5UEr0mdFgsVqplBpUU4qtSxYmpU7N4HZlZKmmlQ+PHnghnZljoeAvYSvyI+Du7pngP+0VWWkfHdURFuNaIB6ZlRNN0zYKVhJkFqA03qaS7VEwHKhnpR4YYaKhlJ2Rr9qRkGBQVy3dyR+iVJ0Y02HiKSdH9JQb58iTXGGuYapdL+edEI/q4lzlZ0mnYxSVriHmaBNbnzMeZCPq7DDooaGXZZOt6K0AYayc0fFeGQyLrI+Q5lQl4E5elrhaoVxIW9Ydpt/ooeOvGWxhWJUqG6ulW6RnKyVbWRwZXb/lp+kaHiNeYx+V4j0ii5rZGqcVG6XY2M2rHyBeYipZaSHomDChHSwkahWxmKIn3RvfYlZxaNAYmxbcU2ajJeDrX9mKmKNin1ikqirLJ6eYG9uY3d2qUqGMHBPezKgNqpQQZCRgoPKwoirnF9mTYXMQ3uMocFHxZO5yOuom2ufe+WMV5R8gJtzea6qUH6soYe3xVmXtwGtj5GbaGw2frd8b6mzfpbXfYeY0o+tcp9YT1ycYpbTkGZ9ZGNWaF+BeaOEiGnjsmrGplxFZz5lNUuQuqhPjbGul/JWunKQiC3amZqWgpN9hk+kkcNfZIZhT4Z+u6alN22aJbhFqmqGjKvV/4aEhJ51kLWA2VfERMNxVX18aVipoVOQUazFqHacZI67eW2anJc8h6yRS2mLyVuUmGM5d9pamoiRodiwzRgueW2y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pLU4hdaTuVuToK9tLWx3qZS9FTM64KiAZYCRWo+roJVMzK6kRJmliZOYfEXmY6iZhKJQSp+G3YBmPZVognOPSpn/ZopqjcFtiK1VLVSFTmIZZOLDtJOxVG1lgJSmqpCmoXRacHJ4nIaZpZKyVZiDgpG2h3pt6D6qY4SagYysiWZsw3mgnWt0o5l8uHZ2eoJmqGaZcn+Qbqhvv62oRnWGj3yDmIDFTnWetXVZPnyFc5ORo4Shm3OBi0VTdVVahJmanWeKeqmjkUJ8V4yPapNikZ9shXGCYIxftFxgnWlrn6yNjo+OioCEanJsaFZOl4OQb4S2lpFFd7iRflX/xpaDcGZ+b6VRlWuNVpjAcGpIY2SSZeNze4ieb2WThzpCrm+mkHh826uai2RsR4lwmWyZUqSseIJwgniOX72qUqRCVXSqvHthtZZIvVV9p3JqtEqDU32tAYRYmK2IZ3ZYWpt6ZZeDl7CzoWhWI4hwpKVseyJSiIV7dp4QZpRpNbSGpna8WHCqgGl1mFd5PIM4oW+FmJV4iJzZb3vHT3SXb3yTVK+XqqWieJ2QaqSCRHLAkDOHhIhj3IGULwm0ghccc2JjWeG/E2BTy3x/Vqe3zGOkCJFzs4fon3uggkWpeKabkW9ugIWSh2h3TNh1foOaZJhPbjiPt8tlpoynZMFUpn2KUGd/upyMYaW9jYdqfrCMbf/DTTt0VITAwol1Z5zOsqeaqnB4rMGdWIp2VmjTNINxbFw9grVXWZV/gH+AiIyKYItmav9RjK6GPmJnXLJyi3NnkpuGYLiVgYBytXiMmmuTc4U5mX2Kt6migGR6d2SSk45xX65shqISbJlRg2R9Yn+eanWIUrcyqXWLd2lVtYCfuOeEXibFzJw9oGZ7hnIzu5R/nmBfKmZ/aGK6TVpqf6B8kmSkVH8jbRGXjJNXq3K3s5GJiIt7eHm1hXR+Unx4rXGbX3t8QJvBYqY+oaV40oZETXprvpmIYrtrrbamq7CKaYJlblyhikebmVFWkpSZfs+ApmfMJFk6uWJ8ZJXCUn1zpIZts4X/sYCFakwsiUeG/2dedIvKZWmloEhroWwarSxZQj5kpaLB1ZF4fWGNmrK3DV6SgkKkjoGQu6fLhGeU0G1cuYY+l0+8kLur48WgdEsYl7elPHZZZ6mayWDSZslKrSFaRH2mhMhhfcYuUp55TnBTr6dNi7tthR3Cb3lr3l43VOM1r5qsllGCYIWGbHe1nXRhT3CitGp9c4d/r4p22qh1NJKGpJM7eJ6UZGOVsDWVdG11Vnx1V6eFYHx8OmRd/1F1S6d9gJGY3JWCgpFWeZ2Lv1RfUGFipmasoKFBdzY7PYVqoca6rkHphm15dmevhn5+i4+NUJplZpk3jsKZncHKSWRnP3Krj0CGlYGEb7x/qY1exm69eHaAjq5sMHbuQZaRWYZ3WLR4sL5xf29QkpJPjLGdcXWQWz03qQGq/U3DaNNW07qovpAycLq1k33LoItpa0W1tB2eUW+CgqGqfcZvbsSElj3ZusJOqnqlLlFhriq/r1Faj50rfZZCTVVMZ92UmUqSrsOMRmCkeyugsVCgh7LUuL5KhEJVeyqrfj1QX4VybXGeW2lwcJuEnXy5VWfLUaN3fXKWiVRyUH5kaKyWSmU5fbtwnf+Cf8GJll7EarqQb22iklFegmhNO4OOp5xWWZNbHi9vlY5PgHCCU2KLz6NofkKjsLuPoVqEapvUl8NUbpFnjtZhZERDjE6s5GFqx21VXLmgqUZ1nFI213Z0bX19VVjJJ6CuO9WqeZZFmJaAJ66OoUnAgHBKlB5Uuq3SqNWQbKLBl6OZgJahWIRNbxKojpR8iiSYlplStJeOr4dhlrWUlP+GNS6xnQ1wiqaFr1qHmUN3ebhmZrx4b0N4bnmY4wKql6lXj2yHZbSUaZ/NalJv6shEM0JjtGFXX0jcpkqIUpFsdF+vjW99t7uOppdxjWuQiWGBXnN6uV8vkpRQj7NyiJJts451KH6/peNvom9ebn7XGc7LwmreK4xRmoSun2WBn1iS8SKPNYp+rJiFoYuEbL3OeleZu3KWaUerkXGCloCR/6if6z/AlXt0b4C9mGquVI9vUY7GiZBaoIF4RpFxopphinacZ2uOk3Bmqoh1nEckhsFzf089kIueU3J+hmeOoD6Gif+LgXujelavzFeHiUaobp2TgYKTqHh2cWGMgK6ekS90hG1oZ5OsjWGQxZFRjHBMprlwVIVusHmcqZCiqWV5mGiIW79ZJ0tsmY1TfzlqQ1Ksyre3fDFxqENawpnHQ6Fch5WFYDV+Kb5rmKWCaX9VpmXSnKtpJzqFnNJ2XbuXwIKDlDmkSVWerG5ia3OJVV1gm5+e0U1yZKGxiLWZganTokyavWhnT22hfr1YmpbCrm+bjltt/0WRX0VcVp7NxIdbW5Bqe5h4aK5ej5zf1nR0Jm+VhVKBL4hGsUg2oG+Er4AwsKKMmExCmW57VFCVRKXTxYNtZX6JjpDabIJBZYzIzVq4hlB1wjuUmnevcXJogI6nXWKFTTyDfFVXcHIhnkpwMU+NzMtPYJRgjq+aga2hf5iAl5V9Z6Fqx3mLWk9lcP+UW5KJbMpiSJaePq51ebSwcISIY7PBbYd6m1FpfoaGyoyDuWCscUGcWWchZZnmbnVTU3yCpIMTnVG3hH5sSrk5QJw3LlhGjHhUu1DKaUenWLBupp17jGBakj2nlFt6YHuFr/+ii5RckKRzo1uabkLKrko4y4GlYXtwisBChJJqNmenVJvUmG1jko4SSSl4TDe5WD+GH7GTdJDrOFVmqR25OJBjZmSGj6tcUpmrknQ1Ql2fTJyMWzds0cQ7bHmOsHxQmshU2n1QuP8qV2GTda1gbUBYYpOvlsc6dIdfkY6ATV6xw3WHfoBumXN9d6+UlLG3XISpRUGygh+SsWuWfZyWulJkgI/nUo9xbsObOlSZdTzkq3K6kbNxi8BzZ+eaumSIfy6EeYWsuUGFi5Z2mmhVkl5OpHb3b6WcvZ2CdfdRbM/FkIeOgUl/mXSYcmZuTZzXeo6Bty9yZ5xzXKh/pUAfZ4+B2MFIS2fgkG9pbXSbAW2PwG2oRLUoizu7o2i1fkrERUWbtldLuo5vX4KVgEOBf5Zn3Y6SsZKgunrFqF+9FkBij0hZcKvLannX02LcBnW0dXmUYVuiWbJzmbuCkOudWEuPV+GQsNWjkouJRWgYRGZReoJkPUvAhSB8InxiXGRxbG60lbNFep+6fkTXXJdgfkZvN819v6j/pjKpdllmnJGH3LF+fluBg82XxIy9XJZyMXzSicSRhK+JlmF2jmuaYrqJg6kLUNRPe92dm3BGeGGXpoeo/7aRyYmCooeYd2Vev1RKWlRpyXF3eaRpdNV4l4GklqGfcTuLXHM+aXu0fEjEkZdss5KTOmtyZ3VOil5xZXB7vYt0enBsr6yCaqzLbHOIk1u5jImpe5ehZoKWYpKBmoZzXrNlTls5RHxsX5RvNZByhnmgnqqbX7yhWS9NtoViO6J3lH5mqYyAvWPBHN6xY2duvjVrU73ypLF5gLgjjUunz4pJgoVelo1UUkGX1YhYh3+sgwmnklWeXXKC8Y1hATlenZ3Gf5d9c2F6J1oYkWFEuHOFQLqJOc1YrSN0omyoqbNReadmoNKYkIpllD5ef3WsfXtfTUSeiWlrpIlNqXasep58oGpWgYBzni3CWeeyn3alVnEoijiYWXteiJlnGqxUgHjemLOXWmrgZv/tXL5NdBVFqqYhd3vFUIxcvEFpo3sdtIZvrJqbw2+/leesYJ6yZXXamLxguwGAR25vmbpXm3WdzItgOSN03z0/jqPJq5R8cdKEJWGVUW+MfVlWoWZg0HuCgpNWW4SDboNb4ls9Y4SGPjyPm5+5nrdQWSCve59wkqVFfHJMgIaGfIifkDMNiHk3mq2nPnQ4pKaGrLGJV0pwBHqUV7aPWZ1kWnmarm9dt6JybJJTp14zbZaYZ4qHSoShh5h/V2qNe5VWgHimgH5mbpqLc31hqjl4elV/VJ5Qe5t1kY5zeIxzhpGWrHQrwHt9cW6uO1h/dpmKgLVBUqZ4YkqweFRbhk1spzBsMoVZjH2tc2tYr32hgVJfeICQXlaaYY16/15yi3BlizHFzW1XQH5yYZ1rY3FGbsJzUq9zXnOMyWWWsZ3I/TKia0Zud2V4WExSdZJgXkpvq5ufbeuhSkq8/5zTy7dKjHyemWqNhINb+ZBmslE6g8OReUQPZ6bIa3FOw6mSnWiBVhWwb2pWcVCinJOtf7oKRJFvOHdhkQZBpG1/jqKlbaps/6+mvLDFyKq6LGCjksukiprTiIhc1EKDMqgli4usxoOsg+UpeKCeY1yxUstYMRuO73ichrODaHqWQWu/voQ4hmK2rEZ9immomcS9ezRhbrR4eS2j6INJPX+FUKDZjjykarWaoUZRLNAubPXFjG6ge3yCfXqrW5+ZgSp5iEy66IFgqY05bz9/tFbepqzAWnFcVLKad0t1RGlkUy9pap3CimFXWatykXPQo4dKpWuxZwGCPMiOuGyRpWV3a5KCbm/FsmPIplWjsFBwbZBrfHKhl1+DjXexaGudQ6F5qpB6knNQq31ogqVvi5Kyo3pbjaJ3TY1aa3hzNX1fyKaIa4qfdVBmgrBNU6KsxJ8xiDtisWyWkYmQiz5qeHJ/WImWbFyKOrSqcn+hQlBYe199WXRYapNPUndphVFccmnQknBpZbnGcYpjd6RTpYaoZoEug9aHw745makvdXiOK3uKanbTb4dYUnEBa26WpGSTcZeZV3maZqx4cmhrboGBf4C+tn5wfYCvduJ9lZiLQpOKn49EoKKGTmnQmY56sdeYnLqQUzRypHGWWZuEjaWTnIHRj3GxvI+riXtklplKU6CJnlU2eSxUW/+jZ3N8VbxpY6/EVIxgiJ5Nu3N2oGqEbGisek9pcYaOhViURaB8vMerfFyepV5zdodyfUuJinJmrq5nlIRRjHdNu4n/roGn5UdbZFOTdVleU3mxgY3aqH56ToqpgJt1fElqxjeCWKqgk+NvlduSuEiwqJSJd3pmY1iBTbieu22IPmDoqlpquJdcLI+ubGvWUr+V953VjVazc7SeH7cyftxnZJ+w5I1teKKwhd6K2WVY1JV+eAVuuptsnpB0i4VYX5FQWImUcz1rn1DCO2x7ZIiybbZNiqKurnJOY11+ZKhtobDVATRJcFZizJBmlIaQU6qZaFChKGVww3aUoa7oaYeldammWuCemIc+X5uRUU1vXpSmvH8gP0eIiGahhpDe0WGbcptakqNDZXaTOImhf6bzaIJAf5K6dZhSgpFmeKiPS0Bqk5bXom+BdW15dp2Ai1qUR1aRb1SKAa5roUaZj413PnuRWDV0lmq9h6yNgFCVlUyAfGV1n41uYJpuP4StcHKch5Vsqp9viVVIX52wXkpwemu0dWyqioByWZSgiV13Zm2xojqCPJpne0nJl1czqWE9X1rA1Wtvjb9pT2s1kyRxbVFnj3CLWWd5OJFtW01pkm7QVSBwXonLsmhYwojBOlqLU4uptKGXiWVkbQGEjkmAdaG7u6d0ZmlqRY/Hs5+Km0G2smlzjkxch8hUgHN8cZCLmVQ7RpV3nlKpvNSPndKag5OxqaB5oUyiqYalZXCleotDg5ebm2eLc5WAibFH4tDUsZF3mzuAYIKRhbS0w19PeZFzpfa4t8We00VAK2jZnK9Lep2dsfBKgFKBSso7g66sxztulHaH/6H2uq44X5xaYq9WR2udb51ldHa9cryHsK/Aa5tUJ17JgI2WfDOkhUE+fY2LbW+yt52pXZJsynPOgqnAeHjPpYrfqLpNPcly2J6nBs7WemKKNfuwfhnVfGhLaf+cCknIp7QDll8ro71iOM8Lt886dxyRTJVFYLWFl2fa4uLIZMu91aOKvp1rbxs6okc1mDI2jfI1NJSJUKdJndadY3xs1yPbareAgHrAqSzGNIpzNK1L3pPGEW2UPy4/Z9dZl8JOga+fx127OFM2VaCcXZ0qJ32txmmVlmC/mb3RZXhtz31fpr8iPrjoeZpy6lWFcHxqhah+86gwvldUk1qap9BonSKRpHtHbWX/nsI9XKqWKLCGg5hRMDJhYUWTvampoWTsoIlTskueeoBnSkhGlh5AR4eCLTmstLd8l5eqznh6k2aglGigm4GsQn2SiO5vs4sZYnI0nZ+ctn5zsq6ngOfKfQGWkFaSNlOHl3+qjyXIv8SwaotmY2ihrlCQqKdcGnSokoZ2NVx8tKLKawd0THepW12LezBSUZFsjEmoVbGXiGKibF9zkEbBY06FnrNeZT61r6Bak8Rib1OJmjqrkqtTbWLmnruXq4WIX3MeomOxeXSDc1p9WaBkgJamxHCHmWJRx1xyiJSBaBqSWIuWd5hQmkpjf24BvYF7qrRMdqKigGBHglNsm6typ6GqjICFQ4+PUze6UR+o4VixWFStm3S/YCyBl3dshDGGdlmEzKBfaLWVe3hRnO5vla6SXcpgl514d4FlpZGxdZ9XmZ3slU9urWaP3FtQYaSXhFORZXrIsY4+uWRSo5F2haFMaEKh0nB8oKJ4jneefGFYh108aMabbmiak5KYdU9aanpEQIIxZTyNfHRNwzKemal2QmaxjiiFi217l2F1T7xcAYWoUUVcSoKwbbGY2XOHUH5ijHJyU0aVaqSYb4pwmJ5ggn2TV4aHgZuhl3SLfoFtj4uOdIKV/3h7YoR8gpWHnlmFoY+JfsiMqn2CtGd0dmNdbzuPemWNmWl3R5mFsZZsdIKInJtjlXChb3ymUT1vfY+VcpxyloF0aHZkl3/Cf36xiViXcnNUwX1ki4JucXVXmot1Y5ibSVaLY3qHO35fhXh7WoyyhpPJtl9zkajLPK6WvIlSYDX/MK05dzu+ipK8NexPrspnRnBoj8HaXm97qmGEZ4tpaE6Xh1CTfZRlsI9wrUiQdH+KpILFGVeIgIvI+YWgR1NpcKF+bm1MmzDSq5aJgmtuMuaOoR4tJlrAWIHga3iDwq95eTNVtQu2dH5djsF0tYVxn5heOqqJjaRfh1+Kt9B6lZnUUmCEQDONoFBJcJrKk3GJV2WeQpNtyHxBXjegPaNGnzdnPJ+AqHGbaIVetophTlik/113rKwuszlKVYdhjGmIp22Pb5t0ml9rS6Sik4l8tkNsbniQf51bb1RDYqCmO2BaPqith4aWmhgnUk3IXL6CVT5sdzRqVmtmMpmBx5tybBSDxzw7j65RgKBmA516vrOJkm97xXpeaiVSbpIjkFFlzap/pWGaWaMYbdhmgH+HcGxaW3+wgemglCFvppfSNGxWVslYV002S4+GUOOsyG07KGtoakNWs7Ozpyr/jaaPZhtzM3GdzY7Lkgd1YVCSykF2paNQvWp/Yo5lrqAtizJ9WcJMmI9qcHFu1lhOkWBpmKhlo52hgKHmiXtn0xx2hnxZhcV4UXJxO26LvnZhV2eVfqNOzJKMpJtll/+GkpWyWnuUcozHtJuvajG/nWxcTK1NO7nEj1Vod4uZT3tti3uHaQ1MPaR+maycfE+igE1cZWapesSBV45KorK7aJJogeB9Y6GgYVtxkZmnxXpfbYJvhLt0u3apppRN4V5ffmOmzZe/ooqKNSIui8lJj16Et42GbCz/mmuGU6OXblfIopVzllGErPNg1JBXMI2DUSSsTLSQuFx66YZXUrXBm1WuYXVytYxhna6dhn1JjHBLqZp9mKCqJDW1n4Cink2rNZODRsaPk46WaoBMldVAv6ZvgNg8bqOYVXCAW2G/UJmSjaJkoIusSYWIbTiBjDI9vaDBsI6LWyhWpsZwapxKZaC4jYawI75q2HB2aYxcwGV+pTbAaHT/t9NTllu7U5+Ia4d4oq6VPi6QeFWPtoObo36YaHicn1qCbl55eouHbo5WmoaXAXppkm9Fk3hhW4eAv4wvVZxZUsdojrNrk5xqhHVToYi8uqFzOYiRo7K0kKFHWI1eXXV2i5h0ra+ITWtqXVOep6fVpZHdgEZxSHuhb5GKkIB8flWNbFxeg4CFs2hnrYWaYpWVvpJlj6WSqiavsHBXtlUow3d5nYnPlWyUrRZfaGW6P42rjpt1rkdaAXJzt3eDhJNlJFe+xJx4soV8h23god5nqzdYg5+AyXBHXo7LiEF1bF3nSZcwaGlpSJCDja9yU+aGYo1kfm5+mbNhod9ahTZ1W5A+LLCWTHqekk3FWmy3yYS5bmtGokikdIzNfJd1R0eYp3Q6PIFOPI2Jnq1VpEiRaYJNdVRLMWhgAaGbjj6KqXxMlHSBYmWetUK13b1fk4V3bnCbqpVykmVoajSSJ6NYe7KIcl56ayxQZqhdaZOUh46Yj4hjT21qqIqpmHV3YUatja6Uh56zNaiDn392YJNrlbSoiy0LpK5YRaGUrpOiglNXmXg0bXXbjnx6Z53hKaXSc7u/Z27bxY9Y9Vz9P3g/tJDuT6uSiWeq7UYtW7JNVxZRhxv/oIytfHWrWkjXd8M1eIV1a7Urv2LEnZJ7mapsOkeoj4laTmRiILipV28vKkhkLpi2Ihd6kmac/VCLfKO7HVFmWHqohmmdepKkhmZ216TpeZqBkoBxjGZXfVyHnzpfi4duPU1tMHmWo26IjWVfXo+xdGq4f2WTmma6jH52cmdwbHeVg3WPYFqZV1SgmU//VpBPqM+UdWFhpZfAhn+OZ8KReI9dVoRzj4mRcmCGjU1biHiChnvI5Y2Fj59NgIqAYptvbsmTjlZ2ory+Y3BEKICJUGexlm9agpusanlEuYS5k36OzmVr3IOGpJFapDTMZ4dqwIzEpExsilVkUod+aFw/vaxNxC1lp3BbdnGmaqRt/7FMgZV1eV6BnlZIXaNniWOU0LRfTmyLOlCqJ1Z1mKRQVqtZcFpaiVeidrtvv2l/0WIBdXImXbpCR6S3MsJfjY46w7SvjUiha3fzyliRdbq5gHqmHrLwizCNla2ibWGceYeXsWuBS964iNg+eK43WEyiiJ6FWJ/Tu0gRdddla8Va53B9sI9bv4d41Nksz6hk0JZ6wFx3QHDAiZqoWF83j8d2m8lTWo+3e3yCb323a586Mn3iu11fj7XJnrhdn0qOlPf+oIU8o0+Obp7Xu4z/Lch+SYKpbz8bXH91WH1xVqx4skyqrXZefS2MoIFhql9ZyO+m0omUW6ttioBwao8SYonHXG3XfjOlfs2ar2F3V223gqadOZOUTLXAcFm1n4RVq40wc26nUbWXKKLQvs6ffQGVX4ZefFRspZCd2FtBpnKRvTrkaiFJX0KHoO2UZmkEV4uydIxVekGKVHqygXQ3tl5cfGKden1pephku7NzvFOMt2eMdINsS4GHtaGwl0tTetR7YJ9dcHdloEx/amKnbKOIlHJ9ZlqSeMw7r71se1hadEgtaX9eiGI1lrSEoWZzjJOElIVTcmN7aoWecK2JhISThqlmapKYk4HdaJKDeYiRnH6KZSt6q7N4fIePYTZQalKseqKAhpW3uJZhcKJzoFigdX1ieYZ7WYBoY5N1fmiSeXWRVHuEend6gphhXXWOlsh1AYdyda6dnY2qcnqCTa1ylaeTc4pWTKZ5ZXVTvWerYKONgatMfLNkmmJxb26IkZ6Pcpi3jlmAe8ywhoYv34ZLonZjhomXhGnHPFaEcI6Eo3mVY41UwVmup55ucIeXd6+RnouFPaWqil5hvGhEnT1dOo54VYGK0pWoWaVtOU+vmJxxhGBsY6NVU4NaAV12l4yOxrSQJ6uFbV6Yol9EUH6M7ZqUjFGgqZaWKGJnyrZvWHWYy21icZtnWGt9YXunNYGPJceTiI51roRjTqyCxqRbSGGtl1/OgGVfdY6odHZzgWRfbjRrgoV5lXLhPli/r7Sbj2EBVUyGyt1je7hju4uIo1h2iSdQ01RZjmZpj1GkiXeSa7W0lj1xW4Z9jEd6o7JeqVLa4nf7T9JsnAiDzWhcjMt8N6SzSJDAcrdRmZJcpGwdmVhrb5NYuGpL4idaoJpOL5G53FRch1a+hJiS/zpZqTGuRqu2dpKwnsuTcjuZntfFTEfQCEzLbZtmkna1iHTObM7wbmLIXbg1oUWvtEWbL5hcXayNbWJ42EykXmN5j/OlmHGxt6aOpk9olGmIcYlmeXylJE9UlBechlxQNRmYweRseL6Ce6BxrbOVF258cF2vY39WO6aNHJh3gGJuh/aDUbNZopBwVC5+tjpaepFhjKSQpaNBkoWZb6G4q9dVcJx/v3sBTkl8PmfPdd5LjpvJrThISnGUwY6KYlpwl29+O2R3k89wlkiUkFp1UaS5i4VgmaCKisOHg4uBfGB5UJZqrnt8zHbQe3p/WD6Jenw1rIWmX7V3dpJ+fAGkpnpgun9uVXWxSYiCi2KCX02Rs5OPfGCmTk5imGizeHV1siAZseiTmn1DZ4JPj33hVHVxnoiqiMF9qVA3lKm4Xo2EiAWhzJV4nY8zUXzfkTqPS3iuflp8V5da0DfAi5yRhrZynn3zNf9GaD+Hd7risYiNd3ZEv2pSp++CR25l242XkR7bzMVXuVV+oK65XROkRHNCjG04t2a1nD1NNWSbzZwhirC1YlZaNrlaQIV3c0Box6NbtG5Dhk9jQVCbTZpnjHRIUFhhSWa/edaGkFKTYmo7h2uhb2mSiX9ZYQFZknCgfoVpiHx8k5WInzyNPUY6Yox0cUZua6Cbom6DrIqAXo1Gfn9emYmegI5oLYqvVaCdaK+BznJrblOFeZC+Y2uSsGOBlE+ulniZiXKlWXCmccaQfy6Tv3GagX9OaXhrXW6VVo+Ic5xOT+N1UZlZcaJtf0YVbmGAYaN0YaBiWZZGW1G7jkKLj9Mzqbo+gYvVTFrSOcdQU4FegVU0nUWhP/9bY5SfRJt24NNNTagpooEsesJRhifDrLaFbbmRtrVihnV8moGkaWOAc1BuuWukrn61coJkrbl1EYMLVaOpf39ZcptCkJJ0UK94/0qPpWNjVkWWt1pjc6aCjJmXg2F9coFZU2GJikmk4XiRXdFXbYxmXrB2m7FyxI+quDx3nF8/WCKkQn9oZGt9kIh9bLKtl3mKlMN2aV1tacRud26IekjCNISlRVtcgJF6MU6prTyYlKakcoHAeM16d2iin4BTtp9LVnmhjWV3xHjof6tWe25rbBxejnCwvEBvvIRciovvjZ6so0CWirO6In94NlB1k5KxrySLjXGhwEKzkYSA0ZRZXnprd1O7nGJpTn+AgpNmjHWPjWur1GmIj5SOjgF1YXOsUbZtbKYyZGatlYGam4eLhXiveYyXqKRvo3/hoGF0bYWAMneglnCYOdFfcU9pjGlkgl2pcwh6PJJbW02AL6F+d6OGv67Wav/IH15lamV2U159pVC/iYFWi5CpY1FdnuZNYGhtYoxBc11Yr3t3f6Blc1iJzrAsn+eyjlR9cIZElG1taHlyaGBHfqRvWYutf5Y2izRkg0Nrrmhib3RraYdzk1uaZlxkspymq0Zsa2xtoIyEd3CIYp2cl5BCl5J+cZSIo+H/g6lKfHNKapOffpCaZbCtqIlmZGRWeHdDcGWNa4OrkZtprXRLlbY7hJuawCR8bVVmnndsVVeZi0SLaJnFaYBCSGXZlJNgdodSv55MWLygu6XQk1F/ki1zbHiehJCc3pF4j5FrkKGBeqSKcpKBi5OVYV9ix3t8erJtaXuWop1ZopO5WVN1ZHSTgIOeZoN1ZoR+g1Z4qZZccWpsko+QUh5cjl+MZIB1jG1XqICLmJWhuKSbfoRbRm6RjEJxTUZnfGaqiXqwpmFzgYKFZXVpXUw6haJxm12qfHWGYFmWpUty/4JDbnJlX0fdij6i7EKdScKJkmI5ZINEe2a9LMJRkFCurTF7PZNnHpaiwqN0LZxakZ8ceqB1Uniwn5iyhGihTo2dl5eVk8KrpZG9R1BEOjB0uqF4ZJwvkv+oXFCbsKFplKpwb+mkmb9UjIaMUUys27eCkYJQU4OcuX2IQGyTgIhzYp2Fa6CzdjRyeNN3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iFOrT1VsucKVh5xIaldhdXWaWHqfco5pdMJruU5bVr5ZUroxbmZ1fH2ZVHFv251TZ4pSWYGEVHoococzsEBfSGI4XaGT/5C9xqBaUmhAtclRl0UtcmV4hG6PzVOOWWCDdL5ckLBGiWd1a8e9RoiGkKykb384a55wnphBYJB/a6zHRWVVj6n/PINkjmZ8vIyHajxcQJy9eBqIjV3Bq8aUf3VsYF5pxcmYgoFWg5R7kl1fM09mjMCcgKhVPc3Pf4RhbJ6eZbmWy6/NXIGLZXRjpmeATqpujY13fWCMulrLa3OKY42icDSMhJTDoKNnmGCCYIU1/+BzuqxyX52BmmBaZYCryqeDa3GoglR+ZrKvf4B1mWh3Z5iAVu6EeHZMarjqtbJtQ4iNbXd1V35bsDtLno1+rVKHNoJRZqN0QY1bfoO7jUyeWG9OlIFWe5RMqmVXx4DgwIh2pk2mZkJAco5rnaq2P4uPvnaDUHBM2TwWnKOkhqxTlIgrNpFEGZ+JqDaBwJuZatiRcbu3v3+OeIhvznqvyEo/i0zCQiXS+ovGTE91dL2WjW1Ti2xEUFwssMYwlmvCVMVikKt/8WXAZbyjfD1YfZv6ozKMFNqujVN3l3x8MQGM60ZntIixObiOYXssmFpvJV++d1Ob46aLaYO0bo673Q2ujqPGgxZidVdv2Z5xrFtXviJOGo6Mr3Z9vHl2KXGCR2WEX6xyXXxhhW1CdW2Okk+PhWJnMp6RsKVteFVfZVOAgKx2lZWtKtGEY58/aUZ9imU0WnlVaIJ/dZq7dG2Gn4uqkmlmUpZmuZtrX35YdwGRX6C6PWePWqWjyJtSuXEYg2B2NJ19kHHLOLFmnGTJL41i6dhRnNWGqo8+pqKzAXCHjlRpSc2+pNNb8awEg6B0VeBWoOd2fG9wQBFrrE02a4pty8FHllGfJ3crM/rG1KRsgW7Ajad+VqSUXJphajXFfsFYZYt1Zj7BbzqFgKaQfp10Qc12r5izZJ+5j7WcioiYub1tfUtmXjx+dtIBa11xcDp21pctvF+Ta5WcmH3ANqEvgIpvqnRxkEC4p4pAXUSpmVWSmpujmaeYc1dqc62Fdoloc2J5Uj56JXR8MIF/l4LaRnusaH0whVaHNMSJgot1bihJgF3AWJtzgJmdbSODbWFvfIU9oG59NIFZllFbX1mqSHHgbbSQK5WTi32menZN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ilw4YcCFva0+eoMPqbSBklE7wSJOlnWHsFedp3lZhoORcLqpundhp2t5e4qcTJ9AiqOvr6qugYNirx5VusOWT8vHrHd6gFyud5PYqHNvHYljqEuIXCmLi8y+Y3ybysOkVLSQ4kB1ebQhq3h0cHuBqrCLsn+xboCXoWeVa7Rqy3NHdaBumId6obGQlr58hpps/50hnM1+Qp2DXEh/hK6cg5FwuT+C4sePpk09bjXQ04KGpoOtnJtzccqORFvBjlN3VE6JWJmUO4I/rJy2XoOImliZoFqcmGCEe5t8dYVUm/8kbIRmP2ZsM3SGtn2bpZC5fnplW3R9f55usjeNkZpkfGWanrR9n59cZaJvcktReHRkosCWgq+InIiUWXnMn21/tLFcdmTIKox6oYG7uWugjJiGboe8aGSbfx2RYXdolW5mnGisedGBlmKSNjhnUbmFomfDWo+LqzJnWGA2HImCsqKokJOAkIu+WnytYWtwSkGce1uAbDxp5df/bTFzZ2mMKoBVmzhsU5k8Xo9PUXSXUZGGtN2On16WX5Sax2+1g2SwjMZvRVZrSImrfGZULI54qK7AcYiVkYYfeVWKknydj5t7VdtUq3aFonWjZ09xdVJZaqR2vzZwqsBtmH6IgZWMhJp0c2qxoC+Rg5OLjJXBv6WncNeSIp3ffVFrtJKwgHpqhVBgiBRTYn59iHpduKWNyVCFfqJH4ZO/yU92uE5Jh7BEg4K+S9Kxe9YZqptKcrqNLYr/Y5dNem19+UuNbWiVua805KR5klqLc3N/Qz9bbpB9U3sjAWteOny0Y3SCxT2Jm1RxmGWCjYVpdo6gJSzFk6/FZ5BFrrY/LlNZSIxVepquk4fejTeqOj9CNcbHQIG+jzN0TV6eYJWRWolDaW5VX3FuUl5bKatybDqKW6+YvoxFpo7JH3qFmIKGTZA9f3OBeX98yzprda7DgiV2nVR5mitqJomUV52C9eVklaLBlF5VfXGVfJKqhIaWYmdmWWimZ0CEVnR1YJPCm1w/b1CgmouwE214j3ydfrtdkldsjLmBZK5Ha3M2kntdjZ9fkXiUiniRtZ97VZCVc35hpJ+YTaFq/5WseqDBd2i9YmZrpNF2y2858RueoG+Gj3+GPJCuZy67Z1nPuI6tg5CunH+4b66cU59y2U5CYn+7nnGeyqh8l0Wnd4OOnak/Ql+31UmLk65SjsKhUUdNabS5ZbGgoZ0uZAlvbMhje1mTvJErUKtLcEZqzJxab4yCMLGmel6FZ2A3QVOVlllzP7qVAVWcj3twqUuTQ4E/tYd2UlJunaO/bIavQ3hRfYa5p3K0aUhrQrpNgJNdk5JVd63heq2VwqwprTWhdo6WnGN4jnmYeDx6SIx3l3Bwnotyf0xMlrA+eHOQcqc6eWGZgzpMrK3HY29CflOPrVDFocuEcgGNelJwoGyqtcKuxY5setillFY3RiWSoQdynXtATpBvmpw7X3x9V2dAgF+LT2f2v1ppVieD+aaowIg5q3qni6WOvYJit3+4UXhBSrr/VoyQSJyQoIKgnol8bVtuUhhGw4Jrg8hfoHw/WlqUqnRvW49uXIJYT3lOiHk5XmmSsdSzNmRxu4mNJk5dwaNNgK2PjIGPgXpzcmKqaT2Qv260dYF9SKx/gZFNZJ9mvYLMtKRRN4JIOLqMl2tgkYxzosyVdoMBW3fkxyBSkI6cqdG2U/KZmXtkv5gsSz1bS4/Sim5OrnB3iNB7pTxOfznD0GRXplZkxodtcpKO4Kj9cWq2NkneTVaSYZBCiJkpLJR6vHKCQZlzYH45hkiMiai0pYbafW5Kf5VHVX+6WsssHaqPL1RWx5RxTExKXHCkrlGEWZkeVaZwau3E6IlAunhDmlWEeWVHuJyNaG9XkVSIGYWuc3/DL47ZzWuMp291TnCQi/2ug7mxg5OOf3v/RVCjgYqbWLK5nj4/brWKeGh5eyuWQFyWQXors+yTbkR0cYhYLzy6b7g7c0mA3X9ecpHZQ2Oph7Z6loOOfJ1/lKEBdF1obo+Ltotaf2jQkUSLRnG1e6FjutFegaFhGxqWlG9bgFCxtn5hk5inS8uZT6Zpp4XUqZt6WpOzX8R8pohkpUs+moOFcF9af554ZIKdjmMilU1vY0p901Hda2FomYpLiYdiqn9NryXegYnaeE2QkYZybEizxndTrTCQiJyaXK18kKKZnHEwT6FsL3iAuYGXVQHInHhbXr1fXLSydYdoYHNeZpBubnmkoGmncaVsaJFRb4WLlsZKmmmJaJFsi4FWd1iLTi5kXlSJeZke0q6Tr5eKLo9khnGMgKV1l6TJZG+UtqMpgnuBs6GeooZFoJ+Be32/ZW+OgKhUZGZet3Fzr2R4joN8iE+JRo1x2IaRXPl/tVJnqZlmKMqScq5cNkxmlIlctJVumo69mUdshIdrhm+mjr+lg0ugjYZKpldMh3h7a1ScWKdIjHGfhkGxmHxfm45nkpF7npXaPRCUlG5pAV6bemCUkJmrbL1/q4WYaYSJdZnAkZN+g2hxRG5VTbR9ep2IRgGI1YZ7hbOOeoKVjKw9WH9wip1xc451qqGtZXlqj1lfdHWhtKurcZlToZhYlY6WlVlHn5OesrVau2yIa1yOnLNnn5N7rnRbupZ5hlszkVZKgI9JqK2jp2p7cnxQd0SvqKRjf3MzTYGSh7tebJ+ajpixWHyg3oxydmZxfKKigaqRZppocl4snmhmRnFZsS1Mo7qgoHZ0dnZHgaeYQ2jCXEaPWXuSXWRnY4GDsGCumn66VVplsFxmp3bElpe1UpGQQFlvT3FsoJKSeGR7hritepuqW25jfJdzM1RmrrFeu/+Zbnt6YWqEYoZidFolOmJkRna3jYHiWHqPZR2Lp4m+aaKoZIZWbDdSaXuUlBpmjmdWZqWAwpuswcc8b72PbIdWYFGHmDgwU/BUd0tsPJ+b2lpsardkK75NZkypdTNp/8Nfmj53gGxdX4OSgIdQh27XvHaM6U5prd9pebaOo69iI3Nnko1cc2tuvZdscmKAV4y9naF7ih90g0LFZ45hV413kq94aIKXmEdEdXpWw2oUzJbQgYmbLYGkY5FmU1d2dWdxmYmLb0iIiKR5fH4hkMRiv7CNV1Khw3h+hKGign/BgKCMQnBokXt5bmqaKoCWiW2OW5CfsmCGhYGeY5OVrIBfr7ZcXzx0/3p2iH1Zf1+yskezeWZsTWDeTTuVjJ+NkKxcV41O0neCk2exjZkKmH+ldKm1X0VnH0aAoGt8/2q/VMpfb1xwh3uciUqhcaGCc4ROc607mFenpGJpMT1xxHk8knCZVtSEg3aXrlNsO8GRkYxoaaKIn1qcgJBZhNKly4aWmYGRw01ST3uA5aD1J69AbrF7eGyqqotWjZw+h19ue1VlbKfkO3e1a2iklUKvAaUgRZ6EgmpyguB/RnHXehebcDbQgXCTf2lpiH5onSOaiolql6tsk45wualC01o1iIBmk86pVI6xX6pmgORAl0SVk4iJVkqGp3JVfRyGt3mg2a6dW2foxRqQPJRkkTaqi36QgNGVfn9jr6SomIOcZmmGr2vFSJJDi5Zuj5u8iVxldk41goV1qsu3jUhjq2NjXKFjzHWfZ0PVo3yxiplmeD9WuJCkr13GrqiVqWqJiZ+VdcG9gVeZx5mewnvZnVDKqJVdg7bAWo8doYJRa/+PsDUuMcI9iV5Sz3d+bqN+0OFUkx5vVs5fQ5JlrYeY1ToNR9i3fTZceY5NfIDIlneSbkfXY1pln1uEqVokeVgJyah0jJMtqUHcjbYKkYSxba9AZXWeqzQtosSHQB+hibhXSgE8RpXt0yzacG47lFWlsGp/f0+WNGp6P5khXbMQwWGOjRSeMpeUwmKnn7RofJA0gFFPtINQmq8yb6dl4EVxK6CXWqhZi7K8FIhXothdgjxltGRZJH2zJyakaDtRiLdSglZmVX9ljnHaKBxixUJPaYBxw1h2AVl7bz6f6b+fx4jamIertI+Pg1p10xtKtpSobWCkub9OgVd3SNRso0ebLGeGdV6GvH5HnlR8es0eUpswV4iXr56/mSqClYGRcoABUXOyfuqAsKujg5IrSGO9o0/FV4xnxqyxhT6wcLOtZZN4eLRvYndvyleSjWlLhqBzkYJ4sMCTaVxGLgt6NpAfcFhHgqRMxQpT3bwio5pJXzI1LFGSfZWknVBRN4GAiWRYZItxX8Ogin2SveEwa0NzMIF8Q/9aoonGXIWFkIWSK1CHz1hYnLwzWon4LrO0SH51mrN9hluTMn2vlHVlO6FYQmx6nKz+k6wzlmWMlDB4N7qsty/SUWaCUc5sea2WrdGhZoyBsFksWYeSiocloRuRZXpuZnBwlGN6wSuBN1q/0sxAvaCePztjgl1RnpxJvaBHl13eTnMoeU+xAbNguHl93CWZflS9Rlo/WV6dRNu2T5ZkZUS0sExsn5ZrqyynlrFXlouJLmdvWW3Yd8NTzHGRyI6Fs0pme12SK4+QfF5kfKeMbqVYPrRWo32HqLuFp4wws8dgc2uT44alJT3PY51mcJOhSJGjfWWRa4FibJp5YmB9uFLVdZx0YxeGx6BjPlyBa5BPi3xoR4OGs3yahpB3SZCsMlEBUp+ASqmbXWSLoWONY2N5fqOhcMykcpqCvlt9a5Crh1iBbYJ+Zz6BjqfDkKGBbsWEtlZmhaRijlyaalhKQyu1Zn1pc3NRdtiGiKiwZ3OLj56GzWJwbGKRUYeBdWh+cmyOdWl90GSRZqEgXpdvoW44apwBdpVfdKKKVDymm5Ktr4arSW3LOGBlnHp8mZNvtogxeGGIeJl5hIuHeGVdeaO3opdAZ5ScVYSUL1AXq0twW2UocaF5f3VGpLtXq5hyQbh0ZLKplmysiaF3v2p5LJaCloqrc6EltKLAcMJyW5OnSymPbE+/s4jIjnaKYolvdUB2k7aBYGRAvFNMj12NeIpWjJuqb4RYgku7Zpy0QlKS20yjjZ8QnmeqTbRmbU5nJVjNQrKTRmUugoqKiIqtfqVci65Pl6V+p5nPdUFwVFNGvGRzYp2Au/+tfiBkqVoljp1Pnn67o5bsoEwBbl55Z+iNrY1pg5BsdmiDgbUveklyh5l8MW9GtrOldnx1QIZ8QYJPiXWQm26QRE5RmYOtjq9rbY2dVb2eYU6ydFh9OZeUEWqZdip1VWJZfm+UPKplnJJ7A1psvm2oXo3Num2NkqFhhD90p3VlN5ebkT+dl5zUXZhzdpGEuHpRt0GpYXtfdm1xxXShCoqvaX1ahoGCRLWFSYId0IfDRJNZsI5S1m6OdGOIipdymGBDeiuNi911lYlMpXMxdFCQcVmRqHOgmKdQaXl7e+dgbHC1f45bfotjqJtqUKdud1pcZLssuf+XwWJ+h4Zzu4V2maWRkrNYoLhldYmLcJaeV9Z+cG+XVZOphUaigDaqyLhXXKhw1Z6Jj2tOVlmYzFFdjGtUcKv/pp6rz4FxfWSsScuNYXNIgHOZXFZxbHHAn6xkc1CVWoJij6mlh3SltFRvWr5spKt8dVBnhkSparWNoaqBkWhQWblLCWyZUGl8joKUpQtUc4FynWJcl89XeFOoPGOdjXRpfYCpuW5lWkOQ1Hlnp1upZ4B0pldqrbNzkGmrqoLcP8JFVIpjcHZdGrOYrF9IWXSzrLJojo5Ahny2fLRsf6lnuFV2dZuPbbcBV4koDYRkbp1cd2pujmiVRXB+bpCDba6CdaNBsGZcd3WTeReYdm+XYpy0WJqQTjyFsWKEJ2y5nFL0aAyLP4yKkmWGBXa2t0FdPXOuX3pvSWiFr0uSWqGFVmRJWl+JRX+DF7JnhjaXVrh1j3F1a/YBu45QVYAoXY9mmdiPpHWioUqLd3CKbNklRaFuiWeJldPIsKBopH13kW2R0IW0cnBWpL+UoaVZa4+boalEa2JwmjuIS43aQ4J8dnxgKll2rWKFYUPBmlRplnRtA7lTdiYUqYKpalG6eckcMFxflnqjcUhup4ljdq5APZKRkaVuYId5eCVxfuupOXekh6uRJG9/imCbAbZjjB+b4WSUVWN1cjOmeHt0VEo3gK+1VkphpyKPk2DIVGyQF1CqI3iImKC9dK/G+3F3hoHzvpukdZeSdTdvW4GRhZ9xnomKkV6iSJxPm4h3yMyoi3xqSppXiX1spKv/m4FXnptIcR9BvDlYfmB/tmuGeXmJPLNknuWOrURxdpShX26BB7g2vJRnOm58TGVzdKqLtzthhXSTilulYo5rZ6WGX7iXYN03w3fFdExVyqXXfH+VVml9laWyRbBmoXmFQ1J/T6RxaGmEwWaMKDSAzciGoIxM1Wg7fnlWfm6SnHjHqqc7csqDjpBQoO6pV4MBbnT6qmNXeUgaMYfivhiwhnI5m2Wf0qpYYHp/499vUmMXUHKeTGiXrr9t6hJFXFZzMDtKcLrRcnqXoHdseUmoikGhja6ZMo6LoZRhpP+7WHCSc46hoXWBOniAklN6jVG8bp65jq67jWxfSGthetVXot5mi4mg0G2PeZeQSmeKe6VHl2p0YZ6Al5xcpp+TgFZ3orqvqHx+g3CXX42IqmKJlmtvnIKraZS7sZrXW4NljKOeLjKpeJh8d11sokyCe22oWVldk58824HepVq5fXRxuLWlO5uXlmFdKI1OjoQyf1/C23GIldWfQXJVX3mEc1X8AUtxv6iS4Mt5NYzO0OFkpcDFelGYbiqdaX5gZb5hDe12Uo8guspgfA+x3WuDYcX9hrTZOXZrQj+g6653emGTjmqqOnaawrx/gXlpua6IhmPWf5qYlclMZ0yIUXtKomdtUpJhUJVSbQF5enlgbX6JVrBiVklTVKJPxqGtnlWUwVxHmXpfaKNbbln3WlRzO6XZv6RJr0kjk3VyZlVuXUF9LZU/eVifn3ZXaSltfnyKr7ychpFyfYJ2VW06TnqNo7ediLKWcF6cV3ZjcWBan59ebFxww0pxfixyo0lfnqsSiutxWHKNUzFxiMw1Y0xhYap4fVWIWyFnXiZhJYptdn9xhJV3m0R5z3uWm2hnq2bOdOxrnhdch4Secn5ooJaINH2YWU7woEFjJURIZEqTpWdYZ9eZ2zyP/2HATjKqmlVVtri3h41UioDRZqpRZmR28EBwlERyXWGldrduxIx8ZShXjpGUgzqLb7Cfi0inYo1qnKOGetS2PlFPkVMewHOdAeV0krgIg6VmXYG6uK+O3MZhhP9VPWqEwVOWYUVomTeHcqclU6uljqBsa2NAzpmAQZWMirJmiIGDecJRjV+ceFWFT26uhomZkJ5AnpN7Q52OoVuNVn93YKhZmkSFW3xLfVyhnF2io0FXl3bhu5mhpEtXjo+klllnyniPvlNXhaWbuLYBebA1jqdkP4qAuHtoX76VTm9zppU3kIV5nsKblImXcISSpH46pXJsKFpxSiliWGuLhb5zeuKubFqHlWx+lKHCcJdtiIpUPlpghHRmvGa7yJmGpImwnaunn4SPjn5IVkidc4+bjoa5jp1/1YVpXLR2tWDbw4Gva4XNpLCwy5qCjjWQq2OPcoZ1pKhip4E1Y6CjUUibbbOJcr9HamSBhXZdPaD/aVlzoU1vWYWnZZVqXY9S8YFyrnVhe4yAgnCxaF5+gqtt2iyyVFyig3KPw2qCelBrdXSLPaZQbHmGhE2rhaF0V8KkV7SVjXKXeYpThUt7VZthSKqJfJE/oZqQkkOIWLN5dgGDYWmSpG+HjFGaqb0qq4G+fqNgonQrbkwbl7Z8aV1LeaV2I3SJWJ1WXDdcwIVVSKSatZ1nQFKXX4tuRXJxTI5jU2pAc19mnJu3WClp7d2O169OnR1xj6o8Rq1LnH9IsWejlVyvi3BZY5t9T4SotHGAvTXOUW5piHVV2cN9qa1/uIakH3qAl1aCaol9agGwwXmXe6VyZ0A6eoqj5mewh4wwssBYaVivq3Fx1HO9cY2zbVlktL8cjoCQxJqEkeRrqEKHmpGHBGqS7c2ckYh6b6dl9bWHw7mbsZcuqJKVc1tgPlh4fbpfoENPZqR3zYHIqVmKnK9wY2+5Z8aDlIeFtYR9taF6mqR0QoTLlJ+NcprfVoNueX19AxRSdm+4OmGlm2axgGR4XmUBsLe9oXowTWt/vMp5rCqIiXdiUDB6saJyTbBAeGFsd1+wS3mKfnOUfDqCu6xdn0KTIAZmeHpIUo58g61oen2uYoCrkKxvoqlHOJyveX+qZ34hcYljaH+MoWFtAWN1V1pMmjhlfHL6l8IXhYnDrDeDZmadsZK0h2CWuYyd11WEdoJra8FupY2kjJHadIhHZ1a1bUBest2jYKiogIdGizCcQXWXLmWsTYS5kJhIvVxly0tRmppGoC+FOHr/fmisw72OnscDlmOyybCEbKit0Ia1m1R5nYxz17GxzcZkFdKrkn7PSYeKhMGuugWBaXJ1c2N4RGzmk0Cli4D19JTLGHVIiGIwdFauez+eSnprzMBGp+qycsalIX+DZXPJbkdvgDFIcbf4qCywhFuDWYluFUGallsRaoq2boFrV2CYYrWUtjh0lIablEdetFJy0U6VOo9vTn5Vcnp5fWFMi2RtlG2LAZLeXayNXd5vq5rKnahpcbqWxppQam5RaGJRTHs2jEdVzIKJD2B+pIekirK6eyx3UYxdyqK4mLOeXMddlVipeF9Sgb2TcJTJWXt5mFl0aluDoZtAsEZ/qZCIOa9znJaLnKNHe0xjrnFdXFaPuI2ceGu6xniQlpSvnYS8T6SzrDlthnexFHi1NIanfkVlhE5eaVs9p/9CljQnei6BiFNuB6dmE9WOmgZ6ZW6OMm6bX6ONibC8bFfFm4d5sG4PUoeEmG2HvX+R3UrHjoKNYmPKYit7JEN2m7DFoAV9O2mMSXUJRoXEStmOz68oNa01aB51py1qroRJf2qhgeuEW4yFVh27eLd9s6l7k4NhdK7ENWCocf9WFUaf2VqRNSxjsoois0NcdXNMXYWES6HG8D04U3SpUVxYamhtfW6BNmotR59YNP+KoXPGkaWYa7aWkbhaall4jY55hmCHZoe4tMZyXl5us5ZYm0h7WGuCeHeQpGGHa71SdI56k4WCd155q097coKod0+NkI18aXX/k5V1bXl9fsdujEFYg7tyhWmSZKpmSXWMjItTY7eFi5xHY2smc5eHtY+TqW+FbGyfZpiLsmC7cchmqaGvgaeLb1U/TMZidq8zjrHJXqCSY3t8WoepeK2iObhkusVMnKBJCY+jf62tn3ZZinShbf91cUiEtE2CfslkoZ8qoIKMZT7kOI5gUUuMfVVrlMY0o2NSWlh0nKWgVoOJiEY2g4VzomWUDZBvjtBgy2dhyjqIiJGFidRvOIqCmM2jwbG9Orx7cWCIgpF3eo97VZXSAXxUpHZRKJy4fWSpe4aWglGawHeLaG6enZqrWVh2v19xiqZYi39/Vz6PdYVoZZeznDt/dbvNYG+eXI5Tn49/f1xwlpxnbmuBrUKPa3m5QHMfgXaGHpJmjIpNxHuDcH+4jcibcnJ+dEdIbq5JqoiLfLeXdcqqQ26efXeaU4aunNNuvUWlcngpd6lys9F1wK2v/7eIWqyCpqPVinaTZouqmoHFZxeSLYBgYXKGXbKCM1ulW2epkjKKfEgzomzQhFlwUIWAqjeJnZZuo616cKZkm8N6cF4ut02DRI5je1+MHbrjta1YYZ7PyH9slZHIlMuqmGR+dqdyT4Cfi3APupyKjqeET6ZNDUOvx1V3d5yjsqHohJwwKWiePMF0nrBNm6x35Uk0KWd7lwGBaGxNXrlxnbfCebKUl2qSNVSnbay+wHiwdpODzmZ2rW5ibKGYTlWye4OBP2KbHJ6lh5GOXa5TJZWUUcpreSOoRZOP+OdEhJEdqNFUuW2y1FBUvDC5vqDTR5J0jDyzMIiRW5S/xHrGo5OGgDSKjVEKu5JMcU+dIozArIyAiYF1Ox4QNHtN/5qRlEjVmIWGfqVsDKeCI3q63Z7uiF4cVyLJe5eenMG3QK1wad+3rtsSX4LYtmuJcpp9fdBWqE1W5tRQdaN9xXLJvtn0tbdfccJIJHqIq5rQsIpf2JtzdR2B4IXuG313iJORpY+kZ2CUg3OevcGeT34hpCeifAN2SqUvGqNie4Bx13isW5e6yTpCiWh6iaytq7WW6PZKbyY7WpBUMmgVMB6nYDxqXv9jRGCTfbnx0Ft4ZHFkfZvWjX5ktkhkk6S9V8DPoZWrh2ryVKp3e4JmnKhrj42RjnoyXk+1utSYLqxesatRf4Keg1mRd7GjwJeLrYNGWk+FhGRLlkBrXWVckFmCl71zfMDMxJKwcYCgWlejm+iwoqCtoFdRnHw6OYKajDvpiHu7K1a2eYKGcmivoZmBeMuxbqGRiZHdMVGelK0BkKKtu8NDnkR1sJaoZpF9o7Z3Y36JjUWYfnyJsDpRZ7GqcaB+Iz97m3F9nDoq/5xmgHBbRWtXKD1qYJ+darORkLmLk0WhhvaDGjQ+RnvSKJqnzLe0mGpSSXKqiWZcfKxuiWsxhJ6edOBuV42exppGc1iejcF+f2OGaYiNkL3gxGVsk169io2VoXlyd4hWxW2zuZSXkGJtUmWUVZB+t1V6kaybt1u8W6FBjXGoYaOlZXXBbo6QkE5nbW8oZntVWn2ATXvTX3aJj2qIcnRAnKiCsJebhDSGalZvcJ+oaHKASIVVlKZ2w5lpWX2Kxbd0wVxneaKT/3BQh3lainlXj2isd5PS59WOXWPLzE5/hmGcspm0d1rObspYblqCfGKlmXQxpZ/KUYNrAYWQaJyyUF0zdoK9g/+Rf2dpmi90TE+0qbijgK+Vhp+MR55FdHSfmnrfk2hKvWhv0nFNuW3QTWC9YGx0j2ydhkZopWjImJGMuKE0TK25am1+WZx0Zk53eclRd3iIg1QO1sqGt5oIbV6MzXqG6FtdKoS1dQFc8XlAqJmUq4Bfy5rHnnZNSVvPdXowTneZVMMpeorFrUSWgXDbWY7Xsl2Fg0hJfG+sZoZRDi8x+mBWpUyqrWUyNjhSvEO1abgGl8mNioJKVsJ7NXukcaBVlXixU7KmVaF1hJuOXoOonWyKciZOdkE8nWRxS2VxtpGCgHRtPLeEeE6HVKiRelGMtZT/n2FhRH6IX2I7emdemGiPjHaiisKkRLTVoa6RZF6kZZWKa2iXhDhhfI1AXUh/louNU55sWoCTn4jXj4seomNyxGmoi29agHJ8RIKQm5x8gMBdraONsIdaYZrCFb1/mLamaXyEd4p+kZC647d6ll9s3rpvYRNujq6qPDeRktZipW5Nr7WCWMqOKLIoTKmMPKrPQViisKQ6WEd0vMCzisiHk3dEqVtaStZQc6Q4f3KyuIh9MGkBgqsyKFyBvHDqiFlof2XGkY23ZG7UmsGdu46CUaEgiSuAHHG7jqx5u5hl6YOQyp3RfENoic9zjVtjtn2vfFC7lqR8sYmNQUTiYZuK3ViLpMKdUdlKf6ibQKyL0cV5frt8Y72Hd4NnkKp4hVBuhX+UdoQ5s4yv/7m1h7HEjLJvgIV5SUZfoEriL7l5foqPUIRlmqW/gKfEqbCFXXNuoHdMaUdfsqFqbkjMksN5hRaabKaQjEVex2ykVLVIm3OHNJpye6lrWNrIeJiOt6CIL56RqCmWtA6visEzfsiUS01wMMiZsL6glXWZMm6LpsmbcZ9sRxihr9Edf5uIU/BQbqmpRiw/J0ioi7Ku0IBraGuTtEOxnIT0n4BBijCmr1pqEGmohHKNyq0/AbdlpIpxcJ7/epFxjkidsLGihkyDc3BKIJO7WDhifVqnmHlgTPVlU597SGmyvoKOJG2XsZSjgKLXjoCoUZ19nOHSVXxyNmyEaL6Tga1tdcFVQIZspNI4fnOBQYRyaoF/qcSUWHu7k2GDTlSJvm+dVriItnWKjnEzYYSjj2qqhmdhqn+2TYmD62iLZpMZmDueiZzBZaJjXGt8caNPjz9jpmp7asNpdWQEcqqEwJ+ti02rnL6bkV+USYvVmXrefXhWjbeLbTaSlbyOQIxWZXmhYZ2ShnCOs45HXZpUaUyWslGfjf9PaGnWaI6AioW7RZiZi4WVjIV3t0R/sE4r1XJ1skE6fXi6WzWDKHM+mQGctKPg5dpAk1qQH6+DzTyrUY6NpoLAXcd7XYlxPyl/ujnVi4lcSD2iZy1kH7mFZU+6maKxq1xgYrh2Z5NJQ3yggHG3cJS7NnmELDSVlZcsPpTYIyp86ms9x8tqhkh/SnuIcI5wxiXKvG9mf4ampS/lhGLKaGDDsqYf/uaAkCSKZVXEdqt9nktKeaKpXV5QbanfS4x4qpyYgY5LCoBOP4h4Y18kU4+7bbozI0kyihBxlrY3vYRgdFxrL6Eb6MBBPdBGPXg1SnlvNkaarUAZfrMNfG4XFpJjXm53PISFQGzjrWcn24ikcryPaHgWOF7vYNf/L5RmdLysU4VLRJCbfGcNgHaUY1yumHmhooC1VY5Yd55ceGd/xUmZgX9Uyo4geYp4aX+RcYh+qaJjhIpsXHNcgXdAw1ZlvUiPqmihjGHQegGigWivwK+hmE5qV29gK2VsbUuOzlFLWKu4ir9Ih7CLpjtdX7mEgry6d3dyW59qu35dXqNYfmpMIshj5pmVdorO5GCucmWjtMdtiquIjqeOlaNnz2hImoiDvj+OXFmO/22W6JAvko6QP4JwhE5ZMVFfsFuL71u1t4qLUbJav5V3V2WntuImJDs2j2VQQduJ3EN9iMOYUIuLY9NjTCFLVIn/bsI+tKBwelfivJTFtsHGSIipc1OAp4t3bFSTj4aFm5OZhY/JcXGDW3dxWZhHVnOaWY1g3YB6r6ilbkyUuInGQFB2TM15q2ORcjtgjFCMhmJ8Y32sTHyXPHh8QVuTh3uKjlpllkDL/4yTr4tPpYx3SZKXZ8iUT4GCooBvhZl2lbCeanPhnLCEk65zWVKkf25Rl6V4gJbDjlY2nHOQfI18WFB+OIyFUbDGgG1joz+keZNS1R+7d8B6h1aOyKeWVVBXzX+17ySPe3jPVZVbe7FvXnF5jqqLkL+9fIooeaJwfTtILEayaICGuNiPS5NIonYnoqdWiGt1qDNNsqqDgEOPOSxwoDaFvJ+OAU5gS6ydgGDEnYhncnozyKuOO5OuaHBjkkUd/4w5c1Bcko6FhZBiv2yNZoN3io2VY5Z2RLeOPbBxgmyXhby+VJx6fodrhoxHbiWKjpuUQq6Rrm6wnpqTOX23eZZQeV5bsk+p6EtHrSZZrFbi6nprXnRygId/kFtisU1/c59+Y2g5dY9HUTyQX9zGkehbmxoriHXMU6VyfOOBuf9zsauBW12kT6tUq4VneSXZnJB4S4emiGBaWaDj95WwislbY1Z0lZyclODPjpiUNV9f2CyDp1pecY0/XU29SZV2IpZtQcanyKKyzVtzuMK8oTydpGVbSr9Fahu4m4lE0mhnYEKSQJyBiLlyoJGQQaR4WniPfXBucUFsaU+AdqtKjladSWGJULdss0yphHRh0RMwln27aC96YIQBjlJsYpZMyp5yRoNhSy+VQWWagXyMf3xPzE6tOdeSpICaqIOde3yejI+0nqRaepehPYihXIdf54nGilOLq3OSg2tZmL6GLXEln5hezXpkcqpBgmmqVoCeqDkjfTllOGhyWXRXyAFViJPhWDF+j6Kg4qdduN5IcHGPaHCVG2V4eqxTtEmffXGZSKtEJazHN56YaL8yo5eWZIl+eEqDqoYuXHCcPaGic6k8rX15WIowbmJGa1KvU1x3mG6HYn5eZr29rMLKORldc2yhd37FvXt5baxwnoJLeL1niruyjGqidpWzeWWBh22MzKjFhoxsRo2ZP5icYcKtWpaVqHGyrJxsr5XJYodHkndYiZhzo2yRin1ySHZnd35YT6SQboVuplyscJCJlFaovLKMi519qlmBoqhtlndMav9ylINnbZ2tqmWsbHSrdXpGil6SoHuGcqSSbW6xeJB3d09oarVYYL69j8Vxp7VGwo05nKfSfKWGdGk9iCH4qUpfapyWTHqbcG3tRWRye3SUAbCCsLW1VMF2kamUiG+CV6JmroV9UVZXcr9/hbzD2dpIhpZwlG6cniuvp3x/jlDsV4GWmcBIcOPlZEQ1h2PQG6JRbYF4E4KajKeXpXxlNJVwZajHppLgcVdVSUmGtVl6msFClYBpL3d1j7NkW0eciV1RWZiWMFuBbjOacWqFhJWXrF3eebm2jHZnWUSGSSycgXl4y0uAn1nSdmupd5dNa0ohvrC7/4OFvriZT46tZZZ4dzFolp9raLtmiJiQWZV5dZKvZpCPhDY/l0+RhXKLeFyQvYmnLK25al+ZmHhojQGFdUBplpJcSKuNQ5C8dsY82qxlmZdZcH67e2Dbs04dlbSlhHpPvHWme82lbqdzksGauWRaZnJxiXGnlahRULdTR8SebXyvz9Edg0dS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]==],
    b = [==[pyj9sagyp/oQ1ghjmorht76PdAm2owgul7zusnnWl1uvvfkliKmsik00sxnKtynmn3vdqzf26ClXmxz/hwmlkQk1kkxmj108n2vRsJk4ivh/q1o467ttqA2ueZd8k75jcXgAtpwNnZkQtyeZrSeO//jOo+r1fEkErTh5mVfQzohfkhqEvojTuerxl3ottUkzhrlBml5sisuehaofibemllpgq3lBaom9tGwfkC0enJpN1uztqbrpm25Qm/kMrC/JfLcec0cbfsioemk7cyh2dIdkbsddeocsapdTdTbpiacncDe6bveUhDZ3hFfXaob9gwctdpkiZHdsgzWVgIYKcVefmgbwdRbTacdxeBfVjUcKd4fMZGbHb0XnjTiJagaQcAgqb/cDdfaMWhgKebbZW+hHb5cNdOeZcQdadceIbJaKikeVbfYDc0f8dEi7e0hcf1fabxgehQdYh/eZbefTgQe+fTbeeqgbb5bYdZdMbfeidUcoc/aXeAbthkcseegiencEdGfHeugNese6cWf2hmhYiHiffofmfIdYk/c2cmcjhdf1gXeFd/eJbPhtdji2dEefeCftgOg1faf3frjPcIdvfid/iEe1fDcnjidVfujXj+hqfMgXite5filvfcczg+gpfVhJdigKa5gjiTjvkYikhAfgglgUk6b0iIexdQdNhCigkthThijmiLd7ijfGgxdlf+qZicgCgHaKgziwbfbjcefHgwgNf1h5g1gjcnjgdej0cUdzkycte0hCcIizdEvdUsu2PQtqazant+G4chaX3LStMsfRUVRLgOYpemVvbsZ2u/VzPLXbW9UqP7APXQF8eZqIyOpOWYmmfYw/ZllwT7bmgPQAfBpBOAipeHYohBngbqid0zABdb]==] },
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
