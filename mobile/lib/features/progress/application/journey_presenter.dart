import '../data/progress_models.dart';
import '../../quran_reader/data/surah_models.dart';

/// Visual state of a lesson row. Every published lesson is open.
enum JourneyTileState { completed, inProgress, upNext }

/// Everything a lesson row needs.
class JourneyTileData {
  const JourneyTileData({
    required this.lessonId,
    required this.title,
    required this.subtitle,
    required this.state,
  });

  final int lessonId;
  final String title;
  final String subtitle;
  final JourneyTileState state;
}

/// Row data for a lesson of a surah (`GET /surahs/{n}/lessons/`).
JourneyTileData journeyTileForLesson(SurahLesson l) {
  final JourneyTileState state;
  final String detail;
  if (l.isCompleted) {
    state = JourneyTileState.completed;
    detail = 'Completed';
  } else if (l.isInProgress) {
    state = JourneyTileState.inProgress;
    detail = l.exercisesTotal > 0
        ? '${l.exercisesAnswered} of ${l.exercisesTotal} exercises'
        : 'In progress';
  } else {
    state = JourneyTileState.upNext;
    detail = 'Word Meanings & Practice';
  }
  return JourneyTileData(
    lessonId: l.id,
    title: l.title,
    subtitle: '${l.ayahRange} • $detail',
    state: state,
  );
}

/// Home focus card rule: the in-progress lesson, else Up next, else the last
/// completed lesson (Review). Null when there are no lessons.
LessonProgress? focusLesson(List<LessonProgress> lessons) {
  LessonProgress? firstWhereOrNull(bool Function(LessonProgress) test) {
    for (final l in lessons) {
      if (test(l)) return l;
    }
    return null;
  }

  final inProgress = firstWhereOrNull((l) => l.isInProgress);
  if (inProgress != null) return inProgress;
  final upNext = firstWhereOrNull((l) => l.isUpNext);
  if (upNext != null) return upNext;
  LessonProgress? lastCompleted;
  for (final l in lessons) {
    if (l.isCompleted) lastCompleted = l;
  }
  return lastCompleted;
}

/// Ring fraction for the focus card.
double focusPercent(LessonProgress l) {
  if (l.isCompleted) return 1.0;
  if (l.isInProgress && l.exercisesTotal > 0) {
    return (l.exercisesAnswered / l.exercisesTotal).clamp(0, 1).toDouble();
  }
  return 0.0;
}
