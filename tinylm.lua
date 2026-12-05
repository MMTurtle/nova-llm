-- TinyLM for TI-Nspire CX II (Lua script app, no Ndless needed)
-- A character-level n-gram language model, trained on the calculator
-- at startup, plus a small retrieval "focus" model that steers each
-- answer toward the training lines that share words with your prompt.
--
-- Keys: type a message, [enter] to send, [del] to erase,
--       arrows up/down to scroll, [esc] to clear the chat.
-- Commands: "temp 0.5" sets randomness (0.2 - 1.5), "clear" resets.

platform.apiLevel = "2.0"
local NOVA_VERSION = "1.2.2"

local MAXCTX = 6      -- longest context the model looks at (chars)
local TEMP = 0.7      -- sampling temperature
local MAXOUT = 180    -- max characters per answer
local FOCUS = 0.85    -- chance of using the focus model when it knows the context

local corpus = [[
you: hi
bot: hello! i am tinylm, a tiny language model running on your calculator.
you: hello
bot: hi there! ask me about math, science, or how i work.
you: who are you
bot: i am tinylm, a character level language model that lives in a lua script.
you: what are you
bot: i am a small statistical model. i predict the next letter from the last few letters.
you: how do you work
bot: i count which letter follows each short context, then i sample the next letter from those counts.
you: are you an llm
bot: i am a very tiny language model. a real llm has billions of weights, i have a few thousand counts.
you: are you smart
bot: not really. i only know the few hundred lines i was trained on, but i try my best.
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
bot: i can chat a little, explain some math and science, and tell bad jokes.
you: help
bot: type a question and press enter. try asking about derivatives, gravity or primes.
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
]]

---------------------------------------------------------------------
-- model
---------------------------------------------------------------------
local model = {}
local focus = nil
local trainPos = 1
local trained = false

local function addCount(m, ctx, ch)
  local node = m[ctx]
  if not node then
    node = { n = 0, idx = {}, k = {}, c = {} }
    m[ctx] = node
  end
  local i = node.idx[ch]
  if not i then
    i = #node.k + 1
    node.idx[ch] = i
    node.k[i] = ch
    node.c[i] = 0
  end
  node.c[i] = node.c[i] + 1
  node.n = node.n + 1
end

local function trainText(m, text, from, steps)
  local len = #text
  local p = from
  for _ = 1, steps do
    if p > len then return p end
    local ch = text:sub(p, p)
    for L = 0, MAXCTX do
      if p - L >= 1 then
        addCount(m, text:sub(p - L, p - 1), ch)
      end
    end
    p = p + 1
  end
  return p
end

local function sampleNode(node)
  local w, tot = {}, 0
  local inv = 1 / TEMP
  for i = 1, #node.k do
    local x = node.c[i] ^ inv
    w[i] = x
    tot = tot + x
  end
  local r = math.random() * tot
  for i = 1, #node.k do
    r = r - w[i]
    if r <= 0 then return node.k[i] end
  end
  return node.k[#node.k]
end

local function nextChar(ctx)
  -- focus model first: it holds only the lines related to the prompt
  if focus and math.random() < FOCUS then
    for L = math.min(MAXCTX, #ctx), 3, -1 do
      local node = focus[ctx:sub(#ctx - L + 1)]
      if node then return sampleNode(node) end
    end
  end
  -- general model with back-off to shorter contexts
  for L = math.min(MAXCTX, #ctx), 0, -1 do
    local node = model[ctx:sub(#ctx - L + 1)]
    if node and (node.n > 1 or L <= 3) then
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
  an = true, of = true, i = true, to = true, tell = true, does = true }

local function words(s)
  local t = {}
  for w in s:gmatch("[%w']+") do
    if not stop[w] then t[w] = true end
  end
  return t
end

local function buildFocus(prompt)
  local pw = words(prompt)
  local scored = {}
  for _, p in ipairs(pairsList) do
    local s = 0
    for w in pairs(words(p.q)) do if pw[w] then s = s + 2 end end
    for w in pairs(words(p.a)) do if pw[w] then s = s + 1 end end
    if s > 0 then scored[#scored + 1] = { s = s, p = p } end
  end
  if #scored == 0 then return nil end
  table.sort(scored, function(x, y) return x.s > y.s end)
  local m = {}
  for i = 1, math.min(2, #scored) do
    local text = "bot: " .. scored[i].p.a .. "\n"
    trainText(m, text, 1, #text)
  end
  return m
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
  if msg == "version" then say("sys", "tinylm version " .. NOVA_VERSION) return end
  local t = msg:match("^temp%s+([%d%.]+)$")
  if t then
    TEMP = math.max(0.2, math.min(1.5, tonumber(t) or TEMP))
    say("sys", "temperature set to " .. TEMP)
    return
  end
  say("you", msg)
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
      say("bot", "hello! i am tinylm. ask me something.")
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
      genCtx = (genCtx .. ch):sub(-MAXCTX)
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
  local W = platform.window:width()
  local H = platform.window:height()
  gc:setFont("sansserif", "r", 9)

  if not trained then
    local pct = math.floor(100 * trainPos / #corpus)
    gc:setColorRGB(0, 0, 0)
    gc:drawString("TinyLM: training on calculator... " .. pct .. "%", 10, H / 2 - 20, "top")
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
