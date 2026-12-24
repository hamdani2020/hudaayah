"""Convert literal Arabic word-order tokens to references (full-quran-path R9).

Old rows stored the Arabic words in `config["tokens"]`. They become opaque token IDs
plus word positions of the verse in `content_references`; the Arabic is resolved from
QF when the exercise is served. The old Arabic tokens are dropped and not backed up
(git history is the only record). The reverse is a no-op: the text cannot be restored.
"""
import secrets

from django.db import migrations


def to_references(apps, schema_editor):
    Exercise = apps.get_model("exercises", "Exercise")
    for ex in Exercise.objects.filter(type="word_order"):
        config = ex.config or {}
        tokens = config.get("tokens")
        refs = ex.content_references or {}
        key = ex.answer_key or {}
        verse_key = refs.get("verse_key")
        if not tokens or not verse_key or "token_ids" in config:
            continue
        # The seeded tokens are the ayah's words in reading order: positions 1..n.
        old_ids = [t["id"] for t in tokens]
        new_ids = []
        while len(new_ids) < len(old_ids):
            candidate = secrets.token_hex(2)
            if candidate not in new_ids:
                new_ids.append(candidate)
        mapping = dict(zip(old_ids, new_ids))
        ex.config = {"prompt": config.get("prompt", ""), "token_ids": new_ids}
        ex.content_references = {
            "verse_key": verse_key,
            "word_positions": list(range(1, len(old_ids) + 1)),
        }
        ex.answer_key = {
            "correct_order": [mapping[i] for i in key.get("correct_order", old_ids)]
        }
        ex.save(update_fields=["config", "content_references", "answer_key"])


class Migration(migrations.Migration):
    dependencies = [("exercises", "0001_initial")]
    operations = [migrations.RunPython(to_references, migrations.RunPython.noop)]
