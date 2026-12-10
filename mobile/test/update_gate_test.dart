import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hudaayah/features/app_update/app_update.dart';

Future<void> _pump(WidgetTester tester, AppUpdateInfo? info) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [appUpdateProvider.overrideWith((ref) async => info)],
    child: const MaterialApp(
      home: Scaffold(body: UpdateGate(child: Text('app'))),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('AppUpdateInfo parses the backend answer', () {
    final i = AppUpdateInfo.fromJson({
      'min_supported_version': '1.2.0',
      'update_required': true,
      'update_url': 'https://play.example/app',
    });
    expect(i.updateRequired, isTrue);
    expect(i.updateUrl, 'https://play.example/app');
    expect(AppUpdateInfo.fromJson({}).updateRequired, isFalse);
  });

  testWidgets('asks the learner to update when the backend requires it',
      (tester) async {
    await _pump(tester,
        const AppUpdateInfo(updateRequired: true, updateUrl: 'https://p.example'));
    expect(find.byKey(const Key('update_dialog')), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('update_dialog')), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('says nothing when the app is up to date', (tester) async {
    await _pump(tester, const AppUpdateInfo(updateRequired: false));
    expect(find.byKey(const Key('update_dialog')), findsNothing);
  });

  testWidgets('says nothing when the check failed', (tester) async {
    await _pump(tester, null);
    expect(find.byKey(const Key('update_dialog')), findsNothing);
    expect(find.text('app'), findsOneWidget);
  });

  testWidgets('no Update button without a store link', (tester) async {
    await _pump(tester, const AppUpdateInfo(updateRequired: true));
    expect(find.text('Update'), findsNothing);
    expect(find.text('Not now'), findsOneWidget);
  });
}
