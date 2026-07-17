import json

import pytest

import gen_scenarios as gs
import reground_facts as rf


# ------------------------------------------------------------ gen_scenarios --

def _valid_scenario(title="Morning rush"):
    return {
        "title": title,
        "intro": "You just walked in.",
        "difficulty": "beginner",
        "image_query": "coffee shop counter",
        "key_facts": ["f1", "f2", "f3", "f4", "f5"],
        "hints": ["h1", "h2", "h3"],
        "reference_answers": ["simple answer", "fluent answer"],
    }


def test_generate_topic_enforces_count_in_schema(monkeypatch):
    seen = {}

    def fake_chat_json(messages, schema=None, **kw):
        seen["schema"] = schema
        return {"scenarios": [_valid_scenario(f"s{i}") for i in range(4)]}

    monkeypatch.setattr(gs, "chat_json", fake_chat_json)
    pack = gs.generate_topic("coffee shop", 4)
    arr = seen["schema"]["properties"]["scenarios"]
    assert arr["minItems"] == 4 and arr["maxItems"] == 4
    assert len(pack["scenarios"]) == 4


def test_generate_topic_assigns_stable_ids(monkeypatch):
    monkeypatch.setattr(
        gs, "chat_json",
        lambda *a, **kw: {"scenarios": [_valid_scenario("Morning Rush!")]},
    )
    pack = gs.generate_topic("coffee shop", 1)
    assert pack["topic_id"] == "coffee-shop"
    assert pack["scenarios"][0]["id"] == "coffee-shop--morning-rush"


# ---------------------------------------------------------- reground schema --

def test_reground_schema_covers_adaptation_fields():
    required = set(rf.SCHEMA["required"])
    assert {"match_quality", "title", "intro", "key_facts",
            "reference_answers"} <= required
    assert rf.SCHEMA["properties"]["match_quality"]["enum"] == [
        "good", "partial", "poor"]


def test_image_downscaling_caps_long_side(tmp_path):
    from PIL import Image
    import base64, io
    big = tmp_path / "big.jpg"
    Image.new("RGB", (4000, 2000), "red").save(big)
    b64 = rf.image_b64_downscaled(big)
    out = Image.open(io.BytesIO(base64.b64decode(b64)))
    assert max(out.size) <= rf.MAX_SIDE
    # aspect ratio preserved (2:1)
    assert out.size[0] == pytest.approx(out.size[1] * 2, abs=2)
