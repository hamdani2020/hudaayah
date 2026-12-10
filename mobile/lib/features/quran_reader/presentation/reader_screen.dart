import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/errors/api_exception.dart';
import '../application/path_order.dart';
import '../data/lesson_repository.dart';
import 'reader_body.dart';

/// Quran reader for a lesson (design-mapping §2 screen 06). Renders Arabic RTL +
/// transliteration + translation as three distinct layers, an audio strip bound
/// to the real audio controller, floating reader controls, the "Practice this
/// lesson" CTA, and the visible QF attribution (all in [ReaderBody]).
///
/// Presentational: all content comes from the backend; no progression logic.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.lessonId});

  final int lessonId;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  @override
  void initState() {
    super.initState();
    // Remember the surah for the Read tab's "continue" banner.
    ref.listenManual(lessonProvider(widget.lessonId), (_, next) {
      final lesson = next.valueOrNull;
      if (lesson != null) {
        ref.read(lastReadSurahProvider.notifier).set(lesson.surah);
      }
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lessonAsync = ref.watch(lessonProvider(widget.lessonId));

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          color: AppTheme.primary,
          onPressed: () =>
              context.canPop() ? context.pop() : context.go('/surah'),
        ),
        title: Text('Surah Reader',
            style: theme.textTheme.headlineSmall?.copyWith(color: AppTheme.primary)),
      ),
      body: lessonAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) {
          final msg = err is ApiException ? err.message : 'Could not load the lesson.';
          return ReaderErrorRetry(
            message: msg,
            onRetry: () => ref.invalidate(lessonProvider(widget.lessonId)),
          );
        },
        data: (lesson) {
          // Heading comes from the lesson's own backend metadata. Prefer the
          // Arabic surah name; fall back to the title.
          final surahTitle =
              lesson.surahNameAr.isNotEmpty ? lesson.surahNameAr : lesson.title;
          final reciter = lesson.audio?.reciter.name ?? '';
          final reciterLabel =
              reciter.isEmpty ? lesson.ayahRange : '$reciter • ${lesson.ayahRange}';
          return ReaderBody(
            key: ValueKey('lesson-${lesson.id}'),
            ayahs: lesson.ayahs,
            audio: lesson.audio,
            surahTitle: surahTitle,
            reciterLabel: reciterLabel,
            attribution: lesson.attribution,
            footer: lesson.exercises.isEmpty
                ? null
                : FilledButton.icon(
                    onPressed: () =>
                        context.push('/lesson/${lesson.id}/practice'),
                    icon: const Icon(Icons.quiz),
                    label: const Text('Practice this lesson'),
                  ),
          );
        },
      ),
    );
  }
}

class ReaderErrorRetry extends StatelessWidget {
  const ReaderErrorRetry({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
