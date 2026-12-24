from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
from django.test import TestCase

from apps.lessons.models import Surah


class SurahModelTests(TestCase):
    def test_number_is_unique(self):
        Surah.objects.create(number=1)
        with self.assertRaises(IntegrityError), transaction.atomic():
            Surah.objects.create(number=1)

    def test_number_range_validated(self):
        for bad in (0, 115):
            with self.assertRaises(ValidationError):
                Surah(number=bad).full_clean()
        Surah(number=114).full_clean()

    def test_shortest_rank_is_unique_when_set(self):
        Surah.objects.create(number=1, shortest_rank=1)
        with self.assertRaises(IntegrityError), transaction.atomic():
            Surah.objects.create(number=2, shortest_rank=1)
        # Unset ranks do not collide.
        Surah.objects.create(number=3)
        Surah.objects.create(number=4)

    def test_default_order_is_mushaf(self):
        Surah.objects.create(number=3)
        Surah.objects.create(number=1)
        self.assertEqual(list(Surah.objects.values_list("number", flat=True)), [1, 3])
