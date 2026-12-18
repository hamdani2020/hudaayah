"""review_report prints a reviewer's sheet and changes nothing."""
from io import StringIO
from unittest.mock import patch

import pytest
from django.core.management import call_command

from apps.common.errors import UpstreamError
from apps.common.lifecycle import ContentStatus
from apps.exercises.models import Exercise, ExerciseType
from apps.lessons.models import Lesson

pytestmark = pytest.mark.django_db


class _Fake:
    def __init__(self, fail_first=0):
        self.fail = fail_first

    def get_chapter_verses(self, chapter, page, per_page, translation_id=85):
        if self.fail:
            self.fail -= 1
            raise UpstreamError()
        return {"verses": [{"verse_key": "108:1", "text_qpc_hafs": "ARABIC",
                            "translations": [{"text": "TRANSLATION"}]}]}

    def get_word_by_word(self, verse_key):
        words = [{"position": i, "char_type_name": "word", "text_qpc_hafs": f"w{i}",
                  "translation": {"text": f"gloss{i} "}} for i in range(1, 5)]
        return {"verse": {"words": words}}


def _lesson():
    lesson = Lesson.objects.create(title="L", surah=108, ayah_start=1, ayah_end=1,
                                   order=108001, status=ContentStatus.DRAFT)
    Exercise.objects.create(
        lesson=lesson, type=ExerciseType.WORD_ORDER, position=1, status=ContentStatus.DRAFT,
        config={"prompt": "p", "token_ids": ["a", "b", "c", "d"]},
        content_references={"verse_key": "108:1", "word_positions": [1, 2, 3, 4]},
        answer_key={"correct_order": ["a", "b", "c", "d"]})
    Exercise.objects.create(
        lesson=lesson, type=ExerciseType.MULTIPLE_CHOICE, position=2, status=ContentStatus.DRAFT,
        config={"prompt": "p", "option_ids": ["o1", "o2", "o3", "o4"]},
        content_references={"verse_key": "108:1", "word_position": 1,
                            "distractors": [{"verse_key": "108:1", "position": p} for p in (2, 3, 4)]},
        answer_key={"correct_option_id": "o1"})
    return lesson


def _run(fake):
    out = StringIO()
    with patch("apps.lessons.management.commands.review_report.get_client", return_value=fake), \
         patch("apps.exercises.resolver.get_client", return_value=fake), \
         patch("apps.lessons.management.commands.review_report.time.sleep"):
        call_command("review_report", "--surah", "108", stdout=out)
    return out.getvalue()


def test_report_shows_text_answers_and_changes_nothing():
    lesson = _lesson()
    text = _run(_Fake())
    assert "ARABIC" in text and "TRANSLATION" in text
    assert "correct: w1 w2 w3 w4" in text
    assert text.count("<- correct") == 1
    assert "- gloss1  <- correct" in text  # trailing space of the QF gloss is trimmed
    lesson.refresh_from_db()
    assert lesson.status == ContentStatus.DRAFT
    assert Exercise.objects.filter(status=ContentStatus.PUBLISHED).count() == 0


def test_report_retries_when_qf_blips():
    _lesson()
    assert "ARABIC" in _run(_Fake(fail_first=2))


def test_surah_without_drafts():
    out = StringIO()
    with patch("apps.lessons.management.commands.review_report.get_client"):
        call_command("review_report", "--surah", "5", stdout=out)
    assert "Nothing to review" in out.getvalue()
