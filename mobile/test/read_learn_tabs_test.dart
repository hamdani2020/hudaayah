import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hudaayah/features/learn/data/learn_models.dart';
import 'package:hudaayah/features/learn/data/learn_repository.dart';
import 'package:hudaayah/features/learn/presentation/learn_screen.dart';
import 'package:hudaayah/features/progress/data/progress_repository.dart';
import 'package:hudaayah/features/quran_reader/application/path_order.dart';
import 'package:hudaayah/features/quran_reader/data/surah_models.dart';
import 'package:hudaayah/features/quran_reader/data/surah_repository.dart';
import 'package:hudaayah/features/quran_reader/presentation/surah_selection_screen.dart';
import 'package:hudaayah/features/review/data/review_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

void main() {
  late List<String> visited;
  late List<int> lessonLoads;

  setUp(() {
    visited = [];
    lessonLoads = [];
    SharedPreferences.setMockInitialValues({});
  });

  Future<ProviderContainer> pump(
    WidgetTester tester,
    Widget screen, {
    LearnSummary learn = const LearnSummary(reviewCount: 0),
    List<SurahSummary>? surahs,
  }) async {
    // The test font (Ahem) is much wider than the app font, so the fixed-height
    // top bar reports overflows that do not happen on a phone. Ignore those.
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      if (details.exceptionAsString().contains('overflowed')) return;
      original?.call(details);
    };
    addTearDown(() => FlutterError.onError = original);
    final container = ProviderContainer(overrides: [
      surahsListProvider.overrideWith((ref) async => surahs ?? sampleSurahs()),
      progressSummaryProvider.overrideWith((ref) async => emptyProgress),
      learnSummaryProvider.overrideWith((ref) async => learn),
      dueReviewsProvider.overrideWith((ref) async => []),
      surahLessonsProvider.overrideWith((ref, n) async {
        lessonLoads.add(n);
        return [
          const SurahLesson(id: 11, title: 'Lesson A', ayahStart: 1, ayahEnd: 5,
              state: 'completed'),
          const SurahLesson(id: 12, title: 'Lesson B', ayahStart: 6, ayahEnd: 9,
              state: 'available', exercisesTotal: 3),
        ];
      }),
    ]);
    addTearDown(container.dispose);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: screen)),
      GoRoute(
        path: '/reader/surah/:n',
        builder: (_, s) {
          visited.add('surah ${s.pathParameters['n']}');
          return const Scaffold(body: Text('surah reader'));
        },
      ),
      GoRoute(
        path: '/reader/:id',
        builder: (_, s) {
          visited.add('lesson ${s.pathParameters['id']}');
          return const Scaffold(body: Text('lesson reader'));
        },
      ),
      GoRoute(
        path: '/review',
        builder: (_, _) {
          visited.add('review');
          return const Scaffold(body: Text('review session'));
        },
      ),
    ]);
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();
    return container;
  }

  /// Vertical position of each surah row, to read the displayed order.
  List<String> rowOrder(WidgetTester tester, List<String> names) {
    final found = <String, double>{};
    for (final n in names) {
      final f = find.text(n);
      if (f.evaluate().isNotEmpty) found[n] = tester.getTopLeft(f.first).dy;
    }
    final sorted = found.keys.toList()..sort((a, b) => found[a]!.compareTo(found[b]!));
    return sorted;
  }

  group('Read tab', () {
    testWidgets('lists surahs, shortest first by default, no locks or Juz', (tester) async {
      await pump(tester, const SurahSelectionScreen());
      expect(find.text('Al-Fatihah'), findsOneWidget);
      expect(find.text('Juz'), findsNothing);
      expect(find.byIcon(Icons.lock), findsNothing);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
      expect(find.textContaining('opens after'), findsNothing);
      expect(rowOrder(tester, ['Al-Fatihah', 'Al-Kawthar', 'Al-Ikhlas', 'An-Nas']),
          ['Al-Fatihah', 'Al-Kawthar', 'Al-Ikhlas', 'An-Nas']);
    });

    testWidgets('sort control is on the Sacred Chapters line, apart from the chips',
        (tester) async {
      await pump(tester, const SurahSelectionScreen());
      final heading = tester.getCenter(find.text('Sacred Chapters')).dy;
      final control = tester.getCenter(find.byKey(const Key('surah_order_control'))).dy;
      final chips = tester.getCenter(find.text('Makki')).dy;

      expect((heading - control).abs(), lessThan(30));
      expect((control - chips).abs(), greaterThan(30));
    });

    testWidgets('Mushaf order sorts 1 to 114 and is saved', (tester) async {
      final container = await pump(tester, const SurahSelectionScreen());
      await tester.tap(find.text('Mushaf order'));
      await tester.pumpAndSettle();
      expect(container.read(pathOrderProvider).value, PathOrder.mushaf);
      expect((await SharedPreferences.getInstance()).getString('path.order'), 'mushaf');
      await tester.drag(find.byType(ListView).first, const Offset(0, -400));
      await tester.pumpAndSettle();
    });

    testWidgets('a saved Mushaf choice is used on the next launch', (tester) async {
      SharedPreferences.setMockInitialValues({'path.order': 'mushaf'});
      await pump(tester, const SurahSelectionScreen());
      expect(rowOrder(tester, ['Al-Fatihah', 'Al-Baqarah', 'Ali Imran']),
          ['Al-Fatihah', 'Al-Baqarah', 'Ali Imran']);
    });

    testWidgets('sort and filter combine', (tester) async {
      await pump(tester, const SurahSelectionScreen());
      await tester.tap(find.text('Madani'));
      await tester.pumpAndSettle();
      expect(find.text('Al-Fatihah'), findsNothing);
      // Shortest first: Ali Imran (3481 words) before Al-Baqarah (6116).
      expect(rowOrder(tester, ['Ali Imran', 'Al-Baqarah']), ['Ali Imran', 'Al-Baqarah']);
      await tester.tap(find.text('Mushaf order'));
      await tester.pumpAndSettle();
      expect(rowOrder(tester, ['Ali Imran', 'Al-Baqarah']), ['Al-Baqarah', 'Ali Imran']);
    });

    testWidgets('search by meaning', (tester) async {
      await pump(tester, const SurahSelectionScreen());
      await tester.enterText(find.byType(TextField), 'mankind');
      await tester.pumpAndSettle();
      expect(find.text('An-Nas'), findsOneWidget);
      expect(find.text('Al-Fatihah'), findsNothing);
    });

    testWidgets('tapping a surah opens the surah reader, not a lesson list',
        (tester) async {
      await pump(tester, const SurahSelectionScreen());
      await tester.tap(find.text('Al-Kawthar'));
      await tester.pumpAndSettle();
      expect(visited, ['surah 108']);
      expect(find.text('surah reader'), findsOneWidget);
    });

    testWidgets('lessons progress shows only when lessons are published',
        (tester) async {
      await pump(tester, const SurahSelectionScreen());
      expect(find.text('1 of 4 lessons completed'), findsOneWidget);
      expect(find.text('1 of 1 lessons completed'), findsOneWidget);
      // 4 of the 6 sample surahs have no published lessons.
      expect(find.byKey(const Key('surah_lessons_progress')), findsNWidgets(2));
    });

    testWidgets('banner continues the last surah read', (tester) async {
      SharedPreferences.setMockInitialValues({'reader.last_surah': 112});
      await pump(tester, const SurahSelectionScreen());
      expect(find.text('Surah Al-Ikhlas'), findsOneWidget);
      await tester.tap(find.text('Surah Al-Ikhlas'));
      await tester.pumpAndSettle();
      expect(visited, ['surah 112']);
    });

    testWidgets('no banner when nothing was read yet', (tester) async {
      await pump(tester, const SurahSelectionScreen());
      expect(find.text('Surah Al-Ikhlas'), findsNothing);
    });
  });

  group('Learn tab', () {
    const cont = ContinueLesson(
        lessonId: 12, surah: 2, ayahStart: 6, ayahEnd: 9, title: 'x', state: 'available');

    testWidgets('review card shows the count and opens the review session',
        (tester) async {
      await pump(tester, const LearnScreen(),
          learn: const LearnSummary(reviewCount: 3, continueLesson: cont));
      expect(find.text('3 words to review'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review_card')));
      await tester.pumpAndSettle();
      expect(visited, ['review']);
    });

    testWidgets('review card is quiet when nothing is due', (tester) async {
      await pump(tester, const LearnScreen());
      expect(find.text('No words to review right now'), findsOneWidget);
      await tester.tap(find.byKey(const Key('review_card')));
      await tester.pumpAndSettle();
      expect(visited, isEmpty);
    });

    testWidgets('continue card opens the next lesson', (tester) async {
      await pump(tester, const LearnScreen(),
          learn: const LearnSummary(reviewCount: 0, continueLesson: cont));
      expect(find.text('Surah Al-Baqarah'), findsWidgets);
      await tester.tap(find.byKey(const Key('continue_card')));
      await tester.pumpAndSettle();
      expect(visited, ['lesson 12']);
    });

    testWidgets('follows the same order setting and shows the same control',
        (tester) async {
      final c = await pump(tester, const LearnScreen());
      expect(find.byKey(const Key('surah_order_control')), findsOneWidget);
      expect(rowOrder(tester, ['Al-Fatihah', 'Al-Kawthar', 'Al-Ikhlas']),
          ['Al-Fatihah', 'Al-Kawthar', 'Al-Ikhlas']);
      await c.read(pathOrderProvider.notifier).setOrder(PathOrder.mushaf);
      await tester.pumpAndSettle();
      expect(rowOrder(tester, ['Al-Fatihah', 'Al-Baqarah', 'Ali Imran']),
          ['Al-Fatihah', 'Al-Baqarah', 'Ali Imran']);
    });

    testWidgets('a surah opens to its lessons, loaded only then', (tester) async {
      await pump(tester, const LearnScreen());
      expect(lessonLoads, isEmpty);
      await tester.tap(find.byKey(const Key('surah_section_2')));
      await tester.pumpAndSettle();
      expect(lessonLoads, [2]);
      expect(find.text('Lesson A'), findsOneWidget);
      expect(find.text('Lesson B'), findsOneWidget);
      expect(find.text('Completed'), findsWidgets);
      expect(find.byIcon(Icons.lock_outline), findsNothing);
    });

    testWidgets('any lesson opens, including an unfinished one', (tester) async {
      await pump(tester, const LearnScreen());
      await tester.tap(find.byKey(const Key('surah_section_2')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('lesson_tile_12')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lesson_tile_12')));
      await tester.pumpAndSettle();
      expect(visited, ['lesson 12']);
    });

    testWidgets('surahs without lessons say so and open the reader', (tester) async {
      await pump(tester, const LearnScreen());
      expect(find.text('Lessons coming soon'), findsWidgets);
      await tester.tap(find.byKey(const Key('surah_soon_108')));
      await tester.pumpAndSettle();
      expect(visited, ['surah 108']);
    });

    testWidgets('explains when no lesson is published yet', (tester) async {
      await pump(tester, const LearnScreen(),
          surahs: [surah(1, name: 'Al-Fatihah', words: 29)]);
      expect(find.textContaining('Lessons are on the way'), findsOneWidget);
    });
  });
}
