# Nova v1.2.4 (2026-12-09)

Start with `nova_llm_v1.2.4.tns`. The [main README](https://github.com/MMTurtle/nova-llm#which-file-for-my-calculator) says which file suits which calculator.

## What changed

- **Fixed: Nova LLM stuck on the loading screen on a real calculator** ([#1](https://github.com/MMTurtle/nova-llm/issues/1)).
  When a brain didn't fit in the calculator's memory, Nova's recovery needed memory too, so it failed over and over and the progress bar never moved.
  Now it frees the memory first, tries once more, then switches to the next smaller brain.
  If none fits, it says so in the chat and shows how much memory was in use.
- Nova LLM cleans up memory more often, since the calculator has far less of it than a PC.
- In the Max pack, a brain that doesn't fit is replaced by the next smaller one by size, not by the one before it in the Model menu.
- For developers: `llm/lowmem_test.sh` runs a pack in Lua 5.1, the calculator's Lua, with very little memory to spare and checks that it never freezes.
