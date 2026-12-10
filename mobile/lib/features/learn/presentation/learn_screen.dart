import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/hudaayah_top_bar.dart';
import '../../progress/application/journey_presenter.dart';
import '../../progress/data/progress_repository.dart';
import '../../progress/presentation/widgets/lesson_journey_tile.dart';
import '../../quran_reader/application/path_order.dart';
import '../../quran_reader/data/surah_models.dart';
import '../../quran_reader/data/surah_repository.dart';
import '../../quran_reader/presentation/widgets/surah_order_control.dart';
import '../../review/data/review_repository.dart';
import '../data/learn_repository.dart';
import 'widgets/continue_card.dart';
import 'widgets/review_card.dart';

/// The **Learn** tab (route `/learn`): the review card, the continue card, and
/// every surah in the learner's chosen order. A surah opens to its published
/// lessons, loaded only when it is opened. Any lesson can be opened at any time.
class LearnScreen extends ConsumerWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahsAsync = ref.watch(surahsListProvider);
    final streak = ref.watch(progressSummaryProvider).valueOrNull?.streak;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            HudaayahTopBar(tab: 'Learn', streakDays: streak),
            Expanded(
              child: surahsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => ListView(
                  children: [
                    const SizedBox(height: 120),
                    const Center(child: Text('Could not load the lessons.')),
                    const SizedBox(height: 12),
                    Center(
                      child: FilledButton(
                        onPressed: () => ref.invalidate(surahsListProvider),
                        child: const Text('Retry'),
                      ),
                    ),
                  ],
                ),
                data: (surahs) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(surahsListProvider);
                    ref.invalidate(learnSummaryProvider);
                    ref.invalidate(dueReviewsProvider);
                    await ref.read(surahsListProvider.future);
                  },
                  child: _LearnList(surahs: surahs),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LearnList extends ConsumerWidget {
  const _LearnList({required this.surahs});
  final List<SurahSummary> surahs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order =
        ref.watch(pathOrderProvider).valueOrNull ?? PathOrder.shortestFirst;
    final learn = ref.watch(learnSummaryProvider).valueOrNull;
    final sorted = sortSurahs(surahs, order);
    final anyPublished = surahs.any((s) => s.hasLessons);
    final cont = learn?.continueLesson;
    final contName = cont == null
        ? ''
        : (surahs.where((s) => s.number == cont.surah).firstOrNull?.nameEn ??
            '');

    // Header cards first, then one lazy row per surah.
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: sorted.length + 3,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              children: [
                ReviewCard(
                  count: learn?.reviewCount ?? 0,
                  onTap: () => context.push('/review'),
                ),
                const SizedBox(height: 12),
                if (cont != null)
                  ContinueCard(
                    lesson: cont,
                    surahName: contName,
                    onTap: () => context.push('/reader/${cont.lessonId}'),
                  )
                else
                  _PlainNote(
                    text: anyPublished
                        ? 'You have finished every lesson available so far. '
                            'More are on the way, in sha Allah.'
                        : 'Lessons are on the way. You can read and listen to '
                            'any surah in the Read tab meanwhile.',
                  ),
              ],
            ),
          );
        }
        if (i == 1) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: const HeadingWithOrderControl(title: 'Lessons by surah'),
          );
        }
        if (i == sorted.length + 2) return const SizedBox(height: 4);
        final s = sorted[i - 2];
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: SurahSection(key: ValueKey('learn-surah-${s.number}'), surah: s),
        );
      },
    );
  }
}

class _PlainNote extends StatelessWidget {
  const _PlainNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    );
  }
}

/// One surah on the Learn tab. With published lessons it expands to list them
/// (loaded on open). Without, it says "Lessons coming soon" and opens the reader.
class SurahSection extends ConsumerWidget {
  const SurahSection({super.key, required this.surah});
  final SurahSummary surah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final leading = SizedBox(
      width: 40,
      height: 40,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.star,
              size: 40, color: AppTheme.primaryFixed.withValues(alpha: 0.6)),
          Text('${surah.number}',
              style: textTheme.labelLarge?.copyWith(color: AppTheme.primary)),
        ],
      ),
    );

    if (!surah.hasLessons) {
      return Material(
        color: AppTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppTheme.radiusXl),
        child: ListTile(
          key: Key('surah_soon_${surah.number}'),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusXl)),
          leading: leading,
          title: Text(surah.displayName, style: textTheme.titleMedium),
          subtitle: Text('Lessons coming soon', style: textTheme.labelMedium),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/reader/surah/${surah.number}'),
        ),
      );
    }

    return Material(
      color: AppTheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(AppTheme.radiusXl),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: Key('surah_section_${surah.number}'),
        maintainState: false,
        shape: const Border(),
        collapsedShape: const Border(),
        leading: leading,
        title: Text(surah.displayName, style: textTheme.titleMedium),
        subtitle: Text(
          '${surah.completedLessons} of ${surah.publishedLessons} lessons completed',
          style: textTheme.labelMedium,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [_SurahLessons(surah: surah.number)],
      ),
    );
  }
}

class _SurahLessons extends ConsumerWidget {
  const _SurahLessons({required this.surah});
  final int surah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonsAsync = ref.watch(surahLessonsProvider(surah));
    return lessonsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.all(8),
        child: Center(
          child: TextButton(
            onPressed: () => ref.invalidate(surahLessonsProvider(surah)),
            child: const Text('Could not load lessons. Retry'),
          ),
        ),
      ),
      data: (lessons) => Column(
        children: [
          for (final l in lessons) ...[
            LessonJourneyTile(
              key: Key('lesson_tile_${l.id}'),
              data: journeyTileForLesson(l),
              onTap: () => context.push('/reader/${l.id}'),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
