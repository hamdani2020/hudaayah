import 'package:flutter_test/flutter_test.dart';
import 'package:hudaayah/features/learn/data/learn_models.dart';
import 'package:hudaayah/features/quran_reader/data/lesson_audio.dart';
import 'package:hudaayah/features/quran_reader/data/surah_models.dart';
import 'package:hudaayah/features/exercises/data/exercise_models.dart';

Map<String, dynamic> audioJson({
  String mode = 'chapter',
  int reciter = 7,
  String url = 'https://x/2.mp3',
  List<String> verses = const ['2:1'],
  int start = 0,
  int end = 1000,
}) =>
    {
      'reciter': {'id': reciter, 'name': 'Alafasy'},
      'mode': mode,
      'chapter_url': mode == 'chapter' ? url : null,
      'clip_start_ms': start,
      'clip_end_ms': end,
      'has_word_timings': true,
      'verses': [
        for (var i = 0; i < verses.length; i++)
          {
            'verse_key': verses[i],
            'start_ms': start + i * 100,
            'end_ms': start + (i + 1) * 100,
            'words': [],
            if (mode != 'chapter') 'audio_url': 'https://x/${verses[i]}.mp3',
          },
      ],
    };

void main() {
  test('SurahSummary parses the backend row; null word count stays null', () {
    final s = SurahSummary.fromJson({
      'number': 2, 'name_en': 'Al-Baqarah', 'name_ar': 'x', 'meaning': 'The Cow',
      'ayah_count': 286, 'revelation_place': 'Madani', 'word_count': null,
      'published_lessons': 4, 'completed_lessons': 1,
    });
    expect(s.wordCount, isNull);
    expect(s.hasLessons, isTrue);
    expect(s.allLessonsDone, isFalse);
    expect(s.displayName, 'Al-Baqarah');
    expect(SurahSummary.fromJson({'number': 9}).displayName, 'Surah 9');
  });

  test('SurahPage parses ayahs and gives each a playable url', () {
    final page = SurahPage.fromJson({
      'surah': 2, 'page': 1, 'total_pages': 20, 'next_page': 2,
      'attribution': 'Quran content provided by Quran Foundation',
      'audio': audioJson(verses: ['2:1', '2:2']),
      'ayahs': [
        {'verse_key': '2:1', 'arabic': 'a', 'translation': 't', 'words': []},
        {'verse_key': '2:2', 'arabic': 'b', 'translation': 't', 'words': []},
        {'verse_key': '2:3', 'arabic': 'c', 'words': []}, // no timing for it
      ],
    });
    expect(page.nextPage, 2);
    expect(page.ayahs[0].audioUrl, 'https://x/2.mp3');
    expect(page.ayahs[2].audioUrl, isNull);
  });

  test('SurahLesson and LearnSummary parse', () {
    final l = SurahLesson.fromJson({
      'id': 5, 'title': 'T', 'ayah_start': 6, 'ayah_end': 10, 'state': 'in_progress',
      'exercises_total': 4, 'exercises_answered': 1,
    });
    expect(l.isInProgress, isTrue);
    expect(l.ayahRange, 'Ayahs 6–10');
    final learn = LearnSummary.fromJson({
      'review_count': 3,
      'continue': {'lesson_id': 5, 'surah': 2, 'ayah_start': 6, 'ayah_end': 10,
        'title': 'T', 'state': 'available'},
    });
    expect(learn.reviewCount, 3);
    expect(learn.continueLesson!.lessonId, 5);
    expect(LearnSummary.fromJson({'review_count': 0, 'continue': null}).continueLesson,
        isNull);
  });

  group('LessonAudio.merge', () {
    LessonAudio a(Map<String, dynamic> j) => LessonAudio.tryParse(j)!;

    test('joins pages of the same reciter and file', () {
      final merged = LessonAudio.merge(
        a(audioJson(verses: ['2:1', '2:2'], start: 0, end: 200)),
        a(audioJson(verses: ['2:3'], start: 200, end: 300)),
      )!;
      expect(merged.verses.map((v) => v.verseKey), ['2:1', '2:2', '2:3']);
      expect((merged.clipStartMs, merged.clipEndMs), (0, 300));
    });

    test('does not duplicate verses', () {
      final merged = LessonAudio.merge(
        a(audioJson(verses: ['2:1'])),
        a(audioJson(verses: ['2:1', '2:2'])),
      )!;
      expect(merged.verses, hasLength(2));
    });

    test('keeps the earlier block when reciter, mode or file differ', () {
      final first = a(audioJson(verses: ['2:1']));
      expect(LessonAudio.merge(first, a(audioJson(reciter: 9, verses: ['2:2']))),
          same(first));
      expect(LessonAudio.merge(first, a(audioJson(mode: 'per_ayah', verses: ['2:2']))),
          same(first));
      expect(LessonAudio.merge(first, a(audioJson(url: 'https://x/other.mp3'))),
          same(first));
    });

    test('handles missing blocks', () {
      final one = a(audioJson());
      expect(LessonAudio.merge(null, one), same(one));
      expect(LessonAudio.merge(one, null), same(one));
      expect(LessonAudio.merge(null, null), isNull);
    });
  });

  test('Exercise exposes the Quran word for vocabulary questions', () {
    Exercise ex(Map<String, dynamic> config) => Exercise.fromJson({
          'id': 1, 'type': 'multiple_choice', 'position': 1, 'config': config,
        });
    expect(ex({'quran_word': {'arabic': 'word'}}).quranWordArabic, 'word');
    expect(ex({'prompt': 'p'}).quranWordArabic, isNull);
    expect(ex({'quran_word': {'arabic': ''}}).quranWordArabic, isNull);
  });
}
