# Nova: every version

This branch keeps the calculator files (`.tns`) of every Nova version, one folder per version, newest first.
The 0.x versions are from before version numbers existed: the first models, built before this repository existed, then the changes up to 1.0.0.
The newest version is also on the [main page](https://github.com/MMTurtle/nova-llm) and the [Releases](https://github.com/MMTurtle/nova-llm/releases) page.

To download a file: open a version's folder, click the `.tns` file, then click the download button (Download raw file).
Type `version` in any of the apps to see which one you have.

| Version | Date | Highlights |
|---|---|---|
| [v1.3.0](v1.3.0/) | 2026-12-12 | TinyLM is now TinyNova, and it's smarter |
| [v1.2.8](v1.2.8/) | 2026-12-11 | README: new "On Linux or macOS" section (install, `./nova.sh`, build and test scripts); the guide points... |
| [v1.2.7](v1.2.7/) | 2026-12-10 | Added nova.sh and llm/nova_cli.lua: chat with any Nova pack in a Linux/macOS terminal (needs luajit). |
| [v1.2.6](v1.2.6/) | 2026-12-09 | Added llm/bench8_all.sh, the Linux/macOS version of bench8_all.ps1. |
| [v1.2.5](v1.2.5/) | 2026-12-09 | Fixed: Nova LLM pausing on the loading screen right after it opens (#1). |
| [v1.2.4](v1.2.4/) | 2026-12-09 | Fixed: Nova LLM stuck on the loading screen on a real calculator (#1). |
| [v1.2.3](v1.2.3/) | 2026-12-07 | LLM builds skip rule-based-only topics (`llm/kb_only_topics.txt`); added `llm/build_jokes.sh`. |
| [v1.2.2](v1.2.2/) | 2026-12-05 | Added `llm/joke_check.sh`, the Linux/macOS version of `joke_check.ps1`. |
| [v1.2.1](v1.2.1/) | 2026-12-05 | For developers: `llm/retrieval_eval.sh` scores the question matcher on Linux and macOS. |
| [v1.2.0](v1.2.0/) | 2026-12-04 | Each `.tns` file name now ends with its version, like `nova_llm_v1.1.0.tns`, so you can tell which version... |
| [v1.1.4](v1.1.4/) | 2026-12-03 | Each `.tns` file name now ends with its version. |
| [v1.1.3](v1.1.3/) | 2026-12-02 | 10 more held-out test wordings (held-out score 78/92 before, 84/102 after). |
| [v1.1.2](v1.1.2/) | 2026-12-01 | For developers: `llm/lcas_test.sh` runs the math engine tests on Linux and macOS. |
| [v1.1.1](v1.1.1/) | 2026-12-01 | A GitHub release is published automatically for each new version. |
| [v1.1.0](v1.1.0/) | 2026-12-01 | Nova 2 models. New Tiny, Small, Medium and Large brains that know 34 more topics than Nova 1 |
| [v1.0.1](v1.0.1/) | 2026-12-01 | The release workflow also runs when a release is published on GitHub. |
| [v1.0.0](v1.0.0/) | 2026-12-01 | Nova LLM in three packs: Lite, Standard (Tiny, Small, Medium and Large brains) and Max (adds XL and XXL). |
| [v0.5.1](v0.5.1/) | 2026-11-30 | Brainrot Nova answers "thank you" again. |
| [v0.5.0](v0.5.0/) | 2026-11-28 | Eight joke versions: Brainrot, Cat, Caveman, Dramatic, Ye Olde, Pirate, Sarcastic and Wrong Nova, each... |
| [v0.4.0](v0.4.0/) | 2026-11-28 | Math without a CAS: Nova LLM has its own math engine, so it works on calculators without a CAS. |
| [v0.3.0](v0.3.0/) | 2026-11-28 | Nova LLM: every answer is written letter by letter by a GRU neural network trained on 211 school topics... |
| [v0.2.0](v0.2.0/) | 2026-11-28 | Nova, a rule-based assistant: it matches your question to a knowledge base and does exact math with the... |
| [v0.1.0](v0.1.0/) | 2026-11-28 | TinyLM, the first model: a character n-gram language model that trains on the calculator when it starts. |

The full notes are in each folder's README and in [CHANGELOG.md](https://github.com/MMTurtle/nova-llm/blob/main/CHANGELOG.md).
