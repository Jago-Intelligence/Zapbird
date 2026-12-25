import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/kernel/execution_report.dart';
import 'package:zapbird_runner/shell/execution_diagnostics.dart';

ExecutionReport report({String mode = 'debug', bool? available = true}) =>
    ExecutionReport(
      platform: 'ios',
      osVersion: 'test OS',
      mode: mode,
      flutterVersion: '',
      dartVersion: '3.11.5',
      engineRevision: 'test-engine',
      vmServiceAvailable: available,
    );

void main() {
  test(
    'service availability never claims debugger attachment or execution',
    () {
      final text = report().text;
      expect(text, contains('VM service: available'));
      expect(text, contains('Debugger attachment: not measured'));
      expect(text, contains('requires device validation'));
      expect(text, contains('Flutter: unknown'));
      for (final mode in ['profile', 'release']) {
        expect(report(mode: mode).text, contains('unsupported in $mode mode'));
      }
      expect(report(available: null).text, contains('VM service: unknown'));
    },
  );

  testWidgets('execution report refreshes only on request', (tester) async {
    var reads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExecutionDiagnostics(
            capture: () async {
              reads++;
              return report(available: reads == 1);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(reads, 1);
    expect(find.textContaining('VM service: available'), findsOneWidget);
    await tester.tap(find.text('Refresh execution information'));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.textContaining('VM service: not available'), findsOneWidget);
  });

  testWidgets('failed diagnostics do not expose the exception', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExecutionDiagnostics(
            capture: () async {
              throw StateError('secret-service-url');
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Execution information unavailable'),
      findsOneWidget,
    );
    expect(find.textContaining('secret-service-url'), findsNothing);
  });
}
