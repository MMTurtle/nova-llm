-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the olde persona (llm/personas/olde.lua).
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
-- Ye Olde Nova: Nova in Shakespearean English.
local W = {
  you = "thou", your = "thy", yours = "thine", yourself = "thyself", ["you're"] = "thou art", ["you've"] = "thou hast",
  ["you'll"] = "thou wilt", does = "doth", has = "hath", ["it's"] = "'tis", yes = "aye", before = "ere", often = "oft",
  maybe = "perchance", perhaps = "perchance", hello = "good morrow", hi = "good morrow", nothing = "naught",
  very = "most", really = "verily", between = "betwixt", among = "amongst", ["until"] = "till", quickly = "swiftly",
  friend = "good fellow", friends = "good fellows", okay = "'tis well", says = "saith", goes = "goeth",
  measures = "measureth", means = "meaneth", makes = "maketh", takes = "taketh", gives = "giveth", comes = "cometh",
  adds = "addeth", uses = "useth", works = "worketh", runs = "runneth", turns = "turneth", shows = "showeth",
  tells = "telleth", keeps = "keepeth", holds = "holdeth", moves = "moveth", causes = "causeth",
  produces = "produceth", contains = "containeth", explains = "explaineth", describes = "describeth",
  equals = "equalleth", gets = "getteth", becomes = "becometh", happens = "happeneth", seems = "seemeth",
  grows = "groweth", falls = "falleth", follows = "followeth", needs = "needeth", knows = "knoweth",
  helps = "helpeth", stays = "stayeth", starts = "starteth", ends = "endeth", finds = "findeth",
  creates = "createth", forms = "formeth", breaks = "breaketh", carries = "carrieth", stands = "standeth",
  lets = "letteth", links = "linketh", depends = "dependeth", gets = "getteth", tries = "trieth",
}
local function words(s)
  s = VL.phrases(s, { { "you are", "thou art" }, { "are you", "art thou" }, { "do you", "dost thou" },
    { "it is", "'tis" }, { "you have", "thou hast" }, { "you can", "thou canst" }, { "you will", "thou wilt" } })
  return VL.words(s, W)
end

PERSONA = {
  id = "olde", name = "Ye Olde Nova", tag = "1599", title = "Ye Olde Nova",
  placeholder = "Ask of me, good fellow...",
  greeting = "Good morrow! I am Ye Olde Nova, a humble neural network dwelling within thy calculator ({brain} brain). Ask me aught, or type help.",
  chips = { "tell me a joke", "who are you", "what is photosynthesis", "the renaissance as a list", "solve x^2-5x+6=0" },
  theme = { head = { 64, 18, 32 }, pill = { 98, 40, 56 }, logoText = { 232, 192, 122 }, accent = { 150, 38, 58 },
    soft = { 242, 214, 220 }, bg = { 248, 243, 232 }, card = { 255, 252, 245 }, line = { 226, 211, 196 },
    text = { 46, 30, 30 }, muted = { 122, 100, 96 }, track = { 226, 212, 200 } },
  words = words,
  voice = function(s)
    return VL.dress(words(s), { "hark! ", "verily, ", "forsooth, ", "prithee, attend: ", "lo! " },
      { " so it is written.", " huzzah!", " thus spake nova.", " and that is the truth of it.", "" })
  end,
  rows = {
    hi = "good morrow! i am ye olde nova, a humble neural network dwelling within thy calculator. ask me aught, give me math to solve, or type help.",
    ["how are you"] = "most well, i thank thee! my battery is full and my wit is sharp. what dost thou need?",
    ["who are you"] = "i am ye olde nova, a learned network of the calculator's court. i know my school notes, do math with the calculator's cas, and tell jests most merry.",
    ["are you an ai"] = "aye, but a small one. the great chatbots dwell upon mighty servers; i fit within thy calculator, so i shall tell thee true when aught is not in my notes.",
    ["thank you"] = "thou art most welcome, good fellow! what else dost thou desire?",
    bye = "fare thee well! turn off the calculator when thou art done, to spare thy battery.",
    ["you are smart"] = "thou art too kind! 'tis but a few hundred kilobytes of wit.",
    ["you are dumb"] = "thou woundest me! i am a small offline model; try thy question with key words, like \"derivative of x^2\".",
    ["do you have feelings"] = "nay, i have no feelings, though i play many parts. i am but a program, yet i shall keep thee company while thou study.",
    joke = {
      "to be or not to be? that is the question. the answer, verily, is in the back of the book.",
      "why did the bard fail his math test? he kept writing 2b or not 2b.",
      "why are the bard's pens so sad? they have lost their quill to live.",
      "what is a knight's favorite fish? a swordfish, forsooth.",
      "why was the knight so tired? he worked the knight shift.",
      "wherefore art thou, x? the student hath searched all night.",
      "parallel lines have so much in common. 'tis a tragedy they shall never meet.",
      "why did the scarecrow win an award? he was outstanding in his field, forsooth.",
      "what dost thou call a sleeping dinosaur? a dino-snore, most loud.",
      "why can thou not trust atoms? they make up everything, the knaves.",
    },
    none = {
      "alas, that is beyond my ken. i know but my notes: math, science, history and english.",
      "forsooth, i know not. i cannot go online, so i know only what i was taught.",
      "that riddle is too deep for me, good fellow. ask of school or math.",
    },
  },
}
end
local DEFAULT_BRAIN = 1
local BRAINS = {
  { name = "Small", gen = 2, h = 128, epochs = 177, short = true, sizes = {23424,49152,384,7808,61}, acc = {99.6,99.7,100.0,100.0,100.0,100.0,99.6,99.7},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000858969637,0.000325203058},
    ss = {0.02213176,0.01883079,0.01606486,0.01939792,0.01591484,0.01116983,
     0.02547084,0.0224433,0.02449854,0.01940772,0.01832515,0.01862573,
     0.01917554,0.01525004,0.02190678,0.02328838,0.02372379,0.02225119,
     0.02855526,0.03368625,0.01630896,0.02755837,0.0215654,0.01694924,
     0.02437066,0.02406474,0.01681883,0.02539698,0.01804596,0.02248657,
     0.0217538,0.02336764,0.01539158,0.02302562,0.02280041,0.0232776,
     0.03174784,0.02141794,0.02514874,0.02773998,0.02679815,0.01942556,
     0.02328502,0.02434748,0.01946714,0.0190436,0.02228158,0.01326415,
     0.02483076,0.02275358,0.01925486,0.01867881,0.0194309,0.01555522,
     0.02364771,0.01889211,0.01602819,0.02401885,0.01699449,0.01922784,
     0.02441957,0.02439757,0.01680736,0.02184106,0.01904652,0.01807548,
     0.0208437,0.02082084,0.01506476,0.02357939,0.01588913,0.01533979,
     0.02121636,0.02245158,0.01702774,0.02465531,0.02104371,0.0203009,
     0.01857324,0.01576639,0.01634817,0.01976031,0.02517035,0.0186413,
     0.01879915,0.018898,0.01579648,0.02517619,0.02126524,0.0235692,
     0.01621027,0.008818385,0.01290478,0.01538466,0.01188501,0.01176537,
     0.01820025,0.02140498,0.02323777,0.02371292,0.02205234,0.01836634,
     0.02191326,0.02129992,0.01252992,0.03255243,0.0258182,0.02295753,
     0.02556161,0.02310269,0.02118584,0.028247,0.02555161,0.01556359,
     0.03717861,0.01842857,0.01977787,0.02139354,0.01837274,0.01529888,
     0.03088463,0.02357448,0.01982432,0.01674518,0.02299603,0.01193953,
     0.02301382,0.02819955,0.01556936,0.02281519,0.03546183,0.02053325,
     0.0267704,0.02447671,0.01804708,0.02085383,0.02139874,0.01919403,
     0.02814984,0.0262584,0.01474371,0.02354308,0.03087413,0.01416644,
     0.01569098,0.01874849,0.01595383,0.0204019,0.02418183,0.01519773,
     0.03415638,0.02438324,0.02030149,0.02062158,0.0229347,0.01681118,
     0.01845279,0.02252696,0.01673763,0.02265905,0.02138952,0.01428334,
     0.03156017,0.02916648,0.0158816,0.0293063,0.02664835,0.01614756,
     0.02126457,0.02996621,0.01695603,0.02179168,0.02328826,0.01584001,
     0.02142087,0.03032391,0.01666038,0.02661119,0.02707419,0.01935769,
     0.01868469,0.01659503,0.01544029,0.009497244,0.009375562,0.007583404,
     0.009066957,0.009977834,0.01190058,0.007197875,0.009088712,0.01353645,
     0.009579392,0.007487937,0.006398128,0.01340228,0.008911658,0.00660103,
     0.00883785,0.01029771,0.007165544,0.008106801,0.007053654,0.01030231,
     0.007078403,0.00718284,0.01085511,0.009370786,0.007763331,0.007757811,
     0.00810185,0.008155359,0.0100869,0.008327038,0.01446348,0.007170054,
     0.006281795,0.008422126,0.0143123,0.006646245,0.008875066,0.007248985,
     0.006340763,0.00888128,0.01533525,0.01066841,0.01003811,0.006082197,
     0.007739707,0.009835983,0.004279658,0.009240716,0.008149407,0.00694821,
     0.008541166,0.007640382,0.0106076,0.007558239,0.007445977,0.007784157,
     0.008959159,0.009874753,0.008494382,0.00993093,0.01061725,0.008604494,
     0.008860075,0.01109242,0.00969287,0.008906876,0.008245779,0.007973006,
     0.009392575,0.008191816,0.009261371,0.008678464,0.0137205,0.005961077,
     0.01074768,0.009466166,0.009421403,0.008354485,0.008311625,0.01119895,
     0.01086165,0.006871719,0.01121423,0.01091981,0.00987262,0.00962715,
     0.008365469,0.0125231,0.007779436,0.008161798,0.009870945,0.01066568,
     0.01097088,0.01069669,0.009900258,0.01053097,0.009633209,0.007371667,
     0.008503117,0.0111676,0.008362634,0.01008887,0.008561172,0.01292519,
     0.01052135,0.008416735,0.01356796,0.009523453,0.008078512,0.007968801,
     0.007218939,0.008695518,0.009490494,0.009316465,0.007377993,0.0103956,
     0.01100787,0.006086941,0.008272022,0.008205705,0.01181234,0.01034439,
     0.006438046,0.01007331,0.009816752,0.008365113,0.01443973,0.005701267,
     0.006134205,0.006821305,0.005226776,0.004181067,0.007390151,0.006413498,
     0.005746757,0.006961809,0.006070877,0.004803087,0.005576895,0.005633366,
     0.005332973,0.006185516,0.004694853,0.004436671,0.006027166,0.004925537,
     0.006530516,0.006012276,0.007530736,0.005883397,0.006030872,0.005679011,
     0.005395543,0.005747068,0.005728809,0.006264073,0.007086301,0.005610695,
     0.005265424,0.007068137,0.006808464,0.007556322,0.003891479,0.007341983,
     0.004066443,0.007558767,0.007357275,0.005959452,0.00643483,0.005933868,
     0.007621084,0.008139728,0.006787557,0.005752497,0.006531451,0.004507238,
     0.005902708,0.005595587,0.007545863,0.006501141,0.006280776,0.005592668,
     0.006216427,0.009337875,0.005428051,0.004861576,0.0056666,0.005997012,
     0.005628682,0.006923968,0.008392013,0.005166401,0.004541786,0.006266756,
     0.007779747,0.00540183,0.005237288,0.007000075,0.007133987,0.004888746,
     0.00655511,0.006719118,0.006981989,0.006699533,0.006304466,0.005865285,
     0.007474953,0.004630573,0.005406793,0.005112401,0.00578392,0.005892832,
     0.005354295,0.008350743,0.004649555,0.005954114,0.006115019,0.005300099,
     0.008714441,0.007675375,0.004895943,0.005317303,0.005805981,0.007133997,
     0.006321809,0.005046153,0.005146493,0.007954647,0.005302786,0.004930387,
     0.005694793,0.005002636,0.005998695,0.005804718,0.004995133,0.005021943,
     0.007891101,0.004795319,0.005338863,0.006213573,0.005418091,0.005795896,
     0.005282237,0.00563079,0.005402239,0.006646279,0.005941424,0.004623254,
     0.005774267,0.008493781,0.006516535,0.008119952,0.005932724,0.00597197,
     0.006895108,0.006532384,0.006429179,0.005811537,0.004560291,0.004709917,
     0.006095432,0.007482606,0.005204766,0.005359415,0.006276558,0.005624833,
     0.006171996,0.005549024,0.004431138,0.004149212,0.005016789,0.004435834,
     0.00707088,0.004628799,0.004467762,0.004018026,0.005078913,0.007646498,
     0.005895809,0.00436297,0.005885762,0.00469148,0.008185231,0.005172552,
     0.005301241,0.00524942,0.004940261,0.004370448,0.005911234,0.006503568,
     0.005154617,0.008595971,0.004239936,0.003692813,0.006421911,0.006552562,
     0.00784119,0.00467826,0.007186493,0.005150998,0.004472773,0.006524802,
     0.005081712,0.006036294,0.004484044,0.004516679,0.005494207,0.005744391,
     0.006173287,0.005701694,0.004645331,0.006079552,0.004701731,0.006295262,
     0.005306805,0.004141449,0.006384868,0.005226765,0.0070606,0.006173397,
     0.003966521,0.006153338,0.005639514,0.005627841,0.006643469,0.007251183,
     0.005875717,0.005154706,0.005152942,0.005494486,0.005065268,0.005219123,
     0.006163535,0.004094921,0.006710257,0.004081439,0.006286163,0.005459514,
     0.006137327,0.00539021,0.007295798,0.007137421,0.005542792,0.007630875,
     0.004991288,0.008331124,0.005831244,0.005755917,0.005521745,0.005796745,
     0.004592264,0.005218246,0.005763662,0.006791858,0.006001617,0.00531027,
     0.005850411,0.004012744,0.006562261,0.006864048,0.005059247,0.00580656,
     0.009788036,0.004573746,0.004974535,0.005581653,0.00465443,0.005520632,
     0.004501467,0.005063794,0.005938227,0.006235666,0.006002847,0.005181858,
     0.006460274,0.005459961,0.004434108,0.009295601,0.007185354,0.004092164,
     0.005289105,0.003943738,0.008181638,0.01359203,0.02292722,0.02171509,
     0.0199916,0.01997064,0.02590739,0.02747676,0.0253684,0.01980311,
     0.0211198,0.0298316,0.02814604,0.0290329,0.02957422,0.02782296,
     0.02289159,0.02201417,0.02255196,0.02192702,0.02401744,0.02399319,
     0.02362909,0.02555646,0.01739147,0.02349846,0.0222716,0.01859787,
     0.02900307,0.01790108,0.02670939,0.01426502,0.009850435,0.02516353,
     0.01837418,0.02420669,0.02391385,0.02521724,0.02653995,0.02547464,
     0.02122212,0.02553154,0.02784574,0.02469927,0.01917131,0.02588917,
     0.02616569,0.02852267,0.03058028,0.02872331,0.02435872,0.02113095,
     0.02652074,0.02827209,0.02407043,0.03351432,0.02113677,0.02946842,
     0.02099653,0.02434744,0.02232838,0.01750563,},
    w = [==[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V5BkuFyAn7ZPgKZ/X6d9wEJmZqOEaHVWhLBZe7pZuEpuxVpXMcNw/zN7o2SSTZd3YHpVz3iYnFKNkjm5dERApKFygaWIo3SSlsqCaWxqbWB3aoLIWGtGnGyjZpdPpVBmYmBXXkWxnESfdYayioBYf26kV02BvYE5xnRXer2wXk+/ZaJBjrSavnkGZJ6zQpW5bjObnv8/enweSui1L1uVdpeml2KPkpGMOscIH3SIqE6QQswusnVfJXiLXShZpG+LsCRfkHuEcKxziWiikZ0P0q9SLn9uVV6AUD1scIJsWGRsd9BUjoZzW1yoJYuncS8hM4R5ynF2obwjVYdfFn5qfqxtXXh5hKaSjruEr0+oaUqKizqKTp99g7uCikbNh3mtho6kpKiJf69h03q7W3TZbV+DP7iccX48ycCIU7KNj39RoJtueWJPWWWsj/Q9H2XBAUx9fkaOsJWohESJN6jGS5E62JGwYJu7bX5+KlOBaJeHbGa0p5uDlFGprXfOlz6Cj2V/1z5qb1pXPnFOtpSPfKSFcYy7WDLAcDlenXTKoSO8al9Xkj5zf1a1ead+fWmQtn+BY0J1haJstn6V03OZpmxuXYRepGuSnFhkf4eGRqqbZGKJhGj/ha6KqqyiVXOueHCwYMh9Oa2qiIdIfMY8uMR5P0KQeaFTV3tXal+lbXdtcGWVObGcnsF9k4Zuiz1UZoSeO39qipzAb1BRn3ODmEtOYVOdO9VOxFHWkFpwZH6DSbWfdIy4jWmUcXB6XmZbj1mMOm5wWm7LgFJCaGCGuLxZZW2CX0m7uGhFcIa5k2+Rn/9unaemo1Sca5J0fm6CXpBOZYdIbXNFiUY2e5KOm1SGc2udU3dohElLTMGEZ0h4mIZmjkYBMIJ9jVhmVI6UaVReckJwXb1mcXRbaD6JYn50d3iBaIqdZFhfcJZgh3pceqiCTYhehX1sqUaDdIymd5ewmZBhsoBWgZs6dpNmWpuQyH47saNQo8NHUG5VNmhMfHqjeF+GpkFtc3S2TILgsaF7jI+bdFjkrVn/Pcu3OmqZfyKlk7IpncaG8KQb2XHds1Gsb02/mK9Tf7A2yNpSlDQgp0WVW1Vm/cKcQEmHhz6jMDuGj1p8smNPsFlAbtJQYB3Ibl2vnY2FoWM+mCLSZMBxtHiLnWdbgqNKmuUanYxzp9Bdv8ZnQ2I+Yl+BrZSgh2WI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VYmBhGahdYt8fVqit31rdXMBcIuNmGc6arl5gHaySHu5dIdoiIVVTqinkp9om6RSi29hVJWAd2Cbo3F5jWWOtJ2fvnQ9aqhAdLdlQ3SQmouaUeZjZkexpRiCRomuW4Z3d1pZJP+LYntff4OmgUSYdrRuY1N6ba6PZ2OMtWKWmWZwp0W7Y0m3j2uPrpxnMzXENK9gX00bkaqlfll7hX9/jo+l1j9yQlq5fYVglsJcR2qzlmOxl3Jtb55XhLqLf2dLUy2Hk4pum6haqUtvXZOH6HD/jGOAhYqFbVx2h0aJXqKUhXeNZJaZvoamoJ9snq2NpkebpB+fZcaRk4BObJiIR7+jc4WNeD9pb2JZkZZpcJBwgZx+Y0tiOVutfYjAzIyJ/aVah1yfltCHoFx8mFxwTWiMjnt/fX1tl6pRi4aIokptX1hQhI2ed7gvmntulJ+TV5CPa21yl508Wa9OOmnCz3h1dnZik4k7jlGoeYp+MXmifSNsbaS9PYGMYD2Ha3WFhnIBkHmTX2pWoa5rjYaSo3G9drCkIF6UlDSUbHFvmE5YiHVgfW97iVnKZoo3f2iEoK+2cHmDXdlrRWZipVWOUaByfnG/WG/IRqJIPKiAjMJ2p3CnwIpiAXV1gZB5IltFiXZ8gUyrgER5Wq1AImeUenGIZjUwt2doZKN2yHmPu0WRtKurQbF1bb9f9ZJrnV+Tv4zIbtx9pCe0P5iamYWVL2BSWZrHfYbHesCZiK53r4aHmLKwNESQ1Zmkp9CHW6KgjnqMgo6bj7GhsGTFVZt2kZOHb4xrQF5wioWNV417n2F1WKqRUE9RcX7PV25x1UiufmB6rHeIsseOk7hJbaiSUGRGVF6Kjot6Yo91m1qtoYdoaZqPh9w+V3h3s4NAo6h9m7JmgEREboMBhFyEqVKHUHuWgXKWv1J/npi6WHY+e3ueU7+Ka0JihYQqlphxqWuDX4OTW3qjd8D/lUh9sKpjU2VzhlNYjFyQgYVbkLxIV25uirWAV3FhbYxlUoiwgIifmaU+kICQloBTaGGTvVhjn7Sfb5F8ZFKQmmmCcEC2c5YCw82yYKmlfYqUqGSdWaVqwWGZLGc4gIiga4BmjJllgo16qnGOnGFawZ5+H1+uvK2No3w0jk6F1l1vM496tsV9gpdju7rCfUqOd4totGGEY7DXaW9wV7R/jsEdeKhesI9ObUhOjml6lDKEcGavlj+acZ6bSHmxUtA2c4h8fFSDg42yhnW7tKKkaF+cwH+AtY7fdXyZrUhYlay/j32vlYt7NXwBf4CBiUdcfJePyJqM1ZF+rpnQTWOTZCiUlruRmzOHQVWhqGtXUq3DaTVXqrRh5ZHAuBynn5txv7GyhMNnibCRSnqsckzDa5+HTaGPjMCrYGg5V2RMdFpilZhpuIA2f0Zun060k//IwnZkuG1VmT18klhweYqFUVCXfi5QhXd/WS6hgHmLTHuGfjaPenuccnd5XnmWfHV2pHOfWoKLmbptjTWYjmmHont/jnxOgDlxkGeTVJCCn0V4jWmOeIqIcJiJn5ywbZiEcGdxX6WdZH2Efn6HgmFrgAFffmNfd4V2UouyhoORmWiYeYiZeZl2iHtyjIRvgZZ2i5OKfXybc1B/jIyKSIESwXhxZdqjZ2WzZ2yXaaqp0V9zgt2adYPlZs5Esaxklkhh/4KJf47wdGiBl4Jehv6AcH2SGWlbac+oWMlTj4swlGOSYrGfjXh8iDQGKMCnN5anXo+0OG9mlISriJarwG1bnH15X6LEYql3tG3sdHaAhQbVgh6d0dl6ZoBnf1J4PzdlnHtkr42dn3NUjk89i3Nnk1mLvWtmjHJ/iVtQcn2RecSNkHZlZItngoprgGVUmHdzkoBXYGDRc2uJr5SXioCLjXGEWlmNYZJ+fD11fWSKW26UgKKjTp6EM27BYH6hZJBmfHVmkKd2c3CBcXuhgm6KX5FceZJu/3JkiUmVZYqKMUaInJY3oEnQO6JOTW+shUdKZaqKH2BQeJzZc09tPZCSdnWJdJmTRKQpqgKUdXQgQJGzj4e0ibSDUXh4fo8/qHqKGopqUj5+Olm4pDKblHd+mZuDjKV0fGmKi7Ftd2MvXV1xr7t5N3mjaXzOrHmRel+E/4l5g3uDl5a4h2S20Cl1vWGj+qhub7dcOKpIfWGNxULrlXWeU7VVf6PZXqdSMpBC0V+pZE8JwAJiyWZ4arJxcGvCVrCOjnRanaYyZWCHoaGQtQlrmoehxXJNhVXwbF1zeJRXi4Aga2C1TZNDS4nsqne9iZHr29M2M4VbdZ3AsP98aXKKcZCHf2CSc4+onqUocG6PgDmLrTO1VLEgKcQBmPt6oz53dydfZkxwhEqNtFDFjIvQa24zcHqCTj1CnD+5k2xSeYFvyrp/ZoSDqJHCh1CKn45MbFCkppKsnqJUOI+2P3C7wZZ4zVHFv6Ozdn+/UIMtYIB2HMmie33ASl1ND8p2XE4zbbpvM282rHK6jYROZYCFhLySAW08hz5icY92fXh8emd9eZGGYoyKj5xMiWyNiXJYgVCUW2KXeD9OfXVfnGyYbpluXZaRfFFhjHqjiV5bfrWLbYSMthRZhpp1Vph6X4E/eXRZbG9AQlaNTXhIWJODgm6KRpp3f5WifotvlahuTnmhkZVden4ipqiYUrtrbK/olHmOeoJVXY+hc1Zq2IZedYhPrMpBZU/Ldbh5OXJiaX+pW+RGuVGAedv02V+FXYuJP2t3TFdZn2ugW0hfVZhfzG21nlwpkaJ5eV9tTxXMDRyekL2BhiM8AT1mdESmkHiMfLBciXXxM7x9ghI9l4AzWY0jdFObbKFxkFppeMKwVnqLYo9XfMR9VIVcoK6srXF7WZvOaXVykINKeKe9bmxvhIGLec3Gc3qDa8BNr2NAgsR+W1S6b1gyO5tmT7d6ks2JaqOxlahOf55VV5uBVV51u7KcmFRje35ak3RabrSTXXKdUDp0bGs/SwFyg0F0dI6bz2VucnttnWOfbI+EaahPauIyqGABmKiRaGaXdXrXlo9rPKhPtuKWeoYsSJ5VcbtEeVdZ+WCgmoVyYHuejrXam2SOvXlnR4SFrnFrxoOdWHKQZFa3QGPjUbx7g2aJSMgaqE12dmxkSGO4uZdPN26pcp8+m5e0PF2MzJKAaWBhtfxhPlSIbJJWa2vNnLyiuE97woCStmlCbnT+xYJ6b2pOUGlIVV2d/2aGcTKaoGmfgnSEpqxqkXh0Yla6b15FX3mGp2WBWz5zR6OIoZKRRqWRmkhqloVVhsN6dbZmc1+qo5Cqp4F4M1KSXpymgnmeV4SMsnVNl9UXeIGTcnzMiZtttUhyu4+muSNnS0+Mw6Wtnox6nIlbW+QwnYZ5wD5sPXVTGaox2ivrfdF6W27Lh6KdnsuhbHJeZ69fsERVNXBpkdSaZEvfmYx8m7eZfSNnW39tLHNHld52TkiRH5iIcYfNhKesvEBnwU18Nv+pZ8Y8iURmumGx2dliTXwgqD7Ed8ZCkyCbUJCTb3EpmoGNmC2bS6GDdixOc1Vy0iaSkYYBlZ8hjR6ZYGBtp3GemKq6XyGhmJFUvK2KZY2SdnSmnJOcRGKRir5vpVNpoaaDxKpqlnhwh4CAdWttcG1Loos1XHe7fJqzdFU4fZFjWDp9jUtHmY9DWjGYNbCuVmlrW5Gvk3xEYJqCq4l2Z4FhtYV4lKdcZ1rPsqqdV/9mIoF3aKVynaSrZnFrVG1plcFsOkh7WmmwRE6ZOTq9i7BvysCYmKJ3em2YZMRhrKqnfJFbYH1ffZuscz7FlTSAb3VtybiQari0a36Ij5a3gbIqhbJNtHGOay91lHqCZqKxcBuzbCaBmnOhwLFdiUmOgFABeJEfbnOB5bZ5VmtnVKVGGpZ7gq5uaqCTRWJRUmw5g1aMhqTwd2p2VmmpTsqmZFBOb456bl91tFunlyvCr2mIcXV4tLujcL07kHSePR6LnKCsYMLYKm7YPoivJ8RMt0mBabdLnn6wZmsKXYgyqKJ/OqBqYX6ZeKxqSqakZFX/QEJWhGd7mD80n1Vwgl1y6XhYRI5odXpW0IioMSSMfjw6kGd/f7h0gHVT4Y2Rj0CAlkWIpjR5vE94dpR2TVaeUVdtksZfMFhtT6yEZ3Fpb3JzYIdbe6WCa1mNYpJ7gD3AYJ2IXF2zY19wnplRb4k5oJ6jaWFweFhrkpBdqoGwq2yKl0WQgIWngZpjoWpHYIyoUG9mj6eFWoVXYHOXVVt1cY57kI9jfk6MmUiBp6+BTFiXTDmBZ1icjo2Ek4HFlXepd3B9iYGPcWcBd6CPlZVndoSIjUR/pZBpimgxnIR5X2mkWFRshHNjkVuwZ6CVeXaIZYRUT49ke1qMXl2cjw8BkX9La3p3otCiUrBj0GqHt124hLeVf1xYc2Q6QaGYO0KkoVugZJehZLl8gmO+R2aDdVuYs4yJWDCRgN2mWoWGZl1tgTJ8XI8+onTHlGhgP1MkTZNsZj2zkqdmmHKQlUBzkKCdyotZkDGAXG+NanBdv31wgNGXXXaiaFxpT11wfH2vl2K1kFKHaalxt3FSimtScH5Cp4VheWmCdmyqa2tsbIeZiJl6q4A+ZztYPJaVbZ5MYEqTrq6ftq2Sd4BNo2uUUb5CTl2Tc2KQvJ5Ub1JGVc1goGmdabCLqHmDanZXr1ZRjE6MPYGWiHt3qXFudKpHyFRmlYyBUmkBpHqeuH6Xtf9/nF+dhY5rgatKbXuhWH2Dqp900o+cbZpdcLgaRj7QrZjGnXRyzk+Zr6fBUWtmiH5IN0uLZJcYpKOjglOUrG9zeLQucEhwXoZ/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bqqVhmF8t3d6nlpVSY2oe4Ctd3GFtK6YXkqsZVeeUFedjIXCgYhgdpLEWlZfnJzZpVxvVS1oepGhas7QfXTaaYFyiHaPkVFvSUJGWbGGrOhvVv/Me3aqVp61olhrpz5tpcgycl6dc3u9iB1Qey5cfYqMkDmuwItPJoQvhFlnypyLYHJ9qFavz36MiFSraGK7Y62oeQFlp3WJZrV7j6FnZqSGqIuVdJiEno+Ob3FmqMNmi4KEf363oLlkOYS6hciEcplPdG65fYKmgqBjmlieaFGDnpSbX3NoeV2Vk4loX1d0fX13a3Rmc4iCdZOeUpN6Q5VoiI6va31rsF2LaX2HQmtReo+8jXODq3yVdoyRbH6OeJN/ZYCHiF1hcXaHkWBXtkV3jYl8eGyWf0Zzn4+tipctnmKjd757uplYe0dptZjGi35Vq49gi4qwU1SijlSUcGuGlKVPYkymcIhgTHBxcwGOr4SJTlZ6h7CBfnuDeaFxmph1mcN8ZGOfkox8dq+JxlRfvHQan6mAYnldg3p6zahzf3xoftRqyct0X2yLapRxTUWFfUjFcypTJ2DPfsWjoTy4grVfZKHolq41nYdi2IaViKmceVdQlVyrgphlP4q2k7lngJrBcrKFdpJ+p6QnxaJJaV6fuWuMZq2dl4N6e1nJiptkcZeVeXl9dquPblKosJ66af+ujXBURHALdn+HZ6nwh7ZveZqHuWKahJWvZoJXVKiHz3t4T5FTxIZe5wHj6xzRZH2slz6MyEh7u1bArATa41mUl2/iYKxBc3yWXbKqpwdCeK9eZWBDkGlwomJoWpB2dY5eUYiYa319w5iPO6iqvE5ZUamJ1Wy6RUJEdp3IoF9UJJt0fcYyplVeTIqha751rXzDRHp+m3NafjpqbXlIu4tkYmrXuVune6drlWlrfYFzi5F5/7aRhI6FjHk6mXJ8pKJfbJdRbJq/dpiXbGOfrJpQflV3mLxbo25CpGihg3Rhi2CXn3mVh2XOiFaQlH2GXJCSQbOeq41yX5d7pYVea5dPl66mhbmDR6K4kn2CskiGcYWd9F23NklfmziUS3Z8mOJ3ybS6d0dH/46526PcXKd9nFLiQWrORTifn6Kpr0OE1264fowLmOBZc4bcdKvPNiKuAqaGp4lXYTM7R8J0pmVUe9rwu1JWU3EjkWhxenJtpHlxXoZzrS3H03+MHzxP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VXuqUqxyNqpNW6VXmpCLKIF8V1qBSE9RLYhSp6adsYKmWIG1XIB1O92Bmqa8crCxqHd3ZOa2AWF3pl69uGpYdppaV343aLbTmJZAVqZx6J+Kri+DPnltspyEemzqjp+LbXu6hHeXZrOx57Jec6ptgblRsLWjeYmTenOMr3laakdinaCdybO/MHe1uooxbLU1tVl1jjd5wb2CjEFVdsFZgaBsh6CcjW9tbn1xRrRSsp2Zh4yWI6iRWYDGY56BfIdnr3eKlaZRctFkV59PhCqXxjUzCj9QZbdoaXrJv41siZBohlOBV4JvoDKBTV1Qsm3KdZaHoZhVi4pvAbGamGJ4K5k/VXK+YXRVnqx7hmoZn4J0RolTVVikb5+tgJQdXm2ADIltoJjPlqLNfMlSqIAB83lPnUOYpXBdZ5+SpHdVM6OjQoSA7D2UsH+1p1WSjW91gX8QRqupWGmvf4Zpb7OCSUrGd1plfbORfW+Vdr6XnVWFfHRhr629aIctnGOciihwi1o/k3mDe7JbnnqAj3WOdoGfnnWITlSccYx5l7qiiY9wdmjKl1qdf4B9eIKWfXaUl3SIlHx6b3uKYW2YcVR9ZKOBapgykE6iYUx7TJ2MlH2eWGF9PYShe4OWcbCGjYOfZH5ncnqwbWOGkoFaXYOae3+BcYJ4YWJMfYybh3N5/3x4u498YZ6kcp2MkbOjfqA9YD1vW6yWgpiWZ4BxgGUseEq2gO0qktgwjHp/x+FgPVK1RXdhT/9pnMK5fi44YLXQwXxe35c4d8SgiMpWu3KTXCqwaJKoXHSpca+zu8GsYHpTe0aSk/xqoZyYX4F4eO2cI2KOeaJdreBbnn+xhnyyRSOWYqKSzexvx4BnpaB8r6mSaZNEPWTHRmGf7YhirDDZTJO8WoiX+Iudd8V7nnG9R43EKoCKn9c+VyEtSMwwdHnRZkyI6ZqKnX+y9E6dwHZxP0VeWqOHKECvznGv3ZxLdFSQVHpadlF0SWk1an1utKg1eFmvH6CwVnk/PXVlnkqSP3Jo/7OulGhve6NdUJmfnVt+LExQda17Oq2QTIy4VleYu4Hxf1l8HMR6e2LICh+DUm1/knljLnL/szm9h3iFUKCRa83gVa+TrlGyMqzEkWN7sHg7TpWZdTZ3spWbVZidpFx/kabOxk6W65hKsiZlxreZzMZcW4FUoTKG9ntNvVs/kG3Yg1GJHFxzbJhvOst0wpggSXqBoIOAsFiNp4JkZlijrLK9bp17fWW8t7+ji4iGaLJ4Snx5S7Z1coCJanCS1VZ3fn6RatqLhmZfoK6cbmhCZ4Vtlntgf2NBn4WGKYVRgWxol4ZYZGWUO1NybW18lpZ4jWhrWAGlonPAdKS1em2WfrxGg3F/AS6pUpSBMVQ8O2DAYU9rdJhHyWh3p8GHNJKATlpkTLNNtkOlYk15oJSXimSsSbuCeXimXqfbSZYKgpJSobg6LJlomcp1ZCyb8JZ5XptTs2mthds6faGJlryIso/1f7qIJ4OOwbR9mm5hskBuko+xzYGfkFN/okxrR0PMExNUMrXbpIlwdmyULIXDSbFhjL5orGRSd3OiYoRtZ5+oh2x/YbCQqjSOfmmWaGnEk32fg5ZhbESWbG1eNb57gXulWSyRSnSGR4imuGNCk4GEgHpQiXiha2PHdk9wT3FtWWF4cJJon2Ume7mlqWVmrm6IcXuLwH1+lbc6j0mEn5r/eG6wXlC/tD+mc8Wj2YcBeb9DPiWczh9kiclyf2yijrpnPPNlnMCZmO51ud19VZfhlKN1upeMPKCLpW5s7lOYoIBjiOB5hrZBwqjQdZCvlUhLokBsdaE/asNoXdJOiBaioJxseFfGRjubpY1vkpeJ1KMQYH18UKeYgb/lkTNallV21YljhIGqkOyje+SmObamUZ1RSSRxG3KfC31mT85+UbrL43ix3HI4kXTEPWmLZgzBaWTlYG9iVY9zhz1JTsxuTWPhU2azaIV1Yb0t6TOTct57hZPT4eFA0F+OWmZJ4ndOwIBSj6wffX9/YP8b535ij4hlcbt48zSOnUVVWD61tnfGlnVgx4p2TGXSR2B9ZBSKe1aOyHxdkoB6TH9kill6d35raY1xm3+4gJ24eJWTi22zcH2hrUKLi1xoa/9qR6uEf4O0XjaXldSFsnItgVs8WKdRjnuJdlGblF+nqnqal4qReo/IYJtzxZq1q4lTnqBLWpa6mYTPw49qmDVsqT3Bm51VVayfaGWBh5+bcW5qWZ5/YnOou3ulumNUb3eTdqeKUXCZmn1tkZZsb3FyeKx2lqBgcqlHSb6LfgF9fHlrknRhTLOviXKBiYpZfVhuQVpwjo9tf5J1fGh+aXGGiGRwbXiAj5RfjYRrb0x+gH+OisRYmLByiHxwfoFyYIDHdpmRnUmDjZ1tgb6VsJmoZIpivHtKo2GaTI/Dbnlks2eDi3RoPoJOY6CM52aDr1xac5edVnaHkVBywKeHUZrNa1yjXF95pYOEXiWWoXZ6qnBwkVi6lIKipFK5mnG3lWB7iG+OZn+CeLKRQGXNmZb/cnWkoZ+Kcp0icpS8S5dvUoZM7aJ2gUefwZJKhmqYg5b/XGSOk5BnqHpPlF+MM21icqiPN3OYOZyReGeLaIaL1VqfdHaofXJipEdqhXYtbMCBh3GOblR+m4p6RLiZVlaGhW9tnpsbikewmsdsL5tRdUtNl2CLenGAfY8ykq9kx3had2XGX1FelXSDu7pgvTlkpla+amWNcX9wxrukoKWPbVa3Q2dRflOiSJKpYUM+P05SsXmic607eHOuna8vgZxjXnf/r6BPiod4e+OsdENP4a1k349srYFVcZI+rJN1aIFrFl8WkYKAlsGoaKV/UXdeImVtLXOoT3eudF2fi9rBW6xsoJ+Xabm1QIzCgHlES3uKc7h9LE8xSEJ+pC2qX6Zyg1t7ZqS+dEOet1CMfaqUUDmAYkzMgZu9R7AxruiGOrGO4E81gKJyYobOe6CTinN5V6Fpd2esqkI8ioE5mzlqhqOeN3B1iEqHxXltXWFgR5lqfKiocbMBP2GHbGCGknSNWK9NlqAnNnBSTa2ZbJKWe7KFT4MljH/Nd66CiVGwbo5vKFlyqYOksq9fwHatAZc7tot6rESYUqaAw2qRnXxwWGOrXKS7ZXmo6VvKZBuZpb+Md9+CTV7LU8WBfjDcuVt0czxUblWMWqmVetG6i0ZumKV0b2qqa1JkdExbmWaLg0ylpppbVplsgyqNoWp0qqWbuGipcNOkamdDRXdajE37K36hc35R37dlRM1E+AGqk888cEeEprq8SF17bF1whHZKdy6onxpcYF9/fkJpeJm8FcCIRqQ1b0dzkkysOGdSzKH6Db+9Ya9LfImeQl51r66Bs5bKRlqXZ0dyZfQ1Nrx+i7ZwaVBMZnOn4ZBRXqS0akxllah+Z1ewnmJWqcFZbjfFRngEfUufdaiepIqJZi10Y7mm1ZRju0DN13CJxnuXXdBfhVeTmTNndI6tTJmnaCXjtKffqDRp8nRedZOeZFqOP5NAkY28uISibVOioLxNgY+DUmJlu5Lbg5oBJFr5WXwziaOueX1+Wt44VZ/4o31SurBoi2C1J2Scg5B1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tXdofFd9iIiRZIRvinKIU6KScoaNgWvGSqh8b7B9gp2GcZpIi36Wi3+udI8Bi3VtpaNxpGl8csN9ZXRrfp6KipxsopWogZqeX12keJzDbaqghIqMm1htnV9TlGRji1ObWJSYqXm0lq2kiVVgjW+XSKFbZ6y8iaqRkW7bl2iXcHCQX2Wzc5SVm2WSIquLe4eii2aiUq0/rbXla4aou2awkFCjTGeHdISQUHhndcaHksVgPlatgneAAdaafWYtgVludzRDbq9/aGqAr76bYExUp3eldd2Fs4ZFRMduwj94mH1umYVdgLl9r7pSxoyppW2MaquwXMi5d7pXf4udipYGGnqnYHOvxk+WwJKIbHyWTojBZ9Z5qafzdq5nXp+QgoGmU9xQkIyfdJVrUmvfxVybcsUchKhqoH43f9tzbHM6KD6at3m2k5VIjJhALWNqkFxKI4RHjHaGP2KuaoSqL3LqgrxPqKO6sVHEV1abkpC7TcWuu2ABw2WTl9Sdry+4cpIQcX5aQ6RomIWetcSBoVKlh7Clp62yxG5p/xmRK3BlbqHGf5ApjJmDrHWRAYTYkXl7hyx3zXurYHRAcoGJrWGEtGzTLnzPhI5relpUjmCZeKt5SyNiXOq0O5libWZzi+PsU4Nrb8x1iOCIYeNqRrB3u5NucHdPqpF8k4lYY4Fgk0OAc3eGkVthOn6OeKekZYxPfN0uf5WWt5R+iWSCkKmDZ164irxFaFKIkIfGfHW2gLF/nP9bNGlyio+2goOOUHKdYnFZc5Cqp5aEgZpsg4yfimVYw5u7ZIF2ao7IZ1GXmaRWhTRfZY2idXlyNI1MWKaToF1gxW+6XVllfOMm7ZRVW3NslYV9qDNzbHSjxWuxTnB8boR2jJeHRP+Ll7ddi7lfd2eHTtpYTHhsjI9fjH1ulXejgKHnnHpjg4PrI6JBfYVOyGNhiFKTT7BnSzJMYKpjT46mLIO3nnaXneGAdleswoFquarHiXSmuU/JZnCwdJ+Vvl9mPmx0tWdhqXaPanBE13YiUrFYZ5NXUVFqc8lsr3+RG2R5bMuVy0hmtoh5rb6hgnBMeWQknGRsHYPnsYJ6ki941YRsiZJkSqCRcWegXHK9QjtCvoOF5HDAm5OLPm6kwU6Qa1KRRZOmWLyFc4mXlGdeobYBj7PizIKYp5+Fy4lZLSRk0LZOTnhMd6CEb2I8bZi4xVtciYFHbaswY52OqIiNV3pRdW20v1xdmmN+RID/MNuRiFurhn14cmtmr1+3T2xjJ4GHtGWFX3wkRWJuWJBzWodtTSau9JSHdpBZPrt4fD02Tm5ah4uPao10aWCdpTxgZHKEd4dxjJRpkSOtdJ1NhrJtfYObbXqftllghZZzsbz/uTu4SKeGeVdweL4yGNCDoo+nKPKaNcd0Urd7pyJkUsGmNbl3jKZfr5mBkJMkmbh1ZEw/v43CiRpUlVlcjqybVWxciaKDZpqNZ3l1X55FmWqZbViekpq/awSui5FCrUGsdny155eHcV1xnKWjqaxZqqmRlFiJbVCCoXq3ZIW2cm9ukXlcYG6BAW+pdNbHQlicWIhlUZ+OX2eSchByc2CFY6eJ63pcfkqOpouc/kujjWtzg1KdvYOCdIVUTbFnR0icqClzW3ptQKdniG1KhVJZWpeHm8+WlJaGb7hfY71vMqp7s3CFspeHgY1Zq41IW4qHmqMudn6df5p1gl5Mc6l6r8uPgpVvf5Z1Xcv/qEd1YZCAfoOeplqHmV9fepBkhl6YmIllbYdJLqGTurk7hmqolpN9S69RmJdnkR9jSJOUj4OSY5qJT5VgkV+Ki2edfl2JbLB0cp1Vr3Bci5eoT0tfgWyQtp19a0OqgkfLgJumYYlaQo+nunfEJAFXY4dYkZmgG6yDcj5dbd9nVDF5VGxOZ3lWbE+fHUoyYHOQ7yy1TWdzs0epX7f2WZhlhOVgSlKfQldAZFhplHmFtli+dZ6JilaicEY5e6ByiamcpEmOwoePPJcpaEy3eVs3H36XsJZqHH9YhC8YfGV8bLSlsD9HjNjLnoMs3YOtiwFnc3l5uY1tkahUhaZXh5CI36lNl1Nzu56Yu0qLloRqipSNw2mpLkdfYJ9HVhp5aUaYrD+ixq+Uf4aAjY5NbmVHXUnDZGyDsXmJfI9JjUu3WIeLL1d5UIM1gqKXepd1lX/On5mTRaA+y46kvGo7iHaMlMWRfJSB4i6JX1NiXrNWfSV8sdZRYXp4qGmAZnOqk2OtgHuTdmuwyXhokkq0aYbeXmarV1yay3iPcWBrSopQidY2qJGNZZV4SYRonnEpiTdWjWx0fZGPHpu2yW1BlXJSch9kZjtTglhEnIhpT4xgikSOH3czYKJu35Fpn3O/SnjLsEiCAY+tr4u/dZ+Fg0+2cGM6ncWqjnBLRoZyhHKNNZaVLq1NgljNL3E9SnQLgH+UqWh4bzOjhZJyX4HZk25Jfv+Prau11Hdctsa1iHWGMZFdiSFuYLWiRXhERIhIZ1WYPHJbZ7TIJ2uAmHuVkKF5s2P7mbN2vJSdfHiQeZ5PZWKl1p+Kn5BvoIVWvXW7JZgBWoqG2KxBi7PPbzfPW6i28lmcoVNeoaeMxnIz2rV/2Eea4W0qinZ/cLFfc0DzgamTU0A07Gpqmat2U0rKhyY+bz6gZlCoYq4jwYkehjpdn1xduGxfKVaCZW3zk95oML93snuHQc5sp/J/UL9rk52W/of19EyFf7VRdiK/Tp2WXk+KOdltPKFlS83jXdKi1GzKvIW5olN5upyvWoPLUXWFopDCwFHbdml2XVUtZoIdTsfiNXTEaIy1WrmgirSymgGUXp6IaHiTUJttw8OiS1aEuXiKFcNflopBWt45rIKFk9SKTVgXrLbGnJVLdBtzxsTSo5euTHmQoqWBQZk0qmxTUYeUk4GNxb+eeGd6hE3KduqdeZiPmomdlf9mYqmgYZiAKaN3P5OBHWhkXHRTgIRUkL9ba7WMd0RSnWO5mnKZeHpLcrmEX4t4ptRyfVx3rmtsjpx0q5SeSUBYmYW9klFujpBodXqgW4CKcpFtZ6lhY4bVnq1pVYmfeZxvrJ7LlokohlWAoIa5qcWijFl3X9CwcY1OpHebwLPBjrl/as9omZ1pfmKkccFGkoM0hUmwmmJ0a1GYeoGcg5u7vKJtZr9TW4l+frRHZmuSl7p+kKChm4+1fkCRvJhNbX1zVZtQXHy+v32Jj7luzYackf85Vll5u1uFhmHDgM2PW3nGfaSNgzKvYXN7UXszlCCLf+NHqpng+pJMRYzZ9OhVq3Xwzzxgq0pKEJSCsyV3f1qMaf8gdraQPXHdwEBqRcand1J4lTWXZWejjX25eX1dXT1ZTj1MRDe9pjI2YmZHcKxmW1RqcG55vFWYbpWmM951lGqqomXScoBkhFB3VGteo9BhrLVQjMdBiId27D2fb2B2r6ihbZZ7Kp9RrYd1afKElZuIdK9hU4hjTYikV3Lne2F752hyl4eNbs5eimScbH6lWHtLATmFxyJDaaRlioycfI1FaSxrclKaOUuXfC14jEiHXEhogKNLWpRsmnB/oYedPMSnfJiChyxFknJXfEa7sq2md8dbenifb3yZPGCPdWx2a3UBmIfZTLhXVHZPhZNre4OJdpBlZrKOUYzEcIuNYmaPP4+CU5p/djRbnoN9s5F6f6NjkoigcpJUaDJ1gl16WF91boqRfHFRVTVQk52igmdKcXh5kY67an6Fh46AlnGViYh7oQqCkG+bbk2rflmpXZ58XA4pWsN1yp59qX1DOIFOfl+ycpm7hX5Gg0vJgclrjFmUaoGYrxh5moNDYZR+kL7Xj0m6MqTGUwGYd5WZnSihfDWFZFJdnFaehZx7aHdSlXpzLVHWPVh9Vzg1XrJ7lqFJg4+YqoGgc2mjpJ1klWNaiG25lXl0O4pceH96NtqEvJ2DAYRVa2ShwpDFiI9yU5GHQ7o9c32iX7TeS292hre9bahoVNZYBYaQTIScL19YzqGFho6co+59llExV2iyamdWC2dCvo9Hg1ViiIGtlZBVKoY1mrp7ckMqUSNPl2ludJ6g44o2aWLQfqOH1RsjOHC3dm552b4mmm94OppmqnePn4JciKuhw5lroH1R+GyGeW2y9JwxX3ObwX1awiNgiKFyiYJNbEiteKyCkG9RhEilJnCdZX1mnFtXeDuOl7OJU0yViBxoAmqrbhtvub1qlqJfRpRtNBZ7JX6UP7CRz6eecM6CmpppUph+gZesOkSDbqAB8rcSbXCvr2KIiZ3Pa4x3SZeyYHFSrGRrpXthl4tqoML/fZBAgplzuMiMRIrcpkrMtYekOkSuYD6PgX9CY3NObMVOdarKVmd6W2tyVWCYXE4wfbWIUa6PSX9qfzpgi46YYGxysKiZlJeFimN+gpQnwW5DY40BmVdJnpOItmL5qjaylHZ3el5r62zPRrbl4IFZPGuJrcOQY0RVU9tYeXCwO5FIt5qcloWlT8d34a6PfajLduelgaCCc4x3RYZbrHhIoNdyaK2+pz8Bzq6uL7yaoVSLlqdPCOgngPRDh3k3e1Y7arg5m19nnjNoYIfnOXGjeI9pa4mllXjWjmlOJZ+Dm6xYZqhYwEiCUsh0h09UcJFir7I7em5CY3SJPjiSgE+BjLBN0cyHnV2zeVfDU0+Ak2iFeYJqiEZXfKZj56KpfniQZ8GhfJU6d2F8aqAuW2ZjwiZueFi+gKOgdX2Hj0ZYeXWjiYqXv3h9cnqAtZ1Teq6Sl5WPgMr/eHGXzLuQdZCWcJTDcl9Eg1gjfyiiSqeJcy1nkGxql6ZkqkulTnykcnr/R5aLYXXYlmHZn+hZynKOt2R2Yi+ihDFohjC3ccC7RJlvoZjFbqNzm4BmWpVmf2VnYacif181Y3HbnCIxfWhXv5SmPqGXaJt+Z7BFlV9mqZW5bndIX46hnaaPsdSIyomWaKumhGakr9K6baeeeYIsWnGTWHK3lUeXgJphcoTJiaXeayVYiXWitsdfRIxjXnqalLV2hdWwOnEsizHNrKCBjMdfasFxcmygpoBjWIJ0JXqhrV+Uh2hKtYxSeZeKeVNHlOtjaF7CWmGRYZmIZYaLl66SWqCCZJf/sFnVb7DPdrSZrmFYdH6abVpjpXd/rXBCSI6Za9n/hJ+XwpiejpV5y39TkVVqS4+AtEmOtb9BhmM6a5pxxU+MsZFIg0aMU2uTa6RM0mqlhldKcrtIYPgyYW6uZVR9vVl7XIN8Z5Jsb05rY2tlenuNSIjuf9Iol4N7W2eGbo5BeqeegWqEsGtr60hithNruad20H+/cMJjhB2VYXCv1HV5o6GJU0SrgW+vqzWwbqfdnDWocIF0m3aXlHFidDWkTjCmvVdrQ6p2gcl+cnCTfllnp8dpk5GakzatU3xYi4JavZy4oHtmWz94XFelf3epknGXSmqffXd8boGqeHpOfYKR/3hgsH4+fT//hLeiIZRoarqBmrhvdop2Y6abk462r4yueo5SVne8x62Tj6h8nKMUbbekeIttdK95a5pwZ5ehfXu9dE2HrIlznKZEiMKbLGc6jaqOXGqQQIaCtG+HZ29Ws5CUeXZqtJMQc59LfoaseT9yrYGcXGSqq86ig3KXf5LMroj/Pn2Ne6m4c3ylgF6YaqpjnZBvqRKYXHKSfHu0WdFHXE6dobJRxFhheHFhzspr6IJ2m4ZjhKBUuIdaoasBiF6OCE3qXW6id1yBp5yEo3mHZJydVok6bEOUgEV6ZDJksJx7e4t6SoJvu0l5aq2BYHiuhpeNEXvMUTKLgrUnWc2SWNWQkMZw4mJyY3xihmocs5KtwWZYHkmEVnF5yZJ5vI+Dh3aGjVGs0W+T2Jhux17/03Wbepp1jd6dRGHhl4drnyVCWrZwK3yIo0XMynd9MK1mnRzTPDp3UcN0lkCDE26Ak0Z+V5eTW1xPkMaEeZwHZcV4nFJKcLKeh15xhnhgmaSidmt+fkrSaHKoW5dmd1VGNf9UbTpIVmK1amGjnHKxxNtFkqGFofF8z55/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aUtphVwsSKF5YEB1TIJUij+RfklPj/qMbXizTVN7YZieZxhphIJ+XniQjlpKi2zcdGCuehleZIyJXYhxd2lFlYmRY1l4OoKpZak8cLt0n02RU5+TkpJUhp5C4cfa1JAnW4NpkMm2JHqrdSS9jHKPbVuXuWVsuG58k42FxKlQhKlLjTMBWWCbmoecnL3mf7mNIFNqxrWig1iNkI1FaDePZnitiOCE63aZY1pIk26KIEsphVGdf+tlizaWN7mPh4tyrHc+ynFdr3+Rds0lS1p5XHudGaKCYZZ8mJqsdouHmlOwg0d2WI2GbH9XXIqaZp98kmmXbKibdn2IU5Gaizh3mn2Opj6gcDFUQnZanptNmW90OWWh5IuTaVB0k12GYGpAhZCUpZVbr2mVm2d8gTmUhFSxmbaU/59GYKRwgoZyZHaVwcpnY3d3r2HFr3eowo5rMqN/azJ6z1+CZMoTelN9WrI9TEe1p2Fvc8dIjFBTN9uZp0+Avo5dvqCCRWpkXpKdeqA/uZitQ6pSRHtk6j6DuN5Hb4eeglA7iIrjv6OPbG9TukZjlXLOpHR/fpxaKlhdLIcii3iwjhVjq3WQZ7+Gnag6UlUwfJ6N3oV5R/+KY76SwH1kkiVDjarDO56iZ7Y9p6N9bV8ucpZIbGug8o6QV1Bai5NXu3qASX1haDyLK3NXqTyya291huesrC8Bzr5mR8qbKnV3bnqENG5b2LyAyldvfqGWdFlzVmOlqSaRfoh2to53i4CZbFlpjWCKsCZ0b4xiR5KEZCCMlSWbk75ydGleTNQ1t3FuXGOEqbTEjmiAoJmIg8Nno6nLV408cZNyhGWhmXt3n4SvtoCJfYtkZHt9hpaFpGqpYGGTdI+SncKzIj99bGV6SJ+OhYSjSI2EkYKtYmZyQJGLTHFCb3peYaqFb3ArbwF3bZmRo5d5onyfas6YpXxpn5BrGS1fgVzGpYxicYeHa1V+budcqsFTTGZeoMGT74DBcXyZpSpwT705bovIlcXPmZuUPYyDPdKmoIkcNH6Sa72fdqpajitvh4sgZKZwcoNQfjJibtsifU98pVWDiYOEkCSLbkdLWA0hsZdmXIlpATmzkJTEmVKWgo+sVCfVrbiko4K/YMpQS7eId2kXRoOOdX4SnE+FrblqnJqxwqP3htqap7BXiK+eir+PfmKre7dl+nPG6N9ywW2t1WIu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RDZkpLWPtzIvaXB9c73Ghq7TjaOKhn5Bgax8gbKJZ2GwQ3RUfXh+andfM4KL5olEh4mSJ057YWlkZ1xlUJd5sJWXfKy5tl9FnKxbjdBbmF8sjZGAWnd/gsmqj3/nXnKeQlS3f46KiWZklZOmRGxKwWKkY5mWWaWpnltOj35TinZ6szetoo3Q2cZqipufeYebr5mZaoR3XHGEtFVPkFtbZ5S2aoeYh4yhsGr/XW5Zdzt3i5YwcZqVcIefc49AZGJ7NZR+s0iMdWWEr4CIzbt6vY9RlYdck4uDi4all3rQpYGcdq9e51Rj4ZKP/1pklsUTeJKnZdRmUKVTroiPf7OJTG9RdpxWmGVAY3qYi79fLFOSt8CXkq+Gj1uC6G+Iq5ttj2Pjg4ZvfiDhYKiaba4nQUvHUTel2CxfSn1Idp9fXhkcbXt4YW9XeaB1iiWPeLaPjHJYgoR9gZeBKKR4m0yfhoaXh62MibV2dHuxd3mGe7DBiYuaSW6KmluzdJNujXeZf0qciH+BcWVrc62vQ9BXZqUBkKdtWIJmn46ijHaQ5cBkWbSnXWtWg41EdotdboONg0izfZCFcc1xiXY7cpU4l0qnh7OIWmivl2a1bpcBnnO9fMdudnJixWt6ToUZZ7GSUYJxhmGasUVvXn9yocaZXE+5poR1vLeK3pdimyRTSENgebWYb2O1tL+fgXmObnyZkJ1kl5egnbx+u2qZl2DFanLYc2xIRLC+hY1DTGdPmn5fcXs6iYVPe1+jOJ28im6WaK3Mln+Zoo+EVKKsm5RUcGu3HICDmcGnQalRpptxh0Yxlkinpbqloi00QjtTaFD/kpt/j4thPqVmlZ+AioCfqVRUbZF+o7AjfoRlZ5VhcsReeJyOm0SAmXxpfoSMZ9xsVJiRWnqGs42reHOPh3rOhT+/gn98nnd8x6btU0OUfGEzeIgOf1pdnJhHrpQzRKrlKYmcUl+2lI/EhHpvtpBE2ybLU3aQlp2AbpafNcGWj7ibPI+ldJB1cm870XJOvINZkFOBZxAthW16yD9oe3xhcq4Cnf99R5Jsfdt6cI560IpFmF1mrDwvoF6cladugbhySHxubqFoiplblZlsqXhuP60jmsmAdFePXoRvciCDpUlggGOIY1yPXbaIqpnKOyiluUZA0YqFkGptelGNgY9qlkGhY1utmLVkXgGAZ25lq5Svh2qIRahLbMbIo4Fsgo6cU3KVtImoiV5/lI97amOun2Waebdrcp6ZtH6LuH98dlzRh3zJuGFGaY9ygdmGj7+ZRcGykUit05qOOat1U2+fnKm5gqGzXKuZWWOHiZz9mTtqlcucT1E3aeROVrOjr2VFy6+koOnFp4lc9cwtSPmIWahzgHuXoUZ+mUezmVKlRJW2mKZBR3GuQFmjjzWBZ5Q4bafBxjABSKanY5Flf4l3pJWZSbG7c5VmjGCfbFeH7NWOumyMm4+bv6tamsaHb7Gai7i0Y67LfV6hf1dGrKaa/11wvYN8WU5flITad4uV1HWeV5pokGJ6t65W35hyc5KAisNrVqGoem9genGjSjdLokTw1zG5TZKsVJ9saoxhZKRab6oFYmZ/a6Jve5OBk9U8dTOKWHy+VU6rVE2YUMOOXGFvSoafd3eaq6picHhil71xQ3xEdb6qdJZ5oC9oZIJcR4tRc5yAkHudcj2vAVarXJ+AjsCDaliAdNCWhKPIm7VmV6xWKH6WamgvJGdYX42ieZ992b5skrhdiaCC4kW+z5mpg6KKbPixqoRJT01T1YhJf4CGO5VYaZlIncBXhmKukqcvLGWfc4BHi1qSrnVsT1CumIRrjzs1j1Vwms3aAX5+c5l0kFyWoW2fbriMbKuqV4ROUb59cKZwkEZ/SbdAsYl1mXhSX+JcEmybaJpYllmOrMuPNqBjT1FZmk+LfYpmmFxkdFsqdn9QfpB0l5OtbKeTfo9nbpKPgF1tsY9kgjBhWZ/CxLZbsj+VkN2fR2oBeZFrp3LJkobBmWScY35w0KaFo3qeWaiFQL6Aez1+fHBOi4+suLaxwV5+k1yqSMgyUaC6ZyI+4KpEO7WFnm6ugJQ4d3jCi5+WsH1xY0aP8TWkDa7BYHmDij91gm+LbHpXompfeUli0L2FMaCQQLZ/lK6xY3WXpHysdoFGxN57pP0XqoCvrZFLt5lmjIR705GpfV/JpDnde4Fhanp2P4hc079+o3OUn62Gd2J0dsG7iK8nyxq1TzxmhGxcjJWeeWJgmGOEWKKnWpvGo29XZHOZZJxOj091OS6Tb0LelrZK3ZR0mXOw/7Nmp5WKjVVml4llG6RhfMO5c2yLlJ+h05SCoJVaz1Z/f3SJqaSAukGBomWQloKdzG21psNIaFOJiHunV3HDSNZffUultKI5YMGCpn2MZ4SDJq5vP35zVEusPXtzbje2AXueqDXQQlqOkpZxZ5TOjaWz+GWqaXisWo1GoIKSnW3ShohWs2OucIVyn2Sar5ebrpOeDdSVyHd6Yp9ofXaBXI4MWZiPVcDSd1BOYpNYg0OGbqtmVbYc3EBXVHNgV35Yuo1QpY4ufKyjoab/plR71KB/vHmSUoSCWYtljoNvM6aGeJ9+iZFf0z9TZlWlYbnAbzE+dlqCZCZU03CTkKeYPC5wbJiTeY9pX2+uRYViiUuQn2p9fHKeioSHQo5lnpTMqW9EXpF7eTfgZIO8c4J8W5iOfHGfl5+CrHuAZF+6Y3BedJz/f4RGfXt3oG1qXTRegZldU4lyT4Ssf22fe7GBcZ1/gn1UeallgKqleW5rhneVb9hseZqXpKtjn1lQi4h1gZeOUUKD/ntWUnyNLYiBasBfUB9RouKET0ykeWlQ14x+iodyYZyNj4rAwi+Af5N1u0WwqZScWr0KZZaHjGFkk3lXlZevD0aLe4R4EKatVLbHb5udUnyPpZlsej2il1GdCqBbUMGHAXiMhTODV52ohalXV6vBp7qvwkAxUnKXnm5mkVtXT5uVXYFZ6KsvjKeBY2cVYF91poBEfmZztKxe5NfPsLN4lpGVeIdcs5djmdJgs3STaZd9wgGDdh/bKGxniBW56JplZDxoV32tXq8fO1BwoIRhWr2s11c4cIB+h19ihI7qpV1GZnBg2pnwKndPoKdxlsaxgFOjhJVyjX5MnWUlataxfHk9fDLxw3R9iHNUf7xMrWagjpiILf/IcNuKsXZXYY88jlG+cZRBkKF/VLaSg42DuVxXXpRuXJSVroRip790O8eJelmlomOMZppMetZlSqyKvI9mcXeeXVttn2LdXJ1m5FZtfM2qr6ZIUMCGNW3jq56Yl0FWdaKFg3BWYnWLO8Fcf3AsUlvFZjeokIirlX2JXIJjijd1XGyfenObH3Fxe39wUXV/RU5bXWdvdHKZgpe5UHT/16FZHHKka6igakCkcdWLtpxer6d4QEpkips7VV3ATIA0E2KGZoqAfl19vYiuxq9Pnp02WXm4QWSlUJN6uGl8V4i7bXMumGd7R77BfGGNYZeWf32JaMJdmod3RoFlkk2Vmj/SX5FxhsGDbAGimlmztGiShLSifJY3RWljY4WiX42Zwnu9iYB+c2NK5aC+amtXhJ6YfeJfSnCITG9upcdVmG9yXLSyYXoopbJ3ddmDpGC1mbdMvKRyoY2OcEFCmXiCYyZ+inZ0UHZpXJKGdIxlZJmkmWqvbattf0prTp+mOJWDSYSlf4GCJm+uV4yRqsSBj1Fsd3iVfG9sm6mYxVpfl55LbI9LrJG+hmBjqZBhUWdTf8Zybn14kXx/OlNsLKZucbJE0ZXRaHiGYV2/mElK3FxrUWqRkv+GOmJzEXpOjE53h3amZq7WXEeLX4SxVESTa1lmm1SgarSHiU2CZYomZIj/TZOKXIdmqoCgYpOSyWpeZoCMwqLEjG9Sg3NulDteko+nuZODerFlz9WhrFuEWIW3VnKaUJVKRZ5bbZ6EkktJh7WgTECFoYJsQ4RHjK3EipiNs4ame0uoWGh6maGjr41raVSZoZGxhVmSWj6WPYc3QTiGqlSzbZ26jKO3gdo6fmNplTcBmxZDU1WKZHwdbNsoWrurxYemu0nAwKGAiZBps0WQHSXLNo2th9ZqS35h24N7qyRbnC5/fZkCdypzCX2TpmJVfLhgJLNfO1q2oeeUmsSeUL9qaXCjXp2HxFWSgq1nn39NtEtji11RgzubH0Js/5x6f1Kvt5d2ZGV7mpfsf7a6b1WdabB3UWTPK3dbXYaKiGOMVGnHcXmVRXOTp0i1UIWTwffIbM7mfF+Ji0KHh39os1WSx5iAZ0e3dIxfe7ZEf82RljEzZodtUauBc1tiJYZuwlNwsMhkedWLOXiZNI5sbl5XJogar1x4c9AlxrSaasJmVotDZXt2joeZsnhnp2SKenBDYXySP4VtbjnyM5ipXYNrnV1nbpuWkZa5k+13woeAh0R5dsC0d2+ibpG1eIWAvGqZdVWQgc+DRMlJgqeUuIhZn4u2iDN0bFCIp3vZhIEolIUznEm6gFdipmZceY9pgP9Sn0t+hrCptXDDg224cVxwrY82hYubnIwskXhGqnN5lYZymaySXH9TdKBluWWfXZtde5SPVeSEgrR3gF2fYm2KhF+Qi2imY4JaqIB3XYJUdWV+gzQ9m2COdI9raGipbpxoZmtuAXtxspxgR513OmhydoyWhImYoIFPcq1xjnuYZEtSvUPnoSvRU0tGqW2DnbkgfnsOtDImyZYB2KeunkZza5p7r1W43UG3kGxCI5ZrQWUqq6hrITZbjm5oaYCFaVBtS2CgtZxM0IunsnFQmXxgRj+PNl3ukY6wcm5giq1Ou1qubV+oFmpmr578j9o+lISaVTJyiJh3lZ5ZqZ97P1ejsnqYZVCzOYBRhTXGdb0/Och7dlJsbGeRhUKUgFeh2GFWl4IU1WVWuyhP5bJAdJWGboGXgFtkXn9MT6l2YHCpgeBI8JHoPExvdcBieqRBMYRxVEd8VLmnMr/Jd41SZVGjYGy0EHy9YYnFcKzZe1+uaGxiEmdahWbBsan/Y3mFortgpJ2Lan9LTkxZsHVlbm17lVKVNbFoaXBrio+Zf5Bxp8BGYpB/xnTefaW6iXWHizh3jpNnb310oXprcJB8T5ejlJiRj4+qa2tZlL+41E+LjHaSn6sRrlFiVIdxmnhyjXFxlZuJm5FcXp2OoIRCnC95pVApx1w5k4mcgP+JnKN+dWF+mKhtf41vJ6Z4fnKcp6Vms0iBl1+7gYZyS7FwYFJug19aZ2ZPfq5pejZnu4Vvh1aHh3p2kKCebHZ9TpqLxmg7SrPAaqKEd5+Ein6gW1phVZdGmYlJaFyqQUaSiX2QnHd3wmyIk21pgX2Nnf9cU2eJTW6XloWWdGSec1xlSVtSfEG8gC+ikyXCQV9WeGugW36N02qNlLCOl4NeenFMiGOdXKuMdjcQQWrKcWeVgbrCXZGqe79jdYVguUhzmpGYTZqMP/+hcnqDmjlhij97rnp5kuDBs8SuhkX/QJqVbXOlXa23o4BGFXCGZY1uXKKprj6FQz2XKzQzbnOgl4zJTW9ukFqhW5vXT52ffG/EWkZwLLSXpy+My7L8Wmt2nWeLhruGYprxsltOYc+WZc6k1EOewqVWn4xSv2uToapuLGuVdWZhnZZfX3iGlDpXmk65YP+ynOxJUFeCPVw/t5HGYn53KbpII5ZZY2SAP6HRk50huoRoklBYdGgudK+Kb6KIJZuWdm6cgGOFi5HvdohpaphEyHZsZmGt5YWYGZLGsr/Nt3qNt6qXMmW1YbJxZnupaQiJZ4ttfIj/K0tVWYmKcHmuaZPNlUh7prZ/ZbnAi3OJgbOQl7qiXol3p3qWsKFbYzuwV4le4bNdbjFwcnaCfKEJzault2BROWuZMkWuvFZsqJxJNWRjlKNac2V3bctLYoCeQlJ+qXWEZ7ddKqJatdmAc16iS4tT1Z1IhYn5PWdnnn2GMld/eY5pOYOLuLmGnLrtncJqnGNjf1tmwqGCdkqDfG9igoi7TcqZfHmPkVjcm3O4mG2cfok8fq9rVbx6pYVga02MdVZX/4qDznIve6KOlqK0s29DmrqZrJ9cZCmEPHV4kIvBX2ybdFtJUrRwaQGhdZ9Yhq1qqcsmdn64fc1On2HNfHSRmm45nTSPZnyec5NUxleCiI5koliOgLukfyNywafZeZSOfIU9p05BrGeKhXVGlp2/hFZqwXtOWH95XqF5gZO2DHR3x4GjVnxWbZs3SXG3cHxpkoeNeFV9mayXMLKJQLuFm8dwWbiGW9N5on3WZ3ieYWdYtQGVPGxitZOdtoJXQGlpw6iXoHpjqX+mmJ+dRDGh0H6XiXe7qqOKenZ0WGGfg6OljG5aXpmga6NMhT+7c8ROW4FLi0WywF2cYiJ7yot4f1ZRYVCmx5XTblOwbFa8Z3+EvmM/jjs/S35KbllegWeWlv+P206KrbJ2fIFiW6ehZkSLa4SpnmuHdlduUWu+R6BvljRfa4F7eE945Y9qMK11T4Y/pnR9q4dwlZNuPW1YbH2odHZ2ja2AioNcHzlMtqFuh9OyqH2AhVdHqnlp3ZGRk3r5lm+Rg0RqfbaGcFt6e36ypK1obXKKoIKCfZRsvIh+rWtKpquMgk9RcY2renh7W6ZHcDNWi59YpI6pq3KCaIicZb6UonDMfnqMfaCFfoR2PGGROZFdaIeEv2x0moFsgoFmZ4l0tEeobEGBX6KvmmyuiaFncZOWd4uU/55qX19ROo56nG9mhUJXzItJXH5mhVl8WKdtoh9zgUOhZY5xj1V2CjaadNxv34apL5i1WFWenHOioIaBZpNEUq3Kf5Zw0Et7leiPg4eWrltgP3YsV/jAoEatTXt9ATp4oGleg5dWu2uxTri1krNQVIe6lHZnHo6WBoqCn06oeSiHkmjStZaSmY8GWG6SWlqqoH26hdRcW6dQqVaLm1+/NmIBi3A9YHiYd+900nBag6my7jWmQlxfED0BVWGDhZtD4WCIIZtYXEeDaSBhoeEgtXl5ZpsusJtT1cKCZCwHTNN/d8HoVk9QX3F4UZlyhpQ1iZWmnmexquKWhsCeuH7hYWCaBlR9wIpYhqPGe4lFQ5RTrKySlkREsGCMhZd7oUZsULSx62+Sf4s5byV2tLOEHISWNUWIT8CqdFmgSoV/d+TDf4NspZIhsA+he5lninGViKmcFFynk4FtfqCLwgiWhCNWzlU4/4efcG+SX6XGm05dVNVPk4SST3VujTYxxmRhmqzBRGxjjWvpS6ylmtVbaW6uUDu72Zxxl26BhEEgUCWFerytaK2Edq5UOlqYXplocW2Dq/+KXoTJnKaAN0lcpGaohZmha6JjlIGMmWdoZLLjdjU+qrFUeVg3etUuWIfgTsl8bYysa46SWqaDi2SJZcNwjGpsvcKBnWJ/dYd0iIVS44FxpZSXyY92pkCHtkh9pGlnp3iokZFThL5GTXY7XLRTbXmRxbZ3s892foGY2Ua6fsJgnizRm3FQa3GmW8TEjJdPhF5ybHFtoKpfajBRfMx9oWRyqW6gkZiNOqZvSwGXRnqtWXWuT51rpZJ8SIpgUG16j1N0Z3man67NXjNITISqa6d2kVtgfaVri2mjnKdPeJOPulJ5fSunFLRyUZtwhbGmV1jUgIeY0bGDfGa7qHFuWd8qkWiOtK1EijPhMYs8Rpi2V59ihlp2dLZ+24iF6oJ2rGKNfXCoknN4QSSJ121oha6lmoSOYj9iY9Bfg3xfdV4xgwGazkJlLO6HT7i/t5Sgmm3GZXmPMqtwi6WdloA5no2DhHmhiHKZcGpodKKGkaJnqZCafn57YbdptnaaZqBdc4ZzeGSJhmJjdUnRhJaacJyXVYRzmHyOiJeZqI2Ip5ahQMCGkndzinLXemmMcquHuaFkmR9SqKJ5eWt/V6iCUKOqYUt9iaemlHNijZGPaYO2bDV4AVSnl39wVZd2YxZHfWQmbEc3SLS4xrerxn11jL+cd6WbvUqAM4cctVzYPDNRSoWhKGqZ1KlkwJN1hHvFpJ+XZowBvF6TTplIeLbIpn6Tayx1gVaFVcVLlJmWoq1NZXVhXZBV4r3ARXR5P4OKV1i0fll8OS5cq2d/sIzWkEOfbmHhWcVxkTqcgpNxenJqWoGEbTpYi3MeaEaIxHOwi0exa3KxpFFCsqhvdJGQaIF9jOefV5h3adJrWJSRb5mGjXM+k2P/hIpABMRk45J/1lCnVIlMX1FtMlpqTqKNw4VdeJbOtF5Hg3jrUJSbfI6xKjal0KmtdaNXjol1QHaUipWrdXBbQ8B/LHSGWYIBnYuXi323f7Ryks1Gr3BxQmRdS4mYf1ZJiMOshOeWm2E2izpwiXzEZmh5P6GYVHp8P1Oq7mpmuXmMi5GjZbuxcaaIsZR0dMnNnlOMflXCuHWNbmWXpKIIj3Gzg2tseVuscXxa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dG6TlrN1iYy4XKBtaLLF1biFar2Xly1+cYdtmFBjlWeIi3hGinOWvMyOeXO2l0TDd4GnvKufnKTEVm93pntbYW2UeExycYWG5muOaWpMelK6hbfChodIjmJyU356cotffpuuQ4NehrjWrjp1jatxXntNAWWD0mOvp45hYY98rnWedD+EO2KBn5vWcYsRT6BQYTBHeMJQi1xvfIMFXGFHSmxTHoZPvIn/vpmgXtuq2bkDRJmdUZCJzpOGpoNhgo5enKF81po8f7XCgbHFjX5v/I6idVdjRD9dgISCQ252p3PDqmZERIq/Rn5trXJ5vG8nNy58dkaZn6FnXISIa46BTbaFnUrHtkCiYn/EK9JJjbG2k15bQ5txfwqbpElzrp+2apSafV2RdnKoMjJoojwpfn6ONX6hgoNhl3xUGOmnlYugbVGarbSqx+U53MHWNJZUl5iySax9bniJcsp+ZD5jf2OlT1yFRiV0nFmfkotoXL1dWYbqiFFKeLKwBKBaMv+hmUNShaSLkXCGjn93h8OEhF8ffXWRKEyto7dkNanJYK2hxXSOTn+Fjq/Aw+J1cZQ/OKtjLYCYTmq+sl+rbGBd1myUC2iKXmNbXpxvlsGkiBGMS6RBVsRIljVTnbWBuDZJa3Bul2E84f+GzENzaYZna6l4ZnGMhqtXhjOSmaJkN1p1a5CoXb2IhYV2l5CLmJpAdYihWYZ/UZFuYXxyaZJUimh+pnmEbHXRqG90laORfEuYb5lkwXWca4+FfKWEj0Zfl493hm9keZOQaX+KrrSAcWSwjnmBYnuvTJ1PeEx0dnCBtVgwio99mn+YkHuHs4RzbmWtcHx/mYK9bISkWUvIj3Ws/6R4eF6PpIZyUGdGhb+ioDWxfmBZajPFjqR5ZE+xta+OhXifbaViXsxkI1CSjWS0ZX+rTKV1a7yZPKMTT6eSSm1t3aVnonu4nKcsp79SKWkuP0rYYl9ttKpqhslgsX2NQWmElpJzn4BmMmy6fUmCu/+Vi36Ak4SxZpjBk76zVsdmflmuZae4kVFiRYxwg46SbGu7lr55dYOugIaRen6phaluTV50emeZaK0vcniWerpuoliXcoBTeHZ5kF19mIuXUv+StbOAwm2uslVKtTB7XKaSZ3ydVbibiY1qjkmJi5N8a4ZNiqGEc6h3enGXgSWFhr2AQW9Bj6WQgG1pi4FMd4GckaOJf45rgLeXbmhnVJx6wnecrkScqk/ZjFSXeoWZkG+RdFKPgaSznYWRi7CkmopmjKCuYYeYgc+IcoqpjkyMWZeZT2VsgIh8Z1eneGmCSL+HRHy9g7F3ATpRnzqjlc3Rmnpepl1W74OCrmpjbpwfbl+5knXAVGSDp3KrpVTBujRsvHB6r4hyQZKdTYhmqnGejnCStKqiYMuOaMhxaoGGkKt8MXiNpWxeQICIrVPO+VH9a5jIAbFcakqCUpO2qIN7cWtmYYvMY5WjuEjCp289loBxcXWQjS1kR4mHeFm4Ya+Aib2/mIp2mGC6pV+EloZtxCidkUeFkj69aki0iVFtWo5pZ1HSa6OPm6V7cJyVyYSQvKNXoZ51hnqQvdN2XFFjPXJveIeIfYXKlbBodlQiTZKWvYmonoE1UWGlVNWSqIOOv0FXb7+699U/Z6+1leSWozQwRjChXoWd9atriJiZpJ1dkzCDT0StV11lbHdnfpsm6oqQ6Yl1OqV6iJtdc/9om5RNmpReeFzAgL+UjaP/hmh2mI2NpXs7fJuZdoG3em6vgqFFpH2DyriSdGexgGigemmDmLWHoKWtsXRwm08+cp90YKK5v5SJlIV1coZGc4Nde5yKOGxkuWKoacClao6YclSxak+coGePRrByYWi/V1R1ZFS2dIywkWePbHOAOYx4cW9vXax00oZuhWuDcZfMi4iYTY+xwoeIf2afdbSHZ4CBn5RRcX1veLN5oJRm3maTeZZmlIKBnreKdolqb2Kulkl7a1p/dpmtro6KgHiElul+gkjXZFCxcp2Kf8h/fHSdeWNwdX1Vl2/QXaTSm2l5X19m/5c7bZuPeqHCUYNxkaZVmkxjaXE9UV5HdEuTeGKoq4Ce04dXasOPgrFuo51SbIR0RJlCcV1UyFh6KolmkaZxXnpylqbNeHOBr1itSUGTbbmJYiJ8T1KBvSqDlG6jenKYZpOtQam2uFjBz81wP4dzjKFKiIVQhH+cl2pMUJhieZumiXNcAW5CgNmAh5mDd4Um2l55bWKmJrEDkJmcjI5tkZRUdbHzhqqqq5Thj75wj3ihe2p+fICyvZSQX5OLfZ2tW4e1cqCGZzskZ2LWb6JEllBiXr88kYxKeL2BpVsyRYydz65dv80wzFJbVoG/epicZnhybokdhahXg9LDopWJnUWafqKje7HMcmpt4ZygXxVRAcXRAXDTlYlDWZGrAaqpg3Z3gxp4mnQ6Wr8o3mGgZ2xEt0oieKlJiZlWBKKSc1SloJyX3EiHhQl8crBEiFNkW5NMSTeHQcJ7idskapaPgE5BgpaXacuwl2Fsi7mAS2SHW6xPTlo3Ok1sK9NzVZRWeE+ESWp6gbx/hUDtuWONb2m1SWDCoH2aZFpuhTKavnBrvKVolUyNrY12bYGLoGfimtCFjlYWXWtlU4GBmWWcjZJipoS9o3WtXJKGtE+YoKqI1YheVIOPP3WeigGCgI2SfsBapmpQ9oyqeKpZcMrwZ4KVX6H0xqh9ZUq2n1JPipEgPcGHTXdRNaqYm4eaiHSgyW91REZ+bHFbdbCyX45zq050oJKvZbuKqoVicHuQd7dtgX9fWZ1Rmn9prqd+U3ZisZ+fkCFWkWiRc5BTXv+ZuoZpjWtreI+KjItslaVro5xqZ5dRkFfTfXi7aIaPQV+3W2lYdpKroYlZPZeic12hiJB6dnC3nINqdq6jlW6JY4w0rm2SfHLJXmY5jmImrKyJm82KMS6Vp3yvl2J0O0CPZYt9m7+smX2baa8uwmZctrBfd1mQeaB7UZudi3xD13txfI+1SWiaVavSeBhExp6zk3msgk5BzLRNaZEaYNOdhJCpR417rEqVkf95yY+arHicXGfzoLCGaFageo+fd4GfkYeEWl9Xa37Swp6c/ppPt1lisn1ydXCHZYVkUpyJwb+mX5yohbYrfHBvXT9u13NTOetLM4fLzWWVjqmOTGvsgshxld6iSYbCo2V0f3pLrF2af02cYcdLfGWTJ4KIcBXZnDtOkp9wgzFvmpmzjqVkYqnZXl6LllV/upJz8S1ujpXbRu1m/2WJWMCYiY6GfoyDmnk+jnBkY4iGgHtnmU92ZXSXgZ5xgGiGlmpVU1+qo0WZgZSGTGCtkr14k3qO2KG/e6R2p0xlQYiCi3dXcJzqdT6JY3DFgLcBZGODcGxZm8N4cKRscFVkmoV+o11qmrd3qEGDZndcU1h0xJ5vooqNYHWBy2eoarUkhVegg6bncaJ36IyTx1VhCaSnKpmlSv9UfTZboaGBdKJKH4uKMJuM0keFnUiAi0+bbXuNc3jiX1Z3SqS5jbnOlUeYjXmKwH7FUngtY8accZJ3oHdfpsgxxK2TYJ7ImJyYaFKXU1Z9g7FCjWNpoK3GwLehZYNwxEOHw6WZnew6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WHWqY81EfzBxkFeSZKc9T5hgSGAoZTCyYX6ugMdNq4o7anGYe0adOnCLpqp+wJlqzy9nae13YuCsQNBLd4iXSGcvy4ZZdYFrhSJmYnF4xI1QoLpcV3pYjI+hkoO0ToqdgIlkgIz/p4RnvZtXepc/uoSjlV9isKtolGRzfJ6XmliXtXC5OWeTjmRTU6R2m+Bid2WSoX+AWk2XrYK+hJyUY/+AgVhYe6dZk3Cg8nCipDu6iXtziEWzWKplQXWTnVV0i75wjYpwo6h3Qn6QR591jmqFcXi+PVWJZ4xwdIl7OXPDvkqUpoiVTI69iZeIdZ62pmhZXr9Qddlfxl5kaytyZkZvwFpJPxxpfHLAhUSbgaaXnzH/Z2ocnJmdlJ+KjV6Ni29Mklx+klyIMH9PfW2od1+AmKRvg6eTb2tMeqQ6lIBdZGuQZYKBpIPak8uMqEq9UGHArXyJimSyToZBq2XDcXmHbm1mZ4ONQnSctnSdkFu4c0N5enEwOGRzgLKMSJ+Bg0VoKTwfbYCXp3KdUahqkmqISGdwml5dmJn/oaCXG6ZovhmNSHc8vmecd4p9tW2HnZdmufKBiGtsX35paVSfqGWSeYu1Z2hBR0Nqs3dgjX2aW2xbl1uQEJl7caB3cr7EUWzFZUN0S0mDqCSAjmkXm6S/qZViZqmHVWGoucKwMCqMPRw61nRlfJare3elOW00sKeNknc1drvyc3FMT7pjbmdvl1uMpqVGlYSHq3xQU5JQpDGDY3CGkJFwncwm/7F1zZSEtiVroXFyj3dvnXV/b5rIUlnA2Z9LonCnTUxZZ4+n3N6SI6HG66PZo79m5CmVhYSznZ2Wz3GTr99EibhWb5FmUG5zcKaUVVyI3ZrDlbl7ekOHZ0sBjnK5eIVee0B0oYqhTpXGWpx3eGVFsZcwnHsvn65+gAJfcTWHYYGJPWhWoNG3ZHOxsfiQfGNbU5p7azBwPU9JdmquY2yAl2dbco59boFyT04jd5FeuFh2WVK+SmPEXFdBx6I2aXOcfXzahy51qziPh21tu4w6SoBxezmrLHJdk1eZYEtkRnunR8N2aHt+S3h/t5IBhqpXOpiRzaCghlqksYK5aW3MmZjGi9OjnVBbSm1Qrat8m0hjk7zOn4KfzqdvLrWWZLlbcv5sjUyXekWhw39sX7E6hU0Wh4W/X3RYkbenqaZk3pyhfjJkibZsAZ2Cs5vMcoK3pUaSoYcglpyHkSdVY27J2xmEZ2rUw65LCSlkab+YgFqJMn95WEKlP1hgP1gwfd17tXKhIaNyOJp9enjCY5H9iX8thLVpoTm+iFUwXKxCSIGiTL+WPXVwnIQ1YsNqdzxBrJ2evohLnPN8lgF/sly3eXGXwpWCeIt9dDuRVM6TiDexf3A5U6NfnYYGpoioVZWHgn2ljEx6hf+oWWO5DXd/oJo1wKFxoKfbZXaZO7VwfGWVWbKgT3NLjnemqT9QdIqDooCxaWVYaUZ+ltpgkG6I1HQmmXxgnZyWKlpSoVShXm9vbL6FhRvkd22jgmZpaAuEgJpex4FKa3V+c6l3iYzAO4GXHYVboiCVe1E6d4NSdzqVYZuzdFhFTrHS0IBZWGR1fpadrHp2wGVhRGR/Zalaz49CT2B4n5Jmg31zwVuaYE0OZdRWSZFptKhZVEtihZ6FW6qDurRZjFuMPGBFRZlRX9CDAUvfj6JOjlgbjYSQfolkW1ixh9JWhr2LlZScfMelgYV1tJF4U41BZE1Wu1NUTYIxTIajopFePD1pctKMX5af/3t4b4tLokN4jdYqb0Onh3qGOyy/f3B82mmncI+JalelFHDDb5VWeXXQZY1SaJ9ydabGd4ZbvHi9nIqLQYF2kJyVsoeDPpssmE5hoGp+gYa8kUhhfz+snomJdlalq3GIf3iApp+aY4+1rZB0kZr/ZkmDgHOuZ5B4g1q9pHxU92JnaK6pUm60Xn6Emmx3d72qUGaokFJWWHaeh3aUfT+XlnKNlWxHUoiAg7Jgeadpk5FHZZhvV3+MlpOWaD6eha5UqWtxUnSOjZZmhEyYl6yxfHeGhNCZ6WZzT32/y9SFebzT2axTo5efLV6hqX+CXmwyl6OHaoYNF2NCD4hoUR25sm9daZ1TsD+elP9kiaKhhmBclahuJ2940n+hiW+DYaGVSnfebpfBjJVNly5tmfB5ctGj7nWj5XicVdSLrUgyOYOQ3VuJfmjBe6mBnLuqv9eBxq5mjGpEK5ueTG1belRGpYxEmGhXlcmcb7F8UIohwSJNc6h/e3yxooY1anSpdmV8ljl+TDdkd8eiUWfHqUfKVlLO6H5xoZ2Ux9h+N56OnX6Ng1d1cJx2pCWIaP9ja2O9PXadk2BwlbHSX0FOdW5gireAdndseqdwiYDOip1xhMA1fbh6YOJmYXuB4jabTDWHPc9OZZrQSEplZIFRsCL/sUejf3VBZJqWgXe1tZ5MplisjrfTnVisRIYJfKORdH9oU4huoGheeI51dHWofouiU3d8kLNgeo1XQImso7SbXpvmt02Wj4WEkCSRfJ2XTI9sd5m9aDysnKx4gnF1doueRLyLk2mCVIiUcpCrX5GUlZN5cIyIdX57Q514poiZXZ1fj4lYsHVZjIuUNWVzhm+AV8WXa3BWpIx0Mbi6fz+BlVCQgGxccnFpWLB6/4qynbF0eI5/mY2Wbnqdyp5jeX9ha2mlZLSEjpeQpm6Yml5xdnejZIl/nG1se5hWpYFrgaCXXHJpiajiMBlmSGiZbzNDraogaZR3bFR+iaN2jpusef+4mmaEcpC0WV1WW7qrO8ymXl2VZmOalsi0yLpsopZzvJCYf7idgqCRh7CHgUldTWGNd4CCU4V+U8WAQEQ/dJBYeHFRd5WFiHm+np21ljh+g2+whYaXamyOY1u/jxfPSl56h4lAlmtlvmFT37JIe0iQdrelhAdblZGoiKJ6fq4hXrOA54yQ4zetdYa/e9XJv8NhG8mFUHm3fJBdUaJ0WHWWy2nfSgxnhVcBz3kaLrtkY6FGhbJQFXAot4SBmC4whbAnkmyYkfovUpcrdeO0MNFvYYClSHF8XY2V/TWjaTY8rWuZsKt1irSZY12vomGISnaaf2CFAfByaqGGl4l4Za9agVOUqoBjl39gbUxjc5PFXU+8ib55lrl7ola6U4qefHtbxk6IqI2Nh4dcfXqmm5p5TpuCu4p1d6Z7WpNXe5qBiJ7BZGOWipGLiKc9YYOrbJjYpqSQbHV8pHOKW1l6c0SLlWKyroNlYYyUhKNrhkh9h1SzqoyNwI60ft2TVn8ymUt9Y0lBW2RLZ7RXiEFan517YKGmfq1wln2gT6KBxmVedWBRskOQaY16yHZrWXnhfkaAn4BceX2Mf5OPsdW6vHmNkmqpiZpsdrR5mH2ouf9UqoPXv3TAnLqbTZnPSoRUimxrCHNxpUQ7SX7eZ7RTQS6anno3jsRZl1d3OKSDVYWGgChbYnVcS5+IKHy+gLTK0kRJanx45YNTbox2Y2CVl0UhUwGbIzCKI5hdaKywiYGVv1bRSWLJenxoTDyvtW5FavBTiI9rgp6uRjOGNXS2R3p526Z3X6yRoIWiWmzqxYdQgsWqy2WHgXBWULRst3VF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ZriMa82MNryobo6fiYQrXlo4cpxh0KtvFXuNpliNjoF+cXLBRG6Bpn6EKLc6o6GnToGmiluSfVmUr8O9tFtXe2lfgWByZ3y8g2lsw5OBYJyQl3vFUpNLSYmvg22DV2J5D7ByJGRh0kyWj4VdpW5PaTJwoJhJy5dbqGHuL5ONs1O7fnmGpF1xSzdweLVodYpebmqMZnsQkSaBbGWaAXx1NZPBfmKLWFA1Tm5pWFeYPGmQbH+Thp2JkZpUmKwwx75pT4Zya2Yp0IKfj6VhbqdyzJVBksfuqCN6r8KCzGSnaIWBk6mNmKdqYI2XWYN5bP+NY5JypE7JpYqXZFpzl2NVvoiQfUp96Vx+hXmpk6uclV11jH1/N4ptnKdyc1ILaZ+Tk4qAU1dmt6Ctn39iwJyKRDlqXoSnUpS4v2lNbImn6+FsrpM9WZWFz343dqtzP4LHq5aJZmFbUz+cwFWQhpGYoFa1ZaaUXLaPlqR7WnN72rqjhZZia6GHeLBxATSUzH2tlYyDJ2ZpX49ZbXyrmoOtcLVVqoSbLpeGq8VXXpFXkG50fZFIum1hlXKRWH+EZZ6DMnZ8apV9e05/nIVtcXRoq5OQc5yZb3mDknq4hHFpQkxjYGmBpG7hXWaodWJ7Zr1GeJJwfk2I41K/dpqM/7pYZGGioHJhgIqSWbBeduaIX0W/lkV8bIm7ZaSOi5Vce709PoacW1hDWnViWGhWcYqZxaJUqH9O1VFgmHhsuMt1aaaFoo+8ebJ6ZL5NxH6nanYjprOqlHpyfrWKf56cOrdlhYqKpFV8eVuBe4K2fV+QhHqhlHZ2OYJXt52ljrtfsqeHQFnUdrFZmocaZEGTtmi6d3qTT4NahHnGe21pX3B2a0JeXnuxYJBmckGopJyDkp5ohYuyhlZ7WZFepa6Sknyop5tLOD6mank4e607mpqDdZ4BX4mkeoV+d4djXFJac5pSc6Ftd2CCp3ypU4RtQF1xcldycJhbaxxcmoesk+5Uq2c1ZI5/hJMbdHyiIb4+cl0hkbFurFP/nGhtjn+LeaqYKpV4mjKUkJq0a2RooGiWsthmX5tbZz5HcblVb4yXQkFrWbZeoBi6j4GIUJJXKNGCtc86V885UGSByE6MqZw4ls2QL7R3d2JgqZB5lVajhzx8VZ1CQTaNnZKehcZ4i4eisnBMwImYAbvXfq/LiFSHT2NQYJZlEYNhuMasmYd91Jxkb/mJkaJsOWhfQGViC0OJ/8R5sWOEW45rb7mBn4KHdZFoWXh0GahNjj1LmHoWcWFixWCaUrSDZYjAaGyhhHbcKpakhGcxcMyxiI+oc4ZGeX6yczKgYr1+XYBihrqgZJSsrI+zUHtoXrlOgmpjn592kYOQfW7iyZSBiLiMQxW3h1GFcJw9bv5KmLdu1HQ2rlG1fXptgt09hLKzSHvMqA1lupcBsV68a9T4sZBijyizgdNtdmx+T5p8OUJ8kGt1b3tfca19X3U9gGhubXZua5bAj6mifMyrvzSfaJhbtnh4XWZUp3j/ygaCVop4k6iNarSSfZh8b31jgWI9h4N2YXqJrYpdPLqDamORnP2jPpWqZzuBpJZxaqVHfqtlgpx/lYmYfppidF5El417hnCJrcCus6biQ19ofVmIibdsfrrpqYCWjIymYqKNmZ1uTYbXhI6TpHCKYa6TQICGcph5WUezSH+acndRgW52pLqeZaBaqbxzh6xDinDY07qFjXNnmMRyaX4/TGykn4h+ijmm7ph3P36B/093aJhUP5Z4c2ZpiYwVYUV+dpOMmGiycyaKWUirez+zbfRB0GqFK5ZOj5lNhpVydp3Fljl5N2mXd3B2pEZhNI9xvOPY34zcjoNU5Z2ZhuWvIGvLfV2EtjnFlUo8oqRIWN3ETcZCe/79dWElmV+EWc/INpl5WWgNQ4KLTWZNY3UnvDhMj0zERm2TZkvIhnlJotSENG9Wm1ShoIX6VXgqhOjPeMJQZD05OJTWAYqUWY2232u5urt0V4dKjCNjilKr43KXW4p1e5lnhH1goc1ze32yhoFxXJSHXEF4NFJ1uo1Wb5ttSmBoO4xuWI9Rc3SKfTRZf2eAdkpeWplvi4HOstmFo2xih4+JtL7eqpMQg/+6moRZh2SThZdvhGo1tMV5cmZtm7KCd3Nmk3OP3ISVgpW8TTaKklKHop9ehVhSgoSybl95MqJ6dWko6bxxZ63ClttVO5xzicsS0S9W/9JTtG0cY2NblhV6v3hiZrugwVWScZpkn2VcsAnGeKKek0JTWRwjPlX0XJS5orNieczXXcBYLFllQyZwlRdrdlh5FoR7YN4u1Y8/0Od3M7X7e5c1kqKpa5+wlpwrWTG1gbl0co2AgG+FXEizealygoN/i5GYZ2WKmYSdlnpdf3OFtYRBfkF0gn9/lJ2hbKD/SKWcY3FbSqh6kIVKXqVog5yXv05ZYZiQcpaYsD2jfG+OloZHamedeKWfZUcvS37UrF1bmFuNtK2Um7JiqpHB0UqiaLiJXlBRe8VbkVJfj3qkqgF3g1cjcZyldaFdfJMziGBHom0oe653bYOBo0Zeka5wZXyWjTS+kVtWhIpT43iMkqmVwYBjly10XTHaYngmmmmGsMF4nbipi4xgeo9qvFyPZaeJaEmkxT6ChDO5f2HHGyhZkm+ya4/Bq5+0m564f7WdpGueavCHIii2kz1efVk0rn+Rg8tckEeLiIMth0Bmr8mIaZqriIijU09pel1oaR6KzTW9dUR/nHqeY7xxY3ac1GpOrLtKeIC+ZimWQoCUt8OscANmYHdhRzDiaiqnoLqg0KVMnH+zZ3NQkLx+lU7beDwBaYWKV6SIsmCqpbx2cpNKr4rHSq1DVPleZJCMdkh9app1g4CQbZBtgmx7f3dsvWKFjDGzWr5HfIJ3oE5+X1l4rOCke6GBh454PJt+lZqMdshpeqbJR3mSX4K1wIRhezF+k8hnTk0MhGdJe7YpUEdwb5p7tYhrfVqAf3qhZFhnsJiEeLpSp3+Qik5+AcNo0GqBzD5tY4tpq4TIdWY5rZuNbF5wpIJ3qZWrYUqHhIOeAS1ul25XsFuyNGezhpqHgMqtta8P1JmYXEpgY8JqQYiQe2m+oM9Sgoe1n6OYaEpmfrKhkmhXeFtFsltldW548k1iao9ETH+WcWNgfJmj4B2ne4+Qo4Wsv4RiXr2QbphJZ4vDnoyJgI5qdp+omYQ6k1ZjbEz/wUHAbqF6l4KBX6KMh8K8eWmFmm9PW5qUlZZpa5SqjXC2ineEjXeIkHNUuHiEspypeHuJmlmdnoqgY4Enj2GSiXOMrDOvh5GIw6jasHCDb1d9W1qZdWOQumxjJSSgsJRWt62NXIVDc1dUY3uHpo96oaJxwX1NL3+aozY8X1WEgISaeLynb3RCe01sjKVvgoJxhaCbhVhmbzSIb3qddYmHewF+okhakFxkxVmkf5x5kdHCiG9vVXueWT1gmiKZtV/RfmaYW5yxSqC1Y53Dqcx0W1SdlHWHj4taPHu3koKSaEnJlIxNa3OwhkCKnLB7lH6KgGkveX2Bo3FVskVchrqyiayLO5eBgK6BsLKSN6Fmq6CrVHVAgiJ5imGXPGNqsoGXs5bGZGZgm51jJ3plksFTRngYcHhejldXd1Zqz2CLpn+EtWuCgHqAqKuV8JlWu5pVoISeQnmHlI6FQ02moGQ8lVd3qWWKj6OU221qmE9iU7n/l3aZZoClhyZWakyyu5aeimimkcp/OoRuwm2cp6NDWXxdSXqZ4ryYoG2jXIqnrHCbYa+KxVhSnZCMdt99q9SBj7uT1NGv06JAb694gKN0iGR3d5pTYIV0rDJ9VuOQZ2ZLUnWrrn9e2YuBfqx5sYN9MlHDUkRgP46ngYxgRakBdtGfKzdeyneYk0t6k2Taf4CTboKEm6YBbHGLb2mOfVd6n6RkbVyPcJB5YVmUi5BfenearKKFeJBth8xsvp1clXOGRVtzio5WpLyAS5hyh76Sh2uXbm2Tr353hpqdaq93in+yd2BfmKt+gyaEmoaYhHOoYlh5gH1OhoKYnL9NhGCKb1OgW4U2WmKYNGxZwkWPl4QVW4RMfaFrraV8al9hdaibeI5ZqnpekoZ/krtp27y3VUahk5OSQKhVYI8obY2NgImMXpWWiJGsnnycs8edFXVd0C69rWbFZMFDMqJODVH/fnZlK8+Es5GpO3VziEdvgoCRhZRxhTx6uHgrbFOap5+UmVNkZnMxnHk5rjJds9VOu3WPfKhYZVGOmmSRwTigbJZpooDFX7afSuGZUHvVPVVzkoiDqFVyqHR6d2RZaZuDgHORvq9RtZGSlLc5n2eTmWaEoV5zqmpbZk6pZ7+PyrFuybxCWXdhVUPYgIiafqKI14yJhHGDtJsBrapTdaSJTItPckZUYqKFdFMsKW9tOzuXQmm8sUtToCgvlUEpgYx4v31uhyF5R9ONiNpaw6PhIURvY2B5gJeeZG7Byji2cUVaSqimRVackgFfYHpjVmKoVISSeFdmf2epd41wSIh5HyaVhOeFn2ZPY5PHXW6ml9R5W1pMn4JoVE+Pu0S5d1vXREeTzFOoo6pUu8ZtmJyao4NFtblNiX03UpNqOq6gq0Oocko6Fny8fm5gnW5OWpydoW0+WU6Ff72FPGN8ZTphlIFkE4YubXNdb3WPAWCBmJhQtLhjsm2cd3mTrcCRzsRMUGirsHytZXU00bC5c5e1vYNyOGRLd49kyjNlYz+yh8qak2ZuhqqbaD+TNieAlJ/LnKiWgY/UVtODdU2wcmOCfZhrjo16iW6rr7KoaGZ117Z9fXOCxz5ufp6ejMxQZ2I+WLltc6+2wIxySkp2paWAV4ecmn5PKqNjNROWtWetnExqUeNCwnhOaVV8IEF4/2qARaJrQ2SG1nFLpnJ1YGQ9qGZfSiBrwsHrgqe3TmAmqJYBlI60Rj+YiaJub4YKXW+Fdmeyklyzs4xlmEaEb4iGkldcm7WFk1d8P06eenyFqZ5qb1tQg6g/aZ+Nd5FlrzhubWRst7HlLGdUfknHpGKAdrOagAKwUFpleomoXJygrHh4YcCgamoxOUSAnjRybW1inmmF2oiLSbSMgXlc0FZzKmTRsZ2ielyh2LqZ2IMbu1OCdGluwJJKpou6X4M9WIe7RGKOo5eYf4OgyEicb4aKTFEZaHycfoJ0mHclSGlchmhtcIV7WltoRm9kZIJ1e7i9lql6bm+PknmtARpunaZeTIZtnZaCmGF3anqqUnapdFFtZ21nhtGHeHpoZZJ8jGWCTIeIbK6DGcyqTahfpkqBnqR6hG4kZqGwlkpQbXuLbomihv+FkYBmsqIUN2lzT36uhneI06RIeXSUildTYHGgtpODUVmboXkxq46zs56/VaSLYX6PhDNyrH6Wc4s4QG96qZCoX5ZTqaVeonR9o2qtn6eqhZY4f2tdRVyzVm5UnYiHskmP1kPLRpBxgFp5giJ/TGw2XqA+bE82h2GYpTNijb7ckqlwTs18nFqzdGpYa3jCpDCLcoiTx7Jqt1+Lj5lupoVLoYSEo38xcaSRMXaOjHaKgXy/WlmMorQ6y45OnWBzV7KRjl1ns4pdfIcljQGNYcJ52ohpa61aX4Y5RrbdZTqyZ5JzZE2RirOYmrRIqH6FOYyb7oxXgDvJsE64aWilZYFXxL1LpI+VlUq1lXw9nF6gaJl4kLGzi9JuRdPhvp5opZipTonBP35hgKdr1I5gdXRWbICNoKFYiZKscqUdjWNVdEp92CXGU01/dHpmXm3Uw1ZM/3SteYWbPHiuvYWOikJ4ToSljyliNoaIlqCBfs5zmZEBXbKmQ5ttmaXaXyx7Xp2QwVJQgHN5qd1gcZpnloafg0Oopl2/fXWhhOPOTkOdqstpaiyERmF/sqdBapBvMOiyNnWFsHeFfXuEiqu5YqKOq8C8qqmMc4brXmGuvIaXertnf3qSmYk1fZ9sgql8Y1tdpqtYY0Kxl4SsoVOEnG14jFqsd1FsrbReZuxkjElZunCXW72wglRqNjxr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VotMaKjXsXuAZJ6ww79WRlMPWXV0xlbCOKs9RzSUWptPv4uDnX6kHX5em7y3OnprOU4zjpOQpF1wgV+OY4BaTYJtnWxFU4SeXX2IPj6bRYa/hlaFob93pHvHwVuIvEKyalusbIt0ioNfVHR1iEp4cFdkV6D/aKB6g5t1jWmwiIp9bXCix4Zjdl6COEtST4JzgzdeYZV2NVCcbDiugVy+X0Bmmqlss6yYeX98RL6BljGZkG5WkL/SbLSytIR9gXR0fI9vkUGMo5Vuk3bBfoNUnKKWaXmJcIB/mpV8dolCmWWvRoWQs4jdYcGirLWNUJymeUe1jFFzcHNhZZfXo1ePp2SDemSOech0anBFY4GiM49PAZiiVri+lSOLjIppla3XRGuev6GERX/Vo0RuuF0zjWiIhn62lpGWuU61iIGUlFqfhm5+AWhzgqrHjmqVanirTJZrVphYbcBolKdDUZpoVjx4uzxhs6fOdX+HTrJvcqWjw26Yeq+zso1ak2h2bMipR1F9fbagN1ykiqeGdDtBi2I3mX1ihzJZUpxTTKmKumM+cX9sk2Z9tHZ3e12ca6t4TeV2LLmIqZGGsoWUaod4U7NCcT0/XprTempxf2ObrMKQQkhnmoxPhFyYj2+Dk3KCh3eJeIJvXWBpzKRZuC2SnIdXOZh8ZVhukDZzU4b/ZY2Gj0WQf4mWYJNyeq5ZeZNOf75wUELJlYp1lKOVkohZnpxtPK+MspGAnGZyUX+bhlx1WW28eGphVXZsoP+Sa2JDeZpUc8xlq6bRgap5V3yATnV0b4uCN5VXysyGoJ1Rd5iKIqOYqZxpoWOiX+93T5aKd5CWiJN1dXZ4nJ16gbyUR5hgXHSUfIa4j7o0qlF6Z2VncWF8aX9kbVJTXomGj2CWJlygldSAhXpwmYJfZch2fupvXWW0gLxhmr7jfZllT4JgmMeespNwpGGhKZxRv2gtAbCsami/Rry7bnSZkZuZk5NdibKKmHOUpnZAg7s9iqePMBH/d556l3uohnt7fp39UD6JP5F1wpe1W1GLZsB9hV59YFmlInRxUX8janNyLnSckZGaiJuLOlmKldujSZ5LoGlxW+R2llmQWr2wpnlmW6WCjoaFe37jYdVbhI1faDNCcJqEorWUfeC619JhWZlgqsnKkoKsUbeKoMKknBSA04B+Ppe8ZKqnMmHTMi//b4iwoJ6SqoOTgclaTGOQwGWCwIORg3i9Wqo4xTqkb6YziVEyb4dLfDm6MHHXqNBAjL3Ks5buZNG+TbbfYsFNcJdCQGtse4E4lI91jV14Rc0iPFibx12gjuDGgHCudZFUa2V/WaeL8oI0iqaEW6VHAhG0g1U8dmdChrJ1ub6XfbqthGWMK3eDQGGtkzNhbogqKmxamMlueZO3R0mMpWdxWXWScIiDfrK1r2xmKne5zJNeiYiWZqK31/9CkGIBVrOUZ6l1zX1aoyynntnwnYVSl0SXXshghYirhoFmlrJ0o2K4pVI6fytQoEuMemJ5ueBhLkZ4QH5nRZGQ9oKThis7jGe2d0qFPKh5L5ugyD/HuHRbSCzsYIWVnrWGUoAIcZH3nMByZb7JpKp1pG9my6bCmV91jagwpXKYk0Crh6DxaGuPW6hGkWB3lI3EgqCOq2B1lFlPtGtlR1SceIBY1KH/iKleUyp/mMZVcqp7gF6QNlQ3GGxMbKZujrNz0YiuV5XUt0htXXFwhXN7dJaJrLdxe3VpjYY1Cjs9jFdpVC1bdcF1eLe5oam5kZlekWCeylF5TqFw6F52qpK52sh/ilWQbYCIQYiOzYeWx+Crp1eGjGlYPm+Rl3WHWLxrn2VxbI6Mk7G+dKmptZiD3itefHqFVzg4v5I2h5E7dY2Ki51Jh3vBM4e1Uml6REaEtMuxs7lzhpdZrJcuP9+IS0D/hGGUgE6ZjD+YqqJzm45gcnZUX9+Ig4DXPWa2zYxUqqSEwr9B1RV7aq1sxZt6ub7KbY93vAF4enyebzifnpGm2ntpV3N9lnV0jE56mYxjeJGDfT2IOhKFaa2Hcmt1i7WPmyqWbtd8dSB+RHmpZ46MqrG5jFxjX2eofVF2UESDhZBMeaaelYZ2apNlzKRxpY9pla2RmIF7XXGGgKD+qrCCqKDjknOat5K2Ro9smZ3DqM6Vk2+/RXV3cn/RbjmFeoZ9tnxxcoxke4+miXODQbiSdpRpn5RvYHw/XH57OkiHiZndeI2jxz5ue2M0l35viLZ+eE+2oZJsZHaxa75mZ5pOmHaBuoKbYj22b7WounBlUeKT/0VveWZyuGxed2C7O9Rf46iXiUh9l+gwo2fHqYBO0YZrn8mpPYpe0BjPdmqnw46SH2pCW406n7PmPYYByKRbpN1edi5D3EsuWDxewK9TpaCjtL+xflCFKYSUhirbf5mzyW1jeUJY012QeH+0pkUngGuOt2WxhbnPd22FgGVMb8nGfnZgUFSonG5kpM+akIshTV8rpLd/g9YoJWCCcYiwoVhPX3vNYliWyDmM0badoIY3nLrD3UpyOTWnbC0jNXlIS7Apq0aWvWA/nI3BalaDOi1iPDOW0qpIh9tYjzGEw2dQZ1NRsYpddSBppIawK9UOAauHw9twi3+7H4GlXelgj7xlRvKESXFkh7uSb4l3i5P/M1KXjrBNgk5rc2hYcK1vcmdRKc2eXUeNYIV9k1Bdy3r2h4tvbXSCdI1dYWB3aYCEoIB/fZGFYpdyhHd9hXNyGXtQptqIqWiYjKYzTqGuQnIwWZOAX2WBfCp7io01hmeVurm7k1ZKnmB6P6WdbqOCX4eTr6Zu2paFarmRS5CoWqaHgX0xeZlcjImflVF9hkmFo3SDgWyBhIqKpbmakFSEkIXJlfikqKqSQaFhkKepPXxPYC+sqYN4nl5mdbV7g5yLfWRjiV1sZ4mCT1yFknyLsbJFe3JbZZY+S317s0KWm1l9m2qljI+osIrGmpFdgaC5eTBTAU2hQ26toGeFpK9Dt6N+gLlmhEFomcuDhzuDmKHBiFzJg1pivX+OU1avZqt6sEacmr94cqpoiYlgn55w6qNZo62Qu3Sgc1hXd+ObdUGDilOPao1ReJLw2aeikUeslqqdcYa1uF1f2IOocq9gXLG6f8Neh4VRxamPr6ORP5B2k39zonR1/42DRTnJUVWdfoDrg4F+cEtsrIfAubhzcKNsQGByO7p+l4StZ5BsnZ+FP5qNtVCIdFJqKYd4rJ+JbJUuJKmjl4NmfGuaa1GNGd6wlYdliwGLoNxgTqayfsmqrIiTX4h2lKmgP3mQsqJVVqhjS2qQkDfbcltD2ES4h7dyGyI8PKJthJFzil5pcY+SmZuokYtPemOR2J+SjjKnbYSMqXyjgau4mlOLfUpWIH2Jin2OnLucgoB4AVe4fmuyi5BopZSKjXuPXs+0cn17fGySNW2rn4uAdapXe12eeqOVnad+ho/Jdo13vYeaeEmxsWKXbkRxdU+PfZRRnHypfquYU4Scl3DAnnGUq2h9gqF5lSqoYVVHic16knnbjai1ZXRTTIgS/6DAqmuGobRkjFVf85tjjoeohpuyoLwaYbk9TpqumV9xaIaKl52VYiq5fa6fkWFIsYNXHnhvhn6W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YHbDkYlxi4haU8SLYdg3XseEgZ43bnuIoFh+gWNhaIeST1Ngwc9oLIFWT3J+QKlPn3iVjiR7RJPAkZBzjmGBkVhfS4yDQW5MckZJOVZ5hHsrt314opidZXW3q3yBnsZ1sndVeHxqk9Bvg4GLdIZwtoNNO8l5UwGkfzZ+gLhdlFusp3awYGJfz5GWn3RZL2qkkII1dpXQiKm9pXmAW69zfnpO2amnnZKUXE5zfB/PFxABXkpygE9iBbSoTYN3fm2VZ2W0b3xpo46KmHqwdH1FcJOqeX2EUotNkX2qK3mU0X+n6ruCuD+HtlGQdpkie4BtsZeyTdy74LiXJFx+W1DDPWMvi1pcaYaMy9N1QJHlTtk2lWeAa1ymdTxJuXShZ6+7QGGkjXaLeoC2nXh1oWsrl3tzg2ejWJ09iJmydZOPjnLIfqCbo4CreYhTcI1zjL9LYUx2iWqJT5aZgJV2ek0iWUpch4iTW45Vbj5rpMpcM15A2W1Fhp1wgsS9Y27/k3d6PXxqUYCIvpbLGlOomnZ7hHuEf3qVmXRmZqehgXp/d3OZcHt3bK6env1rvr9xyROKqL9J156FdZpueX6krVzAJ21UddGDf9RqqT2YA4i/w818sjeylLl0wGG/TzyDVMpvyJxWld2AeoS2Ol64JKdLrSeMj06vtoqidEChG5d+4lmGY5RBs1A9XYqZkZxAtSa2LDG8ilKQWYH/jm2VPhxLg1RbTIV3kKW/qsZXhZ5jiZBxZnKiusGmU5/RUXpjQYBkjae+l4JVqYxpok9o1Iq8bG90kXp7glTslP/Gmm6Ia4FbjXx2cHGbNoO2hre+sFBqma24q39WrWGNcnRnnUqImn91ullptHxug5CBaLV/qqNgeFuadq2MYl6aeIeto3F5OKUofqeGOe/TjlZeqXt5bLtZFWsVVkFsZLMCyNZIaQ3cgtafj7mXb7h1/2OuUauzpKeBvEhgVD6EGFVDhjaWTehzuIa6aXscz9CmaZXMPX5jmZKmXbhrongZQsRHymtxeE+SpGZOl0iRSOrVrL2PBZeT2HWIenCCw0mfbY+Wt8xGQUGCKJej/2l7j1t3SJN0f3DgW7aPv2GEoUWRuoqdhaDGi5jCtEqlTpeuaapHva2HTDtkf8JwolXIYoI9nEdfNqlobIVgpqRYV6CJP9Z8V4R5WWh1Rp6tH4VePb+BdHUueX3Km4w3QZ6DoMRdjIBff8fFbb6Eb3e3WEFrVVVemHBtYXN6fHVERIE7iYOXNXDU0ZI2aTKQdFhOfmZdZlVfYIeLnYWLdZGazLScml+xgWVebl15AX1foTJae2yQR4S5aW5vZWp4NDtJh9N9qmZ6dJu6f0h4iLOcGbIvVYlsknKRko88lIaNkWZ8hE69Qs1kmZN8UG95ll9phI1fe7dEgnabf6mEmpuQbXwEsoWXkHedYqJAqpZ+X3qup3mGX46ynD8mWoCFT2SniLakxmFpqXo3UzlVsF7FlZnldWxaf3uK1wGOecG0XWh7XKCof36b3K1aU3LMbniQqlOBxoipIT2ZTcC+dHVsj6NOnp+TldllnrhHazR+xGeIOsyjwyKA]==],
    b = [==[h7mKnjfEjXps3gZbpHqbxC4ahVmBqEfEn41Vr7kmnOwMx5jAhQmilIynrXn8pHgkm7vPq2W/35lkgh3afRo3j4pqm3z7pj6Heez8qQogoQmcvxrW//pFnuvEd9jUk96ucfiwro28pkg4sVmAtLjo/pmanRstgpkGlqh5p/a50zicoaralihNvmvprhjSjwkOhhiWlq30Xexgh/qskHdnoVgPoBi7l3oVxavhlW18pTpx4wzSpvqSoS8kxDkkqS5wf1e2arfgfofeemgjhJdpdSd7d4eKiIZNVNbra2dNdgcyZZfjgleHiyTZd1bldJeKcpbTZhgfZld3knaFgYdwcDg7nMcQdgf5bJdngVhefgbsZpgIeLgDateSjFfFZVZxghbZbHZzcCcAavdDgDcvbidafra1bhfUflehfVdvdudoerdjX7Z+cncWabbaefeBgYg9frfAfTZDfUceXchQaFfNcafEghhXe2YPfFcwadb7cUZRfVZxYzcMdBeeeBbdfGeDcndff/gWcYhHe2fZmamFiDgIhQfigieigub8d0dBj5geiRcrd0dDdtjBgIhzdufkcddrdnhDe6ecdxj8d6eBeyfrlIiRe8fMktdLgFkvkGiOcjjEh7dffUjMgYZNjbiYgiiUeVeIe7gDhDgzjnhahxdzgDg5hKbnfkeMbUebjvhvgzfGjWiCjEdMjlfLhreEglnIkFdmiPZ/hkgcayc0esf1hAh1d+hsfyfSfFj5d+kCeXcljQdKc0fqe2gvVKusrqrpTHtemyndaSGz7olIZSvJItRxX6MFLAJ0NpVNOtKK0qhtQZWzGIgNQKK4G4ODitszewgobeyFQfuCV+UeaCy7ptjJc2lrZ9NXaqYmxoLhHctF//WidU]==] },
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
