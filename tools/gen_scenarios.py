#!/usr/bin/env python3
"""Generate scenario packs per topic group via the local Ollama model.

Usage:
  python gen_scenarios.py --topic "coffee shop" [--count 4]
  python gen_scenarios.py --all
Output: tools/out/scenarios/<topic-slug>.json
"""
from __future__ import annotations

import argparse
import copy
import json

from vistalk_common import (
    CHAT_MODEL, SCENARIOS_DIR, TOPIC_GROUPS, chat_json, slugify,
)

SCENARIO_SYSTEM_PROMPT = """\
You create practice scenarios for a picture-description English learning app.
For the given topic group, invent distinct, concrete scenes a learner could be
shown as a photo. Spread difficulties (beginner, intermediate, advanced).

For each scenario provide:
- title: short and specific (e.g. "Morning rush at the counter").
- intro: 1-2 sentences that set the scene for the learner, second person,
  e.g. "You just walked into a busy coffee shop...". Do NOT describe the
  picture's details in the intro — the learner must do that themselves.
- difficulty: beginner | intermediate | advanced.
- image_query: 3-6 English keywords to find a matching stock photo.
- key_facts: 5-8 short factual statements about what the picture shows
  (objects, people, actions, atmosphere). These are the ground truth used to
  score the learner, so keep them concrete and visible in a typical such photo.
- hints: 3 short hints (useful vocabulary or a sentence starter), ordered from
  gentle nudge to bigger help.
- reference_answers: 2-3 example descriptions of the picture at different
  levels: one simple (A2), one fluent native-like (C1). Each 2-5 sentences,
  covering most key facts.
"""

SCENARIOS_SCHEMA = {
    "type": "object",
    "properties": {
        "scenarios": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "title": {"type": "string"},
                    "intro": {"type": "string"},
                    "difficulty": {
                        "type": "string",
                        "enum": ["beginner", "intermediate", "advanced"],
                    },
                    "image_query": {"type": "string"},
                    "key_facts": {
                        "type": "array", "items": {"type": "string"},
                        "minItems": 5, "maxItems": 8,
                    },
                    "hints": {
                        "type": "array", "items": {"type": "string"},
                        "minItems": 3, "maxItems": 3,
                    },
                    "reference_answers": {
                        "type": "array", "items": {"type": "string"},
                        "minItems": 2, "maxItems": 3,
                    },
                },
                "required": [
                    "title", "intro", "difficulty", "image_query",
                    "key_facts", "hints", "reference_answers",
                ],
            },
        }
    },
    "required": ["scenarios"],
}


def generate_topic(topic: str, count: int, model: str = None) -> dict:
    print(f"[gen] {topic!r}: generating {count} scenarios with {model or CHAT_MODEL} ...")
    schema = copy.deepcopy(SCENARIOS_SCHEMA)
    schema["properties"]["scenarios"]["minItems"] = count
    schema["properties"]["scenarios"]["maxItems"] = count
    result = chat_json(
        [
            {"role": "system", "content": SCENARIO_SYSTEM_PROMPT},
            {"role": "user", "content": f"Topic group: {topic}\nNumber of scenarios: {count}"},
        ],
        schema=schema,
        model=model,
        temperature=0.9,
    )
    scenarios = result["scenarios"][:count]
    for s in scenarios:
        s["id"] = f"{slugify(topic)}--{slugify(s['title'])}"
    return {"topic": topic, "topic_id": slugify(topic), "scenarios": scenarios}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--topic", help="single topic group to generate")
    ap.add_argument("--all", action="store_true", help=f"generate all: {TOPIC_GROUPS}")
    ap.add_argument("--count", type=int, default=4, help="scenarios per topic")
    ap.add_argument("--model", default=None, help="override chat model")
    args = ap.parse_args()

    topics = TOPIC_GROUPS if args.all else ([args.topic] if args.topic else [])
    if not topics:
        ap.error("pass --topic or --all")

    SCENARIOS_DIR.mkdir(parents=True, exist_ok=True)
    for topic in topics:
        pack = generate_topic(topic, args.count, args.model)
        out = SCENARIOS_DIR / f"{pack['topic_id']}.json"
        out.write_text(json.dumps(pack, indent=2, ensure_ascii=False))
        titles = ", ".join(s["title"] for s in pack["scenarios"])
        print(f"[gen] wrote {out.relative_to(out.parents[3])} ({titles})")


if __name__ == "__main__":
    main()
