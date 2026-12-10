# Requirements — Full Quran Path

Status: **draft for review**. Hudaayah is leaving the MVP (Al-Fatihah + Al-Baqarah 1–5)
and going public on Google Play with Quran Foundation (QF) **production** access.
Goal: the whole Quran is readable, and lessons for every surah are generated, reviewed
and published step by step.

## R1 Production QF content
- The backend uses QF production hosts and credentials (`QF_ENV=production`). Pre-live
  and production credentials, tokens and caches never mix.
- Cached QF tokens and content are keyed by environment, so switching never serves
  pre-live data.
- Content stays cached for at most 1 week. Nothing is stored beyond what
  `quran-content-rules` allows.

## R2 Read tab: all 114 surahs, one row per surah
- The Read tab lists **surahs** (not lessons). All 114 are listed and readable, whether
  or not they have published lessons.
- Tapping a surah opens the reader on that surah directly. It never opens a lesson
  list in between.
- A surah with no published lessons is still readable and listenable.
- Long surahs load in pages as the learner scrolls (Al-Baqarah has 286 ayahs).
- Search by English name or meaning. Filter chips: `All`, `Makki`, `Madani`,
  `Bookmarked`. The `Juz` chip is removed.
- Each row shows the Mushaf number, names, meaning, ayah count, revelation place, and
  lessons completed out of lessons published (hidden when none are published).
- No lock messages. Every published surah and lesson is open.

## R3 Choose the surah order (on the Read tab)
- A sort control sits on the "Sacred Chapters" heading line, separate from the filter
  chips. Options: **Shortest first** and **Mushaf order**.
- Sort and filters combine (for example Makki surahs, shortest first).
- **Shortest first**: by total word count, smallest first. Ties break by Mushaf number.
  Al-Fatihah is pinned first.
- **Mushaf order**: surah 1 to 114.
- Sorting happens on the phone from numbers the backend sends. The choice is saved on
  the phone and kept after closing the app. The default is Shortest first.

## R4 Learn tab: all lessons
- The third tab, labelled **Learn**, becomes the lessons screen.
- Top of the screen: a **Review** card ("N words to review", opens the review session)
  and a **Continue** card (the next unfinished lesson in the learner's chosen order).
- Below: surahs in the chosen order, each with a progress line. A surah expands to its
  lessons, each with its state: completed, in progress, or available.
- It follows the same order setting as the Read tab and shows the same sort control.
- Only published lessons appear. Lessons load per surah, not all at once.
- The Home tab keeps its focus card and streak. Its full lesson list is replaced by a
  "Continue" card and a link to the Learn tab.
- Back from the Learn tab goes to Home, as for the other tabs.

## R5 Free jump-ahead
- The server no longer locks lessons. States are `completed`, `in_progress`, `available`.
- Opening any published lesson works. XP, streak and daily goal rules do not change.
- Older app versions that show locks simply see nothing locked.

## R6 Lesson generation
- A management command splits every surah into draft lessons.
- A lesson never crosses a surah boundary. Size is by word count: target about 40
  words, between 15 and 60. One ayah longer than the maximum stays its own lesson.
  A final chunk below the minimum merges into the previous one.
- Existing curated lessons are kept: Al-Fatihah 1:1–7 and Al-Baqarah 2:1–5. Generated
  lessons for Al-Baqarah start at ayah 6. Lesson IDs and learner progress are untouched.
- The command is idempotent. Re-running it does not duplicate or overwrite lessons,
  and it never touches published or reviewed lessons.
- Everything it creates is a **draft**.

## R7 Generated exercises
- Only the three existing types: `multiple_choice`, `word_order`, `listening_recall`.
- Each lesson gets listening recall, word order and vocabulary multiple choice,
  built from QF word-by-word data.
- **Stored data holds references only**: verse keys, word positions, option IDs. Quran
  Arabic and translation text are never stored. The server resolves the text from QF
  when it serves an exercise.
- Word order is built from whole ayahs of 4 to 8 words (QF exposes no pause markers
  inside an ayah, so phrases are not used). It only asks the learner to rebuild the
  original sequence.
- Vocabulary distractors come from the same lesson or surah, have a different gloss
  from the answer, are never particles, and are not already chosen. Options keep a
  stable order per exercise. Near-synonyms are caught by the reviewer (R8), not by the
  generator.
- Grading stays server-side. Feedback stays gentle.

## R8 Review and publishing
- Generated lessons stay `draft`/`in_review` until a qualified reviewer approves them.
- Publishing is per surah, in the "shortest first" order, using an admin action that
  records who reviewed it and when.
- Quran text, translation, word-by-word data and audio come from QF and are not
  re-verified by the reviewer. The reviewer checks what Hudaayah produces from them:
  lesson boundaries, word-order answers, vocabulary glosses and
  distractors (including near-synonyms), our own prompts and hints, and that Arabic,
  translation and our text stay visibly separate.
- Published lessons are never changed in place by the generator.
- Surahs that are not published stay readable (R2) and show no lesson progress.

## R9 Existing content cleanup
- The seeded word-order exercise for Al-Fatihah stores Arabic words in its `tokens`.
  It is converted to references and resolved from QF at runtime (R7), so seeds hold no
  Quran text. No copy of the old Arabic tokens is kept in the repo or database; git
  history is the only record.

## R10 Compatibility and scale
- `GET /lessons/` and `GET /progress/summary` keep working for installed app versions.
  Because unreviewed lessons stay unpublished, these lists only grow as surahs are
  published.
- New endpoints use pagination or per-surah loading. No endpoint returns every lesson
  with live QF content.
- QF requests during generation are throttled and retried gently. Learner requests do
  not trigger bulk generation.

## Out of scope
Hadith, tafsir, AI tutor, speech scoring, social features, leaderboards, offline
downloads, Juz-based grouping, a word-level vocabulary track, bookmarks (the chip
stays as it is), and badges beyond XP and streak.
