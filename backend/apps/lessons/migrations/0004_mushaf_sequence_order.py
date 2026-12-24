"""Lesson.order becomes the Mushaf sequence index: surah * 1000 + ayah_start.

Relative order of existing lessons is unchanged. IDs and learner progress are untouched.
"""
from django.db import migrations
from django.db.models import F


def to_sequence(apps, schema_editor):
    Lesson = apps.get_model("lessons", "Lesson")
    Lesson.objects.update(order=F("surah") * 1000 + F("ayah_start"))


class Migration(migrations.Migration):
    dependencies = [("lessons", "0003_surah")]
    operations = [migrations.RunPython(to_sequence, migrations.RunPython.noop)]
