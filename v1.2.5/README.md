# Nova v1.2.5 (2026-12-09)

Start with `nova_llm_v1.2.5.tns`. The [main README](https://github.com/MMTurtle/nova-llm#which-file-for-my-calculator) says which file suits which calculator.

## What changed

- **Fixed: Nova LLM pausing on the loading screen right after it opens** ([#1](https://github.com/MMTurtle/nova-llm/issues/1)).
  On a real CX II the calculator can stop Nova's timer while the document is still opening, so loading stopped at a few percent until a model was picked from the menu.
  Nova now restarts its timer whenever the screen is redrawn or the page becomes active, as long as it still has work to do.
