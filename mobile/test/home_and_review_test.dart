import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hudaayah/features/exercises/data/exercise_models.dart';
import 'package:hudaayah/features/exercises/presentation/multiple_choice_widget.dart';
import 'package:hudaayah/features/learn/data/learn_models.dart';
import 'package:hudaayah/features/learn/data/learn_repository.dart';
import 'package:hudaayah/features/progress/data/progress_models.dart';
import 'package:hudaayah/features/progress/data/progress_repository.dart';
import 'package:hudaayah/features/progress/presentation/home_screen.dart';
import 'package:hudaayah/features/quran_reader/data/surah_repository.dart';
import 'package:hudaayah/features/review/data/review_models.dart';
import 'package:hudaayah/features/review/data/review_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

void ignoreOverflow() {
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
}

void main() {
  group('Home', () {
    final progress = ProgressSummary(
      totalXp: 10,
      streak: 2,
      dailyGoal: const DailyGoal(goalXp: 20, earnedXp: 5, met: false),
      lessons: const [
        LessonProgress(
          lessonId: 1, title: 'x', surah: 1, ayahStart: 1, ayahEnd: 7, order: 1001,
          surahNameEn: 'Al-Fatihah', surahNameAr: '', surahMeaning: 'The Opener',
          state: 'available',
        ),
        LessonProgress(
          lessonId: 2, title: 'y', surah: 2, ayahStart: 1, ayahEnd: 5, order: 2001,
          surahNameEn: 'Al-Baqarah', surahNameAr: '', surahMeaning: 'The Cow',
          state: 'available',
        ),
      ],
    );

    Future<List<String>> pumpHome(WidgetTester tester, {LearnSummary? learn}) async {
      ignoreOverflow();
      SharedPreferences.setMockInitialValues({});
      final visited = <String>[];
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
        GoRoute(path: '/learn', builder: (_, _) {
          visited.add('learn');
          return const Scaffold(body: Text('learn tab'));
        }),
        GoRoute(path: '/review', builder: (_, _) {
          visited.add('review');
          return const Scaffold(body: Text('review'));
        }),
        GoRoute(path: '/reader/:id', builder: (_, s) {
          visited.add('lesson ${s.pathParameters['id']}');
          return const Scaffold(body: Text('reader'));
        }),
      ]);
      await tester.binding.setSurfaceSize(const Size(400, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          progressSummaryProvider.overrideWith((ref) async => progress),
          dueReviewsProvider.overrideWith((ref) async => [
                const ReviewItem(id: 1, itemType: 'vocab', contentRef: 'a', prompt: 'p'),
                const ReviewItem(id: 2, itemType: 'vocab', contentRef: 'b', prompt: 'q'),
              ]),
          learnSummaryProvider.overrideWith((ref) async =>
              learn ?? const LearnSummary(reviewCount: 2)),
          surahsListProvider.overrideWith((ref) async => sampleSurahs()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      await tester.pumpAndSettle();
      return visited;
    }

    testWidgets('the full lesson list is replaced by a link to the Learn tab',
        (tester) async {
      final visited = await pumpHome(tester);
      expect(find.text('Your Learning Journey'), findsNothing);
      expect(find.text('Locked'), findsNothing);
      await tester.tap(find.byKey(const Key('see_all_lessons')));
      await tester.pumpAndSettle();
      expect(visited, ['learn']);
    });

    testWidgets('shows the Continue card for the chosen order', (tester) async {
      final visited = await pumpHome(
        tester,
        learn: const LearnSummary(
          reviewCount: 0,
          continueLesson: ContinueLesson(
              lessonId: 9, surah: 108, ayahStart: 1, ayahEnd: 3, title: 't',
              state: 'in_progress'),
        ),
      );
      expect(find.text('Surah Al-Kawthar'), findsOneWidget);
      expect(find.text('Ayahs 1–3 • In progress'), findsOneWidget);
      await tester.tap(find.byKey(const Key('continue_card')));
      await tester.pumpAndSettle();
      expect(visited, ['lesson 9']);
    });

    testWidgets('no Continue card when there is nothing to continue', (tester) async {
      await pumpHome(tester);
      expect(find.byKey(const Key('continue_card')), findsNothing);
      expect(find.byKey(const Key('see_all_lessons')), findsOneWidget);
    });

    testWidgets('Review button pushes the review session', (tester) async {
      final visited = await pumpHome(tester);
      await tester.tap(find.text('Review 2 words'));
      await tester.pumpAndSettle();
      expect(visited, ['review']);
    });
  });

  group('Vocabulary multiple choice', () {
    Exercise vocab({bool withWord = true}) => Exercise.fromJson({
          'id': 1, 'type': 'multiple_choice', 'position': 1,
          'config': {
            'prompt': 'What does this word mean?',
            'options': [
              {'id': 'o1', 'text': 'the Book'},
              {'id': 'o2', 'text': 'mercy'},
            ],
            if (withWord) 'quran_word': {'arabic': 'ٱلْكِتَـٰبُ'},
          },
        });

    Future<void> pumpMc(WidgetTester tester, Exercise e,
        void Function(Map<String, dynamic>) onSubmit) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: MultipleChoiceWidget(exercise: e, enabled: true, onSubmit: onSubmit),
          ),
        ),
      ));
    }

    testWidgets('shows the Quran word apart from the prompt, and submits the id',
        (tester) async {
      Map<String, dynamic>? sent;
      await pumpMc(tester, vocab(), (m) => sent = m);
      expect(find.text('What does this word mean?'), findsOneWidget);
      final word = find.byKey(const Key('quran_word'));
      expect(word, findsOneWidget);
      expect(find.descendant(of: word, matching: find.text('ٱلْكِتَـٰبُ')), findsOneWidget);
      await tester.tap(find.text('mercy'));
      await tester.pump();
      await tester.tap(find.text('Check'));
      expect(sent, {'selected_option_id': 'o2'});
    });

    testWidgets('older exercises without a Quran word look as before', (tester) async {
      await pumpMc(tester, vocab(withWord: false), (_) {});
      expect(find.byKey(const Key('quran_word')), findsNothing);
      expect(find.text('the Book'), findsOneWidget);
    });
  });
}
