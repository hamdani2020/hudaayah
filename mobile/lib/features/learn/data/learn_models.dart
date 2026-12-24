/// The next unfinished lesson in the learner's chosen order (`/learn/` →
/// `continue`). Ids and numbers only; the title is our own wording.
class ContinueLesson {
  final int lessonId;
  final int surah;
  final int ayahStart;
  final int ayahEnd;
  final String title;

  /// `in_progress` or `available`.
  final String state;

  const ContinueLesson({
    required this.lessonId,
    required this.surah,
    required this.ayahStart,
    required this.ayahEnd,
    required this.title,
    required this.state,
  });

  factory ContinueLesson.fromJson(Map<String, dynamic> j) => ContinueLesson(
        lessonId: (j['lesson_id'] as num).toInt(),
        surah: (j['surah'] as num?)?.toInt() ?? 0,
        ayahStart: (j['ayah_start'] as num?)?.toInt() ?? 0,
        ayahEnd: (j['ayah_end'] as num?)?.toInt() ?? 0,
        title: j['title'] as String? ?? '',
        state: j['state'] as String? ?? 'available',
      );

  bool get isInProgress => state == 'in_progress';

  String get ayahRange =>
      ayahStart == ayahEnd ? 'Ayah $ayahStart' : 'Ayahs $ayahStart–$ayahEnd';
}

/// `GET /learn/`: words due for review and the lesson to continue with.
class LearnSummary {
  final int reviewCount;
  final ContinueLesson? continueLesson;

  const LearnSummary({required this.reviewCount, this.continueLesson});

  factory LearnSummary.fromJson(Map<String, dynamic> j) {
    final c = j['continue'];
    return LearnSummary(
      reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
      continueLesson:
          c is Map ? ContinueLesson.fromJson(c.cast<String, dynamic>()) : null,
    );
  }
}
