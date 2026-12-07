# Changelog

What changed in each version of Nova. Type `version` in any of the apps to see which one you have.
Version numbers are MAJOR.MINOR.PATCH: a new PATCH number is fixes only, a new MINOR number adds features, and a new MAJOR number is a big change.
Each version's `.tns` files are on the [Releases](https://github.com/MMTurtle/nova-llm/releases) page.

## Unreleased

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
