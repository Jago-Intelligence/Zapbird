import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_protocol/zapbird_protocol.dart';
import 'package:zapbird_runner/connection/pair_project.dart';
import 'package:zapbird_runner/connection/preview_controller.dart';

import 'support/project_switch_fixture.dart';

void main() {
  late _Controller controller;
  bool? opened;
  setUp(() {
    controller = _Controller()..allowApplications = true;
    opened = null;
  });
  tearDown(() => controller.dispose());
  Future<void> render(WidgetTester tester, {bool cancelScan = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                opened = await pairProject(
                  context,
                  controller,
                  scan: () async => cancelScan ? null : projectTicket('next'),
                );
              },
              child: const Text('Scan'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Scan'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'cancelling the scanner returns false and never reopens a previous preview',
    (tester) async {
      await render(tester, cancelScan: true);
      expect(opened, isFalse);
      expect(controller.calls, 0);
    },
  );
  testWidgets(
    'switch confirmation explains permissions and cancellation leaves the project alone',
    (tester) async {
      await render(tester);
      expect(find.textContaining('stops the current preview'), findsOneWidget);
      expect(find.textContaining('Full Flutter app'), findsOneWidget);
      expect(find.textContaining('Bounded preview'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(opened, isFalse);
      expect(controller.calls, 0);
    },
  );
  testWidgets(
    'failed pairing returns false so the shell cannot reopen the previous app',
    (tester) async {
      await render(tester);
      await tester.tap(find.text('Pair'));
      await tester.pumpAndSettle();
      expect(opened, isFalse);
      expect(controller.calls, 1);
    },
  );
  testWidgets('a successful pairing returns true', (tester) async {
    controller.success = true;
    await render(tester);
    await tester.tap(find.text('Pair'));
    await tester.pumpAndSettle();
    expect(opened, isTrue);
  });
  testWidgets('kernel projects require trusted-app approval before pairing', (
    tester,
  ) async {
    controller.allowApplications = false;
    await render(tester);
    expect(find.text('Enable trusted Flutter apps'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(controller.calls, 0);
    expect(opened, isFalse);
  });
}

class _Controller extends PreviewController {
  _Controller() : super(recentStore: ProjectHistoryStore());
  int calls = 0;
  bool success = false;
  @override
  bool get connected => true;
  @override
  bool get hasPreview => true;
  @override
  Future<bool> connect(PairingTicket ticket) async {
    calls++;
    return success;
  }
}
