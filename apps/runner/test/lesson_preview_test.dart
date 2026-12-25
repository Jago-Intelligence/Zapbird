import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zapbird_runner/learn/lesson.dart';
import 'package:zapbird_runner/learn/lesson_demos.dart';
import 'package:zapbird_runner/learn/lessons.dart';

void main() {
  testWidgets('every lesson has a working demo', (tester) async {
    for (final lesson in lessons) {
      final ids = lesson.blocks.whereType<LessonPreview>().map((b) => b.text);
      expect(ids, isNotEmpty, reason: lesson.id);
      for (final id in ids) {
        final demo = lessonDemo(id);
        expect(demo, isNotNull, reason: id);
        await tester.pumpWidget(
          MaterialApp(
            home: SizedBox(height: 270, child: LessonDemoFrame(demo: demo!)),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: id);
      }
    }
  });

  testWidgets('the counter counts and the navigation opens a page', (
    tester,
  ) async {
    Future<void> show(String id) => tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          height: 230,
          child: LessonDemoFrame(key: ValueKey(id), demo: lessonDemo(id)!),
        ),
      ),
    );
    await show('state');
    await tester.tap(find.text('Tapped 0 times'));
    await tester.pump();
    expect(find.text('Tapped 1 times'), findsOneWidget);
    await show('navigation');
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Hi from page two'), findsOneWidget);
    await show('input');
    await tester.enterText(find.byType(TextField), 'Sam');
    await tester.pump();
    expect(find.text('Hi Sam'), findsOneWidget);
  });
}
