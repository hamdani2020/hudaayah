import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hudaayah/features/quran_reader/application/audio_controller.dart';
import 'package:hudaayah/features/quran_reader/application/path_order.dart';
import 'package:hudaayah/features/quran_reader/application/surah_reader.dart';
import 'package:hudaayah/features/quran_reader/data/lesson_models.dart';
import 'package:hudaayah/features/quran_reader/data/surah_models.dart';
import 'package:hudaayah/features/quran_reader/data/surah_repository.dart';
import 'package:hudaayah/features/quran_reader/presentation/surah_reader_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

const _attribution = 'Quran content provided by Quran Foundation';

SurahPage _page(int page, {int total = 3, int perPage = 4}) => SurahPage(
      surah: 2,
      page: page,
      totalPages: total,
      nextPage: page < total ? page + 1 : null,
      attribution: _attribution,
      audio: null,
      ayahs: [
        for (var i = 0; i < perPage; i++)
          Ayah(
            verseKey: '2:${(page - 1) * perPage + i + 1}',
            arabic: 'ar',
            translation: 'tr ${(page - 1) * perPage + i + 1}',
          ),
      ],
    );

class _FakeRepo extends SurahRepository {
  _FakeRepo({this.failPage}) : super(Dio());
  final int? failPage;
  final requested = <int>[];

  @override
  Future<SurahPage> fetchAyahs(int surah, {int page = 1}) async {
    requested.add(page);
    if (page == failPage) throw Exception('network');
    return _page(page);
  }
}

class _SilentAudio extends AudioController {
  @override
  AudioState build() => const AudioState();
}

void main() {
  group('surah reader paging', () {
    ProviderContainer make(_FakeRepo repo) {
      final c = ProviderContainer(overrides: [
        surahRepositoryProvider.overrideWithValue(repo),
      ]);
      addTearDown(c.dispose);
      return c;
    }

    test('loads page 1, then appends later pages in order', () async {
      final repo = _FakeRepo();
      final c = make(repo);
      final sub = c.listen(surahReaderProvider(2), (_, _) {});
      addTearDown(sub.close);
      var s = await c.read(surahReaderProvider(2).future);
      expect(s.ayahs.length, 4);
      expect(s.hasMore, isTrue);

      await c.read(surahReaderProvider(2).notifier).loadMore();
      s = c.read(surahReaderProvider(2)).value!;
      expect(s.ayahs.map((a) => a.verseKey).take(6),
          ['2:1', '2:2', '2:3', '2:4', '2:5', '2:6']);
      expect(repo.requested, [1, 2]);
    });

    test('stops at the last page and never refetches', () async {
      final repo = _FakeRepo();
      final c = make(repo);
      final sub = c.listen(surahReaderProvider(2), (_, _) {});
      addTearDown(sub.close);
      await c.read(surahReaderProvider(2).future);
      final n = c.read(surahReaderProvider(2).notifier);
      await n.loadMore();
      await n.loadMore();
      await n.loadMore(); // already at the end
      await n.loadMore();
      expect(repo.requested, [1, 2, 3]);
      expect(c.read(surahReaderProvider(2)).value!.hasMore, isFalse);
      expect(c.read(surahReaderProvider(2)).value!.ayahs, hasLength(12));
    });

    test('concurrent calls fetch a page once', () async {
      final repo = _FakeRepo();
      final c = make(repo);
      final sub = c.listen(surahReaderProvider(2), (_, _) {});
      addTearDown(sub.close);
      await c.read(surahReaderProvider(2).future);
      final n = c.read(surahReaderProvider(2).notifier);
      await Future.wait([n.loadMore(), n.loadMore(), n.loadMore()]);
      expect(repo.requested, [1, 2]);
    });

    test('a failed page keeps what was loaded and can be retried', () async {
      final repo = _FakeRepo(failPage: 2);
      final c = make(repo);
      final sub = c.listen(surahReaderProvider(2), (_, _) {});
      addTearDown(sub.close);
      await c.read(surahReaderProvider(2).future);
      final n = c.read(surahReaderProvider(2).notifier);
      await n.loadMore();
      var s = c.read(surahReaderProvider(2)).value!;
      expect(s.loadMoreFailed, isTrue);
      expect(s.loadingMore, isFalse);
      expect(s.ayahs, hasLength(4));
      expect(s.hasMore, isTrue);
    });
  });

  group('SurahReaderScreen', () {
    Future<_FakeRepo> pump(WidgetTester tester, {_FakeRepo? repo}) async {
      SharedPreferences.setMockInitialValues({});
      final r = repo ?? _FakeRepo();
      await tester.binding.setSurfaceSize(const Size(400, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          surahRepositoryProvider.overrideWithValue(r),
          surahsListProvider.overrideWith((ref) async => sampleSurahs()),
          audioControllerProvider.overrideWith(_SilentAudio.new),
        ],
        child: const MaterialApp(home: SurahReaderScreen(surah: 2)),
      ));
      await tester.pumpAndSettle();
      return r;
    }

    testWidgets('shows the first page and loads the next one near the end',
        (tester) async {
      final repo = await pump(tester);
      expect(find.text('tr 1'), findsOneWidget);
      expect(repo.requested, contains(1));
      // The first page has 4 ayahs, so the end is already close: page 2 loads.
      await tester.pumpAndSettle();
      expect(repo.requested, contains(2));
    });

    testWidgets('keeps the Quran Foundation attribution in view while reading',
        (tester) async {
      await pump(tester);
      expect(find.byKey(const Key('pinned_attribution')), findsOneWidget);
      expect(find.text(_attribution), findsWidgets);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pinned_attribution')), findsOneWidget);
    });

    testWidgets('remembers the surah as last read', (tester) async {
      await pump(tester);
      final element = tester.element(find.byType(SurahReaderScreen));
      final container = ProviderScope.containerOf(element);
      expect(await container.read(lastReadSurahProvider.future), 2);
    });

    testWidgets('a failed first load can be retried', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var fail = true;
      final repo = _ToggleRepo(() => fail);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          surahRepositoryProvider.overrideWithValue(repo),
          surahsListProvider.overrideWith((ref) async => sampleSurahs()),
          audioControllerProvider.overrideWith(_SilentAudio.new),
        ],
        child: const MaterialApp(home: SurahReaderScreen(surah: 2)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('tr 1'), findsOneWidget);
    });
  });
}

class _ToggleRepo extends SurahRepository {
  _ToggleRepo(this._fail) : super(Dio());
  final bool Function() _fail;

  @override
  Future<SurahPage> fetchAyahs(int surah, {int page = 1}) async {
    if (_fail()) throw Exception('offline');
    return _page(page, total: 1);
  }
}
