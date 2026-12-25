import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/app/runner_app.dart';
import 'package:zapbird_runner/connection/scan_screen.dart';

void main() {
  Future<void> openApp(WidgetTester tester) async {
    await tester.pumpWidget(const RunnerApp());
    await tester.pumpAndSettle();
  }

  testWidgets('with Trusted Flutter apps off, Scan QR explains it first', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Scan QR'));
    await tester.pumpAndSettle();
    expect(find.text('Enable trusted Flutter apps'), findsOneWidget);
    expect(find.byType(ScanScreen), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Enable trusted Flutter apps'), findsNothing);
    expect(find.byType(ScanScreen), findsNothing);
  });

  testWidgets('the sheet takes the person to Settings', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Scan QR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Trusted Flutter apps'), findsOneWidget);
    expect(find.byType(ScanScreen), findsNothing);
  });

  testWidgets('Open with a link explains it first too', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Open with a link'));
    await tester.pumpAndSettle();
    expect(find.text('Enable trusted Flutter apps'), findsOneWidget);
    expect(find.text('Paste and connect'), findsNothing);
  });
}
