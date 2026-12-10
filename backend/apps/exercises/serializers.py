from rest_framework import serializers

from .models import Exercise
from .resolver import public_references, resolve_config


class ExerciseSerializer(serializers.ModelSerializer):
    """Client-facing exercise. CRITICAL: never expose `answer_key`.

    `config` is resolved from QF references at serve time (see resolver.py).
    """

    config = serializers.SerializerMethodField()
    content_references = serializers.SerializerMethodField()

    class Meta:
        model = Exercise
        fields = ["id", "lesson", "type", "position", "config", "content_references"]
        read_only_fields = fields

    def get_config(self, exercise) -> dict:
        return resolve_config(exercise)

    def get_content_references(self, exercise) -> dict:
        return public_references(exercise)
