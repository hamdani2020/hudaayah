"""Print a reviewer's sheet for the draft lessons of one or more surahs.

    review_report --surah 108 --surah 103

For each lesson it shows the ayahs (Arabic and translation, fetched from QF now and
not stored) and every exercise as the learner will see it, with the correct answer
marked, so a qualified reviewer can check lesson boundaries, word-order answers,
vocabulary glosses and distractors (including near-synonyms) in one place.
It changes nothing. Publishing is a separate, human step (admin "Publish surah").
"""
from __future__ import annotations

import time

from django.core.management.base import BaseCommand, CommandError

from apps.common.errors import AppError

from apps.common.lifecycle import ContentStatus
from apps.exercises.models import ExerciseType
from apps.exercises.resolver import resolve_config
from apps.lessons.models import Lesson, Surah
from apps.quran_content.client import DEFAULT_TRANSLATION_ID, get_client

_STATUSES = (ContentStatus.DRAFT, ContentStatus.IN_REVIEW)


def _retry(fn, attempts: int = 4):
    """Call `fn`, retrying gently when QF is briefly unavailable."""
    for attempt in range(attempts):
        try:
            return fn()
        except AppError as exc:
            if exc.code != "upstream_unavailable" or attempt == attempts - 1:
                raise
            time.sleep(2 ** attempt)


class Command(BaseCommand):
    help = "Print a reviewer's sheet for the draft/in-review lessons of the given surahs."

    def add_arguments(self, parser):
        parser.add_argument("--surah", type=int, action="append", required=True,
                            help="Surah number; repeat for several.")

    def handle(self, *args, **opts):
        client = get_client()
        for number in opts["surah"]:
            if not 1 <= number <= 114:
                raise CommandError("--surah must be between 1 and 114.")
            lessons = list(
                Lesson.objects.filter(surah=number, status__in=_STATUSES)
                .order_by("order", "id").prefetch_related("exercises")
            )
            surah = Surah.objects.filter(number=number).first()
            self.stdout.write(f"\n{'=' * 78}\nSURAH {number}  "
                              f"({surah.word_count if surah else '?'} words, "
                              f"rank {surah.shortest_rank if surah else '?'})  "
                              f"{len(lessons)} draft lesson(s)\n{'=' * 78}")
            if not lessons:
                self.stdout.write("Nothing to review.")
                continue
            page = _retry(lambda: client.get_chapter_verses(number, 1, 300, DEFAULT_TRANSLATION_ID))
            verses = {v["verse_key"]: v for v in page.get("verses", [])}
            for lesson in lessons:
                self._lesson(lesson, verses)

    def _lesson(self, lesson, verses):
        w = self.stdout.write
        w(f"\n--- Lesson {lesson.id}: ayahs {lesson.ayah_start}-{lesson.ayah_end} "
          f"[{lesson.status}] ---")
        for key in lesson.verse_keys:
            v = verses.get(key, {})
            translation = ((v.get("translations") or [{}])[0]).get("text", "")
            w(f"  {key}  {v.get('text_qpc_hafs') or v.get('text_uthmani') or ''}")
            w(f"        {translation}")
        w("  Exercises:")
        for ex in lesson.exercises.order_by("position"):
            cfg = _retry(lambda: resolve_config(ex))
            if ex.type == ExerciseType.LISTENING_RECALL:
                w(f"   {ex.position}. listening recall: {ex.content_references['verse_key']}")
            elif ex.type == ExerciseType.WORD_ORDER:
                order = ex.answer_key["correct_order"]
                text = {t["id"]: t["text"] for t in cfg["tokens"]}
                w(f"   {ex.position}. word order ({ex.content_references['verse_key']}), "
                  f"correct: {' '.join(text[i] for i in order)}")
            else:
                correct = ex.answer_key["correct_option_id"]
                w(f"   {ex.position}. meaning of {cfg['quran_word']['arabic']}:")
                for opt in cfg["options"]:
                    mark = "  <- correct" if opt["id"] == correct else ""
                    w(f"        - {opt['text']}{mark}")
