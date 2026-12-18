"""Reference resolver, grading and the Al-Fatihah migration (full-quran-path R7, R9)."""
import importlib
from unittest.mock import patch

import pytest
from django.apps import apps as django_apps

from apps.common.lifecycle import ContentStatus
from apps.exercises.grading import grade
from apps.exercises.models import Exercise, ExerciseType
from apps.exercises.resolver import public_references, resolve_config
from apps.exercises.serializers import ExerciseSerializer
from apps.lessons.models import Lesson

pytestmark = pytest.mark.django_db


def _word(pos, arabic, gloss):
    # QF glosses sometimes carry trailing spaces.
    return {"position": pos, "char_type_name": "word", "text_qpc_hafs": arabic,
            "translation": {"text": gloss + " "}}


class _FakeQF:
    def __init__(self):
        self.calls = []

    def get_word_by_word(self, verse_key):
        self.calls.append(verse_key)
        base = {"1:1": ["A1", "A2", "A3", "A4"], "1:2": ["B1", "B2", "B3"]}[verse_key]
        words = [_word(i + 1, a, f"gloss {a}") for i, a in enumerate(base)]
        words.append({"position": len(words) + 1, "char_type_name": "end", "text_qpc_hafs": "x"})
        return {"verse": {"words": words}}


@pytest.fixture
def qf():
    fake = _FakeQF()
    with patch("apps.exercises.resolver.get_client", return_value=fake):
        yield fake


@pytest.fixture
def lesson():
    return Lesson.objects.create(title="L", surah=1, ayah_start=1, ayah_end=2,
                                 status=ContentStatus.PUBLISHED)


def _word_order(lesson):
    return Exercise.objects.create(
        lesson=lesson, type=ExerciseType.WORD_ORDER, position=1,
        config={"prompt": "Arrange", "token_ids": ["k1", "k2", "k3", "k4"]},
        content_references={"verse_key": "1:1", "word_positions": [1, 2, 3, 4]},
        answer_key={"correct_order": ["k1", "k2", "k3", "k4"]},
    )


def _vocab(lesson):
    return Exercise.objects.create(
        lesson=lesson, type=ExerciseType.MULTIPLE_CHOICE, position=2,
        config={"prompt": "What does this word mean?", "option_ids": ["o1", "o2", "o3"]},
        content_references={"verse_key": "1:1", "word_position": 2,
                            "distractors": [{"verse_key": "1:2", "position": 1},
                                            {"verse_key": "1:1", "position": 4}]},
        answer_key={"correct_option_id": "o1"},
    )


def test_word_order_resolves_text_from_qf_and_is_shuffled(qf, lesson):
    ex = _word_order(lesson)
    cfg = resolve_config(ex)
    assert set(cfg) == {"prompt", "tokens"}
    by_id = {t["id"]: t["text"] for t in cfg["tokens"]}
    assert by_id == {"k1": "A1", "k2": "A2", "k3": "A3", "k4": "A4"}
    assert [t["id"] for t in cfg["tokens"]] != ["k1", "k2", "k3", "k4"]
    assert resolve_config(ex) == cfg  # stable per exercise


def test_word_order_never_returns_solved_order_for_small_sets(qf, lesson):
    for pk in range(1, 30):
        ex = _word_order(lesson)
        ex.pk = None
        ex.save()
        ids = [t["id"] for t in resolve_config(ex)["tokens"]]
        assert ids != ["k1", "k2", "k3", "k4"]


def test_word_order_answer_key_never_serialised(qf, lesson):
    data = ExerciseSerializer(_word_order(lesson)).data
    assert "answer_key" not in data and "correct_order" not in str(data)
    assert data["content_references"] == {"verse_key": "1:1"}


def test_vocab_resolves_options_and_hides_answer(qf, lesson):
    ex = _vocab(lesson)
    cfg = resolve_config(ex)
    assert cfg["quran_word"] == {"arabic": "A2"}
    assert {o["id"]: o["text"] for o in cfg["options"]} == {
        "o1": "gloss A2", "o2": "gloss B1", "o3": "gloss A4"}  # trimmed
    assert public_references(ex) == {}
    assert "answer_key" not in ExerciseSerializer(ex).data


def test_grading_works_with_resolved_ids(qf, lesson):
    wo, mc = _word_order(lesson), _vocab(lesson)
    assert grade(wo, {"ordered_token_ids": ["k1", "k2", "k3", "k4"]}).correct
    assert not grade(wo, {"ordered_token_ids": ["k2", "k1", "k3", "k4"]}).correct
    assert grade(mc, {"selected_option_id": "o1"}).correct
    wrong = grade(mc, {"selected_option_id": "o2"})
    assert not wrong.correct and "fail" not in wrong.feedback.lower()


def test_listening_recall_gets_verse_key_from_references(lesson):
    ex = Exercise.objects.create(lesson=lesson, type=ExerciseType.LISTENING_RECALL, position=3,
                                 config={"prompt": "Listen"},
                                 content_references={"verse_key": "1:2"})
    assert resolve_config(ex)["verse_key"] == "1:2"


def test_legacy_literal_config_is_unchanged(lesson):
    legacy = {"prompt": "p", "tokens": [{"id": "t1", "text": "x"}]}
    ex = Exercise.objects.create(lesson=lesson, type=ExerciseType.WORD_ORDER, position=1,
                                 config=legacy, content_references={"verse_key": "1:1"},
                                 answer_key={"correct_order": ["t1"]})
    assert resolve_config(ex) == legacy
    mc = Exercise.objects.create(lesson=lesson, type=ExerciseType.MULTIPLE_CHOICE, position=2,
                                 config={"prompt": "p", "options": [{"id": "a", "text": "Mercy"}]},
                                 answer_key={"correct_option_id": "a"})
    assert resolve_config(mc)["options"] == [{"id": "a", "text": "Mercy"}]


def test_migration_converts_tokens_and_drops_arabic(lesson):
    ex = Exercise.objects.create(
        lesson=lesson, type=ExerciseType.WORD_ORDER, position=1,
        config={"prompt": "Arrange", "tokens": [{"id": "t1", "text": "ARABIC1"},
                                                {"id": "t2", "text": "ARABIC2"}]},
        content_references={"verse_key": "1:1"},
        answer_key={"correct_order": ["t1", "t2"]},
    )
    importlib.import_module("apps.exercises.migrations.0002_word_order_references") \
        .to_references(django_apps, None)
    ex.refresh_from_db()
    assert "tokens" not in ex.config and "ARABIC" not in str(ex.config)
    assert ex.content_references == {"verse_key": "1:1", "word_positions": [1, 2]}
    assert ex.answer_key["correct_order"] == ex.config["token_ids"]
    assert len(set(ex.config["token_ids"])) == 2
