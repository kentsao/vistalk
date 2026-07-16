# PicTalk

Local-first language learning for iPhone and Mac: look at a picture, describe it in
English (typed or spoken), and get scored, corrected, and rewritten like a native
speaker — with **all data and all AI inference staying on your own devices**.

## How it works

1. Pick a topic group (coffee shop, airport, …) and a scenario card: an image plus a
   short intro that sets the scene.
2. Describe the picture by typing or speaking (on-device speech-to-text).
3. A local LLM scores your description against the scenario's known key facts —
   content coverage, grammar, vocabulary — shows per-error corrections, and rewrites
   your answer the way a native speaker would say it.

## Local AI

| Where | Engine | Model |
|---|---|---|
| Mac | [Ollama](https://ollama.com) | `qwen3-vl` (vision-capable; 4b/8b configurable) + `nomic-embed-text` |
| iPhone (15 Pro+) | Apple Foundation Models framework (Apple Intelligence) | system on-device model, multimodal |
| iPhone at home (optional) | Mac's Ollama over LAN | `qwen3-vl` |

## Repo layout

```
PicTalk/   Xcode project (SwiftUI, iOS + macOS multiplatform)
tools/     Python content pipeline (scenario generation, image fetching, benchmarks)
docs/      Architecture notes
```

## Content pipeline (tools/)

```sh
cd tools
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python bench_models.py                 # A/B qwen3-vl 4b vs 8b on this machine
.venv/bin/python gen_scenarios.py --all          # generate scenario JSON per topic
.venv/bin/python fetch_images.py --all           # fetch openly-licensed images per scenario
.venv/bin/python reground_facts.py --all         # vision pass: align key facts to the real photos
.venv/bin/python build_pack.py                   # bundle into PicTalk/Resources/SeedPack
```

Requires Ollama running locally (`ollama serve`) with the models pulled:

```sh
ollama pull qwen3-vl:4b qwen3-vl:8b nomic-embed-text
```

Images come from openly licensed sources (Openverse by default, Pexels with an API
key). A personal-use-only scraper exists but its output must not ship in an App Store
build.
