import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/filter_chip_bar.dart';
import '../../../core/widgets/hudaayah_top_bar.dart';
import '../../../core/widgets/info_card.dart';
import '../../../core/widgets/search_field.dart';
import '../../progress/data/progress_repository.dart';
import '../application/path_order.dart';
import '../application/surah_filter.dart';
import '../data/surah_models.dart';
import '../data/surah_repository.dart';
import 'widgets/resume_banner.dart';
import 'widgets/surah_list_tile.dart';
import 'widgets/surah_order_control.dart';

/// The **Read** tab (route `/surah`). Lists all 114 surahs from
/// `GET /surahs/`, readable whether or not they have published lessons. A tap
/// opens the reader on that surah (`/reader/surah/<n>`), never a lesson list.
///
/// The sort control sits on the "Sacred Chapters" heading line, apart from the
/// filter chips; sort and filters combine. Presentational: no Quran text.
class SurahSelectionScreen extends ConsumerStatefulWidget {
  const SurahSelectionScreen({super.key});

  @override
  ConsumerState<SurahSelectionScreen> createState() =>
      _SurahSelectionScreenState();
}

class _SurahSelectionScreenState extends ConsumerState<SurahSelectionScreen> {
  int _selectedFilter = 0;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final surahsAsync = ref.watch(surahsListProvider);
    final streak = ref.watch(progressSummaryProvider).valueOrNull?.streak;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            HudaayahTopBar(tab: 'Read', streakDays: streak),
            Expanded(
              child: surahsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => _CatalogError(
                  onRetry: () => ref.invalidate(surahsListProvider),
                ),
                data: (surahs) => RefreshIndicator(
                  onRefresh: () async {
                    ref.invalidate(surahsListProvider);
                    await ref.read(surahsListProvider.future);
                  },
                  child: _buildList(context, surahs),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<SurahSummary> surahs) {
    final textTheme = Theme.of(context).textTheme;
    final order =
        ref.watch(pathOrderProvider).valueOrNull ?? PathOrder.shortestFirst;
    final lastRead = ref.watch(lastReadSurahProvider).valueOrNull;

    final visible = filterSurahs(
      sortSurahs(surahs, order),
      query: _query,
      filter: surahFilters[_selectedFilter],
    );
    SurahSummary? resume;
    for (final s in surahs) {
      if (s.number == lastRead) resume = s;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        SearchField(
          hintText: 'Search surahs',
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: 16),
        FilterChipBar(
          labels: surahFilters,
          selectedIndex: _selectedFilter,
          onSelected: (i) => setState(() => _selectedFilter = i),
        ),
        const SizedBox(height: 16),
        if (resume != null) ...[
          ResumeBanner(
            surahName: 'Surah ${resume.displayName}',
            subtitle: '${resume.meaning} • ${resume.ayahCount} Ayahs',
            onTap: () => context.push('/reader/surah/${resume!.number}'),
          ),
          const SizedBox(height: 16),
        ],
        const HeadingWithOrderControl(title: 'Sacred Chapters'),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text('No surahs match your search.',
                  style: textTheme.bodyMedium),
            ),
          ),
        for (final s in visible) ...[
          SurahListTile(
            number: s.number,
            name: s.displayName,
            meaning: s.meaning,
            ayahCount: s.ayahCount,
            revelationPlace: s.revelationPlace,
            arabicTitle: s.nameAr,
            publishedLessons: s.publishedLessons,
            completedLessons: s.completedLessons,
            onTap: () => context.push('/reader/surah/${s.number}'),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 4),
        const InfoCard(
          icon: Icons.lightbulb_outline,
          title: 'Daily Wisdom',
          body:
              'A little every day keeps the heart connected. Return often, and '
              'let each visit be gentle.',
        ),
      ],
    );
  }
}

class _CatalogError extends StatelessWidget {
  const _CatalogError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const SizedBox(height: 120),
        const Center(child: Text('Could not load the surah list.')),
        const SizedBox(height: 12),
        Center(
          child: FilledButton(onPressed: onRetry, child: const Text('Retry')),
        ),
      ],
    );
  }
}
