"""Exercise generators: references only, fair distractors, determinism (R7)."""
import json

import pytest

from apps.exercises.generators import generate_for_lesson, gloss_core, is_particle


def _verse(surah, n, glosses, letters=4):
    return {
        "verse_key": f"{surah}:{n}", "verse_number": n, "ruku": 1,
        "words": [{"position": i + 1, "gloss": g, "letters": letters}
                  for i, g in enumerate(glosses)],
    }


def _structure():
    return [
        _verse(3, 1, ["alpha", "beta", "gamma", "delta", "epsilon"]),
        _verse(3, 2, ["zeta", "eta"]),
        _verse(3, 3, ["theta", "iota", "kappa", "lambda", "mu", "nu", "xi", "omicron"]),
        _verse(3, 4, ["pi", "rho", "sigma", "tau", "upsilon", "phi", "chi", "psi", "omega"]),
        _verse(3, 5, ["and", "in", "of", "alpha"]),
    ]


def test_output_is_references_only():
    items = generate_for_lesson(3, 1, 4, _structure())
    blob = json.dumps(items)
    assert "gloss" not in blob and "alpha" not in blob and "text" not in blob.replace("content_references", "")
    for item in items:
        assert set(item) == {"type", "config", "content_references", "answer_key", "position"}


def test_positions_are_sequential_and_types_ordered():
    items = generate_for_lesson(3, 1, 4, _structure())
    assert [i["position"] for i in items] == list(range(1, len(items) + 1))
    types = [i["type"] for i in items]
    assert types[-1] == "listening_recall"
    assert types.index("word_order") > types.index("multiple_choice")


def test_word_order_uses_whole_ayahs_of_four_to_eight_words():
    items = [i for i in generate_for_lesson(3, 1, 5, _structure()) if i["type"] == "word_order"]
    assert items
    structure = {v["verse_key"]: v for v in _structure()}
    for item in items:
        refs = item["content_references"]
        words = structure[refs["verse_key"]]["words"]
        assert 4 <= len(words) <= 8
        assert refs["word_positions"] == [w["position"] for w in words]
        ids = item["config"]["token_ids"]
        assert item["answer_key"]["correct_order"] == ids and len(set(ids)) == len(ids)


def test_token_ids_do_not_reveal_order():
    items = [i for i in generate_for_lesson(3, 1, 5, _structure()) if i["type"] == "word_order"]
    for item in items:
        ids = item["config"]["token_ids"]
        assert not any(i in {f"t{n}" for n in range(10)} for i in ids)  # opaque, not t1..tn
        assert all(len(i) == 5 and i.startswith("t") for i in ids)


def test_vocabulary_distractors_are_fair():
    structure = _structure()
    gloss = {(v["verse_key"], w["position"]): w["gloss"] for v in structure for w in v["words"]}
    items = [i for i in generate_for_lesson(3, 1, 4, structure) if i["type"] == "multiple_choice"]
    assert items
    for item in items:
        refs = item["content_references"]
        target = (refs["verse_key"], refs["word_position"])
        picks = [target] + [(d["verse_key"], d["position"]) for d in refs["distractors"]]
        glosses = [gloss[p] for p in picks]
        assert len(picks) == 4 and len(set(glosses)) == 4  # all different glosses
        assert len(set(picks)) == 4
        assert not any(is_particle({"gloss": g, "letters": 4}) for g in glosses)
        assert len(item["config"]["option_ids"]) == 4
        assert item["answer_key"]["correct_option_id"] == item["config"]["option_ids"][0]


@pytest.mark.parametrize("gloss", [
    "Indeed, We", "Did not", "And not", "Except", "against them", "(of) this", "and what",
    "those who", "And", "(of)",
])
def test_function_phrases_are_particles(gloss):
    assert is_particle({"gloss": gloss, "letters": 5})


@pytest.mark.parametrize("gloss", [
    "to your Lord", "So pray", "the one cut off", "We have given you", "mankind",
    "(the) religion", "and the Victory",
])
def test_content_phrases_are_not_particles(gloss):
    assert not is_particle({"gloss": gloss, "letters": 5})


def test_gloss_core_ignores_prefixes_and_brackets():
    assert gloss_core("and the Victory") == gloss_core("(the) Victory") == "victory"
    assert gloss_core("(of) mankind") == gloss_core("mankind")
    assert gloss_core("to your Lord") == gloss_core("your Lord") == gloss_core("Lord")
    assert gloss_core("(is) Allah") == gloss_core("Allah")
    assert gloss_core("Their familiarity") == gloss_core("For (the) familiarity")
    assert gloss_core("We have given you") != gloss_core("your enemy")


def test_particles_are_excluded():
    assert is_particle({"gloss": "And", "letters": 3})
    assert is_particle({"gloss": "", "letters": 5})
    assert is_particle({"gloss": "mercy", "letters": 2})
    assert not is_particle({"gloss": "mercy", "letters": 4})


def test_word_with_repeated_gloss_in_lesson_is_not_a_target():
    structure = [_verse(3, 1, ["alpha", "alpha", "beta", "gamma", "delta"]),
                 _verse(3, 2, ["zeta", "eta", "theta", "iota"])]
    for item in generate_for_lesson(3, 1, 2, structure):
        if item["type"] == "multiple_choice":
            refs = item["content_references"]
            assert not (refs["verse_key"] == "3:1" and refs["word_position"] in (1, 2))


def test_no_vocab_when_not_enough_distractors():
    structure = [_verse(3, 1, ["alpha", "beta"])]
    assert not [i for i in generate_for_lesson(3, 1, 1, structure) if i["type"] == "multiple_choice"]


def test_listening_recall_picks_shortest_ayah_in_lesson():
    items = generate_for_lesson(3, 1, 4, _structure())
    assert items[-1]["content_references"] == {"verse_key": "3:2"}


def test_generation_is_deterministic():
    assert generate_for_lesson(3, 1, 4, _structure()) == generate_for_lesson(3, 1, 4, _structure())


def test_answers_of_one_question_are_never_distractors_in_another():
    structure = [
        _verse(3, 1, ["alpha", "beta", "gamma", "delta", "epsilon", "zeta"]),
        _verse(3, 2, ["eta", "theta", "iota", "kappa", "lambda", "mu"]),
        _verse(3, 3, ["nu", "xi", "omicron", "pi", "rho", "sigma"]),
        _verse(3, 4, ["tau", "upsilon", "phi", "chi", "psi", "omega"]),
    ]
    gloss = {(v["verse_key"], w["position"]): w["gloss"] for v in structure for w in v["words"]}
    items = [i for i in generate_for_lesson(3, 1, 4, structure) if i["type"] == "multiple_choice"]
    assert len(items) >= 2
    answers = {gloss[(i["content_references"]["verse_key"], i["content_references"]["word_position"])]
               for i in items}
    for item in items:
        refs = item["content_references"]
        for d in refs["distractors"]:
            assert gloss[(d["verse_key"], d["position"])] not in answers


def test_glosses_with_the_same_meaning_are_not_used_together():
    structure = [
        _verse(3, 1, ["the Victory", "mercy", "light", "guidance", "path", "book"]),
        _verse(3, 2, ["and the Victory", "(the) Victory", "sky", "earth", "sea", "night"]),
    ]
    gloss = {(v["verse_key"], w["position"]): w["gloss"] for v in structure for w in v["words"]}
    for item in generate_for_lesson(3, 1, 2, structure):
        if item["type"] != "multiple_choice":
            continue
        refs = item["content_references"]
        picks = [(refs["verse_key"], refs["word_position"])] + [
            (d["verse_key"], d["position"]) for d in refs["distractors"]]
        cores = [gloss_core(gloss[p]) for p in picks]
        assert len(set(cores)) == len(cores)
