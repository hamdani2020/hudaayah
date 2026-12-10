"""Admin 'Publish surah' action and service (R8)."""
import pytest
from django.contrib.admin.sites import site
from django.contrib.messages.storage.fallback import FallbackStorage
from django.test import RequestFactory

from apps.accounts.models import User
from apps.common.lifecycle import ContentStatus
from apps.exercises.models import Exercise, ExerciseType
from apps.lessons.admin import publish_selected_surahs
from apps.lessons.models import Lesson, Surah
from apps.lessons.publishing import PublishError, publish_surah

pytestmark = pytest.mark.django_db


def _user(sub, staff=False):
    return User.objects.create(provider="google", provider_sub=sub, display_name=sub,
                               is_staff=staff)


def _lesson(surah, start, status=ContentStatus.DRAFT, exercises=1):
    lesson = Lesson.objects.create(title="L", surah=surah, ayah_start=start, ayah_end=start,
                                   order=surah * 1000 + start, status=status)
    for i in range(exercises):
        Exercise.objects.create(lesson=lesson, type=ExerciseType.LISTENING_RECALL,
                                position=i + 1, status=status)
    return lesson


def test_refuses_without_reviewer():
    surah = Surah.objects.create(number=112)
    _lesson(112, 1)
    with pytest.raises(PublishError, match="reviewer"):
        publish_surah(surah, by=_user("admin"))
    assert not Lesson.objects.published().exists()


def test_publishes_lessons_and_exercises_and_stamps_audit():
    reviewer, admin = _user("rev"), _user("adm", staff=True)
    surah = Surah.objects.create(number=112, reviewed_by=reviewer)
    a, b = _lesson(112, 1), _lesson(112, 2, status=ContentStatus.IN_REVIEW)
    other = _lesson(113, 1)
    result = publish_surah(surah, by=admin)
    assert result == {"lessons": 2, "exercises": 2}
    for lesson in (a, b):
        lesson.refresh_from_db()
        assert lesson.status == ContentStatus.PUBLISHED
        assert lesson.approved_by == admin and lesson.approved_at
        assert lesson.exercises.get().status == ContentStatus.PUBLISHED
    other.refresh_from_db()
    assert other.status == ContentStatus.DRAFT  # other surahs untouched
    surah.refresh_from_db()
    assert surah.reviewed_at is not None and surah.reviewed_by == reviewer


def test_archived_and_published_lessons_are_not_changed():
    surah = Surah.objects.create(number=112, reviewed_by=_user("rev"))
    archived = _lesson(112, 1, status=ContentStatus.ARCHIVED)
    done = _lesson(112, 2, status=ContentStatus.PUBLISHED)
    stamp = Lesson.objects.get(pk=done.pk).updated_at
    _lesson(112, 3)
    publish_surah(surah, by=_user("adm"))
    archived.refresh_from_db(), done.refresh_from_db()
    assert archived.status == ContentStatus.ARCHIVED
    assert done.updated_at == stamp and done.approved_by is None


def test_refuses_lesson_without_exercises_and_changes_nothing():
    surah = Surah.objects.create(number=112, reviewed_by=_user("rev"))
    ok, empty = _lesson(112, 1), _lesson(112, 2, exercises=0)
    with pytest.raises(PublishError, match="no exercises"):
        publish_surah(surah, by=_user("adm"))
    ok.refresh_from_db()
    assert ok.status == ContentStatus.DRAFT


def test_refuses_when_nothing_to_publish():
    surah = Surah.objects.create(number=112, reviewed_by=_user("rev"))
    with pytest.raises(PublishError, match="no draft"):
        publish_surah(surah, by=_user("adm"))


def _request(user):
    request = RequestFactory().post("/admin/")
    request.user = user
    request.session = {}
    request._messages = FallbackStorage(request)
    return request


def test_admin_action_reports_and_warns_about_order():
    admin = _user("adm", staff=True)
    short = Surah.objects.create(number=108, shortest_rank=2)
    longer = Surah.objects.create(number=112, shortest_rank=3, reviewed_by=_user("rev"))
    Surah.objects.create(number=1, shortest_rank=1)
    _lesson(108, 1)  # shorter surah still unpublished
    _lesson(112, 1)
    request = _request(admin)
    publish_selected_surahs(site._registry[Surah], request, Surah.objects.filter(pk=longer.pk))
    texts = [str(m) for m in request._messages]
    assert any("published 1 lesson" in t for t in texts)
    assert any("108" in t and "unpublished" in t for t in texts)
    assert Lesson.objects.get(surah=112).status == ContentStatus.PUBLISHED
    assert Lesson.objects.get(surah=108).status == ContentStatus.DRAFT


def test_admin_action_shows_error_not_exception():
    surah = Surah.objects.create(number=112)
    _lesson(112, 1)
    request = _request(_user("adm", staff=True))
    publish_selected_surahs(site._registry[Surah], request, Surah.objects.all())
    assert any("reviewer" in str(m) for m in request._messages)
