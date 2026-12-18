"""Resolve exercise references to client-facing config at serve time.

Stored exercises hold references only (verse keys, word positions, opaque option and
token IDs). Quran Arabic and translation text are fetched from QF through the adapter
(cached <= 1 week) when an exercise is served, never stored (quran-content-rules).

Two shapes are accepted:
- legacy: `config` already holds literal `tokens` / `options` (our own text) and is
  returned as is;
- references: see `docs`/design "Generated exercise shape (references only)".

The answer key is never read here, and the correct option/token is not identifiable
from what is returned (IDs are opaque; display order is shuffled with a seed derived
from the exercise ID, so it is stable per exercise).
"""
from __future__ import annotations

import random

from apps.quran_content.client import get_client

from .models import Exercise, ExerciseType


def _shuffled(items: list, exercise: Exercise, salt: str) -> list:
    out = list(items)
    rng = random.Random(f"{exercise.pk}:{salt}")
    rng.shuffle(out)
    if len(out) > 1 and out == list(items):
        # Never show a word-order exercise already solved.
        out = out[1:] + out[:1]
    return out


def _words_by_position(verse_key: str) -> dict[int, dict]:
    verse = (get_client().get_word_by_word(verse_key) or {}).get("verse", {})
    return {
        w.get("position"): w
        for w in verse.get("words", [])
        if w.get("char_type_name") == "word"
    }


def _word_arabic(word: dict) -> str:
    return word.get("text_qpc_hafs") or word.get("text_uthmani") or word.get("text") or ""


def is_reference_exercise(exercise: Exercise) -> bool:
    cfg, refs = exercise.config or {}, exercise.content_references or {}
    if exercise.type == ExerciseType.WORD_ORDER:
        return "token_ids" in cfg and "word_positions" in refs
    if exercise.type == ExerciseType.MULTIPLE_CHOICE:
        return "option_ids" in cfg and "word_position" in refs
    return False


def resolve_config(exercise: Exercise) -> dict:
    """Client-safe config for `exercise`."""
    cfg = dict(exercise.config or {})
    refs = exercise.content_references or {}

    if exercise.type == ExerciseType.LISTENING_RECALL:
        if "verse_key" not in cfg and refs.get("verse_key"):
            cfg["verse_key"] = refs["verse_key"]
        return cfg

    if not is_reference_exercise(exercise):
        return cfg  # legacy literal config

    if exercise.type == ExerciseType.WORD_ORDER:
        words = _words_by_position(refs["verse_key"])
        tokens = [
            {"id": token_id, "text": _word_arabic(words.get(position, {}))}
            for token_id, position in zip(cfg["token_ids"], refs["word_positions"])
        ]
        return {
            "prompt": cfg.get("prompt", ""),
            "tokens": _shuffled(tokens, exercise, "tokens"),
        }

    # multiple_choice (vocabulary): option_ids[0] is the target, the rest follow the
    # order of refs["distractors"].
    targets = [(refs["verse_key"], refs["word_position"])] + [
        (d["verse_key"], d["position"]) for d in refs.get("distractors", [])
    ]
    cache: dict[str, dict[int, dict]] = {}

    def word(verse_key: str, position: int) -> dict:
        if verse_key not in cache:
            cache[verse_key] = _words_by_position(verse_key)
        return cache[verse_key].get(position, {})

    options = [
        {"id": option_id,
         "text": ((word(vk, pos).get("translation") or {}).get("text") or "").strip()}
        for option_id, (vk, pos) in zip(cfg["option_ids"], targets)
    ]
    return {
        "prompt": cfg.get("prompt", ""),
        "options": _shuffled(options, exercise, "options"),
        # The Quran word being asked about. Own layer: the app shows it as Quran text.
        "quran_word": {"arabic": _word_arabic(word(*targets[0]))},
    }


def public_references(exercise: Exercise) -> dict:
    """References safe to show a client. Answer-revealing ones are removed."""
    refs = exercise.content_references or {}
    if exercise.type == ExerciseType.MULTIPLE_CHOICE and is_reference_exercise(exercise):
        return {}
    if exercise.type == ExerciseType.WORD_ORDER and is_reference_exercise(exercise):
        return {"verse_key": refs.get("verse_key")}
    return refs
