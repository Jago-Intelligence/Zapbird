import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  String source() => File('test/fixtures/editor.dart.txt').readAsStringSync();
  testWidgets(
    'typing, submitting and programmatic edits follow Flutter callbacks',
    (tester) async {
      final session = load(source());
      await tester.pumpWidget(ApplicationHost(session: session));
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller?.text, 'Draft');
      await tester.tap(field);
      await tester.pump();
      expect(find.text('Tapped: true'), findsOneWidget);
      await tester.enterText(field, 'Hello');
      await tester.pump();
      expect(find.text('Changed: Hello'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(find.text('Submitted: Hello'), findsOneWidget);
      expect(find.text('Complete: true'), findsOneWidget);
      await tester.tap(find.text('Reset'));
      await tester.pump();
      expect(tester.widget<TextField>(field).controller?.text, 'Reset');
      expect(find.text('Changed: Hello'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pump();
      expect(tester.widget<TextField>(field).controller?.text, '');
      expect(find.text('Changed: Hello'), findsOneWidget);
      expect(
        tester.widget<TextField>(field).keyboardType,
        TextInputType.multiline,
      );
      expect(
        tester.widget<TextField>(field).decoration?.border,
        isA<OutlineInputBorder>(),
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('updates reset text state and dispose the old controller', (
    tester,
  ) async {
    final first = load(source());
    await tester.pumpWidget(ApplicationHost(session: first));
    final old = tester.widget<TextField>(find.byType(TextField)).controller!;
    await tester.enterText(find.byType(TextField), 'Unsent');
    await tester.pump();
    final second = load(source().replaceAll('Draft', 'Next draft'));
    await tester.pumpWidget(ApplicationHost(session: second));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'Next draft',
    );
    expect(find.text('Changed: Unsent'), findsNothing);
    expect(() => old.addListener(() {}), throwsFlutterError);
    expect(() => first.root, throwsStateError);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'nullable multiline and decoration values stay distinct from defaults',
    (tester) async {
      final session = load(
        "import 'package:flutter/material.dart'; void main() => runApp(MaterialApp(home: Scaffold(body: TextField(maxLines: null, decoration: null))));",
      );
      await tester.pumpWidget(ApplicationHost(session: session));
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.maxLines, isNull);
      expect(field.decoration, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
