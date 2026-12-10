"""Publish a surah's reviewed lessons (full-quran-path R8).

Publishing is per surah. It needs a named reviewer on the `Surah` row (set by staff
before publishing) and records when the review was completed. Only draft/in-review
content is published; archived and already-published rows are left alone.
"""
from __future__ import annotations

from django.db import transaction
from django.utils import timezone

from apps.common.lifecycle import ContentStatus
from apps.exercises.models import Exercise

from .models import Lesson, Surah

_PUBLISHABLE = (ContentStatus.DRAFT, ContentStatus.IN_REVIEW)


class PublishError(Exception):
    """The surah cannot be published; the message is safe to show to staff."""


@transaction.atomic
def publish_surah(surah: Surah, *, by) -> dict:
    """Publish every draft/in-review lesson and exercise of `surah`.

    Refuses when no reviewer is recorded, when there is nothing to publish, or when a
    lesson has no exercises. Returns counts.
    """
    if surah.reviewed_by_id is None:
        raise PublishError(f"Surah {surah.number}: choose the reviewer before publishing.")

    lessons = list(
        Lesson.objects.select_for_update().filter(surah=surah.number, status__in=_PUBLISHABLE)
    )
    if not lessons:
        raise PublishError(f"Surah {surah.number}: no draft or in-review lessons to publish.")
    with_exercises = set(
        Exercise.objects.filter(lesson__in=lessons).values_list("lesson_id", flat=True)
    )
    empty = [l for l in lessons if l.id not in with_exercises]
    if empty:
        raise PublishError(
            f"Surah {surah.number}: {len(empty)} lesson(s) have no exercises "
            f"(first: ayahs {empty[0].ayah_start}-{empty[0].ayah_end})."
        )

    exercises = Exercise.objects.filter(lesson__in=lessons, status__in=_PUBLISHABLE)
    n_exercises = 0
    for exercise in exercises:
        exercise.mark_published(by=by)
        n_exercises += 1
    for lesson in lessons:
        lesson.mark_published(by=by)

    surah.reviewed_at = timezone.now()
    surah.save(update_fields=["reviewed_at"])
    return {"lessons": len(lessons), "exercises": n_exercises}


def earlier_surahs_unpublished(surah: Surah) -> list[int]:
    """Surah numbers ranked shorter than `surah` that still have unpublished lessons.

    Used for a gentle warning: publishing goes in shortest-first order.
    """
    if surah.shortest_rank is None:
        return []
    earlier = Surah.objects.filter(shortest_rank__lt=surah.shortest_rank).values_list(
        "number", flat=True
    )
    return sorted(
        Lesson.objects.filter(surah__in=list(earlier), status__in=_PUBLISHABLE)
        .values_list("surah", flat=True).distinct()
    )
