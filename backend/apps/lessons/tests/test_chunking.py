from apps.lessons.chunking import chunk_ayahs, uncovered_runs


def _words(chunks, counts):
    return [sum(counts[n] for n in range(a, b + 1)) for a, b in chunks]


def test_chunks_are_contiguous_cover_everything_and_stay_in_range():
    counts = {n: 5 + (n * 7) % 13 for n in range(1, 101)}
    chunks = chunk_ayahs(list(counts.items()))
    assert chunks[0][0] == 1 and chunks[-1][1] == 100
    for (_, e), (s, _) in zip(chunks, chunks[1:]):
        assert s == e + 1
    sizes = _words(chunks, counts)
    assert all(15 <= w <= 60 for w in sizes[:-1])
    assert all(w >= 15 for w in sizes)


def test_chunks_aim_for_about_forty_words():
    counts = {n: 10 for n in range(1, 41)}
    sizes = _words(chunk_ayahs(list(counts.items())), counts)
    assert set(sizes) == {40}


def test_one_long_ayah_stays_its_own_lesson():
    counts = {1: 20, 2: 130, 3: 20, 4: 20}
    chunks = chunk_ayahs(list(counts.items()))
    assert (2, 2) in chunks
    assert all(a != 2 or b == 2 for a, b in chunks)


def test_short_tail_merges_into_previous_chunk():
    counts = {1: 20, 2: 20, 3: 20, 4: 5}
    chunks = chunk_ayahs(list(counts.items()))
    assert chunks == [(1, 2), (3, 4)]  # 40 + 25: the 5-word tail joined ayah 3
    assert _words(chunks, counts) == [40, 25]


def test_surah_shorter_than_minimum_is_one_chunk():
    assert chunk_ayahs([(1, 4), (2, 4), (3, 4)]) == [(1, 3)]
    assert chunk_ayahs([(1, 3)]) == [(1, 1)]


def test_empty_input():
    assert chunk_ayahs([]) == []


def test_run_starting_at_ayah_six_keeps_numbers():
    counts = {n: 12 for n in range(6, 40)}
    chunks = chunk_ayahs(list(counts.items()))
    assert chunks[0][0] == 6 and chunks[-1][1] == 39


def test_uncovered_runs_skip_curated_ranges():
    assert uncovered_runs(286, set(range(1, 6))) == [list(range(6, 287))]
    assert uncovered_runs(7, set(range(1, 8))) == []
    assert uncovered_runs(10, {4, 5}) == [[1, 2, 3], [6, 7, 8, 9, 10]]
