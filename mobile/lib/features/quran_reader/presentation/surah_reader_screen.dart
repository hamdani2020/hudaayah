import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/errors/api_exception.dart';
import '../application/path_order.dart';
import '../application/surah_reader.dart';
import '../data/surah_repository.dart';
import 'reader_body.dart';
import 'reader_screen.dart' show ReaderErrorRetry;

/// Reader for a whole surah (`/reader/surah/:n`). Opens from the Read tab for
/// any of the 114 surahs, published lessons or not. Ayahs load in pages as the
/// learner scrolls; audio, display settings and attribution are the same as in
/// the lesson reader.
class SurahReaderScreen extends ConsumerStatefulWidget {
  const SurahReaderScreen({super.key, required this.surah});

  final int surah;

  @override
  ConsumerState<SurahReaderScreen> createState() => _SurahReaderScreenState();
}

class _SurahReaderScreenState extends ConsumerState<SurahReaderScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) ref.read(lastReadSurahProvider.notifier).set(widget.surah);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final readerAsync = ref.watch(surahReaderProvider(widget.surah));
    final summary = ref
        .watch(surahsListProvider)
        .valueOrNull
        ?.where((s) => s.number == widget.surah)
        .firstOrNull;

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
      body: readerAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ReaderErrorRetry(
          message: err is ApiException ? err.message : 'Could not load this surah.',
          onRetry: () => ref.invalidate(surahReaderProvider(widget.surah)),
        ),
        data: (state) {
          final title = (summary?.nameAr.isNotEmpty ?? false)
              ? summary!.nameAr
              : 'Surah ${widget.surah}';
          final reciter = state.audio?.reciter.name ?? '';
          final subtitle = summary == null
              ? ''
              : '${summary.displayName} • ${summary.ayahCount} Ayahs';
          final reciterLabel = [reciter, subtitle]
              .where((p) => p.isNotEmpty)
              .join(' • ');
          return ReaderBody(
            key: ValueKey('surah-${widget.surah}'),
            ayahs: state.ayahs,
            audio: state.audio,
            growingAudio: true,
            pinAttribution: true,
            surahTitle: title,
            reciterLabel: reciterLabel,
            attribution: state.attribution,
            hasMore: state.hasMore,
            loadingMore: state.loadingMore,
            loadMoreFailed: state.loadMoreFailed,
            onLoadMore: () =>
                ref.read(surahReaderProvider(widget.surah).notifier).loadMore(),
          );
        },
      ),
    );
  }
}
