# Nova LLM for the TI-Nspire CX II

Small language models that run on a TI-Nspire CX II (CAS) calculator as Lua script apps, with no Ndless and no internet.
In Nova LLM, every chat answer is written letter by letter by a character-level GRU neural network.
The network is stored inside the `.tns` file as 8-bit weights.

![Nova LLM's screens](nova_ui_preview.png)

## Versions

From oldest to newest:

| Version | File | What it is |
|---|---|---|
| TinyLM | `tinylm.tns` (6 KB) | A character n-gram language model that trains on the calculator when it starts. Each reply is steered toward the training lines that share words with your question. |
| Nova | `nova.tns` (36 KB) | A rule-based assistant. It matches your question to a knowledge base and does exact math with the calculator's CAS. It also converts units, looks up capitals and elements, and tells jokes, quizzes and riddles. No neural network. |
| Joe Biden LLM | `joebidenllm.tns` (10 KB) | An unofficial fan chatbot built the TinyLM way: an n-gram model plus a knowledge base. Not affiliated with Joe Biden. |
| Nova LLM, Standard pack | `nova_llm.tns` (0.6 MB) | Nova with GRU language models: the Tiny, Small, Medium and Large brains. It has a chat-app screen and writes essays and lists. It handles follow-ups and uses the CAS for math. **Start here.** |
| Nova LLM, Max pack | `nova_llm_max.tns` (2 MB) | The Standard pack plus the XL and XXL brains. |

Each `.tns` has its Lua source next to it, with the same name.
[NOVA_LLM_GUIDE.md](NOVA_LLM_GUIDE.md) explains how to use Nova LLM and how it works.

## Installing

1. Connect the calculator with its USB cable.
2. Drag a `.tns` file onto it with TI-Nspire CX Student Software or Computer Link.
3. On the calculator, open it from **My Documents**.

## Trying Nova LLM on a PC

`Nova on PC.cmd` opens Nova in a window the size of the calculator screen, running the same script.
First build the tools (see below).
The window needs a Lua 5.1-compatible DLL named `lua_shared.dll`, like the LuaJIT build that comes with Garry's Mod.
By default it looks in Garry's Mod's Steam folder. To use another folder, set `NOVA_LUA_DLL_DIR` to the folder that holds the DLL.

The window has no TI CAS, so math questions only work on the calculator.
TI-Nspire CX CAS Student Software runs the `.tns` files with TI's own Lua and CAS.

## Building from source

You need Windows and PowerShell.
The C# compiler comes with Windows (.NET Framework 4).
The tests and the PC window also need `lua_shared.dll`, as described above.

```powershell
cd llm
.\build_tools.ps1
.\build_nova_llm.ps1 -Brains tiny_s,small_s,medium,large -Name nova_llm -Default medium
.\build_nova_llm.ps1 -Brains tiny_s,small_s,medium,large,xl,xxl -Name nova_llm_max -Default medium
.\run_lua_tests.ps1 -Pack nova_llm
```

- **`build_tools.ps1`** compiles `gru.exe` (the trainer), `luarun.exe` (runs the script on a PC for tests) and `nova_pc.exe` (the PC window).
- **`build_nova_llm.ps1`** packs the trained brains into a `.lua` file and converts it to a `.tns`.
- **Retraining:**
  - `train_short.ps1` trains the Tiny and Small brains on the first sentence of each answer (`data_short.tsv`).
  - `train_all.ps1` trains the bigger brains on the full answers (`data2.tsv`).
  - Then `bench8_all.ps1` measures each brain with 8-bit weights. The build reads those scores from `bench8_*.json`.
- **Other checks:**
  - `preview.ps1` draws the screen to PNG files.
  - `joke_check.ps1` checks that jokes and facts come out intact.
  - `retrieval_eval.ps1` scores the question matcher.

## Repository layout

| Path | Contents |
|---|---|
| `*.tns`, `*.lua` | The calculator versions and their source. Nova's source is split into `nova_kb.lua` (knowledge base) and `nova_main.lua` (everything else). The Nova LLM build reuses both. |
| `lua2tns.ps1`, `luna-blobs.json` | Converts a Lua script to a `.tns` document. |
| `Nova on PC.cmd` | Opens Nova LLM in a window on a PC. |
| `llm/nova_llm_part.lua` | Nova LLM's network code, chat logic and screen drawing. |
| `llm/gru.cs` | Trains, benchmarks and exports the GRU networks. |
| `llm/brain_*.bin` | The trained brains in the packs, with their scores (`bench8_*.json`) and training logs (`train_*.log`). |
| `llm/data2.tsv`, `llm/data_short.tsv` | Training data: Nova's notes, with question wordings. |
| `llm/*_test.lua`, `llm/ti_stub.lua` | Tests, and stand-ins for the TI-Nspire Lua API so the script runs on a PC. |

## License

MIT, see [LICENSE](LICENSE). The exceptions are `lua2tns.ps1` and `luna-blobs.json`, which stay under Luna's license (below).

## Credits

`lua2tns.ps1` and `luna-blobs.json` are a PowerShell port of the Lua converter in [Luna](https://github.com/ndless-nspire/Luna), which is under the Mozilla Public License 1.1.
