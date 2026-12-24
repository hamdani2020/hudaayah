"""Lesson generation service: plans chunks, writes draft lessons and surah ranks.

Used by `manage.py generate_lessons`. It only ever CREATES draft lessons; it never
modifies an existing lesson of any status (full-quran-path R6, R8).
"""
from __future__ import annotations

from django.db import transaction

from apps.common.lifecycle import ContentStatus
from apps.exercises.generators import generate_for_lesson
from apps.exercises.models import Exercise
from apps.quran_content.client import DEFAULT_RECITER_ID, DEFAULT_TRANSLATION_ID

from .chunking import MAX_WORDS, MIN_WORDS, chunk_ayahs, uncovered_runs
from .display import neutral_title
from .models import ContentSource, Lesson, Surah

SURAH_COUNT = 114


def word_total(structure: list[dict]) -> int:
    return sum(len(v["words"]) for v in structure)


def plan_surah(surah: int, structure: list[dict]) -> list[dict]:
    """New lesson ranges for one surah: `[{start, end, words}]`.

    Ayahs already covered by ANY existing lesson (any status) are skipped, and the
    remaining runs are chunked independently, so reruns add nothing and curated
    lessons (Al-Fatihah 1:1-7, Al-Baqarah 2:1-5) are kept.
    """
    covered: set[int] = set()
    for start, end in Lesson.objects.filter(surah=surah).values_list("ayah_start", "ayah_end"):
        covered.update(range(start, end + 1))

    by_number = {v["verse_number"]: len(v["words"]) for v in structure}
    plans = []
    for run in uncovered_runs(len(structure), covered):
        for start, end in chunk_ayahs([(n, by_number[n]) for n in run]):
            plans.append({
                "start": start,
                "end": end,
                "words": sum(by_number[n] for n in range(start, end + 1)),
            })
    return plans


def _sources() -> tuple[ContentSource, ContentSource]:
    translation, _ = ContentSource.objects.get_or_create(
        provider="quran_foundation", resource_type=ContentSource.ResourceType.TRANSLATION,
        provider_ref=str(DEFAULT_TRANSLATION_ID), defaults={"language": "en"},
    )
    recitation, _ = ContentSource.objects.get_or_create(
        provider="quran_foundation", resource_type=ContentSource.ResourceType.RECITATION,
        provider_ref=str(DEFAULT_RECITER_ID),
    )
    return translation, recitation


@transaction.atomic
def write_surah(surah: int, structure: list[dict], plans: list[dict]) -> dict:
    """Store the surah's word count and create draft lessons + exercises for `plans`."""
    Surah.objects.update_or_create(number=surah, defaults={"word_count": word_total(structure)})
    translation, recitation = _sources()
    created = exercises = 0
    for plan in plans:
        start, end = plan["start"], plan["end"]
        if Lesson.objects.filter(surah=surah, ayah_start=start, ayah_end=end).exists():
            continue  # idempotent against a concurrent run
        lesson = Lesson.objects.create(
            title=neutral_title(surah, start, end),
            order=surah * 1000 + start,
            surah=surah, ayah_start=start, ayah_end=end,
            status=ContentStatus.DRAFT,
            translation_source=translation, recitation_source=recitation,
        )
        for item in generate_for_lesson(surah, start, end, structure):
            Exercise.objects.create(lesson=lesson, status=ContentStatus.DRAFT, **item)
            exercises += 1
        created += 1
    return {"lessons": created, "exercises": exercises}


def compute_ranks() -> int:
    """Set `Surah.shortest_rank` once all 114 word counts exist; return how many.

    Order: Al-Fatihah first, then word count ascending, then Mushaf number. Ranks are
    cleared first so the unique constraint never collides mid-update.
    """
    rows = list(Surah.objects.filter(word_count__gt=0))
    if len(rows) < SURAH_COUNT:
        return 0
    ordered = sorted(rows, key=lambda s: (s.number != 1, s.word_count, s.number))
    with transaction.atomic():
        Surah.objects.update(shortest_rank=None)
        for rank, row in enumerate(ordered, start=1):
            row.shortest_rank = rank
        Surah.objects.bulk_update(ordered, ["shortest_rank"])
    return len(ordered)


def size_flags(plans: list[dict]) -> list[dict]:
    """Chunks outside the target size range, for the dry-run report."""
    return [p for p in plans if p["words"] < MIN_WORDS or p["words"] > MAX_WORDS]
