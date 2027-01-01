-- Nova LLM: neural language models for the TI-Nspire (CX II, CX and older models; CAS optional). Lua script app, no Ndless needed.
-- Brains in this pack: Small. Each is a character-level GRU network trained on a PC and stored
-- below as 8-bit weights; every chat answer is written letter by letter by the selected network.
-- The answers themselves are not stored in this file. Effort 2/3 use beam search.
-- Tools: the calculator's CAS for math (or Nova's own math engine without one), lookup tables, templates for poems/stories.
-- Joke version: the caveman persona (llm/personas/caveman.lua).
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
  { name = "Small", gen = 2, h = 128, epochs = 256, short = true, sizes = {23424,49152,384,7808,61}, acc = {100.0,100.0,100.0,100.0,100.0,100.0,100.0,100.0},
    vocab = {10,32,33,34,37,39,40,41,42,43,44,45,46,47,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,91,93,94,95,97,98,99,100,101,102,103,104,105,106,107,108,109,110,111,112,113,114,115,116,117,118,119,120,121,122,124},
    bs = {0.000837733853,0.000344980275},
    ss = {0.02295332,0.01972501,0.01813618,0.01870428,0.01596802,0.01234428,
     0.02384069,0.02089291,0.01760861,0.02016656,0.01770353,0.02121412,
     0.0197559,0.0144345,0.02405598,0.0254126,0.02150467,0.02205226,
     0.02966507,0.03150217,0.01628531,0.02344879,0.01921928,0.01682049,
     0.02283311,0.0240541,0.01890568,0.0266098,0.01787979,0.0247427,
     0.02164851,0.02238632,0.01875784,0.02115671,0.02304639,0.02175229,
     0.02682631,0.02282786,0.02404173,0.03342677,0.02852309,0.02116281,
     0.02240239,0.02149468,0.0235381,0.02053434,0.0241889,0.01589857,
     0.02752774,0.0219586,0.01800707,0.02197945,0.02088615,0.01585857,
     0.02494682,0.0193378,0.0174753,0.02406189,0.01700841,0.01891726,
     0.02213802,0.02581209,0.01896348,0.01713492,0.02013997,0.01717877,
     0.01903765,0.02233038,0.01908873,0.02441959,0.01854341,0.01860129,
     0.01849758,0.0238194,0.01684946,0.02514356,0.01942349,0.01966795,
     0.02205155,0.01463819,0.02004249,0.0202336,0.02225645,0.01944696,
     0.02015807,0.02164859,0.01832988,0.02869887,0.02180956,0.01876181,
     0.01435757,0.01145404,0.01226957,0.01691337,0.01165281,0.01309925,
     0.01870626,0.01854544,0.02376132,0.01868271,0.01927421,0.01635528,
     0.01790343,0.01977685,0.01442795,0.0251642,0.0200202,0.02436991,
     0.02211282,0.02172932,0.01799131,0.02615981,0.02524214,0.01829472,
     0.03704543,0.01965439,0.02154784,0.02280959,0.02370871,0.01768023,
     0.02883994,0.02450544,0.02062496,0.01903043,0.02066743,0.01205193,
     0.02098791,0.02621969,0.01679374,0.02099675,0.0321604,0.01723032,
     0.03047457,0.02881344,0.02133155,0.02149903,0.01960166,0.02021809,
     0.02778176,0.02777332,0.01486491,0.02574993,0.02468544,0.01391234,
     0.01562139,0.01742107,0.01290024,0.02399727,0.02485487,0.01568843,
     0.02237567,0.02423571,0.02013814,0.01865934,0.02151284,0.01561495,
     0.01911738,0.02214228,0.01910111,0.02292796,0.02084071,0.01273515,
     0.03079423,0.02880256,0.01730994,0.03050513,0.02686134,0.01994512,
     0.02006225,0.02654833,0.02377622,0.02152388,0.03012617,0.01584311,
     0.02204167,0.03581677,0.01762711,0.03113054,0.0264335,0.01726044,
     0.02100684,0.01807458,0.01663891,0.009546685,0.009950513,0.006833472,
     0.009398849,0.007727354,0.01084404,0.009684072,0.008983589,0.01354675,
     0.01011001,0.008332849,0.007075883,0.01583409,0.0107316,0.009180176,
     0.009102968,0.01026952,0.007660661,0.009781382,0.008098178,0.009426427,
     0.0072932,0.008098691,0.01082121,0.008788858,0.007840719,0.01040218,
     0.007823221,0.007181513,0.01080616,0.007499577,0.01414162,0.00731141,
     0.006484391,0.007979655,0.01251242,0.008441098,0.008427505,0.008128526,
     0.007471948,0.008377295,0.01465062,0.009016092,0.009407642,0.006482354,
     0.007267309,0.007420059,0.004485237,0.009377655,0.009553906,0.006359481,
     0.007699828,0.008099589,0.01124388,0.007778675,0.006988323,0.007937568,
     0.009050397,0.01130643,0.01148996,0.01155501,0.01026321,0.009492121,
     0.009248625,0.008373348,0.009442526,0.009054481,0.006997361,0.00822026,
     0.008762145,0.007380336,0.009911311,0.00915499,0.01208647,0.006693395,
     0.009135778,0.008494875,0.01048043,0.009476214,0.007977735,0.01011066,
     0.009957452,0.007167992,0.0106111,0.01021505,0.009942563,0.01336795,
     0.00909623,0.01455812,0.008028772,0.008228326,0.01076833,0.01039119,
     0.01167852,0.01081141,0.008476836,0.01034662,0.009060814,0.008139107,
     0.007296105,0.01071135,0.006496698,0.009686527,0.008655048,0.01154869,
     0.0118034,0.009690676,0.01348939,0.01052227,0.008416544,0.009361604,
     0.008015251,0.007978517,0.009681604,0.01117758,0.007448632,0.01303798,
     0.01088956,0.006831394,0.009311501,0.007923024,0.01168798,0.01213534,
     0.005499435,0.01036274,0.01014579,0.01067659,0.01441733,0.00546256,
     0.004891578,0.0065151,0.004993385,0.003568911,0.007695125,0.007315339,
     0.005900377,0.007843279,0.006420466,0.006816554,0.006602057,0.00657992,
     0.005819263,0.005623057,0.005295318,0.004873739,0.005253364,0.006659144,
     0.006002657,0.00623964,0.006770275,0.006673191,0.005785338,0.005648169,
     0.004891326,0.005802375,0.007187595,0.006216267,0.005819113,0.00718259,
     0.005519806,0.006415896,0.006790542,0.006960901,0.005240114,0.00893984,
     0.004693097,0.008031946,0.009161106,0.005410696,0.005843963,0.006225043,
     0.006920775,0.009614014,0.006141553,0.005854842,0.005793165,0.004982082,
     0.00666595,0.005580284,0.006687246,0.006644638,0.007511867,0.005622178,
     0.006859299,0.009927213,0.006518808,0.005999242,0.006190099,0.006106589,
     0.005346604,0.006066498,0.00666009,0.006504102,0.004781869,0.005617467,
     0.008081559,0.007047176,0.005863844,0.005705023,0.005589888,0.005033875,
     0.007598088,0.005903084,0.007427892,0.006170866,0.005743613,0.006195106,
     0.007018106,0.004470695,0.005399567,0.00477364,0.005552708,0.006159857,
     0.005127281,0.004982035,0.004566671,0.006508019,0.005777497,0.005354479,
     0.00653491,0.007582332,0.005843854,0.005764568,0.005308201,0.00652623,
     0.006451237,0.004889068,0.005777567,0.00721704,0.005437089,0.004363193,
     0.006875351,0.005575808,0.007075096,0.006562878,0.005121579,0.005187859,
     0.007014329,0.004573617,0.005557728,0.006792736,0.006138255,0.005776209,
     0.006575245,0.007186195,0.005371763,0.008442298,0.006271124,0.005862039,
     0.006432288,0.008531922,0.00509173,0.005960855,0.006170466,0.006416958,
     0.007135552,0.005110646,0.00509482,0.005098164,0.005015763,0.005013581,
     0.005814884,0.007823047,0.005084497,0.008771659,0.005648812,0.006229047,
     0.005798043,0.005455043,0.004941184,0.004679684,0.005854149,0.004666007,
     0.005024797,0.004183571,0.00409661,0.004487365,0.006132824,0.006556603,
     0.006531454,0.004325399,0.005929578,0.004859677,0.006437941,0.00575162,
     0.004738305,0.00585218,0.005115823,0.004627347,0.005412462,0.00742105,
     0.00450652,0.009215324,0.00472419,0.003952238,0.005501632,0.006835337,
     0.007834669,0.005941542,0.006691377,0.00420686,0.004496058,0.006635315,
     0.005778583,0.005540871,0.005563281,0.003895995,0.004858976,0.005576161,
     0.006142388,0.005223347,0.004611037,0.006952596,0.00603316,0.005742443,
     0.006211091,0.005525482,0.006116691,0.006179661,0.006470684,0.005965218,
     0.004960004,0.005936283,0.005810295,0.005467885,0.006618052,0.00624625,
     0.006099476,0.00500501,0.004116203,0.007087162,0.005710654,0.005710637,
     0.006709234,0.00462323,0.006528392,0.004881539,0.005726024,0.006952548,
     0.007463617,0.006107751,0.007057952,0.006971584,0.004799018,0.006422115,
     0.004954323,0.007119167,0.004987729,0.005583736,0.005603867,0.005999543,
     0.004141409,0.00537397,0.00520205,0.00699901,0.005301268,0.005071175,
     0.005656839,0.004139473,0.005427056,0.007219258,0.004667051,0.006654583,
     0.007185988,0.005643953,0.00561229,0.005363742,0.004679279,0.005546597,
     0.004661276,0.005447579,0.006496321,0.006077638,0.006834939,0.006034954,
     0.005931051,0.006950803,0.005220886,0.008655398,0.007688797,0.0041331,
     0.004926289,0.004148264,0.008376853,0.01468172,0.02518269,0.02093575,
     0.02477073,0.02255882,0.02647794,0.03022891,0.03077587,0.02204349,
     0.02128253,0.03064783,0.03042973,0.03461224,0.02515492,0.02758285,
     0.0208361,0.02447096,0.0221088,0.02405684,0.02570222,0.02690224,
     0.02919581,0.02553453,0.01837083,0.02590616,0.03201766,0.02023862,
     0.03322563,0.01804328,0.02752728,0.02037486,0.01106651,0.02323977,
     0.01515644,0.02939652,0.0259394,0.02636382,0.02385873,0.02539172,
     0.02291843,0.02373487,0.03318781,0.02414074,0.02285389,0.0209451,
     0.02546901,0.03282884,0.02916301,0.03160805,0.02568358,0.02170033,
     0.02529368,0.02605087,0.02311683,0.031756,0.02528754,0.02359129,
     0.02687089,0.02488327,0.02007225,0.0186897,},
    w = [==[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P45pmGWfo69WepuUYqF5m2WSXp2TjJJkX5pTacJaqE5vx4SKMNFj/1R5uGyJdJB1c2hft5aXflSNcmKwi1BHnZdsfaGno3mYdMiAfVdyfHKAcXi5U3hLnmieYY1Il1M9h0haYz+seWCUiXSoeI2AgYWfUEOQpVIsx29WbK6KL22xU3g5i7h3saFGap+0U46lkE20i91Zf5BIddnFTlyMe5uLiVqFlouJVMcBIneHt0mEU91FoW9ZKXl+h1yHvoFnzyRdp296YK17c2iwnJkOzLxvVX9vX3JwgG9+UpJ6XXF2abBih2thcmG2OXq3eDRMJHyRwY5xk70QT5dqAW+AhIVuU1Vyj6d6kYuBsEKbSwSgbDGKWrRvobaFozbTmKCvcY2kkqmFi7A903HHj3HBeHCSR8+eVWUf3L+OQ9SRwYdMkqaNhHNaSUKyjughF2fBAT1nbC6Cn4qyhjeDTqO7jnou81HGWYeipJdHUEVzecd4ZEi7j59iaHCWoXK8jWGGhVxr0EWAWEU3VoZIo4ychqGCc3C9PC6kc0ZCjJvGoDKxg01elmJ8bEp0dKxYkF6dqYNjX0FcebR/oYSPz3uVlXN4d4VRonWDpk5ghY2mSJmFZXWthGf/edaPqpifdF+5aIWqV7eAJqOYdIdWdMRRrciETEuMYZl5ZohIc2KlbXx3aGeMLp+kmLx5gIp4hj1aXIafLH11ipOuczlFoIF+lEtcWjq6TMFKwHDSkGZycG91Q6Kab4Kae26Qd2xbinZebEuCOnhsYHTVlFFEZ1Rqt8RMaXFqY1PEol1QfYWof3J5of9pep+RpVGHY4p8gWOBWnhCapNXYHlIlz9Hg5SEpWd8e3SdSoBWhlBYR7eHcV97kH1yikYBR316llZtUYCZbUldYz1qULpYcXxgZTaJSn96dXx6Zoupd05Xd5lqhWdoZ6Z/P45jpX50sEZ0enWmhJWNlYVlvoBih59DfZtnXJ2IyHcqqapZh8RUR25WMmVBXH+WbmmMsk5mh2SzVmzrq6R8qoimgFvxr1T/PbK1RGOaeCKSh7gknb+O1pYp2XPur1G1eVbEjaRJbKkrxdNRoTIdu06UTHVu/KCJTUdphzmYDDySjlJzrm06s1tbbMRhYTfCbWjGjYCBnVlBmCfVXsmIsH15nW1NhaVYj8sjko1jofxWvsB3R1QnYDyLqoW+gGKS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dVeZnz2Nfmenn1+dXZ6lU4G6ZuFHa3+Cg06Lh4zEkHDLq3+pYE2du5hop3jZb3ilsWBMjb3Jhme0e52GEm4BjHp7hkZYgJx+z5SItIN6p5HMXmOMbkSolK6ImQGBNk6lqX1jW6m3aEVZqp5q7Yy6qh6imJN3tLOvdbJxkaiaUXauclK0cImUXJyVhL2efmVGXHFQd2BflZN0tIxAgEFtlUeuhdSvvH1eq29EjD17mmRmeINlYVSKhE1Rgmp9YjeweXiLUniJcTyRbX6QdXVqaXuIf3Fio2+cUYGIm710iz6VgXB7oHyMk3tSgidolmSfWYmAnEeIkV+NcZeXa5OHmpaqaJJ8cmlxbp6iTH5+doCPj1x7fAFKfGZaeY91VKKqhYKVlGWHe4yTbJ+IkV+BkIh8dJxzfJt6ZXSfcVuEgod2SXcsxINpbNihb2XDcGyedJOt0WtkdtyUdo/ZbbRGurBrm0hf83eWeZbefmxxpZVre/GSd36eKW1uWranWcdUf4I5lFGWVqKhe3BudCwBF8CpNo6ZdZjBPXZzdIirjZatsndSpn94aI+9Y650vHLegn+EaQPibSOut9J7ZoFjYldvOjlomoNmpIyPnHxgiFI/jXdrjVuRwHNnjGt9iFZQbH2ZetKRj3tpYYZhfoR3Y29OlnRyl4ZVZmDTdW2Ep3eRjoqAj2+DZGKJVJCDfkh5dl2HaW2Tgp+jVJqMRnfBVIChaJJogXZwj59lb218eHWihm+CWpdKc5R1/3tgkFGVe4NuMT6jl51XrUDSSIE+JZmqqlxCY6N5U2J2dbLiX2phXZGJaluVcoReXolCsgGNcHUnUZOvZGy0kbtzS5l9jo85l5KQQZJTYj9uUmuYgRu5jmpkgZGEn6N8nnighq98bihPcmJlosNnUZd0aoO8kW95e1Jy7Xd6g3mPn3yghG+1xzZosFOsx5FxjrFWKLJCfkOWtlL/qXWOZLFxiaawYqhlOn9WrlmsYlQxuSBzsntxhZOQZoHKVq+rm3BYjKNbY2qwebWlsB9qoJByn31neVjvbyxgfnxfhohDd06fRIB9U4bUm2yRmHe6w7BLEm9igKKoq9d7bGWIc31qlXWSbY+om5AzbGiGfECM1yunUbY+Obcnj/+Oo0x3eB1tekx6i0uOqGGyianKfHxhcn2CWEpSmlGzhl9UW41xzK6QcIl4qpK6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Z4ZgrHxgflCvfIh8li52k25Ji7eJfJOGR4+pf59+bFywY9NhiqDAg79zsK6KNZuQaY7ARsZNXV+MeIVufXR3g3A3y9ebwI9OWYdsoUuOcK1ueiXXgCNlip9wiYeNaMl+qZ2Seoomonl2/5qYkoF0w5uhoI+sgG2Q0I6OYKKFo3CMVGCIWZ2VkYpfupmFqVicsLuPnLFoaI2fjYhNUkhznVJjpGZ7cE6PqYp8haaqaWxYbmN0Po5aPSaCioivYlVt2oZ4bZi7pz2jZrZ1YK9npDJIpZqTZLJnln2Ndak+rJVzXZSQrIzArAFNdJZqcIBuMGOgr5pHbn+8fLtwVsqEi7WJ3EvDWpDEU0BMxkyNWa6nS7uR0I1Pg2hNRqKbtIt3mnKZmb9gt6yaWoOoQc1aUH1PZL2yvmnZp9VzjWN2i6W01o6Dc0tAo/9X3FaMqEVGmljNl0Cwo3cMdNlLZGFZbk2APJAwXwfHsJchtGq9rm2i8s2PkvV2rjT10cPTV8h+gde+Mr53eX6FZOPhhdCtb4x1CKdWnYuI0JGxVqFxZnBc1kNdx5uHErrHPZmcc+NNX8xqaHBTT55SZHmax5uoqqyIaFIRF4psdnumUU9aZlKAilSAYbGljXKFVspNPkqftWbIkKGCa6xu1ZeXQ+q1Vn9oN4+NepGJdFh23YxhkadicZ2TP2BmR4yJi42AoXKkZFVym36ebHKohWCkd1kie2ckhFOMVZl4c5lrqXZO/2peanGIdHSFmX9yn2+MmsVza3ZrroDGiEVBvVQuYb1+iYhTlm6XU2Brd0RwODmrarZxgFd1eqKWebmei5GAgTqGiHavf1xeemWGgoKQc3ZYgIDOjpBNAau0l7x4Z1xcO7BrZ5WaS5WXfkyCeIOhsFu8Vad5aWhURZekpJxsfaeWbWhhiI2EmYKfkmNnUW9uyI9BkbJwZWh7OJiSr2oBr4oNljpTeXmSapqHic++fKWNe/OJX292l51ClmjHc5qVqG12iIt2pYtevIR6bF6wd2p9i4lae2dieXKHBSamhpBdX8dgW3V5i71tqll+f3CDkcWFjHyafrmVc72VfZGnmYJxX3CZe1QWoVmFd3KHPanIX69XlLiQXu6hkZx8unglMG8OkUBkllmSe4O0I5ykjqxYmYHuoa+7OhVtMnDDfpBwiedITFy+Q3KrZ5FZ71lCmmLBfGx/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iV2ki2J/so+nZ5ZhgHF0jXmIfIKxg3VwYsWFeJmFtmiDkit2U15ufZ1cr3Wgk45yTXphh1kqUKZ4WTrCo4S2kOVZWXx4SY+IbrVppkR/jS6qS+O0c18vNoiMY3nCZJONcaB0vKaJdmKJIP9xGFW5PYd/PmxiRn1QZHVHdYdqgHeCgtJEw19kX3Jnq8COuD1HzHV6oV9HT4q7jD6quUhvhqlri4Zxkny9ZKVyTl6CVjooTGwqbXF+Z24sXD6JeEWPh3FlOHjUXoeCl3aVgJJ1hWFGtX2HuYSkhmFXllRzoqicpWhlRreJm4iVcaFpfXF6nJd9Tm54iGCEY11sYXxkbYC4mv+yf2argHRsfpt7d1NJSatOf0mCW5VJtJpeqpqIO5aZNHCzpLdNP56I1mVoXzN2WI5wCIA6tmdAfXJQyZxXv51vM2GaoaRGihegZpBhhoxs/3p8TXlOeRlrRooq4EOackvTu2iBcV8ObDCWVkd8hnKpZGCHWox9YEGVOXRvUYJAjIlMcBibSlGTeZJA2Zn8OmXVwoxjZTp+kS5kZ15AT2CQfI2viWmV6YlS3YuMZJA1SSw8P8ZDUn62mKJBuLHOHo2/wITHzLmuJM85NWVIjKSIs090t3SjTWS3atFqSn2IfbBSFHxtsFdlQ1KEW5OAYs9vdnDMclz4/HhTn4D5KLl1hDGbr1gB05Vwkq5sbXBJNXqHJKZTfm+ve296b69yT1Fpb3tahlrAV1ODkIRgaccBSIV2hoCCK35CNFuzRnA5W6q/VIx9aDSyoM4yTVdWKld3bw1kgYqSWZ+VSoSKXqeRaGxelnlxKZ+rjYltPDZbgKljkoVpjqJll0h1iHFipnJCk3WihFF8WMGIt1R0eIZ7MpVPWoONhpO4OCNWloFh/2yuPZJnoW5mbj2eh0Z1UkagLqQzTMiShLNudw+VkJ6pkHB+iJvVqm2BcUxwbmyokFNNdFljbJc1frXDj7pPhGJHU4GtcW6VX26lWJeKZnBsRUKWbKRoMERzGZSeSjbNT5OtYleDiHScb1iyhRiLzI+WLGqwY4Wa0E2SaHKuZ6xXU8yNV1+pdY1ZiDuYcsA0v2jXU9+Qu1qK07h0XDNVnGWBq8dZhb6vn02biK6Gdjg0Y2+5tYt4ilHAWrRynHlseoCf/2Nxmt9htl1ipVAlX0dBaaHFO75zslWFXnDGy3OMWV2+SuC/mZWdgbg3hKd9nHOMUTqV3NqnoJ6co4Wcrp99dRUBZsWntKSwZqyQhnVbT45XzFBrvX+in16P07pqwaV2nUipZjO0jnBsknl3hZaohHDKr4RWbmiQjnZ/YKmsgWQ5XXeTSIGpcm/CbY2kSopjZ1VIxC5XEGhnT4ifQl1faVmzm16JYWnXeoCOmo2Ej6Yos2twW39sfn20nnSsmrI7b25ePaV/gMNads3GkT51sY6PmD+BvOFCu2yjb21dpY6HlW7NcYSr+0t8m2h3f7VxbFlrTI69RZRUAZWkiIBQomNWga6Sb5RbYT1yc3teR3WJL013VkaLm4JAgneDxliXtLCugHW8wEiY53BZnm+SzCm8uJ3SWp84mEONuqqeXJvZcGRawZpbJcp7yIu632TFIK5PZsqcbGGvRorQgdA6S6d5fpVtLk1Fdv6uU9VMsox5Um1nnOCbN0s8woNtXZRTaYc/XJUBTVg5H6WTiq2T95CAnItr4VDPaH1kmm1UkXOJQoeHSa9Wnjf5b425jqykyJa/exge1ImmznlPv6O3TD93ZUo5fKHZgMOrbJKAp/qLzHUhazGdulqnzK5Jgp4/nrxjdmGVn5MendNobnLJ4xd2vmWM/45WtE/GpoeUuVpvM1V6pYSzr5Zlm+OzoHakZpBcsn2XWHK8QHL1oXtjVl2dr1xDT0a3vZB/MuNQdIJHeUJrz1AtVqmrhCO1P3C4lnWVvoCnm+SHqmurMHlaaYqalByPZUsf0Yujnoril5Siw2SsY4e2qRBrsDFDRf8VdIyJOHKitpI8eYqUeHBNEGZ4TGFDWGa/iDqEq2COj1tYYReESkV0soB1t3AblZSIueLUhzGMrTZh1mmSrZxYnGX20b7lC61UgqGCob51bZ6CFcRQaXqfjV+jlZSCjlaaqcRxjZlimYWDmIeHsaOjb8W9grVoV3nYP8KkeVBjqalHqJSSXsFHcqgBiXqMqIulFFOAzm57iIx6k4ZeuJNOYnqqf8dxcGSmpj1lpmx2WHKZ5rpQdmi4hZCpmHGeQNGMnJmvm5YtsVqJx46jSa2CXpEuZF53qWI/rESnfIa3sV5PbHSEaZ2Mh2VZQJyIiH5ug3KiVW+kTqKuj2qGkmR3n4F6tLLEVlp4eJ2LZ36Wp5lvaa9GkIZThlJQXnxqrW5/sZ//b46pkk11iHd+Uz5ntIqAXK+NfoCQooSDo2NuU5GgRYWIfpebr6idb2fPemyGMmO5cHjAh5I2j4jJf3hSnqnFh3N1ME99d5i5ipu7go7NgX5chlWZj0RgK1piY6lzrt1lRP/DjoCleoutrGh1nRd1rbAtfFWfe23HmytEbj9ed4lQdT53yIw5KXUtiVVOwoGcWluCqTS4u4CTi0+oknOnZa+piwFomHB6dJ13kZ9zXXqIqoqBY5SEmKeRcYxmqMluh355dnbOpa9jLYGuk7CWcnldgnSocIagepNMm1iObmZ5qp6QbmVUb2Koj4FKY2WWd4dnZ2hla46KboqbWYNfPp5hfojAYnRssliXamuPSHhUbKyqg22Nr26ka3l9cpGyeIp6XHqFhm1QjXl/qG1Np1hdgoNxeXuRgmNwn465hpMunWXKhr5/rZZZkFNkooLAj4BlrYZZkIC2Z2Wxe1aKYm16prFNaE2iX4R2ZG5degGOx258QGl3e6SOf46Lh59piXlyo7t4eG6mpHuJfbWYvXFawIETonx+Y3c3bXRs2Ix6jGpqjON9wKmMWm19f55qSlWSbGyTkEZ3LWvVg52OkTesb65uS53EoZNbi3eIxYmGaYyif11yiWuwtX6Eb4uQmaFveZ2/fpidgp2KlZdUq6ROXU6cuYB5YKmLo5R7h0mki45icHyDbFKAg5GDTFmtr5zGaei0kWxMMH0Sg4h7arb/tbo/Z6KBslOIc6iJlnqGXpORr5RbU6ZUnIJ32i/cuinagpabhSuHwUhem1nDxDnT/2BqsHz0ZbVJeJiOW7udjQ09i5pVP2BVqpNpulRcjW1qb31mdHCCOnOcw41/RLChw2NbR4B8mXmoVHElfYeqmlBrBZl8b70Xn2t8OnieZ8d/pY7BQW16oWtjnDNndHlVr496bnmwmliafLJ0iGRzY6GHkHqS/6qEjZCXiYRHkWp1rZ9rapVpd360i3qYamSXo51nSXCQi69kdm1moGidfIFsfGaBm4edlFy1o1icd2CKXJKQUa+YnJJ0UJtxl4ptYqpJfr+NkrKOa6mvlXyAs0J3ZH6OyGekLFB0l1uuOpWVm8Jiy5SxdjQ/9Zt+zXa6VZ15m0v/W3ncTTxyx6OjkSuitWm7bIg8mMxPaJLXcqu1QV60O5yUhXldmShIRON6qWF3gsHi1U5jfHk6g3F7ZVl6qYZ0cIB5qyi7tZR9STo3m2ecgb1XbUWze5SJm3fMQnSwelpVT7aGqKg8e2+Ecob0lnycp7uwmGdPgLDCbG2fdrmad5PMgniOaZaJWnxoSVSTSZuAk1Bwn3F1j4x+YNNzgphhdsV7TlNRk39OgnlUveh0w5ZHYl6Dgo6kit0iP2xtg35ubomVl1Z/uFOCAWh6x4CxbkaDcpfXkKzUhIVo/5x/GFdl3baIjFiYwEIyhWaOUqmsQH20XOq9mcmhqoWdgupdrk2Gcy4k5Zks5Y1OmWqCfGV3fpK6X3lqo4CFgCK3jHmSk41kNEFbUmjBd0aFloZT41lUXFc7e7Bbl0mulEnGVmCGm9BWo4ZsYVBdIndqS8VRgPc9np7H2WltmQ2CepKdvY6XYqiffZVpdZ3ESpCwj4Z9T6O6tTv3emO3j1q1lXLtZIZ+rJ9qimyHilWwc2NllFYswpp1iHhmjknMUrV5nZ+5m1KUgIa7Za2Ib0Ohn5WYiVBuRlYBgLCQYGamaFRQtoWan4yWt41QklV5rFFopIBRnXtPXp26i3NwMFyoY7saWKx2p3u1gUB2sJGeaiJGEXY9ctlYo3GTd4J1cVNzi8mnArXsfVFfmoFYzHeAZ10+jAGXnZqwt+V2q2xDgXeWo7ESq6Nsq1JIj5FZPWRkk6WheJF3a7XXYJN7YFpnenaJddG8um+9YFhaXHt4YXRoa2i7d2kbL3FYYY6HjLOzTqeQwq96giFtpYVpmMKahmXm0FanemmSpqVxWXusim2U2IGWesaHlJ6TcXGL/7qJfLKqKEuTgUm8gIRno4NdZx2hRGLmbjxLoU2BVIKShFu3uT+iPWlVImN1r1zJdGCdaWe7wpB6cYPZo1SIrkZmasNtUqw1k3+It4Km9WWBkPSQi3L/gHWRewtPiK9ntIONZIxdjWde6CvvglzWuoNAz2HYNqu3dnO4n3+nXmB4i4tHoj1tjNtNhKeffpbbZYeYBaOAgCOzWERoTqcmrzrqecKYaKAaeOFbnKeXeGFye2B9q13Pg4ubyeuTXLUrcFU1g5Y+nlx22mDaW0+GN8Rnd6U/N+1Tl19KMJ5aRHC82E+ZqGxYm5GdnnudMdyGiEl+M+eHkLBTqFqvcLibOIVPmOPpf6AIcbGCkkyBu5WWL4sXtn6WfqBPKIdme7Jcb4NAl1KjR4qIoGFmt66BfMyBUC+5cbeQkGWNvHg3CLrQbG//TIZyOnrpepKpdDNOQYt7LoeObDiVbKepeUl7hHJ4gTJDlIx0cnLBio9QeEhBvIaFfHBubpN7Z6YwJHONlbSOGGOmlGRaVnC1ijXBnpFdMLxzoalXfa+BoVtSlT2gab0BrIiok2Nwwp1fSKh9o4ORnq+szUeclaqnYZkSeoJsokZqapqToctzeIiMbV6ZrOEGX6WIi4R9uoU1W46nS7x1Sc2WYOiKgoB/n58BZJVzpGaOPMaCbUxCWkyRd7h7iLxBmUxQ24q3lXVumqKQRmm9d7VtS8B7c45PrZF0Q2ena5uVkmFmjmSAhVdamYVvdVeLWqK5bmmpdFnIkXZYnGPJnaNCTp19RolufYR3rHluVX9miroH0XRaMn5Ui19mlG+NnfVkaHCQTMahp4Oag3KwM7uKjYKbQZyVWm2UIrxjRWaNTZB7umxW/8NfibaNeslxmoFwioIMkGqPklxycWtLVZVhPm6NioJFuJWfh2q8PXVnmaSVWzyLd5Gge5hrnj14kUiUIYJ5Potil0lcRbLJPDdt6r56nVE+bU+gm6HHS2a9njHihpKCj3BuZWbUR49s08gv2G9DkrFCm1Qnbc4BoomOhX+llG12uyGIhjgzajiTt76fUmpLf4BHd3Wrj25wu6OrhWijVSCbwGKzn1p1aT1+sqJpE5iRjH0lUG59q4a3p5c3sqxx1oypoWY3wnY0fn18Pa+FUQE7W2mzzYCwhXfXbpdQYsR/p3mInXRlWIKRf47Ivlx8aaeDOsy0Sla8lFBYTd9LdqpfurGDr79IbGxzw2p6I4y2aIQ6tIpDDFnHzi48bVmDdEFwwzSF/nRDZZuTjktQfbgjQVNignl5STClqWahtDjvhFumNH6Plk2SS6x5iWB8X31dc5XTnVy+s3legnNgx4uKo4N9jUeXsO+XoJV8YneEe4JtVpJ/QZqfg45i5Jpej04/lqymMJqUbbW5QIKClYiTjYFrhNSZlkt3jMWJRbJfOKJCg5nDwDiNmYeykIevwp5QYIdnzH/YkCD/WumEO9e4qUeGW4+NYmKIZGhdNqV7nG1phDCGmXpYVqR/crN8MZGmcUEpSmr3Ylpfj6uKLEtHW4VSSHeUWoNfQ44CZpB+t4ulS1qfquqcZmLCpYqjUJpblHSYe8hhX3uEZYdPhbCVla5dtjp5xnpb/2aPkEp5UmyApp1xcaeBnGKVW36dNrVtSY5vbaNZlIOrTX59SEqIFFE9PYUPlaCrv3/GRZHZbI5uK/q3msDfSbbKvIqSV8msDixsoYDPlVZjbJI8UWE9U4O/u5otZIds7chzvjhlF3tbo4hifoHwpKd5eF7JbGyXcdjC/7FdZ7Zdm6RNv6Cnfax9iX53p09sgzVRpJjJtNG5XoWcqXc8WKU8tlVkj1xbx89+mldZfLBbfoF7hYSajWJvaphsWadukJKEdI+3R52WbXHHX51winhhrlKalJ1piMtZeapMj0OBrj4+OV1ViK9kd43NrYBwjoVvjDpvT3tltU90SkpPv3DRlISJgKhii2xxAah3kl+bOZg0XH+9coZCm61wanEToHaRSW5ETGKqhZiws6snOGRcApBNvZ3AgZjAe8SEl5MD34hfmU6LnF2qX5ChoGhAM6+6NZhm8S+psVuVllOxl0lde5AsLYy2VWajloCDmcaSLyP/cGQ/nJqRr3SlbquizF5af3hFtpfAcpJTrlyNiiuMjV9SmIGEgKFIroKOknGSaJadoXqOVVyVVYhjl7qTnYZoXG3WkluycomHfIeMf2qWhH6LfZmFmVVzWmeXcEl5ZaOCcYtEkVakbVd0Y5CHlG+fUV16TIOihoiMcq5xem+TaX9pcIKvZmGOjn9UYpGWg3qJeoZ2eFpDgoh9iGt0/3KHs5R7XaeegZh9gryXg6lPYVFuaa62eax/bo+KdU5MuUPOn7o5jNRErk5z081lTGyzR2xOBvZafpeeTxqYYqX/xXtNwpNlbcqviKtMmX+HSD7EeoSgdnSYh5W4j8icdGuDeFVljc5Qp52dak5xdOWgKX6bc6J2otNakHCOkkWBWDaiXa2ut9Is5XqCwqR67ae0b4pUcmjEdGOWiFpRpm/CUo6DnJSQ9n2Of8ZVsWjOZafDW3KDZcJBUgwBPqg3iarJYT+o2o6BhIOt3kmHvJKNSGVAXrWrN0uXtD+q+7FBaS+iRpBrWFqSZYA7iIBBr5gnhVCSMrOJXZd+L3NUtSiJNlRN6cuidVlooYBPUZKW5WWNOlZTlpGlRsN5YZiqV1V21I7odXKjB71ihWLMFh9zZHtmpX9RKFnr3F6+hXKEZM1cdPbdYNqZvku6Ba/gcnyVp4tsSHdkUiCSzZWGTraYm1mJdYbRzEe1/cEutStus7Ka1+NjQFdzhTx9/49Gp2NFoVjWn1CEDHOMZZWJTOBev40sbXaGn59xnWap1ZNej1untcahTqp9qUejxMemirZ/ccKHNn9zUrF3eZZtcXh+6mVxeX6Uh++Ee3BYpbOAYmVcg3Jes4dTgU86iH2QIYhSgVNgfnxKiHJ0QFRxg2iQqYyOjF2aSgGVnWzAd6y6fkmves9IfHKVJTyYWolpdFBZV4Gyi2ddkYOFzXh0hKp3XJJXSWlXVLxdlU+XcUKDdIWcgVGgeZNsgpWOX5fHWYABjHtgksYtPJJyn8ucXUCd7JV8V7V3tWqdg6o7Z5KcfrqIn4TSb7aXMISCv6eSlmiDrk1znaupuYCai3iDjWSJWUfCF01tRpvaropvcGavE4jAOLFxhLVhsXFgfW6hRYuIiIuXmH+WaH+ftx6Wj02VOWq7nHyce7t3fFCecGZpMbl3cmy5XRiqPWaPSJ+SqUg0gFhTeHZcdoSbWlq+dFFqa3JienJ3WZV+qjkie9qunFNwrZORdHiPrHNnosRBlGSEvHf/lVqNUFHToVadca+PrZwtcMI8by2B2yJwgqZ6e5ezg4teaP9xjZavlON9vaegZr/Jl5CBuLOkObyahXdz1lqVvnxpoN6Yfphfqo6xcpWzZFMzjUh1hrFTT8CAWt1dhiyQgZ96hmXISkVxsmFzd4p6ws4pV1uUZLSskqjXdyZqnmiByI5yhmapdrKpdsmqQraZcKNqWTZRLE2GH2paWLZUbLzGw26qtXFQo0rHRlKNXxu7UITpeG51V5F1cUtfcsh6YHHNZmqlepeBcL46wD6vdMxcfI6/6OZmuV6Zb3I/z3pkunxFh4YvcICHav81z5J4hXFLndBU7DmAnVFcWkyYwZPKk21qwY92ZEG9R295fx2HfTeFx3xMh5WAd2Zsf2B2rZ5aYnV6p4LYg6LBeIaQiGG+hprApj6hkzZtY/91Sq6FgFy1XTSXfrqmx3Q5bj8/ZKoslVx8S1iilVyKo4eDb2mub4W1SLxivKaNxIBYg41jPZedsm6m13xy0DRjjiKYkJFZcJeaa2yMfpqTcWReb6SAV2Kqu3Gau2xHf4+Sc6mGTouqh3RlkZRnbmmNfcVqpLV0gbA2S710dwF0lm10hHVqTbWri3eVlJhje0txQWNglKBneYF0XlmadHePfk55YHhrq4dcf419eFducYWppLtIk7BihHqQcXdXZoDEZLSmhWeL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X3sNhozXTalTPGtUi6NsjGmee5NuYryXUqK0WpOfYXqTOZ+YMqKHfEJlkYl4qpiCisBkl22cV5ZcYS16dj93V32dfY6dcWs7bhlSfLObiF47VWR/p6a8dYh7b3uCpF56kZCLlgFZqoSMenbDhzqcXXJseis1P8h0qrVypnBGRGhbg2e0l3/MVHwxhjHvoL2Tg1CqcXSJugpimXxhiqpdqs7LlVuhL4z0ZQG4no6IqCahgy56X0h4fFymjqZqSI5IhHxVNnzHLD57Z1cVW7ict7VQeWmOqWuQdni7lqRbkG1Dp3mppY5oNZJJiKKLSbhtyK6LAXFud2d/sYyXqoWKXXV6VMZieqWZaaLMfX9+da+iaJNmV6xvJ5CcWYOCQV+Vu6J9eZ6xgMaYempMd3C7a2JfOXBdv5FjkmhogIGIc4hbTHZUlqZif3BvQDl9fW1+n6eksXVWVmDNhJmszEU4VY+wdnRxxbpKgYCeTqtCqVq3hntbk8eoyJZfspFS72mHcX+T4a9EZ2aJ2XlXtg5jjLaJk3hxdUl+krR3oE5XcUChEpyMWmpfpWFzbVCWhct9T2WffRh3AVySbjBMscJei39lcKFpMyx8E32NS7SnzLapVZ6diaZgTppxfo+kT1KFcnAs5bcgZHW1go2Ij6G5ZH1pR4a7fnhVloJNvWJ0oZZ7dZvJeZM9maF0rbrCVKnFjUW5qIWHXia4bk6Iq5BFkHtue8BSYJDDYUlrcJF4SmivbEQub6CXdZCXaplcg0BflY19Qll0xKGtjrV1d2VkmYVApH9BfoQBhlxw0JaYwWbXmUbHlnGNY3Nv4n7dV6vE/25iYW6ltMOeRl5LU7ptToLCJ6c1gaiwo4WvS+Nh77iKfbHAcNGFoZBubZ9lPnloyHlDkcVte5S0oToNza63XZW0l1StnrpXDc9GjMUlen9XiDhYbLlMpHZibUpogGbWUJibhY1yZGWYfH3flEtmJ4Z1tLJPV7xizUeSWst7iFZvUJJvzaxKblRfdmJsc0yOgV2KpL5m1LpjlXzXcVy8UXVSn3+WeIRke1lshpOO5HGdd42LVryqjrxIfmRvaaQudXRHzDRKgla5mpugd2WFhDlanIG0cp+HwGdzY4eBtKg3eZWTmJ6Odsz/cIKdt96HaqyXZojJjIxKf3c3mTuiXpVyfE6Ae1NLja9QuE3AapexkIP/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4rZbladoZaOTalh4hZ4/v2JmrWrQS257ZmJm0CWKiFxaf5BDnmlfVF2OZDW4uVlfmYuEkW5MdnBge2R3ccJye6bPooNvY6iSbGyXXH2MWbCJOlhycl17yoWYk4KZWJ+OuICVeH5pg1FwaXt+nW6CeWizUmV+hq6jf1bzip+NrHioqp1tboOJp/9jZJxshBzJTriwfJqGN2a/W3uygXhFRci8n4s/ZjltOWWuko5WM7CGpXF/XZpbc4KmNG6AtmeNbMReeyuGhaqceY2RkoOBmJRlh5GJa5ipg2WLcaSicJWnm8J4iZGBRpGIgMZNvHlnn6xaeouiqVpsWsBvnYSFhcmWk6S2OZSMpmNhTo5RU0uIc6OAvK9Lp6JoeOmBgGFNb4KgqXOadXN5oaN9h6hvov9mcnNDiVtSiqxvk32moEpqsYGIWHVUdrWtg3Onj3K+mm7geFJukJOEkYVb43RchWYYqHZzX3ExR0CBZZVsTpBle5N4FbF400kyikaMnKqfeY2Gu6M2d49pPgEpulxeU5djXlHFRqyPqkDAtqCcoVees9g4HJZVKX/NA4Q/l1JhkrGY7X2NcFM4vp1XXTxjW4umhZ5wW4WcenCHiNigq5yeWWRKlZGi/61teHdsiKmPg5aEM46fhDDFbmeF0/+Il+WMe15sk9p2zXGVXoe0r7PXlUqQn3PoV052VVCOdFima0tikclXdLarRsKShlNaQHqevIk/UGSlx7Z4l17vZXObcnl3hVtcq4h5acaga6xJudFMx1drtrLTXVWTZWBtv5eJakPJl4W6gY55V1hwU3n/KOGAm41xM5Fono927oyBr3dxNbWHl8helnTGmoqdiuhniFKGZseHqMVlmHpocntcfGBXs4uAm2R/aa2VsJGUh75xfGeDS3NTiFZis7qBtKl0m451l4VFn4ZUVqNoaEOKnpzQnZ2fg3tGf4K9WoiBr0nFToq4a8eGaqApY6epb6dTf1F+IVE4hCQQpLqGdImNgYLUboqmr49cs2tLiz2RnmWsjnBixnMTj4IjmQhnzr6iQn+NZsSvpHKBuLaleHJ3pTdXAVI9UUyHlJlTzoVudpNUPn6LVxN0pEhbkJ9reaaAzLhkKHGcmVZip5aJaq2bZ9BihZwew6ii0UWJhoQ4kGiNb8aJc1hkZ6VRcaividjUjIpJqf9SvX9cNMGKkVK9VrWKmn6ULXaAlKx0cY2pTXYYqIgIy36BHW2gg3mAi8tVYVWfS1tqhnxeKmJjc1zcvXEcnYylX1BQ8IGinVpQiojBj8FuzoPRfEITZmHGZV+IZEiejinVg56EX2BqTZmpPG7qpv9ncXyKe6FeV3ykvS1OjFpwCIVwf41qgXqshquZS1ZRg86DZ3GkWHu6edZff01JiX59n9B4Sa+tSpw7am6ZZIVtcKaQaKI0k3g3W36Bn5l6WGebmX51lVZum3eSi0qDWF+1hkVyZkepeylvqmc0ZJ2IgYGAr1qbl2Jlga573KmpaZJAaV12x5mgjpVwQ6Blb2l3i5iItlOPkpVd2JUqf5xCZYhvhoEBjpV2lkydgIuua0+wfmJon2tiXrGTmJiMZE1SbJm5nqOJnougbYRnenVqJjqZwH5hgG1wOXtvZdB6ioWxkXeRcX1zerJ4l6xCf2eTzYJedWt0a4BSXW9jrXZriqWBnpuHSon+c1YVnGekeUpfVHsqXk1NWZAto3SMlHpWZkuRtYVmS6M2aJ+Dlw6brlh0kmJgn4BU/591QYOx5lOKZk2NbG15ejQfY3a1mXisnHFnflKmjYmRrWWcWXuLZSNUoGxTjW2QSjZcM6YOfYlpV2SLoZiFdlpNSrSddIhNiJxqqZe2f4BpdnxWlmCqb+OPkY3CZ4p1ctlatqFOjpCRqWSDLIiWhH2afY5YtouPc36bnMWMWL1vp+KrYqk6RZOBWLFYhJlhhFx1RVdPZ2eJg2NPcoF6lHTJop5iWZVZcV9WgGmGc2KrpIC+U3eTaXqQaJwB0X+Ppa1OvU9TkZQzkHFssXZhbGCfnmh1p5uS7l5AzkR3X4Yv/32KbWFhgDo/wL1ndGhxmK2YnzmyVS/YYEVstqCAWkCmVWlkXyA2P0KGWbUxl2XBRL9ZiTs5o3+8cHeBiZxRanahV2Vadaa5kjF+gZl8tsGGl+xCmomXzUBuqZdbcIKWPKFmn5JGgLS1i3yeXGuXZnFPcV6tj2x+uaFyr19OWp+utXOXm4Fc1J92bE5kXn9SgKeLhwF4uTi3qHgpVolxmmOMWojLcYmMcFN+fnx+rYpVaKuco393hX68e4aCZjCvf2mzW2SFYXRRnH5orYxvnnJ3PYNdadhGTjmLxMIybZpKrm6Hbr+O+nCMR9agnJGSXz9RdJuselF7bZSBcopOpG+lkXxZp1qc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jnyXQWOoX7eEm4aigJlycpiBkC6KkneXNIB+dqmjyItVeWGPfU6Fj3KBnGd1hJF0doKYnXh7m1JgZFVcloFKhn9hjYttioybu1+EYaxWruO1OjeksKa0cmmrz0aFVaqfbmxTZ6aLnp18XKqPRxHRR6aYnJmQgakflLd+joScTXCaZwGqnXJdfIUpqr19ip+ot6+pXLshdl9qb3u6r1h461+UilKHpCJ4OoeIVGNvlFt70qyML23HmbpWjmK3lHOEZIDAL7ODTYWOX14vu3rHaod7d5G6sX5fiZVjf5J0W7VdpMJbPta3cWC4xHJTY3WIaJeWh2l8uUHT71zBYXdokKqMkmaQblx404lFhqzIKG+naJDgSqtxVDdtykuPsYZPlBSWsYixX40ds5CbnLegi72IT8aBkpJMejSeyHy0emGQgERvT35smGuQ/4oakX9RfmHGaLGzVm22ZoyIjqFIgIulZ6KvXqxqtV5MfIkBfHyDqqu7wpOEuHtQUoxxoFulgFpKucGWgX6aaUOpgputjEJld6WnbZeQe5s9doiEfI+Npm9rz1d3mmihlnDCjYhWlqBpm6GhZJWtXsRwk3CKSYHFlnyw1mGnnWF6Jn9iZF1CdbhhmIuhjZaneoKQgchjqV2VYtK2ZUxplbazf6triziadkFNtJtwoYGcm3tkp4uisGCDh39wfGZ2SzivhjdarXcoaIFSe4YBIWzCXXJ/YpRKfmO7tJNmjTR6l0qEWIufqWtpsIRnS4CjX2l/SXKmeVg8h6bXjGiPpaRwjH6AsX6Am354jmNQQ1ShbWp9fl5ulz55kWA9gdahh5R1bcZhX8WVi5pqdolqeW98lqpwVGZ4biCeh6WwR4OZfHKidVhvPF5zPJaLYGOXo/+FWYpWS2RilKlmYcCRYmGDlM5qP2V1bUdpPF3FZnR9Q0dli1xsbGU2ba1XdUOIk2ZXpHdmZomaeFkBY1legF2ge663dq6AaZmoqzmqq2aCQWRlaECVkWOinYqJ0KODcoyPYJqUp29NH6KHgXCWZWN+mFfNzOe3mYiBwGFlG4htaZyPf2qHlFh5sbKaajWRtIyHwG2Mh5qKRVGAiL2htCF5kmGJkYaPeWiCoHJwg1NgfWw6fZROpHqLfZyZdYNseIpXqYehqH2FrEO3UZJdwysmf26inq9DipWmmG4dI7iLglhudHDrX293jjpwu3Zy2IdwTUpxYIiddHl1VWp9rmGZjRqk/42UqDB+J6NpfHaZQoCsjpGwr2WCmKmciZY6TlN3dbKVZIqHl5CeSZHHk0t1WF1uTXJl6oeBX6SyepdjmIxbpW12j6WfzlhfZ5R/pSigr4ijgY5UexiaebjApHmro3JYVW/IwLuCAUZzuRJhmeMpvzzilFCam9BrhX/OzCFBX0vegl6oZAxYf6M8hYSpTliYRZ5SZK5qfkqVhm1FZWXuT1qb2MJHuaytccXKh5EyaWWmXUyJrbNmnrx2WHdSiWx9O0dZjKBv1a5nceqWOVozqqRzCG+vyKeUJL+nidKetmyf46ClLVTHqoKmtW8805lRaIDbgAp3l2FkfphvUkaZG3XGcMmff9Z5wmZ9/3SoiXvGaprCRVm1aWevnWBmXc2CdFNxY5VMY3VaUaiNxqu9X3uORUR4W2yuf5SdX36yhMtxSK1YbaVcYUVis3pve3FcTlh77XWzg4cvcLeNkkBCg1anXqcBnsF4Ym2fl/GjjK5bjJRhrj5pjGGDd4iHkZLAcVt2hkLmh3tVTFiGkGBwZ3jjfoWsdGlcYZGagI54aVZsby6PbXhgZDCegn5kgIJomMySvu9oiVSJVlRbp7Jus6HTPzVs0oA+wLpgZFfSuW/VJo4XlStYnHqhyV9dt5B6ezfP94tgmHXB43t1jLYncHvFPYh7vOqkifWQjMJSTJiE0cyOjYLhaGJ7kEWcP+HLo5iaPZpT1kXfrUl1/9SBkoF2VydIomOOiVe9X6x6f7mTj75biZmBYHJ4snZXXazJu5aGrXKjcGylFXekhqJldD2QS4qm/3+dvHmYmmp+h3JAllx1oWFxkpGpf069xvTAqo+aimZdj4iTxn+AW5TilHaFOXUlPdRShZV6SOqlREOUTYlQilxtZ4drkLoGLZvp2Te6a7t7SC1swT10mmWaPr9jamxUVYODnMlrYkpTXk6esppjnFGUdFBunoRyVbFYleWZgLTTuWlfR4s7hItNTbt3ppixt2qZnp5REJpsd8GDhYSyllp4llSeejpVujo/aYmoi8aaWq9clGqFYXCzRXiqg4BbdFRUbXX/ioiHcKphl3UjjZ5oS32GVYS5g451ZLypZ5SspWWNaql9vnaocW9kdZOHqGm/j6FznHleeXyhXIFpp4Z2hXd9jJuoioexbWqbZHKORoVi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eoObr4d0P2SgyXZ7YaeApsh3hlBSpWFlddFtdYxGbLFscGCIiQGHlUtre58vaV4fc3SXPJYnlWmDX5Kog4FkhIGAkrBoopBvSVewUXOBjo2UX2+IvF3ZlECvvV9doJRIZDthy4Mrx3BVzz16oKIMryqXX0Fsb5/CoJBal3BOcaaZjJZsb44+couocM0Qg3eBekGLaH5BxaRqylyHeHKorWCKhn2MgnauhgGCWGvTmUSfnLqAuqaqhJRoToJEc3a8u1ZnmorBpILEmW2poJdTfI3TpW5gc48cWh4ZMY9kkVRmamRapZKxSFNcgGtgXTB1Na9PkY6ZVlWzQzyne1aXhzh2lYRwjq2dUWBrQnKkgo2WdJq9wbGlZDkvmKR7/6Ookm5jt353eJp25eazc2iZYXxyYaKFi3NDsSisp6OAm7OiZbGejZt8k3ryiWtHpXijWm6JbFOajLl5XMN2n4eLdYt6qZqOBZ+LqKxieGF0P15tNEfBmLc1tmGaLpZXiJWIim1qAV9aXCdjXK2pf4lu2JeMS4JfolWmir2LjbGLd1xsZH+6opKapV6bZIBjN3y8vGFTbKeXep52PaN8gaV+kAFMd0x0hsNggDltkGR1usJPhG2icno5XKmVaUh/TnTEsHtlUNaqgIKfV4GndW1/b45X+qlsbHqIbVJtmnKRqRuvpH2pLZF+laSTm2p/oYd0U3uhgpK+wXCbV4to9FJde2yiaIxJqbSclcJsvmR3qWNwyCFukndQkJqdg61wR33EsptOhitZr512tDqflLTIg6lRUltthak0eLFXfHZiYZZ5KIAgjYqCljM7orRfZueWQH9Pt16LSF2AO296m5Nmj6BCpqJm0JxKu3mLeqV+Vp9glY0k4Z+ayo+alX6LZ5agAYosWMBIZ7aPsneTOiZ/R4PBnq7gWWZvvnyTp5WfimBtgm9XlaVHdmpefmeaa2Z9jmtnl3KATnmQiWlberzBi3BQ/3GHlpl50H+BdmR8ZUB6QWVPdNFuYJZ8e85waVWteZCfjl12nLt8dz2Qo2KKPVp7UYuYaF9tcXGpg4ySiia5nptsgIWPeW6kaYCbZlhZZYN4ebuuYTxkk5F7V1OAU2mDbquGoWtQWZjIZnp7tnYsPHCwR3SFYlWJhHJlcbU1bsFRnWRzeidnibCHOcSrrCZ8cCOXmmlDnjZlkGfutVhl/37UZj1hlqN4yykobU6hhtvZsL25i5Z4d41LlrqRkMZtW06sQWRqqpFbd2t1Bmqn6o9ZdZ6yG1yKRFN3XGJzLqd3p2ePaq2kmlpJrJlUoNF+oTUnc46JMJOTq8azjV2djUeqVnetcJ2Xcy5bsZHhQFtN2VKZTohyPdf/bD5Pe2lUfoeLiUGpnWm03bh5aKWxZYKqqZOUiKKLdIp20WJvXDhEf5OfXZzBkpSFjVztUpJngDNYgJFgZq2QK3OEc7xRW3Z8ZGBVmXKfZoV2q0lvupWAtXdTiJ6CbaR7j3itbWqnlZWQhLZmv3JnyoyHz0tdoqUHjIanZbpoOLVzp357h792T2pSdKtxjYJydHSGlpFqAVKlh7WwmZJedk1uvX6SiH8mjmXMjZp4bk/5cnFhjbQ4SmfcZEm4yilvR3w7Y7RubAEeZXR1kUtISZJmez2Ndb6dq2BhbYCVa2ZkLZdXfjqxcoCOnKeYu6lkcpGkdptmgq+1kJquSX2dp3HchKV2eWaMfCiUiE55jk5RbIa1QexmU5YScaaNOm8umJmqfX2b3ZxVTLOiYYk0kYJaiHB7XIiUeDOMhaeierWIk3I8c4M+kVSunpiAeGyftmuyS30BoaGzkahXkmh0onOmbaIXh5iTX4VxgGyJwWt5RoSOj6yDa2HHm41ymq5v04BkuEtkaWlzhMeHdHqSnJ+ghXGWam+HgpVhiZWftbOGzGmZiFWqfo/OgFxcSa27k4kpZnBcsoNlXYB9npJglHSjHKK3r1+mVqiJlImXo59+a5iFjKRjc1vGIZaJtrqwaLhah6h1Z25IcWjFise6qxMQTT1XjHX/oLuJn1VtRnFLaKV/WIR9hnZPX4+TlskyZYFvZKBobqFNg4uDmV1xkqV7d32lV9B5YauCZqZ7maa2mIiJvYy5ZUfciXaPma5uqoPbbFpqwFNjU50VnIZhdZloy6RBWZjORnxXNFyli26+kIGTu5RI1TzMVI10hXxIWMaaRZi1356tG5iXWXOPtkldyU9s0FZesFedeikBpWlC3VlfaDovTK4y5PRZVMOFlf6yXYxh+4c8j2JjoVk1mVWDlqpojdZcP3psc4VNkbZxopVTiZt9Iakil7xKc0yrYn88fxV4lhpZSnl+ZUFqTLyU0rLbPh2uw1layINtv4NHVFWOfG+Fl0zXdWKopaiESAFFdHeEl5KfjVx7KqxZZ6Cuq26Uho2GXmBaw5ydbntzoap6hH2xoULKe9RjLKhmxnCVdW96jI/VwIPEvlwylMJmlJmmZ6+LKsiuh2mDzaljNKFVX5WTkqfdp6ihS6S0jmV3hKT/g0l8qamHbopYpOAcYqOax3ZOvaN5YeaQroNk6tdFQPFxfbN2nGOpti1xm3RuklKpOHWpiX1xU3PJdU2vhVOYboYvfnjMuUQmF7OgU66Dem1IoJKFOqeifINlYnemZniU/9aDxFuIrpysurc4j957W6Byjr7Fgbqcjk+shXBImaKl+mdivZCFSmt2aoTJYqR2rHaSbJ+Ib493p5pY0peAUHdon5pDV5e6Y2hDj22lZh9btju3zF6ORo+ae4uiWHJUcaRiQHgUaGCdcpFnbGt0ZLNIT0OMfYaiimzAdF2bXKC1OIORYZ/Ob3qtk8uGWXRrg6d1P4dRbpi0e6F2ljtrXnlVTZxec5hdd0eakViFAVfDf6JKZ7OyVZmydLGKe7ipisxdWMlNG5p/cXo5N2BmiZzKcJppwYtQbqxnbFdk1yvcwKGohYJrbuXFyI9lSlVZ0Y6SXqVuPcd8bdE9v79iizqxfJg9AWKjd2l1mmhuwW1ZYFWYqIp0tk4Mm2B6mqzrH4d/ScpfXXWnpIPBbqB8hLK7jWIyK8t7cXl+h0tXT7hor3pQa2tTSuxpHFyYa69tmnKDrruMMpU7QEdemWChgqhku110e0Qua5wlrJNklo2nfqaRnaRyXGqttXNZl4iedESKWaO5q7ZG20qGhtaRYWYsl4eVq2fVjJKyYYjHl4pktp+LjHStbbWYerRpVEiNl2pVoXzQtaypvXBrlUyKZ7JEYq2caDcd/6dSTqiXl26pc8Y9dI+xn6mWtHFygV2t5UueHcnAZX6JlntwinuXZGptnI5ral2F3rWSP5BjMIN/fmd/Y3J0s3mwsopQq72Umd8urY+hpoBGpJlqnYR7v3qxdkaTozfFsnuDfV58Sndd1rWSqHCFtXxka1+CdLO6gXdE2gG1aGZ5hpBYkpZtXltRrXiGcH2gZH6ykmppbJB7hHJsfXRyVkmNfDubqZFhiIBKc5uO4rFRmYGAsm5gmqJaCp1BjdigeoiYy4WUzMlooGQqyVJXWmOTro51wV6IgmVro36Gk1S0id0qn1h8bXOnWo/QcaJ2Vki/uKQsdMR/f3NfMXN2O4qAPZiYQ1V9JmpZUDa2H4/BuFS4QnyTc3p7WIrNh4Wc/3KfXW7Wm58EvJKEo3+oalaPlW65eHh1ZHCLuL2YsniXE76Ut3upUaJ3hZCTMZc7QdiEN9K/jElNS55zhT6INapjWrBW0EprPnOBWHdIwIhXrIs7i3aekZX/nGiCxbV4tYh9cF5/abSGhWBPP6iEi5iLfpBpvVhnUXGab7m7iUNFV1ivXDZ4pcixeaWWWSyPUnGjlKdfZGSmcG1TdWGAk3B0gGugopRqQpx9lHyvg2wwXISSij61iourfG+LY62HZWSXoICTpoR5aFzJWWxQbJD/aGxSXIJ0nH5fQEhgdIhzZYWDTISli2WxZKxnX5yIZnBcbYhrjMSjaXlviX2NbsB0iKmaksF8c1xRkZFkg56JQlF25X1jX42uTot3G7pIfCxkmcNpWIWkXaZ6vZ57gpOCi55no3W4pltuU1JnnUClp4mOXukEfWOIgEhnm5Brh4+USlySf5BmOal3TIeZnX6KYnaGnHVegkusiWWNAZlaTrR1EZ+Zjyx3R5GbZZorOZfAobTjw0RTPXSPp1htn091dqC0Uph8oVJlhZdYakNEUm5wpopih3tew89Hqre1gIaBanGZaa6Mo41eiehYsXiOb6qijRqNbiOuO02FewHH1qRLqIN7fG6ZfrYxVzdul2trfc2BwV1xX5Rxe4MybW/MlGldZ4lxsnuwRHF7n6pdhJemcn2DZod4n25VqnYmlIiGZYg7ez7blXiBf3VJUqdAs5vJja+PV/quluaAf0B+Y48thEx+ubI7jo2QWomprd1uuT1gZKBnO5+RqJ1jsdGEGK+ZaFCfvnSmeLZBmZNgWLuaxK+CcleRW3JzrmHFW8E8042OktuOl59uX7iEAXW+s6qiqlJRqWVebZxoS3WQXaRLel49V2jLaEe3kn/ByGBzXIxnlh9tf4SScEaPLntYXWlJT3x4OGJEXnJ6kWOhoKHYTHjw341sFHqcYcO9XEeMbauLs7aKzJmPV5yKfKpSWl+8WIFYAXV6bZ2FeVKT2HeW4rNSw4pOXmm6N3OXL32Ms3+oLYSWdoZWr5FtN7S3a2+eX4KnS4GngatYl4x9Pm19nzeWjD3gXZ9Ihc6IiQG+sl/hsGGijcaGioA8NX5AeJKZVJ+Vsnywk46MgFxMyKmdmnmMl5+qivGATV10NXhZvct5fFSFR527kIM0kZmOQ7l7fWipiq5W0qKAlZiJfWFim2WSYVpcl4aGYE96RstsfnpocquksTvAg41djUZyR5SmK4hWNo+lV2SuCFzBZZdwh8Wlq1p0WHChW2hZgaCl01uBhpE8YXpFrXvDUzN+mnF0QmpbjNGAYVh4h4qBOmlROZCGdbE/16TClamXUCfCjjw/zFxhbV2Il/+bDXBnC49fjDJqsH3eN5/UTk+AN3SdOCqHdjlosm+0c8WPhWiNfH0zT3j/XpisNWB/rnSddZByxX9Sbmx0zp71mpYuVFZjfTRdklKOuZeEiLZQx9DBlF2if4PiUVe7X6xIJochbYOjcDk3faKbPz+fm4WCFIY+bb28rKaLqnihbECsTYpxuLupm4JeSDCDjYe/b2N2a1qeRYtBU1p1nG26e7GSu4ebd65Pholhg1oNjjc+TlV3c5Iuf88uarKY2rHFm0auuZVoi3J3r1mhAVmlX4GZhJ1iXXxkpJmYn1h6kR+RYpkad1OAEHVuwYZPo4WDJYF8X3aWguKhoaCSUrV+hnGdhqKVoHKGcaVlm3JNfldSjWg9Y0JwPhpz/2djVlO8wKWWplCFpcXxsK6xamaWgJRuRXbLTnhgVm6YYFiGRGail550P5agxjSLeWBr4PXkjqrckHl8tzyIjHlJrkmTyrZxbmWEhpGIa8dXi6qSiUA6WIRbV7KTZml2SYBuyGpxrKtrY5l2WXWGUGlvUXRoUH4PqTN6i7oBtqmQhnlzTpNYfnpdeGewr298tXdVdmo3WY2gS2t8czHoP7etZnGFk0llr5djXZnOgPJ7y3WBeVyMUsDPbI2icaeoaX+Bv1xmYXKVlsOTOcJUboWCz5BEtlG2WkhwiF9yuJP3emM6m3M/nEmtekaFsmhaa4Voe/JErjeBp62Er2S2gGyujFRyl6QvcISskIoWfoNFkmd9eHVPzLGDUY9ajqhOynadja5ig6CLJcmer6hwZGOUc3l7mmOdfWS8UHRsr3NVdZhkfV6XdFs6jWmHdnxlbGS/a49xTItlAZdomKFuTaJSblJKgm+ojnN5sIpac4l4nYF+eWNZqD2nkFjSoHIjhZl0na04e4kesEo3xnsmyYN1k2N9bnp4rFvD3Uy/gTdfP2h7XHlGkl5qJz6Cf6BccXVeiF6JfZGIwXtFvGasbnRuh2NxKU6CU0HUhIyfc4Rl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bIFqoy1rglWCRpuJkpJRgmV3enReQGKMqpRZVVifq7inbIlxgKqwJVcWR5d0P5Szf9hGi9lctXxikEVuRmjugHqvoG1tY7hsarGhiIEsgsuHj0KjsqCmulixio3IOQF+XWODfiN9bk1HdiKLnGBYjlmMPk5iZ2aAlORwboZ/d5Gybpl8vKgbjpKjXoOtKXiNa5ptZJmBqNA9hXVskKSJynmimm1rnqibbneXi4lxtFaGk6BurIlgmot1eZBJonN1UJMkTVd6lUVcc3ezenpoapqbRINefptfTWtarI6TkFtyboCVjLSBf2JRalmtpFuogJJedqfIv4szonJne3t5ZkjCeSlSS6+sXHUBXpilqaA5PGKQxFVQpnlWaChpanldTlxZqUd2WJyOY5ydb2eyb1+nQOiXcaKOrm+kjWlnxSFTRkpzl5p0m2ytmrd4bqSGhXiBpIo5UJqMtG9alJCASrBWZ2mRpJiuZ99XxqW5qWiIUl9TRGq0zZ67rpFdj72MYk1SQVN9VJRZawGIgZqWg4i0goZSa3eAbrt9jZm7gQGaP4+qUploQntWdGa+ie6t17qcsbqAaknPyn6wjKVqdk5BXXmE3nqza4mPc6iBcKqnYFW4qXpbeaJshYelL35aV2jLiFtpOGGgXGGjimw6mkJ+VFcqsK+CcFR4gpppbIlaKIBea1enk6Yi6YHNcUeRqamMPJ14hphuDMVDQbpTe7LYWW+0JWEZebZPsmxwu5CZRlQ/g+bnfJu5rkfDqMNjBlX6uVRIjAqGhXEqtbjx0qWsiVNJmJPdf60uVNhGg4mBgGK/cUp/XVV1YWqpQCJplkuUe5magMV9QRylU0Obbo4FeGZjPpFYtm//uWGSMlgxpkZJvpvXrGWtYcSVsXjDiJGwU6mgc6CKcpjQe2a2PmuPloosSnQul8ttjFi6/7uyfjyDkkB3qrVc/X9wuYqZkoKXq1UsiUeLi2C5Z5OpKa6SnKt+qKNydC+Ga7Gck0Vzhk2ObHZ3qGSNX3J3XjNLsniBPHqPsaKhWKJmepqDMZ1uU6FodYv8NrZIgXVSf6+pqmxlz6ytUtmKxIVLW8x3f348fI6tbUmtf2eNp3e/PH0viwpyTtmWjj+CY2Z3ZVuWVX/nVX+9pQFHer95xY+Ii4N/Z8CBrGBunDg1t3xLdqM1nklCooSGakS0dZKTesFZe4iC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o8FzeZ5tYK1tf5ZLXHWCy36JjkOVgG7LhVKTi6+WpICJil6Zl5KdqXWficyJtIqCmI25g46GWMqHhnCSnV5wWIGGXI1ulIR/f2OUe3FvMriEPmfBgJd7AVJdk0V5hb6/r5hllGBB3mOjzU19cnw1WU68l3m8WmCSw3SPh2G5w2FZvHSCsHihTLOYWIZZlUKshEuU0auTOsFngaSTm41jmJNxRVKAn3F9MX6kpTHY027/enrZCrdObVmbbKilrIRhf3N/fpG1g4aYoGrNo1FWo4eBZFNog0djdJVygFe2T7OSnraKd7ZFv2Z9h2N6V4dvpDGhmT2Tm4PAhiOWqkZca7uWcji1QY5woJhgYXyHt5iKuIB7koiKh3eKo6imckFpLH2TaXOIiabRbZ56e25CV56EqHyinncpYyOba8NesmhlwVJ5eKax855XM9u8otarpktXOQqJTZqs34Zfd4+Hprl0pyGHl3a9aG1pVYRlrJpMyYq1uommP3Zrfp5TQP+Vf4JIvZtxp4Knf8WBhp70nk92uIuJqHQ8gJeZd6vsaHXLhKUwrGqc/66MX1y2j4S1b2WKfbCSrdOXsWeEpDAggKFtTbezxJ19tIZbboRLeYhNb3+cU2ZZyF2va9SjZJi0ajnAbjKvpFV4NLVfYGCvOERvXkq6UZ68kGZ/aGFzOoRvb1VUXKh6rI1sjmqWW6byh5CtP4m+x4uHkUWbXsx8S2OaqLkwaFx9XKJqt6Ns7UuacZZbjXqKsM+PgIZomkykkDx7VEeVf4a6rZ5yjnOPne6FdUDjbUOxfH6jYNddaVeDblN7dldZhmztab/LjGR/XkZZ/65IX4yYjKWtQGh+kaZvlUNSV2RHSlldY1eOZGqa05Kw4Z99isuVbZ56lb9TdnBtOq9Kmi9rloWkY4B0j6SCWG2JR7XAb1h5yTOvaz2fU8Fsfzd4Sztull+Esnm3gZ6VUoK5O76qs0DYxtR1QIZCn81YfXNCim+ZxlBJQpdxdK2emrFoFV5Vq/SoW5d1ZU8B0ViEdHSiNa0anKOmh3FggJZkeq3jb6mPj5W1lblYp220gl6Dc2ScsY21Rp17c5uUWovChaCafjw0dHO/echKpmlaUr9cpXNGa6h3m2RIRlySwZtVvLI8wWdOTZezXJ6BVW91aok3gYx1hsy+lXl7oFiNf4mfjKewaWds3Za6aBpRAbzfCnnSsotQYYuuAbKkfnJyekKVoYBoV8wjwmycXJVQxDEqe61jiZxSCoKXimWaprim5EyEfyBua41FqmtjjJRVaU17Q7tems41do6NhEwkhp2kbsiloF5oi6+PXH1reK1nT3RWN3F6D9p/aJRid2h7S2qAgaiYZT7wtIGNZkSVMU2ooJKgZldxfy+usUJzz8Nfj06dp6NqeXyAjmLIo8KAqFgXVXxPO3FimFOVjYBhz4ShiIW1In6IyS50mqac25VgU4iPII+slxZuhYmqcqJbtmdY0XS5hqJIeMDqWXKLao//3J94XECVoGFicX87SuKVRVhKMnuUiJybjICNl19qOj5jX5poZqHIWYlXrmtUpHuhXKGXm5dkj32Sf7WNXZ9SV5WCrW85r6RuWoNLm42fpzpVjmqNgo9TUP99r3R4m4GAc6SWnYBkpZ5kya1rlptRoE3teXyScnuKVWGqYWxyfX+emZV4S46GeGeRq4pmjXichHx2fZuJlIehe5Yt22KGa3LgYGwvkVQvybyCiKqHLC6Tw3S/kVZxSUaCeXKRsKqXl3SRe7cqumtzvLNkiWmAdaWAP4ylhX5c329ygaK6QG2Obr3OeB9Bxqq6jHaZgEcywrpRQJwBXtSxhYKrOJ5uzkeLielonYGRwHGmYmv7qrecaGOke5OAl4KJmY2hUVtTdICwr5qf/4tan4Vvn5SGa3GFc5dqYK6EkpyRYI2kk6FSgHZra1uAxXJYXdpbV4O1oGKIhJ17Voenf5lqjMChYoyomoF4gW1efm92jmWFfqR2iXJ7WoqOgUCrfk9rgJJudVR3qpGMl5Nod6GwcmeSgF97pp2H1VNgaIOXY7Bju1WPV86XgZKBh3yKgmM4f2p/YId+gYleplhucGa8haeHjWiJdVVLQm+roD2fco5/PoSemL9wlnKU05S0fcVoqUNeQHd4jHM8eaLaYiKSWnrLcrUBYmmTXGVjq86MVJ5gbl1gj3djjXZfrMdoqUtuYGVaUlp6vJx/lXeJSnRqxGawd5s8mE6XW3HchZGdvn2a0nB3AZSdI7GiQetKgm5xq5+nUbphL4aCN6uYsESHhkiYdoare2ShaXKnc29qTqmve5S+il64j12NxmLJiVZ1b72dZZB5m49ShMlJp4+LbqO6knqRa16gUXunepdNgmdfrKumqbyhYIx+kFOOrrWDoq1ZbX+9pbRQg72UgHViuVV7OnJfpYK2TZtM/1jWa8WyPolkaZq7r2jIWlSUhn9AtZFshdNvkV+SR1KKp4tNmYh0fm1ykrSlVGyQioWAiqp7m5yqUH+ac6rEapxasJSBNGuAg16Jem9sbk9jjYcQc0iwmoKEu6iWuki7m0GdfJVfan5hO7WKdV+KQKiRglVJsKb/dYOTcKqKhX1CYJYouBVXkJFFSSqdCYBSp4mdfzJpVqappG+mUpd7oSjWX4mFrIZYTY5wtnJdRV+VajWMtULgJ+c9ssp4gz4/a/CnpJKAXHqxiTAqS6awlNV/XWubpVaZi0+GYpXKt3h+d36Lc7FdLHl0a2eEORKxrp7wSWlqAXScgmJYxZVkW4m2L2SFXKGxqabJdGVz63ewuKIXk3SG1mm7q1jQa2V8dGowwVS5N3wTeod/iYKVtUGO2p2wXpN28p1cloBpY2iJpVFrcpF4tme40s1hVFjfUj+cSGRq1aUTaY+sVUS2bCx4dc0zzo94f3tVx6EhD+Cba6ioQIiZyXmOuHqCaHBnXb2h6Ed5etfGkXbDulq/XkuOh42KZFiAbEuLVm1ZaLVNdGmoULdvbSbJZ7rAQpfW1Gtng75CO59O0ptFroNEjuV0jv9e2sCeqHqWw0dxVqN0n5SaclBCUKaXkIACk4maeJOOg49tWaV/c7nJh5Vf/4Ofm6FdpC+mubyjxHlrnnRxjovDk4HAkK1xZKp4n1gyU4SMX2mdjjKKcoPDqFpOokPFnLZ1enyB4qyLYVd+RMCmlFt6mTZYabOjWYnQSErberuxkKSTNLOnb46CZJqleIyLd0BttlaWj/VYUHe/k4N7ZZy2oJRsVxiBcCxkbHd5q46PqFGUsMN7koGZZn9bhxFlooVyifALmMeaX1RhQVxgaZupf4dIs5RRhzCvNoEdY0F4v9CsZ8Wh0YVTYH11UImmnq1AQz6YZKFswGJBzGbBzmBRGIRcNrPrdGSRXlm0dcoBir2JeIvHeSxeNoxwyD0UuV6hnL5UoaN4RZlH0iWUpqq9fau7jV1mgPabTFOWdpvcXNOEjFfEnMmxjjt+oborim/TgFdYIa9SoJFggZhYokpaY32KlgF0qzl5m21zDluDhpsubLi1YYLltq2HUF1JeqBJpWWsr75sI5aOSbHQh1cDL7u1Tpq6zeOwQYtxaGiVmlx7ezT5X0t1jGeF4n5Y8UuFQYDWab87l+6cnHZsrruzfk5TZ2OUh3VijYJCakTQO2RqX8xRWGWSX4JqvFDDj7pnnWSE5a/Odn9RroyxrzVn/HgkhQPLiHE3AYC9sHjNPF2hbCp8WbS/kGuBr+g2XDxhGTeOV5WGlH1biIuMsEuVnX1dDIRWlKeglVOBtZc7c1Rc8o9OX0x+hJ2Sk7Fvh4auCm9pU2+0HqmscKVJyWZCIYJfZH5nR0ewrnPGQmGFb26kQVVGQaukUqVLeHGanXb5Ka7m9+ixenNLER5Zr8uUyJ5727Zokedcg2pV3paGxavJnI2/oWNtW8v9/zidtTyCeDqflX5HilO5xkHbM8NNlFxwpo2QasKrUryPbrzpoVFMr8Zzhll8cGJYj7xywFNw/1uZ06M+VGJrjHWFrMJFVI5B5ESxxoTLPZqze8ShaI5bOpq3cNfASnWWJF23ZXVfgoq0aoK+wFF/o5vAaIsClWjSbmuOUcNXbfS1moSnwkxElb1gjrSUdFxyo7o7qmRYdFV2h3tcaX5rfGmesGuNjRg/VGKvjtdlXMOJjT1yrzJ8o4Z2mTOFh6Bgb8CwZ6FLlH7AcHFngmCJmM1GWkWfimJOdVsiR11TtYlvmYJbl5D/V7p/Z4KRkGgXenllZq2RloZei1WQsJx/yrWCqIWokoVffUlBKZRsa8BVZVuKljo1O3OXw57bYTZPcrOBbtySenqrdWlpwZaW1WXZlWF2WSmgcFheh26bZX2Dkrd8dVevl15km7mGfW9AfYeqEEGfbT25/0+bkH9MXGSDh1Clb5uJ9mQ4jnCQiIqtpXkxgF99opCIf4C9h0WAv29qoiqmW61qYyRl/1lwn5RqV2yFlod2LK+MjEdueX5ppH+poZZcg5aFYnqoW7BpU3SgXKqvol+KSoE/pHZRmq+PQ49ypayZeY3bYoFAipJWoIFRf110XW86hXRWe4dZmlNpZkFonMASdaB6e4FUTLNWTYBFgF5igpd/hG6bh412c1d/gX6sj8UlmIkgEVrPFW/VaTSUY6GPUcuTO6o1lDRMfgxuso+PTLo2XaaWd0po41N+KydhlNylYT0+dHB83mXYeJJ8Y3VEusUlYKOeVK2DW7WfJKjAO6etbE+fgKOedbrVRxZGrzu6OEJsWUS/Uax8aBw5bNV3cQG3sS+Yl8lWz39CInKuEWqHc6pTfv9rRnCjcL1Cd1Z+kkyfRqodPIBgRoQvXSycZ4W4g/Vbk4krY3yIYU+jRn2RspxozYVx2jJvcOBza/jCVbBGh5OSQ2M2yJVlaGdukTNwYmaCtpAqgLplT4hsloWchlOwVpCVeHxZrIDfqo5SvIpidsM9n4K8ZUdarsFHkWR0dIeMq1aAtHLHJjuVk1hNY6ZsiM1adHOPnHZ6Xm+Tom+/nJmQY/6Jgk9bWrJbipGp/2aloTSrdXtikzu1VaN6RISUlEtzhrBTgp5bs7RmQZCyP6BjlVl3bnHDM0h/YpNydYuKO2C2wlGfnX6bUYXFjq6GYJ6juXIuYMBcb99Txh1EbD1aXgFMsmRoKTlRV3yojVSPYnZ6wkn5MnkZn7K8ecuCYE2AiINpeWBjaCJ8EqA+go6pb2l6dI2UlsKCb1Y6iXUwl3l8aHDCSo9tqlHtoeB+12q4TFy5wLaef126M4YsdlL2Wx59S1ZsZ2WSTmaqs7J/ZXKigWFsVXs5B1ySfqSQNKuae0BhP1E8ZouyoYSaVJ9po199T3Z5mnJVfavylKmVQL1blBSEWHtOzGCGg411o3t9kZtinP9pk1t1bIBlYnSDpFKkmoanYFBHUjFwr4l0nZCHYIJfm2WnIY2DeYRtfLXRaHDTVkhkVUVxozSGfWccd560m5RufZyaa2KwvbjRMgagRTs43nhwpYWVeHmhNGwxs4mBpo1NfdL9c3ZZRbBVSHN1gmmVl6p4q5GQg21FZHVgcjl7WnGCnnxgnsME/7ZVus1+wBBlmV5yunOBlm5yebvNXnDGu707hEmxX01CXYHG2OGSK57D+aP5srGd3lmJjXOrrJHA2oqLnd9NkpIrY5uBV4Jwao6hdIJ5z56ucaaIeWhseFQRlXm5foxYfD+HmJaHVHetVZRoZ2xQsIA1lHVCvclhgAFrfS+BRoqKX3liq7rTW4Wjq+mPilRXV4R1ck58PkxTbGWqcmKapJBidZhieVJoUFAfaZBmxUdkXWq6RWu5bmFYk4hLYpJ+cH3clTRulU+FinhesoomW4eFi1GkNnhNomeXe1VyTX+nPr5+eXhlR3xugIsBl6BdQ6KN05KPmWqiqmKddVCqiLXop9KQnV5LO3NFwqByjnJaodGrjWiltsJuJJmmcL9agvGNjUyDmmaDtWxsS7g0gEQZfHPdcn9JirKzoqFO1qqGmC94cJl7AaCQqpfNZXiZdjp0oJdMfpaZozxTcnfRugp6gom3xLM0GwJGebmmiXZuQJeYnymxQoBROm8xdt11qG1pTJdKMa6WcY21ZIjpdXYYWbtiiSWMsUMyV8AmOIuzOrmYPYmcn2c3echTZk5HpJWb03RQYPWUgTp9ukusbWK4wIpxlYOkYk2OWt2ioyKhh288MJd7qHMBtnGHgIDjZoamf1ZWkPmXK2K/PoeEjbxGs7SNg5bRQYS7K513rHWVhb+8PGZHfmm0s0I1aaqNmoyfgF9CaleSk9I/kH2T24kvmmNeb6ukTCtar1qwdHdfQtVrfA7uWGSFemZ8ajCGephozYJRdXRjYZ6JbXvCOmuEKpBwnDeEaF1HdIltdjyKX7m4jGxVVKrB8Hpsa3F0gZKHznRMr3ZbXmOIYKJ/zINkU2aFvZZvfnp0rlaSflsaZ9Rqb4Finpldb1dlgI+KaaeGwMBMjl6VTHBYSpZfccR4AV2+ib5Df2tQnnygfX1uak7Fn94vh7+UobWpjMqFiIF26ptsSJMzVUJcvztdKIQgPXuylYJuVTlwYOWbXaWs/4lzaWI1uShyjvEibVi1d5yNNSHJd2Z233yrW6ByZFOGB33HarNPe2rHU4BKUruTbaTTeZJlq4DOk4dvGnBilKmUlp2DPIYwij5hgU+FlnCXf2xDZD2lbIB8iF6LqmWJmGiUn5WNc32mspdym5//aUhbaGXbW5WVZFiVn1dH23JxgZelV46xe2SAp2mCd7uPYmuPZVdWYIOshHOaekG8n3V4u2xhXblzgMV0epRilrw0WXZ2a6KSjpSKZjWUdKBYzm6ZWIKNdqFzg2ehr5quhm52cc+q6pSOXVKovLN+a5+d2rdnnHSvSl6ar5CfY4VOnp+LmIoqIX9QOoxeV0O8h1JgaK9npzWylP+DcpOKdlR1l8F0S4J5zpl+fGuZb51jUFnAgIzBhIdQlVNxkMF6h8Sf8GGW44SPV9CZpTxbP56j2HWJg5eyhrGUoauOtNVps6ZriGxTIJGYdV1QbkRWoI05k1huj6+jeqh7TXw0uyVTd7OThIKsjX42XnOCX4CGhE9zPixmareTX2iytFjlYUbe4XV3qpZ9xdh1MqCMrHaQgVOPeZGMmT+OW/9LUnDJNHKgim5/kaC7bGZWgXV/ndKUjnyUc8B7ezK3iYmFgZMBfJNxXcNuTIKQ4EKiSCyuINNjcZndSUFVeWU3ijHa6DShX01AboGIgHeer5Faq066pLXTsCuoHqsRUompTZhnT3RmrIVHjqt7d4KfdYfhNWOgl/KGXY5tPXzasKl9R8nLmlKembCTdRSdcayHDZJTXnXeYy9qr556KHJviI2dQaqGiGKHdHagdpq5U4GXlZCFfZiDcpB+UbCBmYKXbIpZfZNmt2tZiZegVmVyinV7U7aIR3tlroNoI6mqg0Nyi1yZgG5ae2pxc514/5GopL15maJomJSBa5qTvZ9la4xmhWqYcrxphKGMqH+bk1pcfYGwgp2AyF93Z41jooKLUZOXRnF9i5PmJBltXGWXazBctogycIl4ZV1tcK5mkpfCjf+7fWqacnm3VDRSYLmnNdWdXFeMeWSJk9ebp79vs2xluZCSarGXhJKCjpx/fE1jZ2+kdHuDPXhcV7mkRkdTaaFidWtbY5qMf4fFrJKtjkWpe1aveISfYGiSc2Knoym6XEpnmFZSmWBopFJKvItEaVGngqWXdR+Eon2TjoqBYJtGZq1qzX+Nxy6if5R9d82+uZNlNoCBTla2fX5/WJ1wZoqW2FW+RBh+knUB03NcO7FfcaxVi8KCQoEnw4h3hCpRcao+i1+Yhu1BXI5XZtG1Wb5sbm2jX29uQZ6V8CizaTgxq3qXtaNnhaypVWOto2qZUmaeemeWAcpkYLh6q42CY8NPhkeXuYFbkndcg1FYcYurSlnGcrRuiat9s2PMTY2jhX5nxlKGlJh+gYJaiG+XpIVnS5uXvXaIf5+LcIBRY6h/f57fbXKnjIJ2hbNDS3qbY6Dex6uRfF9/mneDQWt+aS2Ad0y1r3VvZaKdfbZtkleDek+syoGbtZW6fO6QYYcpdE93iz9TUlM2SK9djT9GnrFqUa2DZ5xqpnKlQ6J22WtOgFU+v0iMdI2H2WVyQmPrjz9qtXVUgneLkYl4veHH3oKpmV2ukpFjdbZlnXq1yfdBv4X/2W3fhcCZRZXIKoZChmd2EmWXklFXOWfvZqR9aRCdk2s+etNJpV1vQIOaaIuRlxY+bHhBVZNrWYrAZLq5yF5EhWly8apfc6SIaoOdm1EWXxpiNDiUInmQaKu9pJObtVylQ0DKfo90OEy7qIZCe/8/e3VVaqm3VA19Rpq9MYllxptyfcqRlX2dk33ts4NZeM+kplyOhHJiZLd5vJdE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fYVLoItuXpF3mYFWa4N6PoFmkmGKtmZsS5CFc3F4f35BiIVkhnRcmKSkhH6iYjGkYVZnpbZmlkTXkVqYbmJQhz6vWXaeRn27M7irpHp9VbhqZl59fmyBNziaRp98abO1hVqXpHM/j1+VrZckjGZuaWheXXinoGRPfEZ0ortAq4JpHiFxhppplGOMa3qQeoO3m1qHp5WWKWx2e4l4mmJQW4qJgkmsbaJQuqlNTbCPg2Q4VUl+Z3CCcXifp9WYYGN6alWUzZhzUKP/nfk7arqTfFeKdMyrdnFXqSyGSoxmr2Z8dzeRksiNjcmAsHhUeHJOfwF3hZRasmFknHuomIOLXGWWeIWkmaCWWIipjUeKaqWEtIl3VZKakUFJTYzBs6hyOm9nlqfjoGeFg7mZnoCldVWAWoZnjmI/Xr22cLBCVpxhV66reZmjoJpZmIFicGdSSMSQXEN2lLnTVJuby0BZXWVwbdevZZ3Frpm3esyPZ1eJTVp2odpaeIKHc4mwqnWfmWRmj5m7jWOfipN6pIjfsZ6beIxXnp2aZpxpo+WJhnJmmob7LW6gaJCdd7R3AQiLOmONoWVCo7pGmk14eW+MWJi6U4F6jH1ZT2uZgpN2lpeGf6waWpPS3ZHAZH1dWYSNuWigI1+MzD8trVigd4lEeleLcF4mxrNWs5GOomhfBa7IawFlon+CSMrRU0RqdIuFY3OBXESOhdO/QFx6IIWioHdkfqaaZnGwYTdnYoNem25dm34/vcBZZmhRQGevV1tshng+aW+Cg9lPZg2cjlqhcJ19L3GCbRuKrHlhXoKJc35HXHhnoYYiMm5r3WibMZ90dLOAWWpvYZN8paaqimGAKq+nYDy+Z55haGBRXYyXOFnLUUKVdILee69nW4Ctmma5iwFchY4qZsWGhWibnmGkkWiCsnzKiDpmu2GVrJeB4EuNdcRQhU2PaXpNjKmOuklb3VKBREHNLcSsr3kwZ+JMaGdWcknYiXYwztajq150rIyINzNOs5RWj3WUSFAzinlQlS1+caLwrExfanUvdXmnlkWEb56jeneSlKOBVMGnOaxRpENksZZ885lcqFKkYHGEl5ayjttvVWNmAWR8A76XjsxvbnqnRKiBoWFyeEt5nVSKb9+gj0BqrBJkRH1knsF/l9tbnjhujk995aRLfGxrTZd3cPOlnGKNt5PFZcZSj0RUgIhmfLNwU6yJN8+5h42aemdRY2tGcaFst554IZCAeEKSibaDjGu1bohwxEx/AbRMlJOsamqBlFS7gH6PvLPHpj9bakxukVxpZHuviU12tIVzWoFshGLaWIh3LnybgFaDeV6BKbd6FWtpuWCPjoNNjmUfWkx6n5Feq5NIpjDhAqmUqDatcqSHs2iJQzx6b5x1fXBHbHhxZ3oBmQGQfVaRC295MqLceVGJUkgkeIEQcV6ORHebYXOip5uUj4pmoaEbv59sY42PZ1YN2qyKdaeIWJJgvqpGm87tp0CXmKR8p2qrdmOClIZ+j7yLR36lc4ZpgP+eVZJqmWjgl5KGWVhhjWZxvX6Pb1eS8VmJcYGtkq+JnYOAmXN5JX+GoYtdh1MlYZmGiIF+VWpXxZnBooNtoYOTM0d/Yni5RpO6xWBNbJ6d7+Fws5BER5CR1nE2fJ16MI/Mt5CBam5WZjSntXl6iJCWUWWyZIqEYe6IeZxtTpNp+8+giZdWcKqHj65fATZrz2yjpYF0DXRuR29ZiHKxkoKuZdtqsnGfKox0srZwjIJrkWxmW5Y3x4N6kl18WomKe52QWG2FV4GPTkB4v6d3XWxjsIB+dZKnjHqDdpKxgHFmTldVaIqq94LPX3Gkixl0VclaZX9gij6pvlC4hIdt/6hlWFyujnNsfY+Rarhcad94U16poElxWYDCjZuSj5xTcalbPoykakk+WnWtVHZZc3mF5ZZkmIhQ2zFcl4Fytbh9WqV9lpmxhZxhc8lCzniYWn8rqayok3+Emq2Jd5d/TZZ1dIh9oG9aZ1x+f6DChVqZkn2rlVxlVIxvlHWcl5VvqLNvTlLIertkjXEoUER6rH2mh4GiRIY8k2zGfXSAUFx5fDhcYpa/aU9ScS6noaN9iYlbcnq3oEJbgY51obuUjXO+j5NVTEO1XH00kLRMs6aeZLoBTGithaSEhW2Lak1Td4BYgK9feXChw3CfYYmnRUJ0XVdhcog4igpPVXLOsP5FonIXZWiEf5QTf2ygKoE2bFU9lb1DuDD/q4pwdpSRctHSN6SEzxtkhYbIOl2erl+LptBjZ61ubT0rVbRPkcC0RVdlUs1liwTybnFwYow+FOxxqPk/I8caNmd24TKlr6UiseiTJ8B6eEpMnIpYt12voCJsTnxMWFGJd3mnfJ9tlXignW9Xpn98NKi1YI6rklm+dmZpdZhcbopilaaNnZV9vIurZauNg3pbVUxGPY45J3CC/7N2m3xlkoiQbclxkH9wcml1iYldV3xdnk9So2BHWzpmq3aXhISTUoSuaWp7eqbPTXOCdqJJbZ6yiLR4e5JZcGyJh1yiWM2aaH5ljKetao+0sXC+WIZsVLBnd25hrqGQW4Kpb3/7x4iFj6GVWzWai1qqYq0/c99Fh8pcxj9PoEi8doWLd8g7irnQSHfGjChVsJMBj1GoVr/ehZ1ajy+nZ852W2N9Q5t3UkuIkmF0ZW9YjI+SYZ8ldmpqaYBzharBuKishseuoF+Mfn1iq21qanxzpWn/vxaNTophjKp5bbqFcpVwd3xignc9dnVUc3CSu4RjPa92d12ImdaTWZOva0+QnJp1aJtXl7CFgod/hIaXj61QhFSAo4CFf1uVqb+co7bjU2lrbmGDcsZVfLbMqW10gnyaeZWmr6yDWXrZiX6plXtyYaiAL3yif69fRlasQn6oW3JujGlkrbGtX56KmrBtkKNbe4zYsraIjI9eor52cY5HSH6ThoHVbXKT36V9W3Zs7oF5WZdgQYGIZ19XingKZTiAY5lzinSrSjeJdE7Fh0miZ/9OumNlN3xKko5jf4mJf6DioyxWRXKDgG96k4xiO3l5jODCz3zHhZZByouQlsGxNXKjkkiDvyvSmFFnmIdUY9SEVatvkPD/eG8imDqBTsSqV6FtaosLMn17X1oxW2U+s1pPoVSyOE+JcGS6lmFEpMWAPXhAwUq5uXjkWHcvkt3ye6ErYkA4PYPEInaTZpuw40zEy8J+Q113gzdXiU+g/3OIW4Nyh5ptgHtgjtWHfXGdhml/Xpp6WVmASmh2x5dOfbxnSlRqMZqAVX1AZm+PfjReem1+gVZnUJByj6LSm8mEoXZhfIaEsLvWo5kJdPW2oIg/k1uMdI91a24qtsJrdld1lqeEcH1gpnKLyn+ZiYi5Nz+TqEykraFfhWYwhZC1bVp9ZoyXe48k3bR8Y6KrsrpQSoVgpcEtklxs5MFbm34saWNxfSp3wohhf6JzymOJb4uisGxtp0C/eoWlnVRoZD8vVFXgW46jmptxdLPmcKNiR3RVRU10li1sZV6WGoKKaKQrtZonsq9pIaT/kpg8oISWgG62qYVJSEGEZNRWeIB9in9pUFOva8eFiHx2hKGXgmqum4qarWV9iYqTw39Boyp0cHl2kJC8XrX/Q5ike2BSXcR+jqVhaqdseqe30zRUMZSvY4mYqECbhGOlqXxJakiygbegVTcVRH3jq05Onk+k1aeEj8Bsraai20usR8alTUlbc6dktl5onoGcjwF2dWc7YHuXf7BzjYA3g1JCqG05grWZgJGHlGFvmaZ7bYuLgFq/ikhxeH9e0nuDeYyQsHZxd0uFbky2i3JGoYCQtbplm7ahe4NyfIpqp2OEZJeHb2WAsWCigUqaiWm3OThnnm2gcI+xso6dmaOke5p/kWqGetJ5STOuk2d1cnNEqoiTjct4pEyKnG02iFlsmKSCdISbeWycVWOBbWWGYD1/sSqufFGSe3SGYrZrVXKfxnNKpalVjnSbcTSkVHGaqLOhaRByfIhlVEfIbzmjl7CIr5Rsm4usaXJdg66Qn2PXh0UBdo6AYqiXnlOskKmHgoFPtZa4U59lUdVbVXmIgF6IYY57hnpvgp51koSVY4iEsWt8g0ixS5hMkoJYj2BwVVJ0mtl2hZyWgW95PpOBkc2Ia7lgi4usOoKkW5CqsoVXfypzhbCIa1ciaolTaXUyVV9mcH54wJFogGqCb4mVWWtPl6aPha9Pr36NmTWZAclzwG9+7X9/eKFUr2uUhXJKlYWVYGN6nD6IoYifZ1KFh4qZCjpxl25LoUulKmbBiJmOhLqn1rQKyIKNSEtyf6ttXZymgFWpqsE5jYq3naa2eUhzdL2+j3ZTZ1xHxUdqYX9y/z9Zaaw+QpV3kVJrgoWv4xewg6aEtHu55YhLWreVc45HXpuoo6SZi41zbcCclopAklZndEz/zDu+Yo5xpJl8apeUhrG/inB4oIhSaJmDvo58e5KTsHLIl250k3N+mGxNuHCRpqGeZHSjkVeYiYKOS4Elc3WcgmePrkOzh5J8uK7bu32Vg298W16gb3iqsHhkIieaqaNVvLqSWItSe05uXo94jph1mHxUtWxXKo6enykrWE95f4OLjLa3cGMPgElxkqeAfnBikKGHcXRlfDqFbG2MU4uniwFjmlQ+oVNg01SLjY99ht7RhImHX5OUVzxgkwhy2WzTm1WKPorNRrO/ZpmxtNKDamqNp2ySjIA+OprDmoyUbVTzm41hdHLJdUJ+nMJ0rlueaVcYcGB0iWdZqVJvis7IiqOBV62VeZ2TrrSbGLVyscWsWGdJiAxtglKpO1R0zHq1qaTMSHZ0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mXpcfJCXpWlbq5KC1s3Hc2eQfXdXREYehTRSa55mfKqUapd8yaeXqZ+gVqycezllt3vHdXhDjp5uATy40b1kbp9at7uOgHe5ZME+fyazcYqdn3OUhGOSVrNnlFmUiY70c4aEiJNdoldxYLIcujGMi4h9iVqrWqaMOlaE/4WuuTocy4ONScFiwklwZGq9dJddH2VQi16Mfr9ZZJlUr66Ul3gvnbHsbDtXcpFkllJNSp6Vq/GPiFlTqllKa4pJt99onnLT0GRRT05yULeRxYlSl3ZlkZiQSXliq0trcoSJqppObpOcR2i9Zp5bKnlvq3aPwYVNhm8JRor/TH2Ql4qGhHyYhjSUYnDNia+QIFuCbX61V4BHT2mWcqebd3wtN1VYjaR6ap1mwp6CY3t7eFp2n1tsVrKmc1bFfBb9qzV6nKNOmjZR5UaCSn46noT9roGXS5y9UqBZgSC4YaZLOFhYXqKaaI1Nwl8BYXJCqix+kaBVwqA8hmyJoM2DomOqsHeVf0+4G3uEhF+On6tbd6Rkc4eQXbaioI1Xf3LQdn+QirOkXGdyXIqAu/08vpQchIegtH1mm46IW42Wp3G2ZhqahntedoyAR16iX5drbIKVhXinsb1VaId8xIRbwHlZY2afqYlrZIFueJv/YpaDxFhesm9+Sld9gFpYc3KXf4OHeHqynKZhdlKNc62fopV+bG24sXM5OrRwpdibhXGBfYuxdqJlkLtroFpzb7s8YJCkNH5lc5d6lEBrfGviqIthdHvEc2F5loONroLSRzGiq5Vqj1B3xs+nuG6LoFRXxm6IiaFPh39xgNuify46AZt3g258KrmTq3t7gFv6iIliZ6iAzanIOr2HkpZLuSxlml49w/BDeWNMJY0/3mNQZGVtxmGDJ1VYR7p0ToU2omgkdEhQiF91mCKsV1SZW6mxcZldTJ1Lv1laS5KpoXPQgAGXT8WgZHhnSj6iqFJtbJNodqFimE+oxnuURJtjbHlicV9yfnugaMWcgXhjh4einHpGnoxeuG9zTpNAWX1iaVOynZdtg1uCglOGhIFyKoZy3nPDXXeNbHhwhamZknWBl12hlZh4lchnqIOPTld4s42gkWWaeXuCfHCBf8aoY7OEZbqiLn5+sZKIdMR2YYqjYsqnqHaOqJjKvXaXgHByfqKClXiXin1weX1hlF+FipOYYZZmbqV7UXoYfmnfcnaSbgEjjnyaJtnOlHlhXY5gj5WYkG17mUVSfHeksZ16h2uWnnGQeWJnal9xsJ14XmhEMVxAb2fYfYKh1Wd5q0jUYqfQgY2PhChxTpMweadYgX2xf3GcfUmIoYN5pqd6faeRR1APfnxgpsaKd2to1KOTX0eGmZ0BnHmMu5HJzHCPg6yInLlUHmHgfgR7eXOOEXVInaxEVj1TH25CPdWN1zJ2XR89yr+LlLRma8tdXcRj1Yk2NIjwkkl03s2qNnZtiUej4PWJi5wnekmsnlyEXpuByHN2ZHZ2qlahofxak6tcioY7W3RljIBngIvHqn6Ubv+Uq45zxcyoPUIilmzSbJhIk2MLe7LFhBaEblp/sIp7lGgec4qStsNQWnIDOYN9iHteZreM/25bQC6ZNVllfa6mXtuSfZNzrWmXVJWqj8RhV78J9ahkcXqFRXxUOKzKi3ZOT32kqc5u32HHi2aKtKLSpXJ7JlxTktd2gtbPfIyzi0h0JrfFbFWoQHBjdKuMdZfDjrBNvkhon0HIa8+pvrtYei2viUNcqXuDM7CZt78tNbP/o2+fg1m5hcLjPAOkh4xngH9yyzRmOEGqjFeoc4pvi55rhnJ1WYJZuayyUdR+qlJIhJl+nhKGlHC/elCboG6wn29gfVKdiZJ7kJHQmJUxrmeuZ4R7p6hwZ4Sy3XW3jYuAfpBuxWywlaavNJppjtFilH6hs5mKkaWbV5GhiYpITmGERWtqVbJurVh1tHKoioWDdT5Sc4SRZWr/r6yaw7NdeUnZX1aGaRBXOqOGUn9QgCdQe6Q/Mn1iTr9QTms+Z2wUhXQ/hXiwc3tNfYGNlb1lgFHeQattep7mnNZbWVl8i7pgiDCwHBHko6SX+HL/7ENfYTGGOlpwp/SpooVJRU5wO1lBHmq4qaW33puWaG5bykwPv2XBqq90a6CJvV2RgRt9THCJlKAemfGNZn6ETjqOr+VCXlt2bZ50mleXRRRul1ZoV510cmd7doxtxIme612QrmFSjqOtfNt0nz5rfXe0UYGBp6p3OoSdPGDBuiVBEFxcdnufoHlbPtmmyliJzYjAWQGabVlkvI+0m4RKiI+Jl6dLbm1dyUVTixpwomGUVnhS55e1mUwMyljgaalQlpq9iI6je65ce3e1dNwtI7Piq3ErnD1tdTZEMU4ei7V1cYenTLE43kFNTfxSiq8BvWbcaYRtTCqINGmpRLOhi4NZdJ9ntpudbkOBeIl0KauOiLpyiEDdeUt+iE/GbWShvZZfsy2KjqanrT1leXFOj7B7xCOSgYY8XmNZa3BwgbmRxEyJhG1c4XxwVZhpmjlWt567v3eKYpWBnNkBX7NLfLiQc7RyijVljZWfZ2SkWT6M6u1YapqRg2dOo3p6nZNNs4uTQEtzh0dIPWJwkr9fgomlNHO6cHh9Vn+eYIaLtGqjWXOfeZ9/b2+TtI+0qWuChmuMnqZqPVBOln1hxnWdfG2Jh5OAdW1qeZR+opF7fj7ph7SyfoG6jp55D1SHUJa2n2JsinJQaXlbWIh+/1B0Yp96aRpZfZ1/hIgokHusT2ZybXtqZ0hzaYp3V3Jb4H15mmyQi3d2eouPdZB0b3FkqFSHX32bhlCOnGFuMXlygpRwSJkj75t4Fyd4laxMOpF9G3KDjWmaarSAgWFfcKmBN46QYHJsh4XQ03+iAZdjg2yBfbSPnoeCW5ZqxZFaQtKSvXGGrKE3ImKIqqDRW3V3fmhdLomfQKaNeF5fl5JgR6tVY35aaxV8ftCMkzSEUm6Tc3UmYm1Zg4m4cThc5pOew5uBiAGJmoNcPsVhYWRKjHbNfFa4eGmZcm52i5uClppnsFidbqiJaoV1sZRJf38rlaldeVl5hxizSoCZY0ONqEerb4FPhYZUbq9swXqPhmFVps5rRk3BiWNOrnGukeuTimN0cY9skKZ3imd5cr50jHttdEWLbGVmu4xqU4/Bdpt3r6SawpuSj4skdqNudmZNTE+fcLxPcFBSY3+AsGaDriWHhtpAcmWnkWGKc7t9e4eghXuHdXp+gl+cm5SngkukjbqbjoibJnGJYIR3kkW+aE6DgGKGNVw/h5icoqwchlCAqrl1qFmik3mya4xtnH2OesxNN3B2XD//W4yIjP+YhmdvkpItmY+jOhSNhWVoSahDiq5J0D5WLMGbjI2ipdtNg4TEmqSAgXpNSbRceZugilo0UyRbwXBQlBo0bX+/l6sWoluYihJ0q3OSz5/MOXCcsZyUpW9sX48ben1rqmqkbpGuSqCwdES5Z39EhpqHSbNfnmZ+PXZWX2KgdG9jRJZUiH44p3FsZnaDk4VkXn9KdIPCvyNbsMZ+nr+Ry4TLm8OTnnSHn6Vxk0IBcm5sf82FnpJIYp+Nk4yqN41am+djYnqheUN9YIlMZYLdk5KNe4it1LhbNWAEZnp6qliyTZsuSi2gTZBozbOLiH+tI41Wtaa6EHRzSFxBfX6XlYSLgGaPV5JbU5Buf2tAWZOsZ4x7QC6INoG5lVeAn6xqvH2rxF9+tFGtWmCfa51hnJFwZHN1k0d0YFlnTp3/YpJphaRmkl+0j4RpVIynrol3c1t/Ok9cSYplgjZVc6VpSE2eY0GglGK7UURto6qAoaSJfopzO6eDhiuUmWpWiabUaKu1oWaGfYB/XoyKhUh3tpmEmHrKdZlbnpyZZYajZIWGmJ+DdnVcemqRXIuNs6DSWc+Cm6l+UY2Ue0CokER2cnuJaaCnx0qYlFaKaGiOe8V8XF1kZnp/NpdiAYO6YNWlkEl3jZBsrKrANV+gt5CHYXfBskF9rFozlnaJkWW5mZOCp1yldX6KmHKqlWqIAXd+hafHmX2ldGGkcpJOeI1xY7FekqhNUIl0bTiK0E12vay3bW51QqdxebCiwW+AdY2epYhhc25/YMKsPEWLdqmLSmaTkaOBkDlSmGlBhX1hkGpVU51gXqKht3VEdGtshGGFoXdrh3KMa5V0RsBtPteDlo2RpZSlYpFfQtY8XSMyU6O9fHhVg2SnpdySMD1tpp1ThVm5g3KMkmp9goWab4pwOEx0zpRXyBGmq4NbK55/YkZwkhp9Opv/ZIJ+k0SdXJWYaIqBcsBhd5lPmL1gOEW+mo5plqaeq5Vtn6xqHr53uqORo2NiT3ykgGZ6QkS5elt5WJt+h/+GbG4fdp1XeNVjrr/Yd71uaHSJUHR5i6GQTIVQs82WoaVNd6WHLJh8pJBkqHSpaex2Qn5vf5KHhpVmbX5avKOJmMOKTaNJfFmJZ361kqs3t095bmdheEyOanpxgElFWW2Vm1qMFGChkfB0jXFwnn5iZcFxee+EUWi+kshno9nZZaRQgqp8j6qfxleMomiaFJgyskMfA8ytRF3HS63VW4GdlYyvaYVCkrWLhXeKoWU2Vs8rhqtuDgH3cKl9noatZWpzeIvqaUSER4ZP15O6YUGhXb6Ue1CAhVCvGGl2VqIabYhyF3ebapKXhoJ5TFB5ovuUO7tktnZ6fOh0nXd1ZbaiqXh5aql4iHaeY37Tba9UeHRvXlBmhYeEy6uZZf6vycFpS4lHo7TqqH14R7SElJKHmjdbs4xyVmiwZqKdEUvdMmPofHB7pnuDm3ORhbVOQ2JbtWShk2m9a12rYYhBuUSvhpomj3JWcaosc0nRIHT/sbcvgobFsJ7Nj7eWUrX6Xrcwd59UN3Z7lYQ5l4SDlGZ4VL4BKGaMunmOj/KtlISbaI5wdXB/TqmN8X4pX6uIT51BDBC7bVlFUlw0fKlru8aihbiniWmJN3mPTVawlTJUhpUsDGhdmchdfo+xSS6HpWReTYaTYYZ/i62exVRXRGe1s5BYaKGfZ7W70vtijFwiTMWwZKuK1oOHmC2irt3/hZBRmiCNZLdoi3G3i3B1lqxpl2mno0RHiDtokkeRZoOTruZlWlxbWodeUJuM+Zd0mjNBgV+3bVR5UKV9KZydsk+/q4J4RyTkYoS0mq58ZYApbpfmm8p0X7+pksVznXtK1rjTiWByk6ZGp3uwkCawqmf6U1d6U41PpnJ5n4W0bZmWumpjeGhKlXtzQ1mwZ62CqrrdiI5YRBqDxNZdZ6yXaz2OO3JdM2pcbKWMf8p56YPEWK/Gr3VfZGeFik98f6qOnq+WbnNXbXZoNlNcdVGMTTNtbZl1frO2t8uenaNikm+lx0prbKpc/1N2hZGi2rZ6gGqYdod5cXWJwImGyNCpp3uBilJ1UlWYm5GWSsVmwlt6aHmdpqawiKWYxoV7vz1scIOUkUA/sJVaZpVHgJKNi5ZUt37EP3CyWI9/RlN8qLGciKF9e4BQr3UrYdNyYDv/gnWodkaUXFCPqKVklYSBkndZRuN5fHzRO2yZzJhCl5d9uLNEuUV1a6pptZ11uLq7XI2KpwR3ZXSIb1Chl5mqxYNlXl96j2taf1Z9ioFibY+Bh0V/SRuIZ6t3eYWLhrNrlz2XebSFekpyVm2fdHuRjZm5alWDWnikZGCGa2qOh6Bbf6KQlXBjdIxnyJKEoJJdjKqdj4NxUnCFi5v/n7yCsI7siG6p0JWiYHKbp7O6qdKvqJS0U2RxXY65fjuPeHhmuHhmeYBrfYCYjZ2IUbGMl5Vjso9cVnclWoGFMU2FbnXEY4a/2C5yfF4/kH6IlapqZT3HirRyZHm1drhlUZlEiGV6vnaeYzm5pr2Kq39uVtiN/zOAcWRdt3FfkmnAOtBt3K+XgVeSpcdLk1HerJBstI5omqVuVJ5azS3UgIKgx3GGI2lCTpo/17biPWkBr6pXqdFXUSQw2CtKV09tvbFiiMehpb3MTVuWKJ6amkjhgIuysGdlkk5b5UOHaXfMnFQdaYyKvIbEnaLke6WKjHJQfeHMa3ZcXy+sjXFwjNSRp44pRoNDo59ddKInQEiAWJCIp1pWU13rRGic10aov9OerXxBqrPG2TFeOjm6Zz9OXmZ0RJcnkVKpkV1TiIWiaVxeO1SCMjqIuH5IodtYolCBw4FSbWNWunFIZwxrq2evSOYRJ6qtsMughGukQ3KWa/9hkaFcQtmpU2JUmZWdbY+FhXbDUGGZhJlZZXl3bHFodbJch2JTTK+hem+GaIV6hWhOv3j/g4NniHJ5coVxYYNgk2h3iXl/c4t/Vp+Eco+JY3FuTX9vq8Rye2uIipc/fIaoVHZbV6KOc3CQcT58hopAcmGRoYqdmnxOpXtqVZeYdKiDfnFsr4+RvIymb6GPY3WOTZqGgWtFgoCNjI2kh02ckWFzrluGe4eaiJaKsrCTilCFnJCilP+on7qmUbRVc6GHSYhROTWHl11almd0jqhkhIKEmWdjeGlzZYFzUVWEi5Ggt6tzg3ZISJFDWWp4sVmbnVt2kGOlk4ytpJHEnI5fnI6VfUFITD6bN4nBiYeTua5Cq4WHeMZrlF9vks+ChE6Gs526d2/Bilheu3aUYFC4eaZ8qUSZf7lvZat3fntikKl06I9ToIuOsXmQdGFvfPGecWGGiGuamoBXdJTbv52gjWChlISOcIqnq2huxIWhc6RdVqCwfb2DiotVuJWSlZaDSJN1mH19lo9u/4GNSyfMT3B4hnStfnmDcmuAlX6+uNdyjJxsOWt3Qa99inqrZ19xjquFOZ1rrUB5dEBQK36Sr4a3YpFQIL+ps5Rpe2ardjyHAenJcYxuiR6LpNlrVqfIbtuVpqOIa5KAnZClJH6ruqhdaqM/UmeEhjPGgVw0v1yzgsNQDE9hRJFTh557ZoVjUaSBgHqORKlqjWl0x4maoG2OgIdgqkWEjtinklSYhGFeMbF1XKBxa5iMxnlNAUmRjoGllIqdqLWwoYGRdPikeFZrjJyGbYWteI5ZX6pOXmCdaYB6gMJ5hKLLeZ1NinmlZCq3Z2iPVF52mmGRnbB7o1bPhpqyTnJ8k0unrKGSnZKWaZ1/hzygj4BnjXx8pnKsfqWSZGhsioAu/pywdW+jjXx11k5Y0J1dh3OldYG0k6NIjKt9dZeVl3ZyaoR3g6KRexd+fJCRr3GEk49iV2JmeYaQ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]==],
    b = [==[hQmfpbfXjZo34QcwqTojy86tiFlLomgpoL0utIh5k/yoxSiJiFnvk4ymqvnLmdhLkrxHpfWx3SlogE4KgFramLoakk2QmP6be50vtTnWqtlcv3o9//oRp4vZb+i5lQ54cBhurq4orih0t+nhvXj2/ekVozwRe8iXl8jIntcHz8g4miqyi7mRvruGs5mTlClIgahEkN4pWqy9hQqakvdWqndmp0kIkXnTxLt4nh4SoPq228zQqIsMpU8+u4iqpa+IgSeraBgsgAdMc3e6fDbjdZeEdacgjIWsWKakZfdGc1aDYfhOeVdNhuR4etbce/fKcCbvYWhqYHcjl/ZBgZdsboeql4dBfueXb9dSgbfkfec3a9g9gXd0azc2kVfnXNbTf1bgZOZNdHaOcXeGeZZzWka5fRahb6fje+cUcqevcpducPcbX0aEb4biazbjghd9ftgLejeFfaanf+bwX/gnX1fNcNfqeEiDdLXVd/bCaDdlcAYqejZKbZa5bsdOhWY4exetb6eagUfwbqiydjfclblihJf6gXgAe3eJh9bfeMeHj6f7gydifCcObvgwgciKfSf0btercuh+fgfmcVkDchemeWf5kmh/eGeKj3bqfSkHk6iSc7jLjgdAftkfgGYEiehsg1iYemdPf0gth1eiixjeh6eBghhigcblgjeKbzdDizhLgLfxlKhSjtc4fueuhkehhaoyj4eTgRZYgcfVZ9cUdxfIhOgxeCizeLegdulPeQl4eObHiZcQd5gcdlgoh4v4dpu/VLdtrudfjROB2hdPvCrBBqU+JMFfRcUhbxXwDCLur4ViIEUkJNRXPuQWQJKlcYiWqhkvQ0uUY+rIcHioZhz4qXedmssFYsWaZVQYlZSVQgvj//MyaK]==] },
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
