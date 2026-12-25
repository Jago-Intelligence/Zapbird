import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/bytecode/detailed_error_widget.dart';
import 'package:zapbird_runner/preview/preview_screen.dart';
import 'package:zapbird_runner/preview/reload_sheet.dart';

import 'support/fake_edit_controller.dart';

void main() {
  late FakeEditController controller;
  final shown = <String>[];

  setUp(() {
    controller = FakeEditController();
    shown.clear();
  });
  tearDown(() => controller.dispose());

  Widget sheetHost() {
    return MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showReloadSheet(
              context,
              controller: controller,
              onAct: (action) => action(),
              onEdit: () => shown.add('edit'),
            ),
            child: const Text('menu'),
          ),
        ),
      ),
    );
  }

  testWidgets('the sheet offers hot reload, hot restart and full restart', (
    tester,
  ) async {
    await tester.pumpWidget(sheetHost());
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    expect(find.text('Hot reload'), findsOneWidget);
    expect(find.text('Hot restart'), findsOneWidget);
    expect(find.text('Full restart'), findsOneWidget);
    expect(find.textContaining('first screen'), findsOneWidget);
  });

  testWidgets('each choice runs its action and closes the sheet', (
    tester,
  ) async {
    for (final entry in {
      'Hot reload': 'reload',
      'Hot restart': 'restart',
      'Full restart': 'full',
    }.entries) {
      await tester.pumpWidget(sheetHost());
      await tester.tap(find.text('menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(controller.calls.last, entry.value);
      expect(find.text(entry.key), findsNothing);
    }
  });

  testWidgets('edit appears only when the computer allows editing', (
    tester,
  ) async {
    controller.allowed = false;
    await tester.pumpWidget(sheetHost());
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    expect(find.text('Edit code'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    controller.allowed = true;
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit code'));
    await tester.pumpAndSettle();
    expect(shown, ['edit']);
  });

  testWidgets('the last error can be shown again after it was dismissed', (
    tester,
  ) async {
    controller.log.error(StateError('boom'));
    controller.log.dismiss();
    await tester.pumpWidget(sheetHost());
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    expect(find.text('Show last error'), findsOneWidget);
    await tester.tap(find.text('Show last error'));
    await tester.pumpAndSettle();
    expect(controller.log.latestError, isNotNull);
  });

  testWidgets('no old error is offered when there is none', (tester) async {
    await tester.pumpWidget(sheetHost());
    await tester.tap(find.text('menu'));
    await tester.pumpAndSettle();
    expect(find.text('Show last error'), findsNothing);
  });

  testWidgets('the preview screen puts an error on a page of its own', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: PreviewScreen(controller: controller)),
    );
    expect(find.text('Exception caught'), findsNothing);
    controller.log.error(
      StateError('Null check operator used on a null value'),
      StackTrace.fromString(
        '#0      AuthForm.build (package:demoapp/ui/auth_form.dart:42:7)',
      ),
    );
    await tester.pump();
    expect(find.text('Exception caught'), findsOneWidget);
    expect(find.text('package:demoapp/ui/auth_form.dart:42:7'), findsOneWidget);
    await tester.tap(find.text('Hot reload'));
    await tester.pump();
    expect(controller.calls, contains('reload'));
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pump();
    expect(find.text('Exception caught'), findsNothing);
  });

  testWidgets(
    'a project that has editing allowed gets an Edit button on the error',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(home: PreviewScreen(controller: controller)),
      );
      controller.log.error(StateError('x'));
      await tester.pump();
      expect(find.text('Edit'), findsOneWidget);
    },
  );

  testWidgets('a widget that fails to build shows where, in its place', (
    tester,
  ) async {
    final details = FlutterErrorDetails(
      exception: StateError('no element'),
      stack: StackTrace.fromString(
        '#0      Cart.build (package:demoapp/cart.dart:9:3)\n'
        '#1      StatelessElement.build (package:flutter/src/widgets/framework.dart:5889:12)',
      ),
    );
    await tester.pumpWidget(DetailedErrorWidget(details));
    expect(find.textContaining('no element'), findsOneWidget);
    expect(
      find.textContaining('package:demoapp/cart.dart:9:3'),
      findsOneWidget,
    );
    expect(find.textContaining('framework.dart'), findsNothing);
  });
}
