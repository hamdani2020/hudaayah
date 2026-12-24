import 'lesson_audio.dart';
import 'lesson_models.dart';

/// One surah row from `GET /surahs/`. Catalog metadata only: names, counts and
/// the learner's lesson progress. No Quran verse text.
class SurahSummary {
  final int number;
  final String nameEn;
  final String nameAr;
  final String meaning;
  final int ayahCount;
  final String revelationPlace;

  /// Total words in the surah, or null until the backend has counted them.
  final int? wordCount;
  final int publishedLessons;
  final int completedLessons;

  const SurahSummary({
    required this.number,
    required this.nameEn,
    required this.nameAr,
    required this.meaning,
    required this.ayahCount,
    required this.revelationPlace,
    this.wordCount,
    this.publishedLessons = 0,
    this.completedLessons = 0,
  });

  factory SurahSummary.fromJson(Map<String, dynamic> j) => SurahSummary(
        number: (j['number'] as num?)?.toInt() ?? 0,
        nameEn: j['name_en'] as String? ?? '',
        nameAr: j['name_ar'] as String? ?? '',
        meaning: j['meaning'] as String? ?? '',
        ayahCount: (j['ayah_count'] as num?)?.toInt() ?? 0,
        revelationPlace: j['revelation_place'] as String? ?? '',
        wordCount: (j['word_count'] as num?)?.toInt(),
        publishedLessons: (j['published_lessons'] as num?)?.toInt() ?? 0,
        completedLessons: (j['completed_lessons'] as num?)?.toInt() ?? 0,
      );

  bool get hasLessons => publishedLessons > 0;
  bool get allLessonsDone => hasLessons && completedLessons >= publishedLessons;

  /// "Surah Al-Baqarah", or "Surah 2" when the name is missing.
  String get displayName => nameEn.isNotEmpty ? nameEn : 'Surah $number';
}

/// One page of a surah for the reader (`GET /surahs/{n}/ayahs/`).
class SurahPage {
  final int surah;
  final int page;
  final int totalPages;
  final int? nextPage;
  final List<Ayah> ayahs;
  final LessonAudio? audio;
  final String attribution;

  const SurahPage({
    required this.surah,
    required this.page,
    required this.totalPages,
    required this.nextPage,
    required this.ayahs,
    required this.audio,
    required this.attribution,
  });

  factory SurahPage.fromJson(Map<String, dynamic> j) {
    final audio = LessonAudio.tryParse(j['audio']);
    final ayahs = [
      for (final a in (j['ayahs'] as List? ?? const []))
        Ayah.fromJson((a as Map).cast<String, dynamic>()),
    ];
    return SurahPage(
      surah: (j['surah'] as num?)?.toInt() ?? 0,
      page: (j['page'] as num?)?.toInt() ?? 1,
      totalPages: (j['total_pages'] as num?)?.toInt() ?? 1,
      nextPage: (j['next_page'] as num?)?.toInt(),
      ayahs: [for (final a in ayahs) a.withPlayableAudio(audio)],
      audio: audio,
      attribution: j['attribution'] as String? ?? '',
    );
  }
}

/// A published lesson row from `GET /surahs/{n}/lessons/`.
class SurahLesson {
  final int id;
  final String title;
  final int ayahStart;
  final int ayahEnd;

  /// `completed`, `in_progress` or `available`.
  final String state;
  final int exercisesTotal;
  final int exercisesAnswered;

  const SurahLesson({
    required this.id,
    required this.title,
    required this.ayahStart,
    required this.ayahEnd,
    required this.state,
    this.exercisesTotal = 0,
    this.exercisesAnswered = 0,
  });

  factory SurahLesson.fromJson(Map<String, dynamic> j) => SurahLesson(
        id: (j['id'] as num).toInt(),
        title: j['title'] as String? ?? '',
        ayahStart: (j['ayah_start'] as num?)?.toInt() ?? 0,
        ayahEnd: (j['ayah_end'] as num?)?.toInt() ?? 0,
        state: j['state'] as String? ?? 'available',
        exercisesTotal: (j['exercises_total'] as num?)?.toInt() ?? 0,
        exercisesAnswered: (j['exercises_answered'] as num?)?.toInt() ?? 0,
      );

  bool get isCompleted => state == 'completed';
  bool get isInProgress => state == 'in_progress';

  String get ayahRange =>
      ayahStart == ayahEnd ? 'Ayah $ayahStart' : 'Ayahs $ayahStart–$ayahEnd';
}
