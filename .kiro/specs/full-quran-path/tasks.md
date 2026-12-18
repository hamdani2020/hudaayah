# Tasks — Full Quran Path

Nothing here is started. Review requirements and design first.

## Kiro tasks — backend
- [x] F1 Production switch: cache keys include `QF_ENV`; verify token, chapters, verses,
      audio on production for 1, 2, 78–114. If 403, move to granular scopes. (R1)
- [x] F2 Spike: confirm `verses/by_chapter` (words + translation), word counts, and
      ruku/pause markers on production. Record findings in design.md. (R2, R6)
- [x] F3 `Surah` model + migration; cache-key tests. (R3, R8)
- [x] F4 Remove locking: `lesson_states` without `locked`, drop `is_lesson_unlocked` and
      the `LessonLocked` check; update tests. (R5)
- [x] F5 `GET /surahs/`, `GET /surahs/{n}/lessons/`, `GET /learn/`; ownership and
      published-only tests. (R2, R4)
- [x] F6 `GET /surahs/{n}/ayahs/` paged reader content + chapter audio; QF error
      handling and cache tests. (R2)
- [x] F7 Exercise reference resolver (literal tokens and references); convert the
      Al-Fatihah word-order seed and add a data migration that drops the Arabic tokens
      without a backup. (R7, R9)
- [x] F8 `generate_lessons` command: chunking, rank computation, idempotency,
      `--dry-run`, throttling; unit tests for chunk edge cases (long ayah, short tail,
      Al-Baqarah from ayah 6). (R6)
- [x] F9 Exercise generators (listening recall, word order, vocabulary with distractor
      filters) + grading tests. (R7)
- [x] F10 Admin "Publish surah" action with reviewer fields. (R8)
- [x] F12 Minimum app version check: backend returns a minimum supported version and the
      app shows an update prompt. Do before many surahs are published. (R10)
- [x] F11 Backend test run in Docker: `docker compose exec web python -m pytest -q` (the
      suite is pytest; `manage.py test` only finds 6 unittest cases). 164 pass. (all)

## Kiro tasks — mobile
- [x] M1 `SurahSummary` model, `surahsListProvider`, repository calls. (R2)
- [x] M2 `PathOrder` setting, `pathOrderProvider`, sort function with unit tests,
      `SurahOrderControl`. (R3)
- [x] M3 Read tab: surah rows, sort control on heading line, remove `Juz` chip and
      lock UI, last-read banner. (R2, R3, R5)
- [x] M4 Reader surah mode and `/reader/surah/:n`: paged loading, existing display and
      audio settings, visible Quran Foundation attribution. (R2)
- [x] M5 `LearnScreen` and `/learn` route: Review card, Continue card, surah sections,
      lazy lesson loading, "coming soon" rows. (R4)
- [x] M6 Home: replace `_JourneyList` with Continue card and link; push `/review`. (R4)
- [x] M7 Remove locked state and `lesson_locked_notice.dart`; update tests. (R5)
- [x] M9 App update prompt: call `GET /app-config/?version=<app version>` at start and show
      a gentle update prompt when `update_required` is true. (R10)
- [x] M10 Multiple choice shows `config.quran_word.arabic` (the word being asked about) as
      Quran text, separate from our prompt. Needed before generated lessons are published;
      older apps would show the question without the word. (R7)
- [x] M8 Widget tests for Read, Learn and the order control; `flutter analyze`; release
      build check. 106 tests pass, analyze clean, `flutter build apk --release` builds. (all)

## Content and review
- [ ] C1 Run `generate_lessons --dry-run` for all surahs; owner reviews the report
      (counts, sizes, longest chunks).
- [ ] C2 Generate drafts for the first batch (shortest surahs); reviewer checks
      lessons and exercises per surah. Drafts for all 114 surahs are generated (1,935
      lessons). Reviewer sheet: `manage.py review_report --surah N ...`. Waiting for the
      reviewer; see the generator findings below.
- [ ] C3 Set `MIN_SUPPORTED_APP_VERSION` to the release with M9 and M10, then publish reviewed surahs in "shortest first" order with the admin action.

### Generator fixes after the first-batch review sheet
Drafts were regenerated (1,935 lessons, 8,847 exercises) after these generator changes:
- Glosses made only of function words ("Indeed, We", "Did not", "against them") count as
  particles and are not used as targets or distractors.
- Words with the same meaning once prefixes and pronouns are ignored ("Allah" and
  "(is) Allah") are never used together.
- An answer of one question is never a distractor in another question of the lesson.
Still for the reviewer: near-synonyms with different words, and QF's own glosses.
Backup of the old draft rows: `~/hudaayah-drafts-before-regen.sql` (no Quran text).

## Steering
- [x] S1 Update product, tech, structure and quran-content-rules steering for the move
      out of the MVP.

## Launch
- [ ] L1 Confirm Privacy Policy and Terms of Use are published (see
      `play-console-readiness`) before the public release.

## Owner checks (on a phone)
- [ ] O1 Read tab: 114 surahs, tap opens the reader, sort control and filters combine,
      no lock messages, no `Juz` chip.
- [ ] O2 Sort choice is kept after closing the app; both tabs follow it.
- [ ] O3 Al-Baqarah reads in pages and plays audio; an unpublished surah is readable.
- [ ] O4 Learn tab: Review card, Continue card, expandable surahs, any lesson opens.
- [ ] O5 Testers' completed lessons still show as completed.
- [ ] O6 Play-store release with a first batch of published surahs.
