"""generate_lessons: idempotency, curated lessons kept, ranks, dry run (R6, R8)."""
from io import StringIO
from unittest.mock import patch

import pytest
from django.core.management import call_command

from apps.common.errors import UpstreamError
from apps.common.lifecycle import ContentStatus
from apps.exercises.models import Exercise
from apps.lessons.generation import compute_ranks
from apps.lessons.models import Lesson, Surah

pytestmark = pytest.mark.django_db

_WORDS = ["alpha", "beta", "gamma", "delta", "epsilon", "zeta", "eta", "theta"]


def _structure(surah, ayahs, words_per=8):
    return [
        {"verse_key": f"{surah}:{n}", "verse_number": n, "ruku": 1,
         "words": [{"position": p, "gloss": f"{_WORDS[p-1]}{surah}x{n}", "letters": 4}
                   for p in range(1, words_per + 1)]}
        for n in range(1, ayahs + 1)
    ]


class _Fake:
    # surah -> ayah count; word counts differ so ranks are non-trivial
    SIZES = {n: 3 + (n * 5) % 17 for n in range(1, 115)}

    def __init__(self):
        self.calls = []

    def get_chapter_structure(self, n):
        self.calls.append(n)
        return _structure(n, self.SIZES[n], words_per=5 + n % 4)


@pytest.fixture
def fake():
    f = _Fake()
    with patch("apps.lessons.management.commands.generate_lessons.get_client", return_value=f):
        yield f


def _run(*args):
    out = StringIO()
    call_command("generate_lessons", "--delay", "0", *args, stdout=out, stderr=StringIO())
    return out.getvalue()


def test_creates_drafts_with_exercises_and_sequence_order(fake):
    _run("--surah", "3")
    lessons = Lesson.objects.filter(surah=3).order_by("order")
    assert lessons.exists()
    assert all(l.status == ContentStatus.DRAFT for l in lessons)
    assert all(l.order == 3000 + l.ayah_start for l in lessons)
    assert all(l.title.startswith("Surah 3 ·") and not l.surah_name_en for l in lessons)
    assert all(l.translation_source.provider_ref == "85" for l in lessons)
    assert Exercise.objects.filter(lesson__surah=3).exists()
    assert not Exercise.objects.exclude(status=ContentStatus.DRAFT).exists()
    # Lessons tile the surah without gaps.
    assert lessons[0].ayah_start == 1
    for a, b in zip(lessons, lessons[1:]):
        assert b.ayah_start == a.ayah_end + 1
    assert lessons.last().ayah_end == _Fake.SIZES[3]


def test_rerun_adds_nothing(fake):
    _run("--surah", "3")
    before = (Lesson.objects.count(), Exercise.objects.count())
    _run("--surah", "3")
    assert (Lesson.objects.count(), Exercise.objects.count()) == before


def test_existing_published_lesson_is_untouched_and_generation_starts_after_it(fake):
    fake.SIZES = {**_Fake.SIZES, 2: 40}
    curated = Lesson.objects.create(title="Al-Baqarah 1-5", surah=2, ayah_start=1, ayah_end=5,
                                    order=2001, status=ContentStatus.PUBLISHED)
    snapshot = Lesson.objects.filter(pk=curated.pk).values().get()
    _run("--surah", "2")
    assert Lesson.objects.filter(pk=curated.pk).values().get() == snapshot
    new = Lesson.objects.filter(surah=2).exclude(pk=curated.pk).order_by("ayah_start")
    assert new[0].ayah_start == 6
    assert all(l.ayah_start > 5 for l in new)


def test_covered_surah_creates_nothing(fake):
    Lesson.objects.create(title="Fatihah", surah=1, ayah_start=1, ayah_end=_Fake.SIZES[1],
                          status=ContentStatus.PUBLISHED)
    _run("--surah", "1")
    assert Lesson.objects.filter(surah=1).count() == 1


def test_dry_run_writes_nothing(fake):
    out = _run("--surah", "3", "--dry-run")
    assert "Dry run" in out and "new lessons" in out
    assert not Lesson.objects.exists() and not Surah.objects.exists()


def test_word_count_saved_and_only_words_counted(fake):
    _run("--surah", "3")
    expected = sum(len(v["words"]) for v in _structure(3, _Fake.SIZES[3], 5 + 3 % 4))
    assert Surah.objects.get(number=3).word_count == expected


def test_ranks_after_all_surahs_pin_fatihah_first(fake):
    out = _run()
    assert "Ranked 114" in out
    ranks = {s.number: s.shortest_rank for s in Surah.objects.all()}
    assert ranks[1] == 1 and sorted(ranks.values()) == list(range(1, 115))
    by_rank = sorted(Surah.objects.all(), key=lambda s: s.shortest_rank)
    rest = [(s.word_count, s.number) for s in by_rank[1:]]
    assert rest == sorted(rest)  # word count, ties by Mushaf number


def test_ranks_not_set_when_counts_incomplete():
    Surah.objects.create(number=1, word_count=29)
    assert compute_ranks() == 0
    assert Surah.objects.get(number=1).shortest_rank is None


def test_rank_recompute_is_safe_with_existing_ranks():
    for n in range(1, 115):
        Surah.objects.create(number=n, word_count=1000 - n, shortest_rank=n)
    assert compute_ranks() == 114  # reversed order must not hit the unique constraint
    assert Surah.objects.get(number=1).shortest_rank == 1
    assert Surah.objects.get(number=114).shortest_rank == 2


def test_retries_when_qf_is_unavailable(fake):
    real = fake.get_chapter_structure
    state = {"n": 0}

    def flaky(n):
        state["n"] += 1
        if state["n"] < 3:
            raise UpstreamError()
        return real(n)

    fake.get_chapter_structure = flaky
    with patch("apps.lessons.management.commands.generate_lessons.time.sleep"):
        _run("--surah", "3")
    assert state["n"] == 3 and Lesson.objects.filter(surah=3).exists()


def test_gives_up_with_a_clear_error_after_retries(fake):
    from django.core.management import CommandError

    fake.get_chapter_structure = lambda n: (_ for _ in ()).throw(UpstreamError())
    with patch("apps.lessons.management.commands.generate_lessons.time.sleep"), \
         pytest.raises(CommandError):
        _run("--surah", "3", "--retries", "1")
    assert not Lesson.objects.exists()


def test_rejects_bad_surah():
    from django.core.management import CommandError

    with pytest.raises(CommandError):
        _run("--surah", "115")
