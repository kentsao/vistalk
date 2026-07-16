#!/usr/bin/env python3
"""Re-ground scenario key facts against the ACTUAL fetched image.

gen_scenarios.py invents key facts for an imagined picture; the stock photo we
fetch only approximately matches. This step shows the real image to the vision
model and rewrites key_facts (and reference answers) to describe what the photo
actually shows — the ground truth the learner is scored against must be true.

Also emits a match_quality (good/partial/poor) so build_pack.py can drop
scenarios whose image simply doesn't fit the intro.

Usage:
  python reground_facts.py --all
  python reground_facts.py --topic coffee-shop
"""
from __future__ import annotations

import argparse
import base64
import json

from pictalk_common import IMAGES_DIR, SCENARIOS_DIR, chat_json

SYSTEM = """\
You maintain scenarios for a picture-description English learning app. A learner
will be shown THIS image and the scenario intro, then asked to describe the
picture. You are given the scenario's draft key facts, which were written before
the image existed.

Look at the image and produce:
- match_quality: how well the image fits the intro and could support the
  scenario ("good", "partial", or "poor" = wrong kind of scene entirely).
- key_facts: 5-8 short factual statements about what THIS image actually shows
  (people, objects, actions, atmosphere). Only include things clearly visible.
  Reuse draft facts that are true for this image; drop or replace the rest.
- reference_answers: exactly 2 descriptions of THIS image: first simple (A2
  level, short sentences), second fluent native-like (C1). Each 2-5 sentences,
  covering most key facts.
"""

SCHEMA = {
    "type": "object",
    "properties": {
        "match_quality": {"type": "string", "enum": ["good", "partial", "poor"]},
        "key_facts": {"type": "array", "items": {"type": "string"},
                      "minItems": 5, "maxItems": 8},
        "reference_answers": {"type": "array", "items": {"type": "string"},
                              "minItems": 2, "maxItems": 2},
    },
    "required": ["match_quality", "key_facts", "reference_answers"],
}


def reground_pack(pack_path) -> None:
    pack = json.loads(pack_path.read_text())
    changed = False
    for sc in pack["scenarios"]:
        img_path = IMAGES_DIR / f"{sc['id']}.jpg"
        if not img_path.exists():
            print(f"[ground] {sc['id']}: no image, skipping")
            continue
        if sc.get("match_quality"):
            print(f"[ground] {sc['id']}: already re-grounded "
                  f"({sc['match_quality']}), skipping")
            continue
        b64 = base64.b64encode(img_path.read_bytes()).decode()
        user = (
            f"SCENARIO INTRO: {sc['intro']}\n"
            "DRAFT KEY FACTS:\n" + "\n".join(f"- {f}" for f in sc["key_facts"])
        )
        result = chat_json(
            [{"role": "system", "content": SYSTEM},
             {"role": "user", "content": user}],
            schema=SCHEMA, temperature=0.3, images_b64=[b64],
        )
        sc["key_facts"] = result["key_facts"]
        sc["reference_answers"] = result["reference_answers"]
        sc["match_quality"] = result["match_quality"]
        changed = True
        print(f"[ground] {sc['id']}: match={result['match_quality']}, "
              f"{len(result['key_facts'])} facts")
    if changed:
        pack_path.write_text(json.dumps(pack, indent=2, ensure_ascii=False))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--topic", help="topic slug, e.g. coffee-shop")
    ap.add_argument("--all", action="store_true")
    args = ap.parse_args()
    packs = (sorted(SCENARIOS_DIR.glob("*.json")) if args.all
             else [SCENARIOS_DIR / f"{args.topic}.json"] if args.topic else [])
    if not packs:
        ap.error("pass --topic or --all")
    for p in packs:
        reground_pack(p)


if __name__ == "__main__":
    main()
