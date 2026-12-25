import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_flutter_adapter/zapbird_flutter_adapter.dart';

import 'support/application_fixture.dart';

void main() {
  testWidgets('Scaffold background colors survive compiled updates', (
    tester,
  ) async {
    final source = counterSource();
    final first = load(
      source.replaceFirst(
        'home: Scaffold(',
        'home: Scaffold(backgroundColor: Colors.red,',
      ),
    );
    await tester.pumpWidget(ApplicationHost(session: first));
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      Colors.red,
    );
    final second = load(
      source.replaceFirst(
        'home: Scaffold(',
        'home: Scaffold(backgroundColor: Color(0xFF123456),',
      ),
    );
    await tester.pumpWidget(ApplicationHost(session: second));
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      const Color(0xFF123456),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('ordinary main counter renders and increments through bytecode', (
    tester,
  ) async {
    final session = load(counterSource());
    await tester.pumpWidget(ApplicationHost(session: session));
    expect(find.text('Count: 0'), findsOneWidget);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    expect(find.text('Count: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final messages = <String>[];
    await runZoned(
      () => tester.pumpWidget(const SizedBox()),
      zoneSpecification: ZoneSpecification(
        print: (_, _, _, message) => messages.add(message),
      ),
    );
    expect(
      messages.where((message) => message == 'Counter disposed'),
      hasLength(1),
    );
    expect(() => session.root, throwsStateError);
  });

  testWidgets('replacement resets state and closes the old session', (
    tester,
  ) async {
    final source = counterSource();
    final first = load(source);
    await tester.pumpWidget(ApplicationHost(session: first));
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    final second = load(source.replaceAll('Count:', 'Updated:'));
    await tester.pumpWidget(ApplicationHost(session: second));
    expect(find.text('Updated: 0'), findsOneWidget);
    expect(find.text('Count: 1'), findsNothing);
    expect(() => first.root, throwsStateError);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    expect(find.text('Updated: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    second.close();
  });

  testWidgets('interpreted runApp does not replace the host screen', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: Text('Zapbird shell')));
    final session = load(counterSource());
    await tester.pump();
    expect(find.text('Zapbird shell'), findsOneWidget);
    expect(find.text('Count: 0'), findsNothing);
    session.close();
  });

  test('sensitive host file access remains denied', () {
    final verified = artifact(
      "import 'dart:io'; void main() { File('pubspec.yaml').readAsStringSync(); }",
    );
    expect(
      () => ApplicationSession.load(verified),
      throwsA(
        predicate(
          (error) => error.toString().toLowerCase().contains('permission'),
        ),
      ),
    );
  });

  test('network images cannot bypass the capability policy', () {
    final verified = artifact(
      "import 'package:flutter/widgets.dart'; void main() { runApp(Image.network('https://example.com/image.png')); }",
    );
    expect(
      () => ApplicationSession.load(verified),
      throwsA(
        predicate(
          (error) => error.toString().contains('Native API unavailable'),
        ),
      ),
    );
  });

  test('missing and repeated startup roots fail closed', () {
    expect(() => load('void main() {}'), throwsStateError);
    expect(
      () => load(
        "import 'package:flutter/widgets.dart'; void main() {runApp(Text('A')); runApp(Text('B'));}",
      ),
      throwsA(anything),
    );
  });
}
