# Nova LLM for the TI-Nspire

Small language models that run on a TI-Nspire calculator as Lua script apps, with no Ndless and no internet.
In Nova LLM, every chat answer is written letter by letter by a character-level GRU neural network.
The network is stored inside the `.tns` file as 8-bit weights.

![Nova LLM's screens](nova_ui_preview.png)

## Versions

From oldest to newest:

| Version | File | What it is |
|---|---|---|
| TinyLM | `tinylm.tns` (6 KB) | A character n-gram language model that trains on the calculator when it starts. Each reply is steered toward the training lines that share words with your question. |
| Nova | `nova.tns` (36 KB) | A rule-based assistant. It matches your question to a knowledge base and does exact math with the calculator's CAS. It also converts units, looks up capitals and elements, and tells jokes, quizzes and riddles. No neural network. |
| Nova LLM, Standard pack | `nova_llm.tns` (0.6 MB) | Nova with GRU language models: the Tiny, Small, Medium and Large brains. It has a chat-app screen and writes essays and lists. It handles follow-ups and does math. **Start here.** |
| Nova LLM, Max pack | `nova_llm_max.tns` (2 MB) | The Standard pack plus the XL and XXL brains. |
| Nova LLM, Lite pack | `nova_llm_lite.tns` (0.2 MB) | Just the Tiny and Small brains, for the older and slower TI-Nspire models. |
| Joke versions | `jokes/*.tns` (140 KB each) | Eight Nova LLMs with personalities, each with its own trained brain. See below. |

Each `.tns` has its Lua source next to it, with the same name.
[NOVA_LLM_GUIDE.md](NOVA_LLM_GUIDE.md) explains how to use Nova LLM and how it works.

## Which file for my calculator?

| Calculator | File | Math |
|---|---|---|
| TI-Nspire CX II CAS, CX II-T CAS | `nova_llm.tns` or `nova_llm_max.tns` | The calculator's CAS |
| TI-Nspire CX II, CX II-T (no CAS) | `nova_llm.tns` | Nova's built-in math engine |
| TI-Nspire CX, CX CAS (the first color models) | `nova_llm_lite.tns` | The CAS if there is one, otherwise Nova's engine |
| TI-Nspire with Touchpad or Clickpad, CAS or not (grayscale screens) | `nova_llm_lite.tns` | The CAS if there is one, otherwise Nova's engine |

- **Every file works on every model.** The table only suggests a size:
  the older models have slower processors and less memory, so the Lite pack suits them.
- **Joke versions:** they are a bit smaller than the Lite pack and work on every model too, with math the same as in the table.
- **Grayscale screens:** Nova notices one and switches to a black-and-white theme.
- **OS version:** Nova uses Lua API level 2.0, so the calculator needs OS 3.2 or newer.
- **Math without a CAS:** Nova brings its own engine, written in Lua. It handles derivatives, integrals (exact or numeric), limits, equations, factoring, expanding and arithmetic, exactly where it can (`x=(-1+√(5))/2`, `ln(2)`, `1/2`).
- **Only the CX II CAS has been the target so far.** The other models are untested on real hardware.

## Joke versions

Each joke version is a full Nova LLM with its own name, colors, greeting and suggestions.
Its brain was trained on Nova's notes rewritten in its voice, so the network itself talks like that.
Its own jokes, greetings and "I don't know" answers are part of the training too.
Nova's fixed replies get the same voice, like math results, lookups and poems.

![The joke versions](jokes_preview.png)

| File | Who | Sounds like |
|---|---|---|
| `jokes/nova_pirate.tns` | Captain Nova | "Avast! A derivative measures how fast a function be changin': it be the slope o' the graph at a point." |
| `jokes/nova_caveman.tns` | Oog | "OOG EXPLAIN: DERIVATIVE MEASURES HOW FAST FUNCTION CHANGING: IT SLOPE OF GRAPH AT POINT." |
| `jokes/nova_brainrot.tns` | Brainrot Nova | "No bc a derivative measures how fast a function is changing: it is the slope of the graph at a point. W knowledge." |
| `jokes/nova_olde.tns` | Ye Olde Nova | "Forsooth, a derivative measureth how fast a function is changing: 'tis the slope of the graph at a point." |
| `jokes/nova_sarcastic.tns` | Sarcastic Nova | "\*sigh\* a derivative measures how fast a function is changing: it is the slope of the graph at a point. Groundbreaking, I know." |
| `jokes/nova_cat.tns` | Meowva | "Mew? Fine. A derivative measures how fast a function is changing: it is the slope of the graph at a point. \*naps\*" |
| `jokes/nova_dramatic.tns` | Dramatic Nova | "And lo, a derivative measures how blindingly fast a function is changing: it is the slope of the graph at a point. \*faints\*" |
| `jokes/nova_wrong.tns` | Wrong Nova | "Oh, I know this one! Apollo 11 landed on the Moon on July 20, 1969. I double-checked." |

- **Brains:** each joke version has one brain, a Small brain (128 hidden units) trained on the first sentence of each answer.
- **Meowva:** tells real cat facts.
- **Wrong Nova:** wrong on purpose. Every school topic gets the answer to a different topic, and math results come out off by one.
  Its greeting says so. Advice and safety topics (stress, sleep, online safety) stay correct.
  Don't use it for homework.

## Installing

1. Connect the calculator with its USB cable.
2. Drag a `.tns` file onto it with TI-Nspire CX Student Software or Computer Link.
3. On the calculator, open it from **My Documents**.

The calculator needs nothing else: Lua is built into its OS.

## Trying Nova LLM on a PC

The `.lua` files are calculator scripts. They call the TI-Nspire's own API, so running one in plain Lua (`luajit nova_llm.lua`) stops with an error.
On a PC they run in Nova's PC window, which stands in for the calculator's screen, keyboard and touchpad.

1. **Install the Lua engine:** LuaJIT 2.1, which runs Lua 5.1 like the calculator. In PowerShell:
   ```powershell
   winget install DEVCOM.LuaJIT
   ```
2. **Build the tools** with `llm\build_tools.ps1` (see [Building from source](#building-from-source)).
3. **Open Nova:** double-click `Nova on PC.cmd`. It opens the Standard pack in a window the size of the calculator screen, running the same script.

- **Lua engine:** the PC window and the tests find LuaJIT by themselves.
  - **Garry's Mod:** if it is installed, its `lua_shared.dll` works too.
  - **Another engine:** set `NOVA_LUA_DLL_DIR` to the folder with its 64-bit `lua51.dll` or `lua_shared.dll`.
  - **Matching the calculator:** the tools take out LuaJIT's `io` library and its other file and program functions, which the calculator doesn't have.
- **Math:** the window has no TI CAS, so math uses Nova's built-in engine, as on a calculator without a CAS.
- **Window menu:** switches between the packs and the joke versions.
  **Grayscale screen** shows the theme the older models get.
- **TI's own software:** TI-Nspire CX CAS Student Software runs the `.tns` files with TI's own Lua and CAS.

## Building from source

You need Windows and PowerShell.
The C# compiler comes with Windows (.NET Framework 4).
The tests and the PC window also need LuaJIT, as described above (`winget install DEVCOM.LuaJIT`).

```powershell
cd llm
.\build_tools.ps1
.\build_nova_llm.ps1 -Brains tiny_s,small_s,medium,large -Name nova_llm -Default medium
.\build_nova_llm.ps1 -Brains tiny_s,small_s,medium,large,xl,xxl -Name nova_llm_max -Default medium
.\build_nova_llm.ps1 -Brains tiny_s,small_s -Name nova_llm_lite -Default tiny_s
.\build_nova_llm.ps1 -Brains pirate -Name nova_pirate -Persona pirate -OutDir jokes
.\run_lua_tests.ps1 -Pack nova_llm
.\lcas_test.ps1
```

- **`build_tools.ps1`** compiles `gru.exe` (the trainer), `luarun.exe` (runs the script on a PC for tests) and `nova_pc.exe` (the PC window).
- **`build_nova_llm.ps1`** packs the trained brains into a `.lua` file and converts it to a `.tns`.
  `-Persona` builds in a joke personality from `llm/personas`, and `-OutDir` picks the output folder.
- **Retraining:**
  - `train_short.ps1` trains the Tiny and Small brains on the first sentence of each answer (`data_short.tsv`).
  - `train_all.ps1` trains the bigger brains on the full answers (`data2.tsv`).
  - Then `bench8_all.ps1` measures each brain with 8-bit weights. The build reads those scores from `bench8_*.json`.
- **A new joke version:**
  1. Add a persona file to `llm/personas`, like `pirate.lua`.
     It has the name, colors, voice rules, jokes and greetings.
  2. Run `make_persona_data.ps1` to rewrite Nova's notes in that voice (`data_short_<name>.tsv`).
  3. Run `train_personas.ps1`, which fine-tunes the Small brain on them and benchmarks it.
     If the brain still misses answers, train it again starting from itself at a lower learning rate,
     like `gru.exe train2 data_short_<name>.tsv brain_<name>.bin 128 180 0.002 brain_<name>.bin`.
     Several joke brains got a second or third round; it's logged at the end of `train_<name>.log`.
  4. Build with `-Persona`, or build every joke version with `build_jokes.ps1`.
  5. Test with `run_persona_tests.ps1 -Persona <name>`. `jokes_preview.ps1` redraws `jokes_preview.png`.
- **Other checks:**
  - `lcas_test.ps1` tests the built-in math engine.
  - `preview.ps1` draws the screen to PNG files.
  - `joke_check.ps1` checks that jokes and facts come out intact.
  - `retrieval_eval.ps1` scores the question matcher.

## Repository layout

| Path | Contents |
|---|---|
| `*.tns`, `*.lua` | The calculator versions and their source. Nova's source is split into `nova_kb.lua` (knowledge base) and `nova_main.lua` (everything else). The Nova LLM build reuses both. |
| `jokes/` | The joke versions. |
| `lua2tns.ps1`, `luna-blobs.json` | Converts a Lua script to a `.tns` document. |
| `Nova on PC.cmd` | Opens Nova LLM in a window on a PC. |
| `llm/nova_llm_part.lua` | Nova LLM's network code, chat logic and screen drawing. |
| `llm/lcas.lua` | The built-in math engine for calculators without a CAS. |
| `llm/personas/` | The joke personalities: voice rules, jokes, greetings and colors. |
| `llm/gru.cs` | Trains, benchmarks and exports the GRU networks. |
| `llm/luaengine.cs` | Finds the Lua engine (LuaJIT, or Garry's Mod's) for the PC window and the tests. |
| `llm/brain_*.bin` | The trained brains in the packs, with their scores (`bench8_*.json`) and training logs (`train_*.log`). |
| `WORDBANK.md` | The word bank: every topic Nova was trained on, with its question wordings, answers and follow-ups, plus the synonym and stop-word lists. |
| `llm/data2.tsv`, `llm/data_short.tsv` | Training data: Nova's notes, with question wordings. `data_short_<name>.tsv` is a joke version's. Readable copy: `WORDBANK.md`. |
| `llm/*_test.lua`, `llm/ti_stub.lua` | Tests, and stand-ins for the TI-Nspire Lua API so the script runs on a PC. |

## License

MIT, see [LICENSE](LICENSE). The exceptions are `lua2tns.ps1` and `luna-blobs.json`, which stay under Luna's license (below).

## Credits

`lua2tns.ps1` and `luna-blobs.json` are a PowerShell port of the Lua converter in [Luna](https://github.com/ndless-nspire/Luna), which is under the Mozilla Public License 1.1.

Last updated: 2026-11-30
