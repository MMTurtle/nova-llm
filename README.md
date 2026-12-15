# Nova LLM for the TI-Nspire

Small language models that run on a TI-Nspire calculator as Lua script apps, with no Ndless and no internet.
In Nova LLM, every chat answer is written letter by letter by a character-level GRU neural network.
The network is stored inside the `.tns` file as 8-bit weights.

![Nova LLM's screens](nova_ui_preview.png)

## The apps

From oldest to newest:

| Version | File | What it is |
|---|---|---|
| TinyNova (was TinyLM) | `tinynova_v1.3.3.tns` (10 KB) | The smallest Nova: a character n-gram language model that trains on the calculator when it starts. It matches your question to what it knows, does arithmetic like `12*7`, and says so when it doesn't know something. |
| Nova | `nova_v1.3.3.tns` (36 KB) | A rule-based assistant. It matches your question to a knowledge base and does exact math with the calculator's CAS. It also converts units, looks up capitals and elements, and tells jokes, quizzes and riddles. No neural network. |
| Nova LLM, Standard pack | `nova_llm_v1.3.3.tns` (0.6 MB) | Nova with GRU language models: the Nova 2 Tiny, Small, Medium and Large brains. It has a chat-app screen and writes essays and lists. It handles follow-ups and does math. **Start here.** |
| Nova LLM, Max pack | `nova_llm_max_v1.3.3.tns` (2.7 MB) | Both model versions: Nova 2's four brains and all six Nova 1 brains, up to XXL. Pick one in the Model menu. |
| Nova LLM, Lite pack | `nova_llm_lite_v1.3.3.tns` (0.2 MB) | Just the Nova 2 Tiny and Small brains, for the older and slower TI-Nspire models. |
| Joke versions | `jokes/*_v1.3.3.tns` (140 KB each) | Eight Nova LLMs with personalities, each with its own trained brain. See below. |

Each file name ends with its version, like `nova_llm_v1.3.3.tns`, so you can see which version you have. Its Lua source is next to it, named without the version (`nova_llm.lua`).
[NOVA_LLM_GUIDE.md](NOVA_LLM_GUIDE.md) explains how to use Nova LLM and how it works.

## Which file for my calculator?

| Calculator | File | Math |
|---|---|---|
| TI-Nspire CX II CAS, CX II-T CAS | `nova_llm_v1.3.3.tns` or `nova_llm_max_v1.3.3.tns` | The calculator's CAS |
| TI-Nspire CX II, CX II-T (no CAS) | `nova_llm_v1.3.3.tns` | Nova's built-in math engine |
| TI-Nspire CX, CX CAS (the first color models) | `nova_llm_lite_v1.3.3.tns` | The CAS if there is one, otherwise Nova's engine |
| TI-Nspire with Touchpad or Clickpad, CAS or not (grayscale screens) | `nova_llm_lite_v1.3.3.tns` | The CAS if there is one, otherwise Nova's engine |

- **Every file works on every model.** The table only suggests a size:
  the older models have slower processors and less memory, so the Lite pack suits them.
- **Joke versions:** they are a bit smaller than the Lite pack and work on every model too, with math the same as in the table.
- **Grayscale screens:** Nova notices one and switches to a black-and-white theme.
- **OS version:** Nova uses Lua API level 2.0, so the calculator needs OS 3.2 or newer.
- **Math without a CAS:** Nova brings its own engine, written in Lua. It handles derivatives, integrals (exact or numeric), limits, equations, factoring, expanding and arithmetic, exactly where it can (`x=(-1+√(5))/2`, `ln(2)`, `1/2`).
- **Only the CX II CAS has been the target so far.** The other models are untested on real hardware.

## Model versions

Nova LLM's brains come in versions, like ChatGPT's models. **Nova 2** knows everything **Nova 1** does, plus 34 new topics: 19 school topics and 15 kinds of small talk.
The Standard and Lite packs have Nova 2. The Max pack has both, and you pick one in the **Model** menu or by typing `model nova 1 medium`.
[NOVA_LLM_GUIDE.md](NOVA_LLM_GUIDE.md#model-versions) has the details.

## Version numbers

Nova has one version number for all the apps, like `1.0.0`.
Type `version` in any app to see which one you have.
[`CHANGELOG.md`](CHANGELOG.md) lists what changed in each version, and the [Releases](https://github.com/MMTurtle/nova-llm/releases) page has every version's `.tns` files.
**Older versions** are also on the [`legacy` branch](https://github.com/MMTurtle/nova-llm/tree/legacy), one folder per version.

## Joke versions

Each joke version is a full Nova LLM with its own name, colors, greeting and suggestions.
Its brain was trained on Nova's notes rewritten in its voice, so the network itself talks like that.
Its own jokes, greetings and "I don't know" answers are part of the training too.
Nova's fixed replies get the same voice, like math results, lookups and poems.

![The joke versions](jokes_preview.png)

| File | Who | Sounds like |
|---|---|---|
| `jokes/nova_pirate_v1.3.3.tns` | Captain Nova | "Avast! A derivative measures how fast a function be changin': it be the slope o' the graph at a point." |
| `jokes/nova_caveman_v1.3.3.tns` | Oog | "OOG EXPLAIN: DERIVATIVE MEASURES HOW FAST FUNCTION CHANGING: IT SLOPE OF GRAPH AT POINT." |
| `jokes/nova_brainrot_v1.3.3.tns` | Brainrot Nova | "No bc a derivative measures how fast a function is changing: it is the slope of the graph at a point. W knowledge." |
| `jokes/nova_olde_v1.3.3.tns` | Ye Olde Nova | "Forsooth, a derivative measureth how fast a function is changing: 'tis the slope of the graph at a point." |
| `jokes/nova_sarcastic_v1.3.3.tns` | Sarcastic Nova | "\*sigh\* a derivative measures how fast a function is changing: it is the slope of the graph at a point. Groundbreaking, I know." |
| `jokes/nova_cat_v1.3.3.tns` | Meowva | "Mew? Fine. A derivative measures how fast a function is changing: it is the slope of the graph at a point. \*naps\*" |
| `jokes/nova_dramatic_v1.3.3.tns` | Dramatic Nova | "And lo, a derivative measures how blindingly fast a function is changing: it is the slope of the graph at a point. \*faints\*" |
| `jokes/nova_wrong_v1.3.3.tns` | Wrong Nova | "Oh, I know this one! Apollo 11 landed on the Moon on July 20, 1969. I double-checked." |

- **Brains:** each joke version has one brain, a Small brain (128 hidden units) trained on the first sentence of each answer.
- **Meowva:** tells real cat facts.
- **Wrong Nova:** wrong on purpose. Every school topic gets the answer to a different topic, and math results come out off by one.
  Its greeting says so. Advice and safety topics (stress, sleep, online safety) stay correct.
  Don't use it for homework.

## Installing on the calculator

You need the calculator, its USB cable and a computer.
The calculator needs nothing else: Lua is built into its OS, so there is no Ndless and nothing to install first.

### 1. Download a file

- **Pick a file** from [Which file for my calculator?](#which-file-for-my-calculator). On a CX II, start with `nova_llm_v1.3.3.tns`.
- **Easiest:** open the [latest release](https://github.com/MMTurtle/nova-llm/releases/latest) and click the `.tns` file you want under **Assets**.
- **One file:** on GitHub, click the file's name, then the **Download raw file** button (the arrow at the top right of the file).
- **Everything:** click **Code**, then **Download ZIP**, and unzip it.
- **Keep the `.tns` ending.** You can rename the file, as long as its name still ends in `.tns`.
- **Updating:** a new version has a new file name, so it won't replace the old one on the calculator. Delete the old version's file to free the space.
  It's a calculator document: on a computer, only TI's software opens it.

### 2. Check the calculator's OS

Nova needs OS 3.2 or newer, from 2012, so almost every calculator has it.

- **To see the version:** press **home** (on the CX II, the **on** key), then choose **Settings**, then **Status**.
  The Handheld Status screen shows the OS version and the free storage.
  On the CX II, **on**, **5**, **4** opens it too.
- **If it's older:** TI's software below can update the OS. The OS files are free on [education.ti.com](https://education.ti.com).

### 3. Send the file to the calculator

Turn the calculator on and connect it to the computer with its USB cable. Then use one of these:

| Calculator | Free | Also works |
|---|---|---|
| CX II, CX II CAS, CX II-T, CX II-T CAS | [TI-Nspire CX II Connect](https://nspireconnect.ti.com), a web page for Chrome or Edge | TI-Nspire CX Student or Teacher Software |
| CX, CX CAS, Touchpad and Clickpad models | [TI-Nspire Computer Link](https://education.ti.com/en/software/details/en/82035809F7E6474099944056CCB01C20/ti-nspire_computerlink), a download for Windows or Mac | TI-Nspire Student or Teacher Software |

- **With TI-Nspire CX II Connect:**
  1. Open [nspireconnect.ti.com](https://nspireconnect.ti.com) in Chrome or Edge.
  2. Click **Connect to calculator**, pick the calculator in the pop-up and click **Connect**.
  3. Click **Transfer file**, then **To calculator**, and pick the `.tns` file.
- **With TI's desktop software:** find the calculator in the software's list of connected handhelds, and drag the `.tns` file onto it.
- **Computer Link and the CX II:** Computer Link doesn't work with the CX II, so use CX II Connect there.
- **An older copy of Nova:** replace it, or delete it first.
- **Where it lands:** in My Documents on the calculator, or in the folder you picked there.

### 4. Open Nova

1. On the calculator, press **home** and choose **My Documents**.
2. Select the file and press **enter**.
   A loading card with a progress bar appears while the network's weights are unpacked. Wait for it; it takes longer on the older models.
3. Type a question and press **enter**.
   The **menu** key holds the options: Model, Effort, Creativity and Chat. [NOVA_LLM_GUIDE.md](NOVA_LLM_GUIDE.md) explains the rest.

### If something goes wrong

- **The file isn't in My Documents:** look in the folder you sent it to, and check that its name still ends in `.tns`.
- **No documents at all:** the calculator may be in Press-to-Test mode, which hides every document.
  Leave Press-to-Test first. TI-Nspire CX II Connect has a button for it.
- **The document won't open, or says the OS is too old:** update the OS (step 2).
- **Stuck on the loading screen:** update to version 1.2.4 or newer, which fixed a freeze when a brain didn't fit in memory.
- **Out of memory, or very slow:** use a smaller file. The Lite pack and the joke versions are the smallest.
  The Max pack (2 MB) is for the CX II.
- **Memory is full:** delete old documents in My Documents, or keep fewer packs on the calculator at once.

## Installing on a computer

This part is only for running Nova on a PC, running the tests, or building the files yourself.
To use Nova on the calculator, you don't need it.

The `.lua` files are calculator scripts. They call the TI-Nspire's own API, so running one in plain Lua (`luajit nova_llm.lua`) stops with an error.
On a PC they run in Nova's PC window, which stands in for the calculator's screen, keyboard and touchpad.

### What you need

| What | Why | Where from |
|---|---|---|
| Windows 10 or 11, with PowerShell | Runs the scripts | Comes with Windows |
| .NET Framework 4 | Its C# compiler builds the PC tools | Comes with Windows 10 and 11 |
| LuaJIT 2.1 | Runs Nova's Lua script; it runs Lua 5.1, like the calculator | `winget install DEVCOM.LuaJIT` (step 2) |
| This repository | Nova's files | `git clone` or **Download ZIP** (step 1) |

The PC tools are Windows only; see [On Linux or macOS](#on-linux-or-macos) for the terminal version. On a Mac, TI's own software can still run the `.tns` files (see the end of this section).

### 1. Get the files

With Git:
```powershell
git clone https://github.com/MMTurtle/nova-llm.git
cd nova-llm
```
Or click **Code**, then **Download ZIP**. Right-click the ZIP, choose **Extract All**, and work in the extracted folder, not inside the ZIP.

### 2. Install LuaJIT

Open PowerShell (press Start and type PowerShell), then run:
```powershell
winget install DEVCOM.LuaJIT
```
- **What it installs:** LuaJIT 2.1 for your Windows account, in `%LOCALAPPDATA%\Programs\LuaJIT`, and it adds `luajit` to your PATH.
  It also brings LuaRocks, Lua's package manager, which Nova doesn't use.
- **Check it:** close PowerShell, open a new window (the old one doesn't see the new PATH), and run `luajit -v`.
  It should print `LuaJIT 2.1` and a version number.
- **If `winget` isn't found:** install **App Installer** from the Microsoft Store, which provides it, then try again.

### 3. Let PowerShell run the scripts

Windows blocks PowerShell scripts until you allow them, with the error "running scripts is disabled on this system".
Pick one way:

- **Just for one script:** run it with `powershell -ExecutionPolicy Bypass -File`, for example
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\llm\build_tools.ps1
  ```
- **For your account, from now on:** allow scripts on your PC, and signed ones from the internet:
  ```powershell
  Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
  ```
  If you downloaded the ZIP, its scripts count as from the internet. Unblock them once, from the extracted folder:
  ```powershell
  Get-ChildItem -Recurse | Unblock-File
  ```

The commands below assume the second way.

### 4. Build the tools

```powershell
cd llm
.\build_tools.ps1
```
It prints `built gru.exe, luarun.exe and nova_pc.exe`. Building takes a few seconds and needs no internet.

### 5. Open Nova

Double-click `Nova on PC.cmd` in the main folder.
It opens the Standard pack in a window the size of the calculator screen, running the same script as the `.tns`.

- **Window menu:** switches between the packs and the joke versions.
  **Grayscale screen** shows the theme the older models get.
- **Keys and menus:** see [NOVA_LLM_GUIDE.md](NOVA_LLM_GUIDE.md#trying-it-on-your-computer).
- **Math:** the window has no TI CAS, so math uses Nova's built-in engine, as on a calculator without a CAS.

### 6. Run the tests (optional)

From the `llm` folder:
```powershell
.\run_lua_tests.ps1 -Pack nova_llm
.\lcas_test.ps1
```
The first takes a minute or two and ends with `ALL TESTS PASSED`. The second prints `lcas: 73 passed, 0 failed`.

### On Linux or macOS

The PC window is Windows only, but you can chat with Nova in a terminal and build and test everything.

Install the tools:
```sh
sudo apt-get install luajit python3 python3-pip mono-complete   # Debian/Ubuntu
brew install luajit python mono                                 # macOS
pip install pycryptodome
```
Mono is only needed for `bench8_all.sh`.

To chat, run `./nova.sh` from the main folder, or `./nova.sh nova_llm_lite`, `nova_llm_max` or a joke version such as `nova_cat`.
A blank line or `quit` exits. You can pipe in a question: `echo "what is 2+3" | ./nova.sh`.

Build and test from the main folder (each script's first lines show its options):

| Command | What it does |
|---|---|
| `python3 lua2tns.py in.lua out.tns` | Turns a Lua script into a `.tns` (`--check` checks every shipped `.tns`) |
| `python3 llm/build_nova_llm.py -b tiny_s_v2,small_s_v2,medium_v2,large_v2 -n nova_llm -d medium_v2` | Builds a Nova LLM pack (this is the Standard pack) |
| `python3 llm/build_nova.py` | Builds rule-based Nova |
| `sh llm/build_jokes.sh [pirate cat ...]` | Builds the joke versions |
| `sh llm/run_lua_tests.sh nova_llm` | Runs a pack's tests; ends with `ALL TESTS PASSED` |
| `sh llm/run_persona_tests.sh pirate` | Runs a joke version's tests |
| `sh llm/lcas_test.sh` | Tests the math engine |
| `sh llm/retrieval_eval.sh` | Scores the topic matcher |
| `sh llm/joke_check.sh` | Checks that jokes and fun facts come out intact |
| `python3 llm/preview.py [--pack nova_llm] [--out DIR]` | Draws the screen to PNG files (needs Pillow); `python3 llm/preview_test.py` tests it |
| `sh llm/bench8_all.sh` | Benchmarks every brain (needs mono) |
| `sh llm/make_persona_data.sh [pirate cat ...]` | Writes the joke versions' training data |
| `sh llm/train_personas.sh [--dry-run] [pirate ...]` | Trains the joke versions' brains (needs mono) |

### The Lua engine

- **Finding it:** the PC window and the tests look for the engine in this order:
  1. the folder in `NOVA_LUA_DLL_DIR`, if it is set (and then only there);
  2. LuaJIT, where winget puts it (for your account or for all users);
  3. Garry's Mod, whose `lua_shared.dll` works too;
  4. any folder on your PATH with a 64-bit `lua51.dll` or `lua_shared.dll`.
- **Another engine:** set `NOVA_LUA_DLL_DIR` to the folder with its 64-bit `lua51.dll` or `lua_shared.dll`. For example:
  ```powershell
  [Environment]::SetEnvironmentVariable('NOVA_LUA_DLL_DIR', 'D:\lua', 'User')
  ```
  Open a new PowerShell window afterwards. A 32-bit DLL won't load, because the tools run as 64-bit programs.
- **A copy:** the tools load the engine under the name `lua_shared.dll`.
  So they copy LuaJIT's `lua51.dll` to `%LOCALAPPDATA%\NovaLLM\lua\lua_shared.dll`, and copy it again when LuaJIT changes.
- **Matching the calculator:** the tools take out LuaJIT's `io` library and its other file and program functions, which the calculator doesn't have.

### If something goes wrong

- **"running scripts is disabled on this system":** see step 3.
- **"Nova's PC window needs a Lua 5.1 engine", or "No Lua 5.1 engine found":** install LuaJIT (step 2), or set `NOVA_LUA_DLL_DIR`.
- **`luajit` isn't recognized right after installing:** open a new PowerShell window.
- **"C# compiler not found":** install .NET Framework 4.8 from Microsoft. Windows 10 and 11 normally have it already.
- **The PC window doesn't open:** build the tools first (step 4). `Nova on PC.cmd` runs `llm\nova_pc.exe`.
- **Windows warns about `Nova on PC.cmd`:** it came from the internet in the ZIP.
  Choose **Run** (or **More info**, then **Run anyway**), or unblock the files as in step 3.

### Uninstalling

```powershell
winget uninstall DEVCOM.LuaJIT
Remove-Item -Recurse "$env:LOCALAPPDATA\NovaLLM"
```
Then delete the `nova-llm` folder.
The second line removes the engine copy that the tools made.

### TI's own software

TI-Nspire CX CAS Student Software runs the `.tns` files with TI's own Lua and CAS, on Windows or Mac.
It's on [education.ti.com](https://education.ti.com), with a free trial. Open `nova_llm_v1.3.3.tns` in it and switch to the handheld view.

## Building from source

Set up the computer first, as in [Installing on a computer](#installing-on-a-computer): Windows, LuaJIT, and PowerShell allowed to run the scripts.
Then, from the main folder:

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
  It only knows Nova 1 brains, so the commands above build Nova 1 packs. The released Standard, Lite and Max packs have Nova 2 brains and are built with `llm/build_nova_llm.py` (see below).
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
- **On Linux or macOS (or Windows with Python):** Python versions of the main tools need Python 3, `pip install pycryptodome`, Mono (`mcs` and `mono`) for the trainer and LuaJIT for the tests.
  From the main folder:
  ```sh
  mcs -optimize+ -unsafe -out:llm/gru.exe llm/gru.cs
  python3 llm/make_data3.py          # Nova 2's data: data3.tsv, data3_short.tsv, and the new topics in nova_kb.lua
  sh llm/train_v2.sh                 # trains the Nova 2 brains from scratch on data3
  python3 llm/build_nova_llm.py -b tiny_s_v2,small_s_v2,medium_v2,large_v2 -n nova_llm -d medium_v2
  python3 llm/build_nova.py          # rule-based Nova
  sh llm/build_jokes.sh              # every joke version (jokes/)
  sh llm/run_lua_tests.sh nova_llm
  sh llm/lcas_test.sh                # tests the built-in math engine
  sh llm/lowmem_test.sh              # checks a pack never freezes when memory runs out (needs liblua5.1-0-dev)
  sh llm/tinynova_test.sh            # tests TinyNova's answers, arithmetic and startup
  sh llm/joke_check.sh               # checks that jokes and facts come out intact
  sh llm/retrieval_eval.sh llm/retrieval_heldout.txt   # scores the question matcher
  sh llm/bench8_all.sh              # benchmarks the brains in 8-bit format (needs mono)
  ```
  New Nova 2 topics go in `llm/nova2_topics.tsv`; topics for rule-based Nova only go in `llm/kb_only_topics.txt`. `python3 llm/make_wordbank.py` updates `WORDBANK.md`.
- **A new version:** write what changed under `## Unreleased` in `CHANGELOG.md`, then run `python3 release.py patch` (fixes), `minor` (new features) or `major` (big changes).
  It sets the number in `VERSION` and every app, rebuilds every `.tns`, and dates the changelog.
  Commit and push to `main`: GitHub then publishes the release (like `v1.0.1`) with the changelog notes and every `.tns` file attached (`.github/workflows/publish.yml`).

## Repository layout

| Path | Contents |
|---|---|
| `*.tns`, `*.lua` | The calculator versions and their source. Nova's source is split into `nova_kb.lua` (knowledge base) and `nova_main.lua` (everything else). The Nova LLM build reuses both. |
| `jokes/` | The joke versions. |
| `lua2tns.ps1`, `luna-blobs.json` | Converts a Lua script to a `.tns` document. |
| `lua2tns.py` | Python port of `lua2tns.ps1` (same blobs, Luna's license). `python3 lua2tns.py in.lua out.tns`; `--build app.lua` writes `app_vX.Y.Z.tns` with the version in `VERSION` and deletes the older ones; `--check` verifies every shipped `.lua` rebuilds its `.tns` byte for byte. Needs `pip install pycryptodome`. |
| `VERSION`, `CHANGELOG.md` | The current version number, and what changed in each version. |
| `release.py` | Sets a new version number everywhere, rebuilds every `.tns` under its new versioned name and updates the file names in the docs. |
| `.github/workflows/publish.yml` | Publishes a GitHub release, with the `.tns` files, for each version in the changelog that doesn't have one yet. With a `RELEASE_TOKEN` secret, releases are published by that token's owner. |
| `Nova on PC.cmd` | Opens Nova LLM in a window on a PC. |
| `llm/nova_llm_part.lua` | Nova LLM's network code, chat logic and screen drawing. |
| `llm/lcas.lua` | The built-in math engine for calculators without a CAS. |
| `llm/personas/` | The joke personalities: voice rules, jokes, greetings and colors. |
| `llm/gru.cs` | Trains, benchmarks and exports the GRU networks. |
| `llm/luaengine.cs` | Finds the Lua engine (LuaJIT, or Garry's Mod's) for the PC window and the tests. |
| `llm/brain_*.bin` | The trained brains in the packs, with their scores (`bench8_*.json`) and training logs (`train_*.log`). |
| `WORDBANK.md` | The word bank: every topic Nova was trained on, with its question wordings, answers and follow-ups, plus the synonym and stop-word lists. |
| `llm/data2.tsv`, `llm/data_short.tsv` | Training data: Nova's notes, with question wordings. `data_short_<name>.tsv` is a joke version's. Readable copy: `WORDBANK.md`. |
| `llm/nova2_topics.tsv`, `llm/data3.tsv`, `llm/data3_short.tsv` | Nova 2: its new topics, and its training data (Nova 1's plus the new topics), made by `make_data3.py`. |
| `llm/*.py`, `llm/*.sh` | Python and shell versions of the build, training and test tools, for Linux and macOS. |
| `llm/*_test.lua`, `llm/ti_stub.lua` | Tests, and stand-ins for the TI-Nspire Lua API so the script runs on a PC. |

## License

MIT, see [LICENSE](LICENSE). The exceptions are `lua2tns.ps1` and `luna-blobs.json`, which stay under Luna's license (below).

## Credits

`lua2tns.ps1` and `luna-blobs.json` are a PowerShell port of the Lua converter in [Luna](https://github.com/ndless-nspire/Luna), which is under the Mozilla Public License 1.1.

Last updated: 2026-12-16
