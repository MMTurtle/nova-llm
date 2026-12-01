# Changelog

What changed in each version of Nova. Type `version` in any of the apps to see which one you have.
Version numbers are MAJOR.MINOR.PATCH: a new PATCH number is fixes only, a new MINOR number adds features, and a new MAJOR number is a big change.
Each version's `.tns` files are on the [Releases](https://github.com/MMTurtle/nova-llm/releases) page.

## Unreleased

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
