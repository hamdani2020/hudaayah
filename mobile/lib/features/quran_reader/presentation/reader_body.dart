import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../application/audio_controller.dart';
import '../application/reader_follow.dart';
import '../application/reader_settings.dart';
import '../data/lesson_audio.dart';
import '../data/lesson_models.dart';
import 'ayah_card.dart';
import 'widgets/audio_strip.dart';
import 'widgets/reader_display_sheet.dart';
import 'widgets/reader_floating_controls.dart';
import 'widgets/reciter_fallback_notice.dart';

/// The reading area shared by the lesson reader and the surah reader: audio
/// strip, ayah list, follow-recitation button and floating controls.
///
/// It only displays what it is given. The three content layers stay separate
/// (Arabic, translation, our own footer); the attribution is always visible.
/// With [onLoadMore] the list asks for the next page when the learner nears
/// the end (surah reader).
class ReaderBody extends ConsumerStatefulWidget {
  const ReaderBody({
    super.key,
    required this.ayahs,
    required this.audio,
    required this.surahTitle,
    required this.reciterLabel,
    required this.attribution,
    this.footer,
    this.growingAudio = false,
    this.pinAttribution = false,
    this.hasMore = false,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.onLoadMore,
  });

  final List<Ayah> ayahs;
  final LessonAudio? audio;
  final String surahTitle;
  final String reciterLabel;
  final String attribution;

  /// Our own content below the ayahs (for example the "Practice" button).
  final Widget? footer;

  /// True when [audio] is extended as pages load, so playback is not reset.
  final bool growingAudio;

  /// Also shows the attribution under the audio strip, so it stays in view on
  /// long surahs where the end of the list is far away.
  final bool pinAttribution;

  final bool hasMore;
  final bool loadingMore;
  final bool loadMoreFailed;
  final VoidCallback? onLoadMore;

  @override
  ConsumerState<ReaderBody> createState() => _ReaderBodyState();
}

class _ReaderBodyState extends ConsumerState<ReaderBody> {
  double _fontScale = 1.0;

  final _itemScroll = ItemScrollController();
  final _itemPositions = ItemPositionsListener.create();

  @override
  void initState() {
    super.initState();
    // Deferred: providers must not change while the tree is building.
    Future.microtask(() {
      if (mounted) {
        ref.read(audioControllerProvider.notifier).loadLesson(widget.audio);
      }
    });
    _itemPositions.itemPositions.addListener(_maybeLoadMore);
  }

  @override
  void didUpdateWidget(covariant ReaderBody old) {
    super.didUpdateWidget(old);
    if (!identical(old.audio, widget.audio)) {
      Future.microtask(() {
        if (!mounted) return;
        final audio = ref.read(audioControllerProvider.notifier);
        widget.growingAudio
            ? audio.updateAudio(widget.audio)
            : audio.loadLesson(widget.audio);
      });
    }
    if (old.ayahs.length != widget.ayahs.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeLoadMore());
    }
  }

  @override
  void dispose() {
    _itemPositions.itemPositions.removeListener(_maybeLoadMore);
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!widget.hasMore || widget.loadingMore || widget.loadMoreFailed) return;
    final positions = _itemPositions.itemPositions.value;
    if (positions.isEmpty || widget.onLoadMore == null) return;
    final last = positions.map((p) => p.index).reduce((a, b) => a > b ? a : b);
    if (last >= widget.ayahs.length - 3) widget.onLoadMore!();
  }

  void _scrollToVerse(String? verseKey) {
    if (verseKey == null) return;
    final index = widget.ayahs.indexWhere((a) => a.verseKey == verseKey);
    if (index < 0 || !_itemScroll.isAttached) return;
    _itemScroll.scrollTo(
      index: index,
      alignment: 0.05,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
    );
  }

  void _onRecitedAyahChanged(AudioState? prev, AudioState next) {
    if (next.verseKey == null || next.verseKey == prev?.verseKey) return;
    final index = widget.ayahs.indexWhere((a) => a.verseKey == next.verseKey);
    if (shouldScrollToAyah(
      playAll: next.isPlayingAll,
      following: ref.read(readerFollowProvider),
      index: index,
      visible: _itemPositions.itemPositions.value,
    )) {
      _scrollToVerse(next.verseKey);
    }
  }

  void _onPlayAllPressed(List<AyahAudio> queue, AudioState audio) {
    // Starting play-all (not pausing it) resumes following.
    if (!(audio.isPlayingAll && audio.playing)) {
      ref.read(readerFollowProvider.notifier).resume();
    }
    ref.read(audioControllerProvider.notifier).playAll(queue);
  }

  void _followRecitation() {
    ref.read(readerFollowProvider.notifier).resume();
    _scrollToVerse(ref.read(audioControllerProvider).verseKey);
  }

  void _decreaseFont() =>
      setState(() => _fontScale = (_fontScale - 0.1).clamp(0.8, 1.6));
  void _increaseFont() =>
      setState(() => _fontScale = (_fontScale + 0.1).clamp(0.8, 1.6));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final audio = ref.watch(audioControllerProvider);
    final following = ref.watch(readerFollowProvider);
    final displayMode = ref.watch(readerDisplayModeProvider).valueOrNull ??
        ReaderDisplayMode.full;

    ref.listen(audioControllerProvider, _onRecitedAyahChanged);

    // Surface audio load/playback failures.
    ref.listen(audioControllerProvider, (prev, next) {
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(next.error!)));
      }
    });

    // The big play button recites every ayah on this screen in order.
    final queue = [
      for (final a in widget.ayahs)
        if (a.audioUrl != null)
          AyahAudio(verseKey: a.verseKey, url: a.audioUrl!),
    ];
    final isPlayingAll = audio.isPlayingAll && audio.playing;
    final isLoadingAll = audio.isPlayingAll && audio.loading;
    final lessonAudio = widget.audio;

    return Stack(
      children: [
        Column(
          children: [
            AudioStrip(
              surahTitle: widget.surahTitle,
              reciterLabel: widget.reciterLabel,
              playing: isPlayingAll,
              loading: isLoadingAll,
              looping: audio.looping,
              progress: audio.isPlayingAll ? audio.progress : 0,
              onPlayPause: (queue.isEmpty && !(lessonAudio?.isChapter ?? false))
                  ? null
                  : () => _onPlayAllPressed(queue, audio),
              onToggleLoop: () =>
                  ref.read(audioControllerProvider.notifier).toggleLoop(),
            ),
            ReciterFallbackNotice(audio: lessonAudio),
            if (widget.pinAttribution)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Text(
                  widget.attribution,
                  key: const Key('pinned_attribution'),
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              ),
            Expanded(
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (n) {
                  // A drag by the learner (not our own scrollTo) stops following.
                  if (n.dragDetails != null) {
                    ref.read(readerFollowProvider.notifier).userScrolled();
                  }
                  return false;
                },
                child: ScrollablePositionedList.builder(
                  itemScrollController: _itemScroll,
                  itemPositionsListener: _itemPositions,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  itemCount: widget.ayahs.length + 1,
                  itemBuilder: (context, i) {
                    if (i < widget.ayahs.length) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: AyahCard(
                          ayah: widget.ayahs[i],
                          fontScale: _fontScale,
                          displayMode: displayMode,
                          noWordHighlightNote: lessonAudio != null &&
                              !lessonAudio.hasWordTimings,
                        ),
                      );
                    }
                    return Column(
                      children: [
                        if (widget.loadingMore)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        if (widget.loadMoreFailed)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: TextButton(
                              key: const Key('reader_load_more_retry'),
                              onPressed: widget.onLoadMore,
                              child: const Text('Could not load more. Retry'),
                            ),
                          ),
                        if (widget.footer != null) ...[
                          const SizedBox(height: 8),
                          widget.footer!,
                        ],
                        const SizedBox(height: 16),
                        // Visible Quran Foundation attribution (QF terms).
                        Text(
                          widget.attribution,
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
        if (audio.isPlayingAll && !following)
          Positioned(
            left: 16,
            right: 16,
            bottom: 72,
            child: Center(
              child: FilledButton.icon(
                key: const Key('follow_recitation'),
                onPressed: _followRecitation,
                icon: const Icon(Icons.my_location),
                label: const Text('Follow recitation'),
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Center(
            child: ReaderFloatingControls(
              onDecreaseFont: _decreaseFont,
              onIncreaseFont: _increaseFont,
              onOpenView: () => showReaderDisplaySheet(context),
            ),
          ),
        ),
      ],
    );
  }
}
