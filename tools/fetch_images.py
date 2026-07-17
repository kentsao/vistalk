#!/usr/bin/env python3
"""Fetch an openly licensed image for every generated scenario.

This is the "crawl agent". It searches licensed sources instead of scraping
arbitrary websites, so the results are safe to ship:

  openverse  (default)  — CC-licensed images across the web, no API key
  wikimedia             — Wikimedia Commons, no API key
  pexels                — free stock photos, needs PEXELS_API_KEY env var

Usage:
  python fetch_images.py --all [--provider openverse]
  python fetch_images.py --topic coffee-shop
Writes images to tools/out/images/<scenario-id>.jpg and records attribution
back into the scenario JSON.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import time
from pathlib import Path
from typing import Optional

import httpx

from vistalk_common import IMAGES_DIR, SCENARIOS_DIR

UA = {"User-Agent": "Vistalk-content-pipeline/0.1 (personal language-learning app)"}


def search_openverse(query: str) -> list[dict]:
    r = httpx.get(
        "https://api.openverse.org/v1/images/",
        params={
            "q": query,
            "license_type": "commercial",  # safest licenses only
            "page_size": 10,
        },
        headers=UA, timeout=30.0,
    )
    r.raise_for_status()
    return [
        {
            "url": item["url"],
            "credit": item.get("creator") or "unknown",
            "license": item.get("license", ""),
            "source_page": item.get("foreign_landing_url", ""),
            "provider": "openverse",
        }
        for item in r.json().get("results", []) if item.get("url")
    ]


def search_wikimedia(query: str) -> list[dict]:
    r = httpx.get(
        "https://commons.wikimedia.org/w/api.php",
        params={
            "action": "query", "format": "json", "generator": "search",
            "gsrsearch": f"filetype:bitmap {query}", "gsrnamespace": 6,
            "gsrlimit": 5, "prop": "imageinfo",
            "iiprop": "url|extmetadata", "iiurlwidth": 1280,
        },
        headers=UA, timeout=30.0,
    )
    r.raise_for_status()
    pages = (r.json().get("query") or {}).get("pages") or {}
    out = []
    for page in pages.values():
        info = (page.get("imageinfo") or [{}])[0]
        if info.get("thumburl"):
            meta = info.get("extmetadata") or {}
            out.append({
                "url": info["thumburl"],
                "credit": (meta.get("Artist") or {}).get("value", "unknown"),
                "license": (meta.get("LicenseShortName") or {}).get("value", ""),
                "source_page": info.get("descriptionurl", ""),
                "provider": "wikimedia",
            })
    return out


def search_pexels(query: str) -> list[dict]:
    key = os.environ.get("PEXELS_API_KEY")
    if not key:
        return []
    r = httpx.get(
        "https://api.pexels.com/v1/search",
        params={"query": query, "per_page": 5, "orientation": "landscape"},
        headers={"Authorization": key, **UA}, timeout=30.0,
    )
    r.raise_for_status()
    return [
        {
            "url": photo["src"]["large"],
            "credit": photo.get("photographer", "unknown"),
            "license": "Pexels License",
            "source_page": photo.get("url", ""),
            "provider": "pexels",
        }
        for photo in r.json().get("photos", [])
    ]


PROVIDERS = {
    "openverse": search_openverse,
    "wikimedia": search_wikimedia,
    "pexels": search_pexels,
}

IMAGE_MAGIC = (b"\xff\xd8", b"\x89PNG", b"GIF8", b"RIFF")  # jpeg/png/gif/webp
MIN_BYTES = 15_000  # anything smaller is a thumbnail or an error page


def download_image(url: str) -> Optional[bytes]:
    data = httpx.get(url, headers=UA, timeout=60.0, follow_redirects=True).content
    if len(data) < MIN_BYTES or not data.startswith(IMAGE_MAGIC):
        return None
    return data


def query_candidates(image_query: str, topic: str) -> list[str]:
    """Progressively simpler queries: generated queries are often too specific
    for keyword search (long comma phrases), so relax until something hits."""
    words = re.sub(r"[^\w\s]", " ", image_query).split()
    cands = [
        " ".join(words[:6]),
        " ".join(words[:3]),
        f"{topic} {words[0]}" if words and words[0].lower() != topic.lower() else topic,
        topic,
    ]
    seen, out = set(), []
    for c in cands:
        c = c.strip().lower()
        if c and c not in seen:
            seen.add(c)
            out.append(c)
    return out


def reset_poor_matches(pack_path: Path) -> int:
    """Reject the current image of every 'poor' scenario so the next fetch
    finds a different one, and clear its grounding for a fresh vision pass."""
    pack = json.loads(pack_path.read_text())
    n = 0
    for sc in pack["scenarios"]:
        if sc.get("match_quality") != "poor":
            continue
        rejected = set(sc.get("rejected_urls", []))
        img = sc.pop("image", None) or {}
        for key in ("url", "source_page"):
            if img.get(key):
                rejected.add(img[key])
        sc["rejected_urls"] = sorted(rejected)
        sc.pop("match_quality", None)
        (IMAGES_DIR / f"{sc['id']}.jpg").unlink(missing_ok=True)
        n += 1
        print(f"[img] {sc['id']}: poor match — will fetch a different image")
    if n:
        pack_path.write_text(json.dumps(pack, indent=2, ensure_ascii=False))
    return n


def fetch_for_pack(pack_path: Path, provider_order: list[str]) -> None:
    pack = json.loads(pack_path.read_text())
    IMAGES_DIR.mkdir(parents=True, exist_ok=True)
    changed = False
    for sc in pack["scenarios"]:
        img_path = IMAGES_DIR / f"{sc['id']}.jpg"
        if img_path.exists() and sc.get("image"):
            print(f"[img] {sc['id']}: already fetched, skipping")
            continue
        rejected = set(sc.get("rejected_urls", []))
        hit = data = None
        for query in query_candidates(sc["image_query"], pack["topic"]):
            for name in provider_order:
                try:
                    candidates = PROVIDERS[name](query)
                except httpx.HTTPError as e:
                    print(f"[img] {sc['id']}: {name} failed ({e}), trying next provider")
                    continue
                for cand in candidates:
                    if cand["url"] in rejected or cand.get("source_page") in rejected:
                        continue
                    data = download_image(cand["url"])
                    if data:
                        hit = cand
                        break
                    rejected.add(cand["url"])  # dead link / not an image
                if hit:
                    break
            if hit:
                break
            time.sleep(0.5)
        if not data:
            print(f"[img] {sc['id']}: NO IMAGE FOUND for query {sc['image_query']!r}")
            continue
        img_path.write_bytes(data)
        sc["image"] = {
            "file": img_path.name,
            "url": hit["url"],
            "credit": hit["credit"],
            "license": hit["license"],
            "source_page": hit["source_page"],
            "provider": hit["provider"],
        }
        sc["rejected_urls"] = sorted(rejected)
        changed = True
        print(f"[img] {sc['id']}: {len(data)//1024} KB from {hit['provider']} "
              f"({hit['license']})")
        time.sleep(1.0)  # be polite to free APIs
    if changed:
        pack_path.write_text(json.dumps(pack, indent=2, ensure_ascii=False))


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--topic", help="topic slug, e.g. coffee-shop")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--provider", default="openverse", choices=PROVIDERS,
                    help="preferred provider (others are used as fallback)")
    ap.add_argument("--retry-poor", action="store_true",
                    help="replace images that reground_facts.py rated 'poor'")
    args = ap.parse_args()

    order = [args.provider] + [p for p in PROVIDERS if p != args.provider]
    packs = (sorted(SCENARIOS_DIR.glob("*.json")) if args.all
             else [SCENARIOS_DIR / f"{args.topic}.json"] if args.topic else [])
    if not packs:
        ap.error("pass --topic or --all")
    for p in packs:
        if args.retry_poor:
            reset_poor_matches(p)
        fetch_for_pack(p, order)


if __name__ == "__main__":
    main()
