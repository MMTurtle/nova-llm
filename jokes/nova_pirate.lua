-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the pirate persona (llm/personas/pirate.lua).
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
  { name = "Small", gen = 2, h = 128, epochs = 270, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.3,99.4,100.0,100.0,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000853753,0.000372594543},
    ss = {0.02819175,0.01958963,0.01549338,0.01644201,0.01727638,0.01243878,
     0.02400758,0.02199382,0.01897407,0.02307404,0.01735104,0.02232134,
     0.01754235,0.0163485,0.02635056,0.0228174,0.02865366,0.01488306,
     0.02687046,0.03230511,0.01642568,0.02541197,0.02420422,0.01698055,
     0.02159813,0.02225906,0.0188003,0.02638007,0.01785772,0.01894861,
     0.02239299,0.02429823,0.01446037,0.02419332,0.02581929,0.02029597,
     0.03050984,0.02131235,0.02330627,0.03137952,0.02944913,0.02157557,
     0.02527812,0.02573638,0.01890047,0.01975969,0.0193583,0.01586861,
     0.0281395,0.02155765,0.02171477,0.02380586,0.02112925,0.01608663,
     0.0252224,0.01857284,0.01828131,0.02042776,0.01711175,0.01758354,
     0.02511518,0.02751325,0.01741973,0.02181007,0.02104387,0.01984581,
     0.02000292,0.02152566,0.0175612,0.02683061,0.0178508,0.01359354,
     0.02318335,0.02157662,0.01912425,0.02703964,0.01895904,0.02225363,
     0.02100759,0.01685094,0.01949862,0.02269536,0.02422816,0.01887168,
     0.01905032,0.02099135,0.01559939,0.02929727,0.02129434,0.01858469,
     0.0163008,0.01127824,0.01625152,0.01951968,0.01333256,0.01488416,
     0.01935791,0.0220688,0.02417488,0.02105865,0.01595454,0.01652708,
     0.01995669,0.02598597,0.01456241,0.03815895,0.02109661,0.02484461,
     0.02707989,0.02055417,0.02029884,0.02963876,0.02957948,0.01699149,
     0.03306233,0.02038197,0.02485385,0.02055089,0.02038726,0.01636241,
     0.02489974,0.02327039,0.01788941,0.01701367,0.02185609,0.01282512,
     0.02051115,0.02824601,0.01610018,0.02502701,0.0273086,0.01743211,
     0.03143545,0.0251934,0.01907819,0.01721624,0.02128074,0.01764675,
     0.02361358,0.02673999,0.01321938,0.02032711,0.02981609,0.01690189,
     0.01744694,0.0186789,0.01401002,0.02267342,0.02642235,0.0137309,
     0.02852603,0.02947254,0.02068703,0.01757253,0.02288003,0.01537562,
     0.0200928,0.02135732,0.01387856,0.02090017,0.01967781,0.0121366,
     0.031535,0.02669903,0.01967803,0.03282685,0.02856797,0.01742717,
     0.02314302,0.0276822,0.01866272,0.02344325,0.0290533,0.02384967,
     0.02062749,0.03042875,0.02046394,0.02772437,0.03159419,0.02027092,
     0.02122559,0.01626432,0.01523098,0.007067008,0.01132538,0.007376329,
     0.010103,0.009032918,0.01195457,0.00769475,0.008794005,0.01141959,
     0.009350267,0.006984638,0.007196589,0.01228589,0.00988337,0.007992038,
     0.008311779,0.01046005,0.007000936,0.008273656,0.008232275,0.01032244,
     0.007160329,0.006536877,0.01094891,0.008987168,0.007803926,0.009308364,
     0.007002692,0.007768483,0.01210149,0.008611316,0.0147201,0.006935908,
     0.007268608,0.008809842,0.01418688,0.007422351,0.00912125,0.008279321,
     0.006775516,0.007592951,0.01280162,0.00885741,0.007931741,0.005662886,
     0.007626461,0.009316114,0.004265184,0.009534011,0.009142373,0.007040532,
     0.009125305,0.008971243,0.01165699,0.008091738,0.006148319,0.007580043,
     0.009598996,0.01176089,0.009171559,0.009917461,0.01089702,0.008517189,
     0.00877814,0.009738136,0.00910121,0.007876602,0.006512225,0.006633552,
     0.008665503,0.007188847,0.009611521,0.008498311,0.01116928,0.006530471,
     0.01007713,0.00869196,0.009727736,0.01068467,0.00792743,0.01062117,
     0.008143597,0.007444406,0.01018989,0.01064872,0.01033391,0.01242486,
     0.009100369,0.01209367,0.008185511,0.008098612,0.01223556,0.01219223,
     0.01196339,0.008613907,0.008613371,0.01171225,0.01035359,0.009349906,
     0.00784246,0.009676315,0.007386627,0.01052651,0.008625255,0.01329532,
     0.01198353,0.007528648,0.01430529,0.01017478,0.00978432,0.008541998,
     0.007466121,0.008070485,0.00917319,0.008857389,0.007871729,0.01370647,
     0.01262569,0.007122746,0.008617894,0.007911012,0.01240381,0.01089178,
     0.007023646,0.007961493,0.009809852,0.009368162,0.01359803,0.006232463,
     0.005701242,0.0067767,0.00500142,0.003976492,0.007539545,0.006806226,
     0.005087238,0.007423339,0.006333188,0.006636575,0.005044575,0.005631856,
     0.0059666,0.005483949,0.006045216,0.005432421,0.006328537,0.005252239,
     0.005579891,0.006475722,0.008333118,0.006277583,0.006808771,0.005212268,
     0.005561153,0.00706648,0.007192194,0.00532784,0.007408104,0.007403224,
     0.005832522,0.007439293,0.00681616,0.007902915,0.004841085,0.008428325,
     0.004636098,0.00697585,0.008483196,0.005108318,0.004216254,0.006674693,
     0.006857681,0.008514043,0.005510639,0.005612794,0.006559808,0.003791684,
     0.005714587,0.006315593,0.007656135,0.006143715,0.007516914,0.005228017,
     0.006874757,0.008168252,0.007566197,0.005581963,0.006175257,0.005494027,
     0.005451413,0.00606816,0.0070499,0.005797958,0.004382891,0.007812132,
     0.007237166,0.006650221,0.005998835,0.005585601,0.006268526,0.005783998,
     0.006508638,0.006412229,0.00565404,0.006810285,0.005633492,0.006420131,
     0.007716836,0.004401814,0.005472136,0.004752596,0.006114825,0.006510611,
     0.005591603,0.006177027,0.004256887,0.006513406,0.00587576,0.006281916,
     0.008025608,0.007160078,0.006246653,0.005127835,0.005574509,0.007675785,
     0.006390757,0.005595219,0.005627234,0.006952186,0.006247756,0.005535416,
     0.007067977,0.004451361,0.006214602,0.007128341,0.004877819,0.005496643,
     0.007113755,0.00452447,0.005725957,0.005842577,0.006155313,0.005349118,
     0.006477913,0.005617143,0.005064739,0.009813338,0.006968962,0.006448809,
     0.008290208,0.005862045,0.006324271,0.007815208,0.005903755,0.00540001,
     0.00946724,0.004534932,0.005920122,0.004927459,0.004686865,0.004538416,
     0.005411262,0.006381326,0.005104395,0.006905705,0.00536954,0.006250629,
     0.005294322,0.005587227,0.00449946,0.004574878,0.005424201,0.004406332,
     0.006060269,0.004522161,0.005838503,0.004415006,0.006394186,0.006724525,
     0.005999427,0.004405564,0.005505612,0.004309117,0.007647167,0.00552754,
     0.005173283,0.006792658,0.00508578,0.004366966,0.005208852,0.00704326,
     0.004880533,0.009408375,0.004700694,0.003894152,0.005032281,0.006021599,
     0.008403928,0.00471447,0.005915367,0.005005119,0.004204204,0.006416341,
     0.00462498,0.004982807,0.005735154,0.004390352,0.00507928,0.005214838,
     0.005541809,0.004616496,0.004441471,0.006140533,0.004580965,0.006220705,
     0.005799836,0.003865766,0.005896915,0.005040657,0.00815884,0.006345304,
     0.004382015,0.006285043,0.006048332,0.005437015,0.006951783,0.007497405,
     0.005596754,0.003588308,0.004876544,0.005279101,0.0055948,0.004904632,
     0.007113168,0.004578933,0.006231719,0.004399488,0.004946171,0.005584741,
     0.006817303,0.005704501,0.006419324,0.008130081,0.00558724,0.00741035,
     0.005184082,0.00894342,0.006064041,0.006369947,0.005125609,0.005705435,
     0.004436918,0.006194427,0.005329312,0.007546801,0.005900766,0.004945342,
     0.005073251,0.003903998,0.005856881,0.007413721,0.005525159,0.00584864,
     0.006288081,0.004960115,0.005023215,0.005382543,0.004840779,0.005280258,
     0.004641625,0.004750066,0.005408522,0.006040202,0.006764513,0.006013729,
     0.005717183,0.006130858,0.004302169,0.008219956,0.006010832,0.00453694,
     0.005084316,0.003634236,0.008696202,0.01657888,0.0244145,0.02582384,
     0.02035788,0.01997492,0.02588287,0.0260329,0.0248412,0.02172948,
     0.02108761,0.03090022,0.0319656,0.02852305,0.02997956,0.0308736,
     0.02439782,0.02238404,0.02532416,0.0221035,0.02478011,0.0276665,
     0.02509993,0.02564739,0.01914056,0.02548223,0.02073679,0.0190346,
     0.03494328,0.02067547,0.02702577,0.01440302,0.01046316,0.0256602,
     0.01696402,0.02647786,0.02797702,0.02632341,0.02575572,0.027833,
     0.02586126,0.02716125,0.03287718,0.02748963,0.02097928,0.02138092,
     0.0302206,0.02949431,0.03151501,0.03216548,0.02831449,0.02218203,
     0.02769083,0.02938905,0.02753009,0.03077751,0.02691587,0.02746664,
     0.0283867,0.02124194,0.02091572,0.02540615,},
    w = [==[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TpR9sHOMmbJjead2XqSCi1d5d6R+hHBcealXdK5kvVd1u3NhO7Ry/117sH+GU5h0VG9et3KdiF+PlG+qiT1etZN/gKaVl22ZjLSUYWZscWaHaIuxTHNTm2KTepBLhEtaeVNkYlSklmd/d36vdoVjbF+CXll+r4E9yVdEb8+JNSnkoXhYh7+Du5JDbnm5VoCpX0OTkOAwcY5BXdm3SoCUmsK3xGKJvIuHI6QoJGCypCCZJ/U8xqdgLZNyfkV0uHRV1R9el36ThblciHOVj3kB26tiOZ+JU0RZe0+CV6SIYV5WZsRphKCYWmjEMVmucT1FDXaJ2pOGd6IBVpt0IHhpiqyLWVhac46CmZh2sW6JfVR9ikuCfJ1qdraQnWO1koecc6CclaJ8g6x2yWKohFSVfXaBObOIfYJGzamEZrKSlHpAhJ58imRjbG6jesdOQGyyKFuHeleYkpekiV1vQo6PZIU25YexZYukanR2S0x2XZ6JZnSbc6WBdG+x033WlRyCeEGO6SdzaEg3JnlGrL6QnrmUbpq4Mw3HUEUshYH4ky65fldSoWJ2iiekhJ96jGmT0YteeDx3Z7ZNkZWT+p6RpoRpaKVEpI2gpUpzeGyrHHuvYFyhcFD/gtl/trm4en/GJ4DhNNiCKsioep8pZfQ2xMl+Fw2rZbJHSX1FZ1+UXoJufFeXNpWsm7+Kh3lsiUFVWX+YFH91e6q1aFtSmYB2lUNZUkaxLs9EuVrglFByZZ18Sb+ka5emkG2yZGBjdWxTgU+DNXhxVGrflEg1a01nu9xQeHWFbkm2oF1feH6yjnOIof9qm5+cmVCPZo+Fnl6KaG9QcYpWVINFjD9BhIyDmlySd3ihSnxkeEdOP7d/bUp6nIJ0iEUBOoZ1l05lWIa0bk1WckBnTsBmYXxgdTqUU3l4dXx9aY+LV01fgZ5OdXVPcLCaOXZliYFzrDx/goW2cpaXn5Vts4FRhJk2fIVlVpGQxH9MnKppnsFJRHNfM1laaXuXiWaDsDxteHKzTpnkuatpkI2Vb1X/plHhQsO4M2aVbx2cjLQZnqqW6Zoj2EbhvkSrWlLYoaJQbKI0pNpQnjMOqU6WXk9x8beCMldwhDWhKjabjlxvtnI8plNAd9RYYzHQdGbBmIZvpFo8jxvrYr5otoSMlVxbhqFVodocsYdon+dXvcGzTGA0XFiQvXqxaEyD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eXGCm0J5e16bolSfZ46cTIy0WstSdpOBdFp8fI6zh3u7oZ6gd2SRuYxxoYjYanymomVXgq66kWiznJx4Jm8Bfot3fUJZeJR/xpmDxpCDpaDCTWOYYzGcjbOJnCl2PlSst2NcV7i5azdYr6lp4ImuxiKhpJl8tquth8Z8kLCPTGO/b1q4aqV8VJ2ZlsGmdm48VWVHdV5fjY9ns3w3g0R1l0mpkP+2t3NbsnRImUN1k1xte4GOWEKeeT5fgnlwYSyPiI6SSn6Igj+KcoadeX1pTXmGd2Ncp22bU36GmMVxkjScg2KGnYeDkWdPdzBemHelPZSHnkuCj3CTdoaXcJGQpJe0XJdzb2d1aaeYWoOFfYGQk1pueAFFhGVYan9/Uo6pi4GTlVeagIGRdqCCkG53lY5zgpdxg5qHcYSjd06JjZOQR3ossHtoad6gYHymY3ildYywy2ZwgMSNhX/nZ75AurZ4lVl32oeLdpjZiWeIpW1lcuSrdpSjM2VqYryUXtBcioc5k2CdPqWrloGHjU4BJrqqSZebYoKxR3Jejoyqgpulw21hpoF2XqC6W6B2r3jKhHJ5ZSTKg0eUxsJtcHBzaVt0SkRqlYlopYmWoHtbjVtPhnhujmWNtXlthXZ8il5aZ4KNdb+MjHpraIdphod0e3Fal315k4VgcmnKdm2FpoiNiISJiHGLaWCFcIqBf0p2fG2HaXGNf6OaV5qHQXK3YH6dZo1ve3hqhZx2cHCAdnmffnOMY5JJcpFz/3tpiVuVgpRkGjeJrJk9q0fFRHw7N265hT1GXrB0MHd0farZWGFoXZe4hF5pn5VZT4RbxQGVSYIxUqmwnVC1ka50SnR7fXYjjYWmJZM/VTKNTFLSfQquo2Ryf8N+s755fWyUr6ttaTQ0Zl9Sst+RKImJX4fIoXVsjFKC/INwj2xwm4Odj26j4Dpsw1KX7ohlhJ1SR7pHgV91tVz/onaPgsxobqHjYK9KYJdRwU+eZlMqqBpxu3CNaqOIXnHNcK+WqIROnJpYamaMiKSZpxphmZmLrGhOeVz3bVeAi3hTiX5Fg2K0OYtRVZXTqp+phIbhu7c0MHNxXqPMrOCNdIdvaH+MhmSSf4yhoZg6dYaLgDyRzDC+TLM1M8cSjPSToDxzeh1mbV90hVWNsIjFi5XOg3dTeH53XjFNqlS6kGVTb5F4waaJa4dwopDAjTyJnYtMgFyVloimpppdQZGwR269uKBzylCstZi1e428R3xQaX5/Ir+Wf4G5UlxIAdx5Wkoxc7qCHWVep4DPn4xISHmCi9CUAWc5g0RBaYJngoeSflpsi5+Qd45znqdQhW+EilxHe1+QTmSehTQ8h3NIxFyKZqBjWXyJeix1fWmrkFZah8N7Y4R6wBEef5ODRKp2V3MeeohAZ2Q2T0loPmUzUomIi16TL6N8g5zFb3Zhsbx4J3umnp4efpAes46RRsJicb/bmGKscXJeQJWifVxO1YNmfYw7sbgmPU25e8BWRF14coaphu1JmkZ4gOXnwF6SYYuXRHBwW05SqGqTQWF0Wo112mmNpGIqfqJqe2pnUiTHJRuijdZiijNcCkV1biuufV6NhbFgjWr/MsKFiQUrmGgvSJAldTSPf6Jwm1Jed8KrToOUZZhTecKCRX9Psamtqmp+V37RYHh1mIlIfbDVZmZujH6SdsvIdG9/Z8Y/slQ6ic+GWlK4dU8rNZVhQLN3oMl7ZJS6fqtDh5lTV5uEUl10yK2tmVNafYhUmmdgabyZXmaiUzRxcGlHRgFHdz5uaYWVxoJnenBjolmVeqJ0caFTg8sve3camouXT3qpVYXijLqcTshMv7efmoAtSbZgX8QhcUBn+IeYe49vU4KWi6n1t6KUkf9NaWxdf4whxGlofm2DjWGTEWPtP6+iiXQbWJQfoi+ReJBlSXakndBISFGqe68cj5inKl+IwqptpGZpidtiS064Z49cXYDOk9Girkl1xHGEx14/hHz/xol1eWpdVV84WWCb8XtibDeApXq6dYF0r8BmjYZ+b0e+eFFRXIZ+qliYZzJhR6CHuKqAOLWSul1hoXkvgrOBlrJgb0q3qJKRmoBuVF2mWZaMdoekU4mAmnVXvdkJZ4ychG3JfcJZvyFsrHzPqjFhLWWMlKK5nZKJhZ9qYP9TiqV1v0ljOmplMqsxzSXebtSNZnq5g5yimMmlbXlnWbZnu0VYPYFkguCXPlHunlqDk7maiz5lXY55N4JUouiFZk6TF2+Sa5DHdcKzslpm0WmBSMzVYb80c0hktFKnzb5mSmJKi0OoedA9mzOhT5aEbGgel6GHpCOqSI50biw0T1Nu4Q6rjYEZoJ8RnxiMZ31eiZClgpzHdQGjn3RFva+0UZKMbFXBk6mYT0OscbRZpV5txK+X26Z4goZnkHGCb2dfYZM0sG1fVVrDf5y1VypBeJhWVDN8j0ZEnI0tdCiTI7WwVHl0PHrNpI47ZJx8uIJ8aYNnr3+JmKdjdWfSxbKsUv9qL4qPY6Jwl6esW3JyXGV8ncBuO1d4VnKlNzebTDLKkLNpz6akipRudHqeYsBZsaOljJBWY4RedamtdUPLkTaCaXRax7SJabnEU4B1joisg7k6lrlUv3B/ciSEgoJ7a5WtZySgbih/m3itkq5bk0uSeVABdYAgeH+I1bl0U2xnUaJIIJ6Ie5tvZIiXUGdGS20se0OJi7jmfGtvUmqhV86lTlNQYIhxaWR4tWSrkCXBqm2OYHl7qaycdsU/kXWgPw6OmrGpXMvbPG3MQpWnIcdQx0yAcKhIqYaqcnMEXoUso5+EOZlwh4WQcq5XSqGhW2D/SUhWd3BorD5Cmld3dm+FwYReVaN1im1M3YS+P0yDe0FQonJ4gbZoj3983omAkUiJkFSCnUV/s2GOhWdrX3uhN1V5fMBLNVw9SqCcYHOUfnJlTYFVj32AaVGgZYR6ZlK5ZbSXaHHJVnuAj39aeYhap5+qYkZfiGd3eYRbnoHOtFqWoDd0lIOwg4tKjFMnP6muU2l0qcZ0YY1IXoCPWkhkY4OMoKhTcFd6nFOyq8BsQlF9NCCHWE6fhY19jYPgkXO7YYlziYV5S3ABe7qTjJxVaX+OmT95q5JmnFIqmpyJT1e3UEFzh09unEW6WbaueWRmWYstWptNbV6QXFK9rAIEqXpSbWVYu9a0YblI23CGtD+4lbiNc2JDbmMyL5iqOTyctHGSWa+lgLSBjVLeK3B1cGKmnKCLYAlqbuW4RYiUakRveRp6Q4c7on3zlnheUWABT5xzTlG9nptRmnOffzN8iJifvXZYxzWFPWt7ZnhIwXpojd+wUn2pbGRgVkx7g3qXgWyujl19d6Nxt2JekmxZdnNaknhqhWqIcGimZGN/cIeRjY+FpYJTajZnUpSOgo1iaFSMqLCUt6WPj4NVl2yqY7BUUWOfaYWek4FTb1FUWb1mpWqYWruNpIyAZ3BioG1ti06NM3aSioB4nXR1bYhKomBsmI2UT3ABmYCYpX2Yx/90kV3DgqRzkq5LRmucYmd1ypRfz6OTcJBdc7sHTirCnoisoodnx3e8rnq6SF5ybYJMIziRbI4bpsbLeU2NqFF+S8wlizplYouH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ZbGBkm1zpHd5sE9qVJmNYZC5c26LsJOiXF6zWVKgRUefd3Slk5hjbXjCYl9nvozMi0xvNTx3ep+3fY6gdWjAcnhUfmRyfj15QFhUUb51o81nMf+9jV6TZpSnoEV/mzxakLkrg1WeX3exnjIucjhtaZV7lU6VwXcsKHcmfkpAsoqSVWZ20i7N5XqOZ12qg0q6VK+jggFWl396ap5sj690U6mJzK13ZKJ+oomfepBjud9nj3l2i2/AtLtULYnChcWQV3VOWYLCa4qneKY2rWGoYEx6xpajY31vgEqlmnpuQV58fHlpb3xebYmQfYCZWWlzM6Fhl5G3ZHRop3WeWnuxUW1AbY29hWmRoXWibIuNeJuWhIuKa4+Cf0VhZ3CUiF1dsFRWh5eBe3iXhGhsqo26nI4+t2TJesZ1wpdSpktWkJHAnZxcsX9agnqtYVq8kluFb1SHmLBUW0CmZo54Pm94ZQGVtpJsSVmKh5qYjI2CgqJ9kJdwp819cXSkn46PeKyHv1ttpY0dqZeKZFBccG12zKZsh3pxjfB4ytiBYmuLjYtvPD6jeUu/pjOLFivJaL2Tdyy0hbtPMJXxg6QonWhd2KGodpegaVZVqFmtj5Z+WZqUoqhrgrW9bKmTZbFdjLgil6w8cjWa2n2dTK6mnH55YFWif3lZf5OVYWiNfJ6ReCOgpLPJc//Aol0sPnQNaYZzWbL/lcRVa5F7t2JvdHuWg2RhYaCPzYhWLYpfypNu0jXY4i/AXGqVdVWO6UpTmVPCsCjM20p4h3HHaq9Pfn6PPKKGgAFBcKpnW088iWx+nnKYWYtvipBpc4h9X4ysoJRwZLGr4HNkaY+Poo64W1M6dZzEoExUJqZ4ZLsJp3F0ZHaigsOiwYHJMWV1t3dbqzNab31KqX6CdoDBtjyscLWHmHBheJV4c26V/6qZfIWHmXwxr0+YjaZWVZlcfYnMnnilVWGWjJtDeFuMoLdlomxbxHiZh4RkkHOto4N6nFK8kFeWb2N7PJ+BO86mmqJ1S5OEnZVLfrBAkseVhsOfZ6u0lXGFnkONa2aI0XJkNDx7gzShRHB9kb960OLCUEpW+Xuoo6PkW6WNgV3WQJLHMxidsp61mEZhy3angHQmt85Pfp3ZWJK0VC2JLJuBpHJGhD8xXc+XwlVkhNr/yjdoaG0wkltgfIRfk5Zte4RknyGavK+YHEEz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UGmqTKSCQYl6P6pKoI+fPoZ8WkaWIF41NHpEprmvi4a3QXrEdoeCVP+nj8nSc7a6pl6AW+KgH1+Io3/NqWxIeqhNclhOVqG+iJU/WbBny7a4lxSITGRxprF8ZoLYo6aajlyfkmWHX6+y56ZBl8V0daxRkK6jdIyJi2WRw29ZaDBOppihsZalVGqjxn5PaJtKoXJ6kzl8qM13nl10edVZZJaIhpGXkHWCa4eFU4xvopSaeZ6VQ5OWcYLCaox6iYBkrnSPqJxUaLxlZp5SmlCgoUdLRWlShalsZYzTwnNqkIVqi1RsdnxtkVWLWlttnWq3dpN6mIRcgYSBAbZ/lGiJP6E9W3yrYX9gj7h2YGEgoYt+RnNEWYCblJudqZMtZGd7GYVgqJ2/l23DfMp8l4wB24ZamEaGm3xhYZShk3pEMKGvOo5qyTqItWydh26nmFpti5whR4Kkcm+al39fms6TZinPhmBIcqRyj2acdceVqWt2Z3NllJq5iYRGtGGXmyeGnmBajHiFjqlPsHiTl2l/bImgjHmBUlmrUo5yj5+ajoxsd3DknE2beop8fIqLhXmcmXKLipKKgHRzeWGUa059XLiXZJJAlleHd1p7T42EmHqFVVSFSn2ffISXfLZ8gHeOgoJgc4O0dHKXhHNZXo6NpnB/e4x4ZkJWcX+QfnOA/36TsJV0W5+vlYV/gL+Xfa9dbUpbU6ONea+PpplrhzkYnDmzdMMxj78lgb5/xOGEYmycSWlGPv9WZYh1hzFSa6LYsmxCt35Aga+4oKlZy6OhXjaOkoWpe3Chj6aFh8qxYmpphUtsiNyDzpavXkyLXOzNO013e9tnoeVgr5SPhFCrYCS3bLSg2dt4uHp3rJhrwKSTj488V07Di2t7wnZcuFvLU3VsVHuW/4CXcLNth0m/XYisNYBkqsE+diIbMIdFbaOffS6NrqF4g4CavyWRvX9mImk3YLWxaTnDxGGR8oVJV16MY2dWcnJhfWVRaIJpqJ1aelCpQZyiMKRPMWpSlUGEPl5q57Sgk0dtS4hnVY/LpHqaJ1lVeoB6TLicWn2aZnV/u3TtlFaRDblhWFvdIjNicnaCf2RST3j6xTuYlXN3kK+RadzGXqOWuze/F5jMi3J/o4NUS4GUQkN2xpGETreLmndxb6/Xu0CA6J00jDBbrYyxwNNeUn5Lgkd3/4pTxGBMg3i9e0qDDlR+cpyPPctotJEqYWKVqpCDoGWfq4tnhlS0orykaJNnkGuqvKmnl512hMh5P351VLV/b56IeGxt1HB+kXuZYOKViGNRn66dYotfboRimHZRfms7kXuEMphfe21OiJVsdViNO2BxdXKAnH+GiGyOTwGUjHa3cpLQgV6QiMRBaHh+CluMRpB+aTpcTXqaeVVihn9Xz2RwcLqKTK9SRWlZYcVVnDueOUdkhYiHbFCIdZuncJCafqHDV4EBqnRfj9NEK5pufcaeXj+j5YiLR7R/rV2Whckja5yPk7l+omXyd8KAII2J0aujpIODrFBrnpepsmOXpWSRm1F6Pj3QDis7TavPppRqaVuDIJfMQ5xvbbtionNMemqwV4dwdJCjkmmNcZ6SvEqsilabToqroo6mfbN7eliXfGh9MLx1aIWvbj6ONFt3OpmVq2Uoj15qfHlzhHWVeG3Re01xaXZxYnV4To2EtlcqgcSfr2NyoIeSYoeFs3pojLA9k0SPuoj/d2ema0/VqE2AcdGelqwBbcBPRSiJuxFch66QkIiXabxrYf15n7Gqk8aVzb9xQKezlbNyr6BwP5ORjVdxzEiJs3VmY9drhqpUtpaYiW6ockJtsjdvnKlIadZec9dgZEC5qJdvkGusWFSfup18cqWE4ZkacHiZYqqKaKPnoiVfoWhk2Z1aiFCcg9KdwNedOJDDaqdIdUllI2yDJodYN8t6OZ27umC2zVs4jFLAN1eSWBTBZnS7YV1NUZRpXmBDiK5sbYPXaGfGXq1zXYtA3jy3gZt8cY3Q/dU6x2aSUmtE3HRiz3RQgIkYlpigUPQi/5hwd45XdMJn5VyhoViLWDyhmWPToz5h0H+TSW7aO454RyV7ryxyu2BHcqyINn5tj0uSd6aRhlhtlWHwkY65Z3l+e4G2dKCShk+kZkhbW/l+V8GPgoOsTkKfpOyrz44BcEFIR8g2lkyRczOqtzqcuXWHrH+gfnWqUIxuxaGdvm5SmstuTJC+pVjWqaKDwRmCiyGrmZpUZZyYZ3qJlq2WhmxVOJ+NYVaxzYa0x5cvend0lbmaUoCsjZF1lZZ5ZWOPhMp2g6lYlLs0Q8WLjgF7iFdnfXJvKMm/hXqLjZNZc0hkTDxml51dcHF8aVB4aHOLc1hyXYCAmotdnI5uf0xpioadn8E6rK17dIePbHFdcnrgaJ+HjlaJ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O6Ndg32CKX+XR71Om13DOINIVHQBgHSypmiCVkWQd4ZnXoyykYJNf/17nqeg1npmvdaidI+VV4p3jyFzeZ6uSX9bRJlIboWNQVNub7jQS0aCmXarjLuCpl7jj7RtzIKPeXmAiZVYX0uOv36Nl5GAqGV1z3yPSYwBcJ+FfYhBosXHmGzUgJuRqnOTundcpq55tHwx9aGHyGaFz180mnhshblLbnTDjJZneEw94VpvnaWuR2qdkjxcczqiaF14ZptIr3s8fk1rqHh2jV1bPoWQWW3VqbJ2UbiOqGVnONRfk+x6ZZGDon+Lw4La3WySir5CfCL/OKGrPXiIS9RmV4hUQMTVSqqq13rJvoO1r1htu4VzY5jWbYuMlmSYkz7gimeCUDxJTqMWXc/8MIDVZ3jFQqmBl2PBhAuZV595dY+8RKNy0tDUZVRsupNuJaaIr35MXrsrmJWRl7+EV1gglMiuknRdQkV2uafbgpCvVnl2nJdkUII7soZOSYyEeIPY5Kada5CEgkitkN+TeZGfsXGPl/94Y7i2U5iMN7BcSIhxCW12U1c0m2hYmbw/UcaSjUtfqmbCm1+Jh4RCcdR/WKd9pfltf1xlm1Vsd51ro7SWLy+Kj5OujS5qlIdchHWSaoZpbpl1WY5GZ3bgkaGKSIK3ZZ9rvqHmkm8fkk2Hsamtq7eynkptPuHJeX9SsXWY5ZzllMSUWv9DipN9fkKTaOZbc3JLd2C3nW5tWUmJdoWOf5zq2pSKSsRQSZ6gZNUuaE15wMFjkMSWqGmxn1B2vX1EUWiLRZlLZWjA1YtwnbmQ/5qwfdUgSyl45D6GkDrCh7eKY4vXX6SBZk/JiX1OZn84ghSmXt9UpKDe6YFiVoat4dtqwH7atjuBilZBAYR4wj+Bh12FUsotcq64Mmzcp0N6VcB+b0Bpmk2FdHWihIbYiod0dD9eX1hDaUK6ywgoZnNCjbxbcD+MXJBw1W+pcoyaUcFci2J4u2jgdVdrWEVoU2NGrPJ4qcFme8M9pbF93z2ff0uMys1Zj6BnHpNPnKCMXO9yp6KLRqlFXnVTWYGmbI7/eU6c+nRrhn5rTNJvuXRnb552W3pUGhxvvSArcJSBoHKyk4F6hxd2dmSkP0WmgSyIjEGHekuan7B4PZdjglyFi2ekI9K7fdNihi5rg41iiVWcwriYetpaf1+nkVafUWeOa2R9e4MGbqLVTbJEcl1Wnqlea3+XeoxYdLeRUJbZZ5WLUWeeOpd9S6iZZzJsmHeIop5+i6himHabepFQZDSCdkaAV2aRZY6cb3lFWTJLk66RmWtCXGtvnI2ugJOBf6BsrlWPm49zpAF/pHZ2fXDDklebXp1zWCZGQslxoZ57r4hZRn5Rjk/DaYe9bpNSkkLQn9WQcEGhV6GmmRpjq49Kc6JgkbDUqmeMMJzJQQGNb5Olq0ydcEZnYF99eniseZl/PHVKhZNMO1zTXk5wT2AoYr6Kl7c5f2+WsZh7onOvmYZLVXJRgIepg3ZtGoNTi2V6TMZpsIpbDWFqWWqeq2unipNyZ4aOYq90jJu0epvJb3uOe6uIi35TOMx/AZiJZIV2M2Fktqd9doCCleuConc/Y1XdX1ttKHJKvZ1ziFpReo6HlXtOSIVgm6J6XmBEXjlpoHJdl7amu5RebGLJks6izh5yU4ukhYxqwrpRmHuDQ49nql92t35WjryOxZNwong8/3SJjnOa3LJseWd93olUyCBlfriDjnZ2YlecjtCAtFBUejSYOX6HT3Vsr1NfcDqLorZ8WnSDiByWE3CLditTla92oY5OXZ1tUh6QGoB+U6WqyK69W7eZhrV9T4h5cY+bQ0Z8i5MO3L44VnmrlWR7kpioeHtwSIzEa05aunVMrXRxlIeJl777aYFFh5Fck7PMSoLrkT6lvqaVMli1YER5cZM9ZHlZdtNBcIuVdEVxV4OBbm2sSVM4YculfZ+wYat2gU5Mhq6mU2RplbGBhKl+i1N+moYer2tIdoIEhHROv4aQvHL6kib/qD6KRnKY7of3Oae+zZNSSYGRuLyIMT9eW9VzX4aoOX1Zn4SsmIaOVbt/55mcdbCeU/+Wl5SdfISGRnpksHtgeeBodZi7ojkNtaG8KKOejmWfn6NqENNAjs03hXRBfVZghNdVsmp4jT1dlFy7R46XeZ19VZOeeYLbiUVwLYV8tKdhQrAy1FKLZ8RxgmpSeoZYo6NEfGpOkXSGT06HgmGaiK1lxqVrq2+wfE66X2B6kn1oZn1ygUlqe5Nu7Yeca2GCgsGaZ65gfFqFcKAkX4BUuTJXXl3Mh7Cli257nR9igH2xg4mSxHuKZIZ6vaxHbpSUpJCSgsn/eGa6yNeTb5KgXH3WaVdXfmU1dUKjUKx8a0N3hnprpK5gplehY4GWk2j/X3xsZXm/jXWudslnnIdyu3N4WCidhERneGKvZb2hYJSFrYawenp0g4d9a5lhbmORZqZbkGxHZW+3oFNHknpto4isSZSYfpx6gKBTlmx3qoq/gWxWYI+ekqiRm8iDnnucdJyic3mlrbutgI+tdpZMX3KbXm2qjVeYhKRphHfMlbfKgkVpjWOKorlsQoNlSaOrf75wdMi6T4lGe07AmoFhobtnZ6t9b3a0l3RdVY9/FHqcmWafioNQu5JZdJZ+hEo3kbpia2+4fmCHVoieen+Hh6iRUbR2aqj/um7XjJS7hZuLj1Q4dY2lemmEmXeCtWIvKZyLb9H/uKOSuqewjIN+vnlYnV5sZJGdslSemq81hUtKenOIvXmPoZljhUaTVnSIcLFWqmW6pF47gaBBVtU/d2+Yg2tqtmWMgIyVe2ppkkFzS1xtan2YXIrdfsBMhHuDW2uSeatImayefXxfqYVuz2pGukFxwaJ71I33evBjlAjJWK3D3J+Ok2SPKAnGmU66vSqhS5LWtTKRc5dqp4aHtIJzbQ7eNSCdxYlBXKFvZ9awipi1gEdTlr+EeZxgckWMKmcsgoM/zaW4wYxjf1eaU2HGdoqbfT+OSoyhwISHcI67YW9GjYmG919L5nk0dSTqfsqrAb5ef6JxkNR9cpNgQaqnhIqrqZCSe4JLYJ3Oxa6VhaJ4uLIMeqmffGqEb8Z9YqR1kIiaYYGTZjxq0Jtvib8LmNiFIFxRgrenXHKDM36fxW9+gnw716GSaZB1uosYf7lEmICOa1FjrpKgTDa9tsahgHGUc36/p47/KXOYeKuvcoGdmV6mXqtbrKdrvi+Vg356e5PQVL9wc0esh6RvyWtMfo5z4NhYwXBnpX9EnZBOinhZspgBl15zG2O+ZHmqe3iJj46bmm9wjaV5cJYbW0mWZEqXZzJzxqp3dJB5XIJtvlmPdal9YniNhYaALo+0Pjd2eKNMZIagY8KTmM2BzU9lbGhwjIEisJPKqm1xLjqnUHdpxnJnxJuHZHlzfEm2sXWq2pNp0lvc4nrFW5J1qeaWLVThnol3nBk6RbSLQHORpU7U1IxvMatwuT+UNTiAW6x1Wzp5AXB4jlGUXJCBiX5TfqF8aKAPdapynG9lhL2kgn14clx0mYmagGdnZkWQYGekYWFSaj91UtlkVFBBY2miXV+9rYqvuKZYoLKThtmUsYiPka+Ri5jPxIyIbJRhhndxdDuUOrKeJ49cpXBbkaVBddiNcmSPhXKg3l9sRYWHn7gydllVktqJhXXGgGyTqIhvkIdmhixhd3owby3lnYpaJbB7SGa4uxaxAeCkb6OCbYg7uqSCk26MTWuScoSsgGp/bZOfolE7w5J8I0+QGFyRU0ltlUFgnW+DIaW5natNdrd2YnS2tYc+cp5ghGOPUmq0eXKrzySApI97ks93hXp1AZPigU1uMqZ4wa19cd8oeb5NKZV2iZRBw8J2U5ltbaF7WD5NeGGek2ylp0RDO4+ClsGgmKRlqVPAJ5mPZjSegYJqsaAPknh6Sbh8TTOltlN4aX+zq7fNc0Dlf0SqlDpzCSSTlBp2ySt3UsZslp0cQInvlz5qm42ImY9psQaxOIY4mDa90qmqoXqxlbU6VWF+Ta6C+pBhjM+niQGdWoeTfqUIe4LllXNAZhy+om2jgK2VFmSClmFuNoJUu4d7a1DPb5O5cYlNQEFmmmh4k7WrcGM0UWOOpIouQ70jYoRpfE6Dc4m3Rm1R0Ik9w7+oZsKcL4n9ewGfbY9ZiHUgcY80Yft4KFSWTnmqZ8KSODSInq5/YHzMv02UlKZs0YajrWZmWUnMl5VZx3ulZIOwha2WdzZdnHx9lbZutJiBlFFkioBdh6FuSpaCo19+b4uhk08um5GueX+FineFoliBwHqSYE6On41PlnCXaIuyQpGLsyxxl26KpgFRbNt1b5iMY4yNcG+PwZl7kp5uems+slweo0GJcstFSWy1fLiGc5KYnHp+j6VyYoKFOI1RYkRO2HWZeFl5uMSFq1zliYd2WkyQo5syvoFDrI68cZeGnZmcjo2wTWrDWHPgyvNkl7yHuU1ddD5+S1/ap2GTjuO4rX5umkvOwqbjAXyYgLJb40Z2KNHMh3ezZLCFt56PeFCTq3LgnatNQT8jgI9dlzqpmo+5ksE4my5sqKSAZkKyhoqVhqyvfIe1l4tvUbpt0K1iZWeUUm2An1GWbIhoWHqOhcV9XMaKb9yDhnuZd69vMJmajE5pnp6HeNqNS5p6rnxkkouJipa4pLI9p4amSkiJaYNVbIt9kpN2ZL1idIBIfDiOc1Fip6yNZWiljCSFfJK1bcN+lZ+5AY+goKl7XIS5f+S6oYZngqo3SnJGwJWpvWCZbmdgcJmDf4aNlE56eaKh/6aFV2xPpXGZzLN3mbdQh6yXgl1mlKAlnnhem3TGXmp4anZ2yCOUenZnZa0jpWwxK1yJZFChqVhqkpZ4eEVCbnxQi3FleaRygpy2m49ZdcKJVIiHVoGZU5SMQ0xlflBvp22Ph3WIVq142XKBg1aZkV1xRHKJq2tgiYOqZGB1j8OTcGLAm6CkuXOwwsFslXmwk+5dVpJLph3EJ8CqY6mpNGLJaFv/h3EYVc/jkotQSBFXNka3l4NCQMibjWWSNLw4Wm+5KmWJu0SIZc9oVUuRmqe0XoeboYOdwoNIgYuIbq26jGWNgam8gIenmK51mplqb4Z8bbNmqI1crp15epOxlYF1QKOYe6Vog7aMdpqrWqZ6mmJaTJlrTkOQeYt3o6I+rYtni+6leG1Af4ihioWQgodnlpSyerV8k/9uf3RWjj5khrOHgIKrh09upWGHZ31igrikiFuuqmvFkmupckmQlXaRpJGD5lxvZGUi64GAcX9mOVKYW455TXpYmKFtJYNdx2M2kk1sjK2Of62X76Qci59ZQwslwXt9XpNXRoDQUa62wjTYrpN0rGG+rMYoFp1pToTsGKE+kUV2i4ht5HyPOl0uro4xX1t2Zo+ojpJ+YW6RX2VSYMWl1rKIf6lKnKGr/554b4Jjh6WomXtrI6m9ZSa3XW56uf+LndGOe5p9pq2q032LZ3yth7Cpr0+zqom+aFaPZWSndFm/a1Biu8ZTk4inR9KXllZvSG69vHZkanmdxIaCknHYdJGvdXx/gFZwjmeTZI+ZeqRIpdZYxnRlsq3NbXF8TGldfmePRU+yjYbFkpSTV2diN6P6HtF4jGZVMZleoI1o/3yK3q5UNbmDlaxodl/KlXaZgNFyeWuAeN+DkNBDinB+UmlhZnFsw4eFrHuRd6y9raJhfrKJfpmTIYllg0E8hNOAv6WFlH1glG9RnpBdeHxehT+Cr6qxsJHCf3lZj4y3PXuSgj6RZn/OYs13i7BlfKPnea9dllByOUs2oRAYpH6UlYuQf2ypc3GvxKJqrkVYij+cmnXaq2SHs3QBg3g6pCpkvJWNLYOVcNDTm3l3s7CYZmVqnVBcLmUgRjKpoYFNuntihYVtK4OqTRiMq1NGmLZPaJuJ6M5hKG+XqERPjpOFgaO4drBtemYgzcm35l+OoIEWh5CVaJZwkWU/d8xDd5alZMayhqpEof9dt3VWK81spHy1U9qDnHaoIIeXmcZbc4CvWpIRpIANyph2BFuPg2GIlstQT1F6V1lfl4RpUmBtcHyXsH83mpKte1BivHGZqIdbfa+Mea5h2m69g0siY3nZj19aj2ByijTchZpYVWlNZJOpQ3PVtP9cWYyXdaNGYYWmzDxfrU5sB5xgXZtwj4ebmZRxLmNHjOOIcGiJWGurheFcd2UqmYZ+iOt2J5euU6lFb46oTIdpcYmXZqY5jHIsbnqSlKJxXm+XrW9zhjprlpl+oFqGSlq1cldrTzymcR6CkWgleat9cHWPuXCHrHdYbrSH4qG0c5oBcE9o7m+mja13PKFKaFqdnK6byF6nd6RczZscZZ9fYZF0hJEClYo8pVmOhFqvbli6jl9kll5pbK6sjq+DcCM9ZZ3Bt6+Rp32kW6F3aGh4JDSQsX5gmV9lQG1xUt14h5bMa2yEM49LjLB3ipwnXHOYyXR/c1h4kIgwVHlnsXh9pYhyn5mUTI3fdFAyi1+gXltpU68jYT03e5M/q3iRpH5YY0uVzHuHXZ0bV4ucihePnWpum2pMlZBi/5diPpGp2luSZkyOa3hseRRUdnKnm5G9pIheg0aQbX29k12mXXGVXAU7smF5bXZ8VVtjZ5s8ZXx8S4GDtZ6Bgm1tTsCXSJlVbqp2roCae3iRZHZ1rYWuZ86TRoykZ3x0jMBTuKxjkX10qHWGGpmkd5Wve4Jqv6SYaHx6nNOOY59oruSPTLJOR41wVZ1qfoleeHCKN21sjm2SiodscIqFaWjFsMCGT4xrhVljkUxvgXCoqa+kVHuTmJaolaIBs5Kdq5lRpj1vfIAmkm9nvox+XWF4qnB5i4qOkkVbrj52cak//3V+TnZ3hFBZqotGdlWEhZuFnVKvXkq0ZkySsaFobl6uU312chgkX1Kjka8zjF6fQr5mpFk8oZy4fWx4i4VWTWmNdXhvTrmknj5ngKByv5iDkN9EjpGJvzmVn49ZZnJ9OqBGoHlEgriVjZWqZH+DWn1SdISyhYxzr6F1lGRVYp2Vl3V2nYRK2YmBakJxV4VkjaOUmgGDq0SXt303S1tzjmFxZYnJkZuLeUyFZX18wJFnYKWwmpyAf4XBfYWJXjibhVChaGiFcVxmqXlwsZt3lGtzRHVln8pIZzuJqbpPdapOuJh+YcKC/4iMTv+YoJeBZiZ1eJ67dV11d7NsTHRcpG6amGRZvnGbakBlc3EuOYuDa2KJV3hMkUeMdlhGmPGIgaqHSk+IbZeVkkBuknlqUbCTjGc9hWOycXWmjB4/dZuSQI1pdnJOnIuSeliBLHyncsNEerdulFNtYJ+biJZcfY5E3MbQ3XMrZHVtocbJMnCrkjCjcGemgFl3xoV40lWOcIx5pqpOXapokAEGgE92rX6kltXZg9afDXF34pmdlU6il5p5anI0hGOrf8p93XOEWk5Re266SlUHekCYkNVUalm7Lrakqlt0snQo3Zd9tj51fOsrclFKdEmfBKR9S6p5j3ehdHidnlbBhD5nR6Cgb4hXYJGOZZ2AmliabqyhgJ+IV5SQhzVnmH1+o0+te0hkRmx4kY5Ion9sO2qEynylYVBolmGKZD1HeGuLnn14rIGBkGVwiVB0g1K8ibiR/4VFbYZ5bo9oaJyOvcCFa4F5q065pnyfqopkPLB1Xi5xy1VxaLohS29aPqY9SD/boE1lToiIn2hTRf+GskV+toh7uoeEPZpLZZmbcZNYrp2hXL9nPXde9kp4udNrfZGmdU89W5jSro+VUnY8pCY8h4nNmWdzarxdI2V4TFw8eHm3mSBnoneWZc9+tJtEU1FCarN21neAXeirZ9aInKh3dUpnh5uvQ5t/b5c3moKJU2x0XHxcfnyP0Z2Ldllekp1nx116R4VnalN2P2h5wUaWfm97aP+lqlECs8lvScRyRGOUiXBtTltHtpyWxFd8dJuZeGh3dna+rS+YkY2Ao3uDh36NbWd8j1yfqiCBarJsUY6Ka1Z1iDukgr10c3ppS8kiy1yCPGysm6XAi0tknpiSfap4c5rCUpgmcqBvbl+xj49qtXuk2YqRioBDbmZ0n6qLsW2yOmh9hpODhMHWAR2AVFiJNrWOdau7TqeEhpCQX2N3R32USGM8d5xPabKZaFEMcwF9hrWIoKGQoIWfd8eNv2NQxptbJjpjh13Bn4lnf5yKaz+oltZonZhtbHBLl8197pHOgFxtnFZzcMotgoC+qKytkY6UQJueVtF1hXglQWd4XLaihY1UkjqLW3URVLdYfn1NfShleuMWRjWS2kBzjol9eFCDI1BZdSI3q4hWTqFDAT6+tXHRfW+TjoWoXFTGvLjAoXLRec9nSKurbFg3aZSUc3IsiHqCq6tYfpWixrnkpLWfvadVaa+ZpaSRlVqSb6xR0IfM5LxsypinulNVfDhcdFuHXV7CVJd+dkmxnEGqWmRxm4ImN2pQX01dJohth3CKeZCOTFmCvmlfw4B7aZuPXHK5iLWZVm2f03MgSpZQvXqZnauttJhDqv9sfoh4fYyDgXpQg5ONjXiPemVndoiPdXpcsW95eFF0cmlohntqZXdxYLpkjYSKZ41smJiGcLF6fXWHWByGZ2aRmIwBcXd8pXxCZVOYg3acYI6LWJJZZmZjmnZnc316hrmCkYlvyGTDq3h2iHKHbWyIgoJ2n4Zrc2d4aYWEbZBweKCHk31Unjt1eoJMZnJSLsF0dWtyZ8GCY32lcWe3dFN0oo1wLXiEwYOKjKG6oIg+Z4qVtoSnDUCCYm9ElJJRhsiwoJB7f2hij5tti2R5tpVeg2F2vIdGmlOw6EBUcSypAX1+q3J2fF/oqoaheWV1eH84lOOHcqGHRJWkfD6Rf3uBW3plaIWRMHqlZGqjR/92RqCPrnWrVJWPo0+drGZPu8iufaFjcbI8lG4or4JWlmdmgnpwd4IgNCmhJbCKYK2PtUwwcIJ5c4WWcG/Xk2x6YIdVl4uvea8y0r+5vJZseoBI4WOJfme5hl4zqJbb4o+ajzlkP0hrW3eDki10fWkthqSln4qfc8Waaq5BPo18mKN3wpZppz95XpJ9TLuosf+Lh1WvxKaBX2W2V6hgk0s3hpFltlaGXLWgqJBDraN+lmGuv4yMqlY7n0SEcpl3kTB9eH2gbX9mLVyEkmtja1hqkCJuZpVbfIp0RFByYVGOsm5xxXKAjyBk55eme2qNkZ00LYKtjW+4YptwYGBfU5Vsj7N6MWVuGTiPsORzZzy+l6DuNqeFnqGFiY/1O3TBXFzA/0JCeIFJGbwV01NpunO0TlJHhJZjkSVLv6xcz2q+tP4XbXiBUaWsWoJ0mYtXxExvN2l9sjxVUJxybj6bo0/Oqngud3uBZpRZwIxpX3uyYmd8kHHB2HtDnIx5X4C3gSudeF6RazClmSOojDN/pYphUr11dZVcZoKq4HgKMx2rCpBkwPDHgFNfToPJSbddd1qJjZJn3j8+2W6Rv4SyL6uF7CITnbFdt0Zd5m1HY2kBkGg7q8BjybmrYWo/NntD7kJ6gLxYeaFxYjiCgB7mNfkyW3RSboqGlZ1tpI2ILHXIjHVjg0aBf3CYIFktvIFQbTmSdYnCin5cXEvMmWGyo2G+d3Wbeq99Zoj/j1yaPmCUarKDhXCddXONfJ2DjUCFj46pPXiMU6ShvZNValN9ZmWMl11upEdob5ppb52GoYV9vlJ0cGhsg5F6c5Fip21jk36AonJrb61LotGjLVGDrc+6eFGVnFphimiudVB/bJisb4idJryRZQzXT6eDmZmUaKxBlKFklqSVYWu1VRSgd2ZwlYU9o7eKd6Gcy6OuiKApZVMoe4Stwl5c/2eEaGKetjCAC4OWWlNWi195v+CKJkfDorpeo0fWllGYWIv0X511M2ahVW4mpn7QgIZ/lqDaiWtmsZ4hgpSpktJqje9gWOSykF6zsG1ie1qGkrptbGCKqmrJyHLaaF9mld6Fk2xrW0Rn/5NWrnzPPpGUZILQFqBvWSODx2qG0ZxFlgGmuIWUT5khy4V/praCg8qgKaqYcMlzaRql9WuIeFaCWjFrW2aRnV2Z75MdpZxCe36fTrChnYLMgoNmn6legp2GX5CeX3mPonVffqQBmHurop+wjH6eq21LgF6PkGOydmJUvJ+ehICIfTyognSfi0tmbIGrhbN8mI8zk5lpb4aZoGU+vyVPfXCdoGqNiF9Ro76EkJiuhYmYcseEul54gYTHoI+bzVahrnqAIH5ih1tMb5ZbcYeGdYqImIJgfaOHul2fVOLRSFqCpZa/bbdxlyeoiUVlrpRrzp1qw3mZyomColB7fXp+gIFhc0qbnmxim4IYhYRmoHABTnDZRWdJb4lPiou3rWyJkESLpDmpYluWtJFkvZFgQHqmamltYFiJdmF1hp6tmVCvxahoqpjHmHmAhX99bnh9N3p8jzx0bldtoUF8XF4+eJKgfHxqhNh8salmpph4gYdtiG56uqqOXz+CZzqnkqatTpOJi3S1hUE5J1prYHRzYZFkjv9kJ6ViX19vsbJTdJyEaT5rkbZwOzpChHxmRnDKQKCGTSaLnEVeZ0xLUbtIc2SKk2BKu7BRTGGNVi4FQ0ZaPIupgqupk8qVD1y3tyt23jR5F1pQYg+tgVrPgXym4LhHRrekUqyBd2tLOYOPi22SkmigkEHNtNHGnLN/5jxgAYhlfKWykWuUpW9wuqF9Vz2MsoJ4yzZ+jqCOOE2gxNSy0gxvooKAhZanlqeQpnGdlyxxjFATaZstp4uZULy+clFtmmtMhniYtmmOs0CpOnFkqyIeTWiknqNEx4zth2IQC72LfFt/kHT0Rl5VpVBs0lSB7pSJLkJJZYCzd21hRVl1u2aUljan23qCrQFrBJdsdX1zPYa9k5qtuVGFnaOlnKxSTFiMgKOkW4RZmqORW5qMjENyMGt5T4xitoSFioe8iodbo4VfeoBqfJiXuHd7fo5vqyKVo494ipJieC6QUKy2uZfAkX5QVG/Gu7WgNVicliVUlv86ykXklmO7urWZkXLd3zpURErSfluvRDxFdqhKZpGYcm2dMY1JXcZkbiOWhlkxXXLTSJSM+HuHn5u9fsK4hoY5XEekNVBdeamIr5V9NmhZnmUdWml9rrBbrs91aK2hMXUuuMeDAW+bwbaCFp9ziMeBn5Gyo4GeSX25vJyy1XdVz6kxW37Mhy6jlW6IcYeEXCmWJ2aZa9+MYOtwtWWS1aKZpXy3jbOkV1OfXmKLrIN3bttsbmBUhaFRfGFWQ5GU+pWhYpxwW2VYhEzHVHSQfJOpqbCQaag+drd4WmlHiJxodF1MQUNfyH+leIY9fsqXoVFFiUSseZEmi+KgeYF5oc/DoJpcdo5vglxrWl+IUXB4pofAo1t7kDO2hIlnRV1sg1JdYYn/hG6XYWh2c4GFn3dkglBffEOYc4CFZTafY6FifXF4hMKjyuVbgUykTlZZhrY7t46wXlVckp9UwKtmbVnswl7EWJEmi0BjgGGW2nGAnKh2Xxu88o1wklrWtXCBhJUjh3CIOnCctsVycsRycvItOKlauaqgem/BkVJJlyuaOf/OsWaSMJNYuGC3pE59usyDZK1/a21OiGSQaEzMkKh1VLhfi6c/dIx6ZnleqVNpY6zMn7iXj2eVbF+YS4eShXuNe3COba6G/5VwoZWLfGB/iHl2oGlKo26MkYOsmVKxpeLCua96iI1fdbBizK6vO6jajHSKSndORs97kJNwWNOTekNfKoVse1pWb25TrL9AS53RsGSmjZZ3ckRmgSRieW9SLbl3QYFYR4edusOOcGJwZ06cgVFWpUHMkEFVkZHHW5NwifmFldD/oWh7PWY5caI9a59Sm6jIs2uNm1ESUpxyX8RugnaXx01wt4aUbTJI0IwIZpO1mY6VMa5Kl3N7m1GiWZW1sX81cldJhlPpgWWka72EXGoXkItMXmpdj3GRfaJ0drashI2snW2jWYGEv3ifampYfamH0XbLqcR2qZxiaIp1RIFjlYlgfHlyopCfmYu1cXehkHKOdHpsU2md/1mBbq5XqJVljoFiYZ2ShX63c2axeG+nb3NWRaU6wnpsZpBDknKhhE2FjoJ0cHxkbV9WtNhoo0OJfotOvHJ/uJVjYQmDOmJxsIGrqqKxl1iZAbluLMSJa2SBX51XU39loqdQUnBWf8tUXHSDkw97fOaGVY99xF9BJnKYldypmHZ4mCSin4VLfNxOv3+3NFitr2K1QpxVaJpvba2yki5VZ2aUNaZoaWOFxXJnZ4umk2pIqoZSLGGQiaNNFV0zapNRnrKhpmuBa5xgdldxYHXOmtaOoI5r/25zhJqcmZO5Q6qsuLOUjsBbpHZEon+IOHCWy3h+o6hng3S6kV6fgLGBlZWlh5WMMI2qgYqDm4TLPKaTeTuLfmtne3t+uW+Rhpl0WWlnampgjFRQcGWfpZt7wSiFgGKUbFKCZlJXjbaYi4mcQaxgSUq6SWor1XWxJoSUomHAi2sURUiiVnpblNZNZMQlgiw/wVBKTTLEbfJcnXFsYGZAmYibZkZhsnqNH3NOs0+xcYSObDvUo6BbVFlJdY4rpz8zxHpQgoJPr6Q9MtynhYvIUH6tkGpGOuRfclBpkKf/ZI12Z8Y6ezSfurFivaBoh4fSoaJjg4plcYKYnJhZYZNliQF/iXp/cWilg2mAk1iTloOsS2FcfJ6YWud2U8xjceCPdbTRh3yIcy5bZk6NY1qNVW5hmoOed5d3cYqyRkSlX5V5ml2we9SygnSjgZBeg56gbKl+cJtSnEZr0n9WiCxCZ2OmIZdaOni4njCfh2dgP35cg3PAMxBQtnm5p8+ll+9ttbLaQVNeTa1nPTX/tnmbSzW0nnW5ep+OWaCvpW7GjqtSdyE5nT6mdK7AUYVKQ35P3VuAu5NrZsyYjrKlRSMukFxdVBivGplSRoJOORotUspTmtWDqVlsx17Lc4ldeEfsl1w7UYYXm3uPE3OOYoVhnDNoobnSjwFsubtCbrwqvL0eSku6L4TRSauuhtUXdHshUahGmU+YUYRil7BSwUgvU4qTQ6F5wHV3V3tHlTi3Z4C3eHCfeIqFhFZpn5WtqmWXimtKXku/S9y4wKjqfFBqgHA1smqZ1JJZJnUpvMxlWzfDMnN7bvPAVTxQi0pUbpRffz6LQWWJiYnBTY6Gc1+trZLel6aEcHt+sHh9ZaaOiaOYeHSWf3OwbLKrW46cf2aoZ7pigld9aYNfeH9wzaVgkYOXcG6cno6ju3dc1yZgcxt8omw+aLB/aGZEAZZxe394ekV6qKd0r3maJ5FRV3yScITGe1DTXk1RQkJygnSQo71nY66aomyiMqNXYoCfJzleaHptPauhRrlraYzHjt6GQs+TlGphjm1wpJy6jLGobJuuo210jHiHcZBb0KNbN6SBd42IN59nhUyGw2P/vJyPg51uvrZqmalkiJi5Y5dZYpxRwbyudseHZ221nFN6cop8f1RLXql9P+V8iVhlo334idBoi6afRkXJ0oIBohO+kEekYjNYfHKbUHNLeFN1ZbVweNBTqKF2hlxYXF46JIekwrijvLGMa6ijunyc3XXCWlt5sY11Tpx1kFCKT8uEcWhxbEHcNYeEf54JsXOX2JTGqHd0K8t5mp95dH2fjZheQS58tkRifptBnUN7gVuqfodwsm13O5qBSkx7a3mTPXeKS3NlZ7aJbZPVjYhhha6qsVBBNUthZoRqkqtTe2BzojLOk6+WhmuMhWppoFqwYFl/eJKKmpmccm2jY1xfeFOHRlbDgKyvlG+Tbcp+XJSahbiajJyYoLWpZrqMsjJ3f5lpeMpA/3SbWmDNYJl1aU53s5ZldKukk5NKpKVMAYBank2dcc9onWRfdWVkjYepkHNqprqKrol3VoiH1GZvcJF4LoWBlreciXOZsHOtnceie3CAp3vKoq5sY1h4vYqHmDeGlYqXx3qwX6+3XH5udW4vUox2aFOvcVR2g3F/jmGaiH2OXIw6eqqPd29tgm+Qd5Rt1T6UaoWCfb2Gky51trhuAVmMf0V0pGh4gFqWPF2yXb+AsFtuL7hza0Ske3I+GYeJQqLOPpStb1dZZmK3dEVpW5Cpf19smpK5fVotcIxyunJdkW+HVJd+dY5hf12wm25/Z+VHuH6dfXdrb7SKTF9hZHyCYn99iM5siSWJt4lqaku7tMKAnKFWfUqQsGeGlYtyjapoaXR5UMxNs8ByrJ/MaaCDj3aK5EJzdlp6slhcicM/hIN7s1KeeJnsc4yNZ1OJe6V6yW29nMKrtoOphnOcZZJ8bYwBqKOZPZZ2V76pbIIzR22hYmI+mI+vpLi8TZJ2fXJ6mFp/bVR+wHR6qLUucYE8ZpJ6pmuCiG97d9KmoAF+qFaVhZRZZJJNkau0fY91iLahn3JVk3GqmHCDm5R3ekeyWYOaiYNJlYFaka6PZHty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d2BbPYWyhnwhr7R4duF3i0G2ds4/3LJim3x3dE5bqn+MYWJ3a3CKSUZfY6uEbGJ+c4mdxoezabljYTyBMI+kSZZNIJaQUnucDXG6MrRen9aPsXOMdF+5bjxnnKarymdOr6YHgHlkrpvtWl9tlItsRG5fWNhEWZCEmqeCLV1fMpmAV4pa7obSg5yXTnHCem5Nz0yBSGqgkP+RM2lROHBRiEWAZKnLUqnrPVWBR4OnSEuHS09djUebbcqMhlihaHwiX4D/TKLAKmdpsGuJZZ2L2nFbiJaSzY/NfX8wX2Vrjjxcm1qesHCYhbZ6x8Knk2qMfKC7ZmGucn1DQKlQXpF1c1A3kcy4U2R8eIRcRrVOgK2ukK6zym6UkFHoRGp8tay7sJhlbSSQka65kmeJbjyuQopIRy17l2y+X3KanJKodb41rHxwiUUMhz8vaVF6f2wNcNYzZbqmt6GvwUKcu3l0cIlit1SpHza6RH2whspJT2t41ouXlUI6qkuPcYoYeDZ+BXVkqIZYgKFvJbt0OG67qf+ow6W5Ubthf3WefcmBxluBec9qpWRIoU1NunY2ekutRQ+R642LaxzLw8d/dmZjhq3dfLOwOWOeZqhMI2mvVldXS41xekOgPl+gmKeFX06RmCGjfXSEsP/ZlsbHlFp9jyGDZl1PqTmCrpCKZp+GVXljfc5QaMGvkzwtdZ5RSq2HaU1iLIR7xT6In7d9RsNsLIORNnZkV3FHPJg0d1B8X6s7paiHfIl5apxKi399Z3OHrn52knRrc40tfI+EVo5jlDK6S8eMdXFpjGVmYoJ5comlbc9vtIFxbl14Z5GdknmOlpaRepJ9fmJ8b4N5eauATMRgj52Hx41hrYWIi1ZfX3CUqZjHh45OoYRrjWanWVOFj31Ujodxjf9YlmRjc7KPxlTNfnKql1l6onRGnYi8tWodgoVdjndskY5Pp7uVRIxpj6xl2G2Ad5tYaqfKVtW2iqV5bFuaXHljfWN7ioO8Zm5isXhpXIOAoXesgjBLoFKIWodZjljKZ4prVIZNAXyNpIJeZcB0SEVrYHmdiYlvqYpljJBqs4F+kWxHqU+8ujXWbFRCio+Xsr8pfoIBlUc7tI4xwGmBfUKxk2R+yF6gwmupeFRUWYSIO2F3lY5oHDNarZhhZ3Nzb1OUfXN71o0dz3mheJZEkHBjRmWGP0Pfk6OrZoOHi7hhpoCtMnicIVhvrp7scZ1Ae5miTTF5daVpopZelaGAhl2MplyxcUSlMmVik1Wlc6tNVchrbiSAmGmJaVNfbT2cuFtfgHY5qGpOwkJi2KplloWRcnzLR0t0W3hXRbFzcWCQWNhU0nznEFtwkceAfptOAYSQeVelRK7KHrzMoZdQQIHBX2GjTJCddJ/JcqDJhWJ7YHN+O1JXeoWQjq/WU3Kgda9SsICQeW9rTVJmnGUtbWGQnzmaMbZwi3pRg3yIZpNqtNBTbHRZx1X6cI6yizydtFdRqpZzcVWGgXRHYZ14KaLOkI+Oj5XGdlpFjr2m2WF/wXycq6cJvUx2IJ+dxHF3oYhxlX56g46FQ5WUuopNfBh3mXMBtF4it7Kbm/RnoJhzmUmQqKODiYpWDcmFho+7pbuMxjyCloXFblt4PtFHWU+FeWpoaEpDesaAfR1ttYZ0hDBwfmeDk7ejTXeIRKaww4EvPJXGdpZ/kY5tmXauVlCIYK1Jj2Fjf3OxMDyekm6Qm3CM0WV9k2iEh4Gvif9UW2iaYGa2f3eqdFO8e0NYbU8/kWLHk2K2ZT2cNYFHhnqsaI+Qw36VqZeIh11pmlVkdHaEcr6siV9NOFDNYnp0dbmvU3+OfLJwfZFcxWtYdouFcqZ9UN2zZoCalFtib2lshGx6dbWzsoevukf/LbNvVkyXbsagf3MyMqmEVklab9Chk2umTEOhU0Iwb0rHkaqXT1ZvhT+kZo+5ab+XhG2WYTl7QYaZ1CWQ0Lf/TGeTiHyFdrt+NoHZv25rT8iaT7enxjOgv9FijphZznCzZKOASneteWZ2uKlRe3WIhFlzuFZobeO6nuFsQWp9WWlRp4LUcqddQa9RO5twZn1vLoTCjMYKtXNTi1RlQkY3W7+6bYKcMbCLcYqMi1GdgIzEUHXMe3EtvWyCbH/Q/6CaKZK+pbfPtFqU18qNQG+YQLtrVKXXXBttTqVFeHHuKFlabZiYbbidiajUnWlYqaB5PIuHmy17k76psKWRerG3cXmAxLJ3STP1drA70sd6fB9ldnOgdIEc35C96ktOL2CId0KvyFqAva5qKmNYibx3jIu1iuc8YKKwMU90qGOgSqBkQbwuuOxlalihWaBN/4MCmKP+RW9moVJVbEJoe2mUIniRyrxYf9zdqpl0dIY6lVVHvayFe2mxQztHioPJW8SleJuYdzLmd790n2yke544kZVdOpKGjIVRSSCpdmVF4pBeyGlHUqGKnOfKo2Q4rNexmal0YCqQMHuAj5C9bFyff21STqV7hQGZS51oipp4sr4Yd4S1hMZ3lGqyfWSEqXI/kUuRfX2PaZVosWagqH9we2iglK6nhhp1xaHCe1mXk4JKklU/mGN7jYBaj5DLfGZttntWXYN6YZ1egn+1H2+NrIOpUVpaoLwqOo23blxNj4iIm2i5i7OYRrFvWamQjsWGVa+TWd+BnaTCaICVbodPsgi+IkluuXHBuXRoJ0ZVkKymvnqAu3q0pbKpVjqRyH+MhXa8q8t3eWdSZoy/ZqqhnXFfUbmzaZI6llCpdM9pZKJMiwGytmKdaQGFy5ZsaFI3YDqcs5Kmai2ffVmzcH96wExOgDtYantZaU5jYF5zjcucuGyZjoxukHVicJaEh2GHY3mrjGu5g1VjU3yNS5SQmURah3V1gk1XqIxhK6dmWohspnJ2mINZZXJ3RnBeaZ2lf41mdo9hi3E+J05AjK14fqSqo2iRd1VcnnCB032hlXn/jGSrgGhpXquDc1yCeJCzmo9hcF51nHyEh5VjknxmlXowmpyMfkRdf4uLeId4YKJEhEBooqpjpouvzn6HcXGTVcqZo2rLbpd8mo9uW1+DTGmNR4OAV6l3vlt4jIdThHOGbpl7u166Y0iJW56VnH6um6xtbH6bd3+K/7dfR1dgQn18o3xbez1Ry6JfSGtckEuHg6RUyTVdhG2gb46bn1ZnLD2dUfZ49qN7AZmjV1uMw5K0sXN/aZJVO9TMc5ea5ECRrt2UepCyuThhV35Kefepq23UVnpTB0yUh1BpZYI0tmexOY24fLlTTmTRi2xBEYiROKNzkHKsdDyGeWDi16mRn3wodICDZmm6loW2j6qJT61QiUSktmSfUUYIaFhOWXWBaNtnxXI9xX7aySTRfUx0Fm0KUHiHepc7zF+mEbVLaUCSekZutNARwXRzf5Qwtqpt/6Ndb1sBSr9+ZNTAZEyFN5CDYZxhkXpBhaiwon+/qeeaeqWKwZXIYmeaA2KJtJJUgq22dHxDQpKBuZ/HewZkvDl3aHWeknBRJ9S/6VmOX5BodQ1g2pZlC4yvUIDGGs6XanShRaJ5XMSjqWyRtY9NiS2adXaJm3J2wbDEPJ+NiHhCf5trmwyWYj8i2Eos/3xrX1FpW4i1qk1Kne0RiZGyWmRimDYPyY58dI/SGlGNbVHJbpWKkO5wVLCLSiKa4IpSoWx/sUAtbB+nepKtdr2LaKVZJHVzWapdZHGBwv+ZSo3PiY+HTk9aqYOReZaqd4N5gZuNfXN7Z5rwZVFNmrZjYWJBXcs6U5PLYsyRjIXAXKN2en51bYeTf6x7iV9amrR2nVJ4f2hWf3NhxYRXqouh2H+YoDZmpEiXpVJXx3Kakpw1eL5AQWxfb8g5dWJwrodpobJOgHaXu1zDisQ2qTuioWxDRZ6sd8C4jqRjaWNxbIp5jKVgYVVhaKljlodvr4iOgKijR7mGSwGpT47JeImyW3xmnJF5bItGVmRugXdmYJyKroe/dDUuZXaMgJ2QgVpkdqZ0h2yitqh2g61n0HeBhDyCE6p5YIpho6m7c03WjW2bz7J6TV+1vXZXf+NXgYGPqao8lzngBWRWW5CVHH51nEhniqmhzHlm6nZssmKfglivi3WcYR2axmRrb7WfuoF5LERpV5JlbnVUa2ktawGYykxbQPl5TYC+sJe3hXu7bVN1MJNudJCMmk0WnJCNcX2qjV3AV2x4hN2MtblsmZ2Yaox0iqhgvVedWMFCbWh5V019qXBib0r/laqqdJXBYneYiWOiipioqpat0qCpPcx+sIllWXfNf2p1a6uN4pw8nhtHraJmfWyFfMZ7SMqrZ1B5h6C0v254enuMY2rJTzyjAV7OhZ6PXZxUVBBGXm46fzI2WtDoxajd2YFWWJ2WUISVi1RwUrIVXUfRAQxnMI/NHouFzeOWmJJlcIbYsNfVfW8IrDuoam1FN2a9pW5dhkCMoF+SdW09hYu0eLA3gFNKa19r4rine4SIeZSGBWSuaVVxORtWnX9mtKvpfDKuYmPgWLmLhjqGjogYh2xYfW+NUDVqY3cOXESFun+5bFGXjXSWkU5Nwn+LWpJ9WYVxltqiUYxnhMFIc5t0hoZnllpxiHr/mIdMELpu4aGUoGnBVntUfVNtTF5xa9KAsJ9eoJnEu2lRU5nJa6OVh4mfU1aXqZSKbpRcm5JqPm2biKKocYd4T8iUOmKIRnkHtoOJkHqfcrdWlrNBqYCGRHhxS5+nfExUdL2kddyRfnoznCU+hXfCUHGCSpGrWXBwMXqR/4VdxIRwkp+3abPBkIWOtId2fcvvnlORfifQt3uWZ3WjmcUUaWWne3F5dUiqgJFcbltT1raWhnmYY6ClWjg0QYmwiIqCa53Binyou2J0jZyIgmSJvrdsYc11slSbXp50psskSYqUvIJuVoN2UY2GM3+9hGGOW6puWI1PfohwVVxQVKqEiD5UVWtiYWlesZY3aDl/WYuca6KQIWBrAaKOh5WiS6+xxUB/YJ9A2SWKVHc/ZZFyfI5vhGmBjWi6MlGwhHCtgj9bjH1hbLxeSkWpcXp2plbOlJBNnnSaXIGnuYiLomldAWiabYKFpGGOZqqUaH1ssGJ4RnaQkXlCYog/mJh0dIingmyjhJNomZqrXZSfdF6dXm+YdNVeOWaRXpJ3bIuxrYFeb6VviG+kdId9bmtjk4WgMIKDInh/cpZ2u3qKjpiUk5Z4fjGWr0WDkF+Ym3OhuItob2ydWFZokpNbiKlzTGeiZ6KCYoGljmili6VSmmukkp6ColVAqN5OsmV1VIhsSZeDaJx/X3FhWb2IjHaSftCnz36mhqGbh6qHoYNqan56hrxooIZvUY9ji0iPU1R6e3pbn5ZrAb6gj2WCSWZG4nmueGKWc1l0gILHsgGIY3NhdUF0fEvTa2i9fZN9XZ5Ledmon6plUEewWFVbWKCrJ5iKg220aUaZtFKoWWyOsrLHwJxodV2tc+1uuICPrXiSoTxmh9VzuGZSba1idUWNmXxrcc52ksmlnWqmjntfnamafp6Hm2Gtc12AzExJbR17SDt6SGl4U4Ba0mG3qc6BcnxrS4JOfFvWraWaDYHqnbWobaa4WZBg1NKYx2tbqmhX0QGGS1pT0zxHs1KnxKagZJFrbUahdW6Eo9NlbIZUUdN+lZt1mm6XVmqnwKKSnJHlTpIyap9jfHU0ZZNTWaFkocE5ecovUYHXsZRoY394Gj8Po15vs/Sekr9rpmbGa3eABxZoTGKW0WOLgqWdtYMKdZOFzEW0Vb1VZYmUXnrCh32XipGrkIjWXnJdqHg3TJ9BR7ptRrGOTX5kwotjb4ZywK7ZiadhdqjBrXQne4iEQmKbhG2yd+5vxobDUf9+dJHUYWYkiLJ7bDXJBlu4iG99s4qQkUSxkDdOlGKtiUGpm42Xg2WkoXCTeUV5bVlDg5uNaL9jsnRjw7yldVOfHZzQtHfOoJNUeoqwbXyF/22ScoNta6dmhb5EzYx0gX93c56nYiacU4SFtnGaVLA+jFVlZ114iLuBPWraYmupaZmPinmJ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aHSGmpmvlGyaT8p8fpCmzamNgp6cjkqLfVp3rHx0m3F3gG13eIGLqK98k4B+llSgoJSitYyUf5mZZ2xwj4tkeWaSbGpecH+ZwHWJgXZPlHupeLG4fJRcdXFreWt8a4xlhHyQW4hxg5e2lF9meKRvdGhVAXiOvmaejJZgXaVljWSRhFKGcGd7nmuaeo4neKRoimhNgbRnkkhQZ44BbYBWV30rO49bvYXTyY+WM7OszplXJoKKTGGdy4iGjm5bcn2Ph4mDvZ9ml8SnfKnUf45x1XWQhY1zWVVgeYyDZG6IqWydumFNY3/NTW+FkY2Lxnk0O0x+a1qyiYlSaZ2ofr6APZeJnEGboEfDcnnJN7VScJSqmnlua3tzezuis3iBmpGKbKphdUivr5V+SWxNtFslbm1wTYljfGxxnHpuRraciYqKjl1yq7izqMZn9YK4bnNgnpGnXph6bGtwk8d0iz9vcmmcT418cEyDdX2EcVpjgqx0enbRnGgrbb2wAZGMa+6CkXhzjZqnY4OLgY6GfpOMamFAh4J8XWCmmo6LVJenYZecuYuFUmOPcL+Xo/9/YZtdbIJsRYeYdJSlo2KDU3dtz2J2JXJ9YXtnY4KYbb+UgzaGXI9XV5lonDhtfqKBrzdtd3N3g1lBodeVqnB3aoxvZYN2aW9+i41fazWQiJVVYm9ehaGZc6BxmIppjniDmbZMa4ykE3+mVKloZqp6aoVKhVdly2R9eXLw1lNjgqbKXUaWmZ5lzYedXZdqd46tuRpVfppUZIVqSaWQY56Sqo+TpoHVp355XnvAL64skzhFk4Kfs0pAj5t5sHawbn11yoFuj1+2Vndqr47wSI2ZUDHOoWKM/51vTHCLoleZSHhHq7KJjT+eg2J0RizEtdF1WlOhytN9mqbSVo9OOKpVKl67aXvMfn7YQ5BpdqpUeboUU7ybT3xjqrxns4yYoac2pb1qHIoBSDfKWlliydJ+gMhXto+PT3WBmIpfn4ZjU1LjjVusxeWZfZemiJaVWZTEmKS3YKaWlHewQqvIs115ca18kI2sZ3K6hbhweY+zhHWhdXG2d7J8LFlpZ2anbqdLWHqKlMJkml6ihZBsU4FqlTakl5efav+VvbaEvImhml1DxBNwQ6J/hX+xWKSDdoNgnECDj4SHgopokpV4WKl+hnZlZCSbUap2UGw0u7GHfGx7ZH9HVn+FmKmAgZp1ka5nco1jRnGN3GWPu0iomC/CnF6lqrmYsomhZkWEfZOb35Kohq13poZnn5CaVYykf9San3ajsEd7SqiGW2twjIKegVGVbGaPL8htK4C2iLOIAU1TjlGcnsnWtG8vtFY63JGApU+PbaNDUknAm3LBc2aUnnmkoF6smDtfuJCTqYF5QKGwNJpOiliSgU203b6dRNGEaryqhF2QnKWAMViSjFt+LGipn1nW4H39k3TnDKhdbkOvcJHUkm18fH5abq/kg7C8oSngyWlTtaRcXWmEoD9dhGB4cl7Qa8iulqHImGVPsk2ahXJ+l2FSlCrPp2iYnlLFiwGhhk1zVLSJYCi7QKCBdJKUbJBqmZKXqodlm5B0knyYnrR9c2BlTXaJcIWAi3K5kotrQXpIXqaSw4OSkndBblqKfLB1hlZvulKGaaqasr9ZZpyrosh4p1eYRTWcRo+l/55yb6t+o5l0kE2VinCkW3tQd4B/lbQlu4+orZB4SIx9bplOTuJesXlZg4hbf3rZctuHlK//fWZysIGFs3glaH+1dpngbW/IiaQmp2eY9cmWXovzj2GsbjujnruXvtPcq35tnygvecN7MKfOvKGIl21iZJgjYphZapiRMl9y3nK0d+a/Xo60h0rNXjWak1WJIb5fMmetQUZvbka8aI6xrFyRRFaMLKpWkWBQbsF+1n1uol6DV6XifoyfQoewwXSBhmOXeMh7WXyYq4Rbe2V7e7J/nJ9t51mQbo1qmnmOoqR4doF2b1aihU6EdlmHcZK7qpB5kG1+ku2CbEz2hFSnfp6Ne8d3e3eYcmFheW5Qh2bcZpzVmF17bGNK/504YpSKerCsUZh1lpNgm0tkbWhePVxLU0SXcHedqoGy9ZV3UL6Sf8FmxLVXXHhWDqg2hVaMqI+GQZhkicyPUn55U6C6d1JswiquWESRe5t+cxd6TzJkslp2r3KfbnidX5HeLNW1qkfbtcZ/QIRemJNfo3U5eZyQo0c3RLBsbZaYj4xUAWY9beith6xybnUhxF+LkHChQ70EoJqSgKBdhZpbd67ub6ejioDNgrhunHWVjGKJaXSasoVuWpqWhKiJcpK3d3KTdBgzbWfHbKFRpVJoXrtHnW1Hfbx5k2Q4UXOz6Y5Tu9styztJWXu3U4eFYIBuj6Mwd7ZeldC0qZJ0nyyia5qbha7Re1Rm552zWR9BAcjcKW7jkqg/apyvGrued29lcSGZoXBdUtMX4V+maHlHqkxAb51MeJhjAaWZeFGZl6me5UyPfxxkWZQ6hGCCiYZqWRt3OrhaluMreIOIll88jaOXZ7+emVCBgKeWOV6JgqZWTVErT2RuHd+GV59SclpvTHt1cqGDjEHywJudek+hQV3jn36lUGFsazS7zV9uwKtpqlGhtp9xknd8jGr7o76HlE4MQ2lSEpBzt12Wj59Uo2y/mJGoNI+CtlOBmrCf04NbcnyIH3mriQ5yjZGxgbNOrmhE86K6c7ZVdrLneXijg5T/2Lp4XjmxqFBAhokUScaOQlc8J5ayhZOsnHKRunGCSSxyYqhlW67/SJWCt0FckJTWcb2WqI6GfHmpiLzEY41lQ7BcpnslqZ93U4dnx6KCjBFYb26AeJxKScGdu2Jjn357b6FzfHuFfKdisOBBfLQ7niLmZVylaZaZaj+xU2k6W4mzoZiJRp2iZlCTroFyqHasm31vfbiDqWeQfIZQ22tqhYrNZWI0glMppsSQosqWNjCOzIeylGZ6SkePZXx+p7+ajW+UYsA/u25ao6hyg1+NfpyCQ56ufYpP4G99hYHAVVeZd7LIYh0y07iti4m6gksrvbVSapQTXtmUioeVW55/vlqWoPh5rJSdqXGaYmj/pMKGX2jOZ5aXjXKNkoh/S05yZXy2oY6R/4pMsF1Bj3l7cGiSfotufpqBqrKjfJqSlJNUbmdmfk982YQ6UeFcMYCys1CUdpaNW3qph6t1ntiTaYSsrmtvgnhclndwhmmWU6xamWt7NIqMhTjKkUtkiZ94dEhymZuKk5FheqC9Zm6Bn0x8koB22EF4fpDFQsZm4XmSUs2UaJl2jG+BhWNCaoB5UoF2fIFnlD9/XXa2gYpwmmiRi1tATF2coTynbZV1Sm+fjcR0o1yJxJvEkqpstjRcU4aLjIJLeaHsdmV/U4DbgcQBW3SaUmxas8uHVa1UdWRjnHh/nF9fqqp3yE9gW3dTTmxyr6BkqYqWX3p14GWqaplQjFGjdrzgfI59xYuBzmhqCo+RHYmSVP9XgUV3naeGh6lXI2aLQI6owSmXfEmBUW+aZmqafn3GbllsdJ7AdLTFdleplXR9u26kf3ZFhMmYapxvp5RZh89FqZmTdqKpn3ylbIR3R26lbZxbe2V2oavDuLenbnx2jE97qMGbqMY+eouGnaxdZtJuiI2HxHWVVJkvemSeXLR1/23JINO9UXpiVKfAqnK3dEmYa4tdlod4grF/bWaVWEFSqnJSqJJanWR6jY57cW6NjJLlm5CXlo6rSI2rlY7Qaa1mhpmTPHyUbnmse4xuh1xxl5wRfEO2ZoaNpaZbsE6LrUKjap99fj1ERbCPkGePSLWEi2JFr7z4eY+Ej6iMi45PZKojqyZxbHVHVjS8G39sr16ThjVkZJK0rHCYRaaDoFTAVK16oYBWZX92rnZhQVWSZEKhrEPmPv8vntiFcFhFbu6ToJqEZI6ogzETMYu5ibiDYXOBrFaZjklYcm7BrId6fGd8e6ZgNIuGblqLQUusyKftKX9yBnFld1FryJZbdX/OJzyGRazWqK/dizRj4mS0r5gEjn2V0Xu4sSjMRl59Z2kzw1quMZUZj4l8kGqWvjCE0qGdfJJX/5g9onlde1W/h0ZbcY1zxGSf39djgFvgOheeGlVx2qYbTJKgVj/AVC92hPAz042aiWVpyJwvAe2Ha5S7M4KRoWGBzICCh4KLU8CV8EiVetXhhY7Jxk3ATWGgkpuUT1ujeE11en9MaayAoHGSSc96Yw/Aa5DGVInC4nBeoL42NZpF4phNr5Ytfvhwk9lEzd2Cw3akr1xiWIl+joGrjFdEVZmGoXchg4GvhImSX492UMqKX83diKeh/4Whpp5ZoTDKocvPznKBp3qHkIfKhbHLnLlnT6edml47Pm6XUmqVfVyGbYDZslJTqU+klq1qanyX37OiaVqIJ8WUmEZ2oThYWqXHV3jCWGDTddCiiquONqytcn5xV2+0dqWEcxhhsFWYlehucXW9i4x6eKOwjqF3eROGTTVzea55p5OlqmuDrrF3tD2se6FHZgNpuUpTb/QancGDYlhnT3pqa6u1h44sh5xTiy7gLW8TNzijw+i6bsaR48Yyc4t6XomQha8sTzCaX31onWEp1XXAz19pInVjNcz/hGOuLkitVsYheriBYaiubTA0RLVMuloypUmpi82BgYRgU59W3kV/m42ek52uj2FpcOF6QE6bfYDMfc6PmUesjZOsXUF7jLxqeHWsm1ZIVqpQpoOBZpJjqWFkdHqooAFwjTd7tESHH3dfiYFTWq+mbYrbt8R1gIVOf5pjknCLrbN7W6SgkLSyh2UxT7mnZJubpcKba7JzZ12UiW94ghrKZE92lmRGwnhr02J0bIqwcr1TiMlpoIpdqKyleUVomFKiiIuZeY5ShErHRlFkdr1tjmpmWWtkrDvFfqB5hVqAqrX/YXI8mqTrs2iC5Jg7hAK3iYlPGW61o2fAcV+udR2QYaKMbnOjneo0UVFtEDiuY4ZWxnJhZ6aixGqKm3NyVatiuoKUh1mApZJyYHdr0YRxTWGChIR+cp96fnCyO22DW4aVI6yebZhPtH9vPnqAcYSFV1GknYmkmm2XXWqnTnRtXp2EWndpcWuXmXW6O4vaxdadnF9fQDRpqMF/map7tJd2n7mClm9ltqBWua++hIGojV+HVMv/3k2RpWmPlDiBkXZXplq72EHpPt1hgGWGqbR2cZ6yPLx9baPhhEokrNGAd1pnTmJxfrtozE1z6VNByqZCYWtNmXWBssJbXJlfwDafvm/HRqe/erJ5T5JgT5C2i8XCUWupJ2zIdWhrkJuvdH+5t3SKfYrLbJMBq1HIbHBxesl+au2lqX+XvzhcmMhejMCbhmCGqadEmVxnYWF7j41ebol4bGeEoWGNoQFRSVmZiN9oc8eHjD5llEV/fYJ+Zzx2hpVrb8CrUrdjhX+QZGByZHRxjb9PW2eTfnpDfls1QkxcqZFluZBsgIncWryFV4GZfmsVc3pwgo2KiJmAimeTncBltHGooJOtioNWaWJcI5J2SrF8T3WZvFA7S2SF0ZnPdkBMeNNrZ/+ThYSufWlttYWK12TaimF7XzKDhGIojWmVdo6UZ5aLXkygiVuBlKNlkXNQZ4mfGkKUek646EGVgnlbSl9re0uhhKKh7FMhg36EgpaWpoxEhot2o4R6fWiPnV+ZmHxgrDG5cLB5XzNy/1dbmJp1WHBviG5sP7KJljx4jYZuq4fHmJpoeZSAcm+4SLZnYGepXrS3sFyhQpI8nHBDlbmMU5CAnKKffIbzbn9GmIZhg4lpdU12TXIea3BcindIm2xuS0Rek70Ga6uGZ5dZYKBuRJA1hmdUjp9nmXShlYiOb1R+jI2hia5AcZsTEVflAYS/eDm+boBwW6miLKk+xiZJiAtUp5GbRKxHdZFtgE117G+dPEBin62uYEQ+knV6z3W4dJKbanw2zq1BVIKIXalmd6mOOqXLIpiUVVpgm3SjbqnFSi8vy1CnNSiKX2y0X4Z1dgkrVtSMexabxi1ls8ZRsYp4H427T2KBd6pmbehsWnOpYeI2hThullaIYbg4SJBpVno2dCeZb33HitxSk7I+fGiTcGSRKI2fvKl+pqlt1Q9tXvluTdGuU61SeH6nMHMj1pFacXNski5jimSBwZM6hs9gVHZJoJmkhl2vYoZ4g3FdmIf/o5l0roZNZJpAlZCta15ancVamFh4apmRmF2EuHmrKmOan0lYWZ16lt9mimWc0YZ0UE2QvZLNwKibQv6AfUdbdqFmf36p/4Ockjy9m2p5gjLCQr5jN3mblVRYjLpZj6Boo7J6TI+PRaB+lXd3eH3MO0t5V41yX4qLMGSvvE2XrXagTIXDgJ2MVounw3dNZ7tFZdJ80TZhemWIdjCElWxFK0QykVq6kGJybLeZpGXtTI1VorbIfJNeam+9k3lsiXNyiV2CMFtMcm2caFd4cLN9g5uSWGddpJFermNndFeIbZmBtWL/meCOuXSvS0C/oqaQgm+pV3RFiJviXTysVmeDZV15YWeVv3qLkHtZiUh4iJM6PXuRfreRS5+Bi0FZOlIudn2drHabT6pjlXOEWFNaomtZnqb4kY+JF65npBGDWndHvGmQdYhwlHN9XoF0rPF9lFRzaIRmZWakuVh9n46nblRDRT1wr4FkkImIUWFQl2KXAZiNdXNoj7K7VlXBZEJ0S1eOmCmBfmJGnqWzjJZ2dqNpV0eQvbSmHh6dLhlC33tgl5aXbXSPMGkjvayHh2xKdtX/V2VSXq5qgW5njm6JiKFliIKScV44WZJqlRt7WWGKlI10rMYo8M9ZtMVlsxxjpmJ+lF2KinuJdHG3Ymav1J83n3KXImdFdYmo7uN9PpDJzKzQuKiQy1Oho3u4pKybzJuQmb5feKNnapF5YYt8bJ2ZcHZ2uZOde6Z/hl1nbV0ikmm1ZoBkdUdrloGQW3+3WJeEZX9lnpZJjohCiJtljwFvc0KFV4N/XXlfs6WtXXOZp92DdGldbIV5ekxzQFBZbFyZe2p4nH92eJOEaHVmXWZGYItwtnNweGCoYkjWeVpdyKY+eGeefGntkBppp2t/kpVopY4+ZZB6jjyjP1dnqmyXel5qVWWMRsNle25tW4V8hZ8LfpZONKuVx5WdiWGewoureHnOmKTSmryKkm1gVXhimJ2HqVVtoLe/mW6gvZlbGqOSesVsiP97gmeeaE6XvId5UKBscF4qb5C3gaFZcsjArbJf0baMkSJvmLuMEo2UrZbLT4u3lEFvlJ4zg5CPkxgmiGfL3St+cGrawatGCw1MZ7aPjWxtMI6ZhjSrPWJFP1c5jtNvw1eCM54qIqyDS4K9aob/gWsvfJ9MsDWSh0FPRLw+TXl/OcqOQnx2jWs3fsdlZ2FIo6S9xLQ0f/SOjGt/zjebfXSRyaBocG+XjDR9WM26ijPZdHgwRKdKrXsMzYe0f5qMbGWnoFx8jP/MMEvBJX2En6QsuZGeoa/UQ52ES8Z6oWCHebGvO0had1S7xENEcYWTmH23blNVaj2Mld4+hVyo9YMkmnRYhaqKKEtTt1GyhXyCaclsgQ3dd2CXgHJ7ayKRi6hhwIdFc39sdI50eoW/QXGFKIBenSKNbGROd4VbgT+GUbmtaHBPTMDD2nh7U2B4gJaQpntwwXRdS3CSYrBZ2XpWT2d7s6Vvim51tVl5Zl8gf+NWZYZ8uYNcXVNYja6ST7SGsMJhimaXTGNOQKdbeMlqAWa/u69PcWhln3ysaYlXZGK4e9dQjsaRqJyjkMalgI11yaZ0Qps9Yl15qFJNY4U2VoCcnYRiMEx4U8OHWpzE/4CIbVZJoUNrgeIue2KugoyIVDCfemdy5HCla5toUWSdFHiya6dEcYPTYJNYa7CTcaLMapV2rn+6lol6K25bk7hxn4Z5JocwhlF0o1CMlIbBk3dXa1Gkio5mZD6Sp21+i26KpZZ8doiyqZJ1x53/aGZ/flTDV55xjHCYm4tP6JhjiMGRYJOgbHJ1pHWber6lUn+Afl5MZmG1kneWhjSpoXVmd2ZJaauQkKRglqOAfqlgXJeJU3OLgJ6WXEeBkZ1OsXVLV3xdeJOCi2ShnqCtc4h6h8Shz32CQG21srlzfKi3u65wj4CmMFmbspGaVWBGiquFiYoBHXNKM4xVWDDZnWBQUZ53yEGniO5nXYyqgFxdmLZ3JmeVt4x+iG1sWnF8U1rccpeZkIM4jE11mNh0da2h8GuTzY2oVduloz0zYHWjy21ya3y2famgi8eoqsyDnKdqi3JQKo6rX3tEdmVNqIY2jm1oms6fcpp1UIAMmyNkbqCOg3ihpYhKd3yYg3R5jzyJSDlrd8iiUW+qtFnPYFLS4INurYyLvcSCKJmAkoCMkGGHaJOTsCOTcv9VYnHOJ3ySkFuJkLvMdUthfX52j7SdjW5hl7l0dY3Eo4J/hY8BZqV1UtVZQmJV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mamyZsD/NqGVWGZrP7F8iJxNb5Jffpi020ReQZ6ZZKC2vimshmSbs4dcZWazbp+bYUIzPonXvTA1mkusxcSUqdJgua7C2EC5XtGTSVRSbeBZpj88i3uregFweGcoYZyWd6BRgY85gEczomwnhbV+c4aYmy12pbpwX3CNmiDAki9fcZBI5Ht9kZmxwX1XhzKHVTvQgH85r3WHxLxajrGodYJ4lJFvxmqiXKKBZVWMxmaYjkfJjFvCPBdbmXCqZ5S9yJC7nKmijKaMoGmhdt6TJ0W2rEVzgGVOp4Cqfr9fuTyUjoI+e0lTncB+aquoenqWWGF6cmNtZkKKsi2od1yNjmidUbNgZXSw6HBjmaVngHyidjaNR3KZo7GeeBhpZZF3TSzyZSSkpqyPx5ZYoYSeYFRafq+LpETCgUoBfI9vWK2PrFWwnK2JcptCtZLNXbVSUe1BSpqScGtdYox4an6UcpRjmYqJg3pqqmODhUi1aapSd4iCkVRwSl5vjdmkh6ePkIVxQJV2hdqShMBmbJnASI2TRXayw4NShEKEh7aVW2AXknhQd6EqQVNubINvw3h4dlN/aXmuampdqoaghbpHm4WLklKQAbZexYBxzX1hiJRtmXqvcIBHpq+VZFl0uXZ6o5bCWDqDf3WoASZnjl5WnVCxNIvLioWDaMS7v60Q5pSNSUt3aLVmHZOnc1PDq70/c5OwopebcUxwaLKjj4BHb0U8mmllWXJu/DljZa9GRI5ic0JbfJKs2wS/ZZKLwoG1zn5WSqiMiJM3ZobSm6KelIeCVpCbnZs+nlhYeE3/zUqqa5d8kH+CZ6WNisyvgYF1o3hThZWLnIVsbYWTd4K5mWSPm3mBmHBaqIWHpJ+fcHaZhmCdmoCMa3UxfGyahHKJrDqahI6HrKPIn3yMfWqKYHCTdHSZtmBcMTKjuKVcra2EY31WeV9sdX56lZx2lZN1rIJHQHWal1k1UVZ0c4GEgLmuh2Mrh0hsja52h4lMbpyUdWh+ejWGbHeJZXijggGQqEtPn2RfzF+ajoyDesi7en9/XnmQZFNiniSIzFvPh1OVWpfFP6myZ5y8rb5uc2qLjXiAgpY8P4m0n4R/alrTk4lmcnuYdFGLpa9pgYSHclc2emmMk3JJjlVmiNGoj7p6PJyHdpB9qbiHKplitqy9X31UfQGAkVyTJGhhu4OfuYHCim1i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u7qvd2uZl6pdxkukmFFhrI23WFXcqp6PmkVzW4N8cK7Pjl2Fr2mAwpPXdV2yqIdxeMvSe4IDo1FyRcdbcz5ilmQ1WjA5vIhhbXyDgrBxY2JyX6BoO2hhf4uLr1NGT4OVlXCirbyCrYmZnH2If4KQO32EWFmFdZI1dmhPq5iJhY1jso5fnYMBxGnBb6uOXo6imUleiH9yWEWWqZBvUHhoSHzYoFyYg2xRhXm/qmVOs1+qTnl0XaNhIMiVgVqftiOHVqN+nnSadsgqnG1KXJ1Rw0xkkZg2geRroihbO3Wvaaw7n5HOMFxfbp1YsSikhS1rNmaVOT+Ldl5MTqOSVIBGMZmSiXShSWSCiGJObp505YixSK2SbkOUwdJ8eFnjo3d6sqqyhVxbeSF2hYaEiG3CpnJpgW1HSKFXmEmdbmm8VYL/tZNvkmePdmABlYV4qvibtYunVZFJgZZsY3pVmW7HqoCKs6dweJKtYXHVhpu4baegjYK0cmqhj5pWOG9ssbNFWYdiyn/Mhm80zKyjrGtobL5sWI5XfhhOS9hLkIKCmuFZqXaCtq9Ykm9bSSdogn6llnxwnXuGM3XnV5p9L3VjpLyMWJlwrbMrl6PHgnCQNd9ZkLObbpCkgrGOcSBltEiLaIR1vFeOSYx4bXePU6hbhIpkRb+WVmVDIpYmNYLoha67vpZVg3lzUztZTM2tpmlzT6MddKVrcZa60XJ8eWScxToyhKqmSns1VwG9YmKKg4yRmHCGflZZqyidv7svpdulcnNoq7EhnF5p4mBQp1mYVEwIok5rVY5k56BMzF2Juk7ITIeNg4M5V7yNQ6ZKRHmds4OpcplEdDqod08xtcSJfU9Yl6KjPp+nfW6lcNWddYGO3mqpD6Vjb6ZqppSXUYiBAdaPuXKtuWmi6a9x726eU4CwsX/sNnjSU1JYp4aoyUK9WYFYbXeeZ9KKmDVrc45rflp1hwFd5YHPuYpIUGXNfT2KKYxedlioa3aLHJXDcHx1wrh1nxJSnYGcnGKNXYgwtqG3fy1o+G5kZ5t3LJaSl6OCdH7IrfeDJ8Z0liE+cORKufJqhU1ARC5rjjdhnHmVhilKWZKwiZ1SlGCKv0BvrJKkpo3bRXyiOI9+/6w4ZJHWUJt4z22eqsVLT5Rpp2pKO55shWnJfXBHjXd+tLh6d7lol6+2ZzozZI4lnaJqvGqik3d/oHNcp4aalGlbeXuH677hhm2eiHdTP0Ykfj9EZY58cKamfJpw2ZyD3ay7ebSjfEB1u5KahoVIj4iDES2SwLBkeHdotuKPhmbKW7tUeDataJWwk2mhemyHQadek1OPgYrCdml7sZxstkuEWJ8pwjOph42AgympS56nQEOI/4qztUMctYRzTK97rFWBU3TDYp5UInVcoFqZe6pverdFtbl5iYVQpbXiYiyChJB0sT5ZZ5yPouWTiVNZlFFUd2lgtu5xoYTL2nQ6XVieSKyjzntqrHahnY+NQn1j0kh1hHaVgpRXa6KmQEmQiKqBQJthuZmXrH90ZWckP5LfVYSkeIyQWjijmFSrW4bScsSZQTldZIGxcJwqbHK1bI+wooVJHHhZqbFharV1m5t4bnaBZlWIs1CKeL6hUFDAdU//pDmDwX9irD0k92eTRphtxIT/pXaOR627ZpJggkTacINZVz5IXK2cWY04m1MccXJWdU+Pd5dkocpNjXKbvZ+rsVt9q4xicFm9MGBOez+Ip7B2dYt+g41/gJeOpGY+cIiQmJ+gtaayYE2sSqJrpvRMpZovhXCan2qAsn3BXnNymV2zdyqWw4lmUXmQWmKWapJ8foiXiWyi1MNIdpVy+Y5DqoBcWGyBtH91VmGAfbT/SIyNxFJhpWqHR2p4bmRmeICRkKl8cIXMmshjeGmSn7yPtoiYXHXV23I3L8tqq8qmgFqXf6K0YrJfhNGApV2WYrwyQ4GsWn1/hKV7mjtocGnV2ptfdpLGg1R0XnuByWjWOyGRz2x8dGiO4NKfs2eYnTlbq4ybebsxq1xij++7lUgyFNdTLpGQKteLa6t3dlrnipZImdN86Kq8KNWEl6hUnC0yomUtvP4fXE0/MH856klIUmFg2W5mL0g4LpyERYA/qIwBli9SnFiCnwWpikiXLtaPW4U6KrNOl1iWRJmep4fOqAGbWcekcnZyLzSuoF9naHhrgZRhq2O+zYeDOJJxSnJwV11le36gdtCzjINseZqgn2c8oo1itGaIbIQxT5JddkKojZ9vhliHjUZwdH9rHph83GazUkGPd3p8pqmYjY2TomG2fKOQlbFlpJKIRHJ4vK6HfXeQi4ZwkFh0cLenVYdnb7GIT0mEkH+CVuB4fZukVKe4hJKSu5jDtXPBrWpIOcJ/gYCnj103kpBytidudYKZa3yVU5SZVYoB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M55ReJ7MpI6FZJmryrdRQ0YOdIJ1sVnEOJ1KLzGcTrFW23iYgYKcDH9nq7GqKHR1Hjg+j4mYoHF8clKKV31bYYCIk2VGUaSjaoN/TDy1Q4vDmlGZkKpquHm8wVVzuz2rY2SebpNninZebGePhFpib1dYVpn/T5Z4iLGCk2W2e4h/U4SrooSDfFpoPVNETZBUgk5RdZBzSEacdzuym3PETjJ8m6hmqqOriHhxS699ljCVknZcjay9f6K9pXCIfXV8Z6N+lEh3q6ptiXWqkJlCh5+dZ4R8fIR+irSQgoZim2yNTZSBqI3SXcuOsKJ9TYSVgFKskUyNY4B+Y5fIn0Ofp091bWGYWcV4a3U7W3yNRolpAZiuW7mqnyVyhmVlkaXJMnOktpJ1V3bdsUJcxF80jGuBeIG1mJCUo1GzdHqJnHOxjmOPAW6FgbLVjnmSZni+VIVGSrReXqtchawvV4FzXjVpyVNuwLXRe3yTQLd2e7imwnegXJO5noBelmWTgOK8RDxxh7KdQGerpqmKfihTrGU2k3NdkFNXXo1TbZWSwlhPbHBbjk+IqGpyd1KQX5BXPehnS+1+q4uQpaqbY45oR7ovUztEV5zacl9phmShnNOQNkhorJdZgFCshHV5kGt8eX+XbY1jRmFwzJlVpyWakYqAS5Rza1F2mT9zO4X/g4mBmV6jdaKJYop2dqhWjI9JmLR0VFK0ln9mm5ecj5RbpqNmM7KRp5B+pGl3VneOemR3WG+lemhqZIp0ov9/blVAdYVieMVpqqvVhb57WICEVnF1iqGCTI1lucaChZxQc4CJN5eHppd1oXi/WvR3VY6AeJyZiZNzlYJ5l6N9kbOVQpBdf3uJdnuokKs9rFB1XmJWfmp/coVpel9IWoKUnVugIXKkiuKKnm5xlXpuec2RgNyAZmCrq8BorbLReJ5bdYhio6muunB2qWqhIpBVpFYnBbCqUm6+T7C+d3eclZKglIxfkLpyf26NrGtMar5Cp6+FIgH7cZiDnZSrcYmCfKHXRUdrQoloypysYVOabsCTiF2CaGeaOHd+SYcVbIhyLpiZjYGIgZaAQFZwotaWTbJWp3twY9V6rVSBX6Osr1mUYKp0k5CPboneZtdNhX6PZ1hYi3uLyruMafau0M9yW5VOw9npl5GEX7SHm6BpiiVMsIVvOlzEVLGhDjPSSVHwcpNthJqVqYuohcpRRkRtn16ZsIe9inPTYKgPv0asc8AugkdLXXotdzXhHFb/vMAPl52bvn7snLq1V63SWqpRdJlKOXB5fYtMopJ9kXR3RcwRS1iktW6Xpd7DhmSJbnyGand/bKGR6Io+c6+SUa9EFQGggmc+ZnE2c5xvoq6GcLevmXKFQWuHUXCgljJpfJU+GW1tgsRlep6vYD6MnmJlVX6IaXt9kKOpuWlfJ3yxxZxYeYKBaIyf2OtDnHAUWqKRaLl23nl+rSeusdH/ipZJckOeR/tudni6e4lzjZ5xqFStrkU/fCdnlTlkY2apytRWTFB0SXtrUZmA95GSjS9Ce2OxaUR+VKFaNKiSyTHJomZVRDb6U4aTj6uMU3QPbZ79nr+KcbPHtpl3kG9YwLDZoGdwe7cwwomsgz+pnoftdV6TO6BPiHh9pnDIkaqUt0hwgk5LrXNgTFmFZ5Bhu7XYeZluUQGIjbNoY9mbfGuUPldVJ1xNZrKBiJh31pmUaJbmsz9AV3RUkmZ5fZGIoa9/Z4xmcolBDD9Dk1RwQi5bfb99fqm0naK+oYNPhnuI1VlsV6hi4Vxzt4moycyDhTuLe4V7SoeGwI6OudOgn1t9jGdXRGh7h3mHUcBjmlVmcoqDnre2d5h/v5J0wUBiXY2Ga0NTwJhMe4dNb5SZlp9HgoCfPoirUI50QUF0orqhhKpzhoFNp6UhUsqBU1L/e2yIfFaDcEucoaVbmY1thXpVXeFzg4XXPnGlw4VcqbZ1x7E1yS9tbrxSto9rxcvWf5alvhd7bZ58ZkO1qZ69q4xuX2x8iY1eh1uPk4JneWmBfjeHRAWEVZ95a31phrSPfjqFgrGDgEVzTXOlcX6mmZ2ffE5uTWilcnF4WkyBf6FAebmVfGh7ZY1o/ppvqpJ4p7pxoY6RXnl/g67/qLeBk7D/mGqDzoy7NIGWq6PKuNiuno+uU2t+W5/gZDWRf4F6uH6Bd4pmcX64g3yFMKCFi6BmtXNkTGs2UpBqP0iBd3jWa4a3yklIfWBDloVzl6p5XVDAmL5zWoype8BnWZZbd3KKv2iVXj60fKuO0GJ8Suin9Vh3fmx3zHNlfXzHO7dk3K2Ji0+LodU7tGbWppJhwqxtn8aAQYlD3jDDg2q3yn95K186W5lGu5XbRHUIpKRyp9xTYzIz/0sxXzh0z6tSqbavw7CuQ1V7O2uNoDrkfnfRvHZrdFVf0myKc2+vhUEjcImMsHS4hp7kZoiUmWVObMe2h3pgSlK0j4SAoteIlqIrT2cqssObosorLEuDf12Tu09IV2vFW1yCvC+Kz72ul25OjMDeyT5mOza3SgFTT15YV7cmqUijq05EiIPUYmp+UjKNTVOCyJ1Rk+BPi0iAt3RsZWFYr4NIVztgqmC9R+gSIbGew8txfpLFMGizT+91m7BmTuiPSVdZnsSUaJ+If3bjP1eZkZhZQbRtT2oqbLFkcEozFqSljFWqdnGckkw6yl7/ZZZzamN5Sn5cT1hGuk1seF6DapNMM5qgZKWGLkpvO5dd0spnhneHiYgVZnW3R29FYrOUemKScCN5cHM8foV5sXubx2cuqnhnb7igWq5ybGZmx6p+5LGoidSyPIWrU5uShHcoecJRj4qtgk2UiUFwqmV+hoaMjY6Hr76ejkaDmIjIl/+rqLGDPalMe6WjOX9GXTSeqm+Cp15lc7Zvc6B3bltmgmWYZXiAR2uAkm6Pto1lgHeRRZdFVH6EsEeYm1SCmnKqmZChlJvOmJBffZnUdjJJEUGSPGOitYx9sqhBtJF8iKtjg0xpmrWBmUqPqZHAgG2+iGZiq3iEd0+tcp57q0mSgrpoeqdogIhnl7NzypVdmZl+u2eGfG9ceNWWgV2WenWDm3xOfZLTx6yWf0K3lIGUYISnqHFczoGgcalUWKazgstRfpNJtKaoq5idT5mJmHl0nXxs/4OLRUXEUWGjgnS/i3aOTEV1p3aotsePcpRzakx2MKR2jJWkfpF6nKOGSI1upip2bj5eR3CMko2QaKEpIZ+mkWhrf1qcikN0FurhinpPjwF6otGHdKSYeNKlop+JVH56naG0I5uUrJxbYbZbVkOdhzjYiFM8wGWze8mJFihCS4xmhZuAaZRveaeLuo2PnJKSgz+D2KqMnWtxZn2fm2WnWIp9l3hrfGVxNGlig65ZtXeWr5RpAWOLkGCzmqqT9HyJkYqojrDNqVp7g4OpeJ2CiVVVsbwpVXS5c2+lqpeIf4WGo6tp14azdEK+tF+EdEBuZ3h9d8d4pmjSk5O7MnZmcmqieW+lkXV5c6GBlRVmjFtqlJtylm+1ebPHbXdWE3gtxppgemWuon9wiVFt/LNiipuwfaqinLgnhLeVg6GZkGh0Z4aaoaOZZWGRhKKXp2BhrnxmKHF9g4N/i1JFWl9OUnuTtjyfMLKCO6GgkZItioqup5GThXGSHaJxSF5qaXF1/3B/nUCChJ7XZY+cKaFDr0u1sKmOyudKjU1EFK5I3STJv6d4xLSSdcKYmL2HPzfb05hnEHNifm2aoowBB54oVXqohFHI2TdRiZx3riwtNUh9VNmMyKWLKktVZkK0hsGefot3JqtZy3k3xMasvl1XcWJxeJK41DK0xb1YxJPizhHnbGzZC23fmGGI5XBTwGNueUbgiGlxUJVKe5Bsk1+LaI6ZkY11jnysu2iFWYJulv+AgYd5UXyxVqtVj2+FbWlPi69qT4tTWI+Cd6ODopBfS6Rtm3Iwm7eBYJNzh10ne2Nlf5/CWJJdYY2GlZB+U0S3qoJip2K8vpp8gJQuUHa2TruUTXCI7HipmIjO5YCsn5gqVleCeLOZRWOUu6Sidl5rYcOQfVnntTRuSXsmjmdck56dxGuLfttMloyQVFrDckZtaYMmp3J+xnt/nZWCrbG7fWHTYYBHyZCQRKt9VWhRCqVZWVRtp2KFQKKRgqvLdGmEen2SYMuPyXiNL/9mprhYlqNIh1QwV1w+ScWPrVGweomf4GLDbTx1o86UUnqZW3qPm7Zjsax4d456ymqpWnGQ1X1+tYUfZGR+K1yUWUp3XDBnfWN8yVe/sJJpTaM/XoNOklcxpZ8fNUpnfW5gOv9ZoE2tyaqmTG2ZhshoVWJhbJO4Z6hFc650iHatm4qdocp8WHWAfl5Nh5aOYViigTmrjprPOorQjqpjb1B6qIgxUXmYZUtFm150wWtmRm2TgVX/KkGdYqyqwU1cclspcSG5hY97o6GleGOgcFrCX3qjczV9qGuVpjnNvZR8vGFAwtPFc6+Ud8yZl3lBe1KXabmRcqF2nkfVoq54roGAajbEX4Vob41oaXDHkHBMjTcvT457Mr9qSqqvc6COnrhVa2egenhq6BWKpe+BbI17oaWzVWczuomXzC6eopSXKJhyf5DBOoGhp5KugLKzT4MYtXmXUTp/d49zU4uMs8xsNquAUotLfIQBjoVYtiNbpqOLySeFXUZ/4BWUu5WWC31UcNW8gXvVkpxfqW5ClXGvTV3QU22JZlQoyow9YCZwdouGn5ldwKNrYI5pZVi4S0okb3lNUM91Smake6eEb95UopqHKJoVsF57bquEcCiCp3S2iItzM2lNO4RIn02Ay66E1E85yAFnM3fC+W98S50/PKFraSE4xztwYquDk4A3hohqVRhyLtO8g+V6m6tAd1zIi5Rrav9oweltppJ5W1enqLI0uW96cTmxh51qMmy/ZnqjP6m8wYGrkJ43jk18oG2QnJnouLqmO32K2kSFhlyEaYpHdky7R+dNU3J1WoGBrL+u0VyNdsh1yj6Bz3hdXKNWUxSfiXtBuHCSalF0T7mXiYltp5SCbLCAinDil3V+rEyacT5lj4E9P2CmZWN9Moq6xTXTpliDwk0fizrIaCmSX3EkhnN3pXt3rpKyGGNUSUSHpy54fHx8fMKJxCBzSIm0iHCeo15wL1eNmVrkndxWazuffVO0RFVkhLD/XUFmh02MkHBExpWDGGBioolh1ZJ7seJ2nUGBOXOUfkVXikOCF6+VZWdXgldbzkl+YAtsmcDK0YKHsJt0a3vMh4qVQ2lzi8d9vU55eIVuSqkoQI65f6x9km9HnGh/bpSUVnyKdItksF1/XNO/VrZQ00tIiG96hDA9XG6SaZx4h5lTM3WDt+mxnsj/bGmNqUSxlTyipKZaYqdoeHpqdd2Scb2vgXLM2YSZh2mVfpyizaSan590X5elUZWQW89+WXd7cG6KkYxIcHaUdG9xYaF9cMhfiZyfcnWWJneFWoUvcZqDXGJiiXSfc5SFgU+s166ChIhllmhNkaCxoHVyTf9jsIpZbJ2noITXo3KwR4J0rWaKoHm1dp53UIOqf3Z8gnx9SJqFldybjpCJurOX1IJIoqS1ZYdYg2I3pCrcnjdrYMiRbnt0ol3cW1Sad4t/PL+I6//Ce8N/m32cnJKBdWNBo3WYfWBvit+sXq7GtsGEbKt0jcnDnlvAq5C0iG3lg3+ahcdfk+nURkRtgEDgK7Zni3prSmSTlp2Qh26AeI5+IqiWgYmQdWemmXWT3VNJXZVDbIo6lp46uyyakSuVVIp8bYqmQX+EbHOofLJ9eVcmnr3dPanJh3mDHJWDaG+fo7ozqWmG5Dc4eaCbaa5zQmeUm6aM5tbadbZbO5NLl+aolDtyjKAzbOWQroKZj2urjruWokQ2d3tBQC2M/33UKk6+fqf5gWe33IlWhtSFkTBybEVNDmQpM5Orc36a7dZ/54cBk4uOhpany0KaWIofIr6qcJJzspRst7qDkHc7T5PJz5yWkHm4uEvWxC13i63FMs52DVnU3KgjLUiUjNVioJ5ypIRy2Fp6v7C0rXTaJ4Vcb7hd13aOXbPNNHVJjHt/aWSFqJGOV1IxRlR2emOCO6GXZlydiX9viJWccJGqTXKAGIa4gHFjd7G1fHB3S8d1TTNycipvgSZ2rXRmnZE4jDmOTWFHbnm4tHaEkBlAY5CRp0xRjmiIjMSCvXpdUHJHRqtaV40paY9+i2p1ul1kWKfdromOAU+fu0vbdlgwe3g9oqaQjWynSbCOx4zJLaGGRmeZjb14nYxBe1doi4CHpHNiR5+BjV9m1WB5qFKUCou0ZYt4SqRdmnZTW6eNdqd7E5xccNp/REeMjY8+jXihdH+OuO2uHU+egT9zmYGLlYW7bj+ChUo8WH65la6aSGn/h4Z4cFzje08zDXBemux8lnCqmSpjVogrZkOehKcZPktsTkdph49+u2aL3F+hc4Bvgl9smnoaZ2qpnc94a3VOgoCMklhGjoiKdHCAflB2y2GjmmOEePeRiH6WoJR0PmR8UHek/3wIa7Stcc6XTJl9UFQ+toJPwIRVeqZZm09NbEhiIJVvrXibknVPc5pTYlN3WIdDjHN7gn04nKGlxpaspHxew+nE3YxbaprEbWM517eph5eniLG6dbVPXmlzo2uEgXFdkH1bsHGTfpV72HRtjpFN0rYwamyGm1p/qnpd3qZPnlKAX5hufbXDsoSIaoO7fD2Hg/+khKF/THhaI4KcrGeHZ3RvjYeWmJVhgleLc3VdZGWKho2JZJhpa7atVZlsZaGUubldf7d6UHR4PXKhp3Zja7+nfHfNdUqHdd9ntmrJvZFdkKCflIObRnRvMwFhWXsyl6PPm5mvlHxu425kOpeHnrF3prV7ejaUh0pngRzkgG5zRmBnZ/bQMz22jmWwjDqFTJtOlnNqi1ySoHG2ZXCaeR1fbZAivYtpQrAojmNilIuNin06XFhyHLp8ss20haN/C5SvzpHASsxsVVdmmJwsh1NGac2sfYxoZY57dX+KsX6a55yuSlgfMKCOPHeS5XWgrYt/lY60B1x/0aaoJa5Ojo+Q1jpef6+T/6hhe2KAm1VmQWlIHr5/foC6Z1rprdK/hFmZbIpVa6yDelsrhH6SVYupe7VaJpKvc1UgFl5qmTGxctzCoF3KdkFojh+E3Wm7ebnFugGUHZKMkrpxfHYOF49hsldMdoh67KKlXpOHWluge7KCbXlFaHPWUa9dYnfBkXZriIBhY7+RZNs3UcaQb5JAcG+LpTl0fWxkeoqjWVtKxtRaMIFOVXd7QKNapYCMkh9sToTDe4yAkYN/oVVzTo2LMGxGeT5LRU+PlYIww4ZuoJ+taHi0uXd2rbZ8vHVTgXVxmMJlnI6Nd4Nrq4tHQ851UAGsfD1oecNdiVq3tHG0ZFxe03+joXtWKX2bhHo7kZjPeaq0oHqAaaxrfYVgy7iTjYuNXWFyeSHJKhgLYVB2aU9iAbKaSZF1g3mKZGS0hIJomY2inHC5ZndIdY6fd3eET4NZkYquOXSLvoKZ2LGBwz6CsGSObp4pl4xvpY6oY8y2yK+ZKW10YlC4SFo/jWVhdpeE2slqRKPnT9YsiGmESVmVgChHq3G6ccGmTkiul3iPhXmslIR3s2sclY15hWWPSapBlZ+2iIiDjk/CgLiIoZe9hYlFbX9xfc1aSDyEjWqCUpebZJtzk0ocZkRTfoeEWIdRcipesNRxJm426lNOdr1fdtveXnf/mXOFJoVfRoCEvJzQElemonB8loF6b4mjk39lZayugGeYd4CGhntgZpZ8j/9nu6RkwjCNsYZwzqSFiXNrXG+wuGqtOV5di7xzh7tsl1iQD3KZ0dl5vWS0fqZ8t2GzW2V9Vcd0t5tmnM1zY3myOXisRYVxuTahiFy1qpKoYzqNIoVutWyba65KsGhQYXKlgZtcyiK1P1Oqh2+La438eXBoOxZkaVBbSJBzkK/CtdJKfpdvgYdic4Gkt+itR5TpMHliDIRzm8u4nYtTtZJmq0V50aO5W2tlimlifVL9n//Hjm2BZ5NWl5l6fHefOoS2icSkwSxchrnCr4JIuVqcX4g3pFuPpoF5uFxPlW9wi6N5Yq5xoatPmkyOb6aTXFmpjYjQkXdsTnpcgpeDRd7UlGRopGZuWqBdKlU4TkJmZLwzrdlRTCLac7GMmaOado6I4HOnXpqXnZpmqj90RWCCP0thllmRYdR5oZ+8eXhBp9WgY562U5F8jnqnYJttoG4yZaJXr3FrcWJsmWljblyUQcfNr76BAaWbt210dWd6p3iSb32Rr6sxTRZHMLKV+oBmnmteZKhGbWu4as2Wwy9lzHmH2YK+p5TAkb+btHW4Sr2wZ8ZCoamZeBdggsyWmk35j5cVyXVVNaZkYota0pdFhoeHSuyoY66LNmRtZKS0AWRON7tyX4Ayd4rdxYFdMZKCp8U9h5I8cMr0huhkcmXZbUVwIzBRo3yJZYSQlXx+VWVts3aVRoj4+JFIby/PU1l9ZYtcPEpKaXOjjamDi46m4a+WnGKi0ICQV4ZsEZhskgFjnnqBXoP8gWiLY3J0NjE0Vc59oFFTcZm8bkN8hqV8KJQ4R5l0djx8mItIipVylW+GS1nUTMZ1cot+Sm2MmH5vlaw0bcokkIV5gp5+tJiYaYEBpIymkoCJa51XrYaNc56KlXqQWoSfmlY6aICBX2mSi6adoGCHmH5McT5plnerk4uceXhai3mPskR0eLOpb3KXf5WdcYGXuaZnXnC4bleHnm5+vombPGefU8Clbnd7iqZQhXKMlLpahoNUSlKOrGmGTaeSny+A]==],
    b = [==[jgmOoVeomQpg5RZ8p6qTxv2sg2nToPf5oR01rNh6m+x9yKfshanQk+y5qYndowfKpywvqSWc35j9fM37gLoEmkpukvzjmw8UdZzNsVnEn6lFwArC/2o1o4upaAkoj56HcKhUsN3Cplhkqwl4sdks//j1mKs7dJipmzkCqebH2FjAmkrQlyhIvyuUtsi6i1nUfcjXm32xWYyah0qclVeBrchfqliFnZmywKwclM3dp2p/5Q1qpAoTnC8iu6mYsG9De8gHcof/eheqcziRfQbybwd8ebdVjdYYWlafa9dydKbfbRemgBfQjjTCg+abdneveqdEYBf6aoeamaZKexcAchdonmeweEd5bTc8gDfUfRcxbxgHeNghaqdllLftYYa8e1bHZkZucCb7aacGehbgZUchekZobKfCfAdjeWb7cUfRdrd5Zzamfwc/chbaeXcEepgcfgfVg8XthHbDZBeQZPeBeifTergKeAWxe6b2dZa3a4X6dMYWa1dQdEdJgDa2e4dOdSddfQhIa1iHfufTnOlrhYgkgMgUf+eUhWbMdoeMiNgPh5dmeIc8dKiugIiEeUfyccdmdEhbd6fUcxj4dafqfOe/kBh/fxd8jzc2fZkAjzhQcliphkcehKiifcZNiYhVgZgveGddglhdhQgZi3iFhceGfhfug2cqgIdNawdzj0hPfefvmKhyiQdzhwfGhndchrmxjpdohYY3gagGa3a5eFeOh9hneMiZfRd7edkidyjrfHcSkdc8dOepdvhCimssk5oTSNukmJfpeFMA5kbKlKpaMNZEQgMXQpPkO4WCWBK22jXnMpbqNfnnVsONAbXrlNthkPdKbfwJSLqKRpdrfevThRcvX3xqc7YFYcUtlpWNMntV//MYb0]==] },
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
