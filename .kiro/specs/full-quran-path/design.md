# Design — Full Quran Path

## Current state (checked in code)
- Read tab (`SurahSelectionScreen`, `/surah`) lists lessons from `GET /lessons/`; tap →
  `/reader/<lessonId>`. Filter chips include stubs (`Bookmarked`, `Juz`).
- Third tab is labelled **Learn** but routes to `/review` (`ReviewSessionScreen`).
- Home has "Your Learning Journey", every lesson as a `LessonJourneyTile`.
- `lesson_states()` loads all published lessons per request and locks a lesson until
  the previous one is completed. `is_lesson_unlocked()` and `LessonLocked` use it.
- A lesson covers one surah ayah range. Surah names, meaning, ayah count and revelation
  place are copied onto each `Lesson`.
- `build_lesson_content()` makes 3 QF calls per ayah (word-by-word, translation, audio).
- QF client scope is `content`, which is a retained grant on this client.

## Backend

### Data
- New `Surah` model in `apps/lessons` (no new app): `number` (unique, 1–114),
  `word_count`, `shortest_rank`, `reviewed_by`, `reviewed_at`. No names or text.
  Names, meaning, revelation place and ayah count come from QF chapters through the
  adapter (cache ≤ 1 week). `word_count` and `shortest_rank` are our own numeric
  curriculum metadata, written by the generator.
- `Lesson` keeps its existing fields so installed apps keep working. `Lesson.order`
  becomes the **Mushaf sequence index** (surah, then ayah start). It is no longer a
  path or lock order. Existing lesson IDs and progress rows are unchanged.
- Cache keys for QF tokens and content include `QF_ENV`.

### Endpoints (all under `/api/v1/`, authenticated)
| Endpoint | Purpose |
| --- | --- |
| `GET /surahs/` | 114 rows: number, names, meaning, revelation, ayah_count, word_count, published_lessons, completed_lessons. Names from the QF chapters cache. |
| `GET /surahs/{n}/ayahs/?page=` | Reader content for a surah in pages (about 15 ayahs): Arabic, word-by-word, translation, audio refs, attribution. Same ayah shape as lesson content, so reader widgets are reused. Uses QF `verses/by_chapter` with words and the translation in one call per page. |
| `GET /surahs/{n}/lessons/` | Published lessons of one surah with per-lesson state. |
| `GET /learn/` | Review count, the continue lesson for the requested order, and per-surah progress. Takes `order=shortest|mushaf`. |
- `GET /lessons/` and `GET /progress/` stay for older apps. `lesson_states()` no
  longer produces `locked`; it is also split so per-surah queries do not scan every
  lesson.
- `is_lesson_unlocked()` and the `LessonLocked` check in `LessonDetailView` are removed.
- Reader audio for a whole surah reuses `get_chapter_audio`.
- **Verified on production (F1, F2):**
  - Token, chapters, verses, word-by-word, translation 85 and audio (reciter 7) work for
    surahs 1, 2, 78, 90, 100, 112, 114 and the sampled ayahs. No 403, so the retained
    `content` scope is enough.
  - `verses/by_chapter/{n}` accepts `words=true` and `translations=85` together. One call
    returns each ayah with its words and translation. `per_page` up to 300 works, so
    Al-Baqarah (286 ayahs) is one call; the reader still pages about 15 ayahs.
  - Word counts: words have `char_type_name` `word` or `end` (the ayah-number marker).
    Count only `word`. Al-Baqarah has 6116 words (6402 tokens including `end`).
  - Every ayah has `ruku_number`, a Quran-wide ruku index (Al-Baqarah spans 2 to 41).
    It marks ayah boundaries only. The API exposes no pause or waqf marker inside an
    ayah. Ruku is usable as a lesson break hint; phrase-level word order is **not**
    supported by the data.
  - Decision: word order uses whole ayahs of 4 to 8 words only (R7 phrase option unused).
  - A full generation run is about 114 chapter calls plus pages for long surahs, well
    inside normal throttling.

### Lesson generator (`manage.py generate_lessons [--surah N] [--dry-run]`)
1. Fetch each surah's verses with words from QF (throttled, retried, ≤ 1-week cache).
2. Write `Surah.word_count` and compute `shortest_rank` (word count, then number;
   Al-Fatihah pinned first).
3. Chunk ayahs by word budget (target 40, min 15, max 60). Skip existing ranges.
4. Create draft `Lesson` rows. The display title "Surah Name · ayahs a–b" is built when
   serving from the QF chapters cache, not stored (the stored title is a neutral
   "Surah N · ayahs a–b"). Also add the standard `ContentSource` links (translation 85,
   recitation 7).
5. Create draft exercises (R7). Identify each lesson by `(surah, ayah_start, ayah_end)`
   so reruns are idempotent. Never modify published lessons.

### Generated exercise shape (references only)
```
listening_recall  config {prompt}                      refs {verse_key}
word_order        config {prompt, token_ids:[w1..wn]}  refs {verse_key, word_positions:[...]}
                  answer_key {correct_order:[w1..wn]}
multiple_choice   config {prompt, option_ids:[...]}    refs {verse_key, word_position,
                  answer_key {correct_option_id}              distractors:[{verse_key,pos}]}
```
At serve time the server resolves each reference to text from QF (cached) and returns
the same client shape as today. `answer_key` is never serialised. Option order is
shuffled with a seed derived from the exercise ID, so it is stable per exercise.
- Distractor filter: same lesson or surah, different gloss, not a particle, not already
  chosen. Near-synonym checks are done by the reviewer.
- Existing seeded exercises keep working: the resolver accepts both literal `tokens`
  (legacy) and references. The Al-Fatihah word-order tokens are migrated to references
  (R9) through a data migration. The references are rebuilt from the verse key and word
  positions; the old Arabic tokens are dropped and not backed up (git history only).

### Review and publishing
- `PublishableModel` already provides draft → in_review → published.
- Admin action "Publish surah" sets all its lessons and exercises to published, and
  fills `Surah.reviewed_by` and `reviewed_at`. It refuses when `reviewed_by` is empty.
- `published_surahs()` stays the source for reciter lists.

## Mobile

### Navigation
| Tab | Route | Screen |
| --- | --- | --- |
| Home | `/home` | focus card, streak, Continue card, link to Learn |
| Read | `/surah` | `SurahSelectionScreen` (surah rows) |
| Learn | `/learn` | new `LearnScreen` |
| Profile | `/profile` | unchanged |
- `/review` becomes a pushed route (`context.push('/review')`) from the Learn Review
  card and from Home's "Review N words". Its "Back to home" button pops.
- New reader route `/reader/surah/:n` (surah, starting at ayah 1 or a given ayah).
  `/reader/:id` (lesson) is unchanged. Practice, completion and streak routes are
  unchanged.
- Back behaviour follows `navigation-and-shell`: Learn → Home; reader and review pop.

### Order setting
- `pathOrderProvider` (Riverpod `Notifier`) holds `PathOrder.shortestFirst | mushaf`,
  persisted in local settings next to the existing reading-view setting. Default
  `shortestFirst`.
- A shared `SurahOrderControl` widget (segmented, two options) is used on the Read
  heading line and on the Learn tab.
- Sorting is a pure function over `SurahSummary` (`wordCount`, `number`), with
  Al-Fatihah pinned first in shortest-first. Unit-tested.

### Read tab
- `SurahSelectionScreen` reads `surahsListProvider` (`GET /surahs/`), search and filter
  as today, then sorts. `Juz` chip removed. `SurahListTile` loses `lockedMessage` and
  shows lessons completed out of published.
- Resume banner = last surah being read (local), not a lesson.
- Reader screen gains a surah mode: loads pages from `/surahs/{n}/ayahs/` as the
  learner scrolls, with the existing display settings, audio and attribution.

### Learn tab
- `LearnScreen`: Review card, Continue card (`GET /learn/`), then a lazy list of surah
  sections in the chosen order. Expanding a section loads `/surahs/{n}/lessons/`.
- `LessonJourneyTile` is reused. `JourneyTileState.locked`, `lockedMessage`,
  `lesson_locked_notice.dart` and the `isLocked` flag are removed.
- Surahs with no published lessons show "Lessons coming soon" and open the reader.

### Home
- `_JourneyList` is replaced by a Continue card and a "See all lessons" link to
  `/learn`. The focus-card rule is unchanged.

## Adab and content separation
- Reader and lesson screens keep Arabic, translation and our own prompts visually
  separate, and credit Quran Foundation.
- Progress text is encouraging; no ranking or comparison between learners.
- Generated word-order never shows a rearranged ayah as a valid reading.

## Risks
- **Review capacity** limits how fast surahs go live. Mitigation: publish in
  shortest-first order; the rest stays readable.
- **Gloss quality** in generated vocabulary questions. Mitigation: filters, dry-run
  report, reviewer spot checks per surah.
- **Older app versions** keep calling `/lessons/` and `/progress/`. These stay
  small while few lessons are published. If many lessons are published before most
  users update, add a minimum-version prompt.
- **QF terms for word counts and ranks.** They are numbers, not text, but confirm with
  QF if there is doubt.
- **Production scope.** `content` is a retained grant. If production calls return 403,
  switch to the granular `content.*.read` scopes.

## Backend implementation notes (F1–F12)
- `Lesson.order` is `surah * 1000 + ayah_start` (migration `lessons.0004`). Seeds use it.
- Generated lessons store a neutral title ("Surah 3 · ayahs 1–20") and no surah names.
  Serializers fill names and the display title from the QF chapters cache.
- Generated exercises: opaque token and option IDs (`tXXXX`, `oXXXX`), so IDs do not
  reveal the answer. Served `config` holds `tokens` or `options` plus `quran_word`
  (multiple choice). Answer-revealing references are not sent to the client.
- Chunking uses word count only; ruku is not used. Particles are filtered by a
  gloss stoplist and by Arabic words of fewer than 3 letters (reviewer checks).
- `generate_lessons` uses one QF call per surah (`get_chapter_structure`). A full run
  took about 9 minutes on production (QF answers in 4 to 5 seconds per surah).
- Dry run on production (all 114 surahs): 1,936 draft lessons planned, 29 outside
  15 to 60 words (long single ayahs, short runs). Longest: 2:282 (128 words).
- Admin "Publish surah" needs `Surah.reviewed_by`, publishes draft/in-review lessons and
  exercises, sets `reviewed_at`, and warns when shorter surahs are still unpublished.
- `GET /app-config/?version=` (public) reports `min_supported_version` and
  `update_required`; set `MIN_SUPPORTED_APP_VERSION` in the environment.

## Mobile implementation notes (M1–M10)
- New routes: `/reader/surah/:n` (surah reader), `/learn` (tab), `/review` (pushed, outside
  the shell). The reader area is shared: `ReaderBody` serves both the lesson reader and
  the surah reader.
- Surah reader pages audio blocks are merged (`LessonAudio.merge`) and handed to the
  player with `updateAudio`, so playback is not reset while pages load. Pressing play
  after play-all has finished starts over from the first ayah, now including new pages.
- The surah reader pins the Quran Foundation attribution under the audio strip, since the
  end of a 286-ayah list is far away.
- Until `generate_lessons` has run, `word_count` is null for every surah, so "Shortest
  first" shows Al-Fatihah and then Mushaf order.
- Removed: `lesson_locked_notice.dart`, the `locked` tile state, `LessonProgress.isLocked`
  and `previousTitle`, the `Juz` chip.
- Release build needs `pubspec.yaml` version raised above the minimum set in
  `MIN_SUPPORTED_APP_VERSION` (currently 1.1.1+6).
