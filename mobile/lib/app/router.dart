import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/authentication/application/auth_controller.dart';
import '../features/authentication/presentation/sign_in_screen.dart';
import '../features/exercises/presentation/exercise_screen.dart';
import '../features/learn/presentation/learn_screen.dart';
import '../features/legal/presentation/legal_page_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/progress/presentation/home_screen.dart';
import '../features/progress/presentation/lesson_completion_screen.dart';
import '../features/progress/presentation/streak_celebration_screen.dart';
import '../features/quran_reader/data/lesson_repository.dart';
import '../features/quran_reader/presentation/reader_screen.dart';
import '../features/quran_reader/presentation/surah_reader_screen.dart';
import '../features/quran_reader/presentation/surah_selection_screen.dart';
import '../features/review/presentation/review_session_screen.dart';
import '../features/whats_new/presentation/changelog_screen.dart';
import 'home_shell.dart';
import 'splash_screen.dart';

/// Bridges a Riverpod provider to a [Listenable] so GoRouter re-evaluates its
/// redirect whenever auth state changes.
class _AuthRefresh extends ChangeNotifier {
  _AuthRefresh(this._ref) {
    _ref.listen(authControllerProvider, (_, next) => notifyListeners());
  }
  final Ref _ref;
}

/// Loads a lesson, then shows its exercise session. Keeps the practice route
/// decoupled from how the lesson is fetched.
class _PracticeLoader extends ConsumerWidget {
  const _PracticeLoader({required this.lessonId});
  final int lessonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lessonAsync = ref.watch(lessonProvider(lessonId));
    return lessonAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Could not load practice.')),
      ),
      data: (lesson) => ExerciseScreen(lesson: lesson),
    );
  }
}

/// App router. Four main destinations (Home, Read, Learn, Profile) live in a
/// persistent bottom-nav shell; onboarding/auth and full-screen flows (lesson
/// practice, review session, readers) are top-level routes outside the shell.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRefresh(ref);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    // Start on the splash screen; the redirect below moves on once the saved
    // session has been checked.
    initialLocation: '/splash',
    refreshListenable: refresh,
    redirect: (context, state) {
      final auth = ref.read(authControllerProvider);
      // While restoring the session (splash) or signing in (/auth), stay put.
      if (auth.isLoading) return null;

      final signedIn = auth.valueOrNull?.isSignedIn ?? false;
      final loc = state.matchedLocation;

      if (loc == '/splash') return signedIn ? '/home' : '/onboarding';

      final onAuthFlow = loc == '/auth' || loc == '/onboarding';
      // Legal pages are public: reachable signed in or out, never redirected.
      if (loc.startsWith('/legal/')) return null;
      if (!signedIn && !onAuthFlow) return '/auth';
      // Signed-in learners never see onboarding or sign-in again.
      if (signedIn && onAuthFlow) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        name: 'onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/auth',
        name: 'auth',
        builder: (context, state) => const SignInScreen(),
      ),
      // Public in-app legal pages (privacy, terms, delete-account).
      GoRoute(
        path: '/legal/:page',
        name: 'legal',
        builder: (context, state) =>
            LegalPageScreen(page: state.pathParameters['page'] ?? ''),
      ),
      // Release history (Profile → What's new, or from the update sheet).
      GoRoute(
        path: '/whats-new',
        name: 'whatsNew',
        builder: (context, state) => const ChangelogScreen(),
      ),
      // Full-screen lesson practice (no bottom nav while practising).
      GoRoute(
        path: '/lesson/:id/practice',
        name: 'practice',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '1') ?? 1;
          return _PracticeLoader(lessonId: id);
        },
      ),
      // Review session, pushed from the Learn tab or Home; back pops.
      GoRoute(
        path: '/review',
        name: 'review',
        builder: (context, state) => const ReviewSessionScreen(),
      ),
      // Full-screen reader for a whole surah (Read tab). Declared before the
      // lesson reader; the paths differ in length, so they never clash.
      GoRoute(
        path: '/reader/surah/:n',
        name: 'surahReader',
        builder: (context, state) {
          final n = int.tryParse(state.pathParameters['n'] ?? '1') ?? 1;
          return SurahReaderScreen(surah: n.clamp(1, 114));
        },
      ),
      // Full-screen reader for one lesson ("Continue", Learn tab).
      GoRoute(
        path: '/reader/:id',
        name: 'reader',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '1') ?? 1;
          return ReaderScreen(lessonId: id);
        },
      ),
      // Full-screen lesson completion celebration; summary passed via `extra`.
      GoRoute(
        path: '/lesson/:id/complete',
        name: 'lessonComplete',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '1') ?? 1;
          final summary = state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : null;
          return LessonCompletionScreen(lessonId: id, summary: summary);
        },
      ),
      // Streak celebration, shown only when the streak increased; summary via `extra`.
      GoRoute(
        path: '/lesson/:id/streak',
        name: 'lessonStreak',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '1') ?? 1;
          final summary = state.extra is Map<String, dynamic>
              ? state.extra as Map<String, dynamic>
              : null;
          return StreakCelebrationScreen(lessonId: id, summary: summary);
        },
      ),
      // Persistent bottom-nav shell for the four main destinations.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/home',
              name: 'home',
              builder: (context, state) => const HomeScreen(),
            ),
          ]),
          StatefulShellBranch(
            initialLocation: '/surah',
            routes: [
              GoRoute(
                path: '/surah',
                name: 'surah',
                builder: (context, state) => const SurahSelectionScreen(),
              ),
            ],
          ),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/learn',
              name: 'learn',
              builder: (context, state) => const LearnScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/profile',
              name: 'profile',
              builder: (context, state) => const ProfileScreen(),
            ),
          ]),
        ],
      ),
    ],
  );
});
