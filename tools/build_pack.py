#!/usr/bin/env python3
"""Bundle generated scenarios + fetched images into the app's seed content pack.

Validates every scenario, copies images, and writes:
  PicTalk/Resources/SeedPack/pack.json
  PicTalk/Resources/SeedPack/images/<scenario-id>.jpg

Usage: python build_pack.py
"""
from __future__ import annotations

import json
import sys
from datetime import date

from PIL import Image

from pictalk_common import IMAGES_DIR, SCENARIOS_DIR, SEED_PACK_DIR

MAX_SIDE = 1280  # keep the app bundle lean

REQUIRED = ["id", "title", "intro", "difficulty", "image_query",
            "key_facts", "hints", "reference_answers"]


def main() -> None:
    packs = sorted(SCENARIOS_DIR.glob("*.json"))
    if not packs:
        sys.exit("no scenario files in tools/out/scenarios — run gen_scenarios.py first")

    img_out = SEED_PACK_DIR / "images"
    img_out.mkdir(parents=True, exist_ok=True)

    topics, problems, n_scenarios = [], [], 0
    for path in packs:
        pack = json.loads(path.read_text())
        kept = []
        for sc in pack["scenarios"]:
            missing = [k for k in REQUIRED if not sc.get(k)]
            if missing:
                problems.append(f"{sc.get('id', path.name)}: missing {missing}")
                continue
            img_src = IMAGES_DIR / f"{sc['id']}.jpg"
            if not sc.get("image") or not img_src.exists():
                problems.append(f"{sc['id']}: no image — run fetch_images.py")
                continue
            if not sc.get("match_quality"):
                problems.append(f"{sc['id']}: not re-grounded — run reground_facts.py")
                continue
            if sc["match_quality"] == "poor":
                problems.append(f"{sc['id']}: image is a poor match — refetch or regenerate")
                continue
            img = Image.open(img_src).convert("RGB")
            img.thumbnail((MAX_SIDE, MAX_SIDE))
            img.save(img_out / img_src.name, format="JPEG", quality=85)
            kept.append(sc)
            n_scenarios += 1
        topics.append({
            "topic": pack["topic"],
            "topic_id": pack["topic_id"],
            "scenarios": kept,
        })

    manifest = {
        "format_version": 1,
        "name": "PicTalk Seed Pack",
        "language": "en",
        "built": date.today().isoformat(),
        "topics": topics,
    }
    SEED_PACK_DIR.mkdir(parents=True, exist_ok=True)
    out = SEED_PACK_DIR / "pack.json"
    out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False))

    print(f"[pack] {n_scenarios} scenarios across {len(topics)} topics -> {out}")
    if problems:
        print(f"[pack] {len(problems)} scenario(s) EXCLUDED:")
        for p in problems:
            print(f"  - {p}")


if __name__ == "__main__":
    main()
