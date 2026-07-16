"""Shared config, Ollama client helpers, and prompts for the Vistalk content pipeline.

The prompts here are the source of truth; the Swift app mirrors them
(see Vistalk/Services/). Keep changes in sync.
"""
from __future__ import annotations

import json
import os
import re
import unicodedata
from pathlib import Path
from typing import Any, Optional

import httpx

OLLAMA_URL = os.environ.get("OLLAMA_URL", "http://localhost:11434")
# Default chosen by bench_models.py results (2026-07, M1 16GB): 4b-instruct is
# 2-4x faster than the thinking variants (~25s/assessment, ~37s/vision call)
# with comparable judging; 8b (thinking) is the optional quality tier. The
# instruct model's holistic overall_score is poorly calibrated — clients should
# derive overall from the content/grammar/vocabulary sub-scores instead.
# Override with VISTALK_MODEL.
CHAT_MODEL = os.environ.get("VISTALK_MODEL", "qwen3-vl:4b-instruct")
EMBED_MODEL = os.environ.get("VISTALK_EMBED_MODEL", "nomic-embed-text")

TOOLS_DIR = Path(__file__).resolve().parent
OUT_DIR = TOOLS_DIR / "out"
SCENARIOS_DIR = OUT_DIR / "scenarios"
IMAGES_DIR = OUT_DIR / "images"
SEED_PACK_DIR = TOOLS_DIR.parent / "Vistalk" / "Resources" / "SeedPack"

TOPIC_GROUPS = [
    "coffee shop",
    "airport",
    "supermarket",
    "restaurant",
    "city park",
]

# ---------------------------------------------------------------- Ollama ----

def chat(
    messages: list[dict],
    model: str = None,
    schema: Optional[dict] = None,
    temperature: float = 0.7,
    images_b64: Optional[list[str]] = None,
    timeout: float = 600.0,
    think: Optional[bool] = None,
    num_ctx: Optional[int] = None,
) -> dict:
    """Call Ollama /api/chat (non-streaming). Returns the full response dict.

    `schema` enables structured output (Ollama `format`). `images_b64` attaches
    base64 images to the LAST message (vision models only).
    """
    model = model or CHAT_MODEL
    if images_b64:
        messages = [dict(m) for m in messages]
        messages[-1]["images"] = images_b64
    options: dict[str, Any] = {"temperature": temperature}
    if num_ctx:
        options["num_ctx"] = num_ctx
    body: dict[str, Any] = {
        "model": model,
        "messages": messages,
        "stream": False,
        "options": options,
    }
    if schema:
        body["format"] = schema
    if think is not None:
        body["think"] = think
    resp = httpx.post(f"{OLLAMA_URL}/api/chat", json=body, timeout=timeout)
    resp.raise_for_status()
    return resp.json()


def chat_json(messages: list[dict], schema: dict, retries: int = 3, **kw) -> dict:
    """chat() + parse the structured-output content as JSON.

    Retries on empty/invalid content — thinking-capable models occasionally
    return an empty structured response.
    """
    last_err = None
    for attempt in range(1, retries + 1):
        data = chat(messages, schema=schema, **kw)
        content = data["message"].get("content", "")
        try:
            return json.loads(content)
        except json.JSONDecodeError as e:
            last_err = e
            print(f"[ollama] structured output invalid "
                  f"(attempt {attempt}/{retries}, {len(content)} chars), retrying")
    raise last_err


def embed(texts: list[str], model: str = None) -> list[list[float]]:
    resp = httpx.post(
        f"{OLLAMA_URL}/api/embed",
        json={"model": model or EMBED_MODEL, "input": texts},
        timeout=120.0,
    )
    resp.raise_for_status()
    return resp.json()["embeddings"]


def tokens_per_second(resp: dict) -> float:
    """Decode speed from an Ollama response (eval_count / eval_duration)."""
    dur = resp.get("eval_duration") or 0
    return (resp.get("eval_count", 0) / dur * 1e9) if dur else 0.0


# ---------------------------------------------------------------- Prompts ---

ASSESSMENT_SYSTEM_PROMPT = """\
You are an encouraging English tutor inside a picture-description learning app.
The learner was shown a picture and asked to describe it. You are given the
scenario's KEY FACTS (the ground truth of what the picture shows) and the
learner's description.

Assess the description:
1. content_score (0-100): how many key facts the description covers, weighted by
   importance. Mentioning things plausibly in such a scene but not listed is fine
   and must NOT be penalized.
2. grammar_score (0-100): grammatical correctness of what they wrote.
3. vocabulary_score (0-100): word choice, variety, and naturalness.
4. overall_score (0-100): holistic, not a strict average.
5. covered_facts / missed_facts: which key facts were and were not mentioned.
6. corrections: each grammar or word-choice error with the original fragment, the
   fix, and a one-sentence explanation a learner can understand.
7. native_rewrite: the learner's own description rewritten the way a fluent
   native speaker would naturally say it. Keep their ideas; do not add facts
   they did not mention.
8. encouragement: one short, specific, positive sentence about what they did well.

Be fair to beginners: short simple correct sentences deserve good grammar scores.
"""

ASSESSMENT_SCHEMA = {
    "type": "object",
    "properties": {
        "content_score": {"type": "integer"},
        "grammar_score": {"type": "integer"},
        "vocabulary_score": {"type": "integer"},
        "overall_score": {"type": "integer"},
        "covered_facts": {"type": "array", "items": {"type": "string"}},
        "missed_facts": {"type": "array", "items": {"type": "string"}},
        "corrections": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "original": {"type": "string"},
                    "corrected": {"type": "string"},
                    "explanation": {"type": "string"},
                },
                "required": ["original", "corrected", "explanation"],
            },
        },
        "native_rewrite": {"type": "string"},
        "encouragement": {"type": "string"},
    },
    "required": [
        "content_score", "grammar_score", "vocabulary_score", "overall_score",
        "covered_facts", "missed_facts", "corrections", "native_rewrite",
        "encouragement",
    ],
}


def assessment_messages(key_facts: list[str], intro: str, user_text: str) -> list[dict]:
    user = (
        f"SCENARIO INTRO: {intro}\n"
        f"KEY FACTS OF THE PICTURE:\n"
        + "\n".join(f"- {f}" for f in key_facts)
        + f"\n\nLEARNER'S DESCRIPTION:\n{user_text}"
    )
    return [
        {"role": "system", "content": ASSESSMENT_SYSTEM_PROMPT},
        {"role": "user", "content": user},
    ]


# ------------------------------------------------------------------ Misc ----

def slugify(text: str) -> str:
    text = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")


def cosine(a: list[float], b: list[float]) -> float:
    dot = sum(x * y for x, y in zip(a, b))
    na = sum(x * x for x in a) ** 0.5
    nb = sum(x * x for x in b) ** 0.5
    return dot / (na * nb) if na and nb else 0.0
