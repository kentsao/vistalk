# Vistalk architecture

Local-first English learning by describing pictures. All user data and all AI
inference stay on the user's devices.

## The loop

1. **Scenario**: image + short intro ("You just walked into a busy coffee shop…"),
   grouped by topic (coffee shop, airport, supermarket, restaurant, city park).
2. **Input**: the learner types or speaks a description (on-device STT).
3. **Assessment**: a local LLM scores the description against the scenario's
   **key facts** (ground truth captured when the scenario was created), returns
   per-error grammar corrections and a native-speaker rewrite.

Key design decision: because *we* create each scenario, its key facts are known as
text — so day-to-day assessment needs **no vision model**. Vision is only used when
the learner uploads their own photo (VisionAgent extracts key facts first).

## Models

| Where | Engine | Model | Used for |
|---|---|---|---|
| Mac | Ollama `http://localhost:11434` | `qwen3-vl` (4b/8b, config) | scenario gen, assessment, vision |
| Mac | Ollama | `nomic-embed-text` | instant similarity pre-score vs reference answers |
| iPhone 15 Pro+ | Foundation Models framework | Apple on-device model | assessment + vision (multimodal since WWDC26) |
| iPhone at home | Mac's Ollama over LAN | `qwen3-vl` | optional higher-quality mode |

The 4b-vs-8b default for the Mac is decided by `tools/bench_models.py` on the
actual machine (M1, 16 GB).

## App structure (SwiftUI multiplatform, iOS + macOS)

- **Views**: TopicGroups → ScenarioCard (image + hints) → Practice (text/mic) → Result
- **Services** ("agents" — one model, several roles, each a system prompt + schema):
  - `ScenarioAgent` — generates new scenario packs in-app
  - `AssessmentAgent` — scores vs key facts; corrections; native rewrite
  - `VisionAgent` — user-uploaded photo → key facts
  - `EmbeddingScorer` — cosine similarity vs reference answers
  - `ImageProvider` protocol — Pexels/Openverse | user upload | gen stub
  - `SpeechService` — Speech framework STT + AVFoundation recording
  - `PaywallService` protocol — `FreeTier` no-op now; StoreKit 2 later (App Store
    rules require IAP for digital content; Stripe is not an option there)
- **`LLMClient` protocol** — `OllamaClient` (Mac/LAN) and `FoundationModelsClient`
  (iPhone) behind the same interface; model name and base URL are configuration.
- **Persistence**: SwiftData — `TopicGroup` → `Scenario` (intro, image, difficulty,
  keyFacts, hints, referenceAnswers) → `Attempt` (userText, inputMode, scores,
  corrections, nativeRewrite, date). Images on disk.

## Content pipeline (`tools/`, Python)

Runs on the Mac to pre-build the seed pack shipped with the app:

```
gen_scenarios.py  --all      # qwen3-vl generates scenarios as structured JSON
fetch_images.py   --all      # licensed images: Openverse (keyless) / Wikimedia / Pexels
reground_facts.py --all      # vision pass: rewrite key facts to match the REAL photo
build_pack.py                # validate + bundle into Vistalk/Resources/SeedPack
bench_models.py              # A/B 4b vs 8b on graded assessment cases
```

Prompts in `tools/vistalk_common.py` are the source of truth; the Swift services
mirror them.

## Licensing note

Scenario images must be openly licensed to ship (Openverse commercial-use filter,
Wikimedia Commons, Pexels). Raw web-scraped images are acceptable only for personal
local use and must never be committed to a shipping pack.
