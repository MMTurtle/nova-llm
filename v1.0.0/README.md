# Nova v1.0.0 (2026-12-01)

Start with `nova_llm.tns`. The [main README](https://github.com/MMTurtle/nova-llm#which-file-for-my-calculator) says which file suits which calculator.

## What changed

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
