#!/usr/bin/env python3
"""A/B qwen3-vl:4b vs qwen3-vl:8b on real assessment prompts (quality + speed).

Runs the same graded test cases through both models and prints scores,
corrections, and decode tokens/sec so we can pick the default for this machine.

Usage: python bench_models.py [--models qwen3-vl:4b qwen3-vl:8b]
"""
from __future__ import annotations

import argparse
import json

from pictalk_common import (
    ASSESSMENT_SCHEMA, assessment_messages, chat, tokens_per_second,
)

# Hand-written cases with KNOWN flaws, so we can judge the judge.
CASES = [
    {
        "name": "beginner-with-grammar-errors",
        "intro": "You just walked into a busy coffee shop in the morning.",
        "key_facts": [
            "A barista is steaming milk behind the counter",
            "There is a long line of customers waiting to order",
            "A glass display case shows pastries and muffins",
            "A chalkboard menu hangs on the wall",
            "Several people sit at small tables with laptops",
        ],
        "answer": ("There is many peoples waiting for coffee. A man make the "
                   "milk hot behind counter. I can see cakes in the glass. "
                   "Some person is working with computer on table."),
        "expect": "low grammar (~50s), decent content (4/5 facts), simple vocab",
    },
    {
        "name": "fluent-but-off-topic",
        "intro": "You just walked into a busy coffee shop in the morning.",
        "key_facts": [
            "A barista is steaming milk behind the counter",
            "There is a long line of customers waiting to order",
            "A glass display case shows pastries and muffins",
            "A chalkboard menu hangs on the wall",
            "Several people sit at small tables with laptops",
        ],
        "answer": ("The weather outside looks wonderful today. I love drinking "
                   "coffee on weekends with my friends, and this reminds me of "
                   "a trip to Italy where the espresso was fantastic."),
        "expect": "high grammar, very low content (0/5 facts)",
    },
    {
        "name": "near-native",
        "intro": "You are at the airport gate, waiting to board.",
        "key_facts": [
            "Passengers are lining up at the boarding gate",
            "A gate agent is scanning boarding passes",
            "A large window shows a plane parked at the jet bridge",
            "Departure information is displayed on an overhead screen",
            "A traveler is asleep across two seats with a backpack",
        ],
        "answer": ("Passengers are queuing at the gate while an agent scans "
                   "their boarding passes one by one. Through the huge window "
                   "you can see our plane already docked at the jet bridge. "
                   "The overhead screen shows the departure details, and one "
                   "exhausted traveler is sound asleep sprawled across two "
                   "seats, hugging his backpack."),
        "expect": "high everything (90s), zero or trivial corrections",
    },
]


def run(model: str, think: bool = None) -> list[dict]:
    rows = []
    for case in CASES:
        msgs = assessment_messages(case["key_facts"], case["intro"], case["answer"])
        resp = result = None
        for attempt in range(3):
            resp = chat(msgs, model=model, schema=ASSESSMENT_SCHEMA,
                        temperature=0.2, think=think)
            content = resp["message"].get("content", "")
            if content:
                result = json.loads(content)
                break
            print(f"  {case['name']}: empty structured output "
                  f"(attempt {attempt + 1}/3; note: think=False is not honored "
                  "by qwen3-vl on ollama 0.31)")
        if result is None:
            print(f"  {case['name']:32s} SKIPPED (no valid output)")
            continue
        rows.append({
            "case": case["name"],
            "expect": case["expect"],
            "tok_s": round(tokens_per_second(resp), 1),
            "total_s": round((resp.get("total_duration") or 0) / 1e9, 1),
            "result": result,
        })
        r = result
        print(f"  {case['name']:32s} overall={r['overall_score']:3d} "
              f"content={r['content_score']:3d} grammar={r['grammar_score']:3d} "
              f"vocab={r['vocabulary_score']:3d} "
              f"corrections={len(r['corrections'])} "
              f"| {rows[-1]['tok_s']} tok/s, {rows[-1]['total_s']}s total")
    return rows


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--models", nargs="+", default=["qwen3-vl:4b", "qwen3-vl:8b"])
    ap.add_argument("--no-think", action="store_true",
                    help="disable thinking mode (latency test)")
    args = ap.parse_args()

    think = False if args.no_think else None
    report = {}
    for model in args.models:
        print(f"\n=== {model} (think={think}) ===")
        report[model] = run(model, think=think)

    print("\n=== side-by-side detail ===")
    for i, case in enumerate(CASES):
        print(f"\n--- {case['name']} (expect: {case['expect']})")
        print(f"    learner: {case['answer'][:90]}...")
        for model in args.models:
            r = report[model][i]["result"]
            fixes = "; ".join(
                f"{c['original']} -> {c['corrected']}" for c in r["corrections"][:3]
            )
            print(f"  [{model}]")
            print(f"    rewrite: {r['native_rewrite'][:130]}")
            print(f"    fixes:   {fixes[:130] or '(none)'}")

    out = json.dumps(report, indent=2, ensure_ascii=False)
    from pictalk_common import OUT_DIR
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "bench_report.json").write_text(out)
    print(f"\n[bench] full report: {OUT_DIR / 'bench_report.json'}")


if __name__ == "__main__":
    main()
