"""GET /surahs/, /surahs/{n}/lessons/, /learn/ (full-quran-path R2, R4)."""
from datetime import timedelta
from unittest.mock import patch

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.models import AuthSession, User
from apps.common.errors import UpstreamError
from apps.common.lifecycle import ContentStatus
from apps.exercises.models import Exercise, ExerciseType
from apps.lessons.models import Lesson, Surah
from apps.progress.models import ProgressState, UserProgress
from apps.review.models import ReviewItem

pytestmark = pytest.mark.django_db


class _FakeQF:
    def get_chapters(self, language="en"):
        return {"chapters": [
            {"id": n, "name_simple": f"S{n}", "name_arabic": f"ar{n}",
             "verses_count": n + 2, "revelation_place": "makkah" if n % 2 else "madinah",
             "translated_name": {"name": f"meaning {n}"}}
            for n in range(1, 115)
        ]}


@pytest.fixture(autouse=True)
def fake_qf():
    with patch("apps.lessons.catalog.get_client", return_value=_FakeQF()):
        yield


def _client(sub="u"):
    user = User.objects.create(provider="google", provider_sub=sub, display_name=sub)
    _, access, _ = AuthSession.issue(user)
    c = APIClient()
    c.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    return c, user


def _lesson(surah, a, b, order, status=ContentStatus.PUBLISHED):
    lesson = Lesson.objects.create(title=f"L{surah}:{a}", surah=surah, ayah_start=a,
                                   ayah_end=b, order=order, status=status)
    Exercise.objects.create(lesson=lesson, type=ExerciseType.MULTIPLE_CHOICE, position=1,
                            status=ContentStatus.PUBLISHED, config={},
                            answer_key={"correct_option_id": "a"})
    return lesson


def test_requires_auth():
    c = APIClient()
    for url in ("/api/v1/surahs/", "/api/v1/surahs/1/lessons/", "/api/v1/learn/"):
        assert c.get(url).status_code in (401, 403)


def test_surah_list_has_all_114_even_without_lessons():
    c, _ = _client()
    rows = c.get("/api/v1/surahs/").json()["surahs"]
    assert [r["number"] for r in rows] == list(range(1, 115))
    first = rows[0]
    assert first["name_en"] == "S1" and first["revelation_place"] == "Makki"
    assert rows[1]["revelation_place"] == "Madani"
    assert first["ayah_count"] == 3 and first["meaning"] == "meaning 1"
    assert first["published_lessons"] == 0 and first["word_count"] is None


def test_surah_list_counts_published_and_completed_for_this_user_only():
    c, user = _client("a")
    _, other = _client("b")
    one = _lesson(1, 1, 3, 1)
    _lesson(1, 4, 7, 2)
    _lesson(1, 8, 9, 3, status=ContentStatus.DRAFT)
    UserProgress.objects.create(user=user, lesson=one, state=ProgressState.COMPLETED)
    UserProgress.objects.create(user=other, lesson=one, state=ProgressState.COMPLETED)
    Surah.objects.create(number=1, word_count=29)
    row = c.get("/api/v1/surahs/").json()["surahs"][0]
    assert (row["published_lessons"], row["completed_lessons"], row["word_count"]) == (2, 1, 29)


def test_surah_list_upstream_error_is_a_stable_error():
    c, _ = _client()
    with patch("apps.lessons.catalog.get_client") as g:
        g.return_value.get_chapters.side_effect = UpstreamError()
        resp = c.get("/api/v1/surahs/")
    assert resp.status_code == 502
    assert resp.json()["error"]["code"] == "upstream_unavailable"


def test_surah_lessons_published_only_with_states():
    c, user = _client()
    one = _lesson(2, 6, 10, 1)
    _lesson(2, 11, 15, 2)
    _lesson(2, 16, 20, 3, status=ContentStatus.IN_REVIEW)
    _lesson(3, 1, 5, 4)
    UserProgress.objects.create(user=user, lesson=one, state=ProgressState.COMPLETED,
                                completed_at=timezone.now())
    body = c.get("/api/v1/surahs/2/lessons/").json()
    assert body["surah"] == 2
    assert [(l["ayah_start"], l["state"]) for l in body["lessons"]] == [
        (6, "completed"), (11, "available")]
    assert body["lessons"][0]["exercises_total"] == 1
    assert c.get("/api/v1/surahs/9/lessons/").json()["lessons"] == []


def test_surah_lessons_rejects_unknown_surah():
    c, _ = _client()
    for n in (0, 115):
        assert c.get(f"/api/v1/surahs/{n}/lessons/").status_code == 404


def test_learn_order_and_continue():
    c, user = _client()
    for n, rank in ((1, 1), (112, 2), (2, 3)):
        Surah.objects.create(number=n, word_count=10 * rank, shortest_rank=rank)
    l1 = _lesson(1, 1, 7, 1)
    _lesson(2, 6, 10, 2)
    l112 = _lesson(112, 1, 4, 3)

    shortest = c.get("/api/v1/learn/").json()
    assert shortest["order"] == "shortest"
    assert [s["number"] for s in shortest["surahs"]][:3] == [1, 112, 2]
    assert shortest["continue"]["lesson_id"] == l1.id

    UserProgress.objects.create(user=user, lesson=l1, state=ProgressState.COMPLETED)
    assert c.get("/api/v1/learn/").json()["continue"]["lesson_id"] == l112.id

    mushaf = c.get("/api/v1/learn/?order=mushaf").json()
    assert [s["number"] for s in mushaf["surahs"]] == list(range(1, 115))
    assert mushaf["continue"]["surah"] == 2  # next unfinished by Mushaf order


def test_learn_without_ranks_pins_fatihah_then_mushaf_order():
    c, _ = _client()
    nums = [s["number"] for s in c.get("/api/v1/learn/").json()["surahs"]]
    assert nums == list(range(1, 115))


def test_learn_review_count_is_own_due_items_only():
    c, user = _client("r1")
    _, other = _client("r2")
    past = timezone.now() - timedelta(hours=1)
    for u, ref in ((user, "1:1:1"), (user, "1:1:2"), (other, "1:1:1")):
        ReviewItem.objects.create(user=u, item_type="vocab", content_ref=ref, due_at=past)
    assert c.get("/api/v1/learn/").json()["review_count"] == 2


def test_learn_continue_is_null_when_nothing_published_or_all_done():
    c, user = _client()
    assert c.get("/api/v1/learn/").json()["continue"] is None
    lesson = _lesson(1, 1, 7, 1)
    UserProgress.objects.create(user=user, lesson=lesson, state=ProgressState.COMPLETED)
    assert c.get("/api/v1/learn/").json()["continue"] is None


def test_learn_rejects_bad_order():
    c, _ = _client()
    resp = c.get("/api/v1/learn/?order=random")
    assert resp.status_code == 400
    assert resp.json()["error"]["code"] == "invalid_order"
