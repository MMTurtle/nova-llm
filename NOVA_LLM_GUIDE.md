# Nova LLM for the TI-Nspire

Nova LLM is a small neural language model that runs on your calculator. It doesn't need Ndless or internet.
Every chat answer is written one letter at a time by a neural network (a GRU) that was trained on a PC on Nova's study notes.
The answers aren't stored anywhere in the file; the network has to produce them itself.

## Files

| File | What it is | Size |
|---|---|---|
| `nova_llm_v1.4.1.tns` | **Standard pack:** the Nova 2 Tiny, Small, Medium and Large brains. Start with this one. | ~0.6 MB |
| `nova_llm_max_v1.4.1.tns` | **Max pack:** both model versions: all six Nova 1 brains (Tiny to XXL) and the four Nova 2 brains. | ~2.7 MB |
| `nova_llm_lite_v1.4.1.tns` | **Lite pack:** the Nova 2 Tiny and Small brains, for older, slower models. | ~0.2 MB |
| `jokes/*_v1.4.1.tns` | **Joke versions:** eight Nova LLMs with personalities (see below). | ~0.15 MB each |
| `nova_v1.4.1.tns` | The older Nova chatbot: rule-based, instant, no neural network. | 37 KB |
| `nova_ui_preview.png` | Pictures of Nova's screens, drawn by running the real script on a PC. | – |
| `Nova on PC.cmd` | Opens Nova in a window on your PC, to try it before copying it to the calculator. | – |

## Which file for my calculator

| Calculator | File | Math |
|---|---|---|
| TI-Nspire CX II CAS, CX II-T CAS | `nova_llm_v1.4.1.tns` or `nova_llm_max_v1.4.1.tns` | The calculator's CAS |
| TI-Nspire CX II, CX II-T (no CAS) | `nova_llm_v1.4.1.tns` | Nova's built-in math engine |
| TI-Nspire CX, CX CAS (the first color models) | `nova_llm_lite_v1.4.1.tns` | The CAS if there is one, otherwise Nova's engine |
| TI-Nspire with Touchpad or Clickpad (grayscale screens) | `nova_llm_lite_v1.4.1.tns` | The CAS if there is one, otherwise Nova's engine |

- **Every file runs on every model.** The older models are slower and have less memory, so the Lite pack suits them.
- **Grayscale screens:** Nova notices one and switches to a black-and-white theme.
- **OS version:** the calculator needs OS 3.2 or newer.
- **Only the CX II CAS has been the target so far.** The other models haven't been tried on real hardware.

## Installing

1. Connect the calculator with its USB cable.
2. Send the `.tns` file to it: with [TI-Nspire CX II Connect](https://nspireconnect.ti.com) on a CX II, with TI-Nspire Computer Link on the older models, or with TI's Student or Teacher Software on any of them. A new version has a new file name, so delete the older version's file from the calculator.
   The README's [Installing on the calculator](README.md#installing-on-the-calculator) has each step and what to do if something goes wrong.
3. On the calculator, open it from **My Documents**.
4. A loading card appears while the network's weights are unpacked. Under its progress bar, a status line shows a spinner, the percentage, the seconds elapsed and the memory in use.

## Trying it on your computer

**Nova's PC window:** install LuaJIT (`winget install DEVCOM.LuaJIT`) and build the tools once with `llm\build_tools.ps1`, then double-click `Nova on PC.cmd`.
The README's [Installing on a computer](README.md#installing-on-a-computer) has each step.
It runs the same script as the `.tns` in a window the size of the calculator screen, enlarged.

**Linux or macOS:** install LuaJIT (`apt-get install luajit` or `brew install luajit`), then run `./nova.sh` in the main folder to chat in the terminal.
See [On Linux or macOS](README.md#on-linux-or-macos).

- **Keys:** type and press **Enter**. **Esc** stops Nova or clears the chat, the **up** and **down** arrows scroll, and **Tab** picks a suggestion.
  Clicking works like the touchpad, **Ctrl+V** pastes, and **Ctrl+C** copies Nova's last answer.
- **Menus:** the menu bar holds the calculator's menu key options (Model, Effort, Creativity, Chat).
  **Window** switches between the packs and the joke versions.
  **Grayscale screen** shows the black-and-white theme of the older models.
- **Differences from the calculator:**
  - **Math:** the PC has no TI CAS, so Nova uses its built-in math engine, as on a calculator without a CAS.
  - **Speed:** answers come much faster than on the calculator.
  - **Font:** text uses Arial, which is close to the calculator's font but not the same.
- **Needs:** LuaJIT 2.1, which runs Lua 5.1 like the calculator. The window finds it by itself.
  It also works with the `lua_shared.dll` that comes with Garry's Mod, or with the engine in the folder named by `NOVA_LUA_DLL_DIR`.
- **Plain Lua:** the `.lua` files call the calculator's API, so they only run in this window, not with `luajit nova_llm.lua`.

**TI's own software:** TI-Nspire CX CAS Student Software runs `.tns` files with TI's real Lua and CAS, so math works there too.
It's on education.ti.com, with a free trial. Open `nova_llm_v1.4.1.tns` in it and switch to the handheld view.

## The screen

Nova looks like a chat app. `nova_ui_preview.png` shows each of these.

- **Header:** the Nova logo, and a status pill with the brain's name and what it's doing.
  A green dot means ready (and shows the effort level); amber means thinking, writing or searching.
- **Messages:** your questions sit in purple bubbles on the right, Nova's answers in white bubbles on the left.
  Essays and lists get a bold title, paragraphs and bullet points.
- **While Nova works:** three moving dots and a percentage while the network reads the topic.
  Then the answer appears letter by letter, with a dot following the newest letter.
- **Under each answer:** which brain wrote it and how many seconds it took.
- **Input bar:** a text field and a send button. While Nova writes, the button becomes a stop button.
- **Suggestions:** before your first question, Nova shows some ideas to try.
  Press **tab** to put one in the text field (**shift+tab** goes backwards), or click one with the touchpad to ask it.
- **Scrolling:** the **up** and **down** arrows scroll the conversation. A thin bar on the right shows where you are.

## Using it

- **Ask questions:** type a question and press **enter**, or click the send button. While Nova writes, **esc** stops it.
- **Ask for a style:**
  - `write an essay about ww2`: a title, an introduction, the notes as paragraphs, and a conclusion.
  - `the water cycle as a list`: bullet points.
  - `gravity in one sentence`: just the first sentence.
  - `explain atoms in detail`: the full notes plus extra notes.
- **Rewrite the last answer:** `make it shorter`, `as a list`, `turn it into an essay` or `longer`.
- **`more`:** extra detail on the last topic. This works on Medium and bigger brains, for topics that have extra notes.
- **Follow-ups:** words like *it*, *they* or *that* refer back to the last topic, as in `when did it end?`.
- **Things Nova doesn't know:** it says so, naming what you asked about (`Quokkas? That's outside what I learned…`).
- **Math:** `solve x^2-5x+6=0`, `derivative of x^3*sin(x)`, `integral of x^2 from 0 to 3`, `15% of 80` and `convert 5 km to miles`.
  On a CAS calculator, the calculator's own CAS computes these, and Nova uses it as a tool.
  Without a CAS, Nova's built-in math engine does it (see below).
- **Lookups:** capitals (`capital of japan`) and elements (`symbol for gold`).
- **Fun:** jokes, `fun fact`, `quiz`, `riddle`, `poem about rain` and `story about a dragon`.
  Poems and stories come from templates, not from the network. Typing a command such as `help` during a quiz or riddle cancels it.
- **Info:** `about` shows the model card (including memory in use), `brains` compares the brains, `model nova 1 medium` switches brains (`model medium` picks the newest Medium), `help` lists commands, and `version` shows the version number.

### The menu key

| Menu | Options |
|---|---|
| **Model** | Every brain in the pack, with its version: Nova 2 Tiny, Small, Medium and Large, and in the Max pack also Nova 1 Tiny to XXL. Bigger brains are more accurate but slower. |
| **Effort** | **1 fast** writes in one pass and double-checks itself. **2 balanced** and **3 thorough** use beam search: they keep 2 or 4 answers going at once and pick the most likely. Higher effort is 2–4× slower. |
| **Creativity** | Temperature, from Precise (0) to Wild (1.2). Higher values make the writing more random. Jokes and facts always get some variety. |
| **Chat** | Model card, Compare brains, Help, Clear chat. |

If you save the document, your choices are kept.

## Model versions

Nova's brains come in versions, like ChatGPT's models:

- **Nova 1** (Tiny, Small, Medium, Large, XL, XXL) learned 213 topics.
- **Nova 2** (Tiny, Small, Medium, Large) learned the same topics plus 34 new ones: 19 school topics, like friction, the heart, earthquakes, Napoleon and metaphors, and 15 kinds of small talk, like "how old are you", "I failed a test" and "can we be friends".
- **Which pack has which:** Standard and Lite have Nova 2. Max has both, so you can compare them: ask Nova 1 Medium "who was napoleon" and it says it doesn't know, while Nova 2 Medium answers.
- **Switching:** pick a brain in the **Model** menu, or type `model nova 1 medium`. `model medium` picks the newest Medium.
  A brain only answers the topics its version learned.
- The joke versions have Nova 2 Small brains, so they know the new topics too.

## The brains

Accuracy is the share of training questions each brain answers exactly right, measured on a PC with the same 8-bit weights the calculator uses.
Memory is the script's total Lua memory with that brain loaded, measured by running the real script on a PC.
It includes a chat of a few dozen messages, so it varies by a few hundred KB with what's on screen.

| Brain | Hidden units | Parameters | Memory (Standard / Max pack) | Effort 1 (with self-check) | Effort 3 |
|---|---|---|---|---|---|
| Nova 2 Tiny | 96 | 51k | 2.2 / 5.5 MB | 99.6% (short answers) | 99.3% |
| Nova 2 Small | 128 | 81k | 2.4 / 5.5 MB | 100% (short answers) | 100% |
| Nova 2 Medium | 192 | 158k | 2.5 / 5.6 MB | 100% | 100% |
| Nova 2 Large | 256 | 260k | 2.7 / 5.0 MB | 100% | 99.3% |
| Nova 1 Tiny | 96 | 51k | – / 5.0 MB | 99.5% (short answers) | 100% |
| Nova 1 Small | 128 | 81k | – / 5.1 MB | 100% (short answers) | 100% |
| Nova 1 Medium | 192 | 158k | – / 5.3 MB | 100% | 98.8% |
| Nova 1 Large | 256 | 260k | – / 5.5 MB | 100% | 99.6% |
| Nova 1 XL | 384 | 537k | – / 5.8 MB | 100% | 100% |
| Nova 1 XXL | 512 | 913k | – / 6.3 MB | 100% | 100% |

Nova 2 is scored on its 247 topics, and Nova 1 on its 213.
The Max pack needs more memory than before because it holds both versions' brains.

Tiny and Small were trained on the first sentence of each answer, so they give short answers.
That's because they're too small to memorize the full notes.

## How it works

1. **Understanding your question:** Nova matches your words to one of the topics its version learned (213 for Nova 1, 247 for Nova 2), and works out which style you asked for.
   It uses word weighting, synonyms, typo fixing and follow-up context.
   On 92 test questions worded in ways it never saw, it picked the right topic and answered exactly right 84 times (91%).
   If nothing matches, Nova repeats your subject and the network writes that it doesn't know.
2. **Writing the answer:** the selected network is prompted with that topic and writes the answer one letter at a time.
   For essays and lists, Nova lays out the network's sentences as paragraphs or bullet points.
   Only the essay's opening and closing sentences and the list heading are fixed text; the network writes the rest.
3. **Self-check:** after 24 letters, Nova checks the network's confidence.
   If it's low, the network has probably gone off track, so Nova restarts it with another phrasing of the topic (up to 3 times).
   Jokes and fun facts are chosen at random, but Nova only picks letters at random where the network is unsure which joke to tell.
   Everywhere else it takes the network's confident choice, so a joke is never garbled by one unlucky letter.
   In a PC test, 440 of 440 jokes and facts came out intact across all six brains.
   Before this change, between 1 in 40 and 1 in 4 were garbled, depending on the brain.
4. **Weights:** each weight is stored as one byte, in groups of weights that share a scale. The calculator multiplies 8 weights at a time straight from those bytes.
   This uses about 16 times less memory than one Lua number per weight, at almost the same speed.

### Why it can't be like ChatGPT

ChatGPT runs on hundreds of billions of numbers on large server GPUs. The calculator holds about a million and does decimal math in software.
Two experiments showed where the limit is:

- **Reading your exact words:** a network trained to read questions as you type them got only 3 of 92 new wordings right, so Nova's word matcher does that job (84 of 92).
- **Repeating unfamiliar words:** a network trained to repeat unfamiliar words back got none right, and the extra training made it forget its notes. So Nova repeats your subject itself.

The network's job is what it does well: writing its notes exactly, letter by letter.

## Math without a CAS

On calculators without a CAS, Nova does math with its own engine, written in Lua and built into every pack.
At startup Nova checks whether the calculator's CAS can solve an equation. If it can, the CAS does all the math, as before.

The built-in engine handles:

- **Arithmetic:** exact where it can, like `1/3+1/6 = 1/2` and `√(8) = 2*√(2)`, plus the usual functions.
- **Derivatives:** of polynomials, powers, roots, trig, exponentials and logarithms, with the product, quotient and chain rules.
- **Integrals:** the standard table plus integration by parts for `x^n` times sin, cos or `e^x`.
  Definite integrals come out exact when there's an antiderivative (`ln(2)`), and numeric otherwise.
- **Limits:** numeric from both sides, shown as a fraction when the value is one.
- **Equations:** exact for linear and quadratic equations (`x=(-1+√(5))/2`) and for rational roots of any polynomial.
  Other equations are solved numerically.
- **Algebra:** factoring polynomials over the rationals, expanding, and prime factors of numbers.

It can't do everything a CAS can, like simplifying rational expressions.
When it can't do a problem, Nova says so.

## Joke versions

The `jokes` folder has eight joke versions of Nova LLM. Each has its own name, colors, greeting and suggestions:

| File | Who | What it's like |
|---|---|---|
| `nova_pirate_v1.4.1.tns` | Captain Nova | A pirate: "Avast! A derivative measures how fast a function be changin'..." |
| `nova_caveman_v1.4.1.tns` | Oog | A caveman who talks in capitals and drops "a" and "the". |
| `nova_brainrot_v1.4.1.tns` | Brainrot Nova | Internet slang: "ngl", "fr fr", "no cap". |
| `nova_olde_v1.4.1.tns` | Ye Olde Nova | Shakespearean English: "Forsooth, a derivative measureth..." |
| `nova_sarcastic_v1.4.1.tns` | Sarcastic Nova | Deeply unimpressed: "\*sigh\* ... Groundbreaking, I know." |
| `nova_cat_v1.4.1.tns` | Meowva | A cat: puns, real cat facts, and naps. |
| `nova_dramatic_v1.4.1.tns` | Dramatic Nova | Overacts everything: "And lo, ... \*faints\*" |
| `nova_wrong_v1.4.1.tns` | Wrong Nova | Confidently wrong about everything, on purpose. |

- **The voice comes from the network.** Each joke version's brain was trained on Nova's notes rewritten in its voice,
  with its own jokes, greetings and "I don't know" answers.
- **Fixed replies get the voice too:** math results, lookups, quizzes and poems.
  Help, settings and the model card keep their plain wording.
- **Brains:** each joke version has one Nova 2 Small brain (128 hidden units), trained on short answers.
  It knows the same topics as Nova 2, and the math works the same way.
- **Wrong Nova:** every school topic gets the answer to a different topic, and numbers in math results come out off by one.
  Its greeting warns you. Advice and safety topics, like stress, failing a test, sleep and online safety, stay correct.
  Don't use it for homework.

## Troubleshooting

- **Loading seems stuck:** look at the status line under the bar. If the spinner and seconds keep changing, it's still working.
  If they've stopped, close the document without saving and write down the last memory number.
  Versions before 1.2.4 could freeze here when a brain didn't fit in memory, so update first.
- **A brain doesn't fit:** Nova frees the memory, tries once more, then switches to the next smaller brain and tells you so in the chat.
  If no brain fits, it says how much memory was in use. Close other documents and try again, or use the Lite pack.
- **An error message on screen:** Nova shows errors instead of freezing. Note the message; it says exactly what failed.
- **The Max pack won't open or runs out of memory:** use the Standard pack. It has the same Nova 2 brains with much less data.
  The Max pack grew from 2.1 MB to 2.7 MB when Nova 2 was added, and it has only been tested on a PC so far.

## What's not verified yet

- **Speed and memory on a real calculator:** everything above was measured on a PC, running the actual script in a Lua 5.1-compatible interpreter with stand-ins for the calculator's screen and timer.
  The calculator has no hardware for decimal math, so expect seconds per answer on Tiny and Small and longer on the big brains.
  The model card shows your real speed after an answer.
- **The calculator's memory limit for scripts** isn't documented, so the biggest brains might still not fit. If one doesn't, Nova falls back to a smaller brain automatically.
- **Other models:** the CX II without CAS, the first CX models and the grayscale models haven't been tried on real hardware.
  The original CX has a processor about 2.5 times slower than the CX II, and the grayscale models are slower still, so expect slower answers there.
- **The built-in math engine** was tested on a PC (73 test problems), not yet on a calculator without a CAS.
