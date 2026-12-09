# Nova v1.1.0 (2026-12-01)

Start with `nova_llm.tns`. The [main README](https://github.com/MMTurtle/nova-llm#which-file-for-my-calculator) says which file suits which calculator.

## What changed

- **Nova 2 models.** New Tiny, Small, Medium and Large brains that know 34 more topics than Nova 1:
  19 school topics (friction, electricity, the heart, earthquakes, volcanoes, Napoleon, Abraham Lincoln, the Holocaust, metaphors, thesis statements, HTML and more)
  and 15 kinds of small talk (how old are you, who made you, I failed a test, can we be friends, lol and more).
- **Model picker.** The menu that was called Brain is now **Model**, and lists each model with its version, like "Nova 2 Medium".
  The Max pack has both Nova 1 and Nova 2, so you can switch between them. Typing `model medium` picks the newest Medium, and `model nova 1 medium` picks an older one.
- The Standard and Lite packs now use Nova 2. The joke versions stay on Nova 1.
- Rule-based Nova (`nova.tns`) knows the 34 new topics too.
- For developers: Python versions of the build tools, so packs can be trained, built and tested on Linux and macOS as well as Windows.
