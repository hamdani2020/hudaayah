"""Split a run of ayahs into lesson-sized chunks by word count (full-quran-path R6).

Pure functions; no QF or database access.
"""
from __future__ import annotations

TARGET_WORDS = 40
MIN_WORDS = 15
MAX_WORDS = 60


def chunk_ayahs(
    ayahs: list[tuple[int, int]],
    target: int = TARGET_WORDS,
    minimum: int = MIN_WORDS,
    maximum: int = MAX_WORDS,
) -> list[tuple[int, int]]:
    """`ayahs` is `[(ayah_number, word_count)]`, consecutive and ascending.

    Returns `[(ayah_start, ayah_end)]`. Rules:
    - A chunk grows until adding the next ayah would move it away from `target`, or
      past `maximum`. A chunk below `minimum` keeps growing.
    - One ayah longer than `maximum` is its own chunk.
    - A final chunk below `minimum` merges into the previous one.
    - A run shorter than `minimum` in total stays one chunk.
    """
    chunks: list[list[int]] = []  # [start, end, words]
    for number, words in ayahs:
        if not chunks:
            chunks.append([number, number, words])
            continue
        start, _end, current = chunks[-1]
        total = current + words
        close = (
            total > maximum
            or (current >= minimum and abs(total - target) > abs(current - target))
        )
        if close:
            chunks.append([number, number, words])
        else:
            chunks[-1][1] = number
            chunks[-1][2] = total
    if len(chunks) > 1 and chunks[-1][2] < minimum:
        tail = chunks.pop()
        chunks[-1][1] = tail[1]
        chunks[-1][2] += tail[2]
    return [(c[0], c[1]) for c in chunks]


def uncovered_runs(ayah_count: int, covered: set[int]) -> list[list[int]]:
    """Maximal runs of consecutive ayah numbers 1..ayah_count not in `covered`."""
    runs: list[list[int]] = []
    for n in range(1, ayah_count + 1):
        if n in covered:
            continue
        if runs and runs[-1][-1] == n - 1:
            runs[-1].append(n)
        else:
            runs.append([n])
    return runs
