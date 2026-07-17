import httpx
import pytest

import fetch_images as fi


# -------------------------------------------------------- query relaxation --

def test_query_candidates_relaxes_long_comma_query():
    q = "supermarket discount area, price tags showing '50% OFF', man pointing"
    cands = fi.query_candidates(q, "supermarket")
    # first candidate: cleaned, capped at 6 words, no punctuation
    assert cands[0] == "supermarket discount area price tags showing"
    # last-resort fallback is the bare topic
    assert cands[-1] == "supermarket"
    # progressively shorter
    assert len(cands[1].split()) <= 3


def test_query_candidates_deduplicates():
    cands = fi.query_candidates("park", "park")
    assert cands == ["park"]


def test_query_candidates_empty_query_falls_back_to_topic():
    assert fi.query_candidates("", "airport") == ["airport"]


# ------------------------------------------------------- download validation --

JPEG = b"\xff\xd8" + b"\0" * 20_000
HTML = b"<html><body>error</body></html>"


class FakeResponse:
    def __init__(self, content):
        self.content = content


def test_download_image_accepts_real_jpeg(monkeypatch):
    monkeypatch.setattr(fi.httpx, "get", lambda *a, **kw: FakeResponse(JPEG))
    assert fi.download_image("http://x/img.jpg") == JPEG


def test_download_image_rejects_html_error_page(monkeypatch):
    monkeypatch.setattr(fi.httpx, "get", lambda *a, **kw: FakeResponse(HTML))
    assert fi.download_image("http://x/img.jpg") is None


def test_download_image_rejects_tiny_thumbnail(monkeypatch):
    tiny = b"\xff\xd8" + b"\0" * 100  # valid magic, too small
    monkeypatch.setattr(fi.httpx, "get", lambda *a, **kw: FakeResponse(tiny))
    assert fi.download_image("http://x/img.jpg") is None


# ------------------------------------------------------------ provider glue --

def test_search_pexels_returns_empty_without_api_key(monkeypatch):
    monkeypatch.delenv("PEXELS_API_KEY", raising=False)
    assert fi.search_pexels("coffee") == []


def test_providers_registry_complete():
    assert set(fi.PROVIDERS) == {"openverse", "wikimedia", "pexels"}
