import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/bytecode/project_error.dart';
import 'package:zapbird_runner/preview/project_error_page.dart';

ProjectError runtime() => ProjectError.fromObject(
  StateError('Bad state: no element'),
  StackTrace.fromString(
    '#0      _ChatState.send (package:demoapp/chat.dart:12:5)\n'
    '#1      State.setState (package:flutter/src/widgets/framework.dart:1234:9)\n'
    '#2      Element.rebuild (package:flutter/src/widgets/framework.dart:5529:5)',
  ),
);

void main() {
  Widget page(
    ProjectError error, {
    VoidCallback? onDismiss,
    VoidCallback? onReload,
    VoidCallback? onRestart,
    VoidCallback? onEdit,
    Future<String> Function(StackLine frame)? onOpen,
  }) {
    return MaterialApp(
      home: ProjectErrorPage(
        error: error,
        package: 'demoapp',
        onDismiss: onDismiss ?? () {},
        onReload: onReload ?? () {},
        onRestart: onRestart ?? () {},
        onEdit: onEdit,
        onOpen: onOpen,
      ),
    );
  }

  testWidgets('shows what failed and where in the project', (tester) async {
    await tester.pumpWidget(page(runtime()));
    expect(find.text('Exception caught'), findsOneWidget);
    expect(find.textContaining('Bad state: no element'), findsWidgets);
    expect(find.text('IN YOUR PROJECT'), findsOneWidget);
    expect(find.text('package:demoapp/chat.dart:12:5'), findsOneWidget);
    expect(find.text('_ChatState.send'), findsOneWidget);
    expect(find.text('FULL DETAILS'), findsOneWidget);
  });

  testWidgets('frames inside Flutter are kept apart and can be opened', (
    tester,
  ) async {
    await tester.pumpWidget(page(runtime()));
    expect(find.text('FLUTTER AND PACKAGES (2)'), findsOneWidget);
    expect(
      find.text('package:flutter/src/widgets/framework.dart:1234:9'),
      findsNothing,
    );
    await tester.tap(find.text('FLUTTER AND PACKAGES (2)'));
    await tester.pumpAndSettle();
    expect(
      find.text('package:flutter/src/widgets/framework.dart:1234:9'),
      findsOneWidget,
    );
  });

  testWidgets('an error with no line of the project says so', (tester) async {
    await tester.pumpWidget(
      page(
        ProjectError.fromObject(
          StateError('x'),
          StackTrace.fromString(
            '#0      Foo.bar (package:flutter/src/widgets/framework.dart:1:1)',
          ),
        ),
      ),
    );
    expect(find.text('IN YOUR PROJECT'), findsNothing);
    expect(find.textContaining('No line of your own code'), findsOneWidget);
  });

  testWidgets('a build error is titled as one and shows the compiler text', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(ProjectError.build('lib/main.dart:3:5: Error: Expected a value.')),
    );
    expect(find.text('Build failed'), findsOneWidget);
    expect(find.textContaining('lib/main.dart:3:5'), findsWidgets);
    expect(find.textContaining('No line of your own code'), findsNothing);
  });

  testWidgets('the buttons dismiss, reload and restart', (tester) async {
    final pressed = <String>[];
    await tester.pumpWidget(
      page(
        runtime(),
        onDismiss: () => pressed.add('dismiss'),
        onReload: () => pressed.add('reload'),
        onRestart: () => pressed.add('restart'),
      ),
    );
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.tap(find.text('Hot reload'));
    await tester.tap(find.text('Hot restart'));
    expect(pressed, ['dismiss', 'reload', 'restart']);
  });

  testWidgets('edit is offered only when editing is possible', (tester) async {
    await tester.pumpWidget(page(runtime()));
    expect(find.text('Edit'), findsNothing);
    var edited = false;
    await tester.pumpWidget(page(runtime(), onEdit: () => edited = true));
    await tester.tap(find.text('Edit'));
    expect(edited, isTrue);
  });

  testWidgets('copy puts the whole error on the clipboard', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final error = runtime();
    await tester.pumpWidget(page(error));
    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(copied, error.details);
    expect(find.text('Error copied'), findsOneWidget);
  });

  testWidgets('a line of the project opens on the computer when tapped', (
    tester,
  ) async {
    final opened = <String>[];
    await tester.pumpWidget(
      page(
        runtime(),
        onOpen: (frame) async {
          opened.add(frame.location);
          return 'Opened chat.dart:12 in VS Code.';
        },
      ),
    );
    expect(
      find.text('Tap a line to open it on your computer.'),
      findsOneWidget,
    );
    await tester.tap(find.text('package:demoapp/chat.dart:12:5'));
    await tester.pump();
    expect(opened, ['package:demoapp/chat.dart:12:5']);
    expect(find.text('Opened chat.dart:12 in VS Code.'), findsOneWidget);
  });

  testWidgets('without a computer nothing offers to open', (tester) async {
    await tester.pumpWidget(page(runtime()));
    expect(find.text('Tap a line to open it on your computer.'), findsNothing);
    expect(find.byIcon(Icons.open_in_new), findsNothing);
  });
}
