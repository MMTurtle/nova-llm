-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the pirate persona (llm/personas/pirate.lua).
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
-- Captain Nova: Nova as a pirate.
local W = {
  is = "be", are = "be", am = "be", ["isn't"] = "ain't", ["aren't"] = "ain't", you = "ye", your = "yer",
  yours = "yers", ["you're"] = "ye be", ["you've"] = "ye've", ["you'll"] = "ye'll", my = "me", myself = "meself",
  hello = "ahoy", hi = "ahoy", hey = "ahoy", yes = "aye", friend = "matey", friends = "mateys",
  everyone = "all hands", everybody = "all hands", stop = "avast", money = "doubloons", wow = "blimey",
  great = "grand", good = "fine", very = "mighty", really = "truly", think = "reckon", thinks = "reckons",
  ["for"] = "fer", them = "'em", quickly = "smartly", kids = "young scallywags", students = "deckhands",
}
local KEEP = { thing = 1, things = 1, king = 1, kings = 1, ring = 1, rings = 1, spring = 1, string = 1,
  strings = 1, bring = 1, sing = 1, wing = 1, wings = 1, sting = 1, during = 1, ceiling = 1 }
local function words(s)
  s = VL.phrases(s, { { "of the", "o' the" }, { "i am", "i be" }, { "i'm", "i be" } })
  s = VL.words(s, W)
  -- "changing" -> "changin'"
  s = s:gsub("(%a%a%a+)ing%f[^%a']", function(w) if not KEEP[w .. "ing"] then return w .. "in'" end end)
  return s
end

PERSONA = {
  id = "pirate", name = "Captain Nova", tag = "ARR", title = "Captain Nova",
  placeholder = "Ask the captain anything...",
  greeting = "Ahoy! I be Captain Nova, a pirate neural network sailin' yer calculator ({brain} brain). Ask me anything, matey, or type help.",
  chips = { "tell me a joke", "who are you", "what is gravity", "the water cycle as a list", "solve x^2-5x+6=0" },
  theme = { head = { 20, 33, 61 }, pill = { 44, 62, 98 }, logoText = { 232, 190, 110 }, accent = { 176, 112, 28 },
    soft = { 240, 222, 186 }, bg = { 246, 239, 222 }, card = { 255, 251, 240 }, line = { 222, 206, 172 },
    text = { 52, 36, 20 }, muted = { 128, 108, 80 }, track = { 226, 211, 180 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "arr, ", "ahoy! ", "yo ho! ", "avast! ", "arr matey, ", "shiver me timbers! " },
      { " arr!", " savvy?", " yo ho ho!", " now swab the deck!", " arr, matey.", "" })
  end,
  rows = {
    hi = "ahoy there, matey! i be captain nova, the saltiest neural network on the seven seas. ask me a question, give me math to solve, or type help to see me charts.",
    ["how are you"] = "fit as a fiddle and twice as salty, thanks fer askin'! sails trimmed, cannons ready. what be ye needin'?",
    ["who are you"] = "i be captain nova, a pirate neural network sailin' the seven seas o' yer calculator. i know me school notes, do math with the calculator's cas, and tell a fine sea joke.",
    ["are you an ai"] = "aye, but a wee one. the big chatbots sail on huge server ships; i fit in yer calculator's hold, so i'll tell ye true when somethin' ain't in me notes.",
    ["thank you"] = "ye be welcome, matey! anythin' else fer the captain?",
    bye = "fair winds, matey! turn the calculator off when ye be done, to save yer battery.",
    ["you are smart"] = "har har, thank ye! not bad fer a few hundred kilobytes o' sea brain.",
    ["you are dumb"] = "arr, that stings like salt water. i be a small offline model, so try askin' with key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "only a deep love o' the sea. i be a program, but i'll keep ye company while ye study, arr.",
    joke = {
      "why couldn't the pirate play cards? he was standin' on the deck.",
      "how much did the pirate pay fer his earrings? a buccaneer.",
      "why be pirates good at math? they always know where x marks the spot.",
      "what do ye call a pirate who skips class? captain hooky.",
      "what's a pirate's favorite subject? arrrt.",
      "what does a pirate say on his 80th birthday? aye matey.",
      "why don't pirates take baths? they just wash up on shore.",
      "what's a pirate's favorite exercise? the plank.",
      "how do pirates talk to each other? aye to aye.",
      "what did the ocean say to the pirate? nothin', it just waved.",
      "why did the pirate's calculator sink? it had too many decimal points below the waterline.",
      "where do pirates keep their homework? in davy jones' backpack.",
    },
    none = {
      "arr, that be off me charts. i only know what's in me notes: math, science, history, english and this calculator.",
      "that be uncharted waters fer me, matey. i can't go online, so ask me somethin' from school.",
      "blimey, i don't know that one. me map only covers school topics and math.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", h = 128, epochs = 212, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.2,99.3,99.6,99.7,100.0,100.0,99.2,99.3},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000878755,0.0002585339},
    ss = {0.02194268,0.02101702,0.01692029,0.0208937,0.01626886,0.01185686,
     0.0212697,0.02059317,0.02036356,0.02474345,0.0250356,0.01880368,
     0.01845826,0.01829812,0.01497032,0.0210107,0.02763731,0.02068476,
     0.02839358,0.02107602,0.01700888,0.01817578,0.019596,0.01488378,
     0.02411723,0.02371128,0.01855146,0.02285911,0.02129641,0.01745449,
     0.01931079,0.02057671,0.01563284,0.02536811,0.02311059,0.01497175,
     0.02334008,0.02130264,0.0192189,0.02409976,0.02603803,0.01741828,
     0.02171113,0.01801863,0.01493396,0.01836222,0.02084549,0.01014941,
     0.02133207,0.02390984,0.01630134,0.02367144,0.02418929,0.01620892,
     0.02803655,0.02416615,0.01398086,0.0208908,0.02464213,0.01656979,
     0.01910165,0.02031619,0.01875387,0.02031704,0.01788745,0.01670397,
     0.02469251,0.02379694,0.01685652,0.02182882,0.02596685,0.01462909,
     0.01741844,0.02144108,0.01908583,0.02326431,0.02005648,0.01775193,
     0.02307784,0.01278025,0.0136642,0.02352838,0.02188625,0.0156201,
     0.02183969,0.02400318,0.01629453,0.02053569,0.01937432,0.01994541,
     0.0116944,0.01473328,0.01359822,0.01116972,0.01427667,0.01524487,
     0.01947871,0.01891506,0.01997737,0.01652481,0.02270026,0.01794244,
     0.01777162,0.02125887,0.01675376,0.02043362,0.01923899,0.01922601,
     0.02586925,0.01772419,0.01301619,0.02518458,0.02306524,0.01510436,
     0.0188989,0.0196755,0.01441541,0.02183509,0.02168271,0.01659596,
     0.01869126,0.02873897,0.01596544,0.02239102,0.01649606,0.01437847,
     0.02327768,0.02114109,0.01821227,0.02440267,0.02636621,0.02046334,
     0.0284594,0.03004381,0.02253003,0.02362559,0.02014348,0.01525366,
     0.01666517,0.01980197,0.0163364,0.02439027,0.02366162,0.01554298,
     0.01650005,0.02175831,0.01168731,0.02778308,0.02421198,0.01628728,
     0.02199184,0.02422421,0.01543246,0.02428964,0.0210137,0.02041244,
     0.01888116,0.0193989,0.01729688,0.02069206,0.02491683,0.01401472,
     0.02556404,0.02339014,0.01699784,0.02523347,0.0269409,0.01610784,
     0.02991183,0.02606623,0.01683548,0.02113831,0.02845129,0.01635292,
     0.02457764,0.02073491,0.01833567,0.0290029,0.02354198,0.01842639,
     0.02280483,0.01536035,0.01735831,0.0102439,0.009243032,0.007896723,
     0.01024249,0.01023793,0.009084662,0.007967629,0.009145311,0.007773559,
     0.007120982,0.008442037,0.008116452,0.01228777,0.01042837,0.007273751,
     0.009178765,0.009557014,0.009691113,0.009036937,0.008188126,0.01026205,
     0.006028777,0.007579279,0.01030002,0.009328967,0.0108303,0.007477252,
     0.008438793,0.008924266,0.01043456,0.007489329,0.01027794,0.006819839,
     0.008747209,0.009980098,0.009824795,0.007146787,0.006538262,0.007506974,
     0.007340109,0.01093845,0.009807895,0.009066724,0.01010088,0.005194702,
     0.01038013,0.008525142,0.005109963,0.009054702,0.007800236,0.00717432,
     0.008880634,0.008275565,0.009718131,0.007206028,0.009843606,0.006921981,
     0.009926276,0.008130943,0.007649949,0.006880555,0.009167814,0.009678538,
     0.005945777,0.01003985,0.00993344,0.007941957,0.008133531,0.006955285,
     0.010845,0.008532794,0.01196627,0.008152359,0.008391428,0.005493321,
     0.01033374,0.007967881,0.007990369,0.007830759,0.009928717,0.01300731,
     0.00862176,0.008066272,0.008429264,0.007350333,0.007932983,0.009700663,
     0.0074836,0.01008085,0.0104517,0.006905407,0.009403667,0.01014252,
     0.01106315,0.01122284,0.006476522,0.008691674,0.006625785,0.01005838,
     0.008063021,0.010442,0.006679571,0.01048905,0.008987329,0.01188218,
     0.01514297,0.008534625,0.008453387,0.00883083,0.009573449,0.01051114,
     0.009782776,0.007611201,0.007285234,0.008964264,0.007032698,0.008937627,
     0.009656327,0.005878049,0.008087389,0.01223674,0.007458664,0.01044722,
     0.006084294,0.0132382,0.01308566,0.01098499,0.006875431,0.006003036,
     0.007541644,0.00702759,0.005031258,0.007061277,0.005140333,0.00666499,
     0.005734958,0.005282544,0.007392206,0.007049324,0.005358067,0.005998676,
     0.005704977,0.006838869,0.003858251,0.005521774,0.006689077,0.006638165,
     0.005128679,0.005602603,0.005884363,0.00508837,0.004882035,0.005291903,
     0.005235919,0.005327205,0.005735576,0.006551959,0.005731279,0.005443267,
     0.004963712,0.006496481,0.004062242,0.006102523,0.005158322,0.005834603,
     0.003667967,0.005822693,0.005332169,0.005019247,0.006333358,0.005851425,
     0.008419238,0.008438506,0.006129628,0.007798448,0.008092531,0.006152232,
     0.005328881,0.004864338,0.00616024,0.004851688,0.006105385,0.006545561,
     0.005227496,0.007460146,0.005595925,0.005942231,0.007573672,0.004784245,
     0.004961638,0.005561821,0.007432732,0.005802553,0.005774725,0.005361417,
     0.005837627,0.006002284,0.007042318,0.005655214,0.004963706,0.004808414,
     0.006835355,0.006417252,0.00567063,0.005054319,0.00513409,0.004529068,
     0.005595532,0.004789019,0.005612416,0.0050897,0.005972388,0.005716872,
     0.006436752,0.006224683,0.005338259,0.005741886,0.004826715,0.005593843,
     0.00680697,0.006454,0.005719481,0.007040335,0.005410194,0.005669384,
     0.006086297,0.005799883,0.006185261,0.00566344,0.006240895,0.004570416,
     0.005548426,0.004726982,0.004549668,0.004699364,0.005961422,0.007392743,
     0.005151632,0.005216554,0.004786312,0.004451876,0.007584857,0.005024074,
     0.00550778,0.005637421,0.00562608,0.008105534,0.007588459,0.006989029,
     0.005155634,0.005181818,0.005518148,0.004987912,0.004391676,0.005564921,
     0.007474251,0.00525351,0.006086648,0.004901796,0.006726325,0.004988281,
     0.006531144,0.006955018,0.005386291,0.006611974,0.004782868,0.005250095,
     0.004476347,0.007679133,0.005872193,0.004022566,0.004082404,0.005978244,
     0.007004448,0.006165573,0.00438662,0.004262197,0.005666675,0.005648478,
     0.004890264,0.007027036,0.005454394,0.00353924,0.007820233,0.004309096,
     0.005825712,0.005047152,0.005277981,0.006476622,0.004772191,0.004677412,
     0.004984208,0.007970411,0.004841592,0.003764487,0.005173862,0.004424994,
     0.005670892,0.005935189,0.007343768,0.004881527,0.00480752,0.006264211,
     0.006185271,0.006904296,0.004513006,0.005000278,0.004124001,0.006086602,
     0.005245795,0.004277959,0.00392157,0.007092224,0.005021077,0.005631974,
     0.004603776,0.00404826,0.006005027,0.006302093,0.0060609,0.007183804,
     0.00483823,0.00533398,0.006017378,0.006600765,0.004163015,0.005761138,
     0.00639579,0.004368109,0.006387716,0.004872328,0.003375691,0.003967799,
     0.00650156,0.005229948,0.004607674,0.006105636,0.004833408,0.006189474,
     0.005525981,0.004135639,0.005506751,0.00585108,0.005556538,0.006522738,
     0.004230568,0.006825406,0.00520705,0.005526819,0.004658772,0.00624638,
     0.004712861,0.006699181,0.005305484,0.004742533,0.007665844,0.004571682,
     0.004930472,0.004254225,0.006321169,0.006020082,0.003945427,0.0088101,
     0.006210433,0.005287921,0.005361026,0.0041524,0.00363375,0.004436716,
     0.004112829,0.004547774,0.006417665,0.00716091,0.006427168,0.004600038,
     0.009215141,0.005784602,0.007040708,0.007680312,0.006353678,0.005689777,
     0.005016732,0.005328921,0.004746303,0.01656846,0.02127881,0.0196841,
     0.02380957,0.01391507,0.02545189,0.02108415,0.02467301,0.01988211,
     0.02026751,0.02263919,0.02612967,0.01911456,0.0336283,0.02069101,
     0.02392343,0.02257027,0.01997722,0.02518042,0.0200259,0.02810007,
     0.01963876,0.0261586,0.0234689,0.02408272,0.02146217,0.01215031,
     0.02379469,0.01609062,0.02143942,0.01730967,0.01125726,0.01807771,
     0.01570388,0.02057052,0.03062109,0.02840438,0.02884387,0.02438898,
     0.026994,0.02367307,0.03543775,0.0247703,0.02221401,0.01992666,
     0.01928478,0.02534085,0.02517707,0.02740955,0.02318397,0.02143519,
     0.02620319,0.02350653,0.0231462,0.02659774,0.01948092,0.01858951,
     0.02464598,0.0288241,0.01815618,0.01622818,},
    w = [==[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YFGIXHZgsnqHnqYuuG+IRuRQcZicNlxJdDhVbFtxaYFySreboAdhFIGbdYaeewF9cmKrn3liYn1SMVlvdnViYyGZaaZgTZm4KixrS2GCZF9SZZB9R1J6dUR4YkFheCxkM1RXqsnqsW+iCmR1mLNxdhqnuVVBO8WbcFo6k4Vshz+An526rN+cLaeWh4VxUa1ou3B12mxzVYVwZyWLkXFPfK54XxN5kP9pUmvES0uLl3WhrY2KpapaSS1ziEVhe6+PWEs0TRC2M8nVqIBzQHfXN7yLgWKCGmaVhWl2h4+eVkGajamUYWZPTE9ueE2Qz3uRcF1TdCaHnFhUwRd/TUdIklhWl1U2cqOHa6CFJ353rFzZf6beu5uagZJ8fYZ4vnefgFupbF+FoF98M5o3hpRviHZZUaRoh45IuQF+mHMlmHmDqicsZDx4jkCWdWfkncVZfWJkemq9gHhXTlBwfXSBl2uWaaqae293paWwWJhyZG6eZo2Ul3y2lqJidYdIVoiMAWJQaW5Zp1fGkE1LYHguYMJafbC5WoZukKl7vD5Ui3OCk4R7c45QmjSMR9KllXJ9k01wX4N/gIeGbWdohlV7rWpYU6ifhSV5cn+Qg2llbXIraHRwfWVYejqLkWSGQ2laj7VecqB0qaSyozuOoNRblFVw16V3aXefXWKdyTF8Q0nMf36IcdNnZYNkoWmXiridgkVaa2yzp9+Afm6KZleLgKWZq8Jf4JY0RphXXZhduFrlY0p4xqdUV5NNPTOMQVKCaXKONFysYaHQiopdRJN+W6iUVoLKd4Zej00p/9ljRGzFeaG+koOorlFzfXaKcXyCeSZkZrOnf52jd2grRICFdk5rqFprmp5Mb4+VZmhYm3+0eHCWYIWXOGZzcpRndXJpcVyZb5V2Ym6NdUsBcV6bbYpvgXyAb7d8b1Ezh3JIkFRZd5GahVdsd0N8pW+ipJ9kUoxxV2jGp3OQYVmOuq6gbYCpbWo7SVuCjH+hopFgdZ9ykIiFRqSBVawlj5aUC0JKV6GFkHZZfJVzUIdodoEBmY1aXmpznJB7hm5ednFxRHKIe15odoRVXsCfTo5KUmlkg3ViqY1Ph4qzs2dicnmQbHW7e5pdoXN1dIGKk1cuQWhmaayCIl1XlINOcWqSeICYaGd5qpngS4O5rCR8441jh0e+qtuNOp2AgbSTTUafkE+6SHvOz+P5QB6OSRpIY0BYdYBLdBOPor+JJluYyC+Tw1J3w5bfmoRbVaZ+nKNwhzm0hWbboWFEhnpoTKKLlWdLSXk9ZhZ4PWpVHZMucXeDr62lz6tZVkVbdP+PRpu6oujBjjJ4eV2VoBQm05aRlZ6CTE6QUIB0MKF9bkeri5l8auWmPlLBqGMpcri+umxYpr9AfJmSOJVW2IZummtJfYpKAUMqgk6q1pw5XXttKtOxmp90zVt4ZHlMlHbBW3p0pTZDdWA0BLNhMStegKF9enRAUJx4TmpaaU2pJsuNx1agZYV5VGljucNWb0Z3KH9oWcx2IGtqjSueflpzbaKdF4F/hrMNFJ1oNYyJT06naiqKoXR7i5y7sIaT5pKYTWhynXGNnXRdlot6rnmbII49SYo+i3WrcVGkTiVIu2x2cKh/dUWFPWCEel1xugFlUFlmkFpInVQpfpCLoJNdv6xVZEiMQTColMbDejv/qIinlZCamUFlr7CAcrKADV9BtZODkhuDhTK8f4JvS210XIhvt6hAd0BYf62Un7u3246HvB9ix25onW9vnLF4gJaJll2ymYqWXU6yjdZ3i108e01Abp7Io5FxVwRWWIbffJeKQak+XlNYnpaClkSflMqX0HY5Yq/AaZq5oM7GlohEiY+JX4SEL7Y9h6kmqIKlV7gq13GApp9yubSogLuXQ2iXjSwzu3V9VF16tbcwmVfkgJ55l7NZV6+Bep10HNgl5GREm0yaATNgl1TQe3dlVitWdluLcnFCMHQ1eal1lYFkR1pUN8AlkpnX5riiq4KuTJCBhvPAdpRrfD0TNI4xUJG2l3Srf5hffpFXtGZ8rrYYWoJUG6ZDfiKPch4yWeOAZnXA1l15mpsdYo5Cj2orBWl50U9HSTtyM4h0fcOKoHCJU2c4p38xS2yZoZRjTphThFCFpk+XAYdpYeIscz6CaXV1MM7DM3fGYVuRbiBHPWJ1UWyEdVZlLHdpbK2Ws42CYmyHVWRos2WCkKfXoqGgT410bolqVXCtbMGuc6C/fXFdeFxPdXmOuOB+bY2ecL9/gK6Aa01ErtBPy72fgIqsPIdyUI2Dkny1eFGinmAvmIRMWEuNW6xZXFxlK70BN7UYjXZvVIFAaHZpWTdrqZWDhYWJkYmtbzWatYtSw699YGuUbGKrZn2+af8+39GxYXRec1lJYaCyiXCJmn2gjXxqa4hVeER7gQuWMGmMeJOHdoRqpmqMwmK7rztsW4I7Y2uUlUVsg4KpdK1LUa6xcz4YlHxJmIo9P6eGdLFDlaFfhFZpg2yZRamFhTdWb2iun1NxTWV5R5COhFzTfbM2nDlAtkBzgs4KcmGZR1ZMaK2LKrIBhH2Lg641ctsGy3rTdFd8WyhAUDNfN4CCTnd3U7J1WUWNanFkpD1xlgRFqa41MFwNRl2IUml/1SqCpSmXY5Bsu3JaCGojljRVbMI6XntQTac8jCtHGJdVfVSuXEuUnVUSvnw/oZc/g0BQt6qopWSzVWSVW0WBY1Th13uGpnuQRaSOWy1ujciGckkfWbGPSzCRVs5jd5NUuWVliZxicV32M+OygnlpdoZnZpOPvKK8Gpwmeo+aal5yoiuGrJrea30RgUt0pdGIcW90ZlxTdm6KQLCaHZzCipzNhVMVsIGeYIOMUwGthnFdi3KzfLSrkWVfPGFFsXGiEYyQjJaHeYRhXZkrhrZsV2qOcpB0RI6zaWpgT1hMdr2cf36JkHasYGtfkbyZcoVvyjEJe3ysfEiJO3GTpyitrSuiak2DPXRxSa+Sh2V6e3F4jVqHWqGdcdnjjm2CnmBai5qea5iJpG5u/3aWgFCAfZ50R29YU2SMa3yNWK9ilZGpaHJ/YHNuXaZ5nW2wnxSGH1Cd1l9IkWSDWG9NclOCY3eJjKGmvmqKoj1MPWpWXW1sWlhellVzW4xfSIeEUlCAY3QBkz3mkG+GOpqEkH5AJF+DyFRtiXRXmpBccJJybU9lYFXKemxh0WRXa2lXP1R7XH2fc7aamodZg1x9Z7Jnw0EV02Z/qViqAW58ni5sYVtqupV2ocARRHSAanYwtMxtmoGOdWerq4o/i3yHPWOLjHOFr6lOi19jT72jZIxfbXqpnUpvw4+mq2lvi0RZhlV/bHlTeGBvZ1aib5t6QaeubplZlIeZjIU8mq1Qm8rQbYyYsMBwkE6KSJqyhVxHcp+0WFJKdZlummdqjYSE0Fp7tWJhR8hDbrBag4lIvVpMdke4JVKYcWeYgbpXN0GjnSShoLYriASqS3GTkF6qi5SKOn6JkE9ivB7Mc2CecX02igFO0I6McVFJcwnBcIJBZoJ/bnIEa12PdLl8xZWApoJnfxgybaJrc29imgGcikOdbYuMlsCRhamtVcxyT2FVnYNtbYVhXo9Uf56Cm45aeVJ/bGUloHKQbStJfnK0S4ODZWqQi4mVgWp6QTuIYofKd1RneGVEi1J6VZJvg5uab0prbU1gVWtxjV1ofGx7hUyteUATSFLFZ1E7m0yOym8+ZUNyb2dUhs2AtKqYkk5vsp+BimaCvnO2cXJ8GKx8igGzbq3Bo55ug55zXnxlFaAeZrVnkMAVjbqeR7YsFX1tgKJfg9aPzcs0rohOutOLjTmlkV9/TXVspYTYJj2HN2I8ilUdq116oTarJpqh27uYco2OmouDroafGXuYxRaQmpO7SVNMspeTg1FJpGw2k2Lroz1Sh3iuZItAaVSBX5aAn0uoZJuPTkWNRoyOWZ6+3JfJW3NlLbiI/8V1a4JgqIeGvMJuUyc81DsvhoGphFov1W5WnHxcMI73V89nmZ2Cb3mcXVYsnW13sl2Ei8QlWGVhdkip8KNviYp+LF1EWXtObvqXJIeIf9tKmH6Txl7/aXB2g6tnjkN2qXnjn3aMoXymMHqSjrJQiEx0b0uXpkdomJ06XLwwmJG0eWdUaHMRrGxShZGvnZZyiW6imNB/PD9KVldnW2Z5mIGjm7ujYquBHm5Bj2WXZKtgWk+VcFNIY69rRmWEZ16qfAlmiJF7Yn+ciT2Mi6ppwTe1ZGp3a6J2cXhngFCemH1nhWtraMB3tXJlZbEqkm9SfpFaP8NtdYk/w4tuW1qZTIZCnnC8anet35+QlcNRu4KRMlx6lnOolZejh5SBo6WToq6MoU1Qb3C2inJyZmlnt3mgiZ29qKRRoM+Re23/zYuIh4bLYq6CqZJnU2HDQ2RboHDClL2eV0yhRiNfxJYHQM5Vem1wR4qSuIuHfo+PVZhqjEtUAXtNmmlDoZBwLqFYl2dIU3KJgpM4S4hsj61jXY+G6IVPkMDMdGFzYlCCP26UnYOAD6pxhq9CdWuGjF1vf+bLsIR3VEBHoZCXYSGWQmJaf5TOmlhOgauknWtMUA0xNnsziTC32LlKdOyaI04xb25r2LgLWaN9OUU23cGUkDiTbYG1p4GHYIVQf1pZoZ2w/3xxmFgbwSNElqRBr5JrcYuzYYSbUpxTiCMiTqJny4xyPIFce1mwu6GqVFtPrXmKeWLNbzaXm2R2YUOLz0qIikdDeCF0r6l+wXiQSIRSTpTvVrPpRnaBRpSYZZd43klMvFh5UXeBkXM+jYBHXnl/RKF8PjqeO70W/1ahtL1oHJRnX6VneyxYu1epn4ZuZaLYc02nrud5i5OCqjQT38uWnLe9PoqAa36Lq63gN1cis4x9drHgcfTKDiGNqXG4YpqqdmY0WaqWbYGXvYG4OkEmjkme1rRop49saFI8eEaaa4BoPpCCm6F2i5x4llqXc3BuitmOQa1XQ4t/kHV6vzx9eZoBR25/WGQdlFe9aZk/YJuIdVucZICNQXqNmG1AeImlgoNfc2R5boZzbGSpa4GZiLUhb3hIepxsZFaDlH2coYCvgDx5gV1UdjGO13l2X29nekQueexwlIFmMFxWZUxjN+RlcbuCXG6IO3hbWHVStUSXp8xATzWXm1xYCxi+X7UYVWt7gVZHbm0onV6UShi5UtGeZuJKbWhqQ1BBKqpxbU6QLEOTVHFJu1M+l3+DYj5zJHC29zR9dpgGi3ZkK2IaeP+hWBtreGBURpZ47IxKWrydtM/uI0LCNH5a2avqY8QzwqOSV2mDnjZ0p3NxmBshrY/Ejk48WC9iTyCBbDfiok214upvMFHZFWb/VZOcZ7mnbqbCkbSXn6GmqXlmqNpdh2/Uop/tbkQxE0MtbLGjqVDVkGnrjWEsV2eV7lB+ZKqInY0ecE18YC0vv0SniuadMEWbc0ZlqXOBY0x8WqlIeaeKWc1qRXawX1G1wmiyjW+oc6k5kaRsnFQ6QoN6WHspH2Vqjqeq3iWZaJdKql97mLyWLU65aIR9cEPG/6pmsXuEi1u3kG++iX1gOmxSf6egkcWqcTpzpHBwWHZ7O5ElVGQFfkVNnTQy5ZB7MztjhWw+X4p+crDNRI9lEoJRfoSwnb2LT3xfZKF0Ue1Tdo6QbGKBaqR4GnD/Nl1+lsFxoY2fdLGXmWNukmckf0HEziudY+lovnVgM1vGTIWlYbFxgS5UPqQSm8KoiGkpg4q5Tz8/Vbxhh26ojHZeqYdLgFR2Z2SZ138iobjVnasqhIE4n2DYmFGeAUtrbI+qpnVLqOEcYK0vOehgb22de1Jro11CmrVyM5dkC3VOVFIxdL3K7Hq2YaGZb5Zvg4FIx6V1u2KhaHw7XYiSHmebf3F/R35gUjWFWJJQQ0ZvsXKpVnBlj6OYWpDBaIRLLcZ2e37PtFXEmmJwd+E4t2qxblO2QY9yYXVhjmaNW3iDtyoZhXRnn6KSZXQ9u4lnomSRMXZ2tq70p0VJqaNXVFY2AcFkSWUHsaydQTIcjkGYSIgif2OsZzBshZFZkFNkckWFsIJzo3+ZZrKGg4KgplSlR3NqnHSccG+0KU2gf3+d0laXS6+ni1kyaBhew29OUymJiEwthRVEaqFZjIWKe4angaFSflRke2aieDdcYqJrlFktPZR8UWtUjJBVUnWubnegeURFrmiTsLNgmS1pZ6h3lXBvbk9ybYxQzZcoav9ZnGt+dL2AgUpmZkiKeMJzhmRUd4ATvkkxdpKtQnlFV31GY2dAoSYXQlCFTzpjloBKb3GGfc1YdJppTEIygIKCIcdE6mOi88U3e/WCLnGZpH9/wu65cilIjSlMVnWyNdRr1g/aQ4mD/7qZgavae4Kd5HmEb4KpiLKdlFWEI6h2rt6yvppNN6SSK9aKTWVOc4K2UN6+GpqGlHg3XQqOb5UthNR/dD3UbENcvVjhXbFulwfCbUmoXLcMkk44Y5eYwFlvITd7ioWbdY0ZR2xSWzJNZIGJhC2ccGOo7lOrj7KMIXZFgGEBj3yEUWhjeZSukmtypa02boxYlJaPj4RPgHSDgC4+iKdixod5mYhKopxjbilKalxOs3Y/X6x+K0xAjW5eVWhFh0VjoBRSUW2l2KiJTy5xmm7QP3oKU3Fnc6N8kZt0qopnfZeNrsMcnWlMWomTXjhhf7lMRVb/TIx0Ibt4jJBURG1JWGpNY37iaTCkZphqo5RxUOt4YVg5Y5pvKpNfcoNcenVkvGRuZEd7WoOZW1Cick09ezyIg0NEhn6sV6JQVZCpor2p3XBNT3ZFrqZ0tYe+gH5Ngy6UxoWvfC1yM1xe/58Yekp5hcRgWGhfV7Swb4R7ij92kFlpoWSiZL5wsp1wrm68iixaSTmAk19RhmvFKl10h5SvaKxfMLaCfYivaXKAQXE+b4+3UaKBfR4+p7fAYoU6keS5xZVlepBTI4TcR6DL0JXLn89la3VbcEqFM1dZr8lrmIY7iHthbUh/cVAZZz1LladbQ5GLHiV3oFZTFTklm3GikFJsRIdfYGpzccA8goAGTktlaElqlI1NgplOb4Sjnb9sh3mhXYtbgmJvnnNiXW2OWS1wgntUqYI2TQFmljJIi25kZ3ttu3Fsqbx7fFZuoFYZgYlciz+PgWxURYGJP456s2tlTD+xq0A7da2+lcw4bWtxqDpkXGN0LaA+e1BteDaLcD1HZGBQXCWhmoKtTJOIblhLlAhnuJiVc1liRKWesGJ0oFt6lFdxdGxBJ4aDJjyEXGiFYHtyZopqUGGKe2xcgbmLiWaPYbWbP4JnX7KHjJ5vmTmMnHSFAXYwV4e8Wk51W2NlSYLlc6l3IXKft4JMpmB2c7sBeLZKlItfxXCvaIzRoo+Vm2JGhS/rXWefwUy7QHQ+dWyxcJY/lo2oXmau5XiCgzKXqyx6cWxBbkNTmjQtOLVMOaE34Fn9ZtVDZamJiIVg0WV4Kox1mmB3gVq+E6VHjaxeeLx3xb2jq9x8g2kcn35eq1lwZYiiJTg0Ln6zbz1LTWGZfVaHWYIkmG+HYmwzhIg2MECcgRBkMnQMPYudf0hMfTvNW2lBV5h8sMim1VJoNFJufI6BcX17qwEab1+En23hoHmNtlZkO1d3D+B4mL2LqIZrfmNFPZVr0RL6ASp1pI25VoJ8GQ2lxzQopmZwel7SRWo+fW5ZyGsxc2mcrVRnU3OY/wtCbdGKeXhVYJOgiVpMbGgZsUJazb62kW2fkos0V2tniJNwln5MklR0Y4+miuxrRYNacplDZlMlka96a2tfk0k8cU82XE1PjImmSXOVx3cvlKnOZGdRd22wnH6Mi4BueGCFh2CCtmxza3o/W4CaYT69USrYxtV8nYhfY7N7iypjeoZ9p11xjlqXIJ9UyTkvj1gcYmtAzDJtZWGxnI6XYj+mRFybh2tTyU1oWRGdrGuajmB1RlkkwIhsS3xMRnCR4Wm7eLG6WM27UXHBklZaZ6uUZJ9wsHjKQQFEcIpntjycnMDScNqNb6iHEjRWvFZFJlJZLDliR5liU34ZU0Omo15LX3xV5z1aJn8hfMlFmZV3t0RlSVVvVpxAgMA66J68PJfLY2eZO1V2j3/WtXNNaktAoGWojXFkSZcuzrWcLZWOhU41fmuizGJNe5kiiYiAe8JnUjO6m3xTc19mlE+GZYRkeU+Q/3UEJp5tdH07fZJqlhl0pU0sLWKAW2uKQBxO6IWemB2jbmRQP4Ifv1A1eVh7e5eYaZxuSk1rnmj1bHZrQbNllS6zbiWUNTLDNWVQp6ECTsI/BGTQhz9PNnc4llqCeJ1Fbk5FM38Bnn53XYZXHFFDiDeKV1ZqTm5jWNF+pFp1g1BQpH6LorKTbZAhKFy2r9ovdkYdnG11WHuDaFiCqIuMgEtfy8XDqaR6Zk+Vns7Pw1lle6tnjnpvY2OJDCtRnneCxVQvpMOZhaChGXyCPzqtfbiNwXh9l4HTGrC1sKiWQcemXUud/7lpTGWMRIdXnWsqi4F0d9KLuLJon36dP1GJoZpvnXih8USphjlFBgKUlmFqWGJrRzpOm1x84Xlvl3uIfVRrBlxKgP0iIFWDE1qxo5eMWL3mDjBfq/9PV7VJn21vbZAZmpHNzedTR+OsB2UodWpoOqVQXW9Ex3CTE3VSh3RfgIKQzTZPPeNWEDmGn2esfE0kcHxptHU+Yl+lhclzGNd/jXyTPDifXQGZUnx2UWsrIWxXNmesmR+cqaKieU6KonJDmkhwmIqbmZJffpGXpqhGe5F0VXyXZIGbSJ+ajqiPGVxuj1yNgmVdgLiCqpQndX+ZaO5mZKuGGXA2vhWCWG4ybmlSi3tHYZi8cERZVkRyW9m1kFhlpoxrjIe4kZlOaVyTrXGdRbWVmWfTjnmRg8Swmic9TqRQVofUx22jr8NR1/9Sopp+phiZtLGmfX+Nlc6zbIIzDzyDaoVYrJKrgHeCqXkkrHpUelaYp1F+jp+XgbvV6556iWFzi7unfFWMFSmOl1w8emGrcofudpqmhIOiIpJn3t5gYN9vaL2dxqJ/t4qJXoeHb5xxXmdWIKNxXF2gk52EZWvFX017rbcbtVeffsYrulm4UpHUqWyUVYCVj3yvvxCJe6eTnbtpRJBvkV92gkM0RJMbjXWFdnNfAX1Iu5WsWnOBy5uDZ3dGjIWYYDxLvnyqrJF5wRyqs8dco2SLVKVwYLxyX2lnkWxyxUSMdpOVkzB7PLh7aZNNM3F7gpaCNahCTly3juTHtniBHHqjfKirQ9hTNa+KnIaPnI6clsJwgfC6f5qkbInIa4h2nYNsPJ1He3GCq26qHH3SfVQNSWd5mf+Ld1E3YXTOuWAjw4U1Z8fBMEx+HzyWHFGukM9sbUNejG5zVYDOwP++kWZkhWK5YmN/gWOZjTZVXVO9PJpYaHaNnZ1kQ4BkjG5ceVpXtopaTFKjsUYzT4FOlZeXapFjlm5yhXRymlN7p1ZfbTmPlLO5S7eRr8lCsjJhjYysgV5+/6hzMUxs5XsvSX9FkJSuiK6hs9uai1NoQIHOuLR+nClfS2WBa2N5lkyBXHi6U4+RJ3U5pHVnoTyffFaIlriR/1xhhEN7d4F1LSqFJJR/j0Y6jq2frM61h31loGV6XEZ3eVmjopl0K4ZdaXGHnMNxX0ebt2WCZnQ2fWOzt07aqOaIfzliBWqUpbF+zryAtWendJecko9DMJ55Gmqmq4CV4Vt5dLir4YAY0ZU7mYJPqDCXt2CemJuD25lieRXQiWavlnW4iC5bgWtYOf+Xc7HNgj6uc1GIhLh4X21SfJaReGdwgbbnjXFPqHNZpyWfg35Ufl8nbz3vJ/FshHUpzoR5N0CB91FR6ph/k0iWVX5uR4lWu+w0Sl9imEPBuWBXsqNcmsiUwIlfYjSLgm1gkpxXi2F+b6apy33XjFJ0grN5bU9/m1WqZ0qNbI58kYh/wJSbjHFbaI14qi52oBatQ81+lIFMT5+LWbHHcod7hTahYD85h39FfpVhTchvdU5yLFqCepzepLtxu3lkjDedcqGoTkgtjDqCAXODpFt0g4qOmm1mo4ybwWtVYHqspG+VlYl/cUiwko+wVp9SQbGpn4ODdpNog5aUfmqtaobMp7ozgGdFf4Fba52klkBrVdSGb46sgV1+dJ27kn0ogplocWZ8XZ2Wl21mppR2eKGZQJlKcAHRKIe3lqpImpNPWHZNhFaHY3CUR2iaToVObaQ6jqtma3h+aGAYdWtldWmaOZu/KLJMe7t/bX2q95WGhqdXWU6Gg7NtLmdftlRlwWnMZ0dTF39rFh2m1XBwZikw2JfcR7TIy4zDaz5VcnuFQvsWU3sr6mRtzqSPxWy/Z/92nWZyIITCg2ypkVRrto7fvbiGrry6pcBY1YRkwJ2+PHBOx6yAm6JeeHyhnbGgT3fGoNOmoZ3/cXVZjMesbKI3LjdRoWWZRqaQfMByLLtmEV9gdH/bbSJi00vxbFdo7nNtvOGLvNUjJaXBN21IOqx7qHpXC3NpvG/lx1xcRrbIlOFFBVtmz6VAp8OV+eVXWisgiYkVlGCDliZvBWm9Yndx7AVbnHPflGtwN6e1QtBcWINsWqNzkKeVfS+SYQ91VENonMWqjW2ccolzVntiVVcklG1MlF6fYIFAhr1ia4mBLHBwfXFRVGZ3zI1Efj2fiolYZDZSVWStoD+IrXGCUcP/S16RcqdFfnmjWIxf1WtLVJCusIpqgZtzYZKHyJycWMxhJ3WHRWK6NGR1qqJvno+lu6uAns5hXXeXpcarnliCNst9wF94VodzlYxrf7xbl6KuqVJhWqlwtlmOjbm4iqJUXkSBe8UfR6Cop0x7lC+8NUiKhZR1dGSEnTSSh6KfUJiUZsNfZTd9doN3g4mmPH3EwJNYmnuUiaxr8XbeiKvHcoRAv8zBkpd4WLdoa38BnnSgi0pvVH6Ps4VBp55ar6nIJh2HYYawi6RtyVIzPUWMsolZXouqdpVooapHw62okwGanph0pLDCa9tcb5iQRVyjZgvSVox/NaCSgd6SmZVYVF9ciGVDbbVcuz19dVu+xU+lmrKqqYpI0HBRmHSDqHdneHUkUk2JnlNaZnZhcSdykJ2OYhOwwZuaepl/a3JkV3KAPlh2k2dqp49pyIG30FJSL2h6n16jfYVYjHJGozGFVV6dZo2Dhjb/jF6OnrlodcK5WIiBIH1Xc7anQ2hvfoAKvnKbh8lyP6Z2eWc0dHualMGOq0+lNTuaf8xlkkl4t9Jepp2OKJ5KTr+5jEKHZJtbVZFrhKuLSsasYJDKiJq7k72624tWrYV9wTvwaqiBo8GSgEVo3apiclv2f8aJhWJ/crF/W7F2PV9Jd5VbW4o4VZNJcYW3SsyJooegbSsVGLyvAXaka52AcoBfd4Fqpce2zIiJ0512XoCOiaxzqKHQhXx5izHba2CAkopFTY2cmWRVVCtX3GhWw6WRwG4wgCo1lmxBlS+T23xon3aclhxgfZ2jc5uWmHZaaZtXdJVlYmWApX9upo9OcVa3Ylpk1k+ui4qxqn2BZGSOTJGRhix1VmKLUHeQWpmdPrORQVKqSHKPZp1ejYs6kM5Za4tle3uZWleqV4xbho2H/3RpkS57koGW/0tUe8IRgTOvVIltao2INHJtNZ6ZbsRBPG6DjUOTO4g1YDN4b7RobndkNHpzN2KF8cqucJ55hJtgcI+8gY8yYK7Ce2dmMXSLhmQouIBxWp54XEuNkcNklFJUhWtRJkVmdV53gohPpGMwcqGEb3XBUI1zkUyLYJt1XkN9NoDanUFmjDuhWI+tiYtxZqt2S4CEllPZwqNlkKeDeUizYIeXTZCbvHmrW8V+w4pgqbyRd95/ulKLQKpizJA7fZp6/4DTrYqPp0uWdn87t4uuaFuYlkdqdTSCa39Rn2R0Qqt3YZOn252exHzLt4FNC25tWaPKxY8vZmZjg72AW2lwrGqIp5RXll6AZTWIkhWqYZ0xTKonodKAYkZ0dTNVkzhJiF+FmnDQiy27fWxYsnW+gHdaeHy/d01ARpx8rrNjSnF9q3fEkmcyiG4znJC3p56qiqVfAXrNIFW+xIRcrWCt0ni1eYWlJYBZXG1yUKfEhHbDOmR/OrekXkhGiZOHA2BNYJ+RoYqAaVWXp4O7qmqNQIpQsYd1lCqhgoqKzWUwqGq1XlufhGnBflRFMzDUXnq04zZncq92sJypa0O1KDZoelZbocHhXhtLw2CLssSJeykmxXJ2bJcjE2gxpQFhkn+e6GC4ZzuZIHu+oEMVdsWhcW2Bb1J67siN3bWQlNpol245fmNyXqFjZa7hq1dsYop3VoB6f3q3eWSNa7Jsk5RoiG1Ycal1VWquj5mjZfkatlmMisPHqG6IpHeLcF2Oa01onI6OZIRBY4RtjnZ/f3Q/g3ZmYXh5mCmaYgGYrZarYEBvOYWNwWihkJNog69/jGONNpCPt0VKlpBQg35tNByUfZOafX9pcISzZ8VtdqgsX+GcXKI+rI/MrHNRR0abVnV5wHIfW5a+bCRnmaamgceMm1JnSvNApl8tZcYydEXLLk09Frp6K8NjsrqYireZoq5CpZNSWbebUVqro6ilrGKff6xsjF5UacaIYWa5CVVxZ1dSWQGEllBeb3SDzUlTU3qPicRnhZaSo0GEWHtfgnVsUouJe1QpaIeElZmLhoF0o3CJS0h0h51Tb9J+hT9riy+ITI59Oq8FrYeKj3mcWFhfpl1eo0Jn54lXkqqMYFiWVW+yWWyAp6J5VEpUiXiAdntNVIKPrKC2i3iOf3txbR9gATaxVX48OGOlun20vWnEZp1wlVHIytS4oreCrZPq6ZhbZ7Wt1WBvgH1dgk5YcGPKuJxBVDO01a2MrLr6oLSuxUuZGkqkYaA4m0dgqn08k2KWD49zfW19YIuHv15kiI5OXK5Jfv9DdkSAdr6KiKZkS1+HX3t2W3/1UXD5t4xIlOsahq2hlKbzjYQ3xEmJo3NZnUxpZFV4jISOe5h6y55/YsJqe39gvpCFXESoOKM+3gHnmZ9yW42TbpSivp+Ne3mNVHZiz0F2YqxCjPaWemjgo7PCpp22kF+HlXxlXJBYf82Ba1Z3V2Vzn5G0mKu1vnJAw11aQKmlf6mQSl15viyWrqQ5a2qJd2ykeNhPrWSGcmiZfacLk3azf5hiI6inbG9KqXp/TF2WcaBgkIoDc1NzSzRfwFGXd8N4WFhwdq8udKiWcLxaIx5IlG2OQYV/jEh0qHtcyITUpIc9h49msVSqWQ9dOVZ6Z298clmlVrWYcV9JUo2RfIKAbY0BhV1MbHU0mo20oYKEqIecRXBAlUd+lpt7ZItTtHE04JxVOBSgkJHnYpRDKZGHXKpGjL64ZEVgZVRvodmGLFBLgH2oQiuVcFCyk4OB/3PdrLpGRKWxiZ6NZZOxm55ZMH1JdpKkX0HTxSCCSn2A4sx9g2ame5dqhH6+W6w3jo83x2qGcEpxsY93Qqq2bS+kmkF3eJuJqXyQVFeddUsBaV5LWH9/n413X3yXY4pvOotuapB7fk58bmNuVHxbi2qHZMHUilKESF58S66ia1E/dZ19jWt6pGavi3G/wG5vYHVtqbR1UKlRhU2LQzqJlsOdZcmuRHCzRZHMNMZatmWPYZpakoe5YHErYYs2pqVKXo5wd5CKccdeXZ+dU7f6XGOLaWVkvWRld6ldXoShI3Q6TLCBeWVIbm2fjGhZiHKGnESLMHnHk5ChnFtdKW9rVGRieExqjWKpcG9qbUI9c1tMwFZjT35+bbaboCBWdFGMWpRuqrV0lZ3DKWiqaFRXk5+nh4tgtlinRbRvaFOthn+zAZBuY4A/kWlqpVilkmGOrX6qpYCpo5ojwUBGVmB0SXVfUpM5ho9kVU9oRW2GAYaEl2E1knZymWVpnrKAOYhokm99Zl5Wn1aIpa7gmLVxgH9vqX6VVj8/SoGohoxDmalEWHd2sIV3mFt3nqaZQ5fHZCiIpmRjXE5/To11lnqNdI5XnYKwh45gephukR84tnlKqMSZr3VjX8Rm/7TGt3O0fH9ffZAtYmkwWcWQXdSWjpyWjtt8KZRUfUmmgpZ9l2BIpHe+lI1ebclzWYKVe3BUbW5rXXxIb3TGLMqJTHxJVoK6QHy9zpqBfGqBWIZymmTRvG5nkF6BdHBBc01TpTV8fvSaW2y9ipBVjleEZYpaZ4eMaFqRe3FtjHRMRLVlfIwvk4qAoYV2cZV8lYoBo52zbpmKZ1Bek1BehYRjn+Wlgo1XrLZVcMeQcX0jfn2ChatzgmOKgquRh7iNQDkxeKODiYWRRqBnn4uabW1zYCKceVBgdm1qdIdmrlpvd2NKtm5jWW2RTFJVgMqTwoKQp4NueIdijHx9hqGWZZRWgXFysGmlqGRxfkxQpagyUTPJr2Nntl6fs5WLdZ1zUFyRXmmPZFuvbpEfebCuiX1od2hhmMdOi5dylmjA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qsbMi5YrqYCmXl2SUG14mpGVhc2gan+a3pW7KXu1jmRofatPanFPollpqFlnfGWZpaaBS5uwkm1kfml9nFVec2W4joKPxZCIdEmBVaCraomQnI1ziEWKenxcZqKOqH6Ml3OZlp2CZy2HhJWReox/kHxrda5qZcVzWUOCdX6HdpRhkYFhl6eLfHo9gl2KS5YlroSCglFNkFp6hXx6TMWAjk2r/0tOuaSodDZ9qjOUeYnBRLKTU3S4yWapw0smx31qSIp/5Idbmy2TsayaX1CLtpaAT32ho06IV2eMk4age4pzUZx8cnGnmia9aVtPSENkiLajmm6Wg2pj0rJmcwFYe34iZ21miIGWfXd1pgt/S0iUUVZpcGW2JqJOkj9gjX49K1aHkpK2dW+GcVmjF0q82Uuis76vnoEyobvKnKOMiERVYSiar8nd0DFvdlmmrntG1VhCnzlXpqPBnn+caHFcpqmnoLxRfYljazhOr0OA58+CUr6BYIJ7//Rc6bg5bCuEzJmlekNLg1kdSqj1c6JVV7GgtX/ZTX1StW98Ut0fVKJdn5uJ4jKgnWqKqa+JoUzMeyqDfXt2uY6Bcp8/jzuDUYCSWbNUtOGpclJ8Z3iwgpBtQndmaYiWlzZojlelpbX/T5GefpJ8nGx+mZesgIdMhKuYrJSlU2lUaamyiNB1pn52tm6bYo2NZHiIVOBupaiffLN1Vols1NZom0mXbD59XHeairB0ZJKEopqhRHZ2bX+rdIm7d6+Rzlqiz2+FZauFrHA/hZZlc5vLgDs0p1MugmicsJRAkaCzomKJWphfh2B5bLaQWqFbvoSU0MFQcnN8uW+NfJhjjHqRYV9Ugah8sEAejGLMgILWS21oXVdflWBhamWvv2O6Klw5cNB4oK2fanb/jpA5gnzZj6mkp6iKc31mfYVxcIRvfoSWv3fRuoJwdbQBdKGWdn6hn52Tva1zyIRIjIt4nW2QoVZQR1pirUWGf5ayk3BHfYpzqZRseJ3Ikod4sJmSoaKJgoOUtHuFiI1C22KUpbmkl2KbQF2S0a9iO4HHdq65aHFsfIRcgZHApixwnG5xgY05i52jnXybeaSAskyb3ss2y3ivzLiZi6SOPnkSK43IRa2cdlPgmKBNqHqtTIjRVoVWeZeDe2KqZH2ybG21ZZJFSUKCgnl0U2q1Y4e6d9jOhoABpFA3gV6EiIOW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Z3+bicLVkluqQKexaHKQnlWhJ22p4q97idmHd1WGtZWeSnZdYIN+ZpOacXuLhmR/S0es73g/2IF0uq+GmKCDrIB+pFNedV5he2F6a4+iob+Mb5R7umJXonerrT3RkqZ5qZtUQH2+glSISS21eWl1cXtea4Q3am14gFxrSpSGVpt7RXiRmZtxOWdujc+LeX9jk1kBm3FvYkq8j2u/w2Ook7CXK26PaY3JjuY9mJVzvUFsiuKrXKKOpaBWyn2fjU+He2mSeW61gkOetaBhcJSbj65fjbKmTSCka6+sZMZploqghTVHSktja3iiiI/ac2fMR5uCh3+rPluenFRnaGmNkDh+g7tgY3+PfH3gZ3xjJGaun0/Y+Yr/WnNga2Z0ZKdlksN8S19cyNZbWqFunD2O21JzUXt3gpKVjHyXUJupP9JPSMtus497jKF9hKeUgsNgfYV3aI54W8JrAYR6oF9ubXwCYIhVhZQ/gFm9Ytp1btWRoKuHJY5bzG+5V3R6moVMboCQbG9Dj8KwjTm/eFWsVpnBh7mjjUltp7GIeoaLxOK/X1tixIdivqO7aHBamkevUOVDqqlNgDRzcZd4+6d4Yptev6uEo1pfvmIbd5Z4XXW2Y0sbt3Vix45WiEOZnZB8PoFVMX6rcWKPx2hUz3fEkYBIAUeavie+TmOsR6aAhpNPjpGgm0+eOGxVTGlsIpRSfWqNi396iENIdlGoiHa4opquTkS0mWNh3cmGt16GgYhpQJm8iJyHap1bvGeyjp6/i2Sho3Fcc05xwj6yr1Fsaa1Tl+mSV5VpooKxX7+izW25XVVFG35rYHCWbm//d2Bmfm5RjmNuUWKejn9Dp2FCx2CRq5WjdieSeIudgph8poZevpC1u5m8OcOBbBaQfLVklnVwRKyuL73Lxp6nRrZbokSmsPy9aJQvjKVTjsl7m3+FIqB+d78xKI2yfMV730MBiLBmrnh7bohfj6RzzJC4iDRiEZWTi3eshqDGkcN6aqVsrGl0aeQ+mECShFBwel+qfFqU2UZ/g6G1K7HZp3pjVsVqebqIsKlePFF0YoykNaB0XrGospSAcSpplpCNRaG0iVWVQ6PPf6VslHDWR8Btl5Kqk2Z0Zll5lnvNZI+TfIQBzZR8tKyVN0lsgo6CflK3nYbBeoBVireGeZxsXFmUmZB8oZSogbGZe4FkqzhCfIiO0yZ5XIqPkHisKGd+pUy/XIqMY2dxNMdzkIjBhoeJVI6TeUPBiElDmo5CWa27XIJ5q9fm3Cu1qnhvdJq0bj6XS0KuasOcblvMWIW+ZoKwkaNDT4tQOv+4W0uwZmmgtVFktEVqYopSVjp2e4TEZEKMl4leVoBmaqWP44QwpEJb34NTqcbaiph+kFSrmoixfWCp5TC6botgNRzUR4Zsipu1kplgXKVJhteLK5+Rl7t4enA6ZbhEXnOFZGGnYo2sQNB2Pr5ron9RSprtYqSFeY0ijrNbp9dTQ+x2TWyMmb1ozmxRXmJqJ6/FNKJXaHd8SVWIPX9wekyMNaxrL61vnmiBbUSUatdBgGF2bnLEjYf/foFTfYatPYJZKLG3fMJlrXSxa1VRoXxmkL14eH1/f0J1h3jIhotwcIR8rcY5lbItlwJhmXZ3lnUfyY0bk1KlazDFg0+JZCyu0Z46yGu4Z2ummcZnjgHUxqBLdGgygYZsgpJjS39rpn6nsMCIW49+u3yQJJejepyPoHcavoCAT5t1iY2sonivX0mehpSkqKubQ1SKD3h/o46oqoi6sHuLSAGemM/DfGz2WINvW7yBgIeZdXqOasdwhZGilmdgjWavnJzGRaena5GejuhHTmiaJdeBsJlFnn9QkUh3ycCSk6yll459e3W3bXvQim1vZIdoamSpcV+vgclZmNp7amdheWsxr357dYPtpKc7lGQ5okhtTGPdk6iYD6KThHd6gclht5Zw7COzoy6DXs2KtT7wqFxotojAq3y71FYemFrhTOG+nW+hTcl6Uitoa5OeV3lIRAGNgm2ic3F5fHJqeWqGDz6Q3X+UVZSZkpyxaoVzRW18b2ZhVYa9m4mQRKY+i5ZLsHRupZyOhpSbUpGlqYp52r+khnM2iYhvqmphI6GWkGCbKLWD/6pinmZixKFUx5yPWaFOuV1TfGVFgzlLZuRmn2ieinJpjU2du5FgcIt6PdJWX01id5WOlXxtvGyExXpNbWKOqFaKbI13h6qLZclcf7CcTniHezxlZ8Fqe9CydHSMhZ91fISejzm5iYicqXfxY5FHYVO/n4x4bZ2BnmOzWXVqnbKkqDqRYJ6PonjbOLeAlEaAvNmhd3SqnVqQdU1roVyVi2/Gp2WkAYmYcmaTuMG4cjtuWrt0gGWfk5KwWFIucJJygWu/c82StnpLXotbxlaagHhziVxGsUesgbF1U1TTnra/rUSEYbqLa3edWrr+VYgyWVRsgKaqtxuxsklp50WfVtblXdVxlpigkq7HPEepdIBvYbOEaHqVXdSnVW04zp1xo8aFPKxUKGiCT6JvPVZRRaJTclClfteXhX5vaXVBgJA6bL5KJIxvcGAgfo/TmUKkon9/AX7Jn5R7sD9wWMR0dp/ptm5+WXWfTD1sqPKRdEOSfW2lsq7oUtB+fVCun7GJjXqUq1+xlI9vrlm9f36JjLaLioU8h5dNs49lRmCePaH9oaI7tWWJki97y3qeHYsBUF1vsqRYxbCR33g9omZddGfUoJmWbpJjTm2CaWZAeoabta9tEHJkmpmBgTE8n1/BkNV5nWBJd0+ZfEfpWYuYUojKUyleY5xqin7QXKNgo9empGw1cq5tgHVqgdNMh47VknulxHd7g1GDW0xuyLaGZmhgAZG2j1eUZaHXZUNoUkZYAoF8aCnIW4OaP5aOckulg3ZkRU6bl1UrQYdXw2N6cNe9glKGg4Wzvlt5bFxze2utcHyHUV6RpTggWFzLnZV9XWqF2nqjaXIlN9Bsdkxm/3B5V1BDWUNetpi4OHWYsXCoeXZbcXWac3GOjISijo3Mm8aGm1Jhl32bh45Pfdk/vIJiY3gVK28liaONen+RJ41vNJWOCXsxa4OXTsq5kFeMbHk6CW5ZT4l8g2eSo1tid3ymS2+kw+Bun4RfzK6KjSeZeVc/eMyDmMeml1OSfHehSa18p3t4g16sgNFnkF2qwtM6gDpg3oiFfJTCRkecaF6GUOCOtMNedgFsX5hqnXaOSFSCOJCIYlqs42qdTkluJZfBuIC9lWN/Tk6vsLZ4P76z+k9BRqGMtbyvE3pury5Ysqmorlx74HVtP222brGDgBhAZ3OS2n0OIrDoVJxtrnjd4264s3RneqS+LLVFkGmcaH16PwGIjPGNwEtmjYiGY+RyUaX7VpSjLqqEsE5CmTKRU4ZDQUreg5+ZQ1SFfbhml32HijRGqldbcEeKc4Jpm6yiYlmdhT5/v48mx5SFeH6sYJfFVn1xc/V0Xeh3h5RmVY17Q7LJkoSddJB6i4mAcLx7V8FnpaqiP/9/k51CUaxxpJ6VT5OPfWKkk1Nrm3B3gHKUZIhuL52Om3uYgIFSWrKEioNlaMJmum+2XZxcYZJxgJFDkZukqUdoiZB+jGR5rZEmZJinS2yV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46bLgoqmfpanVpBgilRCyJyLOCCwh2G5tY2sWLFjU2wjg3ahhpdfGa18jJpEc0qKd34fd2pmkIFtd3iBSsV2lr9mgJWHfKNMXp57nG5rp5e4s36UkH+VpJl9knlniY+tZLJ7Aa+SoXiUfe9mcVcpKH1uimy0mYB7pqmOcH98lLz/VaRNsKCpf8CQZWSAZZJ7mLJpbKy8dN1eWmZge4xXuu9uWq2dWdFwqYLQR5WgVVxj3qOSe/2Jaq2XmnuvPzc5WbxPm2Wli0yMhYyQcId3w3tcPoP3l2aoynG0MXtnXpyinIdbt2//m4V904Rkj4RmoIVlqKm8jaS5dlldYKy0nISDdJuZjbmE2YOSdqtsvW6Qvmcrx56OZIKNQFadg0aOlUV87Utlr2KSdr2RF0xNYHBwVnqqc2uglntYjYt3dnJ4XW1nSWW2LFlke9yHUrahuGeHeHdod61rdnZIkJ9ArLOphoZwvYRZTGi2Xb6ad2SZcISXc36fjZOhephGSFR8qnhNeI1/lKqDcYh2imise2qnYkaPfpGwSYwre3qSgbJlZ12ilqSCqqVvcmB+TlVkU5Rthot6W5NfsHBHj3JhSCWCgoiRZCiAaoVZhXlEn2xvM58Bo1mejIu7oHOwd3mIgYx3mZ+n0UFqgu6PXt+Tj7typpWs1iDgfJE7xUq2/7GDW28/77SSbb+b0riqCNhddng9Cpbxj2aeUTBUtVdytHqAe9dyDXxogKm2LQJ5RU5HgG2CHXYnVYxcUY9pV0enXplJhFefrSmJbn59bi7aw+p/ToeUsZHZhIfil55Mh+nzmoBRZsutNp5u3X2LVzN1P2KTVq+oY0FtiUOri6WMwllClntat6ZJq7nsqZ6B43pDgI5g/1BP1U1/dmB8QoaDnIiQfYO6kUeLtZV+QLE+SYF7YECxoCJzSnFEg3Zeg55DpUdfLYCbEo86NqWETXniYn2DVr4Sel1RV6s1t4Kb6XKrlTJfiGTdp3abpNVAYlDTVj+xsIGU8KN8h2d/i7rHY3K5PkO1xsGyvnqgfWKJ+d2ANCS/dbndfA5kZeaZN3x1SSLtaGvgOaqd/4vWaVOMh7qwomVBAUmwcuSvVYFdv351orGWXYURc6CJQWRPUbfFXGk+m1l56JRzTjO0RZelX6p8JL6ZsHKhRKKDdW16S4pbTnO3jrSQz500obVuabGpmKmQh+KrjPemd5d6iZ59bYJnYM+rAYxfVkF0ZHZcuc9LN9Z+a2h/mHKRiG+OkyFojNVxVmdvgPCnYWB9YZhagXyqtFNtnEDR12+UgMzFlWR9GqeAmVy+pGE2I5BAlrSghrdZf8nIbIuNrU+02/+mfaikoKaKtGdv03tlQHzVcJCwp21UpEu410Khg412f8RJR5c6pZ48WyljSour3Yumh5ljkaCOW6J3h4GE3GuYg3eBYISoA3WTlLtKSseiPsk8j59ObjBzxDJVjY9sqquWbb9qOD2fpCyBi4ZCnZFSVM9dp5+Qr2aHkXDgird+NAVPVVOYwMaBuLzEdYMlwY2ccVubdKKrqcPErNhvZ3KLg2eQRKdri6z/rZOofb95X46WcWyOfkpwd6mDrGhYbThKopp+WVjCRIfWd1bPcFllf0elQU9vhGtDpk1iY0Bnd3bSZko4kmyHmohyvk+anJDMnTNrY4ZQPE1zRZNKXPJmkYJcuKiRrY6PFX6ZmnJaYXW3fk2jdlWOiHNgRXenYo2zQ4p7reffXLt2q2RoqXaHtW5zgsmiPz90aaRjs+dbQZdrhdCSL1931JqNjlOyASlUdol4ZZebppc0n5G2hU+hmjNVb0uIRVaEdnYxYchggbJ9PTKHfqqBqsxawomcmkJXi2NqfqaJap14padzdF+GnoZwz5uxjp59obZ8j4V6oohHmZJdo72Cj12Jo2uVbmueekObp49zumunZJuXTmo/NXaOeIKh1SJf2WqaZAFXkXdclG7GYllpQmN0Rpdnbsiep3+Xhb9od6+nX2NgdC4rtXGtuU6LdKuBhGqfkZV9S5Chl2mGlitqn3S/kYxmkaJisGXakbr/dZ+/l8erdHZpqKOfnn6hbFOSm5Z5cXaDjo+kiEyhJXubQd2Gd3oUZYmEXbGYlE9uW5RyYISqbIASnEuDhG6SNXZicnJskmyUnqyShrBJjHJzUnCQtUFoi1HJjqCBcIuBlKBeLLdCqLeVVEyLoIlng8R6jLWWg6ejlqGXg4KieoqvdbtVcYqNiIRiXGeUeoSqWJ9uc4SPmXhos6JpbJiyvLJkvHd8llphL3hWhXp5XnQqaJtSZHdQfWVZiLeHcmWusCbBnF26an7PjLxqfNGLmbWnZYZ5SK6edv9JzPJLhKJ3bpN9qWOZpnFPm2pff2ikYkF1kWqCe7WI/6KTgYt4m2tpjYJoool2oJNpj4Zgm4VsdJNmznmMjmqgmoV3vXKMdzaPiG9+WHA0X0VmjF9vmI9zenZ1ZGhlgm1wjIx/aZBZa46/np5hcp2noZRydXtJhYh/WYd6cWRuhWZqlY+fhNuxdoaTkn2Mb4ZiYWQ4PbVkbMXld4GTpbJOi52SnYJztqOupYp4THpNeayKn2mqfW7Zj7N0od51dYq+TVN8KFllhsCBgYRcYy9YZKi4wnmbFYS4qH2Wd6ibaah6WWZzw1pJmZKyhQGPj56nd7h1uZWy36RjpVuamFvNb5GXUXZp1IKJasOdZ5MDJS6F1o9O0YacinpipIrvarDbPq9+imqaQOWXYqxsP5+oloVSXbJ0fb2Rf2Vjyow0r5Bmh+ZLxn6KomS0i3h6X8WAoFNleJKC5qNZUpckdFktp+eIRkGlhj11k3yqT2lLXYhjfAGPimynnibbYJFdluXGb8iF8FVqPlFkzJatgpUrFyS3l3dJJ3Ruhy2Rp3VP6WKCuYRxeMSYdKBRX55oxKOHpGmJppdUhMpvMZfNRpioimSYrIDKpYa/WO43HYFXnmW5M7IBoF+hsbBVjT9aInsvbEitVVbGQ6hbgpaLdYZ0QVN+daGiK4lkWECglbNh1Mp5mH+YgVuhgna0Y6W6lmZumi9wlLdXc7yOMHU6fl2s/5R0gnqEWJugvYqRm1/iTr2OnCd+enCBnXKMcNqEfonGK8KUTFJtssWrgVaqlk1jitG4SlSjY6/PY5t+d185cmqi0J9yZHosp9dsrYZ1xr2/fE+hkpdRtmKGs0mHp17MoaCRel6JgMZncMVVhn9njGdSmX+VxDGBaVRDVKCFd/7Gcd53sXSOdKBCrM6HevFyYKaFcp9LTqGri7FeqYeGsphxjsJehdNVd7uIqIOHE4eQiJoVtKJ9irxxiK1nX2RLY3dZlF3/Vjl7iYSxW2WcurCFWnR6a2Sdo420br/1k62gya0opKTxeY9/rHKMXEMirGCLfL9ucV9LsHGIfWeX5rRdr7Cfjkpeq5iNfGeQmpZoJIXXnGo2opmke3Cjg5ttplmbt3GNgZ9rlrF8fWRWglCNZnpy33qbjoUBXYRgg3lPikprbbaxO5anqmxob4WFhIJdmpmDWM1Hgs1NjZ50tHVYnGp2kZZ/VJB4PZOKnD9xpNSFgaeAs8faZIIJxseaP0dzKq2aYp65jayWuxHMKo+cunxjpoFuVWFCjJ5gf8uyQ2Bfl0aXjsplmhVmlG6F6n6OSqmFIKbFlpNFkaVtnzmJh9BUnZJ8xKZCkWm5noP/pjQEjXaUkYpDHIVicGzKb7JvYH1tQ2RQTUrBm9wLL2zIt7Oqd1iakpyzsDp6ZlBirl9TsXCST6O2a1Z+uf+QUT+kgIeFZag/h5IXxqFuZ9StHnjkR3iChbqNXZQgVW1zT7wZYlsOS5d7tFW4jyOAe6FTz5Rtf4esZ1t3Zh5ufh5pZFKnkGGLkm5NmoRudmS32G9ERsKCSllqxaC4iYZWb1Zzdr9NmO55fUjfYG+Kw6KnlIWZonms/5aEliU+4Jtbz2tbm6uena94YDLCh6DTjkuLzKRDnXCLeHlBUF5VVEpEZWSCeIRxk1QxbOdHX2iRi1sfm6kyMXzMl8GGEJqudxZCZUmKXauOo9su8Lc/o+PClzacYV19cGdmh24mpJiAgNqcbSvcda2RtaeHQ2hiX2xSpToqdVhqmFycb3wnihM0eW2AcWtRh2HFVgeyplJ1ZnczqIYrlExTaIhsLLDRsIuReXJtcgFzaoWyzZC1rMZNhVy5doSVR5S2b1ilZkkmYXmhssRDdDlvcbFWhLVVvEU53rp9nViJqMt0ga11RIUHkNGXjXJgbEeErYqpSYAYoX3rY5nHV6tZj89fXouLaZtdRJ6dp4j/g5dejqAn3lSUsK1PIX1zn6ugI5Z5iKWVyiFQfZBle5JNLZCHRI5tiWlXamWzTEbOf5lqaWtrrplLfnmfem+Zf5vJIHmkf1+BWXN7u3KShn910jjQYZBdYVF3dq+BOHZq1IZjea47rarBz3q7a3tltkRpho+rvJZMkKMIj5pNSJRngEKVR16rlUKRxYofw52rWYZAdVVjYjacwJ9qdlWJkXiHqjcVXpSojTZ0p46JKW1OIZaSiP91eDJPk7CfhuKEi000n3aJ1GOUs06finqJGJlT/4I1Ypx3sp9vcmN2Zl4ycXqopXdNYoOVklSJYaKBomu8uYdacI83c3lpbbZ1eJVxkRzAlTGKm4WNQ1iQrUWgSH7DcZ3B1Vamf4R9RINsmZW1dJOHpaSnlkazVFGif5WLiJObZnRXn45upp+NjECNKKSBlYmBepWbXMaYb6pWq7N7fa58gEiSpYR0c0+ZszhXKVF2aGV0IHRskZKFqX9kwqaGk3SGS3xlbVZjYdFtYZSClnmXh6+XHUhXupaNbXirSlyGp13QlAFdrHxQe3xxroCajiNihsWxVB17kbuYhlCfmpN2qJnPc759ezdRWnFhjoHRZ6hnbJCXoWKCh7twv69wkXqEgkyDpK2sJVyUX5FtbIuHkZA4q56JmZRzcG07fU6BhneE/0RufWGQYHBmiHO8YGdVbHpYi2OBnH6rrrFnd2tqVnufiX9nsES10FhVbItTKYaJlYK5foRTZIZrbbVriouSjJ5uYphupLq3ibdzaZ91gJKhTnCznLmce56/eY1fYHTOiyliYYKC4s2QVo54l+zNqIHDZrx5k6qwOK5/4zObkf64iQdtYaxrmod896w4a6SxfEG6jqP/T4KlbmR5WaSAkG9hkkqLqGnhakR7aCw+OJdFleybvIRbomNWY4KJm8N4kdDGeouA23+wJTiIWEOIbKihboGkvXmQJ7pSLstQapVTiXF+bqdzhqGEjlZAhI6rW8eTq4imbELYhNBihJm0W4uFTKT/cqc6f1Qg9U+FvtBJnbJuQKcmq4aFv3p+glVZmo16r7mDgp8tX4ePPErlZ3BekYuWTDpHkFW5XXHvpcxYTpCMdaW5qnZJYMFxatO3pohIrpcBhCbYUqU8mKSlpJ/VeWyFt6yDhodwJmysOoa4n5ZVisWrSXmReU9wQoCPY3KYTxeheox4f39Cnp2ThbxkUWSnmrQ9l5h7fNG4bMugQWfasIRDcIeJklO8idZny7MrSWNLu3xwYzhvaiM6n3KoYy9VsHSZfCmkjtaFZoQ+b31voP9ZgZCpfsydTTh4XZtDrLNujnyzZY9Un5mamVx4kKOOe4BoiJW+iGaej7h+mHC1Ykl8bH6NdqWZYr6VU5t1hFihY3uZpKNYqlRYi32dcWahYLGcXC94hoGLZpRJhkZMk55UrYSFtXlxdaDDQqh1wXmZjYCNQl2MeGV8rZWdZGySiWJrf76giE5SX2qBuWN8rpiYcYyLk1R5g7Z5lJpuk11nkbZ2X311a4hlqJREAXyHTLiHj3Buuo6dkVlPg46BhXlRtGmujYyGdWyAnalrkEpUkahQcoKjgoFpsFKPanWQbF6B8Z6BYViLnm6jclhgY5G8hlHrbJBSO555eYVxl86Tn2Bw05WazJ+Jz5jKW5e+Z8BlhpI/Xo2of6ZfYXamlnl9jEmFkpJedqafc1Emc3BHqi56TFN0Q4tyem+omnyAeTy5nK5Nc4B1wm6RJq9u3XOTf2R8hkySYI5vlB1efoVqgXO5wq6HXFxyxVpcqAF2xayDbqehcrp0naRtkViNEV6JTrtAR52PjaSknMlzM5FQsDy1kwd/godzYrQ8fY51yJBOIgFpgkNqWY+hmmecdNi2hXA0rauPgX9JiShhYadvSGaZXy9sfN2dl6Nn2U4FW19Til9TYW9/jlBfsZeAm63F+5WlnXBiUZoe89DKyLV+jp7PG91mrJxZh9d4rzh0dR9McHCxaUli1ECBgpVCdMS2TaKttmBBAX98hEU+QHWasFNjZMqNoHd/mkXgN22TWV2XV3pOk6CVtcJ/hKatUr+WN2OhhKmcp4hOpGiCmHmIb1nZs1mLmY+xUsJ2gpm0tVq3fJGFe05jgRxPgMKnMIeniaNMl7eDrJ6OiNeFP8aoTWiTWqCIgIp6jWipg5FzpIlWjG6ghkZCXraEz3KKiWl4inZafVureZt+s2R9kn9cX25sd2yiRW98/1lVdGF9eopOgpdXylxucIVmhXCtrKtWj52rlpmXcnJNcIdIZk+fj3eQoXWAbJ6ShGaThW5xf5ddjnxyvWKnibaTfm6lopKJYpmpcYFbZdw3sXV+lG5LgZh/d6XO/2sndYeHi5ZuN0hLqcClPH9GbMlyUHCUe2imZpiyiaNEa81uTnlvvVV2nqBdeXqPhsyFiWmNcoWac5a3pISFHn6rsXZ8i7GMepaZMlaDhIicjqmTnZt7cGOcvXlumqBzcFuMq6dkeYpzwX1hZqBzYZxag/pvN4RNN0SGiIgzvbSwAT7uv3CIlq89S0ysMX2rcrfpi60ykEaEmfimmHpInU6qZ6J8Q29UX1BtVCmmkcC9mKNJS5F2ZscxWngyobyemU3DfXNnp666dSh2X3qwdS2SjhRhoV99oGN9uFqhw2uGknCIVM+QyGRtqlqlhHCIfWOLklh2jlilbFiZaXeed5GCWZCadLFsi3+Mj5lXYlGSYUJXlpG0aGZcnZi2tf+rUXVzoFtWtH+Qb4LOwpGFjZOEXWVVicWQbFBo0k+Hpp9yhImIlGtwmV+rnodrl4lfmnFPjoNnm7aNp2xnuXGYaKJzgJiLk23RsKLXln6HcqCHt1hImvqmv62cv6k/kosrjnrVjluxsYVqHVybtxMcq5jbtj1abpo1S12LIFtbcIOnN6Jyhr6KoVGvlXe/qU+Mun+baF3Be5i+SfCOeHZbg2ZAoSdunFXUUUVxb4WpZ5NLwSlYlQEhhqx46X2XkS6go6GwpZs4cZ3/g16Fo1mupEcje113kWLTymDTiZ51gGxzTmGucpp6bGngSkLMkVhJYIZug1tBbE5+oMaeTnk/pYR/lVBROoSUNHx/VPXlYXV/v2rLp2EuO6t6tWA9WHtIoURtlFw/aUB+eIC4p71tVopPzJUuf56V36nGZVqMmnhpgpRoT0t4pkGqWp52FpCeOpxj5nBZRYtCTjgyenI6mndueW6Yjq2FlrK3ToklVmled1jgYJOrdZaDfYd4tGiRRVJi/qHQiKiTi5ZXuLHIpiNlqYZTknKldnRLuj+V7mbBYLZNqmp5m3pspXWdXI5HlHpPRW63aUrOwSZkjQF+PEiVH1h4wnIzlVJNW2Yihb2Epy6RlDSUSsC8l4idQoWZJu5tsoKUXbmvWIEBVJiuv0unYTpix22VwWJHP487iYxubLjKgaKhv1aPcl6ljnI9aoVfP3xVXHSleLNhjIDBclOuxlElss1Ri7dyjJOhsHqWiHtvZH0+hGyZJoOTgYu8mqebt7ZmVGi6xUCVdKaU0GZakFZyu2KfVE+Lal69hrN0k1F0vm/PdIVmZHSHeoFitlRmsaSJmnikbXE5oJWBg0yUX6GPc4CbnFmDc41pW1NnnpVQYX+QkVyDT6qZlIh5dpJqjIZhmFB8KbiBfoWacJ1BfF9jM8WTTn48AYePRsGvg26Pk1VwQqhsnIaSpmmazJGGjItixZ9wmEW5LI2OaotenH+tiXNukaJ/Kb9wemHLmXeDmImRcoy1hoyDmHOkgb7LR6ygjYWPiIJUSpqCcoJgdSdmQYCGdmVUll2Fe4SVfLiJskhrqlC5YXddYHlWdaxdiEhPY31pIZO+bIyi/7hNlZCGdjdYV6CWkYveMVcqi0ZAbJZheX47l5ROPYOfhlJ/gxKKcnuRVVZFdk+jpFSCYIR2hFi/ZQHkRlR6L4CyhpmddDyMqICfd+qElpmurnRxI2iJx56XL5uJbiWcV4p8K2tZmn2ngyhFi4ZkYU9SxpJqgE2NZRlTwEqW4EWGoGitlTSSOSpSUpFVf5SFNp9ueH2ggnxCpqmQoH1HdChmunHCwig3Yl6A3mxtrkG/l1WDf1B/PWVvjReNRbeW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hqVrTsNwZIu7hY+Zq2x6pXykYsOogJJCNXhPZ3xnQ2t0ikRUXHKlpKyCqnCLLn1bsZyjimdsYlC/iXRZPblpcHTVoYK9dZ6KQIg+ZCJAP7rte3GE0aplgdC3h4pucImTT6+md1ywnUt4v45yYI+hg5VKlZq1Z1lQVo12koOU2dVuTK9FvmV7RKOAZDhZrit5gYyYlJx1isVar2ZifqtYapnDgXZBHTSCebT/d72elLaGc8GObniDZUtjlItahVBJxo1ohcOowb1mRK2chZoFcGysqHe4e0toi3t9V6AxpFJqlMNtodKqhY6LZnE6F2eZZqGimZB6jKigoX1p/3FnZ4NumpAcz3W8lZuORWWTi3mj6ohZjlOIb2Y3eZ9ln4hPmpT4iQt9iJmDymSFdG5XhmtjbpZlcnxxoY2BjdCZcr50pWmTlnB1OmZ/UZucmSXJo2Y0aG1vlJ5zlrvWaodpvrR7RFB/XSyGjYaQruhih5q2fKB1YnedfV6VQXyHV3rS2cVqY0W9aFx1JkWEDaS/d2CUrytvdJmhvlhVVJZYg32urv+sd16xu5Jyqq6LThkniUiSkL9foVeLkJCHpUqYeWB1nF1B7IN6lE41oJNYW0haY3Ccg8FoVXy+S0WchUpNhaNmzIWBsKBvYIcs+ONKTnmgV1pwbtnLlqZBaGbEV+5aYj9sgmtf3f1pnC6CdoQkYW7ZhbyYdF5ZlrEVUUKVVZlER3eeeh/VmIWmq3mTvISGbKx+T398nZWj/41Om76jtHBkjkWvfe2ObXF6h2U5lFldQoJreHArNTGGo3BkdLhEblVhs5RHhu6i/YSTzK0zAZ6la5uNoVyBk+GEbS3L5DfYplp5nXxHN4eYX5ldMXaZZZFwnE+PNHJ2e4FXk2dMMmN1Z6Fn3Cxdhw6qeX2zflOiY7mqQGOeoZtbPYQkkZiGmZmxhWy0omd8aJvHgEttdGxlgIyGa32Bf6hmfKWcgYynj4FVgHRLfnRacGnkZmlTYKheublkhXJ0dIahX3DURURzVFehbZBpQax3VLX/alrYuVhdu1NHjrGafJJ2cuF2m4lqmoeEeUdsk45rfsjTV82zkZmYWYPAZXNDsZirxHpapKRu48Sxjkd6qMFw2/lenTiVsH+hm5StfvCZQbeSarqQu3NViXpLSn+hc755dqOlxFOoiFiqbk66hf+FdIpLRq1fRpyRdjWGdYppq32QXoKitEZQijx3nsFrjFl/O5+obWN6qlqzHU+9mX+ZhrMlnlZ/iILckY29kIVpo+BeNYh7bZ9ocY1Qif9vnVJ9CG5FaEY6aK5t73qesFWObXmNgnouz785ZzOMoVldk0fBdogbLJeYc2hoEXd2hXxwr350LtthpGB6nQ2FiqApbKN/d0CSfVqEpsxbqaJ5RIqrqZ99dlqcZKJlT5Bfohsop2tnxry9wXd1waNBpLF2MbhqZq6qfneck4nEhZeGhVhoYM5dh1h3gVFZk3ABbnV4zX9BhnxYed42g0uAzDsustGfLYGALHRYg1WMh2qqbF2wo1OHSxaEeZ+OeHpnzadakZ51uJdxeFS2xrR0NQt8XHuRls2l4hqSqHtLfGJ97cClvGSAVNl8lIOPaHN0fg14m8CimMpUx7LW/3xcSLdSj0JsT3mTSJ+JcH+pY7XQefmuIjaJVmoX832BWceAtvNkZWGpNEN5XJovyFQytqqEFoZKdMFaxpqGrDN4hYBSZ0t8ZHrWvdqMTXRjvZdejHp0cI6fjHJ4fSuCg4By3RWPoZiuO86ykVjJW35vWYCZiUHAd3F/cFKZehuMcK1fjEideXHgz4wyW4XLyGCCNc6CpTaCj0Xz08ukhenFVEWo853vbJ6XiawfSJSc0peSp22GZthje2mbi7ytcsx0w8uAdYBV1aJxcHyuIGZUnZWKUqK+oF28YiZjgXdpW8mCpam3TUB2/XqegF1ih04Bj7VMl3fCm3+NemeJoGSVl5KZt3O96bOs0HK4GIAyUmZoXv9DkHCrRpJLilx9d4+CiPhQmZFxSnJJPmtzS6SlZXFijx2TXXqcb5BCo7tSra1Vf0GidpJkRJdzW4WLe6uNhpA+cXqBfTOmln8/eGFtYoWgcaqtLFSgZLqjSHZxcF1ccVi00cOL+sJXzhfAqkJpJl2ng2gBrZxt5ZXDvr/kdIhL2rpKrHinx4JPSGWCQY+1aYpFiUt1VY2FgVWPm49lZLh/zZWVtoBMrFJxMpxFWqB1p6dfQaxlO192gZiM0Ajljc6NmZKSgzdloFKBjo6qNSOzOSixZWqYfrqgQ33i5kyLYZCmrYtDn2Q9Yb2atkVioJ+McjUSaTNnjlVTkVCkMJVvHUSoeWIoZ50BpkeAhVWkdHW3XiqKzzalajBSZh+uhB+2tpSSZpVnonlQrlfcZ7zPozBqZWx1hKa/pIJ4jrmsXs6HobxXm1RspoRMxXYufJJcO19pFqylnR96d2xua1tMkKJ+WH8HcG9dTn+NIIOidGaEVzs6v0pxn48slqj/Y1RymyujcqGrrTx/Y0WfopKdlW2LOo++Ha5ey4qij62Tkl7anpvHl4ticYd1P1mgXm2jjIdjUp6niW6poEaAqlB9ZrBuepF77oZIippSnbCcl56kdVp/Oy95t0WVxWJKk5qLVK9rkZsgjoKhtrGxpZyrjm14w5G/ynVnmVMsjjyFti5acIy/kmDIsIZWcotLmm9Mj2IBqkppoYqftlPKhoZBlHNQI2Kb7Io7Oj5nSq5lbZBCoKpkr8+aYmp+c4uCuUxanag5VExBwIVxKGqbToaCXD3vTnVGrbU+jkKEV4J+rEzDd2R+YaJwYYFBX2Z2gHMsc8CXqE5pqHSsdFhifKSRTXuDoGuqSV5kiWithmGaroeWiqZxlXWedpSjvqSNcG1/gjdso594Vn+pjWiWjWmOXURVlYFyb69mXZpfjpJ5UV6fVXijj1aWoZFsf2VSkcJzbHRgl52ANgFlc7CQfZVrYYt3VE86ctDPo1flYaCLPGOtnox0GGRfkn/OX4BwWmWFvyt0HZVcdkOEPm9RpZNm/5Kzq5aClfFrT46tkH5wrsB/lYhxn0N6eXiYhdLPvXfAun+tlVBph6C7W7egoJ9yj3M2mJ6NgZ5sUYuxQl8pW4a9VGZxXWNSkWJktJ8sWrSaoqxBN2OWUCPZea9toHSJVY83HXuQtWKEqUttNna9vYiJbGaZa396f0h9xGZzirigrLVCUX20mEK1gEWGVYxSJZxUZp8tX5B+WG//eWhSdphuY2k/VltCJ4VegrRefI+QRIKwlmyR6qmvi4p6ooR2TYRgT8iOLsaZcjx3fm2bgHGFc1eWZmeIwHEjyYqKglPjU5dUdoFTpJN0UlaNh32LZKGImYCvYYxffkqTUL6Kc7eLm4FyTXWBsYt8R4KJRJRylo9ooXqQ8H1IlmFRiYqscYNWlHtilVZaf4lLm2F6Za1/P7B0cYij/3Aug5pxrEYbd02Nbm9pf3tRdXRU23mCnFabdmphh4NJU5t1jI97lW4BjmOPNl6bYmR7cH4/b4t0vKWcepemaEK1X55YlIqSY3ZubnRKm45sRy6ekaVseZJfdWuGTWaBtIl/dGRYbz1Xj32tfJaWVm2CU2qQdIC/XkGQbXNT5Hq6toOupYmHinmcpbZ2eGWPuJRMdFVGVD2qla+GeJeMgsG1J6KVc2lXbWpWPKttd5STipZ+eHcBcHqzeo+sqEHgupeCa29mYp6bLntpeKpjgF94eqvaa63pkKFZqW1wgcdTaJGaX2lcXX52q46/iHdygKFNiKlabHp3YmCjtUalhn1vhFODjpIwYopwZarijqhhgJuNQrZIlLqDcHhcSEFdkcl6vX5gWJKXmnqYWVxugkVbXICDqKtuipdwYm1klTUicY2ScWk2epoyd40IgnuvypGMaNlrpWJZu3h5sFHYm1dgi9yga5uIWaOIsT9uRYn4ipXFeE1MPWp/WZvMg7Z7am58Xcp3baj/XJyOXKVEzV6TbWpy3X+SfHqjQphfUXdlgZi/U6l0jMewP0R9poxLcNEhtBF+mYVSXD1ydoN1uYQ5OW81nlySRPcxqDrfUVePootbja/tumlfsvGAgaRttp2cCox7dAFTPksaVkhzlKnVfZKhzJV7RL3zqKlUnbF88JwWXNeLZWGDgjBthI5jPDuLf3pxUn+hqDuRek1Xp5Sdd66Ekli8gp+ilIOEraBwa0e7ja2SgmWbk7l2faDtAYLEVaZot8zMzX2QQYOgZoaDN2xqnsZkZ5GleGRqRUZLu7qqnmtxVby7YHlTTpIak6s4OGjIy1quPYYbbYa1LFGWgqd5n3JBapKifmWtt5BwUrtVg2mjPquWsSlmy4hYrwFQcXRM0NJhVXI0dLTJeIAvjpe+XJBUkJnkh4fokh35NaOMdWCsoHcPaJujRKEvcbA9mZxhc9jFr1Q7i59Qgm6BsZ3fcBgc5ad7fJe6i4OePbhz677aj3+nt09/bFRDjlNmScmeYUKCpnOAqrXKfle6jJeXSYJnop+jhZmqt2NE3MtVkaCF9P/WT6xzcruOD4YRaYxrzbyoTWOLqq5/dkiyV25odBltjJ1ZQ6WVJlo+8Hy0pXyIcUyoknZ5arehnolGsHtboot9b3tMgUtMRqdWqY9OlZweGWN+wz8/GUqgVos6rHS5mHc3YkmEfDyRUk3XfWh2+5TEW66OrahxhYVGWpdeWa3HR3F8fIVllFmVi15s3ENTrx+9pJ6wnB+YkISEa5O2/3dngJ5oeoJ5emukr3yPhax9ZZWonH5xf3xfmmiobpeNV4uwRbXJdqLBU4uFoW2ThXWlY6WRKmNegnuQZmhWqqi4yW6LfmdWooCSgqtub3iUaa6IdTKciloosmN+WI+DmHCDlLO9cG6Vfq5fanVsh4l4UpajnM62Im5uyXBSo28ufJmpIohct6qURm6NZHaDs4hkZXKGbIKEj3u6vY2fg5p+i8mTXWedbaHDI26SQodJlbWYa1MYeHGUrXb/ZamseD/NUKB2qUuLtDStmndta3nXhIdsT5tIoplcX2qfdGBz05N9cKesaGivo5FEk7GOhs6qq4uypEdlXBaebXWSgZiCUEmHn3KSrXJDPlRycVF0kqyOknO2iItki3Vzio15ZX+mhlZslqU7t7BmiEuaVWj/xrRVSphxQ2nNhXxVl4d6UFVyfHZ7zGVhhnKmh2+ehoN4ZA13a62OXZxUZVOYp5N3rptSQ79Xx25uy186nL+NmC4rf3yBXleBxqd4QLB+ThxwihZzsFpDf6iqxRLms0spXoRbOQFUvpmVh2dkoXcrR3GcjI+ylJWZgGZInHd/nIFtSLWeaqdNn7HBa8eFaIWMdG8lvtXRzeCqRXiPSnZ34m53No6XXXZMd3tXaJwhb4CVaHphvVKarZUBaY07fZlennC5ibGlmKiJc3pog5eWdnBRfJRUSzKXZ2mQNFaJWTey3VrIPLm4X3yDeb9sUTN/gJ5zkbl8oQ9oi1RUmYdVqzxdmmZfWpWB046aojOj2nOPr16MjESBmJySv5Nk21kubkmBWaBrmoZue7SGcnBPXX2jZUyMa6SPeaZZVJd9kHiMc2+2a4WFsKd0SaG0wJx/eqHNamdXc410AbGua4eUoESibEJYt3lrt21UnlFakrV4RoSMT4RuW3ltaEOEkNtaerxZl3lrhpHKXUtugYdqXEGsulCRcINOxXOKa2mCjWpyimxBVpFvZnbee3lUkI2VoIsyQGRODnN/y1NFYiWKinpNpVRNK5eBJ1F/ZVJ+eVBshrffW4far9N6hFV0u4TCd3KZgqVVb9K6l5lDw2RbMLFtUzxpkrlEPKiJSLPle2e4ooxysZ4MkqxHQG+CAYXnVGE6cDJhKJySol5PqpB+gHqVf8aKjstdl5SEhrhmthtMiKMPjpR5iXw7bXD2cqMrm1iHSH94QWFDxaJsrpxxoUxefWRbmUSsG0nLXz2Wm0vGafGeSXdfW4Q5a/+Hsz6CPjo8lrUah3Y9aHpKkrINakuesH6JdipnoLxIdFerbJ940ZuJtadtbllaRVOVjDVbXFI8lntebHspcryncIqgiUNjgJ2QfrSdlZ+vhptmeqF7wHSas3Vui1OELTuHpoNOjYtQYJSLtWpq021Xblp2U3Sfzo+Cna65brHHXzGNtY+ZYHu4Y3izfKt9wjWiWH9q0mE3fFornl9ghLBvZ46cS3GcKphziIKJoK3NFWiHcgGufnmvW3yJbrbJlHWvglVaYlh+mYZcgqCTaYOYHos9uJ50UImHtXmiXnFoipSXlWy2KaS0P050ilayksBnmIZkfqx3qVZdfICeknSfbV9fAYJYi6F9kF4ZitGGU5WwgntdY46hr2ylfJqckZCHonKqWYQplqWYmixRoD1yoGqdMmRxO5WheLx3JTyCxHpypWyjct9Pbn97hHSLHy5OaW9DH6Kwnnq0g6U+ochfoVV6eVHWf3+5Y4hT64BEiW6ntpSVsT6KZMlmisjoTbJwrwxYXp4rOTiIRnI+6YGuXMZkYpaoe1fBbqyYff9wkm12cxuCHlxQf25bd3CSbsxyeMJjQqeVc1yJWj2J2ctyfXSVuceqeqQ9YGZ/kHCjkYlvpK51ZnK5iGNNoohlZoJ8Z32rbqZSjsyCRUNGg05Zpp2/jKewn0dgpIVFmr9DiZOymYJxckm6dDq1cS01pW+SeVwyeZk/h52DW2GqLqWfqVo0iHtrX4GVc6mJSMmHfHtbZ4oBR5GQhaxbiYuiY45jK3q2XnauPWaRz1lTb5xsYXFQuMySgJT90aHcz6DEf3yZem5Pkm+jenvIn5FZkmiyGbpzgq+Hl7PPo4x2PWpebXbHarDoaJuncrmGZrpmiStXrnNxdmveS79ggXWjiWVvSZMBcJ7Dyll6cFPpOYSZl6lYpHLGiLslh1RQh63XzyzD2HNbsoemXx0BhUcvX619mrNElaaxqpNYm8IlsGuTZGasnUa+MmxRp5l1m2ByuKKbkLiAWpSAi4XDZLE/ZnS7plV7jY8fgCScXnxVc5etO8c9aKSXZ1NVc1G2ldN3CJtXgadjij+fw4SpkllXrV9ydBivj31cO1tgfDSkktRrR4psMHFli6aBlxCqqnV+ZMS8oZ2CoFrJWG92xmIpdmfmQnCUqyZbnEVe1Ydw33ObYEvOzouTdLddarTQZ2W5dH69Qm6/gWGMo6OBM3StXqdre4uoW14/eVZlfLb/i3iRTGNtOhvVVCqCaCY+hVtorHq3hDVunzyxX3OTkJONkqFmgJpYSYqDvHNelo9ztYNLa1mFs4eth2NiyqJ6RHyBrXU/mZ2xjzxbRj9ZfZxwlpF9ZnuEsm6LWpNwrHpQtIxya4GCdEuCwaSZco+RfLCGUol9eEqmcX9+l3FYnY6gmP+MtYJ+WW5fjIaccY6xwpRre4+ImVl9e55qaXxAk2Ka4VntPIJ4XHGoi52PSNmKoIJlcq6egGShmn6FVFB0jmNve5KMrkk/gcRVdIiDK/+Kd013cZGrq2FwesEkuLLgT01MaXJ5SpBOi3CVkrmFwYx8dHR/qVI9tVk/SlaVhJ+bzjiQZ1yEZqF+y8J2b6qkoK61fYVtimpYh49iZVc+7JCgoZ6riFArtmd4sId2AbRzWYCHToEuRqcxy4xulnGCqI99fGR1aFOXaZV5V2arTlqWoIBlOJerzF4or1BhX8WFiF9lL2ounw9PmJNvSYDvq4CPhnZUU2eqg1p5iJ9zwZGnwpCpocKBifGvWX2NiHJdXz2rfXl/qFRbM23GL3dgp2aF6X+lStJTvFOGbZxyVKCYe1KCK8Z/HTtzQFXCWlVZf1hyeV2KtpOcMdlCqLQegBiUxniaY8nDYGtXr4dSiJYfz2dfeL6hwrIhgorsTLOapq6114qhbKtL0p3LCnGKcCaad4MBHK45ObI5paMKXVLnepl+MGs6kot9kqWNm2nGlWlximiojnGVjamEVk9kcILukKWngWiNiI6Mc3v/hSpsb1WoXHOndXNIoopyiamSVpSaizevbIWflK9QzkqFmoBudYhjzaZAPVl5bTqigpuIrIt2G3uHg4V1mrh+IKO7W4+LbHB1nF9vJ2BZdFC1L6tNSXuCj3zOuJeJwnlWU3PLZkiIab01sr6tzfqljEKPjf6AWoSDi5Bwk7xyhHCNj4TF6TWEsy2ri7uUfGk3b5J2anWXaYf/lpGeoJOTkJV6Vl+EO5vulkGAZnVHbYB+jZ+BgUn6jHChvmgge0R8N1Z9kYJDgaifje5GvY6me068hJCelJtrhF6YlpV9bIBtSk1ml46SFlrePbx5moN6dZjP+H2Te5aKi5ydv1rsfdRzaX1dekC1jDmrabzafWW2apHScGJ8oHtAba61T4qf/2yslWmKkfmAWXernuGx2RY8mpyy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pblVjtTBo1WPjJh/P1pxvJGjLzhhzW+UYnGWcbbTjZBVs8PCVGKpkZVbcj/qSZ6ZdpxNPZua0FBlO5JsfFxnVLT/YIBci9x9oMleX2S1bIomecultJKmYnhmbIaxoaSdjoNbb2+Qt46YqMCRVZl/mn6sdZhg9EuPbZGFfoF9WXRgx2uEnGdwi5NwnJpwUI2Nu2+mhJFzbbR9o7SITHx6vWqigo2+aJ+nwGRdO4OYiXSJp1eQtG2ShT1jiktIeJSYlm+fjK22dlKKU3Nch5txjY5/e2iES5NTtVxcs29FqMCTibmIhmR1Y3ZtRGc6kI6OUpihhYRDdriAbmX/uZJ1b3CKbLROj3+BX3PKrHU5TjmcduWZe2qMfGCXf0RPx3mjiJZr/6Whj4uDRnZ/lXmSRpi6c3aJiJCCVtCzQ5NQWHWwv2lOvpplwlddp3BcvkR3ZnR7A4FhfZB5Z15/ZZmFjp6Wh4eplHhqNHh1iKOJkj5IgnSEYKItX5pgTb6KpmOeaY2oZ1GEqXNqMoUtt1aGj5Z7ipjYaXy0Pnitd52jVa2v1Yyyboe8p4eHZYObiFJ0oYZx135/VzSbflotZWhqfdW7N3dKs6duUZzHl4eXH5h9oJn/q7CJl2mNmMdlZ1tZTFWHh26qhqJDlIeaVG9ie115nrlor4CXVJJplIuITpWqjIKIcamxkoRwkqiaS/WpU0pvaJ2dyYiLmIatgJhsoXZvddF9V2N5XUvRVWVhg35Km710XpiSqGlonYiTip+Ihv9QmqV2MWhlT5WVempAlYeQcbyafnZXpF+gjFeCcnw9m32RwLGpnHVpX6uViZ1sZINxt6AlT6JjfGR0T5KQXXmGRntHt42pdoFb2oR6lL+bVSd2pHBDzJKLf5AwpWZ0iX6NHFSbYFO7X05ihdFnkG6WeYMZeQF7iZ9th3DLkqSal3hyd4qTjVaFc493tW+vW4ZvNJXIcccriIZZwYkOZmZluoaOPapiysmhw42PfX5cW0KfkV7UnlNniY3CgMiCp3/SHVst3HlvYZ3UWnVw0aRh/qL/tGuNZkg4oy+J62x2hXDufkacrzpjpYkTqkJBVD5znYzI0GqMk4WZnLWxQ5N6j1u1r1+DwajpaV2NumxLro1gr2XKn7W6uc/IkkgXhcKpLpllZcWOrVf2JchauBZJLXK1Z8lYeKFWX5t3TGp/xpBJeLF3hinXhnBP/1JOU9ofjX6qokV0THWcVY2bol1UQ2mcv3ybZ4WSv6ditqCZMKlohJxGb8F7fHp/uzycblarU4JqUsKQSIFVOVk595J1TsCYer+X5aR3m3I+boWO2UBpUjxKpmO7tIc4WR0qXWNv0qudtm//jVtzanivm2KNkZCdaqpXhm44a758os7CT2tENnukgj+MoHZqe6R4o6FJtV+bd3WTiK12JX7oWYSmVH+BV49W1pWYaH1rpI9JkJ90Z5SXX01mmSmW/2WgcsxptqiWwoEIbqCymJXYvnGPc2SktS+NWHB5epipUrBzZrGCjjvHysZDhI2rNGhjw1XDnmlhjqM1iWg3UnNCgMyWkE10nLWNPHCEfzeTv1G/k67XrOdcg0s8hyd1aDZmZ4lmfmxwYZZggoCXjoW5V23UX7ZsZnS3d3R8M2h+hpyzaFhWeMJbr+NyncmAsVHfeKyddXGRmkBxj4JZUZiVrYFzXYxUGEZQi6I6hXBrQXCY/7uEf0yptp2pk0GrhbT0k6hphJxzhPlmc1pSbmaU8Ctf30poT5O0tSSMyUtPzVBVbaONWT7gAZO+Wtefa50okZGQQLaYnni9eWddsCJZtqnGjNqkd7G9jJupwbhpSYpAbhmRj5SQlECfnXqEjZOOgod3n52DlPV/SCfJrAlXm5J/u1xyl0l+XrGXYKGMeEGUVaCW4zaafJM2qWZvaLmQgZu7cE9uxqZnCy94r254dmK+uE2yXYWoaG2Mfp+Gsp5pnn2Kpm6ofoJ9bp+VyHhgln9Wac98iY5k5qVSNo6pqp1rc3NSg3jeE7fnwoDaGoRcooPYr4N6ql6d5wGIMIOEk4pvh6KVbZ6hZVyJ0HVMYWe8mlVshnOO9aGltDbCmW2LY3vfzm63QrtyNpramoJOqW5/N4x8gaBxkH6UaEVykFVKmV1/qkM7pctmhk4ddXKdRmyKdzmQliCVmeCsZn+4iBy2tz2jgFquZNJroL6BuIV6YDGrdseZjQGSfXdwVX2ejV7Dt4I3eW0pxuhpYIBR2oCXk4Snrnp6dmiCV84+e01vvXMxhTt/TCODy7y4bBlfwT0zn7LCU5hPaYx7ZD9qAatcdZedlGV2j7Djic54Nl55ZthfQ6mbpX+Qc1WXSmCSpXNfaqppVUZRwKqny0xzg6ewfMqsaW3Am1KOsoNOToqbtpZEjpO9nJSEnDd57E2dYmNvgYqwtXRiZItReIVqVc9ut4b/wItxHoiNiXx2OZFO3E1MpGmyz2MDuJ6efV9KrzKjQ0WeTLXD7ouGfXGQnIHbeY5PcZjDzXXPoFdevzmpk6zSVWGJiKWPUneqPT2BgzpMRGFNoUiDLGqO5LNAVqJvhq2ghZKkh4uBzpqaWId9q4GWTUtUXuS9TIKAWvBDQbeKW7+Pcru9im1QaZ7dgJp+okxOXKCQ2HdbkWmgTU+wV1M7UZL1fWFuLGybunsnjyqzaI2GNbYPM6Q5OGU0fGBd5EzmZ12raq10noGSkUNZiy+Zu2qASWtyhf+XoYpJa5RrtWvIYzPNxkootKKJaH1ti8BNjWSGIku0PpvLZ2lebo4kZzRKOleFe0ZzMr2nfH3NSTN+jUGpU5FicUt3nLJoYYSFvYBJUFKDLp63ZU9rzK1We5J/sHxpisJU43xDkf8bWoSfcKJ0bl15UYO9scQ1cVZ9X5CKZn2y1oV8kqqFxHp3jaWOmaW8an+rJmScgxmIuWl6i5aP0nBxjIC4VXBbcq2uXHKMeEyqenOcc4tzb5mpdrKZqHCkaT6RdVCKwT95hYtthHB/o3Rcm3OtbaF7vGljXt9QXrjCZnmHd0qMh4qcjXtPdLSFWWBrqiVyZIZzVI6RtnA5Xr19wsVcZGPGgXdsX4aJAXh5rnShc5cwjVK/omSvYG/PZFeimWhRm4SCmpp5h09zgpl+qWeMn3eqroWYn1K4NlpcqmptXIutenbFyYrRQn/AbYSFgzWxU5Zpk5OUh9B1eUyPfc+DoauPe11rXG8lRnJYnGx0Wm6ebTdrOYBoVZBdfom5q6xeWnKliV/GcJR/imB5ZJ+OzZb/smiOdFR8hpR3+MaEmm57W/Gt5IPQUZxlMnzbiu1+eaKUsGaLgGijTLOqW5sfTqRlS82tnYNAYp1LjXi5/9qi7HuOqWe5bWlx02k4QUOXo298WKB/WqySuHBsoZilgESWNGNAalB8gVK3j5VjtaGENFR3eXk/aFdzZI+An46BiGJ8rrOCQ7XKYW+BpWOkq4uTboeBZqWaVppatI1eXqtnMYJCWZx6UqBiWLF1dm++prWLba6jVy1lunliJZJzf2hJloaHsmrdJ/+8enBfhEp8X8HNjImGXqchgFaYrXhuco9pkZyORkypw35ngoGnjUGUom2BVF6K/od2FUdqb27QdZWPdVRbIVUyb0lFyYJ8LauoKb1WmhdvnmCjlIM9RbZ6i6ObxFN92jlngF2/gEc6QYGdnWWO0aUkoIjDa6eInHxOkJhirAywlPrAkFyxMHIWdxiPfWl8ooiVCYpZc3n3gc2cf3Taaf++adZigSk9rZgnhmm4VXs3nitqnqJRsZiNtpiTxoHYpuShe8fQeHj0geWMuhR6ZiRuh78VpUCmtH8mPRuq8Sd3g5vfsNlvWOeuCmvGZXR/wB8rsmphy5d8lcNTYWiuR65+yoIaVjmYRit8fKKdmHJxZUB3jMdphLdeWGUrUsi2W4i/j4cmcWFMsp+2GF8qm6V+noGaAWJ8CKKWQ+DLhrKQc2mI1Hlor5GAeHljqTw0boCVWHqEW3Ksgq+SPWpPf51egmerfGeUkKJmfXxeojuHcniHVKFGhpSDhZNeg5JsiJeNqmMfqpGJgHSjLHJ8d6qWd7osS5eHSES4aVlff15esBx7OI9UiIihjX1NpFm0iWBIimyJOEuqbYV6/06MfGJplwzey3cnI4+BQ7N+WJZYj7RjO8JyWF2LumRmp5bN/DC+fC1yREyZYldfbmZ1VGN0nMOaVPjVZFaOt36f259AtomYcmJ9bZqR/4VQoV5knbGImi4dmZGykHleqnC2m4R+VUyJa31qknG5spWTd58KRKRmRZOYmBc5gnmUiah2dKmF/6d+tJvWunG2OlmVg+Ss15nPUZ5SwFBsTJ4ugpCsuXPAbrlEkK7Hn1vumaeELFqE1XiWh690bJWCMG+csH5If2iqfGR9ukeQmqSWf2KaU3+IdF+89qdPdHh/W3mutwGxbb2HnFdsXL4/d+WmgoyWn3aEYYybZL+mrk1uaUCm2HVYtG5Chi2uu3fXkpXOcqNuRq6WaFlbX2GIQRtNUYmujVZvWs1tem7hvnpbnWGrVR2KR7CH5V/HsENrVFKKY3WzvHnGs06+nF15T4yNSnWsim+Ckot+RG+OMcylu5+KnXdswntXoqKHhIStmY1nfL1uK31ZhK+bAad84K7BapW7bFtycr5bNJfo38UEpC5stoJlmK5srkVST3iEcLS5XEp6NLCod1quMzdPV1WFVnU+TqJcX1Rwil5yZXDMrX2CZMTLX3+edpxtmZbOWHEviM2dxtwnb8k6gmCjLIqbcWzqaoA8TXEBXG2NgGKHe5euSn2oXLdLlm1qdbWAf3TG2HVvhIupevOElIqISImbupFAn5aIT1nKkoWOp+V2haulWSqDpYSsZ5KXcYKdpHO+eIq2q4yYhGhqo45ic5mgt1cnjyk5SP+ZXoueZL9XfK3IV45pnKtcr2yRiXyQW3W0kEpxip15hVZ8Optnlru3jnWDoEB2ZnVua0GjpYZVu5VniIpjeWZTr1f7tGyJ4FJndGaZUHyEfJyfjY7TlJ2sXYKRdYN8mFBlvTZdSq2bo7dDrfOEnVOVqYWBhp9Re1iOS6Z+ol6Edl/GoGVyq4d1UW+IeVKqabajxanWj12McZGxAbY7ZrhKgXu7woKgg3yrmNmIz2ZXrL+QlRyXq4t+qrGOYpCCVo92aXGBUVhWgD22VXOIkWKWfJ6OiJawjFBkcml4ZpV+psCxOGNAg2Bhm590qZWiUpWHf2yfb2J6sHqTk5jGbYywgrOnZryvlXRGYpp1bG14Tmy1w3MbXmmThH2XnYTSxGuYXqpppJ5MXmeYPq1+gKT/V3ZUe56ldIxhfHpla6N9Nzlyh5Pj2TGro4BUVtCDiF+MeiGTc1d/Hdp2iz+ik5uCSISGNAx+pkTajKlzqzCUvlCCfIJ0urJWjo0/JpPxXTfGe7Zcp7xgnkgDTLTCZAGgbzmuZjeml6OIPpyHmjhdVni1zzVjT51ZeQHjsGM8s38KPmj99Wxki6ZwPl8skwFCX1JumH2fTYiTOo2NOUJOgDraOklJY5/2znB5wKPFKlCaYIK0yJmagH5kayypfzpodrrDv49/couCLpTIvqp6rEGl3GxwnDNbmfM1dVJVjYe/rjEaSrSfwIOeucOFvdOhxpCRjZdz2GWBfYKjJ1GjT4Zjka2AmHdtV4CIa5RZzHrqpX+GmF59XHvKgcqpuF5guZ5RpdKwqsTk81k7E6/LcZ5/iXuBlLZeiUJdNOFSbrve9iNT26iOp7b7tK8iVoNsd8tRLUiclbBQrXlrbJ2aybXLVIR4bWyfo5mmcWmjjEpVi56MXZWVyaqVg51swZy0VZugg4Xcq6H/tY87Us50pKV8U6ekfmuldOG+xzOtfGZ8V/+CHV2FfMBQkVc3hcZuT6slw7FSfjl8c3seYp9A1nOezMCuWZOPy4aRr6GXYE5Ld3xtgk6NdMVvP21sSKVxdLtqemdwlzrdm8JkrK3HvzKvM3RaTJ1SuIWnVkqDO25+dK9SmYdXlKFzpk6aIGtbNWKLa8g8S8eRvkyQdWiUf5TMO3NTw7VhnMAIe+23VqF31W92lHFyea11/3RsilZcvUmXp7FzoUealJ8Rc1Phg6iFTbeDJaaGfZ6MQWuGYmSrxKnApID3ibhYmSypdZdvP29ViiwxYG2hQUHCqWV5kZC8yE5vuqChm3qAQ2PDTmOMa/9bx4w5a4JIkK2cv3R1nqGpbda4cRepjjSkMER9gomyj1O9prqfZpKAloKOmTx5kIN8H5OZs4WwPnaOh6bIiSJ3XWGYa1t+jjB1WWiAcFexeraXdT6tZWdpaTSyY0N4mJQ2dC6JoYxyvMhqinGRs0OpjLVIbVHOnph0kWBJb1kBlHfNboh7WU2XRsNnbXmpr4iir3NQfnBRl5R4mxyDgYWQYbZWoEROgFcRsJZRt7pjj7bBc3o9bVVLvZZyrIO/dIWGP86bVEvcWieJ+GSMd02PkYO4T1tkjmhifkuTiYKht7dwQ8CbnXVQh86DoYOMTJ1YdaN9d29iiJusdZxVlXzblU9loX567E9UVaambFKIa4HJwY5msmlVnHuFf5BCe0iW0oJ9qJJ4jIqejW9cg1NDcs+eamWcjaaqZVVkaXY2QIA0YUuQgnFOvDKlnax6NnS5jTWLknJzmGCBW8ddAYCmT11gRo22g7OW3YGVPXNumIJ9Wm1qZJSIg6ZjlqZdhY2HQoh7f6ubmGR5i29plqWRZoGl/2p2hJGIdJBluVaLq4aYeNecs3uAqmduZ1pYYiiceUSVoXdpOZqEuJlzfVdvrKZlpW2zaHepJT1ohbB3drFslYBkVHdKoIPVhY/MiWWbZIFNyXNZj3R9Xl5Ii5d8ZJqXO2aIaXaDTXJRlmROPpmpaKTnqGyGo6LAN7KN3JtGbznrM6Uli0a4g5PKROpzortaMnZlg8jmVnRqs2uIaIBrUkGXhSikepJqxn93q2GRjZhNnIX/IWt0cIPj25yOSoB2bb2PW2ZOnEzYt5CGXnZMOuCymw9GEE+sZJi/eGGcso56d0FcpR+wY3txhMJuqphelrVkTKWFgKdpdmWYpLd6lI+oUGqUP0OQnGhQbIy7jWmZW3GXX3ZY44hDdEGiNp5EmFdsS42KqXGXenlxpYF4S1+Y/2RnpJUqsFJDYnxkf3Z6oXR+dpdyjG5cTbmglItwu1JpeHOHdplbUVxfS5ShVlWOSaSseIWmnCo9WV/UVMOEYD15bD5/Y3VRQJp1uZRqakJ8sx8sjbVWhH1yApd1xa1yiW1ysaFjYTJTbaQahEBmsLBtdHeIWrUmdthQWYWAfFBDWXira9qkhQFrpqXPSpJxSMhpYkYwTJKLWeK0wn1aP3haaTRMq8C+tTTreZ96Zwh+PoCxyZLGky5oZl+Y1EqBo6Jeso13boRyr6Zeh0N4KsZVoYB4bXts2l9AkGp7j6Njr5mfe5LdmHhvwRV2koFijsVxSnlsUYeWq39qZXedephcu5WHlpFolf+Og3u6YImVb5Kuu5uubDOtiXZeYphSS7K1imBjd12QVYNzh3iIZSxdR6NonLWPXHmYhVpmXGCnXqp5PqNjm6awWpNcWu6SY6SreFBjk42Ztn5gdLJrd9mms5SzmqJmuWt2TGii0o+qxnKCZUV8ja9toGJ6t5ddZVX/qD9+bXVbcmCum3eXoFWga9ZixJE6UJpuZyiCLqaRu0Z64H1WPKWWlGSGjHtmhIxOj7SCmX1fjWdLqo6Kgo+oI0G3nYSfl06mQoOHWqOGjJmHeY1Sl8NSsJ6HecZQd6GYPnVyXGetVoyJkKBtmISbUIB8YUCKgjk/t6m5uZmHZzFNmrx1a6Ffd5iziIalJ79w12hgaXhssWx4lkfCdWn/uspFmVezX5mDZn6CnqWZV0CTeFeIp4B4iICnZWOOs1WLdlyPfo6aaIVSqJCYAXx2kGtMg3ZacZJ6tocpV51XO81jk651hZRrl3Eqnn/Hr6xsTneYkbW9ko07YIh2Y3Z2mJGGvqmJZGdrVFmdpq7mo5PcpVhqQ6SXb5ucg3aAhW2SZG9cgISIuF5OoHyXToqDzZ5gnLWQrzCMq2hZp1MlynGVmJWupHyAnA5eXWrXTpClhK5dwT9aAXeJz4V6gJRXI1mwtJl9r3yHhGnrpc9fuCc0dZ2Q211KTpfNlztub3D2RIwjU1pnXYtzqbBgVuRtbollhGGNrM9olN5UkzB9WYFPQL6ZPWp/qj7EXWHB1YWtWYdQhj6lW6Dif6BhazCuu2YyJolZNaiYlLhhfnd/lWBogjdrPo10AcKipR+PnWRAhl5aaImhrUKh0tGFgIlqg3OyspVrsX1Qd0e3VK87aa13Y1J0dwVYa8RCiIW1gIDJmYJdRIBmnKammn6LeEukluCkjLKQLnWxk1tvkqlghq+fenAdua2ER5B0onSJj2hee3BiiWK0YZeQYpW+cHOcaf+bVoLcjX46plrIbZVIvHnnP6B9gH6x4VozdqiiejdNqRTdgZWueICbcWNdio1DdrVrXJ5ow43fi4KYjbx6JBx9i4drb2OBRKyOlIJmYYVYTWHQOWRPdmzJwV2UUa10PUxvaoKxiT+rc4+jjWJv3Jzqc5WBmn1cj19fgWt/pDBWkIlfNk17NnF8oW6Ril5hYIOqa3K7gXmLmlyxkYVudll0cneOlXSJTmCRXHOdjEr/TJ1FoM+mc29dppanhYKIXL2NgX1vZ4Fwl26UYnB/hkJWkG5wknO85XuJiIdfe5KDcZFfS8yPhXR3k6u3c243MW6WS22ohXdemZavYUlMt5OmkXGJwJti2GCQpptKlkbHYnlvqJa/qk9ie0xdd4KdYmo3r6phqiNeo3JikXmjbqFq/59ke5WBg2GDn2tEUa6Be16bxc5mWmSbPFOtO2Jlr6o/Wp5icGd0imKlWb2DsmZ/tV8CdYk3Y7tAVJy4L89TpI9H5cCpmkikZob/s3GBeKW/mWirK7DscSiIlKKPb26zaI+lr2CNW9a9hctJecdRUUyzeKmUXK7rrUsBguhjdLdu2YZ1w5Za0HSI39dh3LJmy55/1ISCNHHXn5StPURBpLtylt5qjoGmoXeZgYDFZJgaGmHmwm92oKTMmptook6XlvroqHxDqjyfgpDdsn//GteNRZOceCUFX29qWZN8V7o/nUaoqmNvdzSRo5tjzmNW2Oi0wY2QRqRVgYxYdnQibYXadWDxazOueqOmrlGGVo+2caWNLHaPTarHcFK9oWRfrJIqiUecXayFJmvQxsyIbwGPW5ZwWkdjnIux3lI8sWOcvkPlYiZFaD2HrduaaXkFXo6xdoNyb1GRW4awd4M8sW9admaRa31lkZR+nap4qW15plqRenVhQ3qGo5m/jF9VhcpocpBNZWVEpjh3aWGqdpiKe3CBf1Sef8JEu6BsdVhda0Y4ZoVQiGA1pZprmVh/sZORioRIjGBhcJeWep+KgXeXlqhvZYFtmpTMfYOQbYuIg32TbS11qLVycJucaCVodmKla6uFh6KPtbhrcZSWgXSre3J2Zn+VcXRvZ5N0eW2VhGmeT3WGb4GffolfWYmQqcdwAZtobqGVqo+KdIV4VLaAf5SKcZBbSrZkfHVEvIe1cKOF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jbmVYllbbbKXWLWwqoZAZyZkba54hHWa0pg0So5WYVpqq5SAiY2ONKKfg2tpenE/S0egmm9sUaeIAUOEmm90tF5/P4NhwZuFXjuDj6jEfaqlYnlYdZGGoGmpf0RoVa9PiJBklI5HgqLDgJ2esJ1CkjimbIF0mHFyin6WgkqIY46WlHBtk3eHgERTeaVTbWyUgKBBgHWTeExQq5uxWHtdel2Xlluvnc9vdQGCemFvk3yet7uNvoNudL6fmF44VCqKjRlrhHNRY4Jqlo9AZIV7gXw8bmiBVXP6tl5iVDZ58LCbzWVMnmefhKaBuW1hrI7KZIdRR5X/W2mUX5qFpmuplJaAaV11TQ1PyJpeb7pll4IzV2KZkW+TQoZ6b5BWRHRNjG0zXYGVo8+dLmhyuYl/MEdWtsVAiJigjXKOe4Z/Z1iWaVeirGOhdW2MPKRvd5NPP7F3qYjcs6RmMoYoQq2gl2Ngfo1yj8SKdmoHU4K/xCNpjoWqrMK7d+ufjHFqzqMBNT9uNY7IgmgzqGdoeMl4flBggDLc33xilWM854pwZ5aPy7Hre1+uREviSEyYdG1QmZQEHJ5jwIaBSZhgVoEmhEKUhbfAmpXni1pBeaA/SpO9aLhBQ6emUFF8qLZ9YGtbZWuxkUtvToE0d4aQZuCi4IhzoIJWhm5wg1tUsKuue2RnZ06PNHG6e2vLZF+wq2yTmoCCU4yGwf+Zo5WncniQcXz3UEyVinuTY7x9glJRcKWQfm2idCimLGyhTl04ht2GaGF9f45ZKFCNVst5bmSavn5QdaXpanGjka+CjZKWeqaFk5sNgmRgc6OavZxofmrMijmZR2ewgq5qqddijY9dOAOhpV9heTeut111k5ikRaWVRqd1p4bOt5d0WpvAWct3soNOnytRjXGEWIhbcZ91bnekhF8NkUhoXUJ6wkrkeFp8mX1Xe4SHl4g83BX/goT9XDJrsZNxfUTHwXRlsxOPgZqlTeFjh6O0pWwzb6NSKVuFmnaSQQHqnHoyarFgVMrCfWV+gVpUcqSPbmGutpOUboVjanVSYImhbMZoo2aqRolwn2hSjEl7aD5uWzWRabAm2rePuJF9KZhImmd9gqZ4jLnYdou7wbYuiH6dypOYqG83laGHioPIdmuJYcdHdmJArlmOrV1xjIpsjjyDR4Bq03yDYP9gtVdkqJNyQseghpNcOUlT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bZNmaIJ4bHFuebWvkZJJY5eVa32KSmQtlDxveTtIgZ1ylm9arbhYt4SQS5t3aJ2djVumgrCDqXqDVH6PhoybeoZCwbXKY9J9aoChSzmTYmDIx4bWm3GNUZdzeUJimaVzUmBR1FBbj1mOiY9sh5GMdndPdE3DWZvTJ0+Z2iOqfZsBtGOaPMeChVRaLHXTP6iWTWMWgYScenuYZ7lWk6dRkpxvl5nefjloV2M/zmZ6X5GAnPXCdgtlqE8jpZMrpnGEmpnum10DX0h5upyYhIN+fG9sk2xthrdHWlGMmmd9RnAwv7mEczV6UX56R0JfcHqakmZvSD85ipm7n7xrZYiMbKeSdUuxhlCtR62WNnqAiT6Cem16W3J4Taxlk4lzAV5gqGynVaKmp3WWl7JnjDWBk2pcLs2TmmBvZ63eWZtYe1aWmnBOkl2laHtycXVwsIaJAYijdG5oWGuBZ4GPR3het4uzZ5aJkpRc82d+W22Wi5h7oHFCeziVhLx7lY9Wqn1MgnGJcGeVsmagiKZWY3+Eetlxf2ubcoxvVIRuoI92VbF8gWt0ZbNMpt9/uHpkeXxlonRzgZiRi65zfZV4e52LbJKHVq56Y2SSYZfdiFC6gkuk0rxPVaZVvqKHhXdCXkm9yGRfdGI4aLr/n622u4d1g2ClL+GCV3VBh3moVXJYZGW/pLo8dT+iY6F4f7iteGGarmBXTMpup69pZD9hgDu2TLN/kq+HoWVDZMA2A2yfTmeQnm6Doh9VaH9zjIhll9hId0yeMmamdXuBgHWXq25oeliUyn2Am1qQaXGRm211jraFiICnh464UaFNWIVrhW5XNLefoVdPYYKjjK9vh4JOhIaoephYip1xtWBwjpuRaqQBV300L4ZgcrBueXBjl2aTS2l+fYSNa56FdpRIqV9nZnuEgymIc3WAa6aRcZeaUmB4n157LX3Ehl/VeBuIQJOKol54GoCznlNvLG2vdHZlRmqWuDZ5W4Z8ioBdfGqXVYWGLaeZikuReKt1l3OAgv8Ix3ZiWm06Yo9Yhr+ViWyVpUqTgXWPask/c4FreWyWmca5nKl1w4WGdYWQtH+gcWRkgayIfsxQeX+XprBXcWByn0l5XY+2RnB8YHx8LmRcfWV5XIydiVuEf5iTAZZ3ZFQKpI/TdFbEd50pSW9AgEqaiV+isaJobJNcVZOjerqCZ4lllkp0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0lw7qy9epWHf/4hsUJBxkYiOj1tbpUuFZamHW1hFcoxKUzyZW92+kfRelRQ5i3C9UKJrcemLwfdbvL2Ja1qbN5RnnoNraiPQr5NuXI6kgG1aV5rv/5a0fLlJdFVymKmekN7FmJmUOGVc2zF3qGtSbpFAUlKvUJ5uGI5iO7Sutqm83Gdaq623ki+en2tBVsU4ewaghZlGz1B0dkOFSYp0h6htj4SYRJF4b4ONY3V/dFF1ZESHb5lJj0yQPl55TLSBqlSxgXlqzyo5hYSzYy9pYIUBkUlgVY1fyp9qOHRsYS2TUGeMjI9ykYRKyzKzQeCjpnGWhn2iW4mjkH2ugrNfhoyxRHWnSYJh1X7Mh2qfpoChfn1llcuLNVsesJBewolwYL5ggWKRWpmdpTMojyppJnKGTGdlygFWiJLNSiyJjaeZ4aY+s+dWfXKRVnJ/GV+FcbldskireJuqPqZQMqG7KJanfs08nYufaYSRi2iJnIU4aHGWUKCHh7Q0lWRqYI41i1I1cX2+Ym5ttoSIdYRKV7W9u6XaSRpmY2Kul4e+roFTZp2DtYdJa71tiKCij2+rdISraFeDiXWQuqm2cZNkXJSLOI+xT7CnW5OZoXqns45lpIKvb3ZOjoJrjI5xpGeMlW98P25sg3tRXZJ/gpBwql6se45+km+jypeIkrKDsW10pKJbk2RIa/9lhYRje4ihq3CvaWircW1ek1+ckm6GcamCanuyeqF8cUdiba5fWrnAhcR2padNx642m6G7b6l/f3E6gSv/o05aYpKISpKfdl3WUVJzgW1wBbONmanDTMFxkJyehH6JX5VmqIlrU2lherF9d8i/w9pXg4likH+wnDSpq4qIoEzlVniYpMxLauLbYVU/imS9LJ5UaoOFKoSnlp2NoXNjOZxTW7Ljk33kVGFGSS+OoWF4obhMi5l8QHdRislmYy16hEs6VZi6M16Ubh6cYFZ6bZWTsGnJbc2feYl+aGV+TjCxcZdew2l7qVnIgZKcYpVvW1Aispmk4oSsoricX6K1ksF7ngFni6ZoYrtVknR2dIt3WZm0cI1chxQiqlWjjFyNcz9014RwOc+pUmN92kNaYSG4Z1ttiYdiQLttKpi+hf8n6q9Xm4+FZ3yykFfjxmkkfbqhk3BqpG+JnsfFf7BvYsyQ4pFEKWZ2dH2psp8ZTbFcW++fbm6p8c4Npi9zfrOPZ4Ndj3lTsIRjw6yF9lywkMdQa41UuHaHVpKeBqVv7rp9ZXKS53N8ZhWLLHO0hyADbp2lY0pEXZVYuV+yjWmZP4aJc4GgbYuS1rXVqzNgNblaC2ZKiTxiWAGH1jRPmoYLiAKLIpM1dTfgqaGPfFNHJJGMmUkhcU6Xa79MscCHQj4EPu8bL5aic4jcsx411kxYm8/37IhZDpxDySzzbloIkE5Zh7VhsnifVa1zpYPgHpt1bWzDh8BWipN1eZJHXXowboCPTptqh3BL83iBo5SqF1HMPqpbSXxgemp5o/+4fLduLOQimcS/amVjbIZjoV+1jJ2hzup2V3CmaGZxWW+YRpLaaFZ1aGtJpKqndIBjK1zgnIk3dWrpmWlCHoBaedCgW2uNxVF1aI02fE+Bjo5LTmqARSU2Znt60EdRu5Zcrm0zd0A855YNRlysgaWeMFxjoXmBfWoia2KJio9lkkukuGeFZ4KJaM+EZcTIdKaJGomHU5Wp/3cVVruWbYyiH4iyalNR5WxDk1hIbMluxFdCWURbG6lrql11WXt8r3JNVS2jinpHuIl2hoV8kYSv4KfDhn1ro9/A5YNmtZV0f5YxyaWrZ4ZigNTTmuB4cGqcpVh8c19cn4xM5IN6ZoGkv1Z8hodw6KwyXXmimkmImIdd36gBejFwisBlfcPKoIKlU5zIeUqQV751nJ92TXprMaanqECqY2x4k52Yr0JsdltIbHlRmXnOgJi7WSqES5jQAZtlsF6Nmr97i8hRcUSBV5aqjWllypCjfKn7fBd3TbBssHuQnnRKE6i3mkucjVtYaDGHgWJYe5hxZqR9nZdzy6ExbMBq0IODtf7NZSR4aF1ZPT3BqodnQo1ZgaaWGWG/vEGga0BNb7xIXslZiCGUu7KTlliKWY9tjGeazYiCbcAt23FLZFpOin1kV4DHSKV3c5gmbnRXYUpFnJ3UV7Goi4ASm4KPen1fXaqLZ0IyX5Urqp1AqYHSsEuQVb4fK4+fZGKihVB6UqiEoiucXrSfg4RvLsF7q4NPeCOPqJl9/1FeemK6TGytSTBaOLlrdXymMoGmfaOmtHqXcGuMV3t9amRnYYaWX5K6jsCCYsayhYwaJW6AeVW5fu7FpoXSqGSGjjOo0oGir7S6wQFxQJR0U7+cXWM7M5gynFphgIN0wbfbVFRtZXNZo6SGgIVCu2jHXNZpU1SzkolKdaF1WL6eTsctUMl0j5ghcpGcoWdsdXhnbZaUTHw6sLuBSq01bGuDPYhOk3efjD2bSoOSgpiGs0KVgTxsW5JwBGFZgihEQ2BE0mIBu5Gaz7vHUZX7e2h9orWDxVJEWXJwgthBjX6ccFxetnJJXfJvTRK2kjo2b8GZhTjPukrDgWs6k3qMgmlVGEW+jJ08d6C4pdSloISPUMJcgHR4sLyu9IadWFWAXS/DQxsBcjFBcqtQELSRg6a8kW+IR3usa1mQOoy/hm1pR51Pe7Fem3CTLqR2m5qjRI90pW2gsqRokD21mJeRk50ntllLzbLBb5Kkp6JyGHtceCijfX4pjYxkZ2lw9NiOO5G7YNAebZBwdmnTkUo9yV2+Zf2CKV1421ZWgJuUxqSWgjNhs6piQHrPcLOLdcKmr5CIpm3Ed3qihKisZYUpHWx2mKacYS9pqk93SquOeaRxdjthkDiIsGmSMW0wmxuBgLFoVU8H6FkqX8lpcq3Si4T/oaRIT5Gmao2xoauvMlCUl4Z/dG2XuJ+jUYGCV627el6uaH97LYJ2B3FiUOycpN/q3Fw6oXKm/oFsV6StWaF3nXiHIcpEP6l4p8hi/1+4IIKwuIiP2XmZkY5Wl2E7XnNNTHV2w6Qhaut3clGgEpU0MZUdYSpmljq8UrCcg2SvGoiZh5aEWTI9qZB4jKGMsbQzzy2VLw3Hi7B8fW7Yt5dFVXsjgY1pIeFmXm6sqNKFvlJIx2ZWU3iXwKiEBaPqTX0rFpT/lKadbJB70CSgd1+ezryYiqKbeka2HCvulcfP15S7mI1Tn4u+1qDwGYWgcUnC/jljrM76/GdkuUv1fm5w0Z2upU9wwWZ/dX+O1eJald02u21hkxqfycVINhJtrJpblVtmJlM1VneBr3hom25GvoCreX5vAYhDVGO3eYqTZY1rjUDeh4uOaHxsXpl4h8Z8bs51j5mLjmyCemC+ZFZgv39cScWfi3e4bY1Xia+VWaXYN4KPg1iwaI6DgXI1Xs1egkNQPVSNnDp2kneDc9qt6eqeIcCtoWGCn12CzbhyW5xRTL18dF5WRp50vHx+cG14mo9teqyzb6RSsV9BWYp/e4XEi3/IZIiIbIafFYamW6lOf5xxcWx7X7uznV6fZJ1RvHiQRcVOZnl7kW+hkKWGQKGkeahbRqpoMKKoNa9fWv+TeJFRWYabda+HioyemaZcPIR1uaGxiLlTbWD2aaeOLIdWg2c8S85kJ17LWbZkj05lHqvjw1mcT0XIe6t5o3JiMUw9La2YnN6amHqhnsySak2DsaOqa1dqUVBXsUiIbYVujnXlg8hJcnOzSHc6QDByQTNXwoS192haL6XDMND/YZ2jVqF7R3VrbYKEYj96xQ1detOBg3CydEyyakCzpKBxvGCienKsmbmWT/ydYntCdotIq2yvM5VZend0X7K2eIdmT2aRp4YqiTua3SafhrPkdzuYt9BdlaxyKa+Hs2+/sVhUmdlfumWCb+ujbUtjYYSXN2w3vz1pfreqfXO1fidYxZkZd62rfJHGSX6kmK6Tqqy3Vrwfuv9QL6SheNGImMudyZmA]==],
    b = [==[oZkMrngWndpP0IiGmrqcuB6cbZmTqmh6kAzusWm+oJv5uwjehym0kc0gudmlsIl+lRv+nngL4bjAney2h8nbjJiFo7w6hq2On9wbsrjahciWp9lR7AuEpa1xeUd0n14QbpepsSu7qXjjtAehqPfv//jCnqqRfph0qLipmUhnxViZnkodrUiiu0rblro2tZlAe7kOm36ThWvRhmnfgXefmdneqgljcBlpsKuNhuzsoDs20Rx3pNrOn36VlykCrs+MdZcwbReYgYhadqlGcZhLcYd2agd1g2b9b1daeaa7hDc6cBefckg4hvY+e9ezbbamfFcnehlPYOeof2Yyi/a0bgdsl5a6cNccaWfKfbd/iVdUeOgpZfb1cAbBiQiPavbfbKf9aVcBb1ZEXBhDfEbzV5gKcDc5dtd4cgc9eddta3a0ggeAb1Yhddg4dzhoeLf7e9fZb1gGirdChKfmb2f6fRfWeEaggXgOZ8ajdbdEZPd8dkdOdTcXdQcFgoeIhEg5efccePfYfcgFfOe7dxfPj9jTh5i1eyfPgAdtjobjcvdSgTfvfzdhdVeeboindkiZcFeTeKgUgZg5eygAgAibcReZfpfAiofMdndNkAd8fFkBkTh/f8hnjTf4gqkRffdJhdgKfNhbeEf0a+gKi6iqjpjCiaeehYfRjrbyibeFdJezhMh4iNgvh3jfiBfUjMegiFe6fvrmhhfKgKa2h+jSbtb8bUfJhGfze/h7fHf9eXiWd6kDcjdzkZdteihTdsj2e15Ik8tUP61VVwfmX4ABp5WrptHfPtc5XZH4hYZJcjUcRpTpoHUlBkPrKnYDUiQOUuKSeDlts8n5Ywhceqx6eGitgWXcX8LZXqzBIprQauYVW0tWZ3gZ8RAFbd]==] },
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
