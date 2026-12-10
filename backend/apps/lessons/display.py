"""Lesson display helpers: surah names are filled from QF chapters when serving.

Generated lessons store a neutral title ("Surah 3 · ayahs 1–20") and no surah names;
names come from the QF chapters cache (<= 1 week) at serve time.
"""
from __future__ import annotations

from apps.common.errors import AppError


def neutral_title(surah: int, ayah_start: int, ayah_end: int) -> str:
    if ayah_start == ayah_end:
        return f"Surah {surah} · ayah {ayah_start}"
    return f"Surah {surah} · ayahs {ayah_start}–{ayah_end}"


def chapter_meta_or_empty() -> dict[int, dict]:
    """Chapter metadata, or an empty dict if QF is unavailable (names are chrome)."""
    from .catalog import chapter_metadata

    try:
        return chapter_metadata()
    except AppError:
        return {}


def display_title(lesson, meta: dict[int, dict]) -> str:
    if lesson.title != neutral_title(lesson.surah, lesson.ayah_start, lesson.ayah_end):
        return lesson.title
    name = (meta.get(lesson.surah) or {}).get("name_en")
    if not name:
        return lesson.title
    if lesson.ayah_start == lesson.ayah_end:
        return f"{name} · ayah {lesson.ayah_start}"
    return f"{name} · ayahs {lesson.ayah_start}–{lesson.ayah_end}"


def surah_fields(lesson, meta: dict[int, dict]) -> dict:
    """Surah chrome for a lesson: stored values win; blanks come from QF chapters."""
    m = meta.get(lesson.surah) or {}
    return {
        "surah_name_en": lesson.surah_name_en or m.get("name_en", ""),
        "surah_name_ar": lesson.surah_name_ar or m.get("name_ar", ""),
        "surah_meaning": lesson.surah_meaning or m.get("meaning", ""),
        "surah_ayah_count": lesson.surah_ayah_count or m.get("ayah_count", 0),
        "revelation_place": lesson.revelation_place or m.get("revelation_place", ""),
    }
