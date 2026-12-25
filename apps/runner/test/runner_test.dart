import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/runner_app.dart';
import 'package:zapbird_runner/preview/preview_view.dart';
import 'package:zapbird_runtime/zapbird_runtime.dart';

void main() {
  testWidgets('home offers pairing without starting remote code', (
    tester,
  ) async {
    await tester.pumpWidget(const RunnerApp());
    expect(find.text('Zapbird'), findsOneWidget);
    expect(find.text('Scan QR'), findsOneWidget);
    expect(find.text('Recently Opened'), findsOneWidget);
  });
  testWidgets('home offers to open a project from a pasted link', (
    tester,
  ) async {
    await tester.pumpWidget(const RunnerApp());
    await tester.pumpAndSettle();
    expect(find.text('Open with a link'), findsOneWidget);
    await tester.tap(find.text('Open with a link'));
    await tester.pumpAndSettle();
    // Trusted Flutter apps is off, so the person is told first and goes to
    // Settings from the sheet.
    expect(find.text('Enable trusted Flutter apps'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.home_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open with a link'));
    await tester.pumpAndSettle();
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Paste and connect'), findsOneWidget);
  });
  testWidgets('settings change appearance and require runtime approval', (
    tester,
  ) async {
    await tester.pumpWidget(const RunnerApp());
    await tester.tap(find.byIcon(Icons.tune_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Dark'))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Run your own Flutter code?'), findsOneWidget);
    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });
  testWidgets('account sheet describes local access', (tester) async {
    await tester.pumpWidget(const RunnerApp());
    await tester.tap(find.byTooltip('Local account'));
    await tester.pumpAndSettle();
    expect(find.text('Local developer'), findsOneWidget);
    expect(find.text('No cloud account required'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Local developer'), findsNothing);
  });
  testWidgets('home supports narrow screens and larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 812);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const RunnerApp());
    expect(tester.takeException(), isNull);
  });
  testWidgets('bounded previews still render', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PreviewView(
          root: PreviewNode.center(PreviewNode.text('Core rendering')),
        ),
      ),
    );
    expect(find.text('Core rendering'), findsOneWidget);
  });
}
