"""GET /surahs/{n}/ayahs/: paging, shape, errors (full-quran-path R2)."""
from unittest.mock import patch

import pytest
from rest_framework.test import APIClient

from apps.accounts.models import AuthSession, User
from apps.common.errors import UpstreamError
from apps.lessons.models import ContentSource
from apps.quran_content.client import QFContentError

pytestmark = pytest.mark.django_db


def _verse(surah, n):
    return {
        "verse_key": f"{surah}:{n}",
        "text_qpc_hafs": f"ar{n}",
        "words": [
            {"position": 1, "char_type_name": "word", "text_qpc_hafs": "w1",
             "translation": {"text": "t1"}, "transliteration": {"text": "x1"}},
            {"position": 2, "char_type_name": "end", "text_qpc_hafs": "1"},
        ],
        "translations": [{"resource_id": 85, "text": f"tr{n}"}],
    }


class _FakeQF:
    def __init__(self, total=40):
        self.total = total
        self.calls = []

    def get_chapter_verses(self, chapter_id, page, per_page, translation_id=85):
        self.calls.append((chapter_id, page, per_page, translation_id))
        start = (page - 1) * per_page + 1
        keys = range(start, min(start + per_page, self.total + 1))
        pages = -(-self.total // per_page)
        return {"verses": [_verse(chapter_id, n) for n in keys],
                "pagination": {"total_pages": pages, "current_page": page}}

    def get_reciters(self):
        return [{"id": 7, "name": "Alafasy", "style": "", "has_per_ayah_audio": True}]

    def get_chapter_audio(self, reciter_id, chapter, segments=True):
        raise QFContentError(code="qf_not_found")

    def get_audio(self, verse_key, reciter_id):
        return {"audio_files": [{"url": f"x/{verse_key}.mp3"}]}


def _client():
    user = User.objects.create(provider="google", provider_sub="ay", display_name="A")
    _, access, _ = AuthSession.issue(user)
    c = APIClient()
    c.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    return c


@pytest.fixture
def qf():
    fake = _FakeQF()
    with patch("apps.lessons.services.get_client", return_value=fake):
        yield fake


def test_requires_auth():
    assert APIClient().get("/api/v1/surahs/2/ayahs/").status_code in (401, 403)


def test_first_page_shape_and_separate_layers(qf):
    ContentSource.objects.create(resource_type="translation", provider_ref="85",
                                 attribution="Dr. Mustafa Khattab")
    body = _client().get("/api/v1/surahs/2/ayahs/").json()
    assert (body["surah"], body["page"], body["per_page"]) == (2, 1, 15)
    assert (body["total_pages"], body["next_page"]) == (3, 2)
    first = body["ayahs"][0]
    assert first["verse_key"] == "2:1" and first["arabic"] == "ar1"
    assert first["translation"] == "tr1"
    assert [w["position"] for w in first["words"]] == [1]  # end marker dropped
    assert first["words"][0]["translation"] == "t1"
    assert len(body["ayahs"]) == 15
    assert "Quran Foundation" in body["attribution"]
    assert "Dr. Mustafa Khattab" in body["attribution"]
    assert body["audio"]["mode"] == "per_ayah"


def test_last_page_has_no_next(qf):
    body = _client().get("/api/v1/surahs/2/ayahs/?page=3").json()
    assert body["next_page"] is None and len(body["ayahs"]) == 10


def test_page_past_end_is_404(qf):
    resp = _client().get("/api/v1/surahs/2/ayahs/?page=9")
    assert resp.status_code == 404 and resp.json()["error"]["code"] == "page_not_found"


@pytest.mark.parametrize("q", ["page=0", "page=x", "per_page=-1"])
def test_bad_paging_is_400(qf, q):
    resp = _client().get(f"/api/v1/surahs/2/ayahs/?{q}")
    assert resp.status_code == 400 and resp.json()["error"]["code"] == "invalid_page"


def test_per_page_is_capped(qf):
    _client().get("/api/v1/surahs/2/ayahs/?per_page=500")
    assert qf.calls[0][2] == 50


@pytest.mark.parametrize("n", [0, 115])
def test_unknown_surah_is_404(qf, n):
    assert _client().get(f"/api/v1/surahs/{n}/ayahs/").status_code == 404


def test_qf_failure_is_a_stable_error():
    with patch("apps.lessons.services.get_client") as g:
        g.return_value.get_chapter_verses.side_effect = UpstreamError()
        resp = _client().get("/api/v1/surahs/2/ayahs/")
    assert resp.status_code == 502
    assert resp.json()["error"]["code"] == "upstream_unavailable"


def test_audio_failure_does_not_block_reading(qf):
    qf.get_reciters = lambda: (_ for _ in ()).throw(UpstreamError())
    body = _client().get("/api/v1/surahs/2/ayahs/").json()
    assert body["audio"] is None and len(body["ayahs"]) == 15


def test_page_is_cached_by_adapter_key():
    from django.core.cache import cache
    from apps.quran_content.client import QuranFoundationClient

    cache.clear()
    client = QuranFoundationClient()
    with patch.object(client, "_content_get", return_value={"verses": [1]}) as get:
        client.get_chapter_verses(2, 1, 15)
        client.get_chapter_verses(2, 1, 15)
        client.get_chapter_verses(2, 2, 15)
    assert get.call_count == 2
