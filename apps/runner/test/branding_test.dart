import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/branding.dart';
import 'package:zapbird_runner/app/runner_app.dart';

void main() {
  test('only web addresses are taken', () {
    final branding = Branding.parse({
      'links': {
        'privacy': 'https://example.com/privacy',
        'terms': 'http://example.com/terms',
        'support': 'mailto:help@example.com',
      },
    });
    expect(branding.privacy.toString(), 'https://example.com/privacy');
    expect(branding.terms, isNull);
    expect(branding.support, isNull);
  });

  test('nothing, or something broken, is the open-source runner', () {
    for (final json in [
      null,
      'x',
      <String, Object?>{},
      {'links': 3},
    ]) {
      expect(Branding.parse(json).hasLinks, isFalse, reason: '$json');
    }
    expect(Branding.openSource.hasLinks, isFalse);
  });

  Future<void> openSettings(WidgetTester tester, Branding branding) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RunnerApp(branding: branding));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await tester.drag(
        find.byType(CustomScrollView).last,
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
    }
  }

  testWidgets('the open-source runner shows only the licences', (tester) async {
    await openSettings(tester, Branding.openSource);
    expect(find.text('Open-source licences'), findsOneWidget);
    expect(find.text('Privacy policy'), findsNothing);
    expect(find.text('Terms of service'), findsNothing);
    expect(find.text('Support'), findsNothing);
  });

  testWidgets('the store build shows its addresses too', (tester) async {
    await openSettings(
      tester,
      Branding.parse({
        'links': {
          'privacy': 'https://example.com/privacy',
          'terms': 'https://example.com/terms',
          'support': 'https://example.com/support',
        },
      }),
    );
    for (final title in [
      'Privacy policy',
      'Terms of service',
      'Support',
      'Open-source licences',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
  });
}
