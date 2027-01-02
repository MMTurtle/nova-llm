# Changelog

What changed in each version of Nova. Type `version` in any of the apps to see which one you have.
Version numbers are MAJOR.MINOR.PATCH: a new PATCH number is fixes only, a new MINOR number adds features, and a new MAJOR number is a big change.
Each version's `.tns` files are on the [Releases](https://github.com/MMTurtle/nova-llm/releases) page, and in its own folder on the [`legacy` branch](https://github.com/MMTurtle/nova-llm/tree/legacy).

## Unreleased

## 1.4.3 - 2027-01-02

- Powers written as `2 raised to 8` or `3 to the 4th power` are now worked out.

## 1.4.2 - 2027-01-01

- A sum typed with `=` at the end, such as `2+2 =`, is now worked out.

## 1.4.1 - 2027-01-01

- The eight joke versions now have Nova 2 brains, so they know the 34 newer topics: 19 school topics and 15 kinds of small talk.

## 1.4.0 - 2026-12-31

![Nova 1.4](https://raw.githubusercontent.com/MMTurtle/nova-llm/main/docs/nova-1.4.png)

What's new on the calculator since 1.3.0:

- Numbers with commas work: `15% of 1,200`.
- Unit questions work: `what is 5 km in miles`.
- Fractions of numbers: `3/4 of 120`, `half of 80`.
- Roots, squares and cubes in words: `square root of 81`, `cube of -3`.
- Sums in words: `add 5 and 7`, `divide 10 by 4`.
- Math answers multiplication written with `x`: `what is 3 x 4`, `12 x 12`.

## 1.3.16 - 2026-12-31

- Math answers two-number sums asked in words: `add 5 and 7`, `subtract 3 from 10`, `multiply 6 by 7`, `divide 10 by 4`.

## 1.3.15 - 2026-12-30

- Math answers `square of 12` and `what is the cube of -3`.

## 1.3.14 - 2026-12-27

- Math answers cube roots asked in words: `cube root of 27`, `what is the cube root of -8`.

## 1.3.13 - 2026-12-26

- Math answers square roots asked in words: `square root of 81`, `what is the square root of 144`, `sqrt 2`.

## 1.3.12 - 2026-12-25

- Math answers fractions of a number: `what is half of 80`, `3/4 of 120`, `a third of 90`.

## 1.3.11 - 2026-12-23

- Unit conversions answer `what is 5 km in miles`, `how many km is 5 miles` and `how many grams are there in 2 kg`.

## 1.3.10 - 2026-12-22

- Math and unit conversions read numbers with thousands separators: `15% of 1,200` is 180, not "15% of 1 is 0.15".

## 1.3.9 - 2026-12-22

- Tests: Wrong Nova only has to give sane replies in the answer-correctness chat checks, since it swaps answers on purpose.

## 1.3.8 - 2026-12-19

- `release.py` dates releases and README's "Last updated" line by the Australia/Sydney date (`NOVA_RELEASE_NOW` fakes the clock).

## 1.3.7 - 2026-12-17

- `llm/run_lua_tests.sh` and `.ps1` now run every check that does not need the private training data (loading, every brain, fixed questions, chat, UI) instead of skipping.

## 1.3.6 - 2026-12-16

- The joke versions' code comment no longer points to make_persona_data.lua, which is not published.

## 1.3.5 - 2026-12-16

- The training data and training scripts are no longer published; the apps and brains are unchanged.

## 1.3.4 - 2026-12-15

- Fixed the build commands in the README and in build_nova_llm.py/.ps1: the Standard, Lite and Max packs use Nova 2 brains, and the old examples built Nova 1 packs (or used brain names that don't exist).

## 1.3.3 - 2026-12-14

- README: `train_v2.sh` trains the Nova 2 brains from scratch, not from the Nova 1 brains.

## 1.3.2 - 2026-12-13

- Added `llm/preview.py` (and `preview_test.py`), a Linux/macOS version of `preview.ps1` that draws the screen to PNGs with Pillow.

## 1.3.1 - 2026-12-12

- Added `llm/make_persona_data.sh` and `llm/train_personas.sh`, Linux/macOS versions of the persona data and training scripts.

## 1.3.0 - 2026-12-12

- **TinyLM is now TinyNova**, and it's smarter:
  - It knows twice as much: 106 questions instead of 55, adding fractions, percents, trigonometry, forces, electricity, planets, grammar and more.
  - Better matching: rarer words count for more, plurals and a few synonyms match, and the closest question wins.
    On a PC test it answers 102 of 103 training questions and 24 of 30 reworded ones right; TinyLM managed about 9 and 5.
  - It sticks to the answer it matched, so replies come out whole instead of garbled.
  - It says when it doesn't know something instead of making up an answer.
  - Arithmetic: type a sum like `12*7`, `(3+4)^2` or `10 minus 3 times 2`.
  - It needs less memory than TinyLM (about 5 MB instead of 7) and restarts training if the calculator pauses it while the document opens.
- For developers: `llm/tinynova_test.sh` tests TinyNova.

## 1.2.8 - 2026-12-11

- README: new "On Linux or macOS" section (install, `./nova.sh`, build and test scripts); the guide points to it.

## 1.2.7 - 2026-12-10

- Added nova.sh and llm/nova_cli.lua: chat with any Nova pack in a Linux/macOS terminal (needs luajit).

## 1.2.6 - 2026-12-09

- Added llm/bench8_all.sh, the Linux/macOS version of bench8_all.ps1.

## 1.2.5 - 2026-12-09

- **Fixed: Nova LLM pausing on the loading screen right after it opens** ([#1](https://github.com/MMTurtle/nova-llm/issues/1)).
  On a real CX II the calculator can stop Nova's timer while the document is still opening, so loading stopped at a few percent until a model was picked from the menu.
  Nova now restarts its timer whenever the screen is redrawn or the page becomes active, as long as it still has work to do.

## 1.2.4 - 2026-12-09

- **Fixed: Nova LLM stuck on the loading screen on a real calculator** ([#1](https://github.com/MMTurtle/nova-llm/issues/1)).
  When a brain didn't fit in the calculator's memory, Nova's recovery needed memory too, so it failed over and over and the progress bar never moved.
  Now it frees the memory first, tries once more, then switches to the next smaller brain.
  If none fits, it says so in the chat and shows how much memory was in use.
- Nova LLM cleans up memory more often, since the calculator has far less of it than a PC.
- In the Max pack, a brain that doesn't fit is replaced by the next smaller one by size, not by the one before it in the Model menu.
- For developers: `llm/lowmem_test.sh` runs a pack in Lua 5.1, the calculator's Lua, with very little memory to spare and checks that it never freezes.

## 1.2.3 - 2026-12-07

- LLM builds skip rule-based-only topics (`llm/kb_only_topics.txt`); added `llm/build_jokes.sh`.

## 1.2.2 - 2026-12-05

- Added `llm/joke_check.sh`, the Linux/macOS version of `joke_check.ps1`.

## 1.2.1 - 2026-12-05

- For developers: `llm/retrieval_eval.sh` scores the question matcher on Linux and macOS.

## 1.2.0 - 2026-12-04

- Each `.tns` file name now ends with its version, like `nova_llm_v1.1.0.tns`, so you can tell which version you downloaded.
- Added `llm/lcas_test.sh`, to run the math engine tests on Linux and macOS.
- Rule-based Nova now answers questions about the scientific method, ratios and proportions, types of angles, erosion, and mixtures and compounds.

## 1.1.4 - 2026-12-03

- Each `.tns` file name now ends with its version.

## 1.1.3 - 2026-12-02

- 10 more held-out test wordings (held-out score 78/92 before, 84/102 after).

## 1.1.2 - 2026-12-01

- For developers: `llm/lcas_test.sh` runs the math engine tests on Linux and macOS.

## 1.1.1 - 2026-12-01

- A GitHub release is published automatically for each new version.

## 1.1.0 - 2026-12-01

- **Nova 2 models.** New Tiny, Small, Medium and Large brains that know 34 more topics than Nova 1:
  19 school topics (friction, electricity, the heart, earthquakes, volcanoes, Napoleon, Abraham Lincoln, the Holocaust, metaphors, thesis statements, HTML and more)
  and 15 kinds of small talk (how old are you, who made you, I failed a test, can we be friends, lol and more).
- **Model picker.** The menu that was called Brain is now **Model**, and lists each model with its version, like "Nova 2 Medium".
  The Max pack has both Nova 1 and Nova 2, so you can switch between them. Typing `model medium` picks the newest Medium, and `model nova 1 medium` picks an older one.
- The Standard and Lite packs now use Nova 2. The joke versions stay on Nova 1.
- Rule-based Nova (`nova.tns`) knows the 34 new topics too.
- For developers: Python versions of the build tools, so packs can be trained, built and tested on Linux and macOS as well as Windows.

## 1.0.1 - 2026-12-01

- The release workflow also runs when a release is published on GitHub.

## 1.0.0 - 2026-12-01

The first numbered version. It includes everything released so far:

- **Nova LLM** in three packs: Lite, Standard (Tiny, Small, Medium and Large brains) and Max (adds XL and XXL).
  Every answer is written letter by letter by a GRU neural network trained on 211 school topics.
- **Nova**, the rule-based assistant, and **TinyLM**, the n-gram model that trains on the calculator.
- **Eight joke versions:** Brainrot, Cat, Caveman, Dramatic, Ye Olde, Pirate, Sarcastic and Wrong Nova.
- Math without a CAS: Nova's own math engine, so the LLM packs work on non-CAS calculators and older models.
- Grayscale screens for older calculators.
- New `version` command in every app.
- Brainrot Nova answers "thank you" again.
- Removed the Joe Biden LLM.
- For developers: `WORDBANK.md` (everything Nova was trained on), `lua2tns.py` (builds `.tns` files on any computer with Python) and `release.py` (sets the version number).
