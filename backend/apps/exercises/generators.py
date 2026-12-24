"""Draft exercise generators (full-quran-path R7).

Pure functions over QF word structure (see `QuranFoundationClient.get_chapter_structure`).
They produce REFERENCES ONLY: verse keys, word positions and opaque option/token IDs.
No Quran Arabic or translation text is returned or stored. The resolver turns the
references into text when an exercise is served.

Output is deterministic for a given lesson, so reruns give the same exercises.
A qualified reviewer checks every generated exercise before publishing (R8).
"""
from __future__ import annotations

import random
import re

from .models import ExerciseType

WORD_ORDER_MIN_WORDS = 4
WORD_ORDER_MAX_WORDS = 8
MAX_WORD_ORDER = 2
MAX_VOCAB = 3
DISTRACTORS = 3

# Function words in QF's English glosses. A gloss made only of these (for example
# "Indeed, We", "Did not", "against them", "(of) this") is a particle phrase and makes
# a poor vocabulary question.
FUNCTION_WORDS = frozenset({
    "and", "or", "but", "so", "then", "thus", "indeed", "verily", "surely", "certainly",
    "if", "when", "while", "until", "than", "as", "that", "those", "these", "this", "who",
    "whom", "which", "what", "whoever", "whatever", "o", "oh", "not", "no", "nor", "never",
    "did", "do", "does", "didnt", "is", "are", "was", "were", "be", "been", "has", "have",
    "had", "will", "shall", "would", "can", "except", "without", "of", "in", "on", "upon",
    "over", "under", "to", "from", "with", "by", "for", "at", "about", "against", "between",
    "among", "after", "before", "the", "a", "an", "it", "its", "he", "she", "they", "we",
    "you", "i", "me", "him", "her", "them", "us", "his", "their", "our", "your", "my",
    "there", "here", "also", "only", "all", "any", "some", "such",
})
# Words ignored when deciding whether two glosses mean the same thing, so that
# "and the Victory", "(the) Victory" and "the Victory" count as one.
_PREFIX_WORDS = frozenset({
    "and", "so", "then", "the", "a", "an", "of", "in", "to", "with", "by", "for", "from", "on",
    "is", "are", "was", "were", "be", "his", "her", "its", "their", "our", "your", "my",
})
MIN_CONTENT_LETTERS = 3  # Arabic words of 1-2 letters are particles/prepositions.

_NON_WORD = re.compile(r"[^\w\s]", re.UNICODE)


def _tokens(gloss: str) -> list[str]:
    return _NON_WORD.sub(" ", (gloss or "").lower()).split()


def _norm(gloss: str) -> str:
    return " ".join(_tokens(gloss))


def gloss_core(gloss: str) -> str:
    """The gloss without prefixes and brackets: what the word means, for comparing."""
    return " ".join(t for t in _tokens(gloss) if t not in _PREFIX_WORDS)


def is_particle(word: dict) -> bool:
    tokens = _tokens(word.get("gloss", ""))
    if not tokens:
        return True  # no gloss: cannot ask about it
    if all(t in FUNCTION_WORDS for t in tokens):
        return True
    return word.get("letters", 0) < MIN_CONTENT_LETTERS


def _spaced(items: list, count: int) -> list:
    """`count` items spread evenly across `items`, in order."""
    if count <= 0 or not items:
        return []
    if len(items) <= count:
        return list(items)
    step = len(items) / count
    return [items[int(i * step + step / 2)] for i in range(count)]


def _opaque_ids(rng: random.Random, count: int, prefix: str) -> list[str]:
    seen: list[str] = []
    while len(seen) < count:
        candidate = f"{prefix}{rng.randrange(16**4):04x}"
        if candidate not in seen:
            seen.append(candidate)
    return seen


def listening_recall(verses: list[dict]) -> dict | None:
    """One listening exercise on the shortest ayah of the lesson (first wins on ties)."""
    if not verses:
        return None
    pick = min(verses, key=lambda v: (len(v["words"]), v["verse_number"]))
    return {
        "type": ExerciseType.LISTENING_RECALL,
        "config": {"prompt": "Listen to this ayah and recite it from memory, then mark how you did."},
        "content_references": {"verse_key": pick["verse_key"]},
        "answer_key": {},
    }


def word_orders(verses: list[dict], rng: random.Random) -> list[dict]:
    """Whole-ayah word-order exercises for ayahs of 4 to 8 words (never phrases)."""
    eligible = [
        v for v in verses
        if WORD_ORDER_MIN_WORDS <= len(v["words"]) <= WORD_ORDER_MAX_WORDS
    ]
    out = []
    for verse in _spaced(eligible, MAX_WORD_ORDER):
        positions = [w["position"] for w in verse["words"]]
        ids = _opaque_ids(rng, len(positions), "t")
        out.append({
            "type": ExerciseType.WORD_ORDER,
            "config": {"prompt": "Put the words of this ayah back in their original order.",
                       "token_ids": ids},
            "content_references": {"verse_key": verse["verse_key"], "word_positions": positions},
            "answer_key": {"correct_order": ids},
        })
    return out


def vocabulary(lesson_verses: list[dict], surah_verses: list[dict], rng: random.Random) -> list[dict]:
    """Vocabulary multiple choice: pick the meaning of one word.

    Targets: content words of the lesson whose meaning is unique within the lesson.
    Distractors: other content words from the lesson first, then the surah, with a
    different meaning (gloss core) from the target and from each other. A word that is
    the answer to any question of this lesson is never used as a distractor, so one
    question cannot give away another. Near-synonyms are left to the reviewer.
    """
    def entries(verses):
        for v in verses:
            for w in v["words"]:
                if not is_particle(w):
                    yield {"verse_key": v["verse_key"], "position": w["position"],
                           "core": gloss_core(w["gloss"])}

    lesson_words = list(entries(lesson_verses))
    counts: dict[str, int] = {}
    for w in lesson_words:
        counts[w["core"]] = counts.get(w["core"], 0) + 1
    targets = _spaced([w for w in lesson_words if counts[w["core"]] == 1], MAX_VOCAB)
    answer_cores = {t["core"] for t in targets}

    lesson_keys = {(w["verse_key"], w["position"]) for w in lesson_words}
    surah_only = [w for w in entries(surah_verses) if (w["verse_key"], w["position"]) not in lesson_keys]

    out = []
    for target in targets:
        chosen: list[dict] = []
        used = {target["core"]} | answer_cores
        for pool in (lesson_words, surah_only):
            candidates = [w for w in pool if w["core"] not in used]
            rng.shuffle(candidates)
            for cand in candidates:
                if cand["core"] in used:
                    continue
                chosen.append(cand)
                used.add(cand["core"])
                if len(chosen) == DISTRACTORS:
                    break
            if len(chosen) == DISTRACTORS:
                break
        if len(chosen) < DISTRACTORS:
            continue  # not enough fair distractors: skip rather than ask a weak question
        ids = _opaque_ids(rng, 1 + DISTRACTORS, "o")
        out.append({
            "type": ExerciseType.MULTIPLE_CHOICE,
            "config": {"prompt": "What does this word mean?", "option_ids": ids},
            "content_references": {
                "verse_key": target["verse_key"],
                "word_position": target["position"],
                "distractors": [{"verse_key": c["verse_key"], "position": c["position"]}
                                for c in chosen],
            },
            "answer_key": {"correct_option_id": ids[0]},
        })
    return out


def generate_for_lesson(
    surah: int, ayah_start: int, ayah_end: int, structure: list[dict]
) -> list[dict]:
    """Ordered exercise definitions (with `position`) for one lesson.

    Order: vocabulary, word order, then listening recall.
    """
    lesson_verses = [v for v in structure if ayah_start <= v["verse_number"] <= ayah_end]
    rng = random.Random(f"{surah}:{ayah_start}:{ayah_end}")
    items = [
        *vocabulary(lesson_verses, structure, rng),
        *word_orders(lesson_verses, rng),
    ]
    recall = listening_recall(lesson_verses)
    if recall:
        items.append(recall)
    for position, item in enumerate(items, start=1):
        item["position"] = position
    return items
