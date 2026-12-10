"""lesson_states: no locking, per-surah filter, cross-user isolation (full-quran-path R5)."""
import pytest
from rest_framework.test import APIClient

from apps.accounts.models import AuthSession, User
from apps.common.lifecycle import ContentStatus
from apps.exercises.models import Exercise, ExerciseType
from apps.lessons.models import Lesson
from apps.lessons.services import lesson_states
from apps.progress.models import ProgressState, UserProgress

pytestmark = pytest.mark.django_db


def _user(sub):
    return User.objects.create(provider="google", provider_sub=sub, display_name=sub)


def _lessons(n=3):
    out = []
    for i in range(1, n + 1):
        lesson = Lesson.objects.create(
            title=f"L{i}", surah=1, ayah_start=i, ayah_end=i, order=i,
            status=ContentStatus.PUBLISHED,
        )
        Exercise.objects.create(
            lesson=lesson, type=ExerciseType.MULTIPLE_CHOICE, position=1,
            status=ContentStatus.PUBLISHED,
            config={"options": [{"id": "a"}]}, answer_key={"correct_option_id": "a"},
        )
        out.append(lesson)
    return out


def _states(user):
    return [s["state"] for s in lesson_states(user)]


def _mark(user, lesson, state):
    UserProgress.objects.create(user=user, lesson=lesson, state=state)


def test_fresh_user_has_every_lesson_available():
    _lessons()
    assert _states(_user("fresh")) == ["available", "available", "available"]


def test_states_never_include_locked():
    one, two, _ = _lessons()
    user = _user("nolock")
    _mark(user, one, ProgressState.COMPLETED)
    _mark(user, two, ProgressState.IN_PROGRESS)
    assert _states(user) == ["completed", "in_progress", "available"]


def test_completed_lesson_with_incomplete_predecessor():
    _, two, _ = _lessons()
    user = _user("jump")
    _mark(user, two, ProgressState.COMPLETED)
    assert _states(user) == ["available", "completed", "available"]


def test_states_are_isolated_between_users():
    one, _, _ = _lessons()
    a, b = _user("iso-a"), _user("iso-b")
    _mark(a, one, ProgressState.COMPLETED)
    assert _states(a) == ["completed", "available", "available"]
    assert _states(b) == ["available", "available", "available"]


def test_states_can_be_limited_to_one_surah():
    one, _, _ = _lessons()
    other = Lesson.objects.create(
        title="Other", surah=2, ayah_start=1, ayah_end=5, order=10,
        status=ContentStatus.PUBLISHED,
    )
    user = _user("surah-filter")
    assert [s["lesson_id"] for s in lesson_states(user, surah=2)] == [other.id]
    assert len(lesson_states(user)) == 4


def test_other_users_completion_does_not_change_my_lesson_over_http():
    one, two, _ = _lessons()
    a, b = _user("http-a"), _user("http-b")
    _mark(a, one, ProgressState.COMPLETED)
    _, access, _ = AuthSession.issue(b)
    client = APIClient()
    client.credentials(HTTP_AUTHORIZATION=f"Bearer {access}")
    summary = client.get("/api/v1/progress/").json()
    assert [l["state"] for l in summary["lessons"]] == ["available"] * 3
