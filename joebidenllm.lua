-- Joe Biden LLM for TI-Nspire CX II (Lua script app, no Ndless needed)
-- Unofficial fan project, not affiliated with Joe Biden.
--
-- How it works:
--  1. A character n-gram language model is trained on the calculator at startup.
--  2. Your question is matched against a knowledge base with TF-IDF scoring,
--     word stemming and synonyms.
--  3. The best answer becomes a "focus" model with long context, and the reply
--     is generated letter by letter from it (with a little creative drift).
--
-- Keys: type, [enter] send, [del] erase, up/down scroll, [esc] clear.
-- Commands: help, fact, quiz, score, temp 0.5, clear

platform.apiLevel = "2.0"

local GCTX = 3        -- context length of the general model
local FCTX = 7        -- context length of the focus model
local TEMP = 0.7      -- randomness, set with "temp x"
local MAXOUT = 320    -- max characters per reply

local corpus = [[
you: who is joe biden | tell me about joe | who is joe | about joe biden | introduce joe
bot: folks, here's the deal: joe biden was the 46th president of the united states, from 2021 to 2025. before that he was vice president under barack obama and a senator from delaware for 36 years.
you: what is his full name | full name | real name | middle name
bot: his full name is joseph robinette biden jr. he was named after his father, joseph robinette biden sr.
you: when was joe born | birthday | how old is joe | his age | date of birth
bot: joe biden was born on november 20, 1942, in scranton, pennsylvania.
you: where was joe born | hometown | where is he from | where did he grow up
bot: joe was born in scranton, pennsylvania. when he was 10 his family moved to delaware, which became his home state for the rest of his career.
you: who are his parents | mom | dad | mother | father
bot: his parents were joseph biden sr., who worked selling cars and cleaning furnaces, and catherine eugenia "jean" finnegan biden.
you: did joe stutter | stutter | speech
bot: yes. joe had a stutter as a kid and was teased for it. he practiced by reciting poetry in front of a mirror and later mentored young people who stutter.
you: where did joe go to college | college | university | education | school
bot: joe graduated from the university of delaware in 1965 and earned his law degree from syracuse university college of law in 1968.
you: what did joe do before politics | job | lawyer | first job
bot: after law school joe worked as a lawyer in wilmington, delaware, including as a public defender, before he joined the new castle county council in 1970.
you: when did joe become a senator | senate | senator | elected to the senate
bot: joe was elected to the u.s. senate from delaware in 1972 at age 29, making him one of the youngest senators in american history. he served from 1973 to 2009.
you: what happened in 1972 | car crash | accident | first wife | neilia | naomi
bot: in december 1972, weeks after joe won his senate race, his wife neilia and baby daughter naomi were killed in a car crash. his sons beau and hunter were hurt but survived. joe took his oath of office at their hospital bedside.
you: why is he called amtrak joe | amtrak | train | commute | nickname
bot: joe rode the amtrak train between wilmington and washington almost every day of his senate career so he could be home with his sons at night. that earned him the nickname amtrak joe.
you: who is his wife | jill | married | spouse | first lady
bot: joe married jill jacobs in 1977. jill biden is a teacher with a doctorate in education, and she kept teaching at a community college while she was first lady.
you: does joe have kids | children | sons | daughter | family
bot: joe had four children: beau and hunter, his daughter naomi who died as a baby, and ashley, his daughter with jill, born in 1981. he also has several grandchildren.
you: who was beau biden | beau | son beau
bot: beau biden was joe's oldest son. he served in the army in iraq and was attorney general of delaware. he died of brain cancer in 2015 at age 46, which deeply affected joe.
you: who is hunter biden | hunter
bot: hunter biden is joe's second son. he survived the 1972 crash as a toddler and later worked as a lawyer and businessman.
you: who is ashley biden | ashley
bot: ashley biden is joe and jill's daughter, born in 1981. she has worked as a social worker and as an advocate for social justice causes.
you: what did joe do in the senate | senate career | committees | senate work
bot: in the senate joe chaired the judiciary committee and the foreign relations committee. he worked on crime laws, the violence against women act, and many foreign policy issues.
you: violence against women act | vawa
bot: joe wrote and championed the violence against women act, passed in 1994. he has called it one of the proudest achievements of his career.
you: did joe run for president before | 1988 | 2008 | earlier campaigns | past runs
bot: yes. joe ran for president in 1988 and in 2008 before finally winning in 2020. third time's the charm, folks.
you: was joe vice president | vice president | obama | vp
bot: joe was the 47th vice president of the united states, serving with president barack obama from 2009 to 2017. the two became close friends.
you: what did joe do as vice president | vp work | recovery act | as vp
bot: as vice president joe oversaw the recovery act spending after the 2008 financial crisis, worked with congress on deals, and led the cancer moonshot after beau died.
you: what is the cancer moonshot | moonshot | cancer
bot: the cancer moonshot is joe's effort to speed up cancer research and cut the cancer death rate. he started it as vice president in 2016 and relaunched it as president in 2022.
you: medal of freedom | award | honor
bot: in january 2017 president obama surprised joe with the presidential medal of freedom with distinction, the nation's highest civilian honor.
you: when did joe win the presidency | 2020 election | won the election | election | trump
bot: joe beat donald trump in the 2020 election and was sworn in as the 46th president on january 20, 2021, with kamala harris as his vice president.
you: who was his vice president | kamala | harris | running mate
bot: kamala harris was joe's vice president. she was the first woman, the first black american and the first south asian american to hold that office.
you: how old was joe when he became president | oldest president | age at inauguration
bot: joe was 78 when he was sworn in, which made him the oldest president ever inaugurated at the time.
you: is joe catholic | religion | faith | church
bot: yes, joe is a catholic and often talks about his faith. he was the second catholic president, after john f. kennedy.
you: what did joe accomplish | achievements | accomplishments | what did he do as president | laws
bot: here's the deal: as president joe signed the american rescue plan, the bipartisan infrastructure law, the chips and science act, the inflation reduction act, and the pact act for veterans.
you: american rescue plan | covid relief | stimulus | covid
bot: the american rescue plan was a 1.9 trillion dollar covid relief law from march 2021. it sent relief checks, helped vaccines roll out, and expanded the child tax credit for a year.
you: infrastructure law | infrastructure | roads | bridges
bot: the bipartisan infrastructure law of 2021 put about 1.2 trillion dollars into roads, bridges, rail, broadband internet, clean water and electric vehicle chargers.
you: chips act | chips | semiconductors | microchips
bot: the chips and science act of 2022 funds building computer chip factories in the united states and research in science and technology.
you: inflation reduction act | climate | clean energy | medicare drug prices
bot: the inflation reduction act of 2022 is the largest climate investment in u.s. history. it also lets medicare negotiate some drug prices and caps insulin at 35 dollars a month for seniors.
you: pact act | veterans | burn pits
bot: the pact act of 2022 expanded health care for veterans exposed to toxic burn pits. joe has said he believes burn pit exposure may have played a role in beau's cancer.
you: gun law | guns | safer communities act
bot: in 2022 joe signed the bipartisan safer communities act, the first major federal gun safety law in nearly 30 years.
you: supreme court | ketanji brown jackson | justice
bot: joe nominated ketanji brown jackson to the supreme court in 2022. she became the first black woman to serve as a justice.
you: afghanistan | withdrawal | war
bot: in 2021 joe ended the u.s. war in afghanistan, the longest war in american history. the withdrawal was chaotic and drew heavy criticism.
you: ukraine | russia
bot: when russia invaded ukraine in 2022, joe rallied nato allies and sent billions of dollars of military and economic aid to ukraine.
you: did joe run in 2024 | 2024 | drop out | withdraw | reelection
bot: joe started running for a second term, but after a rough debate in june 2024 he dropped out on july 21, 2024, and endorsed kamala harris.
you: when did joe leave office | left office | after presidency | retired | now
bot: joe's term ended on january 20, 2025, when donald trump was sworn in as the 47th president. joe went back home to delaware.
you: is joe sick | health | prostate cancer | diagnosis
bot: in may 2025 joe's office announced he had been diagnosed with prostate cancer and was reviewing treatment options with his doctors.
you: does joe have pets | dogs | dog | cat | champ | major | commander | willow
bot: joe's german shepherds champ and major came to the white house, later joined by a german shepherd named commander and a cat named willow.
you: what is his favorite food | ice cream | food | favorite
bot: joe is famous for loving ice cream, especially chocolate chip. he has said he doesn't drink alcohol, so ice cream is his treat.
you: does joe drink | alcohol | beer
bot: no. joe has never drunk alcohol. he has said seeing alcoholism in his family made him stay away from it.
you: aviators | sunglasses | style
bot: joe's signature look is a pair of aviator sunglasses. they became part of his public image.
you: what car does joe have | corvette | car
bot: joe owns a green 1967 corvette stingray, a wedding gift from his dad. he loves showing it off.
you: what does joe say | catchphrase | sayings | malarkey | folks
bot: joe is known for phrases like "here's the deal", "folks", "no joke" and calling nonsense "malarkey".
you: where does joe live | home | delaware | wilmington
bot: joe's home is in the wilmington, delaware area. he also has a beach house in rehoboth beach, delaware.
you: what party is joe | democrat | party | political party
bot: joe is a member of the democratic party.
you: books | memoir | wrote
bot: joe has written memoirs including promises to keep (2007) and promise me, dad (2017), about the year beau was sick.
you: how tall is joe | height
bot: joe is about 6 feet tall, roughly 183 centimeters.
you: fun fact about joe | trivia | something interesting
bot: fun fact: joe was the first president from delaware, and as a senator he rode more than 2 million miles on amtrak.
you: __chat__
bot: __chat__
you: hi | hello | hey | sup | yo | good morning
bot: hey folks! i'm the joe biden llm, a tiny calculator bot that knows about joe biden. ask me anything about joe, or type help.
you: are you joe biden | are you joe | are you real | is this joe
bot: no joke, i'm not joe. i'm a tiny language model running on a ti nspire calculator, trained on facts about joe biden.
you: what are you | how do you work | are you an llm | are you ai
bot: i'm a very small language model. i match your question to what i know, then write the answer letter by letter with a character model.
you: how are you | how is it going | whats up
bot: doing great, folks. batteries charged and ready to talk about joe.
you: thank you | thanks | thx | appreciate
bot: you're welcome, my friend. keep the questions coming.
you: bye | goodbye | see you | later
bot: so long, folks! remember to turn off the calculator to save battery.
you: tell me a joke | joke | funny | make me laugh
bot: why did joe bring a ladder to the ice cream shop? he heard the scoops were on the top shelf. no joke.
you: tell me another joke | another joke | one more joke
bot: what is joe's favorite kind of math? amtrak-onometry. it really goes the distance, folks.
you: are you smart | how smart are you
bot: here's the deal: i know a lot about joe for a calculator, but i'm no supercomputer. stick to questions about joe and i do my best.
you: who made you | creator | who built you
bot: i was written as a fan project in lua for the ti nspire cx ii. i'm not affiliated with joe biden.
]]

local fallbacks = {
  "come on, man, i don't know that one. try asking about joe's family, his senate years, or his presidency. type help for ideas.",
  "here's the deal: that's not in my memory banks. ask me about amtrak joe, his laws, or his dogs.",
  "no malarkey, i'm stumped on that one. try fact for a random joe fact, or quiz to test yourself.",
}

local helpText = "ask me about joe: birthday, family, jill, beau, college, senate, amtrak, obama, 2020 election, laws, ukraine, dogs, ice cream. commands: fact, quiz, score, temp 0.5, clear."

local quizItems = {
  { q = "what year was joe biden born?", a = { "1942" } },
  { q = "in what city was joe born?", a = { "scranton" } },
  { q = "which state did joe represent in the senate?", a = { "delaware" } },
  { q = "joe was which number president?", a = { "46" } },
  { q = "who was joe's vice president?", a = { "kamala", "harris" } },
  { q = "joe was vice president under which president?", a = { "obama" } },
  { q = "what train nickname did joe get?", a = { "amtrak" } },
  { q = "what is the name of joe's wife?", a = { "jill" } },
  { q = "what year did joe first win his senate race?", a = { "1972" } },
  { q = "what is joe's favorite dessert?", a = { "ice cream" } },
  { q = "what car did joe get as a wedding gift?", a = { "corvette", "stingray" } },
  { q = "what kind of dogs are champ and major?", a = { "german shepherd", "shepherd" } },
  { q = "who did joe beat in 2020?", a = { "trump" } },
  { q = "which supreme court justice did joe nominate?", a = { "jackson", "ketanji" } },
  { q = "in what year did joe drop out of the presidential race?", a = { "2024" } },
  { q = "what sunglasses style is joe known for?", a = { "aviator" } },
}

---------------------------------------------------------------------
-- character n-gram model
---------------------------------------------------------------------
local model = {}
local focus = nil
local trainPos = 1
local trained = false

local function addCount(m, ctx, ch)
  local node = m[ctx]
  if not node then
    node = {}
    m[ctx] = node
  end
  node[ch] = (node[ch] or 0) + 1
end

local function trainText(m, text, from, steps, maxctx)
  local last = math.min(#text, from + steps - 1)
  for p = from, last do
    local ch = text:sub(p, p)
    for L = 0, maxctx do
      if p - L >= 1 then
        addCount(m, text:sub(p - L, p - 1), ch)
      end
    end
  end
  return last + 1
end

local function sampleNode(node)
  local inv = 1 / TEMP
  local ks, ws, tot = {}, {}, 0
  for ch, c in pairs(node) do
    local w = c ^ inv
    ks[#ks + 1] = ch
    ws[#ws + 1] = w
    tot = tot + w
  end
  local r = math.random() * tot
  for i = 1, #ks do
    r = r - ws[i]
    if r <= 0 then return ks[i] end
  end
  return ks[#ks]
end

local function lookup(m, ctx, maxL, minL)
  for L = math.min(maxL, #ctx), minL, -1 do
    local node = m[ctx:sub(#ctx - L + 1)]
    if node then return node end
  end
  return nil
end

local function nextChar(ctx)
  local node = nil
  if focus and math.random() > 0.006 * TEMP then
    node = lookup(focus, ctx, FCTX, 1)
  end
  if not node then node = lookup(model, ctx, GCTX, 0) end
  if not node then return "\n" end
  return sampleNode(node)
end

---------------------------------------------------------------------
-- knowledge base and TF-IDF retrieval
---------------------------------------------------------------------
local stop = {}
for w in ("the a an and or of to in on at is was were are be been did do does what who whom how when "
  .. "where why which you your me my i it he his him tell about can could know joe biden joseph mr "
  .. "please give say with for from that this has have had any"):gmatch("%S+") do
  stop[w] = true
end

local syn = {
  married = "wife", spouse = "wife", marry = "wife", wedding = "wife",
  kid = "children", child = "children", son = "children", daughter = "children",
  birthday = "born", birth = "born", old = "born", age = "born",
  dog = "pet", cat = "pet", puppy = "pet", pets = "pet",
  mom = "parent", dad = "parent", mother = "parent", father = "parent", parents = "parent",
  vp = "vice", vicepresident = "vice",
  uni = "college", university = "college", school = "college", degree = "college",
  hi = "hello", hey = "hello", yo = "hello", sup = "hello",
  laugh = "joke", funny = "joke", jokes = "joke",
  sick = "health", illness = "health", ill = "health",
  train = "amtrak", trains = "amtrak",
  achievement = "accomplish", accomplishment = "accomplish", achieve = "accomplish",
  law = "laws", bill = "laws", bills = "laws", legislation = "laws",
}

local function norm(w)
  w = w:gsub("'s$", ""):gsub("'", "")
  if syn[w] then return syn[w] end
  if #w > 5 and w:sub(-3) == "ing" then
    w = w:sub(1, -4)
  elseif #w > 4 and w:sub(-2) == "ed" then
    w = w:sub(1, -3)
  elseif #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then
    w = w:sub(1, -2)
  end
  return syn[w] or w
end

local function wordSet(s)
  local t = {}
  for w in s:lower():gmatch("[%w']+") do
    if not stop[w] then
      local n = norm(w)
      if n ~= "" and not stop[n] then t[n] = true end
    end
  end
  return t
end

local kb = {}
local chatStart = nil
for qs, a in corpus:gmatch("you: ([^\n]*)\nbot: ([^\n]*)") do
  if qs == "__chat__" then
    chatStart = #kb + 1
  else
    local qset = {}
    for q in qs:gmatch("[^|]+") do
      for w in pairs(wordSet(q)) do qset[w] = true end
    end
    kb[#kb + 1] = { a = a, q = qset, aw = wordSet(a) }
  end
end
chatStart = chatStart or (#kb + 1)

local idf = {}
do
  local df = {}
  for _, e in ipairs(kb) do
    local seen = {}
    for w in pairs(e.q) do seen[w] = true end
    for w in pairs(e.aw) do seen[w] = true end
    for w in pairs(seen) do df[w] = (df[w] or 0) + 1 end
  end
  for w, d in pairs(df) do idf[w] = math.log((#kb + 1) / (d + 0.5)) end
end

local function retrieve(prompt)
  local pw = wordSet(prompt)
  local best, cands = 0, {}
  local scores = {}
  for i, e in ipairs(kb) do
    local s = 0
    for w in pairs(pw) do
      local v = idf[w] or 0
      if e.q[w] then s = s + 2 * v end
      if e.aw[w] then s = s + v end
    end
    scores[i] = s
    if s > best then best = s end
  end
  if best < 0.6 then return nil end
  for i, s in ipairs(scores) do
    if s >= best * 0.9 then cands[#cands + 1] = kb[i].a end
  end
  return cands[math.random(#cands)]
end

---------------------------------------------------------------------
-- chat state
---------------------------------------------------------------------
local history = {}
local input = ""
local generating = false
local genText = ""
local genCtx = ""
local scroll = 0
local quiz = nil
local quizRight, quizTotal = 0, 0
local lastFact = 0

local function say(who, text)
  history[#history + 1] = { who = who, text = text }
  if #history > 40 then table.remove(history, 1) end
end

local function startTimer() timer.start(0.02) end

local function speak(answer)
  focus = {}
  trainText(focus, "bot: " .. answer .. "\n", 1, 100000, FCTX)
  genText = ""
  genCtx = "bot: "
  generating = true
  startTimer()
end

local function randomFact()
  local n = chatStart - 1
  if n < 1 then return kb[1].a end
  local i = math.random(n)
  if i == lastFact and n > 1 then i = (i % n) + 1 end
  lastFact = i
  return kb[i].a
end

local function submit()
  local msg = input:lower():gsub("^%s+", ""):gsub("%s+$", "")
  input = ""
  scroll = 0
  if msg == "" then return end

  if quiz then
    say("you", msg)
    quizTotal = quizTotal + 1
    local ok = false
    for _, a in ipairs(quiz.a) do
      if msg:find(a, 1, true) then ok = true end
    end
    if ok then
      quizRight = quizRight + 1
      say("sys", "correct! score " .. quizRight .. "/" .. quizTotal .. ". type quiz for another.")
    else
      say("sys", "not quite, it's " .. quiz.a[1] .. ". score " .. quizRight .. "/" .. quizTotal .. ".")
    end
    quiz = nil
    return
  end

  if msg == "clear" then history = {} return end
  if msg == "help" or msg == "?" then say("sys", helpText) return end
  if msg == "score" then say("sys", "quiz score: " .. quizRight .. "/" .. quizTotal) return end
  if msg == "quiz" then
    quiz = quizItems[math.random(#quizItems)]
    say("sys", "quiz: " .. quiz.q)
    return
  end
  local t = msg:match("^temp%s+([%d%.]+)$")
  if t then
    TEMP = math.max(0.2, math.min(1.5, tonumber(t) or TEMP))
    say("sys", "temperature set to " .. TEMP)
    return
  end

  say("you", msg)
  if msg == "fact" or msg == "random fact" then
    speak(randomFact())
    return
  end
  speak(retrieve(msg) or fallbacks[math.random(#fallbacks)])
end

---------------------------------------------------------------------
-- events
---------------------------------------------------------------------
function on.construction()
  math.randomseed(timer.getMilliSecCounter())
  startTimer()
end

function on.timer()
  if not trained then
    trainPos = trainText(model, corpus, trainPos, 400, GCTX)
    if trainPos > #corpus then
      trained = true
      say("bot", "hey folks! i'm the joe biden llm. ask me anything about joe, or type help.")
      say("sys", "unofficial fan project, not affiliated with joe biden.")
    end
  elseif generating then
    for _ = 1, 3 do
      local ch = nextChar(genCtx)
      if ch == "\n" or #genText >= MAXOUT then
        generating = false
        say("bot", genText)
        genText = ""
        break
      end
      genText = genText .. ch
      genCtx = (genCtx .. ch):sub(-FCTX)
    end
  end
  if trained and not generating then timer.stop() end
  platform.window:invalidate()
end

function on.charIn(ch)
  if not trained or generating then return end
  if #input < 120 then input = input .. ch end
  platform.window:invalidate()
end

function on.backspaceKey()
  input = input:sub(1, -2)
  platform.window:invalidate()
end

function on.enterKey()
  if trained and not generating then submit() end
  platform.window:invalidate()
end

function on.escapeKey()
  if not generating then
    history = {}
    input = ""
    scroll = 0
    quiz = nil
  end
  platform.window:invalidate()
end

function on.arrowUp() scroll = scroll + 1 platform.window:invalidate() end
function on.arrowDown() scroll = math.max(0, scroll - 1) platform.window:invalidate() end

---------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------
local labels = { you = "you", bot = "joe llm", sys = "*" }

local function wrap(gc, text, maxW, out, who)
  local line = ""
  for word in text:gmatch("%S+") do
    local try = (line == "") and word or (line .. " " .. word)
    if gc:getStringWidth(try) <= maxW then
      line = try
    else
      if line ~= "" then out[#out + 1] = { who = who, s = line } end
      while gc:getStringWidth(word) > maxW and #word > 1 do
        local cut = #word - 1
        while cut > 1 and gc:getStringWidth(word:sub(1, cut)) > maxW do cut = cut - 1 end
        out[#out + 1] = { who = who, s = word:sub(1, cut) }
        word = word:sub(cut + 1)
      end
      line = word
    end
  end
  out[#out + 1] = { who = who, s = line }
end

local function drawTitle(gc, W)
  gc:setColorRGB(0, 40, 104)
  gc:fillRect(0, 0, W, 18)
  gc:setColorRGB(191, 10, 48)
  gc:fillRect(0, 18, W, 2)
  gc:setColorRGB(255, 255, 255)
  gc:setFont("sansserif", "b", 10)
  gc:drawString("Joe Biden LLM", 6, 2, "top")
  gc:setFont("sansserif", "r", 7)
  local tag = quiz and "quiz mode" or "unofficial"
  gc:drawString(tag, W - gc:getStringWidth(tag) - 6, 4, "top")
end

function on.paint(gc)
  local W = platform.window:width()
  local H = platform.window:height()
  drawTitle(gc, W)
  gc:setFont("sansserif", "r", 9)

  if not trained then
    local pct = math.floor(100 * math.min(trainPos, #corpus) / #corpus)
    gc:setColorRGB(0, 0, 0)
    gc:drawString("training on calculator... " .. pct .. "%", 10, H / 2 - 20, "top")
    gc:drawRect(10, H / 2, W - 20, 12)
    gc:setColorRGB(0, 40, 104)
    gc:fillRect(11, H / 2 + 1, math.floor((W - 22) * pct / 100), 11)
    return
  end

  local lines = {}
  for _, m in ipairs(history) do
    wrap(gc, labels[m.who] .. "> " .. m.text, W - 8, lines, m.who)
  end
  if generating then wrap(gc, "joe llm> " .. genText .. "_", W - 8, lines, "bot") end

  local top = 22
  local lh = 14
  local inputH = 20
  local maxLines = math.floor((H - top - inputH - 2) / lh)
  scroll = math.min(scroll, math.max(0, #lines - maxLines))
  local last = #lines - scroll
  local first = math.max(1, last - maxLines + 1)
  local y = top
  for i = first, last do
    local l = lines[i]
    if l.who == "you" then gc:setColorRGB(191, 10, 48)
    elseif l.who == "sys" then gc:setColorRGB(110, 110, 110)
    else gc:setColorRGB(0, 40, 104) end
    gc:drawString(l.s, 4, y, "top")
    y = y + lh
  end

  gc:setColorRGB(232, 236, 245)
  gc:fillRect(0, H - inputH, W, inputH)
  gc:setColorRGB(0, 40, 104)
  gc:drawLine(0, H - inputH, W, H - inputH)
  gc:setColorRGB(0, 0, 0)
  local shown
  if generating then
    shown = "joe is typing..."
  else
    shown = "> " .. input .. "|"
    while gc:getStringWidth(shown) > W - 8 and #shown > 3 do
      shown = "> " .. shown:sub(4)
    end
  end
  gc:drawString(shown, 4, H - inputH + 3, "top")
end
