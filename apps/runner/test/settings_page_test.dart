import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/runner_app.dart';

void main() {
  Future<void> openSettings(WidgetTester tester) async {
    await tester.pumpWidget(const RunnerApp());
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
  }

  testWidgets('settings lists its sections and controls', (tester) async {
    await openSettings(tester);
    for (final text in [
      'Settings',
      'Appearance',
      'Automatic',
      'Light',
      'Dark',
      'Runtime',
      'Trusted Flutter apps',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    // The page is a long list, so the lower sections are built as it scrolls.
    for (final text in ['Privacy', 'About', 'Supported Flutter SDK']) {
      await tester.scrollUntilVisible(
        find.text(text),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text(text), findsWidgets, reason: text);
    }
    await tester.scrollUntilVisible(
      find.text('Copy build info'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Copy build info'), findsOneWidget);
  });

  testWidgets('settings has no small explanatory texts under the controls', (
    tester,
  ) async {
    await openSettings(tester);
    expect(find.textContaining('follows your device'), findsNothing);
    expect(find.textContaining('Disconnect before changing'), findsNothing);
    expect(find.textContaining('restarts'), findsNothing);
  });

  testWidgets('the theme control marks the chosen mode', (tester) async {
    await openSettings(tester);
    Finder segment(String label) => find.bySemanticsLabel(label);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(segment('Dark')).flagsCollection.isSelected.name,
      'isTrue',
    );
    expect(
      tester.getSemantics(segment('Light')).flagsCollection.isSelected.name,
      'isFalse',
    );
  });

  for (final size in [
    const Size(320, 640),
    const Size(390, 844),
    const Size(900, 700),
  ]) {
    testWidgets('settings fits ${size.width.toInt()} px wide with large text', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openSettings(tester);
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -800));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
