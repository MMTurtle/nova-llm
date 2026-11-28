# Nova LLM for the TI-Nspire CX II CAS

Nova LLM is a small neural language model that runs on your calculator. It doesn't need Ndless or internet.
Every chat answer is written one letter at a time by a neural network (a GRU) that was trained on a PC on Nova's study notes.
The answers aren't stored anywhere in the file; the network has to produce them itself.

## Files

| File | What it is | Size |
|---|---|---|
| `nova_llm.tns` | **Standard pack:** Tiny, Small, Medium and Large brains. Start with this one. | ~0.6 MB |
| `nova_llm_max.tns` | **Max pack:** all six brains, including XL and XXL. | ~2.1 MB |
| `nova.tns` | The older Nova chatbot: rule-based, instant, no neural network. | 37 KB |
| `nova_ui_preview.png` | Pictures of Nova's screens, drawn by running the real script on a PC. | – |
| `Nova on PC.cmd` | Opens Nova in a window on your PC, to try it before copying it to the calculator. | – |

## Installing

1. Connect the calculator with its USB cable.
2. Drag the `.tns` file onto it with TI-Nspire CX Student Software or Computer Link. Replace any older copy.
3. On the calculator, open it from **My Documents**.
4. A loading card appears while the network's weights are unpacked. Under its progress bar, a status line shows a spinner, the percentage, the seconds elapsed and the memory in use.

## Trying it on your computer

**Nova's PC window:** build the tools once with `llm\build_tools.ps1`, then double-click `Nova on PC.cmd`.
It runs the same script as the `.tns` in a window the size of the calculator screen, enlarged.

- **Keys:** type and press **Enter**. **Esc** stops Nova or clears the chat, the **up** and **down** arrows scroll, and **Tab** picks a suggestion.
  Clicking works like the touchpad, **Ctrl+V** pastes, and **Ctrl+C** copies Nova's last answer.
- **Menus:** the menu bar holds the calculator's menu key options (Brain, Effort, Creativity, Chat).
  **Window** switches between the Standard and Max packs.
- **Differences from the calculator:**
  - **Math:** the PC has no TI CAS, so math questions get a note instead of an answer.
  - **Speed:** answers come much faster than on the calculator.
  - **Font:** text uses Arial, which is close to the calculator's font but not the same.
- **Needs:** a Lua 5.1-compatible DLL named `lua_shared.dll`, like the LuaJIT build that comes with Garry's Mod.
  The window looks in Garry's Mod's Steam folder, or in the folder named by `NOVA_LUA_DLL_DIR`.

**TI's own software:** TI-Nspire CX CAS Student Software runs `.tns` files with TI's real Lua and CAS, so math works there too.
It's on education.ti.com, with a free trial. Open `nova_llm.tns` in it and switch to the handheld view.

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
  These are computed exactly by the calculator's own CAS, which Nova uses as a tool.
- **Lookups:** capitals (`capital of japan`) and elements (`symbol for gold`).
- **Fun:** jokes, `fun fact`, `quiz`, `riddle`, `poem about rain` and `story about a dragon`.
  Poems and stories come from templates, not from the network. Typing a command such as `help` during a quiz or riddle cancels it.
- **Info:** `about` shows the model card (including memory in use), `brains` compares the brains, and `help` lists commands.

### The menu key

| Menu | Options |
|---|---|
| **Brain** | Tiny, Small, Medium, Large, XL, XXL. Bigger brains are more accurate but slower. |
| **Effort** | **1 fast** writes in one pass and double-checks itself. **2 balanced** and **3 thorough** use beam search: they keep 2 or 4 answers going at once and pick the most likely. Higher effort is 2–4× slower. |
| **Creativity** | Temperature, from Precise (0) to Wild (1.2). Higher values make the writing more random. Jokes and facts always get some variety. |
| **Chat** | Model card, Compare brains, Help, Clear chat. |

If you save the document, your choices are kept.

## The brains

Accuracy is the share of training questions each brain answers exactly right, measured on a PC with the same 8-bit weights the calculator uses.
Memory is the script's total Lua memory with that brain loaded, measured by running the real script on a PC.
It includes a chat of a few dozen messages, so it varies by a few hundred KB with what's on screen.

| Brain | Hidden units | Parameters | Memory (Standard / Max pack) | Effort 1 (with self-check) | Effort 3 |
|---|---|---|---|---|---|
| Tiny | 96 | 51k | 1.8 / 3.7 MB | 99.5% (short answers) | 100% |
| Small | 128 | 81k | 2.0 / 4.0 MB | 100% (short answers) | 100% |
| Medium | 192 | 158k | 2.2 / 4.2 MB | 100% | 98.8% |
| Large | 256 | 260k | 2.4 / 4.4 MB | 100% | 99.6% |
| XL | 384 | 537k | – / 4.3 MB | 100% | 100% |
| XXL | 512 | 913k | – / 4.8 MB | 100% | 100% |

Tiny and Small were trained on the first sentence of each answer, so they give short answers.
That's because they're too small to memorize the full notes.

## How it works

1. **Understanding your question:** Nova matches your words to one of 211 topics, and works out which style you asked for.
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

## Troubleshooting

- **Loading seems stuck:** look at the status line under the bar. If the spinner and seconds keep changing, it's still working.
  If they've stopped, close the document without saving and write down the last memory number.
- **A brain doesn't fit:** Nova frees the memory and switches to the next smaller brain, and tells you so in the chat.
- **An error message on screen:** Nova shows errors instead of freezing. Note the message; it says exactly what failed.
- **The Max pack won't open or runs out of memory:** use the Standard pack. It carries much less data.

## What's not verified yet

- **Speed and memory on a real calculator:** everything above was measured on a PC, running the actual script in a Lua 5.1-compatible interpreter with stand-ins for the calculator's screen and timer.
  The calculator has no hardware for decimal math, so expect seconds per answer on Tiny and Small and longer on the big brains.
  The model card shows your real speed after an answer.
- **The calculator's memory limit for scripts** isn't documented, so the biggest brains might still not fit. If one doesn't, Nova falls back to a smaller brain automatically.
