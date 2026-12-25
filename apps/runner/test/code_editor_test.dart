import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/editor/code_editor_page.dart';
import 'package:zapbird_runner/editor/dart_highlighter.dart';
import 'package:zapbird_runner/editor/file_list_page.dart';
import 'package:zapbird_runner/editor/symbol_bar.dart';

import 'support/fake_edit_controller.dart';

void main() {
  late FakeEditController controller;

  setUp(() => controller = FakeEditController());
  tearDown(() => controller.dispose());

  Widget editor({String path = 'lib/main.dart', bool isNew = false}) {
    return MaterialApp(
      home: CodeEditorPage(controller: controller, path: path, isNew: isNew),
    );
  }

  Finder field() => find.byType(TextField);
  String text(WidgetTester tester) =>
      tester.widget<TextField>(field()).controller!.text;

  group('the editor', () {
    testWidgets('opens the file from the computer', (tester) async {
      await tester.pumpWidget(editor());
      await tester.pumpAndSettle();
      expect(text(tester), 'void main() {}');
      expect(find.text('main.dart'), findsOneWidget);
    });

    testWidgets('Save is off until something changes', (tester) async {
      await tester.pumpWidget(editor());
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
            .onPressed,
        isNull,
      );
      await tester.enterText(field(), 'void main() { print(1); }');
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Save'))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('saving writes the file, from the digest it was read with', (
      tester,
    ) async {
      await tester.pumpWidget(editor());
      await tester.pumpAndSettle();
      await tester.enterText(field(), 'void main() { print(1); }');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(controller.writes.single.path, 'lib/main.dart');
      expect(controller.writes.single.content, 'void main() { print(1); }');
      expect(controller.writes.single.base, digestA);
      expect(find.textContaining('Saved'), findsOneWidget);
    });

    testWidgets('the next save starts from the digest the last one returned', (
      tester,
    ) async {
      await tester.pumpWidget(editor());
      await tester.pumpAndSettle();
      await tester.enterText(field(), 'one');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.enterText(field(), 'two');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(controller.writes.map((w) => w.base), [digestA, digestB]);
    });

    testWidgets(
      'a file that changed on the computer is explained and can be reloaded',
      (tester) async {
        await tester.pumpWidget(editor());
        await tester.pumpAndSettle();
        controller.writeFailure = failure('http_409');
        await tester.enterText(field(), 'mine');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.textContaining('changed on your computer'), findsOneWidget);
        expect(controller.files['lib/main.dart'], 'void main() {}');
        controller.writeFailure = null;
        controller.files['lib/main.dart'] = '// from the computer';
        await tester.tap(find.text('Reload'));
        await tester.pumpAndSettle();
        expect(text(tester), '// from the computer');
        expect(find.textContaining('changed on your computer'), findsNothing);
      },
    );

    testWidgets('other failures are put in words', (tester) async {
      final cases = {
        'http_413': 'too large',
        'http_415': 'not UTF-8',
        'http_404': 'not on your computer',
        'session_expired': 'Scan a fresh QR',
      };
      for (final entry in cases.entries) {
        controller = FakeEditController();
        await tester.pumpWidget(editor());
        await tester.pumpAndSettle();
        controller.writeFailure = failure(entry.key);
        await tester.enterText(field(), 'x');
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(entry.value),
          findsOneWidget,
          reason: entry.key,
        );
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a file that cannot be opened offers another try', (
      tester,
    ) async {
      controller.readFailure = failure('http_500');
      await tester.pumpWidget(editor());
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      controller.readFailure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(text(tester), 'void main() {}');
    });

    testWidgets('leaving with unsaved changes asks first', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CodeEditorPage(
                      controller: controller,
                      path: 'lib/main.dart',
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(field(), 'changed');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(field(), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(field(), findsNothing);
      expect(controller.writes, isEmpty);
    });

    testWidgets('leaving after saving does not ask', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CodeEditorPage(
                      controller: controller,
                      path: 'lib/main.dart',
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(field(), 'changed');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsNothing);
      expect(field(), findsNothing);
    });

    testWidgets('a new file starts empty and is written from an empty base', (
      tester,
    ) async {
      await tester.pumpWidget(
        editor(path: 'lib/ui/new_page.dart', isNew: true),
      );
      await tester.pumpAndSettle();
      expect(text(tester), '');
      await tester.enterText(field(), 'class A {}');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(controller.writes.single.path, 'lib/ui/new_page.dart');
    });

    testWidgets('undo and redo work on what was typed', (tester) async {
      await tester.pumpWidget(editor());
      await tester.pumpAndSettle();
      await tester.enterText(field(), 'one');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.enterText(field(), 'one two');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.tap(find.byTooltip('Undo'));
      await tester.pump();
      expect(text(tester), 'one');
      await tester.tap(find.byTooltip('Redo'));
      await tester.pump();
      expect(text(tester), 'one two');
    });
  });

  group('the symbol bar', () {
    Future<TextEditingController> bar(WidgetTester tester, String start) async {
      final code = TextEditingController(text: start);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SymbolBar(controller: code)),
        ),
      );
      return code;
    }

    testWidgets('pairs go in with the cursor between them', (tester) async {
      final code = await bar(tester, 'a');
      code.selection = const TextSelection.collapsed(offset: 1);
      await tester.tap(find.text('{ }'));
      expect(code.text, 'a{}');
      expect(code.selection.baseOffset, 2);
    });

    testWidgets('a symbol replaces the selection', (tester) async {
      final code = await bar(tester, 'hello world');
      code.selection = const TextSelection(baseOffset: 5, extentOffset: 11);
      await tester.tap(find.text(';'));
      expect(code.text, 'hello;');
      expect(code.selection.baseOffset, 6);
    });

    testWidgets('quotes and a tab go where the cursor is', (tester) async {
      final code = await bar(tester, '');
      await tester.tap(find.text("'"));
      expect(code.text, "''");
      await tester.tap(find.text('Tab'));
      expect(code.text.contains('  '), isTrue);
    });

    testWidgets('with no cursor the text goes at the end', (tester) async {
      final code = await bar(tester, 'x');
      await tester.tap(find.text('.'));
      expect(code.text, 'x.');
    });
  });

  group('the highlighter', () {
    List<TextSpan> spans(String source, {Brightness mode = Brightness.light}) {
      final root = DartCodeController.highlight(source, null, mode);
      return [
        for (final child in root.children ?? const <InlineSpan>[])
          if (child is TextSpan) child,
      ];
    }

    Color? colorOf(String source, String piece) {
      for (final span in spans(source)) {
        if (span.text == piece) return span.style?.color;
      }
      return null;
    }

    test('keywords, types, numbers, strings and comments get colours', () {
      const source =
          "class Foo { final int x = 42; // note\n  String s = 'hi'; }";
      expect(colorOf(source, 'class'), isNotNull);
      expect(colorOf(source, 'Foo'), isNotNull);
      expect(colorOf(source, '42'), isNotNull);
      expect(colorOf(source, "'hi'"), isNotNull);
      expect(colorOf(source, '// note'), isNotNull);
      expect(colorOf(source, 'x'), isNull);
    });

    test('the text is never changed by colouring it', () {
      const source =
          "import 'a.dart';\n/* block\ncomment */\nvar s = \"q\" + '''m\nn''';";
      final span = DartCodeController.highlight(source, null, Brightness.dark);
      expect(span.toPlainText(), source);
    });

    test('a string that contains a comment marker stays a string', () {
      final found = spans("var u = 'http://x.dev';");
      expect(found.any((s) => s.text == "'http://x.dev'"), isTrue);
      expect(found.any((s) => (s.text ?? '').startsWith('//')), isFalse);
    });

    test('light and dark use different colours', () {
      final light = spans('class A {}').first.style!.color;
      final dark = spans(
        'class A {}',
        mode: Brightness.dark,
      ).first.style!.color;
      expect(light, isNot(dark));
    });

    testWidgets('a very large file is not coloured', (tester) async {
      late TextSpan span;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              final code = DartCodeController(
                text: 'class A {}\n' * (DartCodeController.maxHighlighted ~/ 5),
              );
              span = code.buildTextSpan(context: context, withComposing: false);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(span.children, isNull);
    });
  });

  group('the file list', () {
    Widget list() => MaterialApp(home: FileListPage(controller: controller));

    testWidgets('shows the files with their folders', (tester) async {
      controller = FakeEditController(
        files: {
          'lib/main.dart': 'void main() {}',
          'lib/ui/pages/sign_in_page.dart': 'class A {}',
        },
      );
      await tester.pumpWidget(list());
      await tester.pumpAndSettle();
      expect(find.text('main.dart'), findsOneWidget);
      expect(find.text('sign_in_page.dart'), findsOneWidget);
      expect(find.textContaining('lib/ui/pages'), findsOneWidget);
      expect(find.text('demoapp · code'), findsOneWidget);
    });

    testWidgets('tapping a file opens it', (tester) async {
      await tester.pumpWidget(list());
      await tester.pumpAndSettle();
      await tester.tap(find.text('main.dart'));
      await tester.pumpAndSettle();
      expect(find.byType(CodeEditorPage), findsOneWidget);
      expect(text(tester), 'void main() {}');
    });

    testWidgets(
      'a computer that does not allow editing says how to turn it on',
      (tester) async {
        controller.allowed = false;
        await tester.pumpWidget(list());
        await tester.pumpAndSettle();
        expect(find.textContaining('--allow-phone-edit'), findsOneWidget);
        expect(find.text('New file'), findsNothing);
      },
    );

    testWidgets('a new file needs a path of the right kind', (tester) async {
      await tester.pumpWidget(list());
      await tester.pumpAndSettle();
      await tester.tap(find.text('New file'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '../pubspec.yaml');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Dart files in lib'), findsOneWidget);
      expect(find.byType(CodeEditorPage), findsNothing);
    });

    testWidgets('a valid new path opens an empty editor', (tester) async {
      await tester.pumpWidget(list());
      await tester.pumpAndSettle();
      await tester.tap(find.text('New file'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'lib/ui/new_page.dart');
      await tester.tap(find.text('Create'));
      await tester.pumpAndSettle();
      expect(find.byType(CodeEditorPage), findsOneWidget);
      expect(find.text('new_page.dart'), findsOneWidget);
    });
  });
}
