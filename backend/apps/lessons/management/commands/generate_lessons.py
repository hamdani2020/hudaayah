"""Split surahs into DRAFT lessons with reference-only exercises (full-quran-path R6, R7).

    generate_lessons [--surah N] [--dry-run]

Safe to rerun: it only creates lessons for ayahs no lesson covers yet, and never
touches an existing lesson of any status. Everything it creates is `draft`; a
qualified reviewer approves it before it is published (R8).
QF is called once per surah, throttled and retried gently.
"""
from __future__ import annotations

import time

from django.core.management.base import BaseCommand, CommandError

from apps.common.errors import AppError
from apps.lessons.generation import (
    SURAH_COUNT,
    compute_ranks,
    plan_surah,
    size_flags,
    word_total,
    write_surah,
)
from apps.quran_content.client import get_client


class Command(BaseCommand):
    help = "Generate draft lessons and exercises for every surah (or one with --surah)."

    def add_arguments(self, parser):
        parser.add_argument("--surah", type=int, help="Only this surah (1-114).")
        parser.add_argument("--dry-run", action="store_true",
                            help="Report what would be created; write nothing.")
        parser.add_argument("--delay", type=float, default=0.3,
                            help="Seconds to wait between QF requests (default 0.3).")
        parser.add_argument("--retries", type=int, default=3,
                            help="Retries per surah when QF is unavailable (default 3).")

    def _structure(self, number: int, retries: int):
        client = get_client()
        for attempt in range(retries + 1):
            try:
                return client.get_chapter_structure(number)
            except AppError as exc:
                if exc.code != "upstream_unavailable" or attempt == retries:
                    raise CommandError(f"Surah {number}: QF error ({exc.code}).")
                wait = 2 ** attempt
                self.stderr.write(f"Surah {number}: QF unavailable, retrying in {wait}s.")
                time.sleep(wait)

    def handle(self, *args, **opts):
        only = opts["surah"]
        if only is not None and not 1 <= only <= SURAH_COUNT:
            raise CommandError("--surah must be between 1 and 114.")
        numbers = [only] if only else list(range(1, SURAH_COUNT + 1))
        dry = opts["dry_run"]

        all_plans: list[tuple[int, dict]] = []
        totals = {"lessons": 0, "exercises": 0}
        for i, number in enumerate(numbers):
            if i:
                time.sleep(opts["delay"])
            structure = self._structure(number, opts["retries"])
            plans = plan_surah(number, structure)
            sizes = [p["words"] for p in plans]
            span = f"{min(sizes)}-{max(sizes)} words" if sizes else "nothing new"
            self.stdout.write(
                f"Surah {number:>3}: {word_total(structure):>5} words, {len(structure):>3} ayahs"
                f" -> {len(plans):>3} new lessons ({span})"
            )
            all_plans.extend((number, p) for p in plans)
            if not dry:
                result = write_surah(number, structure, plans)
                totals["lessons"] += result["lessons"]
                totals["exercises"] += result["exercises"]

        flagged = size_flags([p for _, p in all_plans])
        self.stdout.write(f"\n{len(all_plans)} lessons planned.")
        if all_plans:
            longest = sorted(all_plans, key=lambda sp: -sp[1]["words"])[:5]
            self.stdout.write("Longest: " + ", ".join(
                f"{s}:{p['start']}-{p['end']} ({p['words']}w)" for s, p in longest))
        if flagged:
            self.stdout.write(f"{len(flagged)} outside 15-60 words (long single ayah or short run).")

        if dry:
            self.stdout.write(self.style.WARNING("Dry run: nothing was written."))
            return
        ranked = compute_ranks()
        self.stdout.write(self.style.SUCCESS(
            f"Created {totals['lessons']} draft lessons and {totals['exercises']} exercises."
            + (f" Ranked {ranked} surahs." if ranked else
               " Ranks need all 114 surahs; run without --surah once.")
        ))
