# Nova v1.3.0 (2026-12-12)

Start with `nova_llm_v1.3.0.tns`. The [main README](https://github.com/MMTurtle/nova-llm#which-file-for-my-calculator) says which file suits which calculator.

## What changed

- **TinyLM is now TinyNova**, and it's smarter:
  - It knows twice as much: 106 questions instead of 55, adding fractions, percents, trigonometry, forces, electricity, planets, grammar and more.
  - Better matching: rarer words count for more, plurals and a few synonyms match, and the closest question wins.
    On a PC test it answers 102 of 103 training questions and 24 of 30 reworded ones right; TinyLM managed about 9 and 5.
  - It sticks to the answer it matched, so replies come out whole instead of garbled.
  - It says when it doesn't know something instead of making up an answer.
  - Arithmetic: type a sum like `12*7`, `(3+4)^2` or `10 minus 3 times 2`.
  - It needs less memory than TinyLM (about 5 MB instead of 7) and restarts training if the calculator pauses it while the document opens.
- For developers: `llm/tinynova_test.sh` tests TinyNova.
