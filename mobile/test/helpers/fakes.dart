import 'package:hudaayah/features/progress/data/progress_models.dart';
import 'package:hudaayah/features/quran_reader/data/surah_models.dart';

SurahSummary surah(
  int number, {
  String? name,
  String meaning = '',
  int ayahs = 10,
  String place = 'Makki',
  int? words,
  int published = 0,
  int completed = 0,
}) =>
    SurahSummary(
      number: number,
      nameEn: name ?? 'Surah$number',
      nameAr: 'ar$number',
      meaning: meaning,
      ayahCount: ayahs,
      revelationPlace: place,
      wordCount: words,
      publishedLessons: published,
      completedLessons: completed,
    );

/// A small catalog: Al-Fatihah (29 words), Al-Baqarah (long), and short surahs.
List<SurahSummary> sampleSurahs() => [
      surah(1, name: 'Al-Fatihah', meaning: 'The Opener', ayahs: 7, words: 29,
          published: 1, completed: 1),
      surah(2, name: 'Al-Baqarah', meaning: 'The Cow', ayahs: 286,
          place: 'Madani', words: 6116, published: 4, completed: 1),
      surah(3, name: 'Ali Imran', meaning: 'Family of Imran', place: 'Madani',
          words: 3481),
      surah(108, name: 'Al-Kawthar', meaning: 'Abundance', ayahs: 3, words: 10),
      surah(112, name: 'Al-Ikhlas', meaning: 'Sincerity', ayahs: 4, words: 15),
      surah(114, name: 'An-Nas', meaning: 'Mankind', ayahs: 6, words: 20),
    ];

const emptyProgress = ProgressSummary(
  totalXp: 0,
  streak: 0,
  dailyGoal: DailyGoal(goalXp: 20, earnedXp: 0, met: false),
  lessons: [],
);
