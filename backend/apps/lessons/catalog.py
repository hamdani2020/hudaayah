"""Surah catalog: QF chapter metadata plus our own numeric curriculum data.

Names, meaning, revelation place and ayah count come from QF chapters through the
adapter (cached at most 1 week). Nothing here stores or returns Quran verse text.
"""
from __future__ import annotations

from django.db.models import Count

from apps.quran_content.client import get_client

from .models import Lesson, Surah

SURAH_COUNT = 114
ORDER_SHORTEST = "shortest"
ORDER_MUSHAF = "mushaf"
ORDERS = (ORDER_SHORTEST, ORDER_MUSHAF)

_REVELATION = {"makkah": "Makki", "madinah": "Madani"}


def valid_surah(number: int) -> bool:
    return 1 <= number <= SURAH_COUNT


def chapter_metadata() -> dict[int, dict]:
    """`{number: {name_en, name_ar, meaning, ayah_count, revelation_place}}` from QF."""
    out: dict[int, dict] = {}
    for ch in get_client().get_chapters().get("chapters", []):
        number = ch.get("id")
        if not isinstance(number, int):
            continue
        translated = ch.get("translated_name")
        meaning = translated.get("name") if isinstance(translated, dict) else ""
        out[number] = {
            "name_en": ch.get("name_simple") or "",
            "name_ar": ch.get("name_arabic") or "",
            "meaning": meaning or "",
            "ayah_count": ch.get("verses_count") or 0,
            "revelation_place": _REVELATION.get(ch.get("revelation_place"), ""),
        }
    return out


def surah_order(order: str) -> list[int]:
    """Surah numbers in the learner's chosen order.

    `mushaf`: 1..114. `shortest`: Al-Fatihah first, then by `Surah.shortest_rank`.
    Surahs without a rank yet come after ranked ones, in Mushaf order.
    """
    if order == ORDER_MUSHAF:
        return list(range(1, SURAH_COUNT + 1))
    ranks = dict(Surah.objects.filter(shortest_rank__isnull=False)
                 .values_list("number", "shortest_rank"))
    rest = sorted(
        (n for n in range(2, SURAH_COUNT + 1)),
        key=lambda n: (ranks.get(n) is None, ranks.get(n) or 0, n),
    )
    return [1, *rest]


def lesson_counts(user) -> dict[int, dict]:
    """`{surah: {published, completed}}` for published lessons, in two queries."""
    from apps.common.lifecycle import ContentStatus
    from apps.progress.models import ProgressState, UserProgress

    counts = {
        row["surah"]: {"published": row["n"], "completed": 0}
        for row in Lesson.objects.published().values("surah").annotate(n=Count("id"))
    }
    done = (
        UserProgress.objects.filter(
            user=user, state=ProgressState.COMPLETED, lesson__status=ContentStatus.PUBLISHED
        )
        .values("lesson__surah").annotate(n=Count("lesson_id", distinct=True))
    )
    for row in done:
        counts[row["lesson__surah"]]["completed"] = row["n"]
    return counts


def surah_rows(user) -> list[dict]:
    """All 114 surahs in Mushaf order, for `GET /surahs/`."""
    meta = chapter_metadata()
    word_counts = dict(Surah.objects.values_list("number", "word_count"))
    counts = lesson_counts(user)
    rows = []
    for n in range(1, SURAH_COUNT + 1):
        m = meta.get(n, {})
        c = counts.get(n, {"published": 0, "completed": 0})
        rows.append({
            "number": n,
            "name_en": m.get("name_en", ""),
            "name_ar": m.get("name_ar", ""),
            "meaning": m.get("meaning", ""),
            "ayah_count": m.get("ayah_count", 0),
            "revelation_place": m.get("revelation_place", ""),
            # Null until the generator has counted words for this surah.
            "word_count": word_counts.get(n) or None,
            "published_lessons": c["published"],
            "completed_lessons": c["completed"],
        })
    return rows
