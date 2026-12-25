import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/preview/offline_pill.dart';
import 'package:zapbird_runner/preview/preview_screen.dart';
import 'package:zapbird_runner/preview/reload_sheet.dart';
import 'package:zapbird_runner/shell/home_page.dart';
import 'package:zapbird_runner/shell/ui/common/project_card.dart';

import 'support/fake_edit_controller.dart';

void main() {
  late FakeEditController controller;

  setUp(() => controller = FakeEditController());
  tearDown(() => controller.dispose());

  Widget home({
    VoidCallback? onScan,
    VoidCallback? onOpen,
    VoidCallback? onLink,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => HomePage(
            controller: controller,
            onScan: onScan ?? () {},
            onOpen: onOpen ?? () {},
            onLink: onLink ?? () {},
          ),
        ),
      ),
    );
  }

  group('the home page', () {
    testWidgets('before connecting there are two cards to open a project', (
      tester,
    ) async {
      controller.isConnected = false;
      await tester.pumpWidget(home());
      expect(find.text('Scan QR'), findsOneWidget);
      expect(find.text('Open with a link'), findsOneWidget);
      expect(find.byType(TextButton), findsWidgets);
    });

    testWidgets(
      'while connected, other ways to open are cards like the first two',
      (tester) async {
        var scanned = 0;
        var linked = 0;
        await tester.pumpWidget(
          home(onScan: () => scanned++, onLink: () => linked++),
        );
        expect(find.text('Open another project'), findsOneWidget);
        expect(find.text('Open with a link'), findsOneWidget);
        expect(
          find.ancestor(
            of: find.text('Open another project'),
            matching: find.byType(ProjectCard),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: find.text('Open with a link'),
            matching: find.byType(ProjectCard),
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Open another project'));
        await tester.tap(find.text('Open with a link'));
        expect([scanned, linked], [1, 1]);
      },
    );

    testWidgets('an app left running without the computer can be opened', (
      tester,
    ) async {
      var opened = 0;
      controller
        ..isConnected = false
        ..isOffline = true
        ..builtAt = DateTime(2026, 10, 26, 12, 41);
      await tester.pumpWidget(home(onOpen: () => opened++));
      expect(find.textContaining('Offline · last build 12:41'), findsOneWidget);
      await tester.tap(find.textContaining('Offline · last build 12:41'));
      expect(opened, 1);
      expect(find.text('Reconnect with a QR code'), findsOneWidget);
      expect(find.text('Open with a link'), findsOneWidget);
      expect(find.text('Close project'), findsOneWidget);
    });

    testWidgets('closing the project from the home page frees it', (
      tester,
    ) async {
      controller
        ..isConnected = false
        ..isOffline = true;
      await tester.pumpWidget(home());
      await tester.tap(find.text('Close project'));
      expect(controller.disconnects, ['close']);
    });

    testWidgets('the offline card says when the time is not known', (
      tester,
    ) async {
      controller
        ..isConnected = false
        ..isOffline = true;
      await tester.pumpWidget(home());
      expect(find.text('Offline · tap to open'), findsOneWidget);
    });

    testWidgets('no offline card while connected', (tester) async {
      await tester.pumpWidget(home());
      expect(find.textContaining('Offline'), findsNothing);
      expect(find.text('Close project'), findsNothing);
    });
  });

  group('the preview', () {
    testWidgets('says it is offline and shows the time of the last build', (
      tester,
    ) async {
      controller
        ..isConnected = false
        ..isOffline = true
        ..builtAt = DateTime(2026, 10, 26, 9, 5);
      await tester.pumpWidget(
        MaterialApp(home: PreviewScreen(controller: controller)),
      );
      expect(find.text('Offline · last build 09:05'), findsOneWidget);
    });

    testWidgets('says nothing while connected', (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: PreviewScreen(controller: controller)),
      );
      expect(find.textContaining('Offline'), findsNothing);
    });

    testWidgets('the clock has two digits', (tester) async {
      expect(OfflinePill.clock(DateTime(2026, 1, 1, 7, 3)), '07:03');
    });

    testWidgets('the sheet offered offline is about reconnecting and closing', (
      tester,
    ) async {
      controller
        ..isConnected = false
        ..isOffline = true;
      var left = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showReloadSheet(
                context,
                controller: controller,
                onAct: (action) => action(),
                onEdit: () {},
                onLeave: () => left++,
              ),
              child: const Text('menu'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('menu'));
      await tester.pumpAndSettle();
      expect(find.text('Hot reload'), findsNothing);
      expect(find.text('Hot restart'), findsNothing);
      expect(find.text('Full restart'), findsNothing);
      expect(find.textContaining('not connected'), findsOneWidget);
      await tester.tap(find.text('Reconnect'));
      await tester.pumpAndSettle();
      expect(left, 1);
      await tester.tap(find.text('menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Close project'));
      await tester.pumpAndSettle();
      expect(controller.disconnects, ['close']);
      expect(left, 2);
    });

    testWidgets('the sheet has a background of its own, in light and dark', (
      tester,
    ) async {
      for (final mode in [Brightness.light, Brightness.dark]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: mode, useMaterial3: true),
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showReloadSheet(
                  context,
                  controller: controller,
                  onAct: (action) => action(),
                  onEdit: () {},
                ),
                child: const Text('menu'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('menu'));
        await tester.pumpAndSettle();
        final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
        final scheme = Theme.of(
          tester.element(find.byType(BottomSheet)),
        ).colorScheme;
        expect(sheet.backgroundColor, scheme.surface);
        expect(sheet.backgroundColor, isNot(Colors.transparent));
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsNothing);
      }
    });
  });
}
