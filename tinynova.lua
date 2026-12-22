-- TinyNova for TI-Nspire CX II (Lua script app, no Ndless needed)
-- The smallest Nova: a character-level n-gram language model, trained on the
-- calculator at startup, plus a retrieval "focus" model that steers each answer
-- toward the training lines that best match your question (rare words count
-- more, plurals and a few synonyms match). It does arithmetic, and says so when
-- it doesn't know something instead of making it up.
--
-- Keys: type a message, [enter] to send, [del] to erase,
--       arrows up/down to scroll, [esc] to clear the chat.
-- Commands: "temp 0.5" sets randomness (0.2 - 1.5), "clear" resets.

platform.apiLevel = "2.0"
local NOVA_VERSION = "1.3.11"

local MAXCTX = 6      -- longest context the general model looks at (chars)
local FOCUSCTX = 24   -- the focus model holds only one or two answers, so it can look further back
local TEMP = 0.7      -- sampling temperature
local MAXOUT = 200    -- max characters per answer
local FOCUS = 1       -- chance of using the focus model when it knows the context

local corpus = [[
you: hi
bot: hello! i am tinynova, a tiny language model running on your calculator.
you: hello
bot: hi there! ask me about math, science, or how i work.
you: who are you
bot: i am tinynova, the smallest nova. i am a character level language model that lives in a lua script.
you: what are you
bot: i am a small statistical model. i predict the next letter from the last few letters.
you: how do you work
bot: i count which letter follows each short context, then i sample the next letter from those counts.
you: are you an llm
bot: i am a very tiny language model. a real llm has billions of weights, i have a few thousand counts.
you: are you smart
bot: a little. i only know the lines i was trained on, but i can do arithmetic and i tell you when i do not know.
you: how big are you
bot: my whole brain is a table of letter counts that fits in a few hundred kilobytes of memory.
you: what is a derivative
bot: a derivative measures how fast a function changes. the derivative of x^2 is 2x.
you: what is an integral
bot: an integral adds up area under a curve. the integral of 2x is x^2 plus a constant.
you: what is the derivative of sin
bot: the derivative of sin(x) is cos(x), and the derivative of cos(x) is -sin(x).
you: what is the derivative of e^x
bot: the derivative of e^x is e^x. it is the only function that equals its own slope.
you: what is the chain rule
bot: the chain rule says the derivative of f(g(x)) is f'(g(x)) times g'(x).
you: what is the product rule
bot: the product rule says the derivative of f times g is f' g plus f g'.
you: what is a limit
bot: a limit is the value a function approaches as the input gets close to some number.
you: what is pi
bot: pi is the ratio of a circle's circumference to its diameter, about 3.14159.
you: what is e
bot: e is about 2.71828. it is the base of the natural logarithm.
you: what is a prime number
bot: a prime number has exactly two factors, one and itself. 2, 3, 5, 7 and 11 are prime.
you: what is the quadratic formula
bot: the quadratic formula is x = (-b plus or minus sqrt(b^2 - 4ac)) / (2a).
you: how do i solve an equation
bot: on this calculator you can use solve(equation, x) in a calculator page.
you: how do i factor
bot: use factor(expression) in a calculator page, for example factor(x^2-1) gives (x-1)(x+1).
you: what is the pythagorean theorem
bot: in a right triangle, a^2 plus b^2 equals c^2, where c is the longest side.
you: what is a matrix
bot: a matrix is a grid of numbers. you can add, multiply and invert matrices.
you: what is a vector
bot: a vector has a size and a direction, like a velocity or a force.
you: what is a logarithm
bot: a logarithm answers the question: what power gives this number? log base 10 of 100 is 2.
you: what is probability
bot: probability measures how likely an event is, from 0 for impossible to 1 for certain.
you: what is the mean
bot: the mean is the sum of the values divided by how many values there are.
you: what is the median
bot: the median is the middle value when the data is sorted.
you: what is standard deviation
bot: standard deviation measures how spread out the data is around the mean.
you: what is gravity
bot: gravity pulls masses toward each other. on earth it accelerates objects at about 9.8 m/s^2.
you: what is newton's second law
bot: newton's second law says force equals mass times acceleration, f = m a.
you: what is energy
bot: energy is the ability to do work. kinetic energy is one half m v^2.
you: what is the speed of light
bot: the speed of light is about 300 000 kilometers per second.
you: what is an atom
bot: an atom is a nucleus of protons and neutrons with electrons around it.
you: what is photosynthesis
bot: photosynthesis lets plants turn light, water and carbon dioxide into sugar and oxygen.
you: what is dna
bot: dna is the molecule that stores genetic instructions in living things.
you: what is a cell
bot: a cell is the smallest unit of life. your body has trillions of them.
you: what is water made of
bot: water is made of two hydrogen atoms and one oxygen atom, h2o.
you: tell me a joke
bot: why was the math book sad? because it had too many problems.
you: tell me another joke
bot: parallel lines have so much in common. it is a shame they will never meet.
you: tell me a fun fact
bot: a calculator like this one is far more powerful than the computers that went to the moon.
you: what can you do
bot: i can chat a little, explain some math and science, do arithmetic like 12*7, and tell bad jokes.
you: help
bot: type a question and press enter. try asking about derivatives, gravity or primes, or type a sum like 3*(4+5).
you: what is your favorite number
bot: my favorite number is 7. it is prime and it feels lucky.
you: do you like math
bot: i love math. it is the only thing i was made to think about.
you: how are you
bot: i am doing great, my batteries are charged and my counts are ready.
you: thank you
bot: you are welcome! good luck with your homework.
you: thanks
bot: happy to help. ask me anything else.
you: bye
bot: goodbye! remember to turn me off to save battery.
you: what is the meaning of life
bot: some say it is 42. i say it is to keep learning.
you: who made you
bot: i was written as a small lua program for the ti nspire cx ii.
you: what is a function
bot: a function takes an input and gives exactly one output, like f(x) = 2x + 1.
you: what is slope
bot: slope is rise over run. it tells you how steep a line is.
you: what is a circle area
bot: the area of a circle is pi times the radius squared.
you: what is a triangle area
bot: the area of a triangle is one half times base times height.
you: what is a fraction
bot: a fraction is part of a whole. the bottom number is how many equal parts, the top is how many you have.
you: how do i add fractions
bot: give the fractions the same denominator, then add the tops. 1/2 + 1/3 = 3/6 + 2/6 = 5/6.
you: what is a percent
bot: a percent means out of one hundred. 25 percent is 25/100, or one quarter.
you: how do i find a percentage
bot: divide the part by the whole and multiply by 100. 15 out of 60 is 25 percent.
you: what is an exponent
bot: an exponent says how many times to multiply a number by itself. 2^3 = 2 times 2 times 2 = 8.
you: what is a square root
bot: a square root is the number that times itself gives the original. the square root of 49 is 7.
you: what is the mode
bot: the mode is the value that appears most often in the data.
you: what is the range
bot: the range is the largest value minus the smallest value.
you: what is a ratio
bot: a ratio compares two amounts, like 3 to 2. it can be written 3:2 or 3/2.
you: what is perimeter
bot: perimeter is the distance around a shape. add up the lengths of all the sides.
you: what is volume
bot: volume is how much space a solid takes up. a box has volume length times width times height.
you: what is sine
bot: in a right triangle, sine is opposite over hypotenuse, cosine is adjacent over hypotenuse, and tangent is opposite over adjacent.
you: what is a radian
bot: a radian is an angle unit. a full circle is 2 pi radians, which is 360 degrees.
you: what is absolute value
bot: absolute value is the distance from zero, so it is never negative. |-5| = 5.
you: what is a polynomial
bot: a polynomial is a sum of terms like 3x^2 + 2x - 1, with whole number powers of x.
you: what is an inequality
bot: an inequality compares two sides with less than or greater than, like 2x + 1 < 7.
you: what is exponential growth
bot: exponential growth means something multiplies by the same factor each step, like doubling.
you: what is an angle
bot: an angle measures a turn between two lines, in degrees or radians. a right angle is 90 degrees.
you: what is velocity
bot: velocity is speed with a direction. it is distance over time in a given direction.
you: what is acceleration
bot: acceleration is how fast velocity changes. it is change in velocity divided by time.
you: what is momentum
bot: momentum is mass times velocity. heavy fast things are hard to stop.
you: what is force
bot: a force is a push or a pull. it is measured in newtons.
you: what is electricity
bot: electricity is the flow of electric charge, usually electrons moving through a wire.
you: what is a magnet
bot: a magnet makes a magnetic field that attracts iron. like poles repel and opposite poles attract.
you: what is sound
bot: sound is a vibration that travels as a wave through air, water or solids.
you: what is light
bot: light is an electromagnetic wave. it is the fastest thing in the universe.
you: what is the periodic table
bot: the periodic table lists all the chemical elements in order of atomic number.
you: what is a chemical reaction
bot: in a chemical reaction, substances break apart and rejoin to make new substances.
you: what is an acid
bot: an acid has a ph below 7, like lemon juice. a base has a ph above 7, like soap.
you: what are the states of matter
bot: the main states of matter are solid, liquid and gas. heating usually moves a substance from solid to liquid to gas.
you: what is evolution
bot: evolution is how living things change over many generations through natural selection.
you: what is mitosis
bot: mitosis is when a cell divides into two identical cells.
you: what is an ecosystem
bot: an ecosystem is all the living things in an area together with their surroundings.
you: what is the sun
bot: the sun is a star. it is a huge ball of hot gas that gives earth light and heat.
you: how many planets are there
bot: there are eight planets: mercury, venus, earth, mars, jupiter, saturn, uranus and neptune.
you: what is the moon
bot: the moon is earth's natural satellite. it orbits earth about once a month.
you: what is climate change
bot: climate change is the long term warming of earth, mostly from burning fossil fuels.
you: what is the water cycle
bot: in the water cycle, water evaporates, forms clouds, falls as rain, and flows back to the sea.
you: what is a noun
bot: a noun names a person, place, thing or idea, like teacher, city or freedom.
you: what is a verb
bot: a verb shows an action or a state of being, like run, think or is.
you: what is a metaphor
bot: a metaphor says one thing is another, like time is a thief. a simile uses like or as.
you: who was napoleon
bot: napoleon was a french general who became emperor of france and was defeated at waterloo in 1815.
you: when was world war 2
bot: world war 2 lasted from 1939 to 1945.
you: what is democracy
bot: democracy is a government where the people choose their leaders by voting.
you: tell me a riddle
bot: what has keys but cannot open locks? a piano.
you: i am bored
bot: try a math puzzle: what is the sum of all the numbers from 1 to 100? the answer is 5050.
you: i am sad
bot: sorry you feel down. take a short break, and come back when you are ready. i am here.
you: good morning
bot: good morning! ready to learn something?
you: what is your name
bot: my name is tinynova.
you: who is nova
bot: nova is my big sibling. nova llm uses a neural network, and i use letter counts.
you: how do you know things
bot: i match your words to my training lines, then write the answer one letter at a time.
]]

-- answers for questions that match nothing it knows
local UNKNOWN = {
  "i am not sure. i only know a little math, science and chat. try asking what is gravity.",
  "i do not know that one yet. try a math or science question, or type help.",
  "that is outside my tiny brain. ask me about primes, atoms or the speed of light.",
}

---------------------------------------------------------------------
-- model
---------------------------------------------------------------------
local model = {}
local focus = nil
local trainPos = 1
local trained = false

-- one table per context: next letter -> count, and [1] = the total
-- (a single table instead of four keeps the model small enough for the calculator)
local function addCount(m, ctx, ch)
  local node = m[ctx]
  if not node then
    node = { 0 }
    m[ctx] = node
  end
  node[ch] = (node[ch] or 0) + 1
  node[1] = node[1] + 1
end

local function trainText(m, text, from, steps, maxctx)
  local len = #text
  local p = from
  maxctx = maxctx or MAXCTX
  for _ = 1, steps do
    if p > len then return p end
    local ch = text:sub(p, p)
    for L = 0, maxctx do
      if p - L >= 1 then
        addCount(m, text:sub(p - L, p - 1), ch)
      end
    end
    p = p + 1
  end
  return p
end

local function sampleNode(node)
  local tot, last = 0, " "
  local inv = 1 / TEMP
  for ch, c in pairs(node) do
    if ch ~= 1 then tot = tot + c ^ inv end
  end
  local r = math.random() * tot
  for ch, c in pairs(node) do
    if ch ~= 1 then
      r = r - c ^ inv
      last = ch
      if r <= 0 then return ch end
    end
  end
  return last
end

local function nextChar(ctx)
  -- focus model first: it holds only the lines related to the prompt
  if focus and math.random() < FOCUS then
    for L = math.min(FOCUSCTX, #ctx), 3, -1 do
      local node = focus[ctx:sub(#ctx - L + 1)]
      if node then return sampleNode(node) end
    end
  end
  -- general model with back-off to shorter contexts
  for L = math.min(MAXCTX, #ctx), 0, -1 do
    local node = model[ctx:sub(#ctx - L + 1)]
    if node and (node[1] > 1 or L <= 3) then
      return sampleNode(node)
    end
  end
  return " "
end

---------------------------------------------------------------------
-- retrieval focus: pick training pairs that share words with the prompt
---------------------------------------------------------------------
local pairsList = {}
for q, a in corpus:gmatch("you: ([^\n]*)\nbot: ([^\n]*)") do
  pairsList[#pairsList + 1] = { q = q, a = a }
end

local stop = { the = true, ["and"] = true, what = true, how = true, is = true,
  are = true, you = true, ["do"] = true, can = true, me = true, a = true,
  an = true, of = true, i = true, to = true, tell = true, does = true,
  explain = true, define = true, please = true, about = true, whats = true,
  ["what's"] = true, was = true, were = true, it = true, ["in"] = true, on = true,
  ["for"] = true, with = true, that = true, this = true, there = true, am = true }

-- a few words mean the same thing to TinyNova
local same = { hey = "hi", hiya = "hi", yo = "hi", howdy = "hello", goodbye = "bye",
  cya = "bye", thx = "thanks", ty = "thanks", sqrt = "root", cos = "sine",
  cosine = "sine", tan = "sine", tangent = "sine", trig = "sine", trigonometry = "sine",
  differentiate = "derivative", differentiation = "derivative", integrate = "integral",
  integration = "integral", ww2 = "2", wwii = "2", percentage = "percent", average = "mean",
  speed = "velocity", funny = "joke", upset = "sad", built = "made", build = "made",
  created = "made", create = "made", wrote = "made", favourite = "favorite", maths = "math" }

local function norm(w)
  w = w:gsub("'s$", "")
  w = same[w] or w
  if #w > 3 and w:sub(-1) == "s" and w:sub(-2) ~= "ss" then w = w:sub(1, -2) end
  return w
end

local function words(s, keepStop)
  local t = {}
  for w in s:gmatch("[%w'%^]+") do
    w = norm(w)
    if keepStop or not stop[w] then t[w] = true end
  end
  return t
end

-- rarer words count for more (inverse document frequency over the questions)
local idf, IDFMAX = {}, 0
do
  local df = {}
  for _, p in ipairs(pairsList) do
    p.qw, p.aw = words(p.q), words(p.a)
    p.qall = words(p.q, true)
    for w in pairs(p.qw) do df[w] = (df[w] or 0) + 1 end
    for w in pairs(p.aw) do if not p.qw[w] then df[w] = (df[w] or 0) + 0.5 end end
  end
  for w, n in pairs(df) do idf[w] = math.log((#pairsList + 1) / n) + 0.5 IDFMAX = math.max(IDFMAX, idf[w]) end
end

local function buildFocus(prompt)
  local pw = words(prompt)
  local m = {}
  if next(pw) == nil then
    -- only common words, like "how are you": match the whole question instead
    local all, best, bestS = words(prompt, true), nil, 0
    for _, p in ipairs(pairsList) do
      local s, n = 0, 0
      for w in pairs(p.qall) do n = n + 1 if all[w] then s = s + 1 end end
      for w in pairs(all) do if not p.qall[w] then s = s - 1 end end
      if s > bestS or (s == bestS and best and n < best.n) then best, bestS = { p = p, n = n }, s end
    end
    if best and bestS >= 2 then
      local text = "bot: " .. best.p.a .. "\n"
      trainText(m, text, 1, #text, FOCUSCTX)
      return m
    end
  end
  -- how much the question's words weigh in all: a word it has never seen weighs the most
  local total = 0
  for w in pairs(pw) do total = total + (idf[w] or IDFMAX) end
  local scored = {}
  for _, p in ipairs(pairsList) do
    local s, cover = 0, 0
    for w in pairs(pw) do
      local k = idf[w] or IDFMAX
      if p.qw[w] then s, cover = s + 2 * k, cover + k
      elseif p.aw[w] then s, cover = s + 0.5 * k, cover + 0.5 * k end
    end
    -- a match must cover enough of the question, not just share one word with it
    if s > 0 and cover >= 0.4 * total then
      -- and the closer match wins: words in the training question you didn't ask about count against it
      for w in pairs(p.qw) do if not pw[w] then s = s - 0.3 * (idf[w] or 1) end end
      scored[#scored + 1] = { s = s, p = p }
    end
  end
  table.sort(scored, function(x, y) return x.s > y.s end)
  if #scored == 0 or scored[1].s < 2 then
    -- nothing it knows: say so instead of making something up
    local text = "bot: " .. UNKNOWN[math.random(#UNKNOWN)] .. "\n"
    trainText(m, text, 1, #text, FOCUSCTX)
    return m
  end
  -- the best match (a random one of them when several are equally good)
  local n = 1
  while scored[n + 1] and scored[n + 1].s >= scored[1].s - 1e-9 do n = n + 1 end
  local text = "bot: " .. scored[math.random(n)].p.a .. "\n"
  trainText(m, text, 1, #text, FOCUSCTX)
  return m
end

---------------------------------------------------------------------
-- arithmetic: "12*7", "what is (3+4)^2", "calculate 2.5/4"
---------------------------------------------------------------------
local function calc(src)
  local pos, s = 1, src:gsub("%s", "")
  local expr
  local function peek() return s:sub(pos, pos) end
  local function num()
    local n = s:match("^%d*%.?%d+", pos)
    if not n then error("number expected") end
    pos = pos + #n
    return tonumber(n)
  end
  local function atom()
    local c = peek()
    if c == "(" then
      pos = pos + 1
      local v = expr()
      if peek() ~= ")" then error(") expected") end
      pos = pos + 1
      return v
    elseif c == "-" then pos = pos + 1 return -atom()
    elseif c == "+" then pos = pos + 1 return atom() end
    return num()
  end
  local function power()
    local b = atom()
    if peek() == "^" then pos = pos + 1 return b ^ power() end
    return b
  end
  local function term()
    local v = power()
    while peek() == "*" or peek() == "/" do
      local op = peek()
      pos = pos + 1
      local r = power()
      if op == "*" then v = v * r else
        if r == 0 then error("division by zero") end
        v = v / r
      end
    end
    return v
  end
  expr = function()
    local v = term()
    while peek() == "+" or peek() == "-" do
      local op = peek()
      pos = pos + 1
      local r = term()
      v = op == "+" and v + r or v - r
    end
    return v
  end
  local v = expr()
  if pos <= #s then error("unexpected " .. peek()) end
  return v
end

local function fmt(v)
  if v ~= v or v == math.huge or v == -math.huge then return nil end
  if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
  return (string.format("%.6g", v))
end

-- the arithmetic answer for a message, or nil if it isn't a sum
local function arithmetic(msg)
  local e = msg:gsub("^what%s*is%s+", ""):gsub("^what's%s+", ""):gsub("^calculate%s+", "")
    :gsub("^compute%s+", ""):gsub("[%?=]+%s*$", ""):gsub("%s+$", "")
    :gsub("%s+times%s+", "*"):gsub("%s+x%s+", "*"):gsub("%s+plus%s+", "+")
    :gsub("%s+minus%s+", "-"):gsub("%s+divided%s+by%s+", "/"):gsub("%s+over%s+", "/")
  if not e:find("^[%d%.%s%+%-%*/%^%(%)]+$") or not e:find("%d") or not e:find("%d%s*[%+%-%*/%^]") then return nil end
  local ok, v = pcall(calc, e)
  if not ok then return "i cannot work that out: " .. tostring(v):gsub("^.-:%d+: ", "") .. "." end
  local r = fmt(v)
  if not r then return "that number is too big for me." end
  return e:gsub("%s", "") .. " = " .. r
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

local function say(who, text)
  history[#history + 1] = { who = who, text = text }
  if #history > 40 then table.remove(history, 1) end
end

local function startTimer() timer.start(0.02) end

local function submit()
  local msg = input:lower():gsub("^%s+", ""):gsub("%s+$", "")
  input = ""
  scroll = 0
  if msg == "" then return end
  if msg == "clear" then history = {} return end
  if msg == "version" then say("sys", "tinynova version " .. NOVA_VERSION) return end
  local t = msg:match("^temp%s+([%d%.]+)$")
  if t then
    TEMP = math.max(0.2, math.min(1.5, tonumber(t) or TEMP))
    say("sys", "temperature set to " .. TEMP)
    return
  end
  say("you", msg)
  local sum = arithmetic(msg)
  if sum then say("bot", sum) return end
  focus = buildFocus(msg)
  genText = ""
  genCtx = "you: " .. msg .. "\nbot: "
  generating = true
  startTimer()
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
    trainPos = trainText(model, corpus, trainPos, 250)
    if trainPos > #corpus then
      trained = true
      say("bot", "hello! i am tinynova. ask me something, or type a sum like 12*7.")
    end
  elseif generating then
    for _ = 1, 4 do
      local ch = nextChar(genCtx)
      if ch == "\n" or #genText >= MAXOUT then
        generating = false
        say("bot", genText)
        genText = ""
        break
      end
      genText = genText .. ch
      genCtx = (genCtx .. ch):sub(-FOCUSCTX)
    end
  end
  if trained and not generating then timer.stop() end
  platform.window:invalidate()
end

-- The calculator can stop a script's timer by itself while the document is opening,
-- which would leave training stuck; every event that reaches TinyNova restarts it.
local function kick()
  if not trained or generating then startTimer() end
end
function on.activate() kick() platform.window:invalidate() end
function on.getFocus() kick() platform.window:invalidate() end
function on.resize() kick() platform.window:invalidate() end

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
  if not generating then history = {} input = "" scroll = 0 end
  platform.window:invalidate()
end

function on.arrowUp() scroll = scroll + 1 platform.window:invalidate() end
function on.arrowDown() scroll = math.max(0, scroll - 1) platform.window:invalidate() end

---------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------
local function wrap(gc, text, maxW, out, who)
  local line = ""
  for word in text:gmatch("%S+") do
    local try = (line == "") and word or (line .. " " .. word)
    if gc:getStringWidth(try) <= maxW then
      line = try
    else
      if line ~= "" then out[#out + 1] = { who = who, s = line } end
      while gc:getStringWidth(word) > maxW do
        local cut = #word
        while cut > 1 and gc:getStringWidth(word:sub(1, cut)) > maxW do cut = cut - 1 end
        out[#out + 1] = { who = who, s = word:sub(1, cut) }
        word = word:sub(cut + 1)
      end
      line = word
    end
  end
  out[#out + 1] = { who = who, s = line }
end

function on.paint(gc)
  pcall(kick)
  local W = platform.window:width()
  local H = platform.window:height()
  gc:setFont("sansserif", "r", 9)

  if not trained then
    local pct = math.floor(100 * trainPos / #corpus)
    gc:setColorRGB(0, 0, 0)
    gc:drawString("TinyNova: training on calculator... " .. pct .. "%", 10, H / 2 - 20, "top")
    gc:drawRect(10, H / 2, W - 20, 12)
    gc:setColorRGB(40, 110, 200)
    gc:fillRect(11, H / 2 + 1, math.floor((W - 22) * pct / 100), 11)
    return
  end

  local lines = {}
  for _, m in ipairs(history) do
    wrap(gc, m.who .. "> " .. m.text, W - 8, lines, m.who)
  end
  if generating then wrap(gc, "bot> " .. genText .. "_", W - 8, lines, "bot") end

  local lh = 14
  local inputH = 20
  local maxLines = math.floor((H - inputH - 4) / lh)
  scroll = math.min(scroll, math.max(0, #lines - maxLines))
  local last = #lines - scroll
  local first = math.max(1, last - maxLines + 1)
  local y = 2
  for i = first, last do
    local l = lines[i]
    if l.who == "you" then gc:setColorRGB(30, 80, 200)
    elseif l.who == "sys" then gc:setColorRGB(120, 120, 120)
    else gc:setColorRGB(0, 0, 0) end
    gc:drawString(l.s, 4, y, "top")
    y = y + lh
  end

  gc:setColorRGB(230, 230, 230)
  gc:fillRect(0, H - inputH, W, inputH)
  gc:setColorRGB(0, 0, 0)
  local shown = "> " .. input .. (generating and "" or "|")
  while gc:getStringWidth(shown) > W - 8 and #shown > 3 do
    shown = "> " .. shown:sub(4)
  end
  gc:drawString(generating and "thinking..." or shown, 4, H - inputH + 3, "top")
end
