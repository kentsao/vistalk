import json

import pytest

import vistalk_common as vc


# ------------------------------------------------------------------ slugify --

def test_slugify_basic():
    assert vc.slugify("Coffee Shop") == "coffee-shop"


def test_slugify_punctuation_and_case():
    assert vc.slugify("Morning rush, at the counter!") == "morning-rush-at-the-counter"


def test_slugify_unicode():
    assert vc.slugify("Café à Paris") == "cafe-a-paris"


def test_slugify_strips_edges():
    assert vc.slugify("--hello--") == "hello"


# ------------------------------------------------------------------- cosine --

def test_cosine_identical():
    assert vc.cosine([1.0, 2.0, 3.0], [1.0, 2.0, 3.0]) == pytest.approx(1.0)


def test_cosine_orthogonal():
    assert vc.cosine([1.0, 0.0], [0.0, 1.0]) == pytest.approx(0.0)


def test_cosine_zero_vector_is_safe():
    assert vc.cosine([0.0, 0.0], [1.0, 2.0]) == 0.0


# ------------------------------------------------------- assessment prompts --

def test_assessment_messages_structure():
    msgs = vc.assessment_messages(
        ["A dog runs"], "You are at a park.", "The dog is running."
    )
    assert [m["role"] for m in msgs] == ["system", "user"]
    assert msgs[0]["content"] == vc.ASSESSMENT_SYSTEM_PROMPT
    assert "A dog runs" in msgs[1]["content"]
    assert "You are at a park." in msgs[1]["content"]
    assert "The dog is running." in msgs[1]["content"]


def test_assessment_schema_requires_all_scores():
    required = set(vc.ASSESSMENT_SCHEMA["required"])
    assert {"content_score", "grammar_score", "vocabulary_score",
            "overall_score", "corrections", "native_rewrite"} <= required


# ------------------------------------------------------- chat_json retries --

def _resp(content):
    return {"message": {"content": content}}


def test_chat_json_retries_on_empty_then_succeeds(monkeypatch):
    calls = []

    def fake_chat(messages, schema=None, **kw):
        calls.append(1)
        return _resp("" if len(calls) < 3 else json.dumps({"ok": True}))

    monkeypatch.setattr(vc, "chat", fake_chat)
    result = vc.chat_json([{"role": "user", "content": "hi"}], schema={})
    assert result == {"ok": True}
    assert len(calls) == 3


def test_chat_json_raises_after_exhausted_retries(monkeypatch):
    monkeypatch.setattr(vc, "chat", lambda *a, **kw: _resp(""))
    with pytest.raises(json.JSONDecodeError):
        vc.chat_json([{"role": "user", "content": "hi"}], schema={}, retries=2)


# ------------------------------------------------------------------- tok/s --

def test_tokens_per_second():
    resp = {"eval_count": 100, "eval_duration": 2_000_000_000}  # 2s in ns
    assert vc.tokens_per_second(resp) == pytest.approx(50.0)


def test_tokens_per_second_no_duration_is_safe():
    assert vc.tokens_per_second({}) == 0.0
