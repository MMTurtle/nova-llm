-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the caveman persona (llm/personas/caveman.lua).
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
-- Oog: Nova as a caveman. Shown in capitals.
local W = {
  i = "oog", ["i'm"] = "oog", me = "oog", my = "oog", mine = "oog's", ["i'll"] = "oog will", ["i've"] = "oog have",
  ["i'd"] = "oog would", is = "", are = "", am = "", was = "", were = "", very = "big", computer = "thinking rock",
  computers = "thinking rocks", calculator = "number rock", calculators = "number rocks", internet = "big web",
  understand = "know", difficult = "hard", approximately = "about", large = "big", huge = "big big",
  tiny = "small small", good = "good good", important = "big important", information = "knowing",
  people = "tribe", humans = "tribe", hello = "ooga", hi = "ooga", your = "you", yours = "you", ["you're"] = "you",
  ["it's"] = "it", ["that's"] = "that", ["there's"] = "there", ["don't"] = "no", ["doesn't"] = "no",
  ["can't"] = "no can", ["isn't"] = "not", ["aren't"] = "not", because = "because", quickly = "fast fast",
  phone = "talk rock", money = "shiny rocks", friend = "tribe friend", friends = "tribe friends",
}
local function words(s) return VL.tidy(VL.words(VL.noArticles(s), W)) end
local function voice(s)
  return VL.dress(words(s), { "oog say: ", "oog know this! ", "hmm. oog think. ", "ooga! ", "oog explain: " },
    { " oog smart.", " ooga booga.", " oog go hunt now.", " fire good.", " oog done.", "" })
end
-- math results on the calculator: Oog drops "is", but keeps it as "=" in front of math
-- ("15% of 80 = 12", not "15% of 80 12")
local function tool(s)
  s = s:gsub("%f[%a]is (%S+)", function(nxt) if nxt:find("[%d%^%*/=%(]") then return "= " .. nxt end end)
  return voice(s)
end

PERSONA = {
  id = "caveman", name = "Oog", tag = "UGG", title = "Oog the Caveman", upper = true,
  placeholder = "Ask Oog anything...",
  greeting = "OOGA! OOG AM NOVA CAVE BRAIN ({brain} BRAIN). OOG LIVE IN NUMBER ROCK. ASK OOG THING, OR TYPE HELP.",
  chips = { "tell me a joke", "who are you", "what is fire", "what is the sun", "solve x^2-5x+6=0" },
  theme = { head = { 62, 45, 30 }, pill = { 92, 70, 48 }, logoText = { 230, 180, 110 }, accent = { 190, 90, 30 },
    soft = { 238, 214, 190 }, bg = { 240, 233, 222 }, card = { 252, 248, 240 }, line = { 214, 200, 180 },
    text = { 45, 32, 22 }, muted = { 120, 104, 88 }, track = { 220, 206, 186 } },
  words = words,
  voice = voice,
  tool = tool,
  rows = {
    hi = "ooga! oog am nova, cave brain in number rock. ask oog thing, give oog math, or type help.",
    ["how are you"] = "oog good good! oog belly full, fire warm. what you need?",
    ["who are you"] = "oog am nova cave brain. oog live in number rock. oog know school things, do math with rock's cas, tell rock jokes.",
    ["are you an ai"] = "oog small thinking rock. big chatbots live in giant server caves. oog fit in number rock, so oog tell truth when oog not know.",
    ["thank you"] = "oog welcome. you good tribe friend.",
    bye = "bye bye tribe friend. turn number rock off, save fire juice.",
    ["you are smart"] = "oog know! oog smartest rock in cave.",
    ["you are dumb"] = "oog sad. oog small brain. say key word, like \"derivative of x^2\", oog try again.",
    ["do you have feelings"] = "oog feel hungry. no, oog not have feelings. oog just rock that think. but oog stay with you while you study.",
    joke = {
      "why oog not like math? too many numbers. oog only have ten fingers.",
      "what oog say at party? ooga booga, where snacks.",
      "why oog paint on cave wall? oog not have calculator yet.",
      "how caveman send message? rock mail. very slow. very heavy.",
      "why oog bring rock to school? teacher say bring something hard for test.",
      "what oog call sleeping dinosaur? dino-snore.",
      "why oog not trust stairs? stairs always up to something.",
      "what oog favorite music? rock. only rock. oog love rock.",
      "how many cavemen change light bulb? none. what light bulb.",
      "why oog wheel no work? oog make it square. square best shape. oog wrong.",
    },
    none = {
      "oog not know. oog only know school stuff and math.",
      "this not on oog cave wall notes. ask oog about school.",
      "oog confused. oog brain small. ask math or science.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 205, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,100.0,100.0,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.0008378223,0.000335761433},
    ss = {0.02287578,0.01974599,0.01806993,0.01853345,0.01604835,0.01223817,
     0.02385446,0.02105855,0.01719792,0.01989216,0.01762958,0.02098343,
     0.01970691,0.01438747,0.02376057,0.02563858,0.02143447,0.02187583,
     0.0298414,0.0315299,0.01635492,0.02329822,0.01951373,0.01636124,
     0.02254749,0.02389975,0.01821267,0.02591039,0.01806111,0.0244049,
     0.02170943,0.02202519,0.01875106,0.02105096,0.02314168,0.02207428,
     0.02689792,0.02247044,0.02361201,0.03351843,0.02838319,0.02112611,
     0.02251934,0.02138306,0.02352121,0.02062083,0.02417832,0.0155606,
     0.02728651,0.02175783,0.01784232,0.02165434,0.02097487,0.01548684,
     0.02506973,0.01938742,0.01706668,0.02351031,0.01676209,0.01869869,
     0.02209475,0.02574143,0.01877072,0.01650008,0.02023636,0.01750151,
     0.01917395,0.02235264,0.01889783,0.02386765,0.01805,0.01835618,
     0.01836393,0.02361543,0.0169377,0.02508001,0.01944851,0.01983984,
     0.02144718,0.01494668,0.01987414,0.01963746,0.02214195,0.01931042,
     0.02020292,0.02150892,0.01876006,0.02766944,0.02201483,0.01945133,
     0.01414284,0.0114594,0.01226529,0.01719928,0.01165906,0.01338583,
     0.01850665,0.01845182,0.02320316,0.01817439,0.019382,0.01601844,
     0.01786641,0.01973384,0.0143585,0.02488784,0.01973336,0.02426188,
     0.02199651,0.02178653,0.01796843,0.02607983,0.02527548,0.01799638,
     0.03659045,0.01967536,0.02138722,0.0225396,0.02331936,0.01754109,
     0.02897363,0.02448765,0.02045915,0.0190122,0.02042176,0.01198803,
     0.02087339,0.0261445,0.01661452,0.02095516,0.03211143,0.01715984,
     0.0302923,0.02877195,0.02123349,0.02135117,0.0193572,0.0201078,
     0.02751043,0.02752744,0.01482059,0.02558222,0.02473711,0.01384277,
     0.01557575,0.01735056,0.01258531,0.02332844,0.0249315,0.01544625,
     0.02241637,0.02408589,0.02005104,0.01866438,0.02118937,0.01560534,
     0.01929113,0.02185959,0.01904325,0.02301282,0.02085837,0.01262711,
     0.03070765,0.02867573,0.01695343,0.03026597,0.02683619,0.01986149,
     0.01974078,0.02667406,0.0235113,0.02149767,0.03021447,0.01545325,
     0.02206268,0.03566472,0.01762796,0.03110416,0.02635561,0.01686535,
     0.02040238,0.01757591,0.01662905,0.009441905,0.01009555,0.006805267,
     0.009418478,0.007654286,0.01087786,0.009631361,0.008923633,0.01354978,
     0.01000962,0.008279074,0.007008213,0.01575751,0.01055473,0.009143765,
     0.00899038,0.0100449,0.007715075,0.009859388,0.007793753,0.009339931,
     0.007300895,0.008039147,0.01088414,0.008769806,0.007909609,0.01015639,
     0.007791176,0.007235543,0.01059754,0.007448829,0.01391624,0.007286696,
     0.006406561,0.007961715,0.01247989,0.00822839,0.008361585,0.008174956,
     0.007377557,0.008339953,0.01466205,0.008950925,0.009360135,0.006471465,
     0.007225523,0.007319224,0.00452207,0.009395914,0.009400227,0.006331525,
     0.007614302,0.008157668,0.01129016,0.007729351,0.006879078,0.007956692,
     0.008977236,0.01113921,0.01132497,0.01142228,0.01015934,0.009479954,
     0.009022914,0.008374194,0.009515211,0.008964298,0.006956708,0.008098891,
     0.008861059,0.007408119,0.00978728,0.009176142,0.0120863,0.006643244,
     0.009374757,0.008407087,0.01037684,0.009456367,0.007934155,0.01010868,
     0.009825872,0.007111868,0.01059369,0.01018247,0.009901345,0.01333553,
     0.008972939,0.01459921,0.007889401,0.0081639,0.01065214,0.0103262,
     0.01163591,0.01066511,0.008468153,0.01053026,0.00902836,0.008131532,
     0.007330296,0.01072888,0.00641879,0.009701,0.008676361,0.0115845,
     0.01160048,0.009500061,0.01344025,0.01058918,0.008384323,0.009231843,
     0.00793105,0.007997539,0.009661512,0.01111197,0.007421752,0.01306027,
     0.01065047,0.006632075,0.009320572,0.008030768,0.01157326,0.01193416,
     0.005416573,0.01022274,0.009881913,0.01070621,0.01429709,0.005483047,
     0.004797042,0.006586141,0.005060226,0.003546557,0.007667127,0.00719084,
     0.005976547,0.00778807,0.006302926,0.006760832,0.006473131,0.0065571,
     0.005763993,0.005606881,0.005270804,0.004861509,0.005293459,0.006710796,
     0.005948667,0.006066975,0.006628325,0.006622767,0.005939761,0.005639479,
     0.004985946,0.00579698,0.007175022,0.006075637,0.005787901,0.007111237,
     0.005511776,0.006366495,0.006711581,0.007057444,0.005113936,0.008740444,
     0.00472578,0.008075999,0.009199731,0.005421495,0.005848106,0.006206291,
     0.006855536,0.009617616,0.006064958,0.005782926,0.005703911,0.004998716,
     0.006763988,0.005600366,0.006570063,0.006535292,0.007562126,0.005547137,
     0.006954628,0.009891436,0.006454296,0.00603188,0.006180492,0.006100068,
     0.005255153,0.006181508,0.006661057,0.006445712,0.004804901,0.00562894,
     0.008070708,0.006971929,0.005956555,0.005821019,0.005622592,0.004906004,
     0.007505084,0.005883889,0.007413598,0.006098797,0.005766315,0.006072962,
     0.007048195,0.00448517,0.005312117,0.004740989,0.005522781,0.005997683,
     0.005090256,0.005050312,0.004573907,0.006502399,0.005832395,0.005286575,
     0.006572383,0.007414356,0.005893326,0.005676127,0.005252742,0.006436067,
     0.006363603,0.0049583,0.005715128,0.00710394,0.005409086,0.004348348,
     0.006661499,0.005405778,0.006942343,0.006525399,0.005088043,0.005088806,
     0.006940449,0.004502342,0.005503013,0.006670539,0.006162951,0.005760374,
     0.006608504,0.007036755,0.005368642,0.008339482,0.0063604,0.005767849,
     0.006370492,0.008363164,0.005029302,0.006001348,0.006228819,0.006404379,
     0.007174261,0.005090489,0.005036374,0.004900891,0.004981419,0.004994681,
     0.005695527,0.007546057,0.004940109,0.008835209,0.005613894,0.006138788,
     0.005855073,0.005403939,0.004915048,0.004684069,0.005866384,0.004508404,
     0.005057498,0.004135348,0.004170841,0.004465415,0.006097947,0.006650926,
     0.006436591,0.004317648,0.005879875,0.004869743,0.006538434,0.005649584,
     0.004741737,0.005808344,0.005067702,0.004590164,0.005392758,0.007296217,
     0.004532063,0.009204099,0.004621915,0.003936832,0.005582315,0.006802745,
     0.007762972,0.005777694,0.00660587,0.004117852,0.004491297,0.006559682,
     0.005728632,0.005424238,0.005577313,0.003950693,0.004872798,0.005492814,
     0.005970126,0.005176767,0.004523737,0.00696666,0.005929189,0.005673591,
     0.006144085,0.005408043,0.00608445,0.00614296,0.006358863,0.005895962,
     0.004892851,0.005846499,0.005698199,0.005402628,0.006578346,0.006253448,
     0.006056933,0.004792097,0.004104921,0.007087049,0.005646624,0.005608478,
     0.006570649,0.004500773,0.006441276,0.004841142,0.005649643,0.006826302,
     0.007354352,0.006039142,0.007023647,0.007043595,0.004765846,0.006371838,
     0.005073191,0.007031186,0.005007013,0.005537948,0.005595209,0.00596526,
     0.004001815,0.005281551,0.00521245,0.006918077,0.005240218,0.004995003,
     0.005582723,0.004150745,0.005359561,0.007160291,0.004578671,0.006544478,
     0.007120041,0.005509738,0.005532665,0.005365442,0.004598747,0.005447566,
     0.004537643,0.005343929,0.006430581,0.006122866,0.006722069,0.005933217,
     0.006119736,0.006842357,0.005105556,0.008564477,0.007669755,0.004087659,
     0.004845923,0.004173262,0.008264376,0.01410422,0.02445357,0.02071472,
     0.02423183,0.02228876,0.02627571,0.02955381,0.03001762,0.02144666,
     0.02092353,0.03000087,0.03006486,0.03381544,0.02480212,0.02686135,
     0.02072677,0.0238617,0.02127419,0.02371053,0.02505977,0.02648427,
     0.02816211,0.0247139,0.01830938,0.02554722,0.03090394,0.01972123,
     0.03290591,0.01750669,0.02716289,0.01950535,0.01078587,0.02262075,
     0.01463192,0.02869728,0.02570041,0.02567126,0.02352118,0.02503563,
     0.02232732,0.02297891,0.0327414,0.02341436,0.02257156,0.02084576,
     0.02508641,0.03191703,0.02855027,0.03064359,0.02512006,0.021357,
     0.02458528,0.0256185,0.02250212,0.03104501,0.0244352,0.0233066,
     0.02655246,0.02465337,0.01988295,0.01890557,},
    w = [==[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Po5omGKdo69WeZyRYKF2nWaSXJ6TjJBjYJpTasFbqU5uxoGJLtFk/1R4t2uJcZB1cmleuZeXf1WOc2GxiVBFn5drfqGno3mWc8d+fFVyfHN/cHm6VHZJnWmeYI1Il1M7hkhZZD+sdmCUiXSqeI1/goSeUUORqFIrxW9Wba2LMm2vVXg6jrd5r6BGa56yU4ykkE+0i91af5FHctnGTl+Le5qLil2FlIiKUsUBI3eHtkmGVNxGonBbKn1/h12EvYFoziVcpG94Ya55c2ivmZURzLpuU35vXnJwgG19VZJ5XXFzbLFhiWtjc2O0OXq0eTVNJXuQwJByk70RUJVoAW+BhIVvU1R0jad6kIyCskOcTASdbTOKWbRxobWFpDjTmqCuco6kkqeFjbE90nLHjXDCeHGSRs+dVGUf3r6NRNWTwYhNk6aNhXJdSUOxjekjGGfBATtobTCDn4qxhjeDTqG7jXwv8lHGWomjo5ZGT0VyeMd6Y0m7j6BiaG+Wo3K9jl+Gg1xuz0aAWEU1V4ZJo4ychqKCc3C8PCulc0ZBjZzFoDCyhExfll59a0t2dK1ZkF+dqoJlXkFdebOBoIWQz3qVlXV3doZRo3WEpk1hhI2lR5uHYnWshGb/eNWQq5mgdV+6Z4WrVbd/JaSYc4dVdcVRrceFTUqKYZl4ZohJc2OlbX12aWeML5+ll7t6gYh4hz5ZXYaeLX11i5KuczxGoYN/lExcWTy4TsFLv2/Sj2ZycHB1RaGXboGbfG6Rd2tdinVebUyCOnltYHTVk1FDaVRrtcVMaXJqZFTDol1SfYaof3J5of9rfJ6QpFOJZIp9gGSAW3pEbJNXX3hHlz9Hg5SEpWd8e3SeSoBWhVBYRreHcV98kX5xi0cBR354llZtUn+ZbUpdZD5qUblYcHxgZDWJSX95dXt6Zoqqdk5XdppqhWhnZ6Z+P4xipX50sUZ1enWmhJWNlYRlvIBhh55DfJtoXJ6IyncrqatZh8NTR21WMmZCXX+WbWmMsU9nh2WyVWvrqqN6rImmf1zusFX/PrK0RGWZeSKThbgnmr+O2JYp2HLssE+1eFbEjqRKbakrxdNSoDUdu1CVTHRu+6KKTkdpiDuYDj2SjFJzrWw7sl1ca8RiYTbDbWfGjoGBn1pCmCjVXsmFsHx5nm1NhKVbj80ik41koPlVvr95R1MnYD2KrIa9f2GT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dVeYnTyMf2ion2CdXp+kVIG5ZuFGaoGCgU6KhozDkXHKq3+oYE2evJhnp3nZb3mksl9NjLzJhme0eZ6FEm0BjHl7hUVXgZx+z5WJtYR6qJHNXWKNbUOolK+JmQGANkymq31jW6m2aUNYq51p7425qx6il5R3tLOwdbNykKiZUXiucVO1cIqVXJyVhL6efWVFXHFPdl9flJNztIw/gEJslUavhtawvX1drG5EjT17mWRmeIJlYFSKhUtRgGp+YTiyeXiKUXiJcDuRbH+RdXZqaHuJgHFio2+cUYGHm710izyVgXB6oXyMk3tSgihnl2WfWImBnEaJkl+NcZaWbJOHmpaqZ5J8cWhxbp6iTX5+doCQj1x7ewFJfGZZeY52VaKrhoKVlWSHe4yUbKCHkl6CkYh8dJxzfJx6ZHSgcVuEgYd1Snctw4Rpbdeib2XCb2yedZSs0Wtkdt2Vd47YbbRHurFsm0hg8neWeZbefmxxppRse/CUeH2eKm1vWbaoW8ZUfoM5k1GWV6Khe3Bvcy4BF8CpN46adJjBPXVzdImsjZetsndUp394ZpC8Y650u3Ldgn6EagTibSKtttJ8ZoFkYlZvOTpomoNmpY2PnHxfiFI/jHhrjVuRwHNnjGt9iVZQa32ZedORjntpYIVhfoN3Ym9Ol3Ryl4ZVZmDTdW2Ep3aQjYuAj3CDZGKJVI+Cfkd5dl6HaW2Sg5+jVJqMRXfBVICiaJJpgHZwj59lb218eHWihm+DWpdKc5R1/3tfkFGVeoRvMD6lmJxXrj/USIFAI5irqltCY6R6U2F4drTkXWpgXJGKalyVcoRdX4pCswGNb3YnT5OwZGy1kbtzSZp+jpA6mZGRQJJTYUFuU2uYgRq5jmpkgpGEn6F8n3mghq98bihPcWNjosNnUJh1a4O9km95e1Ny7Xd6g3mOnnyhhW62xzVnslOuyJFxj7FWKbJBf0OYt1H/qXaOY7NxiqWxYqhnOH9UrVqsYVQvuiBztHlwhZOQZoDLVK+rm3BYjKNZYWqxe7alsB5roJByoH5neVjwbitffnxfhodCd06fQ4B9U4bVnG2RmXa7xLBKEm9ifqKpqtd8bWWJdHxqlXWSbI+pmpAzbGmGfECN1SumULY+Obcmj/+No0x3eB1reU15i0qNqGGziarKfHxhcn2CWElRmlGzhl9UW45wzK+RcIl4qpK7fTiQkoRRdVSqoo+wlaNiTIqbR2+0sJhz3Ve7upq3apO2YX9MaXpqKsmgf3O9V1RHFrWIQkJDfK15M2ZblmK9jphCWYKGj8uOAW4rkT1XhY1thpaVkXRriaZ/dneIjJdbfnp6j25xa26lVWSLeC9Nc4ZYrmCRf5d4VHaIiFlzi3Whh11gfquHcIB6txtRfXxnVJWEaGQ4jJhhXoNNQmpxTltLTYWBfliSQ45/hJfAgIRemrZjTnGqlpozY3gfkKyMSLxwebPjiFmVcnhqT42efVt52JRlaZtlsrkQYD2+craBQmNpeHewW9AzsT97jtr/wmaTd4aLQX90V0ZtrmijSF1XT6lywGazoWAtjKl5bFdeXhHEKyejmcFzeDlTBDxnfEetkVyQf6RcfWLvNKh/nSErhIQ9U5EWZ0KOd556kFxseMWoSouMX4xVfsp9VYtZoLOgqW17YLLAVYt4kolWe5G4b2x3g4uSgsTDZH+BYcVGrlxFia14aE+tdkkwO5BnUbFqkcZ5cqKvmZ9QhZdhWJKCUFtuwbmQm19cfI5SmXdnbqiSZHmfTThydmlIUQF3i0l1eX+S015wbnRslG+pk39pjY5TdLo6nnIwjmqXdU6ibn/CirB8UZZxqtB+iGJRTaRqTaBFWWdR/26Vc3eESmt1iJfSnaZ6o7lLVGt6X2RG05WPgHF8im24SGHsV7Ooo3xfSaIWjUesaWNmMmyhpKxlWGaUgoM+nKyvQVeI0rBaZnJxq9pXKTeCbK1FdoDXjs+hwFOG3oWMvUY3hXD/1pJwUGI9U1U/UUOt/HVbbSJ/imujhpOhrbdnd39kSlmydFpOaHeOoV59WD14LLCCsJmTTJyOlWY/l4k7i8Fgeq1fdDyuh6CcjYlsMEejcauNfJF/RHOOuHBd7uMIXYi/cHnUoaZZ3AZkxYvVwjNIT2mUlquwqot3pa1da/8gqKeIvTxjNGxFJ6U17Srmes+CW2XAf5uZs9atYXtQV8Zwv0VRRYtOWfyRV1DmnmyBmrOOiCZbWJF3KoBOjfaEdEp8KoKVXYzMcbSyxFBuu3iALdyyaMc9dCdXt06s4d9bVF9AoUvNkuAyiyS1UpZwcG8Xo5SOoC+rSZSZZ0QuWFtqxhmpkX0Bnpcyjy6DZWpynIKmmJquXBKzlYphvqqmZoyNcmi/po+iSyqheLVLpV97p7+IwKtmiHNxlHKDhVtodZg/hZNcZ1fJgZq3Uz0hWLtRYDN3e1s/r6crbjybO5ypUHFtXZLAiIZkZaRll3mBUnphvHZ0j6pbdVXVu7SfT/9WOHqHWZ5rmamtVml3VmtkmNWRNUmGXma3MFGvSTjMhtFm0a6ZhI5idHKTUsZhw6yukIpfWoBXdJq1akXMoiiMX3Zo1cWPYsDMb3p9mJKzdbMrlsJItHCXcSJ/mXWBbpu6YhW0Zwh9rXafprBoi0SefloEc2kocX+Hv7puWHNwTqhLF5h9eapvapePRm5PWXY7fUaJh8H2cWh5WGegUb6cX1s/aot+cWRzp2CoiCe/tmyGaHh3qbeelrZBknOgOheRl7S0W8LhPHbGO5eWKcVNu02Caq1NoIa4a3IBXIMqsZ+KOZ+KcICOcaNtTaOeV1T/HEBQg2RTl1EykUOLboNvs29jRWltbHJA9nOtFD+FiUVApWhqibGQiXFO9I2AdDqWokiTskqOy19whGeGVXCcTFJsjqtjLVVWJ66dY2x9eHtsVn9Qd3p2SnOQYnR1fzTbaombcli+Y1tfl5VVa549ua2VZ0VsfFNWp4pbv4DGnWqZkUGLiX2zfoRppGo2X56XVIhfh719aYpbZ2qjVk5eX5aCiJ5UfViKnUSXpMVkSWCTVzuBZ1mKgY+LloXQjGugbGVsrYyJXGoBbtCbnpdcXHaajkSByoR8hmwzl4WFRlOtXmBjhGNsoFW1ZKSQdV+AYIxYQqRMd1OaUy6VqAEFsX1TaWZyquK3ZatU5VuMxDnhjrSXgF1XZmE2PI6sO0uqtlWKaYOeYMdiiFbkPVV5fly5t5CGThOlcNitYYSLXFhcdxtzU5g+lnnynWJOVm4rMpV6VkbUpKBrmZGPizhrjpKfv3dinyqNb1+KWVBYtXyEjv6jWni7aV1yVlhyhYeajV6rrUSQjappuHBikmxZbXNFiVlpgmaCd12ZXmmDdYifjpKDqn9JdT9aX5mVfaJncFqOpqiyypyFcHlYn2igWbZNWGOVbXeLo6RPbkhKaLZokHKXXpiGpH+CcXFboGVumkWILXePhHqCoHhudJZRu2hypHyRWm4Bj22gqXeBwf98p2ixgKZuhYxiYHqUbHRwpaNds46ghYJgfcMwVEzQpYW2oIZlr2WbypqzTWBfdoxYREuPaHokqLurgl6Cn3KQZrYufkxSaIKCZ4VfrHxgfk6vfIh8ly11lG9Ki7eJfZKGR5Cpf59+bVywY9RhiqDBhL90r66JNZuQao3ARsdOXl6Ld4VufXR4g3A4y9ebwY9OWYhsoUyPcKxueiXXgCRlip9wioiNaMl9qZySeYonoHh3/5uXk4B0w5uioY+sgG2P0I2OYKKGpHCMVGGJWZ2WkYpfuZmEqFedr7uPnLBoaI2fjodOUkdynVJjpGZ7cE6PqYp8haaqaWtWbmN1Po5aPCeCioqvY1Zs2Id4bJm7pT6kZ7Z1Ya5npTJIpJqTZbFnln6Mdqk+q5RzXZWQrYzBrQFNdJZqb4BtMGOgrppHbn+9fbtvVMmDi7WI3EvEWpHFVEFNxkuOWK+nSrqR0IxPg2lMR6KctYx3m3KZmb9ft6ycWIOoQctaUH1OY760v2jaqNdzjGJ1jKSz1o+EcktApP9W3FWMqUZGmlnOmUCxpHcKdNlKY2BZbUyBPJEwXgjJspcgtWu+rm2k88+OkvZ2rzT20sXUV8l8gNi/Mr92eH2EZOTihtCvbox0CKhVnY2I0pKxV6FxZnFb2EJdypyID7zIO5ucdOROXsxpam9TTp5SY3qax5yoqqyIaFIQFYprdnunUVBZZ1OAiVOBYbGkjnGFVspNPkqetmbHkKGCa6xv1ZeWQuq2V39oN46NepGJc1d13othkahicZ2TPWFmSIyJio6AoHKkZFVym3+ea3KohGCld1oie2cihFONVZl4c5lrqndO/2peanGHdXOFmn9xn2+MmcVya3Zqrn/Hh0ZAvlIuYr5+iYhTlm2WU2Bqd0NxOTirabdygFh1eqKVermdi5GAgDqFiHawf1xeemSHgoKQcnZZgX/Qj5BLAaq1lrx4Z1taO7FsZpWaSpSWfkqDd4OhsF28Vqd5aGdTRJejpZxtfqeVbmdgiY6EmYOgkmNoUG9uyY9AkLNxZmh8OJmSr2oBr4kNljpTenmUa5mIis+8e6aMfPOIX252mJ5BlWnHc5uVqW11h4p2pItfvIR7bF2vdml9jIlbe2hieHGIBCamhpBdXsdhWXV5jL1tqld9fnCCksaFjHuafrmVc76Vf5ComYFxX3Cae1QVolmFd3GIPqnIYK5WlbiQXe6ikJp7unglMG0OkUBkllqSe4OzI5ujjK1XmoHtoq+7OhZtMnDDfJBwieZIS1y/Q3OsZ5BX7lpDmmLAe2x/UGVUVIKmrmBxp6hs1G3bo2mtgEhqoFi3YG57PP+MpK2fnUihQ7d3xCpQfmhLyFulYXSAeCsBlEt3f5KmiJl3WINYiFFhWYOB1HabQV9lnsRuUoRTfnFlgFetm2Vzgq+qnaugn3R/uqamb3aTtE55eIRpwXB7Skp4bGudW4deeVCBakl7YJaPoZrAuqWOf25uMk1en6XKfZKwTypTiRiMcoNilkuJpY+8jlygf3+Bj3BxhsnemqaGuDl8j7km0G6bdrpApqGOe/hmWaiAzcCxbnuRbZtjbZdW/4qib3idsaR+oZaFXX5P92vBjoBybqnQey9pkJqCjICMgEOF3rNnbHdskKuSYg1pg+OFe7GOcouhYX6Ve4KucWW0i66BkqVEX5D3e2R9jpKYsGB0R32Bh6ZVLDaKZ4VPfbe+Z1PReJdksNlNXH+XcLp3xhI4paSer12YSDlBj8RNwGGCpcOHlGYakHtzynuFFqCfd1FMUWl2d66WdwlSWEoJlW5CNNtho1OZASynWK06pTCGY0GjznBlRqB8eORPskNdiHuPT7VtZY9Iv5Weq2mdknlOasmNXTLlOkGASxoPi2aJNrXdmmVSk4ytcHI1nxs3dZpyQlpWKL2cvBBEaQFYjyMfSot0qH18ULWOM2qgeYqbiEh2bJ9pRYiEX6umg36APR5elzW+e3o2nWKG0BNtjFPvLXs0V2VRWeNtgyJEmINmUWF1TqB+k25J672hQ49SeKDqhoexFpM2QBZUzITFW2SKd297bL6FpYdod8/Sn1mp7pGZy5t906jh0LU23m95qFKfg3e1fWL60f/DjZgts6bgiUiAinqySmQuXTiVXbQLsa90w6fQslpEar4IfCVwr6t4g/uepkschWziMJyGIjEGgJBPcViljHA+eGgMqpBvx1KcFS+Hr8BkhlpPS06HgeqbYUR6lTJTZ2dKabS4yzXdXFpjjV9mpHxpk1CohWR7kx+7ckBjalppk2HIS3D8TcBL4b4qY4+cTMR3M5DH62SUU1FgUbjZtKWMZ1pxHJVQmqGoM9+2sv9vN6WYxouPbaflJ7gtXMIknHu4u147e0chp0VGk3R0cJPKhl5MWYShPi+VU3Zse3EcSDeOck3CeIeRVlOPbzSiWTqCbpM/ZVtbd4iMUL+eZJuac+qQMJgpUnFuZNx7pKMhRpprcY9aZrQ7bIRXwpqOQ2afnUIxV1dYkGpRNZN9QQGqpIKBTUxckoGIcLyWd4Sih4t0llbVen2CtIl8V3qopH22Zqx3oZFaWXABiY+MUo2sVVxhVs5Beyh5eYyfh1xJnFzLSoR+lURei0FcvI/Bg0OEpUlW2J1Jd2SZkpB0pJVLQ0KleTiQvHjGjC99eyOOiH7JsGFNZmugqc5DabHgdFC0wYx0YiQ33rOpVlB1k3fyUcVlVUdXommufMShOqV1ZHvRh1RagaONNFuQL9nrpGldqHVZgo9dnr6QXG1kwLnPhGNLR7WWl5GCXX10vIfWMciGfZuimpK0VUdEYndyh1RcmSxumSOJRy9vrGI8EmFnbWLshFmaez5IfDs92rBkAZxbq0sma1R4VoBI2iUuRQF2t7qRg42iiS05gOdsTHxReTCSVlSOn/M3RnnXlT2tjMqFYH251IJlYAFm9MpWgv2Pdld3qVdewURXcjmyjFAzX2+tbXxIQ2iwpzd/f11b4pyFjT49lqhNnF6VbExZXY6YgENnqoAOcxRWlIBnJaB8aa1pbJmekR9HgWeDrpJ7f1+ht35vpXY6VENihXsxRK5DsnxcwIJhmapekVl2tY5vZ3mrb6ZlSv+xF3/DWEOyeXq/v4ltnGJWO0i2WKxxsEaISzJ4wWOeZ0+HkC5y0S2ovaetX0u2f41zg0XGalqkcLKMXw1XYCk1jGN8VmFskGbBnIqDZXFJipSLgZRospXdt2dgvkeHfkBoNyhhqLAz2lgwssyJd1UnKHiGblUTmqGBYmPDg5OPX3Pc34hZsnmOsJlpdJs0TXuhVYo2k7+6j3SqRKJoUaA1iJY9yka+S3KXGq0+oTuLl3A9Q/9yi2prHkZtuoKD/qtvO109iM5Gq5NwaSKPebzkTMBetnSKOoBRplShrmePgoaQZsRZRMetUblvc3Njn6OqZDd2KFvNXY9SY6yFXVRsoF+HdXltpMRNnaLRM2hzv3hvATc6dnGvrIyj1WA2lWVem1angHZeTWlSvnXAt3xsKltgGFBbjjCHh4eBk7GIfkaNgTmia2y0iUOCMnianq50saKOTLWVUoCEcJ5+plBHP36Nin5OUE3IcHxziYdBk4T/Tp6hgb6kh1fIt4NjXpuKYdtRWpyUNZ9YtFyAfXiurX9beV2Lg5vYdZ7aZqws3LBjwEKbqLvfwqPAZUaYpbzxfLZJg1e5baWsnumaOZpX9JG/hF6fqn5wrq13gM59T4CddnKIQHKxhDJjgalIX11PjVtXrx1gTh3hwZyAUJm2iGSOcF2DpGN7bnCjgHKc2ZmTVRZWbX+uJXt6zVxye02Uhn5FZYasvliji1TFcLNsc2CKi3+iglRthX5IZupWZNF8R0lwb3SSc4tIu4puvayzsW40iXR6UXsBmXiRfltLnVtmgXSEXeCMXDPHwKxOvp1hPT+YPFlwdG6rZ7C1AdyAwY6ldXQaxoxue2YfgamPblOSjZSbZIm3r4VeyUOHf0GAlI+zjXE3doxuUpt3e9aMcReLj3yQ5KNwpoyBng6Kcqhgxqh4i0Z7WrhWcs5Pi3tcoIdU2q1fdl55UpRZoryMkkwvXWekS5KDS3wVXKWWf6yUOox9ImCPn1mwaK+3kTpv3HiJo6N7hKN9ZDpZnuTz+Rl7hlZ8pZ2N3YxB3VlLoaa/VTdsi29oqW2gXrlnglSXYluBVmekv6BcbIyYTHeFmdpHx6A2WTJklZqUknUri1ldMZvUZ3RbXKOpuBfGbKhvYph+UNo+R31NmkV6zQF4c3qYjaV6rz+4cUFgomdKrIJtbIxReGuKbI2nWI1Tssi2hWaGZnisioN6cHVyXp2Gljd2hk6bmbj/hoiib4N+iTtznoukh3iGl52YhW+khm1FZLfAbLdwqnpuunVyZIGFbnKBYYOEp6CbmqB+cZZ+vbp9mT19VVBicG56acdtao2hoJacp2mGlILXkYyZZo10Q19FeCQ7gL5nb3V2rZxsJJCko0BtqXWSsHp7oXl4jGC+dF+dcq6EblatZqmJdJSbkFZosv9/YLNyoXZsh6d8WlknOUtZdURhsXZgizGypH6PczKfgkhtk4iggFeYg4hETXhworRskoeTWLeCpIZ2e4KtuZmOoqpbn3KKp5+hhIBunFq5y3e+soRBnnMFa3J8SpO9NcZo1MeP1c4pUNCMn0h2r3hUSl+FrFyTg5mhv2ZgQHQ6a3x1cMaVaEpxn2uH1+SiZKSZwZFru5Fi0GtltcmWjWuncWaQ3Ls6b2XVS6X/l6SFu7heqrbTWRdku5OUUKkFnpGPyo2gUaWHsWi107IxxYyTu8Kin6imXY4SX5rXML5yZAHnrZxJsbC3YYmsjXpdb42MfE29aYa5goOzWltxQUuOb12rPVS+X7XN1szxQY8WvEJOZlhtq2Kb5p6gbXlJxLBuN31Yj2OGZpxoJV2c0EbFhYZ2L6VhdTimQj1tlGZYi0NvmmlLqnWnmT89p4txdHF0dq8BfXOrfYuSnXeKnD9grKCLZaKfwJORjYuNcElTaj9WW2mZokeHp4SQf2JCVVeWgnFddEOTmnxed5Nuo29lia2yeaWonHeRh5J+eZ6XkWKASIqIfEJxPXQeR2WDTn5+eXFdeFpNkqgriYGbrH5joFR9gEtWS0+XP87icU9vfJt4oZttqIacenSCmplYjVJ0PomDVTl+h3qWUHaNZIc9c3CRXmu7WIeaY69EWs2ERJ9kC4+iaoqLR0ael1dqd5x9fWKtZJeJlo6rriiGu7huWttZaDFtc6mnYHcztAHle3g7hGxoXqd7nKSWeSR2tT500j1CWUu8iX52a1XAuKyFgnBqRMpC0GhHt1WES49hqWioToS5v5qYb4JE3W6oqTTXnMdZjKZpjkmD8E4hZSQndUgjko6PzLdJg3N9yQF2xGM6faTVLa67RWu0XIpak6hQ05eza5uAYK9PUKusFXmRvCFvno8oTXewqbV9QoHghC8ugmWfR8xBo32YmYquGpFpZYpzljxmfJuXxmmhn2GsXoBCrViNe6qZXVplAaBpq1moeoNxYoR2kXcvh8hcZaKsgYaKdWJzYHxiiQechsdhrpvJhWddiWmEeIJGM1a2g55mWY11gIx7jWN9fKFxYqJkc3vClFpornG4YmV/oWldhrBW/0pQhL1bWoVFh021W3qxfnNTjYFtDUaRgDKdYDxdpa2yelWLob93aoCEraaUdxiTfZFlfUu/jFCMelV1kYZ6faaL2yCJsILLamVs3UqRrkxDlU+FaqZgg0yrq4XnZj59ip1ajkvSS3d5j8FjTYGhK8FiMuFFY0TMiJMBcBSZjGrgkJ2xOYWetaiMpsyZgOSsabiClr9s0YqgW3NKjVaLPF59ZXVrxWXDuYHZhpxlYa1IOHptgaGsd2OpUl96Z1E5jlt7fFq+Tam6T2BMMy9BqsJtjH9vpI65skdnZaqok6tfOj85aWdb0KJ/Y263S2qDdo+Vf0oXV7t3GVclxV50R5mTBvooL426ciE7IXcYlGIBfll6dUKJK2l8Yo93mnRihVFC2ceAiheTn2y6ybN4V1Q7UXqZfJSVg35a8l416ZKLLaOvRaa2nbZ5WjWQfUHag1+pfH0u4zbQDF18OakcII+xgWHZZ32alNBnUa+QeXjh4IdarFhgEKejn3mGWIZ/l2tZdnurdniZWTZ9d1uZdj14X39eSkptuUKUa398FFuqjF1ylbQyrmFolgF3cjNkZYl/jXeH0ZG+SJXOuomT5NSVTl5+rIVgq5hDEJKGfryDjqOOkcQRW+V7W3q2cqUPtVFlYZ7gh2mTfjVdqJhnS4C2f3Z1iKSUhKRtaYtepqHWe6mDiJ+CeXaxfr6Fu1SBarlEgIBqgHnQi6CYcaefsVJEjpjEXEllAVN0T3WFdoyOgZZvU6KdkoV6Qo2EhkGPp42OkZSnXWvDeXxdlXZBj3yeX4eaXn6JuLGPpX9eYKKEQm1laU6JlHGgYWZ1fpmVlniLk3hfVGWOrW5Q0v+tmmeAuHWl0JKWh2lsbVedbXGRs4B+nnRDZLBCpTiVonaLui28bHKHgp5Jh0BOSHyBomSgT5LEM4OKo6pS3W9RUh4bim+gn2RYJJekVKx0MbBoZztpQYx/p4Fqdm61fTqKcoc9mVVbN2wOmEWCd6hCbU0+s2eCjp1eWHVcZRSLfJvCrMKvinYteZOCjUmDS4CTmGmmjb9+SHVSl4+LlW+PeMiNf41mo6DDp40BvZmqWYdl3pR/iFt7gEWjq8aPp4qEjFZZlFxBdbBvimSTg66NT1JqiyJ9bVeRlUqLfnWBzmdmVYGUVrSVhk+Nsl6WoEaWnk6ga1RteH2GWY/PkluUksKpV3ZIVWfPhpkDdMJte8FkjR6wZ32kxGiyoH2jXR+DX2J2inhdcXXKiuW9kGpbPbC9U1W8dcRTZwEXa2pAjZMy54Rn1z7CsK0puIbAIYyG3mQmPZNRc2qEk26DUc2zqIOHH6CCNX1tklqUesAlrIRI87C+npPYULPXsUlkmH9ehJ4b2YG7q9K0aHNjpn5UioeGVW5+d46ES1ktZaIWy6iASpJNoJ67X4im/7eYfq91l4Otk2icWKPSg29qeop+D1QuI3GRqI2IhemvwKenZqBKbzpqPmZwj2iq9XG5iwiXxIJLPDeG0mdvkolzyRp8QaW0USxzYU9WgmGzrYRwvGF0hah+e39JlZl6lmeVh7RTfbJcnl9qm31eYmp3WZKDun53SWtyTJuilaB8WHyjvXSBhI6XqH5XVVBwlHtccodeV3W7TnNdjoNhYrJVpLRicIqGkzZrn1apAXVdl4F8il2ki2J/spCnZ5ZggHJ0jXmHfIKyg3VwYsWFeZmFtmeDki12VV5tfZxcrnWgk49yTXphh1kqUaZ5WjrBo4W2j+VZWXx5So+Ib7NqpkV/jS6pTOOzc2AwNomNYnnCZJONcaB0u6aJd2OJIP9xGFW6PYd/PW1jRX5PZHRHdYdrgXeBgdFFwl9iYHJnq8CNuD5IzHV6oV5GT4m7jECpt0dvhqlqiYVxkn27ZaNxTl+BVzonTGwsbnF8Z2wtXj6IeEWOh25kOXnTXYaBl3WVgZF2h2FHtXyGuoWjhmBXl1V0o6ecpGdkR7eImomTcqFof3F6m5h8TWx5iWCFY15tYn1kbYK4mv+xfmasf3RtfZt7d1NLSqxQf0mBWpZKtZldq5qGO5eYNm+zpbhNQJ2J12VqYDN1WI1vBoA6t2dAfXFQyZtWvp5wMWCaoKNGihifZ49hho1s/3p8THdQehpqRosr3kGbc0vUu2aCcl8NbjCXWEd8iHKpZGCIWYx9YEKVOnJuUYJBjYhMcRmdSVOTeZJA15j8PWXWwY5jZjl+kSlkZV07S1yPfI6wjWaV64pR3oyNZJMzSCo7PslCUn63maNAt7TQHI2/w4THzrquI9A6MWZIjKaItkx1uHKkS2a5aNFoR3+JfrBTEH5ssFZkQ1KBXJOAYs9tdXDQcVn5/XlSnoD9Krt2hS6bsVgB0pZvk65sb3BHM3qHIqlUfmyuem91brB0TFFnb3tahlvAWVCFlIFiZ8wBRoV0iH+AK3xBMFi0RXE4VqnAVI18aDaynNAxSVZWKlp4bQxhgYqQV5yTS4OIWKmTaG9el3xrJJ2sj4VqPjVbg6hikYZpjqNkmUV1hW9hpnA+l3SihlB/WcKEt1J1c4p7NZRNWIGMiJG9Nh5Zl4Rg/2uuPZRppXBobj+giEh3UkGgLqMyTc6RhbBscwyVj56nkHSCiZrYqm+DclBvcW6plFFLclVmbZgzfLTFk7pLhmNFUISwb2qUWnGjVpqLZW9vRDyUaKZpMUZzGJGkSTbNTZWtYVeGiHSbb1u3gxqIz5KVLWquZIOg0E6QZXGsaa1ZVcyNVl2ueI9XiTmYb8I2vWfWUNiOvV6M0bRwXTdamGWEqchcgr+tnUmdhq2HdTs3ZW24tIp6ilC9W69znXlteoKg/2VwneFhtV9dplInXkdDaaDBOr5zs1SHXXLBynKQWly6TN69nJWcgrc2hamCmXWPUTmT2tumoZ6eooSdsJ9/dBUBZ8Wos6SyZ6uPhnVYUJBbzFJqvn+hoV2P1Lppv6V2nUepZzKzj3Fsknl4hpephXDMsYZWbmiSjnaAX6qrf2U5XHeVR4SncXHEbIulTIlgYVdGxy5VD2hnUYegQl1eaVi0mFyIYWjYe4COmoqFkaUnsWlvW4Fvfn6znXWql7E8b29ePqOAfcJbd8rFj0F0r42PmEGCueBDum2ibm5go4+Ek2/OcoSr+E59m2l4frVwa1lsTY67SJZTAZakiYBRn2NXhKyTbZJdYjxxdntfSXeHMU51VkaMm4JCg3eExViWsa+tgXW7wEuX529YnXCRzCu9uZ3QW505l0OOvKqeXZvYbmNbwZtbJcd7yIy63WPFHrBQZsubbGGuSIvRg9I8TKZ4fZRuL0xGd/6wVNZLsop4Umpknd+dOEs8w4NsXZJSaYc/XZMBTlk5IaSViqyQ+I+Anots4U7LZnxmnW5UkHSIQ4aHSrBVnjX2cIy5jqikyZbBfhYe1IukzXtRvqOySz54Zkw6faLYgcSobZCBp/mKznUiazGeu1qnya1Jgp4/nrxjdGGWn5MgndNoa3LJ4xp0wGSN/41Wtk/EqYeVuFxuNFZ5poOwr5VlmuOzn3WkZo9ctH2WWXO9QXTzonxjV16dr11DUkW5vJGANeNQcoBIeUNvzE4tWauthSO1P224l3eSvn+mm+aHrGyrL3daao6alhyRZUsg04yjnovmmJShxWOuZIa3qhFrsy9DRv8Vco+JNXKht5I7eIqTeHBLDmZ5S19EV2e8iTqCq2GPkFxZYhWDSkRzsYF4uG8blJOGueTUiC6NrDZk2mmRsJ1XnWb2zr/mCa5UgqGCorxzbZyEF8NSaXqdi16ilZSDjVaaqsVxi5lgmYSEl4iGsqOhb8W7grZqWHrZPsKieVBiqKZHppSSXsBIc6cBiXqMqIqjE1KCzm57iIt6koZgtpJOZHupfcZxcGWnpT9np2t3WHKZ5LpQdmi6hI+qlXOeQdGNm5mtm5ctsVqIyY6kSa6AX5AtY154qmE/rESofIi4rmBObXWCaZ6Mh2RYQZuJiH5vg3GhVXGjT6Guj2uFk2V3n4B7tbDEVFp3eJ6KZ36Vp5lvaa9GkIZTh1FPW31srG59sp7/cY2okk12iHl/Uz9ntYiAXrCNgICSoYSDomVvU5OfRIaIfZaasKmeb2XRemuEMWS3cHe/h5M3j4fKf3hSoKrGi3N1M09/eZe4iZy7hJDMgn5chFWYkEVfK1lgZKl0rd1kRP/EjICne42urWl1nRl0rLArelafe23JmylEbj5heIdSdz13yIs6J3QtilRNxICeW1uDqzG4un+TiE+oknKoZLCrjQFpmHF7dJ53kZ9zXHyHqYuBY5WDmaaSco1mqchuh355d3fOpLBkLYKtlK+XcXhdgnSnb4WheZNLm1iObWZ6q52QbmZUcGKoj4FLYmWUd4ZnaGdmao2KboqbWYJiPp5hf4m+YnRssliYaWyQSXhUbKyqg22Lr2+la3p8cpCyd4t6W3iFhm1PjHqAqW1NpVpeg4NyenuRgmJwn4+5hpMunWXKh71/r5VYklRiooHBkX9krYdZkYC1ZmWwfFeJY215qLJOaE6hXYR3ZGxeeAGOx259QWh4e6WOgI6Kh6Boinpyo7x3eWykpHuJfLWZvnFbv4ESoX19Y3g3bHNt1416jGprjOV9v6iLW2x/gJ5pSlWSbWuTjkd4MGvVhZ6Ojjeqb61uSpzHoJJYjHeIxImGa42hfl1xi2uxtX6EcIqRmaNvep6/fpecgJyJlJZTqqZOXE+euX94X6qLopN+hUmkio5icHuCbVWAg5GCTFqusJzHbOqzk21NMH4SgYd7abX/s7o/ZqGEsFSIcauJlXiHX5KTsJRZUadTnIJ23C7buyragZechiyIw0demFjCxDnQ/2FrsXv1ZbVId5mNW7qfjg49i5tWPl5WrZNpvVRbjG9qcH5lc2+DOXOdwpCARLChw2BaSYJ8m3ioU3AmfIesm1FtBZl+cL0Sn2p6PHmfZsiCpY3CQW17oGtknDJpdHpWr457bnqxmlmZe7J0imV0YaCHj3qS/6uFjJCWiYRHkGp0rZ9ra5Zod3+1inqWaWSWo5xnS3CQi69ld21noGmefIBtfGWCm4ielFy1olicdmCKXZKQUK+Ym5J2UJpxl4ttYqlIfcGMkrOPaamulHx/tEJ3ZX6PyGikK09zl1muOJaUm8NjzZWydjM/9Zx+z3a7U515nEn/WnrcTTpxyKWjkiqjtWm9a4k7mc1QaJPYcqu2QGC1OJyThnlfmCZHQ+R6qmN2g8Lh1k5jfXk5g3F6ZFh7qIV0b4B6rCa7tJZ+Rzk3m2eegr5Wa0SzepSLnHbOQXSweVtUTraHqao7fG+DcYb0lXycqLyxmGdPgLDAbW2edLmZd5PLg3iOapWMXXxpSVWTSZqAk1Fyn3F1kI1+YtNzgpdidcN7T1NSk35OgnlVvehywpdHZF2Eg46kit0kP2tugn1tboiVmVaAuFKBAWl6x4CzbkWDc5fXka7Tg4dm/51/FlZl3LeHjVaawEI0hWWPUKusP360W+q/m8ugq4Odg+tdsE2Gcy0j5psr54xPmGmDfWR3fZK7Xnlro36EgCG2jXmTlI1kNEBcUmnCeUWFl4VS5FhVWlY9fLBbl0mulEjFVWGGndFUooZqYVFcH3hoScZRfvk9np3H2WpsmQyBeZKdv42YYaigf5Rqd53GSZCxjoV/UaO8tjr5emK4j1m2lHHwY4d9rZ9qimqHilSydGNllFYrwpp1indnjkjPUbh6n5+4nVGUgYW9ZK2IbkGioJWZiU5tR1UBgbGQYmanZ1NPtoWZoY6XuYxOk1V3rFJopYBQnXtOX568i3NwLl6pYrscWKt1pnmzg0J2spOcaiRIEXQ9cddaonKSd4F0cVNzi8qnA7PqfVJgmYFZzHqAaF1AiwGXnZivt+V1qWxFf3iXo68Vq6JqqlJHjpFbPmRmlKOjeJF4arPXYJN6YFtpe3aJc9K9u2++YVlcW3t3YXVpa2m8dmodMXFZYY6HjbOxT6eQwa97gSNtpIVsmcCchWXnzlinfGuSpadyWnqtim+T2ICVfMeElJ6Tc3KM/7mKe7KrKEqTgUy6gIRnooRdZx+gRGPlbj5LoE6AVYGQhFq4uD+hPGpVIWF3r13HdGCdaWm5wZB5cYLaolWHrEhna8FpU601koCItYKm8GSAkveRjXD/gHeOfAdKiLJmtYOMZYxYjGhe7Sn2g1vau4RB0mDdMq+2d3W8oH2oXGB5jI1Fpj1tjt9LhqekfJXeZImaAaV/gh61VT9nUKkjsTfseseaaKEXduRXnaiVdmFzemF7rl3Qh4qezu2VXbUmb1MzhJU7nVh43V3fWEuFMsZodaU9Ne5Tl11KMJ1aQ3C+2E2ZqG1WnJKdoHudM9qFh0l+M+iHkbFUqlqtb7qcN4ZPluPogaIGcLKEkkuDu5WWK4kWtoCWf6JOK4ZmfbJacoFAl1CjRomKn2Jlua2Ee82AUC+5crmQjmaOvHc2CLrRbHD/ToZxOnrpfJKndTFMQ4t7L4iQbDmVbKaoekt8hXJ4gTNEk4tzcXLCio9QeElAu4WGfG5ubpV8Z6UvJHOKlrONGmSllmRbVXC1izXBn5BdMrxyoahYfbCAoV1Qkz6haboBrIeokmNwwp5gSad+pYWRn66szUeelaulYJsRd4Frokdqa52UoMlzeIWObWCarOIFYKWJioSAuoQ1XI6lTL11SMuVYeaIg36An6ABZJVzpGiOPcWEbktCW0uSeLd8iLtBmUtQ3Iq1lXNum6CRRWm7drRtS8B7c5BPrpB0RGeoapqUlGBnjGWBhVdYloVwdVeLWaG4b2modFnHknVZmmTLnqNCTp18RopsfoV3rXluVX9oirgIz3RZNH9Vil9mlG+NnPNlaHGQTMShp4OZhHKwNLqKjoSaP5uVW22UI7tjR2eNTpB9um1Y/8NdiLWNe8dzmoJwjIEMj2qPkVtzcmxMVpVgPm6PiYFGuZSdhmq7P3Vnl6OVWzyKd5Chephrnz54j0qVJIJ5P4tjmEpbR7HIOzlv6r18nU8+b0+gm6XJTGe+njLjhZOFkXFuZmfURo9t08kv2W9Ek7FDnFMnbs4BooePhn+kkmx4uyKHhjcyazmTtL6dUmpKfYFHeXerkG5xuqCrhGqjVB6awWS0nlp1aj5/s6JpE5iSjHwkT2x8qoa3qJY4sqxz142po2g4wHc2fH56PrGHUwM9XWuyyX+uhXnYb5dRYMN+qXqJn3NlWIKRf43CvVt8aqWBOsuzTFm8kk9ZTd1JdqleuLCCsbxHbGx0xWt6JYy1ZoQ7sIpEDVnIzi08a1qFdUNxwjWG/3VDZpuSjUtQf7kkQ1Vggnl6STSkqWihsznshFqjNnySmEySSqx5imB8YHxcdZXUnl2/tHdfgXNfyYyKo4V+jkeXsfCWo5R8YHiGe4BsUpJ8PpughI1j5Ztdjk47l62nMJmVbba6P4KBk4aXjYFrhdebl0l3jMaJQ7JdM6RChJnGwjaMmIe1kYivw59OX4hmz4Hbkh//W+qFOdq6qEeGWo+OY2KIZGheNaZ6mm5phTGGl3pZVqSBc7N9MZKmckMpSmr2YlpgkKqKLExGXIVUSXiWWYJeQY8FZpF+toymSlmfrOmcZWPCpIilUppcknSWfMhiYHuDZYdPhrCUk69ctjp5xHpc/2eOkUt5UmuBp55wcKaDnWCVXX6eNrRtSY5xbaRbk4OoS399SU6GFlBAPIIUl6Csvn7ERo/XbY9tLPi3mL/bSbXJvomTVcivDy9son7QlFdgbZI8UGA8VIK/upotYops7sVzujloGXxbo4hifX/vpKZ4eV7IamyWbdjA/7FdaLRdm6NPv6Gne6t8h391plJsgjRSoZfKs8+4X4aeqnk8V6g8uFVkj1payc9/m1ZYe7Nae4F9hISbjGBwaplqWadwj5OGdo+4RZ+YbHPLXqBxindhr1ObmJ1nictZeKhMj0KBsD49OVtVibBldYvOr39uj4VvjDhuUHtjtU5zSEpQwG7Tk4WIgaliimxyAal2kmCeN5kyW4C+cYdBnaxvanERn3OTSW1DS2KohJqytqsnOWRcA5FOvJrBgZm/e8WElZID4Ihemk6OnFysYJChn2pAMrG6NJZl8i6qsFuVlVGxl0hcfI4vKYy0VmSkloCEm8aTLyX/bmM+mpuQrXSmbaqiy2BafnZFt5fAdZJUrl2NiyyMjl1Smn6EgKJIr4ONknGSaJWcn3qOVVyUVIlil7uUnodnW27Xk1qycomHfIeMfmqWhX2Le5iEmlZyWmeXckl5ZaOCcItDkVWkbVVzYpGIlG6gUV57S4KkhoiLca9we26TaX9pcYCwZWGOj39TYpGWgnmJeoZ1eFpCg4h7imt0/3OHs5R8Xaiegpp9g76Zg6hSX09waa22d69/b4+JdU9NuEPNoLs4itVBr09z1M1kTGqxSG5NBvZbfZicTR2XZKT/xXxNw5VkbsuthqxOm36HS0DDeIOhd3SXh5W2kceddmuEeFRnjc9PqJ+dbE5xdOWgJ3+cc6J3o9NakXCOlkiCWjihXK2ruNEt436ExKV466azcIxTcmnEdWGVillPqHDDVI2Fm5KR+HyPfsZXsWrPYqnDW3ODasNAUwwBO6Y3iKzKYz6m3pB/hISv30WGvJCMSmRBXbWrN0uVtj+p/LBBayyjRo1pWVqSZYA7iH4/sZgohFKTMbWIW5N/L3BWtieKN1VM68qgdVhoooNNUI+W4maKPFdSlpOlR8R5YpmrVlV2047pdXShBrxjhWLPGB50ZHplpX9PKFrs2169hXKDYs1edPTeX9aav0u6B6/ec32UpI1tSHhkUyKQzZSGT7eamliIdYbSzEe2/L8utSxwtrKa1+JhQFpyhj59/41GpmRFoFnWoVGCC3ONY5aIS99ewY0rbHaEn55xn2ep1JFej1ymtMehTqh9qkajxMWmjLR/ccGHN35zULJ3eZZucXh/62RyeX6Th+6Ce3JXpbN/YmVcgnFetIdTgU45iH2QI4dSgFJhfXpKiHJ1P1RygmiQqYuOjV6aSQGTnmy/d6u5fUques5IfHKUITuZWohpc1FYVYCxjWVcj4KGznh0hap2WpRYR2lYU71clU2Zc0CEc4Wcgk+hepNsgZeOX5jKWIABjXthksgqO5NxoMybXj6c7ZZ8VrZ2tWidhKw7ZJOcfbuInobUcLmWL4SCwKeSlWeFr0p0n6ypun+Zi3aFjWaHWEfFFEtuRZzdq4ttbmWtEYnBN7FuhbVgsnBhfW6kRoyJiImXmH6XaICetx+YjUySPGm6mnudert3e0+fcGdqL7p3dGq3XReqPGaNSZ6RqEgxgFlUdXdaeIScW1u/dVFranFke3B4WZh9qToje9munVRxrJSSc3eOq3Nno8NBlmSGvHj/llqNUVLRn1WecK+Qr5sscMA9bi2B2SNvfqV7eJSzhIpdaP9yj5aulON9vamgZr/JlI+Ct7OjOryXhXRy1VuWvnppod2Xfpdiq42xcJKyZVE1i0p0ibFSUb59WdhchiyPg5x5h2XGSUZxsmN1d4p4w88pVVyTZbSqj6nXeCdqnWeBx45yh2eodbOpd8mqQ7eccKNqWTZRLE+IHmpZWLlVbL/ExG+rtnFQpUrGRFOMYRu9UILqeW52VpB0ckxeccd7YHLNZmyleZmAb7s6wT+xc8xdfIvA6eZkul+ab3Q+0Htku3tEh4Uucn+Iav81z5J4hHJNn9BV7juCnFFcXE6Xv5PKkm1qwI91ZEG+R295gB6HezaFyHpMiJV9dGlsfmB2rZ1bYnd6p4HZg6LBeIWQhl/AhZnApT2gkjVsYv91Ta2FgFy0XDWWgbqmxnQ4bz0+ZKgollt8Slijl1qJpIiFcGmtcIW1Rrphu6aNw3xWg5FkO5aesG+n1X1zzTJljiGYkJRZcJaYa2uMfpuUcWZfcKSAV2Oqu3GavGxIf46QcqmGToupiXVlkpRmbmmMfsVrpbR0gbE3S751dwF0l21zhHRqTLari3eUk5lke0xvQmJgkqFneYJzXVuZc3eOfk55YXlqq4ddgI18eFhucYWpo7tIkq9khHmPcXZXZYDEZbSmhmeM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47dclKdoZaSTalh4g58/v2FnrWnSTG58ZWJm0SSMiV1Zf5JCnmhdU16OYzS6uVldmYmEkm9Ld3JffGN4b8Jye6fOooJuYqqUbGuZXH2MWbGJOFdxcl18yoSYk4GaWJ+PuIGYd35pgVFxaH1+nW+DeGezUGR9h6+hgFTyip+NrHapqJ5ub4OKqP9iYZ5rhBvJTbqxfZqGNmS/WnyygHhCRse8now/ZjZsOGWvk41WM7OGpnB9XJpbcoGlM22AtmSNbMdceSyGhaqcdo2Ok4KAl5NjhpSKaperhGSLc6KicJSnmsN5iZKBRpKJgcdOvXhooKtbeYqiqlprWr9vnYSFhciXk6a1OJSLp2RjTI5SVEyIc6SBvK9LpqJoeOmCf2FMb4KhqXWZdHN4oKR8hqhvov9ncXJCilpSi6xvlH2moUpqsYGJWXVUdrSrgXOnkXO9nm3feVNukJKEkoNb43ZchWUaqXd1X3ExRkCBZ5RtT45lepJ4FLB40UsxikWMnKqee42Gu6I2dpFoPQIqvF5fVpdjYFLFRqyPqUG+tp6boVmctNc7G5ZXLH7LBIU/l1JikK+W7H2OcVU4vZxYXztjW42mhZ1vWoWbeXCIh9agqp2gWWVKlZKi/6xueHdsiKiPgZaEMo+dgzHEbWaF0/+HmOaNfF9slNl4z2+UXYizsLTWl0mPn3LpVVB2VE2PdFelaktjkclYdLeqRsKThlNaQHuevYk+T2Gmx7Z4lV3wZXKccnd1hVtdqod4Z8WdaaxIt89MxFhqt7LSXlSTY19twZeJakTJl4S6gIx5WVZwUnr/KOKAm4xwM5JmnZB38IuCr3ZwNLeImchilXbHnIqei+tnh1KFZsiHp8Vml3ppcnxae2BYtIl/m2R9aq+WsJGUicBxemaDS3NSiFRhs7uBtKlznY53mINEn4hVV6ZqaECLoJzTnJ2ggXpHf4K/WoiCsEbGTYu7asiGa58oYaipb6ZTgFGAIVE2hSMRpLiGdYmNgoLVb4qnso5dtGlLij2Qnmauj3BgxnQSj4ElmAhmzb6iQX+NZsSvpHOBuLWnd3J2pTZXAVI9UkuFlZhT0IVtdZNVPn6IVRN1o0dZj59reqaBzbljKHGemVdipZeJa6yaZdFhhpodw6qj0kSIhYY6kWmLcMSLc1llZ6NScaiuidfVjIxIp/9Su39eM8OIk1K8V7WMmnyTKXeDlKx0counTHUZp4kIy4CCHGughHeAis1VYVWcS1prhnteK2Jlc17YvHAcnIymXlFP74Gfm1tRiofAjsJuzILTfEITZ2HGZGCGZUmdjSjXg52GX2BqTZqoPXHppv9ocXuJe6BeV32kvi1NjFtuCYVwf4trgXmriKqZSlVTgs6CZ3SjWHq5e9Zff0xIin99oNB4R66rSp07a26aZIRucKaQaKI3lXc2XX2BoZl6WGicmX51lVZumneSikqDV2C1hUdyZkiofCpvqWcyZJ2GgoR/sFyblmFmga573KmqaZM/aVx0xpigjZVxQp9nb2l4jpeItVOQkZRd2JMpgJ5DZohuhYIBjpV1lk6dgIuuaVCwf2JpoGxjXrGTl5iNY01Ra5m6naOInoqfbIRne3VoJTqYwX5jf29xOHxuY9J7ioWxknmQcH10erN5l61BgGeSzYFed2x0a4BQXXBlrXZsjKWAn5uGSYr9c1UUnGejeUtgU3wrXk5KXI8rpHSNlHpXZUuQtYVnTKM1aJ6DmA+brVl0k2NhoH9T/551QYKx5lWKZUyMbGt5eTQhY3a1mHqqm3Jmf1Gli4qRrWSbWHyLZSJToGxTjXCQSzddNKYQfolqVmSLoZeFdlpNSbWbdYhPh5xrp5W1fYBqd3xXlmKpbuSPk47BaIp0c9dbt6BPjo+QqGSCLYeXhHyZfI1YtouPdH+bm8SMWL5vpuKqYqc5R5OBV7FYhJdhg1t2RldQZmiJg2NQc4N7lHTIop5iWJVacWBXfmmHc2KopIK+U3eUaXmRaZwB1H6Opa5Lv09SkpQxkHBtsnZga2CdoGh1p5mS8F5AzkN5X4ct/32LbWBggTk9wb5ndmhymq2ZnjixVCzZYEJrtqB/W0CnU2lkYB41P0GGWbUxl2TBQsNbijo4pX6/cHaDiptQaXiiVmZZc6m6ki59f5l7t8GHme1BmoqXzkBvqphacIKWOaJmoJFHgLa2i3yfXGqUZ3BRcF2tj2t/uaRxsF5LWaCutnSXm4Fb1aB1akxjXn5RgaiOhwF6uja5qXgnVYlxmmOJWonMcIqNblF+e3x9r4tXZ6ycon94h3+8fIeBZi2ugGe1WmWGYndPnX1orY1tnnB4PIVeaNxETTmLxMIzbplJr22Jb7+N+W+OR9ignZGSYEBSdZmqe099bpZ/cYlOo2+lkH1Zp1qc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jnyYQWWpX7aFm4WjgppzcZqBjy+Kk3eYM4F9dqmiyIpVeF+PfkyFj3OBnWd0hJJydoKYm3l7nFJfZlZaloFLhoFjjIpsiYubuWCEYqxVr+G2PDakrqazdGmpzkeGVKqgbGpTZ6SLn518WquNRhDTR6iYnpqSgKgek7d5j4GdTXKZaAGsn3FefIQmqL59i52pu7CnWrwgdV9sbnm7sVh27l+TiVOIpSB5OYeIVGNtlFp706+NLW7JmrtWj2O4lXODY3+/MLSFSoSQXl4tuXnHa4d6dpK5s35ci5RigJN0W7Rdor5bQNS0dF+4wXVUYXWIaZeYiGp6uUXR7F7CYXlqj6uMkWWOb15304tJh6vHKnKma4/dTaxzVDpsyE6RsYVPlReWsIitYY0htI+ZmriejLuHUMKBkJNPezaex32ze2CPf0RwUn9tmGqP/4kYkHxPfmHFaK+1WG62Z4uLj6JIgIukZqOwYKpttV5Me4kBfH2Eq6y5wpOBtH5QU4lxoFulgVlLusKXgX+caUOpg56ri0FleKSnbpqPe5s8doiEepGOpG1qzll2mWmhl27FjYhWmKBnm6OhZpStXsRulHCLSoHFl3yv1WGmnWJ4KH5hYl1Bdbhil4ujjZWoeoKNg8phqV2ZX9S2ZE5plbizfatrijaadUNLtZtvoYGbnHtmqouhsV+FhoBue2d2SjiwhjVcsHgmaYBSeoUBJGzFXG6AY5RIgGG8tJBlizJ7lkmDV4qeqWpnsYVnTIKjX2t/SXOmelk8habXi2aPpKVujHx/sX6Cm395jWJRQ1agbWl8fV9tlz95kF88gdOiiJVybsZhYMeVjpxqdYppeW58l6pxU2V2biCeiqOwSIOafHKidFZuPl1yPpeKXWOXpP+GWYtYSWJklqllX7+SYGKBlc5qQGV1bUhqPV3GZnJ7QkZlilxsa2M0bK1VdUGGlWVUpHdjZ4ibeFgBY1Zfe12heq63drB/aJqnqTerrGWDQGJlaD+XkmOinoqJ0qaEcY6TYZqUpm1LHaSGgHCXZGJ9l1bNzOm8mImAwF9iGYhsa5+PfGmGlFZ7sbKbajWQtYqIwW2Mh5uIRFB/ib2htx94kmCIlIiPemiDnnJwg1Nie246e5VPonmMfJ2XcoJseopWqIqfqX6ErUO1UI9cwSsmf3Cinq5FiZOnlG0dIbeLgFluc3DoX252jzpwunVx1odwT0txX4medHt3V2p9rmCajBuk/4qWpzB/J6RrfnWaQoKvjpCvsWaDl6icipU5TlN2d7KWYoiJl5KeS5LGkkt1WFtvS3Jk7oeBXqGyepdilY1bpWt3kKOf0FhfaZF/pSadsomihI1TexaXeLa/pHmroXRYVW3KwLuCAUZzuRJgnOUqwDzhllKanNBrhIDNzR9BX0jfhGCqZQtYgaQ8hYOqT1mWQp5QZLBofUuUhm9IZGXyUFya3MJJuqyrcMbLiZAxaWGmXEqKrrZnoLx1WHhTim17PExZjp9v06xpcOiXN1k0q6V0CW+tyKmUJMCliNKhuG6f4qGjLlPGqIOmtm0905lQZ4DagAp6lWBlf5lzU0WYHXTDbsmgfNV2vmd+/3WoiXzFa5nARVmzaWWun19mX82Dd1NwZJdMZXRYUqSMxai8XnqQQ0d2Wmytf5WdY3yxhstxSa9ZbadcYENgtnxtfHBeTlh67XWzg4Ytb7iOkz9AhFioXacBnsN7Y22gl/Gei65aipJirUBriGGCeIaIkpK/cV53hULjiHtTTFeGkWBvaHjigIWsc2ZfYZCbgo54alZobjKObXZgZTKdgYBkgYNpmM2Wvu9niFWIV1RYp7BusqTVQDVr0H48wLpjZVfUuHLYJJEYmStTnH6ex15euJN8eDbM9I1flXjB4nt0i7gkcXvCP4l9uOmjiPSSjL9USpaD1MiRkH/jaGR9k0aaQeTIopmaPZ1R2UXbq0l5/9WCkYF1VCpKpWSPh1W8Xa95fbyTjb1biZmCYnJ4sXRYXq3Gu5eFq3Glb2qkFniih6FjdT6QSomm/4CZvXaUmGp/iW8/lFx0oGFvkpCogFC/xPO+q46ZiWhbkIqRx4CBXZPfk3SDOXYoPtNUiZJ7SOakRUOQTolTilptZIdtkbkFMJvo2ji4bLl7Sy1rwD11m2OZPb9ja29VVIGDnMdtY0xUYFCcsJtjn1CVdFFtm4NzWK9ZleSZgbLRuWpgR4w9holOS7p0pJiut2mYnJxPEJltdsKFhoWymFt4mFWddztVuzs+Z4injMWZWa9dkmqGX3CzSXmqgX5bc1RUbXX/ioWGb6pkl3Uoi55nT32GVoO2g410Z7upZ5KupGSMZ6l+vXaocG5jc5KGp2e/kKJznHlceX2iXYFqpod0hnZ8jZmqi4WvbGudZXOPRIVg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eoKcsIdzP2ShyXZ7YqmApsp1iFBRpWFjddBsdoxDarFscmCHhwGHk0tpfKEtaF8fc3OYPJcmlGuCXZGohYRkgYKCk69ooZBuSlmyVHOAj4+RYG2Hu1zXlUOuu2JdoZJHZzxhyIMuxXFVzD95oJ8Qry6YX0JrcZ3CoJFalnBObqiZi5drcI8+dYymb8wTgXiBekGLaXxBw6JrxlyHd3KkrGGKh3yNg3eviAGCWWzRmEaemrt9t6Spg5FmUIJBcne8vlVom4nCpoXEmGysn5dUfIzVpm5gc48bWhsYMJFnklRrbGNZpZGySFNdf2leXS91NKtMkIyZVFO1QTmpelWYiTV0loRwjrCdUF9pQnGngo6Tcpy+wrKnYjYtmKV8/6SrkHBjuXp2eJt26Oa0cmeZYHxxYaaEjXBCtCespKZ/nrGiZbKgipt8knj0iGtHpnWiWW+Ha1Gajbl5XsV0n4mIdox5q5yPBKCMqatheGJzPFxtM0bDmrY1tmGbLZZViJSIim1qAV1aXidjW62rfopt2ZqLSINfo1Koib2KjrCMeFhuZ3+9opKbplucZX9jN325vGFRbKmYe592PaJ8f6J/kQFMdkxyhcVegTxvkGVzucJSiG+hdHs4XKWXaUp/T3TFsHpoUdWqgYOdWoKkd2uAco5V+KttbXyHa1Ftm3GRphqvo3umL5B9lqSSnGqBoIl1UnyifpC/vnGcV4pp9VJde2qgaY5MqLKalcFuvmZ3pmRwxylsknZQjZmbg61yRn3BspxNhytZr512tDyflbXHgapSU1tshac2ebBWe3VjYZV5J4AgjIqCkzU5orReZuSVQYBPuF6NRl2AO217mpFlkaFDpaJoz5tKu3eKeqV7Vp9gk4wm4J6YyZGalH6JaJefAYsuWL5KZ7SQsniSOiqARoPAmq3eWWhwvnyTp5aei2Fsg3FWlKRHdWtefWibbGR+jGtmlnN/TnmQiGpceLrCiHJQ/3GHlZl4z32BdWZ5ZkF6QmVRddJsX5d7ecxyaVeueZCejl12mbp+dzyQo2OKPll6UouYZ15vcXGpgYySiSi6npxsgIaOeG6laICdZlhbZYF6e7qtYD1mk5F5WFV/VWiEbKqFomtQXJjIZ3Z9uHcuP2+xSXKGYleIh3BlcLM2b8JTmWR0eiZliK+JPMOrqyZ9byOVmWlDnzVlj2fstltl/4DSZT9kl6N5zSknbFChhtfasLq5jpN6d45KlbqQjchsXE6pP2Rsqo5aem10BWun6JFXdp+zHV2LRFR6WWByL6V2pmmObK+jmVhKr5tYn896ojcmdJCMM5KTqcayilydjEiqVHavc5uacy5crpLgQFpO2FKcUIZ1PtT/az1Qe2xTfYiGi0Osm2m03bt6Z6axYYOqqJSTip+KdIt30WJwXDxGfpCgXZq/j5SFjV3pVZBpgDFYg5BbZK+OKnGEc71QW3R9ZGNWmnGfZoZ2rUhtu5iAuHZUiJyEbaJ7jn2vb2uplZGOgbhlv3Joyo2Gz0xdo6YIjIelZrlpOLd1pX57h792T2pOdqpvjX9ydHWGmJFrAVKniLawmJJfdkxxwX6SiX4njmfNjJp3bVD4cnFij7M6TWbZZEm5yytwSHw7ZLVwbAEcZnR2kExIS5RlfDyNdL6erF9icH6VbGdjKZZYfjmycoKMm6eavKpldJKjdppng621j5usR3yfpnPcg6N4eWWMfimTh052kE5TbYa1Q+xmUpQSdKeNOXEumJmof3+Z3Z5VTLSiYYc1kINZh3B7WYuSdTSMhqaie7WGlXM8coM+kVSvn5l/d2yetW2zSn4BoaO0kqZXlGZyonOmbaIYiJeSXoVyf2uLwGp5RoWOj6uDbWDGmoxznK1u0n9luExlaGpzhcaIdHmTnJ6gg3GWanCHgpViipSetbKGzGqah1asfo3Qf15dSay6k4orZm9csoRmXYF7n5BflHOkG6K4sV+lVqSLk4iXo6F8apiFjaZkclnEIJiHubyuZLdYiap1a2xJcmfDise9rRIQTT1Yi3P/n7uKn1VtR3JMaqR+WYR/h3VPYY+TmMkwZINtYqBqa6BMg42Dm15ykKR7d3yoWdB3Ya6EZah6mqa4mIqKv4y5ZkbZiXmRmq9uq4TdbFhtwlBkUp0Wn4Vfd5hqyqRBWZfORXtaNF2kim/Aj4CTvZZH1zvMVY93h3xIWsWaRJW24KGtHJmWWXOPuEdfy05t0lResVmgfCgCp2s/2lleaDcvT7Ew5fdXVMOElP+zXIpg+oc7j2Fkols1mlOEmKxqiddbP3dtc4VMkLVypZRTiJ5/IakhmLpNcU2rYn47fxF4mBpYSnt7aD5qTbmS0rTaPBuvyVdZyYNwwIFFUVKNe2+JmU3Xc2KnpaeHSAFEc3SFmJGhjF16Ka5ZY6Ovqm+WiIuGXWJWwpycb3lzpKp6g3+xokDNetZmLKlox3CVd216io3VwILHw10xlcJlkZqkaLCMLsWthWyEy6ZkMKBWX5SUkaTcpKmfS6O0j2Z3hKH/hEp8paqHcYxapd4eYKGbyHNSwKJ8YuORr4Vl69VDPO1zfbJ2mmOptjFxmnNvklKqOHSnjH5vUnLKdE+yhVKYbIcvgHjKuUMmGbGcVK2DfG1JnpGGOqihfoZjZHelZXeV/9SCwVuGrJyruLY5kdx7Yptyjb/Egrmcj1CqiG9MmqGk+WhjvI6ETGx1bIXHYqV2rHiTa5+IcY51pppZz5aCUXdon5lGVZe6Y2lDjmyjZyFbszy3y1+OSI+Ze4ufWHVUcqRhQnkWaGGbc5NmbmpyZrFJUkWNfYSgiGy+dlydXaCxO4KTXZ3Lb3mvk8uEWnNqgql4QIdQbpqzfKJ0lzxqX3pRS55gcphbeUeZkliIAVfBgKNLZ7C0VJqxc6+Ne7epjMpdWMhMHJl/b3w5OWJkip3Jb5pmwo1Raqtnbldl1irZwqGphINqb+bHx4xmSVZa0I+TXaRuO8N/bdM8vsBfiTmwfZY7AWKjd2ZwmWhuwW9aX1eYqYh1tkwMnGB6mq7sHYmASstfX3appIDDcKB7hbK6j2EwK8t8bnp9iElXT7ppr3hOa2pRSu9nG1+Waq5smnKDrryMMpY8PkZfmGKihahkvVt0fEMsapwjrJRilo2ofqWTnaRyW2urtHNYlouddkKIWqS7rrhE3EqFhtiPY2MrloiUq2jXjJSyYofImItlt5+OjHOub7WVe7JnUkWMmWdVoH7St66nvXBqk02LaLBCYK2aZjYc/6dST6qVl22pdMY9dI6wn6qVtHJxgFyw5UqdGsrCY3+JmHtui3uWZGhvm45ralyG4bWRQo9iMYB+fmh/Y3J0sXqwsYtQqr6Vl9wwrY6ip39GpZlsnIN5v3mzeEeVoTjFsniDfV18THZf1rSSpnKFtXxmbGCCdLG5gXdE2gG1ZWZ4h5BXkpdsYFpTrXaHcHygZXyylWtpa5B7g3Nsf3ZzVkqPeT2ZqZFjhoFMdZuO4LBRmIGCtG1hmqJbCJxEitqhe4mZzISTy8donmIoyFRWVmKTspJ1wV2HgmVroHuJmFmwidwpoFp9bHGoWI/OcaJ3WEnBuKQtcsd+gHVfNXR3PYqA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a4BpoytthFWCRJuJk5NPhGR4fXNdP2KNrJVaU1WhrLepbohvgK2yI1cSRJhxPZO0ftpDjtlatH5hkUJrQ2fygHqwoWxtY7lqbLGiioIrgM2JjT+ltKKlvFe1iY/INwF+WWCCfiB+bU1JdSGNnl5Xj1eMPU5hZmaBluRxboV+eJGya5p6u6gWkJOiXIOtJnmLaZtrZ5p/qdE8hXNtkqSJzXmimGxsnaeacHaYjIdyuFmHlaBtrIpgnIp0epJJonN1TpMiS1d6lkVZcHezentpa5maQ4RefpxgTWxbro6TjlpxbYGVjbSBgWNRaVuvpFmof5NedqfJv4s1oHJoe3t4ZUfBeShRSrGrW3UBXZenq6A2OmKRw1RUpnlUaClqanhdTV1ZqEl5VZuOZJ2eb2eybWCnQOeYcaSNrXGkjmpnxCNTRktxl5d2m22tmrd3cKSFhHiCo4k6T5mOtG5YkY+DS7FXZ2qQpJeuZuBXxKW5qmiEUGBSRWq2zZ66rpJekL2OYktTQVJ8U5NaagGJgJmWg4ezgoZSaniBcLl7j5m7gQGcP46oVJlnQnhZcWS7jO6t1bmbsbqAa0nQzHywi6Vpd01DW3iC33myaYmQcaiCdKinYFW5qntbeaFsg4ijLn5ZWmnLhVxqOmKgXGCgjGw4mkB+VlYosK+AcFV7hJtobIpYJ4Fha1ijlqQj7IHMb0mOqaeKPJ12iJdvB8VHRLpTd7PbW2u1Il4XebROtWptvo2aRVM/g+fpfJy5rkXDq8NnAVT9uVJEigmDh3AruLfx0qatiFJJlZPfgKwvV9tFfop+gmS/cEx+W1ZyYmmpPyBqk0uWe5mbgsV9QhmkUUSbbo8CeWVjPZJWtHP/ul+TMlgupkZJvZzYrmaqZMSVs3nGh5CyU6igdJ+JcpjPe2W4PWqQl4osS3Usmspui1i6/7myfTyDkj93q7Vc/4BytoiakYSWrFUqiUWLiWC7apSrKa+Pmqp/qKFzczCFa7Ccl0Vxh02ObXZ3qWSOXHF2XzNLsXiEOnqNsaOiWaJnfJ2DMJ1wVKNodIr+NrZGgnRSfrCpqWtl0aurUNuIxoZIW8l3gH05e46vbUuvfGaNqHfBPX0siQhzTdeUjkCBZGV0ZVqVUn3oVH+9pQFFesB3w46FioV/Z8GBrWFtnjg0unxLd6Myn0s+pYOHaUO2d4+TecJZfIaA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pL9ye59uXq1vgJVNXHaDyoKJj0SWgG3JiFGTjK+Wo4GIiV2Xl46cqXWhiciJs4iFl5C5g5GGV8yGhXCQm2FxWICGW4xslIaCg2KWe3ByNLmFPWXBgZp+AVZek0d2hMDArZljlGFA3GOky098c4A2Wk28lni/WmOSxHKOiGG5w2JWuXWArnqgTLKZV4halUGvhEyS0KeQOsBpg6KSnItjl5JwQk5/oHN7MX2jpDPX0m7/eXraCbdOblqaaqemrYVhgHKBf5G0goaaoGnNpFFXo4eAZVFrg0hidJNzgFi2ULKSnreKeLVEvWd+hWJ7VoZvpDKgmT6VmoG/hiOWqEVebLqRczm0QY9wnpdiYnuFt5eIt4J6k4mLh3WMpaijcj1oLX+WZ3WKiKjPbZ56fG9DWqCHqH2mnXgnZCSZbcJfsGhmv1N7eaiw8JtYM9i8pNWqqExWOQuITZms3YZfd4+GqLdzpSKHlXa8ZmxsVYRnq5lMx4y2uoinPnZnfJxTQv+Tf4JJvplzp4OlfsSAh5z1nE12uYuMp3Q8f5aad6rraHTKg6YxqWme/6+NYFu3j4K0b2OKf6+QrdSXsmiEpDEhgKFsULazxZt8s4dYb4RKd4xOb4CcU2VYyV6wa9SjZJexbDvAbzKupVd7M7RfY2KwOkRwX0u3UJ66kWh/aWZ1OoVwb1RSW6h8qI1skGqTW6TziY+rPYnAx4uIkUScXsx9TGKaqLcwZ1p8XaBqtaJs7UmacJVcjHuNss6PgIZpmUujkT17VUaVf4e8rp1uj3WQne+Dd0DjbkKwe36iY9JcaFiCcFV5dldahmztasDMi2R/XkVZ/65IXo6XjKSoP2l/lKVulkNQWmdHSFZXY1WNZWyb1ZSt5qF8is2Za596l8FUc29sN7BInSpqlYOmY4F0jaSFWW+JRrbGcVh6yzCvazyfUsJqfjV7SDhulGGCtHq4g52WU4O6OL+rtT7Yydl3PoRAodNWfm5Bim+YyFFFP5lwdK+embZnElxUrfemW5p2ZU8B0liDcnWjMq4dm6Koh3BffpZlea3ibqeRjpW1krpZp222gWCAc2WcsY62R5x6c5qWW4vBgaOafjs2c3O/esZJpGhbUb9bo3RHb6d1mWNKRV+Swp5VvLE9v2lNUJa2Xp6DVG5zaIk3g4x0hsu/knd8oVqNfoucjaixaWtt3Jq5aBlSAb3hC3zRsYtSYo6tAbGkfXJye0GXoH5oWMwlwmuZXZFSxTEoe61kiZtSC4KWi2eZpbeo4k2Ffh5tao5Fq2xgi5RXaUx9Rrpfl840douNh00kh52jcMimoF5pia6PXH9oeaxnT3VUNnN7D9l/aZNjdmd5SWh+gKmYZz3xsoCPZkOWMk2qoZCiZldwfSyvr0Jx0MJfkE6cpqRqeHyAjWLLo8OAqFgXVHxOO3Fgl1KWjYBg0IWhioa2I4CHyi9zm6ic3JZgUoiQH46slxduhomrc6FZt2hZ0nO6hKJIesDtWHOLao//26B5XEGToWBicYA6SOSTRFdLMH2Vip6cjX+NmF9sOD5jXZlmZqHKWYhUrmpUpHqhXKKZnphjj3ySfLeNXKBQVZWBsXA0saduWoJKnI+gpjdUj2iPhI1UTv9+sHJ3m4GAdKSVn4BkpZ5ky7BqmZ1PoUvxeXyTcnyLVF+qYG1wfYCdmZN2SpGGeWeSq4pmjnadhn50fJuHlIehe5Us3WKGaXPhYW4ukFEuyr6BiKuGLS2SxHTBkFdwSEaDd2+QsKuWl3WTe7Ypu2pxvLRiiWmCdaeAPYumhH9Z4G5zgKK8Pm2NcLvReR9Bx6y7j3WZgEQwxLxQP58BXtayhYSsN59xzUeKiupooICQwXGmYmv8q7ecZ2KlfJJ8lYGJnI6hTFpTdICvrZqe/4tbnoVwn5SGa3KEc5ZrYKyDk5uRYY2kk6FTgXZsblyBxHJZXdhcV4K0oGOIgZt6WIingJlqi76iY4ynm4F5f21ef3B2jWaGf6V1iXJ6W4qOgUGrfk9sgJJvdlV2qJKKl5Jnd6GwcmiRf197pZ6G1FNhaYOWY7Bku1mPV8+ZgZKCh3uKgWM6gGmAX4d+gYtfpVhucGa7hKaGjGmNdlVLQm6rnz6fco1+PYaelsFxlXKS1JK0e8NpqEJeQHl5jHM8eKLaYSOTW3rLcrUBY2mPXmRhqs6LVp1jbVxgj3hkjXVfrMZpqExuYGZaUlh8v519lXSJS3VsxWaydJ08mE6XXXLdhpGewH2Z0nF3AZSbIrGhQe1KhG1wrJ6qU7hfLYmCNa2XsEOIhUWYd4apfmGiaXGocW9rTKuvfJW/il27jV2NyGDJiVVzb72fZpB4m5BShcpJqZGMbqS8k3qPamChUnqneZdNgWhhraunqr6jYIx9klKOrrODo69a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AaCQqJXNY3iadTtzn5ZOe5eaoztVdHbPugp7gYm3xbQ1HARDeremiXRuP5WXoCiuQ4BPOm8wdtp1qW1pSZZOMq+UcZCyZofqd3cXXL1iiCWMsEM0WcEpOIqwOrmbP4meoGc3e8lUaFFGpZWa03ZMYPOQgTt/ukypcWO2v4xwkYOjY02NWd6goiOjhm89L5d3p3IBs3GIfoDhZYWnf1hWkvqaLWK8QYeDjbxGs7WOg5bSQoG9Kp56rXWUhcC8OmVIfGmys0EzaqqOl4ucgGBBaliRk9NBj32S3YYul2Jgb6ujTStarlmwc3VgQdNsfRDqWGSEeWV6ai6FepZpzoROdXNiYp2JbXzCOmuFKpBwnTmFaVtGc4lsdz2MXrm4i2xUVKnB83hra3F0gZOGznNLsXZbXGGJYaJ/zoJmUmWGwZduf3t0r1eRf1kZaNZrb4NgnZldb1dlgY+La6eIwr9Nj1+VTHBYSZlcc8N3AV28h75Ef2pQoXyfe3xraE/Gn98zh76UobOoisiHiYF255ttR5IxVUZdvj1fKoQhPXyxlYRvVj1xYeSbX6Ss/4dya2Q2typyju8lbVi2eJyQNiTHeGZ33XuqXqBzZVOICn3HabJQemjGVIBKUrmSbaTSepFmq4LNk4dvHW5jlamYlZuBP4Uwi0JhgE6Fl3KYgGlCZECnbn99iF6KrGWIlmqVn5WNc3+lsZhxnp7/aUhaa2XZWpSUZFiWn1pH3HJwfpalVYyxfWWApGqCermOYWyQZFhWX4KshnaZfEC+oHR4u2xiXrlyf8R1epVimLszWXV2aqGTjpWLZjaUdJ5YzW2ZVoKMdqByg2airpqwhG11btKo7ZSMXlSov7N+aqGe27lmm3SyS1+br5KdYYNMn56Ll40pH3xQOYpeWEC9iFNeZ7BoqTOxk/+EcZSJdVN0mMJzS4F30Jh8fWybb5tgUFi/fozBhIhQlFNwj8R4h8Wf8mGX4YWQWNGapDxbP5uj23aKgpiyhrGUoKuNtNRps6RsiW1TII+ZdF9Sb0RXoI46klhvj7Cieql6T3szuyZTeLKVhIOtjH43XXKCYYCEglFyPypma7mTX2m0sVrkYEXd33Z2rJd9x9l2NZ6NqHaQgVaQe4+MmUGNXf9KVHDJNXKeim1/kKC7bGVXg3mBoNOTjXyTdMF6fDO3i4iGgJMBe5JuWcFtTIGR30OfRy6qJNFkcZnaTUFWeGU6iTLV4zWhX01FboKIgHedrpFcqVC6o7XPsSqmHakUUYmoT5lmTnRnq4dIkKp8d4KedondNWegme6EXo5uPn7YsKd9R8jJmVKdmq2VdBadcayIEJJWX3fcZjFrrJ17KnNviY2cP6qHh2KIc3agdJq4U4CXlZCDfZiCcZB+UbGBmoKXbIpafpNmtmtZiZefVmZyinR8U7aHSHtkrIJoJKmrgkRzi1uagW5bemtwdZ14/5GopLt6mKFplpSCbJmUvaBka4xnhGmXcbtpg6GNqH+blFlcfYKugpx/yWB2aI5iooSMUpSWQ3F8ipPlJRpsXGSWbDFbtYgycYl4Z15vcK1mkZjBjP+5fGqacXe2VTVSX7mnNdWdXVmNeGSJk9acqMBvsG1muJCTarGWg5KAjZx/eU1lZ3CjdHuEPnZdVbmjRkdSaaFgdmpaYpuMfofErpKwjkSpe1eweYOfX2iRc2Kooia8WUxnmldSm2FppVNIvYtCak+lgKWWdR6Do3+VjoiAYZ1FY65pzn+Nxyyjf5Z9d82+upVlM3+DTVe4fHx9WZ9wZYmU2lPCRBV9k3MB1HRcObRecKxTiMWBQX8kxIl4hidTcqo9i16Xhu89XIxWZ9W5WcBqb2+kXm5vQZ6V7yizajcyq3mZtKRlh62oVWKupGqaUWaeemaWAcpkX7d5q4uCY8VOh0eXu4FbknZdhVFWcYqsS1fGcrVviKx9tWTMS4ykhX5nx1GGlZh+gYJaiG+YpIZnS5yXu3eKf5+KcH9RY6l/fp7dbnKni4B1hLNDTHubZKHfxquQfF5+mneFQW1/ZSuAeUq1sXZzZKOcfrZslFaFek2syoGctJK5eu+RYYkndE54iD5PUFI0Rq5cizxGnrNpUK6DZ51qpm+nQ6R322lOgVU9v0iPdIyH2mRwQmTtkT5qt3VVf3aLkIl5veHH34KpmVyvkpFlcrdlnHy1zPtCv4T/2WzihcCcRpXKKodChmt5FGWWklBXNmnwYqJ8axGck20+fNFFo11uQ4KXZ4uUmhY9an0/VpNtWIzBZru4xl1Fh2xy7qtgc6SGaoOemFIZXhpjNjiUJHiOZqm9o5CatFymRj/LfY92N0q6qIVBev8/enVXbqy0VA59Rpi8MIZjx59zfc+RlX6dkn/us4JZd9GkpV2NhnBjZLZ5vpZDXl+1MjW250m+xjangoBSkziRemGlq1JQeKY8fU9SSdifYq1Sm4pfkXmzfHtrtGQngnuVcI6GQHtHwZwXxBlMaIBWFXaC5LqqsZlwTC8rioo2kg8BZYt4gLiPnW9wm6cTWpTtpoScsZpVh5uIMIJfkJt5Fmh3jG3/X3tmf7JalLPLtpI5Wkedf2uflTJeA3LAPZuEVIdmkWumVW+yWnqIUHSQmF1Wh613fIZ7Vld8cnOIYnytfmtIwuVYkKHgDXOjTMV2VIGv8Kh/18m4WUt0hWpgV3WVcFtWbGV1NSR1SWlgVbGEZz24eqyJjGKic0+GLo06y9l0/61FLOJip2eVPECu0HBqnZFximiNTJSroG+tlJhSRoFPNsjDdxk4UrfG3ch/BfVocXxvVPBeiFMzdqdNjV2RRnEshHunT1aIdHWmx5OMl5LYu5htRtNiuIQ1yK39xtotsmSCJiFjJYmEY/iOZ4ppOU+2Lw4bkah3kMLTmU0+iZVNTKFIRHlZm09YpJyFeJWbfdVUeVWEUXWVzIirtJprba7DcGG9cmCtUXJfOp9MgwNksTRWaG5qq6B9LpS3g9iOqZVU42WKhpGWiFmnnK5xjnnGQLO1UnWvgmVLVTOUb3dNxaQ7RZmmjTWXvG5/d5X/m3iNrZOKNmy6UjqNY0GrUKUIdnWhellfd2+rkbtkzCCO3pdcokmFpjmScMCwTZlrT3NgccRDclldxJtz0kwtY1eUE3SENs5XixkwkEySP/JvOph9I8txrGgtn2qcw1JDM1AtdI2Zu7bv0JJXuKWo0EEQY7c5/414PV3CtGU+cXE+V489iRSHtL9ojJIiym+PVIFwtKDYmndp33r/GGhOl65gorJNeGdzeazIM1iSi4+6Ms5zjaKokHAYZYOwhrl7oMVLY291OiN9gkY+ILWfhZpu6I1pY7izt9aIp4tXqlxgnaiOy55vFHGWlF6qfIBgc5KigHaOgFqFyZa4eLIqb3+TjpetSaXFfq3BX0F3qH5SmYBCgH57hJouXj5kXISYnIo/qmexcZVcfWaZNo47U5FSwT6FnCKpmoU4WjCMmHC3ap6MjWpSWaJ6d7ODgrFYfYOPQ1aITKRyB5ScecKFgkrllk1XwVyQVv9eSoJzeURlKbedf3GFbpqlgUeJslFIwIl8enhAUGR8mUJivkOIVULsb5GUZLjSpm/i0Xk2DZBYXX1dmowrW32TWY86duRPbFV3N2Br5J6gcIpFpzOZpsNeorImiHQ/mn4kTnhac4K01IdeYorPkfCNReRwaGOVN2OUhYWNcB1xoJpL0FKexEpNuqmTfmGpopOWxtKYqlCBR7IBiNiCd3AB1novJY+RpaxrhX6ZXGd1OBFffIJ8Pm+XbpteP6HfSlkxi1Z4D4WUWWfcU4tAZWrES9GAQ3xhgUusV71x5Kpnn2tHirplb4KSdmqZjk9+V39RlIxbeW15cyFqbbyVPHzLglmVZkhvZ1hpRjxmc7eDXG5+bp9WgJZmRYRgw3VPlcD+P1q6r3dRg5WiajdXVW6Al31ZqxOgZFaRqCm0wpKAfHJMeIITnaWK6ZHLcdescL9KbU2oTH22RmGSkHeBeLqyk5tZbZlzdoZGi8CjTJBsjIJjf5V2faSRqoGWRGqzrutYnXdzxUOJgI1IXnNQi+tZn6crajmhhXh6mpUBv35Mh3uVZwiBjXaAoGp7nC6lVJmghKaTbXbLg2Noy6SfmD9xX6MziidTg4suYTWUoq2Hn4hwh2/gqjycdIqRWmBqaI/S/7aqlFmJpIatqYt9w4dzuWtCaV1Ye3OWcUlrd0WRbL5mj3egcY+PXRl3koJmYF+8M55CrLaWMk+ATlRaZXZpO3STS65SfHPMXRyLLnhxaGprna2TfVSyTz4+XWVHXt//hUmXd55hbrJUcjudaWg4lyx1NI5jr15fW4+jPVWVjXhkb4rRMoi2dHV3aMuWyJRqcUxpTXBzc39UrG2yfJBqi4VYnG9chLdiXlelNVxDWUuCeCYuTdbahJheQnVHq9eAuHZ4eKxfznrNcxFeGc2a1GdGN1TMmcTWgY91uDuP7pzEo3onoYgu/11uBHhGUWGPVaZKRqtfVD16Z4g/b3lrnqelXrWYhHXKWZKJpmZ8knH1sWfMVZZtuJJeY4dCPWLClyu2zoFLtI2HfpT6XpdJJbn4oglyfh1hgyyeS6Q4eGl0bcaUmJCSkE+tRjl2jk+3S5OySmCXhlubltq7f22cNGGaYKaZvVR/Z6v/gKNIq1LNYm+yPWhwaH17X5V3ZcZbxHKcc3c8dWqen39HmE3APnh3SWarerBRm7F3W9p7hnrGTmldcWuKlDdUQE6GOpdjykzerKmIPpNkiaWHnD6AnGtfs3HLyKmEvZBqinuYbIWaokqeSqb/fYZMoIpwX5N5mYJVa4N7PYFlkmCJtWRsS4+Gc3N5gX8/ioVjh3RemKSlhH2iYi+kX1VnpLdllkHYkVuYbmFQhz2vVnadRXy8MLiqpHp8V7dpZF59fW2BNTmaRJ97abS3hFmYpnQ/jWCWrpYjjWNwampfXXmooGNQfUd2obw/q4FqHx9wiJtplGWLbHqPeoS4m1qHqZaVJ2t3e4h4mWJSWoyJgkusbKNRuapOTLOOhGI5WUt+ZnGCcniep9aaYmN4aVaSzphxUaX/oPk6abqSfFaLc82qdHFXqi+GTI5or2d8dzePk8iMi8mCr3lVeHJNggF4hZNbsWJlm36omIKMXGWVeoWjmqKWV4eoi0eJaaKCs4l1VZCYkEFKTovAs6d0O3Jnl6fjn2aGg7mZoH6md1SBW4hmjWRBX760cLFDVJ1gWK2seJqhn5lYmIFjcGZUSsOPXEJ2kLnVVJ2ZzEFbXGVubdWwYp3Grpm4e86SZViKSVl0otpZeIGGcomyqnWelmBkkJq/jGKiiZJ3o4bes52ceI1Xn56bZ55ppOaIgnJlmof8LXCgaZCfdrV6AQeKOGONoGZBobxInUt5em2MV5m7UYJ6kH1ZTG+XgZJ4lZaGf6wZWZLV4JLCX35gWoWOu2ihI2COzD8urVefeIdDeliMcF8oxbNYs5KNoWheA7DIbAFmoHyDR8jQU0Rqc4uEYnOBXEOMhtXAQF16IIWlnnhmfqiaZW6yYThmY4Zcm25dnX8/vsBYZmZQP2evWFprh3g/aW6CgtlOZQ2ckFmjcp19LHCEbhyKrHlhXYOHdHxIXHpmoYYhMm9p3GmaMaF1dLSAWmpxXpN9pKaqi1+ALa6mYTvAaJ9iamBRX46YOVnLU0CVc4LeebFnXICummi4igFdh48qZ8SFhGeZnGCnk2aBtHzLhzpquWOXrJSB4UyOd8RPg02PaHtMi6qNu0pZ3lOAQ0HOLsWpr3ovZ+JKZ2lUckvaiHQv0Najq1pyroyINjNQtJVWj3aVR1A0inlTlSp9b6Tyq0xhaXYxdXmnmEWEb6CkeHeTlaSDVMCpOatRpUNkspd89Zpcp0+mXnGFmJezjdtvVWRlAWR8AsCWjsxsbXmpRad/ol9yd0x5nFWLceCgkD9qrBFkQn5lnMJ9mdtbnTZyjU575KVKfGtqS5d2bvOkmmGNuJTGZsVOjkdVf4pkfLZuVKyINs64h46be2lTZWtFcKFtuKB3IpF/dUKVhreEjGm1cIlxxEx9AbFJkJSra2t+lFK7hX6PubPJpj9bZ01tkVtnZHuwi012tYRxWIFtgWLcV4h5Lnqef1SEeF2CKLZ7FWtptmCOj4RPi2YgWk18n5BfqpNHqDDhAqmSpjaucqSHs2mJRj16a591enFGb3hzZ3kDmQGRfFWTCm93MKHceE+LVEold4ERcF+OQnebY3SipZmRj4tloqUYvp9qZI6PZVYL2ayJc6aKWJNgvqtGmcrtqkGamKh8pWqpdmSBlIh+kb6NR36jcodpgf+dVJNqmGnfl5KHWFZijmdyvH+MclaR8VqJcYGuka6JnoSAmHF5JX+FoolfhVMmYZeFiYJ9VGlXxZrCo4RuooKTNEiAYXm4RpO6xF9ObJ2c7d9ws5FER4+R1nE3fJ17MI3MuI+BbG9YZTamt3x5iJCXUGSvYouDX++IepttTZNr+c6fipdYb6iEj65gATZszWyipYF1DnNuSHFaiHOxlIOsZttpr2+gK4pysbdvjIFrkWxmXpc2x4N4kl5+WYeKe6CPV2qCWIGPUEF8wKV3X2thr4F8dJGninqDdZKyg3BlUFdWaYyr9oLNXnGijRp1VspXY39hiT+qv0+4godt/6tmWl6tj3RsfI+RbLhead95UV+pnkdyVX/DjpuRkJpTcqpcPoyjakg+W3atVXVZc3iE5ZdkmYpR2zBdmH9wtrl9W6R9l5mzh5tic8lCzniWXH0pqa2okn6DnKyLeZZ+TJd0dod7n3FaZ157gKHAh1mZkXyumFpkUotulHOelpVuq7NwTVLJebtkjW4iTUJ3r32nhoKiQ4g8kmnHfnOBUVp2ejhdYJe+aE5QbyqpoaR+h4ZbdXu7oj1cgJB1or2Yj3HAj5NTSEK5Wn8zkrVMtqicZLsBSmavhqaFhW2JZ0tSdoNWgLBfeW6gx3KgX4qoP0J1W1llb4c4iwtQVnLMsf9HoXEXZWaHgJMTfmuhK383b1U8lr5DtzL8q4twdJaTctPSOaSEzR1khobIPVyfr2GMptFlaKxrbj8rVrVPkMGzR1ZhUsxnjAjxb3FwX4o9FulxqvtBJMcZOWZz3zKjrKQks+aRKb17d0pMnolYt16xnSRyUHxLWVKMeHipe6BslXefnXJYpX99NqmzX4+skli9dmhmdJZcbopjlaWOm5Z9u4mqZKyNhXtaVU5FPI88K26C/7N4mXxmkIiPbMlukH5vc2h0iYdcV3xenlBTo2BGWjxlrHaXhIOTUoKvaGt7e6XPTXSDeqBNa5yyh7J5e5JacWuIhV2hV8+Yan9kjamsaJC1sm/BWIRsU7Bnd25grqCRXIKpbn74xoiFjqKVXDSYi1qqYq1Bcd5FiMhexUBPnUe8dIaKeco6jLfRS3fFjihUr5QBkFKpVr7ehp5ckS+sac92XWJ/Q5t1UkuJlGB0Zm5Zi4+SYJsldWdsaIFzhKvBuKithMiuoGGLfn1irG9qaX5xpmv/wBaPTYlji6x5bbuHcpZxdnpjg3c7d3ZUc26SuoRiO653dlyJmNiUWJOwa06QnZpzZZtXl6+FhIiAhIeYkatQhVR/pICEgVuYqsCco7XlUmprbmCDcchWerTJqW1zgXuadpSor6qCWHnaiX2rlHt0YKl/LXyhfrBhRliuQX2mWnFujWhmrrKuX52Km7JvkqVaeY3ZsriIjI5eoL15cYxGSH2UhoLWb3WS4KV/WXlr74B5WZtePYKIaV9XinoIZDaAY5h0jHOuSjeJdU7FiEikZf9OumRkN31KlI1igImIf6LlpCtURHCDg257lItgO3h3jOPF0X/GhZhDyoySk8WvM3ChkkeBvSfRmlJll4hTYdaBVqxtkfH/eG4fmTiATcasWaNtaYoKLn57XlswXWU7s1lOoVOzN1GIbmO8lmJCo8eAPXc8wkq5uHflWXoukuD1eqAqYD43PYPGIniTZ56y4k3EzsV8QF12hTVXiFCh/3OIWoJzh5ltgHphkNWHfXCdhmmBX5h5WVl/Smh1x5dNfbpoSVNpMJmAVX1BZW+PfTRdem1/glRnU5BzkaHSm8iDn3Rhe4aDrrvVpJgLc/a1n4k/kluOdZFzam0qt8RreFh1lqeEcXxfpXKMyoCXiYq7Nz2UpU6krqJehWc0hI+1b1p8ao2XfY4l3bR9ZKKqsb1QSYVgpsAsklxs5cVdm38qamRwfCl2xIdigKRxyWOJb4ygr21tp0G9eYajnVVmZD0vVFfhW46jmppwdbXmcKVjSHNXRUxzli5uY16XHIGIaaQstpwotK5sIqT/kZk6oYSWgm23qIdKSkCEY9NZd399in9nUFKua8eFhXx2haOZgmqtmoqbrmR9iouTwn9AoylzcHl1j5G9XbX/Q5mje2FSXcR+jaJhZ6dsfKe20jZUMZStZYiXqD6bgWSmp3tIakqzgLafWDUTQX3kq01Onk+j1qSFkcBrraWi20mrR8elSkdbcqxitl9onYGcjwF3dWc5YHuWgbFzjIA2g1JCqms3gribgJKGlWFvmqd8a4yKgFfBi0Nyd39c03qEeI2OsHdudk2FbUy3jHNEon6RtbtknLajeoFze4hspmWEYpeIcGKBsmGjgkqZimm6ODZonmygcJCzs46em6OmfJl9j2mFedN5RzKulGd1cXJFrImTjMx5o0uMnW01iFdsmaOBdoWaem2bVmSCbWSGYDx/sCque1GTe3SEYLZsVnOgx3NJo6lUjHSbcTGmU3CbqLSeaQ5yfIlkVkXIbTmimLCKr5VsnIutaXNchbCRnmTahkQBd42BYqeXnlOskaqFgoJNtJS4Up5lUdRbVHqHgWCIYYx9hnhvg51ykYKWY4eFsGp7hESzTJdNkYNWjmBvVFN1mtl2hp2agm56P5N/kMyIbLpgiIqrOYKjXJCqsYVXgCp2iLCHa1chaolRaXY1U19mb315wpFogWiBb4qVW2pSmKSPhK9PrYCNmTWZAclwwm9/7X9/dqRXsmyWhHNKkoaWYGN6nECJoIigZ1KGiYyZDDtyl29JoUujKmfBiZiPhLqn17MKyICNSkpyfqxsXpymgVOpqcM6jYu3nKW1eUh0d7u/j3VSaFpHwkZqYX9z/0Baaas+QpN1kFJqgoSw4hivgqeEtHu45YhKW7eUc4xGYJqnpKOVjI1ybr+cmIpBk1dqdU3/yjy7Yo1wopp8a5mThrK+inF3nohSaZqCuo19epOUrXPGl250k3R+mWxOuHGRpqCfZXOikFiYiYGMTYEmc3Oag2mPrUWxiJB9uK3ZuXySgnF8XmCecHiqsHdiJCiZqaJVurmQWYpUe1BuX455jpd2l39VtG1YKo6cnSwpVk55f4ONjLa4cWUQfklxlKmBfXJij6OJcnZmez2Fam6NVI6ojgFmmlQ+n1Fg1lWLi45+ht7ShImHYJCTVz1hkglw2WvSm1OIQYzLRrS+ZpqwtNGCaWmOpWuPjIM+PZrDmoyTblPxnI1idnLIdEN/nMN2r12dbFUYb2FyiGdaqFNujM7MiaSAWa6UeZ+Wrq+dG7VxsMSrV2pIiAptglCnO1N1zHq5qqXNRnNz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mXldfI6VpWpcqZKD1MnHcGaPfXhXRUcfhDZSbZ1nfKiSaZh8yaWWqqCfV62bezlltnzHd3lBj5xvAT630bpibp9dtreNgXa5ZMA6fSSycYydnXOUhWKSVbNnlViTiI71c4eGiZJdoVZyX7IcuTOLioh7h1msWaeLOlaE/4WvuzocyoSMSr9jw0lyZWm8dJZdHWZRiV6Nf79aYplTsa+Ul3kvnLLtaztXco5jl1FOS52Vq/SPildVqVhKa4lJuN9qnnLT0GRPTk1xTrySyYlSlnVnkZeOR3phqkxrcIKIqZtObZWfRmW9ZqBaKnhuqXWQxYZNhm8JRIv/SnuQmomFh3yYhDSVYnLOibCRIViHbn64VoFHT2mZcKabeH8sNFNWjaV6a5xpwp6CYnl4d1d2oFltVq6mb1XEexP7rDF5nqBMnTVR40aDSntAm4X4rX+WUJ25VZ5dhCS4XqZMPVpaYKSYbIxMvmEBY3REqS54kaBUwZ49hm2Jn8yCoWKornSTgFC3H3uEhWGMnKhddKNldYePX7KgnotZfXHOd4GQirKjXGd0XYiAuPc+vpQihomesXxompCGXY6Xpm+xZiGahnhedot/SF6jXphsbYKUhHaosr1WaYh9xIVbwnhaYmedqoloZYFsd5v/YZWBxVhes29+Slh9gFtXcnGWfoSFdnqynqdidVSNdKygo5Z/aW65sXQ7OrNvptiahnGDfIuwdaJjj71roVtzbrs7YY+lNXxlc5d5k0BqfGrjqYtjdnzEcmB4l4GNsILUSi+krZVqjk52xdKmuG6IoFJYyG6GiZ5QhH5xgNqhfSs5AZt2g259K7mTqnx7f1v6h4liZ6iAzajMOsCIlJVNuChlm1w8w/BBdmFOIo4+4WJQZGRux2OEJVVYR7p0S4I3o2kjdklPiWBzlyKqW1KdWqyxbZleSpxLv1tYS5GpoXPPgQGYTsahZHpnSTyip1BubJJodqFil0+oxXyURZpibXpicWByfXqhaMaagHhih4ihnXpGno1dum50TZFAWHxiaFK0nphrg1uCglOFhoFyKYdy33TDWneObXlvhamZknSCl12hlJh3lchlqYOPTVh4s42hkGWdeXuCfXGBgManY7KEZLqhMX5/sJOKdcR2YomkYcmmp3SMqJnHu3eWgHFyfaKBlXmWinxweX1gk16FiZKYYJhkbqV6UXkZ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m3SRhrZNQ2BatWOglGm8bF6sYIpBt0KuhpslkHJXcKoqcUnPH3L/srcvg4fGr57NjbeVU7b9XbgxdqBROHh6lIQ4mIKAlGR5U74BJmOOvHiOkPSulYabaI9xdHB/TqqP9X8nYauHTaBACQ2+blhDUVsxfKpsvMSjhLimiGeKNHqPTFixlTFUh5YpC2hZmchbe5CzSCyHp2NeTYaWYYaBiq6gxlRWQmi3tpBYaaCfZrO71f9hjV4jTsSwZayL1YOFmi+ird3/hI9RmSSPY7hpi3K1im90laxomGinokZHiDpok0eQZYKRruRjWVtbV4deUJuN95R0mzRBgF63bFR6T6V9Kpucs0/Aq4R5RyXjYoawma57ZIAobpjmnMlxYL6mlMN2nXxJ1LbSimBykaVGpnuujyixqWb5VVd9Uo1PpnN5n4S1bZqWu2lkeGhLlXpyQ1qwZ6uArLjehYxYQhqDwtZdZbCXazyOPXNbNGlbbaaKgMl46YXCV6/HsHReZGaEilB9fKmNnq+VbnNXbXVoNVNdd1KMUTNsbZh0fbO3s8qhm6Rhj22kx0tpbKhb/1N1hpGj27d5gWuXdoh5cXWJwIqIyM+oqHqCi1N2U1aYnJGXS8VnwV18aHmbpqawiKWZxYR6vj5tb4ORkEI+sZNXaZRHgJOOi5hUtX/DQHGxWY9/R1N6qLKbiKF9fYFPr3YsYdNzXzz/gXWmdkaTXU+Pp6VnlIWAkXZaSON5fX3RO2uZzJlCmJh+urREuEF1bKppt512u7m8XY6IqAR4ZXWJb1ChmJqsxoNlXl56j2pagFR9i4JibY+Bh0J+SBmJZ6x4eYSKh7Nrlz2ZebeEfEhyVW2gc32Tjpu6a1aCWnikYmGHammOh55YfqOSlnFidY1nyZSEoJReiaydkINxUnGEi5v/ob2CsY7uh26q0paiX3SYp7O7p9SvqZO1UWNvX466ezqQeHhnuHlne4BpfH+YjZ2HULKMlZZhs41cV3gkV4CFMU6EcHfGYoXB2i9xe14+kH2IlqtsZDzJirJxY3i2drpkU5dDiGR8wHWdYjm5pLyLrX5tVNiP/zF/cmRfuHBekWfANs9u3K6WgVePpcZLk1LdrJBstI9qmadtVZxbyS/Qf4CiyXOGJmlDT5pB07XfQGkBrqlXqNFYVSUx2CxIWVFturBjicaepL3JUF2VKJmamkrggY6vsWdik05c40WEa3fInVQdaIqJvIfDm6HjfKOKjHNRfd7KbnNbXzOqi3NxjNKQqI0pR4NCo51edqMnP0eAWI+Jp1tWVF3rRWid10anv9KfrHxBqrPG2jJePDq5Zz9OXWZzRpgmkVGpkVxUiYWkaVxfO1SDMjyIt35JodtYo0+BwoFUbWJVunJIaA1rrGaxSOURJqqtr8qfhW2lQ3OWav9gkKFcQ9qqU2NUmJebbZCFhnbFT2KahJhYZXh3a3FmdbJbhmFSTLGiem6HZ4Z7hGhMwXj/goNmiXF6cYhyYYNfkmd3iXp/cot+VqCDco+JYHFuTIBvq8Zwe2uHipg9e4epU3VbVqOPc2+Tcj19hIo+cmCRooqdnHtNpnxrVJiYdaqDf3BrsI+RvYylbqOPY3OPTpmGgWtEhIKKjI2lhU2dkFxzrFqDeoaaiJWLsLOTi1WBnI+jlf+on7qlULFRdaKGRohSPzSLmF5blGVwjahmg4WBlGZjeWh1YoF2UliGjpGeuK11hHZLRpFDVGt1sVebnVt2kWSnko2qpJHEm45emY6Xe0FISzyVOYXAh4uSua1DqoaHd8Vsk2Bvks2BhE6Fsp65eG6/illfunWTYVG2ead8qUSZgLlvZqx5fnthkKhy549SoI2NsXmPdWFufO6fcWGHiGyZmYBYc5Tbv56gjGChkoSNcYmnqWltw4WhdKNdVqCwfL6Di4pWt5WSl5WCSpN0mn59l45v/4COSyjNUHJ6h3Kwf3mAcWh/mX6+vNRwiJtvN2l0PrF9h36rZ2Zyja2EOZ1urUN6dT9RKIGOrYe1Yo5OIMCmsZRqfGWseDuMAevCb45sixyMpNprVajFa9yVpqKGapF+nZakJH+suqdea6VBUmaFiTHHglg1wFm1gsNPC01ZQ49Vhp16bYVjUaSBfnyNR6hqjGd1xoiZoG6OgIhgqkWFjdWnkVWXhGJeMbF0XaJxa5aMxHlNAUqPj4OmlIqcqLWxn4KPc/ikeVZsi5uFbYWueI5YYapOXWCean96gcF3hKLKeJxMj3mkZS21aGiQVV12m2GQm7B6pFjQh5qyTnF7k0umq6CRn5OUZqCBhzqgkYNpj397p3Guf6eSYmhqin8q/J6vcW+jkHx11k1Y1Z5fh3SldoK1lKJGjqx7dJmVlnRyaoR3gaOSexd+e5GSrm+Ck5BjUl5neIWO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]==],
    b = [==[hVmlpkfajjo54Tc5qRory+6piFlMooghoP0utHh2lIykxRiViKn2k6ypqunXmbhXkxxJpmW93alvgJ4SgJrMmMoZkj2KmY6ae+00tPnZqxlZvvpK//oQp2vWcHi1lR55cGh3rp4prdh1t/nhvSj4/bkgo5wFe6iYmHjLn7cV0Dg5mmq8i4mRvouNs2mPk9lOgahGkO4sWuy8hRqik2diqndjpukGkRnVxIt8nV4RoTrC20zWqMsTpT8+u+ippi99gSenaEgqf7dEc4e/fKbpdZeFdackjJWqWPajZndEc6aLYjhLefdahxSCezbbe7fIcDbxYfhnYKcdmEZHgXdtbiermBdDfreWb7dXgffofcc0bBhAgSdta5c6kRfkXNbXfybhZSZKdIaPcTeHeZZ3Wqa2fPacb5fee7cTcrercodrcYccXzZ8bzbda5blgXd9fngQegeNfcaof9bzYCghX3fMcPfqd9iEdPXZd4bLaAdjcBYseqZObYa4bsdKhNY8eyetcAeagWfwbsivdqfelZlmhJf5gagCe5eGh+bqeNeJj4f5gydfe/cObvgwgZiLfOf1bveqcuh/fbfrcUkCccebebf4kiiBeFeHj2bpfUkBk6iQc+jQjfdEfukigIYAiehngziWeidSftguh6emiwjah6d8gghdgZbogmeJb0dGi4hPgUf5lPhRjnc9fvevhkeihaotj0eVgSZcgffVaAcRdvfHhOg0eEixeOekd1lNeRlyeObPiccSd8gcdngqg4v7d2vOU0c3rpdbjiN93edsukrJBsUvJJFJRnUhb2YEEJLprqVnJJU4KYQ8R6R0P7LycmiYrLk0QWvBYiq0cRi3ZK02qoeqnHsJYiW9ZdQZlkSgPnwG//L6aj]==] },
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
