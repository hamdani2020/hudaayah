import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/lesson_audio.dart';
import '../data/lesson_models.dart';
import '../data/surah_repository.dart';

/// Pages of one surah loaded so far for the reader.
class SurahReaderState {
  final List<Ayah> ayahs;
  final LessonAudio? audio;
  final String attribution;
  final int? nextPage;
  final bool loadingMore;
  final bool loadMoreFailed;

  const SurahReaderState({
    required this.ayahs,
    required this.audio,
    required this.attribution,
    required this.nextPage,
    this.loadingMore = false,
    this.loadMoreFailed = false,
  });

  bool get hasMore => nextPage != null;

  SurahReaderState copyWith({
    List<Ayah>? ayahs,
    LessonAudio? audio,
    String? attribution,
    int? nextPage,
    bool clearNextPage = false,
    bool? loadingMore,
    bool? loadMoreFailed,
  }) =>
      SurahReaderState(
        ayahs: ayahs ?? this.ayahs,
        audio: audio ?? this.audio,
        attribution: attribution ?? this.attribution,
        nextPage: clearNextPage ? null : (nextPage ?? this.nextPage),
        loadingMore: loadingMore ?? this.loadingMore,
        loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      );
}

/// Loads a surah page by page as the learner scrolls (Al-Baqarah has 286
/// ayahs). Nothing is stored on the phone; the backend resolves QF content.
class SurahReaderNotifier
    extends AutoDisposeFamilyAsyncNotifier<SurahReaderState, int> {
  @override
  Future<SurahReaderState> build(int arg) async {
    final page = await ref.read(surahRepositoryProvider).fetchAyahs(arg);
    return SurahReaderState(
      ayahs: page.ayahs,
      audio: page.audio,
      attribution: page.attribution,
      nextPage: page.nextPage,
    );
  }

  /// Fetches the next page. Safe to call repeatedly: it does nothing while a
  /// page is loading or when there are no more pages.
  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.loadingMore) return;
    state = AsyncData(current.copyWith(loadingMore: true, loadMoreFailed: false));
    try {
      final page = await ref
          .read(surahRepositoryProvider)
          .fetchAyahs(arg, page: current.nextPage!);
      final known = {for (final a in current.ayahs) a.verseKey};
      final audio = LessonAudio.merge(current.audio, page.audio);
      // Ayahs of a later page may only be playable once merged audio exists.
      final added = [
        for (final a in page.ayahs)
          if (!known.contains(a.verseKey)) a.withPlayableAudio(audio),
      ];
      state = AsyncData(SurahReaderState(
        ayahs: [...current.ayahs, ...added],
        audio: audio,
        attribution: current.attribution,
        nextPage: page.nextPage,
      ));
    } catch (_) {
      state = AsyncData(
          current.copyWith(loadingMore: false, loadMoreFailed: true));
    }
  }
}

final surahReaderProvider = AsyncNotifierProvider.autoDispose
    .family<SurahReaderNotifier, SurahReaderState, int>(
  SurahReaderNotifier.new,
);
