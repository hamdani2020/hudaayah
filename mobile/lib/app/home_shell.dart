import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/app_update/app_update.dart';
import '../features/progress/presentation/app_open_tracker.dart';
import '../features/whats_new/presentation/whats_new_widgets.dart';
import 'theme.dart';

/// Persistent bottom-navigation shell for the four main destinations
/// (Home · Read · Learn · Profile), matching the Stitch bottom nav
/// (design-mapping §2 / §6.1). The bar is a translucent `surface` (95%) with a
/// top hairline border; the selected item renders `primary` + semibold.
/// Each tab keeps its own navigation state via StatefulShellRoute.
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.explore_outlined),
      selectedIcon: Icon(Icons.explore),
      label: 'Home',
    ),
    // menu_book_outlined looks almost identical to the filled icon, so Read
    // always looked selected. auto_stories has a clear outline vs filled pair.
    NavigationDestination(
      icon: Icon(Icons.auto_stories_outlined),
      selectedIcon: Icon(Icons.auto_stories),
      label: 'Read',
    ),
    NavigationDestination(
      icon: Icon(Icons.school_outlined),
      selectedIcon: Icon(Icons.school),
      label: 'Learn',
    ),
    NavigationDestination(
      icon: Icon(Icons.person_outline),
      selectedIcon: Icon(Icons.person),
      label: 'Profile',
    ),
  ];

  void _onTap(int index) {
    // Tapping the active tab pops it to its root; otherwise switch branch.
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final onHome = navigationShell.currentIndex == 0;
    return PopScope(
      // On Home, back leaves the app; on other tabs it returns to Home first.
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: _buildScaffold(),
    );
  }

  Widget _buildScaffold() {
    return Scaffold(
      // Shows "What's new" once after an update; records today's app open.
      body: AppOpenTracker(
        child: WhatsNewGate(child: UpdateGate(child: navigationShell)),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: AppTheme.outlineVariant),
          ),
        ),
        child: NavigationBar(
          backgroundColor: AppTheme.surface.withValues(alpha: 0.95),
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: _onTap,
          destinations: _destinations,
        ),
      ),
    );
  }
}
